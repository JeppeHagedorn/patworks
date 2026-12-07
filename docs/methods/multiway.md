# Multiway models

`patworks.multiway`: Three-way data such as EEM or batch trajectories.

Guides: [Choosing a model](../MODELS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.multiway.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`MLPCA`](../../+patworks/+multiway/MLPCA.m) | class | PCA that weights each entry by its known measurement uncertainty | `NumComponents`, `MaxIterations`, `Tolerance`, `NJobs` |
| [`MultiwayPCA`](../../+patworks/+multiway/MultiwayPCA.m) | class | PCA of three-way data after unfolding each sample into one row | `NumComponents`, `SampleMode` |
| [`NPLS`](../../+patworks/+multiway/NPLS.m) | class | Predict responses from three-way data with multilinear PLS (N-PLS) | `NumComponents`, `SampleMode`, `Center`, `FeatureShape`, `MaxIterations`, `Tolerance`, `Seed`, `MaxBytes` |
| [`PARAFAC`](../../+patworks/+multiway/PARAFAC.m) | class | Split a three-way array into components with one profile per mode | `NumComponents`, `SampleMode`, `Center`, `Initialization`, `Seed`, `MaxIterations`, `Tolerance`, `MissingX` |
| [`Tucker`](../../+patworks/+multiway/Tucker.m) | class | Compress a three-way array to a small core with a basis per mode | `Ranks`, `SampleMode`, `Center`, `Algorithm`, `MaxIterations`, `Tolerance`, `MissingX` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
