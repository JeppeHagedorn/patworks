# Native SPC and OPUS readers

`patworks.io.readSPC` and `patworks.io.readOPUS` return ordinary MATLAB
structs and numeric matrices using base MATLAB. Streaming SHA256 uses a
supported .NET backend on Windows when available, optional Java, or a portable
MATLAB fallback; no JVM is required. PLS_Toolbox and DataSet engines
are unnecessary. Source/literature provenance is retained, while instrument
reference fixtures remain separate development data.

```matlab
spc = patworks.io.readSPC(["calibration.spc", "validation.spc"]);
opus = patworks.io.readOPUS(["sample1.0", "sample2.0"], Block="a");
sample = patworks.io.readOPUS("measurement.0", SingleChannel="sample");
reference = patworks.io.readOPUS("measurement.0", Block="scrf");
```

Each result contains `X` (spectra by variables), `Metadata`,
`SampleMetadata`, `Rows`, `Columns`, `ExcludedVariables`, `Source` and
`Format`. Variables are neither removed nor imputed; nonfinite signal
values are retained for explicit handling. Coordinates must be finite.
`Metadata.XAxis` follows stored direction, including descending axes.
Every row keeps an absolute filename, row identity and stable sample ID.
`Source` records the native engine, input size and file SHA256 fingerprint.
`Metadata.XAxisUnits` is the canonical PATworks physical-unit field consumed
by `FeatureSchema`; `AxisUnit` is retained as a matching compatibility alias.

Files stack only when their coordinates **and coordinate units** match
exactly. No interpolation, rounding, axis reversal or unit conversion takes
place. Readers never display file dialogs or modify the MATLAB path.

`MaxBytes` is a positive cumulative **input file size** limit, defaulting to
1 GiB. It is checked before each file is loaded. It is not a total-memory
guarantee: input bytes, decoded doubles, row metadata, intermediate arrays
and the final stacked matrix consume extra memory. Large acquisitions
should be split into appropriately sized batches. Header counts, directory
offsets, parameter lengths and data extents are checked before their
corresponding numeric arrays are decoded.

## SPC coverage

The reader supports the little-endian new SPC format identified by version
`4B`, including single spectra and multiple subfiles, float32 signals and
exponent-scaled signed int16/int32 signals. A common axis may be generated
from header endpoints or read from the explicit float32 coordinate array.
Sequential XYXY subfiles are accepted when every local axis is identical;
different local point counts or coordinates raise `AxisMismatch`.

Fixed-point conversion is `integer * 2^(exponent - bits)`. Multifile data
uses the subfile exponent, including the valid value zero. Single files use
the main exponent and ignore the subfile exponent. The effective exponent
alone selects float32 when it equals -128; the main float indicator does
not override local fixed-point encoding in a multifile. `TCGRAM` is an
ordinary technique-information flag and does not select a different binary
decoder. Subfile order is preserved by default.

`SampleMetadata` retains the stored subfile index, Z, next Z, W, noise,
scan count and packed date. `FileTimestamp` decodes the main-header date,
which has minute precision. `Timestamp` adds the subfile Z offset **only**
when `ZUnitCode` explicitly denotes seconds, minutes, days, milliseconds,
microseconds, nanoseconds or hours. `ZOffsetSeconds` records that conversion.
Non-temporal/unknown units, invalid dates and nonfinite offsets yield `NaT`
with a descriptive `TimestampStatus`; temperature or arbitrary Z coordinates
never become invented elapsed times. Original packed bits and Z/W values
remain available. No time-zone conversion is inferred.

Default input/subfile order is literal. `SortByTime=true` sorts resolved
times ascending, preserves input order for equal times, and keeps unresolved
rows stable at the end. It reorders `X`, every `SampleMetadata` column and
`Metadata.SampleIDs` together. `Rows` maps each returned row to the original
unsorted stacked row. `Metadata.SourceMetadata` retains original header
order, subfile byte offsets and optional log text.

Legacy `4D` and big-endian variants are not claimed as supported formats.
The reader handles the documented sequential
data layout; it does not use the optional XYXY directory to repair or
reorder a nonsequential file. Custom axis-label text and unknown unit codes
are retained instead of guessed.

## OPUS coverage and block selection

The reader validates the OPUS signature and decodes the active directory,
packed block-type fields, data-status parameters and general parameter
sections. Ordinary one-dimensional float32 (`DPF=1`) and signed int32
(`DPF=2`) data are scaled by `CSF`. `NPT` must fit inside the data block.
Additional stored values, present in some ordinary OPUS blocks, are not
spectral points; their count is retained as `TrailingPointCount` alongside
`StoredPointCount`. `FXV` and `LXV` define a linear coordinate vector. Unknown
point formats are rejected rather than interpreted as float32.

Supported named families are:

| Names | Meaning |
| --- | --- |
| `a`, `t` | Absorbance and transmittance |
| `r`, `logr`, `atr` | Reflectance, log reflectance and ATR |
| `ph`, `ra`, `e`, `km` | Phase, Raman, emission and Kubelka-Munk |
| `tr`, `pw`, `pas` | Trace, power and photoacoustic |
| `arit`, `aria`, `match` | Arithmetic transmittance/absorbance and match |
| `gcsc`, `gcig` | Ordinary 1-D GC spectrum/interferogram blocks |
| `scsm`, `scrf` | Sample and reference single-channel spectra |
| `igsm`, `igrf` | Sample and reference interferograms |
| `sc`, `ig` | Corresponding blocks without sample/reference role |
| `_2`, `_3`, ... | Repeated blocks of the same named family |

