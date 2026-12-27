# Validating a calibration: cross-validation, nested CV and test sets

A calibration error is only honest if the samples it is computed on played no
part in building the model. Cross-validation (CV) refits the whole pipeline
on part of the calibration set and predicts the rest; a test set is never
used for any decision. The rule that matters most: **anything that learns
from data — centering, scaling, scatter correction, variable selection, the
number of latent variables (LVs) — is fitted inside the training folds**, and
replicates of one specimen (or scans of one batch) stay in the same fold.

## Which one do I use?

| Design | Use it when | Call |
| --- | --- | --- |
| Venetian blinds | Rows are in an arbitrary or sorted-by-response order; every fold should span the range | `makeSplits(n, Method="venetian", NumFolds=5)` |
| Contiguous blocks | Neighbouring rows are related (acquisition order) and you want whole blocks held out | `makeSplits(n, Method="contiguous", NumFolds=5)` |
| Random K-fold, repeated | Rows are exchangeable; you want to see the spread over partitions | `makeSplits(n, Method="random", NumFolds=5, NumRepeats=10, Seed=1)` |
| Leave-one-out | Very few samples (or few specimens with `Groups`) | `makeSplits(n, Method="loo")` |
| Grouped | Replicate scans, specimens, batches or runs must stay together | `makeSplits(n, Method="group", Groups=g, NumFolds=5)` |
| Stratified | Every fold should contain every class | `makeSplits(n, Method="stratified", Labels=c, NumFolds=5)` |
| Predefined | The study already defines the folds | `makeSplits(n, Method="predefined", FoldIDs=f)` |
| Forward in time | The model must predict future rows from past rows | `makeSplits(n, Method="time", NumFolds=3, InitialTrainSize=40, TestSize=10, Gap=2)` |
| Forward in batches | The model must predict future batches | `makeSplits(n, Method="group-time", Groups=b, NumFolds=3, InitialTrainSize=5, TestSize=2, Gap=1)` |
| Repeated holdout | Monte Carlo CV with a fixed test fraction | `makeSplits(n, Method="holdout", TestFraction=0.2, NumRepeats=20)` |
| Nested CV | You need an error estimate for a procedure that also tunes itself | `nestedValidate(searchFcn, X, y, Splits=s)` |
| Representative test set | You must split one collection into calibration and test | `selectSamples(X, k, Method="kennard-stone")` |

All calls are in `patworks.modelSelection`. Plot a design with
`patworks.plot.splits` and compare designs with `patworks.plot.cvSchemes`.

## Worked example

Validate a 4-LV PLS model for beer extract with venetian blinds, then report
RMSEC, RMSECV and RMSEP.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
patworks.plot.splits(splits, cal);

template = patworks.Pipeline({patworks.preprocessing.SavGol(Window=11, PolyOrder=2), ...
    patworks.regression.PLS(NumComponents=4)});
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
cv.Score                                             % pooled RMSECV (the default)
model = fit(template, cal);

patworks.plot.predicted(model, cal, cal, Predictions={[], cv.OutOfFoldPredictions}, ...
    Names=["calibration" "cross-validation"]);     % RMSEC and RMSECV
patworks.plot.predicted(model, cal, test);           % RMSEC and RMSEP
```

The split plot has one row per fold: blue samples train, orange samples are
predicted. In the predicted plots, RMSEC (the refitted model on its own
calibration set) is the most optimistic number; RMSECV is the honest estimate
for the calibration population; RMSEP on the test set is the one to report
for future samples. A large gap between RMSEC and RMSECV means the model is
fitting noise.

## Choose a CV design

Choose the unit of independence first, then the fold pattern. Replicate
scans of one specimen belong in one fold; otherwise the model is tested on a
sample it has already seen and RMSECV is too low.

```matlab
g = patworks.datasets.load("glucose");
patworks.plot.cvSchemes(g, ["venetian" "contiguous" "random" "group"], ...
    GroupBy="Batch", NumFolds=4);
