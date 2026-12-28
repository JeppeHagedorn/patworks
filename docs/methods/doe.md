# Design of experiments

`patworks.doe`: Plan runs, fit response surfaces, rank candidates, map the design space, ASCA.

Guides: [Planning and analysing experiments](../DOE.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.doe.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`addRuns`](../../+patworks/+doe/addRuns.m) | function | Add a round of runs to a plan, or begin a plan from given runs | `Type`, `Block`, `ConstraintFcn`, `Randomize`, `Seed`, `Note`, `ReplicateGroup`, `ReplicateIndex`, and 6 more |
| [`aliasMatrix`](../../+patworks/+doe/aliasMatrix.m) | function | Show how omitted terms bias the estimated model terms | `Omitted` |
| [`asca`](../../+patworks/+doe/asca.m) | function | Show which variables respond to each factor of a balanced experiment | `NumComponents`, `Scale` |
| [`confirmRuns`](../../+patworks/+doe/confirmRuns.m) | function | Compare new runs at one setting with what the model predicts | `Confidence`, `ResponseNames`, `Response`, `NumRuns`, `Mean`, `Predicted`, `Lower`, `Upper`, and 1 more |
| [`design`](../../+patworks/+doe/design.m) | function | Plan experiments (factorial, screening, response surface, mixture, optimal) | `Family`, `NumRuns`, `Replicates`, `CenterPoints`, `ForcedRuns`, `Randomize`, `Seed`, `Blocks`, and 24 more |
| [`designPower`](../../+patworks/+doe/designPower.m) | function | Chance that a plan detects an effect of a given size | `ResidualSD`, `EffectSize`, `Coefficients`, `Alpha`, `TargetPower` |
| [`designSpaceMC`](../../+patworks/+doe/designSpaceMC.m) | function | Map the probability that all responses meet their specifications | `PlotFactors`, `FixedValues`, `GridSize`, `NumSimulations`, `Mode`, `MinProbability`, `ResponseNames`, `Seed` |
| [`desirability`](../../+patworks/+doe/desirability.m) | function | Combine several responses into one 0-1 desirability score | `Bounds`, `Goals`, `Targets`, `Weights`, `Importance` |
| [`diagnostics`](../../+patworks/+doe/diagnostics.m) | function | Check whether a plan can estimate its model, and how precisely | `PredictionRuns` |
| [`exportPlan`](../../+patworks/+doe/exportPlan.m) | function | Write a plan to a new CSV run sheet or a JSON record | `ResponseNames`, `Rounds` |
| [`FactorSchema`](../../+patworks/+doe/FactorSchema.m) | class | Declare experimental factors, their bounds, levels and units | `Bounds`, `Types`, `Levels`, `Units`, `MixtureGroups` |
| [`findBestSetting`](../../+patworks/+doe/findBestSetting.m) | function | Find the factor setting that meets the goals best | `Goals`, `Limits`, `Targets`, `Importance`, `Require`, `Confidence`, `ConstraintFcn`, `Plan`, and 2 more |
| [`fitResponseSurface`](../../+patworks/+doe/fitResponseSurface.m) | function | Fit a polynomial response surface to designed runs | `Model`, `Terms`, `WholePlots`, `Blocks`, `BlockEffects` |
| [`GaussianProcessModel`](../../+patworks/+doe/GaussianProcessModel.m) | class | Smooth model of an experiment, without a stated formula | `Blocks`, `ResponseNames` |
| [`goalRegion`](../../+patworks/+doe/goalRegion.m) | function | Map where the fitted responses keep their limits | `Limits`, `Factors`, `Fixed`, `GridSize`, `Require`, `Confidence`, `ConstraintFcn`, `Plan`, and 14 more |
| [`joinResults`](../../+patworks/+doe/joinResults.m) | function | Read measured results back and match them to the runs by run ID | `ResponseNames`, `Conflicts` |
| [`joinSpectra`](../../+patworks/+doe/joinSpectra.m) | function | Match measured spectra to planned runs by run ID | `Replicates` |
| [`linearConstraint`](../../+patworks/+doe/linearConstraint.m) | function | Turn a written limit on combined factors into a constraint |  |
| [`modelMatrix`](../../+patworks/+doe/modelMatrix.m) | function | Build the polynomial model matrix for a set of runs | `Model`, `Terms`, `CategoryCoding` |
| [`optimizeCandidates`](../../+patworks/+doe/optimizeCandidates.m) | function | Rank candidate settings by predicted desirability | `Bounds`, `Goals`, `Targets`, `Weights`, `Importance`, `TopK`, `ConstraintFcn`, `MaxCandidates` |
| [`planRunSheet`](../../+patworks/+doe/planRunSheet.m) | function | List the planned runs in execution order | `Rounds` |
| [`predictionError`](../../+patworks/+doe/predictionError.m) | function | How precisely a plan predicts, over the whole region | `ResidualSD`, `PredictionRuns` |
| [`ResponseSurfaceModel`](../../+patworks/+doe/ResponseSurfaceModel.m) | class | Fitted polynomial response surface with intervals | `Model`, `Terms`, `WholePlots`, `Blocks`, `BlockEffects` |
| [`suggestDesign`](../../+patworks/+doe/suggestDesign.m) | function | Suggest a type of plan and a number of runs | `Goal`, `Family`, `Model`, `NumRuns`, `CenterPoints`, `Replicates`, `NumBlocks`, `BlockEffects`, and 5 more |
| [`suggestRuns`](../../+patworks/+doe/suggestRuns.m) | function | Suggest which run to make next, and say when to stop | `Goals`, `Limits`, `Targets`, `Importance`, `ResponseNames`, `ResponseUnits`, `NumRuns`, `IgnoreAdvice`, and 13 more |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
