# Getting started: from spectra to a validated calibration

This guide takes you from bundled spectra to a cross-validated PLS model, a
single test-set error and the plots that explain it, in about ten minutes. The
one rule that matters most: **anything that learns from data (centering,
scatter correction, variable selection, the number of latent variables) is
fitted inside the calibration folds only, and the test set is used once, at
the end.**

PATworks needs MATLAB R2026b and nothing else; see
[Installation](INSTALLATION.md) for the toolbox installer. From a source
checkout, run `patworks.setup` once per session in the repository root.

## Which one do I use?

| Step | Use it when | Call |
| --- | --- | --- |
| Load data | You want spectra with their axis, references and sample table | `d = patworks.datasets.load("beer")` |
| Pick rows or a window | You need the calibration set, a batch or a spectral range | `d.role("calibration")`, `d.where("Batch", 2)`, `d.window(400, 1328)` |
| Build a model | Preprocessing steps followed by a model, fitted as one | `patworks.Pipeline({step1, step2, model})` |
| Choose preprocessing and LVs | You have a few candidate recipes and want the number of LVs | `patworks.modelSelection.plsPathSearch` |
| Estimate the error of a fixed model | The settings are decided; you want RMSECV | `patworks.modelSelection.crossValidate` |
| Plot | You want one figure that answers one question | `patworks.plot.<name>(model, d)` |
| Work in windows | You prefer to look and click; every window writes the script it ran | `wb = patworks.app.Workbench(d)` |
| Hand over the model | Someone else must read and check the calibration | `patworks.report.calibration(model, cal, test)` |

