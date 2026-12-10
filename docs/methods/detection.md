# Detection

`patworks.detection`: Find known materials in spectral images, net analyte signal, similarity measures and anomalies.

Guides: [Finding a known material in a spectral image](../TARGET_DETECTION.md), [Choosing and checking a detection threshold](../DETECTION_PERFORMANCE.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.detection.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`applyNetAnalyteSignal`](../../+patworks/+detection/applyNetAnalyteSignal.m) | function | Score new spectra with a fitted net analyte signal model | `ReturnNetSpectra`, `Metadata` |
| [`applyTargetDetection`](../../+patworks/+detection/applyTargetDetection.m) | function | Score a new spectral image with a fitted target detector | `Axis`, `AxisUnits`, `Mask` |
| [`fitNetAnalyteSignal`](../../+patworks/+detection/fitNetAnalyteSignal.m) | function | Fit a net analyte signal (NAS) detector from references and blanks | `EvaluationBlanks`, `NumBackgroundComponents`, `Metadata` |
| [`iterativeTargetDetection`](../../+patworks/+detection/iterativeTargetDetection.m) | function | Find known materials in a spectral image (target detection) | `TargetNames`, `ClutterComponents`, `LowThreshold`, `HighThreshold`, `Confidence`, `Method`, `MaxCondition`, `MaxIterations`, and 3 more |
| [`scoreTargetTiles`](../../+patworks/+detection/scoreTargetTiles.m) | function | Score a large spectral image strip by strip with a fitted detector | `TileHeight`, `Sink`, `Mask`, `Axis`, `AxisUnits` |
| [`spectralSimilarity`](../../+patworks/+detection/spectralSimilarity.m) | function | Cosine similarity of spectra to target spectra (SAM, GSAM, ACE) | `Method`, `Clutter`, `Regularization` |
| [`StreamingRX`](../../+patworks/+detection/StreamingRX.m) | class | Flag unusual pixels in a line-scan image as the lines arrive (RX) | `NumProjections`, `WarmupLines`, `Momentum`, `UpdateLimit`, `Regularization`, `Seed` |
| [`unmixSuccessiveProjection`](../../+patworks/+detection/unmixSuccessiveProjection.m) | function | Find pure pixels in an image and each pixel's fractions | `Mask`, `MaxIterations`, `Tolerance`, `TileSize` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
