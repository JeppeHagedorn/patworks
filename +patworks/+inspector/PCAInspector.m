classdef PCAInspector < patworks.inspector.internal.ModelInspector
    %PCAInspector - Inspect fitted PCA models without refitting preprocessing
    %   OBJ = PCAInspector(MODEL,XTRAIN,YTRAIN) retains a fitted native PCA
    %   or pipeline and calibration spectra. Optional YTRAIN colors plots.
    %
    %   OBJ = PCAInspector(...,XTest=X,YTest=Y,XVal=XV,YVal=YV,XAxis=A)
    %   adds external datasets and original feature coordinates. Confidence
    %   defaults to 0.95. Metadata routes metadata-dependent fitted steps.
    %   StepNames optionally names the fitted preprocessing prefix.
    %
    %   PCAInspector functions:
    %       getScores, getLoadings, getExplainedVarianceRatio - Model arrays
    %       getLatentScores, getLatentLoadings - Shared latent-model getters
    %       getLatentExplainedVariance, latentSummary - Variance and limits
    %       getDataset, getPreprocessedData - Raw and fitted-prefix data
    %       getPreprocessedXAxis, getPreprocessedMetadata - Feature axes
    %       summary - Return complete model and variance summary structures
    %       inspect, inspectSpectra - Create native MATLAB diagnostic figures
    %       createLatentScoresFigures, createLatentLoadingsFigure - Factors
    %       createLatentVarianceFigure, createLatentDistanceFigure - Limits
    %       createInfluenceExplorer - Linked sample/contribution selection
    %       closeFigures - Close figures owned by this inspector
    %
    %   Components use one-based MATLAB indices. Default sample coordinates
    %   and missing feature coordinates retain zero-based source values.
    %   Data/model properties are read-only; caches and figure tracking are
    %   handle state. Summary returns native structures with PascalCase fields.
    %
    %   See also PLSInspector, PreprocessingInspector,
    %       patworks.decomposition.PCA

    methods
        function obj = PCAInspector(model, XTrain, YTrain, options)
            arguments
                model
                XTrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                YTrain = []
                options.XTest = []
                options.YTest = []
                options.XVal = []
                options.YVal = []
                options.XAxis = []
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0), ...
                    mustBeLessThan(options.Confidence,1)} = 0.95
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.StepNames = []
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
            %   or a cell vector of views. Visible='off' supports batch work.
            %
            %   See also inspectSpectra, InspectorPlotConfig, closeFigures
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
                options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = 'on'
            end
            names = obj.datasetNames(dataset);
            colorBy = options.ColorBy;
            if isempty(colorBy) && numel(names) == 1
                colorBy = "y";
            end
            obj.closeFigures();
            config = options.PlotConfig;
            components = options.LoadingsComponents;
            if isempty(components)
                components = 1:obj.NumComponents;
            end
            figures = obj.createLatentScoresFigures(dataset,options.ComponentsScores, ...
                ColorBy=colorBy,AnnotateBy=options.AnnotateBy, ...
                FigSize=config.ScoresFigSize,ColorMode=options.ColorMode, ...
                Visible=options.Visible);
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
            obj.trackFigures(figures);
        end
    end
end
