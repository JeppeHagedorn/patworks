# Outliers

`patworks.outliers`: Flag unusual samples: T², Q, DModX, leverage, residuals, Cook's distance and novelty detection.

Guides: [Finding unusual and influential samples](../DIAGNOSTICS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.outliers.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`CooksDistance`](../../+patworks/+outliers/CooksDistance.m) | class | Flag calibration samples that pull the regression (Cook's distance) | `Method`, `Threshold`, `Components`, `NJobs` |
| [`DModX`](../../+patworks/+outliers/DModX.m) | class | Flag samples far from a PCA or PLS model (normalised residual SD) | `Confidence`, `MeanCentered` |
| [`HotellingT2`](../../+patworks/+outliers/HotellingT2.m) | class | Flag samples far from the calibration centre inside a PCA or PLS model | `Confidence` |
| [`Leverage`](../../+patworks/+outliers/Leverage.m) | class | Score-space leverage of each sample within the batch you pass | `Confidence` |
| [`mccvOutlierMap`](../../+patworks/+outliers/mccvOutlierMap.m) | function | Find samples that predict badly whichever samples train the model | `NumResamples`, `SampleFraction`, `Groups`, `ThresholdZ`, `SampleIDs`, `Seed`, `NJobs`, `Metadata` |
| [`OneClassSVM`](../../+patworks/+outliers/OneClassSVM.m) | class | Flag samples outside the support of the calibration data | `Nu`, `Kernel`, `KernelScale`, `Degree`, `Coef0`, `Scale`, `Tolerance`, `MaxIterations`, and 1 more |
| [`QResiduals`](../../+patworks/+outliers/QResiduals.m) | class | Flag samples the PCA or PLS model does not describe (Q residuals) | `Confidence`, `Method` |
| [`scoreEllipse`](../../+patworks/+outliers/scoreEllipse.m) | function | Hotelling T² confidence ellipse of one or two score components | `Components`, `Confidence`, `Points`, `NumVertices` |
| [`StudentizedResiduals`](../../+patworks/+outliers/StudentizedResiduals.m) | class | Flag samples with large prediction errors in a PLS model | `Confidence` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
