# Plotting: one question, one figure

`patworks.plot` has one short function per scientific question: "what do the
spectra look like?", "how many latent variables?", "which samples are
unusual?". Each function reads the axis, units, responses and sample table from
a `SpectralData` and the fitted model, draws one figure in the house style and
returns a `patworks.plot.Plot` whose `Data` table holds exactly the numbers
drawn. The rule that matters most: **plot what the model has not seen** —
pass the test set or out-of-fold predictions, not only the calibration data,
whenever the question is about prediction.

The [plot gallery](methods/plot-gallery.md) shows every function with the
runnable example from its help text.

These functions are for scripts and reports: each call draws one fixed
figure. To explore a PCA or PLS model, open it in the inspector with
`patworks.inspect(model, d)`: menus step through the components and put any
two diagnostics against each other, and a click on a sample marks it in every
view ([Diagnostics](DIAGNOSTICS.md#explore-interactively)).

## Which one do I use?

`d` is a `SpectralData`, `model` a fitted estimator or pipeline. Every
function also takes `Title`, `Subtitle`, `Parent` and `Visible`.

### Data and experimental design

| Question | Call | Main options |
| --- | --- | --- |
| What do the spectra look like? | `spectra(d)` | `ColorBy`, `Summary="mean"` (mean ± 1 SD per group), `Exclude`, `YLabel` |
| What does each preprocessing step do? | `preprocessing(pipe, d)` | `Steps` (0 = raw, *k* = after step *k*), `ColorBy`, `Exclude`; one figure per stage |
| Where along the spectrum does the response correlate with the signal? | `correlation(d)` | `Response`, `Exclude` |
| Where in the factor space were experiments run? | `designSpace(plan, surface)` | `Factors`, `Fixed`, `ResponseName`, `ResponseUnits`, `GridSize` |

### Latent-variable models

| Question | Call | Main options |
| --- | --- | --- |
| How do samples group along the components? | `scores(model, d)` | `Components`, `ColorBy`, `Ellipse`, `Confidence` (0.95) |
| What does each component look like spectrally? | `loadings(model, d)` | `Kind="loadings"`/`"weights"`, `Components`, `Exclude` |
| Where along the spectrum is each of many components active? | `loadingsHeatmap(model, d)` | `Kind`, `Components` (all, up to 10), `Normalize="component"` |
| Which variables make these samples different? | `biplot(model, d)` | `Components`, `Scaling="symmetric"`/`"scores"`/`"loadings"`, `ColorBy`, `MaxVariables` (30), `ShowArrows` |
| How much of each variable do two components explain? | `correlationLoadings(model, d)` | `Components`, `Highlight="outer"`, `ColorBy="explained"`, `ShowResponses` |
| How much X (and Y) variance does each component explain? | `scree(model)` | — |
| What is the regression vector along the axis? | `coefficients(model, d)` | `Response`, `Exclude` |
| Which variables does the PLS model rely on? | `importance(model, d)` | `Method="vip"`/`"sr"`, `Threshold`, `Exclude` |
| Is the X–Y relation along one LV linear and free of outliers? | `innerRelation(model, d)` | `Component`, `ColorBy`, `Response` (for a PLS1) |
| Which samples are neighbours (UMAP, t-SNE)? | `embedding(model, d)` | `ColorBy`, `Reference`, `Neighbors`, `Components` |
| What does each PARAFAC/Tucker component look like in one mode? | `multiwayLoadings(model, Mode=k)` | `Axis`, `AxisLabel`, `Components` |

#### Loadings: line, heatmap, biplot or correlation loadings?

| You want to see | Use | Reads |
| --- | --- | --- |
| The spectral shape of one to three components | `loadings` | Lines along the axis, in the preprocessed space; sizes depend on the variables' scale |
| Many components at once, where each is active and with which sign | `loadingsHeatmap` | Variables × components on an orange–white–blue scale centred at zero; `Normalize="component"` makes weak components readable |
| Samples and variables together: which variables push a sample group apart | `biplot` | Point · arrow ≈ the rank-2 approximation of the centred X; `Scaling="scores"` keeps sample distances, `"loadings"` keeps variable SDs and correlations (angles); for spectra only the `MaxVariables` largest loadings are drawn |
| How much of each variable two components explain, independent of its scale | `correlationLoadings` | r with each score; r1²+r2² = explained fraction; points outside the dashed sqrt(0.5) circle are more than half explained; PLS responses as orange diamonds |

`biplot` and `correlationLoadings` use equal aspect (both axes are coordinates
of the same factorisation, or both are correlations); `biplot` draws its arrows
multiplied by one factor (`Info.LoadingDisplayFactor`, shown in the subtitle) so
they span the score cloud. PLS and PLS-DA models use their X scores and X
loadings. `correlationLoadings` needs the calibration data, routed through a
pipeline's preprocessing, because the model does not store X.

### Prediction

| Question | Call | Main options |
| --- | --- | --- |
| How close are predictions to the reference? | `predicted(model, cal, test)` | `Metrics="full"`/`"compact"`/`"none"`, `Names`, `Predictions`, `Response` |
| Are the errors random, or do they depend on level, order or time? | `residuals(model, d)` | `Versus="predicted"`/`"reference"`/`"order"`/`"time"`, `Limits`, `ColorBy` |
| Does the method agree with the reference method? | `blandAltman(model, d)` | `ColorBy`, `Response` |
| How does the prediction evolve over time or batch; has it drifted? | `trajectory(model, d)` | `GroupBy`, `TimeColumn`, `Chart="ewma"`/`"cusum"`/`"shewhart"`, `ChartReference`, `Target` |

### Diagnostics

| Question | Call | Main options |
| --- | --- | --- |
| Which samples are unusual, and how? (the default outlier view) | `outlierMap(model, d)` | `Calibration`, `Confidence`, `QLimitMethod`, `ColorBy`, `NumLabels` |
| By how much does each sample exceed the T², Q or Cook's limit? | `distances(model, d)` | `Statistic="t2"`/`"q"`/`"cooks"`, `Calibration`, `Confidence`, `NumLabels` |
| Why is this sample unusual, and where in the spectrum? | `contributions(model, d, sample)` | `Row` (a row number instead of a SampleID), `Statistic="q"`/`"t2"`, `Calibration`, `Exclude` |

### Selection and validation

| Question | Call | Main options |
| --- | --- | --- |
| Which samples or batches are in which CV fold? | `splits(splits, d)` | `GroupBy` |
| Which samples does each CV design test together? | `cvSchemes(d, schemes)` | `GroupBy`, `NumFolds`, `Names`, `Groups`, `Labels` |
| How many latent variables? (RMSECV and RMSEC) | `cvCurve(search, cal)` | `Candidate` |
| Which preprocessing, and how many components? | `candidates(search, cal)` | `TopK`, `Labels`, `Compare` |
| How sensitive is the model to its hyperparameters? | `tuning(result, d)` | `Parameters`, `LogScale`, `Units` |
| Which screened pipeline predicts well without overfitting? | `screening(result)` | `ColorBy`, `Chosen`, `Units` |
| Which wavelength regions were selected? | `regions(selector, d)` | `Axis`, `YLabel` |
| Would other training samples select the same variables? | `stability(result, d)` | `Threshold`, `MeanSpectrum` |
| Is the model better than chance? | `permutation(result)` | `Alpha`, `StatisticLabel`, `NumBins` |
| Is model B really better than model A on the same samples? | `comparison(result)` | `View="errors"`/`"groups"`, `Level`, `Units` |

### How the model was built

| Question | Call | Main options |
| --- | --- | --- |
| What does each step of the fitted pipeline do, and with how many variables? | `pipeline(model, d)` | `ColorBy="response"`, `Summary="mean"`, `MaxSpectra`, `Orientation`, `Predictions` (RMSECV), `Thumbnails` |
| Which choices of a search (screenPLS, gridSearch, plsPathSearch) led to the chosen recipe? | `searchPath(result)` | `TopK`, `Chosen`, `MaxNodes`, `Units` |

`pipeline` draws one box per fitted step (nested pipelines inline, under a
bracket), arrows with the number of variables passed on and, under each box,
the spectra of `d` at that stage; `summary(model)` gives the same steps as a
table (name, non-default settings, variables in and out, what was learned).

### Uncertainty

| Question | Call | Main options |
| --- | --- | --- |
| Which variables matter beyond resampling noise? | `bootstrap(result, d)` | `Quantity="vip"`/`"coefficients"`/`"loadings"`/`"weights"`, `Bands`, `Threshold` |
| Are the prediction intervals honest and narrow enough? | `intervals(model, d)` | `Lower`, `Upper`, `Coverage`, `Response` |

### Calibration transfer

| Question | Call | Main options |
| --- | --- | --- |
| How do the same samples differ between two instruments, before and after transfer? | `transfer(primary, secondary, transferred)` | `View="difference"`/`"spectra"`, `Names`, `YLabel` |

### Classes

| Question | Call | Main options |
| --- | --- | --- |
| Which classes does the classifier confuse? | `confusion(model, d)` | `Truth`, `Classes` |
| Does a sample belong to class A, B, both or neither (Coomans plot)? | `classScores(model, d)` | `Classes`, `Truth`, `LogScale` |

### Explanation

| Question | Call | Main options |
| --- | --- | --- |
| Which variables or bands drive the predictions? | `shapley(result, d)` | `View="summary"`/`"sample"`, `Sample`, `Signed`, `Layout` |
| How does the prediction change as one input changes (PDP, ALE)? | `effects(results, d)` | `ICE`, `MaxICE`, `Centered`, `Rug` |

### Images and landscapes

| Question | Call | Main options |
| --- | --- | --- |
| Where in a two-way plane (EEM, residual landscape, hyperspectral map) is the signal? | `landscape(Z)` | `Sample`, `XAxis`, `YAxis`, `Diverging`, `Contours`, `Mask`, `ColorLimits` |

## Worked example

```matlab
d = patworks.datasets.load("tablets");
cal  = d.role("calibration");
test = d.role("test").where("Instrument", 1);
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=5)}), cal);

h = patworks.plot.predicted(model, cal, test);
h.Info.Metrics                       % N, RMSE, SEP, Bias, R2, Slope, Intercept, Syx,
                                     % RPDLabel, ReferenceSD and RPD (SD/RMSE) per set
head(h.Data)                         % Set, SampleID, Reference, Predicted, Residual
h.save(fullfile(tempdir, "predicted.png"));

m = patworks.plot.outlierMap(model, d.role(["calibration", "test"]), ColorBy="role");
m.Info.Quadrants                     % samples per quadrant
```

The predicted-versus-reference plot shows both sets against the grey dotted
1:1 line with a metrics card per set (RMSEC for calibration, RMSEP for test,
in mg). The outlier map places each tablet by Hotelling T² and Q with both
95 % limits; tablets in the upper-right quadrant are extreme and badly
modelled. Every number on either figure is in `h.Info` and `h.Data`.

## Read the standard output

Every function returns a `patworks.plot.Plot` (or, for `preprocessing`, one per
stage):

| Property | Content |
| --- | --- |
| `Figure`, `Axes` | The graphics handles |
| `Graphics` | Struct of named handles (`Lines`, `Points`, `Limits`, `Legend`, ...) |
| `Data` | Table of exactly what was drawn, one row per point, line, bar or cell |
| `Info` | Struct of computed values: limits, metrics, chosen LVs, counts |

Use `Data` and `Info` to report numbers or test a figure without reading
graphics objects. The help of each function (`help patworks.plot.outlierMap`)
lists its `Data` columns and `Info` fields.

## Put several plots in one figure

Each call draws one axes in a new figure. To combine plots, make the layout
yourself and pass `Parent=`:

```matlab
f = figure;
t = tiledlayout(f, 1, 2, TileSpacing="compact", Padding="compact");
patworks.plot.scores(model, cal, ColorBy="API", Parent=nexttile(t));
patworks.plot.loadings(model, cal, Components=1:2, Parent=nexttile(t));
```

With `Parent`, the function draws into that axes and leaves the figure alone;
`preprocessing` accepts `Parent` only with a single stage (`Steps=k`).

## Save and close

```matlab
h.save("figure.png");                    % 300 dpi raster
h.save("figure.png", Resolution=600);
h.save("figure.pdf");                    % vector (also .svg, .eps)
h.close();
```

The format follows the extension: PNG and JPG are raster (300 dpi by
default), PDF, SVG and EPS are vector. A plot drawn with `Parent=` saves only
its own axes. `close` closes the figure only if the plot created it.
`Visible="off"` draws without showing the window, for scripts and reports.

## Details

### The house look

- **Title** says what ("Scores"); **subtitle** says of what: model and data,
  e.g. the preprocessing, the number of LVs and the dataset name with *n*.
- **Axis labels** carry units: `Wavelength (nm)`, `API (mg)`,
  `LV1 (31.2 % X, 58.4 % Y)`.
- **Colour**: tab10 for groups, viridis for continuous values and images, and
  coral `#E15759` only for statistical limits and excluded regions.
  Calibration, test and validation are always blue circles, orange squares and
  green triangles. Signed maps (`landscape(..., Diverging=true)`) use an
  orange–white–blue map centred on zero.
- **Lines**: coral dashed for statistical limits, grey dotted for zero and 1:1
  lines. Selected regions are light blue bands (a selection is not a limit).
- **Metrics card**: transparent dark-grey text of at most four lines (five on
  the pipeline card with cross-validated predictions), placed in the corner
  with the fewest points, labels, limit lines and histogram bars; errors in
  response units. `predicted` shows
  `RMSE · SEP · Bias` and `R² · Slope · Syx` per set, or one line with
  `Metrics="compact"`; `Metrics="none"` hides it (the numbers stay in `Info`).
  A statistic that is not defined for a set reads "n/a" without a unit (SEP,
  R², slope and Syx of one sample, Syx of two, the slope of a constant
  reference; `NaN` in `Info`), and a bias that is zero up to rounding reads 0.
- **Legends** with more than one series, or when a limit is drawn; numbered
  groups carry the name of their column. Colorbars are labelled with name and
  units; data tips show the `SampleID` and the plotted values. A long subtitle
  or y label takes a second line.
- **Sizes**: spectral plots 10.8 × 4.8 in, square plots (scores, predicted)
  6.4 × 6.0 in, other plots 8.6 × 5.0 in. Light theme on every figure,
  whatever the desktop theme; `groot` defaults are never changed.

The full palette, typography and interaction rules shared with the
inspectors and HTML reports are in [Visual style](VISUAL_STYLE.md).

### Shared options

| Option | Meaning |
| --- | --- |
| `ColorBy` | A response name, a `Samples` column (e.g. `"Batch"`), `"role"`, `"y"` (first response) or a vector with one value per sample. Up to ten integer values or text are categories; other numbers are continuous. |
| `Exclude` | *N*-by-2 axis ranges to shade, e.g. `[1720 1898]` |
| `Calibration` | Data that set T² and Q limits; default the rows of `d` with Role `"calibration"`, else all of `d` |
| `Response` | Which response to plot, by column number or response name (default 1); `designSpace` takes the column only, since a response surface carries no names |
| `Title`, `Subtitle` | Override the automatic texts |
| `Parent` | Existing axes to draw into |
| `Visible` | `"on"` (default) or `"off"` |

### What the plots compute

- Rows without a reference value (NaN) are left out of `predicted`,
  `residuals`, `blandAltman`, `intervals`, `innerRelation` and `correlation`
  (for that response only; `correlation` is pairwise-complete per variable).
  The subtitle then says how many samples have a reference.
- A model that predicts fewer responses than `Response` raises
  `patworks:plot:ResponseMismatch`; predictions are never taken from another
  response. A table of predictions is matched to the responses by its
  variable names.
- Samples with a missing `ColorBy` value (NaN, `<missing>`, `<undefined>`,
  empty text) are drawn in light grey: a `"(missing)"` group with its own
  legend entry, or grey points and lines on a continuous scale, never the
  lowest colour. `Data.ColorMissing` flags them.
- `predicted`, `residuals`, `blandAltman` and `trajectory` also accept
  precomputed predictions (one row per sample) instead of a model, e.g.
  out-of-fold predictions from `crossValidate`. Name the set
  `"cross-validation"` to label its error RMSECV.
- T² limits use the F distribution in the form for new samples,
  A(n²−1)/(n(n−A))·F⁻¹(C; A, n−A) (`HotellingT2.PredictionLimit`); the `scores` ellipse
  is the same limit for the two plotted components, around the covariance
  of the calibration scores. Q limits use Jackson–Mudholkar by default;
  both are in the units of the model input, after preprocessing. Cook's
  distance applies to the calibration set of a regression model, with a 4/*n*
  screening line.
- `coefficients`, `loadings` and `contributions` of a pipeline are in the
  preprocessed space, on the axis the preprocessing leaves.
- `blandAltman` limits are bias ± 1.96 SD. `residuals(..., Limits=true)` draws
  bias ± 2 SD (both centred on the mean residual).
- `trajectory(..., GroupBy=, Chart=)` runs one control chart per group.
- `designSpace` returns two counts per run: `Data.Replicates`, the runs with the
  same setting of every factor, and `Data.RunsAtPoint`, the runs drawn as one
  marker (they can differ in a factor that is not plotted).
- `confusion` writes "<1 %" or ">99 %" for a share that only rounds to 0 or 100 %.
- With more than 350 samples a screen may not show one column per sample.
  `cvSchemes` then draws one lane per fold, and each column stands for a few
  samples (the subtitle says how many). `splits` keeps one column per sample; when
  training and test alternate too finely to see, its subtitle asks you to zoom in.
  `cvSchemes` does the same when there are too many folds for lanes (more than 20
  per design or 120 in all).
- Spectra are labelled with `Info.SignalLabel` or `Info.Signal` when the
  data have them, "Intensity" on a Raman axis, else "Signal".
- `scores` draws a 95 % confidence ellipse of the calibration scores;
  `importance` a VIP threshold of 1; `bootstrap` pointwise and simultaneous
  (studentised sup-t) bands.
- `embedding` maps (UMAP, t-SNE) show neighbourhoods only: distances between
  clusters and cluster sizes carry no meaning. `shapley` and `effects` describe
  the fitted model, not causal effects of the chemistry.

### Older plotting classes

The `patworks.plotting.*Plot` classes and the interactive inspectors
(`patworks.inspector.*`) remain and use the same style; `patworks.plot` wraps
them with defaults and the standard output. Use `patworks.plot` in new code
and the inspectors for interactive exploration.

These lower-level pieces are public for code that builds its own figures:

| Name | What it is |
| --- | --- |
| `BasePlot` | Base class of the plot classes: `show` draws in a new figure, `render` on existing axes |
| `SpectraPlot`, `FeatureSelectionPlot` | Spectra as lines; the second shades excluded variable regions (`patworks.plot.spectra`, `patworks.plot.regions`) |
| `DistancesPlot` | A distance per sample, or Q against T² (`patworks.plot.distances`, `outlierMap`) |
| `ScreeningRatioPlot` | Screened pipelines by RMSECV and RMSECV/RMSEC (`patworks.plot.screening`) |
| `plotCVSplits` | Training and test samples per split (`patworks.plot.splits`) |
| `SelectionLink` | Keeps the selected samples in step across interactive views; create it with `linkSelections` |
| `setupFigure` | A figure and axes in the house style, without changing graphics defaults |
| `getColorsFromLabels` | One tab10 color per sample, by group |
| `addConfidenceEllipse` | The 95 % normal-theory ellipse of 2-D points |
| `annotatePoints` | Text labels next to points |
| `calculateYLimForXLim` | Y limits that fit the curves inside an x range, for zooming |
| `isDisplayable` | True for objects with `show` and `render` |

`patworks.inspector.InspectorPlotConfig` sets the figure sizes the
inspectors open: `inspect(inspector, PlotConfig=patworks.inspector.InspectorPlotConfig(ScoresFigSize=[5 4]))`.

## See also

- [Visual style](VISUAL_STYLE.md), [Getting started](GETTING_STARTED.md),
  [Data](DATA.md), [Diagnostics](DIAGNOSTICS.md).
- Every Learn lesson ([examples/learn](../examples/learn/README.md)) uses
  `patworks.plot`; `exploreDatasets` and `beerPLSCalibration` are good first
  reads.
- Demos ([examples](../examples/README.md)): `tabletsChemometricWalkthrough`
  (most functions on one study), `demoPlotGallery`.
