# Working with spectral data

PATworks keeps spectra in a `patworks.SpectralData` object: the numeric
matrix (samples in rows, variables in columns) together with its axis, its
reference responses and a table of sample information such as role, batch or
instrument. Subsetting keeps all of these aligned, models and pipelines accept
it wherever they accept a matrix, and plots read their labels and units from
it. The rule that matters most: **select rows by what you knew when you
measured them (role, batch, instrument), never by the response you are trying
to predict**, and keep replicate scans of one specimen together.

## Which one do I use?

| Task | Use it when | Call |
| --- | --- | --- |
| Load a bundled study | Learning, testing a recipe, reproducing a demo | `d = patworks.datasets.load("tablets")` |
| Wrap your own matrix | You already have `X`, an axis and references in MATLAB | `patworks.SpectralData(X, Axis=wl, AxisUnits="nm", Y=y)` |
| Read Galactic SPC files | Version 4B `.spc` files | `patworks.io.readSPC(files)` |
| Read Bruker OPUS files | `.0`, `.1`, ... or `.opus` files | `patworks.io.readOPUS(files, Block="a")` |
| Pick rows | Calibration set, a batch, an instrument, a mask | `d.role("calibration")`, `d.where("Batch", 2)`, `d.rows(mask)`, `d(mask)` |
| Read JCAMP-DX files | `.jdx`, `.dx`, `.jcamp` infrared, Raman, UV-Vis exports | `[r, d] = patworks.io.readJCAMP(files)` |
| Read a spreadsheet of spectra and references | CSV/Excel, one row per sample, spectrum columns named by axis value | `d = patworks.io.readTable(file, ResponseColumns="Moisture")` |
| Read text or any supported file | Plain numeric CSV/TSV/TXT tables, or one file of any supported format | `patworks.io.importSpectra(file)` |
| Pick a spectral range | Drop a noisy or uninformative region | `d.window(1100, 1700)` |
| Record what you left out | Excluded scans with reasons and cut ranges, kept apart from the data | `c = excludeSamples(patworks.Curation(), "S7", Reason="air"); apply(c, d)` |
| Combine two datasets | Two files, runs or sessions on the same axis | `[d1; d2]` |
| Put spectra on one axis | Different instruments or resolutions | `d2.resample(d1)`, `d.resample(1100:2:1700)` |
| Add sample information | Lab results, batch records in a table | `d.join(lab, Key="SampleID")` |
| Average replicate scans | Several spectra per specimen | `d.average(By="SampleID")` |
| Keep samples with references | Some samples not yet assayed | `d.withReferences("API")` |
| Keep one response of several | Model or validate one constituent at a time | `d.response("API")`, `d.response(1)` |
| Classify | Class labels in a `Samples` column | `fit(patworks.classification.PLSDA(), d)` (labels from `Samples.Class`) |
| Save or share | CSV for other software, MAT for MATLAB | `d.export("spectra.csv")`, `d.toTable()` |
| Check axis and units at prediction | A model will see spectra from new files | `patworks.io.FeatureSchema` first in the pipeline |

## Worked example

```matlab
d = patworks.datasets.load("tablets")            % prints a one-paragraph summary
groupsummary(d.Samples, ["Role", "Instrument"])

cal   = d.role("calibration");                    % 195 tablets, instrument 1
test2 = d.role("test").where("Instrument", 2);    % 460 tablets on instrument 2
nir   = cal.window(600, 1720);                    % drop the opaque region

patworks.plot.spectra(cal, ColorBy="API", Exclude=[1720 1898]);
patworks.plot.spectra(d.role("test"), ColorBy="Instrument", Summary="mean");
```

The summary lists the axis range, the responses with units and the `Samples`
columns. The first plot colours each calibration spectrum by its API content
and shades the region where the tablets absorb nearly all light; the second
shows the mean ± 1 SD of the same 460 test tablets on each instrument, so the
instrument difference is visible before any model is fitted.

## Load a bundled study

`patworks.datasets.load(NAME)` returns one `SpectralData` per study. Splits
published with the data are in `Samples.Role`.

| Study | Contents | Sample columns |
| --- | --- | --- |
| `beer` | Vis/NIR, 400–2250 nm; original extract (% Plato). Role calibration (40), test (20) | `Role` |
| `tablets` | IDRC 2002 shootout, NIR transmission 600–1898 nm on two spectrometers; API (mg). Role calibration (195, instrument 1), test (460 per instrument), transfer (40 per instrument) | `Role`, `Instrument`, `Weight`, `Hardness` |
| `corn` | NIR on instruments m5, mp5 and mp6; moisture, oil, protein, starch (80 samples per instrument, no Role) | `Instrument` |
| `barley` | NIR 1100–2498 nm of milled barley. Role calibration (308, assayed) and unassayed (80, Y is NaN) | `Role`, `GrowthLocation` |
| `straw` | Vis-NIR of wheat and barley straw. Role calibration (909) and unassayed (203, Y is NaN) | `Role` |
| `glucose` | 728 bioreactor spectra (357–3085 cm⁻¹) of 37 batches in five sets; glucose (g/L) | `Batch`, `Set`, `NumReferences` |
| `iris` | 150 flowers, 4 measured features (cm); axis = feature number 1–4 | `Class` |

