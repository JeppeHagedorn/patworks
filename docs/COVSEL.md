# Multi-response covariance selection

Use `patworks.featureSelection.CovSelSelector` when one instrument or calibration should use the same wavelength panel for several analytes. CovSel selects predictors sequentially. At each step it chooses the wavelength with the largest sum of squared sample covariances with the current responses. It then projects that wavelength's direction out of every predictor and response. Remaining channels compete on the information left after that step. [Roger, Palagos, Bertrand and Fernandez-Ahumada, Table 1](https://doi.org/10.1016/j.chemolab.2010.10.003)

```matlab
selector = patworks.featureSelection.CovSelSelector( ...
    TopK=12,ScaleResponses=true,ResponseWeights=[2 1 1 1]);
model = patworks.Pipeline({selector,patworks.regression.PLS(NumComponents=6)});
cv = patworks.modelSelection.crossValidate(model,X,Y,Splits=specimenSplits, ...
    Metadata=struct('XAxis',wavelength),Scoring="rmse",ReturnModels=true);
firstFold = cv.FittedModels{1}.Steps{1};
disp(firstFold.SelectionOrder)
disp(firstFold.Contributions)
```

Predictors and responses are centered on the fit rows. The default also divides each response by its training sample standard deviation, so changing from percent to fraction leaves its contribution on the same scale. `ResponseWeights` multiplies its squared covariance in the selection criterion. With standardized responses, the example gives the first analyte twice the weight of each of the other three. A zero weight excludes that analyte from selection. `ScaleResponses=false` uses original response units, which can favor high-variance responses. Keep the same wavelength units and comparable predictor units across fits. A preceding fold-local scaler can change the balance between high-variance and low-variance channels.

`TopK` is the exact panel size. If no independent wavelength has numerically detectable residual covariance before that count, the fit identifies the failing step. Exact ties choose the first input column. `SelectionOrder` and the rows of `Contributions` follow selection order. Each column of `Contributions` corresponds to one response. The transformed matrix and its wavelength axis preserve original spectral order. If the choice of panel size or response weighting depends on prediction results, tune those settings inside the calibration folds. Report checks on each analyte separately.

## Reproduce the four-analyte comparison

Run `demoCovSelSelection` from `examples` to compare fixed six-component PLS2 models on the public Cargill corn data distributed by Eigenvector Research. The demo uses M5 spectra only, fits on the first 60 specimens and evaluates on the last 20. The candidates are all wavelengths and 12 CovSel wavelengths selected with equal emphasis on the four standardized training responses. View `result.Comparison` for per-analyte RMSEP and `result.Selection` for the selected wavelengths and their contributions. The split and channel budget are example design choices. [Runnable example](../examples/demoCovSelSelection.m)

| Response | Full PLS2, 700 channels | CovSel-PLS2, 12 channels |
| --- | ---: | ---: |
| Moisture | 0.20912 | 0.17588 |
| Oil | 0.18529 | 0.12087 |
| Protein | 0.31275 | 0.38185 |
| Starch | 0.68149 | 0.93760 |

The table reports R2026b holdout RMSEP in each response's original units. On this split the compact panel improved the moisture and oil results and increased the errors for protein and starch. Per-analyte acceptance criteria would determine whether this panel suits a particular calibration.
