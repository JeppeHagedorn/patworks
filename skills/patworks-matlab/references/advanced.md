# Advanced topics: where to look

The other modules cover spectra, preprocessing, PLS calibration, validation,
diagnostics, PCA and reports. This module names the tool for everything
else. Only classification has a full example here; for the rest, **read the
MATLAB help of the named function before writing code**
(`help patworks.classification.SIMCA`): each help text lists the options and
has a runnable example. Do not guess options.

## Classification (PLS-DA)

Class labels come from the `Class` column of `Samples`, not from `Y`.

```matlab
data = patworks.datasets.load("iris");
holdout = patworks.modelSelection.makeSplits(data.NumSamples, Method="holdout", ...
    TestFraction=0.3, Labels=data.Samples.Class, Seed=1);      % every class in both sets
cal  = data.rows(holdout(1).TrainIndices);
test = data.rows(holdout(1).TestIndices);

template = patworks.classification.PLSDA(NumComponents=3);
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="stratified", ...
    Labels=cal.Samples.Class, NumFolds=5, Seed=1);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);   % Score is accuracy
model = fit(template, cal);

predictedClass = predict(model, test);
confusionPlot = patworks.plot.confusion(model, test);
fprintf("CV accuracy %.3f, test accuracy %.3f\n", cv.Score, confusionPlot.Info.Accuracy);
```

Other classifiers: `patworks.classification.SIMCA` (a sample may belong to
no class), `patworks.classification.SVMDA`. Number of components:
`patworks.modelSelection.plsdaPathSearch`. Report:
`patworks.report.classification`.

## Where to look for the rest

| Task | Start with |
| --- | --- |
| Other regression models | `patworks.regression.PCR`, `patworks.regression.MLR`, `patworks.regression.RobustPLS` (outliers in calibration), `patworks.regression.SVR`, `patworks.regression.GaussianProcess` (nonlinear; put PCA or PLS scores in front) |
| Mixtures with known pure spectra | `patworks.regression.CLS` |
| Select wavelengths | `patworks.modelSelection.intervalPLSSearch`; inside a pipeline: `patworks.featureSelection.FoldPLSSelector`, `patworks.featureSelection.CARSSelector` |
| Tune any setting | `patworks.modelSelection.gridSearch` with `patworks.modelSelection.parameterGrid` |
| Uncertainty of coefficients or predictions | `patworks.modelSelection.bootstrapPLS`, `patworks.regression.SplitConformalRegressor` |
| Is the model better than chance? | `patworks.modelSelection.permutationTest` |
| Compare two models on the same samples | `patworks.metrics.pairedModelComparison` |
| Move a model to another instrument | `patworks.adaptation.PiecewiseDirectStandardization`, `patworks.adaptation.DirectStandardization` |
| Monitor predictions or residuals over time | `patworks.monitoring.ResidualControlChart`, `patworks.plot.trajectory` |
| Monitor batches | `patworks.monitoring.BatchMonitor` |
| Blend end point | `patworks.monitoring.movingBlockSD` |
| Method precision, agreement, reportable range | `patworks.validation.assessMethodPerformance` |
| Three-way data (fluorescence EEM, batch × time × variable) | `patworks.multiway.PARAFAC`, `patworks.multiway.NPLS` |
| Designed experiments, ASCA | `help patworks.doe` |
| Target detection in images | `help patworks.detection` |
| Click through a model interactively | `patworks.inspect(model, data)` |
| A machine-readable summary of a fitted model | `patworks.inspector.summarizeWorkflow` |

`help patworks.<namespace>` lists everything in a namespace, for example
`help patworks.preprocessing`.

The skill's `scripts` folder holds `patworksRecipe.m`: add that folder to the
path and call `patworksRecipe("basic")` (also `"nested"`, `"uncertainty"`,
`"monitoring"`, `"multiway"`, ...) for worked examples on generated data.

## Rules that still apply

- A selector or any other step that learns from data goes inside the
  pipeline that is cross-validated, exactly like preprocessing.
- Nonlinear models (SVR, Gaussian process, neural networks) need few
  inputs: compress with `patworks.decomposition.PCA` or PLS scores as an
  earlier pipeline step.
- Samples used to build a transfer or to tune a monitor are not test
  samples.
