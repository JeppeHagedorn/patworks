# Finding unusual and influential samples

Diagnostics answer three questions about a fitted PCA or PLS model: which
samples are unusual (far from the others inside the model, or poorly
described by it), which calibration samples change the regression when left
out, and where in the spectrum the difference lies. The rule that matters
most: **a flag is a question, not a verdict** — limits are screening lines
set on the calibration data, and no diagnostic in PATworks removes samples
or refits a model for you. Investigate the sample (acquisition, reference
value, a genuinely new process state) before you exclude it, and document
the reason.

## Which one do I use?

| Question | Use | Call |
| --- | --- | --- |
| Which samples are unusual, and how? | Outlier map: T² against Q, four quadrants | `patworks.plot.outlierMap(model, d)` |
| Which samples exceed a limit, by how much? | Bars of T², Q or Cook's distance per sample | `patworks.plot.distances(model, d, Statistic="q")` |
| Which calibration samples pull the regression? | Cook's distance | `patworks.plot.distances(model, cal, Statistic="cooks")` |
| Why is this sample unusual, and where in the spectrum? | Q or T² contributions per variable | `patworks.plot.contributions(model, d, sampleID)` |
| Is each LV a linear X–Y relation? | Inner relation, t against u | `patworks.plot.innerRelation(model, cal, Component=2)` |
| How do T² and Q change with the LV count? | Cumulative Q/T² paths | `patworks.diagnostics.latentDiagnostics(model, Xcal)` |
| Which samples predict badly whichever subset trains the model? | Monte Carlo CV outlier map | `patworks.outliers.mccvOutlierMap(template, X, y)` |
| Flag new samples in code | Detector objects | `patworks.outliers.QResiduals(model).fit(Xcal)` |
| Every per-sample statistic of a PLS, PCR, PLS-DA, robust or kernel PLS model in one table | Sample diagnostics | `patworks.diagnostics.sampleDiagnostics(model, d)` |
| Which of those columns a model has, and why not the others | Support query | `patworks.diagnostics.sampleDiagnosticsSupport(model)` |
| Explore linked views by clicking | Inspector | `patworks.inspect(model, d)` |
| Plot any two diagnostics against each other | Diagnostic scatter | `showDiagnostic(patworks.inspect(model, d))` |

## Worked example

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
template = patworks.Pipeline({patworks.preprocessing.SavGol(Window=11, PolyOrder=2), ...
    patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=4, Scale=false)});
model = fit(template, cal);

map = patworks.plot.outlierMap(model, d, ColorBy="role");      % calibration and test
map.Info.Quadrants
patworks.plot.distances(model, cal, Statistic="cooks");

test = map.Data(d.Samples.Role == "test", :);
[~, worst] = max(test.Q);
patworks.plot.contributions(model, d, test.SampleID(worst), Exclude=[1330 2250]);
patworks.plot.innerRelation(model, cal, Component=1);
```

The outlier map puts every sample at (T², Q) with both 95 % limits, set on
the calibration rows. Samples above the Q limit contain spectral structure
the model does not describe; samples right of the T² limit are extreme but
inside the model. The contribution plot shows, for the test beer with the
largest Q, which wavelengths carry that residual, against the mean
calibration contribution in grey.

## Find unusual samples

`outlierMap` divides samples into four quadrants (`H.Info.Quadrants` counts
them, `H.Data.Quadrant` labels each sample):

| Quadrant | T² | Q | Meaning |
| --- | --- | --- | --- |
| regular | below | below | Inside the calibration population |
| good leverage | above | below | Extreme but well modelled; often a valuable calibration sample at the edge of the range |
| orthogonal outlier | below | above | Contains variation the model lacks: new interferent, instrument fault, contamination |
| bad leverage | above | above | Extreme and badly modelled; check first |

`distances` shows the same statistics as bars per sample, labelled by
`SampleID`, which is easier to read for long series. For new samples, a Q
flag usually means "do not trust this prediction"; a T² flag means the
prediction is an extrapolation.

Pitfalls:

- Limits are computed from the calibration rows (`Role` "calibration", or
  `Calibration=` explicitly), never from the samples being judged.
- At 95 % about one calibration sample in twenty exceeds each limit by
  chance. A few flags in a large set are expected.
- Q and T² depend on the preprocessing and the LV count. Too few LVs push
  real signal into Q; too many make T² unstable.

## Find influential calibration samples

Cook's distance measures how much the fitted predictions change when one
calibration sample is left out. It combines the sample's residual and its
leverage, so a sample can be influential without being an outlier in
either.

```matlab
patworks.plot.distances(model, cal, Statistic="cooks");
detector = patworks.outliers.CooksDistance(model).fit(cal.X, cal.Y);
flags = detector.predict(cal.X, cal.Y);       % -1 above the line, 1 below, NaN undefined
```

The coral `4/N` line is a screening heuristic, not a confidence limit or a
removal rule. Cook's distance is defined for the calibration set the model
was fitted on only (native MLR, PCR, continuous PLS, or a pipeline ending in
one).

- `Method="conditional"` (default) is the classical formula. It is exact for
  MLR. For PCR/PLS it keeps the fitted latent basis and preprocessing fixed:
  it does **not** measure the change from relearning the LVs without the
  sample.
- `Method="refit"` refits the model without each sample and compares
  predictions over the calibration rows (Cook-style prediction influence,
  normalised by the full model's design rank and residual MSE). It runs in
  parallel when available; `NJobs=1` runs it serially. Row-aligned training
  data belong in `SampleMetadata` so that each deletion removes them too. With
  `fit(cooks, d)` on a `SpectralData` the SampleIDs go along by themselves.

Undefined cases (zero residual variance, unit leverage, too few residual
degrees of freedom) are NaN, not zero.

## Explain an unusual sample

```matlab
id = d.SampleID(12);                                         % row 12's SampleID
patworks.plot.contributions(model, d, id, Statistic="q");    % by SampleID
patworks.plot.contributions(model, d, Row=12);               % by row number
```

Each variable's contribution is its share of the sample's Q (squared
residual) or T² (squared normalised score amplitude); they sum to the
sample's total. The grey line is the mean calibration contribution. A
narrow peak points to a specific band (an interferent, a water band); a
broad offset points to baseline or scatter that the preprocessing did not
remove. Contributions are in model-input units on the axis left by
preprocessing (after a `RangeSelector`, only the kept window). After a
PCA-type step there is no wavelength axis, and contributions are per model
input.

`patworks.diagnostics.modelContributions(model, X)` returns the signed
amplitudes (`QAmplitude`, `T2Amplitude`) and their squares. Square signed
amplitudes before summing. The T² split across variables uses the
orthonormal polar factor of the loadings: it is one well-defined allocation,
not a unique physical attribution.

A fitted `SIMCA` has one PCA per class: `modelContributions(simca, X,
Class="versicolor")` splits Q and T² of that class model (in its centred,
and with `Scale=true` autoscaled, units), so the row sums are the
`QResiduals` and `HotellingT2` columns of that class in
`diagnostics(simca, X)`. `Class=` is required for SIMCA and refused for
other models.

## Check the inner relations

```matlab
for a = 1:4
    patworks.plot.innerRelation(model, cal, Component=a);
