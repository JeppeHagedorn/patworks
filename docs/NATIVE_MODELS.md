# Native chemometric and embedding models

Version **0.9.0** introduced eight native MATLAB implementations of established algorithms, retained in 0.11.0. Serial
execution needs base MATLAB; PLS_Toolbox, Statistics and Machine Learning
Toolbox, Optimization Toolbox, Python and Parallel Computing Toolbox are
not required. The completed 0.8.0 installer remains unchanged and does not
contain these additions.

| Method | Native class | Fitted use |
| --- | --- | --- |
| Classical least squares | `patworks.regression.CLS` | Fixed pure-spectrum concentration prediction |
| Multivariate curve resolution | `patworks.decomposition.MCR` | Constrained ALS, then fixed-spectrum prediction |
| Multiple linear regression | `patworks.regression.MLR` | Single- or multiple-response prediction |
| Principal component regression | `patworks.regression.PCR` | Training PCA scores followed by linear regression |
| Soft independent modelling of class analogy | `patworks.classification.SIMCA` | Independent class models, rejection and ambiguity |
| Support vector classification | `patworks.classification.SVMDA` | Linear or Gaussian binary/multiclass prediction |
| UMAP | `patworks.decomposition.UMAP` | Training embedding and fixed-reference new-row mapping |
| t-SNE | `patworks.decomposition.TSNE` | Exact training-set visualization |

External engine adapters are retired from the 0.11.0 distribution. Using a
native class does not imply identical results, stopping criteria or defaults
to another implementation.

## Common fitting and scheduling

Models are MATLAB values: retain the object returned by `fit`. Rows are
samples and columns are variables. Fits learn from their supplied rows;
subsequent predictions retain those fitted parameters. The model classes
accept `Metadata` for native Pipeline use. Inputs must be dense, finite,
real numeric matrices; class labels use the supported discrete types.

```matlab
model = fit(patworks.regression.MLR(NJobs=1),XTrain,YTrain);
YPredicted = predict(model,XTest);
```

Every class has an `NJobs` setting with the same policy:

| Setting | Behaviour |
| --- | --- |
| `"auto"` (default) | Start or reuse a pool for independent tasks. Fall back to serial when PCT is unavailable or a pool cannot start. |
| `1` or `[]` | Explicit serial execution, including nested native work |
| `2` or another supported worker request | Request bounded parallel work when independent tasks exist; PCT is required for an actual parallel plan |

Existing compatible pools are reused. Calls already executing in a worker,
or inside a native serial scope, suppress nested scheduling. A single
shared SVD or BLAS matrix operation remains a matrix operation; requesting
workers does not divide every arithmetic instruction into a `parfor` loop.
Execution metadata identifies the work that actually ran.

Parallel work is independent by construction: coefficient chunks and target
selection samples for CLS; starts or coefficient chunks for MCR; class fits
for SIMCA; binary class pairs for SVM; neighbor/affinity blocks for the
embeddings; and large prediction chunks for linear models. Stateful SVM
coordinate updates and stochastic embedding layout updates remain ordered.
Native cross-validation/search can also parallelize folds or candidates
while inner model work remains serial. See [Parallel execution](PARALLEL_EXECUTION.md).

## CLS: six algorithms and explicit constraints

CLS models the additive mixture **X = C*S + E**. `S` has one component per
row and one spectral variable per column; `C` has one sample per row and
one component per column. It applies no implicit centering or scaling.

| `Algorithm` | Estimation of S from calibration C | Held-out estimation of C |
| --- | --- | --- |
| `"ls"` | Unconstrained least squares | Unconstrained least squares |
| `"snnls"` | Nonnegative spectral coefficients | Unconstrained least squares |
| `"cnnls"` (default) | Unconstrained spectral coefficients | Nonnegative concentrations |
| `"nnls"` | Nonnegative spectral coefficients | Nonnegative concentrations |
| `"stepwise"` | Unconstrained spectral coefficients | Per-sample forward target-library selection and least-squares refitting |
| `"stepwisennls"` | Unconstrained spectral coefficients | Per-sample forward selection with nonnegative concentration refitting |