**Glucose: group by `Batch`, not by `Set`.** Each `SampleID` is the batch
code and a time stamp (`bio8018_20190227-125654`), with about one spectrum per
day. `Batch` holds that code in lower case and without a suffix (`bio8125 ny`
is batch `bio8125`). `Set` holds the label 1–5 stored with the data. It is not
a batch: in the file, sets 1 and 2 hold spectra of the same 22 batches, and
sets 3, 4 and 5 hold 4, 9 and 2 other batches. Leaving out set 1 or set 2
therefore tests batches the model has seen, and RMSECV is too low. Hold out
whole batches instead; the batches of sets 4 and 5 make a test set that shares
nothing with sets 1–3:

```matlab
d = patworks.datasets.load("glucose");
oldBatches = d.where("Set", [1 2 3]);     % 26 batches
newBatches = d.where("Set", [4 5]);       % 11 other batches
splits = patworks.modelSelection.makeSplits(oldBatches.NumSamples, ...
    Method="group", Groups=oldBatches.Samples.Batch, NumFolds=5);
```

**Glucose: 58 references are means of two.** The file stores 786 rows, but 58
spectra occur twice, identical to the last digit and under the same
`SampleID`. In 54 of these pairs the two references differ (median difference
over the 58 pairs 0.4 g/L, largest 7.9 g/L, four above 2 g/L), and nothing in
the file says which is right. `load` returns each spectrum once, at the place
of its first copy, with the mean of its two references. `Samples.NumReferences`
is 2 for these rows. `d.Info.AveragedReferences` lists, per averaged spectrum,
its `SampleID`, both references, their sets and their rows in the file:

```matlab
averaged = d.Info.AveragedReferences;
difference = abs(diff(averaged.References, 1, 2));
averaged(difference > 2, :)        % the pairs that disagree most
```

For 24 spectra one copy is in set 1 and the other in set 2. They keep the
lower number, so they are in set 1. (Batch `bio8164` then has no spectrum left
in set 2.) `patworks.datasets.loadStudy("glucose")` still returns all 786 rows
as stored, with the set number in `BatchID`.

**Tablets: the instrument-1 transfer rows repeat calibration rows.** The 40
instrument-1 `transfer` spectra are the same measurements as calibration
rows 156–195 (identical spectra, responses and `SampleID`). Selecting both
roles on instrument 1 (`d.where("Instrument", 1)`,
`d.role(["calibration", "transfer"])`) therefore holds 40 exact duplicates,
and random K-fold CV puts copies in training and test folds (optimistic
RMSECV). Use one role at a time, or drop the duplicates:

```matlab
d = patworks.datasets.load("tablets");
inst1 = d.where("Instrument", 1);
duplicate = inst1.Samples.Role == "transfer";   % copies of calibration rows 156-195
inst1 = inst1.rows(~duplicate);
```

or keep both and split by `SampleID` with group folds
(`makeSplits(n, Method="group", Groups=inst1.Samples.SampleID)`).

The fluorescence study `dorrit` is a three-way tensor: load it with
`patworks.datasets.loadStudy("dorrit")`, which returns a struct with `Tensor`,
`SampleMode` and `Axes`. `loadStudy` also returns the original struct of the
other studies (`X`, `y`, `XTest`, `yTest`, `XAxis`, ...). The iris axis is
the 1-based feature number (1–4; stored 0–3 before), so positions such as
`PeakNormalizer(Point=1)` mean the first feature.

`d.Provenance` holds the citation, source URL, authors and split description;
`d.Info` holds study notes, such as the tablets' reference uncertainty
(`d.Info.ReferenceUncertainty`, ± 1.3 mg). The coffee FTIR and fermentation
data have their own loaders (`loadCoffee`, `loadFermentationTrain`,
`loadFermentationTest`), which return tables or, with `Output="matrix"`,
matrices. `loadBjerringGranules(folder)` reads a granule NIR study that is not
bundled (the same vials at ambient and at controlled humidity) from MAT files
you already have.

## Wrap your own spectra

<!-- not run: template for your own data -->
```matlab
samples = table(batch, instrument, 'VariableNames', ["Batch", "Instrument"]);
d = patworks.SpectralData(X, Axis=wl, AxisName="Wavelength", AxisUnits="nm", ...
    Y=y, ResponseNames="API", ResponseUnits="mg", Samples=samples, ...
    SampleIDs=ids, Name="my study");
```

Every option except `X` is optional. `Axis` defaults to `1:p`, `SampleID` to
`1:n`, `ResponseNames` to `"y"` (or `"y1"`, `"y2"`, ...). `Samples` needs one
row per spectrum; a `Role` column enables `d.role(...)`. Add
`Info=struct('SignalLabel', "Reflectance")` to change the default y-axis label
("Absorbance") of spectral plots.

## Select rows and columns

