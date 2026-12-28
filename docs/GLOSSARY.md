# Glossary

The chemometric terms and the PATworks words the guides, the apps and the
reports use, each with a short definition, the formula where one helps, and
the guide where it is used. Notation: n calibration samples, A latent
variables (components), e a residual (predicted − observed), h leverage.

## Which one do I use?

| You met the word | In | Section |
| --- | --- | --- |
| Scores, loadings, VIP, latent variable | model plots, `PLS`, `PCA` | [Models and latent variables](#models-and-latent-variables) |
| T², Q, DModX, leverage, Cook's distance | outlier maps, `sampleDiagnostics`, the Diagnostics window | [Sample diagnostics](#sample-diagnostics) |
| RMSEC, RMSECV, RMSEP, SEP, bias | `crossValidate`, `regressionStatistics`, reports | [Errors and statistics](#errors-and-statistics) |
| MCC, McNemar | classifier validation | [Classification](#classification) |
| Venetian, contiguous, grouped, nested | `makeSplits`, the CV scheme window | [Cross-validation](#cross-validation) |
| Round, waiting run, expected improvement, worthwhile gain | `suggestRuns`, `addRuns`, run sheets | [Experiments in rounds](#experiments-in-rounds) |
| Recipe, curation, scan key, cohort | `Pipeline`, `Curation`, `SpectralData` | [PATworks data and workflow](#patworks-data-and-workflow) |
| Hand-off, stale stage, Restore | the app windows and the Workbench | [Apps and the Workbench](#apps-and-the-workbench) |

## Worked example

Most of the statistics below come out of three calls on the bundled beer
data:

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration"); test = d.role("test");
template = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)});
model = fit(template, cal);
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
stats = patworks.metrics.regressionStatistics([cal.Y; cal.Y; test.Y], ...
    [predict(model, cal); cv.OutOfFoldPredictions; predict(model, test)], ...
    Cohorts=[repmat("Calibration", cal.NumSamples, 1); ...
             repmat("CV", cal.NumSamples, 1); repmat("Test", test.NumSamples, 1)]);
stats.Summary(:, ["Cohort" "N" "RMSE" "SEP" "Bias" "R2"])   % RMSEC, RMSECV, RMSEP rows
samples = patworks.diagnostics.sampleDiagnostics(model, d); % leverage, T², Q, Cook's distance per sample
```

## Models and latent variables

**Latent variable (LV, component).** A direction in the spectra, a weighted
sum of the variables, that a model such as PCA or PLS uses in place of the
hundreds of original variables. PCA chooses the directions of largest
variance in X; PLS those of largest covariance between X and y. The number
of LVs is the main tuning value. [Latent variables](concepts/LATENT_VARIABLES.md)

**Scores (T).** The coordinates of each sample on the latent variables,
t = x W (one row per sample). Samples close together in a score plot have
similar spectra. [Latent variables](concepts/LATENT_VARIABLES.md)

**Loadings (P).** How strongly each original variable contributes to a
latent variable, so that X ≈ T Pᵀ. Plotted against the axis they read like
spectra. [Latent variables](concepts/LATENT_VARIABLES.md)

**Regression coefficients (b).** The vector that turns a preprocessed
spectrum into a prediction, ŷ = x b + b₀. Their size depends on the scale of
each variable. [Models](MODELS.md)

**VIP (variable importance in projection).** A PLS score per variable that
weights each LV's loading weights by the y-variance it explains:
VIP_j = √(p Σ_a SS_a (w_ja/‖w_a‖)² / Σ_a SS_a), with p variables and SS_a
the y sum of squares of LV a. The mean of VIP² is 1, so VIP > 1 is the usual
"important" cut-off. [Model selection](MODEL_SELECTION.md)

**Preprocessing.** Steps applied to the spectra before the model (SNV, MSC,
derivatives, baselines, centring, scaling). In PATworks they are steps of a
`Pipeline` and are refitted inside every training fold. [Preprocessing](PREPROCESSING.md)

## Sample diagnostics

**Hotelling T².** The distance of a sample from the centre of the
calibration scores, in units of the score covariance:
T²_i = (t_i − t̄) C⁻¹ (t_i − t̄)ᵀ over the first A scores. A large T² is an
extreme sample that the model still describes. [Diagnostics](DIAGNOSTICS.md#q-and-t2)

**Q residual (SPE, squared prediction error).** The part of a spectrum the
model does not describe: Q_i = ‖x_i − x̂_i‖², the squared reconstruction
residual after A components. A large Q is a sample with something the
calibration did not contain. [Diagnostics](DIAGNOSTICS.md#q-and-t2)

**DModX (distance to the model in X).** A normalised residual standard
deviation, √(Q_i / (p − A)) divided by its pooled calibration value, with an
F-distribution limit; the SIMCA form of Q. Calibration rows get the workset
factor √(N/(N−A−A₀)). [Diagnostics](DIAGNOSTICS.md)

**Leverage (h).** How far a sample lies from the others in score space, and
so how much it pulls the regression: h_i = 1/n + t_i (TᵀT)⁻¹ t_iᵀ for a
centred model. The average leverage is (A + 1)/n; values above two or three
times that deserve a look. [Diagnostics](DIAGNOSTICS.md)

**Studentized residual.** The y-residual divided by its own standard error,
e/(s√(1 − h)) for a calibration sample and e/(s√(1 + h)) for a new one, with
s² = SSE/(n − A − 1). Values beyond ±2 to 3 are unusual. [Diagnostics](DIAGNOSTICS.md)

**Cook's distance.** How much all predictions would change if the sample
were left out of the calibration:
D_i = e_i²/(r s²) · h_i/(1 − h_i)², with r the model rank. Large D means an
influential sample, a large residual at high leverage. Defined for
calibration samples only. [Diagnostics](DIAGNOSTICS.md#cooks-distance)

**Calibration limit and prediction limit.** A T² limit depends on whether
the sample helped fit the model. A calibration sample is compared with
(n−1)²/n · Beta(1−α; A/2, (n−A−1)/2) (`T2CalibrationLimit`); a new sample
with A(n²−1)/(n(n−A)) · F(1−α; A, n−A) (`T2PredictionLimit`), which is
larger. PATworks plots the prediction form for new samples.
[Diagnostics](DIAGNOSTICS.md#q-and-t2)

**Contributions.** The share of each variable in a sample's T² or Q, used
to see *why* a sample is unusual. [Diagnostics](DIAGNOSTICS.md#explain-an-unusual-sample)

## Errors and statistics

**RMSEC.** Root mean squared error of the final model on its own
calibration samples, √(Σ e²/n). Always optimistic: it measures fit, not
prediction. [Validation](VALIDATION.md#report-rmsec-rmsecv-and-rmsep)

**RMSECV.** The same formula over the out-of-fold predictions of
cross-validation: each calibration sample predicted by a model that did not
see it. PATworks reports the pooled value by default. [Validation](VALIDATION.md#report-rmsec-rmsecv-and-rmsep)

**RMSEP.** The same formula over an independent test set predicted by the
final model. The honest estimate of future error, if the test set was used
once. [Validation](VALIDATION.md#report-rmsec-rmsecv-and-rmsep)

**Bias.** The mean residual, mean(predicted − observed); positive means
the model over-predicts. A systematic offset. [Uncertainty](UNCERTAINTY.md#report-regression-statistics)

**SEP (standard error of prediction).** The standard deviation of the
residuals about their mean, the bias-corrected error:
SEP = √(Σ (e − ē)²/(n − 1)), so RMSE² = bias² + (n−1)/n · SEP².
[Uncertainty](UNCERTAINTY.md#report-regression-statistics)

**Syx, slope.** The slope of predicted on observed and the standard
deviation of the predictions about that line (n − 2 degrees of freedom,
ASTM E1655). [Uncertainty](UNCERTAINTY.md#report-regression-statistics)

**R².** 1 − Σ e²/Σ (y − ȳ)²; for a test set it can be negative.
[Validation](VALIDATION.md)

**Optimism.** The gap between the error of the model you chose and its
error on new samples, which grows with the number of choices made on the
same data. [Optimism](concepts/OPTIMISM.md)

## Classification

**Accuracy and balanced accuracy.** The share of samples classified
correctly; balanced accuracy is the mean recall over the classes, so a large
class cannot dominate it. [Models](MODELS.md)

**MCC (Matthews correlation coefficient).** One number from the whole
confusion table, 1 for perfect, 0 for chance:
MCC = (TP·TN − FP·FN)/√((TP+FP)(TP+FN)(TN+FP)(TN+FN)) for two classes and
Gorodkin's R_K for more. NaN when all predictions (or all labels) fall in one
class. `patworks.metrics.matthewsCorrelation`, `Scoring="mcc"`.
[Paired comparison](PAIRED_MODEL_COMPARISON.md#compare-two-classifiers-mcnemars-test)

**McNemar's test.** A test of whether two classifiers have the same error
rate on the same samples. It counts b, the samples only A gets right, and c,
those only B gets right; under equal error rates min(b, c) ~ Binomial(b + c, ½).
`patworks.metrics.pairedClassifierComparison`.
[Paired comparison](PAIRED_MODEL_COMPARISON.md#compare-two-classifiers-mcnemars-test)

**Confusion matrix.** Counts of true classes (rows) against predicted
classes (columns). [Plotting](PLOTTING.md)

## Cross-validation

**Cross-validation (CV), fold, split.** The calibration samples are divided
into folds; each fold is predicted once by a model fitted on the others. A
*split* is one training/test pair. `patworks.modelSelection.makeSplits`.
[Validation](VALIDATION.md#choose-a-cv-design)

**Venetian blinds.** Sample i goes to fold mod(i − 1, k) + 1, so every fold
spans the whole sample order. The default design of the app windows (5
folds). [Validation](VALIDATION.md#choose-a-cv-design)

**Contiguous blocks.** Each fold is one block of consecutive samples; use it
when neighbouring samples are similar (time order, replicates in sequence).
[Validation](VALIDATION.md#choose-a-cv-design)

**Grouped CV.** All samples of a group (specimen, batch, lot) stay in the
same fold (`Method="group"`, or `Groups=`), so replicate scans of one
specimen never sit on both sides of a split. [Validation](VALIDATION.md#choose-a-cv-design)

**Leakage.** Anything that learned from the test samples of a split
(centring, scaling, variable selection, tuning) and so makes the CV error
too optimistic. [Leakage](concepts/LEAKAGE.md)

**Nested CV.** An outer CV that scores a whole tuning procedure, with the
tuning repeated inside each outer training set.
[Validation](VALIDATION.md#estimate-the-error-of-a-tuned-model-nested-cv)

**Test set.** Samples kept out of every choice and predicted once at the
end (`Role` "test" in the bundled studies). [Validation](VALIDATION.md#choose-a-test-set)

## Experiments in rounds

The words of plans (factor, block, center point, lack of fit) are in the
[guide to experiments](DOE.md#words-used-in-this-guide).

**Bayesian optimisation.** Choosing the next experiments from a model of the
results so far, where they are likely to improve the best setting.
`patworks.doe.suggestRuns`. [Which run next?](DOE.md#which-run-next)

**Gaussian process.** A smooth model without a stated formula: settings that are
close to each other give similar results, and how close is learned from the data.
It gives a prediction and its uncertainty everywhere; far from all runs it is
unsure. `patworks.doe.GaussianProcessModel` for experiments,
`patworks.regression.GaussianProcess` for calibrations.
[Smooth model](DOE.md#use-the-smooth-model-by-itself)

**Expected improvement.** By how much a new run is expected to beat the best
setting so far, on average, a worse result counting as zero. High where the
model expects a good result and where it knows little. `suggestRuns` uses a form
for noisy results and shows it as `Details.Gain`. It ranks runs; it is no rule for
stopping. [Which run next?](DOE.md#the-loop)

**Waiting run.** A run that is planned or made but has no result yet (also called
a *pending* run). No new run is proposed close to it.
[What happened to a run](DOE.md#what-happened-to-a-run)

**Gap run.** The last run of a round of three or more, when one response is to be
maximised or minimised and there are no limits. It goes into the largest gap between
all runs so far, in case there is a second peak (`Kind` is `"spread"`).
[Largest gap](DOE.md#one-run-of-the-round-for-the-largest-gap)

**Worthwhile gain.** The smallest improvement that is worth more runs to you, in
the unit of the response. A decision about cost, not a statistic. Advice to stop
needs it (`WorthwhileGain`). [When to stop](DOE.md#when-to-stop)

**Recommended setting (Best).** The setting that the model favours now, among those
that keep all limits with the chance you ask for. It is a prediction until new runs
confirm it, and not the run with the highest result.
[Limits and chances](DOE.md#limits-and-chances)

## PATworks data and workflow

**SpectralData.** The spectra with their axis, units, responses and a
sample table (`SampleID`, `Role`, `Batch`, ...), passed to every fit,
prediction and plot. [Data](DATA.md)

**Cohort.** A named group of rows reported together, normally the `Role`
of a `SpectralData` (Calibration, Test, Validation). The apps and
`regressionStatistics` report one row of statistics per cohort.
[Data](DATA.md), [Apps](APPS.md)

**Recipe.** An unfitted preprocessing `Pipeline`: the steps and their
settings, but nothing learned yet. It is fitted inside every training fold
and on the calibration rows. [Pipelines](concepts/PIPELINES.md)

**Pipeline.** Preprocessing steps followed (optionally) by a model, fitted
and applied as one value: `fitted = fit(template, cal)`.
[Pipelines](concepts/PIPELINES.md)

**Template and fitted object.** The unfitted value you configure and the
value `fit` returns; `fit` never changes the template.
[Getting started](GETTING_STARTED.md#fit-and-predict)

**Curation.** A `patworks.Curation` record of excluded scans (each with a
reason) and cut axis ranges. It is kept apart from the data and applied with
`apply(c, d)`, so the original is never changed. [Data](DATA.md#record-curation-decisions)

**Scan key.** How PATworks names one scan: its `SampleID` plus its
`Occurrence`, the count of that SampleID up to the row (1 for the first
scan). It is counted over the original data, so it stays the same after
other rows are removed. [Data](DATA.md#record-curation-decisions)

**Reportable unit.** The thing a result is reported for (a tablet, a lot, a
specimen), which may hold several scans. Errors and tests should be computed
per reportable unit. [PAT development workflow](PAT_DEVELOPMENT_WORKFLOW.md)

**Feature schema.** A `patworks.io.FeatureSchema` first step that learns
the calibration axis, order and units and stops prediction on spectra that
differ. [Handoff](HANDOFF_EXPANSION.md)

## Apps and the Workbench

**Window.** One of the `patworks.app` windows (Data, Explore, CV scheme,
Preprocessing, Variable selection, Model, Classification, Diagnostics,
Validation). Each does one job and hands back ordinary PATworks objects.
[Apps](APPS.md)

**Hand-off.** Pressing a window's primary button (**Use recipe**, **Use
splits**, ...), or calling `commit(app)`: the window fires `Committed` with
`result(app)`, and the Workbench stores it in the stage. [Apps](APPS.md)

**Stage.** One step of a workflow in the Workbench and in
`patworks.app.WorkflowState`: data, explore, splits, recipe, selection,
model, diagnostics, validation. [Apps](APPS.md#workflow-state)

**Stale stage.** A stage set before one of its inputs changed (for example
the splits after a scan was excluded). Nothing is recomputed: reopen the
stage and hand it back again. Everything after a stale stage is stale too.
`staleStages(ws)`. [Apps](APPS.md#workflow-state)

**Input stamp.** The number a `WorkflowState` gives each stage when it is
set; a window keeps the stamps of its inputs from when it opened
(`inputStamps`), so a result handed back after an upstream change is marked
stale at once. [Apps](APPS.md#workflow-state)

**Restore.** The `Restore` field of every window's result: a plain struct
that reopens the window as it was (`Restore=`), keeping what it computed
when the inputs are unchanged. [Apps](APPS.md#reopening-a-window-as-it-was)

**Generated code (Copy as code).** `generateCode(app)` is a script of public
calls whose result is `isequal` to `result(app)`; the Workbench assembles
one script for the whole workflow. [Apps](APPS.md#the-gui-is-optional)

**Proposal.** A `Curation` that the Diagnostics window suggests (the flagged
scans with their reasons). It is never applied: only the Data window curates
(**Review flags in Data**). [Apps](APPS.md#workbench)

**TestSeen.** The record that a model was chosen after its predictions of
the test rows were shown; the script and the Validation window mark it.
[Apps](APPS.md#workflow-state)

## See also

- [Getting started](GETTING_STARTED.md) and the [guide index](README.md).
- [Concepts](concepts/README.md): pipelines, leakage, optimism and latent
  variables, each with a runnable example.
- [Method catalogue](methods/README.md): every public class and function.
