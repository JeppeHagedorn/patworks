# Finding a known material in a spectral image

Use iterative target detection (ITD) to search a spectral image for a known material mixed with its surroundings. Each target needs a reference spectrum on the same bands and in the same physical units as the image. The fit uses the image or a supplied region to learn its background. It works best when the background dominates and the reference library captures the target variability. The rule that matters most: fix the detector and its decision thresholds on
calibration scenes, then check performance on physical specimens and
acquisition batches kept apart from that fitting.

## Which one do I use?

| Task | Use it when | Call |
| --- | --- | --- |
| Find known targets in a scene | You have reference spectra of the targets | `detection.iterativeTargetDetection(cube, library)` |
| Score a new acquisition with a fitted detector | The detector was calibrated earlier | `detection.applyTargetDetection(model, newCube)` |
| Score a large image in bounded memory | Image does not fit in memory at once | `detection.scoreTargetTiles(model, ...)` |
| Compare spectra with targets (SAM, GSAM, ACE) | One similarity score per spectrum and target | `detection.spectralSimilarity(X, targets)` |
| Flag anything unusual, no target known | Line-scan imaging | `detection.StreamingRX` |
| Find pure pixels and fractions | No library; endmembers are in the image | `detection.unmixSuccessiveProjection(X, K)` |

## Worked example

<!-- not run: template for your own data -->
```matlab
% cube is height by width by bands. library is materials by bands.
r = patworks.detection.iterativeTargetDetection(cube,library, ...
    TargetNames=["Material A","Material B"],ClutterComponents=2);
patworks.plotting.plotTargetDetection(r,Target=1);
r.History
mapA = reshape(r.Classifications(:,1),r.ImageSize);
```

From the source checkout, run the following example without external data.
It plants two overlapping synthetic signatures and an unmodeled interferent
at known locations. The plotting function also accepts results from
ordinary samples-by-bands matrices.

<!-- not run: runs a demo, which DemoSmokeTest covers -->
```matlab
patworks.setup
addpath('examples')
demo = demoIterativeTargetDetection;
demo.Metrics
```

## Score a new acquisition with the fitted detector

<!-- not run: template for your own data -->
```matlab
cal = patworks.detection.iterativeTargetDetection(calibrationCube,library, ...
    TargetNames=["Material A","Material B"],Axis=nm,AxisUnits="nm");
model = cal.Model;
fresh = patworks.detection.applyTargetDetection(model,newCube, ...
    Axis=nm,AxisUnits="nm",Mask=measurementROI);
patworks.plotting.plotTargetDetection(fresh,Target=2);
```

Save `model` in a MAT-file to reuse the final library, clutter basis, whitening, signed blank mean and scale, coefficient resolution, and score and Q thresholds. A matrix can contain one spectrum. For a cube, each included pixel is scored independently and results use the same linear row numbering as the scene fit. A shift or reversal of a recorded axis, missing axis metadata, and a different unit are rejected. Fitting without coordinates gives a band-count check and requires the caller to preserve band identity and intensity units. For an earlier saved scene, pass the complete result so its stored target names, decision thresholds and Q limit travel with its geometry.

`fresh.DecisionMode` is `"calibrated"`. Each `"possible"` or `"no-call"` in this result describes the final calibrated detector's single pass. The fitting scene uses `DecisionMode="iterative-scene"` and retains evidence from earlier passes. Applying the calibrated model to the fitting spectra reproduces final scores, contributions and Q residuals. Differences in historical flags can therefore be meaningful. Check performance on physical specimens and acquisition batches kept separate from fitting and threshold selection. The demo's second cube repeats the generated scene layout with fresh simulated noise.

## How to read a result

| Output | Interpretation |
| --- | --- |
| `Contributions` | Jointly estimated nonnegative coefficients of the L1-normalized target spectra. These depend on the reference library and spectral normalization. Converting them to physical mass fractions requires calibration. |
| `Scores` | Each nonnegative target coefficient is standardized using the mean and sample standard deviation of the **signed** joint least-squares coefficients in the fitted clutter. Using signed blanks preserves variation below zero. The effective denominator is in `Model.ScoreScale`. Threshold decisions also require a coefficient above numerical resolution. |
| `QResiduals`, `QLimit` | Weighted squared spectral error after fitting the target and background together, and its image-specific decision limit. A high target coefficient can coincide with a large unexplained residual. |
| `Classifications` | One column per target. **Detected** exceeds the high score threshold in the final fit. **Possible** indicates low-threshold evidence on at least one pass. **No-call** means an unexplained residual exceeded its limit on a pass and takes precedence for every target. Other entries are **clutter**. |
| `PixelClass` | Combined decision over the library. Read the target-specific columns to distinguish materials or see co-detections. |
| `ModelClutterMask`, `ClutterMask` | Pixels used to fit the returned model, and pixels finally classified as clutter. Compare them with `Converged` and `StopReason` when iteration or sample limits intervene. |

Use a logical `Mask` for a region of interest. Excluded pixels retain their
original row indices, carry the label `"excluded"` and have NaN diagnostics.
Every included pixel and reference must be finite and have positive L1 norm.

