# Choosing preprocessing, latent variables and wavelengths

Model selection compares candidate pipelines — preprocessing recipes, numbers
of latent variables (LVs), wavelength regions, hyperparameters — on the
**same** cross-validation splits and refits the winner on all calibration
data. The rule that matters most: every choice is made from calibration data
only, with anything that learns from data (scaling, scatter correction,
variable selection) refitted inside each training fold. The winning CV score
is then a *selection* score and is optimistic; estimate the error of the
whole procedure with nested CV or an independent test set
([VALIDATION.md](VALIDATION.md)).

## Which one do I use?

| Method | Use it when | Call (`patworks.modelSelection.`) |
| --- | --- | --- |
| Component path search | Choosing the number of PLS LVs, for one or a few preprocessing recipes | `plsPathSearch(factory, recipes, 1:10, X, y, Splits=s)` |
| PLS-DA component path | The same for PLS-DA classification | `plsdaPathSearch(factory, recipes, 1:8, X, labels, Splits=s)` |
| Grid search | Tuning any estimator's settings (window, λ, kernel, …) | `gridSearch(factory, parameterGrid(grid), X, y, Splits=s)` |
| Random search | A large grid; evaluate a seeded subset | `randomSearch(factory, candidates, X, y, NumCandidates=30, Splits=s)` |
| Pipeline screening | Many preprocessing combinations × LVs, with an overfitting check | `screenPLS(stages, 1:8, X, y, Splits=s)` |
| Interval PLS (iPLS) | Is one spectral window enough? | `intervalPLSSearch(X, y, Width=50, Components=1:6, Splits=s)` |
| Multi-interval PLS | Which combination of windows? | `multiIntervalPLSSearch(X, y, Width=50, Strategy="forward", Splits=s)` |
| Pipeline screening, PLS-DA | The same for classification, ranked by balanced error | `screenPLSDA(stages, 1:8, X, labels, Splits=s)` |
| Pipeline screening, exact set | Only some combinations, several step orders, your own grouping columns | `screenPLS(screeningPlan(stages, Exclude=f), 1:8, X, y)` |
| Fold-local VIP / SR / coefficient | Keep variables important to a PLS model, refitted in every fold | `featureSelection.FoldPLSSelector(Method="vip", Threshold=1)` |
| Fold-local (multi-)interval PLS | Interval selection inside a pipeline, CV or screen | `featureSelection.IntervalPLSSelector(Strategy="forward", Width=50)` |
| CARS | Few wavelengths may carry the signal (one response) | `featureSelection.CARSSelector(NumIterations=20)` |
| CovSel | One wavelength panel for several responses | `featureSelection.CovSelSelector(TopK=12)` |
| SPA | Variables with little collinearity | `featureSelection.SPASelector(NumVariables=12)` |
| MC-UVE | Variables with stable regression coefficients | `featureSelection.MCUVESelector(TopK=12)` |
| Selection stability | Would other calibration samples pick the same variables? | `selectionStability(selectorFcn, X, y)` |

Plot the result with `patworks.plot.cvCurve` (one recipe, RMSEC and
RMSECV), `candidates` (all recipes), `tuning` (hyperparameters), `screening`
(screened pipelines), `regions` (selected wavelengths) and `stability`
(selection frequency).

## Worked example

Choose the Savitzky-Golay window and the number of LVs for beer extract.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);

recipes = struct('Window', {7, 11, 15, 21});
factory = @(c) patworks.Pipeline({patworks.preprocessing.SavGol( ...
    Window=c.Window, PolyOrder=2, Derivative=1)});
search = patworks.modelSelection.plsPathSearch(factory, recipes, 1:8, cal, ...
    Splits=splits, ScoreTolerance=0.05);

