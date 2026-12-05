# Multiple-interval PLS selection

`patworks.modelSelection.multiIntervalPLSSearch` searches combinations of
spectral windows and PLS component counts. `Width` and `Step` count columns;
they are not physical wavelength distances. The final partial window is
retained. Overlapping windows produce unique original column indices.

Both `intervalPLSSearch` (one interval) and `multiIntervalPLSSearch`
accept `PhysicalIntervals`. Each row specifies inclusive lower and upper
limits in the supplied axis units. Irregular spacing and descending axes
are supported. Each range must lie within the measured axis and contain
at least one channel. Pass the same axis and units at prediction.

```matlab
m = struct('XAxis',wavelength,'XAxisUnits',"nm");
r = patworks.modelSelection.intervalPLSSearch(Xcal,ycal, ...
    Metadata=m,PhysicalIntervals=[1100 1160; 1350 1410], ...
    Components=1:4,Splits=innerSplits);
selectedWavelengths = wavelength(r.SelectedIndices);
yhat = r.BestEstimator.predict(Xnew,Metadata=m);
```

```matlab
search = patworks.modelSelection.multiIntervalPLSSearch(Xtrain,ytrain, ...
    Width=25,Step=25,Components=1:5,FoldIDs=trainingFolds, ...
    Strategy="forward",MaxIntervals=3,MaxCandidates=200);
ypred = search.BestEstimator.predict(Xtest);
```

The default forward search evaluates every permitted initial subset before
greedy additions. Backward search removes windows from the full set.
Exhaustive search evaluates the entire finite subset grid and rejects an
insufficient budget before fitting. Genetic search uses a seeded, bounded
population; it does not guarantee an optimum. `SearchTruncated` records a
budget-limited search. `MandatoryFeatures` and `ExcludedFeatures` refer to
original columns and cannot overlap.

`MaxCandidates` limits unique interval subsets. Component counts,
preprocessing candidates, folds and final refitting add work. Consult
`Work` and `WorkAccountingComplete`; failures that prevent the underlying
engine from returning work counts are reported as incomplete accounting.

Every subset uses the supplied folds and freshly fitted full-spectrum
preprocessing before column selection. A preprocessing factory must return
an unfitted transform and preserve the original spectral width. Row
metadata and fitting weights follow the existing `plsPathSearch` contract.
Built-in scoring defaults to RMSE; custom callbacks need an explicit
minimize/maximize direction.

The winning CV score is a selection score. Use `nestedValidate` around the
complete interval/component/preprocessing search for an outer error
estimate, then retain a separate test set for final evaluation. Selection
stability measures agreement across training resamples; its frequencies
are neither p-values nor prediction accuracy.

See [the complete-search validation guide](SELECTION_EXPANSION.md),
[stability and monitoring](STABILITY_AND_MONITORING.md) and the generated
`demoSelectionStability` example.
