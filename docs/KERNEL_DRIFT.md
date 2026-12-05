# Comparing the joint distributions of two spectral populations

Use `patworks.monitoring.kernelTwoSampleTest` when two materials or acquisition periods exhibit similar individual band distributions but the relationships among bands may have changed. It measures squared maximum mean discrepancy (MMD²) using the complete spectral vectors. Preprocess both populations consistently and preserve band order. If each variable has a different scale, determine from the measurement which bands should dominate Euclidean distance.

Run `demoJointSpectralDrift` to see two absorbance bands change from positive to negative correlation. Its two panels show the paired band readings for each generated specimen and the distribution obtained by reassigning whole specimens between groups.

```matlab
drift = patworks.monitoring.kernelTwoSampleTest(referenceSpectra,newSpectra, ...
    ReferenceSpecimenIDs=referenceSpecimen,NewSpecimenIDs=newSpecimen);
drift.MMD2
drift.Bandwidth
```

With specimen IDs, each specimen contributes its mean spectrum once, irrespective of scan count. The IDs must be disjoint across populations. Define the specimen as the independent unit from the sampling design. If multiple specimens share a run-level disturbance, a nominal specimen-level p-value can be too optimistic. Centroid distributions also reflect their measurement precision, so compare like acquisition protocols. Without IDs each row is an independent unit.

## Statistic and bandwidth

For distance `d` between spectra, the kernel is `exp(-0.5*(d/Bandwidth)^2)`. PATworks computes the mean similarity between distinct reference units plus the mean similarity between distinct new units, then subtracts twice the mean similarity across populations. The Gaussian kernel and MMD² are dimensionless. The bandwidth is in the Euclidean distance units of the preprocessed spectra. The output records the value and how it was chosen.

The default uses the median of all unordered pair distances in the pooled sample. When the median is zero and at least two spectra differ, it uses the median positive distance. For identical spectra the data-driven bandwidth is reported as zero, MMD² is exactly zero, and a requested permutation test gives p=1. To monitor the same scale across periods, set a positive `Bandwidth` from an independently characterized population.

For a fixed bandwidth and independent draws, excluding self-pairs gives an unbiased estimate of population MMD². A finite sample estimate can be negative. The data-driven bandwidth adapts to the pooled sample and is fixed across all permutations. The original estimator and its population interpretation are developed in equation 3 of the paper. [Gretton et al., *A Kernel Two-Sample Test* (2012)](https://www.jmlr.org/papers/v13/gretton12a.html)

## Randomization and interpretation

The default `NumPermutations=0` returns the descriptive statistic and an empty `PValue`. When independent units are exchangeable under the null, request randomization explicitly. For example, `NumPermutations=999,Seed=27` provides a smallest attainable p-value of 0.001. Each permutation preserves the two group sizes and uses whole units. The statistic is recomputed on the same pooled kernel. The one-sided Monte Carlo p-value is `(1+ExtremeCount)/(1+NumPermutations)`. Numerical ties count towards the upper tail. A private random stream makes draws reproducible.

The preprocessing used for a permutation test should have been specified independently of these labels, fitted on separate calibration data, or estimated symmetrically on the pooled spectra. Using the reference labels to fit or select a transform on the tested reference units can break exchangeability. Consecutive scans, a single batch per period, time trends and repeated rolling comparisons require a design that accounts for those dependencies. A descriptive MMD² or a timeline of batch summaries is often more defensible in these settings. An observed difference can reflect composition, instrumentation or process conditions. Use the existing band-level diagnostics to investigate its source. [Batch monitoring](STABILITY_AND_MONITORING.md)

For `N` pooled units and `p` channels, exact distance and kernel construction require order `N²p` work and order `N²` storage. Each permutation costs up to order `N²`. `EstimatedPairwiseBytes` and `MaxKernelBytes` describe the dominant working arrays, separate from the input spectra and MATLAB overhead. For large scan collections, use representative independent units and a fixed study design before increasing the configured memory budget.
