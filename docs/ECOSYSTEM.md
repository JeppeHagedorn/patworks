# Native ecosystem companions

The native core remains a dense, finite numeric-matrix API. These companions
add common workflows around the PATworks algorithms without requiring
Python at runtime. They are native extensions and do not change the pinned
54-estimator discovery inventory.

## Branched preprocessing

`patworks.compose.ColumnTransformer` takes an N-by-3 cell array:

```matlab
branches = patworks.compose.ColumnTransformer({ ...
    'spectra',patworks.preprocessing.SNV(),1:512; ...
    'process',patworks.preprocessing.StandardScaler(),513:516});
pipeline = patworks.Pipeline({branches, ...
    patworks.regression.PLS(NumComponents=4)});
```

Each branch fits its own transformation on its selected calibration columns.
Branch outputs are concatenated in declaration order, with unchanged sample
rows. Overlap between branches is permitted. Within one branch, column
indices must be unique. Columns may also be a logical mask, feature names
resolved from fit metadata, or `"all"`. A branch can be `"passthrough"` or
`"drop"`. `Remainder="passthrough"` appends otherwise unused variables.

`patworks.compose.FeatureUnion` takes N-by-2 `{name,transformer}` rows and
applies every branch to the entire input matrix. Both composites can be
pipeline steps and are refitted independently in every validation split.
CV rejects composites retaining fitted branches or fitted supporting models.

Metadata `XAxis`, `FeatureNames`, `XSource` and `XExternal` are sliced to each
branch. Other metadata fields are shared. Explicit `Metadata.Branches.NAME`
structures override metadata for that branch after slicing. Custom per-row
fields should still be supplied through CV's `SampleMetadata` contract;
arbitrary nested metadata is not automatically inferred to be row-aligned.

Output feature names are prefixed `branch__name` by default. Disable this
with `PrefixFeatureNames=false` when repeated labels are acceptable. Output
metadata contains `BranchSlices`. A physical `XAxis` is concatenated only if
every retained branch provides a compatible axis; a PCA branch removes it.
Model and preprocessing inspectors propagate composite axes in their output
column order, including composites inside nested pipelines. Mixed latent
branches use zero-based display coordinates unless explicit text labels were
supplied, in which case propagated feature names label the output. Existing
noncomposite inspector coordinate conventions remain unchanged.
Transfer references and input branch overrides are removed from output
metadata because their widths no longer describe the composite output.
There is no general inverse transform for an arbitrary branch composition.

## Column calibration limits

`patworks.preprocessing.MinMaxScaler(FeatureRange=[0 1],Clip=false)` learns
per-column calibration minima/maxima, following sklearn's dense finite
column min-max convention. Row-wise `patworks.preprocessing.RangeNormalizer`
scales each spectrum independently across its own channels. These are different methods.

Future values can exceed the requested range. `Clip=true` bounds them, losing
information that `inverseTransform` cannot recover. Constant or numerically
tiny calibration ranges use a divisor of one. Incremental fitting, sparse
inputs and NaN-preserving modes are outside this companion's scope.

## PCA options

`decomposition.PCA` retains full SVD as its default. Added options are:

- `Whiten=true`: transform scores have unit sample variance for nonzero
  calibration components. `inverseTransform` reverses this scaling.
- Fractional `NumComponents` between zero and one: retain the smallest count
  whose cumulative explained variance exceeds the fraction.
- `Solver="covariance_eigh"`: explicitly diagonalize the covariance matrix.
  This needs quadratic storage in the number of variables and can worsen
  conditioning. It is not selected automatically.
- `Solver="randomized"`: an approximate, local-seeded range finder requiring
  an integer count. `RandomState`, `Oversamples` and `PowerIterations` control
  its reproducibility and approximation. It leaves the global RNG unchanged.

`XScores`, `XLoadings`, explained variance and `transformLatent` retain raw
component units. Native inspectors and Hotelling T2 use those raw scores even
when public `transform` whitens. Q residual reconstruction uses the matching
transform/inverse pair. Zero-variance components have no meaningful whitened
variance; transformation clips divisors at machine epsilon.

Randomized PCA is validated by reconstruction, orthogonality and reproducible
local state. It does not claim identical random draws to sklearn. Full and
covariance solver modes, whitening, variance-fraction counts, column scaling
and branch outputs are compared with actual sklearn-generated fixtures in
`tests/fixtures/ecosystem_reference.json`.

PCA's MLE rank selection, every sklearn solver, probabilistic scoring and
incremental PCA remain outside this implementation. `demoEcosystem` exercises
the new dense spectral workflows on grouped calibration and held-out data.

## Optional MATLAB modelling engines

`compose.MatlabEstimator` fits SVM or tree-ensemble regression and
classification through installed Statistics and Machine Learning Toolbox
engines. Native preprocessing, splits, scoring and search use the same
numeric-matrix pipeline contract. The optional product is needed for fitting
and prediction; it is not required by the spectral numerical core or by
unfitted template construction. These engines retain MATLAB behaviour and
do not promise numerical equivalence to sklearn SVMs or forests. See
[MATLAB_ESTIMATORS.md](MATLAB_ESTIMATORS.md) for supported settings and label
handling, and [MODEL_SELECTION.md](MODEL_SELECTION.md) for the numeric CV
boundary and explicit sample/feature metadata requirements.
