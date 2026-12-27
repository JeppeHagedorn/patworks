# Choosing a model

PATworks has one model family for each common chemometric problem:
latent-variable regression (PLS, PCR) for spectra with reference values,
classical least squares and curve resolution when you know or want the pure
spectra, robust variants when the calibration contains outliers, multiway
models for excitation–emission or batch-time data, and class models for
qualitative questions. All of them run in base MATLAB, are value classes
(`fitted = template.fit(X, y)`) and work as the last step of a
`patworks.Pipeline`, so cross-validation refits them, with their
preprocessing, inside every training fold. The rule that matters most: choose
the model's complexity (latent variables, components, kernel settings) inside
the training folds, and judge the chosen model on samples that played no part
in that choice.

## Which one do I use?

| Problem | Model | Call |
| --- | --- | --- |
| Predict a property from spectra (the default) | PLS | `regression.PLS(NumComponents=4)` |
| Same, with the largest-variance directions as regressors | PCR | `regression.PCR(NumComponents=4)` |
| Few, well-chosen variables (fewer than samples) | MLR | `regression.MLR()` |
| Known pure-component spectra, or known concentrations of every component | CLS | `regression.CLS(PureSpectra=S)` |
| Blend composition as fractions that sum to one | CLS with IOT | `regression.CLS(Algorithm="iot", PureSpectra=S)` |
| Resolve unknown pure spectra and concentrations | MCR-ALS | `decomposition.MCR(NumComponents=2)` |
| A few reference values are badly wrong | Huber PLS | `regression.HuberPLS(NumComponents=3)` |
| Outlying spectra and responses | Robust PLS (RSIMPLS), robust PCA (ROBPCA) | `regression.RobustPLS(NumComponents=3)`, `decomposition.RobustPCA` |
| Two preprocessings carry different information | SPORT | `regression.SPORT({[], preprocessing.SNV()}, NumComponents=[2 2])` |
| Blocks of variables need different preprocessing | ColumnTransformer, FeatureUnion | `compose.ColumnTransformer({...})` |
| Three-way data (EEM, batch × time × variable): regression | N-PLS | `multiway.NPLS(NumComponents=2)` |
| Three-way data: decomposition | PARAFAC, Tucker, unfolded PCA | `multiway.PARAFAC(NumComponents=2)` |
| Known measurement uncertainty per entry | MLPCA | `multiway.MLPCA(NumComponents=2)` |
| Assign a class | PLS-DA | `classification.PLSDA(NumComponents=3)` |
| Accept or reject membership of each class separately | SIMCA | `classification.SIMCA(NumComponents=2)` |
| Nonlinear class boundaries | SVM-DA | `classification.SVMDA(Kernel="rbf")` |
| Response curved over the range, several grades or regimes | Locally weighted PLS | `regression.LocallyWeightedPLS(NumComponents=3, NumNeighbors=30)` |
| Smooth nonlinear response from spectra | Kernel PLS | `regression.KernelPLS(NumComponents=4, Kernel="rbf")` |
| Thresholds and interactions of a few variables (process data, scores) | Random forest, gradient boosting | `regression.RandomForest`, `regression.GradientBoosting`, `classification.RandomForest`, `classification.GradientBoosting` |
| Classes as Gaussian clouds on a few variables or scores | LDA, QDA, regularised DA | `classification.DiscriminantAnalysis(Type="quadratic")` |
| Closest library matches | k-nearest neighbours | `classification.KNN(NumNeighbors=5)`, `regression.KNN` |
| Nonlinear structure in an exploratory map, or nonlinear features | Kernel PCA | `decomposition.KernelPCA(NumComponents=2)` |
| Class probabilities from an SVM | SVM-DA with Platt scaling | `classification.SVMDA(Kernel="rbf", Probability=true)` |
| Nonlinear regression, robust to a few wrong reference values | SVR | `regression.SVR(BoxConstraint=10)` |
| Nonlinear regression with an uncertainty per prediction | Gaussian process regression | `regression.GaussianProcess()` on PCA/PLS scores |
| Fast kernel regression with exact leave-one-out error | LS-SVM | `regression.LSSVM(Gamma=10)` |
| Flag samples unlike the calibration set, with no model | One-class SVM | `outliers.OneClassSVM(Nu=0.05)` |
| Large spectral sets (hundreds+) with a nonlinear relation | 1-D CNN, MLP (neural networks) | `regression.CNN1D()`, `regression.MLP(HiddenLayerSizes=16)`, `classification.CNN1D()` |
| A nonlinear model on spectra with fewer samples than variables | PCA, PLS or PLS-DA scores first, in one `Pipeline` | `Pipeline({regression.PLS(NumComponents=6), regression.SVR()})` ([Compress first](#compress-first-pca-or-pls-scores-in-front-of-a-nonlinear-model)) |
| Nonlinear compression or a learned novelty score | Autoencoder (dense or convolutional) | `decomposition.Autoencoder(LatentDimension=3)`, `decomposition.ConvAutoencoder(LatentDimension=3)` |
| Explore or visualize | PCA, UMAP, t-SNE | `decomposition.PCA`, `decomposition.UMAP`, `decomposition.TSNE` |
| Components that are easier to name | Varimax and related rotations of PCA, PLS or PCR loadings | `decomposition.orthomax(model)`, which returns a `RotatedPCA` for a PCA |
| One response from smooth spectra and few samples, as an alternative to PLS | Predictor envelope | `regression.PredictorEnvelope(Dimension=2)` |
| Many specimens measured two ways (two instruments or modes), few assayed | Paired encoder (Barlow Twins) | `regression.PairedBarlowRegressor(Dimension=4)`, then `fitPaired(model, X1, X2, y)` |
| The same, with one linear model whose predictions agree between the views | Co-regularised or self-trained ridge | `regression.ConsistencyRegressor(Method="paired")`, then `fitPaired(model, X1, X2, y)` ([details](#details)) |
| Use MATLAB's SVM or tree ensembles | MatlabEstimator (Statistics Toolbox) | `compose.MatlabEstimator(Task="regression", Method="svm")` |

All names are under `patworks.`. Models for calibration transfer
(`DomainInvariantPLS`, slope/bias correction) are in
[Calibration transfer](CALIBRATION_TRANSFER.md); interval and conformal
regressors in [Uncertainty](UNCERTAINTY.md).

## Worked example

Beer extract from NIR spectra (40 calibration and 20 test beers): fit PLS and
PCR with the same number of components and compare them on the test set.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

pls = fit(patworks.regression.PLS(NumComponents=4, Scale=false), cal);
pcr = fit(patworks.regression.PCR(NumComponents=4), cal);
patworks.plot.predicted(pls, test, test, Predictions={[], predict(pcr, test)}, ...
    Names=["PLS" "PCR"]);
```

Both sets are the same 20 test beers; the card gives RMSEP, bias and slope for
each model. PLS chooses its components for their covariance with the response,
PCR for their variance in the spectra only, so with the same number of
components PLS usually predicts at least as well. In practice choose the number
of components for each by cross-validation ([Model selection](MODEL_SELECTION.md)).

## Predict a property: PLS, PCR and MLR

PLS is the default for spectra. `regression.PLS` fits one or several
responses with the Improved Kernel PLS algorithm (`Algorithm="ikpls1"`,
default; `"ikpls2"` uses the variable Gram kernel, `"simpls"` de Jong's
SIMPLS and `"dspls"` Direct-Scores PLS). By default it mean-centres X and Y
only (`Scale=false`), the usual choice for spectra; `Scale=true` autoscales
both blocks by their sample SDs (the default up to 0.18), for variables in
different units. PLS-DA, MC-UVE and every model that builds a PLS internally
follow the same default. `DType="single"` computes in single precision.

The algorithms differ in the scale of the scores. `"simpls"` and `"dspls"`
return orthonormal scores (T'T = I); `"ikpls1"` and `"ikpls2"` return
unnormalised scores (T'T diagonal, each score in the units of X, its norm
the spread of that LV). `XRotations` scale like the scores (T = X·R), and
`XLoadings` and `YLoadings` inversely, so their products do not change. For
one response all four give the same coefficients, predictions, Q residuals,
Hotelling T², VIP and `XWeights` (the NIPALS weights; for `"simpls"` de
Jong's directions orthonormalised in order). With several responses
`"simpls"` is a different model, so its `XWeights` (that model's NIPALS
weights) and VIP differ from the other three from the second LV on.
What depends on the scale:

- score plots and anything read from the raw `XScores` or `XLoadings`
  (the axes of an IKPLS score plot are in X units, those of a SIMPLS plot
  have unit sum of squares), so compare such values only between models
  fitted with the same `Algorithm`;
- PLS-DA, which takes `Algorithm` 1 or 2 only: its nearest-centroid rule
  measures plain Euclidean distances between unnormalised scores, so the
  LVs with the largest score spread dominate the assignment (with
  orthonormal scores every LV would count equally, and some assignments
  would change).

For several responses `"simpls"` is a slightly different model (it deflates
X'Y by a projection on the loadings, de Jong 1993), so its coefficients and
predictions differ a little from the other three.

```matlab
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});
model = fit(template, cal);
yHat = predict(model, test);
```

PCR centres (and with `Scale=true` scales) the predictors on the training
rows, keeps the leading `NumComponents` principal components (default 2) and
regresses the responses on their scores. The largest-variance directions need
not carry the response, which is why PCR is rarely better than PLS (Jolliffe
1982). `transform` returns the fixed scores; `XScores`, `XLoadings`,
`ScoreCoefficients` and `ExplainedVarianceRatio` describe the fit.

MLR fits all responses with one rank-aware economy SVD. With more variables
than samples it returns the minimum-norm solution, which rarely predicts well:
select variables first. Both MLR and PCR take `FitIntercept=true` (default,
centring on training means) and `Scale=false` (default; `true` scales by
training sample SDs, constant variables by 1). `Coef`, `Intercept`, `XMean`,
`XScale`, `YMean` and `Rank` hold the fit.

## Mixtures: CLS, IOT, MCR and net analyte signal

CLS models a mixture as **X = C·S + E**: each row of `S` is a pure-component
spectrum, each row of `C` a sample's concentrations. There are two ways to fit
it. No centring or scaling is applied.

<!-- not run: template for your own data -->
```matlab
% Known pure spectra: S is fixed.
model = fit(patworks.regression.CLS(PureSpectra=S, Algorithm="cnnls", NJobs=1), Xcal);
[C, details] = predict(model, Xtest);

% Known calibration concentrations of every component: estimate S.
model = fit(patworks.regression.CLS(Algorithm="snnls", NJobs=1), Xcal, Ccal);
```

| `Algorithm` | Estimating S | Predicting C |
| --- | --- | --- |
| `"ls"` | unconstrained | unconstrained |
| `"snnls"` | nonnegative | unconstrained |
| `"cnnls"` (default) | unconstrained | nonnegative |
| `"nnls"` | nonnegative | nonnegative |
| `"stepwise"` | unconstrained | per-sample forward selection of library spectra, least squares |
| `"stepwisennls"` | unconstrained | per-sample forward selection, nonnegative |
| `"iot"` | least squares from known fractions | nonnegative fractions that sum to one |

`NonnegativeComponents` picks which concentration columns the nonnegative
modes constrain, for example an analyte that must be positive next to a signed
interferent (`NonnegativeComponents=[true false]`). `details` holds
`Concentrations`, `Reconstruction`, `Residuals` and `QResiduals`.

**Blend composition (IOT).** Direct IOT uses measured pure spectra; indirect
IOT estimates them from calibration blends of known composition and keeps
them. Both solve for nonnegative fractions that sum to one during the fit
(normalizing an unconstrained fit afterwards gives a different answer).

<!-- not run: template for your own data -->
```matlab
direct = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=S, NJobs=1), S);
[fraction, detail] = predict(direct, Xtest);          % fractions, 0-1
indirect = fit(patworks.regression.CLS(Algorithm="iot", NJobs=1), Xcal, Ccal);
```

`Ccal` holds fractions on the 0–1 scale, one complete recipe per row, and its
design must have full column rank. Closure returns fractions even for a
material that is not in the library, so inspect `detail.Residuals` and
`detail.QResiduals` too. Row-wise normalization such as SNV can break the link
between spectral weights and mass fractions; check it on weighed blends.

**Unknown pure spectra (MCR-ALS).** `decomposition.MCR` estimates both C and S
by alternating constrained least squares; prediction keeps S fixed.

<!-- not run: template for your own data -->
```matlab
model = fit(patworks.decomposition.MCR(NumComponents=2, InitialSpectra=S0, ...
    ConcentrationNonnegative=true, SpectrumNonnegative=true, NumStarts=3, ...
    Seed=17, NJobs=1), Xcal);
[C, details] = predict(model, Xtest);
```

MCR factors keep scale, rotation and permutation ambiguity. A small residual
does not prove the resolved spectra are the pure components; known spectra
(`KnownSpectra`) and physical constraints must justify the interpretation.

**Net analyte signal (NAS).** To ask how much of the analyte signal survives
the background, fit NAS from an analyte reference, background blanks and
separate evaluation blanks:

<!-- not run: template for your own data -->
```matlab
m = patworks.detection.fitNetAnalyteSignal(reference, background, EvaluationBlanks=evaluationBlanks);
r = patworks.detection.applyNetAnalyteSignal(m, Xtest, ReturnNetSpectra=true);
table(r.Signal, r.SignalToError, VariableNames=["Signal", "SignalToError"])
```

The reference gives a signal of 1; `SignalToError` divides each signal by the
RMS signal of the evaluation blanks. Run `demoMixtureSelectivity` for IOT and
NAS on the same synthetic blends; [Detection performance](DETECTION_PERFORMANCE.md)
turns NAS scores into decisions.

### Calibration-free and minimal-calibration methods

These methods estimate composition from spectra with few or no reference analyses. They assume Beer–Lambert additivity: a mixture spectrum is a weighted sum of component spectra in the same units, wavelength order and preprocessing.

| Situation | Method | Call |
| --- | --- | --- |
| Pure-component spectra, no reference analyses, fractions sum to one | Direct IOT | `CLS(Algorithm="iot",PureSpectra=S)` |
| A few blends of known composition instead of pure spectra | Indirect (minimum-calibration) IOT | `CLS(Algorithm="iot").fit(Xcal,Ccal)` |
| As above, but pathlength, density or total intensity varies between spectra | IOT with a free scale | `CLS(Algorithm="iot",PureSpectra=S,EstimateScale=true)` |
| A CLS model meets an interferent, drift or instrument change whose shape you can measure | PACLS with supplied shapes | `PACLS(Augmentation=Q)` or `predict(model,X,Augmentation=Q)` |
| Unknown interferent present, unquantified, in the calibration spectra | PACLS with residual shapes | `PACLS(NumResidualComponents=r)` |
| Fractions from pure spectra, each with a credible interval | Bayesian CLS (MCMC) | `regression.bayesianCLS(X,S)` |

`bayesianCLS` integrates out the noise variance. With
`Constraint="nonnegative"` it samples by random-walk Metropolis and rejects
proposals with a negative concentration, so the posterior of a component near
zero is the truncated posterior (up to 0.20 proposals were reflected, which
biased such components upwards). `PriorPrecision` λ is the noise-scaled
shrinkage prior C | σ ~ N(0, σ²/λ·I); for `"unconstrained"` and
`"nonnegative"` it adds K to the degrees of freedom. On the simplex the
truncated normaliser is not proportional to σ^−K, so that conjugate argument
does not hold: there λ‖C‖² is only added to the residual and the degrees of
freedom are unchanged.

```matlab
x = linspace(1000,1600,301);
band = @(mu,w) exp(-((x-mu)/w).^2);
S = [band(1150,60); band(1300,80); band(1450,70)];   % pure spectra
C = [0.2 0.5 0.3; 0.6 0.1 0.3];
X = 1.1*(C*S);                                       % 10 % longer pathlength

iot = patworks.regression.CLS(Algorithm="iot",PureSpectra=S);
iot = iot.fit(S);
biased = iot.predict(X);                             % closure does not remove the factor
scaled = patworks.regression.CLS(Algorithm="iot",PureSpectra=S,EstimateScale=true);
scaled = scaled.fit(S);
[fractions,detail] = scaled.predict(X);              % fractions = C, detail.Scale = 1.1

