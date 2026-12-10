# Apps

`patworks.app`: Windows that do one job visually and hand back PATworks objects (experimental).

Guides: [Apps](../APPS.md), [Choosing and validating preprocessing](../PREPROCESSING.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.app.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`CVScheme`](../../+patworks/+app/CVScheme.m) | class | Choose and inspect a cross-validation scheme before it is used |  |
| [`Classification`](../../+patworks/+app/Classification.m) | class | Choose a classifier and its tuning value by cross-validation | `Recipe`, `Splits`, `Model`, `VariableName` |
| [`Data`](../../+patworks/+app/Data.m) | class | First look at spectra: cut axis ranges and exclude spectra by hand | `Curation`, `Axis`, `LineBudget`, `IdleDelay`, `VariableName`, `Title`, `Position`, `Visible` |
| [`Model`](../../+patworks/+app/Model.m) | class | Choose a regression model and its tuning value by cross-validation | `Response`, `Recipe`, `Splits`, `Model`, `VariableName` |
| [`Explore`](../../+patworks/+app/Explore.m) | class | Exploratory look at a data set: PCA scores, UMAP or t-SNE maps, T² and Q | `Axis`, `Samples`, `Curation`, `Recipe`, `NumComponents`, `Method`, `ColorBy`, `VariableName` |
| [`Preprocessing`](../../+patworks/+app/Preprocessing.m) | class | Build a preprocessing recipe interactively on live spectra | `Axis`, `Test`, `TestY`, `Recipe`, `Steps`, `LineBudget`, `IdleDelay`, `VariableName`, and 3 more |
| [`VariableSelection`](../../+patworks/+app/VariableSelection.m) | class | Run variable selectors inside cross-validation and review how stable they are | `Axis`, `Recipe`, `Splits`, `Response`, `NumComponents`, `Threshold`, `Selector`, `VariableName` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