```

`cvSchemes` draws one row per design, coloured by the fold in which each
sample is tested. Above 350 samples, as here, each fold gets its own lane
within the row and each column stands for a few neighbouring samples. With
`GroupBy`, each row label counts the batches that
appear in both training and test of some split; for a grouped design that
count must be zero. Here only `"group"` keeps the batches intact. The label must
also name the independent material: this study has a `Set` column as well, and
grouping by it would leave [spectra of the same batches on both
sides](DATA.md#load-a-bundled-study). The lesson
[Glucose validation design](../examples/learn/glucoseValidationDesign.m) shows
what that does to RMSECV.

- **Groups** are indivisible. Pass the same `Groups` vector to
  `crossValidate`, `gridSearch` or `nestedValidate` as well: they then reject
  any split in which a group is on both sides before fitting (they check the
  folds, they do not build them; the error message points to
  `makeSplits(n, Method="group", Groups=g)`).
- **Labels** are strata: the pattern restarts within each class, so every
  fold contains every class. A group must belong to a single class, and each
  class needs at least as many units as folds.
- **FoldIDs** with `Method="predefined"` define the whole plan (text,
  categorical or numeric; one fold per distinct value, in order of first
  appearance). With another method, `FoldIDs` locks units to folds: 0 means
  automatic, 1..K fixes the fold. Locking one replicate locks its whole group.
- Hold a class out **whole** by using it as a group; keep it **in every
  fold** by using it as a label.

## Validate on future samples

For process data the question is usually "does a model built on the past
predict the future?". Sort rows chronologically first, then:

```matlab
s = patworks.modelSelection.makeSplits(36, Method="time", ...
    NumFolds=4, InitialTrainSize=12, TestSize=4, Gap=2);
patworks.plot.splits(s, 36);
```

Training windows expand and always end before their test block; `Gap` rows
between them are unused (purple in the plot) so that autocorrelated
neighbours do not leak. `Method="group-time"` does the same with whole
batches: start with `InitialTrainSize` batches, skip `Gap` batches, test the
next `TestSize`. Batches of unequal size are fine; order the rows by
acquisition. Random CV on time-ordered data answers a different, easier
question. Repeated time splits are rejected.

## Report RMSEC, RMSECV and RMSEP

| Error | Predictions | What it estimates |
| --- | --- | --- |
| RMSEC | Final model on its own calibration samples | Fit quality; always optimistic |
| RMSECV | Out-of-fold predictions of the calibration samples | Prediction error for the calibration population, *if* nothing outside the folds learned from data |
| RMSEP | Final model on an independent test set | Prediction error for future samples like the test set |

```matlab
stats = patworks.metrics.regressionStatistics([cal.Y; cal.Y; test.Y], ...
    [predict(model, cal); cv.OutOfFoldPredictions; predict(model, test)], ...
    Cohorts=[repmat("Calibration", cal.NumSamples, 1); ...
             repmat("CV", cal.NumSamples, 1); repmat("Test", test.NumSamples, 1)]);