| Method | What it keeps |
| --- | --- |
| `d.rows(index)` | Rows by logical mask or row numbers |
| `d.role(names)` | Rows whose `Samples.Role` is one of `names` (case-insensitive) |
| `d.where(column, value)` | Rows whose `Samples.(column)` equals `value`, or is in it |
| `d.window(low, high)` | Columns whose axis value lies in `[low, high]`, both ends included |
| `d.select(rows, columns)` | Both at once; `':'` keeps all |
| `d.withX(X2, axis2)` | Same samples and responses with new spectra (and a new axis when the width changes) |
| `d.withReferences(names)` | Rows whose responses `names` (default all) are finite |
| `d.response(names)` | The named responses (names or column numbers) with their units; same samples and spectra |
| `double(d)`, `d.X` | The plain matrix |

`role` and `where` chain: `d.role("test").where("Instrument", 2)`. An unknown
role or an empty window is an error that lists what is available.

Parentheses index rows and columns like `rows` and `select`: `d(1:10)`,
`d(mask)`, `d(end)`, `d(:, 1:50)`, `d(rows, cols)`; `d(3) = []` deletes a row
and `d(:, cols) = []` columns. Other assignments are an error (the object is a
value: build a new one with `withX`, `join` or `rows`). `d` is always one
object, so `numel(d)` and `size(d)` are 1: use `d.NumSamples` and
`d.NumVariables` for the data size.

`d.hasReference()` is the logical mask behind `withReferences`: `true` where
every response (or the named ones, `d.hasReference("API")`) is finite. Use it to
fit on the assayed samples and predict the rest:

<!-- not run: template for your own data -->
```matlab
assayed = d.withReferences("API");
model = fit(template, assayed);
predicted = predict(model, d(~d.hasReference("API")));
```

