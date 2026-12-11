# Inspectors

`patworks.inspector`: Explore fitted models and screens in linked, interactive figures.

Guides: [Finding unusual and influential samples](../DIAGNOSTICS.md), [Plotting: one question, one figure](../PLOTTING.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.inspector.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`InspectorPlotConfig`](../../+patworks/+inspector/InspectorPlotConfig.m) | class | Figure sizes for the figures opened by inspect | `ScoresFigSize`, `LoadingsFigSize`, `VarianceFigSize`, `SpectraFigSize`, `DistancesFigSize`, `RegressionFigSize` |
| [`latentDiagnostics`](../../+patworks/+inspector/latentDiagnostics.m) | function | Old name of patworks.diagnostics.latentDiagnostics, kept for compatibility |  |
| [`modelContributions`](../../+patworks/+inspector/modelContributions.m) | function | Old name of patworks.diagnostics.modelContributions, kept for compatibility |  |
| [`PCAInspector`](../../+patworks/+inspector/PCAInspector.m) | class | Explore a fitted PCA model in linked diagnostic figures | `XTest`, `YTest`, `XValidation`, `YValidation`, `Axis`, `Confidence`, `Metadata`, `StepNames` |
| [`plsInnerRelations`](../../+patworks/+inspector/plsInnerRelations.m) | function | Old name of patworks.diagnostics.plsInnerRelations, kept for compatibility |  |
| [`PLSInspector`](../../+patworks/+inspector/PLSInspector.m) | class | Explore a fitted PLS model in linked diagnostic figures | `XTest`, `YTest`, `XValidation`, `YValidation`, `Axis`, `Confidence`, `Metadata`, `StepNames` |
| [`PreprocessingInspector`](../../+patworks/+inspector/PreprocessingInspector.m) | class | Show the spectra after each step of a fitted pipeline | `XTest`, `YTest`, `XValidation`, `YValidation`, `Axis`, `Metadata`, `StepNames` |
| [`regressionInfluence`](../../+patworks/+inspector/regressionInfluence.m) | function | Old name of patworks.diagnostics.regressionInfluence, kept for compatibility |  |
| [`ScreeningInspector`](../../+patworks/+inspector/ScreeningInspector.m) | class | Explore a screenPLS result and pick a model interactively | `MaxRatio`, `RMSECVTolerance`, `Axis`, `XTest`, `YTest`, `Metadata` |
| [`summarizeWorkflow`](../../+patworks/+inspector/summarizeWorkflow.m) | function | Old name of patworks.diagnostics.summarizeWorkflow, kept for compatibility |  |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
