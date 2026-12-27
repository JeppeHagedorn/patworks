# Apps

`patworks.app`: Windows that do one job visually and hand back PATworks objects.

Guides: [Apps](../APPS.md), [Choosing and validating preprocessing](../PREPROCESSING.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.app.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`Classification`](../../+patworks/+app/Classification.m) | class | Choose a classifier and its tuning value by cross-validation | `Curation`, `Recipe`, `Splits`, `Estimator`, `Axis`, `Test`, `TestLabels`, `VariableName`, and 5 more |
| [`Compare`](../../+patworks/+app/Compare.m) | class | Cross-validate preprocessing recipes × models on the same splits | `Recipes`, `RecipeNames`, `Estimators`, `Rule`, `YName`, `Restore`, `Title`, `Position`, and 1 more |
| [`CVScheme`](../../+patworks/+app/CVScheme.m) | class | Choose and inspect a cross-validation scheme before it is used | `Method`, `NumFolds`, `NumRepeats`, `Seed`, `BlockSize`, `TestFraction`, `Gap`, `InitialTrainSize`, and 12 more |
| [`Data`](../../+patworks/+app/Data.m) | class | First look at spectra: cut axis ranges and exclude spectra by hand | `Curation`, `Axis`, `LineBudget`, `IdleDelay`, `VariableName`, `Restore`, `Title`, `Position`, and 1 more |
| [`Diagnostics`](../../+patworks/+app/Diagnostics.m) | class | Look inside one fitted model: residuals, influence, its parameters, explanations | `Response`, `Confidence`, `Curation`, `Estimator`, `StepNames`, `Recipe`, `Splits`, `Model`, and 8 more |
| [`Experiment`](../../+patworks/+app/Experiment.m) | class | Plan an experiment: which runs to do, what they can show, and their results | `Goal`, `Constraint`, `HardToChange`, `Results`, `ResponseNames`, `ResponseUnits`, `EffectSize`, `ResidualSD`, and 5 more |
| [`Explore`](../../+patworks/+app/Explore.m) | class | Exploratory look at data: PCA, rotated or sparse PCA, UMAP or t-SNE, T² and Q | `Model`, `ModelName`, `Confidence`, `Axis`, `Samples`, `Curation`, `Recipe`, `NumComponents`, and 7 more |
| [`Model`](../../+patworks/+app/Model.m) | class | Choose a regression model and its tuning value by cross-validation | `Response`, `Curation`, `Recipe`, `Splits`, `Estimator`, `Axis`, `Test`, `TestY`, and 6 more |
| [`Predict`](../../+patworks/+app/Predict.m) | class | Apply a fitted model to new data and show which predictions can be trusted | `Calibration`, `CalibrationY`, `Response`, `Reference`, `Order`, `Confidence`, `Chart`, `CV`, and 7 more |
| [`Preprocessing`](../../+patworks/+app/Preprocessing.m) | class | Build a preprocessing recipe interactively on live spectra | `Axis`, `Test`, `TestY`, `Recipe`, `Steps`, `LineBudget`, `IdleDelay`, `VariableName`, and 4 more |
| [`replayStudy`](../../+patworks/+app/replayStudy.m) | function | Run an exported study again and check it against its manifest | `Data` |
| [`ResponseSurface`](../../+patworks/+app/ResponseSurface.m) | class | App window: analyse an experiment, choose and confirm a setting | `ResponseNames`, `ResponseUnits`, `Goals`, `Limits`, `Targets`, `Importance`, `Model`, `WholePlots`, and 10 more |
| [`Validation`](../../+patworks/+app/Validation.m) | class | Statistics per cohort, comparison and method performance of a fitted model | `Response`, `Cohort`, `CV`, `Baseline`, `BaselineCV`, `StudyColumns`, `Units`, `CheckLimit`, and 19 more |
| [`VariableSelection`](../../+patworks/+app/VariableSelection.m) | class | Run variable selectors inside cross-validation and review how stable they are | `Axis`, `Recipe`, `Splits`, `Response`, `NumComponents`, `Threshold`, `Selector`, `VariableName`, and 5 more |
| [`Workbench`](../../+patworks/+app/Workbench.m) | class | One workflow across the app windows: stages, hand-offs, one script | `Workflow`, `DataName`, `Task`, `Response`, `Title`, `Position`, `Visible` |
| [`WorkflowState`](../../+patworks/+app/WorkflowState.m) | class | The decisions of an app workflow, with stale tracking | `DataName`, `Task`, `Response` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