end
```

For each LV, the plot draws the X score `t` against the response score `u`
of every sample, with a least-squares line. Early components should show a
tight, linear relation. Curvature suggests a nonlinear response; isolated
points pulling the line are influential samples; a late component with a
weak or test-set-breaking relation is fitting noise (compare
`patworks.plot.innerRelation(model, d.role("test"), Component=a)`).

The default deflated response scores make the calibration slope close to 1
by construction, so a slope near 1 is not evidence of good prediction; read
the scatter. `H.Info` holds the slope, intercept and R² of the drawn line,
which is fitted to the data you pass. These are descriptive, not
cross-validated metrics. Observed responses are required; predicted
responses are not a substitute. PCA and PLS-DA have no inner relations.

## Follow Q and T² over the LV count

```matlab
paths = patworks.diagnostics.latentDiagnostics(model, cal.X, XTest=d.role("test").X);
paths.Calibration.Q     % samples × component count
```

`latentDiagnostics` returns cumulative Q, T² and `T2Increment` for every
prefix of the fitted components, for calibration, test and validation
sets, without refitting. A sample whose Q stays high as LVs are added has
variation that no component captures. Supported for native PCA, PCR, PLS,
RobustPCA and RobustPLS and pipelines ending in them. Its limits are
descriptive percentiles of the calibration distances (`Confidence` sets the
percentile), not F or Jackson-Mudholkar limits. Its Q is the residual of
each component prefix of the model; for a robust model with an
`OrthogonalSpan` (see [MODELS.md](MODELS.md)) the robust OD of
`diagnostics` and `sampleDiagnostics` is instead the distance to that span,
equal in exact arithmetic to the full-count residual.

## Diagnostic numbers without a GUI

The numbers behind the plots and the inspector live in `patworks.diagnostics`.
`patworks.outliers` holds fitted detector objects with limits that flag
samples (`fit`/`predict`); `patworks.diagnostics` holds functions that return
diagnostic numbers for a fitted model.
These functions open no figure or window, so they run in scripts, batch jobs
and reports, and give the same values as the interactive views:

| Function | Returns |
| --- | --- |
| `latentDiagnostics(model, Xcal)` | Cumulative Q and T² for 1, 2, ..., A components, with calibration percentile limits |
| `modelContributions(model, X)` | Q and T² contributions of every sample and variable |
| `plsInnerRelations(model, X, Y)` | X scores t and response scores u for each PLS LV |
| `regressionInfluence(model, Xcal, Ycal)` | Cook's distance, leverage and residuals for every LV count |
| `sampleDiagnostics(model, d)` | One table row per sample: reference, prediction, leverage, studentized residual, T², Q, Cook's distance, the same scaled by their limits, and the triage archetype |
| `sampleDiagnosticsSupport(model)` | Whether `sampleDiagnostics` accepts a model, which columns it fills and why the others are empty, without computing anything |
| `summarizeWorkflow(model, Xcal, Ycal)` | A struct and JSON summary: steps, metrics, outlier triage, warnings |

They used to be in `patworks.inspector`; the old names
(`patworks.inspector.latentDiagnostics`, ...) still work and return the same
result.

### One table per sample

`sampleDiagnostics` takes a fitted PLS, PCR, PLS-DA, robust PLS or kernel
PLS model (alone or at the end of a `Pipeline` of deterministic
preprocessing) and the whole data set, and returns one row per row of the
data, in its order, with `Row`, `SampleID`, `Occurrence` (which scan with
that ID, as `patworks.Curation` counts it) and `Cohort` first, so a row can be
excluded with `Curation.excludeSamples(..., Occurrence=...)`. The training
rows (by default those with `Role` "calibration") are the samples the model
was fitted on: they alone set the T² and Q limits, the centring and the
residual variance. Every other row is projected into the fitted model as a
new sample: its leverage is the hat value against the calibration scores,
its studentized residual has the prediction form, and it has no Cook's
distance (`NaN`: a row outside the fit has no deletion influence).

```matlab
d = patworks.datasets.load("beer");
model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
[T, limits] = patworks.diagnostics.sampleDiagnostics(model, d);
T = sortrows(T, "ReducedQ", "descend");
disp(T(1:5, ["Row" "SampleID" "Cohort" "Leverage" "StudentizedResidual" "ReducedT2" "ReducedQ" "NormalizedCooksD"]))
```

The numbers are those of the outlier triage plot
(`patworks.plotting.OutlierTriagePlot`) and of `summarizeWorkflow`. Cook's
distance uses `Method="conditional"` (the fitted LVs held fixed) unless you
ask for `Method="refit"`.

**T²** divides each score by its variance on an N−1 divisor, for every
model. Training rows are compared with the limit of a calibration row,
(N−1)²/N·Beta⁻¹(C; A/2, (N−A−1)/2), and other rows with the limit of a new
row, A(N²−1)/(N(N−A))·F⁻¹(C; A, N−A) (Tracy, Young & Mason 1992); the
second output holds both (`T2CalibrationLimit`, `T2PredictionLimit`) and
`ReducedT2` divides each row by the limit of its cohort, so it is comparable
across models. Tracy, Young & Mason derived both limits for T² of a fixed
set of variables under multivariate normality, where they are exact; for
latent scores fitted on the same rows (PCA or PLS with A < P, directions
chosen from the calibration data and, for PLS, from y) they are the
standard approximation, and the false-alarm rate of new rows can differ
from 1 − C. These are `HotellingT2`'s `CalibrationLimit` and
`PredictionLimit`, and its T² values: one definition for every tool (see
[Which limit each tool uses](#which-limit-each-tool-uses)).

**The triage archetype** of a training row flags a reference value as
"influential-assay-suspect" when Cook's distance is above 4/N and the
studentized residual above 2; a new row has no Cook's distance, so its
prediction-form studentized residual above 2 is the signal (leverage enters
through √(1+h)).

**The studentized residual** counts the intercept as a parameter: with the
residual variance of the training rows, s² = SSE/(N−A−1), and the leverage
h = 1/N + (t−t̄)(Tc'Tc)⁻¹(t−t̄)' from the centred calibration scores, a
training row gets e/(s√(1−h)) (the internally studentized residual, Cook &
Weisberg 1982) and any other row e/(s√(1+h)) (the prediction-error form,
finite however far the sample lies). For PLS the values are those of
`patworks.outliers.StudentizedResiduals` fitted on the training rows, as in
`PLSInspector`; PCR and kernel PLS use the same formula.

### Which models, which columns

Not every statistic is defined for every model. A column a model does not
define is `NaN` in every row, and `sampleDiagnosticsSupport` says why, before
you call `sampleDiagnostics`:

```matlab
S = patworks.diagnostics.sampleDiagnosticsSupport(patworks.classification.PLSDA());
S.Supported      % true
S.Available      % columns with numbers
S.Unavailable    % table: Column, Reason
S.TrainingOnly   % table: columns with numbers for training rows only
```

It returns `Supported`, `ModelKind`, `Estimator`, `Reason` (the message of
`patworks:diagnostics:UnsupportedModel` when not supported), `Columns`,
`Available`, `Unavailable`, `TrainingOnly` (for PLS and PCR, Cook's
distance), `Limits` (the fields of the second output) and `References`. It
needs no fitted model and never raises an error. The data can still be
refused: spectra with `NaN` or `Inf` raise `patworks:diagnostics:MissingValues`
(also for a model fitted with `MissingX="em"`), and training rows that are
not the model's calibration samples
`patworks:diagnostics:InfluenceCalibrationOnly`.

A PLS that extracted fewer stable components than `NumComponents` (a
rank-deficient X, for example SNV on three variables with three
components) is still diagnosed, on its stable components only:
`limits.StableComponents` gives their number (equal to `NumComponents`
otherwise), and T² sums those scores, its two limits are the limits
for that many components, and the leverage, studentized residual and Cook's
distance are those of the informative design `[1 T(:,1:StableComponents)]`
(the later scores are exactly zero).

| Model | T², Q | Leverage | Residual | Studentized | Cook's distance | Extra columns |
| --- | --- | --- | --- | --- | --- | --- |
| `PLS` | Hotelling T² with the calibration and new-row limits; Q with the Jackson–Mudholkar limit | hat value of [1 T] | y | yes | Cook (1977), training rows | |
| `PCR` (`FitIntercept=true`) | those of its PCA part, as `HotellingT2` and `QResiduals` on a PCA | hat value of [1 T] | y | yes | Cook (1977), training rows | |
| `PLSDA` | as PLS (PLS2 on class indicators) | hat value of [1 T] | class indicator of class `Response` (0/1) minus its fitted value | — | — | `Class`, `PredictedClass` |
| `RobustPLS` | squared robust score and orthogonal distances, limits their squared cutoffs | — | y | — (see `StandardizedResidual`) | — | `ScoreDistance`, `OrthogonalDistance`, `StandardizedResidual` |
| `KernelPLS` | — | exact, in feature space | y | yes | — | |

- **PCR** regresses y on the scores of a PCA of the spectra, so T² and Q are
  the PCA's and the regression statistics are those of least squares on
  [1 T] (`regressionInfluence`). Without an intercept the scores are not
  centred and T² is undefined, so `FitIntercept=false` is not supported.
- **PLS-DA** is PLS2 on 0/1 class indicators (Barker & Rayens 2003). T², Q
  and leverage come from its latent space. Give the class with `Response=`
  (an index into `model.Classes`): `Reference` is that class's indicator
  (`NaN` for a missing or unknown label), `Predicted` its fitted value and
  `Residual` the per-class score residual. A 0/1 response has no Gaussian
  error model, so there is no studentized residual, and no published Cook's
  distance applies to the nearest-centroid classifier, so `CooksDistance`
  is `NaN`. Labels come from the data's class column, or `Labels=` for a
  matrix.
- **RobustPLS** (RSIMPLS) reports the diagnostics of Hubert & Vanden Branden
  (2003, section 5): the robust score distance with cutoff √χ²⁻¹(C; A), the
  orthogonal distance with cutoff (m + s·z_C)^(3/2) from the univariate MCD
  of OD^(2/3) of the training rows, and the residual over the robust
  residual SD with cutoff √χ²⁻¹(C; 1). `T2` and `Q` hold the squared distances,
  so `ReducedT2` and `ReducedQ` exceed 1 exactly where the distances exceed
  their cutoffs. `Archetype` follows the robust outlier maps: "vertical-outlier"
  (large standardized residual, regular score distance), "bad-leverage"
  (both large), "good-leverage" (large score distance, regular residual),
  "spectral-residual" (large orthogonal distance, regular residual) or
  "inlier". `Confidence` (0.95 by default) sets the cutoffs; at the
  model's own `Confidence` they equal its `ScoreCutoff` and
  `OrthogonalCutoff`. When the model has an `OrthogonalSpan` (the rows
  that define it have rank A) the orthogonal distance is the distance to
  that span, as RobustPLS reports it. An orthogonal distance at most its
  row's rounding level (see the robust models in [MODELS.md](MODELS.md)) is
  0, for training and new rows alike, as
  RobustPLS counts it (`InlierMask`, `diagnostics`). So a
  training row is a "spectral-residual" exactly where `InlierMask` flags
  its OD. With X of rank A every training OD is 0 and so is
  `OrthogonalCutoff`; `QCritical` is then `realmin`, so `ReducedQ` is 0 for
  rows in the model's span and above 1 for any row off it.
  Leverage, the studentized residual and Cook's
  distance are least-squares statistics and are left out.
- **KernelPLS** fits Ŷ = TT'Y with orthonormal, centred scores (Rosipal &
  Trejo 2001), so its hat matrix is exactly 11'/N + T(T'T)⁻¹T' in feature
  space: the leverage and studentized residual are exact. T², Q (no limit
  that is exact in feature space) and Cook's distance are not reported, and
  `Archetype` is "not-assessed".

Any other model (MLR, PCA, HuberPLS, LocallyWeightedPLS, SIMCA, non-latent
models) raises `patworks:diagnostics:UnsupportedModel` with the reason. For
MLR use `regressionInfluence` (leverage and Cook's distance), for PCA the
`HotellingT2` and `QResiduals` detectors.

## Flag samples in code

The detectors in `patworks.outliers` wrap a fitted model, set their limit on
calibration data and return `1` (inlier) or `-1` (outlier) from `predict`:

| Detector | Statistic and limit |
| --- | --- |
| `HotellingT2(model, Confidence=0.95)` | T² on N−1 score variances; `predict` compares with the new-row F limit (`PredictionLimit`), `predict(..., Cohort="calibration")` with the calibration Beta limit (`CalibrationLimit`) |
| `QResiduals(model, Method="jackson-mudholkar")` | Q with a Jackson-Mudholkar, scaled chi-square or empirical `"percentile"` limit |
| `DModX(model)` | Normalised residual SD (distance to model) with an F limit; pooled over the rows passed to `fit`; calibration rows get the SIMCA workset factor sqrt(N/(N−A−A0)) (`fitPredict`, `fitPredictResiduals`, or `Workset=true`) |
| `Leverage`, `StudentizedResiduals` | Regression leverage and studentized y-residuals from the calibration s² = SSE/(n−A−1) and h = 1/n + centred score leverage: e/(s√(1−h)) for calibration rows, e/(s√(1+h)) for new samples |
| `CooksDistance(model)` | Cook's distance, `4/N` default line |
| `mccvOutlierMap(template, X, y)` | Mean and SD of out-of-sample absolute error over Monte Carlo splits: inlier, y-error suspect, leverage-sensitive, joint outlier |
| `OneClassSVM(Nu=0.05)` | No model needed: a kernel boundary around the calibration data (one-class SVM) that leaves about a fraction `Nu` outside; for several clusters or curved structure, ideally on PCA scores ([Models](MODELS.md#support-vector-machines)) |
| `scoreEllipse(model.XScores, Components=[1 2], Points=T)` | Not a detector: the 95 % Hotelling T² ellipse of two score components (the limit, centre, covariance, boundary curve and which rows of `T` lie outside), as `patworks.plot.scores` draws it |

**Calibration rows and DModX.** A sample the model was fitted on has a
residual that the fit has already shrunk, so its DModX is smaller than a
new sample's: without correction the mean squared DModX of the calibration
rows is (N−A−A0)/N, about 0.8 for N = 20, A = 3. SIMCA multiplies the
values of these (workset) rows by sqrt(N/(N−A−A0)), so a typical
calibration sample has DModX about 1 (Eriksson et al., *Multi- and
Megavariate Data Analysis*, 2006). `fitPredict(detector, XCAL)` and
`fitPredictResiduals` apply the factor because the rows they score are the
calibration rows. `predictResiduals`, `predict` and `scoreSamples` cannot
tell a calibration row from a new one (a detector stores no copy of the
spectra, and an identical new spectrum is still new), so they score new
samples unless you pass `Workset=true`. Up to 0.20 no row was corrected.

**Studentized residuals.** PLS centres X and y, so its fit spends one
degree of freedom on the intercept. `StudentizedResiduals` takes s² =
SSE/(n−A−1) and the centred score Gram matrix Tc'Tc from the calibration
rows passed to `fit`, and uses h = 1/n + (t − t̄)(Tc'Tc)⁻¹(t − t̄)'.
Calibration rows get the internally studentized residual e/(s·√(1−h))
(Cook and Weisberg 1982): `fitPredict`, `fitPredictResiduals`, or
`predictResiduals(..., Workset=true)`. Other samples get e/(s·√(1+h)), the
error over its prediction SD as in the OLS prediction interval; it stays
finite for a sample far from the calibration, so such a sample with a large
error is flagged. As with DModX, rows are not recognised by content. For
PLS the scores depend on y, so s is still somewhat optimistic. Up to 0.20
each batch used its own SD and uncentred T'T without 1/n. The PLS
inspector's regression views keep that earlier convention for now.

`mccvOutlierMap` refits the template on many random training subsets (or
whole `Groups`), so it finds samples whose prediction is poor whichever
samples the model learns from. Plot it with
`patworks.plotting.plotMCCVOutliers`.

## Explore interactively

The `patworks.plot` functions draw one fixed figure from their arguments, for
scripts and reports. To explore, open the model in its inspector instead:

```matlab
d = patworks.datasets.load("beer");
model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
inspector = patworks.inspect(model, d);
```

`patworks.inspect` takes a fitted PCA or PLS model (or a pipeline ending in
one) and the whole data set. It splits the data by `Samples.Role` into
calibration, test and validation rows, sets every limit on the calibration
rows and opens one window per view: scores, loadings, explained variance,
T²/Q distances, spectra, the regression views of a PLS model, and a
**diagnostic scatter**.

- **Scores.** The menus under the scores and the Previous/Next buttons step
  through the components.
- **Diagnostic scatter.** Its menus put any two per-sample quantities on the
  axes and colour the points by a third: the scores, T², Q, measured,
  predicted, residual, leverage, studentized residual, Cook's distance, the
  row number and every column of `d.Samples` (batch, day, instrument). Cook's
  distance against leverage, residual against run order or Q coloured by
  batch are all the same view. The model's limits are coral lines: the
  `Confidence` limits of T², Q, leverage and the studentized residual, and
  the 4/N screening line of Cook's distance.
- **Selection.** A click on a point or a spectrum selects that sample in
  every view: a dark ring on the points and a dark trace among the spectra.
  Shift-click adds or removes a sample, and a click on empty axes clears the
  selection.

Everything a click or a menu does is also a method, so what you find can be
written down and rerun:

```matlab
T = diagnostics(inspector);           % one row per sample, every quantity above
calibration = T(T.Cohort == "train", :);
influential = calibration.SampleID(calibration.CooksDistance > 4/height(calibration));
select(inspector, influential);       % marked in every open figure
inspector.Selection                   % Cohort, CohortRow, SampleID, DataRow
fig = showDiagnostic(inspector, X="Predicted", Y="Residual", ColorBy="Role");
setDiagnosticAxes(inspector, fig, X="LV1", Y="LV2");
closeFigures(inspector);
```

`d(inspector.Selection.DataRow)` returns the selected samples as
SpectralData. Leverage, the studentized residual and Cook's distance describe
the calibration fit, so test and validation rows have none (NaN); the
diagnostic scatter leaves such rows out and counts them in its subtitle.
`select` and the clicks never remove samples or refit the model.

`patworks.inspector.PLSInspector(model, d)` and
`patworks.inspector.PCAInspector(model, d)` build the inspector without
opening figures; with matrices they take
`(model, Xcal, Ycal, XTest=Xt, YTest=Yt)`. `PLSInspector` writes the response
units of a `SpectralData` on its prediction and residual axes; with matrices give
it `Metadata=struct('ResponseUnits', "% w/w")`. It also gives
linked views of their own: `createLatentDiagnosticsPlot` (Q/T² by component count),
`createCooksDistancePlot`, and `createInnerRelationsPlot`.
`patworks.plotting.InfluenceExplorer(model, Xcal, XTest=Xt, Axis=w)` links a
Q-versus-T² overview to the selected samples' spectra and contributions.
`patworks.plotting.linkSelections({view1, view2, ...})` synchronises
selection across views, the influence explorer included.

- Click selects a sample; Shift-click adds or removes it. The component
  dropdown or Left/Right keys change the LV count without refitting.
- A sample's identity is its cohort (`"calibration"`, `"test"`,
  `"validation"`) and original row (`OriginalRows`, `TestOriginalRows`, ...).
  `SampleIDs` are display labels; when they repeat, select by cohort and row.
  A test sample has no Cook's distance, so selecting it clears that view.
- `exportSelected()` returns the selected samples' values and identities as
  a table; `getData()` returns the full numerical snapshot.

Selecting or exporting never removes samples or refits the model.

`figures = inspect(inspector, ["train" "test"])` (PLS and PCA inspectors)
opens the standard figures and returns their handles as a struct; every
figure has a title. For a PLS inspector:

- `scores_k`: one score pair per view, with the dashed Hotelling T² ellipse
  of the two plotted components: the limit for a new sample,
  2(n² − 1)/(n(n − 2)) · F⁻¹(`Confidence`; 2, n − 2), around the mean and
  covariance of the n calibration scores (the convention of
  `patworks.plot.scores`). Visible figures carry a menu per axis and
  Previous/Next buttons that step through the components;
  `setScoreComponents(inspector, figures.scores_1, [2 3])` does the same from
  code. `ShowControls=true` or `false` decides explicitly; hidden figures
  (`Visible="off"`) have no controls unless asked.
- `loadings_x`, `loadings_weights`, `loadings_rotations`,
  `regression_coefficients`: the y axis names the quantity drawn ("Loading",
  "X weight", "X rotation", "Regression coefficient"); the coefficient
  legend names responses. `patworks.plotting.LoadingsPlot` takes the name as
  `ValueLabel`.
- `x_vs_y_scores`: X score against Y score of one component for the train
  set and the selected test/validation sets, with the calibration line and r
  and RMSE per set (the display of `createInnerRelationsPlot`). One window:
  its component menu and Previous/Next buttons, or
  `setXYScoresComponent(inspector, figures.x_vs_y_scores, 2)`, change the
  component.
- `distances_hotelling_q`, `distances_q_y_residuals`,
  `distances_leverage_studentized`, and `distances_cooks`: Cook's distance of
  each calibration sample against its row number, with the 4/N screening
  line of `regressionInfluence` (not a confidence limit). The figure is left
  out when Cook's distance is not defined for the model, for example a
  rotated model.
- `variance_x`, `variance_y`, `predicted_vs_actual`, `residuals`, `qq_plot`,
  `residual_distribution`, `raw_spectra` (and `preprocessed_spectra` for a
  pipeline).

## Classic inspectors and the app windows

The inspectors on this page are the *classic* inspectors. The app windows
(see [APPS.md](APPS.md)) cover many of the same tasks.
**Nothing is deprecated.** Every classic inspector keeps working unchanged,
and none of them warns. Use whichever suits the task.

| Task | Classic | App window |
| --- | --- | --- |
| Scores, loadings, explained variance and T²/Q of a PCA | `PCAInspector` | `patworks.app.Explore` (it fits its own PCA) |
| Outlier triage, Cook's distance, Q/T² contributions, Q/T² over the LV count and inner relations of a fitted model | `PLSInspector` | `patworks.app.Diagnostics` |
| RMSEC, RMSECV, RMSEP, bias, SEP, R², slope and Syx per cohort; predicted against reference | `PLSInspector` getters | `patworks.app.Validation`, `patworks.metrics.regressionStatistics` |
| Method performance (bias, precision, linearity) with editable criteria and a report | `patworks.validation.methodPerformanceApp` | The Method performance view of `patworks.app.Validation` (for a model's predictions) |
| Review a fitted pipeline of any steps without refitting | `PreprocessingInspector` | None: classic only |
| Browse a `screenPLS` result and pick a model | `ScreeningInspector` | None: classic only. `recipeOf(inspector, ID)` returns the candidate's unfitted preprocessing for `patworks.app.Model(cal, Recipe=recipe)` |

Some classic views have no window counterpart yet. Examples are the
explained-variance and X-weight figures, the residual Q-Q plot, the free
diagnostic scatter (`showDiagnostic`), inner relations of test rows, and
contributions of a fitted PCA. A study that is not a model's predictions is
another. The method-by-method table and the full list of gaps are in
[design/INSPECTOR_PARITY.md](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/INSPECTOR_PARITY.md).

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
stages = {{[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()}};
screen = patworks.modelSelection.screenPLS(stages, 1:6, cal, NJobs=1);
inspector = patworks.inspector.ScreeningInspector(screen, cal);
recipe = recipeOf(inspector, screen.BestModelID);   % [] when the best model is raw
app = patworks.app.Model(cal, Recipe=recipe, Visible="off");
close(app);
```

