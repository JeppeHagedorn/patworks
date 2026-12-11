% PATworks Toolbox
% Version 0.20.0 (R2026b) 07-Dec-2026
%
% Native chemometrics, spectral preprocessing, model validation,
% analytical method performance, and interactive R2026b diagnostics.
%
% Core Workflow & Composition
%   patworks.setup                  - Add PATworks to the MATLAB path for this session
%   patworks.version                - PATworks version as text, for example "0.20.0"
%   patworks.GettingStarted         - Run the introductory preprocessing and PLS selection walkthrough
%   patworks.Transformer            - Base class for preprocessing steps: fit once, then transform
%   patworks.Pipeline               - Chain preprocessing steps and an optional final model
%   patworks.SpectralData           - Spectra with their axis, responses and sample metadata
%   patworks.Curation               - Record of excluded scans (with reasons) and cut axis ranges; apply it, or write it as code
%   patworks.plot                   - One-call plots with a standard look and output (spectra, scores, loadings, biplot, correlationLoadings, loadingsHeatmap, predicted, ...)
%   patworks.compose                - Preprocess column blocks differently (ColumnTransformer), join preprocessings (FeatureUnion), use MATLAB SVM/trees (MatlabEstimator)
%
% Spectral Preprocessing, Transfer & Augmentation
%   patworks.preprocessing          - Unified baseline (AirPLS, ArPLS, AsLS, SNIP, top-hat, I-ModPoly, BEADS, spline, rubberband), measured backgrounds (BackgroundFit), scatter and path length (SNV, RNV, MSC, EMSC, EISC, OPLEC, VSN), SavGol/Whittaker/P-spline/wavelet/LOWESS/Gaussian/Hampel/ModifiedSinc smoothing & derivatives, scaling/normalization (MeanCenter, StandardScaler, Pareto, PQN), OSC/OPLSFilter/EPO/GLSW orthogonalization, intensity conversion, RangeSelector (one range or several axis Ranges)/IndexSelector, and imputation
%   patworks.adaptation             - Move a model to another instrument: map spectra (DirectStandardization, PiecewiseDirectStandardization, SpectralSpaceTransform, CanonicalCorrelationTransfer), project out instrument effects (TransferOrthogonalProjection, DynamicOrthogonalProjection), standardise spectra to a reference temperature (LoadingSpaceStandardization), align axes (SpectralRegistration, PiecewiseSpectralRegistration, XAxisInterpolator), per-call functions (MetadataFunctionTransformer, subtractReference, divideByReference, scaleByFactor, addOffset)
%   patworks.augmentation           - Add random variation to training spectra: AddNoise, BaselineShift, SpectrumScale, ScatterShift, GaussianBroadening, IndexShift, FractionalShift; seedGlobalRandomState
%
% Decomposition, Modeling & Feature Selection
%   patworks.decomposition          - Summarise and explore spectra: PCA, RobustPCA, SparsePCA, RotatedPCA/orthomax, MCR-ALS pure spectra, UMAP and TSNE maps, KernelPCA, neural Autoencoder and convolutional ConvAutoencoder (latent codes, reconstruction error)
%   patworks.multiway               - Three-way data (EEM, batches): PARAFAC, Tucker, unfolded MultiwayPCA, NPLS regression; uncertainty-weighted MLPCA
%   patworks.regression             - Predict responses from spectra: PLS, PCR, MLR; robust HuberPLS, RobustPLS; mixtures CLS, PACLS, bayesianCLS, SBC; SPORT, MultiBlockRegressor; DomainInvariantPLS, correctBias; PredictionEnsemble, SplitConformalRegressor intervals; nonlinear LocallyWeightedPLS, KernelPLS, RandomForest, GradientBoosting, KNN; kernel models SVR, GaussianProcess (with predictive SD), LSSVM; neural networks MLP, CNN1D (native, optional Deep Learning Toolbox backend)
%   patworks.classification         - Assign classes: PLSDA (nearest class), SIMCA (accept or reject each class), SVMDA (C- and nu-support vector machines, Platt probabilities); RandomForest, GradientBoosting, KNN, DiscriminantAnalysis (LDA, QDA, RDA); neural networks MLP, CNN1D
%   patworks.featureSelection       - Select wavelengths: PLS importance refitted per fold (FoldPLSSelector), interval PLS refitted per fold (IntervalPLSSelector) or from a fitted model (VIPSelector, SRSelector), CARSSelector, MCUVESelector, RecursivePLSSelector, CovSelSelector for several responses, SPASelector for low collinearity
%
% Model Selection, Metrics & Method Validation
%   patworks.modelSelection         - Make CV folds, cross-validate a model, choose preprocessing and LVs (plsPathSearch, screenPLS and screenPLSDA with screeningPlan, gridSearch, interval searches), validate a search (nestedValidate), bootstrap and permutation tests (plsCVWorkflow for a fast PLS permutation test), selection stability (plsSelectionWorkflow for a fast PLS selection), pick samples to assay
%   patworks.metrics                - Prediction errors (rmse, sep, syx, slope, r2, ...), class scores, per-class sensitivity, specificity, precision and F1 also per SIMCA class model (classificationReport), error tables (regressionStatistics), paired model comparison and randomisation test, detection performance and limits, spectral distances, neighbourhood scores of maps (trustworthiness)
%   patworks.report                 - One-call calibration and classification reports, and a Report builder (HTML, JSON, Markdown, PDF)
%   patworks.validation             - Assess an analytical method's accuracy, precision and range (plot, app, report), simulate instrument errors in predictions, export model, validation and comparison reports
%
% Diagnostics, Monitoring, DoE, I/O & Datasets
%   patworks.outliers               - Fitted detector objects with limits that flag unusual samples (fit/predict): T2 (HotellingT2), Q (QResiduals), DModX, Leverage, StudentizedResiduals, Cook's distance (CooksDistance), one-class SVM novelty detection (OneClassSVM), Monte Carlo CV outlier map (mccvOutlierMap); T² ellipse of two score components (scoreEllipse)
%   patworks.diagnostics            - Functions that return diagnostic numbers for a fitted model, no GUI needed: Q/T2 paths over LVs (latentDiagnostics), Q/T2 contributions per variable (modelContributions), PLS inner relations (plsInnerRelations), Cook's distance and leverage (regressionInfluence), per-sample leverage/residual/Q/T2/Cook's table of a PLS model (sampleDiagnostics), workflow summary as struct/JSON (summarizeWorkflow)
%   patworks.inspect                - Explore a fitted PCA or PLS model on SpectralData: linked figures, a click selects a sample in all of them, any two diagnostics against each other
%   patworks.inspector              - Explore fitted models in linked figures (PCAInspector, PLSInspector, PreprocessingInspector, ScreeningInspector); per-sample diagnostics table and diagnostic scatter; Q/T2 contributions and paths, inner relations, Cook's distance, workflow summary
%   patworks.app                    - App windows that hand back PATworks objects (experimental): Data curates spectra (cut ranges, exclude scans with reasons) and returns the data and its Curation; Preprocessing builds a recipe on live spectra (test rows shown transformed by the calibration fit, bypass, save and load) and returns the Pipeline (pick waits for it); CVScheme chooses and checks a cross-validation scheme; VariableSelection runs selectors inside the CV folds, shows selection frequency and the CV error with and without, and returns a selector step or fixed ranges; Model cross-validates any catalogue regressor (PLS, PCR, LS-SVM, k-NN) over its tuning grid and returns the unfitted and fitted Pipeline and the CV result; Explore shows PCA scores, UMAP or t-SNE maps, loadings and T² vs Q; Classification cross-validates a catalogue classifier (PLS-DA, SIMCA, SVM-DA, k-NN) over its tuning grid with confusion matrix, per-class report and Coomans/score plots, and returns the unfitted and fitted Pipeline, the CV result and the reports; undo, shortcuts, Copy as code
%   patworks.app.Data               - Curate spectra (experimental): cut axis ranges, exclude scans with a reason; returns the data and its Curation
%   patworks.app.Preprocessing      - Build a preprocessing recipe on live spectra (experimental): test rows transformed by the calibration fit; returns the Pipeline
%   patworks.app.CVScheme           - Choose and inspect a cross-validation scheme (experimental): sample-by-split map, group and replicate leakage check, y per test set, compare two schemes; returns the splits, their checks and the makeSplits options
%   patworks.app.VariableSelection  - Run variable selectors inside the CV folds (experimental): selection frequency, CV error with and without; returns the selector or RangeSelector step and the recipe ending in it
%   patworks.app.Model              - Cross-validate a catalogue regressor over its tuning grid (experimental): lowest RMSECV and van der Voet suggestions; returns the Pipeline, its fit and the CV
%   patworks.app.Explore            - Explore a data set (experimental): PCA scores with the T² ellipse, UMAP or t-SNE map, loadings, T² vs Q; models fitted on calibration rows, selection linked across views and handed back
%   patworks.app.Classification     - Cross-validate a catalogue classifier over its tuning grid (experimental): confusion matrix, per-class report, Coomans and score plots; returns the Pipeline, its fit, the CV and the reports
%   patworks.app.WorkflowState      - The decisions of an app workflow without graphics (experimental): curation, splits, recipe, selection, model; stale stages by input stamps (several windows at once); one script that reproduces every stage; MAT save and load
%   patworks.app.Workbench          - One workflow across the app windows (experimental): stages with status and summary, several windows open at once, undoable hand-offs, stale stages in coral, the assembled script
%   patworks.explain                - Explain a fitted model: permutation importance, Shapley values, PDP/ICE and ALE, MATLAB shapley/lime bridge
%   patworks.detection              - Find known materials in spectral images (iterativeTargetDetection), net analyte signal, SAM/GSAM/ACE similarity, streaming RX anomalies, pure-pixel unmixing
%   patworks.monitoring             - Watch a running model: EWMA/CUSUM residual charts, batch-shift checks (BatchMonitor), two-sample MMD test, blend end point (movingBlockSD), process variogram and sampling error (variogram), replay and trace reference-scan runs
%   patworks.plotting               - Lower-level plot classes used by the inspectors (use patworks.plot for figures); linked interactive views (InfluenceExplorer, LatentDiagnosticsPlot, OutlierTriagePlot, SelectionLink); designSpaceMC, MCCV and target-detection maps
%   patworks.doe                    - Plan experiments (design, FactorSchema, run sheets), fit response surfaces, rank candidates by desirability, map the design space (designSpaceMC), ASCA
%   patworks.io                     - Read spectra from JCAMP-DX, SPC, OPUS, MRSpectra, tidy-table and text files (importSpectra, readJCAMP, readTable, readSPC, readOPUS, readMRSpectra); check axis and units at prediction (FeatureSchema)
%   patworks.datasets               - Load a bundled study as SpectralData (load) or plain arrays (loadStudy): beer, corn, tablets, barley, straw, glucose, dorrit, iris; coffee, fermentation and local granule loaders
%   patworks.utils                  - List what has a chemotools counterpart (allEstimators, allFunctions, allDisplays)