`Metadata.AvailableBlocks` lists names for every input file.
`Metadata.Blocks` includes each supported name, parameter struct, directory
index, matching status index, type tuple and modification flag. The complete
directory and decoded parameter records remain in `SourceMetadata`, so
unselected block provenance and original parameter tags are inspectable.
Parameter text is decoded as Latin-1. Nonidentifier three-character tags
are converted with `matlab.lang.makeValidName`; original tags remain in
`ParameterRecords`.

Names follow original blocks before modified blocks (the modification flag is
bit 30), with directory occurrence preserved within each
group. Repeated data/status blocks pair by matching type tuple and
modification identity when available, then directory occurrence. This
does not infer provenance from peak heights or assume that the last
directory entry is always the original measurement. Files that omit
matching data-status blocks are rejected.

With `Block=""`, priority follows the local compatibility convention:
`gcsc`, `ra`, `pas`, `aria`, `a`, `logr`, `atr`, `r`, `e`, `arit`, `t`,
`km`, `tr`, `pw`, `gcig`, `ig`, `ph`, `sc`, then `match`. The last eligible
named occurrence within that family wins. Thus a processed `a_2` is selected
automatically when available. Use `Block="a"` to request the first named
absorbance block explicitly. Automatic selection must resolve the same
exact name in every input file; mixing `a` with `t`, or `a` with `a_2`,
raises `BlockMismatch`.

`SingleChannel="any"` is the default and permits sample/reference
single-channel spectra and interferograms. `"sample"` or `"reference"`
filters those families by role. With `"any"`, the last eligible occurrence
may be a reference; explicitly choose a role when that distinction matters.
An explicit `Block` conflicting with the filter raises `OPUSChannel`.
This option does not change absorbance/transmittance selection.

Selected data-status `DAT`/`TIM` determine the timestamp, with matching-role
or global general parameters as fallback. Day/month/year and ISO dates
are decoded; invalid or unrecognized dates produce `NaT`. The timestamp is
an **unzoned acquisition wall clock**. `DateRaw`/`TimeRaw` retain the original
strings, including any GMT indication, without guessing a conversion.

Series and compact data require different binary decoders and are
explicitly rejected, including when another block could otherwise be
selected. Complex components, derivatives, multichannel and other qualified
auxiliary layouts cannot be selected. They remain in
`Metadata.UnsupportedBlocks` with a reason; their presence does not hide an
otherwise readable ordinary spectrum. If no supported data remain, the
reader raises an explicit unsupported-data error. Unknown signal families
remain in directory metadata and cannot be selected. This is not a
complete implementation of every OPUS variant.

## Provenance and validation

The code was written independently from the binary field descriptions and
public parser documentation listed below. No vendor parser code or
proprietary binary fixture is included in PATworks.

Format references:

- Steven Simonoff / Galactic Industries, [original SPC.H format header
  (1997 revision, preserved in an SDK mirror)](https://raw.githubusercontent.com/colinbz/spc-sdk/master/SPC.H):
  definitive single/multifile exponent semantics, technique flags and binary
  field layout. Its subheader comments explicitly distinguish single-file
  exponent precedence from multifile local exponents.
- Thermo Galactic, [A Brief Guide to SPC File Format and Using GSPCIO
  (2001)](https://docs.c6h6.org/docs/assets/files/spc-3bb9ec9e4c158c5418bcfcc970be77f1.pdf):
  new-format block layout, coordinate storage, exponent conversion and
  packed date. Some displayed byte offsets in this guide are inconsistent;
  implementation uses the 512-byte layout of `SPC.H`.
- Josh Duran, [brukeropus parser documentation](https://joshduran.github.io/brukeropus/brukeropus/file/parse.html)
  and [type constants](https://joshduran.github.io/brukeropus/brukeropus/file/constants.html):
  directory fields, type tuple, parameter types, `DPF` and series/compact
  boundaries.
- The same author's [data class](https://joshduran.github.io/brukeropus/brukeropus/file/data.html)
  documents limiting ordinary stored data to the declared `NPT`.
- Spectral Cockpit, [opusreader2](https://spectral-cockpit.github.io/opusreader2/index.html):
  a separate public primary project documenting instrument-dependent block
  contents and header-directed extraction.

`tests/NativeInstrumentReadersTest.m` constructs independent synthetic byte
layouts and checks signal oracles, axes, scaling, repeated blocks, role
selection, timestamps, file fingerprints and malformed inputs. These
fixtures test the implemented layouts; they do not establish validation
against every instrument firmware.

Local MATLAB R2024b verification also decoded five public OPUS files from
[opusreader2's fixture collection](https://github.com/spectral-cockpit/opusreader2/tree/main/inst/extdata/test_data)
and three public SPC files from
[the spc project's fixtures](https://github.com/rohanisaac/spc/tree/master/test_data).
All decoded signals and axes were checked against a separate reference
reader. `m_evenz.spc` was additionally checked against an independent
raw-byte decoder and the Galactic `SPC.H` specification, including its valid
local exponent of zero, which PATworks applies as specified. Public fixture
binaries are excluded from the installer.
