# Method catalogue

Every public class and function of PATworks (377 in all), by namespace. Each namespace page lists its members with a one-line summary, their options and a link to the source; the [guides](../README.md) explain when to use which. The [plot gallery](plot-gallery.md) shows every `patworks.plot` function with its example.
Every public class and function of PATworks (378 in all), by namespace. Each namespace page lists its members with a one-line summary, their options and a link to the source; the [guides](../README.md) explain when to use which. The [plot gallery](plot-gallery.md) shows every `patworks.plot` function with its example.

## Core workflow

| Namespace | Members | What is in it |
| --- | ---: | --- |
| [Core objects](core.md) (`patworks`) | 8 | Spectra with their axis, preprocessing steps, pipelines and path setup. |
| [Plots](plot.md) (`patworks.plot`) | 43 | One-call figures with the PATworks look, each returning a plot object. |
| [Composition](compose.md) (`patworks.compose`) | 3 | Preprocess column blocks differently, join preprocessings, use MATLAB learners in a pipeline. |

## Preprocessing, transfer and augmentation

| Namespace | Members | What is in it |
| --- | ---: | --- |
| [Preprocessing](preprocessing.md) (`patworks.preprocessing`) | 61 | Scatter, baseline, smoothing, derivatives, normalization, scaling, orthogonal filters and variable ranges. |
| [Calibration transfer](adaptation.md) (`patworks.adaptation`) | 16 | Move a model to another instrument or condition: map spectra, project out instrument effects, align axes. |
| [Augmentation](augmentation.md) (`patworks.augmentation`) | 9 | Add random, realistic variation to training spectra. |

## Models and variable selection

| Namespace | Members | What is in it |
| --- | ---: | --- |
| [Regression](regression.md) (`patworks.regression`) | 29 | Predict responses from spectra. |
| [Classification](classification.md) (`patworks.classification`) | 9 | Assign classes, or accept and reject samples per class. |
| [Decomposition](decomposition.md) (`patworks.decomposition`) | 12 | Summarise and explore spectra: PCA and its robust, sparse and rotated forms, MCR, maps and autoencoders. |
| [Multiway models](multiway.md) (`patworks.multiway`) | 5 | Three-way data such as EEM or batch trajectories. |
| [Variable selection](featureSelection.md) (`patworks.featureSelection`) | 9 | Select wavelengths or windows; the fold-aware selectors belong inside a pipeline. |

## Validation, selection and metrics

| Namespace | Members | What is in it |
| --- | ---: | --- |
| [Model selection and validation](modelSelection.md) (`patworks.modelSelection`) | 27 | Folds, cross-validation, searches and screens, resampling and the choice of samples to assay. |
| [Metrics](metrics.md) (`patworks.metrics`) | 20 | Prediction errors, class scores, regression statistics, model comparison, detection limits and spectral distances. |
| [Method validation](validation.md) (`patworks.validation`) | 8 | Accuracy, precision and range of an analytical method, simulated instrument errors and validation reports. |
| [Reports](report.md) (`patworks.report`) | 3 | One-call calibration and classification reports, and a report builder. |

## Diagnostics, monitoring and data

| Namespace | Members | What is in it |
| --- | ---: | --- |
| [Outliers](outliers.md) (`patworks.outliers`) | 9 | Flag unusual samples: T², Q, DModX, leverage, residuals, Cook's distance and novelty detection. |
| [Diagnostics](diagnostics.md) (`patworks.diagnostics`) | 5 | Diagnostic numbers without a GUI: Q/T² paths and contributions, inner relations, Cook's distance, workflow summary. |
| [Inspectors](inspector.md) (`patworks.inspector`) | 10 | Explore fitted models and screens in linked, interactive figures. |
| [Apps](app.md) (`patworks.app`) | 3 | Windows that do one job visually and hand back PATworks objects (experimental). |
| [Explanations](explain.md) (`patworks.explain`) | 8 | Explain a fitted model: permutation importance, Shapley values, PDP, ICE and ALE. |
| [Detection](detection.md) (`patworks.detection`) | 8 | Find known materials in spectral images, net analyte signal, similarity measures and anomalies. |
| [Monitoring](monitoring.md) (`patworks.monitoring`) | 7 | Watch a running model: residual charts, batch shifts, blend end points and sampling error. |
| [Design of experiments](doe.md) (`patworks.doe`) | 13 | Plan runs, fit response surfaces, rank candidates, map the design space, ASCA. |
| [Reading spectra](io.md) (`patworks.io`) | 7 | Read JCAMP-DX, SPC, OPUS and text files, and check axis and units at prediction time. |
| [Bundled datasets](datasets.md) (`patworks.datasets`) | 6 | Load a bundled study as SpectralData or plain arrays. |
| [Plot classes](plotting.md) (`patworks.plotting`) | 38 | The lower-level plot classes behind the inspectors and patworks.plot; use patworks.plot for figures. |
| [Utilities](utils.md) (`patworks.utils`) | 3 | Lists of what the toolbox provides. |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
