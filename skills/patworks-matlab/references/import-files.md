# Import spectra from files

Read files into a `patworks.SpectralData` (spectra, axis, reference values
and a `Samples` table in one object), which every PATworks function takes.

## A spreadsheet or CSV: one row per sample

`patworks.io.readTable` reads `.csv`, `.txt` and `.xlsx`. Columns whose
header is a number (`1100`, `1102`, ...) are the spectrum and give the axis;
a `SampleID` column identifies the rows; you name the reference columns;
every other column goes to `Samples`.

```matlab
% Make a small example file, then read it back.
wavelength = 1100:2:1298;
spectra    = 1 + 0.01 * randn(RandStream("twister", Seed=1), 12, 100);
example = patworks.SpectralData(spectra, Axis=wavelength, Y=linspace(8, 14, 12).', ...
    ResponseNames="Moisture", Samples=table(repelem(["A"; "B"; "C"], 4), VariableNames="Batch"));
file = fullfile(tempdir, "patworks-skill-example.csv");
export(example, file);          % header: SampleID,Batch,Moisture,1100,1102,...

data = patworks.io.readTable(file, ResponseColumns="Moisture", ...
    AxisName="Wavelength", AxisUnits="nm", ResponseUnits="%");
fprintf("%d samples, %d wavelengths\n", data.NumSamples, data.NumVariables);
lotA = data.where("Batch", "A");

spectraPlot = patworks.plot.spectra(data, ColorBy="Batch");   % or a response: ColorBy="Moisture"
spectraPlot.save("spectra.png");
delete(file);
```

Reference columns are never guessed: without `ResponseColumns`, `data.Y` is
empty and the values sit in `data.Samples`. Options: `ResponseColumns`,
`SampleIDColumn` (default `"SampleID"`), `AxisName`, `AxisUnits`,
`ResponseUnits`.

## Instrument files

| File | Call | Returns |
| --- | --- | --- |
| JCAMP-DX (`.jdx`, `.dx`) | `[raw, d] = patworks.io.readJCAMP(files)` | `d` is a `SpectralData` |
| Galactic SPC (`.spc`) | `raw = patworks.io.readSPC(files)` | struct; wrap as below |
| Bruker OPUS (`.0`, `.opus`) | `raw = patworks.io.readOPUS(files, Block="a")` | struct; wrap as below |
| Any of these | `[raw, d] = patworks.io.importSpectra(file)` | struct and `SpectralData` |

`files` is a string array; each spectrum becomes one row.

<!-- not run: needs your own files -->
```matlab
raw = patworks.io.readSPC(["run1.spc", "run2.spc"]);
d = patworks.SpectralData(raw.X, Axis=raw.Metadata.XAxis, ...
    AxisName=raw.Metadata.AxisLabel, AxisUnits=raw.Metadata.XAxisUnits, ...
    SampleIDs=raw.Metadata.SampleIDs);
```

## Add laboratory reference values from another file

The spectra file has no reference column, so read it **without**
`ResponseColumns` and `ResponseUnits` (units need a response). Join the lab
table by sample identifier, then make the joined column the response:

```matlab
spectraFile = fullfile(tempdir, "patworks-skill-spectra.csv");
export(patworks.SpectralData(spectra, Axis=wavelength), spectraFile);   % SampleID,1100,1102,...
lab = table([3; 1; 2; 7], [9.1; 8.2; 8.7; 11.4], VariableNames=["SampleID" "Moisture"]);
% In practice: lab = readtable("lab-results.xlsx");  any row order, not every sample

d = patworks.io.readTable(spectraFile, AxisName="Wavelength", AxisUnits="nm");
d = d.join(lab, Key="SampleID");                   % adds Moisture to d.Samples (NaN where missing)
d = patworks.SpectralData(d.X, Axis=d.Axis, AxisName=d.AxisName, AxisUnits=d.AxisUnits, ...
    Y=d.Samples.Moisture, ResponseNames="Moisture", ResponseUnits="%", Samples=d.Samples);
d = d.withReferences();                            % keep the assayed samples: here 4 of 12
delete(spectraFile);
```

## Combine

| Call | Does |
| --- | --- |
| `[d1; d2]` | stacks samples on the same axis |
| `d2.resample(d1)` | interpolates `d2` onto the axis of `d1` first |
| `d.average(By="SampleID")` | one mean spectrum per specimen |
| `export(d, "spectra.csv")` | writes the CSV layout that `readTable` reads |

## Mistakes to avoid

- Reading a file with `readmatrix` and passing the bare matrix on: wrap it
  ([data](data.md)) so the axis and units reach plots and models.
- Assuming the row order of spectra and lab results agrees. Join by
  `SampleID`.
- Stacking files measured on different axes without `resample`.
