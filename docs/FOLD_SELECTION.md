# Training-fold variable selection

| Scientific question | PATworks method | What determines the retained channels |
| --- | --- | --- |
| Which channels contribute most to the fitted latent variables? | `FoldPLSSelector(Method="vip",TopK=12)` | VIP from a model fitted to the current training split |
| Where is predictive signal strongest relative to residual variation? | `FoldPLSSelector(Method="sr",TopK=12)` | The Chemotools selectivity-ratio formula evaluated inside the training fold |
| Where is the standardized regression effect largest? | `FoldPLSSelector(Method="coefficient",TopK=12)` | Norm across responses of original-unit slopes scaled by training predictor and response SDs |
| Which columns add independent spectral information? | `SPASelector(NumVariables=12)` | A centered projection chain removes the span of earlier choices and selects the largest remaining column norm |
| Which slopes are stable across calibration subsets? | `MCUVESelector(TopK=12)` | Absolute mean slope divided by its across-subsample SD |
| Does one region or a combination suffice? | `intervalPLSSearch` or `multiIntervalPLSSearch` | Held-out PLS error for channel windows or physical ranges |

To rank robust slopes, set `Method="coefficient",ModelFactory=@()patworks.regression.HuberPLS()`
for one response, or use the existing `RobustPLS` model and its license terms.
Choose the method, count and preprocessing in inner CV if they depend on
the calibration results. Compare support stability across whole specimens
and report predictive error on outer folds or a separate holdout.

`SPASelector` builds one chain beginning at the largest
centered column norm or a specified `StartIndex`. `ProjectionOrder` gives
the chain order. The transformed data retain the original wavelength order.
Seed and chain length can be compared as inner search parameters. This is
the projection phase described by Araújo and colleagues. [Original SPA paper](https://doi.org/10.1016/S0003-2670(01)01182-5)

`demoWavelengthSelection` plots the component paths of four alternatives
on the public beer calibration and returns the final model's wavelengths,
transformation widths and external prediction error. [Component plot](MODEL_SELECTION.md#choose-the-pls-component-count) · [Physical interval selection](MULTI_INTERVAL_SELECTION.md)

## Fitting VIP and SR

`featureSelection.FoldPLSSelector` is a native workflow companion. It fits
a fresh supporting native PLS model during `fit(X,y)`, then applies the
existing upstream-compatible VIP or selectivity-ratio formula. It does not
change the original `VIPSelector` and `SRSelector` semantics: those classes
still retain a supplied fitted model without recalibrating it.

```matlab
support = @() patworks.regression.PLS( ...
    NumComponents=3,Scale=false);
selection = patworks.featureSelection.FoldPLSSelector( ...
    Method="vip",Threshold=1,ModelFactory=support);
model = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    selection, ...
    patworks.regression.PLS(NumComponents=2,Scale=false)});
cv = patworks.modelSelection.crossValidate(model,X,y, ...
    Splits=splits,Scoring="rmse",ReturnModels=true);
```

Every training split fits SNV, the supporting model, the selection mask,
and the final prediction model in order. Validation rows are transformed
with the stored mask. The supporting model and final predictor are
different fits; their component counts can be tuned separately with
`gridSearch`. The supporting factory must accept zero inputs and return
an unfitted scalar native `PLS` or `PLSDA` value. Pipelines and
external models are not accepted as supporting factory results: apply
preprocessing before the selector and retain a fresh native supporting model.

`Method="sr"` selects selectivity ratios. `Threshold` defaults to one and
selection uses the source's strict `score > threshold` comparison. An
empty selection remains possible, as with the original selectors; the
next fitted pipeline step will require usable predictors. Supporting PLS
requires valid responses and a feasible component count. Classification
is available by returning `patworks.classification.PLSDA` from the
factory. Regression accepts one or multiple response columns.

After fitting, `Model` exposes the training-only supporting model and
`FeatureScores` exposes the score vector. `getSupport`,
`getFeatureNamesOut`, `inverseTransform`, and `transformMetadata` have the
same meanings as on other native selectors. Spectral axes and feature
names are selected in original variable order. Fitted values support MAT
save/load; a factory must be a persistable MATLAB function handle. As
elsewhere in MATLAB, anonymous handles retain their captured values.

Automatic CV/search rejects a fitted `FoldPLSSelector`, just as it rejects
other fitted pipeline steps. It also rejects the older selectors when
they retain fitted full-calibration dependencies. Construct a new
`FoldPLSSelector` or a fresh pipeline factory for evaluation.

`examples/demoFoldSelection.m` searches both formulas, selection thresholds,
and final PLS component counts using calibration rows only. Its bundled
public beer study preserves the supplied holdout and carries the original
author credit and data identity in its output. The example reports holdout error
after choosing and refitting the winning candidate; its results do not
establish that variable selection always improves prediction.
## Monte Carlo coefficient stability

Place `patworks.featureSelection.MCUVESelector` before the predictor in a calibration pipeline. It draws training subsets without replacement and fits a fresh native PLS model on each. With `GroupField="Specimen"`, pass `SampleMetadata=struct('Specimen',specimenIDs(:))` into CV so the constructor receives only the current fit's specimen IDs. The target count is the nearest integer to `SampleFraction` times the available units, bounded between one and one fewer than the full count. A fit must have enough independent units, varying predictors and stable components on every draw.

```matlab
select = patworks.featureSelection.MCUVESelector( ...
    TopK=8,NumComponents=2,NumResamples=100,Seed=31,GroupField="Specimen");
pipeline = patworks.Pipeline({select,patworks.regression.PLS(NumComponents=2)});
cv = patworks.modelSelection.crossValidate(pipeline,X,y,Splits=splits, ...
    Groups=specimenIDs,SampleMetadata=struct('Specimen',specimenIDs(:)),Scoring="rmse");
```

The per-response score is the absolute mean original-unit PLS coefficient divided by its sample standard deviation across draws. Inspect `CoefficientMean`, `CoefficientSD` and `ResponseScores` (responses by predictors). A nonzero constant coefficient has infinite stability, and an all-zero coefficient has score zero. `FeatureScores` is the maximum score across responses. Constant training predictors are excluded. Equal scores retain the earlier column with `TopK`. Alternatively choose `Threshold` to select scores strictly above a cutoff. `ReturnSamples=true` retains the indices of each draw in the current fit's local row coordinates. Keep preprocessing, selection settings, component counts and threshold choice inside calibration or inner tuning.

This implementation uses the Monte Carlo PLS coefficient stability idea of Cai and colleagues with an explicit user-specified ranking or threshold rule. It does not generate artificial noise variables or choose an optimal variable count from the evaluation data. Scores describe coefficient stability for the supplied design and preprocessing. [Cai et al., 2008](https://doi.org/10.1016/j.chemolab.2007.10.001)
