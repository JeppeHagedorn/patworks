# Inspectors

`patworks.inspector`: Explore fitted models and screens in linked, interactive figures.

Guides: [Finding unusual and influential samples](../DIAGNOSTICS.md), [Plotting: one question, one figure](../PLOTTING.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.inspector.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`InspectorPlotConfig`](../../+patworks/+inspector/InspectorPlotConfig.m) | class | Figure sizes for the figures opened by inspect |  |
| [`latentDiagnostics`](../../+patworks/+inspector/latentDiagnostics.m) | function | Q and T² of every sample for 1, 2, ..., A model components | `Components`, `Confidence`, `Metadata` |
| [`modelContributions`](../../+patworks/+inspector/modelContributions.m) | function | Split each sample's Q and T² over the model's input variables | `Axis`, `Metadata`, `Convention` |
| [`PCAInspector`](../../+patworks/+inspector/PCAInspector.m) | class | Explore a fitted PCA model in linked diagnostic figures | `Axis`, `Confidence`, `Metadata`, `StepNames` |
| [`plsInnerRelations`](../../+patworks/+inspector/plsInnerRelations.m) | function | X scores against response scores for each PLS latent variable | `Components`, `YScoreMode`, `Metadata` |
| [`PLSInspector`](../../+patworks/+inspector/PLSInspector.m) | class | Explore a fitted PLS model in linked diagnostic figures | `Axis`, `Confidence`, `Metadata`, `StepNames` |
| [`PreprocessingApp`](../../+patworks/+inspector/PreprocessingApp.m) | class | Build a preprocessing recipe interactively on live spectra | `Axis`, `Steps`, `Renderer`, `MaxSpectra`, `Visible` |
| [`PreprocessingInspector`](../../+patworks/+inspector/PreprocessingInspector.m) | class | Show the spectra after each step of a fitted pipeline | `Axis`, `Metadata`, `StepNames` |
| [`regressionInfluence`](../../+patworks/+inspector/regressionInfluence.m) | function | Cook's distance and leverage of each calibration sample | `Method`, `Components`, `NJobs`, `Metadata`, `SampleMetadata` |
| [`ScreeningInspector`](../../+patworks/+inspector/ScreeningInspector.m) | class | Explore a screenPLS result and pick a model interactively | `MaxRatio`, `RMSECVTolerance`, `Axis`, `Metadata` |
| [`summarizeWorkflow`](../../+patworks/+inspector/summarizeWorkflow.m) | function | One struct (and JSON) summarizing a fitted model and its checks | `CrossValidation`, `Groups`, `ResponseUnits`, `Confidence`, `Metadata`, `PrettyJSON` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
