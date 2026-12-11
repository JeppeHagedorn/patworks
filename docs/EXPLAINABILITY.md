# Explaining predictions

`patworks.explain` describes what a fitted model, including its learned
preprocessing, does with the original spectra: which wavelength regions
matter for its error, how each region pushes one prediction, and how the
prediction changes along one variable. It never refits the model. The rule
that matters most: explain the complete fitted pipeline (not just its last
step), use held-out data for importance and an explicit, relevant reference
set for local explanations. These answer different questions from model
selection, prediction uncertainty and causal inference.

## Which one do I use?

| Question | Method | Call |
| --- | --- | --- |
| Which variables does a PLS model weigh? (model-specific, fast) | VIP, selectivity ratio | `patworks.plot.importance(model, cal)` |
| Which regions does the model need to keep its error low? | Grouped permutation importance | `explain.permutationImportance(gateway, X, y, VariableGroups=bands)` |
| Why this prediction for this sample? | Group Shapley values against a reference set | `explain.permutationShapley(gateway, x, Xreference, ...)` |
| How does the prediction change along one variable? | PDP, ICE, ALE | `explain.partialDependence`, `explain.accumulatedLocalEffects` |
| Compare with MATLAB's SHAP or LIME | Statistics Toolbox bridge | `explain.mathworksExplain` |

All `explain` functions take a `PredictionGateway`, which fixes the model and
the one output (response or class score) to explain.

## Worked example

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4, Scale=false)}), cal);
gateway = patworks.explain.PredictionGateway(model, ...
    Metadata=struct('XAxis', d.Axis, 'XAxisUnits', "nm"));

edges = round(linspace(1, d.NumVariables + 1, 9));
bands = arrayfun(@(k) edges(k):edges(k+1)-1, 1:8, UniformOutput=false);
importance = patworks.explain.permutationImportance(gateway, test.X, test.Y, ...
    VariableGroups=bands, Scoring="rmse", NumRepeats=10, Seed=42);
patworks.explain.plotImportance(importance);
```

Each bar is how much the test RMSE grows when one eighth of the spectrum is
shuffled between test beers: a large positive value means the model relies
on that region; values near zero mean it does not. With 20 test beers the
repeats vary, so read differences between bars against their spread.

## Select one response or actual class score

<!-- not run: template for your own data -->
```matlab
gateway = patworks.explain.PredictionGateway(fittedPipeline, ...
    Metadata=struct('XAxis',wavelengths,'XAxisUnits',"nm"));
prediction = gateway.predict(Xtest);
```

The model must be a fitted value estimator or full native pipeline. An
explicit `@(Xraw) ...` function is also accepted, with the caller retaining
responsibility for its fixed, deterministic prediction procedure. Include
all learned preprocessing inside that procedure. Passing just the final
model would explain processed inputs, even when the labels looked like
raw wavelengths. The API checks input width and finite, real, numeric
predictions with exactly one row per input sample.

Use `Response=k` for multiple numeric responses; the gateway does not
silently select the first response. For a classifier with a numeric second
prediction output, use `ClassLabel="actual label"`. The gateway applies
each fitted pipeline prefix and its metadata transformation, then selects
the score column corresponding to the final estimator's actual `Classes`
order. A numeric class identifier is a label, not an implicit column index.
The supplied score remains a model score; it is not relabeled a calibrated
probability. Native `PLSDA` uses `decisionFunction`: its binary class-2
margin is multiplied by -1 for the first actual class and +1 for the
second, while multiclass negative centroid-distance columns map directly
to `Classes`. `SIMCA` uses the negative reduced distance to the class
model, −√((Q/Q_lim)² + (T²/T²_lim)²) with Q and T² of that class's PCA over
their limits: the distance of its `Rule="combined"` and of `NearestClass`
(0 at the class centre, at least −√2 inside the combined limit). k-NN
(`patworks.classification.KNN`) uses its weighted vote share of the class
among the nearest calibration rows (`predictProba`). `ScoreDefinition` and
provenance retain these conventions.
An explicit function can instead return a chosen documented score for a
model with another prediction interface. Unsupported label-only score
interfaces raise `patworks:explain:ClassScoresUnavailable`.

`Metadata` is fixed raw-space context such as physical axes, feature
identities and external calibration references. Arbitrary synthetic
coalition rows do not have automatic original-sample metadata identities.
The gateway therefore does not guess or slice row-dependent metadata.
Provide a scientifically defined explicit prediction function if such
context is necessary. Each gateway call restores the caller's exact global
random stream and state, including errors; this does not make a stochastic
or training prediction function a valid fixed explanation target.
Prediction must also be row-wise: the response for one sample cannot
depend on the other rows in its evaluation batch. Query, reference and
coalition batches differ. Native augmenters carry advancing shared streams,
so gateways reject them in known pipeline/composite/ensemble/conformal
containers. Explicit functions and custom model behavior remain the
caller's responsibility; a stable seed alone is not fixed inference.

## Grouped predictor permutation importance

<!-- not run: template for your own data -->
```matlab
bands = {1:50,51:100,101:150,151:200};
importance = patworks.explain.permutationImportance( ...
    gateway,Xtest,ytest,VariableGroups=bands, ...
    VariableGroupNames=["band A","band B","band C","band D"], ...
    Scoring="rmse",NumRepeats=10,Seed=42,MaxEvaluations=100000);
