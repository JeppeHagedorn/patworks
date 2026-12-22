# Preprocessing

`patworks.preprocessing`: Scatter, baseline, smoothing, derivatives, normalization, scaling, orthogonal filters and variable ranges.

Guides: [Choosing and validating preprocessing](../PREPROCESSING.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.preprocessing.<name>` shows the same.

## Scatter and path length

Remove multiplicative and additive effects of particle size, packing and path length.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`SNV`](../../+patworks/+preprocessing/SNV.m) | class | Center and scale each spectrum to zero mean and unit standard deviation |  |
| [`RNV`](../../+patworks/+preprocessing/RNV.m) | class | Center and scale each spectrum using its lower percentile values | `Percentile`, `Epsilon`, `NJobs` |
| [`SubsetSNV`](../../+patworks/+preprocessing/SubsetSNV.m) | class | SNV with the mean and standard deviation of selected variables | `Variables`, `ZeroScale` |
| [`MSC`](../../+patworks/+preprocessing/MSC.m) | class | Correct offset and scale scatter against a reference spectrum | `Method`, `Reference`, `Weights` |
| [`EMSC`](../../+patworks/+preprocessing/EMSC.m) | class | Correct scatter with a reference spectrum and a polynomial baseline | `Order`, `Method`, `Reference`, `Interferences`, `InterferentSamples`, `NumInterferentComponents`, `Weights` |
| [`EISC`](../../+patworks/+preprocessing/EISC.m) | class | Correct scatter by extended inverted signal correction | `Order`, `Method`, `Reference`, `ConstituentSpectra` |
| [`OPLEC`](../../+patworks/+preprocessing/OPLEC.m) | class | Correct multiplicative path-length effects estimated with the response | `NumComponents` |
| [`VSN`](../../+patworks/+preprocessing/VSN.m) | class | Scatter correction that learns which variables to trust (variable sorting) | `NumParameters`, `ResidualTolerance`, `NumCouples`, `NumIterations`, `Seed`, `NJobs`, `BatchSize`, `MaxMemoryMB`, and 1 more |

## Baseline

Estimate a smooth background under the peaks and subtract it.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`AsLS`](../../+patworks/+preprocessing/AsLS.m) | class | Remove baselines by asymmetric least squares | `Lambda`, `Asymmetry`, `MaxIterations`, `MaxIterationsAfterWarmStart`, `Solver`, `NJobs` |
| [`AirPLS`](../../+patworks/+preprocessing/AirPLS.m) | class | Remove curved baselines by adaptive iteratively reweighted least squares | `Lambda`, `MaxIterations`, `MaxIterationsAfterWarmStart`, `Solver`, `NJobs` |
| [`ArPLS`](../../+patworks/+preprocessing/ArPLS.m) | class | Remove baselines by asymmetrically reweighted penalized least squares | `Lambda`, `Tolerance`, `MaxIterations`, `MaxIterationsAfterWarmStart`, `Solver`, `NJobs` |
| [`BEADS`](../../+patworks/+preprocessing/BEADS.m) | class | Remove the baseline and noise together with sparsity (BEADS) | `Solver`, `Cutoff`, `FilterOrder`, `Asymmetry`, `Lambdas`, `MaxIterations`, `Padding`, `Output` |
| [`IModPolyBaseline`](../../+patworks/+preprocessing/IModPolyBaseline.m) | class | Remove fluorescence baselines by improved modified polyfit | `Order`, `Tolerance`, `MaxIterations` |
| [`SNIPBaseline`](../../+patworks/+preprocessing/SNIPBaseline.m) | class | Remove baselines by iterative peak clipping (SNIP) | `MaxHalfWidth`, `Decreasing`, `Transform`, `PositionUnits`, `Axis` |
| [`TopHatBaseline`](../../+patworks/+preprocessing/TopHatBaseline.m) | class | Remove baselines by morphological opening (top-hat filter) | `HalfWidth`, `SmoothBaseline`, `PositionUnits`, `Axis` |
| [`PolynomialBaseline`](../../+patworks/+preprocessing/PolynomialBaseline.m) | class | Fit and subtract a polynomial baseline from each spectrum | `Order`, `Indices` |
| [`LinearBaseline`](../../+patworks/+preprocessing/LinearBaseline.m) | class | Subtract the straight line through each spectrum's end points |  |
| [`ConstantBaseline`](../../+patworks/+preprocessing/ConstantBaseline.m) | class | Subtract each spectrum's mean over a flat region | `Start`, `End`, `PositionUnits`, `Axis` |
| [`SplineBaseline`](../../+patworks/+preprocessing/SplineBaseline.m) | class | Subtract a cubic spline drawn through anchor points | `Indices` |
| [`RubberbandBaseline`](../../+patworks/+preprocessing/RubberbandBaseline.m) | class | Subtract the lower convex hull of each spectrum | `NJobs` |
| [`ReferenceBaseline`](../../+patworks/+preprocessing/ReferenceBaseline.m) | class | Subtract a reference spectrum, optionally scaled per spectrum | `Reference`, `ScaleReference`, `Start`, `End`, `PositionUnits`, `Axis` |
| [`BackgroundFit`](../../+patworks/+preprocessing/BackgroundFit.m) | class | Subtract a fitted amount of measured background spectra | `Background`, `Baseline`, `Order`, `Lambda`, `Asymmetry`, `NonNegativeScale`, `RemoveBaseline`, `MaxIterations` |

## Smoothing and derivatives

Reduce noise, or take derivatives that remove offsets and sloping baselines.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`SavGol`](../../+patworks/+preprocessing/SavGol.m) | class | Smooth or differentiate spectra with Savitzky-Golay filters | `Window`, `PolyOrder`, `Derivative`, `PaddingMode`, `Dimension` |
| [`NorrisWilliamsDerivative`](../../+patworks/+preprocessing/NorrisWilliamsDerivative.m) | class | Take gap-segment derivatives of spectra (Norris-Williams) | `Window`, `GapSize`, `Derivative`, `PaddingMode` |
| [`SIMCADerivative`](../../+patworks/+preprocessing/SIMCADerivative.m) | class | Take a quadratic first derivative as SIMCA does | `Window`, `PaddingMode` |
| [`WhittakerFilter`](../../+patworks/+preprocessing/WhittakerFilter.m) | class | Smooth spectra with a Whittaker penalized least squares smoother | `Lambda`, `LambdaGrid`, `LambdaScope`, `Weights`, `Solver`, `NJobs` |
| [`PSplineSmoother`](../../+patworks/+preprocessing/PSplineSmoother.m) | class | Smooth spectra with penalized B-splines (P-splines) | `NumKnots`, `Degree`, `Order`, `Lambda`, `LambdaGrid`, `LambdaScope`, `PositionUnits`, `Axis` |
| [`GaussianSmoother`](../../+patworks/+preprocessing/GaussianSmoother.m) | class | Smooth spectra with a Gaussian kernel | `Sigma`, `Truncate`, `PositionUnits`, `Axis` |
| [`LOWESSSmoother`](../../+patworks/+preprocessing/LOWESSSmoother.m) | class | Smooth spectra by locally weighted linear regression (LOWESS) | `Span`, `RobustIterations`, `PositionUnits`, `Axis` |
| [`MeanFilter`](../../+patworks/+preprocessing/MeanFilter.m) | class | Smooth each spectrum with a moving average | `Window`, `PaddingMode` |
| [`MedianFilter`](../../+patworks/+preprocessing/MedianFilter.m) | class | Smooth each spectrum with a moving median | `Window`, `PaddingMode`, `NJobs` |
| [`ModifiedSincFilter`](../../+patworks/+preprocessing/ModifiedSincFilter.m) | class | Smooth spectra with a modified sinc kernel | `Window`, `N`, `Alpha`, `UseCorrections`, `PaddingMode`, `Dimension` |
| [`WaveletDenoiser`](../../+patworks/+preprocessing/WaveletDenoiser.m) | class | Remove noise by thresholding wavelet coefficients | `Wavelet`, `Level`, `Threshold`, `ThresholdRule`, `Extension`, `NoiseEstimate` |

## Normalization of each spectrum

Divide each spectrum by one number of its own (a norm, a peak, a band, a dilution factor).

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`VectorNormalizer`](../../+patworks/+preprocessing/VectorNormalizer.m) | class | Divide each spectrum by its vector norm | `LNorm` |
| [`CenteredVectorNormalizer`](../../+patworks/+preprocessing/CenteredVectorNormalizer.m) | class | Center each spectrum and scale it to unit length | `Variables`, `ZeroScale` |
| [`RangeNormalizer`](../../+patworks/+preprocessing/RangeNormalizer.m) | class | Scale each spectrum to the range 0 to 1, or divide by its maximum | `UseMin` |
| [`PeakNormalizer`](../../+patworks/+preprocessing/PeakNormalizer.m) | class | Divide each spectrum by its value at one point | `Point`, `PositionUnits`, `Axis` |
| [`BandNormalizer`](../../+patworks/+preprocessing/BandNormalizer.m) | class | Divide each spectrum by the mean or area of one band | `Start`, `End`, `PositionUnits`, `Axis`, `Aggregation`, `BaselineCorrection` |
| [`PQN`](../../+patworks/+preprocessing/PQN.m) | class | Correct dilution by probabilistic quotient normalization | `InitialNormalization`, `Variables`, `Reference`, `RelativeTolerance` |
| [`normalizationReport`](../../+patworks/+preprocessing/normalizationReport.m) | function | Report the divisor each spectrum gets from a normalization step | `Step`, `ScanIDs`, `Metadata`, `AbsDivisorLimits` |

## Centring and scaling of each variable

Use statistics of the calibration set per variable: these steps learn from the training rows.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`MeanCenter`](../../+patworks/+preprocessing/MeanCenter.m) | class | Subtract the calibration mean spectrum from every spectrum |  |
| [`GroupCenter`](../../+patworks/+preprocessing/GroupCenter.m) | class | Center spectra by the mean spectrum of their known group | `Mode`, `MetadataField`, `PooledScale`, `UnseenGroup` |
| [`StandardScaler`](../../+patworks/+preprocessing/StandardScaler.m) | class | Center each variable and scale it to unit variance (autoscaling) | `WithMean`, `WithStd` |
| [`ParetoScaler`](../../+patworks/+preprocessing/ParetoScaler.m) | class | Center variables and divide by a power of their standard deviation | `P`, `WithMean` |
| [`VastScaler`](../../+patworks/+preprocessing/VastScaler.m) | class | Center and scale each variable with a choice of location and spread | `Center`, `Scaling`, `DecayConstant` |
| [`PoissonScaler`](../../+patworks/+preprocessing/PoissonScaler.m) | class | Divide by the square root of the mean signal (Poisson scaling) | `OffsetPercent`, `Dimension` |
| [`MinMaxScaler`](../../+patworks/+preprocessing/MinMaxScaler.m) | class | Scale each variable to a fixed range using calibration limits | `FeatureRange`, `Clip` |
| [`BlockScaler`](../../+patworks/+preprocessing/BlockScaler.m) | class | Scale blocks of variables so each block has equal total variance | `VariableGroups`, `WithMean` |
| [`FeatureModeScaler`](../../+patworks/+preprocessing/FeatureModeScaler.m) | class | Scale and center unfolded multiway data along one mode | `FeatureShape`, `Mode`, `Scaling`, `Center` |

## Orthogonal filters

Remove spectral variation that is unrelated to the response or that was measured as a nuisance.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`OSC`](../../+patworks/+preprocessing/OSC.m) | class | Remove spectral components orthogonal to the response | `NumComponents`, `Method`, `MaxIterations`, `Tolerance` |
| [`OPLSFilter`](../../+patworks/+preprocessing/OPLSFilter.m) | class | Remove variation orthogonal to the response with OPLS | `NumComponents` |
| [`DirectOrthogonalization`](../../+patworks/+preprocessing/DirectOrthogonalization.m) | class | Remove the largest spectral variation unrelated to the response | `NumComponents` |
| [`EPO`](../../+patworks/+preprocessing/EPO.m) | class | Project out spectral variation measured for an external factor | `NumComponents` |
| [`GLSW`](../../+patworks/+preprocessing/GLSW.m) | class | Shrink measured nuisance variation by generalized least squares weighting | `Alpha`, `Mode`, `Normalization`, `Center`, `NumComponents`, `ApplyMean` |

## Variable ranges and band features

Keep part of the spectrum, or replace it by band measurements.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`RangeSelector`](../../+patworks/+preprocessing/RangeSelector.m) | class | Keep one or several axis ranges of variables | `Start`, `End`, `PositionUnits`, `Ranges`, `Axis` |
| [`IndexSelector`](../../+patworks/+preprocessing/IndexSelector.m) | class | Keep chosen variables by index, mask or axis value | `Features`, `Axis` |
| [`SpectralBandFeatures`](../../+patworks/+preprocessing/SpectralBandFeatures.m) | class | Measure area, height and peak position of named bands | `Bands`, `BandNames`, `Measures`, `BaselineCorrection` |

## Cleaning, units and missing values

Remove spikes, fill gaps and convert intensity units before anything else.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`HampelFilter`](../../+patworks/+preprocessing/HampelFilter.m) | class | Replace isolated spikes with the local median | `Window`, `Threshold`, `MinDeviation` |
| [`removeCosmicRays`](../../+patworks/+preprocessing/removeCosmicRays.m) | function | Repair cosmic-ray spikes by comparing repeat acquisitions | `Method`, `Threshold`, `Gain`, `ReadVariance`, `ReadNoise`, `SigNu`, `NoiseModel`, `Width`, and 8 more |
| [`estimateDetectorNoise`](../../+patworks/+preprocessing/estimateDetectorNoise.m) | function | Detector gain and read variance from darks or replicates | `Method`, `Groups`, `Dark`, `ReadVariance`, `Threshold`, `SaturationLevel` |
| [`FittedImputer`](../../+patworks/+preprocessing/FittedImputer.m) | class | Fill missing values from calibration statistics or by interpolation | `Strategy`, `FillValue`, `AllMissing` |
| [`PCAImputer`](../../+patworks/+preprocessing/PCAImputer.m) | class | Fill missing values from a PCA model of the calibration data | `NumComponents`, `MaxIterations`, `Tolerance` |
| [`NonNegativeClip`](../../+patworks/+preprocessing/NonNegativeClip.m) | class | Set negative values to zero or to their absolute value | `Mode` |
| [`IntensityConverter`](../../+patworks/+preprocessing/IntensityConverter.m) | class | Convert between absorbance, transmittance and reflectance units | `InputUnit`, `OutputUnit` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
