# PATworks method demos

For a complete calibration walked through one decision at a time, run
`demoPATDevelopment`. It fits on earlier lots,
reveals two future-lot outcomes against stated limits, and challenges the
fitted wavelength schema.
[PAT development guide](../docs/PAT_DEVELOPMENT_WORKFLOW.md)

Start with `demoSNV` to see two scans of one simulated specimen before and
after normalization. The Command Window shows the MATLAB statements for
each step. Inspect the raw curves, press Return to highlight the replicate
pair, then press Return to apply SNV. Click any final curve to compare both
scans of another specimen across the two panels.

```matlab
patworks.setup
addpath('examples')
r = demoSNV;
```

`PauseBetweenSteps="echo"` displays code and observations without waiting.
`PauseBetweenSteps=false` skips the prompts. The preprocessing pipeline, PLS
validation, CV design and method performance walkthroughs also accept
`CreateFigures=false`. The Live Editor lessons use **Run Section**.

For the study-specific comparison run `demoBjerringGranules(folder)` on the
four original UCPH MAT files. Its worked example reports both assay budgets,
the untouched test vials and the paired differences against PLS.

PATworks 1.4.0 lists its demos in `demoSupport.registeredDemos` and runs them all
with `runDemos` (`demoPATDevelopment` and `demoBjerringGranules` are standalone). They include
`demoPipelineScreening`, `demoBootstrapWorkflows` and `demoFastHyperspectral`. They use native
`patworks.*` interfaces, generated spectra or bundled credited public
studies. PLS_Toolbox and DataSet are unnecessary. For longer
section-by-section documents, open the [Learn lessons](learn/README.md).

## New workflow demonstrations

