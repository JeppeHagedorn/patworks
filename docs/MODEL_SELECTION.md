# Selecting preprocessing and models

The native model-selection helpers compare fresh pipelines on identical
validation splits. They support native predictors/classifiers, including
PLS/PLSDA, and optional `compose.MatlabEstimator` SVM/tree engines.
External vendor adapters are retired; no Python is needed.

For contiguous blocks, venetian blinds, leave-one-out, random and predefined
folds, see [cross-validation designs](CROSS_VALIDATION.md). The guide also
covers fixed assignments, physical replicate groups, within-class patterns,
split plots and ranking by pooled held-out score.

## Choose the PLS component count

`plsPathSearch` and `plsdaPathSearch` accept an optional absolute `ScoreTolerance`.
Set it in the chosen score's units before looking at the external test set.
For RMSE in degrees Plato, `ScoreTolerance=0.05` chooses the fewest components
within 0.05 degrees of the best calibration CV score. Among candidates at
that count, the best score wins. Omitting the tolerance retains the usual
best-score rule. `BestEstimator` and `BestCV` describe the selected model.
`OptimalScore` and `OptimalNumComponents` describe the unadjusted optimum.

```matlab
result = demoWavelengthSelection;
result.Metrics
result.SelectedWavelengths
% For another completed PLS or PLS-DA component search:
[fig,view] = patworks.plotting.plotPLSComponentSelection(result.Search);
```

The plot shows a curve for each preprocessing or selection option on the
same splits. The diamond marks the optimal score, the dot marks the selected
model and the dashed line shows the tolerance. A subtitle flags an optimum
at the upper search limit. Re-run the complete choice inside each outer fold
to estimate performance when a separate holdout is unavailable.

## Regression example

```matlab
patworks.setup
addpath('examples')
result = demoPipelineTuning;
ranked = sortrows(result.Search.Results,{'Rank','Candidate'});
fitted = result.Search.BestEstimator;
```

This demo compares a compact set of SNV/EMSC/optional VSN, SavGol/Whittaker
and PLS component settings. Whole replicate groups remain together in both
the held-out test set and calibration CV. Its small settings illustrate
the workflow; they are not universal recommendations.

For your own calibration data:

```matlab
candidates = patworks.modelSelection.parameterGrid( ...
    struct('Components',[2 4 6],'Window',[7 11 21]));
factory = @(p) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol( ...
        Window=p.Window,PolyOrder=2), ...
    patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=p.Components)});
splits = patworks.modelSelection.makeSplits(size(Xcal,1), ...
    Method='group',Groups=sampleGroups,NumFolds=5,Seed=2300);
search = patworks.modelSelection.gridSearch(factory,candidates,Xcal,ycal, ...
    Splits=splits,Scoring='rmse');
yhat = search.BestEstimator.predict(Xtest);
testRMSE = patworks.metrics.rmse(ytest,yhat);
```

Only calibration data enter search. A fresh constructor runs for every
candidate/split and for the final refit. Choose component counts that fit
the smallest training fold. Conditional settings can be supplied directly
as a struct array instead of forming every Cartesian combination.

`Results` retains original candidate order and includes `SelectionScore`,
`MeanScore`, `PooledScore`, `Rank`, `Status`, `Seconds` and failure details.
For pooled held-out RMSE (including leave-one-out), pass
`Scoring="rmse",Aggregation="pooled"` to the search. Ranking minimizes
RMSE/MSE/MAE and maximizes R2/accuracy/balanced accuracy. Ties retain input
order. `BestIndex`, `BestParameters` and `BestCV` identify the selection;
`Refit=false` leaves `BestEstimator` empty. `ErrorAction='error'` stops at
the first failed candidate; the default records unsuccessful candidates.
An all-failed search raises an error with the first recorded reason.

## Faster native PLS component searches

Use `plsPathSearch` when varying preprocessing and native PLS component
counts. It fits each preprocessing candidate once per training fold and
fits the largest feasible PLS path once, then scores its component prefixes.
The selected component count is refitted normally on all calibration rows,
with its full diagnostic state. No fitted state is shared across folds.

```matlab
preprocessing = struct('Window',{7,11,21});
prefixFactory = @(p) patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.SavGol( ...
        Window=p.Window,PolyOrder=2)});
search = patworks.modelSelection.plsPathSearch(prefixFactory, ...
    preprocessing,1:10,Xcal,ycal,Splits=splits,Scoring='rmse');
yhat = search.BestEstimator.predict(Xtest);
```

The factory returns **preprocessing only**, or `[]` for identity. Do not
include a terminal PLS model in that prefix. `ModelOptions` forwards native
PLS settings such as `Scale`, `Algorithm` and `DType`; component counts are
supplied separately. PLS itself learns centering/scaling, so an additional
mean-centering stage is optional.

`Results` preserves preprocessing order followed by component order. It adds
`PreprocessingCandidate`, `NumComponents` and `SharedGroupSeconds`. `Seconds`
amortizes group elapsed time across component choices, rather than claiming
independent per-component timings. `Work` records preprocessing/model fit
calls. Infeasible high counts fail individually, allowing lower counts to
remain eligible. `BestCV` retains the same split/coverage interpretation.

This path is for native regression. Native classification has the separate
`plsdaPathSearch` helper; other supported model families use
`gridSearch`. Supported scoring here is named regression
metrics or a callback; use named `r2` rather than `Scoring='model'`. Known
native augmenters need explicit integer seeds; global/shared streams are
rejected. Other custom preprocessing must honor the deterministic/fixed-seed
factory contract. Component choices share that fold's preprocessing
realization. Shared-path predictions agree numerically with independent
fits within floating-point tolerances, rather than promising bitwise equality
for every matrix product.

