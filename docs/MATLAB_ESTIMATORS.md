# Optional MATLAB modelling backends

`compose.MatlabEstimator` adapts four practical model families to the
native pipeline, CV and search contract:

| Task | Method | MATLAB training engine |
| --- | --- | --- |
| Regression | `"svm"` | `fitrsvm` |
| Classification | `"svm"` | `fitcecoc` with SVM learners, for two or more classes |
| Regression | `"ensemble"` | `fitrensemble` with tree learners |
| Classification | `"ensemble"` | `fitcensemble` with tree learners |

These integrations require a licensed Statistics and Machine Learning
Toolbox installation. The native PATworks algorithms remain independent
of that product. Constructing an unfitted adapter does not require it;
`MatlabEstimator.isAvailable()` reports availability. Fitting or prediction
without it raises a missing-Statistics-Toolbox error.

```matlab
model = patworks.compose.MatlabEstimator( ...
    Task="regression",Method="svm", ...
    ModelOptions=struct('KernelFunction','gaussian', ...
        'KernelScale','auto','Standardize',true),Seed=2300);
pipeline = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.decomposition.PCA(NumComponents=5),model});
cv = patworks.modelSelection.crossValidate(pipeline,X,y, ...
    Splits=splits,Scoring="rmse",ReturnModels=true);
fitted = pipeline.fit(X,y);
ytest = fitted.predict(Xtest);
```

Each fit creates a new MATLAB model on the supplied rows. Preprocessing
and PCA are fitted within each split when used in the pipeline. Native
CV rejects previously fitted templates. `gridSearch` can vary adapter
settings or choose between native PLS and these backends through fresh
constructor factories. The adapter stores a compact fitted MATLAB value
in `Model`, reducing retained training data while preserving prediction.
`Backend`, `NumSamples` and `NumFeaturesIn` identify its training surface.

Predictors are dense, finite, real numeric matrices with samples in rows.
Regression supports one finite numeric response per row; multiple-response
regression is an explicit scope limit. Classification accepts finite real
numeric, logical, string, cell-string or categorical label vectors. It
encodes only the classes observed in the training rows and decodes
predictions into the original label type. `Classes` gives their order.
Categorical labels retain their MATLAB category definitions, including
any defined but unobserved categories; those do not become fitted classes.
At least two observed classes are required.

`ModelOptions` holds MATLAB training name-value settings. SVM regression
forwards them to `fitrsvm`. For SVM classification, kernel/solver settings
configure `templateSVM`; `Coding`, `Cost`, `Prior`, `ScoreTransform`,
`PredictorNames`, `ResponseName`, and `CategoricalPredictors` configure
`fitcecoc`. Class-sensitive settings refer to the encoded class order in
`Classes`. Use complete MATLAB option names; ambiguous abbreviations are
not part of this adapter's contract.

Ensembles default to `Method='Bag'` and `NumLearningCycles=50`.
`ModelOptions.TreeOptions` configures `templateTree`, for example:

```matlab
model = patworks.compose.MatlabEstimator( ...
    Task="classification",Method="ensemble", ...
    ModelOptions=struct('NumLearningCycles',100, ...
        'TreeOptions',struct('MinLeafSize',2, ...
            'NumVariablesToSample',3)),Seed=2300);
```

Other MATLAB-supported tree aggregation methods can be selected through
`ModelOptions.Method`. Their definitions remain MATLAB's. In particular,
bagged trees are not claimed to reproduce sklearn random forests.

Embedded MATLAB CV, holdouts, hyperparameter optimization, row weights,
`ClassNames`, internal parallel settings and replacement learners are
rejected in `ModelOptions`. They can otherwise bypass the native split
contract or require row slicing that constructor settings cannot provide.
Use native partitions/search; `SampleWeights` on `score` and
native CV/search affect evaluation only. Use
`TreeOptions` to configure unfitted tree learners. Native search controls
candidate execution independently of the MATLAB training engines.

`Seed` defaults to 2300. Every fit sets an explicit seed and restores the
caller's RNG with cleanup, including training errors. Determinism applies
to supported MATLAB training engines/settings on the tested environment;
it does not promise identical models across MATLAB releases or platforms.
The adapter does not create a pool. Fitted values support MAT save/load;
loading and predicting their vendor model still require the optional
product.

`predict` returns responses or class labels. Its optional second output
contains MATLAB classification scores in `Classes` order, with an empty
second output for regression. ECOC scores and tree-ensemble scores retain
different MATLAB definitions and are not calibrated probabilities.
`score` calculates the native R-squared or accuracy metric. Native PLS
inspectors and latent-space diagnostics do not apply to these general
models. There is no claim of numerical equivalence with sklearn SVMs,
ensembles, solvers or model attributes.

`examples/demoMatlabModels.m` compares SVM and bagged-tree pipelines on
small synthetic regression and three-class spectral holdouts. Setting
`Dataset="beer"` uses the bundled credited public beer calibration/test split for
regression. Missing optional products produce an explicit skipped result.
