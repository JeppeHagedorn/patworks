# Bundled datasets

`patworks.datasets`: Load a bundled study as SpectralData or plain arrays.

Guides: [Working with spectral data](../DATA.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.datasets.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`load`](../../+patworks/+datasets/load.m) | function | Load a bundled study as SpectralData |  |
| [`loadBjerringGranules`](../../+patworks/+datasets/loadBjerringGranules.m) | function | Pair ambient and humidity-controlled granule spectra from MAT files |  |
| [`loadCoffee`](../../+patworks/+datasets/loadCoffee.m) | function | Load the coffee spectra and their origin labels | `Output` |
| [`loadFermentationTest`](../../+patworks/+datasets/loadFermentationTest.m) | function | Load online fermentation spectra and HPLC reference data | `Output` |
| [`loadFermentationTrain`](../../+patworks/+datasets/loadFermentationTrain.m) | function | Load synthetic fermentation calibration spectra and glucose | `Output` |
| [`loadStudy`](../../+patworks/+datasets/loadStudy.m) | function | Load a bundled public study as a struct of plain arrays |  |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