Two calibration routes are supported:

```matlab
% Known pure spectra: every row of S remains fixed.
model = fit(patworks.regression.CLS( ...
    PureSpectra=S,Algorithm="cnnls",NJobs=1),XTrain);
[C,diagnostic] = predict(model,XTest);

% Known calibration concentrations: estimate S using these rows only.
model = fit(patworks.regression.CLS(Algorithm="snnls",NJobs=1), ...
    XTrain,CTrain);
```

With `PureSpectra`, there is no spectral estimation step. Negative supplied
spectra reject under `snnls`/`nnls`; fixed library values are not silently
clipped. Without `PureSpectra`, calibration concentrations must identify
all component spectra. In either route, independent spectral rows are
required for identifiable concentration estimates.

`NonnegativeComponents` selects the concentration columns constrained by
`cnnls`, `nnls` or `stepwisennls`. This supports, for example, a constrained
analyte with an unconstrained signed interferent:

```matlab
model = fit(patworks.regression.CLS(PureSpectra=S, ...
    Algorithm="cnnls",NonnegativeComponents=[true false],NJobs=1),XTrain);
```

The native active-set solver solves the constrained objective; it does not
replace NNLS by truncating negative unconstrained coefficients. Shared
cross-products avoid repeated spectral matrix products. A shared unconstrained
solve accepts columns already satisfying their bounds; negative candidates
still enter the active-set solver. Fixed unconstrained predictions use a
cached SVD projector. Common changes of spectral units do not introduce an
absolute concentration cutoff. Passive solves use
a well-conditioned small system, with a direct SVD fallback for difficult
systems. `Tolerance` and `MaxIterations` control the constrained solve;
nonconvergence raises an explicit error.

Stepwise modes choose a separate subset of target spectra for each sample.
Each candidate addition is refitted, and the best residual reduction must
pass the F improvement threshold set by `StepwiseConfidence` (default
0.95). At least one spectral residual degree of freedom is retained.
`diagnostic.SelectedComponents` records retained library members. This is
a defined native forward-selection variant, not a claim of exact parity
with proprietary selection rules. Under nonnegative boundaries the F
criterion is a heuristic stopping rule, not a calibrated analyte-detection
p-value. Target spectra must have enough independent channels to distinguish
the candidate components.

`diagnostics` returns `Concentrations`, `Reconstruction`, `Residuals`,
`QResiduals` (row residual sums of squares), selection and execution data.
`reconstruct` returns `C*S`. `score` evaluates concentration predictions
against supplied known concentrations using averaged response R-squared.
CLS does not impose a sum-to-one concentration closure; the native MCR
interface provides an explicit closure constraint when that model is appropriate.