## Details

### Q and T<sup>2</sup>

For the first a components, the reconstruction residual of sample i is
e_i = x_i − x̂_i, and **Q_i = ‖e_i‖²** in squared model-input units (after
preprocessing, with any internal feature scaling reversed). Q at a counts
the residual after a components; it is cumulative, not the Q of component a.

**T²_i = (t_i − c) C⁻¹ (t_i − c)ᵀ** over the first a scores, evaluated
through a Cholesky factor. C is the score covariance: PCA uses its sample
eigenvalues and native PLS the sample variances of its training scores
(both on an N−1 divisor); robust models use their robust centre and
covariance. PCR fitted
without an intercept uses second moments about zero, labelled "zero-origin
score distance" — not Hotelling inference.

Limits:

- `HotellingT2`: `PredictionLimit` = A(n²−1)/(n(n−A)) · F⁻¹(Confidence;
  A, n−A) for a new sample and `CalibrationLimit` = (n−1)²/n ·
  Beta⁻¹(Confidence; A/2, (n−A−1)/2) for one of the n calibration samples
  (Tracy, Young & Mason 1992), with A the informative components
  (`NumInformativeComponents`: components with a null score variance,
  past a PLS's stable components or above the rank of the centred data,
  are left out of T² and of A). For A fixed variables under multivariate
  normality the limits are exact (about 1 − Confidence of the samples of
  each cohort exceed their limit); for latent scores fitted on the same
  data they are the standard approximation. `CriticalValue` (and `Limit`)
  equal `PredictionLimit`, the limit `predict` uses unless
  `Cohort="calibration"`; when `CalibrationLimit` is undefined (n − A − 1 <
  1) that call is an error (`patworks:outliers:NoCalibrationLimit`).
