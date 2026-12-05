# Design: `SpectralData` and the `patworks.plot` API

Status: **proposal** (December 2026). Owner review before implementation.

## Why

PATworks can do a great deal, but showing the science takes too much code.
The tablets walkthrough spends most of its ~920 lines assembling figures:
`tiledlayout`, construct a plot object, `.render(ax, Title=..., XLabel=...)`,
then decorate with `xregion`. Every call repeats the wavelength axis, units
and labels because the data carry none of them.

Two changes fix this:

1. **`patworks.SpectralData`** — spectra that know their axis, responses and
   sample metadata, accepted everywhere a numeric matrix is.
2. **`patworks.plot`** — one short function per scientific question, reading
   everything it can from the data and the fitted model, with one standard
   look and one standard output.

The numeric-matrix API stays. Anyone who prefers plain arrays (the chemotools
style) loses nothing.

---

## 1. `patworks.SpectralData`

A value class. The numeric matrix is stored untouched, so algorithms run at
the same speed as today.

| Property | Type | Meaning |
| --- | --- | --- |
| `X` | n×p `double` | Spectra, samples in rows |
| `Axis` | 1×p `double` | Spectral coordinate of each column |
| `AxisName` | string | e.g. `"Wavelength"` |
| `AxisUnits` | string | e.g. `"nm"`, `"cm^{-1}"` |
| `Y` | n×q `double` | Reference responses (may be empty) |
| `ResponseNames` | 1×q string | e.g. `"API (mg)"` |
| `ResponseUnits` | 1×q string | e.g. `"mg"` |
| `Samples` | n-row `table` | `SampleID`, plus any of `Role`, `Batch`, `Instrument`, `Class`, `Time`, ... |
| `Name` | string | Short dataset name, used in plot subtitles |
| `Provenance` | struct | Source, citation, licence (from `loadStudy`) |

`Samples.SampleID` always exists (defaults to `1..n`).

### Construction

```matlab
d = patworks.SpectralData(X, Axis=wl, AxisUnits="nm", Y=y, ResponseNames="API (mg)");
d = patworks.datasets.load("tablets");                 % returns SpectralData
s = patworks.datasets.loadStudy("tablets");            % old struct, unchanged
d = patworks.io.importSpectra(files);                  % returns SpectralData
```

### Subsetting — rows and columns stay aligned

```matlab
cal  = d.role("calibration");          % rows where Samples.Role == "calibration"
inst2 = d.where("Instrument", 2);      % rows by a Samples column
some = d.rows(d.Y > 200);              % logical or numeric row index
nir  = d.window(1100, 1700);           % columns by axis range (inclusive)
d2   = d.select(rows, columns);        % explicit
X    = double(d);                      % plain matrix
```

Study splits become a `Role` column (`"calibration"`, `"test"`,
`"transfer"`, ...). Multi-instrument studies get an `Instrument` column; the
tablets external test set appears once per instrument with the same
`SampleID`.

### Integration with estimators and pipelines

- `fit`, `fitTransform`, `transform`, `predict`, `score` accept `SpectralData`
  wherever they accept `X`. `y` defaults to `d.Y`; axis and feature names
  flow into the existing `Metadata` path, so `FeatureSchema` and fitted
  models remember the axis.
- `transform` of a `SpectralData` returns a `SpectralData` when the output
  columns still correspond to the input axis (scatter correction, smoothing,
  derivatives, baseline removal) or to a subset of it (selectors,
  `RangeSelector`). Projections (`PCA`, PLS `transform`) return a numeric
  score matrix, because their columns are not spectral.
- `predict` returns numbers, as now.
- Estimators whose fitting contract forbids responses (`SBC` noise
  calibration, `MCR`, `CLS` with fixed `PureSpectra`) ignore `d.Y`.