There are two routes to the same objects. The **script route** (the worked
example below) calls the functions directly. The **window route** opens the
[Workbench](APPS.md#worked-example-a-calibration-in-the-workbench), which
takes you through data, cross-validation scheme, preprocessing, model,
diagnostics and validation in windows and assembles the equivalent script
as you go. You can switch at any point: each window hands back ordinary
PATworks objects, and its **Copy as code** reproduces them.

## Worked example

Beer: visible/NIR spectra of 60 beers (400–2250 nm) with original extract in
% Plato, split by the authors into 40 calibration and 20 test beers.

```matlab
patworks.setup                                   % from the repository root
d = patworks.datasets.load("beer");
cal  = d.role("calibration");                    % 40 beers
test = d.role("test");                           % 20 beers, kept for the end

% 1. Look at the data. Above ~1330 nm water absorbs nearly all light.
patworks.plot.spectra(cal, ColorBy="y", Exclude=[1330 2250]);

% 2. Choose the number of latent variables by 5-fold CV on the calibration set.
recipe = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11, PolyOrder=2), ...
    patworks.preprocessing.MeanCenter()});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=1);
search = patworks.modelSelection.plsPathSearch(recipe, struct('Name', "SG + centre"), ...
    1:8, cal, Splits=splits, ModelOptions=struct('Scale', false));
patworks.plot.cvCurve(search, cal);

% 3. Test the chosen model once.
model = search.BestEstimator;                    % refitted on all 40 beers
h = patworks.plot.predicted(model, cal, test);
h.Info.Metrics                                   % RMSEC, RMSEP, bias, R², ...

% 4. Is any test beer outside the calibration space?
patworks.plot.outlierMap(model, d, ColorBy="role");
```

The CV curve shows RMSECV (from beers each fold did not see) and RMSEC (the fit
to the calibration beers) against the number of LVs; choose by RMSECV, which
stops improving where extra LVs only fit noise. In the predicted-versus-reference
plot the test card reports RMSEP in % Plato; compare it with RMSECV, and treat a
much larger RMSEP as a sign that the test beers differ from the calibration
beers. In the outlier map, test beers beyond the coral limits are extreme
(Hotelling T²) or poorly described by the model (Q).

## Load your own spectra

Wrap any samples-by-variables matrix so that the axis and references travel
with it:

<!-- not run: template for your own data -->
```matlab
d = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", ...
    AxisUnits="nm", Y=y, ResponseNames="API", ResponseUnits="mg");
```

Add a `Samples` table with `Role`, `Batch` or `Instrument` columns to select
rows by name. Reading SPC, OPUS and text files is in [Data](DATA.md).

## Fit and predict

Estimators, transformers and pipelines are values. `fit` returns a new fitted
object and leaves the template unchanged, so always keep the result:

```matlab
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=4)});
model = fit(template, cal);          % y is taken from cal.Y
yhat  = predict(model, test);
patworks.metrics.rmse(test.Y, yhat)
```

`PLS` mean-centres only by default (`Scale=false`), the usual choice for
spectra. Pass `Scale=true` to autoscale variables measured in different units.

## Report a cross-validated error for a fixed model

```matlab
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
cv.Score                                   % RMSECV: pooled out-of-fold RMSE
patworks.plot.predicted(model, cal, cal, Predictions={[], cv.OutOfFoldPredictions}, ...
    Names=["calibration" "cross-validation"]);
```

`crossValidate` refits the whole template, preprocessing included, on each
training fold, so the out-of-fold predictions are honest. Split by batch or
specimen (`makeSplits(..., Method="group", Groups=g)`) when replicate scans or
batches would otherwise appear on both sides of a split. See
[Validation](VALIDATION.md).

## See how the model was built

```matlab
summary(model)                                   % one line per step
T = summary(model);                              % the same as a table
patworks.plot.pipeline(model, cal, Predictions=cv.OutOfFoldPredictions);
```

`summary` lists each step with its name (`SNV`, `MC`, `PLS · 4 LV`), the
settings that differ from the defaults, the number of variables in and out,
and what `fit` learned (`mean spectrum`, `kept 312 of 650`, `4 LV`). The
pipeline figure draws the same steps as boxes from the data to the model, with
the number of variables on the arrows, the calibration spectra after each step
underneath, and RMSEC and RMSECV next to the model. After a search,
`patworks.plot.searchPath(search)` shows which options led to the chosen
recipe. See [Plotting](PLOTTING.md#how-the-model-was-built).

## Work in windows instead

The same calibration in the app windows. Open the Workbench on the data,
**Open** a stage, work in its window and press its primary button to hand
the result back:

```matlab
wb = patworks.app.Workbench(d, Visible="off");   % leave out Visible="off" to see it
app = open(wb, "recipe");                         % the Preprocessing window
addStep(app, "SNV");
commit(app);                                      % what Use recipe does
app = open(wb, "model");                          % the Model window, on that recipe
setGrid(app, 1, 8);
runCrossValidation(app);                          % R in the window
setValue(app, 4);
commit(app);
overview(wb)                                      % every stage, its status and summary
code = generateCode(wb);                          % the script that rebuilds the workflow
close(wb)
```

Every call above is what a button or key does in the window, so the block
also runs without a screen. The [Apps](APPS.md) guide walks through a whole
session, stage by stage, with the keys and buttons.

## Hand over the model

A fitted model and its cross-validation become one self-contained HTML
report, with the summary card, the checks and their flags, diagnostics and
provenance. The report never refits the model you pass:

```matlab
[r, files] = patworks.report.calibration(model, cal, test, CrossValidation=cv, ...
    OutputFile=fullfile(pwd, "beer-calibration.html"));
web(files.HTMLFile)
```

`patworks.validation.writeModelReport` writes the older PLS-only folder
report (HTML, JSON and PNG), `writeValidationReport` the fold-level evidence
of a cross-validation run, and the Validation window writes the same reports
from its **Reports** section. See [Reports](REPORTS.md) and
[Validation reports](VALIDATION_REPORTS.md).

## Where to go next

| Question | Guide |
| --- | --- |
| Which correction (SNV, MSC, derivatives, baselines, scaling)? | [Preprocessing](PREPROCESSING.md) |
| How do I design the folds, nest a search, use a test set? | [Validation](VALIDATION.md) |
| How many LVs, which preprocessing, which wavelengths (iPLS, CARS, CovSel)? | [Model selection](MODEL_SELECTION.md) |
| Which lesson can I open in MATLAB? | [Learn by doing](LEARN.md) |
| What if a spectrum or lab reference has gaps? | [Missing values in PCA and PLS](MISSING_DATA.md) |
| Which model for which problem (PLS, PCR, robust, multiway, SPORT, classification)? | [Models](MODELS.md) |
| Which samples are unusual, and why? | [Diagnostics](DIAGNOSTICS.md) |
| How uncertain is a prediction or a coefficient? | [Uncertainty](UNCERTAINTY.md) |
| Should the new model replace the current one? | [Paired model comparison](PAIRED_MODEL_COMPARISON.md) |
| How do I move a model to another instrument, or detect a changed population? | [Calibration transfer](CALIBRATION_TRANSFER.md) |
| Has the process or the prediction drifted? Which sample to assay next? | [Monitoring](MONITORING.md) |
| Which bands reflect a designed factor (ASCA)? | [Design of experiments](DOE.md) |
| Which plot answers my question? | [Plotting](PLOTTING.md) |
| Can I do all this in windows, and get the script back? | [Apps](APPS.md) |
| How do I hand the calibration over to someone who must check it? | [Reports](REPORTS.md), [Validation reports](VALIDATION_REPORTS.md) |
| Which classifier, and is the new one really better (MCC, McNemar)? | [Models](MODELS.md), [Paired model comparison](PAIRED_MODEL_COMPARISON.md#compare-two-classifiers-mcnemars-test) |
| Do new spectra have the calibration axis and units? | [Handoff](HANDOFF_EXPANSION.md) |
| Why is CV error optimistic, and what leaks? | [Concepts](concepts/README.md) |
| What does RMSECV, T², DModX or "stale stage" mean? | [Glossary](GLOSSARY.md) |

A complete PAT calibration, from reportable units to handoff, is in the
[PAT development workflow](PAT_DEVELOPMENT_WORKFLOW.md) (`demoPATDevelopment`).

## Details

### Conventions

- Samples are rows, variables are columns, every index is 1-based.
- Fitted objects are values: `fitted = template.fit(X, y)` or
  `[Xt, fitted] = template.fitTransform(X)`. Nothing is changed in place.
- Estimators, transformers and pipelines accept `SpectralData` wherever they
  accept a matrix, and so do `crossValidate`, the searches and the bootstrap:
  pass `cal` (the responses are taken from it). The axis then reaches every
  fold, so `RangeSelector(Start=1100, End=1700)` selects the same nanometres in
  cross-validation as in `fit(pipe, cal)`.
- Calibration fit (RMSEC), cross-validated error (RMSECV), test-set error
  (RMSEP), Hotelling T² and Q, and analytical method precision answer
  different questions and are reported separately.
- Optional toolboxes: Parallel Computing Toolbox runs eligible searches and
  CV in parallel (`NJobs=1` forces serial; see
  [Parallel execution](PARALLEL_EXECUTION.md)); Statistics and Machine
  Learning Toolbox enables the MATLAB model bridges
  ([MATLAB estimators](MODELS.md#use-matlabs-svm-and-tree-ensembles)). Nothing else is required.

### Start from the simplest plausible model

Keep the held-out predictions of the simplest reasonable model first. Every
later addition (a selection step, a transfer method, an extra preprocessing
view) then has to answer a concrete question against it on the same
held-out samples: did it reduce error, need fewer reference assays, simplify
the wavelength panel or detect a change that mattered?

### What the bundled method demos show

These are results on small public studies, not deployment performance. The
beer demos share the same 20 test beers: the comparisons are reproducible,
but they are not independent evidence.

| Demo | Result |
| --- | --- |
| `demoPairedModelComparison` | With smoothing and three fixed PLS components, RMSEP was 1.224 % Plato with all wavelengths and 0.209 % Plato with the top 12 selectivity-ratio channels. |
| `demoCARSSelection` | Four-fold searches chose six components for both models. Full spectrum (926 channels): RMSEP 0.723 % Plato. CARS (97 channels): 0.668. |
| `demoReferenceAcquisition` | Over eight common starting sets, median RMSEP at 20 reference assays was 1.381 % Plato for iGS, 1.499 for predictor-space selection and 1.501 for seeded random selection (a retrospective replay on one study). |
| `demoBeerSPORT` | At four total components: raw PLS 0.655 % Plato, raw + SNV SPORT 0.673, SNV alone 0.792. The extra view did not help here. |
| `demoCornDomainTransfer` | 40 labelled source, 20 unlabelled target-adaptation and 20 separate target specimens: moisture RMSEP 2.141 for source PLS, 0.26420 after target centering and 0.26419 with domain-invariant PLS. Centering did almost all the work. |
| `demoCovSelSelection` | 60 training and 20 held-out corn specimens, six components: a shared 12-channel panel lowered RMSEP for moisture (0.209 to 0.176) and oil (0.185 to 0.121) but raised it for protein (0.313 to 0.382) and starch (0.681 to 0.938). Judge a shared panel against an error requirement for every analyte. |

## References

- Bengio Y, Grandvalet Y (2004). No unbiased estimator of the variance of
  K-fold cross-validation. *J. Mach. Learn. Res.* 5:1089–1105.
  <https://www.jmlr.org/papers/v5/grandvalet04a.html>
- Wu D, Lin C-T, Huang J (2019). Active learning for regression using greedy
  sampling. *Information Sciences* 474:90–105. <https://arxiv.org/abs/1808.04245>
- Li H, Liang Y, Xu Q, Cao D (2009). Key wavelengths screening using competitive
  adaptive reweighted sampling method for multivariate calibration. *Anal.
  Chim. Acta* 648:77–84. <https://doi.org/10.1016/j.aca.2009.06.046>
- Roger JM, Palagos B, Bertrand D, Fernandez-Ahumada E (2011). CovSel: variable
  selection for highly multivariate and multi-response calibration. *Chemom.
  Intell. Lab. Syst.* 106:216–223. <https://doi.org/10.1016/j.chemolab.2010.10.003>
- Nogueira S, Sechidis K, Brown G (2018). On the stability of feature selection
  algorithms. *J. Mach. Learn. Res.* 18(174):1–54.
  <https://www.jmlr.org/papers/v18/17-514.html>
- Roger JM, Biancolillo A, Marini F (2020). Sequential preprocessing through
  ORThogonalization (SPORT). *Chemom. Intell. Lab. Syst.* 199:103975.
  <https://doi.org/10.1016/j.chemolab.2020.103975>
- Nikzad-Langerodi R, Zellinger W, Saminger-Platz S, Moser BA (2020).
  Domain adaptation for regression under Beer–Lambert's law. *Knowledge-Based
  Systems* 210:106447. <https://doi.org/10.1016/j.knosys.2020.106447>
- Gretton A, Borgwardt KM, Rasch MJ, Schölkopf B, Smola A (2012). A kernel
  two-sample test. *J. Mach. Learn. Res.* 13:723–773.
  <https://www.jmlr.org/papers/v13/gretton12a.html>
- Roberts SW (1959). Control chart tests based on geometric moving averages.
  *Technometrics* 1:239–250. <https://doi.org/10.1080/00401706.1959.10489860>
- Page ES (1954). Continuous inspection schemes. *Biometrika* 41:100–115.
  <https://doi.org/10.1093/biomet/41.1-2.100>
- Smilde AK, Jansen JJ, Hoefsloot HCJ, Lamers RJAN, van der Greef J, Timmerman
  ME (2005). ANOVA-simultaneous component analysis (ASCA). *Bioinformatics*
  21:3043–3048. <https://doi.org/10.1093/bioinformatics/bti476>

## See also

- [Data](DATA.md), [Preprocessing](PREPROCESSING.md), [Plotting](PLOTTING.md),
  [Apps](APPS.md), [Reports](REPORTS.md), the [glossary](GLOSSARY.md) and
  the [guide index](README.md).
- [Learn lessons](LEARN.md):
  `exploreDatasets`, `beerPreprocessing`, `beerPLSCalibration`.
- Demos ([examples](../examples/README.md)): `tabletsChemometricWalkthrough`
  (every step on the IDRC 2002 tablets), `demoPATDevelopment`,
  `demoPlotGallery`, `demoWorkbench` (the window route, scripted) and
  `demoClassifierComparison` (MCC and McNemar's test).
  `patworks.GettingStarted` runs a guided tuning workflow.