- `QResiduals`: Jackson-Mudholkar (default) from the residual eigenvalues;
  `"chi-square"` uses a scaled chi-square approximation; `"percentile"` the
  empirical percentile of the calibration Q.
- `latentDiagnostics`: percentiles of the calibration distances.
  `Confidence=0.95` is a percentile, not a 95 % coverage guarantee for
  future samples. The *Q and T² by components* plots of the Explore (PCA)
  and Diagnostics (PLS, PCR) windows divide its values by the parametric
  limits of each count instead (the `HotellingT2` prediction limit and the
  Jackson-Mudholkar Q limit with a components); the Diagnostics window
  keeps the percentiles for RobustPLS and names them.

Exhausted or numerically undefined components get NaN values,
`ValidComponents=false` and an `InvalidReasons` entry.

### Which limit each tool uses

Every tool computes T² the same way for PCA, PCR (its PCA part), PLS and
PLS-DA: the squared scores divided by their calibration variances on an
N−1 divisor (correlated scores of rotated or sparse models: the inverse of
their N−1 covariance). The same model and data therefore give the same T²
everywhere. The tools differ only in the limit they compare it with:

| Tool | T² limit | Rows it applies to |
| --- | --- | --- |
| `HotellingT2` `predict` (also `fitPredict`) | `PredictionLimit`, A(N²−1)/(N(N−A))·F⁻¹(C; A, N−A) | every row passed (rows not used in the fit) |
| `HotellingT2` `predict(..., Cohort="calibration")` | `CalibrationLimit`, (N−1)²/N·Beta⁻¹(C; A/2, (N−A−1)/2) | the N calibration rows |
| `sampleDiagnostics`, `OutlierTriagePlot`, `summarizeWorkflow`, the Diagnostics window | calibration limit for training rows, prediction limit for other rows (`ReducedT2` > 1) | each row against its cohort's limit |
| `PLSInspector`, `PCAInspector` (`diagnostics`, `showDiagnostic`, the distance figure) | `HotellingT2CalibrationLimit` for the train cohort when it is the rows the model was fitted on, `HotellingT2Limit` (prediction limit) for test and validation rows | each cohort against its limit |
| `patworks.app.Explore` (T² limit line and the count of rows beyond a limit) | the prediction limit for every row (`PredictionLimit`) | all rows, calibration included, as `outlierMap` |
| `patworks.plot.outlierMap`, `patworks.plot.distances` | the prediction limit for every row (`Info.T2Limit`; `Info.T2CalibrationLimit` reported, not drawn) | all rows, calibration included: a calibration row between the two limits is not flagged here |
| `patworks.plot.scores`, `scoreEllipse`, inspector score views | prediction limit of the two plotted components, 2(N²−1)/(N(N−2))·F⁻¹(C; 2, N−2) | the ellipse of one component pair |
| `latentDiagnostics`, `createLatentDiagnosticsPlot` | empirical C-percentile of the calibration T² at each component count | descriptive, no distributional claim |
| `assess` of an exported Python or Java model (`exportModel`, `exportBundle` with `CalibrationX`) | `LimitMethod="parametric"` (default): the prediction limit, with the Jackson-Mudholkar limit for Q; `"percentile"`: empirical C-percentile of the calibration T² and Q. Leverage: percentile with both | every row passed; the percentiles can flag more or fewer new rows than the prediction limit, most differently with few calibration spectra ([Handoff](HANDOFF_EXPANSION.md)) |
| *Q and T² by components* in `patworks.app.Explore` (PCA) and `patworks.app.Diagnostics` (PLS, PCR) | the prediction limit with a components, a(N²−1)/(N(N−a))·F⁻¹(C; a, N−a), at each count a (RobustPLS in Diagnostics: the calibration percentile) | the selected row, calibration included |
| `RobustPLS` in `sampleDiagnostics`, `RobustPCA.diagnostics` | robust score distance against √χ²⁻¹(C; A) (`sampleDiagnostics` reports its square) | robust distances, not Hotelling's T² |