- `NPLS` accepts a `SpectralData` only as an unfolded matrix, i.e. when
  `FeatureShape` is set; tensor-only models (`PARAFAC`, `Tucker`,
  `MultiwayPCA`) take numeric arrays.
- Entry points whose `X` is not a single spectral block keep their numeric
  contract: `MultiBlockRegressor` (struct of blocks),
  `SplitConformalRegressor.fitCalibration` (four positional blocks),
  `ResidualControlChart` (residuals), `ResponseSurfaceModel` (design runs).

Multiway studies (`dorrit`) stay structs for now; a `TensorData` can follow
the same pattern later.

---

## 2. Output and visual standard

### One plot, one figure

Every function draws **one** axes in a new figure by default. `Parent=ax`
draws into existing axes, so tiled layouts remain possible but are always the
caller's choice.

### Standard return value

Every function returns a `patworks.plot.Plot` handle object:

| Field | Content |
| --- | --- |
| `Figure`, `Axes` | Graphics handles |
| `Graphics` | struct of named handles (`Lines`, `Points`, `Limits`, `Legend`, ...) |
| `Data` | `table` of exactly what was drawn (one row per point or line) |
| `Info` | struct of computed values (limits, metrics, selected LVs, ...) |

`Data` and `Info` make plots testable and reproducible: the numbers behind a
figure are always one property away. Methods: `save(h, file)` (PNG/PDF/SVG at
a consistent size and resolution) and `close(h)`.

### Look

The house style (`docs/VISUAL_STYLE.md`) applies, tightened:

- **Title** says *what* ("Scores", "Regression vector"). **Subtitle** says
  *of what*: model and data in one line, e.g. `PLS · 5 LV · SavGol+SNV+MC ·
  tablets (calibration, n = 195)`.
- **Axis labels** always carry units: `Wavelength (nm)`, `API (mg)`,
  `LV1 (31.2 % X, 58.4 % Y)`.
- **Colour:** tab10 for groups, viridis for continuous values, **coral
  `#E15759` only for limits and excluded regions**. Calibration/test/
  validation keep blue circles, orange squares, green triangles everywhere.
- **Limits and reference lines:** coral dashed for statistical limits, grey
  dotted for zero and 1:1 lines, never more than two limit lines per plot.
- **Metrics card**: transparent text (no box), slightly smaller, dark grey,
  placed in the emptiest corner so it never hides data; `Metrics="compact"`
  or `"none"` shrink or hide it (numbers stay in `Info`). At most four lines, three
  significant figures, errors in response units. Prediction plots use two
  lines per set: `RMSEP 1.84 mg · SEP 1.80 mg · Bias −0.03 mg` and
  `R² 0.962 · Slope 0.981 · Syx 1.71 mg` (from `predictionMetrics`).
- **Legends** only when there is more than one series; colorbars always
  labelled with name and units.
- **Data tips** show `SampleID`, the plotted values and any `ColorBy` value.
- **Sizes:** spectral plots 10.8×4.8 in, square plots (scores, actual vs
  predicted) 6.2×6.2 in with equal axes where units match.
- No chart junk: light grid, no 3-D, no gratuitous markers on spectra, no
  titles longer than one line.

### Shared options

| Option | Meaning |
| --- | --- |
| `ColorBy` | a response name, a `Samples` column name, `"role"`, or a vector |
| `Label` | `Samples` column for data tips and annotations (default `SampleID`) |
| `Highlight` | rows to emphasise (others drawn muted) |
| `Components` | which LVs/PCs |
| `Exclude` | axis ranges to shade, e.g. `[1720 1898]` |
| `Parent` | existing axes |
| `Title`, `Subtitle` | override the defaults |

---

## 3. Function list

All in `patworks.plot`; after `import patworks.plot.*` they read as a recipe.
`d` is `SpectralData`, `model` a fitted estimator or pipeline.

### Data and preprocessing

