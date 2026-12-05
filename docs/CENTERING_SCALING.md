# Choosing a centering and scaling method

PATworks expects **samples in rows and measurements in columns**. Choose the axis before choosing the divisor. Unit variance across samples gives greater weight to low-variance variables. Normalizing a spectrum across its own bands instead removes variation in overall sample intensity. Either operation can discard a meaningful process signal.

All methods below run in base MATLAB. Put a fresh transformer in the pipeline passed to `crossValidate` or `nestedValidate` so each training split learns its own statistics. Retain the fitted value returned by `fit` for subsequent predictions.

Use the [per-spectrum normalization report](NORMALIZATION_REPORT.md) to see the fitted band's actual indices, the applied divisor, and any review flags for each new scan.

## Fixed variable statistics

Use `patworks.preprocessing.VastScaler(Center=…,Scaling=…)` to combine a fitted column location with a fitted divisor. `Center` accepts `"mean"`, `"median"` (default) and `"none"`. Scaling statistics use the original calibration intensities. The transform subtracts the selected location and then divides by the scale.

| Scaling | Divisor per column |
| --- | --- |
| `"none"` (default) | One. Useful for median centering. |
| `"sample-std"` | Calibration standard deviation with denominator *n* − 1. Combine with mean centering for sample autoscaling. |
| `"mad"` | Median absolute deviation from the calibration median, without a normal-distribution multiplier. |
| `"iqr"` | Third minus first quartile. Quantiles interpolate linearly at sorted position 1 + (*n* − 1)*p*. |
| `"range"` | Maximum minus minimum. Mean centering gives classical range scaling. |
| `"maxabs"`, `"rms"` | Maximum absolute value or root mean square of the uncentered variable. |
| `"level"`, `"vast"` | Calibration mean, or sample variance divided by calibration mean. Classical level and VAST scaling assume meaningful nonzero mean levels. Signed means retain their sign. |
| `"log-decay"` | For ordered bands, exp(−*t*/τ), with *t* evenly spaced from zero to one in input column order. `DecayConstant` defaults to 0.3. Use `Center="none"` to compensate for an exponential decay along the axis. |

`CenterValues`, `Scale` and `UnitScaleMask` expose the effective calibration. A zero divisor, or a zero mean in VAST scaling, receives a neutral divisor of one. Sample SD and VAST require at least two training rows. `inverseTransform` restores the column units.