With N = 14 calibration rows, A = 2 and C = 0.8 (the PLS of
`tests/fixtures/sample_diagnostics_reference.json`) the calibration limit
is 3.062 and the prediction limit 4.285; the PLS T² of the 18 rows is the
same in every tool above, and the tools of the first four rows of the
table flag the same two calibration rows and three test rows
(`SampleDiagnosticsTest/plsT2AgreesAcrossTools`).

### How many good samples exceed a limit?

A 95 % limit is one check. A sample that must pass both the T² and the Q
limit takes two, so about 0.95 · 0.95 ≈ 90 % of new good samples pass, and
fewer when the calibration set is small, because the residuals of the
calibration rows are smaller than those of new rows. `SIMCA` with
`Rule="both"` accepts members at this joint rate. Simulated share of new
in-control samples inside the limits (two-component PCA of eight independent
normal variables, two of them strong; 1,500 calibration sets with 256 new
samples each):

| Calibration rows | T² (prediction limit) | Q (Jackson-Mudholkar) | Both | Both, calibration percentiles |
| --- | --- | --- | --- | --- |
| 160 | 95 % | 94 % | 90 % | 88 % |
| 20 | 95 % | 88 % | 85 % | 68 % |

The last column is the rule of `latentDiagnostics` and of `assess` functions
exported with `LimitMethod="percentile"`. The same spectrum can then be inside
the limits in a window and flagged by the exported code, mostly with small
calibration sets. By default (`LimitMethod="parametric"`) the exported code uses
the limits of the windows and gives the same T² and Q flags for a complete
new spectrum. State the rule with the result, and when the joint rate matters set
the limits on independent good samples or raise `Confidence` (0.975 per limit gives about
95 % jointly with a large calibration set).

