# Domain-invariant PLS for calibration transfer

`patworks.regression.DomainInvariantPLS` fits a single-response transfer model from labeled source spectra and an independent collection of unlabeled target spectra. It implements the covariance-bound DIPALS formulation in Algorithm 1 of Nikzad-Langerodi et al. The original 2018 di-PLS paper introduced the broader approach. [DIPALS algorithm and equations (2020)](https://doi.org/10.1016/j.knosys.2020.106447) · [Original di-PLS study (2018)](https://doi.org/10.1021/acs.analchem.8b00498)

## Three sample roles

Use one set of specimens for source calibration, a second for target adaptation and a third for evaluation on the target instrument. This example uses the bundled Cargill corn study and fixes four components and regularization of one before evaluating moisture predictions. The split uses the original specimen IDs across both instruments. The gallery demo returns all three predictions on each held-out specimen. [Runnable corn transfer example](../examples/demoCornDomainTransfer.m)

```matlab
d = patworks.datasets.loadStudy("corn");
source = 1:40;
adaptation = 41:60;
external = 61:80;
s = d.Blocks.m5;
t = d.Blocks.mp5;
axis = struct('XAxis',d.XAxis,'XAxisUnits',"nm");
template = patworks.regression.DomainInvariantPLS(NumComponents=4,Regularization=1);
f = template.fit(s(source,:),d.y(source),t(adaptation,:),Metadata=axis);
ypred = f.predict(t(external,:),Metadata=axis);
rmsep = patworks.metrics.rmse(d.y(external),ypred);
```

On this split, R2026b gave moisture RMSEP **2.14091** for a four-component unscaled source PLS applied directly to the target. Updating only the center from the target adaptation set (`Regularization=0`) gave **0.26420**. Adding the covariance penalty gave **0.26419**. Target centering accounts for almost the entire gain on these specimens. [Corn study credits](../third_party/PUBLIC_STUDIES_NOTICE.md)

## Fit and interpretation

Fit centers each domain separately. At each component, source covariance with the residual response supplies a PLS direction. Components along which the two residual covariance matrices differ receive a penalty proportional to the absolute eigenvalues of their difference. Both domains are deflated separately. The source response supplies the final slope. `Regularization` is a nonnegative scalar in the units of the fitted problem. Its effective strength changes with the units of predictors or response. On wide spectra the solver works in an orthonormal basis of the joint row space.

`SourceScoreVariance` and `TargetScoreVariance` report the training-domain variances along each successive direction. `NumComponentsFitted` reports how many predictive components were identifiable. `Coef` contains a row vector of slopes in the preprocessed feature coordinates. Prediction defaults to the fitted target mean. Use `Domain="source"` for evaluation on the source instrument.

Supply `Preprocessing=P` to fit one deterministic, row-preserving spectral prefix on source calibration rows. Both target adaptation and prediction use that same fitted prefix. Use preprocessing along the wavelength dimension to retain single-spectrum prediction. If source metadata defines feature names or an axis, the model checks identity at prediction. `Metadata` describes a shared grid by default. A separate `TargetMetadata` lets the fit verify independently supplied target coordinates. Align different instruments to a common physical grid before calibration.

Unlabeled target spectra can reflect both instrument effects and changes in the sampled composition. The target mean and covariance are most interpretable when the adaptation set represents the intended material range. Use independent labeled target specimens for empirical prediction claims. Keep prospective evaluation spectra out of adaptation, including tuning any hyperparameters. The explicit three-input fit keeps the adaptation role visible. Ordinary source-only CV estimates source performance. A transfer evaluation must also specify the target adaptation and evaluation sets within its design.