| Function | Question it answers |
| --- | --- |
| `spectra(d)` | What do the spectra look like? (`ColorBy`, `Exclude`, mean ± SD by group with `Summary="mean"`) |
| `preprocessing(pipeline, d)` | What does each step do? One figure per step by default; `Steps=` to choose. |
| `correlation(d)` | Where does the response correlate with the spectrum? r(axis) |
| `splits(splits, d)` | Which samples/batches are in which CV fold? |

### Latent-variable models

| Function | Question |
| --- | --- |
| `scores(model, d)` | How do samples group along the components? (95 % ellipse for PCA/PLS T²) |
| `loadings(model)` | What does each component look like spectrally? |
| `scree(model)` | How much X (and Y) variance does each component explain? |
| `cvCurve(search)` | How many LVs? RMSEC and RMSECV vs components, chosen LV marked |
| `coefficients(model)` | What is the regression vector along the axis? |
| `importance(model)` | VIP or selectivity ratio along the axis (`Method="vip"`/`"sr"`) |
| `innerRelation(model, d)` | X score vs Y score per LV |

### Prediction and residuals

| Function | Question |
| --- | --- |
| `predicted(model, cal, test)` | Actual vs predicted, 1:1 line, metrics card per set |
| `residuals(model, d)` | Residuals vs predicted (`Versus="reference"/"order"/"time"`) |
| `blandAltman(model, d)` | Agreement with the reference method: bias and 95 % limits |
| `trajectory(model, d)` | Prediction over time/batch with reference points; optional EWMA/CUSUM limits |
| `intervals(model, d)` | Prediction intervals vs reference (conformal or bootstrap) |

### Outliers and diagnostics

| Function | Question |
| --- | --- |
| `outlierMap(model, d)` | Score distance vs orthogonal distance with both limits — the default outlier view |
| `distances(model, d)` | Hotelling T², Q residuals and Cook's distance per sample (`Statistic=`) |
| `contributions(model, d, sample)` | Why is this sample unusual? Q or T² contribution per wavelength |

### Variable selection, screening, uncertainty

| Function | Question |
| --- | --- |
| `regions(selector, d)` | Which wavelength regions were selected, on top of the mean spectrum? |
| `screening(result)` | The screenPLS cloud: RMSECV vs RMSECV/RMSEC, Pareto front, chosen candidate |
| `bootstrap(result)` | Bootstrap bands for coefficients/VIP, with simultaneous sup-t bands |
| `comparison(result)` | Paired model comparison |

### Transfer, classification, design

| Function | Question |
| --- | --- |
| `transfer(primary, secondary)` | Paired spectra and their difference, before/after transfer |
| `confusion(model, d)` | Confusion matrix for PLS-DA/SIMCA |
| `classScores(model, d)` | Class-score / Coomans plot with class limits |
| `designSpace(design)` | DoE design points and response surface |
| `multiwayLoadings(model)` | PARAFAC/Tucker loadings per mode |

The existing classes in `patworks.plotting` remain the engine; `patworks.plot`
functions are thin, tested wrappers that choose defaults and standardise the
output. The interactive inspectors stay for exploratory work.

---

## 4. Plan

1. `SpectralData` with tests, estimator/pipeline integration and
   `patworks.datasets.load` (done for the base `Transformer`, `Pipeline` and
   `PLS`); then the remaining estimators and `importSpectra`. `loadStudy`
   keeps returning the struct so existing demos keep working until rewritten.
2. `patworks.plot.Plot` return object, shared option handling and the style
   tightening above.
3. The functions, in groups (data → latent variables → prediction →
   diagnostics → selection/uncertainty → transfer/classification/design),
   each with tests asserting on `Data`, `Info` and key graphics properties.
4. Rewrite `tabletsChemometricWalkthrough` on the new API as the reference
   example (target: ~300 lines, each section a decision, one or two calls and
   the interpretation), then the other demos and the Learn sheets.

Each step lands with its tests and is verified by CI before the next.
