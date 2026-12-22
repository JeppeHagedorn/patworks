# Which values are missing?

## New spectra have gaps

Fit on complete training rows. Keep the covariance factor to use trimmed
score regression (TSR). Use `transform` for PCA scores and `predict` for
a PLS response.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
x = cal.X(1:32,:);
y = cal.Y(1:32);
z = cal.X(33:end,:);
z(:,101:108) = NaN;
pc = fit(patworks.decomposition.PCA(NumComponents=3,StoreCovariance=true),x);
pl = fit(patworks.regression.PLS(NumComponents=3,StoreCovariance=true),x,y);
scores = transform(pc,z,MissingX="tsr");
yhat = predict(pl,z,MissingX="tsr");
assert(isequal(size(scores),[8 3]) && all(isfinite(yhat)))
```

Without a stored factor, `MissingX="pmp"` projects onto the model plane.
Validate actual band losses against complete spectra on the same held-out
rows. Losing the response-bearing band can defeat either method. An empty
row is an error. Treat an ill-conditioning warning as a reason to check
coverage before using the prediction.

## Calibration spectra have gaps

For column means, learn the fill values separately inside each fold.
Supply an unfitted estimator.

```matlab
x = cal.X;
x(1:6:end,101:108) = NaN;
cv = patworks.modelSelection.imputedCrossValidate( ...
    patworks.regression.PLS(NumComponents=3),x,cal.Y, ...
    FoldIDs=mod((0:cal.NumSamples-1)',5)+1,Scoring="rmse",NJobs=1);
assert(isfinite(cv.Score))
```

Alternatively construct PCA or PLS with `MissingX="em"` and fewer than
`min(n-1,p)` components; it then fits inside each training fold. Check
`Converged` on each fit. When it is false (stopped at `MaxIterations`,
warning `patworks:missing:NotConverged`) the model is still returned:
compare `MaxAbsImputed` with `MaxAbsObserved`, inspect `ImputedValues`
and try another strategy. Raising `MaxIterations` can worsen the
estimates. `crossValidate` keeps such folds and records `EMConverged`;
`gridSearch` and `randomSearch` reject the candidate unless
`AllowNonconvergedEM=true`. EM fits default to TSR for new gaps.

When a block of channels is missing in some spectra, or the variables have
no order, start the Pipeline with `patworks.preprocessing.PCAImputer(NumComponents=A)`
and check `Converged` on the fitted step. For scattered gaps prefer
`FittedImputer(Strategy="interpolate")`.

A `Pipeline` passes NaN only when its first step (after a `FeatureSchema`)
is a `FittedImputer`, a `PCAImputer` or a PCA, PLS or PLSDA with
`MissingX="em"`. SNV and
other steps reject NaN: put them after the imputer.

```matlab
recipe = patworks.Pipeline({patworks.preprocessing.FittedImputer(Strategy="mean"), ...
    patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=3)});
filled = fit(recipe,x,cal.Y);   % learns the fill values of the training rows
yhat = predict(filled,z);       % gaps in new spectra get the same fill
assert(all(isfinite(yhat)))
```

If the model will leave MATLAB, choose this imputer with `Strategy` `"mean"`,
`"median"` or `"constant"`: `"interpolate"`, `PCAImputer`, TSR, PMP and EM filling cannot be
exported ([exporting](exporting.md)). NaN marks a gap; Inf is refused.

## Reference values are missing

PLS with `MissingY="omit"` drops a calibration row if **any** response
is missing. Check `NumOmittedRows`. Keep unassayed rows for prediction,
and evaluate only against known references. Never fill Y with its mean.