patworks.plot.candidates(search, cal);   % one RMSECV curve per window
patworks.plot.cvCurve(search, cal);      % RMSEC and RMSECV of the chosen window
model = search.BestEstimator;            % refitted on all calibration samples
```

`candidates` draws one RMSECV curve per window; the chosen window is drawn
thicker and its chosen LV count is ringed. `cvCurve` adds RMSEC for the
chosen recipe: RMSECV falls while LVs add signal and flattens or rises when
they add noise, while RMSEC keeps falling. A widening gap between the two is
overfitting. `ScoreTolerance=0.05` takes the fewest LVs whose RMSECV is
within 0.05 % Plato of the best.

## Choose the number of components

Use `plsPathSearch` (regression) or `plsdaPathSearch` (classification). The
factory returns **preprocessing only** (a Pipeline, a single step, or `[]`
for none); do not include the PLS model. Each recipe is fitted once per
training fold and one PLS fit with the largest feasible LV count supplies
all smaller counts, so the search is fast. Nothing fitted is shared between
folds. `ModelOptions` passes PLS settings (`Scale`, `Algorithm`, `DType`).
The search PLS centers but does **not** autoscale (`Scale=false`, the `PLS`
default, as in `screenPLS` and `bootstrapPLS`); pass
`ModelOptions=struct('Scale', true)` or put a `StandardScaler` in the recipe
to autoscale. The same holds for `intervalPLSSearch`,
`multiIntervalPLSSearch` and (with `PLSDA`) `plsdaPathSearch`. A separate `MeanCenter` is
optional. Scores are pooled over all held-out predictions (the classical
RMSECV) unless you pass `Aggregation="mean-fold"`.

How to read it:

- Prefer the start of the plateau, not the absolute minimum. `ScoreTolerance=T`
  chooses the fewest components whose score is within **T of the best, in the
  score's own units** (an absolute difference, not a fraction). Among
  recipes at that count the best score wins. Set T before you look at a test
  set — for example the reference method's uncertainty.
- `OptimalNumComponents` and `OptimalScore` keep the unadjusted optimum;
  `BestNumComponents`, `BestScore`, `BestEstimator` and `BestCV` describe the
  chosen model. `OptimalAtUpperComponentLimit` is true when the optimum is at
  the largest count you allowed: widen the range.
- LV counts must fit the smallest training fold. A count that is infeasible
  in some fold fails on its own; smaller counts stay eligible.

For PLS-DA, scoring defaults to balanced accuracy, prediction at each count
uses the leading scores and class centroids of that count, and class order
is learned in each fold. `PLSDA.predictClassPath(X)` returns the labels for
every count. Probabilities are softmax distances, not calibrated
posteriors.

## Compare preprocessing recipes

List the recipes as a struct array; the factory turns one element into an
unfitted pipeline:

```matlab
recipes = struct('Name', {"SNV", "MSC", "d1 + SNV"}, 'Steps', { ...
    {patworks.preprocessing.SNV()}, {patworks.preprocessing.MSC()}, ...
    {patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), patworks.preprocessing.SNV()}});
search = patworks.modelSelection.plsPathSearch(@(c) patworks.Pipeline(c.Steps), recipes, 1:8, ...
    cal, Splits=splits);
patworks.plot.candidates(search, cal, Labels=[recipes.Name]);
```

Compare at most a handful of recipes you have a physical reason for; with
many recipes the minimum RMSECV is mostly luck (Cawley and Talbot 2010). Use
`screenPLS` when you deliberately want a broad screen, and judge differences
against the fold-to-fold spread. [PREPROCESSING.md](PREPROCESSING.md) explains
what each correction does.

## Tune other hyperparameters

```matlab
grid = patworks.modelSelection.parameterGrid(struct('Window', [7 11 15 21], ...
    'NumComponents', 2:6));
factory = @(p) patworks.Pipeline({patworks.preprocessing.SavGol(Window=p.Window, PolyOrder=2), ...
    patworks.regression.PLS(NumComponents=p.NumComponents)});