## Fit and decision rules

1. Normalize each pixel and target by its sum of absolute intensities. Begin with every included pixel as clutter. Fit an uncentered PCA basis to the current clutter. Its leading direction carries the background level into the mixture model.
2. Remove the fitted background subspace from both pixels and references. With `Method="els-gls"`, use the remaining clutter covariance to weight spectral directions. PATworks floors the covariance eigenvalues to bound its condition number and uses a common scaling that leaves fitted coefficients invariant. `Method="els"` gives ordinary extended least squares. Target coefficients are nonnegative and the clutter coefficients are free. Overlapping targets are fitted jointly. An unidentifiable target library raises an error.
3. Standardize target contributions against the current clutter. Compute Q from the weighted residual of the joint fit. PATworks estimates the upper Q limit from the residual second-moment spectrum using the Jackson–Mudholkar approximation, with a two-moment scaled chi-square fallback when the shape is nonpositive or the limit is undefined. Numerical floors handle exact fits. Pixels exceeding either the low target threshold or Q limit leave the clutter population before the next fit.
4. Stop when the population is stable, when another removal would leave fewer than K+2 clutter pixels, or when the iteration budget is exhausted. A feasible removal on the last allowed iteration gets one final refit. Earlier potential detections remain possible unless the final high threshold confirms them or a no-call overrides them. `History` records the removal passes and `FinalRefit` records this last recalibration.

| Setting | PATworks default | Meaning |
| --- | ---: | --- |
| `ClutterComponents` | 1 | Number of leading background directions. Extra components can absorb target signal. Inspect the singular values in `Model.NetTargetSingularValues` when signatures resemble the background or one another. |
| `MaxCondition` | 10 | Largest permitted condition number for the weighting covariance. A value of 1 gives equal weights. |
| `LowThreshold`, `HighThreshold` | 2.5, 5 | One-sided thresholds in clutter standard deviations. They are screening settings. Empirical false-alarm rates require independent blank measurements. |
| `Confidence` | 0.999 | Quantile for the Q limit. The default uses the approximate 99.9th percentile. Its operating characteristics depend on the scene. |
| `MaxIterations` | 10 | Maximum number of clutter-removal passes. |

`Confidence` was called `QConfidence`, and `Axis`/`AxisUnits` were `XAxis`/`XAxisUnits`, before 0.20; the old names still work and warn `patworks:deprecated:<Old>` once per session. The fitted model keeps its axis in `Model.XAxis` and `Model.XAxisUnits`.

For comparison with the presentation, `patworks.detection.spectralSimilarity` returns signed SAM, GSAM or ACE cosines for matrix inputs. For GSAM or ACE, supply the clutter observations used to estimate the covariance. ACE centers spectra on that clutter mean. Zero-norm comparisons return NaN. Each cosine measures similarity to one target independently.

## Evidence and provenance

The four-way partition, replacement model, joint target library and empirical clutter standardization follow Neal B. Gallagher and Nathanial Watson's presentation *Comparison of Target Detection Algorithms for Spectral Imaging*, particularly PDF pages 9–11 and 18–23. The published method describes the uncentered background basis, nonnegative target coefficients, covariance weighting and residual rejection. The MATLAB implementation is independent. Its covariance regularization, numerical safeguards and default settings are explicit above. [Forland, Gallagher and Johnson (2025), section II.B](https://doi.org/10.1117/1.JRS.19.016509) · [Gallagher et al. (2024), ELS and GLS](https://doi.org/10.1016/j.chemolab.2023.105032).

Regression tests compare the joint ELS and ELS–GLS coefficients and weighted residuals with an independently enumerated two-target constrained solution. They also check image indexing, excluded pixels, intensity scaling, rank failure and detection versus no-call behavior. The presentation's original labeled microplastic image and reference library were unavailable for numerical comparison. The generated demo provides known pixel labels for a reproducible check of the implementation.

On the fixed 1,040-pixel demo, the detector identified 61 of 71 pixels containing reference A and 64 of 71 containing reference B. It detected both references in 27 of their 33 shared pixels. None of the 908 background pixels was called detected, three received no-calls, and 21 of 23 pixels containing the unlisted interferent received no-calls. This scene was used in development. Estimating the null variance after clipping negative coefficients to zero initially produced 179 blank detections on the same scene.

In a separate exploratory check, 80 measured M5 corn spectra were converted from absorbance to relative reflectance and split by physical sample into 48 fitting, 16 blank holdout and 16 spiked holdout spectra. The target spectrum and fractional replacements were generated. With a three-component background and the default thresholds fixed before scoring, the calibrated model detected 8/8 replacements at 2% and 7/8 at 8%. One 8% mixture and one blank received no-calls. The other 15 blanks were classified as clutter. The public calibrated detector reproduced all 32 recorded decisions after saving and reloading the fitted model. These percentages describe simulated spectral mixing. A measured material, actual concentrations and independent acquisition batches are needed to establish a detection limit.