q = band(1250,50);                                   % interferent shape
Xi = C*S + [0.3;0.5]*q;
cls = patworks.regression.PACLS(PureSpectra=S);
cls = cls.fit();                                     % no augmentation: plain CLS
pacls = patworks.regression.PACLS(PureSpectra=S,Augmentation=q);
pacls = pacls.fit();
disp([cls.predict(Xi); pacls.predict(Xi)])           % CLS biased, PACLS returns C
```

#### IOT (CLS with closure)

For a mixture spectrum `x` (1-by-P) and pure spectra `S` (K-by-P), IOT solves

    minimise ||x - c*S||^2   subject to   c >= 0,  sum(c) = 1

so the fractions are constrained during the fit, not normalised afterwards. The solver is an exact active-set method (Lawson–Hanson with an equality constraint), so the returned fractions are the constrained optimum. Indirect IOT first estimates `S = Ccal\Xcal` from blends whose fractions are known and sum to one (the minimum-calibration variant), then predicts as above.

Points that change results:

- **Closure does not remove a multiplicative factor.** If a blend is measured at `a` times the pathlength of the library, the closed fit returns `c' = a*c + (1-a)*w` with `w = inv(S*S')*1 / (1'*inv(S*S')*1)` (while the bounds are inactive), not `c`. `EstimateScale=true` fits nonnegative `b` in `x = b*S` and returns `c = b/sum(b)` and `Scale = sum(b)`. This is a PATworks option, not taken from the paper. It needs linearly independent pure spectra; plain IOT needs only affinely independent ones.
- **Identifiability.** Closed fractions are identifiable when `[S, sqrt(lambda)*ones(K,1)]` (`lambda = trace(S*S')/K`) has full row rank. `fit` stops with `patworks:regression:IndistinguishableMixtures` when the ratio of its smallest to largest singular value is at most `ConditionTolerance` (default `1e-10`). The ratio is stored in `ConditionRatio`. Values below about `1e-4` mean that noise is strongly amplified in the fractions.
- **Response factors and pseudo-components.** The library row is the spectrum of one unit of fraction. If a pure spectrum was recorded at strength `f` (for example diluted to half), divide that row by `f` before fitting. A premix of fixed composition can be one row (a pseudo-component); its fraction is the premix fraction.
- **Residuals.** Closure always returns fractions, even when a component is missing from the library. Inspect `QResiduals` and the residual spectra.

#### PACLS

Prediction-augmented CLS (Haaland and Melgaard, 2000) fits each spectrum with the pure-component spectra `K` (K-by-P) plus extra shapes `A` (M-by-P):

    x = [c a] * [K; A] + e,     [c a] = x * pinv([K; A])

Only `c` is reported; `a` (`AugmentationScores`) absorbs the interferent or drift. `K` is either supplied (`PureSpectra`) or estimated from calibration spectra and concentrations, `K = C\X`, as in indirect CLS. The added shapes can come from:

- `Augmentation`: measured interferent spectra, drift shapes, or deviations of repeat scans of one sample (`R - mean(R,1)`). `NumAugmentationComponents=r` keeps the `r` leading right singular vectors.
- `NumResidualComponents=r`: the `r` leading right singular vectors of the calibration residuals (`X - C*K` when concentrations are known, otherwise the part of `X` outside the span of `K` and the supplied shapes). This is a PATworks convenience for shapes that are present but unmeasured. If residual structure is correlated with the analytes it can absorb analyte signal, so validate on independent samples and fit inside each calibration fold.
- `predict(model,X,Augmentation=Q)`: shapes known only at prediction time (for example the current day's drift), appended for that call.

With no added shapes PACLS is exactly `CLS(Algorithm="ls")`. A shape that is (nearly) a combination of the pure spectra cannot be separated from them and raises `patworks:regression:IllConditionedSpectra` (`ConditionTolerance`, default `1e-8`).

#### Not implemented

- Improved or extended IOT variants. Extended IOT (EIOT; Shi, Hermiller and García Muñoz) adds explicit non-chemical interference terms and is a candidate for a later release.
- Augmented CLS with concentration-residual augmentation during calibration (CRACLS; Melgaard, Haaland and Wehlburg, 2002).

#### References

- Muteki, K., Blackwood, D. O., Maranzano, B., Zhou, Y., Liu, Y. A., Leeman, K. R. and Reid, G. L. (2013). Mixture component prediction using iterative optimization technology (calibration-free/minimum approach). *Industrial & Engineering Chemistry Research*, 52(35), 12258–12268.
- Haaland, D. M. and Melgaard, D. K. (2000). New prediction-augmented classical least-squares (PACLS) methods: application to unmodeled interferents. *Applied Spectroscopy*, 54(9), 1303–1312.
- Melgaard, D. K., Haaland, D. M. and Wehlburg, C. M. (2002). Concentration residual augmented classical least squares (CRACLS): a multivariate calibration method with advantages over partial least squares. *Applied Spectroscopy*, 56(5), 615–624.
- Lawson, C. L. and Hanson, R. J. (1974). *Solving Least Squares Problems*. Prentice-Hall.

## Calibrations with outliers: Huber, RSIMPLS and ROBPCA

Use `regression.HuberPLS` when some reference values may be badly wrong. It
reweights each sample by its response residual and refits:

<!-- not run: template for your own data -->
```matlab
model = patworks.regression.HuberPLS(NumComponents=3, Scale=true);
fitted = model.fit(Xcal, ycal);
fitted.TrainingWeights                      % small weight = suspect reference
```

It handles one response. Weights depend on response residuals only, so a
high-leverage spectrum with a small residual keeps full weight. Use
`TuningConstant=Inf` to get ordinary PLS1 for comparison.

`regression.RobustPLS` (RSIMPLS) and `decomposition.RobustPCA` (ROBPCA) resist
outlying spectra and responses together. Both need a fixed `NumComponents`
(default 2) and take `Alpha` (default 0.75, the fraction of samples the
estimate relies on), `NumTrials` and `Seed`:

<!-- not run: template for your own data -->
```matlab
plsModel = fit(patworks.regression.RobustPLS(NumComponents=3, Alpha=0.75, Seed=0), Xcal, Ycal);
Yhat = predict(plsModel, Xtest);
check = diagnostics(plsModel, Xtest, Ytest);      % score, orthogonal and residual distances
```

`Alpha=1` gives the classical methods (PCA; SIMPLS followed by least
squares). Neither model scales X or Y, and RSIMPLS is sensitive to the
relative units of X and Y; choose scaling deliberately, inside each fold. A
scaler in front of a robust model is not itself robust. Robust fitting does
not guarantee better predictions; compare it with PLS on the same outer folds.

## Combine preprocessings or variable blocks

**SPORT** (sequential preprocessing through orthogonalization) fits PLS on the
first view of the spectra and lets each later view add only what is left after
projecting out the earlier scores. Raw spectra may keep intensity information
that SNV removes, for example.

```matlab
views = {[], patworks.preprocessing.SNV()};      % [] = raw spectra
f = fit(patworks.regression.SPORT(views, NumComponents=[2 2]), cal);
[prediction, contribution] = f.predict(test);    % prediction = f.YMean + sum(contribution, 2)
```

Each view is an unfitted transformer, pipeline or `[]`; all start from the
same rows and are centred in their own units, without extra scaling. A zero
count skips a view, and `NumComponentsFitted` reports the components actually
kept. The share given to each view depends on the order. Include the
single-view alternatives (`[4 0]`, `[0 4]`) in the same grid search. On the
beer test set `demoBeerSPORT` gave RMSEP 0.655 °Plato for raw PLS, 0.792 for
SNV PLS and 0.673 for SPORT (all four components): the second view did not
help there.

**Blocks of variables.** `compose.ColumnTransformer` applies a different
transformer to each block of columns and concatenates the results;
`compose.FeatureUnion` applies several transformers to all columns.

<!-- not run: template for your own data -->
```matlab
branches = patworks.compose.ColumnTransformer({ ...
    'spectra', patworks.preprocessing.SNV(), 1:512; ...
    'process', patworks.preprocessing.StandardScaler(), 513:516});
model = fit(patworks.Pipeline({branches, patworks.regression.PLS(NumComponents=4)}), X, y);
```

Columns may be indices, a logical mask, variable names from the metadata or
`"all"`; a branch can be `"passthrough"` or `"drop"`, and
`Remainder="passthrough"` appends unused columns. Each branch is refitted in
every fold. For several instruments measured on the same samples see also
`regression.MultiBlockRegressor` and the
[corn multiblock fusion](../examples/learn/cornMultiblockFusion.m) lesson.

## Multiway data: PARAFAC, Tucker, N-PLS, MLPCA

Use these when each sample is a matrix, for example an excitation–emission
landscape or a batch's variable trajectories. `SampleMode` names the sample
dimension of the tensor (default 1, samples first, as in the bundled dorrit
study; it was 3 up to 0.18); every other dimension must keep its length at
prediction. Fit them inside the training partition.

```matlab
s = patworks.datasets.loadStudy("dorrit");
model = patworks.multiway.PARAFAC(NumComponents=4, SampleMode=s.SampleMode).fit(s.Tensor);
modes = setdiff(1:3, s.SampleMode);
patworks.plot.multiwayLoadings(model, Mode=modes(1), Axis=s.Axes{modes(1)}, ...
    AxisLabel="Wavelength (nm)");
```

| Model | Use it for | Notes |
| --- | --- | --- |
| `multiway.PARAFAC` | Trilinear decomposition (e.g. fluorophores in EEM) | One rank-one term per component; ranks up to the smallest mode |
| `multiway.Tucker` | Decomposition with a full interaction core | `Ranks=[2 3 2]`, one rank per mode (required: `fit` errors without it); `Algorithm="hosvd"` or `"hooi"` |
| `multiway.NPLS` | Regression from tensors | Separate weight vector per mode; several responses |
| `multiway.MultiwayPCA` | Unfolded (batch-wise) PCA | Ordinary PCA on the unfolded matrix, with Q and T² |
| `multiway.MLPCA` | PCA weighted by known entrywise uncertainties | Matrix model; no centring |

<!-- not run: template for your own data -->
```matlab
npls = patworks.multiway.NPLS(NumComponents=2, SampleMode=3).fit(Xcal, Ycal);
prediction = npls.predict(Xtest);

% The same model inside ordinary cross-validation: one row per sample.
rows = reshape(permute(X, [3 1 2]), size(X, 3), []);
cv = patworks.modelSelection.crossValidate(patworks.multiway.NPLS(NumComponents=2, ...
    FeatureShape=[J K]), rows, Y, FoldIDs=foldIDs, Scoring="rmse");

mlpca = patworks.multiway.MLPCA(NumComponents=2, NJobs=1).fit(Xcal, StandardDeviations=Scal);
scores = mlpca.transform(Xnew, StandardDeviations=Snew);
```

`FeatureShape=[J K]` declares that the matrix columns are a J-by-K tensor in
MATLAB column-major order. Run `demoMultiwayModels` for all four native
families on generated data, and the
[fluorescence landscapes](../examples/learn/fluorescenceMultiwayModels.m) lesson
for PARAFAC, Tucker and unfolded PCA on EEM data.

## Classify samples: PLS-DA, SIMCA, SVM-DA

| Model | Answers | Output |
| --- | --- | --- |
| `classification.PLSDA` | Which class is closest? | Always one class: the nearest class centroid in PLS score space |
| `classification.SIMCA` | Does the sample belong to class A? To class B? | Per-class membership; a sample can be rejected by all or accepted by several |
| `classification.SVMDA` | Which class, with a linear or kernel boundary? | One class; scores are votes, `predictProba` (with `Probability=true`) gives probabilities |

```matlab
d = patworks.datasets.load("iris");
model = fit(patworks.classification.PLSDA(NumComponents=3), d);   % labels: d.Samples.Class
patworks.plot.confusion(model, d);
```

**Where the labels come from.** With `SpectralData` and no labels, `fit`,
`fitTransform` and `score` of `PLSDA`, `SIMCA`, `SVMDA`, a classification
`MatlabEstimator`, and of a `Pipeline` ending in one of them read the labels
from the data's class column, `d.classLabels()`: the column named by
`d.ClassColumn`, or else a categorical or string `Samples` column named
`Class`. The numeric responses `d.Y` are never used as labels; with no class
column the call raises `patworks:data:NoClassLabels`. Explicit
labels, `fit(model, d, labels)`, always win. Numeric class codes need an
explicit column: `d = d.withClassColumn("Code")` (or `ClassColumn="Code"`
when you build the data). `patworks.plot.confusion`, `classScores` and
`patworks.report.classification` read the true classes the same way. The
matrix form `fit(model, X, labels)` is unchanged. For the counts without a
figure, `patworks.metrics.confusionMatrix(trueLabels, predictedLabels)`
returns the matrix and its class order.

The confusion plot shows true classes in rows and predicted classes in
columns; here it is a calibration fit, so validate with held-out samples
(`plsdaPathSearch` chooses the LVs, see [Model selection](MODEL_SELECTION.md)).
PLS-DA encodes the sorted class labels as indicator responses; `predictProba`
returns softmax pseudo-probabilities from the centroid distances, not
calibrated probabilities.

<!-- not run: template for your own data -->
```matlab
simca = fit(patworks.classification.SIMCA(NumComponents=2, Rule="both", ...
    Confidence=0.95, PredictionRule="strict", NJobs=1), train);   % train: SpectralData with a Class column
[predicted, membership] = predict(simca, test);

svm = fit(patworks.classification.SVMDA(Kernel="rbf", BoxConstraint=1, ...
    ClassWeights="balanced", NJobs=1), train);
[predicted, scores] = predict(svm, test);

model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.classification.PLSDA(NumComponents=3)}), train);       % the pipeline routes the labels too
accuracy = score(model, test);
```

SIMCA fits one PCA per class (at least three samples each). `Rule="both"`
accepts a sample when both its reduced Q and T² are at most 1. `Confidence`
applies to each of the two limits, so at 0.95 about 10 % of new true members
are rejected, more for small classes
([why](DIAGNOSTICS.md#how-many-good-samples-exceed-a-limit)). Strict
prediction returns **strings**, with `""` for a rejected or ambiguous sample;
read `membership.IsRejected` and `membership.IsAmbiguous` to tell them apart.
`PredictionRule="mostprobable"` always returns the nearest class in the
original label type. Run the [coffee classification](../examples/learn/coffeeClassification.m)
lesson for PLS-DA with cross-validation.

`PLSDA` is also a pipeline step: in front of another classifier it hands on
its X scores, a compression that uses the class labels
([Compress first](#compress-first-pca-or-pls-scores-in-front-of-a-nonlinear-model)).
`predictProba` and `decisionFunction` of a `Pipeline` call the final
classifier after the fitted steps.

## Support vector machines

All support vector models in PATworks are native: one SMO solver
(sequential minimal optimisation with the second-order working-set selection
of Fan, Chen & Lin 2005, as in LIBSVM) handles every formulation below, and
SVM-DA's default C-SVM keeps the Platt (1998) solver of earlier releases, so
its results are unchanged. No toolbox is needed (`compose.MatlabEstimator`
remains available to wrap MATLAB's own `fitcsvm`/`fitrsvm`).

| Model | Use it when | Call |
| --- | --- | --- |
| C-SVM classification | nonlinear class boundaries; tune `BoxConstraint` and `KernelScale` | `classification.SVMDA(Kernel="rbf")` |
| nu-SVM classification | you prefer a bounded parameter: `Nu` ≈ fraction of support vectors and an upper bound on margin errors | `classification.SVMDA(Type="nu", Nu=0.3, Kernel="rbf")` |
| epsilon-SVR | nonlinear regression whose errors below `Epsilon` do not matter and outliers should not dominate (linear loss) | `regression.SVR(Epsilon=0.1, BoxConstraint=10)` |
| nu-SVR | as epsilon-SVR, but `Nu` chooses the tube width | `regression.SVR(Type="nu", Nu=0.5)` |
| One-class SVM | novelty detection without a PCA or PLS model, for several clusters or curved structure | `outliers.OneClassSVM(Nu=0.05)` |

Kernels: `"linear"`, `"rbf"` (`exp(-|x-z|²/(2s²))`), `"polynomial"`
(`(x'z/s² + Coef0)^Degree`) and `"sigmoid"` (`tanh(x'z/s² + Coef0)`), on
autoscaled variables (`Scale=true`, the default for the kernel models).
`KernelScale="auto"` sets `s` to the median distance between calibration
rows divided by √2, so that `x'z/s²` is close to a correlation; tune it by
cross-validation around that value.

```matlab
d = patworks.datasets.load("iris");
svm = fit(patworks.classification.SVMDA(Kernel="rbf", Probability=true, NJobs=1), d);
p = predictProba(svm, d);                       % rows sum to one

beer = patworks.datasets.load("beer");
cal = beer.role("calibration");
svr = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=6), ...
    patworks.regression.SVR(BoxConstraint=10, Epsilon=0.05, NJobs=1)}), cal);
patworks.plot.predicted(svr, cal, beer.role("test"));
```

**Probabilities.** `Probability=true` fits, for every class pair, a Platt
(1999) sigmoid to decision values from a stratified internal 5-fold CV
(seeded by `Seed`), with the Newton method of Lin, Lin & Weng (2007), and
combines the pairs by pairwise coupling (Wu, Lin & Weng 2004, method 2).
`predictProba` then returns calibrated probabilities; without it,
`predictProba` raises `patworks:classification:NoProbabilityModel`. Fitting
takes about six times longer. `predict` still uses the pairwise votes.

**nu-SVM.** `Nu` must be at most `2*min(n1,n2)/(n1+n2)` for every class pair
(`patworks:classification:InfeasibleNu` otherwise). It uses neither
`BoxConstraint` nor `ClassWeights`; the solution is rescaled to the C-SVM
form, so `BinaryModels`, margins and plots read the same.

**SVR.** Each response is centred and scaled to unit standard deviation, so
`Epsilon` is in response standard deviations and `BoxConstraint` does not
depend on units; `FittedEpsilon` is the tube half-width in response units.
Several responses get one model each (in parallel with `NJobs`).

**One-class SVM.** `fit(OneClassSVM(Nu=0.05), Xcal)` puts about a fraction
`Nu` of the calibration samples outside the boundary; `predict` returns 1 /
-1 like the other detectors and `scoreSamples` the anomaly score (above
`CriticalValue` = 0 is outside). With the Gaussian kernel it is equivalent to
support vector data description (SVDD, Tax & Duin 2004), so there is no
separate SVDD class. Put it after PCA scores for spectra.

**Tuning.** The searches take any option through the factory, so no special
helper is needed:

```matlab
probe = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=6), ...
    patworks.regression.SVR(NJobs=1)}), cal);
s = probe.Steps{end}.FittedKernelScale;          % the automatic kernel scale
grid = patworks.modelSelection.parameterGrid(struct( ...
    'BoxConstraint', 10.^(-1:3), 'KernelScale', s * 2.^(-2:2)));
factory = @(p) patworks.Pipeline({patworks.decomposition.PCA(NumComponents=6), ...
    patworks.regression.SVR(BoxConstraint=p.BoxConstraint, KernelScale=p.KernelScale, NJobs=1)});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
result = patworks.modelSelection.gridSearch(factory, grid, cal, Splits=splits, NJobs=1);
patworks.plot.tuning(result);       % log-log C / kernel-scale map
```

Sensible ranges: `BoxConstraint` 0.1–1000 (log steps), `KernelScale` a factor
of 4 either side of the automatic value, `Nu` 0.1–0.8, `Epsilon` 0.01–0.5
(response SDs). Tune inside the folds and judge the result on a test set or by
`nestedValidate`. The number of PCA or PLS components in front of the SVM is
one more setting of the same search: put it in the grid and in the factory
([Compress first](#compress-first-pca-or-pls-scores-in-front-of-a-nonlinear-model)).
The automatic kernel scale grows with the number of autoscaled scores (it is
a median distance), so one numeric `KernelScale` does not mean the same for
different numbers of components: with the number of components in the grid,
leave `KernelScale="auto"` or search it for each number separately.

## Gaussian process regression

`regression.GaussianProcess` models the response as a smooth random function
of the inputs and returns, with each prediction, its predictive standard
deviation: small near calibration samples, larger in gaps and away from the
data, where the prediction returns to the calibration mean. Use it on a few
inputs — PCA or PLS scores, or process variables — when an uncertainty per
sample matters (extrapolation warnings, active sampling).

| Option | Meaning |
| --- | --- |
| `Kernel` | `"squaredexponential"` (smooth, default), `"matern52"`, `"matern32"` (rougher) |
| `ARD` | one length scale per input; practical for a handful of scores, not for 1000-variable spectra |
| `LengthScale`, `SignalSD`, `NoiseSD` | start values (`"auto"`), or the values used with `Optimize=false` |
| `NumRestarts`, `Seed` | extra random starts of the optimiser |

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration"); test = d.role("test");
model = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=4), ...
    patworks.regression.GaussianProcess(ARD=true)}), cal);
gp = model.Steps{end};
[lo, hi, yp] = predictInterval(gp, transform(model.Steps{1}, test), Coverage=0.95);
fprintf("Coverage on the test set %.2f\n", mean(test.Y >= lo & test.Y <= hi));
```

The hyperparameters (length scales, signal and noise SD) maximise the log
marginal likelihood (Rasmussen & Williams 2006, ch. 5) with a native
projected L-BFGS on their logarithms and the analytic gradient; Nelder–Mead
(`fminsearch`) needs many more likelihood evaluations and scales badly with
ARD, and `fminunc` would need the Optimization Toolbox. Each evaluation is a
Cholesky factorisation, O(n³): fine for a few hundred calibration samples.
If the covariance is numerically singular, jitter up to 1e-2 times the signal
variance is added. In a `Pipeline`, `predict` returns the mean only; call
`predict` or `predictInterval` on the last step with the transformed data for
the SD, as above. The intervals are Gaussian and model-based; for
distribution-free intervals wrap any regressor in `SplitConformalRegressor`
([Uncertainty](UNCERTAINTY.md)).

## LS-SVM

`regression.LSSVM` (least-squares SVM, Suykens & Vandewalle 1999) replaces
the SVM's inequality constraints by equalities and a squared loss, so the fit
is one linear system, `[0 1'; 1 K+I/Gamma] [b; alpha] = [0; y]`, shared by all
responses: kernel ridge regression with an unpenalised bias. Every sample is a
support vector. The exact leave-one-out residuals come from the same
factorisation (Cawley & Talbot 2004), so `RMSELOO` is a free tuning criterion:

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
for gamma = [1 10 100]
    m = fit(patworks.regression.LSSVM(Gamma=gamma), cal);
    fprintf("Gamma %5g  RMSE(LOO) %.3f\n", gamma, m.RMSELOO);
end
```

| | SVR | LS-SVM | GPR |
| --- | --- | --- | --- |
| Loss | linear beyond epsilon (robust) | squared | squared (Gaussian noise) |
| Sparse | yes (support vectors) | no | no |
| Fit cost | iterative QP | one linear system | O(n³) per likelihood evaluation |
| Uncertainty per sample | no | no | yes |
| Tuning | C, kernel scale, epsilon or nu | Gamma, kernel scale (LOO is free) | automatic (marginal likelihood) |

The LOO residuals keep the X scaling of the whole calibration set (with
`Scale=true`), so they differ slightly from a CV in which the scaling is
refitted per fold; for model choice prefer cross-validation of a pipeline.
LS-SVM classification is not included: use SVM-DA or PLS-DA.

## Explore: PCA, UMAP and t-SNE

`decomposition.PCA` centres the data and fits a full SVD. `NumComponents` can
be a count, empty (all) or a fraction between 0 and 1 (the smallest count
whose cumulative explained variance exceeds it). `Whiten=true` gives scores
with unit sample variance. `Solver="randomized"` is an approximate, seeded
range finder for large data (`Seed`, `Oversamples`, `PowerIterations`);
`Solver="covariance_eigh"` diagonalizes the covariance matrix explicitly.

`decomposition.orthomax(model)` rotates the loadings. The rotated components of a
PCA or PCR are numbered by the variance they explain, largest first. Those of a
PLS or PLS-DA, or of a loading matrix without its model, are numbered by their sum
of squared loadings. A rotated component is not the original one with the same
number, so compare them by their loadings.

UMAP and t-SNE are for looking at data. Both return `[coordinates, fitted]`
from `fitTransform`; layouts can differ by rotation, reflection and stochastic
optimization, and visual separation does not prove classes exist. The same
`Seed` gives the same map on the same computer and MATLAB release; elsewhere
round-off can move or turn the groups.

<!-- not run: template for your own data -->
```matlab
[coords, umap] = fitTransform(patworks.decomposition.UMAP(NumNeighbors=15, MinDist=0.1, ...
    Seed=17), Xtrain);
newCoords = transform(umap, Xtest);              % training coordinates stay fixed
[coords, tsne] = fitTransform(patworks.decomposition.TSNE(Perplexity=20, Seed=17), Xtrain);
```

UMAP maps new samples onto the fixed training layout, so it can be a pipeline
step if it is fitted inside each fold. t-SNE is transductive: it cannot map
new samples, so never put it in front of a predictive model.

Score a map without labels with `metrics.trustworthiness`: it compares each
sample's neighbours in the map with its neighbours in the data (1 for a map
that keeps them all, about 0.5 for a random map), and its `Continuity`
output shows groups torn into islands. Use it to choose `NumNeighbors` or
`Perplexity` and the preprocessing in front of the map:

<!-- not run: template for your own data -->
```matlab
[t, details] = patworks.metrics.trustworthiness(Xtrain, umap, NumNeighbors=[5 10 20]);
```

When to use a map, which settings to try and what not to read from it:
[Maps keep neighbours, not distances](concepts/EMBEDDINGS.md).

## Linear or nonlinear? Choosing a model family

Start with PLS (PLS-DA for classes): spectra are many correlated variables
and few samples, the relation to a concentration is close to linear, and
latent variables give loadings, limits and diagnostics. Move to a nonlinear
family only when cross-validated residuals show structure PLS cannot follow
(curvature against the reference, groups of samples with their own bias),
and compare the candidates on the same folds.

| Family | Use when | Watch out for | Classes |
| --- | --- | --- | --- |
| PLS / PLS-DA | the default for spectra; linear or nearly linear | curvature over a wide range | `regression.PLS`, `classification.PLSDA` |
| SVM | nonlinear boundary or response, few samples, many variables | tune `BoxConstraint` and `KernelScale` together | `classification.SVMDA`, `regression.SVR`, `regression.LSSVM`, `outliers.OneClassSVM` ([Support vector machines](#support-vector-machines)) |
| Gaussian process | smooth response and a prediction uncertainty per sample | O(n³) fit; kernel width | `regression.GaussianProcess` ([Gaussian process regression](#gaussian-process-regression)) |
| LW-PLS | one linear model does not fit the whole range; just-in-time models of a process | slow predict (one PLS per sample); needs a dense calibration set | `regression.LocallyWeightedPLS` |
| Kernel PLS / kernel PCA | smooth nonlinearity with latent-variable structure | no spectral loadings; tune `KernelScale` | `regression.KernelPLS`, `decomposition.KernelPCA` |
| Random forest / gradient boosting | thresholds and interactions of tens of variables (process data, bands, scores); OOB error and importances | full spectra with a linear response (PLS wins); boosting must be tuned | `regression.RandomForest`, `regression.GradientBoosting`, `classification.RandomForest`, `classification.GradientBoosting` |
| k-NN | library-style matching, several clusters per class, a quick baseline | distances over hundreds of noisy variables; use scores | `classification.KNN`, `regression.KNN` |
| LDA / QDA / RDA | classes as Gaussian clouds on a few variables or scores | p > n needs shrinkage or PCA first | `classification.DiscriminantAnalysis` |
| Neural networks (MLP, 1-D CNN, autoencoder) | hundreds to thousands of samples; nonlinear, heterogeneous relations; learned band features | tens of samples (PLS wins); training choices and seeds; validate on the same folds as PLS | `regression.MLP`, `regression.CNN1D`, `classification.MLP`, `classification.CNN1D`, `decomposition.Autoencoder`, `decomposition.ConvAutoencoder` ([Neural networks](#neural-networks)) |

<!-- Rows for other families are added in their own sections; keep one row per family. -->

## Compress first: PCA or PLS scores in front of a nonlinear model

A spectrum has hundreds of collinear variables and a calibration set tens to
hundreds of samples. Kernel, neighbour and tree models and dense networks
then work on distances or weights that are mostly noise and redundancy. The
standard remedy is to compress the spectra to a few scores and give those to
the nonlinear model. In PATworks the compression is a step of the `Pipeline`:

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
test = d.role("test");
test = test.where("Instrument", 1);
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=6), ...
    patworks.regression.MLP(HiddenLayerSizes=8, MaxEpochs=200)}), cal);
patworks.plot.predicted(model, cal, test);
```

| Step | Learns from | Hands on | Use it for |
| --- | --- | --- | --- |
| `decomposition.PCA(NumComponents=k)` | the spectra | k scores, largest variance first | any model; keeps every direction with variance, whether or not it relates to the response |
| `decomposition.PCA(NumComponents=k, Whiten=true)` | the spectra | the same scores, each with unit variance | models that measure distances and do not scale their inputs themselves |
| `regression.PLS(NumComponents=k)` | the spectra and the numeric responses | k X scores, chosen for their covariance with the responses | regression models |
| `classification.PLSDA(NumComponents=k)` | the spectra and the class labels | k X scores, chosen to separate the class indicators | classifiers |

All four pass the pipeline's responses on unchanged, so the final model is
trained on the scores and the original responses or labels. `PLS` as a step
needs numeric responses (`patworks:regression:InvalidResponses` for class
labels): for labels the supervised step is `PLSDA`. Any other `Transformer`
that returns scores (`RobustPCA`, `KernelPCA`, `Autoencoder`) can take the
same place; the tests in `tests/CompressionPipelineTest.m` cover PCA, PLS and
PLS-DA with every model named below.

**PCA or PLS scores?** PCA keeps the directions with the most spectral
variance. That includes scatter, baseline and matrix effects, and excludes
a small band that carries the analyte if larger effects fill the k
components. PLS scores are chosen for their covariance with the response, so
a low-variance direction that predicts the response comes first. The reverse
case exists too: covariance is a linear measure, so a direction on which the
response depends only nonlinearly (an optimum, a saturation that is
symmetric over the calibration range) has no covariance with it and PLS has
no reason to keep it, while PCA keeps it if it has variance. When in doubt,
cross-validate both.

**The compression belongs inside every fold.** PLS and PLS-DA scores are
computed with the reference values. If the scores of all calibration rows are
computed once and the nonlinear model is then cross-validated on that score
matrix, the held-out reference values have already shaped the inputs, and the
cross-validated error describes a procedure that cannot be applied to a new
sample (Hastie et al. 2009, section 7.10.2). PCA scores computed once use
only the held-out spectra, so the effect is usually smaller, but the number
is still not the error of the procedure you will run. With the step in the
pipeline there is nothing to remember: `crossValidate`, `gridSearch`,
`randomSearch` and `nestedValidate` refit every step on the training rows of
each fold.

```matlab
template = patworks.Pipeline({patworks.regression.PLS(NumComponents=6), ...
    patworks.regression.SVR(BoxConstraint=10, NJobs=1)});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=1);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, NJobs=1);   % leak-free
```

**How many scores?** Tune the number of components together with the
settings of the model, on the same folds; the factory of `gridSearch` builds
the whole pipeline for each candidate.

```matlab
candidates = patworks.modelSelection.parameterGrid(struct( ...
    'NumComponents', [4 6 8 10], 'HiddenUnits', [4 8 16]));
factory = @(p) patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=p.NumComponents), ...
    patworks.regression.MLP(HiddenLayerSizes=p.HiddenUnits, MaxEpochs=200)});
result = patworks.modelSelection.gridSearch(factory, candidates, cal, Splits=splits, NJobs=1);
patworks.plot.tuning(result);
```

The number of latent variables that cross-validation chooses for linear PLS
is a starting point, not the answer. A nonlinear model can use a score that
adds nothing to a linear model, and then needs more components; it can also
describe a curvature directly that PLS approximated with extra latent
variables, and then needs fewer. Search a range around the PLS optimum. Every
extra score is an extra input of a model fitted to the same few samples, so
prefer the smaller number when two candidates are within the uncertainty of
the cross-validation.

**Scaling of the scores.** The variance of the scores falls steeply with the
component number, so it matters whether the model rescales them.

| Model | Default | Consequence on scores |
| --- | --- | --- |
| `SVR`, `SVMDA`, `LSSVM`, `GaussianProcess`, `MLP` | `Scale=true`: each input is autoscaled | every score gets the same weight, the last one included: a late, noisy score counts as much as the first. `Whiten` changes nothing. Set `Scale=false` to keep the weighting by variance |
| `regression.KNN`, `classification.KNN`, `KernelPLS` | `Scale=false` | distances follow the first scores; use `PCA(Whiten=true)` or `Scale=true` (the same thing for PCA scores) to weight them equally |
| `RandomForest`, `GradientBoosting` | splits on thresholds | not affected by the scale of a score |
| `DiscriminantAnalysis` | Mahalanobis distances | not affected, unless `Regularization` shrinks towards the identity |

**Models that take the spectra themselves.** `CNN1D` and `ConvAutoencoder`
convolve along the spectral axis: neighbouring variables must be neighbouring
wavelengths. Scores have no such order, so do not put a compression step in
front of them. With fewer inputs than the pooling needs (16 with the
defaults) they raise `patworks:<namespace>:Architecture`, and the message
says so when the inputs are named features without an axis. With more scores
than that they train without complaint and the result means nothing.
`KernelPLS` and `KernelPCA` compress in the kernel feature space and
`LocallyWeightedPLS` measures its distances in PLS scores on its own; a PCA
step in front is allowed but rarely useful.

**Classifiers behind a compression step.** `predict`, `score`, `predictProba`
and `decisionFunction` of the pipeline send new spectra through the fitted
steps and call the final classifier, so nothing has to be transformed by
hand:

```matlab
iris = patworks.datasets.load("iris");
classifier = fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2), ...
    patworks.classification.SVMDA(Kernel="rbf", Probability=true, NJobs=1)}), iris);
P = predictProba(classifier, iris);          % one column per class, in the SVM's Classes order
S = decisionFunction(classifier, iris);      % the SVM's vote scores
```

A final step without the method raises `patworks:pipeline:NoPredictor`.

**Names.** After a compression step the metadata that later steps receive
has no `XAxis`; `FeatureNames` holds `pca0, pca1, ...`, `plsregression0, ...`
or `plsda0, ...`. The numbering of these names starts at zero: `pca0` is the
first component. `transformThrough(model, X, k)` returns the scores after
step k.

Starting points (not benchmarks; validate each on your own folds):

| Data | Before the compression | Compression | Model, tuned together with the number of scores |
| --- | --- | --- | --- |
| NIR, diffuse reflectance, a property | `SNV` or `MSC`, optionally a `SavGol` derivative | `PLS`, about the linear optimum ± 4 | `LSSVM` (`Gamma`, `KernelScale`) or `SVR` (`BoxConstraint`, `KernelScale`); `MLP` with one small layer when there are hundreds of samples |
| NIR, classes | the same | `PLSDA` or `PCA` | `SVMDA(Kernel="rbf")` (`BoxConstraint`, `KernelScale`); `DiscriminantAnalysis` for Gaussian classes; `classification.KNN` for classes with several clusters |
| Raman, a property | baseline (`AsLS`, `ArPLS`, ...), then a normalisation | `PLS` | as for NIR; `GaussianProcess` when a prediction uncertainty is wanted |
| Raman, classes or identification | the same | `PCA(Whiten=true)` | `classification.KNN`, `SVMDA(Kernel="rbf")` |
| Large set (hundreds to thousands), local band shapes matter | scatter or baseline correction only | none | `CNN1D` on the spectra, against the PLS baseline on the same folds |

The [tablets neural networks](../examples/learn/tabletsNeuralNetworks.m)
lesson runs the first row (NIR, a property) and a small `CNN1D` against PLS
on the same folds of one data set.

## Local and kernel models

**Locally weighted PLS** (LW-PLS; Naes, Isaksson and Kowalski 1990; Kim et
al. 2011, 2013) stores the calibration set and, for every new sample, fits a
PLS model in which each calibration sample has the weight
`w = exp(-d/(std(d)*Localization))`, `d` its distance to the new sample.
Distances are measured in the scores of a global PLS model
(`DistanceSpace="scores"`, default; `NumGlobalComponents`, default
`NumComponents`) or on the centred spectra (`"x"`), Euclidean or Mahalanobis
(`Distance="mahalanobis"`, covariance shrunk when singular).
`NumNeighbors=k` keeps only the k nearest. `Localization=Inf` gives equal
weights, so with all neighbours LW-PLS is the global PLS model (with the default
`Algorithm` of `PLS`), for one response or with `Scale=false`. With several
responses and `Scale=true` the two differ, because LW-PLS scales only the spectra. Smaller values
make the model more local. Each prediction is a weighted NIPALS PLS, so
`predict` costs O(m·k·p·A); `NJobs` spreads blocks of new samples over
workers. Tune `NumComponents`, `NumNeighbors` and `Localization` together.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");  test = d.role("test");
lw = fit(patworks.regression.LocallyWeightedPLS(NumComponents=3, NumNeighbors=25), cal);
[yHat, details] = predict(lw, test);     % details.NeighborIndices, Weights, EffectiveNumNeighbors
grid = patworks.modelSelection.parameterGrid(struct('k', [15 25 40], 'phi', [0.5 1 Inf]));
search = patworks.modelSelection.gridSearch( ...
    @(g) patworks.regression.LocallyWeightedPLS(NumComponents=3, NumNeighbors=g.k, ...
    Localization=g.phi, NJobs=1), grid, cal.X, cal.Y, ...
    Splits=patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5));
```

**Kernel PLS** (Rosipal and Trejo 2001) runs PLS on the kernel matrix of the
calibration spectra: `Kernel="rbf"` (default, `exp(-|x-z|²/(2s²))`),
`"polynomial"` (`(x'z/s² + Offset)^Degree`) or `"linear"`, with width
`KernelScale` (`"auto"`: the median pairwise distance over √2 for rbf, as
`SVMDA`; the RMS row norm for the polynomial kernel). The kernel is evaluated
on the centred (with `Scale=true` autoscaled) spectra and centred in feature
space; new samples are centred with the calibration means. With
`Kernel="linear"` the predictions are those of PLS with its default `Algorithm`,
for one response or with `Scale=false` (with several responses kernel PLS scales
only the spectra). `transform` returns the
kernel PLS scores. **Kernel PCA** (Schölkopf, Smola and Müller 1998) takes the
same kernels and returns the leading nonlinear components; with a linear
kernel its scores equal the PCA scores up to sign. Neither has spectral
loadings or Q residuals.

## Tree ensembles

All tree models share one native CART core (Breiman et al. 1984,
`+patworks/+internal/+trees`): binary splits `x <= threshold` chosen by the
largest decrease of the squared error (regression) or of Gini or entropy
impurity (classification), with `MinLeafSize`, `MaxDepth`, `MaxNumSplits` and
`NumPredictorsToSample` variables tried per split. Each variable is binned
once at fit into at most `NumBins` (default 256) quantile bins; split search
at a node is one histogram over all tried variables, so its cost is
O(rows·mtry) and full spectra with 1000+ variables are practical. With
`NumBins` at least the number of distinct values (or `Inf`) the trees are
exact CART trees.

| Model | Idea | Main options |
| --- | --- | --- |
| `regression.RandomForest`, `classification.RandomForest` | average of deep trees on bootstrap samples, random variables per split (Breiman 2001) | `NumTrees` (100), `NumPredictorsToSample` (p/3 regression, √p classification), `MinLeafSize` (5 / 1) |
| `regression.GradientBoosting` | sum of shallow trees fitted to the residuals, shrunk (Friedman 2001, 2002) | `NumTrees` (100), `LearningRate` (0.1), `MaxDepth` (3), `Subsample` (1), `ValidationFraction` (early stopping) |
| `classification.GradientBoosting` | per stage one shallow tree per class fitted to the gradient of the multinomial deviance (class indicator minus probability), Newton leaf values, shrunk (Friedman 2001, 2002) | the same options; `NumTrees` counts stages |

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
rf = fit(patworks.regression.RandomForest(NumTrees=200, PermutationImportance=true), cal);
fprintf("OOB RMSE %.3f\n", rf.OOBError);
plot(cal.Axis, rf.OOBPermutationImportance);              % which wavelengths matter
gb = fit(patworks.regression.GradientBoosting(NumTrees=300, LearningRate=0.05, MaxDepth=2), cal);
```

A random forest gives out-of-bag (OOB) predictions for free: each sample is
predicted by the trees whose bootstrap sample left it out (`OOBPredictions`,
`OOBError`; `InBag` records the bags). Importances: `ImpurityImportance`
(decrease of the split criterion per variable) and, with
`PermutationImportance=true`, `OOBPermutationImportance` (increase of each
tree's OOB error when the variable is permuted). Tree t draws its bootstrap
sample, variables and permutations from substream t of an `mrg32k3a` stream
seeded with `Seed`, so a forest is the same for any `NJobs`. Gradient boosting
is sequential; `predictStages` returns the predictions after 1, 2, ... trees
for choosing `NumTrees`, and `ValidationFraction` stops early on held-out
rows. Tree models fit one response (fit one model per response) and cannot
extrapolate beyond the calibration responses.
For full NIR spectra and a linear response PLS is usually more accurate:
trees suit process variables, selected bands or PCA/PLS scores.

### Gradient boosting for classification

`classification.GradientBoosting` is Friedman's (2001, Algorithm 6) K-class
TreeBoost for the multinomial deviance.
The model keeps one score F_k(x) per class and the probabilities are their
softmax. The scores start at the centred log class proportions
(`InitialScores`, which sum to zero), so the first probabilities are the
class proportions. At every stage, for each class k, a regression tree is
fitted by least squares to r = y_k − p_k (y_k is 1 for rows of class k, else
0), and each leaf gets the one-step Newton value
((K−1)/K)·Σr / Σ|r|(1−|r|) over its rows, multiplied by `LearningRate`. Two
classes need one tree per stage (on the log-odds of the second class, leaf
value Σr / Σp(1−p)), so `Trees` is `NumTreesFitted`-by-1 for two classes and
`NumTreesFitted`-by-K otherwise.

```matlab
d = patworks.datasets.load("iris");
gbc = fit(patworks.classification.GradientBoosting(NumTrees=200, LearningRate=0.05, ...
    MaxDepth=2, ValidationFraction=0.2), d);
fprintf("%d stages kept\n", gbc.NumTreesFitted);
plot([gbc.TrainLoss; gbc.ValidationLoss].');              % cross-entropy per stage
P = predictProba(gbc, d);                                 % n-by-K, columns in gbc.Classes order
```

| Option | Default | Meaning |
| --- | --- | --- |
| `NumTrees` | 100 | boosting stages (one tree per stage for two classes, K trees for K ≥ 3) |
| `LearningRate` | 0.1 | shrinkage of every tree; tune together with `NumTrees` |
| `MaxDepth` | 3 | depth of each tree (1 = stumps, no interactions) |
| `MinLeafSize`, `MaxNumSplits` | 1, Inf | size limits of each tree |
| `NumPredictorsToSample` | `"all"` | variables tried per split |
| `Subsample` | 1 | share of rows drawn (without replacement, once per stage) for the trees of a stage |
| `NumBins` | 256 | candidate split points per variable (`Inf` = exact) |
| `ValidationFraction`, `NumIterationsNoChange` | 0, 10 | hold out this share of every class and stop when its loss has not improved for this many stages; the best stage is kept |
| `Seed` | 2300 | seed of the hold-out and subsample draws |

`TrainLoss` and `ValidationLoss` are the mean of −log(probability of the true
class) after each stage (cross-entropy, half the mean deviance);
`predictStages` returns the probabilities after 1, 2, ... stages for choosing
`NumTrees` on other data, `decisionFunction` the class scores, and
`ImpurityImportance` the squared-error decrease per variable summed over the
kept trees. Use it for nonlinear class boundaries and interactions on tens of
variables (process data, selected bands, PCA/PLS scores) when you can tune
`NumTrees`, `LearningRate` and `MaxDepth` by cross-validation; tuned, it is
often more accurate than the forest. Do not use it untuned (it fits the
calibration rows perfectly given enough stages), with a handful of samples
per class, on full spectra (PLS-DA), or when a sample may belong to none of
the classes (SIMCA). There is no out-of-bag estimate: validate with
`crossValidate`. The probabilities move towards 0 and 1 as stages are added;
check them on test samples before reading them as risks.

## k-NN and discriminant analysis

`classification.KNN` assigns the weighted majority class of the
`NumNeighbors` nearest calibration samples; `regression.KNN` averages their
responses. `Distance` is `"euclidean"`, `"cosine"` (insensitive to overall
intensity) or `"mahalanobis"`; `DistanceWeight` is `"equal"`, `"inverse"` or
`"squaredinverse"`; `Scale=true` divides each variable by its SD first.
Neighbours at equal distance are taken in calibration order and tied votes
go to the class of the nearest neighbour among them.

`classification.DiscriminantAnalysis` models each class as a normal
distribution: `Type="linear"` (LDA, one pooled covariance; for two classes
Fisher's discriminant) or `"quadratic"` (QDA, one covariance per class).
Friedman's (1989) regularised DA sits between them: `Pooling` (λ) blends each
class covariance with the pooled one and `Regularization` (γ) shrinks
towards a multiple of the identity. `Priors` is `"empirical"`, `"uniform"` or
one value per class; `predictProba` returns posterior probabilities. When a
covariance is singular (more variables than samples, as with spectra) γ is
raised automatically until it can be inverted (`AppliedRegularization`), but
results are then dominated by the shrinkage: put PCA or PLS scores in front.

```matlab
d = patworks.datasets.load("iris");
qda = fit(patworks.classification.DiscriminantAnalysis(Type="quadratic"), d);
knn = fit(patworks.classification.KNN(NumNeighbors=5, Scale=true), d);
spectra = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.decomposition.PCA(NumComponents=5), ...
    patworks.classification.DiscriminantAnalysis()});   % LDA on PCA scores
```

## Neural networks

PATworks has small, regularised neural networks for spectra, written in base
MATLAB (forward and backward passes, optimisers and training loop), so they
run everywhere the rest of the toolbox runs:

| Class | What it is | Use it for |
| --- | --- | --- |
| `regression.MLP`, `classification.MLP` | fully connected network (multilayer perceptron) | smooth nonlinear relations of a few inputs: PCA/PLS scores, selected bands, process variables |
| `regression.CNN1D`, `classification.CNN1D` | 1-D convolutional network along the spectral axis (Cui and Fearn 2018; Acquarelli et al. 2017) | large spectral sets with nonlinear or heterogeneous relations, local band shapes |
| `decomposition.Autoencoder` | dense encoder–decoder; `transform` gives latent codes, `reconstructionError` a novelty score | nonlinear compression, learned anomaly detection |
| `decomposition.ConvAutoencoder` | 1-D convolutional encoder–decoder (Masci et al. 2011) with the same methods; filters shared along the spectral axis | compression and anomaly detection for many spectra whose bands shift or change shape |

**Be honest about the data first.** A network has thousands of weights; a PLS
model with four latent variables has four directions. With tens of spectra
PLS (or PLS-DA) is nearly always as accurate, far more stable and much easier
to diagnose; with a few hundred, SVR, LS-SVM, kernel PLS or a Gaussian
process on PCA/PLS scores are usually the better nonlinear choice. Reported
NIR CNNs that beat PLS were trained on hundreds to thousands of spectra (Cui
and Fearn 2018; Zhang et al. 2019). Use a network when you have that much
data and cross-validation shows that PLS leaves structure in the residuals,
and always compare on the same folds:

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=1);
pls = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=4), ...
    cal.X, cal.Y, Splits=splits, Scoring="rmse");
cnn = patworks.modelSelection.crossValidate(patworks.regression.CNN1D(MaxEpochs=100), ...
    cal.X, cal.Y, Splits=splits, Scoring="rmse");
fprintf("RMSECV PLS %.2f, CNN %.2f\n", pls.MeanScore, cnn.MeanScore);
```

Everything a network learns (input scaling, response scaling, weights, the
early-stopping split) is fitted inside each training fold, so
`crossValidate`, `gridSearch` and `Pipeline` give leak-free estimates as for
any other model. Spectral augmentation (`patworks.augmentation`: noise,
baseline and scatter shifts, small axis shifts) applied to the training
spectra of each fold can make up for part of the missing data; never augment
test spectra. Every augmentation step derives from
`patworks.augmentation.Augmenter`; subclass it to add a new kind of
perturbation.

An MLP has one weight per input and hidden unit, so on raw spectra it has
more weights than a small calibration set can determine: give it PCA or PLS
scores through a `Pipeline`. The convolutional models are the opposite: they
need the spectra in axis order and must not get scores. Which step, how many
scores and how they are scaled is in
[Compress first](#compress-first-pca-or-pls-scores-in-front-of-a-nonlinear-model);
the [tablets neural networks](../examples/learn/tabletsNeuralNetworks.m)
lesson compares PLS, an MLP and an SVR on scores and a CNN on the spectra on
the same folds.

### How the networks are built

- **MLP**: `HiddenLayerSizes` dense layers (default one layer of 32 units),
  each optionally followed by batch normalisation (`BatchNorm`) and always by
  `Activation` (`"relu"`, `"leakyrelu"`, `"elu"`, `"tanh"`, `"sigmoid"`,
  `"linear"`) and dropout (`Dropout`); a linear output per response
  (regression) or a softmax over the classes (classification).
  `HiddenLayerSizes=[]` gives linear or multinomial logistic regression.
- **CNN1D**: `numel(ConvFilters)` blocks of convolution (`KernelSizes`,
  stride 1, `"same"` zero padding) → batch normalisation → activation →
  `Pooling` (`"max"` or `"average"`, size and stride `PoolSizes`; 1 skips
  it), then flatten (or global average pooling with `GlobalPooling=true`:
  fewer weights but band positions are lost), dense layers `DenseSizes` with
  dropout, and the output layer. The documented default for 50–1000 spectra
  is two blocks of 8 and 16 filters of length 15 with pooling by 4, a
  32-unit dense layer and dropout 0.2. Too many blocks or too large pools for
  the number of variables raise `patworks:<namespace>:Architecture`.
- **Autoencoder**: `EncoderSizes` (default 32) → `LatentDimension` linear
  units → `DecoderSizes` (default the encoder reversed) → a linear layer
  back to the variables, trained to reproduce the scaled spectra (mean
  squared error). `Denoising=s` adds Gaussian noise of SD `s` (scaled
  units) to the training inputs only (denoising autoencoder; Vincent et al.
  2008).
- **ConvAutoencoder**: the encoder is the convolution part of CNN1D
  (`ConvFilters`, `KernelSizes`, `PoolSizes`, `Pooling`; defaults 8 and 16
  filters of length 15, tanh, average pooling by 4) → flatten → optional
  dense layers `DenseSizes` → `LatentDimension` linear units. The decoder
  mirrors it: dense layers, a dense layer back to the last feature map, then
  for every block, in reverse, a resize of the axis (`Upsampling="linear"`
  interpolation or `"nearest"`) followed by a stride-1 convolution; the last
  convolution has one linear filter and returns the scaled spectrum. Resizing
  and then convolving ("resize-convolution"; Odena et al. 2016) is used
  instead of a transposed convolution, whose kernels overlap unevenly along
  the axis when the kernel size is not a multiple of the stride and can
  leave a periodic pattern in the reconstruction. Each resize goes to exactly the length its encoder block started
  from, so any number of variables p ≥ `prod(PoolSizes)` is reconstructed
  with p variables (pooling drops the positions left over when a length is
  not a multiple of the pool size; the resize restores the length); fewer
  variables raise `patworks:decomposition:Architecture`. `Denoising` works
  as for the dense autoencoder, and `inverseTransform(model, codes)` decodes
  latent codes. tanh is the default activation: with relu-type activations
  (He initialisation) training starts further from the mean spectrum and
  usually needs more epochs.

Inputs are centred and scaled (`Scale=true`): autoscaled for MLP and the
dense autoencoder; for CNN1D and ConvAutoencoder every variable is centred
and all are divided by one pooled SD, so the relative size of the bands that
the filters see is kept.
Regression responses are always standardised internally (losses in
`TrainingHistory` are on that scale) and predictions are returned in
response units. Weights start from He initialisation before relu-type
activations and Glorot initialisation otherwise; biases at zero.

### Training

| Option | Default | Meaning |
| --- | --- | --- |
| `Optimizer` | `"adam"` | Adam (Kingma and Ba 2015), `"adamw"` (decoupled weight decay; Loshchilov and Hutter 2019) or `"sgdm"` (momentum 0.9) |
| `LearningRate`, `LearningRateSchedule` | `1e-3`, `"constant"` | `"step"` multiplies by `LearningRateDropFactor` (0.5) every `LearningRateDropPeriod` (50) epochs; `"cosine"` decays to zero over `MaxEpochs` |
| `MaxEpochs`, `MiniBatchSize` | 200, 32 | passes over the training rows; rows per update (a last batch of one row joins the previous one) |
| `WeightDecay` | `1e-4` | L2 penalty on the weights (not biases or batch-normalisation parameters) |
| `ValidationFraction`, `Patience` | 0.1, 20 | rows held out of the calibration set (stratified by class for classifiers); training stops after `Patience` epochs without a lower validation loss and the weights of the best epoch are returned. `ValidationFraction=0` trains `MaxEpochs` epochs and keeps the last weights |
| `Loss` (regression) | `"mse"` | `"huber"`: Huber loss with δ = 1 response SD, less pulled by wrong reference values |
| `ClassWeights` (classification) | `[]` | `"balanced"` (n/(K·n_k)) or one weight per class, multiplying each sample's loss |

After `fit`, `TrainingHistory` (Epoch, TrainingLoss, ValidationLoss,
LearningRate), `NumEpochsTrained`, `BestEpoch`, `TerminationReason`
(`"max-epochs"`, `"early-stopping"`, `"diverged"`) and `ValidationRows`
show what happened. Plot `TrainingHistory.TrainingLoss` and `ValidationLoss`
against `Epoch`: a validation loss that rises while the training loss falls
is overfitting (more dropout or weight decay, fewer units, more data).

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=5), ...
    patworks.regression.MLP(HiddenLayerSizes=8, MaxEpochs=300)}), cal);
net = model.Steps{end};                      % the fitted MLP
h = net.TrainingHistory;
plot(h.Epoch, h.TrainingLoss, h.Epoch, h.ValidationLoss);
legend("training", "validation"); xline(net.BestEpoch);
```

The network sits behind its PCA step in a `Pipeline`, so the same object goes
to `crossValidate` and `gridSearch` and the scores are recomputed in every
fold ([Compress first](#compress-first-pca-or-pls-scores-in-front-of-a-nonlinear-model)).

### Reproducibility and the Deep Learning Toolbox backend

`Seed` fixes everything random: initial weights, the validation split,
the shuffling of every epoch, dropout masks and denoising noise come from
separate substreams of one `mrg32k3a` stream, and the global random state is
not touched. The same `Seed` and options give the same model.

`Backend="auto"` (default) trains with Deep Learning Toolbox when it is
installed and licensed (feature-tested at fit: `dlarray`, `dlfeval`,
`dlgradient`, `dlconv` on the path and a licence), and natively otherwise;
`"native"` and `"dlt"` force one (`"dlt"` without the toolbox raises
`patworks:<namespace>:BackendUnavailable`). The two backends train the same
model:

- the network function is the same code: the forward pass and the losses
  use only operations that run on numeric arrays and on `dlarray` (the
  resize layers of ConvAutoencoder included); convolutions use `dlconv`
  with the native padding;
- `dlgradient` replaces the hand-written backward pass; the gradients are
  copied back to double and the **native optimiser** applies the update.
  PATworks deliberately does not use `adamupdate`, so the update formula,
  the weight-decay convention (coupled for Adam, decoupled for AdamW) and
  the order of operations are identical;
- initial weights, mini-batches, dropout masks and noise are drawn natively
  from the same streams before each step.

What can differ is rounding: `dlconv` and the native im2col product sum in a
different order, so the weights agree to rounding after one step and the
differences grow slowly with training (the tests compare predictions after a
few epochs to 1e-6). On a GPU (`canUseGPU()` true; `BackendUsed` is then
`"dlt-gpu"`) reductions are not bit-reproducible from run to run. The
trained network is always stored as plain MATLAB structs and arrays, so
`predict`, `transform`, saving and loading never need the toolbox. For the
small networks above the native backend is usually as fast as the toolbox on
a CPU; the toolbox pays off on a GPU and for large CNNs.

### Anomaly detection with the autoencoders

`reconstructionError(model, X)` is the mean squared difference between each
scaled spectrum and its reconstruction, for `Autoencoder` and
`ConvAutoencoder` alike. Set the limit from spectra the model was not
trained on: errors of calibration spectra (`CalibrationError`) are
optimistic.

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
inner = cal.rows(1:150);  check = cal.rows(151:195);
ae = fit(patworks.decomposition.Autoencoder(LatentDimension=3, MaxEpochs=150), inner);
limit = quantile(reconstructionError(ae, check), 0.99);
flagged = reconstructionError(ae, d.role("test")) > limit;
```

With more spectra, use the out-of-fold errors of a cross-validation for the
limit. Compare with PCA Q residuals (`outliers.QResiduals`), which have an
analytical limit and contributions per variable.

**PCA, dense or convolutional?** All three reconstruct a spectrum from a few
numbers and flag what they cannot reconstruct.

| | PCA Q residuals | `Autoencoder` (dense) | `ConvAutoencoder` |
| --- | --- | --- | --- |
| Model | A loadings, linear | every variable has its own weights into the first layer | filters shared along the axis, a dense bottleneck |
| Describes with few latent values | additive variation: concentrations, baselines, scatter | also nonlinear variation; what is learned at one position is not reused at another | also nonlinear variation such as a band that shifts; band shapes are learned once and reused along the axis |
| Calibration spectra (rule of thumb) | tens | hundreds | hundreds or more, variables in axis order with equal spacing |
| Limit and diagnosis | analytical Q limit, contributions per variable, loadings to read | quantile of held-out errors | quantile of held-out errors; compare `reconstruct(model, x)` with `x` to see where a spectrum is not reproduced |

A band that shifts along the axis is not a linear change of the spectrum, so
PCA needs several components to follow it, where a nonlinear autoencoder can
do with one or two latent values. One simulation as an illustration (a numpy
port of this model, one seed, not a benchmark): a single Gaussian band at a
random position on 100 variables with a little noise, 300 calibration
spectra, `DenseSizes=32`. On held-out spectra `LatentDimension=1` left 1.4 %
of the mean-spectrum error and `LatentDimension=2` 0.9 %; PCA left 13 % with
5 components, 2.4 % with 8 and 0.7 % (the noise level) with 12. The dense
autoencoder was not part of that comparison. What the convolutional one adds
to it is weight sharing: with the default settings and 926 variables it has
about 8 700 weights against about 60 000 for the default dense autoencoder.
None of this helps without enough data: with tens of calibration spectra PCA
is the better tool, and it is always the baseline to beat. Try
`ConvAutoencoder` when you have many spectra, band positions or shapes vary
within normal operation (temperature, pressure, pH, matrix), and PCA needs
many components to bring Q down; judge it by how well it separates held-out
normal spectra from known unusual ones compared with PCA Q on the same
spectra.

```matlab
cae = fit(patworks.decomposition.ConvAutoencoder(LatentDimension=3, MaxEpochs=150), inner);
limit = quantile(reconstructionError(cae, check), 0.99);
flagged = reconstructionError(cae, d.role("test")) > limit;
plot([check.X(1, :); reconstruct(cae, check.X(1, :))].');   % where is it not reproduced?
```

Not included: recurrent or attention networks, free-form layer graphs,
transposed convolutions, variational autoencoders, and saliency maps.
`patworks.explain`
(permutation importance, Shapley values, PDP/ALE) works on the fitted
networks like on any other model.

## Use MATLAB's SVM and tree ensembles

`compose.MatlabEstimator` wraps Statistics and Machine Learning Toolbox
learners so they work in PATworks pipelines, cross-validation and search:

| `Task` | `Method="svm"` | `Method="ensemble"` |
| --- | --- | --- |
| `"regression"` | `fitrsvm` | `fitrensemble` (trees) |
| `"classification"` | `fitcecoc` with SVM learners | `fitcensemble` (trees) |

<!-- not run: template for your own data -->
```matlab
model = patworks.compose.MatlabEstimator(Task="regression", Method="svm", ...
    ModelOptions=struct('KernelFunction', 'gaussian', 'KernelScale', 'auto', 'Standardize', true));
pipeline = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.decomposition.PCA(NumComponents=5), model});
cv = patworks.modelSelection.crossValidate(pipeline, X, y, Splits=splits, Scoring="rmse");
```

The toolbox is needed to fit and predict (check with
`MatlabEstimator.isAvailable()`), not to construct the template.
`ModelOptions` holds MATLAB's own training options. Ensembles default to
`Method='Bag'` with `NumLearningCycles=50`; `ModelOptions.TreeOptions`
configures `templateTree`. `demoMatlabModels` compares SVM and bagged trees.

## Missing values

[Work through missing values in PCA and PLS](MISSING_DATA.md) to compare
two simulated detector faults, inspect convergence and check errors inside
training folds.

Most models and pipelines need finite data. `PCA`, `PLS`, `PLSDA`,
`PARAFAC` and `Tucker` can instead be fitted on data with gaps
(`MissingX="em"`, [below](#gaps-in-the-calibration-data-em-imputation)).
Otherwise impute inside the training folds:

<!-- not run: template for your own data -->
```matlab
imputer = patworks.preprocessing.FittedImputer(Strategy="mean");
cv = patworks.modelSelection.imputedCrossValidate(template, XwithNaN, y, ...
    FoldIDs=foldIDs, Imputer=imputer, Scoring="rmse");
```

`imputedCrossValidate` fits a fresh imputer on each training subset and
completes the test rows with those statistics. `Strategy="median"` and a
constant fill are also available. `Strategy="interpolate"` fills each gap
within its own spectrum by linear interpolation along the axis (nearest
value at the ends) and learns nothing from other samples; see
[`PREPROCESSING.md`](PREPROCESSING.md#missing-channels).

| Situation | Use | Call |
| --- | --- | --- |
| New spectra, fitted PCA | estimate scores by trimmed score regression | `transform(pc,X,MissingX="tsr")` after fitting with `StoreCovariance=true` |
| New spectra, fitted PLS | predict by trimmed score regression | `predict(pls,X,MissingX="tsr")` after fitting with `StoreCovariance=true` |
| Same, without a stored covariance factor | projection to the model plane | `transform(pc,X,MissingX="pmp")` or `predict(pls,X,MissingX="pmp")` |
| A few dead channels in spectra, before any model | interpolation along the axis | `FittedImputer(Strategy="interpolate")` |
| Calibration samples without a reference value | drop them from the PLS fit | `PLS(MissingY="omit")` |
| Gaps in calibration X, PCA/PLS/PLS-DA model | iterative (EM) imputation with the model itself | `PLS(MissingX="em")`, `PCA(MissingX="em")` |
| Gaps in a three-way array | imputation inside the ALS iterations | `PARAFAC(MissingX="em")`, `Tucker(MissingX="em")` |
| Gaps in calibration X, any model | impute inside the folds | `imputedCrossValidate`, or a `Pipeline` starting with `FittedImputer` |
| Wide gaps in calibration X, any model | fill them from a PCA model of the training rows | a `Pipeline` starting with [`PCAImputer`](MISSING_DATA.md#choose-how-to-fill-calibration-gaps) |

### Missing variables in new samples (PCA, PLS, PLS-DA)

A fitted `PCA` or `PLS` can score a new sample with some variables missing
(`NaN`) without imputing them first. `transform`, `transformLatent` and
`diagnostics` of `PCA`, and `predict`, `predictAllComponents`, `transform`
and `diagnostics` of `PLS` (and `PLSDA`'s `predict`, `predictProba`,
`decisionFunction`, `transform`, `diagnostics`) take `MissingX`:

- `"error"` (default): `NaN` is an error, as before
  (`MATLAB:validators:mustBeFinite`).
- `"tsr"`: trimmed score regression (Arteaga & Ferrer 2002), recommended.
  The calibration scores `T = Xc·R` are regressed on the *trimmed* scores
  `T* = Xc*·R*` that the observed variables alone give, and the regression is
  applied to the new sample's trimmed score `t* = x*·R*`:
  `t' = R'S(:,O)R* (R*'S(O,O)R*)⁻¹ R*'x*'`, with `S` the covariance of the
  centred (and scaled) calibration X and `O` the observed variables. For PCA
  (`R = P`) this is the published `Θ P*'P* (P*'S**P*)⁻¹ P*'x*`. For PLS the
  trimmed scores use the rotations `R = XRotations` (`t = x·R`), so with
  every variable observed TSR returns the ordinary PLS scores exactly.
- `"pmp"`: projection to the model plane (Nelson, Taylor & MacGregor 1996),
  the least-squares fit of the observed variables to the loadings,
  `t = x*·P*(P*'P*)⁻¹` (`P = XLoadings` for PLS). Needs nothing beyond the
  loadings. It ignores how the missing variables co-vary with the observed
  ones in the calibration data, so it is less accurate than TSR when many
  variables are missing.

PLS responses are predicted from the estimated scores, `ŷ = t·Q'`;
`predictAllComponents` estimates the scores of each submodel (1..A LVs)
separately. Rows without `NaN` give exactly (bit for bit) the result of
`MissingX="error"`; a row with every variable missing raises
`patworks:missing:AllVariablesMissing`. When the observed variables cannot
determine all A scores (fewer observed variables than components, or
collinear ones) the minimum-norm estimate is used and
`patworks:missing:IllConditioned` is warned. For TSR it is computed from the
trimmed map Z = F(O,:)'·R* itself, as pinv(Z')·R*'x*', never from a
pseudoinverse of the Gram matrix Z'Z, which squares the condition number
and discarded measurable directions (singular-value ratios below about
1e-8). With fewer observed variables than components and both R* and F(O,:)
of full rank |O|, the equivalent F(O,:)'(F(O,:)F(O,:)')⁻¹x*' is solved by
thin QR without forming the product. A weak observed band can then
determine a score; whether it is reliable in noisy data is a separate
question, which the warning flags.

**What TSR stores.** TSR needs the calibration covariance restricted to the
observed variables, `S(O,O)`, for a pattern `O` known only at prediction.
The A loadings and the A-by-A score covariance are not enough: with
`S ≈ PΘP'` TSR collapses algebraically to PMP. So `StoreCovariance=true`
(constructor option of `PCA` and `PLS`, default `false`) keeps
`CovarianceFactor`, a p-by-r matrix `F` with `F·F' = Xc'Xc/(n-1)`, built from
the economy SVD of the centred calibration X and truncated at its numerical
rank, `r ≤ min(n-1, p)`. It is exact and never larger than the calibration
data or the p-by-p covariance (for spectra, n ≪ p: e.g. 40 samples × 576
variables store 576 × 39 numbers instead of 576²). PCA with the full or
eigen solver gets it from its own decomposition at no extra cost; PLS and
randomized PCA compute one extra SVD at fit time, which is why it is off by
default. `MissingX="tsr"` on a model fitted without it raises
`patworks:missing:CovarianceNotStored` (only when a row actually has gaps).

**Q and T² for rows with gaps.** `diagnostics` sums `QResiduals` over the
observed variables only, so Q of an incomplete row is smaller than it would
be for the complete row and is not directly comparable with a Q limit set
on complete rows; T² (`HotellingT2` of `PCA.diagnostics`) uses the
estimated scores. `Reconstruction` fills the missing variables from the
model (a model-based imputation); `PCA.diagnostics` leaves `Residuals`
`NaN` there.

`MissingX` is an option of the model methods. A `Pipeline` passes `NaN`
only when its first step accepts it: a `FittedImputer`, a `PCAImputer`, or
a model fitted with `MissingX="em"` (whose methods then default to `"tsr"`, see below). A
leading `FeatureSchema` checks identities only and passes `NaN` to the step
after it, so `{FeatureSchema, FittedImputer, ...}` accepts gaps too.

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
model = fit(patworks.regression.PLS(NumComponents=4, StoreCovariance=true), cal);
test = d.role("test");
X = test.X;
X(1:3, 100:140) = NaN;                 % a detector gap in three spectra
yTsr = predict(model, X, MissingX="tsr");
yPmp = predict(model, X, MissingX="pmp");
```

### Gaps in the calibration data (EM imputation)

`PCA`, `PLS` and `PLSDA` take the constructor option `MissingX="error"`
(default, unchanged: `NaN` in the calibration X raises
`MATLAB:validators:mustBeFinite`) or `"em"`. Like `MissingY`, it is a
property of the model, so it travels with the template into
`crossValidate` and `Pipeline`. The constructor option `MissingX` (how to
*fit*: `"error"` or `"em"`) is distinct from the method option `MissingX`
(how to *project* a new row: `"error"`, `"tsr"`, `"pmp"`).

With `MissingX="em"` the gaps are imputed by the model itself (iterative
or EM imputation; Walczak & Massart 2001; background: Grung & Manne 1998,
Nelson et al. 1996):

1. each gap starts at the mean of its column (observed values only);
2. a model with `NumComponents` components is fitted to the completed data,
   re-estimating the centring (and scaling, `PLS(Scale=true)`) every time;
3. the gaps are replaced by the model's reconstruction of X: `T·P' + mean`
   for PCA, the PLS X model `T·P'` (unscaled, plus the mean) for PLS;
4. steps 2–3 repeat until the imputed values change by less than
   `Tolerance` (default `1e-8`, relative: `‖x_k − x_(k−1)‖ / ‖x_k‖`) or
   `MaxIterations` (default `500`) is reached, which sets `Converged=false`
   and warns `patworks:missing:NotConverged`.

**Non-convergence.** The warning states the last relative update and the
largest imputed magnitude next to the largest observed magnitude of the
variables with gaps (`MaxAbsImputed`, `MaxAbsObserved`). Do not treat a
higher `MaxIterations` or a looser `Tolerance` as the remedy. Unlike the
orthogonal PCA reconstruction, the PLS X reconstruction can amplify
changes, and the imputation can drift away from the data: on a noisy test
fixture one PLS fold imputed values up to 103 after 500 iterations and 184
after 5,000, where no true value exceeded 29.3, while PCA converged on every
fold within 83 iterations. Check `ImputedValues`, use fewer components, or
fill the gaps in a separate step (`FittedImputer`). `crossValidate` records
convergence per fold (`EMConverged`, `EMConvergence`), and model selection
(`gridSearch`, `randomSearch`) counts a candidate with a non-converged fold
as failed (`patworks:modelSelection:EMNotConverged`; see
[MODEL_SELECTION.md](MODEL_SELECTION.md#missing-predictor-values-and-em-convergence)).

The stored model (scores, loadings, coefficients, explained variance) is
the fit to the last completed matrix, also when the imputation stopped at
`MaxIterations` with the warning: plain `fit` and `crossValidate` keep such
a fit. Check `Converged` (or `TerminationReason`) in every training fold,
and `MaxAbsImputed` against `MaxAbsObserved` and `ImputedValues` against
the observed channel ranges, then compare another strategy on the same
splits.

Even at the correct rank, the observed entries must contain enough
information to recover the gaps. Validate reconstruction on hidden
measurements and evaluate the prediction error separately. PLS uses Y
while reconstructing X. Supply complete responses or use `MissingY="omit"`
to drop incomplete response rows first.

| Stored after fit | Meaning |
| --- | --- |
| `NumIterations`, `TerminationReason` | imputation iterations and why they stopped: `"relative-change"`, `"maximum-iterations"`, or `"complete-data"` (no `NaN`; also for `MissingX="error"`) |
| `Converged` | `false` when unfitted or when the imputation stopped at `MaxIterations`, else `true` (derived from `TerminationReason`, so also right for saved models) |
| `LastRelativeChange` | relative update of the imputed values in the last iteration (`0` when nothing was imputed; `NaN` for a model saved by PATworks 1.1.0 or earlier that imputed gaps) |
| `MaxAbsImputed`, `MaxAbsObserved` | largest absolute imputed value (from `ImputedValues`), and largest absolute observed value of the variables with gaps (`0` when nothing was imputed; `MaxAbsObserved` is `NaN` for a 1.1.0 model that imputed gaps) |
| `NumMissing`, `MissingFraction` | count and share of `NaN` entries in the calibration X |
| `MissingIndices`, `ImputedValues` | linear indices of those entries (in the X given to `fit`) and their imputed values, so `X(m.MissingIndices) = m.ImputedValues` rebuilds the completed calibration data |
| `CovarianceFactor` | factor of the covariance of the completed calibration X, always kept with `MissingX="em"` |

Only the imputed entries are kept, not the completed n-by-p matrix (it
costs one value per gap instead of a copy of the data).

**Rules.** Data without `NaN` give exactly (bit for bit) the
`MissingX="error"` model, apart from the stored `CovarianceFactor`. A
variable missing in every sample raises `patworks:missing:AllSamplesMissing`
and a sample with every variable missing
`patworks:missing:AllVariablesMissing`; remove them first. With
`min(n−1, p)` or more components (PCA's default `NumComponents=[]`, all
components) the model reproduces the mean-filled data and cannot impute:
`patworks:missing:TooManyComponents`.

**Prediction and diagnostics.** A model fitted with `MissingX="em"` keeps
the covariance factor of the completed data, and its `predict`,
`transform`, `diagnostics`, ... default to `MissingX="tsr"` for input that
contains `NaN` (input without `NaN` takes the ordinary path). So gapped
test rows are projected by trimmed score regression without further
options; pass `MissingX="pmp"` or `"error"` to override. In particular,
`diagnostics` of the calibration data re-estimates the scores of the rows
with gaps by TSR (close to, but not the same as, their `XScores` from the
completed data) and sums `QResiduals` over their observed variables only,
as for new samples; Hotelling T² uses those scores. Rows without gaps get
the ordinary Q and T² of the completed-data model.

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
X = cal.X;
X(2:6, 200:230) = NaN;                       % gaps in five calibration spectra
model = fit(patworks.regression.PLS(NumComponents=4, MissingX="em"), X, cal.Y);
fprintf("%d iterations (%s), %.1f%% missing\n", model.NumIterations, ...
    model.TerminationReason, 100 * model.MissingFraction);
yhat = predict(model, X);                    % gapped rows by TSR
```

`PLSDA(MissingX="em")` fits the indicator PLS model in the same way; the
class centroids are the mean scores of the completed data.

**Cross-validation.** `crossValidate` accepts `NaN` in X when the template
fits with missing values: `PLS`/`PLSDA` with `MissingX="em"`, or a
`Pipeline` whose first step is such a model, a `FittedImputer` or a
`PCAImputer`. Each
training fold runs its own imputation; the held-out rows are never used
for it and are predicted by TSR from the fold's model. Each fold's
convergence is in `cv.EMConverged` and `cv.EMConvergence`. See
[`VALIDATION.md`](VALIDATION.md#missing-predictor-values).

**Multiway arrays.** `PARAFAC(MissingX="em")` and `Tucker(MissingX="em")`
impute inside the alternating least squares (Tomasi & Bro 2005, single
imputation): every iteration fits the completed array (one ALS sweep for
PARAFAC; an HOSVD, or one HOOI sweep with `Algorithm="hooi"`, for Tucker)
and replaces the missing cells by the model. Cells start at the mean of
their variable over the samples; a variable missing in every sample (for
example a scatter region cut out of every EEM) starts at the mean of all
observed cells and is still estimated, because the multilinear model ties it
to the other cells. `ObjectiveHistory` and the convergence test use the
observed cells only; `MaxIterations` and `Tolerance` are the usual options
(imputation converges more slowly than complete-data ALS, so raise
`MaxIterations`). The models store the same `NumMissing`,
`MissingFraction`, `MissingIndices` and `ImputedValues`; `transform` of new
samples still needs complete data. `NPLS` and `MultiwayPCA` do not fit
with missing values.

### Samples without a reference value (missing responses)

`PLS(MissingY="omit")` drops every calibration row with a `NaN` in any
response before fitting (for several responses: a row is dropped if any of
its responses is missing) and records how many in `NumOmittedRows`. The
default `MissingY="error"` keeps the earlier behaviour: `NaN` responses
raise `MATLAB:validators:mustBeFinite`. This makes unassayed samples, such
as the `unassayed` role of the barley and straw studies, usable as they are:
`fit(patworks.regression.PLS(MissingY="omit"), d)`.

`crossValidate` accepts `NaN` responses with such a model (or a `Pipeline`
ending in one): the rows are left out of every training fit and every score
(fold and pooled), but still get an out-of-fold prediction from their
spectra (`OutOfFoldPredictions`, `PooledPredictions`; `PooledTruth` keeps
the `NaN`). In a `Pipeline` only the PLS step drops the rows; earlier steps
are fitted on all rows (they learn from X only). Other models and searches
still require finite responses.

## Details

**Common behaviour.**
- Inputs are dense, finite, real numeric matrices (or `SpectralData`), samples
  in rows. Fitting a fitted model starts a new calibration. Fitted models save
  and load as ordinary MATLAB values.
- `NJobs` (where offered): `"auto"` (default) starts or reuses a pool for
  independent work and falls back to serial without Parallel Computing
  Toolbox; `1` or `[]` is serial; an explicit count requires the toolbox.
  Parallel work is split only where tasks are independent (CLS coefficient
  chunks, MCR starts, SIMCA classes, SVM class pairs, embedding blocks); calls
  inside a worker stay serial. See [Parallel execution](PARALLEL_EXECUTION.md).
- Random starts (MCR, robust models, UMAP, t-SNE, randomized PCA, N-PLS for
  four-way data, MatlabEstimator with `Seed`, default 2300) use a private
  stream and leave the caller's random state unchanged.

**CLS.** The nonnegative solves use an active-set method (Lawson and Hanson;
Bro and De Jong 1997), not truncation of an unconstrained solution.
`Tolerance` and `MaxIterations` control it; non-convergence is an error. With
`PureSpectra`, negative spectra are rejected under `snnls`/`nnls`. Stepwise
modes add a library spectrum when the residual reduction passes an F test at
`StepwiseConfidence` (default 0.95), keeping at least one residual degree of
freedom; under nonnegativity the F test is a stopping heuristic, not a
detection p-value. `details.SelectedComponents` lists the kept spectra. CLS
does not force concentrations to sum to one (use `"iot"` or MCR `Closure`).
`score` reports R² averaged over components.

**MCR.** `InitialSpectra` is K-by-P; `KnownSpectra` fixes entries (NaN =
free). `ConcentrationNonnegative` and `SpectrumNonnegative` take one logical
or one per component (default `true`). `Closure=true` imposes
`sum(C,2) = ClosureTotal` (default 1) inside the least-squares step, over all
components. `NumStarts` compares seeded starts; `ObjectiveHistory`,
`Converged`, `TerminationReason`, `StartObjectives` and `SelectedStart` report
the fit. Stopping uses the objective normalized by the training sum of
squares, so small physical units do not stop it early. An increasing update
is rejected. Convergence is local, not a global optimum.

**IOT and NAS.** In the Rish et al. study (raw spectra, all 1001
wavelengths, the study's partitions), RMSEP on high-loading test scans was
4.74 percentage points for direct IOT, 2.36 for indirect IOT and 2.27 for
one-component PLS; at low loading 3.65, 4.16 and 1.47. NAS projects the mean
reference onto the complement of the uncentred background's SVD subspace to
get the net vector `v`; the regression vector is `b = v'/(v*v')` and each
signal is `X*b`. The blank error is `sqrt(mean((evaluationBlanks*b).^2))`, so
it includes blank offset and scatter. `NumBackgroundComponents` fixes the
background rank (default: all resolved directions). `ReferenceNetFraction`
is the fraction of the reference norm left after projection. A zero blank RMS
gives NaN; a reference indistinguishable from the background is an error.
Turning one signal-to-error value into a detection limit needs a response
model and its own data.

**HuberPLS.** Each fit uses weighted centring (and weighted SDs with
`Scale=true`). A sample's weight is 1 when |residual| is below the cutoff and
cutoff/|residual| otherwise; the cutoff is `TuningConstant` (default 1.345)
times the residual MAD/0.67448975 (with a fallback for a zero MAD).
`TrainingWeights`, `ResidualScale`, `NumIterations`, `WeightChange` and
`Converged` describe the fit; at the iteration limit the last model is kept
with `TerminationReason="iteration-limit"`.

**RobustPCA (ROBPCA).** The data are first reduced to their row space (rank
r). If `UseMCD=true`, r ≤ 20 and r < n/5, reweighted FAST-MCD gives the centre
and loadings directly; otherwise projection pursuit over directions through
pairs of samples finds the h least outlying rows, the orthogonal-distance
cutoff (97.5 %, Wilson–Hilferty) refines the subspace and FAST-MCD of the
scores gives the final estimate. `h = max(floor(Alpha*n), floor((n+k+1)/2))`.
Loadings are orthonormal.

*Rank of the row space.* r counts the singular values σ of the centred data
above max(n,p)·eps(σ₁). On a constant baseline the rounding of the stored
entries is of size eps(baseline), not eps of the centred spread, so exact
rank-k spectra on an offset gained spurious dimensions, and FAST-MCD
standardised their rounding scatter: score distances and flags changed with
the baseline (in an external review, offset 10 on 40 spectra of 50
variables varying by 0.01 moved score distances by up to 1.19 and flipped
two rows). With `Alpha < 1`, `UseMCD=true`, k ≤ 20
and k < n/5, r is therefore lowered to k (= `NumComponents`, reported in
`Rank`) when the data are of rank k up to the rounding of their entries:
σₖ above and σₖ₊₁ at most the bound ‖l‖, l_j = 8·√n·eps(max|X(:,j)|), and
the discarded part of every centred column j at most
max(l_j, max(n,p)·eps(σ₁)). The check is per column, so a weak genuine band
(e.g. a 1e-7 contrast) beside a large unrelated channel (a 1e10 constant)
is kept. When the old rank was above 20 or at least n/5, lowering it to k
also changes the route from projection pursuit to FAST-MCD
(`Metadata.Route`), and with it h, `NumDirections` and the refined subset.
`RobustPLS` uses ROBPCA on [X Y] with k = max(A, min(jointRank, max(A+q,
10), floor(n/2))), jointRank counted by the max(n,p)·eps(σ₁) rule, so its
fit changes only when jointRank > max(A+q, 10) or jointRank > floor(n/2)
and [X Y] is of rank k up to rounding (for example [X Y] of genuine rank 10
on an offset, n = 60, A = 9, q = 1). The robust fit is equivariant under
rotation of the variables, but this rank decision is not: rounding happens
per stored column, so it is made in the variables' own coordinates, and a
rotated copy of data at the rounding bound can get another rank. A
baseline that varies across wavelengths and crosses zero (columns of very
different magnitude) puts the decision close to the bound. Limitations:
the reduction only applies at rank exactly k (data of genuine rank above k
on an offset keep the extra rounding dimensions); and subtracting a reference spectrum (for
example the first row) *after* the data were stored on a large offset
leaves rounding of size eps(offset) in entries that are now small, which
the per-column bound (sized from the new, small entries) treats as signal.
In that anchored case flags still change with the offset under both rules
(an external review found 11 changed flags in 5 of 21 anchored fits, three
seeds and offsets 0 to 100: at offset 10 through score distances moved by
up to 0.44, at offset 100 through a small nonzero orthogonal cutoff).
Subtract a baseline before the data lose precision rather than after, and
treat near-rank, mixed-scale spectra with care.

**RobustPLS (RSIMPLS).** ROBPCA on `[X, Y]` with `RobustComponents`
components (default `min(rank, max(NumComponents+q, 10), floor(n/2))`) gives
the robust covariance blocks; SIMPLS builds the directions from them; Y is
regressed on the scores by reweighted MCD regression. If the robust
predictive covariance is exhausted early, the shorter model is kept with
`TerminationReason="predictive-covariance-exhausted"` and
`NumComponentsFitted` < `NumComponents`. Prediction is
`(X - XMean)*Coef' + YMean`; `YMean` is the fitted value at `XMean`, not the
response mean. `ResidualCovariance` is the covariance of the kept residuals
divided by (kept rows − A − 1); with `Alpha < 1` it is multiplied by the
consistency factor of the 0.975 trimming (Rousseeuw et al. 2004), so about
1 − `Confidence` of clean samples exceed `ResponseCutoff`.

**Robust diagnostics.** `diagnostics` returns score and orthogonal distances
(and, for PLS with Y, response residual distances) with `InlierMask`.
`Confidence` (default 0.975) sets the diagnostic cutoffs only; the internal
reweighting always uses 0.975. Orthogonal cutoffs use a robust normal
approximation of distance^(2/3). For RobustPLS and RobustPCA an orthogonal
distance (OD) at most its row's rounding level counts as 0 for the cutoff,
the fitted `InlierMask` and the `InlierMask` of `diagnostics`, which
reports the unrounded OD.

*Which OD.* When the rows that define the model's subspace and centre have
rank exactly `NumComponentsFitted` (A), `OrthogonalSpan` holds their span:
an orthonormal basis B with its singular values. The defining rows are all
rows for `Alpha=1`; for RobustPCA the MCD reweighted rows (the raw
h-subset when FAST-MCD keeps its raw estimate) or the ROBPCA refined
subset; for RobustPLS those of the joint ROBPCA. The span is used only when
the model agrees with it: its loadings' span (RobustPLS: of S_xx·R) within
τ = 64·eps·(p·‖S‖/λ_A + √(Np)·M/σ_A) of B, and its centre off the span by
at most the rounding of a mean plus τ times its shift along it. Here S is
the scatter matrix the loadings came from (the joint [X Y] scatter for
RobustPLS), λ_A = σ_A²/(N − 1) and M the largest entry of all the data
used; the terms are the Davis–Kahan and Wedin bounds for the rounding of
that scatter and of the data. Otherwise the model's own OD is used. The model's
projector (P·P' for RobustPCA, R·P' for RobustPLS) is then the identity on
span(B) in exact arithmetic, so the model's OD equals the distance to that
affine span, and that is what is reported: ‖d − (dB)B'‖ with d = x − x̄. The
centre x̄ (`Mean`, `XMean`) is put on the span, a change at rounding level
that removes the rounding of a mean over every row, gross outliers
included. Numerically the model's own projector can miss the span by
eps·cond² in a weak direction (eigenvectors, SIMPLS weights); that error is
not part of the reported OD, and a row off the span keeps its full
distance. Without `OrthogonalSpan` (data of rank above A) the OD is the
model's ‖d − dRP'‖ (the norm of `Residuals`).

*Rounding level.* With `OrthogonalSpan` it is
64·eps·(√p·m + s·Σⱼ|cⱼ|/σⱼ), with m the largest absolute entry of the row,
of d, of x̄ and of the defining rows; c = dB the row's coordinates; σ the
singular values of the defining rows; and s = σ₁ + √(Np)·max|x| the size of
the backward error of their centring and SVD (N rows), which tilts basis
vector j by about s·eps/σⱼ. Without it, the level is
64·√p·eps(m)·(1 + ‖RP'‖₂). Models saved by 1.0.0 have no span and add
2·`OrthogonalRoundingLevel`·‖d‖. The rank test for the span counts
singular values above max(max(N,p)·eps(σ₁), 8·√(Np)·eps(max|x|)), around
a corrected two-pass mean m + mean(X − m), whose rounding does not grow
with N whatever MATLAB's summation order: the second term is the rounding
of the entries, of the centring and of that mean (at most 2.5·√(Np)·eps),
so offset spectra are not given extra rank, while a genuine direction with
coefficients of 1e-10 of the largest entry still counts. On data of rank A the cutoff is 0 and every row in the span is
an orthogonal inlier. `OrthogonalRoundingLevel` is ‖B' − B'RP'‖₂, the
model's projector error on the span, reported for information. ROBPCA's
projection-pursuit refinement takes its initial subspace from the singular
vectors of the centred initial subset and counts orthogonal distances the
same way, with rounding levels sized from the original rows.
`RobustSubsetSize` reports the actual h.
Errors: `patworks:robust:TooManyComponents` (above rank, or above
floor(n/2) for `Alpha<1`), `ZeroRank`, `DegenerateSubset`, `TooFewInliers`,
`NoPredictiveCovariance`. FAST-MCD uses `NumTrials` random subsets, two
concentration steps each, and for more than 1500 rows a 1500-row first stage
(a simplified form of the published nested scheme); the Croux–Haesbroeck
consistency factor is applied. Results are not bitwise comparable with other
implementations.

**PARAFAC.** Alternating least squares on the tensor as measured
(`Center=false`, default, so the profiles read as spectra); `Center=true`, the
default up to 0.18, first subtracts one mean per non-sample coordinate.
Tucker, N-PLS and MultiwayPCA centre by default: they model variation about
the mean sample, like PCA and PLS, and centring across the sample mode is the
standard preprocessing for them (Bro 1996; Bro & Smilde 2003, J. Chemometrics
17, 16–33). PARAFAC differs because it is used to resolve pure profiles,
which centring mixes. Non-sample factor columns are
normalized and the scale goes into the scores; signs and order of components
are not identified, so compare reconstructions or aligned factors.
`Initialization="svd"` (default, deterministic) or `"random"` with `Seed`.
`ObjectiveHistory`, `NumIterations`, `Converged` (relative objective change)
and `TerminationReason` describe the fit; CP is nonconvex, so none proves a
global optimum. Overcomplete and constrained (nonnegative) CP are not
supported. `transform` returns one score row per new sample;
`inverseTransform` and `reconstruct(Xnew)` rebuild tensors.

**Tucker.** HOSVD truncates each mode unfolding's singular vectors; HOOI
refines them iteratively. New samples are scored by least squares against the
fixed core-times-factor patterns, so `TrainingScores` (that projection) can
differ from the HOSVD sample factor `Factors{SampleMode}`: `reconstruct()`
returns the core/factor decomposition, `reconstruct(Xcal)` the projection.
HOSVD reports `NumIterations=0` and `TerminationReason="hosvd-completed"`.

**N-PLS.** For each component the weight is the best rank-one approximation
of the covariance tensor `X'*u` (for three-way X the leading singular-vector
pair; for four-way and more, alternating least squares from an HOSVD start
and one seeded random start). X is not deflated: scores are `t = X*w` on the
centred X, and Y is regressed on all scores so far. `Core` is the
least-squares Tucker core for the fixed scores and weights (Bro, Smilde and de
Jong 2001). With one feature mode of length one N-PLS equals PLS1. Results
need not match N-PLS programs that deflate X. Extraction stops early on
`"response-residual-tolerance"`, `"no-predictive-covariance"` or
`"dependent-scores"`; `MaxBytes` (default 512 MiB) guards the estimated
working memory.

**MultiwayPCA.** Mean-centred unfolding PCA: non-sample dimensions keep their
order when unfolded, and `diagnostics` returns per-sample Q, T² and the folded
reconstruction. It is not PARAFAC, Tucker or a partial-batch predictor.

**MLPCA.** Minimizes `sum(((X - T*P')./StandardDeviations).^2, 'all')` for
the independent-error case (Wentzell et al. 1997), alternating weighted
least-squares row and column projections solved by thin QR until the relative
objective decrease is below `Tolerance` (default 1e-10; `MaxIterations` 1000).
Every standard deviation must be finite and positive and new rows need their
own. Equal uncertainties return the uncentred SVD at once
(`TerminationReason="uniform-uncertainty-SVD"`). `NumComponents` must be below
both matrix dimensions. Missing values, zero errors, correlated errors and
mean estimation are not supported. Heterogeneous fits are local.
`ExitFlag=0` means converged.

**SPORT.** Each later view is regressed on the earlier training scores; for a
new spectrum its earlier scores and that regression give its residual block.
`contribution` columns are in response units.

**ConsistencyRegressor.** `fitPaired(model, X1, X2, y)` takes two views of
the same specimens, row by row, and `y` with NaN for the unassayed rows.
`Method="paired"` (default) solves one ridge problem with a penalty on the
disagreement of the two views' predictions (co-regularisation), so one set of
`Coefficients` and `Intercept` predicts both views and `ViewOffset` is 0.
`Method="teacher"` refits on pseudo-labels, the first view's predictions
of the unassayed pairs, and fits a constant offset c of the second view
with the same ridge penalty: `Coefficients` and `Intercept` predict
first-view spectra, and second-view spectra are predicted by
`predict(model, X2) + model.ViewOffset`. Other properties after fit:
`Center`, `LabeledCount`, `PairCount`, `PseudoLabelCounts` (accepted
pseudo-labels per round) and `SyntheticCountUsed`.

**PLS-DA, SIMCA and SVM-DA.**
- SIMCA's `NumComponents` is capped at rank, class size − 2 and variables − 1
  (`NumComponentsFitted`). `Scale=true` scales within each class. Q limits use
  Jackson–Mudholkar, T² a finite-sample F limit; `Rule="combined"` accepts a
  reduced Euclidean distance up to √2. Nominal confidence relies on
  distributional assumptions. `score` counts strict rejections as errors.
- SVM-DA solves C-SVM by sequential minimal optimization, one-versus-one for
  several classes. `Scale=true` (default for SVM-DA) uses training means and sample
  SDs; the RBF kernel is `exp(-d^2/(2*s^2))`. `KernelScale="auto"` (default)
  sets `s` to the median Euclidean distance between pairs of training rows
  (standardized when `Scale=true`; at most 500 rows,
  `round(linspace(1,n,500))`) divided by √2, stored in `FittedKernelScale`;
  a number sets `s` directly (the default up to 0.18 was 1). Check `Converged` and
  each pair's `Convergence`; `CacheSizeMB` (default 128) bounds the kernel
  cache. Exact ties go to the first sorted class.

**UMAP and t-SNE.** UMAP uses exact Euclidean neighbours (order N²P work,
bounded by `BlockSize` and `MaxMemoryMB`), so it suits moderate sample counts;
`NumNeighbors` must be below the number of training rows. New-sample
transforms are independent of batch order; the training matrix returns its
stored embedding. t-SNE is exact (order N² memory and work per iteration, no
Barnes–Hut); `Perplexity` must be below the number of rows; `KLDivergence` is
the ordinary KL divergence; `transform` accepts only the training matrix.

**PCA scores.** `XScores`, `transformLatent` and Hotelling T² always use raw
component units, also when `Whiten=true`; zero-variance components are
clipped at machine epsilon when whitened. Randomized PCA needs an integer
count.

**MatlabEstimator.** Regression takes one response. Classification accepts
numeric, logical, string, cell-string or categorical labels, encodes only the
classes seen in training (at least two; order in `Classes`) and returns the
original type. MATLAB's own CV, holdout, hyperparameter optimization, row
weights, `ClassNames` and parallel options are rejected in `ModelOptions`:
use PATworks splits and search. Each fit sets `Seed` and restores the
caller's random state; models can differ across MATLAB releases. Scores are
MATLAB's, not calibrated probabilities. PATworks latent-variable inspectors
do not apply.

**ColumnTransformer and FeatureUnion.** Output variable names are prefixed
`branch__name` (`PrefixFeatureNames=false` turns it off) and metadata holds
`BranchSlices`. Metadata `XAxis`, `FeatureNames`, `XSource` and `XExternal`
are sliced per branch; `Metadata.Branches.NAME` overrides a branch's
metadata. A physical axis is kept only if every branch keeps a compatible
one. There is no general inverse transform. Cross-validation refuses
composites holding fitted branches.

**Imputation.** Observed entries are unchanged; Inf is an error, not missing.
A variable that is missing in all calibration rows is an error unless
`AllMissing="constant"` uses `FillValue`.

**Column min–max scaling.** `preprocessing.MinMaxScaler(FeatureRange=[0 1])`
learns per-column minima and maxima on the calibration rows (unlike the
row-wise `RangeNormalizer`). New values can fall outside the range;
`Clip=true` bounds them, which `inverseTransform` cannot undo. Constant
columns use a divisor of 1.

**Q and T² contributions.** `patworks.diagnostics.modelContributions(model,
X)` returns signed per-variable amplitudes (`QAmplitude`, `T2Amplitude`),
their squares (`QContributions`, `T2Contributions`), the row totals
`QResiduals` and `HotellingT2`, and the scores, after applying any fitted
preprocessing. Q is in model-input units; T² uses PCA sample variances and
PLS population score variances. Score amplitudes are spread over variables
with orthonormalized loadings, which preserves the squared norm for PLS too;
this is a convention, not a unique causal attribution. See
[Diagnostics](DIAGNOSTICS.md).

## References

- Wold, S. and Sjöström, M. (1977). SIMCA: a method for analyzing chemical
  data in terms of similarity and analogy. In *Chemometrics: Theory and
  Application*, ACS Symposium Series 52, 243–282.
  [doi:10.1021/bk-1977-0052.ch012](https://doi.org/10.1021/bk-1977-0052.ch012)
- Jackson, J. E. and Mudholkar, G. S. (1979). Control procedures for residuals
  associated with principal component analysis. *Technometrics*, 21(3),
  341–349. [doi:10.1080/00401706.1979.10489779](https://doi.org/10.1080/00401706.1979.10489779)
- Lawson, C. L. and Hanson, R. J. (1995). *Solving Least Squares Problems*.
  SIAM. [doi:10.1137/1.9781611971217](https://epubs.siam.org/doi/book/10.1137/1.9781611971217)
- Bro, R. and De Jong, S. (1997). A fast non-negativity-constrained least
  squares algorithm. *Journal of Chemometrics*, 11(5), 393–401.
  [doi:10.1002/(SICI)1099-128X(199709/10)11:5<393::AID-CEM483>3.0.CO;2-L](https://doi.org/10.1002/(SICI)1099-128X(199709/10)11:5%3C393::AID-CEM483%3E3.0.CO;2-L)
- Eigenvector Research, public documentation of
  [CLS](https://www.software.eigenvector.com/docarchive/v67/cls.html) and
  [stepwise CLS](https://www.software.eigenvector.com/docarchive/v78/stepwise_regrcls.html)
  (algorithm names and the target-selection interface).
- Tauler, R. (1995). Multivariate curve resolution applied to second order
  data. *Chemometrics and Intelligent Laboratory Systems*, 30, 133–146.
  [doi:10.1016/0169-7439(95)00047-X](https://doi.org/10.1016/0169-7439(95)00047-X)
- Golub, G. H. and Reinsch, C. (1970). Singular value decomposition and least
  squares solutions. *Numerische Mathematik*, 14, 403–420.
  [doi:10.1007/BF02163027](https://doi.org/10.1007/BF02163027)
- Jolliffe, I. T. (1982). A note on the use of principal components in
  regression. *Applied Statistics*, 31(3), 300–303.
  [doi:10.2307/2348005](https://doi.org/10.2307/2348005)
- de Jong, S. (1993). SIMPLS: an alternative approach to partial least squares
  regression. *Chemometrics and Intelligent Laboratory Systems*, 18, 251–263.
- Nelson, P. R. C., Taylor, P. A. and MacGregor, J. F. (1996). Missing data
  methods in PCA and PLS: score calculations with incomplete observations.
  *Chemometrics and Intelligent Laboratory Systems*, 35, 45–65.
  [doi:10.1016/S0169-7439(96)00007-X](https://doi.org/10.1016/S0169-7439(96)00007-X)
- Arteaga, F. and Ferrer, A. (2002). Dealing with missing data in MSPC:
  several methods, different interpretations, some examples. *Journal of
  Chemometrics*, 16, 408–418. [doi:10.1002/cem.750](https://doi.org/10.1002/cem.750)
- Grung, B. and Manne, R. (1998). Missing values in principal component
  analysis. *Chemometrics and Intelligent Laboratory Systems*, 42, 125–139.
- Walczak, B. and Massart, D. L. (2001). Dealing with missing data: Part I.
  *Chemometrics and Intelligent Laboratory Systems*, 58, 15–27.
- Tomasi, G. and Bro, R. (2005). PARAFAC and missing values. *Chemometrics
  and Intelligent Laboratory Systems*, 75, 163–180.
- Platt, J. (1998). Sequential minimal optimization: a fast algorithm for
  training support vector machines. Microsoft Research Technical Report
  MSR-TR-98-14. [PDF](https://www.microsoft.com/en-us/research/wp-content/uploads/1998/04/sequential-minimal-optimization.pdf)
- Fan, R.-E., Chen, P.-H. and Lin, C.-J. (2005). Working set selection using
  second order information for training support vector machines. *Journal of
  Machine Learning Research*, 6, 1889–1918.
  [jmlr.org](https://www.jmlr.org/papers/v6/fan05a.html)
- Chang, C.-C. and Lin, C.-J. (2011). LIBSVM: a library for support vector
  machines. *ACM Transactions on Intelligent Systems and Technology*, 2(3),
  27. [doi:10.1145/1961189.1961199](https://doi.org/10.1145/1961189.1961199)
- Schölkopf, B., Smola, A. J., Williamson, R. C. and Bartlett, P. L. (2000).
  New support vector algorithms. *Neural Computation*, 12(5), 1207–1245.
  [doi:10.1162/089976600300015565](https://doi.org/10.1162/089976600300015565)
- Schölkopf, B., Platt, J. C., Shawe-Taylor, J., Smola, A. J. and
  Williamson, R. C. (2001). Estimating the support of a high-dimensional
  distribution. *Neural Computation*, 13(7), 1443–1471.
  [doi:10.1162/089976601750264965](https://doi.org/10.1162/089976601750264965)
- Tax, D. M. J. and Duin, R. P. W. (2004). Support vector data description.
  *Machine Learning*, 54, 45–66.
  [doi:10.1023/B:MACH.0000008084.60811.49](https://doi.org/10.1023/B:MACH.0000008084.60811.49)
- Platt, J. C. (1999). Probabilistic outputs for support vector machines and
  comparisons to regularized likelihood methods. In *Advances in Large Margin
  Classifiers*, MIT Press, 61–74.
- Lin, H.-T., Lin, C.-J. and Weng, R. C. (2007). A note on Platt's
  probabilistic outputs for support vector machines. *Machine Learning*, 68,
  267–276. [doi:10.1007/s10994-007-5018-6](https://doi.org/10.1007/s10994-007-5018-6)
- Wu, T.-F., Lin, C.-J. and Weng, R. C. (2004). Probability estimates for
  multi-class classification by pairwise coupling. *Journal of Machine
  Learning Research*, 5, 975–1005.
  [jmlr.org](https://www.jmlr.org/papers/v5/wu04a.html)
- Smola, A. J. and Schölkopf, B. (2004). A tutorial on support vector
  regression. *Statistics and Computing*, 14, 199–222.
  [doi:10.1023/B:STCO.0000035301.49549.88](https://doi.org/10.1023/B:STCO.0000035301.49549.88)
- Rasmussen, C. E. and Williams, C. K. I. (2006). *Gaussian Processes for
  Machine Learning*. MIT Press. [gaussianprocess.org/gpml](http://gaussianprocess.org/gpml/)
- Liu, D. C. and Nocedal, J. (1989). On the limited memory BFGS method for
  large scale optimization. *Mathematical Programming*, 45, 503–528.
  [doi:10.1007/BF01589116](https://doi.org/10.1007/BF01589116)
- Suykens, J. A. K. and Vandewalle, J. (1999). Least squares support vector
  machine classifiers. *Neural Processing Letters*, 9, 293–300.
  [doi:10.1023/A:1018628609742](https://doi.org/10.1023/A:1018628609742)
- Suykens, J. A. K., Van Gestel, T., De Brabanter, J., De Moor, B. and
  Vandewalle, J. (2002). *Least Squares Support Vector Machines*. World
  Scientific. [doi:10.1142/5089](https://doi.org/10.1142/5089)
- Cawley, G. C. and Talbot, N. L. C. (2004). Fast exact leave-one-out
  cross-validation of sparse least-squares support vector machines. *Neural
  Networks*, 17(10), 1467–1475.
  [doi:10.1016/j.neunet.2004.07.002](https://doi.org/10.1016/j.neunet.2004.07.002)
- McInnes, L., Healy, J. and Melville, J. (2018). UMAP: uniform manifold
  approximation and projection for dimension reduction.
  [arXiv:1802.03426](https://arxiv.org/abs/1802.03426v3); new-sample transform:
  [umap-learn documentation](https://umap-learn.readthedocs.io/en/latest/transform.html).
- van der Maaten, L. and Hinton, G. (2008). Visualizing data using t-SNE.
  *Journal of Machine Learning Research*, 9, 2579–2605.
  [jmlr.org](https://www.jmlr.org/papers/v9/vandermaaten08a.html)
- Huber, P. J. (1964). Robust estimation of a location parameter. *Annals of
  Mathematical Statistics*, 35(1), 73–101.
  [doi:10.1214/aoms/1177703732](https://doi.org/10.1214/aoms/1177703732)
- Hubert, M., Rousseeuw, P. J. and Vanden Branden, K. (2005). ROBPCA: a new
  approach to robust principal component analysis. *Technometrics*, 47(1),
  64–79. [doi:10.1198/004017004000000563](https://doi.org/10.1198/004017004000000563)
- Hubert, M. and Vanden Branden, K. (2003). Robust methods for partial least
  squares regression. *Journal of Chemometrics*, 17, 537–549.
  [doi:10.1002/cem.822](https://doi.org/10.1002/cem.822)
- Rousseeuw, P. J. and Van Driessen, K. (1999). A fast algorithm for the
  minimum covariance determinant estimator. *Technometrics*, 41(3), 212–223.
  [doi:10.1080/00401706.1999.10485670](https://doi.org/10.1080/00401706.1999.10485670)
- Croux, C. and Haesbroeck, G. (1999). Influence function and efficiency of
  the minimum covariance determinant scatter matrix estimator. *Journal of
  Multivariate Analysis*, 71, 161–190.
- Rousseeuw, P. J., Van Aelst, S., Van Driessen, K. and Agulló, J. (2004).
  Robust multivariate regression. *Technometrics*, 46(3), 293–305.
- Hubert, M. and Debruyne, M. (2010). Minimum covariance determinant. *WIREs
  Computational Statistics*, 2, 36–43.
- Roger, J.-M., Biancolillo, A. and Marini, F. (2020). Sequential
  preprocessing through orthogonalization (SPORT) and its application to near
  infrared spectroscopy. *Chemometrics and Intelligent Laboratory Systems*,
  199, 103975. [doi:10.1016/j.chemolab.2020.103975](https://doi.org/10.1016/j.chemolab.2020.103975)
  ([authors' manuscript](https://iris.uniroma1.it/retrieve/5f4db52d-cb30-4c46-b1de-ce487313bf12/Roger_postprint_Sequential%20_2020.pdf))
- Bro, R. (1996). Multiway calibration. Multilinear PLS. *Journal of
  Chemometrics*, 10, 47–61.
  [doi:10.1002/(SICI)1099-128X(199601)10:1<47::AID-CEM400>3.0.CO;2-C](https://doi.org/10.1002/%28SICI%291099-128X%28199601%2910%3A1%3C47%3A%3AAID-CEM400%3E3.0.CO%3B2-C)
- de Jong, S. (1998). Regression coefficients in multilinear PLS. *Journal of
  Chemometrics*, 12, 77–81.
- Bro, R., Smilde, A. K. and de Jong, S. (2001). On the difference between
  low-rank and subspace approximation: improved model for multi-linear PLS
  regression. *Chemometrics and Intelligent Laboratory Systems*, 58, 3–13.
  [doi:10.1016/S0169-7439(01)00134-4](https://doi.org/10.1016/S0169-7439%2801%2900134-4)
- Wentzell, P. D., Andrews, D. T., Hamilton, D. C., Faber, K. and Kowalski,
  B. R. (1997). Maximum likelihood principal component analysis. *Journal of
  Chemometrics*, 11(4), 339–366.
  [publisher PDF](https://analyticalsciencejournals.onlinelibrary.wiley.com/doi/pdf/10.1002/%28SICI%291099-128X%28199707%2911%3A4%3C339%3A%3AAID-CEM476%3E3.0.CO%3B2-L)
- Andrews, D. T. and Wentzell, P. D. (1997). Applications of maximum
  likelihood principal component analysis: incomplete data sets and
  calibration transfer. *Analytica Chimica Acta*, 350, 341–352.
  [author manuscript](https://three-mode.leidenuniv.nl/pdf/a/andrewswentzell1997aca.pdf)
- Rish et al. (2025). *International Journal of Pharmaceutics*, 125419 (direct
  and indirect IOT, sections 2.1–2.2; study and supplementary data).
  [doi:10.1016/j.ijpharm.2025.125419](https://doi.org/10.1016/j.ijpharm.2025.125419)
- Lorber, A., Faber, K. and Kowalski, B. R. (1997). Net analyte signal
  calculation in multivariate calibration. *Analytical Chemistry*, 69(8),
  1620–1626. [doi:10.1021/ac960862b](https://doi.org/10.1021/ac960862b)
- Skibsted, E. T. S. et al. (2004). *Applied Spectroscopy* (the NAS
  signal-to-error indicator).
  [doi:10.1366/000370204322886591](https://doi.org/10.1366/000370204322886591)
- Shi, Z., Hermiller, J. and García Muñoz, S. (2019). *AIChE Journal*
  (extended IOT, a follow-on when mixture residuals track a process
  condition). [doi:10.1002/aic.16417](https://doi.org/10.1002/aic.16417)

- Breiman, L., Friedman, J. H., Olshen, R. A. and Stone, C. J. (1984).
  *Classification and Regression Trees*. Wadsworth.
- Breiman, L. (2001). Random forests. *Machine Learning*, 45, 5–32.
  [doi:10.1023/A:1010933404324](https://doi.org/10.1023/A:1010933404324)
- Friedman, J. H. (2001). Greedy function approximation: a gradient boosting
  machine. *Annals of Statistics*, 29(5), 1189–1232.
  [doi:10.1214/aos/1013203451](https://doi.org/10.1214/aos/1013203451)
- Friedman, J. H. (2002). Stochastic gradient boosting. *Computational
  Statistics & Data Analysis*, 38(4), 367–378.
  [doi:10.1016/S0167-9473(01)00065-2](https://doi.org/10.1016/S0167-9473(01)00065-2)
- Friedman, J. H. (1989). Regularized discriminant analysis. *Journal of the
  American Statistical Association*, 84(405), 165–175.
  [doi:10.1080/01621459.1989.10478752](https://doi.org/10.1080/01621459.1989.10478752)
- Fisher, R. A. (1936). The use of multiple measurements in taxonomic
  problems. *Annals of Eugenics*, 7, 179–188.
- Cover, T. and Hart, P. (1967). Nearest neighbor pattern classification.
  *IEEE Transactions on Information Theory*, 13(1), 21–27.
- Rosipal, R. and Trejo, L. J. (2001). Kernel partial least squares
  regression in reproducing kernel Hilbert space. *Journal of Machine
  Learning Research*, 2, 97–123.
- Schölkopf, B., Smola, A. and Müller, K.-R. (1998). Nonlinear component
  analysis as a kernel eigenvalue problem. *Neural Computation*, 10(5),
  1299–1319. [doi:10.1162/089976698300017467](https://doi.org/10.1162/089976698300017467)
- Næs, T., Isaksson, T. and Kowalski, B. R. (1990). Locally weighted
  regression and scatter correction for near-infrared reflectance data.
  *Analytical Chemistry*, 62(7), 664–673.
- Centner, V. and Massart, D. L. (1998). Optimization in locally weighted
  regression. *Analytical Chemistry*, 70(19), 4206–4211.
- Kim, S., Kano, M., Nakagawa, H. and Hasebe, S. (2011). Estimation of active
  pharmaceutical ingredients content using locally weighted partial least
  squares and statistical wavelength selection. *International Journal of
  Pharmaceutics*, 421(2), 269–274.
- Kim, S., Okajima, R., Kano, M. and Hasebe, S. (2013). Development of
  soft-sensor using locally weighted PLS with adaptive similarity measure.
  *Chemometrics and Intelligent Laboratory Systems*, 124, 43–49.

- Huber, P. J. (1964). Robust estimation of a location parameter. *Annals of
  Mathematical Statistics*, 35(1), 73–101.
- Hinton, G. E. and Salakhutdinov, R. R. (2006). Reducing the dimensionality
  of data with neural networks. *Science*, 313(5786), 504–507.
- Vincent, P., Larochelle, H., Bengio, Y. and Manzagol, P.-A. (2008).
  Extracting and composing robust features with denoising autoencoders.
  *Proceedings of the 25th International Conference on Machine Learning*,
  1096–1103.
- Glorot, X. and Bengio, Y. (2010). Understanding the difficulty of training
  deep feedforward neural networks. *Proceedings of AISTATS*, PMLR 9,
  249–256.
- Srivastava, N., Hinton, G., Krizhevsky, A., Sutskever, I. and
  Salakhutdinov, R. (2014). Dropout: a simple way to prevent neural networks
  from overfitting. *Journal of Machine Learning Research*, 15, 1929–1958.
- He, K., Zhang, X., Ren, S. and Sun, J. (2015). Delving deep into
  rectifiers: surpassing human-level performance on ImageNet classification.
  *Proceedings of ICCV*, 1026–1034.
- Ioffe, S. and Szegedy, C. (2015). Batch normalization: accelerating deep
  network training by reducing internal covariate shift. *Proceedings of
  ICML*, PMLR 37, 448–456.
- Kingma, D. P. and Ba, J. (2015). Adam: a method for stochastic
  optimization. *International Conference on Learning Representations*
  (arXiv:1412.6980).
- Clevert, D.-A., Unterthiner, T. and Hochreiter, S. (2016). Fast and
  accurate deep network learning by exponential linear units (ELUs).
  *International Conference on Learning Representations*.
- Acquarelli, J., van Laarhoven, T., Gerretzen, J., Tran, T. N., Buydens,
  L. M. C. and Marchiori, E. (2017). Convolutional neural networks for
  vibrational spectroscopic data analysis. *Analytica Chimica Acta*, 954,
  22–31.
- Cui, C. and Fearn, T. (2018). Modern practical convolutional neural
  networks for multivariate regression: applications to NIR calibration.
  *Chemometrics and Intelligent Laboratory Systems*, 182, 9–20.
- Loshchilov, I. and Hutter, F. (2019). Decoupled weight decay
  regularization. *International Conference on Learning Representations*.
- Zhang, X., Lin, T., Xu, J., Luo, X. and Ying, Y. (2019). DeepSpectra: an
  end-to-end deep learning approach for quantitative spectral analysis.
  *Analytica Chimica Acta*, 1058, 48–57.
- Hastie, T., Tibshirani, R. and Friedman, J. (2009). *The Elements of
  Statistical Learning*, 2nd edition, section 7.10.2 (the wrong and right way
  to do cross-validation). Springer.
  [doi:10.1007/978-0-387-84858-7](https://doi.org/10.1007/978-0-387-84858-7)

## See also

- [Model selection](MODEL_SELECTION.md): number of components, preprocessing
  search, variable selection.
- [Validation](VALIDATION.md): cross-validation designs and test sets.
- [Diagnostics](DIAGNOSTICS.md): outliers, influence and contributions.
- [Calibration transfer](CALIBRATION_TRANSFER.md): di-PLS and slope/bias correction.
- Learn: [Beer PLS calibration](../examples/learn/beerPLSCalibration.m),
  [Coffee classification](../examples/learn/coffeeClassification.m),
  [Fluorescence landscapes](../examples/learn/fluorescenceMultiwayModels.m),
  [Corn multiblock fusion](../examples/learn/cornMultiblockFusion.m),
  [Tablets neural networks](../examples/learn/tabletsNeuralNetworks.m).
- Demos: `demoNativeModels` (CLS, MCR, MLR, PCR, SIMCA, SVM-DA, UMAP, t-SNE),
  `demoModelExpansion` (GLSW, contributions, imputation, multiway PCA, CLS,
  MCR, SIMCA), `demoMultiwayModels`, `demoBeerSPORT`, `demoMixtureSelectivity`,
  `demoCoffeePLSDA`, `demoEcosystem`, `demoMatlabModels`, `demoNonlinearModels`
  (PLS, LW-PLS, random forest, gradient boosting), `demoKernelMethods` (SVR,
  LS-SVM, GPR, SVM-DA probabilities, one-class SVM), `demoNeuralNetworks`
  (MLP and 1-D CNN against PLS, autoencoder novelty).
