# PATworks method and native model inventory

Generated **2026-11-19** from the maintained source. The original [Chemotools Methods index](https://chemotools.org/methods/index.html) is credited through verified cached snapshots dated **2026-11-03**. Regeneration without `--refresh` does not check for newer upstream changes.

Current MATLAB mappings cover 69 of 69 listed symbols (64 classes and 5 helpers). PATworks-native extensions are listed separately, preserving the original 54-estimator discovery contract and author/source provenance.

## Original method categories

| Category | Classes | Helpers | Current implementation files present |
|---|---:|---:|---|
| augmentation | 6 | 0 | Yes |
| preprocessing | 30 | 0 | Yes |
| feature_selection | 4 | 0 | Yes |
| outliers | 5 | 0 | Yes |
| plotting | 10 | 0 | Yes |
| inspector | 3 | 0 | Yes |
| physics | 1 | 0 | Yes |
| adaptation | 5 | 5 | Yes |

The [machine-readable inventory](METHODS_COVERAGE.json) retains each original symbol, credited source URL, captured documentation signatures, snapshot hashes, source-reference fixture IDs and current demo constructor locations.

## Native model and workflow additions

These maintained additions execute native numeric MATLAB code. Serial native algorithms need no PLS_Toolbox or DataSet installation. The explicit `MatlabEstimator` adapter requires the named MathWorks product; optional parallel scheduling requires Parallel Computing Toolbox.

| Native addition | Interface types | Demonstrations with literal constructor calls |
|---|---|---|
| [Pipeline](../+patworks/Pipeline.m) | transformer | [demoBeerSPORT](../examples/demoBeerSPORT.m), [demoBeerTuning](../examples/demoBeerTuning.m), [demoCARSSelection](../examples/demoCARSSelection.m), [demoCoffeePLSDA](../examples/demoCoffeePLSDA.m), [demoCovSelSelection](../examples/demoCovSelSelection.m), [demoEcosystem](../examples/demoEcosystem.m), [demoFermentationPLS](../examples/demoFermentationPLS.m), [demoFoldSelection](../examples/demoFoldSelection.m), [demoHandoffExpansion](../examples/demoHandoffExpansion.m), [demoInnerRelations](../examples/demoInnerRelations.m), [demoMatlabModels](../examples/demoMatlabModels.m), [demoPCAInspection](../examples/demoPCAInspection.m), [demoPLSValidation](../examples/demoPLSValidation.m), [demoPairedModelComparison](../examples/demoPairedModelComparison.m), [demoParallelWorkflows](../examples/demoParallelWorkflows.m), [demoPreprocessingWorkflow](../examples/demoPreprocessingWorkflow.m), [demoSearchExecution](../examples/demoSearchExecution.m), [demoSpectralDiagnostics](../examples/demoSpectralDiagnostics.m), [demoSpectralExplainability](../examples/demoSpectralExplainability.m), [demoWavelengthSelection](../examples/demoWavelengthSelection.m) |
| [PiecewiseSpectralRegistration](../+patworks/+adaptation/PiecewiseSpectralRegistration.m) | transformer | [demoLocalSpectralPreprocessing](../examples/demoLocalSpectralPreprocessing.m) |
| [SpectralRegistration](../+patworks/+adaptation/SpectralRegistration.m) | transformer | [demoHandoffExpansion](../examples/demoHandoffExpansion.m) |
| [SIMCA](../+patworks/+classification/SIMCA.m) | classifier | [demoModelExpansion](../examples/demoModelExpansion.m), [demoNativeModels](../examples/demoNativeModels.m) |
| [SVMDA](../+patworks/+classification/SVMDA.m) | classifier | [demoNativeModels](../examples/demoNativeModels.m) |
| [ColumnTransformer](../+patworks/+compose/ColumnTransformer.m) | transformer | [demoEcosystem](../examples/demoEcosystem.m) |
| [FeatureUnion](../+patworks/+compose/FeatureUnion.m) | transformer | [demoEcosystem](../examples/demoEcosystem.m) |
| [MatlabEstimator](../+patworks/+compose/MatlabEstimator.m) | classifier, regressor | [demoMatlabModels](../examples/demoMatlabModels.m), [demoParallelWorkflows](../examples/demoParallelWorkflows.m), [demoSpectralExplainability](../examples/demoSpectralExplainability.m) |
| [MCR](../+patworks/+decomposition/MCR.m) | regressor | [demoModelExpansion](../examples/demoModelExpansion.m), [demoNativeModels](../examples/demoNativeModels.m) |
| [PCA](../+patworks/+decomposition/PCA.m) | transformer | [demoEcosystem](../examples/demoEcosystem.m), [demoInfluenceExplorer](../examples/demoInfluenceExplorer.m), [demoMatlabModels](../examples/demoMatlabModels.m), [demoOutliers](../examples/demoOutliers.m), [demoPCAInspection](../examples/demoPCAInspection.m), [demoPlotGallery](../examples/demoPlotGallery.m), [demoSelectionExpansion](../examples/demoSelectionExpansion.m) |
| [RobustPCA](../+patworks/+decomposition/RobustPCA.m) | transformer | [demoModelExpansion](../examples/demoModelExpansion.m) |
| [RotatedPCA](../+patworks/+decomposition/RotatedPCA.m) | transformer | No literal demo constructor recorded |
| [RotatedPredictor](../+patworks/+decomposition/RotatedPredictor.m) | transformer | No literal demo constructor recorded |
| [SparsePCA](../+patworks/+decomposition/SparsePCA.m) | transformer | — |
| [TSNE](../+patworks/+decomposition/TSNE.m) | transformer | [demoNativeModels](../examples/demoNativeModels.m) |
| [UMAP](../+patworks/+decomposition/UMAP.m) | transformer | [demoNativeModels](../examples/demoNativeModels.m) |
| [ResponseSurfaceModel](../+patworks/+doe/ResponseSurfaceModel.m) | regressor | No literal demo constructor recorded |
| [CARSSelector](../+patworks/+featureSelection/CARSSelector.m) | transformer, selector | [demoCARSSelection](../examples/demoCARSSelection.m) |
| [CovSelSelector](../+patworks/+featureSelection/CovSelSelector.m) | transformer, selector | [demoCovSelSelection](../examples/demoCovSelSelection.m) |
| [FoldPLSSelector](../+patworks/+featureSelection/FoldPLSSelector.m) | transformer, selector | [demoFoldSelection](../examples/demoFoldSelection.m), [demoPairedModelComparison](../examples/demoPairedModelComparison.m), [demoWavelengthSelection](../examples/demoWavelengthSelection.m) |
| [MCUVESelector](../+patworks/+featureSelection/MCUVESelector.m) | transformer, selector | No literal demo constructor recorded |
| [SPASelector](../+patworks/+featureSelection/SPASelector.m) | transformer, selector | [demoWavelengthSelection](../examples/demoWavelengthSelection.m) |
| [FeatureSchema](../+patworks/+io/FeatureSchema.m) | transformer | [demoHandoffExpansion](../examples/demoHandoffExpansion.m), [demoSpectralReaders](../examples/demoSpectralReaders.m) |
| [BatchMonitor](../+patworks/+monitoring/BatchMonitor.m) | outlier | [demoFutureBatchMonitoring](../examples/demoFutureBatchMonitoring.m) |
| [ResidualControlChart](../+patworks/+monitoring/ResidualControlChart.m) | outlier | [demoResidualMonitoring](../examples/demoResidualMonitoring.m) |
| [MLPCA](../+patworks/+multiway/MLPCA.m) | transformer | [demoMultiwayModels](../examples/demoMultiwayModels.m) |
| [MultiwayPCA](../+patworks/+multiway/MultiwayPCA.m) | transformer | [demoModelExpansion](../examples/demoModelExpansion.m) |
| [NPLS](../+patworks/+multiway/NPLS.m) | regressor, transformer | [demoMultiwayModels](../examples/demoMultiwayModels.m) |
| [PARAFAC](../+patworks/+multiway/PARAFAC.m) | transformer | [demoMultiwayModels](../examples/demoMultiwayModels.m) |
| [Tucker](../+patworks/+multiway/Tucker.m) | transformer | [demoMultiwayModels](../examples/demoMultiwayModels.m) |
| [BlockScaler](../+patworks/+preprocessing/BlockScaler.m) | transformer | No literal demo constructor recorded |
| [CenteredVectorNormalizer](../+patworks/+preprocessing/CenteredVectorNormalizer.m) | transformer | No literal demo constructor recorded |
| [FeatureModeScaler](../+patworks/+preprocessing/FeatureModeScaler.m) | transformer | No literal demo constructor recorded |
| [FittedImputer](../+patworks/+preprocessing/FittedImputer.m) | transformer | [demoModelExpansion](../examples/demoModelExpansion.m) |
| [GLSW](../+patworks/+preprocessing/GLSW.m) | transformer | [demoModelExpansion](../examples/demoModelExpansion.m) |
| [GroupCenter](../+patworks/+preprocessing/GroupCenter.m) | transformer | No literal demo constructor recorded |
| [HampelFilter](../+patworks/+preprocessing/HampelFilter.m) | transformer | [demoLocalSpectralPreprocessing](../examples/demoLocalSpectralPreprocessing.m) |
| [MeanCenter](../+patworks/+preprocessing/MeanCenter.m) | transformer | [demoPreprocessingWorkflow](../examples/demoPreprocessingWorkflow.m) |
| [MinMaxScaler](../+patworks/+preprocessing/MinMaxScaler.m) | transformer | [demoEcosystem](../examples/demoEcosystem.m) |
| [PQN](../+patworks/+preprocessing/PQN.m) | transformer | No literal demo constructor recorded |
| [PoissonScaler](../+patworks/+preprocessing/PoissonScaler.m) | transformer | No literal demo constructor recorded |
| [SIMCADerivative](../+patworks/+preprocessing/SIMCADerivative.m) | transformer | No literal demo constructor recorded |
| [SpectralBandFeatures](../+patworks/+preprocessing/SpectralBandFeatures.m) | transformer | [demoLocalSpectralPreprocessing](../examples/demoLocalSpectralPreprocessing.m) |
| [StandardScaler](../+patworks/+preprocessing/StandardScaler.m) | transformer | [demoCoffeePLSDA](../examples/demoCoffeePLSDA.m), [demoEcosystem](../examples/demoEcosystem.m), [demoFermentationPLS](../examples/demoFermentationPLS.m), [demoHandoffExpansion](../examples/demoHandoffExpansion.m), [demoInnerRelations](../examples/demoInnerRelations.m), [demoPCAInspection](../examples/demoPCAInspection.m), [demoPLSValidation](../examples/demoPLSValidation.m), [demoParallelWorkflows](../examples/demoParallelWorkflows.m), [demoPreprocessingWorkflow](../examples/demoPreprocessingWorkflow.m), [demoScaling](../examples/demoScaling.m), [demoSearchExecution](../examples/demoSearchExecution.m), [demoSpectralExplainability](../examples/demoSpectralExplainability.m) |
| [SubsetSNV](../+patworks/+preprocessing/SubsetSNV.m) | transformer | No literal demo constructor recorded |
| [VSN](../+patworks/+preprocessing/VSN.m) | transformer | [demoVSN](../examples/demoVSN.m) |
| [VastScaler](../+patworks/+preprocessing/VastScaler.m) | transformer | No literal demo constructor recorded |
| [BiasCorrectedRegressor](../+patworks/+regression/BiasCorrectedRegressor.m) | regressor | No literal demo constructor recorded |
| [CLS](../+patworks/+regression/CLS.m) | regressor | [demoModelExpansion](../examples/demoModelExpansion.m), [demoNativeModels](../examples/demoNativeModels.m) |
| [DomainInvariantPLS](../+patworks/+regression/DomainInvariantPLS.m) | regressor | [demoCornDomainTransfer](../examples/demoCornDomainTransfer.m) |
| [HuberPLS](../+patworks/+regression/HuberPLS.m) | regressor, transformer | No literal demo constructor recorded |
| [MLR](../+patworks/+regression/MLR.m) | regressor | [demoNativeModels](../examples/demoNativeModels.m) |
| [MultiBlockRegressor](../+patworks/+regression/MultiBlockRegressor.m) | regressor | [demoMultiBlockExpansion](../examples/demoMultiBlockExpansion.m) |
| [PCR](../+patworks/+regression/PCR.m) | regressor, transformer | [demoNativeModels](../examples/demoNativeModels.m) |
| [PredictionEnsemble](../+patworks/+regression/PredictionEnsemble.m) | regressor | [demoUncertaintyFusion](../examples/demoUncertaintyFusion.m) |
| [RobustPLS](../+patworks/+regression/RobustPLS.m) | regressor, transformer | [demoModelExpansion](../examples/demoModelExpansion.m) |
| [SBC](../+patworks/+regression/SBC.m) | regressor | — |
| [SPORT](../+patworks/+regression/SPORT.m) | regressor | [demoBeerSPORT](../examples/demoBeerSPORT.m) |
| [SplitConformalRegressor](../+patworks/+regression/SplitConformalRegressor.m) | regressor | [demoUncertaintyFusion](../examples/demoUncertaintyFusion.m) |

NPLS keeps separate tensor-mode covariance factors and a fitted interaction core; MLPCA uses explicit entrywise measurement uncertainties. RobustPCA and RobustPLS implement ROBPCA/RSIMPLS natively from the published papers. See [NPLS](NPLS.md), [MLPCA](MLPCA.md), [robust models](ROBUST_MODELS.md), [native models](NATIVE_MODELS.md) and [VSN](VSN.md) for algorithm scope, author credits and limitations.

## Evidence boundaries

Linked demo report: `artifacts/014_validation/gallery_all/demo_report.json`. Its exact SHA256 is recorded in JSON. Existing runtime evidence can predate the scanned source; this generator does not run MATLAB or infer source freshness from a matching name.

The historical release and focused validation records retained in JSON describe their original runs. They are not a new validation of the current toolbox. Current release validation is reported separately by the release gate.

A source constructor call is static coverage, rather than proof that every branch, fit or option ran. Mappings and fixture counts do not establish exhaustive numerical parity. One-based indexing, value fitting, explicit metadata and MATLAB graphics are documented adaptations. No external engine is selected to fill a missing native method.

## Regenerate

```powershell
python -B tools/auditMethods.py --check
python -B tools/auditDemoCoverage.py
python -B -m unittest discover -s tools -p test_auditMethods.py
```

Use `--runtime-report PATH` to link a specific completed `runDemos` report. Use `--refresh` only when intentionally refreshing the public website snapshots. Offline checks verify cached HTTP status, exact bytes and SHA256 against the manifest. They fail on missing mappings, malformed inventory, unreviewed source supplements, category disagreement, missing declared evidence or snapshot drift.
