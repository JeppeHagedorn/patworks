classdef ModelInspector < handle
    %ModelInspector - Share fitted-model data and diagnostic figure lifecycle
    %   Native inspectors retain snapshots of fitted value models. Only
    %   caches and owned figure handles change during inspection.
    %
    %   See also patworks.inspector.PCAInspector,
    %       patworks.inspector.PLSInspector

    properties (SetAccess = protected)
        Model
        Estimator
        Transformer = []
        Preprocessing = {}
        Datasets = struct()
        NumFeatures = 0
        NumComponents = 0
        FeatureNames = []
        Axis = []
        Confidence = 0.95
        Metadata = struct()
        StepNames = strings(1,0)
        ComponentLabel = "LV"
        ResponseNames = strings(1,0)
        ResponseUnits = strings(1,0)
    end
    properties (Dependent, SetAccess = private)
        NumFeaturesIn
        NumSamples
        HotellingT2Limit
        HotellingT2CalibrationLimit
        QResidualsLimit
        Selection
    end
    properties (Access = protected)
        PreprocessedCache = struct()
        ScoresCache = struct()
        HotellingDetectorCache = []
        QDetectorCache = []
        TrackedFigures = gobjects(0)
        SelectionMasks = struct()
        DiagnosticsCache = []
        DiagnosticLimits = struct()
        AxisText = ""   % Plot label of the raw axis ("" = the plot's own default)
    end
    events
        SelectionChanged % The selected samples changed (select, a click)
    end

    methods
        function obj = ModelInspector(model, X, y, options, kind)
            [estimator,prefix] = patworks.outliers.internal.extractModel(model);
            if patworks.outliers.internal.modelKind(estimator)~=kind || ...
                    kind=="pls" && (isa(estimator,'patworks.classification.PLSDA') || ...
                    isa(estimator,'patworks.decomposition.RotatedPredictor') && estimator.BaseKind=="plsda")
                error('patworks:inspector:InvalidModel', ...
                    'Supply a fitted model of the inspector''s model type.');
            end
            obj.Model = model;
            obj.Estimator = estimator;
            obj.Preprocessing = prefix;
            if ~isempty(prefix)
                obj.Transformer = patworks.Pipeline.fromFittedSteps(prefix);
            end
            X = patworks.internal.matrix(X);
            obj.NumFeatures = size(X,2);
            obj.Confidence = double(options.Confidence);
            obj.Metadata = options.Metadata;
            obj.FeatureNames = options.Axis;
            if isfield(options,'AxisLabel')
                obj.AxisText = string(options.AxisLabel);
            elseif isfield(obj.Metadata,'XAxisUnits')
                obj.AxisText = patworks.inspector.internal.spectralAxisLabel(obj.Metadata.XAxisUnits);
            end
            if ~isempty(options.Axis) && ...
                    (~isvector(options.Axis) || numel(options.Axis) ~= size(X,2))
                error('patworks:inspector:InvalidAxis', ...
                    'Axis must contain one coordinate per original variable.');
            end
            if isempty(options.Axis)
                obj.Axis = 1:size(X,2);
            else
                obj.Axis = reshape(options.Axis,1,[]);
                if isnumeric(obj.Axis) && ~isfield(obj.Metadata,'XAxis')
                    obj.Metadata.XAxis = obj.Axis;
                end
            end
            obj.Datasets.train = obj.buildDataset(X,y,kind == "pls",'train');
            if ~isempty(options.XTest)
                obj.Datasets.test = obj.buildDataset( ...
                    options.XTest,options.YTest,kind == "pls",'test');
            end
            if ~isempty(options.XValidation)
                obj.Datasets.val = obj.buildDataset( ...
                    options.XValidation,options.YValidation,kind == "pls",'val');
            end
            if patworks.outliers.internal.modelKind(estimator)=="pca"
                obj.NumComponents = estimator.NumComponentsFitted;
                obj.ComponentLabel = "PC";
            else
                obj.NumComponents = estimator.NumComponents;
            end
            if isa(estimator,'patworks.decomposition.RotatedPCA') || isa(estimator,'patworks.decomposition.RotatedPredictor')
                obj.ComponentLabel = "RC";
            end
            obj.StepNames = obj.resolveStepNames(options.StepNames);
            obj.attachSampleInfo(options);
        end

        function value = get.NumFeaturesIn(obj)
            value = obj.NumFeatures;
        end
        function counts = get.NumSamples(obj)
            counts = struct();
            names = fieldnames(obj.Datasets);
            for index = 1:numel(names)
                counts.(names{index}) = size(obj.Datasets.(names{index}).X,1);
            end
        end
        function value = get.HotellingT2Limit(obj)
            % T² limit of a new row (HotellingT2.PredictionLimit).
            obj.ensureDetectors();
            value = obj.HotellingDetectorCache.PredictionLimit;
        end
        function value = get.HotellingT2CalibrationLimit(obj)
            % T² limit of a calibration row (HotellingT2.CalibrationLimit).
            obj.ensureDetectors();
            value = obj.HotellingDetectorCache.CalibrationLimit;
        end
        function value = get.QResidualsLimit(obj)
            obj.ensureDetectors();
            value = obj.QDetectorCache.CriticalValue;
        end

        function data = getDataset(obj, name)
            %getDataset - Return an immutable copy of an inspector split
            %   DATA = getDataset(OBJ,NAME) returns X, Y, and Labels for
            %   "train", "test", or "val" without applying preprocessing,
            %   with SampleIDs, the Samples table and DataRows (the rows of
            %   the SpectralData the inspector was given; 1..n otherwise).
            %
            %   See also getPreprocessedData, getPreprocessedXAxis
            arguments
                obj
                name {mustBeTextScalar} = "train"
            end
            name = char(name);
            if ~isfield(obj.Datasets,name)
                error('patworks:inspector:DatasetUnavailable', ...
                    'Dataset "%s" is unavailable. Available datasets: %s.', ...
                    name,strjoin(fieldnames(obj.Datasets),', '));
            end
            data = obj.Datasets.(name);
        end

        function X = getPreprocessedData(obj, name)
            %getPreprocessedData - Apply only the fitted preprocessing prefix
            %   X = getPreprocessedData(OBJ,NAME) caches transformed rows.
            %   Inspection never refits either preprocessing or the model.
            %
            %   See also getDataset, getPreprocessedMetadata
            arguments
                obj
                name {mustBeTextScalar} = "train"
            end
            data = obj.getDataset(name);
            key = char(name);
            if ~isfield(obj.PreprocessedCache,key)
                obj.PreprocessedCache.(key) = ...
                    patworks.outliers.internal.applyPrefix( ...
                    data.X,obj.Preprocessing,obj.Metadata);
            end
            X = obj.PreprocessedCache.(key);
        end

        function metadata = getPreprocessedMetadata(obj)
            %getPreprocessedMetadata - Propagate metadata through fitted steps
            %   M = getPreprocessedMetadata(OBJ) returns current coordinates
            %   and feature labels after all fitted preprocessing steps.
            %
            %   See also getPreprocessedXAxis, getPreprocessedData
            metadata = obj.Metadata;
            for index = 1:numel(obj.Preprocessing)
                metadata = obj.Preprocessing{index}.transformMetadata(metadata);
            end
        end

        function axisValues = getPreprocessedXAxis(obj)
            %getPreprocessedXAxis - Resolve the source inspector plotting axis
            %   A = getPreprocessedXAxis(OBJ) composes fitted selector masks.
            %   Missing coordinates or other width changes use the variable
            %   indices 1..width.
            %   Composite prefixes propagate axes through transformMetadata;
            %   mixed latent blocks use indices or explicit text labels.
            %
            %   See also getPreprocessedMetadata, getPreprocessedData
            X = obj.getPreprocessedData();
            if containsComposite(obj.Preprocessing)
                metadata = obj.Metadata;
                hasTextLabels = ~isempty(obj.FeatureNames) && ...
                    ~isnumeric(obj.FeatureNames);
                if hasTextLabels
                    metadata.FeatureNames = reshape(string(obj.FeatureNames),1,[]);
                end
                for index = 1:numel(obj.Preprocessing)
                    metadata = obj.Preprocessing{index}.transformMetadata(metadata);
                end
                if isfield(metadata,'XAxis') && isvector(metadata.XAxis) && ...
                        numel(metadata.XAxis)==size(X,2)
                    axisValues = reshape(metadata.XAxis,1,[]);
                elseif hasTextLabels && isfield(metadata,'FeatureNames') && ...
                        isvector(metadata.FeatureNames) && ...
                        numel(metadata.FeatureNames)==size(X,2)
                    axisValues = reshape(metadata.FeatureNames,1,[]);
                else
                    axisValues = 1:size(X,2);
                end
                return
            end
            axisValues = obj.FeatureNames;
            if ~isempty(axisValues)
                axisValues = reshape(axisValues,1,[]);
                for index = 1:numel(obj.Preprocessing)
                    step = obj.Preprocessing{index};
                    if ismethod(step,'getSupport')
                        support = step.getSupport();
                        if numel(support) ~= numel(axisValues)
                            % A step before this selector changed the width:
                            % the names no longer line up with the mask.
                            axisValues = [];
                            break
                        end
                        axisValues = axisValues(support);
                    end
                end
            end
            if isempty(axisValues) || numel(axisValues) ~= size(X,2)
                axisValues = 1:size(X,2);
            end
        end

        function scores = getLatentScores(obj, dataset)
            %getLatentScores - Return fitted predictor-space latent scores
            %   T = getLatentScores(OBJ,DATASET) projects one dataset split.
            %
            %   See also getLatentLoadings, getLatentExplainedVariance
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            key = char(dataset);
            if ~isfield(obj.ScoresCache,key)
                if ismethod(obj.Estimator,'transformLatent')
                    obj.ScoresCache.(key) = ...
                        obj.Estimator.transformLatent(obj.getPreprocessedData(dataset));
                else
                    obj.ScoresCache.(key) = ...
                        obj.Estimator.transform(obj.getPreprocessedData(dataset));
                end
            end
            scores = obj.ScoresCache.(key);
        end

        function variance = getLatentExplainedVariance(obj)
            %getLatentExplainedVariance - Return predictor variance fractions
            %   V = getLatentExplainedVariance(OBJ) returns one value per
            %   retained component in model component order.
            %
            %   See also getLatentScores, getLatentLoadings
            if patworks.outliers.internal.modelKind(obj.Estimator)=="pca"
                variance = obj.Estimator.ExplainedVarianceRatio;
            else
                variance = obj.Estimator.ExplainedXVarianceRatio(:);
            end
        end

        function variance = getLatentYExplainedVariance(~)
            variance = [];
        end

        function loadings = getLatentLoadings(obj)
            %getLatentLoadings - Return predictor loadings, variables by factors
            %   P = getLatentLoadings(OBJ) returns all retained components.
            %
            %   See also getLatentScores, getLatentExplainedVariance
            loadings = obj.Estimator.XLoadings;
        end

        function information = latentSummary(obj)
            %latentSummary - Return component count and calibrated limits
            %   S = latentSummary(OBJ) reports training-calibrated T2 and Q
            %   limits without refitting the existing latent model:
            %   HotellingT2Limit (new rows), HotellingT2CalibrationLimit
            %   (the model's calibration rows) and QResidualsLimit.
            %
            %   See also summary, HotellingT2Limit, QResidualsLimit
            information = struct('NumComponents',obj.NumComponents, ...
                'HotellingT2Limit',obj.HotellingT2Limit, ...
                'HotellingT2CalibrationLimit',obj.HotellingT2CalibrationLimit, ...
                'QResidualsLimit',obj.QResidualsLimit);
        end

        function [fig,ax,viewer]=createInfluenceExplorer(obj,options)
            %createInfluenceExplorer - Link sample distances and contributions
            %   [FIG,AX,VIEW] = createInfluenceExplorer(OBJ) opens four
            %   linked axes using the retained calibrated model and datasets.
            %   No distance thresholds are inferred or mixed implicitly.
            %
            %   ColorBy="y" uses the first observed response. A structure
            %   with train/test/val fields supplies other color vectors.
            %   OriginalRows and IncludedRows retain explicit source IDs
            %   and input positions. closeFigures owns the created figure.
            %
            %   See also patworks.plotting.InfluenceExplorer
            arguments
                obj
                options.IncludeTest (1,1) {mustBeA(options.IncludeTest,'logical')}=true
                options.IncludeValidation (1,1) {mustBeA(options.IncludeValidation,'logical')}=true
                options.SampleIDs=[]
                options.TestSampleIDs=[]
                options.ValidationSampleIDs=[]
                options.OriginalRows=[]
                options.TestOriginalRows=[]
                options.ValidationOriginalRows=[]
                options.IncludedRows=[]
                options.TestIncludedRows=[]
                options.ValidationIncludedRows=[]
                options.Convention {mustBeTextScalar,mustBeMember(options.Convention,["native","vendor"])}="native"
                options.ContributionMode {mustBeTextScalar,mustBeMember(options.ContributionMode,["squared","signed"])}="squared"
                options.Thresholds=[]
                options.ColorBy=[]
                options.ColorMode=[]
                options.ColorbarLabel {mustBeTextScalar}="Value"
                options.AxisLabel {mustBeTextScalar}="Input feature coordinate"
                options.XAxisLabel {mustBeTextScalar}   % deprecated alias of AxisLabel
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=[12 8]
            end
            options = patworks.internal.deprecatedOption(options, "XAxisLabel", "AxisLabel", string(class(obj)) + ".createInfluenceExplorer", "Input feature coordinate");
            options.Visible = patworks.internal.onOff(options.Visible);
            if options.Convention~="native"
                error('patworks:inspector:NativeOnly', ...
                    'External contribution conventions are retired. Use Convention="native".');
            end
            useTest=options.IncludeTest && isfield(obj.Datasets,'test');
            useValidation=options.IncludeValidation && isfield(obj.Datasets,'val');
            count=1+double(useTest)+double(useValidation);
            ids=options.SampleIDs;
            if isempty(ids), ids=obj.Datasets.train.Labels; end
            axis=obj.Axis;
            if ~isnumeric(axis), axis=1:size(obj.Datasets.train.X,2); end
            settings=struct('Metadata',obj.Metadata,'Axis',axis, ...
                'AxisLabel',options.AxisLabel, ...
                'OriginalRows',options.OriginalRows,'IncludedRows',options.IncludedRows, ...
                'Convention',options.Convention,'ContributionMode',options.ContributionMode, ...
                'Thresholds',options.Thresholds,'ColorMode',options.ColorMode, ...
                'ColorbarLabel',options.ColorbarLabel);
            settings.SampleIDs=ids;
            settings.ColorBy=obj.colorValues(options.ColorBy,'train',count);
            if useTest
                settings.XTest=obj.Datasets.test.X;
                settings.TestMetadata=obj.Metadata;
                settings.TestSampleIDs=options.TestSampleIDs;
                if isempty(settings.TestSampleIDs), settings.TestSampleIDs=obj.Datasets.test.Labels; end
                settings.TestOriginalRows=options.TestOriginalRows;
                settings.TestIncludedRows=options.TestIncludedRows;
                settings.TestColorBy=obj.colorValues(options.ColorBy,'test',count);
            end
            if useValidation
                settings.XValidation=obj.Datasets.val.X;
                settings.ValidationMetadata=obj.Metadata;
                settings.ValidationSampleIDs=options.ValidationSampleIDs;
                if isempty(settings.ValidationSampleIDs), settings.ValidationSampleIDs=obj.Datasets.val.Labels; end
                settings.ValidationOriginalRows=options.ValidationOriginalRows;
                settings.ValidationIncludedRows=options.ValidationIncludedRows;
                settings.ValidationColorBy=obj.colorValues(options.ColorBy,'val',count);
            end
            args=namedargs2cell(settings);
            viewer=patworks.plotting.InfluenceExplorer(obj.Model,obj.Datasets.train.X,args{:});
            [fig,ax]=viewer.show(Visible=options.Visible,FigSize=options.FigSize);
            obj.TrackedFigures(end+1)=fig;
        end

        function closeFigures(obj)
            %closeFigures - Close every surviving figure owned by the inspector
            %   closeFigures(OBJ) frees figures from prior inspections.
            %
            %   See also inspect, inspectSpectra
            for index = 1:numel(obj.TrackedFigures)
                if isgraphics(obj.TrackedFigures(index),'figure')
                    close(obj.TrackedFigures(index));
                end
            end
            obj.TrackedFigures = gobjects(0);
        end

        function data=getLatentDiagnostics(obj,options)
            %getLatentDiagnostics - Calculate cumulative component distances
            %   DATA = getLatentDiagnostics(OBJ) uses the retained training
            %   cohort for limits and the fitted model for all geometry.
            %   Components selects component counts in requested order.
            %
            %   See also createLatentDiagnosticsPlot,
            %       patworks.diagnostics.latentDiagnostics
            arguments
                obj
                options.Components=[]
                options.IncludeTest (1,1) {mustBeA(options.IncludeTest,'logical')}=true
                options.IncludeValidation (1,1) {mustBeA(options.IncludeValidation,'logical')}=true
            end
            Xtest=[];Xval=[];testMetadata=struct();valMetadata=struct();
            if options.IncludeTest && isfield(obj.Datasets,'test')
                Xtest=obj.Datasets.test.X;
                testMetadata=diagnosticCohortMetadata(obj.Metadata, ...
                    obj.Datasets.test.Labels,[],size(Xtest,1),"test");
            end
            if options.IncludeValidation && isfield(obj.Datasets,'val')
                Xval=obj.Datasets.val.X;
                valMetadata=diagnosticCohortMetadata(obj.Metadata, ...
                    obj.Datasets.val.Labels,[],size(Xval,1),"validation");
            end
            data=patworks.diagnostics.latentDiagnostics(obj.Model,obj.Datasets.train.X, ...
                XTest=Xtest,XValidation=Xval,Components=options.Components, ...
                Metadata=obj.Metadata,TestMetadata=testMetadata,ValidationMetadata=valMetadata, ...
                Confidence=obj.Confidence);
        end

        function [fig,ax,viewer]=createLatentDiagnosticsPlot(obj,options)
            %createLatentDiagnosticsPlot - Browse Q and T2 by component count
            %   FIG = createLatentDiagnosticsPlot(OBJ) opens linked distance
            %   and sample panels. Component navigation retains selections.
            %   [FIG,AX,VIEW] also returns axes and the interactive display.
            %
            %   See also getLatentDiagnostics, createInnerRelationsPlot,
            %       patworks.plotting.LatentDiagnosticsPlot
            arguments
                obj
                options.Components=[]
                options.InitialComponent=[]
                options.IncludeTest (1,1) {mustBeA(options.IncludeTest,'logical')}=true
                options.IncludeValidation (1,1) {mustBeA(options.IncludeValidation,'logical')}=true
                options.SampleIDs=[]
                options.TestSampleIDs=[]
                options.ValidationSampleIDs=[]
                options.OriginalRows=[]
                options.TestOriginalRows=[]
                options.ValidationOriginalRows=[]
                options.Colors=[]
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=[12 7]
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            Xtest=[];Xval=[];testIDs=[];valIDs=[];testRows=[];valRows=[];
            testMetadata=struct();valMetadata=struct();
            ids=options.SampleIDs;if isempty(ids),ids=obj.Datasets.train.Labels;end
            if options.IncludeTest && isfield(obj.Datasets,'test')
                Xtest=obj.Datasets.test.X;testIDs=options.TestSampleIDs;
                testRows=options.TestOriginalRows;
                if isempty(testIDs),testIDs=obj.Datasets.test.Labels;end
                [testMetadata,testIDs,testRows]=diagnosticCohortMetadata( ...
                    obj.Metadata,testIDs,testRows,size(Xtest,1),"test");
            end
            if options.IncludeValidation && isfield(obj.Datasets,'val')
                Xval=obj.Datasets.val.X;valIDs=options.ValidationSampleIDs;
                valRows=options.ValidationOriginalRows;
                if isempty(valIDs),valIDs=obj.Datasets.val.Labels;end
                [valMetadata,valIDs,valRows]=diagnosticCohortMetadata( ...
                    obj.Metadata,valIDs,valRows,size(Xval,1),"validation");
            end
            viewer=patworks.plotting.LatentDiagnosticsPlot(obj.Model,obj.Datasets.train.X, ...
                XTest=Xtest,XValidation=Xval,Components=options.Components, ...
                InitialComponent=options.InitialComponent,Confidence=obj.Confidence, ...
                Metadata=obj.Metadata,TestMetadata=testMetadata,ValidationMetadata=valMetadata, ...
                SampleIDs=ids,TestSampleIDs=testIDs,ValidationSampleIDs=valIDs, ...
                OriginalRows=options.OriginalRows,TestOriginalRows=testRows, ...
                ValidationOriginalRows=valRows,Colors=options.Colors);
            [fig,ax]=viewer.show(Visible=options.Visible,FigSize=options.FigSize);
            obj.TrackedFigures(end+1)=fig;
        end

        function figureHandle = createLatentVarianceFigure(obj, options)
            %createLatentVarianceFigure - Plot predictor variance by component
            %   FIG = createLatentVarianceFigure(OBJ,VarianceThreshold=C)
            %   shows individual and cumulative explained variance.
            %
            %   See also createLatentLoadingsFigure, createLatentScoresFigures
            arguments
                obj
                options.VarianceThreshold (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = 0.95
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8 4]
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            plotObject = patworks.plotting.ExplainedVariancePlot( ...
                obj.getLatentExplainedVariance(),Threshold=options.VarianceThreshold);
            [figureHandle,axesHandle] = plotObject.render(Visible=options.Visible);
            title(axesHandle,'Explained Variance by Component');
            if isa(obj.Estimator,'patworks.decomposition.RotatedPredictor')
                title(axesHandle,'Rotated allocation of original component variance');
                xlabel(axesHandle,'Rotated Coordinate');
                ylabel(axesHandle,'Allocated X Variance Ratio');
            end
            obj.sizeFigure(figureHandle,options.FigSize);
            obj.trackFigures(struct('variance',figureHandle));
        end

        function figureHandle = createLatentLoadingsFigure(obj, components, options)
            %createLatentLoadingsFigure - Plot selected predictor loadings
            %   FIG = createLatentLoadingsFigure(OBJ,I) plots one-based
            %   component indices I against the preprocessed feature axis.
            %
            %   See also createLatentVarianceFigure, getLatentLoadings
            arguments
                obj
                components = 1
                options.XLabel {mustBeTextScalar} = ""
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8 4]
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            patworks.inspector.internal.selectComponents(obj.getLatentLoadings(),components);
            plotObject = patworks.plotting.LoadingsPlot(obj.getLatentLoadings(), ...
                FeatureNames=obj.getPreprocessedXAxis(),Components=components, ...
                ComponentLabel=obj.ComponentLabel, ...
                ExplainedVariance=obj.getLatentExplainedVariance());
            [figureHandle,axesHandle] = plotObject.render(Visible=options.Visible);
            if strlength(string(options.XLabel)) > 0
                xlabel(axesHandle,options.XLabel);
            else
                obj.labelSpectralAxis(axesHandle,obj.getPreprocessedXAxis());
            end
            if patworks.outliers.internal.modelKind(obj.Estimator)=="pca"
                title(axesHandle,'Loadings');
            else
                title(axesHandle,'X-Loadings');
            end
            obj.sizeFigure(figureHandle,options.FigSize);
            obj.trackFigures(struct('loadings',figureHandle));
        end

        function figures = createLatentScoresFigures(obj, dataset, components, options)
            %createLatentScoresFigures - Plot one or more latent score views
            %   FIGS = createLatentScoresFigures(OBJ,DATASET,I) accepts a
            %   one-based scalar, a pair, or a cell vector of such views.
            %   Multiple datasets share the same axes in each score view.
            %   The dashed coral ellipse of a pair view is the Hotelling T²
            %   limit of the two plotted components for a new sample,
            %   2(n²-1)/(n(n-2))·F^-1(Confidence; 2, n-2), around the mean and
            %   covariance of the n calibration scores.
            %
            %   ShowControls adds, to every pair view, a popup menu per axis
            %   and Previous/Next buttons that change the plotted components
            %   (through setScoreComponents). The default [] shows them when
            %   Visible is "on" and leaves them out of hidden figures made
            %   for export; true or false decides explicitly.
            %
            %   See also setScoreComponents, createLatentDistanceFigure, inspect
            arguments
                obj
                dataset = "train"
                components = [1 2]
                options.ColorBy = []
                options.AnnotateBy = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8 6]
                options.ColorMode = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.ShowControls = []
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            options.ShowControls = showControlsValue(options.ShowControls,options.Visible);
            options.ColorMode = obj.colorModeFor(options.ColorBy,options.ColorMode);
            names = obj.datasetNames(dataset);
            views = obj.componentViews(components);
            figures = struct();
            for index = 1:numel(views)
                spec = views{index};
                key = ['scores_' num2str(index)];
                figures.(key) = obj.drawScoreView(names,spec,options);
            end
            obj.trackFigures(figures);
        end

        function axesHandle = setScoreComponents(obj, figureHandle, components)
            %setScoreComponents - Show other components in an open scores figure
            %   setScoreComponents(OBJ,FIG,[A B]) redraws the pair view FIG
            %   (a scores_k figure of inspect or createLatentScoresFigures)
            %   with component A on the x axis and B on the y axis: the
            %   points of every dataset, the T² ellipse of the new pair,
            %   the axis labels with their explained variance, the limits,
            %   data tips, annotations and legend. Colours, datasets and
            %   options of the figure are kept. A view of one component
            %   against the sample index takes one component number.
            %   Components are one-based. The popup menus and buttons of
            %   ShowControls call this method.
            %
            %   AX = setScoreComponents(...) returns the new axes; the
            %   previous axes of the figure are replaced.
            %
            %   See also createLatentScoresFigures, inspect
            if ~isa(figureHandle,'matlab.ui.Figure') || ~isscalar(figureHandle) || ...
                    ~isgraphics(figureHandle,'figure') || ...
                    ~isappdata(figureHandle,'PATworksScoreView') || ...
                    ~any(obj.TrackedFigures == figureHandle)
                error('patworks:inspector:InvalidScoresFigure', ...
                    'Supply an open scores figure created by this inspector.');
            end
            state = getappdata(figureHandle,'PATworksScoreView');
            if isempty(components) || iscell(components)
                error('patworks:inspector:InvalidComponent', ...
                    'Supply the component numbers of one score view.');
            end
            views = obj.componentViews(components);
            spec = double(reshape(views{1},1,[]));
            if numel(spec) ~= numel(state.Components)
                error('patworks:inspector:InvalidComponent', ...
                    'This score view shows %d component(s); supply as many component numbers.', ...
                    numel(state.Components));
            end
            state.Components = spec;
            setappdata(figureHandle,'PATworksScoreView',state);
            axesHandle = obj.fillScoreView(figureHandle);
            obj.syncScoreControls(figureHandle);
            obj.refreshSelection(figureHandle);
        end

        function figureHandle = createLatentDistanceFigure(obj, dataset, options)
            %createLatentDistanceFigure - Plot training-calibrated T2 and Q
            %   FIG = createLatentDistanceFigure(OBJ,DATASET) overlays
            %   selected datasets with training-calibrated limits: one Q
            %   limit, and the T² limit of each cohort (calibration rows:
            %   HotellingT2.CalibrationLimit; test and validation rows:
            %   PredictionLimit), as in sampleDiagnostics.
            %
            %   See also latentSummary, createLatentScoresFigures
            arguments
                obj
                dataset = "train"
                options.ColorBy = []
                options.AnnotateBy = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8 6]
                options.ColorMode = []
                options.HotellingDetector = []
                options.QResidualsDetector = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            options.ColorMode = obj.colorModeFor(options.ColorBy,options.ColorMode);
            names = obj.datasetNames(dataset);
            obj.ensureDetectors();
            hotelling = obj.HotellingDetectorCache;
            q = obj.QDetectorCache;
            if ~isempty(options.HotellingDetector)
                hotelling = options.HotellingDetector;
            end
            if ~isempty(options.QResidualsDetector)
                q = options.QResidualsDetector;
            end
            figureHandle = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                Visible=options.Visible);
            patworks.plotting.internal.lightFigure(figureHandle);
            axesHandle = axes(figureHandle);
            hold(axesHandle,'on');
            for index = 1:numel(names)
                data = obj.getDataset(names(index));
                colors = obj.colorValues(options.ColorBy,names(index),numel(names));
                labels = obj.annotationValues(options.AnnotateBy,names(index));
                qValues = q.predictResiduals(data.X,Metadata=obj.Metadata);
                t2Values = hotelling.predictResiduals(data.X,Metadata=obj.Metadata);
                [cohortColor,cohortMarker] = obj.cohortStyle(names(index));
                plotObject = patworks.plotting.DistancesPlot(qValues,X=t2Values, ...
                    ColorBy=colors,Annotations=labels,Label=obj.cohortLabel(names(index)), ...
                    Color=cohortColor,Marker=cohortMarker,ColorMode=options.ColorMode, ...
                    ConfidenceLines=[NaN q.CriticalValue]);
                plotObject.render(axesHandle);
                obj.addSelectable(axesHandle,"points",names(index),[],t2Values,qValues);
            end
            nameQLimit(axesHandle,q.Confidence);
            [t2Limits,t2Labels] = obj.hotellingCohortLimits(names,hotelling);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            for index = find(isfinite(t2Limits))
                xline(axesHandle,t2Limits(index),'--',t2Labels(index),'Color',coral, ...
                    'LineWidth',1.4,'Alpha',0.85,'HandleVisibility','off', ...
                    'Tag','PATworksDistanceXLimit','LabelVerticalAlignment','top');
            end
            patworks.plotting.internal.includeInLimits(axesHandle, ...
                [findall(axesHandle,'Tag','PATworksDistanceXLimit'); ...
                findall(axesHandle,'Tag','PATworksDistanceYLimit')]);
            xlabel(axesHandle,"Hotelling's T²");
            ylabel(axesHandle,'Q residuals');
            title(axesHandle,'Model Distances');
            obj.sizeFigure(figureHandle,options.FigSize);
            obj.trackFigures(struct('distances',figureHandle));
        end

        function figures = inspectSpectra(obj, dataset, options)
            %inspectSpectra - Compare raw and fitted-prefix spectral traces
            %   FIGS = inspectSpectra(OBJ,DATASET) always creates raw_spectra.
            %   A fitted prefix also creates preprocessed_spectra.
            %
            %   See also inspect, closeFigures, getPreprocessedData
            arguments
                obj
                dataset = "train"
                options.ColorBy = "y"
                options.XLim = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [12 5]
                options.ColorMode = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            options.ColorMode = obj.colorModeFor(options.ColorBy,options.ColorMode);
            names = obj.datasetNames(dataset);
            figures = struct('raw_spectra',obj.drawSpectra(names,false,options));
            if ~isempty(obj.Preprocessing)
                figures.preprocessed_spectra = obj.drawSpectra(names,true,options);
            end
            obj.trackFigures(figures);
        end

        function value = get.Selection(obj)
            cohort = strings(0,1);
            row = zeros(0,1);
            id = strings(0,1);
            dataRow = zeros(0,1);
            names = fieldnames(obj.Datasets);
            for index = 1:numel(names)
                name = names{index};
                if ~isfield(obj.SelectionMasks,name)
                    continue
                end
                chosen = find(obj.SelectionMasks.(name));
                data = obj.Datasets.(name);
                cohort = [cohort; repmat(string(name),numel(chosen),1)]; %#ok<AGROW>
                row = [row; chosen]; %#ok<AGROW>
                id = [id; data.SampleIDs(chosen)]; %#ok<AGROW>
                dataRow = [dataRow; data.DataRows(chosen)]; %#ok<AGROW>
            end
            value = table(cohort,row,id,dataRow, ...
                'VariableNames',{'Cohort','CohortRow','SampleID','DataRow'});
        end

        function select(obj, ids, options)
            %select - Select samples in every open view of the inspector
            %   select(OBJ,IDS) selects the samples whose SampleID is in IDS
            %   (in every cohort that has them) and marks them with a dark
            %   ring in the scores, distances, regression and diagnostic
            %   figures and as dark traces in the spectra figures. It
            %   replaces the selection; Add=true adds to it.
            %
            %   select(OBJ,Cohort=C,Rows=R) selects rows R of cohort C
            %   ("train", "test" or "val"), as getDataset numbers them.
            %
            %   Clicking a point or a spectrum does the same: a click selects
            %   the nearest sample, Shift-click adds or removes it, a click
            %   on empty axes clears the selection. OBJ.Selection lists the
            %   selected samples (Cohort, CohortRow, SampleID, DataRow); with a
            %   SpectralData input, D(OBJ.Selection.DataRow) returns them.
            %
            %   See also clearSelection, diagnostics, showDiagnostic
            arguments
                obj
                ids = strings(0,1)
                options.Cohort {mustBeTextScalar} = ""
                options.Rows {mustBeNumeric,mustBeInteger,mustBePositive} = []
                options.Add (1,1) logical = false
            end
            masks = obj.SelectionMasks;
            if ~options.Add
                masks = clearedMasks(masks);
            end
            if ~isempty(options.Rows)
                name = char(options.Cohort);
                if strlength(options.Cohort) == 0 || ~isfield(masks,name)
                    error('patworks:inspector:InvalidSelection', ...
                        'Rows needs Cohort: one of %s.',strjoin(fieldnames(masks),', '));
                end
                if any(options.Rows > numel(masks.(name)))
                    error('patworks:inspector:InvalidSelection', ...
                        'Cohort "%s" has %d rows.',name,numel(masks.(name)));
                end
                masks.(name)(options.Rows) = true;
            end
            ids = reshape(string(ids),[],1);
            names = fieldnames(masks);
            for k = 1:numel(ids)
                found = false;
                for index = 1:numel(names)
                    hit = obj.Datasets.(names{index}).SampleIDs == ids(k);
                    masks.(names{index}) = masks.(names{index}) | hit;
                    found = found || any(hit);
                end
                if ~found
                    error('patworks:inspector:UnknownSample', ...
                        'No sample has SampleID "%s".',ids(k));
                end
            end
            obj.applySelection(masks);
        end

        function clearSelection(obj)
            %clearSelection - Select no samples
            %   clearSelection(OBJ) removes the selection marks from every
            %   open view; a click on empty axes does the same.
            %
            %   See also select, Selection
            obj.applySelection(clearedMasks(obj.SelectionMasks));
        end

        function T = diagnostics(obj)
            %diagnostics - One row of model diagnostics per sample
            %   T = diagnostics(OBJ) returns a table with one row per sample
            %   of every cohort: Cohort ("train", "test", "val"), CohortRow (row in
            %   the cohort), SampleID, DataRow (row of the SpectralData the
            %   inspector was given), the scores (PC1.. or LV1..), Hotelling's
            %   T2 (N-1 score variances, as HotellingT2) and Q of the fitted
            %   model, and the responses. A PLS inspector adds Measured, Predicted and
            %   Residual, and for the calibration rows only Leverage,
            %   StudentizedResidual and CooksDistance (NaN for test and
            %   validation rows: they describe the fit). With several
            %   responses those columns end in _<response name>. The columns
            %   of the sample table (Batch, Day, ...) follow. These are the
            %   axes and colours showDiagnostic offers.
            %
            %   See also showDiagnostic, select
            if isempty(obj.DiagnosticsCache)
                names = string(fieldnames(obj.Datasets)).';
                parts = cell(1,numel(names));
                for index = 1:numel(names)
                    parts{index} = obj.cohortDiagnostics(names(index));
                end
                obj.DiagnosticsCache = stackTables(parts);
            end
            T = obj.DiagnosticsCache;
        end

        function figureHandle = showDiagnostic(obj, options)
            %showDiagnostic - Plot any two sample diagnostics against each other
            %   FIG = showDiagnostic(OBJ) opens a scatter of two columns of
            %   diagnostics(OBJ): T2 against Q for PCA, leverage against
            %   Cook's distance for PLS. Menus below the axes choose the x
            %   column, the y column and the colour (Cohort, any column of
            %   the table or of the sample table). Limits of the fitted model
            %   (T2, Q, leverage, studentized residual: Confidence; Cook's
            %   distance: the 4/N screening line) are drawn as coral lines;
            %   T2 has one line per cohort kind (calibration rows and new
            %   rows, see HotellingT2 CalibrationLimit and PredictionLimit).
            %   Samples without a value on an axis (test rows have no Cook's
            %   distance) are left out and counted in the subtitle. Clicking
            %   selects samples in every view of the inspector (see select).
            %
            %   Options:
            %       X, Y         - column names (defaults above)
            %       ColorBy      - "Cohort" (default) or a column name
            %       Datasets     - cohorts to show (default all)
            %       ShowControls - the menus ([] = only on visible figures)
            %       Visible, FigSize ([8 6] inches)
            %
            %   setDiagnosticAxes(OBJ,FIG,X=..,Y=..,ColorBy=..) changes an open
            %   view from code (what the menus do).
            %
            %   See also diagnostics, setDiagnosticAxes, select
            arguments
                obj
                options.X {mustBeTextScalar} = ""
                options.Y {mustBeTextScalar} = ""
                options.ColorBy {mustBeTextScalar} = "Cohort"
                options.Datasets = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8 6]
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.ShowControls = []
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            showControls = showControlsValue(options.ShowControls,options.Visible);
            T = obj.diagnostics();
            [defaultX,defaultY] = obj.defaultDiagnosticAxes();
            state = struct();
            state.X = obj.diagnosticAxis(T,options.X,defaultX);
            state.Y = obj.diagnosticAxis(T,options.Y,defaultY);
            state.ColorBy = obj.diagnosticColor(T,options.ColorBy);
            if isempty(options.Datasets)
                state.Names = string(fieldnames(obj.Datasets)).';
            else
                state.Names = obj.datasetNames(options.Datasets);
            end
            state.HasControls = showControls;
            figureHandle = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                Visible=options.Visible);
            patworks.plotting.internal.lightFigure(figureHandle);
            obj.sizeFigure(figureHandle,options.FigSize);
            setappdata(figureHandle,'PATworksDiagnosticView',state);
            if showControls
                obj.addDiagnosticControls(figureHandle);
            end
            obj.fillDiagnosticView(figureHandle);
            obj.trackFigures(struct('diagnostics',figureHandle));
        end

        function axesHandle = setDiagnosticAxes(obj, figureHandle, options)
            %setDiagnosticAxes - Show other columns in an open diagnostic view
            %   AX = setDiagnosticAxes(OBJ,FIG,X=A,Y=B,ColorBy=C) redraws the
            %   showDiagnostic figure FIG; options left out keep their value.
            %   The menus of the figure call this method.
            %
            %   See also showDiagnostic, diagnostics
            arguments
                obj
                figureHandle
                options.X {mustBeTextScalar} = ""
                options.Y {mustBeTextScalar} = ""
                options.ColorBy {mustBeTextScalar} = ""
            end
            if ~isscalar(figureHandle) || ~isgraphics(figureHandle,'figure') || ...
                    ~isappdata(figureHandle,'PATworksDiagnosticView') || ...
                    ~any(obj.TrackedFigures == figureHandle)
                error('patworks:inspector:InvalidDiagnosticFigure', ...
                    'Supply an open showDiagnostic figure of this inspector.');
            end
            state = getappdata(figureHandle,'PATworksDiagnosticView');
            T = obj.diagnostics();
            state.X = obj.diagnosticAxis(T,options.X,state.X);
            state.Y = obj.diagnosticAxis(T,options.Y,state.Y);
            if strlength(options.ColorBy) > 0
                state.ColorBy = obj.diagnosticColor(T,options.ColorBy);
            end
            setappdata(figureHandle,'PATworksDiagnosticView',state);
            axesHandle = obj.fillDiagnosticView(figureHandle);
            obj.syncDiagnosticControls(figureHandle);
            obj.refreshSelection(figureHandle);
        end
    end

    methods (Hidden)
        function pickAt(obj, axesHandle, point, mode)
            %pickAt - Select the sample nearest to POINT in AXES (what a click does)
            %   MODE "replace" selects only that sample (none when no sample
            %   lies within 3 % of the axes), "toggle" adds or removes it.
            arguments
                obj
                axesHandle
                point (1,2) double
                mode {mustBeMember(mode,["replace","toggle"])} = "replace"
            end
            hit = nearestSample(axesHandle,point);
            masks = obj.SelectionMasks;
            if mode == "replace"
                masks = clearedMasks(masks);
                if ~isempty(hit)
                    masks.(hit.Cohort)(hit.Row) = true;
                end
            elseif ~isempty(hit)
                masks.(hit.Cohort)(hit.Row) = ~masks.(hit.Cohort)(hit.Row);
            end
            obj.applySelection(masks);
        end
    end

    methods (Access = protected)
        function attachSampleInfo(obj, options)
            %attachSampleInfo - Sample IDs, sample table and source rows per cohort
            info = struct();
            if isfield(options,'SampleInfo')
                info = options.SampleInfo;
            end
            names = fieldnames(obj.Datasets);
            for index = 1:numel(names)
                name = names{index};
                count = size(obj.Datasets.(name).X,1);
                if isfield(info,name) && ~isempty(info.(name))
                    obj.Datasets.(name).Labels = info.(name).SampleIDs;
                    obj.Datasets.(name).SampleIDs = info.(name).SampleIDs;
                    obj.Datasets.(name).Samples = info.(name).Samples;
                    obj.Datasets.(name).DataRows = info.(name).DataRows;
                else
                    obj.Datasets.(name).SampleIDs = string(name)+"-"+string((1:count).');
                    obj.Datasets.(name).Samples = array2table(zeros(count,0));
                    obj.Datasets.(name).DataRows = (1:count).';
                end
                obj.SelectionMasks.(name) = false(count,1);
            end
            responses = size(obj.Datasets.train.Y,2);
            if isfield(options,'ResponseNames') && numel(options.ResponseNames) == responses
                obj.ResponseNames = reshape(string(options.ResponseNames),1,[]);
            elseif responses == 1
                obj.ResponseNames = "y";
            elseif responses > 1
                obj.ResponseNames = "y"+string(1:responses);
            end
            % The caller's units come first, then those of a SpectralData.
            units = strings(1,0);
            if isfield(obj.Metadata,'ResponseUnits')
                units = reshape(string(obj.Metadata.ResponseUnits),1,[]);
            elseif isfield(options,'ResponseUnits')
                units = reshape(string(options.ResponseUnits),1,[]);
            end
            if isscalar(units)
                units = repmat(units,1,responses);
            elseif numel(units) ~= responses
                units = strings(1,responses);
            end
            units(ismissing(units)) = "";
            obj.ResponseUnits = units;
        end

        function T = cohortDiagnostics(obj, name)
            %cohortDiagnostics - The diagnostics rows of one cohort
            data = obj.getDataset(name);
            count = size(data.X,1);
            T = table(repmat(string(name),count,1),(1:count).',data.SampleIDs,data.DataRows, ...
                'VariableNames',{'Cohort','CohortRow','SampleID','DataRow'});
            scores = double(obj.getLatentScores(name));
            for component = 1:size(scores,2)
                T.(char(obj.ComponentLabel+component)) = scores(:,component);
            end
            obj.ensureDetectors();
            T.T2 = reshape(obj.HotellingDetectorCache.predictResiduals(data.X,Metadata=obj.Metadata),[],1);
            T.Q = reshape(obj.QDetectorCache.predictResiduals(data.X,Metadata=obj.Metadata),[],1);
            level = sprintf('%g %% limit',100*obj.Confidence);
            [t2Limits,t2Labels] = obj.hotellingCohortLimits( ...
                string(fieldnames(obj.Datasets)).',obj.HotellingDetectorCache);
            obj.DiagnosticLimits.T2 = struct('Values',t2Limits,'Label',t2Labels);
            obj.DiagnosticLimits.Q = struct('Values',obj.QResidualsLimit,'Label',level);
            T = obj.modelDiagnosticColumns(T,name);
            T = appendSamples(T,data.Samples);
        end

        function T = modelDiagnosticColumns(obj, T, name)
            %modelDiagnosticColumns - Model-specific columns (PCA: the responses)
            data = obj.getDataset(name);
            if ~isnumeric(data.Y) || isempty(data.Y)
                return
            end
            labels = matlab.lang.makeUniqueStrings(obj.responseColumnNames(), ...
                T.Properties.VariableNames);
            for response = 1:size(data.Y,2)
                T.(char(labels(response))) = double(data.Y(:,response));
            end
        end

        function labels = responseColumnNames(obj)
            labels = matlab.lang.makeValidName(obj.ResponseNames);
            labels = matlab.lang.makeUniqueStrings(labels);
        end

        function [x, y] = defaultDiagnosticAxes(~)
            x = "T2";
            y = "Q";
        end

        function name = diagnosticAxis(~, T, requested, fallback)
            name = string(requested);
            if strlength(name) == 0
                name = string(fallback);
            end
            allowed = axisColumns(T);
            if ~any(allowed == name)
                error('patworks:inspector:UnknownDiagnostic', ...
                    '"%s" is not a numeric column of diagnostics(OBJ). Choose one of: %s.', ...
                    name,strjoin(allowed,', '));
            end
        end

        function name = diagnosticColor(~, T, requested)
            name = string(requested);
            allowed = colorColumns(T);
            if ~any(allowed == name)
                error('patworks:inspector:UnknownDiagnostic', ...
                    '"%s" is not a colour choice. Choose one of: %s.',name,strjoin(allowed,', '));
            end
        end

        function label = diagnosticLabel(obj, name)
            %diagnosticLabel - Axis and colour-bar text of a diagnostics column
            name = string(name);
            parts = split(name,"_");
            base = parts(1);
            suffix = "";
            if numel(parts) > 1
                suffix = " ("+strjoin(parts(2:end),"_")+")";
            end
            known = struct('T2',"Hotelling's T²",'Q',"Q residual", ...
                'Leverage',"Score leverage (without 1/n)", ...
                'StudentizedResidual',"Studentized residual",'CooksDistance',"Cook's distance", ...
                'Measured',"Measured",'Predicted',"Predicted", ...
                'Residual',"Residual (measured - predicted)", ...
                'CohortRow',"Row in cohort",'DataRow',"Row in data");
            component = regexp(char(name),['^' char(obj.ComponentLabel) '(\d+)$'],'tokens','once');
            if ~isempty(component)
                k = str2double(component{1});
                variance = obj.getLatentExplainedVariance();
                label = name;
                if k <= numel(variance)
                    label = sprintf('%s (%.1f %%)',name,100*variance(k));
                end
            elseif isfield(known,char(base))
                label = known.(char(base))+suffix;
            else
                label = name;
            end
            label = string(label);
        end

        function axesHandle = fillDiagnosticView(obj, figureHandle)
            %fillDiagnosticView - Draw the recorded diagnostic view on fresh axes
            state = getappdata(figureHandle,'PATworksDiagnosticView');
            T = obj.diagnostics();
            S = patworks.plotting.Style;
            delete(findall(figureHandle,'Type','legend'));
            delete(findall(figureHandle,'Type','colorbar'));
            delete(findall(figureHandle,'Type','axes'));
            if state.HasControls
                axesHandle = axes(figureHandle,'OuterPosition',[0 0.09 1 0.91]);
            else
                axesHandle = axes(figureHandle);
            end
            hold(axesHandle,'on');
            x = T.(state.X);
            y = T.(state.Y);
            labelX = obj.diagnosticLabel(state.X);
            labelY = obj.diagnosticLabel(state.Y);
            inView = ismember(T.Cohort,state.Names);
            shown = inView & isfinite(x) & isfinite(y);
            byCohort = state.ColorBy == "Cohort";
            [grey,missingLabel] = patworks.plot.internal.missingColor();
            if ~byCohort
                values = T.(state.ColorBy);
                present = ~ismissing(values);
                if isstring(values)
                    present = present & strlength(values) > 0;
                end
                use = shown & present;
                info = patworks.plotting.internal.coloring(values(use),nnz(use),[],[]);
                colors = repmat(grey,height(T),1);
                colors(use,:) = info.Colors;
            end
            for name = state.Names
                rows = shown & T.Cohort == name;
                if ~any(rows)
                    continue
                end
                marker = S.DatasetMarkers.(char(name));
                if byCohort
                    color = patworks.plotting.internal.colorRgb(S.DatasetColors.(char(name)));
                    points = scatter(axesHandle,x(rows),y(rows),S.MarkerSize,color,marker,'filled', ...
                        'MarkerFaceAlpha',0.8,'DisplayName',cohortTitle(name));
                else
                    points = scatter(axesHandle,x(rows),y(rows),S.MarkerSize,colors(rows,:),marker, ...
                        'filled','MarkerFaceAlpha',0.85,'HandleVisibility','off');
                end
                patworks.plotting.internal.attachDataTips(points, ...
                    {"Sample",T.SampleID(rows);"Cohort",T.Cohort(rows)}, ...
                    XLabel=labelX,YLabel=labelY);
                obj.addSelectable(axesHandle,"points",name,T.CohortRow(rows),x(rows),y(rows));
            end
            if ~byCohort
                if info.IsCategorical
                    for group = 1:numel(info.Categories)
                        first = find(info.Groups == group,1);
                        line(axesHandle,NaN,NaN,'LineStyle','none','Marker','o', ...
                            'MarkerFaceColor',info.Colors(first,:),'MarkerEdgeColor',info.Colors(first,:), ...
                            'DisplayName',info.Categories(group));
                    end
                    if any(shown & ~present)
                        line(axesHandle,NaN,NaN,'LineStyle','none','Marker','o', ...
                            'MarkerFaceColor',grey,'MarkerEdgeColor',grey,'DisplayName',missingLabel);
                    end
                elseif any(use)
                    colormap(axesHandle,patworks.plotting.internal.colorMap('viridis'));
                    range = double([min(values(use)) max(values(use))]);
                    if range(1) == range(2)
                        range = range+[-0.5 0.5];
                    end
                    clim(axesHandle,range);
                    bar = colorbar(axesHandle);
                    bar.Label.String = obj.diagnosticLabel(state.ColorBy);
                end
                if numel(state.Names) > 1
                    for name = state.Names
                        line(axesHandle,NaN,NaN,'LineStyle','none', ...
                            'Marker',S.DatasetMarkers.(char(name)),'Color',[0.35 0.35 0.35], ...
                            'DisplayName',cohortTitle(name));
                    end
                end
            end
            coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            if isfield(obj.DiagnosticLimits,char(state.X))
                limit = obj.DiagnosticLimits.(char(state.X));
                for k = find(isfinite(limit.Values))
                    xline(axesHandle,limit.Values(k),'--',limitLabel(limit,k),'Color',coral,'LineWidth',1.3, ...
                        'HandleVisibility','off','Tag','PATworksDiagnosticLimit', ...
                        'LabelVerticalAlignment','top','HitTest','off','PickableParts','none');
                end
            end
            if isfield(obj.DiagnosticLimits,char(state.Y))
                limit = obj.DiagnosticLimits.(char(state.Y));
                for k = find(isfinite(limit.Values))
                    yline(axesHandle,limit.Values(k),'--',limitLabel(limit,k),'Color',coral,'LineWidth',1.3, ...
                        'HandleVisibility','off','Tag','PATworksDiagnosticLimit', ...
                        'LabelHorizontalAlignment','right','HitTest','off','PickableParts','none');
                end
            end
            xlabel(axesHandle,labelX);
            ylabel(axesHandle,labelY);
            title(axesHandle,'Sample diagnostics');
            hidden = inView & ~(isfinite(x) & isfinite(y));
            if any(hidden)
                counts = strings(1,0);
                for name = state.Names
                    n = nnz(hidden & T.Cohort == name);
                    if n > 0
                        counts(end+1) = sprintf('%d %s',n,lower(cohortTitle(name))); %#ok<AGROW>
                    end
                end
                subtitle(axesHandle,"Not shown, no value on an axis: "+strjoin(counts,", "));
            end
            patworks.plotting.internal.styleAxes(axesHandle,Mode="scatter");
            patworks.plotting.internal.includeInLimits(axesHandle, ...
                findall(axesHandle,'Tag','PATworksDiagnosticLimit'));
            patworks.plotting.internal.updateLegend(axesHandle,Location="clearest");
        end

        function addDiagnosticControls(obj, figureHandle)
            %addDiagnosticControls - Menus for the x column, y column and colour
            state = getappdata(figureHandle,'PATworksDiagnosticView');
            T = obj.diagnostics();
            axesItems = cellstr(axisColumns(T));
            colorItems = cellstr(colorColumns(T));
            S = patworks.plotting.Style;
            shared = {'Units','normalized','FontName',S.FontName,'FontSize',10};
            specs = {"X",[0.01 0.06 0.25],axesItems,state.X,'PATworksDiagnosticX'; ...
                "Y",[0.33 0.38 0.25],axesItems,state.Y,'PATworksDiagnosticY'; ...
                "Colour",[0.65 0.73 0.25],colorItems,state.ColorBy,'PATworksDiagnosticColor'};
            for k = 1:size(specs,1)
                place = specs{k,2};
                uicontrol(figureHandle,'Style','text',shared{:}, ...
                    'Position',[place(1) 0.018 place(2)-place(1)-0.005 0.045], ...
                    'String',specs{k,1},'HorizontalAlignment','right', ...
                    'BackgroundColor','white','Tag','PATworksDiagnosticLabel');
                items = specs{k,3};
                uicontrol(figureHandle,'Style','popupmenu',shared{:}, ...
                    'Position',[place(2) 0.02 place(3) 0.055],'String',items, ...
                    'Value',find(strcmp(items,char(specs{k,4})),1), ...
                    'Tag',specs{k,5},'Callback',@(source,~) obj.diagnosticControlChanged( ...
                    figureHandle,specs{k,1},source.String{source.Value}));
            end
        end

        function diagnosticControlChanged(obj, figureHandle, which, chosen)
            switch which
                case "X"
                    obj.setDiagnosticAxes(figureHandle,X=chosen);
                case "Y"
                    obj.setDiagnosticAxes(figureHandle,Y=chosen);
                otherwise
                    obj.setDiagnosticAxes(figureHandle,ColorBy=chosen);
            end
        end

        function syncDiagnosticControls(~, figureHandle)
            state = getappdata(figureHandle,'PATworksDiagnosticView');
            if ~state.HasControls
                return
            end
            tags = ["PATworksDiagnosticX" "PATworksDiagnosticY" "PATworksDiagnosticColor"];
            values = [state.X state.Y state.ColorBy];
            for k = 1:3
                control = findall(figureHandle,'Tag',tags(k));
                if ~isempty(control)
                    control.Value = find(strcmp(control.String,char(values(k))),1);
                end
            end
        end

        function addSelectable(~, axesHandle, kind, cohort, rows, x, y)
            %addSelectable - Record which sample each plotted point or trace is
            %   KIND "points": X and Y hold one coordinate per sample; "lines":
            %   X is the axis and Y holds one spectrum per row. ROWS are the
            %   cohort rows ([] = all, in order).
            if kind == "points"
                x = double(x(:));
                y = double(y(:));
                count = numel(x);
            else
                if ~isnumeric(x)
                    return   % a text axis: traces cannot be picked by position
                end
                x = double(reshape(x,1,[]));
                y = double(y);
                if size(y,2) ~= numel(x)
                    return
                end
                count = size(y,1);
            end
            if isempty(rows)
                rows = (1:count).';
            end
            layer = struct('Kind',string(kind),'Cohort',char(cohort), ...
                'Rows',double(rows(:)),'X',x,'Y',y);
            if isappdata(axesHandle,'PATworksSelectable')
                layer = [getappdata(axesHandle,'PATworksSelectable'); layer];
            end
            setappdata(axesHandle,'PATworksSelectable',layer);
        end

        function enableSelection(obj, figureHandle)
            %enableSelection - Clicks in a figure with selectable axes select samples
            axesList = findall(figureHandle,'Type','axes');
            if ~any(arrayfun(@(a) isappdata(a,'PATworksSelectable'),axesList))
                return
            end
            figureHandle.WindowButtonDownFcn = @(source,~) obj.figureClicked(source);
            obj.refreshSelection(figureHandle);
        end

        function figureClicked(obj, figureHandle)
            target = figureHandle.CurrentObject;
            if isempty(target)
                return
            end
            axesHandle = ancestor(target,'axes');
            if isempty(axesHandle) || ~isappdata(axesHandle,'PATworksSelectable')
                return
            end
            switch string(figureHandle.SelectionType)
                case "normal"
                    mode = "replace";
                case "extend"
                    mode = "toggle";
                otherwise
                    return
            end
            obj.pickAt(axesHandle,axesHandle.CurrentPoint(1,1:2),mode);
        end

        function applySelection(obj, masks)
            obj.SelectionMasks = masks;
            obj.refreshSelection();
            notify(obj,'SelectionChanged');
        end

        function refreshSelection(obj, figures)
            %refreshSelection - Redraw the selection marks in open views
            if nargin < 2
                figures = obj.TrackedFigures;
            end
            for f = reshape(figures,1,[])
                if ~isgraphics(f,'figure')
                    continue
                end
                delete(findall(f,'Tag','PATworksSelectionMark'));
                axesList = findall(f,'Type','axes');
                for axesHandle = reshape(axesList,1,[])
                    if ~isappdata(axesHandle,'PATworksSelectable')
                        continue
                    end
                    layers = getappdata(axesHandle,'PATworksSelectable');
                    for layer = reshape(layers,1,[])
                        if ~isfield(obj.SelectionMasks,layer.Cohort)
                            continue
                        end
                        chosen = obj.SelectionMasks.(layer.Cohort)(layer.Rows);
                        if any(chosen)
                            drawSelectionMark(axesHandle,layer,chosen);
                        end
                    end
                end
            end
        end

        function mode = colorModeFor(obj, colorBy, mode)
            %colorModeFor - Text, categorical or logical colours are groups
            values = colorBy;
            if (ischar(colorBy) || isstring(colorBy)) && isscalar(string(colorBy))
                values = obj.namedColumn(string(colorBy),"train");
            end
            if ~isempty(values) && ~isnumeric(values) && ~isstruct(values)
                mode = 'categorical';
            end
        end

        function values = namedColumn(obj, name, dataset)
            %namedColumn - A response or sample-table column by name ([] if none)
            values = [];
            data = obj.getDataset(dataset);
            response = find(obj.ResponseNames == name,1);
            if ~isempty(response) && size(data.Y,2) >= response
                values = data.Y(:,response);
            elseif isfield(data,'Samples') && any(strcmp(data.Samples.Properties.VariableNames,name))
                values = data.Samples.(char(name));
            end
        end

        function data = buildDataset(obj, X, y, supervised, name)
            X = patworks.internal.matrix(X);
            if size(X,2) ~= obj.NumFeatures
                error('patworks:inspector:FeatureMismatch', ...
                    'All datasets must have the same number of raw features.');
            end
            if isempty(y)
                if supervised
                    error('patworks:inspector:MissingResponses', ...
                        'Response values are required for dataset "%s".',name);
                end
            elseif ~ismatrix(y) || size(y,1) ~= size(X,1)
                error('patworks:inspector:SampleMismatch', ...
                    'Response rows must match predictor rows for "%s".',name);
            elseif isnumeric(y)
                mustBeReal(y);
                mustBeFinite(y);
            elseif ~(isstring(y) || iscellstr(y) || iscategorical(y))
                error('patworks:inspector:InvalidResponses', ...
                    'Responses must be numeric values or text labels.');
            end
            data = struct('X',X,'Y',[],'Labels',[]);
            data.Y = y;
        end

        function information = baseSummary(obj)
            information = struct('ModelType',obj.shortClass(obj.Model), ...
                'HasPreprocessing',~isempty(obj.Preprocessing), ...
                'NumFeatures',obj.NumFeatures,'NumSamples',obj.NumSamples, ...
                'PreprocessingSteps',obj.preprocessingSummary());
            latent = obj.latentSummary();
            names = fieldnames(latent);
            for index = 1:numel(names)
                information.(names{index}) = latent.(names{index});
            end
        end

        function information = preprocessingSummary(obj)
            information = struct('Step',{},'Name',{},'Type',{});
            for index = 1:numel(obj.Preprocessing)
                information(index) = struct('Step',index, ...
                    'Name',char(obj.StepNames(index)), ...
                    'Type',obj.shortClass(obj.Preprocessing{index}));
            end
        end

        function names = resolveStepNames(obj, supplied)
            if ~isempty(supplied)
                if ~isvector(supplied) || numel(supplied) ~= numel(obj.Preprocessing)
                    error('patworks:inspector:InvalidStepNames', ...
                        'StepNames must name every preprocessing step.');
                end
                names = reshape(string(supplied),1,[]);
                return
            end
            names = strings(1,numel(obj.Preprocessing));
            for index = 1:numel(names)
                names(index) = lower(string(obj.shortClass(obj.Preprocessing{index})));
            end
            originals = names;
            for index = 1:numel(names)
                matching = find(originals == originals(index));
                if numel(matching) > 1
                    names(index) = names(index)+"-"+string(find(matching == index));
                end
            end
        end

        function [limits, labels] = hotellingCohortLimits(obj, names, detector)
            %hotellingCohortLimits - T² limits of the cohorts NAMES, one per kind
            %   The train cohort, when it holds the rows the model was
            %   fitted on, is compared with the calibration limit; every
            %   other cohort with the limit of a new row (Tracy, Young &
            %   Mason 1992), as patworks.diagnostics.sampleDiagnostics.
            level = sprintf('%g %%',100*obj.Confidence);
            limits = zeros(1,0);
            labels = strings(1,0);
            names = string(names);
            calibration = any(names == "train") && obj.trainIsCalibration() && ...
                isfinite(detector.CalibrationLimit);
            if calibration
                limits(end+1) = detector.CalibrationLimit;
                labels(end+1) = level+" limit (calibration rows)";
            end
            if any(names ~= "train") || ~calibration
                limits(end+1) = detector.PredictionLimit;
                if calibration
                    labels(end+1) = level+" limit (new rows)";
                else
                    labels(end+1) = level+" limit";
                end
            end
        end

        function tf = trainIsCalibration(obj)
            %trainIsCalibration - True when the "train" split is the model's calibration set
            %   Its scores must reproduce the fitted calibration scores, row
            %   for row (the tolerance of regressionInfluence).
            tf = false;
            if ~isprop(obj.Estimator,'XScores')
                return
            end
            fitted = double(obj.Estimator.XScores);
            scores = double(obj.getLatentScores("train"));
            if ~isequal(size(fitted),size(scores))
                return
            end
            magnitude = max(max(abs(fitted),[],1),realmin);
            tolerance = 128*eps*size(fitted,1).*magnitude + 16*eps(magnitude);
            tf = all(abs(scores-fitted) <= tolerance,'all');
        end

        function ensureDetectors(obj)
            if isempty(obj.HotellingDetectorCache)
                detector = patworks.outliers.HotellingT2( ...
                    obj.Model,Confidence=obj.Confidence);
                obj.HotellingDetectorCache = detector.fit( ...
                    obj.Datasets.train.X,Metadata=obj.Metadata);
            end
            if isempty(obj.QDetectorCache)
                detector = patworks.outliers.QResiduals( ...
                    obj.Model,Confidence=obj.Confidence);
                obj.QDetectorCache = detector.fit( ...
                    obj.Datasets.train.X,Metadata=obj.Metadata);
            end
        end

        function names = datasetNames(obj, supplied)
            if ~(ischar(supplied) || isstring(supplied) || iscellstr(supplied))
                error('patworks:inspector:InvalidDataset', ...
                    'Datasets must be names such as "train" or "test".');
            end
            names = reshape(string(supplied),1,[]);
            if isempty(names)
                error('patworks:inspector:InvalidDataset','Select at least one dataset.');
            end
            for index = 1:numel(names)
                obj.getDataset(names(index));
            end
        end

        function views = componentViews(obj, supplied)
            if isempty(supplied)
                if obj.NumComponents == 1
                    supplied = 1;
                elseif obj.NumComponents == 2
                    supplied = [1 2];
                else
                    % One window: its menus and buttons reach every pair.
                    supplied = [1 2];
                end
            end
            if iscell(supplied)
                views = supplied;
            else
                views = {supplied};
            end
            for index = 1:numel(views)
                spec = views{index};
                patworks.inspector.internal.selectComponents( ...
                    zeros(1,obj.NumComponents),spec);
                if isempty(spec) || numel(spec) > 2 || ...
                        (numel(spec) == 2 && spec(1) == spec(2))
                    error('patworks:inspector:InvalidComponent', ...
                        'A score view requires one component or two different components.');
                end
            end
        end

        function values = colorValues(obj, specification, name, datasetCount)
            data = obj.getDataset(name);
            values = [];
            if isempty(specification)
                return
            elseif isstruct(specification)
                if isfield(specification,char(name))
                    values = specification.(char(name));
                end
            elseif (ischar(specification) || isstring(specification)) && isscalar(string(specification))
                switch string(specification)
                    case "y"
                        values = data.Y;
                    case "sample_index"
                        values = (1:size(data.X,1)).';
                    otherwise
                        values = obj.namedColumn(string(specification),name);
                        if isempty(values)
                            error('patworks:inspector:InvalidColors', ...
                                ['ColorBy "%s" is not "y", "sample_index", a response ' ...
                                'name or a column of the sample table.'],string(specification));
                        end
                end
            elseif datasetCount == 1
                values = specification;
            else
                error('patworks:inspector:InvalidColors', ...
                    'Multiple datasets require a color keyword or dataset structure.');
            end
            if isvector(values)
                values = values(:);
            end
            if ~isempty(values) && size(values,1) ~= size(data.X,1)
                error('patworks:inspector:SampleMismatch', ...
                    'Color values must have one row per sample.');
            end
            if ~isempty(values) && size(values,2) > 1
                values = values(:,1);
            end
        end

        function values = annotationValues(obj, specification, name)
            values = [];
            if isempty(specification)
                return
            end
            data = obj.getDataset(name);
            if isstruct(specification)
                if isfield(specification,char(name))
                    values = specification.(char(name));
                end
            elseif ischar(specification) || isstring(specification)
                if isscalar(string(specification)) && string(specification) == "sample_index"
                    values = (1:size(data.X,1)).';
                elseif isscalar(string(specification)) && string(specification) == "y"
                    values = data.Y;
                else
                    if ~isscalar(string(specification))
                        values = specification;
                    end
                end
            else
                values = specification;
            end
            if isvector(values)
                values = values(:);
            elseif ~isempty(values) && size(values,2) > 1
                values = values(:,1);
            end
            if ~isempty(values) && numel(values) ~= size(data.X,1)
                error('patworks:inspector:SampleMismatch', ...
                    'Annotations must contain one label per sample.');
            end
        end

        function figureHandle = drawScoreView(obj, names, spec, options)
            figureHandle = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                Visible=options.Visible);
            patworks.plotting.internal.lightFigure(figureHandle);
            obj.sizeFigure(figureHandle,options.FigSize);
            % The view is redrawn from this record when the components change.
            state = struct();   % field by field: a cell value would expand struct()
            state.Names = names;
            state.Components = double(reshape(spec,1,[]));
            state.Options = options;
            state.HasControls = options.ShowControls && numel(spec) == 2;
            setappdata(figureHandle,'PATworksScoreView',state);
            if state.HasControls
                obj.addScoreControls(figureHandle,state.Components);
            end
            obj.fillScoreView(figureHandle);
        end

        function axesHandle = fillScoreView(obj, figureHandle)
            %fillScoreView - Draw the recorded score view on fresh axes
            %   Replacing the axes (with their legend and colour bar) uses
            %   one drawing path for the first view and for every change of
            %   components, so points, ellipse, labels, limits and data tips
            %   cannot get out of step.
            state = getappdata(figureHandle,'PATworksScoreView');
            names = state.Names;
            spec = state.Components;
            options = state.Options;
            delete(findall(figureHandle,'Type','legend'));
            delete(findall(figureHandle,'Type','colorbar'));
            delete(findall(figureHandle,'Type','axes'));
            if state.HasControls
                % The bottom strip of the figure holds the controls.
                axesHandle = axes(figureHandle,'OuterPosition',[0 0.09 1 0.91]);
            else
                axesHandle = axes(figureHandle);
            end
            hold(axesHandle,'on');
            variance = obj.getLatentExplainedVariance();
            yVariance = obj.getLatentYExplainedVariance();
            for index = 1:numel(names)
                scores = obj.getLatentScores(names(index));
                colors = obj.colorValues(options.ColorBy,names(index),numel(names));
                labels = obj.annotationValues(options.AnnotateBy,names(index));
                plotted = scores;
                pair = spec;
                expX = variance;
                expY = yVariance;
                if isscalar(spec)
                    x = (1:size(scores,1)).';
                    if ~isempty(colors) && isnumeric(colors)
                        x = double(colors);   % integer classes would round the scores
                    end
                    plotted = [x scores(:,spec)];
                    pair = [1 2];
                    expX = [];
                    expY = [];
                end
                plotObject = patworks.plotting.ScoresPlot(plotted,Components=pair, ...
                    ComponentLabel=obj.ComponentLabel, ...
                    ExplainedVariance=expX,ExplainedYVariance=expY, ...
                    ColorBy=colors,Annotations=labels,Label=obj.cohortLabel(names(index)), ...
                    ColorMode=options.ColorMode);
                if isempty(colors)
                    plotObject.render(axesHandle, ...
                        Color=patworks.plotting.Style.DatasetColors.(char(names(index))), ...
                        Marker=patworks.plotting.Style.DatasetMarkers.(char(names(index))));
                else
                    % Coloured by a value, the marker still tells the cohort.
                    plotObject.render(axesHandle, ...
                        Marker=patworks.plotting.Style.DatasetMarkers.(char(names(index))));
                end
                obj.addSelectable(axesHandle,"points",names(index),[], ...
                    plotted(:,pair(1)),plotted(:,pair(2)));
            end
            if numel(spec) == 2
                % A line, so that the legend shows the dashed curve that is
                % drawn (a patch has a dashed box as its legend icon).
                [curve,geometry] = obj.scoreEllipse(spec);
                if all(isfinite(curve),'all')   % the limit needs three calibration samples
                    plot(axesHandle,curve(1,:),curve(2,:),'--', ...
                        'Color',patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor), ...
                        'LineWidth',1.3,'DisplayName',obj.scoreEllipseLabel(), ...
                        'UserData',geometry,'Tag','PATworksScoreEllipse', ...
                        'HitTest','off','PickableParts','none');
                end
                corner = patworks.plotting.internal.chooseCorner(axesHandle, ...
                    Prefer=["northwest" "southwest" "northeast" "southeast"],BoxSize=[0.44 0.16], ...
                    PointCost=0.25);   % never over an extreme sample
                patworks.plotting.internal.updateLegend(axesHandle,'Location',char(corner));
            else
                xlabel(axesHandle,'Sample Index / Color Value');
                ylabel(axesHandle,obj.ComponentLabel+string(spec));
            end
            title(axesHandle,'Scores');
        end

        function [curve,geometry] = scoreEllipse(obj, pair)
            %scoreEllipse - Hotelling T² limit curve of two score components
            %   The limit for a new sample, 2(n²-1)/(n(n-2))·F^-1(Confidence;
            %   2, n-2), around the mean and covariance (n-1) of the n
            %   calibration scores: the convention of patworks.plot.scores.
            training = obj.getLatentScores('train');
            training = double(training(:,pair));
            count = size(training,1);
            center = mean(training,1);
            covariance = cov(training);
            limit = 2*(count^2-1)/(count*(count-2))* ...
                patworks.outliers.internal.fQuantile(obj.Confidence,2,count-2);
            [vectors,variances] = eig((covariance+covariance.')/2,'vector');
            angles = linspace(0,2*pi,241);
            curve = center.'+vectors*(sqrt(limit*max(variances,0)).*[cos(angles);sin(angles)]);
            geometry = struct('Components',pair,'Center',center,'Covariance',covariance, ...
                'T2Limit',limit,'Confidence',obj.Confidence);
        end

        function label = scoreEllipseLabel(obj)
            label = sprintf('%g%% Hotelling T%s ellipse',100*obj.Confidence,char(178));
        end

        function addScoreControls(obj, figureHandle, pair)
            %addScoreControls - Popup menus and step buttons below a pair view
            S = patworks.plotting.Style;
            items = cellstr(obj.ComponentLabel+string(1:obj.NumComponents));
            shared = {'Units','normalized','FontName',S.FontName,'FontSize',10};
            uicontrol(figureHandle,'Style','text',shared{:}, ...
                'Position',[0.02 0.018 0.10 0.045],'String','X axis', ...
                'HorizontalAlignment','right','BackgroundColor','white', ...
                'Tag','PATworksScoreControlLabel');
            uicontrol(figureHandle,'Style','popupmenu',shared{:}, ...
                'Position',[0.13 0.02 0.17 0.055],'String',items,'Value',pair(1), ...
                'Tooltip','Component on the x axis','Tag','PATworksScoreXComponent', ...
                'Callback',@(source,~) obj.scoreControlChanged(figureHandle,1,source.Value));
            uicontrol(figureHandle,'Style','text',shared{:}, ...
                'Position',[0.31 0.018 0.10 0.045],'String','Y axis', ...
                'HorizontalAlignment','right','BackgroundColor','white', ...
                'Tag','PATworksScoreControlLabel');
            uicontrol(figureHandle,'Style','popupmenu',shared{:}, ...
                'Position',[0.42 0.02 0.17 0.055],'String',items,'Value',pair(2), ...
                'Tooltip','Component on the y axis','Tag','PATworksScoreYComponent', ...
                'Callback',@(source,~) obj.scoreControlChanged(figureHandle,2,source.Value));
            uicontrol(figureHandle,'Style','pushbutton',shared{:}, ...
                'Position',[0.63 0.02 0.16 0.055],'String','< Previous', ...
                'Tooltip','Both axes one component back','Tag','PATworksScorePrevious', ...
                'Callback',@(~,~) obj.stepScoreComponents(figureHandle,-1));
            uicontrol(figureHandle,'Style','pushbutton',shared{:}, ...
                'Position',[0.80 0.02 0.16 0.055],'String','Next >', ...
                'Tooltip','Both axes one component on','Tag','PATworksScoreNext', ...
                'Callback',@(~,~) obj.stepScoreComponents(figureHandle,1));
        end

        function scoreControlChanged(obj, figureHandle, position, chosen)
            %scoreControlChanged - A popup menu chose the component of one axis
            %   Choosing the component of the other axis swaps the two axes,
            %   so the pair always holds two different components.
            state = getappdata(figureHandle,'PATworksScoreView');
            pair = state.Components;
            other = 3-position;
            if chosen == pair(other)
                pair(other) = pair(position);
            end
            pair(position) = chosen;
            obj.setScoreComponents(figureHandle,pair);
        end

        function stepScoreComponents(obj, figureHandle, step)
            %stepScoreComponents - Move both axes one component back or on
            %   Nothing changes at the first and last component.
            state = getappdata(figureHandle,'PATworksScoreView');
            pair = state.Components+step;
            if all(pair >= 1 & pair <= obj.NumComponents)
                obj.setScoreComponents(figureHandle,pair);
            end
        end

        function syncScoreControls(~, figureHandle)
            state = getappdata(figureHandle,'PATworksScoreView');
            if ~state.HasControls
                return
            end
            set(findall(figureHandle,'Tag','PATworksScoreXComponent'),'Value',state.Components(1));
            set(findall(figureHandle,'Tag','PATworksScoreYComponent'),'Value',state.Components(2));
        end

        function figureHandle = drawSpectra(obj, names, preprocessed, options)
            figureHandle = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                Visible=options.Visible);
            patworks.plotting.internal.lightFigure(figureHandle);
            axesHandle = axes(figureHandle);
            hold(axesHandle,'on');
            for index = 1:numel(names)
                data = obj.getDataset(names(index));
                X = data.X;
                axisValues = obj.Axis;
                if preprocessed
                    X = obj.getPreprocessedData(names(index));
                    axisValues = obj.getPreprocessedXAxis();
                end
                colors = obj.colorValues(options.ColorBy,names(index),numel(names));
                if numel(names) > 1
                    colors = [];
                end
                plotObject = patworks.plotting.SpectraPlot(axisValues,X, ...
                    ColorBy=colors,ColorMode=options.ColorMode);
                if numel(names) > 1
                    before = findall(axesHandle,'Type','line');
                    [cohortColor,~] = obj.cohortStyle(names(index));
                    plotObject.render(axesHandle,Color=cohortColor);
                    % One legend entry per cohort, not one per spectrum.
                    set(setdiff(findall(axesHandle,'Type','line'),before),'HandleVisibility','off');
                    line(axesHandle,NaN,NaN,'Color',patworks.plotting.internal.colorRgb(cohortColor), ...
                        'LineWidth',1.5,'DisplayName',obj.cohortLabel(names(index)),'Tag','PATworksCohortKey');
                else
                    plotObject.render(axesHandle);
                end
                obj.addSelectable(axesHandle,"lines",names(index),[],axisValues,X);
            end
            obj.labelSpectralAxis(axesHandle,axisValues);
            if numel(names) > 1
                patworks.plotting.internal.updateLegend(axesHandle);
            end
            if ~isempty(options.XLim)
                xlim(axesHandle,options.XLim);
            end
            if preprocessed
                title(axesHandle,'Preprocessed Spectra');
            else
                title(axesHandle,'Raw Spectra');
            end
            obj.sizeFigure(figureHandle,options.FigSize);
        end

        function labelSpectralAxis(obj, axesHandle, values)
            %labelSpectralAxis - Name the spectral axis and its unit
            %   VALUES are the drawn coordinates. The label of the plot
            %   class stays when no unit is known, or when VALUES are
            %   variable indices because there are no coordinates, or none
            %   that fit the preprocessed width.
            if obj.AxisText == "" || ~isnumeric(values)
                return
            end
            if isIndexAxis(values) && ~isIndexAxis(obj.FeatureNames)
                return
            end
            xlabel(axesHandle,obj.AxisText,'Interpreter','none');
        end

        function show = controlsShown(~, value, visible)
            %controlsShown - ShowControls resolved: [] follows the visibility
            show = showControlsValue(value, visible);
        end

        function label = cohortLabel(~, name)
            %cohortLabel - Legend name of a cohort: "Train", "Test", "Validation"
            label = cohortTitle(name);
        end

        function [color, marker] = cohortStyle(~, name)
            %cohortStyle - Colour and marker of a cohort: calibration blue
            %   circles, test orange squares, validation green triangles
            S = patworks.plotting.Style;
            color = S.DatasetColors.(char(name));
            marker = S.DatasetMarkers.(char(name));
        end

        function trackFigures(obj, figures)
            names = fieldnames(figures);
            for index = 1:numel(names)
                value = figures.(names{index});
                if isgraphics(value,'figure')
                    obj.TrackedFigures(end+1) = value;
                    obj.enableSelection(value);
                end
            end
        end
    end

    methods (Static, Access = protected)
        function name = shortClass(value)
            parts = split(string(class(value)),'.');
            name = char(parts(end));
        end
        function sizeFigure(figureHandle, dimensions)
            if ~isvector(dimensions) || numel(dimensions) ~= 2
                error('patworks:inspector:InvalidFigureSize', ...
                    'FigSize must contain width and height.');
            end
            figureHandle.Units = 'inches';
            position = figureHandle.Position;
            figureHandle.Position = [position(1:2) reshape(dimensions,1,2)];
        end
        function information = merge(information, addition)
            names = fieldnames(addition);
            for index = 1:numel(names)
                information.(names{index}) = addition.(names{index});
            end
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        XAxis % deprecated: use Axis
    end

    methods
        function value = get.XAxis(obj)
            value = obj.Axis;
        end

        function set.XAxis(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Axis = value;
        end
    end
end

function [metadata,ids,rows]=diagnosticCohortMetadata(common,ids,rows,count,name)
    %diagnosticCohortMetadata - Resolve query identities before preprocessing
    if isempty(rows),rows=(1:count)';end
    if isempty(ids),ids=lower(string(name))+"-"+string(rows(:));end
    metadata=common;
    metadata.SampleIDs=ids;
    metadata.OriginalRows=rows;
end

function show = showControlsValue(value, visible)
    %showControlsValue - Resolve ShowControls: [] follows the figure visibility
    if isempty(value)
        show = string(visible) == "on";
    elseif (islogical(value) || isnumeric(value)) && isscalar(value) && ...
            isreal(value) && (value == 0 || value == 1)
        show = logical(value);
    else
        error('patworks:inspector:InvalidShowControls', ...
            'ShowControls must be true, false or [] (controls on visible figures only).');
    end
end

function found = containsComposite(steps)
    %containsComposite - Identify direct or nested feature-branch prefixes
    found = false;
    for index=1:numel(steps)
        step = steps{index};
        if isa(step,'patworks.compose.ColumnTransformer') || ...
                isa(step,'patworks.Pipeline') && containsComposite(step.Steps)
            found = true;
            return
        end
    end
end

function masks = clearedMasks(masks)
    names = fieldnames(masks);
    for index = 1:numel(names)
        masks.(names{index})(:) = false;
    end
end

function tf = isIndexAxis(values)
    %isIndexAxis - Whether the coordinates are the variable indices 1..p
    tf = isnumeric(values) && ~isempty(values) && ...
        isequal(double(values(:)),(1:numel(values)).');
end

function title = cohortTitle(name)
    switch string(name)
        case "train"
            title = "Train";
        case "test"
            title = "Test";
        case "val"
            title = "Validation";
        otherwise
            title = string(name);
    end
end

function names = axisColumns(T)
    %axisColumns - Numeric vector columns: the possible axes of a diagnostic view
    names = string(T.Properties.VariableNames);
    keep = arrayfun(@(n) isnumeric(T.(n)) && size(T.(n),2) == 1 && ...
        any(isfinite(T.(n))),names);
    names = names(keep);
end

function names = colorColumns(T)
    %colorColumns - "Cohort" and every other one-column variable except SampleID
    names = string(T.Properties.VariableNames);
    keep = arrayfun(@(n) size(T.(n),2) == 1 && ~ismember(n,["Cohort" "SampleID"]) && ...
        (isnumeric(T.(n)) || islogical(T.(n)) || isstring(T.(n)) || ...
        iscategorical(T.(n)) || iscellstr(T.(n))),names);
    names = ["Cohort" names(keep)];
end

function T = appendSamples(T, samples)
    %appendSamples - The sample-table columns after the model columns
    if isempty(samples) || width(samples) == 0
        return
    end
    samples.Properties.RowNames = {};
    names = samples.Properties.VariableNames;
    samples.Properties.VariableNames = matlab.lang.makeUniqueStrings(names,T.Properties.VariableNames);
    T = [T samples];
end

function T = stackTables(parts)
    %stackTables - Stack cohort tables whose sample tables may differ
    names = strings(1,0);
    for k = 1:numel(parts)
        names = [names setdiff(string(parts{k}.Properties.VariableNames),names,'stable')]; %#ok<AGROW>
    end
    for k = 1:numel(parts)
        part = parts{k};
        for name = setdiff(names,string(part.Properties.VariableNames),'stable')
            template = [];
            for j = 1:numel(parts)
                if any(string(parts{j}.Properties.VariableNames) == name)
                    template = parts{j}.(name);
                    break
                end
            end
            part.(name) = missingLike(template,height(part));
        end
        parts{k} = part(:,cellstr(names));
    end
    T = vertcat(parts{:});
end

function value = missingLike(template, count)
    if isnumeric(template) || islogical(template)
        value = NaN(count,1);
    elseif iscategorical(template)
        value = categorical(NaN(count,1));
    elseif isdatetime(template)
        value = NaT(count,1);
    elseif isduration(template)
        value = seconds(NaN(count,1));
    else
        value = strings(count,1)+missing;
    end
end

function hit = nearestSample(axesHandle, point)
    %nearestSample - The sample within 3 % of the axes nearest to POINT
    hit = [];
    if ~isappdata(axesHandle,'PATworksSelectable')
        return
    end
    layers = getappdata(axesHandle,'PATworksSelectable');
    scaleX = axisScale(axesHandle,'X');
    scaleY = axisScale(axesHandle,'Y');
    px = scaleX(point(1));
    py = scaleY(point(2));
    best = 0.03;
    for layer = reshape(layers,1,[])
        if layer.Kind == "points"
            distance = hypot(scaleX(layer.X)-px,scaleY(layer.Y)-py);
        else
            [~,column] = min(abs(layer.X-point(1)));
            distance = abs(scaleY(layer.Y(:,column))-py);
        end
        if isempty(distance)
            continue
        end
        [value,index] = min(distance);
        if value < best
            best = value;
            hit = struct('Cohort',layer.Cohort,'Row',layer.Rows(index));
        end
    end
end

function scale = axisScale(axesHandle, which)
    %axisScale - Map data values of one axis to fractions of the axes
    limits = double(axesHandle.([which 'Lim']));
    if string(axesHandle.([which 'Scale'])) == "log"
        limits = log10(limits);
        scale = @(v) (log10(double(v))-limits(1))/diff(limits);
    else
        scale = @(v) (double(v)-limits(1))/diff(limits);
    end
end

function drawSelectionMark(axesHandle, layer, chosen)
    %drawSelectionMark - A dark ring per selected point, a dark trace per spectrum
    common = {'Tag','PATworksSelectionMark','HitTest','off','PickableParts','none', ...
        'HandleVisibility','off'};
    dark = [0.13 0.13 0.13];
    if layer.Kind == "points"
        mark = line(axesHandle,layer.X(chosen),layer.Y(chosen),'LineStyle','none', ...
            'Marker','o','MarkerSize',12,'LineWidth',1.6,'Color',dark,common{:});
    else
        traces = layer.Y(chosen,:).';
        count = size(traces,2);
        x = repmat([layer.X(:); NaN],count,1);
        y = [traces; NaN(1,count)];
        mark = line(axesHandle,x,y(:),'LineStyle','-','LineWidth',1.8,'Color',dark,common{:});
    end
    mark.Annotation.LegendInformation.IconDisplayStyle = 'off';
end

function nameQLimit(axesHandle, confidence)
    % The name of the Q limit line, as the T² limits have one.
    for handle = reshape(findall(axesHandle,'Tag','PATworksDistanceYLimit'),1,[])
        set(handle,'Label',sprintf('%g %% limit',100*confidence), ...
            'LabelHorizontalAlignment','right','FontSize',10);
    end
end

function text = limitLabel(limit, k)
    % The label of limit line K: one label for all lines, or one per line.
    labels = string(limit.Label);
    text = labels(min(k, numel(labels)));
end
