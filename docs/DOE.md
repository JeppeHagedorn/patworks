# Planning experiments and analysing designed spectra

`patworks.doe` plans controlled experiments (factorial, Latin hypercube,
mixture, central composite, Box–Behnken and D-optimal designs), writes the run
sheet, fits response surfaces with intervals, ranks candidate settings and
joins the measured spectra to the plan. `patworks.doe.asca` shows which
wavelengths respond to each factor of a balanced spectral experiment. The rule
that matters most: declare the factors, their physical bounds and the total
run budget before generating the plan, and analyse the runs that were actually
made, in the order they were made.

## Which one do I use?

| Task | Use it when | Call |
| --- | --- | --- |
| Screen or map continuous and categorical factors | A few factors, all combinations affordable | `doe.design(factors, Family="full-factorial")` |
| Fill a continuous space evenly | Many continuous factors, fixed budget | `doe.design(factors, Family="latin-hypercube", NumRuns=N)` |
| Vary a formulation that sums to one | Mixture components (with process factors) | `doe.design(factors, Family="mixture")` |
| Fewer runs, known confounding; curvature | Statistics Toolbox installed | `Family="fractional-factorial"`, `"central-composite"`, `"box-behnken"` |
| Best runs for a stated model and candidate set | Constrained or irregular regions (Statistics Toolbox) | `Family="d-optimal", NumRuns=N` |
| Fit and predict a response surface | After the runs | `doe.fitResponseSurface(schema, runs, y, Model="linear")` |
| Which wavelengths respond to a factor? | Balanced factorial spectral study | `doe.asca(X, design)` |
| Choose rows from existing samples (not new experiments) | Coverage of a sample pool | `modelSelection.selectSamples` (Kennard–Stone, DUPLEX) |

## Worked example

```matlab
factors = patworks.doe.FactorSchema(["Temperature","pH"], ...
    Bounds=[20 80; 4 8], Units=["degC",""]);
plan = patworks.doe.design(factors, Family="full-factorial", ...
    Replicates=2, Randomize=true, Seed=42);
sheet = patworks.doe.planRunSheet(plan)
```

`sheet` lists every run in execution order with its run ID and physical
settings. Run the experiments in that order, record the responses against
the run IDs, then fit the surface with `fitResponseSurface(plan.Schema,
plan.PhysicalRuns, y)`, with `y` in the row order of `plan.PhysicalRuns`
(`sheet.StandardOrder` maps execution order to that order). The [experimental design](../examples/learn/experimentalDesignPlanning.m)
lesson and `demoExperimentalDesign` go through the whole loop; `demoASCADesign`
shows ASCA.

## Which wavelengths respond to a process factor?

With a balanced one- or two-factor study, ASCA (ANOVA simultaneous component analysis) separates the spectral matrix into the grand mean, main effects, a two-factor interaction and residuals. Each term has its own effect matrix, scores, loadings, degrees of freedom and share of total sum of squares. For a replicated material-by-temperature study, run `demoASCADesign` to see the wavelengths affected by each factor.

<!-- not run: template for your own data -->
```matlab
design = table(material,temperature,VariableNames=["Material","Temperature"]);
r = patworks.doe.asca(X,design,NumComponents=2);
r.Summary
effectAtEachWavelength = r.Effects(1).Matrix;
reconstructed = r.GrandMean + sum(cat(3,r.Effects.Matrix),3).*r.Scale;
```