stats.Summary(:, ["Cohort" "N" "RMSE" "ReferenceSD" "RPD" "SEP" "Bias" "Slope" "R2"])
```

State which aggregate you report:

- `PooledScore` scores all held-out predictions together. Pooled RMSE is the
  classical RMSECV, and it is what `Score` holds by default
  (`Aggregation="pooled"`, used whenever `Scoring` is a metric name or a
  callback). With leave-one-out it is the only sensible choice: the mean of
  single-row RMSEs is the mean absolute error, and R² per singleton fold is
  undefined.
- `MeanScore` gives each fold one vote (mean of the fold scores;
  `Aggregation="mean-fold"`). With unequal folds it differs from the pooled
  value. `Scoring="model"` (the estimator's own `score`) can only be
  averaged over folds, so it keeps `"mean-fold"`.
- `Score` is whichever of the two `Aggregation` selects; the result records
  the `Scoring` and `Aggregation` that were used.

`OutOfFoldPredictions` is filled only when every row is tested exactly once.
For repeated or partial designs use `PooledSampleIndices`, `PooledTruth` and
`PooledPredictions` (every test appearance), or `SplitPredictions` per split.
Predictions are never averaged across repeats for you. SEP, slope, Syx and
bootstrap intervals are in [UNCERTAINTY.md](UNCERTAINTY.md).

### Compare RPDC, RPDCV and RPDP

RPD (ratio of performance to deviation) is the sample SD of the reference
values divided by the prediction error on the same rows. PATworks uses
**SD/RMSE** by default and labels it that way in every table, report and
window; `Denominator="sep"` gives **SD/SEP** instead. For N equally weighted
pairs

```text
SD   = sqrt( sum((y - mean(y)).^2) / (N - 1) )
RMSE = sqrt( sum((yhat - y).^2) / N )
RPD  = SD / RMSE                  (SD/SEP with Denominator="sep")
```

With sample weights w (normalised to sum 1) the SD divides
`sum(w.*(y - ybar).^2)` by `1 - sum(w.^2)`, the effective-count form of
N − 1 that SEP also uses, and RMSE is `sqrt(sum(w.*(yhat - y).^2))`. Both
terms come from the shared metrics kernel (exact power-of-two rescaling about
a local origin), so the ratio does not depend on the units or on a large
common offset. A constant prediction bias counts towards RMSE.

| Ratio | Numerator | Denominator |
| --- | --- | --- |
| RPDC | SD of calibration references | RMSEC |
| RPDCV | SD of pooled out-of-fold references | RMSECV |
| RPDP | SD of held-out test references | RMSEP |

```matlab
rpdc = patworks.metrics.rpd(cal.Y, predict(model, cal));
rpdcv = patworks.metrics.rpd(cv.PooledTruth, cv.PooledPredictions);
[rpdp, detail] = patworks.metrics.rpd(test.Y, predict(model, test));
disp([rpdc, rpdcv, rpdp])
disp(detail.ReferenceSD)
```

The same labels work with `patworks.metrics.evaluate`. You supply the matching
pairs. The label alone cannot determine whether a prediction was out of fold.
With repeated CV, N counts pooled prediction pairs including repeats. With
partial CV, only tested rows contribute. Use pooled predictions before dividing,
since single-observation folds have no sample SD. Report the independent
specimen count separately when there are replicate scans.

RPD is unitless. Converting both inputs to another unit preserves the ratio,
but changing the sampled range can change it. With an RMSEP of 1, an SD of 2
gives RPDP 2 and an SD of 8 gives RPDP 8. Compare models on a common test set
and report N, reference SD and absolute error alongside each ratio. For a
bias-corrected denominator, specify `Denominator="sep"` and label that
convention explicitly (SD/SEP). It can hide systematic prediction bias.
`regressionStatistics`, `patworks.report.calibration`, `patworks.plot.predicted`,
`summarizeWorkflow` and the app windows (Model, Compare, Validation, Predict
and the Workbench Summary) report SD/RMSE.

An exact fit (zero error) gives `RPD = Inf`, and `NaN` when the references
are constant as well. `rpdsep` is also infinite when the predictions differ
from the references only by a constant offset (SEP 0 while RMSE > 0).
`patworks.report.calibration` treats an RMSE below 1e-12 times the largest
absolute reference as exactly 0, so it shows RPD Inf next to an RMSE of 0.
`evaluate`, `regressionStatistics`, `summarizeWorkflow`, `plot.predicted`
and the windows divide by the computed RMSE, so the same near-exact fit
there shows a very large finite RPD. `crossValidate` and the searches
cannot rank an infinite score, so `Scoring="rpd"` or `"rpdsep"` stops with
`patworks:modelSelection:InvalidScore` when any scored fold (or the pooled
predictions) has a zero denominator; use `Scoring="rmse"` there.

## Estimate the error of a tuned model: nested CV

If CV also chose the preprocessing, the variables or the number of LVs, the
best CV score is a *selection* score: it is optimistically biased (Varma and
Simon 2006). Nested CV repeats the whole selection inside each outer training
set and predicts the outer test rows with the model that inner search chose.

```matlab
search = @(Xt, yt, inner, ctx) patworks.modelSelection.plsPathSearch( ...
    @(~) patworks.preprocessing.SNV(), struct('Name', "SNV"), 1:8, Xt, yt, ...
    Splits=inner, Metadata=ctx.Metadata, SampleMetadata=ctx.SampleMetadata, ...
    SampleWeights=ctx.SampleWeights, NJobs=1);
