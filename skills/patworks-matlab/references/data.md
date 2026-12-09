# Data: load, wrap and select spectra

Models, plots and reports all take a `patworks.SpectralData`: the spectra
`X` (samples in rows), the axis, the reference values `Y` and a table
`Samples` with one row per spectrum. Selecting rows or a range returns a new
`SpectralData` with everything still aligned. To read files, see
[import-files](import-files.md).

## Load a bundled study

```matlab
data = patworks.datasets.load("beer");
disp(data)                                 % size, axis range, responses with units, Samples columns
cal  = data.role("calibration");           % rows whose Samples.Role is "calibration"
test = data.role("test");
```

| Study | Contents | `Samples` columns |
| --- | --- | --- |
| `beer` | Vis-NIR 400-2250 nm, 60 beers; original extract (% Plato) | `Role`: calibration (40), test (20) |
| `tablets` | NIR 600-1898 nm, two instruments; `API` (mg) | `Role`: calibration (195), test (920), transfer (80); `Instrument` (1, 2), `Weight`, `Hardness` |
| `corn` | NIR, 80 samples on three instruments; four responses | `Instrument` ("m5", "mp5", "mp6") |
| `glucose` | 786 spectra from 5 bioreactor runs; glucose (g/L) | `Batch` (1 to 5) |
| `barley`, `straw` | NIR; some samples not assayed (`Y` is `NaN`) | `Role`: calibration, unassayed |
| `iris` | 150 flowers, 4 features; three classes | `Class` |

`data.role(...)` needs a `Role` column. For `corn`, `glucose` and `iris`,
make the split yourself ([validation](validation.md)).

## Read its parts

```matlab
X     = cal.X;                 % numeric matrix
y     = cal.Y;                 % one column per response
axis  = cal.Axis;              % 1-by-p axis values (here nm)
ids   = cal.SampleID;
info  = cal.Samples;           % table: SampleID, Role, ...
label = cal.ResponseNames(1) + " (" + cal.ResponseUnits(1) + ")";
n     = cal.NumSamples;        % also NumVariables, NumResponses
```

`size(cal)` and `numel(cal)` are 1 (it is one object); use `NumSamples`.

## Select samples and ranges

```matlab
tablets = patworks.datasets.load("tablets");
calibration = tablets.role("calibration");
instrument2 = tablets.role("test").where("Instrument", 2);     % any Samples column
firstTen    = calibration.rows(1:10);                          % row numbers or logical mask
nir         = calibration.window(600, 1700);                   % axis values 600 to 1700 nm
assayed     = tablets.withReferences();                        % rows whose Y is not NaN
```

## Wrap a matrix you already have

```matlab
wavelength = 1100:2:1298;
spectra    = 1 + 0.01 * randn(RandStream("twister", Seed=1), 12, 100);
moisture   = linspace(8, 14, 12).';
batch      = repelem(["A"; "B"; "C"], 4);

mine = patworks.SpectralData(spectra, Axis=wavelength, AxisName="Wavelength", ...
    AxisUnits="nm", Y=moisture, ResponseNames="Moisture", ResponseUnits="%", ...
    Samples=table(batch, VariableNames="Batch"), Name="my study");
```

Only the matrix is required, but give axis, names and units when you know
them: plots and reports print them. A `Role` column in `Samples` makes
`mine.role(...)` work.

## Keep one response of several

`corn` has four responses. Model one at a time:

```matlab
corn = patworks.datasets.load("corn").where("Instrument", "m5");
k = find(corn.ResponseNames == corn.ResponseNames(1));        % or == "the name you want"
oneResponse = patworks.SpectralData(corn.X, Axis=corn.Axis, AxisName=corn.AxisName, ...
    AxisUnits=corn.AxisUnits, Y=corn.Y(:, k), ResponseNames=corn.ResponseNames(k), ...
    ResponseUnits=corn.ResponseUnits(k), Samples=corn.Samples, Name="corn m5");
```

## Mistakes to avoid

- Passing `cal.X, cal.Y` where a function accepts `cal`: plots and reports
  then lose the axis, units and sample names.
- Choosing calibration or test rows by reference value or by model error.
  Select by what was known at measurement: role, batch, instrument.
- Pooling the `tablets` roles on instrument 1: its 40 `transfer` rows are
  copies of calibration rows.
- Fitting on `unassayed` rows of `barley` or `straw`; call
  `withReferences()` first.