When no residual variation is left in the calibration rows (as many
components as the data have directions) a parametric limit is NaN. The
detectors' `predict` then warns with `patworks:outliers:UndefinedDecision`:
its label 1 does not mean that the sample is inside. An export with
the default `LimitMethod="parametric"` stops with `patworks:io:ExportLimit`.

### Cook's distance

For a least-squares design of rank r with n − r residual degrees of freedom,
residual e_iq, leverage h_ii and residual variance s²_q of response q:

D_iq = e_iq² / (r s²_q) · h_ii / (1 − h_ii)²

`regressionInfluence(model, Xcal, Ycal)` returns `CooksDistance` (samples ×
responses × component count), `Leverage` (samples × component count),
`Residuals` and `Predictions`; MLR has a single full-design path. With
`Method="refit"` read `Definition`, `ExactClassicalCook`, `Normalizer` and
`RefitStatus` before interpreting failed deletions. `RefitRows=` refits only
the listed calibration rows (the others are NaN with status
`"not-requested"`); each deleted fit is independent, so running the rows a
few at a time gives exactly the values of one run over every row (the
Diagnostics window does this so that Esc can stop a refit).

### Inner-relation scores

Let T be the X scores, Q the effective response regression loadings and F₀
the observed responses in the model's centered (and scaled) units. For
component a:

