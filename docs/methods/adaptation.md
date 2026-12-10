# Calibration transfer

`patworks.adaptation`: Move a model to another instrument or condition: map spectra, project out instrument effects, align axes.

Guides: [Transferring a calibration to another instrument](../CALIBRATION_TRANSFER.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.adaptation.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`addOffset`](../../+patworks/+adaptation/addOffset.m) | function | Add an offset to spectra |  |
| [`CanonicalCorrelationTransfer`](../../+patworks/+adaptation/CanonicalCorrelationTransfer.m) | class | Map secondary spectra onto the primary by canonical correlation | `NumComponents`, `NumCanonical` |
| [`checkMetadataFunction`](../../+patworks/+adaptation/checkMetadataFunction.m) | function | Run a metadata function once and check its output | `Metadata`, `PreserveFeatures` |
| [`DirectStandardization`](../../+patworks/+adaptation/DirectStandardization.m) | class | Map secondary-instrument spectra onto the primary instrument (DS) | `BackgroundCorrection` |
| [`divideByReference`](../../+patworks/+adaptation/divideByReference.m) | function | Divide spectra by a reference spectrum or value |  |
| [`DynamicOrthogonalProjection`](../../+patworks/+adaptation/DynamicOrthogonalProjection.m) | class | Remove instrument effects estimated without paired standards (DOP) | `NumComponents`, `KernelScale` |
| [`LoadingSpaceStandardization`](../../+patworks/+adaptation/LoadingSpaceStandardization.m) | class | Standardise spectra to a reference temperature (LSS) | `NumComponents`, `PolynomialOrder`, `ReferenceTemperature`, `TemperatureField`, `Extrapolation`, `LevelTolerance` |
| [`MetadataFunctionTransformer`](../../+patworks/+adaptation/MetadataFunctionTransformer.m) | class | Apply your own function to spectra, with values passed per call | `Func`, `MetadataFields`, `Validate` |
| [`PiecewiseDirectStandardization`](../../+patworks/+adaptation/PiecewiseDirectStandardization.m) | class | Map secondary spectra onto the primary with local windows (PDS) | `WindowLength`, `NumComponents`, `Scale`, `PoolingWindow`, `BackgroundCorrection`, `Storage` |
| [`PiecewiseSpectralRegistration`](../../+patworks/+adaptation/PiecewiseSpectralRegistration.m) | class | Align spectra on peaks whose shift varies along the axis | `AnchorWindows`, `MaxShift`, `Polarity`, `MinProminence`, `AnchorNames`, `Reference` |
| [`scaleByFactor`](../../+patworks/+adaptation/scaleByFactor.m) | function | Multiply spectra by a factor |  |
| [`SpectralRegistration`](../../+patworks/+adaptation/SpectralRegistration.m) | class | Correct a constant axis shift of each spectrum against a reference | `MaxShift`, `Reference`, `SearchPoints`, `ShiftTolerance` |
| [`SpectralSpaceTransform`](../../+patworks/+adaptation/SpectralSpaceTransform.m) | class | Map secondary spectra onto the primary through joint components (SST) | `NumComponents`, `WithMean`, `WithStd` |
| [`subtractReference`](../../+patworks/+adaptation/subtractReference.m) | function | Subtract a reference spectrum or value from spectra |  |
| [`TransferOrthogonalProjection`](../../+patworks/+adaptation/TransferOrthogonalProjection.m) | class | Remove between-instrument directions from every spectrum (TOP) | `Basis`, `NumComponents` |
| [`XAxisInterpolator`](../../+patworks/+adaptation/XAxisInterpolator.m) | class | Resample spectra onto a common axis grid | `CommonXAxis`, `Method`, `Left`, `Right`, `NJobs` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