Each observed row must belong to one complete factorial cell, with equal replication in every cell. Numeric factor entries denote discrete levels. `Scale=true` gives each nonconstant spectral variable unit sample variance before decomposition. The retained component count controls score/loading summaries only. The full effect matrices reconstruct the input at either scale. An unreplicated two-factor design has no residual degrees of freedom. Interpret effect fractions as descriptive variance allocation. The procedure supplies no randomization test or repeated-measures error model. [Smilde et al., ASCA](https://doi.org/10.1093/bioinformatics/bti476)

## Toolboxes

D-optimality requires an explicit response model and a feasible candidate
set. The native core uses base MATLAB: factor declarations, full factorials, Latin
hypercubes, constrained simplex lattices, run-sheet identity, diagnostics,
ordinary least squares and exports. Fractional factorials, face-centered CCD,
Box-Behnken and D-optimal row exchange use the installed Statistics and Machine
Learning Toolbox. Availability and its license are checked at use. These calls
were checked against installed R2024b help: `fracfact`, `ccdesign` with
`Type='faced',Fraction=0,Center=0`, `bbdesign` with `Center=0`, and `candexch`
with explicit model-term `FixedRows` and local `Streams`. No later DOE Explorer,
DOE-object randomization or Taguchi API is assumed. Native engines remain
usable without Statistics.

## Declare physical factors

```matlab
factors = patworks.doe.FactorSchema(["Temperature","pH"], ...
    Bounds=[20 80;4 8],Units=["degC",""]);
physical = table([20;50;80],[4;6;8], ...
    VariableNames={'Temperature','pH'});
coded = factors.encode(physical); % [-1 -1;0 0;1 1]
restored = factors.decode(coded);
```

`Types` accepts `"continuous"`, `"categorical"` or `"mixture"`. Numeric
`Levels` are candidate settings inside hard physical bounds; intermediate
values are still valid for a continuous factor. Categorical `Levels` must be
unique text labels. Their codes are label indices, never ordinal regressors.
Native polynomial models use treatment indicators with the first label as the
reference. Unit labels are preserved; no conversion is attempted.

```matlab
factors = patworks.doe.FactorSchema(["Dose","Catalyst"], ...
    Types=["continuous","categorical"],Bounds=[1 3;NaN NaN], ...
    Levels={[1 2 3],["A","B","C"]},Units=["g/L",""]);
```

Mixture factors retain their physical fractions as codes. Each named
`MixtureGroups` group must sum to one. The default places all mixture factors
in one group; non-mixture factors use an empty group name. Bounds are checked
before planning and at every model prediction. Missing factors, unknown labels,
out-of-bounds values and invalid mixture sums fail; the code neither clips nor
renormalizes incoming measurements.
Continuous bound comparisons allow only roundoff at the declared bounds and
span, without an absolute tolerance floor that changes meaning with units.

## Choose a design family and explicit budget

```matlab
plan = patworks.doe.design(factors,Family="full-factorial", ...
    Replicates=2,Randomize=true,Seed=42);
sheet = patworks.doe.planRunSheet(plan);
```

`PhysicalRuns` and `CodedRuns` remain in standard generation order. `RunIDs`
identify those rows; `RunOrder` is a permutation of their row indices for
execution. Changing only the randomization seed of a fixed factorial changes
execution order without relabeling the factor settings. IDs are unique within
a plan; retain the plan/campaign identity when combining multiple campaigns.

| Family | Settings and boundaries |
| --- | --- |
| `full-factorial` | Cross numeric `Levels` or endpoints and all category labels. Mixture factors require another family. |
| `latin-hypercube` | Native stratified draws with one value in every marginal stratum. Requires continuous factors and total `NumRuns`. |
| `mixture` | Native simplex lattice per mixture group, crossed with declared process/category levels. `MixtureDegree` controls lattice resolution; bounds and candidate constraints filter the grid. It is not an arbitrary nonlinear constrained-space sampler. |
| `fractional-factorial` | Installed `fracfact`; continuous factors and explicit `Generators`, for example `"a b ab"`. Retains the engine's confounding table. |
| `central-composite` | Installed full, face-centered `ccdesign`; continuous factors. Physical bounds remain hard limits; this does not claim a rotatable circumscribed design. |
| `box-behnken` | Installed `bbdesign`; at least three continuous factors. |
| `d-optimal` | Installed `candexch` on the declared model matrix and feasible physical candidate set. Requires total `NumRuns`; no global-optimum certification. |

`NumRuns` always counts total experiments, including `ForcedRuns`, generated
replicates and `CenterPoints`. `Replicates=K` repeats generated runs K times;
forced and explicit center rows are not repeated automatically. Fixed-size
families reject a mismatched budget. Continuous centers use coded zero;
mixture centers distribute the remainder above lower bounds in proportion to
available capacity. A categorical factor has no unique center: specify the
desired setting as a forced run.

`ConstraintFcn` receives a physical run table and must return one logical
column. It filters generated candidates. Forced/center settings that violate
it fail. Filtering corners can destroy factorial balance, orthogonality or
estimability: inspect the recorded rejected count and model diagnostics. An
LHS whose rows are filtered fails its requested budget rather than claiming
that the smaller set retains Latin hypercube stratification. `MaxCandidates`
caps both native Cartesian expansion and explicit candidate input; the default
is 50,000. This is a work bound, not a measured performance claim.

The generated LHS portion has one point per marginal stratum. Augmenting it
with forced/center rows or repeating it deliberately does not preserve that
property for the complete run plan; those operations retain their explicit
run types and provenance.

## Combine process factors and a constrained solvent mixture

The following generated example uses illustrative ranges and a deliberately
linear model. Establish physical feasibility, interactions, center/replicate
requirements and the scientific response model before planning real runs.

<!-- needs Statistics -->
```matlab
factors = patworks.doe.FactorSchema( ...
    ["Temperature","pH","Water","Ethanol","Acetone"], ...
    Types=["continuous","continuous","mixture","mixture","mixture"], ...
    Bounds=[20 80;4 8;.2 .8;0 .8;0 .8], ...
    Units=["degC","","fraction","fraction","fraction"]);
plan = patworks.doe.design(factors,Family="d-optimal",NumRuns=16, ...
    MixtureDegree=5,Model="linear",NumStarts=20,Seed=744, ...
    ConstraintFcn=@(r) ~(r.Temperature>70 & r.Acetone>.5));
sheet = patworks.doe.planRunSheet(plan);
```

Without explicit `Candidates`, D-optimal planning crosses three levels per
continuous factor with category levels and mixture lattices. Provide a physical
candidate table to control that discretization. The candidate grid is part of
the design definition, not an approximation that disappears from interpretation.

`ForcedRuns` can include settings outside the candidate grid but inside physical
constraints. They contribute to the information matrix during exchange;
`candexch` counts **additional** rows, while the public API counts the total.
`AvoidDuplicates=true` removes fixed settings from eligible new candidates and
requires enough distinct settings. Set it to false only when replicated
settings are intentional. Deliberate repeated runs have distinct RunIDs and
retain `ReplicateGroup`/`ReplicateIndex` identifiers.
Duplicate avoidance applies to the new base settings; an explicit
`Replicates>1` still repeats that base design by request.

## Terms, aliasing and prediction variance

<!-- needs Statistics -->
```matlab
[C,terms] = patworks.doe.modelMatrix(factors,plan.PhysicalRuns, ...
    Model="quadratic");
info = patworks.doe.diagnostics(plan, ...
    PredictionRuns=plan.PhysicalRuns(1:3,:));
```

`Model="linear"`, `"interactions"` or `"quadratic"` refers to polynomials in
the independent coded basis. Category indicators avoid redundant squares and
within-category products. With an intercept, one mixture part per group is
omitted; `DroppedMixtureFactors` names it. This is an identifiable reference
parameterization, not a claim that the omitted solvent has no effect. Custom
`Terms` are a nonnegative integer exponent matrix over `BasisNames`; inspect
the basis before supplying them.

Diagnostics concern `plan.Model` and `plan.Terms`, not another model matrix
constructed later. They include rank, singular values, condition number,
null-space `AliasDirections`, normalized term Gram matrix, residual degrees
of freedom, leverage and log determinant. `PredictionVariance` is
`c*(C'*C)^(-1)*c'` without residual variance. Rank-deficient designs return
undefined prediction variance and expose their alias directions. D-optimal
planning and OLS fitting reject rank-deficient selected models.

Three solvent proportions supply two independent coordinates. Together with
two process factors, a generic full quadratic has 15 coefficients; 16 runs
leave one residual degree of freedom before any block terms. Model size,
replication, lack of fit and the run budget must be considered jointly.

## Randomization, blocks and analysis scope

Supply `Blocks` in **standard row order** with one label per final run.
Randomization preserves block order by first appearance and permutes runs
within each block. `HardToChange=["Temperature"]` additionally keeps every
unique whole-plot setting contiguous inside its block, randomizing whole-plot
order and runs inside each whole plot. Local `RandStream` objects preserve the
caller's RNG. Existing caller figures and paths are untouched.

This enforces execution restrictions; it does not optimize blocking, estimate
whole-plot variance, or make ordinary independent-error OLS appropriate to a
split-plot experiment. Include justified block effects or use a suitable
mixed-effects analysis externally. Do not report ordinary OLS intervals as
valid restricted-randomization inference without that analysis.

## Fit and predict a response surface

<!-- not run: template for your own data -->
```matlab
model = patworks.doe.fitResponseSurface(plan.Schema, ...
    plan.PhysicalRuns,y,Model="linear");
[prediction,lower,upper,details] = model.predict(newRuns, ...
    Confidence=.95,Interval="prediction");
```

Native QR fits one or multiple response columns and retains coefficients,
fitted values, residuals, residual variance and residual degrees of freedom.
Student-t intervals use base MATLAB `betaincinv`, so Statistics is unnecessary.
`Interval="mean"` concerns the fitted mean; `"prediction"` includes the
additional residual variance of an individual observation. Both assume an
adequate mean model and independent homoscedastic Gaussian errors. Intervals
are marginal per response, not joint or distribution-free coverage guarantees.
Saturated fits can produce point predictions but return undefined intervals
and `UncertaintyDefined=false`. Training residuals are not independent model
validation. Assess future runs and lack of fit using an appropriate protocol.

## Bound a multiresponse candidate objective

<!-- not run: template for your own data -->
```matlab
% Multiresponse MODEL was fitted earlier; bounds are in response units.
ranked = patworks.doe.optimizeCandidates(model,candidateRuns, ...
    Goals=["maximize","minimize"],Bounds=[0 100;0 10], ...
    Importance=[2 1],TopK=3,MaxCandidates=5000);
```

The native `desirability` function maps each predicted response to [0,1]
using `maximize`, `minimize` or a triangular `target` goal. Target values must
lie strictly between declared lower/upper bounds. Positive `Weights` shape
individual response curves; positive `Importance` controls a weighted
geometric aggregation. Any completely undesirable response gives zero overall
utility. A numerical endpoint tolerance prevents response-roundoff from being
amplified by fractional exponents near zero.

`optimizeCandidates` keeps the fitted model fixed, validates physical bounds,
applies an optional table-to-logical `ConstraintFcn`, and ranks at most
`MaxCandidates` supplied rows. Equal utilities retain original candidate row
order. Returned original indices, predictions, component utilities and the
complete objective make the ranking inspectable. This maximizes declared
predicted utility over a finite candidate set; it supplies no continuous global
optimum, measured improvement or confidence guarantee. Choose response units,
bounds, targets and tradeoff weights scientifically and verify proposed runs
with new experiments. This is distinct from choosing the next experiments to
reduce model uncertainty.

To map where the process meets every specification rather than pick one
setting, `patworks.doe.designSpaceMC(model, specs)` simulates the fitted
response surface over a grid of one or two factors and returns, at each point,
the probability that all responses fall inside their `[LSL USL]` limits. The
points above `MinProbability` form the design space in the ICH Q8 sense. The
probability covers only the uncertainty of the fitted model, not effects the
model leaves out.

The responses of one `ResponseSurfaceModel` were measured on the same runs,
so their errors are usually correlated. They are drawn jointly (Peterson
2004, *J. Qual. Technol.* 36, 139-153): the residual covariance Σ from an
inverse Wishart on the residual SSCP matrix with DFE degrees of freedom,
the coefficients from a matrix normal around the fit with covariance
inv(X'X) ⊗ Σ and, with `Mode="predictive"`, a new run's error from
N(0, Σ). A predicted run then follows a multivariate t with DFE − q + 1
degrees of freedom. Fit correlated CQAs as columns of one model: responses
in separate models of a cell input are drawn independently, and a singular
residual covariance (or DFE below the number of responses) falls back to
independent draws with the warning `patworks:doe:IndependentResponses`.
Up to 0.20 every response was drawn independently, which gave about the
product of the marginal probabilities: too low for positively correlated
responses with two-sided specifications.

## Export and associate spectral measurements

<!-- not run: template for your own data -->
```matlab
patworks.doe.exportPlan(plan,"new_run_sheet.csv");
patworks.doe.exportPlan(plan,"new_plan.json");
[alignedX,association] = patworks.doe.joinSpectra(plan,measuredRunIDs,X);
```

Exports reject existing files/folders and require an existing parent directory.
CSV contains the physical execution run sheet; JSON additionally retains the
factor declaration, model terms, coding, diagnostics and generation provenance.
JSON is a portable record, not a serialized MATLAB response-surface estimator.
Save MATLAB value objects in a MAT file when a fitted model is required.

`joinSpectra` aligns by unique RunID into standard plan order. Missing or extra
IDs fail. Repeated measurement IDs also fail unless `Replicates="mean"` is
chosen explicitly; original measurement row mappings and counts are retained.
This measurement-averaging policy is separate from planned replicated
experiments, which always have distinct RunIDs. Do not use row position or
factor settings as a substitute for run identity.