The active-set formulation follows [Lawson and Hanson](https://epubs.siam.org/doi/book/10.1137/1.9781611971217)
and the shared-system approach of [Bro and De Jong (1997)](https://doi.org/10.1002/(SICI)1099-128X(199709/10)11:5%3C393::AID-CEM483%3E3.0.CO;2-L).
The six names and target-selection interface are informed by Eigenvector's
public [CLS documentation](https://www.software.eigenvector.com/docarchive/v67/cls.html)
and [stepwise CLS documentation](https://www.software.eigenvector.com/docarchive/v78/stepwise_regrcls.html).

## MCR: constrained alternating least squares

MCR estimates both factors of **X = C*S + E** using alternating constrained
least-squares solves. No automatic centering or scaling is applied. Fitting
accepts X without response targets. Prediction keeps the learned S fixed.

```matlab
model = fit(patworks.decomposition.MCR(NumComponents=2, ...
    InitialSpectra=S0,KnownSpectra=knownS, ...
    ConcentrationNonnegative=[true false], ...
    SpectrumNonnegative=true,Closure=false, ...
    NumStarts=3,RandomState=17,NJobs="auto"),XTrain);
[C,diagnostic] = predict(model,XTest);
```

`InitialSpectra` is K-by-P. `KnownSpectra` contains hard fixed entries,
with `NaN` for free entries; fewer than K rows constrain the corresponding
first component rows. Known entries must be compatible with the requested
spectral nonnegativity. `ConcentrationNonnegative` and
`SpectrumNonnegative` accept logical scalars or one logical value per
component and default to `true`.

`Closure=true` imposes `sum(C,2)=ClosureTotal` (default total 1) during
calibration and held-out prediction. The equality is included in the
constrained least-squares subproblem. A post-fit normalization would change
the optimum and is not used. Closure includes every component, including
any unconstrained signed component; use it only when that total represents
the intended mixture model.

`NumStarts` compares reproducible starts from local random streams without
changing the caller's global RNG. A supplied initial S is used for the first
start; additional starts use seeded random values. `MaxIterations` and
`Tolerance` control ALS. `ObjectiveHistory` records accepted residual sums
of squares, and an increasing update is rejected. `Converged`,
`ConvergenceStatus`, `NumIterations`, `StartObjectives` and `SelectedStart`
make local termination and start selection explicit.
`NormalizedObjectiveHistory` and `NormalizedStartObjectives` divide residual
sums of squares by training-block energy and drive stopping/start selection.
This avoids premature convergence when measured spectra use small physical
units; raw SSE remains available in `ObjectiveHistory`/`StartObjectives`.

MCR factors can retain scale, rotation and permutation ambiguity. A small
reconstruction residual or local convergence does not identify pure chemical
spectra or certify a global optimum. Known spectral information and physical
constraints must justify interpretation. The implementation follows the ALS
framework described by [Tauler (1995)](https://doi.org/10.1016/0169-7439(95)00047-X).

## MLR and PCR

MLR fits all response columns using one rank-aware economy SVD. With
`FitIntercept=true` (default), predictors and responses are centered using
training means. `Scale=true` also learns predictor sample deviations;
constant-variable deviations become one. Rank-deficient fits use the
minimum-norm solution in those fitted coordinates. Prediction uses fixed
centering to avoid cancellation from large original-unit offsets.
`Coef`, `Intercept`, `XMean`, `XScale`, `YMean` and `Rank` expose fitted data.
The stable least-squares basis is described by [Golub and Reinsch (1970)](https://doi.org/10.1007/BF02163027).

PCR performs the same fitted centering/scaling, retains the requested leading
predictor components and regresses the responses on their training scores.
`NumComponents` defaults to 2; a count beyond numerical predictor rank
rejects. `XScores`, `XLoadings`, `ScoreCoefficients`, `ExplainedVarianceRatio`
and `NumComponentsFitted` expose the projection. `transform` returns fixed
predictor scores; `predict` returns response values.

```matlab
pipeline = patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
    patworks.regression.PCR(NumComponents=3,NJobs="auto")});
cv = patworks.modelSelection.crossValidate(pipeline,X,Y, ...
    FoldIDs=foldIDs,Scoring="rmse",NJobs=1);
```

Select component counts inside training folds and keep final model refitting
separate from outer assessment. Leading X variance need not contain the
most useful response information; see [Jolliffe (1982)](https://doi.org/10.2307/2348005)
and [Nested cross-validation](VALIDATION.md#estimate-the-error-of-a-tuned-model-nested-cv).

## SIMCA: class membership and rejection

SIMCA fits one independently centered PCA model per observed class. It also
supports a single modeled class. Every class needs at least three training
rows. `NumComponents` is scalar or follows sorted `Classes`; the retained
count is capped at numerical rank, class sample count minus two, and
variable count minus one. `ComponentsFitted` reports that decision.

```matlab
model = fit(patworks.classification.SIMCA(NumComponents=2, ...
    Rule="both",Confidence=.95,PredictionRule="strict",NJobs=1),XTrain,labels);
[predicted,membership] = predict(model,XTest);
```

`Scale=true` learns deviations separately within each class. Q measures
spectral residual sum of squares in the fitted class coordinates; T-squared
measures standardized score distance. `Rule="both"` requires both reduced
distances at most one. Alternatives are `"q"`, `"t2"` and `"combined"` (reduced
Euclidean distance at most square root of two). Q limits use the
Jackson-Mudholkar residual-moment approximation with explicit fallbacks;
T-squared uses a finite-sample predictive F limit. Nominal confidence relies
on distributional assumptions and is not a universal empirical rejection
rate.

Strict prediction returns **string labels**, with `""` for rejected or
ambiguous rows. Inspect `Membership`, `IsRejected` and `IsAmbiguous` to
distinguish those cases. `Classes` and `NearestClass` retain original label
types. `PredictionRule="mostprobable"` always returns the nearest class in
its original type; the name does not denote a calibrated probability.
Direct `score` converts labels to strings and counts strict rejections as
incorrect. For generic classification CV/scoring, use string training labels
with strict prediction, or choose the original-type nearest-label rule.
Membership-based evaluation should retain rejection and ambiguity counts.

The class-model basis is [Wold and Sjostrom (1977)](https://doi.org/10.1021/bk-1977-0052.ch012);
residual limits follow [Jackson and Mudholkar (1979)](https://doi.org/10.1080/00401706.1979.10489779).

## SVM-DA: native C-SVM classification

SVMDA solves binary C-SVM problems with deterministic sequential minimal
optimization. Multiclass fits use independent one-versus-one class pairs.
`Kernel="linear"` (default) uses fitted weight vectors; `Kernel="rbf"` uses
`exp(-distanceSquared/(2*KernelScale^2))`. `Standardize=true` fits training
means and sample deviations. `ClassWeights` accepts positive sorted-class
weights or `"balanced"`; `BoxConstraint` bounds dual coefficients.

```matlab
model = fit(patworks.classification.SVMDA(Kernel="rbf", ...
    KernelScale=2,BoxConstraint=1,ClassWeights="balanced",NJobs="auto"), ...
    XTrain,labels);
[predicted,scores] = predict(model,XTest);
```

Labels retain their original type. Class scores combine pairwise votes and
a bounded margin tie-break that cannot overturn a vote advantage; exact
ties select the first sorted class. These scores and pairwise margins are
**not probabilities**. No posterior-calibration claim is made.

`Tolerance` controls KKT optimality and `MaxIterations` bounds examined
examples. Inspect `Converged` and each pair's `Convergence` report, including
primal/dual objectives, gap, equality residual and termination. An
iteration-limited model can still predict while reporting nonconvergence.
`CacheSizeMB` bounds the aggregate kernel cache across concurrent pairs;
large kernels use a bounded column cache. It does not bound all MATLAB
allocations for data, models and arithmetic temporaries. This implementation
follows [Platt's SMO report (1998)](https://www.microsoft.com/en-us/research/wp-content/uploads/1998/04/sequential-minimal-optimization.pdf).

## UMAP and t-SNE: different prediction boundaries

Both classes return `[coordinates,fitted]` from `fitTransform`. Local seeded
streams preserve caller randomness; layout coordinates can differ under
rotation, reflection, translation and stochastic optimization. Visual
separation alone does not establish chemical classes or predictive accuracy.

```matlab
[trainingCoordinates,model] = fitTransform(patworks.decomposition.UMAP( ...
    NumNeighbors=15,MinDist=.1,MaxEpochs=300,RandomState=17,NJobs="auto"),XTrain);
newCoordinates = transform(model,XTest);

[coordinates,visualizer] = fitTransform(patworks.decomposition.TSNE( ...
    Perplexity=20,MaxIterations=500,RandomState=17,NJobs=1),XTrain);
```

UMAP constructs exact Euclidean non-self neighbors in bounded blocks,
calibrates local memberships, forms the fuzzy union graph and optimizes
attraction/negative-sampling repulsion. `MinDist`, `Spread`,
`LocalConnectivity`, `NegativeSampleRate` and `RepulsionStrength` configure
that graph/layout. `Initialization` is `"spectral"` or `"random"`.
`NumNeighbors` must be below training row count. `Standardize=false`
preserves feature units; optional scaling is fitted only on training rows.

New-row UMAP transforms keep all training coordinates fixed. Weighted
training neighbors initialize a row, then only its new coordinates move.
`TransformEpochs` controls that work. Query-local seeds make the transform
independent of batch row order and cohort. Transforming the exact original
training matrix returns its stored embedding. Duplicate training rows have
no separately identifiable new-row mapping and use their mean coordinates.
The graph/layout formulation follows [McInnes, Healy and Melville](https://arxiv.org/abs/1802.03426v3);
the fixed-reference transform is also described in the authors'
[transform documentation](https://umap-learn.readthedocs.io/en/latest/transform.html).

This UMAP implementation uses **exact O(N^2 P) neighbor search**, rather
than an approximate-neighbor index. Sparse graph storage scales as O(NK).
`BlockSize` and `MaxMemoryMB` constrain estimated distance-work allocations.
The method is intended for moderate sample counts; approximate UMAP scaling
is not claimed. `MembershipConverged` and diagnostics expose unattainable
local membership targets, such as those caused by duplicate rows.

TSNE is an **exact, transductive** implementation of
[van der Maaten and Hinton (2008)](https://www.jmlr.org/papers/v9/vandermaaten08a.html).
It fits Gaussian conditionals by entropy search, then uses Student-t KL
descent with adaptive gains, momentum and early exaggeration. `Perplexity`
must be below training row count. `ConditionalEntropy`, `EntropyConverged`
and `Diagnostics.AchievedPerplexity` expose requested-target saturation.
`KLDivergence` is ordinary non-exaggerated KL; the retained coordinates are
the lowest-cost post-exaggeration iterate. `CostHistory`, `Iterations` and
`ConvergenceStatus` report optimizer behaviour.

TSNE needs **O(N^2) storage and O(N^2) work per iteration**. It does not use
Barnes-Hut or FFT acceleration. `MaxMemoryMB` checks a conservative dense
workspace estimate before affinity allocation; this is not a guarantee on
the total MATLAB process footprint. `transform` accepts only the unchanged
training matrix. Unseen, reordered or modified rows reject. Do not place
TSNE before a predictive estimator in held-out CV: it has no fixed new-row
transform. UMAP can provide that transformer when it is fitted separately
inside each training fold.

## Verification and performance evidence

See [measured native timing evidence](NATIVE_MODEL_BENCHMARKS.md) for the
paired optimization measurements and their workload limitations.

The developer helpers in the source checkout's `tools` directory are
excluded from the installer. `verifyNativeModels` runs independent mathematical, model-state, persistence,
workflow and parallel checks. Its `BasePath=true` mode hides optional
products and vendor paths before exercising the serial interfaces. Such a
path restriction verifies callable independence; it does not physically
uninstall MATLAB products.

`benchmarkNativeModels` profiles first, then measures warmed fitting and
fixed prediction with `timeit`. Input generation is outside timed regions.
The optional current reference is MATLAB's Statistics SVM implementation;
other native families do not load retired external adapters. Historical
comparisons retain their original model/convention context. Neither native implementation nor the presence
of `parfor` promises a speedup for every sample size or hardware setup.
Quality and objective checks accompany embedding timings, since coordinate
agreement is not a suitable equality test for stochastic visualizations.

Named benchmark/profile outputs are saved under
`artifacts/native_models/benchmarks/`. Final timing and validation evidence
are recorded by those reports; this guide does not assign unmeasured speed
ratios or treat earlier 0.8.0 results as evidence for the new algorithms.
