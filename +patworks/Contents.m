% PATworks Toolbox
% Version 0.18.0 (R2026b) 02-Dec-2026
%
% Native chemometrics, spectral preprocessing, model validation,
% analytical method performance, and interactive R2026b diagnostics.
%
% Core Workflow & Composition
%   patworks.setup                  - Add the PATworks package root to the MATLAB path
%   patworks.GettingStarted         - Run the introductory native model selection workflow
%   patworks.Transformer            - Base value class for fitted spectral transformers
%   patworks.Pipeline               - Sequential preprocessing and estimator pipeline
%   patworks.SpectralData           - Spectra with axis, responses and sample metadata
%   patworks.plot                   - One-call plots with a standard look and output (spectra, scores, predicted, ...)
%   patworks.compose                - ColumnTransformer, FeatureUnion, and MatlabEstimator
%
% Spectral Preprocessing, Transfer & Augmentation
%   patworks.preprocessing          - Unified baseline (AirPLS, ArPLS, AsLS, spline, rubberband), scatter (SNV, RNV, MSC, EMSC, VSN), SavGol/Whittaker/Hampel/ModifiedSinc smoothing & derivatives, scaling/normalization (MeanCenter, StandardScaler, Pareto, PQN), OSC/OPLSFilter/EPO/GLSW orthogonalization, intensity conversion, RangeSelector/IndexSelector, and imputation
%   patworks.adaptation             - DirectStandardization, PiecewiseDirectStandardization (incl. double-window), SpectralSpaceTransform, CanonicalCorrelationTransfer, TransferOrthogonalProjection (TOP), DynamicOrthogonalProjection (DOP), spectral registration, XAxisInterpolator, and metadata functions (addOffset, subtractReference, divideByReference, scaleByFactor)
%   patworks.augmentation           - Controlled noise, baseline, scatter, broadening, and shift simulation
%
% Decomposition, Modeling & Feature Selection
%   patworks.decomposition          - PCA, RobustPCA, SparsePCA, RotatedPCA, RotatedPredictor, MCR, UMAP, TSNE, and orthomax
%   patworks.multiway               - MultiwayPCA, PARAFAC, Tucker, NPLS, and uncertainty-weighted MLPCA
%   patworks.regression             - PLS (IKPLS/SIMPLS/DSPLS), RobustPLS, HuberPLS, PCR, MLR, CLS, bayesianCLS, SPORT, SBC, DomainInvariantPLS, envelopes, ensembles, and SplitConformalRegressor
%   patworks.classification         - PLSDA, SIMCA, and native SMO SVMDA
%   patworks.featureSelection       - VIPSelector, SRSelector, SPASelector, CARSSelector, CovSelSelector, RecursivePLSSelector, MCUVESelector, and FoldPLSSelector
%
% Model Selection, Metrics & Method Validation
%   patworks.modelSelection         - Combinatorial screenPLS/stepGrid/intervalSteps, grouped/forward crossValidate, nestedValidate, plsPathSearch, intervalPLSSearch, bootstrapPCA/PLS, permutationTest, and active sample acquisition
%   patworks.metrics                - rmse, r2, sep, syx, slope, regressionStatistics, pairedModelComparison, detectionPerformance, limitOfDetection, and spectralDistance
%   patworks.validation             - Analytical method performance assessment, propagateSpectralUncertainty, UI app, and HTML/JSON/CSV evidence reports (writeModelReport, writePairedModelReport, writeValidationReport)
%
% Diagnostics, Monitoring, DoE, I/O & Datasets
%   patworks.outliers               - HotellingT2, QResiduals, Leverage, StudentizedResiduals, CooksDistance, DModX, and mccvOutlierMap
%   patworks.inspector              - PCAInspector, PLSInspector, PreprocessingInspector, ScreeningInspector, summarizeWorkflow, plsInnerRelations, regressionInfluence, latentDiagnostics, and modelContributions
%   patworks.plotting               - Viridis + tab10 interactive displays, ScreeningRatioPlot, OutlierTriagePlot, InnerRelationsPlot, InfluenceExplorer, plotBootstrapCI, plotDesignSpace, plotMCCVOutliers, and SelectionLink
%   patworks.explain                - Grouped permutationImportance, permutationShapley, partialDependence, accumulatedLocalEffects, and MathWorks XAI bridges
%   patworks.detection              - iterativeTargetDetection, fitNetAnalyteSignal, spectralSimilarity, unmixSuccessiveProjection, and StreamingRX
%   patworks.monitoring             - BatchMonitor, ResidualControlChart, kernelTwoSampleTest, and replayReferenceRun
%   patworks.doe                    - Factorial/response-surface/D-optimal design, fitResponseSurface, designSpaceMC QbD compliance, desirability, and asca
%   patworks.io                     - Native OPUS, Galactic SPC, and MRSpectra readers, importSpectra, and FeatureSchema
%   patworks.datasets               - load (SpectralData) and loadStudy (struct): bundled beer, corn, tablets, barley, straw, glucose, Dorrit, Iris, granules, coffee, and fermentation datasets
%   patworks.utils                  - Deterministic catalog discovery (allEstimators, allDisplays, allFunctions)
