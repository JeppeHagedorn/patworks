# Plot classes

`patworks.plotting`: The lower-level plot classes behind the inspectors and patworks.plot; use patworks.plot for figures.

Guides: [Plotting: one question, one figure](../PLOTTING.md), [PATworks Visual & Interactive Style (MATLAB R2026b)](../VISUAL_STYLE.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.plotting.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`addConfidenceEllipse`](../../+patworks/+plotting/addConfidenceEllipse.m) | function | Draw a confidence ellipse around 2-D points | `Confidence`, `NStd` |
| [`annotatePoints`](../../+patworks/+plotting/annotatePoints.m) | function | Write labels next to points on an axes | `FontSize`, `Offset`, `Color`, `FontWeight` |
| [`BasePlot`](../../+patworks/+plotting/BasePlot.m) | class | Base class of the older plot classes (figure, axes and options) | `Visible`, `FigSize` |
| [`calculateYLimForXLim`](../../+patworks/+plotting/calculateYLimForXLim.m) | function | Y-axis limits that fit the data inside an x range | `Margin` |
| [`DetectionPerformancePlot`](../../+patworks/+plotting/DetectionPerformancePlot.m) | class | ROC and precision-recall curves linked to the spectra | `Axis`, `Unit` |
| [`Display`](../../+patworks/+plotting/Display.m) | class | Interface for objects that draw a figure (show and render) |  |
| [`DistancesPlot`](../../+patworks/+plotting/DistancesPlot.m) | class | Draw a distance per sample, or one distance against another | `X`, `ConfidenceLines`, `SampleIDs`, `Annotations` |
| [`ExplainedVariancePlot`](../../+patworks/+plotting/ExplainedVariancePlot.m) | class | Draw explained variance per component and cumulated | `Threshold` |
| [`FeatureSelectionPlot`](../../+patworks/+plotting/FeatureSelectionPlot.m) | class | Draw spectra with the excluded variable regions shaded | `SelectionColor`, `SelectionAlpha`, `Labels`, `ColorBy`, `Colormap`, `ColorMode`, `ColorbarLabel` |
| [`getColorsFromLabels`](../../+patworks/+plotting/getColorsFromLabels.m) | function | Give each sample the color of its group |  |
| [`InfluenceExplorer`](../../+patworks/+plotting/InfluenceExplorer.m) | class | Linked Q/T² map, spectra and contributions for a PCA or PLS model | `XTest`, `XValidation`, `Axis`, `AxisLabel`, `Metadata`, `TestMetadata`, `ValidationMetadata`, `SampleIDs`, and 11 more |
| [`InnerRelationsPlot`](../../+patworks/+plotting/InnerRelationsPlot.m) | class | Plot PLS X scores against response scores, one panel per LV | `XTestScores`, `YTestScores`, `XValidationScores`, `YValidationScores`, `Components`, `ComponentNumbers`, `Annotations`, `TestAnnotations`, and 8 more |
| [`isDisplayable`](../../+patworks/+plotting/isDisplayable.m) | function | True if an object has show and render methods |  |
| [`LatentDiagnosticsPlot`](../../+patworks/+plotting/LatentDiagnosticsPlot.m) | class | Linked T² and Q views with a component-count selector | `XTest`, `XValidation`, `Components`, `InitialComponent`, `Confidence`, `QLimitMethod`, `T2LimitMethod`, `Metadata`, and 9 more |
| [`linkSelections`](../../+patworks/+plotting/linkSelections.m) | function | Link sample selection across diagnostic views | `LinkComponents` |
| [`LoadingsPlot`](../../+patworks/+plotting/LoadingsPlot.m) | class | Draw loading vectors against the variable axis | `Components`, `FeatureNames`, `ComponentLabel`, `ValueLabel`, `ExplainedVariance` |
| [`OutlierTriagePlot`](../../+patworks/+plotting/OutlierTriagePlot.m) | class | Sort PLS calibration samples by T², Q and Cook's distance | `XTest`, `YTest`, `Confidence`, `Response`, `ViewMode`, `Metadata` |
| [`plotBootstrapCI`](../../+patworks/+plotting/plotBootstrapCI.m) | function | Plot bootstrap confidence bands of loadings, VIP or coefficients | `BandType`, `Style`, `Threshold`, `Highlight`, `ShowZero`, `Axis`, `Visible`, `Parent` |
| [`plotCVSplits`](../../+patworks/+plotting/plotCVSplits.m) | function | Show which samples are in training and test in each CV split | `InnerOf`, `SplitIndices`, `Groups`, `Labels`, `SampleIDs`, `Visible` |
| [`plotDesignSpace`](../../+patworks/+plotting/plotDesignSpace.m) | function | Map the probability of meeting all specifications over two factors | `DesignRuns`, `ShowOptimum`, `ShowMetrics`, `Parent`, `Title`, `Visible` |
| [`plotMCCVOutliers`](../../+patworks/+plotting/plotMCCVOutliers.m) | function | Plot each sample's Monte Carlo CV error mean against its spread | `Parent`, `AnnotateFlagged`, `ShowMetrics`, `Title`, `Visible` |
| [`plotPairedModelComparison`](../../+patworks/+plotting/plotPairedModelComparison.m) | function | Plot the paired held-out errors of two models | `Response`, `Level`, `Visible` |
| [`plotPLSComponentSelection`](../../+patworks/+plotting/plotPLSComponentSelection.m) | function | Plot CV error against the number of PLS components | `Names`, `ScoreLabel`, `Visible` |
| [`plotRegressionResiduals`](../../+patworks/+plotting/plotRegressionResiduals.m) | function | Plot prediction errors against the reference, per cohort | `Response`, `Cohorts`, `Unit`, `Visible` |
| [`plotResidualControlChart`](../../+patworks/+plotting/plotResidualControlChart.m) | function | Plot EWMA and CUSUM charts of prediction residuals | `Response`, `ResponseLabel`, `Visible` |
| [`plotSpectralRegistration`](../../+patworks/+plotting/plotSpectralRegistration.m) | function | Show how one spectrum is aligned to the reference peaks | `Metadata`, `Visible` |
| [`plotTargetDetection`](../../+patworks/+plotting/plotTargetDetection.m) | function | Plot target scores, decisions and residuals of a detection | `Target`, `Visible` |
| [`PredictedVsActualPlot`](../../+patworks/+plotting/PredictedVsActualPlot.m) | class | Draw predicted against reference values with a metrics box | `Response`, `Label`, `ShowMetrics`, `NumComponents`, `CVRMSE`, `Units`, `SampleIDs` |
| [`QQPlot`](../../+patworks/+plotting/QQPlot.m) | class | Compare residual quantiles with a normal distribution | `Response`, `AddReferenceLine`, `AddConfidenceBand`, `Annotations` |
| [`RegressionInfluencePlot`](../../+patworks/+plotting/RegressionInfluencePlot.m) | class | Linked Cook's distance and residual-leverage views | `Method`, `NJobs`, `Components`, `InitialComponent`, `Response`, `Metadata`, `SampleMetadata`, `SampleIDs`, and 2 more |
| [`ResidualDistributionPlot`](../../+patworks/+plotting/ResidualDistributionPlot.m) | class | Draw a histogram of residuals with a normal curve | `Response`, `Bins`, `Density`, `AddNormalCurve`, `ShowMetrics` |
| [`ScoresPlot`](../../+patworks/+plotting/ScoresPlot.m) | class | Draw a scatter of two score components | `Components`, `ComponentLabel`, `ExplainedVariance`, `ExplainedYVariance`, `ConfidenceEllipse`, `SampleIDs`, `Annotations`, `ShowOrigin` |
| [`ScreeningRatioPlot`](../../+patworks/+plotting/ScreeningRatioPlot.m) | class | Draw screened PLS pipelines by RMSECV and RMSECV/RMSEC | `ColorBy`, `MaxRatio`, `RMSECVLimit`, `SelectedModelID`, `ShowPareto`, `ShowThresholds`, `ShowMetrics` |
| [`SelectionLink`](../../+patworks/+plotting/SelectionLink.m) | class | Keep the selected samples in step across linked diagnostic views | `LinkComponents` |
| [`setupFigure`](../../+patworks/+plotting/setupFigure.m) | function | Create a figure and axes in the PATworks style | `FigSize`, `Visible`, `Mode`, `Title`, `XLabel`, `YLabel` |
| [`SpectraPlot`](../../+patworks/+plotting/SpectraPlot.m) | class | Draw spectra as lines, colored by label or reference value | `ColorBy`, `ColorMode`, `Colormap`, `ColorbarLabel`, `Labels`, `ShowEnvelope`, `ReverseX` |
| [`Style`](../../+patworks/+plotting/Style.m) | class | Colors, fonts, marker and figure-size constants of the PATworks style |  |
| [`YResidualsPlot`](../../+patworks/+plotting/YResidualsPlot.m) | class | Draw residuals against sample number or another variable | `XValues`, `Response`, `AddZeroLine`, `AddConfidenceBand`, `Annotations` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
