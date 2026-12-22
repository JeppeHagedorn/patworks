# Missing values in PCA and PLS

A spectrum has a gap. First find out whether the gap is in the calibration data, in a new measurement, or in a laboratory reference. The answer determines where to set the option.

| What is missing? | First action | Check before using the result |
| --- | --- | --- |
| Channels in a new spectrum | Use `transform` for PCA scores or `predict` for a PLS response. Choose `MissingX` on that call. | Simulate the same gap on complete validation spectra. |
| Cells in calibration X | [Fill them in the first pipeline step](#choose-how-to-fill-calibration-gaps), or set `MissingX="em"` on the constructor. | Check `Converged` on every fit and estimate error on known values. |
| A reference in Y | Set `MissingY="omit"` on PLS if a complete-case fit is appropriate. | Check the omitted rows, batches and response range. |
| A whole sample or calibration variable | Review acquisition and the axis before fitting. | Recover the measurement or explicitly revise the data and model. |

The default is to reject NaN. A missing reading and a measured zero carry different information. Keep the original axis and mark a missing reading with NaN. Removing columns only from new spectra changes the model inputs.

## Score a new spectrum

This example uses 30 calibration beers for fitting and ten more for a practice check. It leaves the study's test partition untouched. Run the sections in order. With the installed toolbox, `open beerMissingBands` opens the full [Learn exercise](LEARN.md).

```matlab
beer = patworks.datasets.load("beer");
cal = beer.role("calibration");
channels = find(cal.Axis >= 600 & cal.Axis <= 1320);
x = cal.X(:,channels(1:5:end));
y = cal.Y;
train = mod((1:cal.NumSamples)',4) ~= 0;
pc = fit(patworks.decomposition.PCA(NumComponents=3,StoreCovariance=true),x(train,:));
pls = fit(patworks.regression.PLS(NumComponents=3,StoreCovariance=true),x(train,:),y(train));
```

Hide the last eight wavelengths. Keep their true values for the check. Trimmed score regression (TSR) uses the calibration covariance factor. `StoreCovariance=true` keeps that factor during fitting. Projection to the model plane (PMP) fits the loadings to the observed channels and works without the factor.

```matlab
known = x(~train,:);
query = known;
lost = size(query,2)-7:size(query,2);
query(:,lost) = NaN;
scores = transform(pc,query,MissingX="tsr");
rebuilt = inverseTransform(pc,scores);
pred = [predict(pls,known), predict(pls,query,MissingX="tsr"), ...
    predict(pls,query,MissingX="pmp")];
rmse = sqrt(mean((pred-y(~train)).^2,1));
disp(array2table(rmse,VariableNames=["Complete","TSR","PMP"]))
hiddenRMSE = sqrt(mean((rebuilt(:,lost)-known(:,lost)).^2,"all"));
disp(hiddenRMSE)
```

With this grid, the extract errors are about 0.196, 0.226 and 0.241 degrees Plato. Ten beers give a very uncertain error, and these ten happen to be easy: the same model fits its 30 training beers with an error of about 0.59, and rotating the validation role through all four groups of ten gives about 0.69. Read the gapped errors relative to the complete one on the same rows (about 1.15 times for TSR and 1.23 for PMP), and judge an absolute limit on a larger validation set. The last number printed is an absorbance error. Compare each error with a limit in its own units. To test a different detector fault, change `lost` and repeat on the same validation rows. An entire lost response-bearing band can leave a finite prediction with very little predictive value.

## Check a calibration fit

Choose fewer components than `min(n-1,p)`. Iterative imputation starts with column means and updates the gaps from the model's reconstruction. Inspect the convergence diagnostics before using the result. The following practice fit uses only training rows.

```matlab
a = x(train,:);
a(1:5:end,12:14) = NaN;
fitted = fit(patworks.decomposition.PCA(NumComponents=3,MissingX="em"),a);
disp([fitted.TerminationReason,string(fitted.NumIterations)])
assert(fitted.Converged, "Review the imputation before fitting the next model.")
disp([fitted.LastRelativeChange,fitted.MaxAbsImputed,fitted.MaxAbsObserved])
completed = a;
completed(fitted.MissingIndices) = fitted.ImputedValues;
assert(isequal(completed(~isnan(a)),a(~isnan(a))))
```

- **complete-data** means there was nothing to impute.
- **relative-change** means the update met the tolerance. Validate the hidden values and the downstream predictions separately.
- **maximum-iterations** means the tolerance was not met: `Converged` is false and `fit` warns `patworks:missing:NotConverged` with the last relative update and the imputed and observed magnitudes. The model is still returned, fitted to the last completed matrix. Compare `MaxAbsImputed` with `MaxAbsObserved` and `ImputedValues` with measured values in the same channels. Increasing the cap can amplify a poor estimate. Inspect the affected rows and repeat with a simpler alternative.

Plain `fit` and `crossValidate` keep a non-converged fit and warn; `crossValidate` also records each fold in `EMConverged` and `EMConvergence`. `gridSearch` and `randomSearch` instead count a candidate with any non-converged fold as failed (`patworks:modelSelection:EMNotConverged`) unless you pass `AllowNonconvergedEM=true`.

PLS uses the response while updating the training spectra. PCA uses X alone. An EM fit defaults to TSR on incomplete new rows. In a pipeline, check whether earlier preprocessing steps accept NaN before it reaches the model.

## Keep imputation inside validation

For a baseline, supply an unfitted imputer. Each fold estimates its means from the training rows. These example folds assume independent samples. Keep batches or specimens together when they are the units that must generalize.

```matlab
fold = mod((1:size(a,1))'-1,5)+1;
cv = patworks.modelSelection.imputedCrossValidate( ...
    patworks.regression.PLS(NumComponents=3),a,y(train), ...
    FoldIDs=fold,Imputer=patworks.preprocessing.FittedImputer(Strategy="mean"), ...
    Scoring="rmse",NJobs=1);
disp(cv.Score)
```

For the full comparison, run `beerImputationCheck`. It fills only the missing training entries, compares the results with their hidden values and uses TSR for validation spectra under both strategies. In this example the better absorbance reconstruction gives a slightly larger extract error, and both gapped errors are at or below the cross-validated error on complete spectra (0.891 and 0.931 against 0.935 degrees Plato): the gaps do not measurably worsen prediction here. The simple baseline above uses the training means on validation spectra too, so its score answers a different question.

## Choose how to fill calibration gaps

Put the fill in the first step of a pipeline, so every fold learns its own.
Two questions decide where to start: are the gaps single scattered channels
or wide blocks, and do neighbouring channels resemble each other?

| First step | Use it when | Avoid it when |
| --- | --- | --- |
| `FittedImputer(Strategy="interpolate")` | Single channels are missing here and there in spectra with an ordered axis. Start here. | A gap is wide enough to hide a band, or the variables have no order. |
| `PCAImputer(NumComponents=A)` | A block of channels is missing in some spectra but measured in others, or the variables have no order. | It does not converge, or the same channels are missing in every calibration sample. |
| `FittedImputer(Strategy="mean")` or `"median"` | You need a baseline that always gives a fit, or an exported model that accepts gaps. | It is the only method you tried. |

`PCAImputer` fits `PCA(MissingX="em")` to the training rows and passes the
completed spectra on, with observed values unchanged. New rows are filled
from the fitted PCA model by TSR. Unlike `PCA(MissingX="em")` as a step, it
returns spectra and not scores, so any preprocessing and any model can follow.

A comparison on four bundled studies (beer, corn, barley, glucose; 200
channels, simulated gaps in 1 to 40 % of the cells, nested grouped
validation) supports this order. The table gives the prediction error divided
by that of mean filling, averaged over studies and gap fractions. A fit that did not
converge was replaced by mean filling, and its share is in the last column.
For glucose the folds held out sets, not single batches. Two of the five sets
[hold the same batches](DATA.md#load-a-bundled-study), so its errors are
optimistic for every method.

| Gaps in the calibration spectra | New spectra | Interpolation | `PCAImputer` | `PLS(MissingX="em")` | `PCAImputer` fits replaced |
| --- | --- | --- | --- | --- | --- |
| Scattered channels | complete | 0.78 | 0.85 | 1.04 | 32 of 170 |
| Scattered channels | same kind of gaps | 0.69 | 0.69 | 0.89 | |
| One block per spectrum | complete | 1.08 | 0.79 | 1.01 | 50 of 170 |
| One block per spectrum | same kind of gaps | 1.03 | 0.74 | 0.92 | |

Corn and barley account for most of the gain. On beer and glucose
`PCAImputer` was within 10 % of mean filling, and on beer about half of its
fits had to be replaced. Your spectra decide, so compare the candidates in one
search. `gridSearch` marks a `PCAImputer` that stops at `MaxIterations` in
any fold as failed, and the interpolation candidates remain:

```matlab
first = {patworks.preprocessing.FittedImputer(Strategy="interpolate"), ...
    patworks.preprocessing.PCAImputer(NumComponents=2), ...
    patworks.preprocessing.PCAImputer(NumComponents=3)};
build = @(p) patworks.Pipeline({first{p.Fill}, patworks.regression.PLS(NumComponents=p.LVs)});
grid = struct('Fill',{1,2,3,1,2,3},'LVs',{2,2,2,3,3,3});
search = patworks.modelSelection.gridSearch(build,grid,a,y(train), ...
    FoldIDs=fold,Scoring="rmse",NJobs=1);
disp(search.Results(:,["Candidate","MeanScore","Status","ErrorIdentifier"]))
```

Here one training fold does not converge, so every PCA candidate fails
although its error would have been about the same. The refit on all rows can
stop at the limit too: check `search.BestEstimator.Steps{1}.Converged` when a
`PCAImputer` wins.

## Deploy a model fitted to data with gaps

Exported Python and Java code (`patworks.io.exportModel`,
`patworks.io.exportBundle`) has no TSR or PMP. An exported
`MissingX="em"` PLS or PCA raises an error on any NaN, although MATLAB
predicts the same row by TSR. To deploy gap handling, fit and validate a
pipeline whose first step, after an optional `FeatureSchema`, is a mean,
median or constant `FittedImputer`; its export fills a NaN channel with
the fitted statistic. An imputer later in the pipeline, an interpolating
`FittedImputer` and a `PCAImputer` are refused.

Export refuses a `MissingX="em"` stage that did not converge
(`patworks:io:NonconvergedEM`) unless you pass `AllowNonconvergedEM=true`,
and the export report records every EM stage (`EM`). For `CalibrationX`,
keep the NaN of the raw training rows: an imputer pipeline fills them, and
a bare EM model completes them from `ImputedValues`. See
[Handoff](HANDOFF_EXPANSION.md#deploying-a-model-fitted-to-data-with-gaps).

## When a reference is missing

`MissingY="omit"` drops a row from calibration if **any** response in that row is missing. For multiple analytes, check how many usable assays this discards. Separate models may retain more information. A prediction on an unassayed specimen cannot be counted as a validation result.

```matlab
reference = y(train);
reference([2 7]) = NaN;
model = fit(patworks.regression.PLS(NumComponents=3,MissingY="omit"), ...
    x(train,:),reference);
assert(model.NumOmittedRows == 2)
```

## Resolve a warning or error

| Identifier suffix under `patworks:missing` | What to do next |
| --- | --- |
| `CovarianceNotStored` | Refit with `StoreCovariance=true` on training data, or validate PMP. |
| `IllConditioned` | Check whether observed channels resolve the required scores. Validate a smaller model or reacquire the spectrum. |
| `NotConverged` | Compare `MaxAbsImputed` with `MaxAbsObserved` and inspect the imputed values and fold. Do not just raise `MaxIterations`; compare an alternative inside the same splits. |
| `TooManyComponents` | Specify a smaller explicit count. PCA's full-rank default leaves no room to reconstruct gaps. |
| `AllVariablesMissing` or `AllSamplesMissing` | Locate the empty row or column in the current training fold and review it. |

For the formulas and pipeline behavior, see [Models](MODELS.md#missing-values). For isolated dead channels, see [Preprocessing](PREPROCESSING.md). The [identifier reference](ERROR_IDS.md) lists the warning and error sites. In MATLAB, use `help patworks.decomposition.PCA`, `help patworks.regression.PLS` or `help patworks.modelSelection.imputedCrossValidate`.