`PLS(MissingY="omit")` does the same inside `fit` (and inside every
`crossValidate` training fold): `fit(patworks.regression.PLS(MissingY="omit"), d)`
drops the unassayed rows and records their number in `NumOmittedRows`.
Missing values in the spectra themselves are handled by
`FittedImputer(Strategy="interpolate")` (channel gaps) or by scoring a
fitted PCA/PLS with `MissingX="tsr"`; see
[`MODELS.md`](MODELS.md#missing-values).

## Record curation decisions

A `patworks.Curation` is a record of what was left out of a data set and
why: excluded scans (each with a reason) and cut axis ranges. It is a
value, kept apart from the data: the original spectra are
never changed, `apply` gives the curated copy, and `generateCode` writes the
same decisions as script lines. The data window
([Apps](APPS.md#data)) hands one back, and a later window or script can
start from it.

```matlab
d = patworks.datasets.load("beer");
c = patworks.Curation();
c = excludeRange(c, 1880, 2250);                        % cut the noisy high-absorbance end
c = excludeSamples(c, d.SampleID(5), Reason="air spectrum");
curated = apply(c, d);                                  % 59 samples, the cut columns removed
c.ExcludedSamples                                       % SampleID, Occurrence and Reason
code = generateCode(c, "d", d)                          % script lines that give the same data
```

| Method | What it does |
| --- | --- |
| `excludeRange(c, low, high)` | Cut the axis values in `[low, high]` (both ends included, in axis units); overlapping or touching ranges merge |
| `includeRange(c, low, high)` | Take values in `[low, high]` back; a range can be split in two |
| `excludeSamples(c, ids, Occurrence=k, Reason=r)` | Exclude scans by `SampleID` (text or numbers); `Occurrence` says which scan of a replicated ID (default 1); one value for all IDs or one per ID; excluding again updates the reason |
| `excludeRows(c, d, rows, Reason=r)` | Exclude the scans in rows `rows` (numbers or a logical mask) of `d` |
| `includeSamples(c, ids, Occurrence=k)` | Take excluded scans back: every scan of `ids`, or only scan `k` (one that is not excluded is an error) |
| `apply(c, d)` | The curated `SpectralData`: `d.rows(...)` and `d.select(':', ...)`, so samples, responses and axis stay aligned |
| `generateCode(c, name, d)` | Lines that make `<name>Curated` from `name` with `rows` and `select` (or `window` when one stretch of `d`'s axis is kept); the excluded scans are a list `["S017" 2; "S043" 1]` with the reasons as comments (a plain list of IDs when each has one scan in `d`); running the lines gives a result identical (`isequal`) to `apply(c, d)` |

- Exclusion is per scan. Replicate scans of one specimen share a
  `SampleID` (`d.average` groups by it), so a scan is named by its
  `SampleID` (compared as text) and its `Occurrence`: 1 for the first row
  with that ID in `d`, 2 for the second, and so on. One bad scan (an air
  spectrum, a failed scan) goes and the other scans of the specimen stay;
  to leave the whole specimen out, exclude each of its scans
  (`excludeRows(c, d, d.SampleID == "S017")`). A sample with a unique
  `SampleID` simply has `Occurrence` 1.
- A `SampleID` that `d` does not have
  (`patworks:curation:UnknownSampleID`), an occurrence beyond its number of
  scans (`patworks:curation:UnknownScan`) and a result without samples or
  variables (`patworks:curation:EmptyResult`) are errors.
- Exclusion is a decision made before modelling: record why (an air
  spectrum, a failed scan, a known sampling error), not that a sample fits
  badly. Do not exclude samples by their prediction error.

## Combine, average and resample

<!-- not run: template for your own data -->
```matlab
both = [run1; run2];                              % same axis: stack the samples
both = [run1; run2.resample(run1)];               % different axis: interpolate run2 first
d = d.join(lab, Key="SampleID");                   % add lab results / batch records
specimens = d.average(By="SampleID");             % one mean spectrum per specimen
```

- **Stacking** (`[d1; d2]`, `vertcat`) needs identical axes (and the same axis
  units when both have units); otherwise it raises
  `patworks:data:AxisMismatch` and suggests `resample`. Responses are matched
  by name: a response only one dataset has is `NaN` for the other's rows, and
  units must agree (`patworks:data:UnitMismatch`). `Samples` columns are
  matched by name and missing ones are filled with missing values (`NaN`,
  `<missing>`, `<undefined>`, `NaT`, `''`; logical and integer columns become
  `NaN`-padded doubles). Sample IDs of different types become strings. `Name`
  is kept when all inputs share it; `Info`, `Provenance` and `ClassColumn`
  come from the first input. `[d1, d2]` is an error.
- **Joining** (`join(d, tbl, Key="SampleID")`) is a left join: every row of
  `d` stays, in order, and gains the columns of `tbl`; rows with no match get
  missing values. Repeated keys in `tbl` (`patworks:data:DuplicateKey`) and
  columns that `Samples` already has (`patworks:data:ColumnExists`) are
  errors. Text, categorical and numeric keys match by their text when the
  types differ.
- **Averaging** (`average(d, By=column, Statistic="mean")`) returns one row per
  distinct value of `Samples.(column)`, in the order of their first row. The
  spectra are averaged as they are; responses ignore `NaN` (a group whose
  references are all missing stays `NaN`). `Samples` keeps the first row of
  each group and gains `NumReplicates`, the number of rows averaged (summed
  again when you average an already averaged dataset). `Statistic="median"` is
  robust to one bad scan. Average replicates **before** splitting by
  response, and use `By="SampleID"` groups in cross-validation if you keep
  the replicates (`makeSplits(..., Method="group")`).
- **Resampling** (`resample(d, newAxis, Method="linear")`) interpolates each
  spectrum with `interp1` onto `newAxis` (or onto another `SpectralData`'s
  axis); `"pchip"` and `"spline"` are smoother. The data axis and the new axis
  may each be ascending or descending. New axis values outside the data axis
  raise `patworks:data:Extrapolation`; pass `Extrapolate=true` only when you
  are sure (a few points at the ends). Name and units are kept; units are
  not converted. Resample to an axis that is no finer than the coarser
  instrument and preprocess after resampling.

## Class labels

Classifiers read their labels from a column of `Samples`: `d.ClassColumn` if
set, otherwise a categorical or string column named `Class` (the iris study
and the coffee lesson have one). `d.classLabels()` returns them,
`d.hasClassLabels()` says whether there are any, and
`d.withClassColumn("Origin")` picks another column (numeric codes must be
named this way; they are never picked up automatically).

```matlab
d = patworks.datasets.load("iris");
model = fit(patworks.classification.PLSDA(NumComponents=3), d);   % labels: d.Samples.Class
patworks.plot.confusion(model, d);
```

`fit`, `fitTransform` and `score` of `PLSDA`, `SIMCA`, `SVMDA`, a
classification `MatlabEstimator` and pipelines ending in one use the class
column when no labels are passed; the numeric responses `d.Y` are never used
as labels (`patworks:data:NoClassLabels` when there is no class
column). See [Models](MODELS.md#classify-samples-pls-da-simca-svm-da).

## Display, tables and export

`disp(d)` (or `d` without a semicolon) prints a short summary: the size, the
axis range, each response with its units and range (and the number missing),
then each `Samples` column with its levels and counts or its range, marking
the class column. For example, for the tablets:

```text
  SpectralData "tablets": 1215 samples x 650 variables
    Axis:       Wavelength 600 to 1898 nm
    Responses:  API (mg): ...
    SampleID:   ... distinct, some repeated
    Role:       calibration (195), test (920), transfer (80)
    Instrument: 1 (...), 2 (...)
    ...
```

`d.toTable()` returns one table: the `Samples` columns, one column per
response (units in `VariableUnits`) and the spectra as the matrix column `X`;
`d.toTable(WideSpectra=true)` puts each axis value in its own column instead.
A response named like a `Samples` column gets a suffix (`Class_1`).

`d.export(file)` writes:

- `.csv`: one header row and one row per sample. Columns, in order:
  `SampleID`, the other `Samples` columns, one column per response (named by
  the response), then **one column per axis value, named by the value** (for
  example `SampleID,Role,API,600,602,...,1898`). Values are written with
  `writetable`; units, the axis name and `Info` are not stored, and a
  readback should treat the columns whose header is a number as the spectrum.
- `.mat`: the object itself in the variable `data`
  (`s = load(file); d = s.data;`), with everything kept.

## Use SpectralData with models and plots

```matlab
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=5, Scale=false)}), cal);   % y = cal.Y
yhat  = predict(model, test2);
snv   = patworks.preprocessing.SNV().fitTransform(cal);              % still SpectralData
```

- `fit`, `fitTransform`, `transform`, `predict` and `score` accept
  `SpectralData`. `y` defaults to `d.Y` (for classifiers: the class labels,
  see [Class labels](#class-labels)); the axis, its units and the sample IDs
  are passed to the steps as metadata, so fitted models remember the axis.
  Steps that take spectral positions (`RangeSelector`, `PeakNormalizer`,
  `BandNormalizer`, `ConstantBaseline`, `ReferenceBaseline`) read them on
  this axis, e.g. `RangeSelector(Start=1100, End=1700)` in nm; no `Axis=`
  option is needed. Pass `PositionUnits="index"` to give variable indices instead.
- `transform` returns `SpectralData` when the output columns still follow the
  spectral axis (scatter correction, smoothing, derivatives, baselines) or a
  subset of it (selectors). Projections (PCA, PLS scores) return a numeric
  matrix. `predict` returns numbers.
- `crossValidate`, `imputedCrossValidate`, the searches (`gridSearch`,
  `randomSearch`, `plsPathSearch`, `plsdaPathSearch`, `screenPLS`,
  `intervalPLSSearch`, `multiIntervalPLSSearch`), `nestedValidate`,
  `permutationTest`, `selectionStability` and `bootstrapPLS`/`bootstrapPCA`
  take `SpectralData` too: `crossValidate(pipe, cal, Splits=s)`. The
  responses default to `cal.Y`, the axis reaches every fold (axis-unit steps
  select the same region as in `fit(pipe, cal)`), and `SampleIDs` are sliced
  to each fold's rows. With a plain matrix and no axis, an axis-unit step
  whose position exceeds the number of variables raises
  `patworks:preprocessing:NoAxis` instead of clipping.
- Functions that take several blocks or non-spectral inputs keep their numeric
  contract: `MultiBlockRegressor`, `SplitConformalRegressor.fitCalibration`,
  `ResidualControlChart`, the DoE response surfaces, and the tensor models
  (`PARAFAC`, `Tucker`, `MultiwayPCA`). `NPLS` takes `SpectralData` only as an
  unfolded matrix with `FeatureShape` set.
- `d.metadata()` returns the struct (`XAxis`, `XAxisUnits`, `SampleIDs`) that
  functions with a `Metadata=` option expect, for code that works on
  `cal.X`. The cross-validation functions slice `SampleIDs` (and any column
  vector with one entry per row) to each fold's rows.
- Names of the axis: options and properties you set are called `Axis`,
  `AxisUnits` and `AxisLabel`, as on `SpectralData` (`RangeSelector(Axis=wl)`,
  `PLSInspector(..., Axis=wl)`, `iterativeTargetDetection(..., Axis=wl,
  AxisUnits="nm")`). The metadata struct that carries the axis between steps
  keeps its field names `Metadata.XAxis`, `Metadata.XAxisUnits` and
  `Metadata.XAxisFromData`; they are plumbing, not options. Until 0.20 the
  options were called `XAxis`, `XAxisUnits`, `XAxisLabel` (and `Wavelengths`
  in `DetectionPerformancePlot`); the old names still work and warn
  `patworks:deprecated:<Old>` once per session.
- Models that guard the feature axis at prediction (`CLS(Algorithm="iot")`,
  `SPORT`, `DomainInvariantPLS`, `BatchMonitor`) build that guard only from an
  axis or feature names you pass explicitly (`Metadata.XAxis`); fitted on a
  `SpectralData`, they still predict plain matrices of the same width.

## Import spectra from files

### Which reader?

| File | Reader | Returns | Notes |
| --- | --- | --- | --- |
| Galactic SPC (`.spc`, version 4B) | `readSPC(files)` | struct | subfiles become rows; `SortByTime` |
| Bruker OPUS (`.0`, `.1`, ..., `.opus`) | `readOPUS(files, Block="a")` | struct | one named block per file |
| JCAMP-DX 4.24/5.x (`.jdx`, `.dx`, `.jcamp`) | `[r, d] = readJCAMP(files)` | struct and `SpectralData` | AFFN and compressed (SQZ/DIF/DUP) tables, `XYPOINTS`, compound (LINK) files |
| Tidy table (`.csv`, `.xlsx`, or a MATLAB table) | `d = readTable(file)` | `SpectralData` | spectrum columns named by their axis value, `SampleID`, responses and sample columns |
| Plain numeric text matrix (`.csv`, `.tsv`, `.txt`) | `importSpectra(file)` | struct | every column numeric; names kept as `FeatureNames` |

`importSpectra(file)` picks the reader from the extension and returns the
struct; `[r, d] = importSpectra(file)` also returns the `SpectralData`.
For `.csv`, `.tsv`, `.txt` and Excel files the rule is: if at least one
column name is a number (an axis value such as `1100` or `1102.5`) the file
is a tidy table and goes to `readTable`; otherwise every column must be
numeric and the file is read as a plain matrix. `readtable` finds the header
row; a header made only of numbers can be mistaken for data, so use
`readTable` (or `Method="table"`), which always reads the first row as the
header, for files without a `SampleID` or other text column.

The binary readers return a struct; wrap it in `SpectralData` yourself so you
decide the axis name and the sample table:

<!-- not run: template for your own data -->
```matlab
r = patworks.io.readSPC(["run1.spc", "run2.spc"], SortByTime=true);
samples = table(r.SampleMetadata.File, r.SampleMetadata.Timestamp, ...
    'VariableNames', ["File", "Time"]);
d = patworks.SpectralData(r.X, Axis=r.Metadata.XAxis, AxisName=r.Metadata.AxisLabel, ...
    AxisUnits=r.Metadata.XAxisUnits, SampleIDs=r.Metadata.SampleIDs, Samples=samples);

opus = patworks.io.readOPUS(["s1.0", "s2.0"], Block="a");   % absorbance blocks
opus.Metadata.AvailableBlocks                                 % what each file holds
```

Each reader result has `X` (spectra by variables), `Metadata` (axis in
`XAxis`, its name in `AxisLabel`, units in `XAxisUnits` such as `"nm"` or
`"cm^-1"`, `SampleIDs`, header fields, the selected and
available blocks), `SampleMetadata` (one row per spectrum: file, subfile,
timestamps), `Rows`, `Columns`, `ExcludedVariables` (the columns that
`importSpectra` or `readMRSpectra` removed because of missing values, their default
`MissingVariables="exclude"`; always empty for `readSPC`, `readOPUS` and
`readJCAMP`), `Source` (engine, file,
size and SHA-256) and `Format`.

A tidy table has one row per sample: a `SampleID` column, any sample
columns (batch, day, instrument), the reference responses, and one column per
spectral variable whose header is the axis value. This is the CSV layout
SpectralData export writes. `readTable` puts the numeric-named columns in `X`
and their names in `Axis`, uses `SampleID` for the row identities and every
other column as sample metadata. Responses are not guessed: name them.

<!-- not run: template for your own data -->
```matlab
d = patworks.io.readTable("calibration.xlsx", ResponseColumns=["Moisture" "Fat"], ...
    AxisName="Wavelength", AxisUnits="nm", ResponseUnits=["%" "%"]);
cal = d.where("Batch", "lot1");
```

Options: `SpectraColumns` (names; default every numeric-named column),
`SampleIDColumn` (default `"SampleID"` when present; `""` for none),
`ResponseColumns`, `MetadataColumns` (default every remaining column),
`AxisName`, `AxisUnits`, `ResponseUnits`. A table already in MATLAB is read
the same way: `readTable(T)`.

JCAMP-DX files return the same struct as SPC and OPUS, and a ready
`SpectralData` as the second output:

<!-- not run: template for your own data -->
```matlab
[r, d] = patworks.io.readJCAMP(["sample1.jdx", "sample2.jdx"]);
d.AxisName, d.AxisUnits                       % e.g. "Wavenumber", "cm^-1"
r.SampleMetadata.Title                        % block titles, one per spectrum
```

MRSpectra Raman exports (`.mrspectra` float32 binaries with a `.json`
sidecar of the same name) are read by `readMRSpectra`; leading dimensions
(channel, repetition, ...) become columns of `R.SampleMetadata`:

<!-- not run: template for your own data -->
```matlab
r = patworks.io.readMRSpectra(["run1.mrspectra", "run2.mrspectra"]);
r.SampleMetadata(:, ["File" "RowInFile"])
```

For plain text matrices, `importSpectra("spectra.csv")` reads every numeric
column and keeps the column names in `Metadata.FeatureNames`; pass the
physical axis with `Metadata=struct('XAxis', wl, 'XAxisUnits', "nm")`.
`Method="jcamp"`, `"spc"`, `"opus"`, `"mrspectra"`, `"table"` or `"text"`
overrides the extension. For JCAMP-DX, SPC, OPUS and MRSpectra, `importSpectra` by default drops
variables that are not finite (`MissingVariables="exclude"`; `"error"` or
`"keep"`).

Then put a `FeatureSchema` first in the pipeline. It learns the axis and units
on fit and stops prediction on spectra with a different axis, order or unit,
instead of silently predicting on misaligned columns:

```matlab
template = patworks.Pipeline({patworks.io.FeatureSchema(), ...
    patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4, Scale=false)});
```

## Details

### What the readers never do

The readers use base MATLAB only and never open file dialogs or change the
path. Files stack only when their coordinates **and coordinate units** match
exactly: there is no interpolation, rounding, axis reversal or unit
conversion. `Metadata.XAxis` follows the stored direction, including
descending axes. Coordinates must be finite. Signal variables are neither
removed nor imputed by `readSPC`/`readOPUS`/`readJCAMP`; non-finite values are kept for
explicit handling. Every row keeps its absolute file name, row identity and a
stable sample ID. `Metadata.XAxisUnits` is the unit field `FeatureSchema`
reads (`AxisUnit` is the same value under its older name).

`MaxBytes` (default 1 GiB) limits the cumulative size of the **input files**,
checked before each file is read. It is not a memory limit: decoded doubles,
row metadata and the stacked matrix need more. Split large acquisitions into
batches. Header counts, offsets and data extents are checked before arrays are
decoded.

### SPC

- Supported: little-endian new-format version `4B`, single spectra and
  multiple subfiles, float32 and exponent-scaled signed int16/int32 signals.
  A common axis is generated from the header endpoints or read from the
  explicit float32 coordinate array. Sequential XYXY subfiles are accepted
  when every local axis is identical; otherwise `AxisMismatch`.
- Not supported: legacy `4D` and big-endian variants. The optional XYXY
  directory is not used to repair or reorder a non-sequential file.
- Fixed point: value = `integer * 2^(exponent - bits)`. Multifile data use the
  subfile exponent (zero is valid); single files use the main exponent. An
  effective exponent of −128 means float32. `TCGRAM` is a technique flag and
  does not change the decoder. Subfile order is kept.
- `SampleMetadata` keeps the subfile index, Z, next Z, W, noise, scan count
  and packed date. `FileTimestamp` is the main-header date (minute
  precision). `Timestamp` adds the subfile Z offset **only** when `ZUnitCode`
  is a time unit (seconds, minutes, hours, days, ms, µs, ns); `ZOffsetSeconds`
  records the conversion. Other Z units, invalid dates and non-finite offsets
  give `NaT` with a `TimestampStatus`; no time zone is inferred.
- `SortByTime=true` sorts rows by resolved time (ties keep input order,
  unresolved rows go last) and reorders `X`, `SampleMetadata` and
  `Metadata.SampleIDs` together; `Rows` maps each row back to the unsorted
  stack. `Metadata.SourceMetadata` keeps header order, subfile byte offsets and
  log text. Unknown unit codes and custom axis labels are kept as stored.

### OPUS

- The reader checks the OPUS signature and decodes the directory, block
  types, data-status parameters and general parameters. One-dimensional
  float32 (`DPF=1`) and signed int32 (`DPF=2`) data are scaled by `CSF`;
  `FXV` and `LXV` give a linear axis; `NPT` must fit in the block. Extra stored
  values beyond `NPT` are not spectral points (`TrailingPointCount`). Unknown
  point formats are rejected.
- Block names:

  | Names | Meaning |
  | --- | --- |
  | `a`, `t` | Absorbance, transmittance |
  | `r`, `logr`, `atr` | Reflectance, log reflectance, ATR |
  | `ph`, `ra`, `e`, `km` | Phase, Raman, emission, Kubelka-Munk |
  | `tr`, `pw`, `pas` | Trace, power, photoacoustic |
  | `arit`, `aria`, `match` | Arithmetic transmittance/absorbance, match |
  | `gcsc`, `gcig` | 1-D GC spectrum and interferogram |
  | `scsm`, `scrf` | Sample and reference single-channel spectra |
  | `igsm`, `igrf` | Sample and reference interferograms |
  | `sc`, `ig` | Single channel and interferogram without a sample/reference role |
  | `_2`, `_3`, ... | Repeated blocks of the same family |

- Within a family, original blocks come before modified ones (modification
  flag, bit 30), in directory order. Repeated data and status blocks pair by
  type and modification identity, then by order. Files without matching
  data-status blocks are rejected.
- `Block=""` (default) picks by priority: `gcsc`, `ra`, `pas`, `aria`, `a`,
  `logr`, `atr`, `r`, `e`, `arit`, `t`, `km`, `tr`, `pw`, `gcig`, `ig`, `ph`,
  `sc`, `match`; within the family the **last** eligible block wins, so a
  processed `a_2` is chosen over `a`. Use `Block="a"` for the first absorbance
  block. Automatic selection must resolve the same name in every file; mixing
  `a` and `t`, or `a` and `a_2`, raises `BlockMismatch`.
- `SingleChannel="any"` (default) allows sample or reference single-channel
  spectra and interferograms, so the last eligible block may be a reference;
  `"sample"` or `"reference"` restricts the role. A `Block` that conflicts with
  the filter raises `OPUSChannel`. The filter does not affect absorbance or
  transmittance.
- `Metadata.AvailableBlocks` lists the names in each file; `Metadata.Blocks`
  gives each block's parameters, directory index, status index, type and
  modification flag; `SourceMetadata` keeps the full directory and the decoded
  parameter records (`ParameterRecords` keeps the original three-character
  tags; others are made valid MATLAB names). Parameter text is Latin-1.
- Timestamps come from the selected block's `DAT`/`TIM`, falling back to the
  general parameters; day/month/year and ISO dates are decoded, others give
  `NaT`. The time is an **unzoned acquisition wall clock**; `DateRaw` and
  `TimeRaw` keep the original strings, including any GMT note.
- Series and compact files are rejected. Complex, derivative, multichannel and
  other auxiliary blocks cannot be selected; they are listed in
  `Metadata.UnsupportedBlocks` with a reason and do not hide an ordinary
  spectrum. With no supported data left the reader raises an error. This is
  not a complete implementation of every OPUS variant.

### JCAMP-DX

- Written from the IUPAC specification: McDonald & Wilks (1988) for
  version 4.24 and Lampen et al. (1999) for 5.x. Versions below 4 or from 6
  raise `JCAMPVersion`.
- Labels are compared without case, spaces, dashes, slashes and underscores
  (`##DATA TYPE=` equals `##DATATYPE=`); `$$` starts a comment.
- `##XYDATA=(X++(Y..Y))` is decoded in AFFN (free-format numbers, `?` for a
  missing value) and in the compressed ASDF forms: SQZ, DIF, DUP and PAC. In
  DIF form the first value of each line repeats the last value of the line
  before (the Y check); it is verified (`JCAMPYCheck`) and dropped. Y values
  are multiplied by `##YFACTOR=`, line X values by `##XFACTOR=`.
- The axis is `linspace(FIRSTX, LASTX, NPOINTS)`. The decoded count must equal
  `##NPOINTS=` (`JCAMPNPoints`); the X value that starts each line must match
  its point within one `XFACTOR` unit plus half a point spacing
  (`JCAMPFirstX`, `JCAMPLastX`, `JCAMPXCheck`).
- `##XYPOINTS=(XY..XY)` gives an explicit, possibly irregular axis; `NPOINTS`,
  `FIRSTX` and `LASTX` are checked when present.
- Compound (`##DATA TYPE=LINK`) files give one row per spectral block, in file
  order; nested blocks inherit the `##JCAMP-DX=` version. All blocks and files
  must share the axis and `##XUNITS=` (otherwise `AxisMismatch`: read them
  separately and resample with `patworks.adaptation.XAxisInterpolator`).
- `##PEAK TABLE=` and `##PEAK ASSIGNMENTS=` blocks are not spectra:
  `PeakTables="error"` (default) raises `JCAMPPeakTable`, `"skip"` ignores
  them. `NTUPLES` (NMR, MS) and other tables raise `JCAMPUnsupported`.
- `##XUNITS=1/CM` becomes `cm^-1` (axis "Wavenumber", or "Raman shift" for a
  Raman data type), `NANOMETERS` `nm`, `MICROMETERS` `um`; other units are
  kept as written. `##LONG DATE=` gives `SampleMetadata.Timestamp`; 4.24
  `##DATE=`/`##TIME=` are kept as text in `DateRaw`. Every label of each
  block is kept in `Metadata.SourceMetadata`.

### Validation of the readers

The readers were written from public format descriptions, without vendor
parser code. Tests build synthetic byte layouts (and hand-written JCAMP-DX
tables in every compression form) and check values, axes,
scaling, repeated blocks, role selection, timestamps, fingerprints and
malformed inputs; public OPUS and SPC example files were also decoded and
compared with an independent reader. This does not establish agreement with
every instrument firmware: check a few files from your own instrument against
its software.

## References

- Simonoff S / Galactic Industries (1997). *SPC.H* file format header
  (preserved in an SDK mirror).
  <https://raw.githubusercontent.com/colinbz/spc-sdk/master/SPC.H> — binary
  layout, single/multifile exponent rules, technique flags.
- Thermo Galactic (2001). *A Brief Guide to SPC File Format and Using GSPCIO.*
  <https://docs.c6h6.org/docs/assets/files/spc-3bb9ec9e4c158c5418bcfcc970be77f1.pdf>
  — block layout, coordinates, packed date. Some byte offsets shown there are
  inconsistent; PATworks follows the 512-byte layout of `SPC.H`.
- Duran J. brukeropus parser documentation:
  [parse](https://joshduran.github.io/brukeropus/brukeropus/file/parse.html),
  [constants](https://joshduran.github.io/brukeropus/brukeropus/file/constants.html),
  [data](https://joshduran.github.io/brukeropus/brukeropus/file/data.html) —
  directory fields, type tuples, `DPF`, series/compact boundaries, `NPT`.
- Spectral Cockpit. *opusreader2.*
  <https://spectral-cockpit.github.io/opusreader2/index.html> — block contents
  by instrument and header-directed extraction.
- McDonald RS, Wilks PA (1988). JCAMP-DX: a standard form for exchange of
  infrared spectra in computer readable form. *Applied Spectroscopy* 42,
  151–162 — labels, `XYDATA`, AFFN/ASDF compression, Y checks.
- Lampen P, Lambert J, Lancashire RJ, McDonald RS, McIntyre PS, Rutledge DN,
  Fröhlich T, Davies AN (1999). An extension to the JCAMP-DX standard file
  format, JCAMP-DX V.5.01. *Pure and Applied Chemistry* 71, 1549–1556 —
  version 5 labels, `LONG DATE`, compound files.
- Bundled study credits and terms:
  [PUBLIC_STUDIES_NOTICE](../third_party/PUBLIC_STUDIES_NOTICE.md).

## See also

- [Getting started](GETTING_STARTED.md), [Preprocessing](PREPROCESSING.md),
  [Plotting](PLOTTING.md).
- Learn lesson `exploreDatasets` ([examples/learn](../examples/learn/README.md)).
- Demos: `demoSpectralReaders` (generated JCAMP-DX, SPC and OPUS files),
  `demoHandoffExpansion` (feature schemas, import provenance),
  `demoResamplingMetadata` ([examples](../examples/README.md)).