outer = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, NumRepeats=3, Seed=42);
nested = patworks.modelSelection.nestedValidate(search, cal, ...
    Splits=outer, NumInnerFolds=4, Seed=2300);
nested.Score                                         % pooled outer RMSE of the procedure
cellfun(@(s) s.BestNumComponents, nested.Searches)   % LVs chosen per outer split
patworks.plot.splits(nested, cal);
```

How to read it:

- Nested CV evaluates the **selection procedure**, not one model. The LV
  counts chosen per outer split show how stable the choice is; their spread
  is descriptive.
- For deployment, run the same search once on all calibration data and use
  its `BestEstimator`. Do not pick the outer split with the lowest error.
- Inner `BestScore` and outer `Score` answer different questions.
  Outer models are trained on fewer rows, so the outer estimate is slightly
  pessimistic for the final model; it is not a guarantee of future
  performance.
- Repeats share samples; their spread shows sensitivity to the partition,
  not independent replication.

The search callback receives `(Xtrain, ytrain, innerSplits, context)` and
must return a struct whose `BestEstimator` is fitted on those rows only.
Every search in `patworks.modelSelection` does, `screenPLS` included
([MODEL_SELECTION.md](MODEL_SELECTION.md#how-good-is-the-whole-screen-nested-cv)).
`context` holds the training slices of `SampleMetadata` and `SampleWeights`,
static `Metadata`, training `Groups`, the seed and the original training row
numbers; forward them to the search. Outer test rows are never passed to the
callback; do not capture them (or anything fitted on all data) in the closure.

Inner designs:

- Default inner folds are deterministic K-folds (`NumInnerFolds`, default 3)
  that respect `Groups`. They are **not** stratified.
- `InnerDesign=struct('Method', "venetian", 'NumFolds', 3, ...)` applies any
  `makeSplits` design inside each outer training set. Supply `Labels` and
  `FoldIDs` in original row order; they are sliced for you. For future
  batches use `InnerDesign=struct('Method', "group-time", 'NumFolds', 2,
  'InitialTrainSize', 3, 'TestSize', 1, 'Gap', 1)` with `Groups=batch` (this
  needs at least six whole batches in every outer training set) and build
  the outer splits with `Method="group-time"` too.
- `InnerSplitsFcn(Xtrain, ytrain, context)` returns custom local indices,
  for example stratified inner folds for classification:
  `@(Xt, yt, ctx) patworks.modelSelection.makeSplits(size(Xt, 1), Method="stratified", Labels=yt, Groups=ctx.Groups, NumFolds=3, Seed=ctx.Seed)`.
- `InnerSplitsOriginal` maps inner training, gap and test rows back to the
  original rows; `patworks.plot.splits(nested, cal)` shows the outer plan.

Any search that returns `BestEstimator` can be nested: `plsPathSearch`,
`gridSearch`, `randomSearch`, `intervalPLSSearch`, `multiIntervalPLSSearch`
or your own function (see [MODEL_SELECTION.md](MODEL_SELECTION.md)).

## Choose a test set

A test set should be independent of everything used for calibration and
model choice: other specimens, ideally other batches or later production.
When you must split one collection, `selectSamples` picks a calibration set
that covers the spectral space and leaves the rest for testing:

```matlab
[calRows, design] = patworks.modelSelection.selectSamples(d.X, 40, Method="kennard-stone");
testRows = design.TestIndices;
```

- `"kennard-stone"` (default) starts with the farthest pair and repeatedly
  adds the row whose nearest selected neighbour is farthest away. It puts
  extremes in calibration, so the test set is interpolation only.
- `"duplex"` alternates the farthest pairs between calibration and test, so
  both sets span the space.
- `Groups` makes groups indivisible; the count then counts **groups**, and
  distances use group centroids. `IncludedRows` restricts the eligible rows
  without renumbering. `Scale=true` standardises columns first; the default
  uses raw spectral distances.
- Ties go to the lowest row; selection never uses the random stream.
  Indices are returned in original row order; `design.SelectionOrder` keeps
  the coverage order.

A designed split is not a random prospective sample: report it as such.

## Details

### Split arrays

`makeSplits` returns a struct array with one element per split:
`TrainIndices`, `TestIndices` and, for time designs, `GapIndices`, plus
`Repeat` and `Fold` for repeated designs. Indices are original row numbers.
Any struct array with valid `TrainIndices`/`TestIndices` can be passed as
`Splits`. Supply either `Splits` or `FoldIDs`, never both; a `FoldIDs` vector
on its own is a complete fold column (numeric IDs in sorted order, text in
order of first appearance).

- `contiguous` folds differ in size by at most one unit; training includes
  the blocks on both sides.
- `venetian` with `BlockSize=b` tests blocks of b consecutive units: fold 1
  of 4 with `b=2` tests units 1-2, 9-10, 17-18, ...
- `loo` tests one row (or one group) per split; explicit LOO plans store a
  training index vector per split, so memory grows with n².
- `random`, `kfold`, `stratified`, `group` and `holdout` use a local random
  stream (`Seed`, default 2300); the global RNG is untouched. `NumRepeats`
  applies to randomized designs only.
- In ordered designs a group's first row decides its position, so
  interleaved replicates can look non-contiguous on the sample axis.
- A fold that a lock leaves empty is repaired by moving the last unlocked
  unit of the most populated eligible fold within the same stratum;
  contradictory locks raise an error.

### What a CV result holds

`crossValidate` returns the splits, `SplitPredictions`, `TestIndices`,
`TestCounts`, `FoldScores`, `MeanScore`, `PooledScore`, `Score` and, for a
complete partition, `OutOfFoldPredictions`. `ReturnModels=true` keeps the
fitted model per split; `ReturnIndices=true` keeps the indices. Searches keep
the CV of their winner in `BestCV`. Scoring: `"auto"` (the default of
`crossValidate`, `imputedCrossValidate`, `gridSearch`, `randomSearch` and
`nestedValidate`: `"rmse"` for regressors, `"accuracy"` for classifiers such
as PLSDA, SIMCA, SVMDA or a pipeline ending in one, or when the responses are
labels), a named metric (`"rmse"`, `"mae"`, `"r2"`, `"accuracy"`,
`"balancedAccuracy"`, ...), `"model"` (the estimator's own `score`, R² for
PLS) or a callback `@(truth, prediction)` (or with weights).
With several response columns a named metric is the mean of the per-response
values, so a pooled RMSE over responses in different units (corn's moisture,
oil, protein and starch) ranks models by a unit-mixed number: validate and
search one response at a time, or pass a callback that weights them.
`SampleWeights` affect evaluation only. `SampleMetadata` fields are sliced by row for each split. `Metadata`
reaches every split whole, except `SampleIDs` and column vectors with one
entry per row, which are sliced like `SampleMetadata`. Pass the data as
`SpectralData` (`crossValidate(pipe, cal, Splits=s)`): its axis then reaches
every fold, so axis-unit steps (`RangeSelector(Start=1100, End=1700)`) keep the
same nanometres as in `fit(pipe, cal)`, and its `SampleIDs` are sliced.
An explicit `Direction` that contradicts the metric chosen by `Scoring="auto"`
raises `patworks:modelSelection:DirectionConflict` (`gridSearch`,
`randomSearch`, `permutationTest`).

### Defaults and how to get the earlier ones

| Setting | Default | Earlier default (pass it to reproduce older numbers) |
| --- | --- | --- |
| `Scoring` of `crossValidate` | `"auto"`: RMSE for regressors, accuracy for classifiers | `Scoring="model"` (R² for PLS) |
| `Aggregation` of `crossValidate`, the searches and `nestedValidate` | pooled over all held-out predictions (`"mean-fold"` for `Scoring="model"`) | `Aggregation="mean-fold"` |
| `Direction` of `permutationTest` | `"auto"`: from the `Scoring` of the result the workflow returns | `Direction="maximize"` |

Every named metric and callback can be pooled: accuracy and balanced
accuracy pooled are computed over all out-of-fold predictions, R², SEP and
slope pooled over all held-out rows. Only `Scoring="model"` cannot be pooled.

`plsdaPathSearch` defaults to `Scoring="balancedAccuracy"`, while
`crossValidate`, `gridSearch` and `nestedValidate` with `Scoring="auto"` use
plain accuracy for classifiers. Pass `Scoring="balancedAccuracy"` (or
`"balanced-accuracy"`; metric names ignore case) to the others when classes
are unbalanced, so that the CV estimate and the search optimise the same
quantity. In `plsPathSearch` and the interval searches `Scoring="auto"` and
`Aggregation="auto"` are the spelled defaults and mean `"rmse"` and
`"pooled"`.

`Scoring="mcc"` ranks and validates classifiers by the Matthews correlation
coefficient (`patworks.metrics.matthewsCorrelation`): 1 is perfect, 0 is
chance, and it uses all four cells of each class's confusion table, so it
stays honest with unequal classes. Two classes use (TP·TN − FP·FN) /
√((TP+FP)(TP+FN)(TN+FP)(TN+FN)) (Matthews 1975); more classes use
Gorodkin's R_K (2004), (c·s − Σ p_k t_k) / √((s² − Σ p_k²)(s² − Σ t_k²)) from
the confusion matrix (c correct, s total, p_k predicted and t_k true counts
of class k), which equals the binary formula for two classes. MCC is NaN
when every prediction (or every true label) falls in one class: the
correlation is then 0/0. scikit-learn's `matthews_corrcoef` returns 0 there;
PATworks keeps the NaN, so a degenerate candidate cannot be ranked (it is
recorded as failed in a search). Keep the default pooled aggregation with
MCC: a small fold that predicts one class only has no MCC of its own.

Per-class figures of merit:
`patworks.metrics.classificationReport(cv.PooledTruth, cv.PooledPredictions)`
gives each class's support, sensitivity (recall), specificity, precision, F1 and
MCC (that class against all others), with accuracy, balanced accuracy, macro
F1 and the overall MCC. A prediction `""` (a strict SIMCA
model that accepts no class or several) counts as not assigned. For SIMCA,
pass the acceptance matrix instead, `classificationReport(y, M,
Classes=model.Classes)`, where `M` is the `Membership` field of
`diagnostics(model, X)`: every
class model is then judged on its own (own members accepted, all other
samples rejected, as in authentication), and samples accepted by several
classes or none are counted. `patworks.app.Classification` shows this report
beside the confusion matrix.

Default folds: `makeSplits` and `plot.cvSchemes` make 5 folds; inner folds of
`nestedValidate` and `PredictionEnsemble` default to 3. `screenPLS` is the
only search with an implicit design (5 venetian folds); every other search
needs `Splits` or `FoldIDs`.

### Missing predictor values

`crossValidate` rejects `NaN` in X (`MATLAB:validators:mustBeFinite`)
unless the template fits with missing values itself:

- `PLS` or `PLSDA` with `MissingX="em"` (iterative imputation with the
  model; [MODELS.md](MODELS.md#gaps-in-the-calibration-data-em-imputation)),
  or a factory returning one;
- a `Pipeline` whose first step is such a model, a `PCA(MissingX="em")`, or
  a `FittedImputer` or `PCAImputer`. Later steps receive what the first step returns, so a
  step that needs finite data cannot come before it.

The imputation is part of the fitted model, so it is learned on each
training fold only: the test rows of a fold never enter its imputation,
centring or loadings. The test rows with gaps are then predicted by
trimmed score regression from the fold's model (the default of a model
fitted with `MissingX="em"`), complete test rows by the ordinary
prediction. The result is the same as a manual loop of `fit` on the
training rows and `predict` on the test rows.

<!-- not run: template for your own data -->
```matlab
pls = patworks.regression.PLS(NumComponents=3, MissingX="em");
cv = patworks.modelSelection.crossValidate(pls, XwithNaN, y, FoldIDs=folds, NJobs=1);
```

Each fold records whether its EM imputation converged: `cv.EMConverged`
holds one logical per fold and `cv.EMConvergence` one row per fold and
`MissingX="em"` stage (every such step of a `Pipeline`, a `PCAImputer` and
the final estimator included) with `Converged`, `TerminationReason`, `NumIterations`,
`LastRelativeChange`, `MaxAbsImputed` and `MaxAbsObserved`. A fold that
stops at `MaxIterations` warns `patworks:missing:NotConverged` naming the
fold. `crossValidate` still returns the score: agreement with a manual loop
does not show that the imputation worked, because both stop at the same
limit. Check `EMConverged`, or compare imputed cells with known values you
masked yourself.

`imputedCrossValidate` (any model, a `FittedImputer` refitted per fold) is
the alternative for models that cannot fit with gaps. `gridSearch` and
`randomSearch` accept gapped X (each candidate checked on its own) and count a candidate with a
non-converged EM fold as failed (`patworks:modelSelection:EMNotConverged`;
opt out with `AllowNonconvergedEM=true`); see
[MODEL_SELECTION.md](MODEL_SELECTION.md#missing-predictor-values-and-em-convergence).
`nestedValidate` passes gapped X to its search. `plsPathSearch` and
`screenPLS` still need finite X.

### Uncertainty of a CV estimate

There is no unbiased estimator of the variance of K-fold CV (Bengio and
Grandvalet 2004). Report fold-to-fold or repeat-to-repeat spread as
descriptive variation, not as a confidence interval. To compare two models,
compare their paired predictions on the same splits
([PAIRED_MODEL_COMPARISON.md](PAIRED_MODEL_COMPARISON.md)).

### Execution and reproducibility

Searches and CV default to `NJobs="auto"`: with Parallel Computing Toolbox
they start or reuse a pool and run candidates or folds in parallel;
otherwise they run serially. `NJobs=1` (or `[]`) forces serial execution,
including nested calls. Results, rankings, tie order and fold seeds do not
depend on the number of workers, and the caller's global RNG state is
restored. An existing pool is reused, never resized. Callbacks, factories and
scoring functions must be deterministic and must not share mutable state;
native augmenters need explicit integer seeds. Small problems are often
faster in serial. `Execution` in each result records what actually ran. See
[PARALLEL_EXECUTION.md](PARALLEL_EXECUTION.md).

Leave-one-out and repeated K-fold CV of a plain PLS1 (`plsPathSearch` with no
or row-wise stateless preprocessing, `MCUVESelector`, `mccvOutlierMap`,
`bootstrapPLS`, `selectionStability` with `plsSelectionWorkflow`) solve all
folds or resamples in one batched run; `Execution.Reason` is then
`"batched-pls1"` and the run is serial. Results agree with the per-fold fits
to about 1e-12 relative. Interval searches and `CARSSelector` take a batched
route only where it is predicted to be clearly faster. For a
permutation test of a plain PLS use `plsCVWorkflow` (an ordinary
cross-validation workflow that `permutationTest` evaluates in the same
batched way; [UNCERTAINTY.md](UNCERTAINTY.md#a-fast-permutation-test-for-a-plain-pls)).
`patworks.internal.fastPLS1("off")` switches the batched engines off; see
[PERFORMANCE.md](PERFORMANCE.md#batched-pls1-resampling).

### Seeds and their defaults

Every function or class that draws random numbers takes `Seed` (since 0.19;
the earlier name `RandomState=` was removed in 0.20, see
[Upgrading from 0.19](INSTALLATION.md#upgrading-from-019)). The same seed gives
the same result for any `NJobs`. The defaults differ, because changing them
would change published numbers:

| Default `Seed` | Used by |
| --- | --- |
| 2300 | `crossValidate`, `imputedCrossValidate`, `gridSearch`, `randomSearch`, `screenPLS`, `nestedValidate`, `plsPathSearch`, `plsdaPathSearch`, `intervalPLSSearch`, `multiIntervalPLSSearch`, `makeSplits`, `permutationTest`, `selectionStability`, the explain functions, `VSN`, `PARAFAC`/`NPLS` and most other seeded functions |
| 0 | `PCA` (randomized solver), `RobustPCA`, `MCR`, `TSNE`, `UMAP`, `RobustPLS`, `bootstrapPLS`, `bootstrapPCA` |
| `[]` (the shared augmentation stream, see `seedGlobalRandomState`) | the augmenters (`AddNoise`, `BaselineShift`, ...) |
| 271, 380, 150 | `ConsistencyRegressor`, `StreamingRX`, `assessMethodPerformance` |

In the searches and CV, fold *k* runs with MATLAB's global stream seeded
`Seed+k-1`, and the caller's stream is restored afterwards. Results echo the
seed they used in a `Seed` field.

## References

- Varma, S., Simon, R. (2006). Bias in error estimation when using
  cross-validation for model selection. *BMC Bioinformatics* 7, 91.
  [doi:10.1186/1471-2105-7-91](https://doi.org/10.1186/1471-2105-7-91)
- Filzmoser, P., Liebmann, B., Varmuza, K. (2009). Repeated double cross
  validation. *Journal of Chemometrics* 23, 160–171.
  [doi:10.1002/cem.1225](https://doi.org/10.1002/cem.1225)
- Cawley, G.C., Talbot, N.L.C. (2010). On over-fitting in model selection
  and subsequent selection bias in performance evaluation. *Journal of
  Machine Learning Research* 11, 2079–2107.
  [jmlr.org/papers/v11/cawley10a](https://jmlr.org/papers/v11/cawley10a.html)
- Bengio, Y., Grandvalet, Y. (2004). No unbiased estimator of the variance
  of K-fold cross-validation. *Journal of Machine Learning Research* 5,
  1089–1105. [jmlr.org/papers/v5/grandvalet04a](https://jmlr.org/papers/v5/grandvalet04a.html)
- Kennard, R.W., Stone, L.A. (1969). Computer aided design of experiments.
  *Technometrics* 11, 137–148.
- Snee, R.D. (1977). Validation of regression models: methods and examples.
  *Technometrics* 19, 415–428.

## See also

- [MODEL_SELECTION.md](MODEL_SELECTION.md) — choosing LVs, preprocessing and
  variables inside these designs.
- [UNCERTAINTY.md](UNCERTAINTY.md) — SEP, bias, slope, intervals and method
  performance.
- [VALIDATION_REPORTS.md](VALIDATION_REPORTS.md) and
  [PAIRED_MODEL_COMPARISON.md](PAIRED_MODEL_COMPARISON.md) — HTML reports and
  paired model comparison.
- [PARALLEL_EXECUTION.md](PARALLEL_EXECUTION.md) — workers and `Execution`.
- Learn: [Beer PLS calibration](../examples/learn/beerPLSCalibration.m)
  (RMSEC, RMSECV and RMSEP), [Beer interval selection](../examples/learn/beerIntervalSelection.m)
  (nested validation of a whole procedure).
- Demos: `demoCrossValidationDesigns` (stratified blinds, locks, temporal
  gaps, pooled error), `demoPLSValidation`, `demoSelectionExpansion`,
  `demoParallelWorkflows`.
