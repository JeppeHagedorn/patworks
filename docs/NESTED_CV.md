# Nested cross-validation for hyperparameter selection

For validation on future production batches, pass `Groups=batch` and
`InnerDesign=struct('Method',"group-time",'NumFolds',2,'InitialTrainSize',3,'TestSize',1,'Gap',1)`.
This inner plan requires at least six whole batches in every outer training set.
Specify the outer chronology separately using `makeSplits` with `Method="group-time"`.
`InnerSplitsOriginal` maps training, gap and test membership back to the source rows.

Use `InnerDesign` to apply contiguous blocks, venetian blinds, predefined
folds or an expanding time window within each outer training set. Class
labels and fixed fold identities can be supplied in original sample order.
Inspect `InnerSplitsOriginal` or plot `InnerOf=k` to see which original rows
trained and tested each inner search. [Examples](CROSS_VALIDATION.md#nested-selection).

The toolbox already supports nested CV through
`patworks.modelSelection.nestedValidate`. An inner search selects the
preprocessing, variables and model settings using only outer training data.
The selected pipeline is refitted on those outer training rows and predicts
the independent outer test rows. After assessment, run a separate search on
all development data to obtain the final fitted pipeline.

Nested CV evaluates the **selection procedure**. It does not return a single
universally optimal hyperparameter value or automatically produce a final
deployment model. An external future-batch test, when available, remains
separate from both levels and the final development-data search.

## What the literature establishes

| Primary source | Finding and practical consequence |
| --- | --- |
| [Varma and Simon (2006), Bias in error estimation when using cross-validation for model selection](https://doi.org/10.1186/1471-2105-7-91) | Selecting settings and reporting their minimum CV error reuses the selection data. Their simulations demonstrate optimism and show that an outer CV substantially reduces it. Repeat every data-dependent selection step inside each outer training set. |
| [Filzmoser, Liebmann and Varmuza (2009), Repeated double cross validation](https://doi.org/10.1002/cem.1225) | A directly relevant chemometrics precedent: repeated splitting for PLS complexity selection and prediction-error assessment, demonstrated on chemical data. The workflow below follows the general two-level principle; it is not a numerical reproduction of their R implementation. |
| [Cawley and Talbot (2010), On Over-fitting in Model Selection and Subsequent Selection Bias in Performance Evaluation](https://jmlr.org/papers/v11/cawley10a.html) | Noise in the selection criterion can itself be overfit. Increasing the search space does not guarantee better prediction; specify the candidate procedure before examining outer results. |
| [Bengio and Grandvalet (2004), No Unbiased Estimator of the Variance of K-Fold Cross-Validation](https://jmlr.org/papers/v5/grandvalet04a.html) | There is no universal unbiased variance estimator from a single K-fold CV run. Our reporting recommendation is to label repeated-split variation descriptively and avoid presenting fold standard errors as automatically valid confidence intervals. |

The first level estimates hyperparameters; the second assesses prediction
after that estimation. Inner `BestScore` and outer `PooledScore` therefore
answer different questions. Outer estimates also reflect the smaller outer
training sets and the chosen sampling scheme; they are not a guarantee of
future performance or an exactly unbiased estimate for the final model.

## Executable repeated PLS example

This generated-data example compares mean centering with column
autoscaling and selects 1--4 PLS components. Each candidate's scaling is
learned inside its training fold. Real spectra can instead use an unfitted
SNV/derivative pipeline; include derivative settings in the same inner grid
if they are selected from data. Do not preprocess the full matrix first.

The example uses serial execution to keep the demonstration small. The
outer driver supports automatic or explicit parallel scheduling.

```matlab
stream = RandStream('mt19937ar','Seed',417);
X = randn(stream,72,12).*linspace(0.5,3,12);
y = 2*X(:,2)-X(:,5)+0.3*randn(stream,72,1);
n = size(X,1);

preprocessing = struct('WithStd',{false,true});
prefix = @(s) patworks.preprocessing.StandardScaler(WithStd=s.WithStd);
search = @(Xt,yt,inner,ctx) patworks.modelSelection.plsPathSearch( ...
    prefix,preprocessing,1:4,Xt,yt,Splits=inner, ...
    ModelOptions=struct('Scale',false), ...
    Metadata=ctx.Metadata,SampleMetadata=ctx.SampleMetadata, ...
    SampleWeights=ctx.SampleWeights,Scoring="rmse",NJobs=1);

folds = 4;
repeats = 3;
outer = patworks.modelSelection.makeSplits(n, ...
    NumFolds=folds,Repeats=repeats,Seed=42);
evaluation = patworks.modelSelection.nestedValidate(search,X,y, ...
    OuterSplits=outer,NumInnerFolds=3,Seed=2300,NJobs=1);

% makeSplits orders complete partitions by repetition, then fold.
repeatRMSE = zeros(repeats,1);
for r = 1:repeats
    selected = (r-1)*folds+(1:folds);
    prediction = vertcat(evaluation.SplitPredictions{selected});
    rows = vertcat(outer(selected).TestIndices);
    truth = y(rows,:);
    repeatRMSE(r) = patworks.metrics.rmse(truth,prediction);
end
disp(table((1:repeats).',repeatRMSE, ...
    VariableNames={'Repeat','OuterRMSE'}))

components = cellfun(@(s) s.BestNumComponents,evaluation.Searches);
scaled = cellfun(@(s) s.BestParameters.Preprocessing.WithStd, ...
    evaluation.Searches);
disp(table((1:numel(outer)).',components,scaled,evaluation.FoldScores, ...
    VariableNames={'OuterSplit','Components','Autoscale','OuterRMSE'}))

% Separate full-development-data selection and refit for deployment.
finalSplits = patworks.modelSelection.makeSplits(n,NumFolds=3,Seed=99);
context = struct('Metadata',struct(),'SampleMetadata',struct(), ...
    'SampleWeights',[]);
finalSearch = search(X,y,finalSplits,context);
model = finalSearch.BestEstimator;
fprintf('Outer pooled RMSE: %.4f\n',evaluation.PooledScore);
fprintf('Final inner selection RMSE: %.4f\n',finalSearch.BestScore);
```

`repeatRMSE` describes sensitivity to the random outer partitions of this
one dataset. Repetitions share observations; they are not independent new
experiments. Component/scaling selection frequencies are descriptive too.
Do not choose the outer model with the lowest error as the deployment model.

## Groups, classification and time order

- **Replicates, batches or subjects:** supply `Groups` to both the outer
  `makeSplits` call and `nestedValidate`. Default inner folds then respect
  these groups. Choose the grouping unit to match the intended prediction
  target. If using a custom inner factory, use `ctx.Groups`; the driver also
  rejects train/test group overlap at both levels.
- **Classification:** use an appropriate score such as `"accuracy"`, a
  classifier search with the correct score direction, stratified outer
  splits, and a stratified `InnerSplitsFcn`. Default inner splits are not
  automatically stratified. A suitable factory is
  `@(Xt,yt,ctx) patworks.modelSelection.makeSplits(size(Xt,1),Method="stratified",Labels=yt,Groups=ctx.Groups,NumFolds=3,Seed=ctx.Seed)`.
  Each class must have enough training rows/groups at both levels.
- **Future prediction:** sort rows chronologically and use `Method="time"`
  for both outer splits and the inner factory. Specify scientifically
  suitable initial training sizes, test blocks and gaps. Random inner CV
  does not preserve the same forward-prediction objective. Time splits do
  not support `Groups`; grouped temporal splitting needs explicit splits.

`InnerSplitsFcn(Xtrain,ytrain,context)` returns indices local to the supplied
outer training matrix. `InnerSplitsOriginal` maps these back to original
rows. Training row metadata and weights are supplied through `context`;
the search must forward them. Static metadata and callback closures must
not capture full-data fitted objects, validation labels or selected masks.

## Existing capability and remaining work

| Capability | Current interface or boundary |
| --- | --- |
| General hyperparameter search | Use `gridSearch` or finite-candidate `randomSearch` inside the callback; compatible fitted-winner searches support native PLS/PLSDA and optional SVM/tree models. |
| Efficient PLS tuning | `plsPathSearch` reuses a maximum component path only inside one training fold and preprocessing candidate. |
| Wavelength and component tuning | Nest `intervalPLSSearch` or `multiIntervalPLSSearch`; the complete variable-selection process belongs inside the callback. |
| Repeated assessment | Repeated explicit outer splits are supported. Every test appearance is retained; `OutOfFoldPredictions` is empty unless every row is tested exactly once. |
| Unequal fold sizes | `MeanScore` averages fold scores equally. `PooledScore` scores all test appearances together; pooled RMSE generally differs from mean fold RMSE. |
| Parallel execution | `NJobs="auto"` or an explicit worker count schedules outer searches; native inner scheduling remains serial on workers. |
| Final model | A separate all-development-data search returns `BestEstimator`. No combined assessment/final-refit wrapper exists yet. |
| Reporting | Raw results support descriptive per-repeat scores and parameter frequencies. A reusable repeat-aware reporting API and dedicated nested SVM/classification/time Learn workflows remain future work. |
| Uncertainty | No dependence-aware confidence-interval API is supplied by `nestedValidate`. |

See [the selection API guide](SELECTION_EXPANSION.md),
[search execution](SEARCH_EXECUTION.md), and the existing executable
`demoSelectionExpansion`, `demoParallelWorkflows` and
`beerIntervalSelection` Learn sheet. The focused regression suites are
`NestedSelectionExpansionTest` and `ParallelNestedValidationTest`.

## Verification on 14 November 2026

The complete example above executed in Windows MATLAB R2024b. Its three
outer repetition RMSEs were 0.34664, 0.35770 and 0.35695, with pooled RMSE
0.35380 on these generated data. The final inner selection RMSE was
approximately 0.3740. These values demonstrate the workflow only.
All 19 focused nested-validation cases passed, with zero failures or
incomplete cases, including the optional Threads-pool checks. Local evidence
is `artifacts/nested_cv_20261114/report.json`, `tests.xml` and `matlab.log`.
This was a focused check; it did not rerun the complete release suite.