result = patworks.modelSelection.gridSearch(factory, grid, cal, Splits=splits);
patworks.plot.tuning(result, cal);
```

`tuning` shows a heatmap of the score for two parameters (a line for one),
with the chosen cell ringed. A choice on a flat plateau is robust; a choice
at the edge of the grid means the grid is too small. After a search with
`ScoreTolerance` the ring marks the setting of the chosen candidate, which need
not have the best score of the plot. A parameter that spans two decades or more
is drawn on a log axis.

- `parameterGrid` forms all combinations; pass a struct array directly for
  conditional settings.
- `randomSearch` evaluates a seeded subset of a finite candidate list,
  without replacement.
- `sampleParameters` draws candidates from distributions:
  `struct(Type="loguniform", Lower=1e-3, Upper=1e5)`, `"uniform"`,
  inclusive `"integer"` and `"categorical"` (`Values=...`, may hold
  structs). It uses a local seed and returns ordinary candidate structs.
- `Results` keeps candidate order and holds `SelectionScore`, `MeanScore`,
  `PooledScore`, `Rank`, `Status`, `Seconds` and failure messages.
  `Seconds` is each candidate's own cross-validation time, including its
  fold-1 factory call; for candidates on a shared PLS path (below) it is the
  shared fit time split evenly across the candidates that shared it, plus
  the candidate's own build, prediction and scoring time.
  `BestIndex`, `BestParameters`, `BestScore` and `BestCV` identify the winner.
- `Refit=false` leaves `BestEstimator` empty. `ErrorAction="record"`
  (default) records failed candidates and continues; `"error"` stops at the
  first failure. If all fail, the search errors with the first reason.
- `Scoring="auto"` (default) ranks regressors by RMSECV and classifiers
  (PLSDA, SIMCA, SVMDA, a classification `MatlabEstimator`, or label
  responses) by accuracy; the first candidate decides which. Ranking
  minimises RMSE/MSE/MAE and maximises R²/accuracy/balanced accuracy/MCC
  (`Scoring="mcc"`, Matthews correlation; a candidate whose MCC is undefined
  is recorded as failed); ties
  keep input order. Callbacks and `Scoring="model"` need an explicit
  `Direction`.
- Scores are pooled over all held-out predictions (`Aggregation="pooled"`,
  default; `"mean-fold"` is used for `Scoring="model"`, which cannot be
  pooled). `Aggregation="mean-fold"` averages the fold scores instead.

Use `plsPathSearch` rather than `gridSearch` when only the LV count varies
for PLS: it gives the same scores (within floating-point tolerance) at a
fraction of the cost.

`gridSearch` (and `randomSearch`) share fits by themselves when they can: in
each fold, candidates that build the same `PLS`, or the same `Pipeline`
ending in a `PLS`, apart from `NumComponents` are fitted once with the
largest count, and each candidate gets the prediction of its own count from
that fit. The earlier steps are still fitted on the training rows of each
fold, and every score, fold score, out-of-fold prediction, rank, error and
the chosen candidate are those of one fit per candidate (the same arithmetic,
not an approximation). Only candidates with at least one such partner take
this route; every other candidate is cross-validated as before. Candidates
are taken in order and each factory is called once under fold 1's stream to
find the partners; that call stands in for the candidate's fold-1 call, so
a candidate that does not build such a PLS is evaluated at once and its
factory is called as often, and in the same order, as before. Candidates
that do build one are deferred, so **their factory calls may come in a
different order than in a search of one candidate at a time**: factories
should be pure functions of their settings and the fold's random stream. A
factory that may carry state between calls (a nested function, an
anonymous function holding a handle, or one declaring `persistent`
variables) never takes the shared route; a call that throws or installs a
random stream of its own takes that candidate off it, at the cost of one
extra factory call.

The shared route is **serial only**: it needs `NJobs=1`, or the default
`NJobs="auto"` without Parallel Computing Toolbox; with the toolbox,
`"auto"` may cross-validate candidates or folds in parallel, and then every
candidate has its own fits. It also needs `ErrorAction="record"` (with
`"error"` the search stops at the first failing candidate, in order, as
before), `Algorithm` 1 or 2, `DType="double"`, `MissingX="error"`, complete
numeric X and Y, any named or callback `Scoring` except `"model"`, earlier
steps that hold no function handle or handle object, and a factory that
does not draw random numbers. Warnings of the earlier steps are raised once
for a shared fit, not once per candidate; `UnstableComponents` is raised for
each candidate whose count exceeds the stable components, as its own fit
would. For tuning only the number of LVs, `plsPathSearch` remains the
fastest route.
With `NaN` anywhere in X no candidate takes the shared route (the factories
are not probed): every candidate is cross-validated on its own, as described
below.

### Missing predictor values and EM convergence

`gridSearch` and `randomSearch` accept `NaN` in X and check each candidate
on its own, exactly as `crossValidate` does: a candidate that fits with
missing predictors (`PCA`, `PLS` or `PLSDA` with `MissingX="em"`, or a
`Pipeline` starting with one, a `FittedImputer` or a `PCAImputer`) is evaluated, any
other fails with `MATLAB:validators:mustBeFinite` (recorded, or raised
with `ErrorAction="error"`; a grid where every candidate fails ends in
`NoSuccessfulCandidates`). `plsPathSearch` and `screenPLS` build their own
PLS paths and still need finite X. `nestedValidate` passes gapped X to your
search function, which decides, and to an `InnerSplitsFcn`: an X-based
inner design (Kennard–Stone, duplex) then receives the training rows with
`NaN` and must handle or reject them.

An EM imputation that stops at `MaxIterations` has not converged, and it
can diverge: on a noisy 30×12 test fixture, two of four three-component PLS
folds stopped at the limit, and one of them imputed values up to 103 (184 at
5,000 iterations) where no true value exceeded 29.3. Its fold still
produced a score, and a CV loop written by hand stops at the same limit, so
agreement with a manual loop does not show that the imputation worked. The
searches therefore count a candidate with **any non-converged EM fold**
(any `MissingX="em"` stage of the model or pipeline, the final estimator
included, or a `PCAImputer`) as failed: `Status="failed"`,
`ErrorIdentifier="patworks:modelSelection:EMNotConverged"`, and a message
that names the fold(s) with each stage's last relative update and its
largest imputed and observed magnitudes. With `ErrorAction="record"`
(default) it is left out of the ranking; with `"error"` the search stops.
Its per-fold `patworks:missing:NotConverged` warnings are not repeated.

<!-- not run: template for your own data -->
```matlab
factory = @(p) patworks.regression.PLS(NumComponents=p.NumComponents, MissingX="em");
grid = patworks.modelSelection.parameterGrid(struct('NumComponents', 2:5));
result = patworks.modelSelection.gridSearch(factory, grid, XwithNaN, y, FoldIDs=folds, NJobs=1);
result.Results(result.Results.Status == "failed", ["Parameters", "ErrorMessage"])
```

`AllowNonconvergedEM=true` ranks such candidates like the others (their
folds then warn). A higher `MaxIterations` or a looser `Tolerance` is not
the remedy: more iterations made the diverging fold worse. Use fewer
components or a separate imputation step. `crossValidate` itself never
rejects a fold; it reports `EMConverged` (one logical per fold) and
`EMConvergence` (one row per fold and EM stage), and warns naming the fold.
The final refit of the best candidate on all rows is a plain fit: it warns
if its imputation does not converge, but is kept. See
[MODELS.md](MODELS.md#gaps-in-the-calibration-data-em-imputation).

## Screen many pipelines

`screenPLS` crosses stages of preprocessing with a range of LVs and
cross-validates every combination. Give the stages as a struct, one field per
stage in the order the steps are applied; each stage lists candidate steps,
and `[]` means "skip this stage":

```matlab
sg = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
    Window=7:4:23, PolyOrder=2, Derivative=0:2);
