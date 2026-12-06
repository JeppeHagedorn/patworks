% PATworks Toolbox
% Version 0.18.0 (R2026b) 02-Dec-2026
%
% Native chemometrics, spectral preprocessing, model validation,
% analytical method performance, and interactive R2026b diagnostics.
%
% Core Workflow & Composition
%   patworks.setup                  - Add PATworks to the MATLAB path for this session
%   patworks.GettingStarted         - Run the introductory preprocessing and PLS selection walkthrough
%   patworks.Transformer            - Base class for preprocessing steps: fit once, then transform
%   patworks.Pipeline               - Chain preprocessing steps and an optional final model
%   patworks.SpectralData           - Spectra with their axis, responses and sample metadata
%   patworks.plot                   - One-call plots with a standard look and output (spectra, scores, predicted, ...)
%   patworks.compose                - Preprocess column blocks differently (ColumnTransformer), join preprocessings (FeatureUnion), use MATLAB SVM/trees (MatlabEstimator)
%
% Spectral Preprocessing, Transfer & Augmentation
%   patworks.preprocessing          - Unified baseline (AirPLS, ArPLS, AsLS, spline, rubberband), scatter (SNV, RNV, MSC, EMSC, VSN), SavGol/Whittaker/Hampel/ModifiedSinc smoothing & derivatives, scaling/normalization (MeanCenter, StandardScaler, Pareto, PQN), OSC/OPLSFilter/EPO/GLSW orthogonalization, intensity conversion, RangeSelector/IndexSelector, and imputation
%   patworks.adaptation             - Move a model to another instrument: map spectra (DirectStandardization, PiecewiseDirectStandardization, SpectralSpaceTransform, CanonicalCorrelationTransfer), project out instrument effects (TransferOrthogonalProjection, DynamicOrthogonalProjection), align axes (SpectralRegistration, PiecewiseSpectralRegistration, XAxisInterpolator), per-call functions (MetadataFunctionTransformer, subtractReference, divideByReference, scaleByFactor, addOffset)
%   patworks.augmentation           - Add random variation to training spectra: AddNoise, BaselineShift, SpectrumScale, ScatterShift, GaussianBroadening, IndexShift, FractionalShift; seedGlobalRandomState
%
% Decomposition, Modeling & Feature Selection
%   patworks.decomposition          - Summarise and explore spectra: PCA, RobustPCA, SparsePCA, RotatedPCA/orthomax, MCR-ALS pure spectra, UMAP and TSNE maps
%   patworks.multiway               - Three-way data (EEM, batches): PARAFAC, Tucker, unfolded MultiwayPCA, NPLS regression; uncertainty-weighted MLPCA
%   patworks.regression             - Predict responses from spectra: PLS, PCR, MLR; robust HuberPLS, RobustPLS; mixtures CLS, PACLS, bayesianCLS, SBC; SPORT, MultiBlockRegressor; DomainInvariantPLS, correctBias; PredictionEnsemble, SplitConformalRegressor intervals
%   patworks.classification         - Assign classes: PLSDA (nearest class), SIMCA (accept or reject each class), SVMDA (support vector machines)
%   patworks.featureSelection       - Select wavelengths: PLS importance refitted per fold (FoldPLSSelector) or from a fitted model (VIPSelector, SRSelector), CARSSelector, MCUVESelector, RecursivePLSSelector, CovSelSelector for several responses, SPASelector for low collinearity
%
% Model Selection, Metrics & Method Validation
%   patworks.modelSelection         - Make CV folds, cross-validate a model, choose preprocessing and LVs (plsPathSearch, screenPLS, gridSearch, interval searches), validate a search (nestedValidate), bootstrap and permutation tests, pick samples to assay
%   patworks.metrics                - Prediction errors (rmse, sep, syx, slope, r2, ...), class scores, error tables (regressionStatistics), paired model comparison, detection performance and limits, spectral distances
%   patworks.report                 - One-call calibration and classification reports, and a Report builder (HTML, JSON, Markdown, PDF)
%   patworks.validation             - Assess an analytical method's accuracy, precision and range (plot, app, report), simulate instrument errors in predictions, export model, validation and comparison reports
%
% Diagnostics, Monitoring, DoE, I/O & Datasets
%   patworks.outliers               - Flag unusual samples: T2 (HotellingT2), Q (QResiduals), DModX, Leverage, StudentizedResiduals, Cook's distance (CooksDistance), Monte Carlo CV outlier map (mccvOutlierMap)
%   patworks.inspector              - Explore fitted models in linked figures (PCAInspector, PLSInspector, PreprocessingInspector, ScreeningInspector); Q/T2 contributions and paths, inner relations, Cook's distance, workflow summary
%   patworks.plotting               - Viridis + tab10 interactive displays, ScreeningRatioPlot, OutlierTriagePlot, InnerRelationsPlot, InfluenceExplorer, plotBootstrapCI, plotDesignSpace, plotMCCVOutliers, and SelectionLink
%   patworks.explain                - Explain a fitted model: permutation importance, Shapley values, PDP/ICE and ALE, MATLAB shapley/lime bridge
%   patworks.detection              - Find known materials in spectral images (iterativeTargetDetection), net analyte signal, SAM/GSAM/ACE similarity, streaming RX anomalies, pure-pixel unmixing
%   patworks.monitoring             - Watch a running model: EWMA/CUSUM residual charts, batch-shift checks (BatchMonitor), two-sample MMD test, replay and trace reference-scan runs
%   patworks.doe                    - Factorial/response-surface/D-optimal design, fitResponseSurface, designSpaceMC QbD compliance, desirability, and asca
%   patworks.io                     - Native OPUS, Galactic SPC, and MRSpectra readers, importSpectra, and FeatureSchema
%   patworks.outliers               - HotellingT2, QResiduals, Leverage, StudentizedResiduals, CooksDistance, DModX, and mccvOutlierMap
%   patworks.inspector              - PCAInspector, PLSInspector, PreprocessingInspector, ScreeningInspector, summarizeWorkflow, plsInnerRelations, regressionInfluence, latentDiagnostics, and modelContributions
%   patworks.plotting               - Lower-level plot classes used by the inspectors (use patworks.plot for figures); linked interactive views (InfluenceExplorer, LatentDiagnosticsPlot, OutlierTriagePlot, SelectionLink); designSpaceMC, MCCV and target-detection maps
%   patworks.explain                - Grouped permutationImportance, permutationShapley, partialDependence, accumulatedLocalEffects, and MathWorks XAI bridges
%   patworks.detection              - iterativeTargetDetection, fitNetAnalyteSignal, spectralSimilarity, unmixSuccessiveProjection, and StreamingRX
%   patworks.monitoring             - BatchMonitor, ResidualControlChart, kernelTwoSampleTest, and replayReferenceRun
%   patworks.doe                    - Plan experiments (design, FactorSchema, run sheets), fit response surfaces, rank candidates by desirability, map the design space (designSpaceMC), ASCA
%   patworks.io                     - Read spectra from text, SPC, OPUS and MRSpectra files (importSpectra, readSPC, readOPUS, readMRSpectra); check axis and units at prediction (FeatureSchema)
%   patworks.datasets               - Load a bundled study as SpectralData (load) or plain arrays (loadStudy): beer, corn, tablets, barley, straw, glucose, dorrit, iris; coffee, fermentation and local granule loaders
%   patworks.utils                  - List what has a chemotools counterpart (allEstimators, allFunctions, allDisplays)