patworks.explain.plotImportance(importance);
```

Each group's original columns move jointly using one row permutation.
Permutations are shared across groups within a repeat, allowing paired
comparisons. Groups must be disjoint valid column sets; a subset of the
columns can be evaluated. `RowBlocks` restricts exchanges to rows within
each supplied block. This describes the corresponding restricted
perturbation question; it is not automatically an exchangeability proof.

Positive importance means degradation. For a minimized metric it is
`permuted - baseline`; for a maximized metric it is `baseline - permuted`.
Named metrics supply their direction. A callback requires an explicit
`Direction` and receives `(truth,prediction)`, with a third weights argument
when `SampleWeights` is supplied. The selected output and target supplied
to the metric must have compatible scientific meanings; class-score loss
callbacks are often more appropriate than treating scores as class labels.
Weights are validated as finite, nonnegative, positive-total N-row vectors
and passed to callbacks as double columns. Metric callbacks, including
errors, preserve the caller's exact random stream and state as well.

For classification accuracy, request `PredictionType="labels"` instead.
The full fitted classifier returns original-type labels, including strings,
and the default metric becomes accuracy. Explicit `accuracy` and
`balancedAccuracy` metrics are available only in label mode. A preconfigured
label gateway can also be supplied. Numeric response/score mode defaults
to RMSE and rejects classification metrics; no numeric class identifiers
are silently interpreted as continuous responses. SHAP, PDP/ICE, ALE and
surrogate bridges reject label gateways and require a selected class score.

`Importance` is groups-by-repeats. `MeanImportance` and
`StandardDeviation` summarize those draws, and `RowPermutations` permits
inspection. Repeat deviations are variability descriptions, **not confidence
intervals**. Correlated substitute predictors can have low individual
importance; joint groups address a different, explicit perturbation.
Predictor permutation of a fitted model is distinct from
`patworks.modelSelection.permutationTest`, which permutes responses and
reruns the complete fitting/selection workflow.

## Empirical interventional group Shapley approximation

<!-- not run: template for your own data -->
```matlab
local = patworks.explain.permutationShapley( ...
    gateway,Xtest(1:4,:),Xreference(1:16,:), ...
    VariableGroups=bands,NumPermutations=32,Seed=42,MaxEvaluations=100000);
reconstructed = local.BaseValue + sum(local.Values,2);
patworks.explain.plotImportance(local,SampleIndex=1);
```

Background and query matrices have the same original input columns.
Groups must partition **all** columns. Each coalition replaces complete
groups of a background row by that query's values. Its value is the mean
prediction over the supplied empirical background. Random group orders
produce marginal increments; their mean estimates the group Shapley game.
The exact background mean is `BaseValue`, and each path telescopes from
that mean to the fixed query prediction, so `BaseValue+sum(Values,2)`
recovers `Prediction` up to floating-point roundoff. A linear model has
the exact group sum of `beta.*(query-mean(background))` for every order.

This is an **empirical interventional group game**, not conditional SHAP.
It preserves dependence within the unchanged background block and within
a replaced group while breaking dependence between those blocks. Even
when mathematically well-defined, hybrid spectra can be outside the
measurement distribution. Relevant backgrounds and defensible spectral
groups matter. These values are not unique causal explanations.

`Values` and `StandardDeviation` are query-by-group matrices. The latter
describes sampled group-order variability, not population confidence.
Limits are explicit: 32 groups, 64 background rows, 32 query rows, 512
permutations. Large spectra require declared groups. No rows, features or
permutations are silently subsampled. If there are `Q` query rows, `M`
background rows, `G` groups and `B` permutations, the implementation uses
`M+Q+Q*B*(G-1)*M` predicted rows, reusing the exact background and endpoint
predictions. These work counts establish a budget, not a speed claim.

## Raw-coordinate PDP, ICE and one-dimensional ALE

<!-- not run: template for your own data -->
```matlab
pdp = patworks.explain.partialDependence(gateway,Xreference, ...
    Feature=17,NumGridPoints=15,MaxEvaluations=100000);