stages = struct();
stages.Smoothing = {[], sg};
stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
stages.Scaling = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};
screen = patworks.modelSelection.screenPLS(stages, 1:8, cal, Splits=splits);
patworks.plot.screening(screen, ColorBy="Scatter", Units=cal.ResponseUnits(1));
patworks.plot.searchPath(screen);
template = patworks.modelSelection.reconstructScreenedPipeline(screen);   % BestModelID
```

Each stage becomes a categorical column of `screen.Models` holding the
label of the option used (`"SNV"`, `"SavGol(W=11,P=2,D=1)"`, `"None"` when
skipped), so ordinary table tools answer questions about the screen:

```matlab
groupsummary(screen.Models, "Scatter", "min", "RMSECV")          % best per scatter option
screen.Models(screen.Models.Smoothing == "None" & screen.Models.InSweetSpot, :)
```

Each point of the screening plot is one model at (RMSECV, RMSECV/RMSEC).
Good models sit low and left. The ratio guards against overfitting: a model
that predicts its own calibration much better than held-out samples has
learned noise. The coral lines bound the **sweet spot**: RMSECV within
`RMSECVTolerance` of the lowest RMSECV and ratio at most `MaxRatio` (default
1.25). The dark line is the Pareto front. The card counts the models inside both
lines. When there are none it reads "none within both limits", and `InSweetSpot`
in the table then marks the Pareto models within the RMSECV limit. To draw other
limits use `patworks.plotting.ScreeningRatioPlot(screen, MaxRatio=, RMSECVLimit=)`;
its box counts with the limits it draws.

- `RMSECVTolerance` is a **fraction** (default 0.05: within 5 % of the
  lowest RMSECV), or `"1se"`: within one standard error of the fold RMSEs of
  the lowest-RMSECV model (std / sqrt(K)), the one-standard-error rule. Use
  `"1se"` when you do not have a tolerance in mind; it adapts to the noise
  of your folds. `screen.Thresholds` records the rule and the limit used.
- `Choose` decides which sweet-spot model ranks first (`BestModelID`):
  `"fewest-components"` (default: fewest LVs, then lowest RMSECV) or
  `"lowest-rmsecv"` (the rule up to 0.20). Sweet-spot models always rank
  above the rest.
- `screen.Summary` states in one paragraph what was screened and chosen.

### Say exactly which combinations to screen

The struct of stages screens every combination. Three tools narrow or
reshape it, from the lightest to the most explicit:

- `Labels` names the options:
  `Labels=struct('Scaling', ["Centre", "Autoscale"])`. Names appear in the
  stage columns, the plots and `Exclude`.
- `Exclude=@(c) ...` leaves combinations out. `c` holds the label of each
  stage's option, e.g.
  `Exclude=@(c) c.Scatter == "None" && c.Scaling == "AutoScale"`. A function
  of two inputs, `@(c, steps)`, also gets the steps
  (`steps.Smoothing.Derivative`).
- `screeningPlan(stages, ...)` returns the pipelines as a table (one row
  each) **before** anything is fitted: check `height(plan)`, delete rows,
  add your own columns, or append another plan, then screen exactly that
  table with `screenPLS(plan, 1:8, cal, ...)`. Columns you add are copied to
  `screen.Models`.

To compare step orders, build one plan per order and stack them:

```matlab
planA = patworks.modelSelection.screeningPlan(stages);
planB = patworks.modelSelection.screeningPlan(orderfields(stages, ["Scatter", "Smoothing", "Scaling"]));
planA.Order = repmat("smooth first", height(planA), 1);
planB.Order = repmat("scatter first", height(planB), 1);
screen = patworks.modelSelection.screenPLS([planA; planB], 1:8, cal, Splits=splits);
groupsummary(screen.Models, "Order", "min", "RMSECV")
```

Shared prefixes are fitted once, so a plan costs what its distinct
pipelines cost, not more.

### Notes on screening

- A selector that keeps no variables in some training set (for example SR
  above a fixed threshold after a second derivative and autoscaling) fails
  that pipeline with `patworks:modelSelection:NoVariablesSelected` in
  `Models.ErrorIdentifier`. Use `TopK` for selectivity ratios and
  coefficients: unlike VIP, they have no fixed scale.
- `stepGrid(@Constructor, Name=values, ...)` expands a parameter grid into
  steps and drops invalid combinations (e.g. derivative > polynomial order).
  It also drops Savitzky-Golay steps that duplicate another in the grid:
  polynomial degrees P and P + 1 give the same filter when P − Derivative is
  even (degrees 2 and 3 for smoothing and the second derivative, 1 and 2 for
  the first), so `PolyOrder=2:3, Derivative=2` adds one step, not two.
  `intervalSteps` makes fixed window steps for a stage.
- A stage may hold selectors that learn from the data (`FoldPLSSelector`,
  `IntervalPLSSelector`, CARS, ...): they are refitted in every training
  fold, after the preprocessing before them. **Never** put an `IndexSelector`
  built from a selection made on all calibration data into a stage: the
  screen would then score it on samples that chose it.
- Stage names must be valid MATLAB names and must not clash with the
  `Models` columns (`Recipe`, `RMSECV`, ...) or with `Steps`, `Variables`,
  `Properties` and `Row`.
- `screen.Models` also has `Recipe`, `NumComponents`, `RMSEC`, `RMSECV`,
  `Ratio`, `R2CV`, `BiasCV`, `SEPCV`, `SyxCV`, `SlopeCV`, `IsPareto`,
  `InSweetSpot` and `Rank`.
- `reconstructScreenedPipeline(screen, id)` rebuilds any row as an ordinary
  unfitted `Pipeline`; refitting it reproduces the screened numbers.
- Without `Splits`, `screenPLS` uses 5 venetian folds (grouped when you
  pass `Groups`). `Mode="random"` with `NumPipelines` screens a seeded
  subset; `MaxPipelines` caps a grid.
- The lowest RMSECV of thousands of pipelines is the most optimistic number
  of the screen. The whole screen is one selection procedure: estimate its
  error with `nestedValidate` (next section) or a test set, and prefer a simple
  sweet-spot model.

### Screen PLS-DA classifiers

`screenPLSDA` is `screenPLS` for classification. It takes the same stages,
plans, `Exclude`, `Labels` and `Choose`, and fits `PLSDA` (PLS on 0/1 class
indicators, nearest class centroid in score space) with each LV count:

```matlab
[X, origin] = patworks.datasets.loadCoffee(Output="matrix");
stages = struct();
stages.Derivative = {[], patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)};
stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
screen = patworks.modelSelection.screenPLSDA(stages, 1:6, X, origin, ErrorTolerance="1se");
groupsummary(screen.Models, "Scatter", "min", "BalancedErrorCV")
patworks.plot.screening(screen, ColorBy="Scatter");
```

- The score is the cross-validated **balanced error rate** (1 − balanced
  accuracy, `BalancedErrorCV`), so a rare class counts as much as a common
  one. `Models` also has `ErrorRateCal`, `ErrorRateCV`, `AccuracyCV` and
  `BalancedAccuracyCV`.
- The overfit ratio is RMSECV / RMSEC of the **class indicator**
  predictions. A calibration error rate is often exactly zero, so a ratio of
  error rates would be undefined; the indicator fit still shows a model that
  learns the calibration samples rather than the classes.
- `ErrorTolerance` is an **absolute** error rate (default 0.02, two
  percentage points), or `"1se"`. With few samples per fold the error rate
  moves in large steps, and `"1se"` is usually the honest choice.
- The default folds are stratified, so every class is in every training
  set. Folds that leave a class out of a training set fail with
  `patworks:modelSelection:MissingTrainingClass`.
- The steps receive the class labels, as they do in a `Pipeline`.
  `reconstructScreenedPipeline` rebuilds `Pipeline({steps, PLSDA})`, and
  cross-validating it reproduces the screened numbers.
- `ScreeningInspector` is for regression screens; use `plot.screening` and
  `plot.searchPath` for PLS-DA.

### How good is the whole screen? Nested CV

`nestedValidate` repeats the screen inside each outer training set and
predicts the outer test rows with the model that inner screen ranked first,
so the outer score is the error of the procedure "screen, then take
`BestModelID`":

```matlab
search = @(Xt, yt, inner, ctx) patworks.modelSelection.screenPLS(stages, 1:8, Xt, yt, ...
    Splits=inner, RMSECVTolerance="1se", NJobs=1);
