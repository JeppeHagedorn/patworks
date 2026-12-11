# Explanations

`patworks.explain`: Explain a fitted model: permutation importance, Shapley values, PDP, ICE and ALE.

Guides: [Explaining predictions](../EXPLAINABILITY.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.explain.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`accumulatedLocalEffects`](../../+patworks/+explain/accumulatedLocalEffects.m) | function | Local effect of one variable on the prediction (ALE) | `Feature`, `NumBins`, `Edges`, `VariableGroups`, `Response`, `ClassLabel`, `Metadata`, `MaxEvaluations` |
| [`mathworksAvailable`](../../+patworks/+explain/mathworksAvailable.m) | function | Check whether MATLAB's shapley or lime explainer can be used |  |
| [`mathworksExplain`](../../+patworks/+explain/mathworksExplain.m) | function | Explain a prediction with MATLAB's shapley or lime explainers | `Method`, `MaxNumSubsets`, `NumSyntheticData`, `NumImportantPredictors`, `Seed`, `Response`, `ClassLabel`, `Metadata`, and 2 more |
| [`partialDependence`](../../+patworks/+explain/partialDependence.m) | function | How the prediction changes as one variable is varied (PDP and ICE) | `Feature`, `Grid`, `NumGridPoints`, `VariableGroups`, `Response`, `ClassLabel`, `Metadata`, `MaxEvaluations` |
| [`permutationImportance`](../../+patworks/+explain/permutationImportance.m) | function | How much a model's error grows when spectral regions are shuffled | `VariableGroups`, `VariableGroupNames`, `NumRepeats`, `Seed`, `Scoring`, `Direction`, `SampleWeights`, `RowBlocks`, and 5 more |
| [`permutationShapley`](../../+patworks/+explain/permutationShapley.m) | function | Shapley values: how each spectral region moves one prediction | `VariableGroups`, `VariableGroupNames`, `NumPermutations`, `Seed`, `Response`, `ClassLabel`, `Metadata`, `MaxEvaluations` |
| [`plotImportance`](../../+patworks/+explain/plotImportance.m) | function | Bar or line plot of permutation importance or Shapley values | `SampleIndex`, `Axis`, `Title`, `Parent`, `Visible` |
| [`PredictionGateway`](../../+patworks/+explain/PredictionGateway.m) | class | Choose the one model output (response or class score) to explain | `Response`, `ClassLabel`, `Metadata`, `PredictionType` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