```
F_(a-1) = F_0 - sum_(j<a) t_j q_j'
u_a     = F_(a-1) q_a / (q_a' q_a)
F_a     = F_(a-1) - t_a q_a'
```

All preceding components are deflated even when you display only later
ones. Test samples use the calibration means, scales and loadings; they are
not re-centered. Because q_a absorbs the inner coefficient, the
calibration t–u slope is near 1 by construction.

`patworks.diagnostics.plsInnerRelations(model, X, Y, YScoreMode=...)` offers
two alternatives:

- `"unit-direction"`: u_a = F_(a−1) q_a / ‖q_a‖. The calibration slope is
  then about ‖q_a‖, exposing the loading magnitude. With several responses
  u_a is a direction in the response block, not one analyte.
- `"projection"`: U = F₀ pinv(Qᵀ), the global projection without sequential
  deflation. With one response its columns are collinear and must not be
  read as separate inner relations.

A component with zero response loading or an unstable fit has NaN scores,
`ValidComponents=false` and a reason; it is labelled undefined, never drawn
as a zero cloud. In `PLSInspector`, the relation line is fitted on the
calibration set and the same line is applied to test sets.
`patworks.plot.innerRelation` fits its line to whatever data you pass.
`Response` in the inspector only chooses the response used for colouring.

