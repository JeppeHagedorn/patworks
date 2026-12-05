# Local spectral preprocessing

Run `demoLocalSpectralPreprocessing` from the examples folder to see a held-out spectrum with an isolated detector spike and two peaks moving in opposite directions. The example uses base MATLAB and prints its feature values in `result.Features`.

```matlab
patworks.setup
addpath('examples')
result = demoLocalSpectralPreprocessing;
result.Features
```

## Spike replacement

`patworks.preprocessing.HampelFilter(Window=7,Threshold=3,MinDeviation=0)` uses the median and median absolute deviation (MAD) of the original intensities within each channel's window. The current channel participates in its window. At the ends the window is shortened to measured channels. The local robust scale is 1.4826022185 times the MAD. A channel is replaced by its local median when its absolute deviation strictly exceeds both the scaled threshold and the optional intensity floor. A zero MAD makes the intensity floor the effective cutoff. Window length is measured in channels.

```matlab
filter = fit(patworks.preprocessing.HampelFilter(Window=7,MinDeviation=.02),Xcal);
[corrected,d] = filter.despike(Xnew);
find(d.Replaced(1,:))
```

Choose the window and floor so narrow genuine peaks are retained. `Replaced`, `LocalMedian` and `RobustSigma` give the evidence for each decision. Prediction rows are independent.

## Anchor-based registration

```matlab
m = struct('XAxis',wavelength,'XAxisUnits',"nm",'FeatureUnits',"AU");
align = fit(patworks.adaptation.PiecewiseSpectralRegistration( ...
    AnchorWindows=[1023 1037;1063 1077],AnchorNames=["A","B"], ...
    MaxShift=2,MinProminence=.15),Xcal,Metadata=m);
[aligned,d] = align.register(Xnew,Metadata=m);
d.AnchorStatus
next = align.transformMetadata(m);
patworks.plotting.plotSpectralRegistration(align,Xnew(1,:),Metadata=m);
```

Choose disjoint windows in increasing physical coordinate order, each containing at least three measured channels and a single identifiable reference peak. Fit learns the calibration mean, or accepts a separately measured `Reference` on the same axis. Each incoming spectrum is matched independently to these fixed positions. `Polarity="min"` searches for troughs. Polarity and the optional minimum prominence in intensity units can be set per anchor. Prominence is evaluated within each window, so its endpoints must encompass the peak flanks.

Sharp local peaks are refined using a three-point quadratic on the physical grid. An eligible peak must lie within `MaxShift` of its reference position. An absent peak, a candidate outside the bound, a plateau or several eligible peaks gives a recorded status. `register` returns NaN for the entire unresolved row and retains candidate coordinates. A pipeline's `transform` stops with the row and anchor name. The diagnostic figure marks candidate positions and labels unresolved anchors.

Matched query positions increase in the same order as the disjoint windows. Between anchors the physical displacement is interpolated linearly. Outside the outer anchors the nearest displacement is held constant. Each row is sampled at `OutputAxis + displacement`. Fit crops `MaxShift` from each physical edge, giving every row the same supported output grid. The original increasing or decreasing axis direction and feature metadata are preserved. The method aligns peak locations with linear interpolation of intensities. An inaccurate reference peak identity can distort local shape or area.

## Named band features

```matlab
extractor = patworks.preprocessing.SpectralBandFeatures( ...
    Bands=[1023 1037;1063 1077],BandNames=["A","B"], ...
    Measures=["area","height","position"]);
fitted = fit(extractor,Xcal,Metadata=m);
[features,d] = fitted.extract(Xnew,Metadata=m);
T = array2table(features,'VariableNames',fitted.OutputNames);
T.Properties.VariableUnits = cellstr(fitted.OutputUnits);
```

Each interval includes its physical endpoints. Their intensities are interpolated from surrounding channels and at least one measured interior point is required. The default straight endpoint baseline is subtracted before calculation. Area is the **signed trapezoidal integral** in increasing axis order, height is the maximum remaining intensity, and position is the physical coordinate of that maximum. For a contiguous flat top the position is its endpoint midpoint. A completely flat band or separated tied maxima give NaN for position and `PeakDefined=false`. Peak comparisons allow eight floating-point spacings at the original band intensity scale, so numerical roundoff on a straight baseline cannot identify a peak. `AtEdge` marks unique maxima or plateaus touching an interval boundary. `transform` stops on an undefined requested position. Area and height alone can always be requested for finite spectra.

Features follow declared band order and then measure order. `transformMetadata` removes the original spectral axis and carries the names and known output units forward. For example, an absorbance band on an nm grid gives AU·nm, AU and nm. If input intensity units are unknown, the corresponding units remain unspecified. In cross-validation put the registration, filters and feature extractor inside the fitted pipeline and pass physical axis metadata consistently.
