# Core objects

`patworks`: Spectra with their axis, preprocessing steps, pipelines and path setup.

Guides: [Getting started: from spectra to a validated calibration](../GETTING_STARTED.md), [Steps, fitted steps and pipelines](../concepts/PIPELINES.md), [Working with spectral data](../DATA.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`Curation`](../../+patworks/Curation.m) | class | Record of manual data curation: cut axis ranges and excluded samples |  |
| [`doctor`](../../+patworks/doctor.m) | function | Check where MATLAB finds PATworks and its examples | `IncludePaths` |
| [`GettingStarted`](../../+patworks/GettingStarted.m) | function | Run the introductory preprocessing and PLS selection walkthrough |  |
| [`inspect`](../../+patworks/inspect.m) | function | Explore a fitted PCA or PLS model in linked interactive figures | `Confidence`, `ColorBy`, `Visible`, `ShowControls` |
| [`Pipeline`](../../+patworks/Pipeline.m) | class | Chain preprocessing steps and an optional final model |  |
| [`setup`](../../+patworks/setup.m) | function | Add PATworks to the MATLAB path for this session |  |
| [`SpectralData`](../../+patworks/SpectralData.m) | class | Spectra with their axis, responses and sample metadata | `Axis`, `AxisName`, `AxisUnits`, `Y`, `ResponseNames`, `ResponseUnits`, `Samples`, `SampleIDs`, and 4 more |
| [`Transformer`](../../+patworks/Transformer.m) | class | Base class for preprocessing steps: fit once, then transform |  |
| [`version`](../../+patworks/version.m) | function | PATworks version as text, for example "1.1.0" |  |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
