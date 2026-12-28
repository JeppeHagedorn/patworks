# Learn PATworks

Short lessons, each a plain-text Live Script (`<name>.m`) for MATLAB
R2026b. Open one in the Live Editor for formatted text and inline figures, or
run it as an ordinary script; there is nothing to build. Every section asks
one question a chemometrician would ask, answers it with one or two calls and
says how to read the result. Each lesson ends with a "Recap" of what to
remember and a short "Try this" section, and leaves `learnResult` with its key
numbers in the workspace. `LearnSheetStructureTest` keeps every lesson to this
outline.

Data come from `patworks.datasets.load` as `patworks.SpectralData` (spectra,
axis, references and a sample table with roles, instruments or batches);
figures come from `patworks.plot`, one figure per call.

## Start

The installed toolbox puts `examples/learn` on the path. From a checkout, run
from the repository root:

```matlab
patworks.setup
addpath(fullfile(pwd, 'examples', 'learn'))
open exploreDatasets
```

## Lessons

| Lesson | Question |
| --- | --- |
| [A tour of the bundled datasets](exploreDatasets.m) | What is in each study, and how do roles, instruments and batches select data? |
| [Beer preprocessing](beerPreprocessing.m) | What does a correction do, and does it help prediction? |
| [Beer PLS calibration](beerPLSCalibration.m) | How many latent variables, and what are RMSEC, RMSECV and RMSEP? |
| [Missing bands](beerMissingBands.m) | How do scattered gaps and a lost wavelength block affect PCA and PLS? |
| [Check imputation](beerImputationCheck.m) | Does better reconstruction inside training folds improve prediction? |
| [Beer inner relations](beerInnerRelations.m) | Is each PLS component a linear X–Y relation? |
| [Beer influence diagnostics](beerInfluenceDiagnostics.m) | Which beers are unusual, and why? |
| [Beer interval selection](beerIntervalSelection.m) | Which spectral region predicts extract, validated as a whole procedure? |
| [Beer selection stability](beerSelectionStability.m) | Would a different set of beers pick the same region? |
| [Beer prediction intervals](beerPredictionIntervals.m) | How wide is an honest interval (split conformal)? |
| [Beer bootstrap uncertainty](beerBootstrapUncertainty.m) | Which wavelengths matter beyond resampling noise; JaB+ intervals. |
| [Beer pipeline screening](beerPipelineScreening.m) | Screening preprocessing pipelines without leakage. |
| [Glucose monitoring](glucoseMonitoring.m) | From calibration batches to monitoring new bioreactor batches. |
| [Coffee classification](coffeeClassification.m) | Classify the origin of brewed coffee with PLS-DA. |
| [Tablet calibration transfer](tabletsCalibrationTransfer.m) | Which transfer method moves a tablet assay to a second instrument, and how many standards does it need? |
| [Corn calibration transfer](cornCalibrationTransfer.m) | Moving a moisture model from one instrument to another (DS, PDS). |
| [Corn GLSW filtering](cornGLSWFiltering.m) | Make a calibration blind to instrument differences. |
| [Corn transfer without standards](cornTransferWithoutStandards.m) | What can be done when no sample was measured on both instruments (DOP, di-PLS)? |
| [Corn multiblock fusion](cornMultiblockFusion.m) | Do three instruments predict better than one? |
| [Corn deployment monitoring](cornDeploymentMonitoring.m) | Is the model still on familiar ground? |
| [Fluorescence landscapes](fluorescenceMultiwayModels.m) | PARAFAC, Tucker and unfolded PCA on excitation–emission data. |
| [Experimental design](experimentalDesignPlanning.m) | Plan the runs before you fit the response surface. |
| [Experiments in rounds](experimentalOptimization.m) | Which run next, and when to stop? Does going in rounds beat one plan with the same number of runs? Simulated coffee. |
| [Beer explaining predictions](beerExplainingPredictions.m) | Do Shapley values, ALE, VIP and the regression vector tell the same story? |
| [Exploring with embeddings](exploringWithEmbeddings.m) | When is a UMAP or t-SNE map worth making, how do you choose its settings, and what must not be read from it? |
| [Coffee SVM tuning](coffeeSVMTuning.m) | Does a tuned SVM beat PLS-DA, and can the tuning itself be trusted? |
| [Glucose validation design](glucoseValidationDesign.m) | How much does the cross-validation design change the error you report? |
| [Beer selection under uncertainty](beerSelectionUnderUncertainty.m) | Is the selected region real, or an artefact of this calibration set? |
| [Tablets: from model to report](tabletsFromModelToReport.m) | How do you document a calibration so that someone else can check it: step table, pipeline diagram, search path, report and its checks? |
| [Blend composition without calibration](blendCompositionWithoutCalibration.m) | How far do pure-component spectra get you (IOT, PACLS), and when do you need calibration blends? Simulated blends. |
| [Corn robust calibration](cornRobustCalibration.m) | What do a few bad references or spectra do to PLS, and do robust models help? |
| [Tablets neural networks](tabletsNeuralNetworks.m) | Do an MLP, an SVR or a CNN add anything to PLS, and where does the PCA or PLS compression belong? |

Start with the dataset tour and beer preprocessing and calibration; the other
lessons stand on their own.

## Add a Learn lesson

1. Start with one decision and a small dataset. Copy the outline of
   [beerMissingBands](beerMissingBands.m) for a table-based lesson. Use
   [beerPLSCalibration](beerPLSCalibration.m) for a plotted example.
2. Keep it a plain-text Live Script. State the units and validation rows.
   Make the choice before examining the test responses. Set `learnResult`
   before Recap. Give readers two changes to try and say what to compare.
3. Add a lesson row to the table above and a numbered record in
   [the curriculum](../../docs/LEARN_CURRICULUM.json). Update `NewSheetCount`.
   Keep the same filename in both places. The toolbox manifest reads this
   catalogue. The documentation builder checks every entry.
4. Add a test that recomputes an important result independently. See
   [LearnMissingDataTest](https://github.com/JeppeHagedorn/patworks/blob/main/tests/LearnMissingDataTest.m). Run the lesson
   from the checkout, then run `runtests("tests/LearnSheetStructureTest.m")`
   and the test for the new lesson.
5. Run `python tools/buildDocs.py` from the repository root to regenerate
   the [lesson finder](../../docs/LEARN.md) and MATLAB browser pages.
   Check the output with `python tools/buildDocs.py --check`.

## Scope and credits

The lessons illustrate workflows on small public studies, not deployment
performance. Fitted preprocessing stays inside calibration folds and held-out
data never tune a search; searches run serially (`NJobs=1`) so the numbers are
reproducible. Beer keeps its published calibration/test partition, corn
instrument cohorts are not time series, and the two lessons on experiments use
explicitly simulated responses. Dataset authors and source terms are in
[the study notice](../../third_party/PUBLIC_STUDIES_NOTICE.md).
