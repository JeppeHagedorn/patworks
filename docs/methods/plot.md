# Plots

`patworks.plot`: One-call figures with the PATworks look, each returning a plot object.

Guides: [Plotting: one question, one figure](../PLOTTING.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.plot.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`biplot`](../../+patworks/+plot/biplot.m) | function | Plot sample scores and variable loadings of two components together | `Components`, `Scaling`, `ColorBy`, `Labels`, `VariableLabels`, `MaxVariables`, `ShowArrows` |
| [`blandAltman`](../../+patworks/+plot/blandAltman.m) | function | Bland-Altman plot of agreement between prediction and reference | `ColorBy`, `Response` |
| [`bootstrap`](../../+patworks/+plot/bootstrap.m) | function | Plot bootstrap confidence bands along the spectral axis | `Quantity`, `Column`, `Bands`, `Threshold`, `Axis` |
| [`candidates`](../../+patworks/+plot/candidates.m) | function | Plot the CV curve of every preprocessing candidate | `TopK`, `Labels`, `ComponentParameter`, `Compare`, `CompareName`, `Units` |
| [`classScores`](../../+patworks/+plot/classScores.m) | function | Plot each sample's distance to two classes (Coomans plot) | `Classes`, `Truth`, `LogScale` |
| [`coefficients`](../../+patworks/+plot/coefficients.m) | function | Plot the regression vector along the spectral axis | `Response`, `Exclude` |
| [`comparison`](../../+patworks/+plot/comparison.m) | function | Plot a paired comparison of two models' prediction errors | `Response`, `View`, `Level`, `Units` |
| [`confusion`](../../+patworks/+plot/confusion.m) | function | Plot the confusion matrix of a classifier | `Truth`, `Classes` |
| [`contributions`](../../+patworks/+plot/contributions.m) | function | Plot one sample's Q or T² contribution along the spectral axis | `Row`, `Statistic`, `Calibration`, `Exclude` |
| [`correlation`](../../+patworks/+plot/correlation.m) | function | Plot the correlation of each variable with a response | `Response`, `Exclude` |
| [`correlationLoadings`](../../+patworks/+plot/correlationLoadings.m) | function | Plot each variable's correlation with two component scores | `Components`, `Highlight`, `VariableLabels`, `ColorBy`, `ShowResponses` |
| [`cvCurve`](../../+patworks/+plot/cvCurve.m) | function | Plot RMSECV (and RMSEC) against the number of components | `Candidate` |
| [`cvSchemes`](../../+patworks/+plot/cvSchemes.m) | function | Compare cross-validation designs side by side | `GroupBy`, `Names`, `NumFolds`, `Seed`, `Groups`, `Labels` |
| [`designSpace`](../../+patworks/+plot/designSpace.m) | function | Plot DoE design points, optionally over a response surface | `Factors`, `Fixed`, `Response`, `ResponseName`, `ResponseUnits`, `GridSize` |
| [`distances`](../../+patworks/+plot/distances.m) | function | Plot Hotelling T², Q residual or Cook's distance per sample | `Statistic`, `Calibration`, `Confidence`, `QLimitMethod`, `ColorBy`, `NumLabels`, `Response` |
| [`effects`](../../+patworks/+plot/effects.m) | function | Plot partial dependence and accumulated local effect curves | `ICE`, `MaxICE`, `Centered`, `Rug`, `FeatureLabel`, `YLabel` |
| [`embedding`](../../+patworks/+plot/embedding.m) | function | Plot a two-dimensional UMAP or t-SNE map of the samples | `Components`, `ColorBy`, `Neighbors`, `ShowReference`, `AxisLabel` |
| [`importance`](../../+patworks/+plot/importance.m) | function | Plot VIP scores or selectivity ratios along the spectral axis | `Method`, `Threshold`, `Exclude` |
| [`innerRelation`](../../+patworks/+plot/innerRelation.m) | function | Plot X scores against Y scores for one PLS component | `Component`, `Response`, `ColorBy` |
| [`intervals`](../../+patworks/+plot/intervals.m) | function | Plot prediction intervals against reference values | `Lower`, `Upper`, `Coverage`, `Response` |
| [`landscape`](../../+patworks/+plot/landscape.m) | function | Plot a two-dimensional landscape or image map | `Sample`, `SampleMode`, `XAxis`, `YAxis`, `XLabel`, `YLabel`, `ColorLabel`, `Diverging`, and 6 more |
| [`loadings`](../../+patworks/+plot/loadings.m) | function | Plot component loadings (or weights) along the spectral axis | `Kind`, `Components`, `Exclude` |
| [`loadingsHeatmap`](../../+patworks/+plot/loadingsHeatmap.m) | function | Plot loadings of many components as a variables-by-components map | `Kind`, `Components`, `Normalize` |
| [`multiwayLoadings`](../../+patworks/+plot/multiwayLoadings.m) | function | Plot the loadings of one mode of a PARAFAC or Tucker model | `Mode`, `Axis`, `AxisLabel`, `Components` |
| [`outlierMap`](../../+patworks/+plot/outlierMap.m) | function | Plot score distance (Hotelling T²) against orthogonal distance (Q) | `Calibration`, `Confidence`, `QLimitMethod`, `ColorBy`, `NumLabels` |
| [`permutation`](../../+patworks/+plot/permutation.m) | function | Plot a response-permutation null distribution | `Alpha`, `StatisticLabel`, `NumBins` |
| [`pipeline`](../../+patworks/+plot/pipeline.m) | function | Draw how a fitted model was built, step by step | `Thumbnails`, `ColorBy`, `Summary`, `MaxSpectra`, `Orientation`, `Predictions`, `Response`, `Title`, and 3 more |
| [`Plot`](../../+patworks/+plot/Plot.m) | class | Standard result of every patworks.plot function |  |
| [`predicted`](../../+patworks/+plot/predicted.m) | function | Plot predicted against reference values | `Response`, `Metrics`, `Names`, `Predictions` |
| [`preprocessing`](../../+patworks/+plot/preprocessing.m) | function | Plot the spectra before and after each preprocessing step | `Steps`, `ColorBy`, `Exclude`, `Title`, `Subtitle`, `Parent`, `Visible` |
| [`regions`](../../+patworks/+plot/regions.m) | function | Plot the selected wavelength regions over the mean spectrum | `Axis`, `YLabel` |
| [`residuals`](../../+patworks/+plot/residuals.m) | function | Plot prediction residuals against prediction, reference, order or time | `Versus`, `TimeColumn`, `Limits`, `ColorBy`, `Response` |
| [`scores`](../../+patworks/+plot/scores.m) | function | Plot sample scores on two latent components | `Components`, `ColorBy`, `Ellipse`, `Confidence` |
| [`scree`](../../+patworks/+plot/scree.m) | function | Plot explained variance per component with its cumulative sum |  |
| [`screening`](../../+patworks/+plot/screening.m) | function | Plot a screen's cloud: cross-validated error against the overfit ratio | `ColorBy`, `Chosen`, `Units` |
| [`searchPath`](../../+patworks/+plot/searchPath.m) | function | Draw how a model-selection search arrived at its recipe | `TopK`, `Chosen`, `MaxNodes`, `Units` |
| [`shapley`](../../+patworks/+plot/shapley.m) | function | Plot Shapley attributions or permutation importance of a model | `View`, `Sample`, `Signed`, `Layout`, `Axis`, `AxisLabel`, `Units` |
| [`spectra`](../../+patworks/+plot/spectra.m) | function | Plot spectra against their axis | `ColorBy`, `Summary`, `Exclude`, `YLabel` |
| [`splits`](../../+patworks/+plot/splits.m) | function | Plot which samples are in which cross-validation split | `GroupBy` |
| [`stability`](../../+patworks/+plot/stability.m) | function | Plot how often each variable is selected across resamples | `Threshold`, `MeanSpectrum`, `Axis` |
| [`trajectory`](../../+patworks/+plot/trajectory.m) | function | Plot predictions over time or sample order, per batch | `TimeColumn`, `GroupBy`, `Chart`, `ChartReference`, `Target`, `Lambda`, `LimitMultiplier`, `Allowance`, and 3 more |
| [`transfer`](../../+patworks/+plot/transfer.m) | function | Plot how transfer standards differ between two instruments | `View`, `Names`, `YLabel` |
| [`tuning`](../../+patworks/+plot/tuning.m) | function | Plot the cross-validated score over the tuned hyperparameters | `Parameters`, `LogScale`, `Units` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
