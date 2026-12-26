# Design of experiments

`patworks.doe`: Plan runs, fit response surfaces, rank candidates, map the design space, ASCA.

Guides: [Planning experiments and analysing designed spectra](../DOE.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.doe.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`aliasMatrix`](../../+patworks/+doe/aliasMatrix.m) | function | Show how omitted terms bias the estimated model terms | `Omitted` |
| [`asca`](../../+patworks/+doe/asca.m) | function | Show which variables respond to each factor of a balanced experiment | `NumComponents`, `Scale` |
| [`design`](../../+patworks/+doe/design.m) | function | Plan experiments (factorial, composite, Box-Behnken, LHS, mixture, D/I-optimal) | `Family`, `NumRuns`, `Replicates`, `CenterPoints`, `ForcedRuns`, `Randomize`, `Seed`, `Blocks`, and 12 more |
| [`designPower`](../../+patworks/+doe/designPower.m) | function | Chance that a plan detects an effect of a given size | `ResidualSD`, `EffectSize`, `Coefficients`, `Alpha`, `TargetPower` |
| [`designSpaceMC`](../../+patworks/+doe/designSpaceMC.m) | function | Map the probability that all responses meet their specifications | `PlotFactors`, `FixedValues`, `GridSize`, `NumSimulations`, `Mode`, `MinProbability`, `ResponseNames`, `Seed` |
| [`desirability`](../../+patworks/+doe/desirability.m) | function | Combine several responses into one 0-1 desirability score | `Bounds`, `Goals`, `Targets`, `Weights`, `Importance` |
| [`diagnostics`](../../+patworks/+doe/diagnostics.m) | function | Check whether a plan can estimate its model, and how precisely | `PredictionRuns` |
| [`exportPlan`](../../+patworks/+doe/exportPlan.m) | function | Write a plan to a new CSV run sheet or a JSON record |  |
| [`FactorSchema`](../../+patworks/+doe/FactorSchema.m) | class | Declare experimental factors, their bounds, levels and units | `Bounds`, `Types`, `Levels`, `Units`, `MixtureGroups` |
| [`fitResponseSurface`](../../+patworks/+doe/fitResponseSurface.m) | function | Fit a polynomial response surface to designed runs | `Model`, `Terms`, `WholePlots`, `Blocks`, `BlockEffects` |
| [`joinSpectra`](../../+patworks/+doe/joinSpectra.m) | function | Match measured spectra to planned runs by run ID | `Replicates` |
| [`modelMatrix`](../../+patworks/+doe/modelMatrix.m) | function | Build the polynomial model matrix for a set of runs | `Model`, `Terms`, `CategoryCoding` |
| [`optimizeCandidates`](../../+patworks/+doe/optimizeCandidates.m) | function | Rank candidate settings by predicted desirability | `Bounds`, `Goals`, `Targets`, `Weights`, `Importance`, `TopK`, `ConstraintFcn`, `MaxCandidates` |
| [`planRunSheet`](../../+patworks/+doe/planRunSheet.m) | function | List the planned runs in execution order |  |
| [`ResponseSurfaceModel`](../../+patworks/+doe/ResponseSurfaceModel.m) | class | Fitted polynomial response surface with intervals | `Model`, `Terms`, `WholePlots`, `Blocks`, `BlockEffects` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
