# Plotting: one question, one figure
<!-- table names: patworks.plot -->

`patworks.plot` has one function per question. Each takes a
`patworks.SpectralData` (and a fitted model where needed), labels axes from
it and returns a plot object. Do not rebuild these
figures with `plot`, `xlabel` and `legend`.

## Plot spectra and save the figure

```matlab
data = patworks.datasets.load("tablets");
cal  = data.role("calibration");

rawPlot = patworks.plot.spectra(cal, ColorBy="API");   % colour by a response
rawPlot.save("raw-spectra.png");   % 300 dpi; .pdf and .svg are vector

byInstrument = patworks.plot.spectra(data.role("test"), ...
    ColorBy="Instrument", Summary="mean");   % mean +/- 1 SD per group
shaded = patworks.plot.spectra(cal, ColorBy="API", Exclude=[1720 1898], ...
    Title="Calibration tablets", Visible="off");   % shade a range; no window
```

`ColorBy` takes a response name (`"API"`), a `Samples` column
(`"Instrument"`), `"role"`, `"y"` (the first response) or a vector with one
value per spectrum.

## What every plot function returns

```matlab
rawPlot.Data(1:3, :)   % table of exactly what was drawn
rawPlot.Info   % struct of computed numbers (limits, metrics, counts)
rawPlot.Figure;   % the figure; rawPlot.Axes the axes
rawPlot.close();
```

Take numbers from `Data` and `Info`; do not recompute them. Every function
accepts `Title`, `Subtitle`, `Visible` (`"on"`/`"off"`) and `Parent` (an
axes to draw into).

## The functions that cover most tasks

`d` is a `SpectralData`, `model` a fitted model or pipeline; names start
with `patworks.plot.`.

| Shows | Call | Options |
| --- | --- | --- |
| The spectra | `spectra(d)` | `ColorBy`, `Summary="mean"`, `Exclude` |
| Each preprocessing step's effect | `preprocessing(model, d)` | `Steps`, `ColorBy` |
| Predicted against reference | `predicted(model, cal, test)` | `Names`, `Predictions` |
| Residuals (are errors random?) | `residuals(model, d)` | `Versus="reference"`, `Limits=true` |
| Unusual samples (T² against Q) | `outlierMap(model, d)` | `ColorBy`, `Confidence` |
| How samples group | `scores(model, d)` | `Components=[1 2]`, `ColorBy` |
| Each component's shape | `loadings(model, d)` | `Components=1:2` |
| Variance per component | `scree(model)` | |
| Wavelengths carrying the regression | `coefficients(model, d)` | `Exclude` |
| Which CV fold tests which sample | `splits(splits, d)` | `GroupBy` |

## Plots of a fitted model

```matlab
test  = data.role("test").where("Instrument", 1);
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=5)}), cal);

fitPlot = patworks.plot.predicted(model, cal, test);   % calibration and test together
metrics = fitPlot.Info.Metrics;   % one row per set: Set, N, RMSE, SEP, Bias, R2, Slope, ...
rmsep   = metrics.RMSE(2);   % row 1 calibration, row 2 test

stagePlots = patworks.plot.preprocessing(model, cal, ColorBy="API");
stagePlots(end).save("after-preprocessing.png");   % one plot per stage: index before saving
```

## Several plots in one figure

```matlab
combined = figure(Visible="off");
layout = tiledlayout(combined, 1, 2);
patworks.plot.scores(model, cal, ColorBy="API", Parent=nexttile(layout));
patworks.plot.loadings(model, cal, Components=1:2, Parent=nexttile(layout));
exportgraphics(combined, "scores-and-loadings.png", Resolution=300);
```

## Mistakes to avoid

- `.save` on the array from `patworks.plot.preprocessing`: pick one element.
- Only calibration points for a question about prediction: pass the test
  set to `predicted`.
- Recolouring by hand. In every PATworks figure blue circles are
  calibration, orange squares test, coral dashed lines statistical limits.
