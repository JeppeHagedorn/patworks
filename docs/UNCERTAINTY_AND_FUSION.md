# Permutation tests, split conformal intervals and regression fusion

These native companions extend the existing calibration/CV interfaces.
They specify their statistical behavior independently of vendor names.
Vendor residual-distribution permutation tests and vendor ensemble
CV-residual intervals are not assumed interchangeable with these APIs.

## Complete-workflow permutation testing

`patworks.modelSelection.permutationTest(workflow,X,y)` evaluates a
two-input scalar statistic callback on the observed responses and on each
permuted response block. The callback must rerun the complete tested
workflow, including preprocessing/model/variable selection when those are
part of the hypothesis. Reusing selected full-data variables for all null
fits tests a different procedure. Fix appropriate validation partitions in
the callback and avoid captured validation-dependent fitted state.

Use `Direction="maximize"` for a larger-is-better statistic and
`Direction="minimize"` for a loss. Ties count as at least as extreme. With
`B` null draws and `r` at least as extreme as the observation, the result is
`(r+1)/(B+1)`, so the reported Monte Carlo p-value cannot be zero. Explicit
`Permutations` columns can supply a controlled randomization design; their
number overrides `NumPermutations`. This does not turn an arbitrary
user-chosen subset into an exact full-enumeration p-value. See
[Phipson and Smyth, 2010](https://pubmed.ncbi.nlm.nih.gov/21044043/).

All response columns move together. `ExchangeabilityBlocks` restricts row
permutations within blocks. `Groups` instead moves equal-sized groups
intact, preserving row order within each group; unequal sizes are rejected.
If both are supplied, blocks must be constant within groups, and groups
move only within the same block. These are explicit randomization schemes;
the caller must justify exchangeability for the experiment. They do not
automatically make time-series permutations valid.

The local permutation stream and a separately seeded temporary workflow
stream preserve the exact caller global stream handle/state. Each workflow
evaluation begins with the same temporary seed to keep incidental model
randomness controlled across response assignments. A callback can still
override its own seed deliberately. Every statistic must be a finite real
scalar. `ReturnPermutations=true` retains row-index columns for inspection;
otherwise the result omits those potentially large arrays.

## Independent split-conformal regression

```matlab
point = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=3)});
wrapper = patworks.regression.SplitConformalRegressor(point,Coverage=.9);
fitted = wrapper.fit(X,y);
[lower,upper,prediction,details] = fitted.predictInterval(Xnew);
```

The wrapper fits its point estimator on a proper training subset and
calibrates only on a disjoint held-out subset. `CalibrationFraction` and
`Seed` control that split. `TrainingIndices` and `CalibrationIndices` make
it inspectable. For explicitly separated data, use
`fitCalibration(Xtrain,ytrain,Xcal,ycal)`. The caller must keep those
calibration rows independent of model fitting and tuning. Point-estimator
coefficients never use calibration responses, and there is no full-data
refit after calibration.

Put the **complete learned preprocessing pipeline inside the point
estimator**, as in the example. A learned preprocessing step outside the
conformal wrapper would see calibration predictors before the internal
split and would no longer be the stated split-conformal construction.

For `m` calibration units and requested coverage `c`, the quantile rank is
`ceil((m+1)*c)`. If this exceeds `m`, the interval is unbounded; the largest
finite residual is not silently substituted. `predictInterval` can request
another `Coverage` using the same fixed calibration scores. This is the
standard split-conformal order-statistic construction under exchangeable
calibration and test units, not a conditional or distribution-shift
guarantee. See [Angelopoulos and Bates](https://arxiv.org/abs/2107.07511).

`Method="marginal"` calibrates one absolute-residual quantile per response,
in original response units. These are per-response marginal intervals, not
simultaneous coverage across all responses. `Method="joint"` uses the
maximum absolute standardized residual across responses; response scales
are learned from the proper training responses only, with constant scales
set to one. A single score then calibrates the complete response vector.

`GroupField` identifies a per-row metadata field containing replicate or
batch labels. Internal holdout keeps groups intact; calibration scores are
then maxima within each calibration group, so the calibration unit is the
group rather than pretending correlated rows are independent. Coverage
interpretation requires exchangeable groups, including the future group
being predicted. The output row intervals use the common group-calibrated
threshold. Explicit calibration can instead supply `CalibrationGroups`
when `GroupField` is empty. It does not override declared metadata
grouping; with `GroupField`, provide that field in both proper-training
`Metadata` and `CalibrationMetadata`.

`SampleMetadataFields` names row-aligned fields inside Pipeline `Metadata`
that must be sliced for proper training/calibration. Direct calls also
accept `SampleMetadata`. Static external references remain static; the
wrapper does not guess row alignment from matching sizes. `GroupField` is
automatically treated as row-aligned throughout the fitted workflow.

The fitted object provides ordinary `fit`, `predict`, `score`,
`IsFitted` and `NumFeaturesIn` interfaces, so an unfitted template can
participate in native pipelines and outer CV. Numerical interval tests do
not establish real-data coverage; report held-out coverage with its sample
size and uncertainty for each application.

At both calibration and public prediction, the point estimator must return
a real, finite numeric matrix with exactly one row per input sample and
the trained number of response columns. Valid numeric output is promoted
to double before residual or interval arithmetic. Invalid output fails
with `patworks:regression:ConformalPrediction`, including numerical
overflow from otherwise finite predictors; it cannot silently produce
complex intervals or NaN endpoints from unbounded quantiles.

For latent-variable plots, inspect the fitted point model exposed by
`FittedEstimator`, using its proper-training rows as calibration. A
regression ensemble exposes individual `FittedMembers`; their PLS
components belong to different models and should not be presented as one
shared latent decomposition. The wrapper's independent calibration rows
can be shown as held-out observations on each member's inner relations.

## Regression model fusion

```matlab
members = { ...
    patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=3)}), ...
    patworks.Pipeline({patworks.preprocessing.SavGol(Derivative=1), ...
        patworks.regression.PLS(NumComponents=3)})};
ensemble = patworks.regression.PredictionEnsemble(members,CVWeighting=true);
fitted = ensemble.fit(Xcal,ycal);
prediction = fitted.predict(Xtest);
```

Members must be unfitted value estimators. They are fitted independently
on the supplied training data, and all predict the same numeric response
columns. `Method="mean"` uses uniform weights by default. Fixed
nonnegative `Weights` are normalized explicitly. `Method="median"` uses
the actual member median and rejects contradictory weight settings.

`CVWeighting=true` fits weights from independently generated out-of-fold
member predictions on the current training rows. `NumWeightFolds`, `Seed`
and optional metadata `GroupField` control those splits. The pooled
out-of-fold MSE across responses is stored in `CVErrors`, and inverse-error
weights use a relative numerical floor before normalization. These are
fixed global member weights, not local applicability weighting or a
stacking meta-learner. After weight estimation, each member is fitted on
the current full training set. Inside outer CV, the complete process runs
again on only that outer training set.

Likewise, include each member's learned preprocessing and variable
selection inside that member when interpreting its inner OOF errors.
A shared learned prefix outside the ensemble is not refitted by the
ensemble's internal weighting folds. Outer validation can still evaluate
that full arrangement, but does not make its inner errors leakage-free.

`predictMembers` returns samples-by-targets-by-members values. Their spread
is model disagreement, not a calibrated prediction interval. To quantify
predictive uncertainty, calibrate the entire ensemble using independent
split-conformal calibration. `SampleMetadataFields` and direct
`SampleMetadata` have the same explicit row-slicing role as above.

This initial fusion API does not claim vendor stacking, dynamic ensemble
selection, diagnostic weighting or adaptive-width conformal parity. Those
need additional targeted contracts before being offered. The current
native classes support multiple numeric responses. Different ensemble
algorithms and alignment conventions are outside this interface.

## Test-first evidence

`PermutationExpansionTest`, `ConformalExpansionTest` and
`EnsembleExpansionTest` precede implementation. Their contracts cover
hand-calculated p-values, ties and direction, response-row pairing,
blocked/grouped randomization, workflow reruns, RNG preservation,
finite-sample/unbounded and joint quantiles, independent calibration,
group maxima, response units and persistence, exact aggregation, independent
OOF weight errors, outer CV and replicate-safe weight partitions.

All inputs in these tests are generated synthetic matrices. No vendor
source, licensed datasets or fitted vendor objects are redistributed.
