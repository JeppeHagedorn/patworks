# Learn PATworks by doing

Choose a question below and copy its `open` command into MATLAB R2026b.
Run the sections in order in the Live Editor. Each lesson leaves
`learnResult` in the workspace. Its fields contain the results to inspect.
Use the page's Find command to search for a dataset, method or lesson name.

## Pick a starting point

| I want to | Start with | Then try |
| --- | --- | --- |
| Understand a spectral dataset | `open exploreDatasets` | [Read the axis and sample roles](DATA.md) |
| Build my first calibration | `open beerPreprocessing` | `open beerPLSCalibration` |
| Check whether a model generalizes | `open glucoseValidationDesign` | [Plan validation](MODEL_SELECTION.md) |
| Work with incomplete spectra | `open beerMissingBands` | `open beerImputationCheck` |
| Classify samples | `open coffeeClassification` | `open coffeeSVMTuning` |
| Explain a prediction | `open beerExplainingPredictions` | [Explainability](EXPLAINABILITY.md) |
| Find the best setting of a process | `open experimentalDesignPlanning` | `open experimentalOptimization` |
| Hand a calibration to a colleague | `open tabletsFromModelToReport` | [Reports](REPORTS.md) |

## Find a lesson on your installation

An installed toolbox includes the lessons on the path. From a checkout,
run `patworks.setup` at the repository root and add only the lesson folder
with `addpath(fullfile(pwd,'examples','learn'))`. Check the resolved file
with `which beerMissingBands -all` if MATLAB opens an older copy.

Try a short lesson without opening an editor. The first table identifies
the hidden wavelengths. The next one compares two ways of handling the
gaps. Read [Missing values in PCA and PLS](MISSING_DATA.md) for the method
calls and the warnings that merit investigation.

```matlab
root = fileparts(fileparts(which("patworks.version")));
run(fullfile(root,"examples","learn","beerMissingBands.m"))
disp(learnResult.Comparison)
```

## Look up a method while working

Use `help patworks.regression.PLS` for the calling syntax in MATLAB.
For an explanation of the options, open [Models](MODELS.md).
Browse [the method catalogue](methods/README.md) to find related functions
and [the glossary](GLOSSARY.md) to interpret unfamiliar statistics.

## All lessons

| Open in MATLAB | Question or activity |
| --- | --- |
| `open exploreDatasets` | What is in each study, and how do roles, instruments and batches select data? |
| `open beerPreprocessing` | What does a correction do, and does it help prediction? |
| `open beerPLSCalibration` | How many latent variables, and what are RMSEC, RMSECV and RMSEP? |
| `open beerMissingBands` | How do scattered gaps and a lost wavelength block affect PCA and PLS? |
| `open beerImputationCheck` | Does better reconstruction inside training folds improve prediction? |
| `open beerInnerRelations` | Is each PLS component a linear X–Y relation? |
| `open beerInfluenceDiagnostics` | Which beers are unusual, and why? |
| `open beerIntervalSelection` | Which spectral region predicts extract, validated as a whole procedure? |
| `open beerSelectionStability` | Would a different set of beers pick the same region? |
| `open beerPredictionIntervals` | How wide is an honest interval (split conformal)? |
| `open beerBootstrapUncertainty` | Which wavelengths matter beyond resampling noise; JaB+ intervals. |
| `open beerPipelineScreening` | Screening preprocessing pipelines without leakage. |
| `open glucoseMonitoring` | From calibration batches to monitoring new bioreactor batches. |
| `open coffeeClassification` | Classify the origin of brewed coffee with PLS-DA. |
| `open tabletsCalibrationTransfer` | Which transfer method moves a tablet assay to a second instrument, and how many standards does it need? |
| `open cornCalibrationTransfer` | Moving a moisture model from one instrument to another (DS, PDS). |
| `open cornGLSWFiltering` | Make a calibration blind to instrument differences. |
| `open cornTransferWithoutStandards` | What can be done when no sample was measured on both instruments (DOP, di-PLS)? |
| `open cornMultiblockFusion` | Do three instruments predict better than one? |
| `open cornDeploymentMonitoring` | Is the model still on familiar ground? |
| `open fluorescenceMultiwayModels` | PARAFAC, Tucker and unfolded PCA on excitation–emission data. |
| `open experimentalDesignPlanning` | Plan the runs before you fit the response surface. |
| `open experimentalOptimization` | Which run next, and when to stop? Does going in rounds beat one plan with the same number of runs? Simulated coffee. |
| `open beerExplainingPredictions` | Do Shapley values, ALE, VIP and the regression vector tell the same story? |
| `open exploringWithEmbeddings` | When is a UMAP or t-SNE map worth making, how do you choose its settings, and what must not be read from it? |
| `open coffeeSVMTuning` | Does a tuned SVM beat PLS-DA, and can the tuning itself be trusted? |
| `open glucoseValidationDesign` | How much does the cross-validation design change the error you report? |
| `open beerSelectionUnderUncertainty` | Is the selected region real, or an artefact of this calibration set? |
| `open tabletsFromModelToReport` | How do you document a calibration so that someone else can check it: step table, pipeline diagram, search path, report and its checks? |
| `open blendCompositionWithoutCalibration` | How far do pure-component spectra get you (IOT, PACLS), and when do you need calibration blends? Simulated blends. |
| `open cornRobustCalibration` | What do a few bad references or spectra do to PLS, and do robust models help? |
| `open tabletsNeuralNetworks` | Do an MLP, an SVR or a CNN add anything to PLS, and where does the PCA or PLS compression belong? |