ale = patworks.explain.accumulatedLocalEffects(gateway,Xreference, ...
    Feature=17,NumBins=10,MaxEvaluations=100000);
```

PDP replaces the raw feature by each grid coordinate for every reference
row, then averages the full-pipeline predictions. `ICE` retains the
individual curves; `PartialDependence` is their row mean. An explicit
increasing `Grid` can replace the empirical quantile grid. Repeated
quantiles collapse, and a constant feature produces one coordinate.
Here the grid varies raw feature values, such as absorbance at channel J;
it does not move that channel's physical wavelength.

ALE calculates upper-minus-lower predictions inside each occupied raw
feature bin. The accumulated midpoint effects are centered using observed
bin counts. Explicit `Edges` must cover the observed data. Empty bins are
NaN; occupied segments separated by empty bins are centered independently
and labeled by `Segment`. Their relative levels across unsupported gaps
are not inferred. A constant feature has zero ALE effect and requires no
model evaluations. `HasGaps`, `BinCounts` and `LocalDifferences` expose
these boundaries. ALE is a binned model description, not a causal estimate.

Both APIs deliberately provide a singleton one-dimensional effect. If
`VariableGroups` declares that feature part of a multichannel group, they reject
the partial intervention. A physically coherent joint band or compositional
effect requires a separately defined joint intervention; the library does
not invent one. Quantile grids and ALE use base MATLAB, with at most 128
grid points/bins. PDP requires `rows*gridpoints` predictions; nonconstant
ALE requires twice the number of reference rows.

## Displays, work limits and provenance

`plotImportance` uses named group categories with tab10 colors. A supplied
physical `Axis` is allowed only when every displayed group is a single
original column; it is never averaged into a fictitious band wavelength.
Continuous colors use Viridis. A permutation plot shows mean degradation
and repeat deviations. Global Shapley displays show mean absolute values
and between-query deviations; `SampleIndex` displays signed local values
with group-order deviations. The third output retains those semantics as
data, along with target/model provenance.

All native evaluators account for predicted sample rows in
`Work.PredictionRows`, prediction calls and `Fits=0`. Their hard
`MaxEvaluations` budget is checked before native work begins. This is a
row budget, not a time/memory limit, and a single very wide row can still
be expensive. Native randomization uses a local stream; no global seed,
pool, path or filesystem setting is changed.

The analytical suites specify exact linear/null/duplicate-group behavior,
raw/processed input boundaries, response and class-score selection,
prediction validation, budget rejection, RNG preservation, repeated
variability, quantile ties, constant features and explicit data gaps.
Numerical tests establish these contracts; they do not prove explanation
validity, nominal confidence or runtime speed on every application.

## Optional verified MathWorks SHAP and LIME bridges

<!-- not run: template for your own data -->
```matlab
[available,reason] = patworks.explain.mathworksAvailable("shapley");
if available
    comparison = patworks.explain.mathworksExplain( ...
        gateway,Xtest(1,:),Xreference(1:16,:), ...
        Method="shapley",MaxNumSubsets=128,Seed=42);
    publicTable = comparison.Explainer.Shapley;
end
```

These bridges require licensed Statistics and Machine Learning Toolbox.
The active provider and bound constructor must both resolve to the
responsible-AI provider in the current MATLAB installation. Shadowed
same-name functions are not invoked, and the search path is not modified.
The checked R2024b function-handle interface receives a scalar numeric
full-pipeline predictor, so model class scores are treated as the selected
score function, without asserting that they are probabilities.

`Method="shapley"` requests the provider's interventional method with
explicit query points, background and maximum coalition subset count.
The public `Explainer` preserves its own Shapley table, intercept, actual
algorithm and query predictions. This is a separate implementation from
the native grouped permutation approximation. No native/vendor numerical
or conditional-method parity is implied.

`Method="lime"` accepts one query row. `NumSyntheticData` and
`NumImportantPredictors` control its public linear-surrogate interface.
The result retains the public `SimpleModel` through `Explainer` and
`SurrogateAbsoluteError` at that query. LIME fits an explanatory surrogate;
it never recalibrates the original predictive pipeline. Local fidelity
at one query is not a guarantee over a neighborhood or future samples.

The bridge accepts no `VariableGroups`, rather than discarding grouped semantics.
It limits raw columns to 32, background rows to 64, query rows to 16,
SHAP subsets to 1024 and LIME synthetic rows to 5000. Large spectral
problems should use the native grouped API or define an appropriate
separately fitted lower-dimensional interpretation problem. Every provider
callback consumes the hard `MaxEvaluations` predicted-row budget; a
provider may exhaust that budget partway through its calculation. Seeds
use a temporary global stream, with the original stream handle and state
restored on both success and failure. No pool or figures are opened.
