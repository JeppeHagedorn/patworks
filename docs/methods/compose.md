# Composition

`patworks.compose`: Preprocess column blocks differently, join preprocessings, use MATLAB learners in a pipeline.

Guides: [Choosing a model](../MODELS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.compose.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`ColumnTransformer`](../../+patworks/+compose/ColumnTransformer.m) | class | Preprocess different blocks of columns differently | `Remainder`, `PrefixFeatureNames` |
| [`FeatureUnion`](../../+patworks/+compose/FeatureUnion.m) | class | Apply several preprocessings to the same spectra and join the results | `PrefixFeatureNames` |
| [`MatlabEstimator`](../../+patworks/+compose/MatlabEstimator.m) | class | Use MATLAB's SVM or tree ensembles as a PATworks model | `Task`, `Method`, `ModelOptions`, `Seed` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
