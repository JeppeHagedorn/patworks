# Reading spectra

`patworks.io`: Read JCAMP-DX, SPC, OPUS and text files, check axis and units at prediction time, and export fitted models as standalone Python and Java.

Guides: [Working with spectral data](../DATA.md), [Handoff: input identity, registration and model reports](../HANDOFF_EXPANSION.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.io.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`exportBundle`](../../+patworks/+io/exportBundle.m) | function | Export fitted Python and Java models with MATLAB verification rows | `Metadata`, `ModelID`, `AbsTol`, `RelTol`, `CalibrationX`, `CalibrationMetadata`, `LimitMethod`, `Confidence`, and 2 more |
| [`exportModel`](../../+patworks/+io/exportModel.m) | function | Write a fitted model as standalone Python or Java source | `CalibrationX`, `CalibrationMetadata`, `LimitMethod`, `Confidence`, `AllowTrainingData`, `AllowNonconvergedEM` |
| [`FeatureSchema`](../../+patworks/+io/FeatureSchema.m) | class | Check that new spectra have the calibration axis, order and units | `Alignment`, `AxisTolerance` |
| [`importSpectra`](../../+patworks/+io/importSpectra.m) | function | Read spectra from a table, JCAMP-DX, SPC, OPUS or MRSpectra file | `Metadata`, `Method`, `MissingVariables`, `PeakTables`, `Block`, `SingleChannel`, `SortByTime`, `MaxBytes`, and 1 more |
| [`readJCAMP`](../../+patworks/+io/readJCAMP.m) | function | Read JCAMP-DX infrared, Raman and UV-Vis spectra | `PeakTables`, `MaxBytes` |
| [`readMRSpectra`](../../+patworks/+io/readMRSpectra.m) | function | Read MRSpectra Raman binaries with their JSON descriptions | `MissingVariables`, `MaxBytes` |
| [`readOPUS`](../../+patworks/+io/readOPUS.m) | function | Read spectra from Bruker OPUS files | `Block`, `SingleChannel`, `MaxBytes` |
| [`readSPC`](../../+patworks/+io/readSPC.m) | function | Read Galactic SPC (version 4B) spectral files | `SortByTime`, `MaxBytes` |
| [`readTable`](../../+patworks/+io/readTable.m) | function | Read spectra, responses and sample columns from a tidy table | `SpectraColumns`, `SampleIDColumn`, `ResponseColumns`, `MetadataColumns`, `AxisName`, `AxisUnits`, `ResponseUnits` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