`demoPipelineTuning` now uses this path by default; set
`UseComponentPath=false` for independent fitting. `demoBeerTuning` compares this path with independent native fits on the
same calibration folds.

## Splits and evaluation

`makeSplits` generates deterministic `kfold`, `group`, `stratified`,
`holdout` and expanding `time` splits. It uses a local RNG. `Groups` keeps
replicates together; combined class/group stratification requires a
consistent class within each group. `Labels` stratifies holdouts as well.
Every class must have enough rows/groups for the requested number of folds.

For time-ordered rows:

```matlab
splits = patworks.modelSelection.makeSplits(size(Xcal,1), ...
    Method='time',NumFolds=4,InitialTrainSize=40,TestSize=10,Gap=2);
cv = patworks.modelSelection.crossValidate(factory(candidates(1)), ...
    Xcal,ycal,Splits=splits,Scoring='rmse',ReturnIndices=true);
```

Each training window ends before its validation window. Unused initial or
trailing rows are explicit in `TestCounts`. `Repeats` supports repeated
partitions/holdouts; repeated time splits are rejected. Arbitrary valid
`TrainIndices`/`TestIndices` struct pairs can also be supplied.

The existing `FoldIDs` API remains available. Supply either `FoldIDs` or
`Splits`, not both. `OutOfFoldPredictions` is populated only when every row
is tested exactly once. `SplitPredictions`, `TestIndices` and `TestCounts`
preserve partial/repeated coverage without overwriting predictions.

`MeanScore` is the unweighted mean of split scores. A pooled metric on all
out-of-fold predictions can differ, particularly with unequal fold sizes,
R2 or multiple responses. State which quantity you report. Search can bias
its own CV result; final performance needs an independent holdout or outer
validation loop.

## Metrics, callbacks and metadata

`patworks.metrics` supplies `rmse`, `mse`, `mae`, `r2`, `accuracy`,
`balancedAccuracy`, `confusionMatrix` and the common `evaluate` entry point.
Regression metrics average per-response values uniformly; multiresponse
RMSE averages the response RMSEs. `VectorAsSamples=false` preserves a
one-row, multiple-response matrix. Weights are finite nonnegative sample
weights with positive sum; in CV/search they affect evaluation only.
Balanced accuracy averages recalls of supported true classes. Confusion
rows are true classes and columns are predicted classes, with optional
explicit `ClassOrder`.

A custom `Scoring` callback accepts `(truth,prediction)`, or
`(truth,prediction,weights)` if evaluation weights are supplied. Search
requires an explicit `Direction` for callbacks and `Scoring='model'`.
The legacy CV default remains the estimator's own `score` method.

Static `Metadata` is forwarded unchanged. Each `SampleMetadata` field must
have one row per calibration sample and is sliced for training/validation.
Only declared top-level sample fields are sliced; arrays inside static
`Metadata.Branches` overrides are not recursively sliced. Paired branch
transfer data should use top-level `SampleMetadata.XSource` so composites
can select its feature columns after the evaluator selects sample rows.
The final refit receives all calibration metadata. Native predictive
interfaces must accept `Metadata` in `fit`/`predict`. Factories must create
independent unfitted values. Fixed VIP/SR supporting models remain
unsuitable for automatic search; use `featureSelection.FoldPLSSelector`
to construct supporting native PLS inside training folds. Shared fitted state and shared advancing augmentation streams are
not independent candidates.

`randomSearch` chooses a seeded subset without replacement from a finite
candidate list. It preserves the caller's RNG state. It does not implement
arbitrary scipy distribution objects. `sampleParameters` additionally draws
uniform, loguniform, integer or categorical settings using local seeds.
Search defaults to automatic bounded candidate/fold `parfor` with PCT;
`NJobs=1` or `[]` is the complete serial opt-out. There is no cross-fold
learned-state cache. Native PLSDA now has
`plsdaPathSearch` in addition to the regression component path. See
[SEARCH_EXECUTION.md](SEARCH_EXECUTION.md) for contracts and measurements.

## Bundled public studies and native models

```matlab
beer = patworks.datasets.loadStudy('beer');
demoBeerTuning
```

The bundled beer study retains 40 calibration and 20 supplied test rows,
926 wavelengths and extract response. Corn, Dorrit and iris resources also retain exact version and author
metadata. See [public-study credits](../third_party/PUBLIC_STUDIES_NOTICE.md).
No external dataset constructor or model provider is used.

The evaluator accepts numeric matrices and explicitly aligned metadata.
Keep sample identity, exclusions, response alignment and input feature order
under your control when migrating old objects. Fitted native model values
support their documented prediction and diagnostics; native conventions need
independent reassessment when replacing a different numerical algorithm.

Optional `compose.MatlabEstimator` supplies MATLAB SVM/tree engines through
the same Pipeline/CV/search contract and requires Statistics for fitting and
prediction. Native SVM-DA and robust models use their own documented algorithms.
Native N-PLS can enter matrix workflows with explicit `FeatureShape`.
See [MATLAB_ESTIMATORS.md](MATLAB_ESTIMATORS.md), [NPLS.md](NPLS.md), and
[ROBUST_MODELS.md](ROBUST_MODELS.md).

## Performance and distribution

`tools/benchmarkTuning.m` compares packaged search with an equivalent manual
loop and checks numerical agreement before warmed measurements. Fitting,
prediction and whole-search times are separate. Data generation, plotting,
I/O and MATLAB startup are excluded. Existing kernel comparisons remain in
[PERFORMANCE.md](PERFORMANCE.md).

`buildtool package` chains code checks, strict test discovery, the complete test suite, coverage
reporting and allowlisted packaging. See [RELEASE.md](RELEASE.md) for the
preview package, supported environment and excluded local dependencies.