Existing `StandardScaler` uses the **population** standard deviation, and supports mean-only or scale-only operation; `MeanCenter` provides a concise calibration-mean centering step. `ParetoScaler` divides by a power of the population SD. `MinMaxScaler` maps each variable column to its requested feature range. Row-wise `RangeNormalizer`, `VectorNormalizer`, `PeakNormalizer` and `BandNormalizer` operate on individual spectra. `SNV`, `RNV`, `SubsetSNV`, `VSN`, `MSC` and `EMSC` are also consolidated under `patworks.preprocessing`. Classical dispersion- and level-based scaling conventions are discussed by [van den Berg et al. (2006)](https://doi.org/10.1186/1471-2164-7-142).

## Poisson scaling

```matlab
fitted = patworks.preprocessing.PoissonScaler(OffsetPercent=3).fit(Xcal);
Xscaled = fitted.transform(Xnew);
[fitted.Offset; max(fitted.Scale)]
```

Photon and ion counts can have noise SD approximately proportional to the square root of mean signal. The default divides channel *j* by √(|mean(*Xj*)| + offset), using the training rows. The offset is 3% of the largest absolute training mean. Set `OffsetPercent=0` for no regularization. Signed inputs use the absolute mean signal as a scaling convention. A zero divisor receives one. This transformation divides by a learned statistic and preserves a linear intensity scale. A pointwise square-root or Anscombe transformation has a different interpretation. [Eigenvector Poisson scaling documentation](https://www.software.eigenvector.com/docarchive/v79/poissonscale.html)

`Axis="samples"` uses the absolute mean of each individual spectrum, with the additive regularizer learned on calibration. A prediction is independent of other rows supplied in the same call. For inverse sample scaling, retain `s = fitted.scaleFactors(Xnew)` and call `fitted.inverseTransform(Xscaled,RowFactors=s)`.

## Probabilistic quotient normalization

```matlab
template = patworks.preprocessing.PQN(Variables=20:180);
fitted = template.fit(Xcal);
dilution = fitted.dilutionFactors(Xnew);
Xcorrected = fitted.transform(Xnew);
```

By default, each calibration spectrum is normalized by its L1 sum on the selected bands, then their **feature-wise median** forms the reference. Each incoming spectrum is divided by the median of its usable original-intensity/reference quotients. This is algebraically equivalent to first L1-normalizing the incoming row, dividing by the median of its normalized quotients, and retaining the product of the two divisors. A pure uniform dilution yields the same corrected spectrum regardless of its amplitude. Only the support bands estimate the factors; the factors apply to the entire row.

`Variables=[]` uses all columns. `RelativeTolerance` defaults to √eps and excludes reference bands whose absolute intensity is at most that fraction of the maximum over selected bands. `UsableVariables` records the resulting support. `ReferenceSpectrum` supplies an independently chosen reference in original units. `InitialNormalization="none"` learns or accepts a reference in raw calibration units. An empty support, nonpositive median quotient, or zero calibration L1 sum for reference construction has a named error. Invert with `fitted.inverseTransform(Xcorrected,dilution)`. Scores and dilution factors are meaningful only when most contributing bands track the shared multiplicative change. [Dieterle et al. (2006)](https://doi.org/10.1021/ac051632c)

## Blocks, known groups and tensor modes

| Situation | Method and contract |
| --- | --- |
| Several instrument regions or data blocks | `BlockScaler(Groups=blockPerColumn,WithMean=true)` divides every variable of each block by √(sum of within-block column sample variances). A nonconstant block has total sample variance one. Empty groups treat all columns as one block. Noncontiguous columns can share a label. `WithMean=false` retains original offsets. |
| Known instrument, site or acquisition group | `GroupCenter(Mode="within")` subtracts the fitted mean for the specified group. Supply `Metadata.GroupLabels` on fit and transformation. An unknown group raises an error by default. `UnseenGroup="centroid"` explicitly applies the stored equal-group centroid to it. |
| Balance large and small calibration groups | `GroupCenter(Mode="centroid")` averages group means with equal group weights and uses that common offset for all future rows. Group IDs are needed only for fitting. `PooledScale=true` in either mode divides by the square root of pooled within-group sums of squares divided by *n* − number of groups. Singleton groups contribute no within-group degrees of freedom. |
| Remove a spectrum's mean or median | `FeatureModeScaler(Center="mean")` or `Center="median"` centers each row. The default leaves its scale unchanged. For centering followed by row-vector normalization use the existing `CenteredVectorNormalizer`. |
| Excitation, emission, time or other feature modes | `FeatureModeScaler(FeatureShape=[J K],Mode=2,Scaling="rms",Center="mean")` uses a fitted divisor per level of K pooled over training samples and J. It then subtracts the mean along K separately for every sample and J. Other divisors are sample SD, square root of the absolute level mean, or one (`"sample-std"`, `"poisson"`, `"none"`). To restore units, save `fiberCenters(Xnew)` before using `inverseTransform`. |

Each feature-mode transformer handles one declared feature axis on a dense sample-by-flattened-feature matrix, using MATLAB column-major order. For a tensor with sample dimension first, use `reshape(cube,size(cube,1),[])`. Compose transformers to set operation order or process additional feature modes. Ordinary fitted variable centering handles the sample mode across training rows. Selected feature-mode centering is sample-local, so a single future sample and a batch of future samples yield identical preprocessing for that sample.

For cross-validation, pass row-aligned metadata via `SampleMetadata`; PATworks slices these fields for each fit and prediction. For example, use `SampleMetadata=struct('GroupLabels',instrumentID(:))` with a pipeline containing `GroupCenter`. Within-group centering needs a group ID known at measurement time. Supplying a held-out response class as the group ID would leak the answer. Group IDs that define folds and group IDs that supply preprocessing context have distinct roles.