## References

- Jackson, J.E., Mudholkar, G.S. (1979). Control procedures for residuals
  associated with principal component analysis. *Technometrics* 21,
  341–349. [stat.cmu.edu PDF](https://www.stat.cmu.edu/technometrics/70-79/VOL-21-03/v2103341.pdf)
- Cook, R.D. (1977). Detection of influential observation in linear
  regression. *Technometrics* 19, 15–18.
  [doi:10.1080/00401706.1977.10489493](https://doi.org/10.1080/00401706.1977.10489493)
- Hubert, M., Vanden Branden, K. (2003). Robust methods for partial least
  squares regression. *Journal of Chemometrics* 17, 537–549. (Robust score
  and orthogonal distances and their cutoffs for RSIMPLS.)
- Barker, M., Rayens, W. (2003). Partial least squares for discrimination.
  *Journal of Chemometrics* 17, 166–173.
- Rosipal, R., Trejo, L.J. (2001). Kernel partial least squares regression
  in reproducing kernel Hilbert space. *Journal of Machine Learning
  Research* 2, 97–123.
- Hoaglin, D.C., Welsch, R.E. (1978). The hat matrix in regression and
  ANOVA. *The American Statistician* 32, 17–22.
- Tracy, N.D., Young, J.C., Mason, R.L. (1992). Multivariate control
  charts for individual observations. *Journal of Quality Technology* 24,
  88–95.
- Jackson, J.E. (1991). *A User's Guide to Principal Components*. Wiley.
- Cook, R.D., Weisberg, S. (1982). *Residuals and Influence in Regression*.
  Chapman & Hall. (Internally studentized residuals.)
- Hubert, M., Rousseeuw, P.J., Vanden Branden, K. (2005). ROBPCA: a new
  approach to robust principal component analysis. *Technometrics* 47,
  64–79. (The score-distance / orthogonal-distance outlier map.)
- NIST/SEMATECH e-Handbook of Statistical Methods, Hotelling's T squared.
  [itl.nist.gov](https://www.itl.nist.gov/div898/handbook/pmc/section5/pmc543.htm)
- Wold, S., Sjöström, M., Eriksson, L. (2001). PLS-regression: a basic tool
  of chemometrics. *Chemometrics and Intelligent Laboratory Systems* 58,
  109–130.

## See also

- [VALIDATION.md](VALIDATION.md) — checking that a model generalises before
  diagnosing it.
- [MONITORING.md](MONITORING.md) — T² and Q limits applied to new
  production samples.
- [EXPLAINABILITY.md](EXPLAINABILITY.md) — variable importance and Shapley
  values for predictions.
- [PLOTTING.md](PLOTTING.md) — the `patworks.plot` gallery.
- Learn: [Beer influence diagnostics](../examples/learn/beerInfluenceDiagnostics.m),
  [Beer inner relations](../examples/learn/beerInnerRelations.m), and the
  [tablets walkthrough](../examples/tabletsChemometricWalkthrough.m)
  (section 6).
- Demos: `demoOutlierDiagnostics`, `demoInnerRelations`,
  `demoInfluenceExplorer`, `demoOutliers`.
