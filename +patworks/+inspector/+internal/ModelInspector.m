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
    end
    properties (Dependent, SetAccess = private)
        NumFeaturesIn
        NumSamples
        HotellingT2Limit
        QResidualsLimit
    end
    properties (Access = protected)
        PreprocessedCache = struct()
        ScoresCache = struct()
        HotellingDetectorCache = []
        QDetectorCache = []
        TrackedFigures = gobjects(0)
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
            obj.ensureDetectors();
            value = obj.HotellingDetectorCache.CriticalValue;
        end
        function value = get.QResidualsLimit(obj)
            obj.ensureDetectors();
            value = obj.QDetectorCache.CriticalValue;
        end

        function data = getDataset(obj, name)
            %getDataset - Return an immutable copy of an inspector split
            %   DATA = getDataset(OBJ,NAME) returns X, Y, and Labels for
            %   "train", "test", or "val" without applying preprocessing.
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
            %   Missing coordinates or other width changes use zero-based
            %   indices, matching the source inspector's plotting contract.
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
            %   limits without refitting the existing latent model.
            %
            %   See also summary, HotellingT2Limit, QResidualsLimit
            information = struct('NumComponents',obj.NumComponents, ...
                'HotellingT2Limit',obj.HotellingT2Limit, ...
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
            %       patworks.inspector.latentDiagnostics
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
            data=patworks.inspector.latentDiagnostics(obj.Model,obj.Datasets.train.X, ...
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
            end
            obj.sizeFigure(figureHandle,options.FigSize);
            obj.trackFigures(struct('loadings',figureHandle));
        end

        function figures = createLatentScoresFigures(obj, dataset, components, options)
            %createLatentScoresFigures - Plot one or more latent score views
            %   FIGS = createLatentScoresFigures(OBJ,DATASET,I) accepts a
            %   one-based scalar, a pair, or a cell vector of such views.
            %   Multiple datasets share the same axes in each score view.
            %
            %   See also createLatentDistanceFigure, inspect
            arguments
                obj
                dataset = "train"
                components = [1 2]
                options.ColorBy = []
                options.AnnotateBy = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8 6]
                options.ColorMode = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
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

        function figureHandle = createLatentDistanceFigure(obj, dataset, options)
            %createLatentDistanceFigure - Plot training-calibrated T2 and Q
            %   FIG = createLatentDistanceFigure(OBJ,DATASET) overlays
            %   selected datasets with common training-calibrated limits.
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
                plotObject = patworks.plotting.DistancesPlot( ...
                    q.predictResiduals(data.X,Metadata=obj.Metadata), ...
                    X=hotelling.predictResiduals(data.X,Metadata=obj.Metadata), ...
                    ColorBy=colors,Annotations=labels,Label=names(index), ...
                    ColorMode=options.ColorMode, ...
                    ConfidenceLines=[hotelling.CriticalValue q.CriticalValue]);
                plotObject.render(axesHandle);
            end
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
            names = obj.datasetNames(dataset);
            figures = struct('raw_spectra',obj.drawSpectra(names,false,options));
            if ~isempty(obj.Preprocessing)
                figures.preprocessed_spectra = obj.drawSpectra(names,true,options);
            end
            obj.trackFigures(figures);
        end
    end

    methods (Access = protected)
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
                    supplied = {[1 2],[2 3]};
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
            axesHandle = axes(figureHandle);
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
                    ColorBy=colors,Annotations=labels,Label=names(index), ...
                    ColorMode=options.ColorMode);
                if isempty(colors)
                    plotObject.render(axesHandle, ...
                        Color=patworks.plotting.Style.DatasetColors.(char(names(index))), ...
                        Marker=patworks.plotting.Style.DatasetMarkers.(char(names(index))));
                else
                    plotObject.render(axesHandle);
                end
            end
            if numel(spec) == 2
                training = obj.getLatentScores('train');
                patworks.plotting.addConfidenceEllipse(axesHandle, ...
                    training(:,spec(1)),training(:,spec(2)), ...
                    Confidence=obj.Confidence, ...
                    EdgeColor=patworks.plotting.Style.ThresholdColor, ...
                    LineWidth=1.3,LineStyle='--',Alpha=0.85, ...
                    Label=sprintf('%.0f%% Cal Ellipse',100*obj.Confidence));
                patworks.plotting.internal.updateLegend(axesHandle);
            else
                xlabel(axesHandle,'Sample Index / Color Value');
                ylabel(axesHandle,obj.ComponentLabel+string(spec));
            end
            title(axesHandle,'Scores');
            obj.sizeFigure(figureHandle,options.FigSize);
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
                    plotObject.render(axesHandle, ...
                        Color=patworks.plotting.Style.DatasetColors.(char(names(index))));
                else
                    plotObject.render(axesHandle);
                end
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

        function trackFigures(obj, figures)
            names = fieldnames(figures);
            for index = 1:numel(names)
                value = figures.(names{index});
                if isgraphics(value,'figure')
                    obj.TrackedFigures(end+1) = value;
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
