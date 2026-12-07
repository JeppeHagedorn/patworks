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
| [Beer inner relations](beerInnerRelations.m) | Is each PLS component a linear X–Y relation? |
| [Beer influence diagnostics](beerInfluenceDiagnostics.m) | Which beers are unusual, and why? |
| [Beer interval selection](beerIntervalSelection.m) | Which spectral region predicts extract, validated as a whole procedure? |
| [Beer selection stability](beerSelectionStability.m) | Would a different set of beers pick the same region? |
| [Beer prediction intervals](beerPredictionIntervals.m) | How wide is an honest interval (split conformal)? |
| [Beer bootstrap uncertainty](beerBootstrapUncertainty.m) | Which wavelengths matter beyond resampling noise; JaB+ intervals. |
| [Beer pipeline screening](beerPipelineScreening.m) | Screening preprocessing pipelines without leakage. |
| [Glucose monitoring](glucoseMonitoring.m) | From calibration runs to monitoring new bioreactor runs. |
| [Coffee classification](coffeeClassification.m) | Classify the origin of brewed coffee with PLS-DA. |
| [Tablet calibration transfer](tabletsCalibrationTransfer.m) | Which transfer method moves a tablet assay to a second instrument, and how many standards does it need? |
| [Corn calibration transfer](cornCalibrationTransfer.m) | Moving a moisture model from one instrument to another (DS, PDS). |
| [Corn GLSW filtering](cornGLSWFiltering.m) | Make a calibration blind to instrument differences. |
| [Corn transfer without standards](cornTransferWithoutStandards.m) | What can be done when no sample was measured on both instruments (DOP, di-PLS)? |
| [Corn multiblock fusion](cornMultiblockFusion.m) | Do three instruments predict better than one? |
| [Corn deployment monitoring](cornDeploymentMonitoring.m) | Is the model still on familiar ground? |
| [Fluorescence landscapes](fluorescenceMultiwayModels.m) | PARAFAC, Tucker and unfolded PCA on excitation–emission data. |
| [Experimental design](experimentalDesignPlanning.m) | Plan the runs before you fit the response surface. |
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

## Scope and credits

The lessons illustrate workflows on small public studies, not deployment
performance. Fitted preprocessing stays inside calibration folds and held-out
data never tune a search; searches run serially (`NJobs=1`) so the numbers are
reproducible. Beer keeps its published calibration/test partition, corn
instrument cohorts are not time series, and the design lesson uses explicitly
simulated responses. Dataset authors and source terms are in
[the study notice](../../third_party/PUBLIC_STUDIES_NOTICE.md).
