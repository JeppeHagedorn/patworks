# Classification

`patworks.classification`: Assign classes, or accept and reject samples per class.

Guides: [Choosing a model](../MODELS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.classification.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`CNN1D`](../../+patworks/+classification/CNN1D.m) | class | Classify spectra with a 1-D convolutional neural network | `ConvFilters`, `KernelSizes`, `PoolSizes`, `Pooling`, `GlobalPooling`, `DenseSizes`, `Activation`, `ClassWeights`, and 16 more |
| [`DiscriminantAnalysis`](../../+patworks/+classification/DiscriminantAnalysis.m) | class | Gaussian class models: LDA, QDA and regularised DA | `Type`, `Pooling`, `Regularization`, `Priors` |
| [`GradientBoosting`](../../+patworks/+classification/GradientBoosting.m) | class | Classify by a sum of small trees fitted to the deviance (boosting) | `NumTrees`, `LearningRate`, `MaxDepth`, `MinLeafSize`, `MaxNumSplits`, `NumPredictorsToSample`, `Subsample`, `NumBins`, and 3 more |
| [`KNN`](../../+patworks/+classification/KNN.m) | class | Classify a sample by the classes of its nearest calibration samples | `NumNeighbors`, `Distance`, `DistanceWeight`, `Scale`, `Regularization` |
| [`MLP`](../../+patworks/+classification/MLP.m) | class | Classify samples with a multilayer perceptron (neural network) | `HiddenLayerSizes`, `Activation`, `ClassWeights`, `Dropout`, `BatchNorm`, `Optimizer`, `LearningRate`, `LearningRateSchedule`, and 11 more |
| [`PLSDA`](../../+patworks/+classification/PLSDA.m) | class | Assign each sample to the nearest class in PLS score space (PLS-DA) | `NumComponents`, `Scale`, `Algorithm`, `DType`, `MissingX`, `MaxIterations`, `Tolerance` |
| [`RandomForest`](../../+patworks/+classification/RandomForest.m) | class | Classify by the votes of many randomized trees (random forest) | `NumTrees`, `NumPredictorsToSample`, `SplitCriterion`, `MinLeafSize`, `MaxDepth`, `MaxNumSplits`, `NumBins`, `Bootstrap`, and 3 more |
| [`SIMCA`](../../+patworks/+classification/SIMCA.m) | class | Accept or reject membership of each class with one PCA per class | `NumComponents`, `Scale`, `Confidence`, `Rule`, `PredictionRule`, `NJobs` |
| [`SVMDA`](../../+patworks/+classification/SVMDA.m) | class | Classify samples with support vector machines (C-SVM or nu-SVM) | `Type`, `Nu`, `Kernel`, `KernelScale`, `Degree`, `Coef0`, `BoxConstraint`, `Scale`, and 8 more |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
