# Augmentation

`patworks.augmentation`: Add random, realistic variation to training spectra.

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.augmentation.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`AddNoise`](../../+patworks/+augmentation/AddNoise.m) | class | Add random noise to spectra | `Scale`, `Distribution`, `Seed` |
| [`Augmenter`](../../+patworks/+augmentation/Augmenter.m) | class | Base class for steps that add random variation to spectra | `Seed` |
| [`BaselineShift`](../../+patworks/+augmentation/BaselineShift.m) | class | Add a random constant offset to each spectrum | `Scale`, `Seed` |
| [`FractionalShift`](../../+patworks/+augmentation/FractionalShift.m) | class | Shift each spectrum by a random fraction of variables | `Shift`, `MinShift`, `PaddingMode`, `PadValue`, `Seed` |
| [`GaussianBroadening`](../../+patworks/+augmentation/GaussianBroadening.m) | class | Blur each spectrum with a Gaussian of random width | `Sigma`, `Truncate`, `Mode`, `PadValue`, `Seed` |
| [`IndexShift`](../../+patworks/+augmentation/IndexShift.m) | class | Shift each spectrum by a random whole number of variables | `Shift`, `PaddingMode`, `PadValue`, `Seed` |
| [`ScatterShift`](../../+patworks/+augmentation/ScatterShift.m) | class | Add random multiplicative scatter and a polynomial baseline | `MultiplicativeScale`, `AdditiveScale`, `Order`, `Seed` |
| [`seedGlobalRandomState`](../../+patworks/+augmentation/seedGlobalRandomState.m) | function | Reset the shared random stream of the augmenters |  |
| [`SpectrumScale`](../../+patworks/+augmentation/SpectrumScale.m) | class | Multiply each spectrum by a random factor near one | `Scale`, `Seed` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
