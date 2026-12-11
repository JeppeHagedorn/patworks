# Diagnostics

`patworks.diagnostics`: Diagnostic numbers without a GUI: Q/T² paths and contributions, inner relations, Cook's distance, per-sample tables, workflow summary.

Guides: [Finding unusual and influential samples](../DIAGNOSTICS.md), [Reports: hand over a calibration in one file](../REPORTS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.diagnostics.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`latentDiagnostics`](../../+patworks/+diagnostics/latentDiagnostics.m) | function | Q and T² of every sample for 1, 2, ..., A model components | `XTest`, `XValidation`, `Components`, `Confidence`, `QLimitMethod`, `T2LimitMethod`, `Metadata`, `TestMetadata`, and 1 more |
| [`modelContributions`](../../+patworks/+diagnostics/modelContributions.m) | function | Split each sample's Q and T² over the model's input variables | `Axis`, `Metadata`, `Convention`, `Class` |
| [`plsInnerRelations`](../../+patworks/+diagnostics/plsInnerRelations.m) | function | X scores against response scores for each PLS latent variable | `Components`, `YScoreMode`, `Metadata` |
| [`regressionInfluence`](../../+patworks/+diagnostics/regressionInfluence.m) | function | Cook's distance and leverage of each calibration sample | `Method`, `Components`, `NJobs`, `RefitRows`, `Metadata`, `SampleMetadata` |
| [`sampleDiagnostics`](../../+patworks/+diagnostics/sampleDiagnostics.m) | function | Leverage, residuals, Q, T² and Cook's distance of every sample | `Y`, `Labels`, `TrainingRows`, `Response`, `Confidence`, `Method`, `NJobs`, `Metadata`, and 18 more |
| [`sampleDiagnosticsSupport`](../../+patworks/+diagnostics/sampleDiagnosticsSupport.m) | function | Which sampleDiagnostics columns a model has, and why not the others |  |
| [`summarizeWorkflow`](../../+patworks/+diagnostics/summarizeWorkflow.m) | function | One struct (and JSON) summarizing a fitted model and its checks | `XTest`, `YTest`, `CrossValidation`, `Groups`, `SampleIDs`, `TestSampleIDs`, `Axis`, `AxisUnits`, and 4 more |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
