# Regression

`patworks.regression`: Predict responses from spectra.

Guides: [Choosing a model](../MODELS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.regression.<name>` shows the same.

## Latent-variable and linear models

The usual calibration models for spectra.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`PLS`](../../+patworks/+regression/PLS.m) | class | Partial least squares regression of responses on spectra | `NumComponents`, `Scale`, `Algorithm`, `DType`, `MissingY`, `StoreCovariance`, `MissingX`, `MaxIterations`, and 1 more |
| [`PCR`](../../+patworks/+regression/PCR.m) | class | Principal component regression of responses on spectra | `NumComponents`, `FitIntercept`, `Scale`, `NJobs` |
| [`MLR`](../../+patworks/+regression/MLR.m) | class | Ordinary least-squares regression on a few variables | `FitIntercept`, `Scale`, `NJobs` |
| [`KernelPLS`](../../+patworks/+regression/KernelPLS.m) | class | Nonlinear PLS regression in a kernel feature space | `NumComponents`, `Kernel`, `KernelScale`, `Degree`, `Offset`, `Scale` |
| [`LocallyWeightedPLS`](../../+patworks/+regression/LocallyWeightedPLS.m) | class | Fit a weighted PLS model around every new sample (LW-PLS) | `NumComponents`, `NumNeighbors`, `Localization`, `DistanceSpace`, `Distance`, `NumGlobalComponents`, `Scale`, `NJobs` |
| [`PredictorEnvelope`](../../+patworks/+regression/PredictorEnvelope.m) | class | Envelope regression of one response on smoothed spectra | `Dimension`, `NumBasis`, `MaxIterations` |

## Several blocks or preprocessings

One model on several blocks of variables, or several preprocessings of the same spectra.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`SPORT`](../../+patworks/+regression/SPORT.m) | class | Regression that combines several preprocessings of the same spectra | `NumComponents` |
| [`MultiBlockRegressor`](../../+patworks/+regression/MultiBlockRegressor.m) | class | One regression model on several blocks measured on the same samples | `Estimator`, `Preprocessing`, `Join`, `BlockScaling` |

## Robust models

Models that down-weight outlying samples instead of being pulled by them.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`HuberPLS`](../../+patworks/+regression/HuberPLS.m) | class | PLS for one response that down-weights samples with large residuals | `NumComponents`, `Scale`, `TuningConstant`, `MaxIterations`, `Tolerance` |
| [`RobustPLS`](../../+patworks/+regression/RobustPLS.m) | class | PLS that resists outlying samples in spectra and responses (RSIMPLS) | `NumComponents`, `Alpha`, `RobustComponents`, `Confidence`, `NumTrials`, `Seed` |

## Mixtures from pure spectra

Concentrations from known pure-component spectra, with few or no reference values.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`CLS`](../../+patworks/+regression/CLS.m) | class | Mixture concentrations from pure-component spectra (classical least squares) | `Algorithm`, `PureSpectra`, `NonnegativeComponents`, `EstimateScale`, `ConditionTolerance`, `StepwiseConfidence`, `Tolerance`, `MaxIterations`, and 1 more |
| [`PACLS`](../../+patworks/+regression/PACLS.m) | class | Classical least squares that also fits interferent and drift shapes | `Augmentation`, `NumAugmentationComponents`, `NumResidualComponents`, `PureSpectra`, `ConditionTolerance` |
| [`bayesianCLS`](../../+patworks/+regression/bayesianCLS.m) | function | Mixture fractions with credible intervals from pure spectra (Bayesian CLS) | `Constraint`, `BaselineOrder`, `Confidence`, `NumDraws`, `NumWarmup`, `NumChains`, `PriorAlpha`, `PriorPrecision`, and 3 more |
| [`SBC`](../../+patworks/+regression/SBC.m) | class | Calibrate one analyte from its pure spectrum and noise spectra only | `AnalyteSpectrum`, `NumNoiseComponents`, `Regularization`, `Center`, `Scale`, `ConcentrationOffset`, `NJobs` |

## New instruments, conditions and unassayed spectra

Adapt a model to new conditions, or correct its slope and bias.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`DomainInvariantPLS`](../../+patworks/+regression/DomainInvariantPLS.m) | class | PLS that also fits a new instrument or condition without its references | `NumComponents`, `Regularization`, `Preprocessing` |
| [`ConsistencyRegressor`](../../+patworks/+regression/ConsistencyRegressor.m) | class | Linear regression that also learns from unassayed paired spectra | `Method`, `Regularization`, `ConsistencyWeight`, `TeacherUpdates`, `MaxDisagreement`, `SyntheticCount`, `GANEpochs`, `Seed` |
| [`PairedBarlowRegressor`](../../+patworks/+regression/PairedBarlowRegressor.m) | class | Regression on an encoder learned from paired spectra | `Dimension`, `NumBasis`, `Epochs`, `Redundancy`, `SupervisedWeight` |
| [`BiasCorrectedRegressor`](../../+patworks/+regression/BiasCorrectedRegressor.m) | class | Correct a fitted model's predictions for slope and bias | `UseSlope`, `Method`, `MinSamples`, `MaxIterations`, `Tolerance` |
| [`correctBias`](../../+patworks/+regression/correctBias.m) | function | Fit a slope and bias correction to a fitted model in one call | `UseSlope`, `Method`, `MinSamples`, `MaxIterations`, `Tolerance`, `Input`, `Metadata` |

## Ensembles and prediction intervals

Combine models, or attach intervals with a coverage guarantee.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`PredictionEnsemble`](../../+patworks/+regression/PredictionEnsemble.m) | class | Average the predictions of several regression models | `Method`, `Weights`, `CVWeighting`, `NumWeightFolds`, `Seed`, `GroupField`, `SampleMetadataFields` |
| [`SplitConformalRegressor`](../../+patworks/+regression/SplitConformalRegressor.m) | class | Prediction intervals with guaranteed coverage (split conformal) | `Coverage`, `Method`, `CalibrationFraction`, `Seed`, `GroupField`, `SampleMetadataFields` |

## Machine learning

Nonlinear models: trees, neighbours, kernels and neural networks.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`RandomForest`](../../+patworks/+regression/RandomForest.m) | class | Average many randomized regression trees (random forest) | `NumTrees`, `NumPredictorsToSample`, `MinLeafSize`, `MaxDepth`, `MaxNumSplits`, `NumBins`, `Bootstrap`, `PermutationImportance`, and 2 more |
| [`GradientBoosting`](../../+patworks/+regression/GradientBoosting.m) | class | Sum of small regression trees fitted to residuals (boosting) | `NumTrees`, `LearningRate`, `MaxDepth`, `MinLeafSize`, `MaxNumSplits`, `NumPredictorsToSample`, `Subsample`, `NumBins`, and 3 more |
| [`KNN`](../../+patworks/+regression/KNN.m) | class | Predict a response as the average of the nearest calibration samples | `NumNeighbors`, `Distance`, `DistanceWeight`, `Scale`, `Regularization` |
| [`SVR`](../../+patworks/+regression/SVR.m) | class | Predict responses with support vector regression (epsilon or nu) | `Type`, `BoxConstraint`, `Epsilon`, `Nu`, `Kernel`, `KernelScale`, `Degree`, `Coef0`, and 5 more |
| [`GaussianProcess`](../../+patworks/+regression/GaussianProcess.m) | class | Predict responses and their uncertainty with GP regression | `Kernel`, `ARD`, `LengthScale`, `SignalSD`, `NoiseSD`, `Optimize`, `MinNoiseSD`, `NumRestarts`, and 4 more |
| [`LSSVM`](../../+patworks/+regression/LSSVM.m) | class | Predict responses with a least-squares support vector machine | `Gamma`, `Kernel`, `KernelScale`, `Degree`, `Coef0`, `Scale`, `CacheSizeMB` |
| [`MLP`](../../+patworks/+regression/MLP.m) | class | Predict responses with a multilayer perceptron (neural network) | `HiddenLayerSizes`, `Activation`, `Loss`, `Dropout`, `BatchNorm`, `Optimizer`, `LearningRate`, `LearningRateSchedule`, and 11 more |
| [`CNN1D`](../../+patworks/+regression/CNN1D.m) | class | Predict responses from spectra with a 1-D convolutional network | `ConvFilters`, `KernelSizes`, `PoolSizes`, `Pooling`, `GlobalPooling`, `DenseSizes`, `Activation`, `Loss`, and 16 more |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