| Demo | What to inspect |
| --- | --- |
| [tabletsChemometricWalkthrough](tabletsChemometricWalkthrough.m) | Reference walkthrough on the IDRC 2002 tablets (`datasets.load("tablets")`, `SpectralData`, `patworks.plot`): spectra and SNV, exploratory PCA, LV selection, outlier map and contributions, variable selection with optimistic vs. fold-local RMSECV, `screenPLS` screening with named stages, bootstrap bands and JaB+ intervals, 460-tablet external validation, and SST/EPO transfer to a second instrument. One question, one or two calls per section. |
| [demoPipelineScreening](demoPipelineScreening.m) | Named screening stages (`stepGrid`, `intervalSteps`, `screenPLS`) across Savitzky-Golay sweeps, `+/-` scatter/scaling, and full / fixed-interval / fold-local VIP and SR wavelength sets; stage columns summarised with `groupsummary`; the sweet-spot model with the fewest LVs (`BestModelID`) on the `RMSECV` vs. `RMSECV/RMSEC` plot, the search path and `ScreeningInspector`; `<= 1e-13` parity of `reconstructScreenedPipeline`. |
| [demoBootstrapWorkflows](demoBootstrapWorkflows.m) | Simultaneous studentized `sup-t` VIP/coefficient bands (`plotBootstrapCI`), moving-block resampling on autocorrelated PAT streams, cluster-wild Mammen perturbations under heteroscedastic assay noise, and locally adaptive `QueryX` Jackknife+-after-Bootstrap intervals. Open the [uncertainty guide](../docs/UNCERTAINTY.md). |
| [demoMethodPerformance](demoMethodPerformance.m) | Why an agreement slope of one can hide curvature, how precision changes across four laboratories, and which routine check fails. Open the [uncertainty guide](../docs/UNCERTAINTY.md#assess-an-analytical-procedure) to adapt the study. |
| [demoSpectralPrecision](demoSpectralPrecision.m) | A NIR powder-blend repeatability study, static versus moving presentation: scan, fill and day components at every wavelength, what a fixed SNV-PLS model makes of them, the scans-per-result curve with its floor, the cheapest design for a 0.2 % w/w target, the averaging check and a confounded day/analyst design. Open the [uncertainty guide](../docs/UNCERTAINTY.md#spectral-repeatability-and-reproducibility). |
| `demoMixtureSelectivity` (development source) | Direct and indirect IOT estimate the fractions of held-out blends. A fitted NAS model scores each spectrum relative to independent blank RMS. |
| `demoReferenceRun` (development source) | Trace the first prediction after a delayed assay release to its reference, smoothed scan window and calibration members. [Run replay](../docs/MONITORING.md#replay-a-run-and-trace-a-prediction) |
| `demoPairedModelComparison` | Absolute errors of two fixed recipes for each test beer, the change in RMSE for each specimen, and a randomisation test of the difference |
| `demoCARSSelection` | How many wavelengths survive CARS and how its external predictions compare with full-spectrum PLS |
| `demoCovSelSelection` | Which wavelengths cover four corn analytes and what the smaller panel costs each response |
| `demoReferenceAcquisition` | Held-out prediction error at successive assay budgets, starting each method with the same labeled beers |
| `demoCornDomainTransfer` | Source PLS, target centering and covariance-regularized transfer, all scored on separate target specimens |
| `demoBeerSPORT` | Predictions and contributions from raw and SNV views under a fixed component budget |
| `demoResidualMonitoring` | How EWMA and CUSUM respond to a small persistent change in check-material bias |
| `demoJointSpectralDrift` | A change in the relationship between two bands and its specimen-level permutation distribution |
| `demoASCADesign` | Material, temperature and interaction effects along the wavelength axis in a balanced experiment |
| [demoPipelineAnatomy](demoPipelineAnatomy.m) | A fitted SavGol, SNV, range, centring and PLS pipeline as a step table and a diagram with thumbnails; a `screenPLS` search path; a nested recipe drawn under its bracket |
| [demoCalibrationReport](demoCalibrationReport.m) | `crossValidate`, then `patworks.report.calibration` to one self-contained HTML file, then a two-section `patworks.report.Report` saved as Markdown and JSON, all under `tempdir` |
| [demoWorkbench](demoWorkbench.m) | The window route on the beer data: the Workbench drives Data (cut the water band), CV scheme, Preprocessing (SNV), Model (van der Voet's suggestion), Diagnostics and Validation through their public methods, then runs the assembled script and checks that it rebuilds the same model. `Visible="on"` shows each window; `KeepOpen=true` leaves them open. [Apps](../docs/APPS.md#worked-example-a-calibration-in-the-workbench) |
| [demoExperimentWindows](demoExperimentWindows.m) | Plan an experiment and find the best setting in two windows: Experiment suggests a plan for temperature, pH and time, compares it with one run more, writes the run sheet and reads the simulated results; Response surface finds the highest yield that keeps an impurity limit, asks for the range of a new run inside it, suggests a next run, and checks the setting with three new runs. The scripts of both windows then make the same plan, models and setting. `Visible="on"` shows the windows; `KeepOpen=true` leaves them open. [Apps](../docs/APPS.md#experiment) |
| [demoNextRuns](demoNextRuns.m) | A plan or one round after another? A simulated yield with one bend per factor, where 17 planned runs are enough and `suggestRuns` says that a second-order model serves as well; then simulated coffee, whose good brews lie along a curve: first brews, two rounds chosen from the results, and what the two models say about them. [Which run next?](../docs/DOE.md#which-run-next) |
| [demoClassifierComparison](demoClassifierComparison.m) | Why MCC is reported next to accuracy (a two-class example), two coffee PLS-DA recipes cross-validated on the same class-balanced splits with `Scoring="mcc"`, and McNemar's test of their paired held-out predictions (`pairedClassifierComparison`). [Paired comparison](../docs/PAIRED_MODEL_COMPARISON.md#compare-two-classifiers-mcnemars-test) |

```matlab
addpath('examples')
r = demoPairedModelComparison(Visible="off");
report = patworks.validation.writePairedModelReport(r.External,OutputFolder="results/beer-pair");
web(report.HTMLFile)
```

To see cross-validation designs on the same 24 observations, run:

```matlab
patworks.setup
addpath('examples')
d = demoCrossValidationDesigns;
d.Metrics
```

The first figure shows venetian blinds within three material classes, keeping
each specimen's one or three readings together. The second shows a one-specimen
gap before each forward test window. [Validation guide](../docs/VALIDATION.md)

Run `result = demoWavelengthSelection` to compare full-spectrum PLS, VIP,
selectivity ratio and successive projections on identical beer calibration folds.
Its figure marks the best numerical score and the model chosen within the
stated RMSE tolerance. `result.SelectedWavelengths` and `result.PrefixTrace`
expose the inputs to the predictor. `demoLocalSpectralPreprocessing` shows
spike removal, local peak alignment and extraction of named bands.

To inspect linked model diagnostics, run:

```matlab
patworks.setup
addpath('examples')
result = demoOutlierDiagnostics;
```

This opens cumulative Q/T², calibration Cook's distance and PLS inner
relations. Cook's distance is in the second figure, alongside residual versus
leverage. Click or Shift-click samples, change PC/LV count and export the
selected source identities. The returned `Views` and `SelectionLink` retain
the interactive objects. See [the diagnostics guide](../docs/DIAGNOSTICS.md)
for supported models and conditional versus deleted-case influence.

`demoPipelineTuning`, `demoPLSValidation` and `demoBeerTuning` plot calibration,
out-of-fold CV and held-out predictions with matching residual panels. Each
panel reports its RMSEC, RMSECV or RMSEP alongside signed bias, predictive
R², MAE, SEP and predicted-versus-reference slope. The CV panels use pooled
out-of-fold errors, and so does the candidate ranking in `demoPipelineTuning`
and `demoBeerTuning` (the default pooled RMSECV). Read the full table in
`result.RegressionStatistics.Summary`. The final stage of `demoPipelineTuning`
also opens Cook's distance for the selected pipeline's calibration scans.

## Workflow demos

| Demo | Workflow |
| --- | --- |
| [demoOutlierDiagnostics](demoOutlierDiagnostics.m) | Cumulative Q/T², Cook's distance and linked inner-relation selections. |
| [demoInnerRelations](demoInnerRelations.m) | Corresponding X/Y component overviews, score conventions and test overlays. |
| [demoSelectionExpansion](demoSelectionExpansion.m) | Representative samples, interval/component search and complete-search outer validation. |
| [demoUncertaintyFusion](demoUncertaintyFusion.m) | OOF member weighting, independent conformal calibration and workflow permutation tests. |
| [demoModelExpansion](demoModelExpansion.m) | GLSW, contributions, imputation, multiway PCA, CLS, MCR and SIMCA. |
| [demoMultiBlockExpansion](demoMultiBlockExpansion.m) | Instrument identity alignment, fitted block scaling and held-out regression. |
| [demoHandoffExpansion](demoHandoffExpansion.m) | Spectral registration, feature schemas, import provenance and reports. |
| [demoInfluenceExplorer](demoInfluenceExplorer.m) | Linked sample IDs, raw spectra and wavelength contributions. |
| [demoSpectralExplainability](demoSpectralExplainability.m) | Fitted-input importance, grouped Shapley values and prediction effects; optional MATLAB SVM. |
| [demoExplainAndEmbed](demoExplainAndEmbed.m) | Simulated spectra with one active band: do group Shapley values and ALE point at it? Then a UMAP map of three classes scored by neighbourhood purity. |
| [demoExperimentalDesign](demoExperimentalDesign.m) | Physical bounds, randomized run sheets and response surfaces. |
| [demoFutureBatchMonitoring](demoFutureBatchMonitoring.m) | Fitted calibration references applied to future batches. |
| [demoBlendMonitoring](demoBlendMonitoring.m) | Blend end point from the moving-block SD of NIR scans, block RSD of the predicted content, and variograms that separate measurement error from process variation. |
| [demoKalmanFilter](demoKalmanFilter.m) | A noisy in-line API trace with a step and a measurement gap: `kalmanFilter` against raw values, persistence and a moving average (RMSE, lag at the step, posterior SD through the gap), with Q chosen on a development run and judged on a separate run, and what a misspecified Q or R does. |
| [demoSelectionStability](demoSelectionStability.m) | Grouped resamples, interval selection and an independent test set; then VIP selection frequencies and a permutation test with the batched PLS workflows. |
| [demoMultiwayModels](demoMultiwayModels.m) | Native PARAFAC, Tucker, N-PLS and weighted MLPCA. |
| [demoParallelWorkflows](demoParallelWorkflows.m) | Serial/automatic/forced searches, nested CV and actual execution plans. |
| [demoNativeModels](demoNativeModels.m) | Native chemometric and embedding families on independent generated data. |
| [demoSubspaceAndBootstrap](demoSubspaceAndBootstrap.m) | Rotation, sparse PCA, pointwise vs simultaneous `sup-t` bootstrap bands, `QueryX` JaB+, noise-based calibration, detection limits and output correction. |
| [demoBootstrapWorkflows](demoBootstrapWorkflows.m) | Simultaneous `sup-t` VIP screening (`plotBootstrapCI`), moving-block inline PAT resampling, cluster-wild Mammen residual perturbations and `QueryX` Jackknife+-after-Bootstrap prediction bounds. |
| [demoSpectralReaders](demoSpectralReaders.m) | Generated JCAMP-DX/SPC/OPUS inputs, metadata and provenance. |
| [demoIterativeTargetDetection](demoIterativeTargetDetection.m) | A reflectance image with two planted target signatures and an unknown interferent. Inspect score, decision and residual maps. |
| [demoCrossValidationDesigns](demoCrossValidationDesigns.m) | Stratified venetian blinds, replicate locks, temporal gaps and pooled prediction error. |

## Spectral preprocessing

| Demo | What it shows |
| --- | --- |
| [demoSNV](demoSNV.m) | Raw replicate scans, simulated offsets and gains, and the same scans after row-wise SNV. Click a scan to compare its specimen across panels. |
| [demoSavGolSmoothing](demoSavGolSmoothing.m) | Window width, noise and narrow peaks. |
| [demoSavGolDerivative](demoSavGolDerivative.m) | First/second derivatives and analytical truth. |
| [demoEMSC](demoEMSC.m) | Polynomial order and a known interference spectrum. |
| [demoWhittaker](demoWhittaker.m) | Regularization versus distortion. |
| [demoVSN](demoVSN.m) | Native VSN weights fitted on calibration and reused on held-out spectra. |
| [demoMSC](demoMSC.m) | Mean and median calibration references. |
| [demoRNV](demoRNV.m) | Robust normal variate, SNV and percentile choices. |
| [demoAirPls](demoAirPls.m) | Adaptive iteratively reweighted baseline fitting. |
| [demoAsLs](demoAsLs.m) | Asymmetric least-squares baseline fitting. |
| [demoArPls](demoArPls.m) | Asymmetrically reweighted least-squares baseline fitting. |
| [demoGeometricBaselines](demoGeometricBaselines.m) | Constant, linear, polynomial, spline, rubberband and reference corrections. |
| [demoScaling](demoScaling.m) | Standard, Pareto, norm, row MinMax, point and band scaling. |
| [demoOtherFilters](demoOtherFilters.m) | Mean, median, modified sinc and Norris-Williams filters. |
| [demoCosmicRayRemoval](demoCosmicRayRemoval.m) | Simulated Raman acquisitions in counts with single- and multi-channel cosmic rays, a narrow band in every acquisition and a band in one only: what `removeCosmicRays` with `Method="pair"` replaces and sends to review, `Method="replicates"` on a triple with a shared hit, `HampelFilter` clipping the narrow band, and the historical `Method="ubs"` flagging a clean pair after a gain change. |
| [demoSelection](demoSelection.m) | Index/range selection and training-only VIP/SR models. |
| [demoOrthogonalCorrection](demoOrthogonalCorrection.m) | DO, OPLS, OSC and EPO on controlled nuisance variation. |
| [demoCalibrationTransfer](demoCalibrationTransfer.m) | DS, PDS and SST on paired standards. |
| [demoTransferMethods](demoTransferMethods.m) | Every transfer method on one simulated instrument pair: DS, PDS, double-window PDS, SST and CCA maps on held-out pairs, then the TOP and DOP projections and the RMSEP of each, and loading space standardization for a temperature effect. |
| [demoResamplingMetadata](demoResamplingMetadata.m) | Interpolation, changed axes and metadata. |
| [demoAugmentation](demoAugmentation.m) | Perturbation methods and advancing random streams. |
| [demoIntensityUnits](demoIntensityUnits.m) | Spectral-unit round trips. |

## Models and validation

| Demo | What it shows |
| --- | --- |
| [demoPCAInspection](demoPCAInspection.m) | Scores/loadings, variance and preprocessing inspection. |
| [demoPLSValidation](demoPLSValidation.m) | Grouped CV, component candidates, final refit and held-out regression. |
| [demoCoffeePLSDA](demoCoffeePLSDA.m) | Coffee-origin validation and confusion counts; gradient-boosted trees on PCA scores with class probabilities. |
| [demoOutliers](demoOutliers.m) | Whole-model Q, T², DModX, leverage and Studentized residuals. |
| [demoPreprocessingWorkflow](demoPreprocessingWorkflow.m) | A complete fitted preprocessing workflow. |
| [demoFermentationPLS](demoFermentationPLS.m) | An explicitly untuned holdout with aligned calibration rows. |
| [demoPlotGallery](demoPlotGallery.m) | Native plots rendered into supplied MATLAB axes. |
| [demoPipelineTuning](demoPipelineTuning.m) | Grouped CV error by candidate, a held-out preprocessing trace, three performance panels and calibration Cook's distance. |
| [demoBeerTuning](demoBeerTuning.m) | Native beer calibration search and the supplied holdout. |
| [demoModelTuning](demoModelTuning.m) | SVM-DA tuned over kernel scale and box constraint and PLS-DA over preprocessing and latent variables on three synthetic classes; nested CV of the tuned SVM, then one look at the test set. |
| [demoFoldSelection](demoFoldSelection.m) | Supporting VIP/SR fits inside calibration folds. |
| [demoSpectralDiagnostics](demoSpectralDiagnostics.m) | Metadata-aware spectral resampling and native inspection. |
| [demoSearchExecution](demoSearchExecution.m) | Class paths, independent fits and reproducible parameter candidates. |
| [demoEcosystem](demoEcosystem.m) | Spectral branches, limits, feature unions and PCA variants. |
| [demoMatlabModels](demoMatlabModels.m) | Optional MATLAB SVM/tree models through native Pipeline/CV contracts. |
| [demoKernelMethods](demoKernelMethods.m) | Native SVR, LS-SVM and Gaussian process regression on PCA scores, SVM-DA probabilities, one-class SVM. |
| [demoCalibrationFree](demoCalibrationFree.m) | Blend fractions from pure-component spectra on simulated blends: IOT with and without `EstimateScale` under pathlength variation, PACLS with a supplied water shape against CLS, and indirect IOT against PLS from six calibration blends. |
| [demoNonlinearModels](demoNonlinearModels.m) | Beer extract from full spectra: global PLS against locally weighted PLS, a random forest (out-of-bag error, permutation importance) and gradient boosting on the test beers. |
| [demoNeuralNetworks](demoNeuralNetworks.m) | Beer extract: PLS against an MLP on PCA scores and a 1-D CNN (training history, early stopping), and autoencoder reconstruction error (dense and convolutional) as a novelty score. |

## Run and inspect results

```matlab
report = runDemos(Names="demoSNV",Visible="off",PauseBetweenSteps=false);
web(fullfile("artifacts","demos","index.html"))
report = runDemos(Names={'demoEMSC','demoOutlierDiagnostics'}, ...
    Visible='on',CloseFigures=false);
```

Each callable demo returns `Name`, `Status`, `Figures`, `Metrics` and `Note`;
some also return fitted values. Each gallery walkthrough opens on its first step.
Expand a step to revisit its code, observations and captured figures.
The runner saves `demo_report.json`, PNGs
and searchable `index.html` under `artifacts/demos/`, or `OutputFolder`.
It closes figures created during its run by default and restores the
caller's MATLAB path. Reported seconds include plotting, export, JIT and I/O;
they are not numerical-kernel benchmarks. Static PNG exports omit MATLAB UI
controls, while the live figures retain their selectors and callbacks.

Figures use the light theme, Viridis continuous values and tab10 categories.
Serial native routes use base MATLAB. Selected MATLAB estimator and
explanation routes use Statistics and Machine Learning Toolbox. Parallel
examples can use PCT; documented serial/automatic fallbacks remain available.
Optional missing products produce explicit skips where supported rather
than substituting a different algorithm.

Beer, iris, corn and Dorrit studies are bundled as numeric
resources through `patworks.datasets.loadStudy`; the coffee and fermentation
CSV studies remain available. Author credits and exact data identities are
in [the public-study notice](../third_party/PUBLIC_STUDIES_NOTICE.md).
Representative generated spectra use local random streams, known nuisance
components and grouped replicates. Learned preprocessing is fitted within
training splits. Cleaner plots alone do not establish predictive improvement;
illustrative component counts and holdouts are not deployment claims.

The source targets MATLAB R2026b. Historical release records describe the
published demos. The revised walkthroughs need a fresh desktop and batch run.
[Release records](https://github.com/JeppeHagedorn/patworks/blob/main/docs/history/RELEASE.md)
