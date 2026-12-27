classdef PCAInspector < patworks.inspector.internal.ModelInspector
    %PCAInspector - Explore a fitted PCA model in linked diagnostic figures
    %   INSPECTOR = patworks.inspector.PCAInspector(MODEL, XCAL) keeps a fitted
    %   PCA model (or a Pipeline ending in one) with its calibration spectra
    %   and, optionally, test and validation spectra; nothing is refitted.
    %   inspect(INSPECTOR) opens the standard figures (scores, loadings,
    %   explained variance, Q/T² distances, spectra); createInfluenceExplorer
    %   and createLatentDiagnosticsPlot open linked views where clicking
    %   selects samples. Use it to explore a PCA model interactively; use
    %   patworks.plot.scores and patworks.plot.outlierMap for single figures.
    %
    %   INSPECTOR = patworks.inspector.PCAInspector(MODEL, D) takes the
    %   SpectralData D instead: its Samples.Role column splits it into
    %   calibration, test and validation rows (all rows are calibration rows
    %   without a Role), and the responses, axis, sample IDs and sample table
    %   come from D. patworks.inspect(MODEL, D) does this and opens inspect.
    %
    %   Inputs:
    %       MODEL - fitted PCA, RotatedPCA or SparsePCA, or a fitted Pipeline
    %               ending in one
    %       XCAL  - numeric calibration spectra, or a SpectralData D
    %       YCAL  - optional third input: values used to colour the plots
    %
    %   Options:
    %       XTest, YTest - test spectra and their colour values (XTest may
    %                      be a SpectralData)
    %       XValidation, YValidation - validation spectra and their colour values
    %       Axis         - one coordinate per raw variable, e.g. wavelengths
    %       Confidence   - confidence of the T² and Q limits (0.95)
    %       Metadata     - metadata for the fitted preprocessing (struct());
    %                      XAxisUnits also names the spectral axis of the
    %                      plots ("nm": Wavelength (nm)); a SpectralData
    %                      brings its own axis name and units
    %       StepNames    - names of the preprocessing steps in summaries
    %   Options of inspect:
    %       ComponentsScores   - score views: a component, a pair or a cell
    %       LoadingsComponents - components in the loadings figure ([] = all)
    %       VarianceThreshold  - line in the variance figure (0.95)
    %       ColorBy, AnnotateBy - "y", "sample_index" or a vector per sample;
    %                          ColorBy also takes a response name or a
    %                          column of the sample table (SpectralData)
    %       ColorMode          - "continuous" (default) or "categorical"
    %       PlotConfig         - figure sizes (InspectorPlotConfig)
    %       Visible            - "on" (default) or "off"
    %       ShowControls       - popup menus and Previous/Next buttons in the
    %                            scores figures that change the plotted
    %                            components ([] = only when Visible is "on";
    %                            true or false decides explicitly)
    %
    %   Properties: HotellingT2Limit (the T² limit of a test or validation
    %   row, HotellingT2.PredictionLimit), HotellingT2CalibrationLimit (of a
    %   calibration row, HotellingT2.CalibrationLimit), QResidualsLimit,
    %   Model, Estimator, Datasets, NumComponents, NumSamples, Axis.
    %   T² divides the scores by the sample eigenvalues (N-1 divisor); the
    %   distance figure and showDiagnostic draw the limit of each cohort
    %   (calibration rows: the calibration limit, when the train cohort is
    %   the rows the model was fitted on; other rows: the new-row limit).
    %   See the T² table in docs/DIAGNOSTICS.md.
    %
    %   Methods (dataset names are "train", "test", "val"):
    %       inspect, inspectSpectra, closeFigures - standard figure sets
    %       createLatentScoresFigures, createLatentLoadingsFigure,
    %       createLatentVarianceFigure, createLatentDistanceFigure - one figure
    %       setScoreComponents(FIG, [A B]) - show another component pair in
    %       an open scores figure (what the controls do)
    %       createInfluenceExplorer, createLatentDiagnosticsPlot - linked views
    %       getScores, getLoadings, getExplainedVarianceRatio,
    %       getPreprocessedData, getPreprocessedXAxis, summary - data
    %       diagnostics - one row per sample: scores, T², Q, responses and
    %       the sample table
    %       showDiagnostic, setDiagnosticAxes - any two of those columns
    %       against each other, chosen from menus
    %       select, clearSelection, Selection - the samples selected in
    %       every open view (a click selects, Shift-click adds or removes)
    %
    %   Notes:
    %       The inspector is a handle object; closeFigures closes the figures
    %       it opened. Guide: docs/DIAGNOSTICS.md.
    %       XAxis= is a deprecated alias of Axis= (warns once per session);
    %       the XAxis property reads Axis.
    %       XAxisLabel= (createInfluenceExplorer) is a deprecated alias of
    %       AxisLabel=, the label of the spectral axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.decomposition.PCA(NumComponents=3), cal);
    %       inspector = patworks.inspector.PCAInspector(model, cal.X, cal.Y, XTest=test.X, Axis=d.Axis);
    %       info = summary(inspector);
    %       fprintf("3 PCs explain %.1f%% of the variance\n", info.TotalVariance);
    %       figures = inspect(inspector, ["train" "test"], Visible="off");
    %       closeFigures(inspector);
    %
    %   See also patworks.inspector.PLSInspector, patworks.plot.scores,
    %   patworks.plot.outlierMap, patworks.inspector.InspectorPlotConfig

    methods
        function obj = PCAInspector(model, XTrain, YTrain, options)
            arguments
                model
                XTrain
                YTrain = []
                options.XTest = []
                options.YTest = []
                options.XValidation = []
                options.YValidation = []
                options.Axis = []
                options.XAxis   % deprecated alias of Axis
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0), ...
                    mustBeLessThan(options.Confidence,1)} = 0.95
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.StepNames = []
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.inspector.PCAInspector", []);
            if isa(XTrain,'patworks.SpectralData')
                [XTrain,YTrain,options] = patworks.inspector.internal.fromSpectralData( ...
                    XTrain,YTrain,options,"pca");
            else
                mustBeNumeric(XTrain); mustBeReal(XTrain); mustBeFinite(XTrain); mustBeNonempty(XTrain);
            end
            obj@patworks.inspector.internal.ModelInspector( ...
                model,XTrain,YTrain,options,"pca");
        end

        function scores = getScores(obj, dataset)
            %getScores - Project a retained dataset using fitted PCA factors
            %   T = getScores(OBJ,DATASET) defaults to the training dataset.
            %
            %   See also getLoadings, getExplainedVarianceRatio
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            scores = obj.getLatentScores(dataset);
        end

        function loadings = getLoadings(obj, components)
            %getLoadings - Return selected one-based PCA loading columns
            %   P = getLoadings(OBJ) returns all components, features by PCs.
            %
            %   P = getLoadings(OBJ,I) selects component columns I.
            %
            %   See also getScores, getExplainedVarianceRatio
            arguments
                obj
                components = []
            end
            loadings = patworks.inspector.internal.selectComponents( ...
                obj.Estimator.XLoadings,components);
        end

        function variance = getExplainedVarianceRatio(obj)
            %getExplainedVarianceRatio - Return retained component fractions
            %   V = getExplainedVarianceRatio(OBJ) returns one fraction per PC.
            %
            %   See also summary, getLoadings
            variance = obj.Estimator.ExplainedVarianceRatio;
        end

        function information = summary(obj)
            %SUMMARY - Return PCA dimensions, limits, and variance thresholds
            %   S = SUMMARY(OBJ) includes cumulative variance, PC1-PC3
            %   percentages, and component counts at 90, 95, and 99 percent.
            %   VarianceThresholds fields are Percent90, Percent95, Percent99.
            %
            %   See also latentSummary, getExplainedVarianceRatio
            variance = obj.getExplainedVarianceRatio();
            cumulative = cumsum(variance);
            information = obj.baseSummary();
            information.ExplainedVarianceRatio = variance;
            information.CumulativeVariance = cumulative;
            information.PCVariances = struct();
            for index = 1:min(3,obj.NumComponents)
                information.PCVariances.(['PC' num2str(index)]) = 100*variance(index);
            end
            information.TotalVariance = 100*cumulative(end);
            information.VarianceThresholds = struct();
            for threshold = [90 95 99]
                index = find(cumulative >= threshold/100,1);
                if isempty(index)
                    index = obj.NumComponents;
                end
                information.VarianceThresholds.(['Percent' num2str(threshold)]) = ...
                    struct('NumComponents',index,'ActualVariance',100*cumulative(index));
            end
        end

        function figures = inspect(obj, dataset, options)
            %INSPECT - Create all PCA diagnostic figures for selected datasets
            %   FIGS = INSPECT(OBJ,DATASET) returns a structure of figure
            %   handles. ComponentsScores accepts one-based scalar/pair views
            %   or a cell vector of views; the default is one window of
            %   PC1 against PC2. Visible='off' supports batch work.
            %   Every figure has a title. scores_k carry popup menus and
            %   Previous/Next buttons for the component on each axis when
            %   the figures are visible (ShowControls);
            %   setScoreComponents(OBJ,FIGS.scores_1,[2 3]) does the same
            %   from code. The dashed ellipse is the Hotelling T² limit of
            %   the two plotted components for a new sample.
            %   diagnostics is showDiagnostic: T² against Q, with menus for
            %   any two columns of diagnostics(OBJ). Clicking a sample in
            %   any figure selects it in all of them (see select).
            %
            %   See also inspectSpectra, InspectorPlotConfig, closeFigures,
            %       setScoreComponents
            arguments
                obj
                dataset = "train"
                options.ComponentsScores = []
                options.LoadingsComponents = []
                options.VarianceThreshold (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = 0.95
                options.ColorBy = []
                options.AnnotateBy = []
                options.PlotConfig = patworks.inspector.InspectorPlotConfig()
                options.ColorMode {mustBeTextScalar,mustBeMember(options.ColorMode,{'continuous','categorical'})} = 'continuous'
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.ShowControls = []
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            names = obj.datasetNames(dataset);
            colorBy = options.ColorBy;
            if isempty(colorBy) && numel(names) == 1
                colorBy = "y";
            end
            options.ColorMode = obj.colorModeFor(colorBy,options.ColorMode);
            obj.closeFigures();
            config = options.PlotConfig;
            components = options.LoadingsComponents;
            if isempty(components)
                components = 1:obj.NumComponents;
            end
            figures = obj.createLatentScoresFigures(dataset,options.ComponentsScores, ...
                ColorBy=colorBy,AnnotateBy=options.AnnotateBy, ...
                FigSize=config.ScoresFigSize,ColorMode=options.ColorMode, ...
                Visible=options.Visible,ShowControls=options.ShowControls);
            figures.loadings = obj.createLatentLoadingsFigure(components, ...
                FigSize=config.LoadingsFigSize,Visible=options.Visible);
            figures.variance = obj.createLatentVarianceFigure( ...
                VarianceThreshold=options.VarianceThreshold, ...
                FigSize=config.VarianceFigSize,Visible=options.Visible);
            figures.distances = obj.createLatentDistanceFigure(dataset, ...
                ColorBy=colorBy,AnnotateBy=options.AnnotateBy, ...
                FigSize=config.DistancesFigSize,ColorMode=options.ColorMode, ...
                Visible=options.Visible);
            spectra = obj.inspectSpectra(dataset,ColorBy=colorBy, ...
                FigSize=config.SpectraFigSize,ColorMode=options.ColorMode, ...
                Visible=options.Visible);
            figures = obj.merge(figures,spectra);
            figures.diagnostics = obj.showDiagnostic(Datasets=names, ...
                FigSize=config.DistancesFigSize,Visible=options.Visible, ...
                ShowControls=options.ShowControls);
            obj.trackFigures(figures);
        end
    end
end
