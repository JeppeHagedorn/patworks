# Measuring the distance between spectra

`patworks.metrics.spectralDistance(X,Y)` returns one row per observation in `X` and one column per reference spectrum in `Y`. Both finite numeric matrices must contain the same bands in the same order and physical units. Choose preprocessing on calibration data and apply that fitted preprocessing to both matrices. The distance calculation is available in base MATLAB. The rule that matters most: the distance is only as meaningful as the preprocessing, so fit it once on calibration data and apply the same fitted preprocessing to both sets.

## Which one do I use?

| Method | Interpretation |
| --- | --- |
| `"euclidean"` (default) | Square root of the sum of squared band differences. A change in overall intensity changes the distance. |
| `"manhattan"` | Sum of absolute differences across bands, in the input intensity units. |
| `"cosine"` | One minus the signed cosine, between 0 and 2. Positive rescaling of either spectrum preserves the distance. |
| `"correlation"` | One minus Pearson correlation across bands, between 0 and 2. Removes each spectrum's own offset and is invariant to positive rescaling. |
| `"spectral-angle"` | Angle between the signed spectral vectors, in radians from 0 to π. Opposite directions are π apart. |
| `"mahalanobis"` | Square root of the quadratic form of the spectral difference using the inverse calibration sample covariance. The result is expressed in calibration standard-deviation units. |

## Worked example

Which calibration beer is each test beer most similar to?

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
snv = patworks.preprocessing.SNV();
r = patworks.metrics.spectralDistance(snv.fitTransform(test.X), snv.fitTransform(cal.X), ...
    Method="correlation");
[nearest, which] = min(r, [], 2);
table(test.SampleID, cal.SampleID(which), nearest, ...
    VariableNames=["Test", "NearestCalibration", "Distance"])
```

`r` has one row per test beer and one column per calibration beer. A
correlation distance near 0 means the two spectra have nearly the same shape
after SNV; a test beer whose nearest distance is much larger than the others
lies outside the calibration set.

## Nearest library spectrum and Mahalanobis distance

<!-- not run: template for your own data -->
```matlab
angle = patworks.metrics.spectralDistance(measured,library,Method="spectral-angle");
[nearestAngle,nearestReference] = min(angle,[],2,"omitmissing");
nearestReference(isnan(nearestAngle)) = NaN;

[distance,details] = patworks.metrics.spectralDistance(measured,library, ...
    Method="mahalanobis",Calibration=calibration,Regularization=0.01);
details.CalibrationRank
```

Use an explicit calibration sample to define Mahalanobis geometry. In cross-validation use the training rows for each split. Regularization adds a ridge equal to the specified fraction of the largest calibration covariance eigenvalue. Its default is zero, which requires full rank. With a positive ridge, differences in directions absent from calibration still carry a finite penalty. A completely constant calibration set cannot establish the scale for a relative ridge. The calculation works in a compact singular-vector basis and returns the distance itself. [MathWorks pairwise distance definitions](https://www.mathworks.com/help/stats/pdist2.html)

For cosine and spectral angle, a zero spectrum has undefined direction. For correlation a constant spectrum has undefined direction after centering. Affected pairs return NaN, with row masks in `details.UndefinedSamples` and `details.UndefinedReferences`. For signed SAM, GSAM or ACE similarity scores see [iterative target detection](TARGET_DETECTION.md). Assigning a material from its nearest spectrum requires a separately validated decision rule.
