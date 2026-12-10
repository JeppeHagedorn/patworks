# Variable selection

`patworks.featureSelection`: Select wavelengths or windows; the fold-aware selectors belong inside a pipeline.

Guides: [Choosing preprocessing, latent variables and wavelengths](../MODEL_SELECTION.md), [Leakage: when the held-out rows help to build the model](../concepts/LEAKAGE.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.featureSelection.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`CARSSelector`](../../+patworks/+featureSelection/CARSSelector.m) | class | Select wavelengths by competitive adaptive reweighted sampling (CARS) | `StopIteration`, `NumIterations`, `NumComponents`, `NumFolds`, `SampleFraction`, `Seed`, `GroupField`, `ReturnSamples` |
| [`CovSelSelector`](../../+patworks/+featureSelection/CovSelSelector.m) | class | Pick one wavelength panel for several responses by covariance (CovSel) | `TopK`, `ScaleResponses`, `ResponseWeights` |
| [`FoldPLSSelector`](../../+patworks/+featureSelection/FoldPLSSelector.m) | class | Keep the variables most important to a PLS model fitted on the same data | `Method`, `Threshold`, `TopK`, `ModelFactory`, `SupportModel` |
| [`IntervalPLSSelector`](../../+patworks/+featureSelection/IntervalPLSSelector.m) | class | Keep the spectral windows that interval PLS picks on the fitting data | `Strategy`, `Width`, `Step`, `MinIntervals`, `MaxIntervals`, `Components`, `NumFolds`, `ModelOptions` |
| [`MCUVESelector`](../../+patworks/+featureSelection/MCUVESelector.m) | class | Keep wavelengths whose PLS coefficients are stable over resamples (MC-UVE) | `TopK`, `Threshold`, `NumComponents`, `Scale`, `NumResamples`, `SampleFraction`, `Seed`, `GroupField`, and 1 more |
| [`RecursivePLSSelector`](../../+patworks/+featureSelection/RecursivePLSSelector.m) | class | Select wavelengths by recursive PLS reweighting | `NumComponents`, `MaxIterations`, `Threshold`, `Tolerance` |
| [`SPASelector`](../../+patworks/+featureSelection/SPASelector.m) | class | Pick a few variables with as little collinearity as possible (SPA) | `NumVariables`, `StartIndex` |
| [`SRSelector`](../../+patworks/+featureSelection/SRSelector.m) | class | Keep the variables with a high selectivity ratio in a fitted PLS model | `Threshold`, `Center` |
| [`VIPSelector`](../../+patworks/+featureSelection/VIPSelector.m) | class | Keep the variables with high VIP in an already fitted PLS model | `Threshold` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