outer = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
nested = patworks.modelSelection.nestedValidate(search, cal, Splits=outer, NumInnerFolds=5);
[screen.BestScore, nested.Score]     % selection RMSECV vs. honest outer RMSE
```

It costs one screen per outer fold; screen a smaller plan or use
`Mode="random"` inside the callback if the full grid is slow. See
[VALIDATION.md](VALIDATION.md#estimate-the-error-of-a-tuned-model-nested-cv).

## Select spectral intervals

```matlab
result = patworks.modelSelection.intervalPLSSearch(cal, ...
    Width=20, Components=1:5, Splits=splits, ...
    PreprocessingFactory=@(~) patworks.preprocessing.SNV());
patworks.plot.regions(result, cal);
```

`regions` shades the chosen window(s) over the mean spectrum, so you can
check they cover real absorption bands rather than noise.

- `Width` and `Step` (default `Step=Width`) count **channels**, not
  wavelength units. Windows start at the first channel; the last partial
  window is kept.
- `PhysicalIntervals=[1100 1160; 1350 1410]` uses inclusive ranges in axis
  units instead (needs `Metadata` with `XAxis`; irregular and descending axes
  work). Each range must contain at least one channel.
- `MandatoryFeatures` are always included and `ExcludedFeatures` always
  removed (original column numbers; they may not overlap).
- `multiIntervalPLSSearch` searches combinations: `Strategy="forward"`
  (default; adds windows greedily after trying every permitted start),
  `"backward"` (removes from the full set), `"exhaustive"` (all subsets;
  rejects a budget that is too small before fitting) or `"genetic"` (seeded,
  no optimum guaranteed). `MaxIntervals`, `MinIntervals` and `MaxCandidates`
  bound the work; `SearchTruncated` records a budget-limited search and
  `Work` counts the fits.
- Preprocessing from `PreprocessingFactory` is fitted on the **full
  spectrum** inside each fold and the window is cut afterwards, so filters
  see neighbouring channels. It must keep the number, order and meaning of
  columns (no PCA scores, no resampling).
- Results hold `SelectedIndices`, `SupportMask`, `Intervals`,
  `BestIntervalIndex` and the fitted `BestEstimator`, which takes full
  spectra and selects the columns itself.
- The search chooses windows with the same folds that score them, so its
  `BestScore` is optimistic, and a mask taken from it must not be
  cross-validated or screened again as if it were fixed. To validate
  interval selection honestly, or to put it in a `screenPLS` stage, use
  `featureSelection.IntervalPLSSelector(Strategy=..., Width=...)`: it runs
  the search on each training fold, with its own inner folds.

## Select variables inside the folds

Put a selector in the pipeline before the model. It is then refitted on
each training fold, so the selection never sees the held-out samples:

```matlab
support = patworks.regression.PLS(NumComponents=3, Scale=false);
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1, SupportModel=support), ...
    patworks.regression.PLS(NumComponents=3, Scale=false)});
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
fitted = fit(template, cal);
patworks.plot.regions(fitted, cal);
```

Selecting variables on all data and then cross-validating the reduced model
is the classic leak: it can make pure noise look predictive. Do not do it.
`VIPSelector` and `SRSelector` keep a model you have already fitted and are
therefore rejected by CV and searches; use `FoldPLSSelector`.

`FoldPLSSelector` takes its supporting model as `SupportModel=` (an unfitted
model value, as above) or as `ModelFactory=` (a function `@() ...` that
returns one). Prefer `SupportModel`: two selectors made with equal models
are equal (`isequal`), so a pipeline written out as code compares equal to
the one it reproduces; two anonymous functions never do.

| Selector | What decides the kept variables |
| --- | --- |
| `FoldPLSSelector(Method="vip")` | VIP of a PLS model fitted on the training fold; keeps scores strictly above `Threshold` (default 1) or the `TopK` best. `Method="sr"` and `"coefficient"` have no standard cut-off and need `Threshold` or `TopK` (`patworks:featureSelection:ThresholdRequired`) |
| `FoldPLSSelector(Method="sr")` | Selectivity ratio (explained / residual variance per variable) of the fold model |
| `FoldPLSSelector(Method="coefficient")` | Norm across responses of regression coefficients scaled by training predictor and response SDs; also accepts `RobustPLS`/`HuberPLS` support models |
| `IntervalPLSSelector` | Interval PLS run on the training fold with its own inner folds: one window (`Strategy="single"`), or windows added (`"forward"`) or removed (`"backward"`) one at a time |
| `CARSSelector` | Competitive adaptive reweighted sampling (below) |
| `CovSelSelector` | Sequential covariance with all responses (below) |
| `SPASelector(NumVariables=k)` | Successive projections: start at the largest centered column (or `StartIndex`), then repeatedly the column with the largest norm after projecting out earlier choices |
| `MCUVESelector(TopK=k)` | \|mean coefficient\| / SD over Monte Carlo training subsets |
| `RecursivePLSSelector` | Recursive PLS reweighting; keeps cumulative weights ≥ `Threshold` |

Selectors keep the original variable order and propagate the wavelength
axis; `getSupport` returns the mask and `FeatureScores` the scores. An empty
selection is possible and makes the next step fail. Tune the threshold, `TopK`
or support-model LVs with `gridSearch` like any other setting; compare
against a full-spectrum baseline on the same splits.

### CARS

Each round draws training samples without replacement (`SampleFraction`,
default 0.8, at least two units), fits a mean-centered PLS1 model
(`NumComponents`, default 2) on the surviving wavelengths, and ranks them by
|coefficient|. Round k of N keeps at most `round(p*(2/p)^((k-1)/(N-1)))`
wavelengths, then draws p wavelengths **with replacement** with probability
proportional to |coefficient|; those drawn at least once survive. The model
can therefore end with fewer wavelengths than scheduled. By default
(`StopIteration=[]`) all `NumIterations` rounds (default 50) are run and the
subset with the lowest RMSECV is returned, as in Li et al. (2009): an
internal `NumFolds`-fold (default 5, venetian blinds over rows or groups) CV
of mean-centred PLS with 1..`NumComponents` LVs, on the data given to `fit`
only, so the choice is relearned inside every outer training fold.
`BestIteration` is the round returned and `Path.RMSECV` the curve.
`StopIteration=K` skips the internal CV and returns the mask after round K;
the same seed gives the same first K rounds, so K can be tuned with
`gridSearch` instead (up to 0.18 the default was `StopIteration=1`, which
kept most wavelengths). `Path` records the target, eligible and
surviving counts, the PLS rank and the indices per round. One response only;
scale in an earlier step if units require it.

### CovSel

At each step CovSel picks the wavelength with the largest sum of squared
covariances with the current responses, then projects that wavelength's
direction out of all predictors and responses. `TopK` is the exact panel
size. Responses are centered and, by default (`ScaleResponses=true`), divided
by their training SD so that units do not decide the balance;
`ResponseWeights` multiplies each response's squared covariance (0 excludes
it). `SelectionOrder` and `Contributions` (one column per response) describe
the panel. A shared panel can help some analytes and hurt others; check each
response separately (`demoCovSelSelection` shows both on corn).

### MC-UVE and grouped resampling

`MCUVESelector` fits PLS (`NumComponents`) on `NumResamples` training
subsets and scores each variable as |mean coefficient| / sample SD of the
coefficient (maximum over responses). A nonzero constant coefficient scores
infinity, an all-zero one scores zero; constant predictors are excluded.
Choose `TopK` or a strict `Threshold`. No artificial noise variables are
added. For CARS and MC-UVE, `GroupField="Specimen"` draws whole specimens:
pass `SampleMetadata=struct('Specimen', ids)` to the CV or search so each fit
receives its own rows' IDs.

## Check selection stability

```matlab
covariance = @(X, y) abs((X - mean(X)).' * (y - mean(y)));
selector = @(X, y, ~) covariance(X, y) >= max(covariance(X, y)) / 2;
st = patworks.modelSelection.selectionStability(selector, cal, ...
    NumResamples=30);
patworks.plot.stability(st, cal);
```

`selectionStability` reruns any selection (here a simple covariance rule;
usually an `intervalPLSSearch` with its own inner folds) on seeded subsamples
(default 50 draws of 75 %, without replacement; `Groups` draws whole units)
and reports `SelectionFrequency` per variable, `MeanPairwiseJaccard` and
Nogueira's `ChanceAdjustedStability`. The plot shows how often each variable
was chosen, with the `Threshold` (default 0.8) as a dashed line. Variables
chosen in nearly every draw are robust; a region that appears only
sometimes is fragile. Frequencies are descriptive: they are neither p-values
nor prediction accuracy.

For the common case, a PLS on the subsample followed by a cut on VIP,
selectivity ratio or coefficient size, build the selector with
`plsSelectionWorkflow`:

```matlab
selector = patworks.modelSelection.plsSelectionWorkflow(Method="vip", ...
    NumComponents=3, TopK=40);
chosen = selector(cal.X, cal.Y);          % an ordinary selection on all rows
st = patworks.modelSelection.selectionStability(selector, cal, NumResamples=200);
```

`Method` is `"vip"` (default; `Threshold` 1 unless `TopK` is given), `"sr"`
or `"coefficient"` (|coefficient| × SD of the variable / SD of the
response); those two need a `Threshold` or a `TopK`. `Scale=true` autoscales
inside the PLS. The selection is that of `FoldPLSSelector`, and the function
works wherever a selector does. `selectionStability` recognises it and
scores all subsamples in one batched PLS1 run instead of one fit per
subsample: the subsamples, `Groups`, `Resamples` and `Seed` are unchanged
and so are the selections; `Execution.Reason` is `"batched-pls1"`. That
holds for one numeric response, double data and the selector passed
directly (not wrapped in another function); otherwise, and for subsamples
near a rank or stability limit, the selector is called as usual. See
[PERFORMANCE.md](PERFORMANCE.md#batched-pls1-resampling).

## Details

- **Factories.** A factory must return a new unfitted value every call;
  shared fitted state or a shared advancing random stream makes candidates
  dependent. Native augmenters need explicit integer seeds; global streams
  are rejected. All LV counts of one recipe in one fold share the same
  preprocessing realisation.
- **Metadata.** `Metadata` is passed unchanged to every fit; each
  `SampleMetadata` field must have one row per calibration sample and is
  sliced per split. Only top-level fields are sliced. The final refit gets
  all rows.
- **Scoring and weights.** `Scoring` takes a named metric or a callback
  `@(truth, prediction)` (`@(truth, prediction, weights)` with weights).
  Multi-response RMSE is the mean of the per-response RMSEs. `SampleWeights`
  affect evaluation only. Every search ranks by the pooled held-out score by
  default; `Aggregation="mean-fold"` ranks by the mean of the fold scores
  (the earlier default). See
  [VALIDATION.md](VALIDATION.md#report-rmsec-rmsecv-and-rmsep).
- **Defaults that changed.** Path and interval searches build PLS and
  PLS-DA with `Scale=false`, following the model defaults (earlier:
  `Scale=true`; pass `ModelOptions=struct('Scale', true)` for the old
  models), and pool the CV predictions (earlier: `Aggregation="mean-fold"`). `gridSearch` and `randomSearch` default to
  `Scoring="auto"` (RMSE or accuracy); they used `"rmse"` for every model.
- **Timing fields.** `Seconds` in path searches is the group time divided
  across component counts (`SharedGroupSeconds` holds the total); it is not
  an independent per-count timing. `Work` counts preprocessing and model
  fits.
- **Other estimators.** `gridSearch` accepts any native estimator or
  `compose.MatlabEstimator` (MATLAB SVM/tree engines, Statistics Toolbox).
  See [MODELS.md](MODELS.md).
- **Parallel execution** follows `NJobs` (default `"auto"`); results do not
  depend on the number of workers. See
  [PARALLEL_EXECUTION.md](PARALLEL_EXECUTION.md).
- **Batched PLS1.** For one response and a plain PLS (`Algorithm=1`,
  double), `plsPathSearch` solves all folds of a recipe at once when the
  recipe is empty or row-wise stateless (SNV, smoothing and derivatives along
  the spectrum, baselines, range selection: applied once to all rows; filters
  with `Dimension=1` and smoothers that choose their own `Lambda` are fitted
  per fold) and `MCUVESelector` batches
  its subsets; results agree with the per-fold fits to about 1e-12
  relative. `intervalPLSSearch`, `multiIntervalPLSSearch` and the round
  RMSECV of `CARSSelector` can share per-fold Gram matrices, but do so only
  where a cost model predicts a clear win over the per-fold fits (on the
  bundled studies it does not, so they run the per-fold fits). MSC, scaling
  steps and other fitted preprocessing keep the per-fold fits.
  `Work.PreprocessingFitCalls` counts a row-wise recipe once. A permutation
  test of a plain PLS is fastest with `plsCVWorkflow`, a stability
  selection with `plsSelectionWorkflow`. See
  [PERFORMANCE.md](PERFORMANCE.md#batched-pls1-resampling).

## References

- Nørgaard, L., Saudland, A., Wagner, J., Nielsen, J.P., Munck, L.,
  Engelsen, S.B. (2000). Interval partial least-squares regression (iPLS): a
  comparative chemometric study with an example from near-infrared
  spectroscopy. *Applied Spectroscopy* 54, 413–419.
- Li, H., Liang, Y., Xu, Q., Cao, D. (2009). Key wavelengths screening using
  competitive adaptive reweighted sampling method for multivariate
  calibration. *Analytica Chimica Acta* 648, 77–84.
  [doi:10.1016/j.aca.2009.06.046](https://doi.org/10.1016/j.aca.2009.06.046)
- Roger, J.M., Palagos, B., Bertrand, D., Fernandez-Ahumada, E. (2011).
  CovSel: variable selection for highly multivariate and multi-response
  calibration. *Chemometrics and Intelligent Laboratory Systems* 106,
  216–223. [doi:10.1016/j.chemolab.2010.10.003](https://doi.org/10.1016/j.chemolab.2010.10.003)
- Araújo, M.C.U., Saldanha, T.C.B., Galvão, R.K.H., Yoneyama, T., Chame,
  H.C., Visani, V. (2001). The successive projections algorithm for variable
  selection in spectroscopic multicomponent analysis. *Chemometrics and
  Intelligent Laboratory Systems* 57, 65–73.
- Cai, W., Li, Y., Shao, X. (2008). A variable selection method based on
  uninformative variable elimination for multivariate calibration of
  near-infrared spectra. *Chemometrics and Intelligent Laboratory Systems*
  90, 188–194. [doi:10.1016/j.chemolab.2007.10.001](https://doi.org/10.1016/j.chemolab.2007.10.001)
- Nogueira, S., Sechidis, K., Brown, G. (2018). On the stability of feature
  selection algorithms. *Journal of Machine Learning Research* 18(174), 1–54.
- Cawley, G.C., Talbot, N.L.C. (2010). On over-fitting in model selection
  and subsequent selection bias in performance evaluation. *Journal of
  Machine Learning Research* 11, 2079–2107.

## See also

- [VALIDATION.md](VALIDATION.md) — CV designs, nested CV around a whole
  search, test sets.
- [PREPROCESSING.md](PREPROCESSING.md) — what each correction does.
- [DIAGNOSTICS.md](DIAGNOSTICS.md) — outliers and influence of the chosen
  model.
- [UNCERTAINTY.md](UNCERTAINTY.md) — bootstrap bands on coefficients and VIP.
- Learn: [Beer PLS calibration](../examples/learn/beerPLSCalibration.m),
  [Beer interval selection](../examples/learn/beerIntervalSelection.m),
  [Beer selection stability](../examples/learn/beerSelectionStability.m),
  [Beer pipeline screening](../examples/learn/beerPipelineScreening.m),
  and the [tablets walkthrough](../examples/tabletsChemometricWalkthrough.m)
  (sections 4, 7 and 8).
- Demos: `demoPipelineTuning`, `demoBeerTuning`, `demoPipelineScreening`,
  `demoWavelengthSelection`, `demoFoldSelection`, `demoCARSSelection`,
  `demoCovSelSelection`, `demoSelectionStability`, `demoSearchExecution`.
