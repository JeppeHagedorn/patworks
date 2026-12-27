classdef PLSInspector < patworks.inspector.internal.ModelInspector
    %PLSInspector - Explore a fitted PLS model in linked diagnostic figures
    %   INSPECTOR = patworks.inspector.PLSInspector(MODEL, XCAL, YCAL) keeps a
    %   fitted PLS model (or a Pipeline ending in one) with its calibration
    %   data and, optionally, test and validation sets; nothing is refitted.
    %   inspect(INSPECTOR) opens every standard figure (scores, loadings,
    %   explained variance, predicted vs measured, residuals, Q/T², Cook's
    %   distance, spectra); the create...Plot methods open single interactive
    %   views where clicking selects samples. Use it to explore a model
    %   interactively; use the patworks.plot functions for single figures in
    %   scripts and reports.
    %
    %   INSPECTOR = patworks.inspector.PLSInspector(MODEL, D) takes the
    %   SpectralData D instead: its Samples.Role column splits it into
    %   calibration, test and validation rows (all rows are calibration rows
    %   without a Role), and the responses, axis, sample IDs and sample table
    %   come from D. patworks.inspect(MODEL, D) does this and opens inspect.
    %
    %   Inputs:
    %       MODEL      - fitted continuous PLS, or a fitted Pipeline ending in one
    %       XCAL, YCAL - numeric calibration spectra and responses, or a
    %                    SpectralData D in place of both
    %
    %   Options:
    %       XTest, YTest - test spectra and responses (both, or neither);
    %                      XTest may be a SpectralData holding both
    %       XValidation, YValidation - validation spectra and responses
    %       Axis         - one coordinate per raw variable, e.g. wavelengths
    %       Confidence   - confidence of the T², Q, leverage and studentized
    %                      residual limits (0.95)
    %       Metadata     - metadata for the fitted preprocessing (struct());
    %                      XAxisUnits also names the spectral axis of the
    %                      plots ("nm": Wavelength (nm)); a SpectralData
    %                      brings its own axis name and units; ResponseUnits
    %                      (one text, or one per response) adds the unit to
    %                      the prediction and residual axes, as the units of
    %                      a SpectralData do
    %       StepNames    - names of the preprocessing steps in summaries
    %   Options of inspect:
    %       Response    - response to plot (1); ComponentsScores - score views,
    %       a component, a pair or a cell of them; LoadingsComponents;
    %       VarianceThreshold (0.95); ColorBy, ColorMode, AnnotateBy;
    %       PlotConfig - figure sizes (InspectorPlotConfig); Visible ("on");
    %       ShowControls - popup menus and Previous/Next buttons in the
    %       scores figures that change the plotted components ([] = only
    %       when Visible is "on"; true or false decides explicitly)
    %   Options of the interactive views (create...Plot and get... methods):
    %       Components       - component numbers or LV counts shown
    %                          ([] = all fitted)
    %       InitialComponent - LV count shown first by
    %                          createLatentDiagnosticsPlot and
    %                          createCooksDistancePlot ([] = the last count
    %                          with defined values)
    %       SampleIDs, OriginalRows, TestOriginalRows, ValidationOriginalRows
    %                        - sample labels and source rows ([] = the
    %                          inspector's labels and rows 1..N)
    %       Colors, Colormap - colours ([] = the PATworks style)
    %       Columns          - panels per row in createInnerRelationsPlot
    %                          (default 0 = automatic)
    %       ShareYLim        - one y-range for every inner-relation panel
    %                          (default [] = true only for "direct-scores")
    %       YScoreMode       - inner-relation y scores: "deflated" (default),
    %                          "unit-direction", "direct-scores" or "projection"
    %       IncludeTest, IncludeValidation - overlay the test and validation
    %                          sets (default true)
    %       Method           - Cook's distance: "conditional" (default; LVs and
    %                          preprocessing fixed, the classical formula) or
    %                          "refit" (refit without each sample); see
    %                          patworks.outliers.CooksDistance
    %       NJobs            - workers for Method="refit" (default "auto")
    %       ViewMode         - outlier triage view: "2d" (default) or "3d"
    %       AnnotateFlagged  - label the flagged samples in the triage view
    %                          (default true)
    %       Seed, NumBootstraps - getValidationStatistics batch bootstrap:
    %                          seed (default 2300) and number of resamples
    %                          (default 0 = no intervals)
    %       Visible          - "on" (default) or "off"
    %       FigSize          - [width height] in inches (defaults: [9.2 6.4]
    %                          triage, [12 6] influence explorer, [6 6] or
    %                          [8 4] single plots, [] = automatic for inner
    %                          relations)
    %
    %   Properties: RMSETrain, RMSETest, RMSEVal, R2..., SEP..., Syx...,
    %   Slope... (per dataset), HotellingT2Limit (the T² limit of a test or
    %   validation row, HotellingT2.PredictionLimit),
    %   HotellingT2CalibrationLimit (of a calibration row,
    %   HotellingT2.CalibrationLimit), QResidualsLimit, Model, Estimator,
    %   Datasets, NumComponents, NumSamples, Axis, ResponseNames,
    %   ResponseUnits.
    %   T² divides the scores by their calibration variances on an N-1
    %   divisor; the distance figure and showDiagnostic draw the limit of
    %   each cohort (calibration rows: the calibration limit, when the
    %   train cohort is the rows the model was fitted on; other rows: the
    %   new-row limit), so they flag the samples sampleDiagnostics,
    %   OutlierTriagePlot and the Diagnostics window flag. See the T²
    %   table in docs/DIAGNOSTICS.md.
    %
    %   Methods (dataset names are "train", "test", "val"):
    %       inspect, inspectSpectra, closeFigures - standard figure sets
    %       createLatentScoresFigures, setScoreComponents(FIG, [A B]) - score
    %       views, and another component pair in an open scores figure
    %       setXYScoresComponent(FIG, K) - another component in the
    %       x_vs_y_scores window of inspect
    %       createPredictedVsActualPlot, createResidualsPlot, createQQPlot,
    %       createResidualDistributionPlot - prediction plots
    %       createInnerRelationsPlot, createLatentDiagnosticsPlot,
    %       createCooksDistancePlot, createOutlierTriagePlot,
    %       createInfluenceExplorer - linked interactive views
    %       getXScores, getYScores, getXLoadings, getXWeights, getXRotations,
    %       getRegressionCoefficients, getPredictions, getInnerRelations,
    %       getRegressionInfluence, getValidationStatistics, summary - data
    %       diagnostics - one row per sample: scores, T², Q, measured,
    %       predicted, residual, leverage, studentized residual, Cook's
    %       distance and the sample table
    %       showDiagnostic, setDiagnosticAxes - any two of those columns
    %       against each other, chosen from menus
    %       select, clearSelection, Selection - the samples selected in
    %       every open view (a click selects, Shift-click adds or removes)
    %
    %   Notes:
    %       RMSE and R2 are the means of the per-response values (as
    %       patworks.metrics.rmse). The inspector is a handle object;
    %       closeFigures closes the figures it opened.
    %       For a PLS that extracted fewer components than NumComponents
    %       (its MaxStableComponents) the regression diagnostics (leverage,
    %       studentized residual, Cook's distance) use the stable
    %       components, as sampleDiagnostics; the properties
    %       LeverageDetector and StudentizedDetector then raise
    %       patworks:outliers:SingularScores. getRegressionInfluence keeps
    %       one page per component count, with a NaN Cook's distance above
    %       MaxStableComponents; createCooksDistancePlot opens on the last
    %       count that has values.
    %       Guide: docs/DIAGNOSTICS.md.
    %       XAxis= is a deprecated alias of Axis= (warns once per session);
    %       the XAxis property reads Axis.
    %       XAxisLabel= (createInfluenceExplorer) is a deprecated alias of
    %       AxisLabel=, the label of the spectral axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       inspector = patworks.inspector.PLSInspector(model, cal.X, cal.Y, XTest=test.X, YTest=test.Y, Axis=d.Axis);
    %       fprintf("RMSEC %.3f, RMSEP %.3f\n", inspector.RMSETrain, inspector.RMSETest);
    %       figures = inspect(inspector, ["train" "test"], Visible="off");
    %       closeFigures(inspector);
    %
    %   See also patworks.inspector.PCAInspector, patworks.plot.predicted,
    %   patworks.plot.outlierMap, patworks.inspector.InspectorPlotConfig

    properties (Dependent, SetAccess = private)
        RMSETrain
        RMSETest
        RMSEVal
        R2Train
        R2Test
        R2Val
        SEPTrain
        SEPTest
        SEPVal
        SyxTrain
        SyxTest
        SyxVal
        SlopeTrain
        SlopeTest
        SlopeVal
        LeverageDetector
        StudentizedDetector
    end
    properties (Access = private)
        YScoresCache = struct()
        PredictionsCache = struct()
        LeverageDetectorCache = []
        StudentizedDetectorCache = []
        InfluenceCache = []
        InfluenceChecked = false
    end

    methods
        function obj = PLSInspector(model, XTrain, YTrain, options)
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
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.inspector.PLSInspector", []);
            if isa(XTrain,'patworks.SpectralData')
                [XTrain,YTrain,options] = patworks.inspector.internal.fromSpectralData( ...
                    XTrain,YTrain,options,"pls");
            else
                mustBeNumeric(XTrain); mustBeReal(XTrain); mustBeFinite(XTrain); mustBeNonempty(XTrain);
                mustBeNumeric(YTrain); mustBeReal(YTrain); mustBeFinite(YTrain); mustBeNonempty(YTrain);
            end
            obj@patworks.inspector.internal.ModelInspector( ...
                model,XTrain,YTrain,options,"pls");
            names = fieldnames(obj.Datasets);
            for index = 1:numel(names)
                target = obj.Datasets.(names{index}).Y;
                if ~isnumeric(target)
                    error('patworks:inspector:InvalidResponses', ...
                        'Regression inspection requires numeric continuous responses.');
                end
            end
        end

        function value = get.RMSETrain(obj)
            value = obj.regressionRMSE('train');
        end
        function value = get.RMSETest(obj)
            value = obj.optionalMetric('test','rmse');
        end
        function value = get.RMSEVal(obj)
            value = obj.optionalMetric('val','rmse');
        end
        function value = get.R2Train(obj)
            value = obj.regressionR2('train');
        end
        function value = get.R2Test(obj)
            value = obj.optionalMetric('test','r2');
        end
        function value = get.R2Val(obj)
            value = obj.optionalMetric('val','r2');
        end
        function value = get.SEPTrain(obj)
            value = obj.regressionSEP('train');
        end
        function value = get.SEPTest(obj)
            value = obj.optionalMetric('test','sep');
        end
        function value = get.SEPVal(obj)
            value = obj.optionalMetric('val','sep');
        end
        function value = get.SyxTrain(obj)
            value = obj.regressionSyx('train');
        end
        function value = get.SyxTest(obj)
            value = obj.optionalMetric('test','syx');
        end
        function value = get.SyxVal(obj)
            value = obj.optionalMetric('val','syx');
        end
        function value = get.SlopeTrain(obj)
            value = obj.regressionSlope('train');
        end
        function value = get.SlopeTest(obj)
            value = obj.optionalMetric('test','slope');
        end
        function value = get.SlopeVal(obj)
            value = obj.optionalMetric('val','slope');
        end
        function detector = get.LeverageDetector(obj)
            if isempty(obj.LeverageDetectorCache)
                template = patworks.outliers.Leverage(obj.Model,Confidence=obj.Confidence);
                obj.LeverageDetectorCache = template.fit( ...
                    obj.Datasets.train.X,obj.Datasets.train.Y,Metadata=obj.Metadata);
            end
            detector = obj.LeverageDetectorCache;
        end
        function detector = get.StudentizedDetector(obj)
            if isempty(obj.StudentizedDetectorCache)
                template = patworks.outliers.StudentizedResiduals( ...
                    obj.Model,Confidence=obj.Confidence);
                obj.StudentizedDetectorCache = template.fit( ...
                    obj.Datasets.train.X,obj.Datasets.train.Y,Metadata=obj.Metadata);
            end
            detector = obj.StudentizedDetectorCache;
        end

        function axesHandle = setXYScoresComponent(obj, figureHandle, component)
            %setXYScoresComponent - Show another component in the X-vs-Y scores window
            %   setXYScoresComponent(OBJ,FIG,K) redraws FIG (the
            %   x_vs_y_scores figure of inspect) with the X score of
            %   component K against its Y score, for every cohort of the
            %   view, with the calibration line, statistics card, legend
            %   and the shared selection. The component menu and the
            %   Previous/Next buttons of the window call this method.
            %   AX = setXYScoresComponent(...) returns the new axes.
            %
            %   See also inspect, setScoreComponents
            if ~isa(figureHandle,'matlab.ui.Figure') || ~isscalar(figureHandle) || ...
                    ~isgraphics(figureHandle,'figure') || ...
                    ~isappdata(figureHandle,'PATworksXYView') || ...
                    ~any(obj.TrackedFigures == figureHandle)
                error('patworks:inspector:InvalidScoresFigure', ...
                    'Supply the open X-vs-Y scores figure of this inspector.');
            end
            if ~isnumeric(component) || ~isscalar(component) || ~isreal(component) || ...
                    component ~= round(component) || component < 1 || component > obj.NumComponents
                error('patworks:inspector:InvalidComponent', ...
                    'Supply one component number from 1 to %d.', obj.NumComponents);
            end
            state = getappdata(figureHandle,'PATworksXYView');
            state.Component = double(component);
            setappdata(figureHandle,'PATworksXYView',state);
            axesHandle = obj.fillXYScores(figureHandle);
            if state.HasControls
                set(findall(figureHandle,'Tag','PATworksXYComponent'),'Value',state.Component);
            end
            obj.refreshSelection(figureHandle);
        end

        function scores = getXScores(obj, dataset)
            %getXScores - Return predictor scores for a retained dataset
            %   T = getXScores(OBJ,DATASET) defaults to the training data.
            %
            %   See also getYScores, getXLoadings
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            scores = obj.getLatentScores(dataset);
        end

        function scores = getYScores(obj, dataset)
            %getYScores - Project observed responses onto fitted Y rotations
            %   U = getYScores(OBJ,DATASET) uses that split's observed Y.
            %
            %   See also getXScores, getPredictions
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            data = obj.getDataset(dataset);
            key = char(dataset);
            if ~isfield(obj.YScoresCache,key)
                [~,obj.YScoresCache.(key)] = obj.Estimator.transform( ...
                    obj.getPreprocessedData(dataset),data.Y);
            end
            scores = obj.YScoresCache.(key);
        end

        function data = getInnerRelations(obj,dataset,options)
            %getInnerRelations - Return observed-response component relations
            %   DATA = getInnerRelations(OBJ,DATASET) uses sequentially
            %   deflated observed responses and the calibrated model/prefix.
            %
            %   DATA = getInnerRelations(...,Components=I,YScoreMode=MODE)
            %   selects original component numbers and an explicit score
            %   convention. The existing getYScores projection is unchanged.
            %
            %   See also createInnerRelationsPlot, plsInnerRelations
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
                options.Components = []
                options.YScoreMode {mustBeTextScalar,mustBeMember( ...
                    options.YScoreMode,["deflated","unit-direction","direct-scores","projection"])} = "deflated"
            end
            split = obj.getDataset(dataset);
            data = patworks.diagnostics.plsInnerRelations(obj.Model,split.X,split.Y, ...
                Components=options.Components,YScoreMode=options.YScoreMode,Metadata=obj.Metadata);
        end

        function [figureHandle,axesHandles,display] = createInnerRelationsPlot(obj,options)
            %createInnerRelationsPlot - Compare corresponding PLS components
            %   FIG = createInnerRelationsPlot(OBJ) plots every component,
            %   overlaying available calibration, test and validation data.
            %   Every comparison line is fitted on calibration scores only.
            %
            %   [FIG,AX,DISPLAY] = createInnerRelationsPlot(...,Components=I)
            %   returns axes and a reusable native display. ColorBy="y"
            %   colors by Response; it does not change multiresponse U.
            %   Set YScoreMode="unit-direction" to retain response-direction
            %   magnitude in the slope, or "projection" for global Y scores.
            %
            %   IncludeTest=false and IncludeValidation=false hide external
            %   splits. Visible="off" and FigSize support exported figures.
            %   closeFigures closes this inspector's relation figures.
            %
            %   See also getInnerRelations, patworks.plotting.InnerRelationsPlot
            arguments
                obj
                options.Components = []
                options.YScoreMode {mustBeTextScalar,mustBeMember( ...
                    options.YScoreMode,["deflated","unit-direction","direct-scores","projection"])} = "deflated"
                options.ShareYLim = []
                options.IncludeTest (1,1) {mustBeA(options.IncludeTest,'logical')} = true
                options.IncludeValidation (1,1) {mustBeA(options.IncludeValidation,'logical')} = true
                options.ColorBy = "y"
                options.ColorMode = []
                options.Colormap = []
                options.AnnotateBy = []
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = []
                options.Columns (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = 0
                options.OriginalRows=[]
                options.TestOriginalRows=[]
                options.ValidationOriginalRows=[]
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            obj.targetIndex(options.Response,size(obj.Datasets.train.Y,2));
            calibration = obj.getInnerRelations('train',Components=options.Components, ...
                YScoreMode=options.YScoreMode);
            includeTest = options.IncludeTest && isfield(obj.Datasets,'test');
            includeValidation = options.IncludeValidation && isfield(obj.Datasets,'val');
            splitCount = 1+double(includeTest)+double(includeValidation);
            settings = struct('ComponentNumbers',calibration.Components, ...
                'ScoreDefinition',calibration.ScoreDefinition, ...
                'ColorBy',{obj.targetColors(options.ColorBy,'train',splitCount,options.Response)}, ...
                'ColorMode',options.ColorMode, ...
                'Colormap',{options.Colormap}, ...
                'Annotations',{obj.annotationValues(options.AnnotateBy,'train')}, ...
                'SampleIDs',{obj.Datasets.train.Labels});   % {}: cellstr values must not expand the struct
            settings.OriginalRows=options.OriginalRows;
            if (ischar(options.ColorBy) || isstring(options.ColorBy)) && ...
                    isscalar(string(options.ColorBy)) && string(options.ColorBy)=="y"
                settings.ColorbarLabel = "Observed response "+string(options.Response);
            end
            if includeTest
                settings.TestOriginalRows=options.TestOriginalRows;
                external = obj.getInnerRelations('test',Components=options.Components, ...
                    YScoreMode=options.YScoreMode);
                settings.XTestScores = external.XScores;
                settings.YTestScores = external.YScores;
                settings.TestColorBy = obj.targetColors(options.ColorBy,'test',splitCount,options.Response);
                settings.TestAnnotations = obj.annotationValues(options.AnnotateBy,'test');
                settings.TestSampleIDs = obj.Datasets.test.Labels;
            end
            if includeValidation
                settings.ValidationOriginalRows=options.ValidationOriginalRows;
                external = obj.getInnerRelations('val',Components=options.Components, ...
                    YScoreMode=options.YScoreMode);
                settings.XValidationScores = external.XScores;
                settings.YValidationScores = external.YScores;
                settings.ValidationColorBy = obj.targetColors(options.ColorBy,'val',splitCount,options.Response);
                settings.ValidationAnnotations = obj.annotationValues(options.AnnotateBy,'val');
                settings.ValidationSampleIDs = obj.Datasets.val.Labels;
            end
            args = namedargs2cell(settings);
            display = patworks.plotting.InnerRelationsPlot( ...
                calibration.XScores,calibration.YScores,args{:});
            if isempty(options.ShareYLim)
                shareY = (string(options.YScoreMode) == "direct-scores");
            else
                shareY = logical(options.ShareYLim);
            end
            [figureHandle,axesHandles] = display.show(Visible=options.Visible, ...
                FigSize=options.FigSize,Columns=options.Columns,ShareYLim=shareY);
            obj.TrackedFigures(end+1) = figureHandle;
        end

        function [fig,ax,viewer] = createOutlierTriagePlot(obj,options)
            %createOutlierTriagePlot - Open 2-D or 3-D (Reduced T^2, Reduced Q, Cook's D) triage
            %   [FIG,AX,VIEW] = createOutlierTriagePlot(OBJ,ViewMode="3d")
            %   creates an interactive SelectionLink-compatible outlier triage
            %   display separating good high-leverage anchors from spectral Q
            %   anomalies and influential reference-assay suspects.
            %
            %   See also createInnerRelationsPlot, createCooksDistancePlot,
            %       patworks.plotting.OutlierTriagePlot
            arguments
                obj
                options.ViewMode {mustBeTextScalar,mustBeMember(options.ViewMode,["2d","3d"])} = "2d"
                options.IncludeTest (1,1) logical = true
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.AnnotateFlagged (1,1) logical = true
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.FigSize (1,2) double {mustBePositive,mustBeFinite} = [9.2 6.4]
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            obj.targetIndex(options.Response,size(obj.Datasets.train.Y,2));
            xTest = []; yTest = []; teIDs = [];
            if options.IncludeTest && isfield(obj.Datasets,'test')
                xTest = obj.Datasets.test.X;
                yTest = obj.Datasets.test.Y;
                teIDs = obj.Datasets.test.Labels;
            end
            viewer = patworks.plotting.OutlierTriagePlot(obj.Model, ...
                obj.Datasets.train.X, obj.Datasets.train.Y, ...
                XTest=xTest, YTest=yTest, Confidence=obj.Confidence, ...
                Response=options.Response, ViewMode=string(options.ViewMode), ...
                SampleIDs=obj.Datasets.train.Labels, TestSampleIDs=teIDs, ...
                Metadata=obj.Metadata);
            [fig,ax] = viewer.show(Visible=options.Visible, FigSize=options.FigSize, ...
                AnnotateFlagged=options.AnnotateFlagged);
            obj.TrackedFigures(end+1) = fig;
        end

        function data=getRegressionInfluence(obj,options)
            %getRegressionInfluence - Calculate calibration Cook diagnostics
            %   DATA = getRegressionInfluence(OBJ) uses the fitted score
            %   design. Method="refit" repeats deleted-case fits with the
            %   same settings, including training-only preprocessing.
            %
            %   See also createCooksDistancePlot,
            %       patworks.diagnostics.regressionInfluence
            arguments
                obj
                options.Components=[]
                options.Method {mustBeTextScalar,mustBeMember(options.Method,["conditional","refit"])}="conditional"
                options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
            end
            data=patworks.diagnostics.regressionInfluence(obj.Model, ...
                obj.Datasets.train.X,obj.Datasets.train.Y,Components=options.Components, ...
                Metadata=obj.Metadata,Method=options.Method,NJobs=options.NJobs);
        end

        function [fig,ax,viewer]=createCooksDistancePlot(obj,options)
            %createCooksDistancePlot - Explore calibration regression influence
            %   FIG = createCooksDistancePlot(OBJ) opens Cook's distance and
            %   residual-versus-leverage panels with sample selection.
            %   [FIG,AX,VIEW] also returns axes and the reusable display.
            %
            %   See also getRegressionInfluence, createLatentDiagnosticsPlot,
            %       patworks.plotting.RegressionInfluencePlot
            arguments
                obj
                options.Components=[]
                options.InitialComponent=[]
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.Method {mustBeTextScalar,mustBeMember(options.Method,["conditional","refit"])}="conditional"
                options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
                options.SampleIDs=[]
                options.OriginalRows=[]
                options.Colors=[]
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=[12 6]
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            ids=options.SampleIDs;if isempty(ids),ids=obj.Datasets.train.Labels;end
            viewer=patworks.plotting.RegressionInfluencePlot(obj.Model, ...
                obj.Datasets.train.X,obj.Datasets.train.Y,Components=options.Components, ...
                InitialComponent=options.InitialComponent,Response=options.Response, ...
                Method=options.Method,NJobs=options.NJobs,Metadata=obj.Metadata, ...
                SampleIDs=ids,OriginalRows=options.OriginalRows,Colors=options.Colors);
            [fig,ax]=viewer.show(Visible=options.Visible,FigSize=options.FigSize);
            obj.TrackedFigures(end+1)=fig;
        end

        function loadings = getXLoadings(obj, components)
            %getXLoadings - Return selected predictor loading columns
            %   P = getXLoadings(OBJ,I) selects one-based components I.
            %   Omitting I returns all retained model components.
            %
            %   See also getXWeights, getXRotations
            arguments
                obj
                components = []
            end
            loadings = patworks.inspector.internal.selectComponents( ...
                obj.Estimator.XLoadings,components);
        end

        function weights = getXWeights(obj, components)
            %getXWeights - Return selected predictor weight columns
            %   W = getXWeights(OBJ,I) selects one-based components I.
            %
            %   See also getXLoadings, getXRotations
            arguments
                obj
                components = []
            end
            weights = patworks.inspector.internal.selectComponents( ...
                obj.Estimator.XWeights,components);
        end

        function rotations = getXRotations(obj, components)
            %getXRotations - Return selected predictor projection columns
            %   R = getXRotations(OBJ,I) selects one-based components I.
            %
            %   See also getXWeights, getXScores
            arguments
                obj
                components = []
            end
            rotations = patworks.inspector.internal.selectComponents( ...
                obj.Estimator.XRotations,components);
        end

        function coefficients = getRegressionCoefficients(obj)
            %getRegressionCoefficients - Return coefficients, features by targets
            %   B = getRegressionCoefficients(OBJ) returns original-unit
            %   coefficients, including all observed response variables.
            %
            %   See also getPredictions, getXLoadings
            coefficients = obj.Estimator.Coef.';
        end

        function variance = getExplainedXVarianceRatio(obj)
            %getExplainedXVarianceRatio - Return per-component X variance fractions
            %   V = getExplainedXVarianceRatio(OBJ) returns a column vector.
            %
            %   See also getExplainedYVarianceRatio, summary
            variance = obj.Estimator.ExplainedXVarianceRatio(:);
        end

        function variance = getExplainedYVarianceRatio(obj)
            %getExplainedYVarianceRatio - Return per-component Y variance fractions
            %   V = getExplainedYVarianceRatio(OBJ) returns a column vector.
            %
            %   See also getExplainedXVarianceRatio, summary
            variance = obj.Estimator.ExplainedYVarianceRatio(:);
        end

        function variance = getLatentYExplainedVariance(obj)
            variance = obj.getExplainedYVarianceRatio();
        end

        function predictions = getPredictions(obj, dataset)
            %getPredictions - Predict a retained dataset through the fitted prefix
            %   Y = getPredictions(OBJ,DATASET) caches continuous predictions.
            %
            %   See also regressionRMSE, getRegressionStats
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            key = char(dataset);
            if ~isfield(obj.PredictionsCache,key)
                obj.PredictionsCache.(key) = ...
                    obj.Estimator.predict(obj.getPreprocessedData(dataset));
            end
            predictions = obj.PredictionsCache.(key);
        end

        function result = getValidationStatistics(obj,options)
            %getValidationStatistics - Compare responses across retained cohorts
            %   R = getValidationStatistics(OBJ) summarizes the fitted
            %   model predictions for train and any test and val datasets.
            %
            %   Supply Batches as a struct with a batch vector for each
            %   retained cohort. NumBootstraps enables within-cohort whole-
            %   batch intervals. ResponseNames labels the response columns.
            %   SpecimenIDs, ScanIDs and Conditions accept the same cohort
            %   structure to describe physical replicates and acquisitions.
            %
            %   See also patworks.metrics.regressionStatistics,
            %       patworks.plotting.plotRegressionResiduals
            arguments
                obj
                options.Batches (1,1) struct = struct()
                options.SpecimenIDs (1,1) struct = struct()
                options.ScanIDs (1,1) struct = struct()
                options.Conditions (1,1) struct = struct()
                options.ResponseNames = []
                options.NumBootstraps = 0
                options.Seed = 2300
                options.Confidence = obj.Confidence
            end
            datasets = fieldnames(obj.Datasets);
            observed = cell(size(datasets));
            predicted = cell(size(datasets));
            cohorts = cell(size(datasets));
            for i = 1:numel(datasets)
                name = datasets{i};
                observed{i} = obj.Datasets.(name).Y;
                predicted{i} = obj.getPredictions(name);
                n = size(observed{i},1);
                cohorts{i} = repmat(string(name),n,1);
            end
            rowCounts = cellfun(@(rows)size(rows,1),observed);
            result = patworks.metrics.regressionStatistics(vertcat(observed{:}), ...
                vertcat(predicted{:}),Cohorts=vertcat(cohorts{:}), ...
                Batches=cohortLabels(options.Batches,datasets,rowCounts,"Batches"), ...
                ScanIDs=cohortLabels(options.ScanIDs,datasets,rowCounts,"ScanIDs"), ...
                SpecimenIDs=cohortLabels(options.SpecimenIDs,datasets,rowCounts,"SpecimenIDs"), ...
                Conditions=cohortLabels(options.Conditions,datasets,rowCounts,"Conditions"), ...
                ResponseNames=options.ResponseNames,NumBootstraps=options.NumBootstraps, ...
                Seed=options.Seed,Confidence=options.Confidence);
        end

        function value = regressionRMSE(obj, dataset)
            %regressionRMSE - Return the mean of the per-response RMSEs
            %   VALUE = regressionRMSE(OBJ,DATASET) uses observed responses.
            %   With several responses it is the mean of the per-response
            %   RMSEs, as patworks.metrics.rmse (not the pooled RMSE).
            %
            %   See also regressionR2, regressionBias, regressionSummary
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            value = mean(obj.predictionStatistics(dataset).RMSE);
        end

        function value = regressionR2(obj, dataset)
            %regressionR2 - Return the uniform mean of response-wise R2 scores
            %   VALUE = regressionR2(OBJ,DATASET) uses finite constant-target
            %   conventions from scikit-learn. A single sample returns NaN.
            %
            %   See also regressionRMSE, regressionBias
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            value = mean(obj.predictionStatistics(dataset).R2);
        end

        function value = regressionBias(obj, dataset)
            %regressionBias - Return the mean prediction-minus-reference error
            %   VALUE = regressionBias(OBJ,DATASET) averages the per-response
            %   biases.
            %
            %   See also regressionRMSE, regressionR2, regressionSEP
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            value = mean(obj.predictionStatistics(dataset).Bias);
        end

        function value = regressionSEP(obj, dataset)
            %regressionSEP - Return averaged bias-corrected standard error of prediction
            %   VALUE = regressionSEP(OBJ,DATASET) uses ddof = 1 per response.
            %
            %   See also regressionRMSE, regressionSyx, regressionSlope
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            data = obj.getDataset(dataset);
            value = patworks.metrics.sep(data.Y,obj.getPredictions(dataset),VectorAsSamples=false);
        end

        function value = regressionSyx(obj, dataset)
            %regressionSyx - Return averaged standard error of estimate about the linear fit
            %   VALUE = regressionSyx(OBJ,DATASET) uses n - 2 degrees of freedom.
            %
            %   See also regressionSEP, regressionSlope, regressionRMSE
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            data = obj.getDataset(dataset);
            value = patworks.metrics.syx(data.Y,obj.getPredictions(dataset),VectorAsSamples=false);
        end

        function value = regressionSlope(obj, dataset)
            %regressionSlope - Return averaged OLS slope of predicted versus observed
            %   VALUE = regressionSlope(OBJ,DATASET) averages response slopes.
            %
            %   See also regressionSEP, regressionSyx, regressionBias
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
            end
            data = obj.getDataset(dataset);
            value = patworks.metrics.slope(data.Y,obj.getPredictions(dataset),VectorAsSamples=false);
        end

        function information = regressionSummary(obj)
            %regressionSummary - Return metrics for every available response split
            %   S = regressionSummary(OBJ) contains Train, Test, Val and a
            %   Metrics structure indexed by metric and dataset names.
            %   Missing optional split fields are empty.
            %
            %   See also summary, regressionRMSE, regressionR2, regressionSEP
            information = struct('Train',[],'Test',[],'Val',[], ...
                'Metrics',struct('RMSE',struct(),'R2',struct(),'Bias',struct(), ...
                'SEP',struct(),'Syx',struct(),'Slope',struct(),'Intercept',struct()));
            names = fieldnames(obj.Datasets);
            for index = 1:numel(names)
                name = names{index};
                data = obj.getDataset(name);
                pred = obj.getPredictions(name);
                pm = patworks.regression.internal.predictionMetrics(data.Y,pred);
                metrics = struct('RMSE',obj.regressionRMSE(name), ...
                    'R2',obj.regressionR2(name),'Bias',obj.regressionBias(name), ...
                    'SEP',mean(pm.SEP),'Syx',mean(pm.Syx), ...
                    'Slope',mean(pm.Slope),'Intercept',mean(pm.Intercept));
                field = [upper(name(1)) name(2:end)];
                information.(field) = metrics;
                information.Metrics.RMSE.(name) = metrics.RMSE;
                information.Metrics.R2.(name) = metrics.R2;
                information.Metrics.Bias.(name) = metrics.Bias;
                information.Metrics.SEP.(name) = metrics.SEP;
                information.Metrics.Syx.(name) = metrics.Syx;
                information.Metrics.Slope.(name) = metrics.Slope;
                information.Metrics.Intercept.(name) = metrics.Intercept;
            end
        end

        function information = summary(obj)
            %SUMMARY - Return complete latent and regression model statistics
            %   S = SUMMARY(OBJ) includes dimensions, preprocessing details,
            %   calibrated limits, prediction errors, and X/Y variance totals.
            %
            %   See also regressionSummary, latentSummary
            information = obj.merge(obj.baseSummary(),obj.regressionSummary());
            information.ExplainedXVarianceRatio = obj.getExplainedXVarianceRatio();
            information.TotalXVariance = 100*sum(information.ExplainedXVarianceRatio);
            information.ExplainedYVarianceRatio = obj.getExplainedYVarianceRatio();
            information.TotalYVariance = 100*sum(information.ExplainedYVarianceRatio);
        end

        function statistics = getRegressionStats(obj, dataset, options)
            %getRegressionStats - Return selected-target regression diagnostics
            %   S = getRegressionStats(OBJ,DATASET,Response=I) returns
            %   raw X, selected YTrue/YPred, signed Studentized residuals,
            %   and current-batch score leverage.
            %   Studentized is that of StudentizedDetector
            %   (patworks.outliers.StudentizedResiduals fitted on the
            %   "train" rows): s^2 = SSE/(n-A-1) and h = 1/n +
            %   (t-tbar)*inv(Tc'*Tc)*(t-tbar)'; "train" rows e/(s*sqrt(1-h))
            %   when they are the model's own calibration set, every other
            %   row (test, validation, or a "train" split that is only part
            %   of the calibration set) e/(s*sqrt(1+h)). Leverages is the
            %   batch-local score leverage of LeverageDetector (no 1/n).
            %   A is NumComponents, or the stable components of a PLS that
            %   extracted fewer (its later scores are exactly zero).
            %
            %   See also StudentizedDetector, LeverageDetector, getPredictions
            arguments
                obj
                dataset {mustBeTextScalar} = "train"
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
            end
            data = obj.getDataset(dataset);
            predictions = obj.getPredictions(dataset);
            index = obj.targetIndex(options.Response,size(data.Y,2));
            stable = obj.stableComponents();
            if stable < size(obj.getLatentScores("train"),2)
                [leverage,studentized] = obj.stableRegressionStats(dataset,index,stable);
            else
                leverage = obj.LeverageDetector.predictResiduals(data.X,Metadata=obj.Metadata);
                studentized = obj.studentizedResiduals(dataset,index);
            end
            pm = patworks.regression.internal.predictionMetrics(data.Y(:,index),predictions(:,index));
            statistics = struct('X',data.X,'YTrue',data.Y(:,index), ...
                'YPred',predictions(:,index),'Studentized',studentized, ...
                'Leverages',leverage,'RMSE',pm.RMSE,'SEP',pm.SEP,'Syx',pm.Syx, ...
                'Slope',pm.Slope,'Intercept',pm.Intercept,'Bias',pm.Bias,'R2',pm.R2);
        end

        function figureHandle = createPredictedVsActualPlot(obj, dataset, options)
            %createPredictedVsActualPlot - Plot predictions against references
            %   FIG = createPredictedVsActualPlot(OBJ,DATASET) overlays
            %   selected splits. Response selects a one-based response.
            %
            %   See also createResidualsPlot, inspect
            arguments
                obj
                dataset = "train"
                options.ColorBy = "y"
                options.AnnotateBy = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [6 6]
                options.ColorMode = []
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            figureHandle = obj.drawRegressionFigure(dataset,'predicted',options);
        end

        function figureHandle = createResidualsPlot(obj, dataset, options)
            %createResidualsPlot - Plot signed Y residuals against predictions
            %   FIG = createResidualsPlot(OBJ,DATASET) uses side-by-side
            %   native axes for multiple splits and two-sigma reference bands.
            %
            %   See also createPredictedVsActualPlot, createQQPlot
            arguments
                obj
                dataset = "train"
                options.ColorBy = "y"
                options.AnnotateBy = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8 4]
                options.ColorMode = []
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            figureHandle = obj.drawRegressionFigure(dataset,'residuals',options);
        end

        function figureHandle = createQQPlot(obj, dataset, options)
            %createQQPlot - Plot residual normal quantiles with confidence bands
            %   FIG = createQQPlot(OBJ,DATASET) uses the inspector Confidence.
            %
            %   See also createResidualDistributionPlot, createResidualsPlot
            arguments
                obj
                dataset = "train"
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [6 6]
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            options.ColorBy = [];
            options.AnnotateBy = [];
            options.ColorMode = 'continuous';
            figureHandle = obj.drawRegressionFigure(dataset,'qq',options);
        end

        function figureHandle = createResidualDistributionPlot(obj, dataset, options)
            %createResidualDistributionPlot - Plot response residual histograms
            %   FIG = createResidualDistributionPlot(OBJ,DATASET) shows
            %   source-default 30-bin histograms with normal reference curves.
            %
            %   See also createQQPlot, createResidualsPlot
            arguments
                obj
                dataset = "train"
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8 4]
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            options.ColorBy = [];
            options.AnnotateBy = [];
            options.ColorMode = 'continuous';
            figureHandle = obj.drawRegressionFigure(dataset,'distribution',options);
        end

        function figures = inspect(obj, dataset, options)
            %INSPECT - Create every latent and regression diagnostic figure
            %   FIGS = INSPECT(OBJ,DATASET,Response=I) returns source-style
            %   figure keys. ComponentsScores uses one-based scalar/pair
            %   views or cells of views; the default is one window of LV1
            %   against LV2. Visible='off' supports batch use. With several
            %   cohorts and no ColorBy, every view keeps the cohort styles:
            %   calibration blue circles, test orange squares.
            %   Every figure has a title.
            %
            %   scores_k carry popup menus and Previous/Next buttons for the
            %   component on each axis when the figures are visible
            %   (ShowControls); setScoreComponents(OBJ,FIGS.scores_1,[2 3])
            %   does the same from code.
            %
            %   x_vs_y_scores plots the X score of one component against its
            %   Y score for the train set and the selected test/validation
            %   sets, with the least-squares line of the train points; its
            %   menu and Previous/Next buttons (or setXYScoresComponent)
            %   change the component. Legends name the cohorts Train, Test
            %   and Validation.
            %
            %   distances_cooks is Cook's distance of each calibration
            %   sample for Response with all fitted components, against the
            %   calibration row number (as createCooksDistancePlot and
            %   patworks.plot.distances draw it; leverage is already the x
            %   axis of distances_leverage_studentized), with the 4/N
            %   screening line of patworks.diagnostics.regressionInfluence.
            %   The figure is left out when that function refuses the model
            %   or the data: a model other than continuous PLS, or data that
            %   are not the model's calibration set.
            %
            %   diagnostics is showDiagnostic: leverage against Cook's
            %   distance, with menus for any two columns of diagnostics(OBJ).
            %   Clicking a sample in any figure selects it in all of them
            %   (see select).
            %
            %   See also InspectorPlotConfig, inspectSpectra, closeFigures,
            %       setScoreComponents, createCooksDistancePlot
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
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.ShowControls = []
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            names = obj.datasetNames(dataset);
            colorBy = options.ColorBy;
            if isempty(colorBy) && numel(names) == 1
                colorBy = "y";
            end
            % With several cohorts and no ColorBy, every view keeps the
            % cohort colours and markers (calibration blue circles, test
            % orange squares).
            separatedColorBy = colorBy;
            if isempty(separatedColorBy) && numel(names) == 1
                separatedColorBy = "y";
            end
            options.ColorMode = obj.colorModeFor(colorBy,options.ColorMode);
            obj.targetIndex(options.Response,size(obj.Datasets.train.Y,2));
            views = obj.componentViews(options.ComponentsScores);
            components = options.LoadingsComponents;
            if isempty(components)
                components = 1:obj.NumComponents;
            end
            obj.closeFigures();
            config = options.PlotConfig;
            figures = obj.createLatentScoresFigures(names,views, ...
                ColorBy=colorBy,AnnotateBy=options.AnnotateBy, ...
                FigSize=config.ScoresFigSize,ColorMode=options.ColorMode,Visible=options.Visible, ...
                ShowControls=options.ShowControls);
            figures.variance_x = obj.createLatentVarianceFigure( ...
                VarianceThreshold=options.VarianceThreshold, ...
                FigSize=config.VarianceFigSize,Visible=options.Visible);
            plotObject = patworks.plotting.ExplainedVariancePlot( ...
                obj.getExplainedYVarianceRatio(),Threshold=options.VarianceThreshold);
            [figures.variance_y,yVarianceAxes] = plotObject.render(Visible=options.Visible);
            if isa(obj.Estimator,'patworks.decomposition.RotatedPredictor')
                title(yVarianceAxes,'Rotated allocation of original Y component variance');
                xlabel(yVarianceAxes,'Rotated Coordinate');
                ylabel(yVarianceAxes,'Allocated Y Variance Ratio');
            else
                % Two variance figures: say which block each one describes.
                title(yVarianceAxes,'Explained Y Variance by Component');
                title(findobj(figures.variance_x,'Type','axes'), ...
                    'Explained X Variance by Component');
            end
            obj.sizeFigure(figures.variance_y,config.VarianceFigSize);
            figures.loadings_x = obj.createLatentLoadingsFigure(components, ...
                FigSize=config.LoadingsFigSize,Visible=options.Visible);
            figures.loadings_weights = obj.drawLoading(obj.getXWeights(),components, ...
                'X-Weights','X weight',obj.ComponentLabel,config,options.Visible);
            figures.loadings_rotations = obj.drawLoading(obj.getXRotations(),components, ...
                'X-Rotations','X rotation',obj.ComponentLabel,config,options.Visible);
            coefficients = obj.getRegressionCoefficients();
            % One column per response, so the legend names responses, not LVs.
            figures.regression_coefficients = obj.drawLoading(coefficients, ...
                1:size(coefficients,2),'Regression Coefficients', ...
                'Regression coefficient',"Response ",config,options.Visible);
            figures.x_vs_y_scores = obj.drawXYScores(names,1,colorBy,options,config);
            figures.distances_hotelling_q = obj.createLatentDistanceFigure(names, ...
                ColorBy=colorBy,AnnotateBy=options.AnnotateBy, ...
                FigSize=config.DistancesFigSize,ColorMode=options.ColorMode,Visible=options.Visible);
            figures.distances_q_y_residuals = obj.drawQYDistances(names,options,config);
            statistics = obj.getRegressionStats('train',Response=options.Response);
            limit = patworks.outliers.internal.linearPercentile( ...
                abs(statistics.Studentized),obj.Confidence);
            [cohortColor,cohortMarker] = obj.cohortStyle("train");
            plotObject = patworks.plotting.DistancesPlot(statistics.Studentized, ...
                X=statistics.Leverages,ColorBy=obj.targetColors( ...
                separatedColorBy,'train',1,options.Response), ...
                ConfidenceLines=[obj.leverageLimit() limit], ...
                ColorMode=options.ColorMode,Label=obj.cohortLabel("train"), ...
                Color=cohortColor,Marker=cohortMarker);
            [figures.distances_leverage_studentized,axesHandle] = ...
                plotObject.render(Visible=options.Visible);
            obj.addSelectable(axesHandle,"points","train",[], ...
                statistics.Leverages,statistics.Studentized);
            % Lines out of the legend carry their name themselves; the
            % vertical one in the middle, between the two residual limits.
            for handle = reshape(findall(axesHandle,'Tag','PATworksDistanceXLimit'),1,[])
                set(handle,'Label',sprintf('%g %% limit (percentile)',100*obj.Confidence), ...
                    'LabelVerticalAlignment','middle','FontSize',10);
            end
            % The lower limit mirrors the upper one and stays out of the
            % legend. NaN (no residual degrees of freedom) draws none.
            if isfinite(limit)
                for handle = reshape(findall(axesHandle,'Tag','PATworksDistanceYLimit'),1,[])
                    set(handle,'Label',sprintf('%g %% limit (percentile of |residuals|)',100*obj.Confidence), ...
                        'LabelHorizontalAlignment','right','FontSize',10);
                end
                yline(axesHandle,-abs(limit),'--', ...
                    'Color',patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor), ...
                    'LineWidth',1.4,'Alpha',0.85,'HandleVisibility','off', ...
                    'Tag','PATworksDistanceYLimit');
            end
            patworks.plotting.internal.includeInLimits(axesHandle, ...
                [findall(axesHandle,'Tag','PATworksDistanceXLimit'); ...
                findall(axesHandle,'Tag','PATworksDistanceYLimit')]);
            patworks.plotting.internal.updateLegend(axesHandle,Location="clearest");
            % Leverages is the score leverage alone; the Diagnostics window
            % and sampleDiagnostics add the 1/n of the intercept.
            xlabel(axesHandle,'Score leverage (without 1/n)');
            ylabel(axesHandle,'Studentized Residuals');
            title(axesHandle,'Studentized Residuals vs Leverage');
            obj.sizeFigure(figures.distances_leverage_studentized,config.DistancesFigSize);
            cooksFigure = obj.drawCooksDistance(separatedColorBy,options,config);
            if ~isempty(cooksFigure)
                figures.distances_cooks = cooksFigure;
            end
            figures.predicted_vs_actual = obj.createPredictedVsActualPlot(names, ...
                ColorBy=colorBy,AnnotateBy=options.AnnotateBy, ...
                FigSize=config.RegressionFigSize,ColorMode=options.ColorMode, ...
                Response=options.Response,Visible=options.Visible);
            figures.residuals = obj.createResidualsPlot(names, ...
                ColorBy=separatedColorBy,AnnotateBy=options.AnnotateBy, ...
                FigSize=config.RegressionFigSize,ColorMode=options.ColorMode, ...
                Response=options.Response,Visible=options.Visible);
            figures.qq_plot = obj.createQQPlot(names,FigSize=config.RegressionFigSize, ...
                Response=options.Response,Visible=options.Visible);
            figures.residual_distribution = obj.createResidualDistributionPlot(names, ...
                FigSize=config.RegressionFigSize,Response=options.Response,Visible=options.Visible);
            figures = obj.merge(figures,obj.inspectSpectra(names, ...
                ColorBy=colorBy,FigSize=config.SpectraFigSize, ...
                ColorMode=options.ColorMode,Visible=options.Visible));
            figures.diagnostics = obj.showDiagnostic(Datasets=names, ...
                FigSize=config.DistancesFigSize,Visible=options.Visible, ...
                ShowControls=options.ShowControls);
            obj.trackFigures(figures);
        end
    end

    methods (Access = protected)
        function T = modelDiagnosticColumns(obj, T, name)
            %modelDiagnosticColumns - Measured, predicted and residual per
            %   response; leverage, studentized residual and Cook's distance
            %   for the calibration rows (NaN elsewhere: they describe the fit)
            data = obj.getDataset(name);
            predictions = obj.getPredictions(name);
            count = size(data.Y,1);
            responses = size(data.Y,2);
            labels = obj.responseColumnNames();
            calibration = string(name) == "train";
            influence = obj.calibrationInfluence();
            level = sprintf('%g %% limit',100*obj.Confidence);
            leverage = NaN(count,1);
            for response = 1:responses
                suffix = "";
                if responses > 1
                    suffix = "_"+labels(response);
                end
                T.(char("Measured"+suffix)) = double(data.Y(:,response));
                T.(char("Predicted"+suffix)) = double(predictions(:,response));
                T.(char("Residual"+suffix)) = double(data.Y(:,response)-predictions(:,response));
                studentized = NaN(count,1);
                if calibration
                    statistics = obj.getRegressionStats('train',Response=response);
                    studentized = double(statistics.Studentized(:));
                    limit = patworks.outliers.internal.linearPercentile(abs(studentized),obj.Confidence);
                    obj.DiagnosticLimits.(char("StudentizedResidual"+suffix)) = ...
                        struct('Values',[-limit limit],'Label',level);
                    leverage = double(statistics.Leverages(:));
                end
                T.(char("StudentizedResidual"+suffix)) = studentized;
                if ~isempty(influence)
                    cooks = NaN(count,1);
                    if calibration
                        cooks = obj.cooksDistance(influence,response);
                        obj.DiagnosticLimits.(char("CooksDistance"+suffix)) = ...
                            struct('Values',influence.Threshold, ...
                            'Label',sprintf('4/N = %.3g',influence.Threshold));
                    end
                    T.(char("CooksDistance"+suffix)) = cooks;
                end
            end
            T.Leverage = leverage;
            if calibration
                obj.DiagnosticLimits.Leverage = struct( ...
                    'Values',obj.leverageLimit(),'Label',level+" (percentile)");
            end
        end

        function [x, y] = defaultDiagnosticAxes(obj)
            x = "Leverage";
            T = obj.diagnostics();
            names = string(T.Properties.VariableNames);
            cooks = names(startsWith(names,"CooksDistance"));
            if isempty(cooks)
                y = names(find(startsWith(names,"StudentizedResidual"),1));
            else
                y = cooks(1);
            end
        end
    end

    methods (Access = private)
        function studentized = studentizedResiduals(obj, dataset, index)
            %studentizedResiduals - Studentized residuals of StudentizedDetector
            %   R = studentizedResiduals(OBJ,DATASET,I) returns response I of
            %   patworks.outliers.StudentizedResiduals fitted on the
            %   calibration ("train") rows, so the inspector and the detector
            %   share one definition: calibration rows with Workset=true
            %   (e/(s*sqrt(1-h))), other splits as new samples
            %   (e/(s*sqrt(1+h))). The calibration form is used only when
            %   the "train" split is the model's own calibration set (same
            %   rows, same order): for a subset of it, h and s are not those
            %   of the fit, so its rows are treated as new.
            %
            %   See also getRegressionStats, StudentizedDetector
            data = obj.getDataset(dataset);
            workset = string(dataset)=="train" && obj.trainIsCalibration();
            values = obj.StudentizedDetector.predictResiduals(data.X,data.Y, ...
                Metadata=obj.Metadata,Workset=workset);
            values = reshape(values,size(data.Y,2),[]).';
            studentized = values(:,index);
        end

        function count = stableComponents(obj)
            %stableComponents - Number of components that have scores
            %   NumComponents, or the MaxStableComponents of a PLS that
            %   stopped early: its later scores are exactly zero, so their
            %   Gram matrix is singular.
            count = size(obj.getLatentScores("train"),2);
            if isprop(obj.Estimator,'MaxStableComponents')
                stable = double(obj.Estimator.MaxStableComponents);
                if isscalar(stable) && stable >= 1
                    count = min(count,stable);
                end
            end
        end

        function [leverage, studentized] = stableRegressionStats(obj, dataset, index, stable)
            %stableRegressionStats - Regression diagnostics on STABLE components
            %   [H,R] = stableRegressionStats(OBJ,DATASET,I,S) returns the
            %   leverage and the studentized residual of response I on the
            %   first S score columns, with the definitions of
            %   patworks.outliers.Leverage (H of the batch's own uncentred
            %   scores, no 1/n) and patworks.outliers.StudentizedResiduals
            %   (s^2 = SSE/(n-S-1), h = 1/n + centred score leverage on the
            %   "train" rows; NaN without residual degrees of freedom).
            %   A batch or a training set with a singular Gram matrix raises
            %   the identifier of those detectors.
            calibration = obj.getDataset("train");
            data = obj.getDataset(dataset);
            trainScores = double(obj.getLatentScores("train"));
            trainScores = trainScores(:,1:stable);
            scores = double(obj.getLatentScores(dataset));
            scores = scores(:,1:stable);
            n = size(trainScores,1);
            centre = mean(trainScores,1);
            centredTrain = trainScores-centre;
            batchGram = scores.'*scores;
            trainGram = centredTrain.'*centredTrain;
            if rcond(batchGram) == 0 || rcond(trainGram) == 0
                error('patworks:outliers:SingularScores', ...
                    'The score Gram matrix of the %d stable components is singular.',stable);
            end
            leverage = sum((scores/batchGram).*scores,2);

            trainPredictions = double(obj.getPredictions("train"));
            predictions = double(obj.getPredictions(dataset));
            trainResidual = double(calibration.Y(:,index))-trainPredictions(:,index);
            residual = double(data.Y(:,index))-predictions(:,index);
            degrees = n-stable-1;
            spread = NaN;
            if degrees > 0
                spread = sqrt(sum(trainResidual.^2)/degrees);
            end
            centred = scores-centre;
            h = 1/n+sum((centred/trainGram).*centred,2);
            if string(dataset) == "train" && obj.trainIsCalibration()
                rowScale = patworks.outliers.internal.realSqrt(1-h);
            else
                rowScale = sqrt(1+h);
            end
            studentized = residual./(spread.*rowScale);
        end

        function limit = leverageLimit(obj)
            %leverageLimit - Limit of the leverage axis
            %   The CriticalValue of LeverageDetector, or the same
            %   percentile of the training leverages on the stable components.
            stable = obj.stableComponents();
            if stable < size(obj.getLatentScores("train"),2)
                limit = patworks.outliers.internal.linearPercentile( ...
                    obj.stableRegressionStats("train",1,stable),obj.Confidence);
            else
                limit = obj.LeverageDetector.CriticalValue;
            end
        end

        function values = cooksDistance(obj, influence, response)
            %cooksDistance - Cook's distance of one response, all components
            %   regressionInfluence leaves the path of NumComponents NaN for
            %   a PLS that stopped early; its fit is that of the stable
            %   components, so their path is returned (as sampleDiagnostics).
            page = numel(influence.ComponentCounts);
            if ~influence.ValidComponents(end)
                match = find(double(influence.ComponentCounts) == obj.stableComponents(),1);
                if ~isempty(match)
                    page = match;
                end
            end
            values = reshape(influence.CooksDistance(:,response,page),[],1);
        end

        function influence = calibrationInfluence(obj)
            %calibrationInfluence - Cook's distance per component count, or []
            %   [] when regressionInfluence refuses the model or the data (its
            %   patworks:* errors); any other error is a defect and is passed on.
            if ~obj.InfluenceChecked
                try
                    obj.InfluenceCache = obj.getRegressionInfluence();
                catch cause
                    if ~startsWith(string(cause.identifier),"patworks:")
                        rethrow(cause);
                    end
                    obj.InfluenceCache = [];
                end
                obj.InfluenceChecked = true;
            end
            influence = obj.InfluenceCache;
        end

        function statistics = predictionStatistics(obj, dataset)
            % Per-response metrics of one split (as writeModelReport and
            % summarizeWorkflow report them).
            data = obj.getDataset(dataset);
            statistics = patworks.regression.internal.predictionMetrics( ...
                double(data.Y),double(obj.getPredictions(dataset)));
        end

        function value = optionalMetric(obj, dataset, metric)
            value = [];
            if isfield(obj.Datasets,dataset)
                switch metric
                    case 'rmse'
                        value = obj.regressionRMSE(dataset);
                    case 'r2'
                        value = obj.regressionR2(dataset);
                    case 'sep'
                        value = obj.regressionSEP(dataset);
                    case 'syx'
                        value = obj.regressionSyx(dataset);
                    case 'slope'
                        value = obj.regressionSlope(dataset);
                end
            end
        end

        function figureHandle = drawRegressionFigure(obj, dataset, kind, options)
            names = obj.datasetNames(dataset);
            figureHandle = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                Visible=options.Visible);
            patworks.plotting.internal.lightFigure(figureHandle);
            if strcmp(kind,'predicted')
                axesHandle = axes(figureHandle);
                hold(axesHandle,'on');
            else
                layout = tiledlayout(figureHandle,1,numel(names));
            end
            for index = 1:numel(names)
                if ~strcmp(kind,'predicted')
                    axesHandle = nexttile(layout);
                end
                data = obj.getDataset(names(index));
                target = obj.targetIndex(options.Response,size(data.Y,2));
                predictions = obj.getPredictions(names(index));
                ytrue = data.Y(:,target);
                ypred = predictions(:,target);
                residual = ytrue-ypred;
                colors = obj.targetColors( ...
                    options.ColorBy,names(index),1,target);
                if strcmp(kind,'predicted') && numel(names) > 1
                    colors = [];
                end
                annotations = obj.annotationValues(options.AnnotateBy,names(index));
                [cohortColor,cohortMarker] = obj.cohortStyle(names(index));
                unit = obj.unitSuffix(target);
                switch kind
                    case 'predicted'
                        nLVs = [];
                        if index == 1
                            nLVs = obj.NumComponents;
                        end
                        plotObject = patworks.plotting.PredictedVsActualPlot(ytrue,ypred, ...
                            ColorBy=colors,Label=obj.cohortLabel(names(index)),AddIdealLine=index == 1, ...
                            NumComponents=nLVs,ColorMode=options.ColorMode, ...
                            Units=obj.ResponseUnits(target));
                    case 'residuals'
                        % The axis states the sign: the bias has the other one.
                        plotObject = patworks.plotting.YResidualsPlot(residual, ...
                            XValues=ypred,ColorBy=colors,Annotations=annotations, ...
                            AddConfidenceBand=2,ColorMode=options.ColorMode, ...
                            Label=obj.cohortLabel(names(index)),Color=cohortColor);
                    case 'qq'
                        plotObject = patworks.plotting.QQPlot(residual, ...
                            AddConfidenceBand=obj.Confidence,Label=obj.cohortLabel(names(index)),Color=cohortColor);
                    case 'distribution'
                        plotObject = patworks.plotting.ResidualDistributionPlot(residual,Bins=30, ...
                            Color=cohortColor);
                end
                if strcmp(kind,'predicted') && numel(names) > 1
                    plotObject.render(axesHandle,Color=cohortColor,Marker=cohortMarker);
                elseif strcmp(kind,'residuals')
                    plotObject.render(axesHandle,Marker=cohortMarker, ...
                        XLabel="Predicted"+unit,YLabel="Reference − predicted"+unit);
                elseif strcmp(kind,'qq')
                    plotObject.render(axesHandle,Marker=cohortMarker, ...
                        YLabel="Reference − predicted, ordered"+unit);
                elseif strcmp(kind,'distribution')
                    plotObject.render(axesHandle,XLabel="Reference − predicted"+unit);
                else
                    plotObject.render(axesHandle);
                end
                if strcmp(kind,'predicted')
                    obj.addSelectable(axesHandle,"points",names(index),[],ytrue,ypred);
                elseif strcmp(kind,'residuals')
                    obj.addSelectable(axesHandle,"points",names(index),[],ypred,residual);
                end
                switch kind
                    case 'predicted'
                        caption = "Predicted vs Actual";
                    case 'residuals'
                        caption = "Y Residuals";
                    case 'qq'
                        caption = "Normal Q-Q Plot";
                    otherwise
                        caption = "Residual Distribution";
                end
                if ~strcmp(kind,'predicted') || isscalar(names)
                    % Overlaid datasets are named by the legend instead.
                    caption = caption+" ("+names(index)+")";
                end
                title(axesHandle,caption);
                if strcmp(kind,'predicted') && ~isempty(annotations)
                    text(axesHandle,ytrue,ypred,string(annotations));
                end
            end
            dimensions = options.FigSize;
            if ~strcmp(kind,'predicted')
                dimensions(1) = dimensions(1)*numel(names);
            end
            obj.sizeFigure(figureHandle,dimensions);
            obj.trackFigures(struct('regression',figureHandle));
        end

        function figureHandle = drawLoading(obj, data, components, caption, valueLabel, columnLabel, config, visibility)
            % valueLabel names the quantity on the y axis and in the data
            % tips; columnLabel prefixes the column numbers in the legend.
            plotObject = patworks.plotting.LoadingsPlot(data, ...
                FeatureNames=obj.getPreprocessedXAxis(),Components=components, ...
                ComponentLabel=columnLabel,ValueLabel=valueLabel);
            [figureHandle,axesHandle] = plotObject.render(Visible=visibility);
            title(axesHandle,caption);
            obj.labelSpectralAxis(axesHandle,obj.getPreprocessedXAxis());
            obj.sizeFigure(figureHandle,config.LoadingsFigSize);
        end

        function figureHandle = drawXYScores(obj, names, component, colorBy, options, config)
            %drawXYScores - X score against Y score of one component, in one
            %   window whose menu and Previous/Next buttons step through the
            %   components (setXYScoresComponent)
            figureHandle = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                Visible=options.Visible);
            patworks.plotting.internal.lightFigure(figureHandle);
            obj.sizeFigure(figureHandle,config.ScoresFigSize);
            state = struct();   % field by field: a cell value would expand struct()
            state.Names = names;
            state.Component = component;
            state.ColorBy = colorBy;
            state.Options = options;
            state.HasControls = obj.controlsShown(options.ShowControls,options.Visible);
            setappdata(figureHandle,'PATworksXYView',state);
            if state.HasControls
                obj.addXYControls(figureHandle,component);
            end
            obj.fillXYScores(figureHandle);
        end

        function axesHandle = fillXYScores(obj, figureHandle)
            %fillXYScores - Draw the recorded X-vs-Y score view on fresh axes
            state = getappdata(figureHandle,'PATworksXYView');
            names = state.Names;
            component = state.Component;
            colorBy = state.ColorBy;
            options = state.Options;
            includeTest = any(names == "test");
            includeValidation = any(names == "val");
            cohortCount = 1+double(includeTest)+double(includeValidation);
            xScores = obj.getXScores('train');
            yScores = obj.getYScores('train');
            settings = struct();
            settings.ColorBy = obj.targetColors(colorBy,'train',cohortCount,options.Response);
            settings.ColorMode = options.ColorMode;
            settings.Annotations = obj.annotationValues(options.AnnotateBy,'train');
            if (ischar(colorBy) || isstring(colorBy)) && ...
                    isscalar(string(colorBy)) && string(colorBy) == "y"
                settings.ColorbarLabel = "Observed response "+string(options.Response);
            end
            if includeTest
                external = obj.getXScores('test');
                settings.XTestScores = external(:,component);
                external = obj.getYScores('test');
                settings.YTestScores = external(:,component);
                settings.TestColorBy = obj.targetColors(colorBy,'test',cohortCount,options.Response);
                settings.TestAnnotations = obj.annotationValues(options.AnnotateBy,'test');
            end
            if includeValidation
                external = obj.getXScores('val');
                settings.XValidationScores = external(:,component);
                external = obj.getYScores('val');
                settings.YValidationScores = external(:,component);
                settings.ValidationColorBy = obj.targetColors(colorBy,'val',cohortCount,options.Response);
                settings.ValidationAnnotations = obj.annotationValues(options.AnnotateBy,'val');
            end
            args = namedargs2cell(settings);
            relation = patworks.plotting.InnerRelationsPlot( ...
                xScores(:,component),yScores(:,component),args{:});
            delete(findall(figureHandle,'Type','legend'));
            delete(findall(figureHandle,'Type','colorbar'));
            delete(findall(figureHandle,'Type','axes'));
            if state.HasControls
                axesHandle = axes(figureHandle,'OuterPosition',[0 0.09 1 0.91]);
            else
                axesHandle = axes(figureHandle);
            end
            % render keeps labels and a title that are already set.
            xlabel(axesHandle,obj.blockScoreLabel("X",component),'Interpreter','none');
            ylabel(axesHandle,obj.blockScoreLabel("Y",component),'Interpreter','none');
            title(axesHandle,'X Scores vs Y Scores','Interpreter','none');
            relation.render(axesHandle);
            % The inspector names the calibration cohort "Train" in every view.
            drawn = findall(axesHandle,'-property','DisplayName');
            for handle = reshape(drawn,1,[])
                label = string(handle.DisplayName);
                if startsWith(label,"Calibration")
                    handle.DisplayName = "Train"+extractAfter(label,strlength("Calibration"));
                end
            end
            for card = reshape(findall(axesHandle,'Tag','InnerRelationsStatistics'),1,[])
                card.String = replace(string(card.String),"Calibration:","Train:");
            end
            patworks.plotting.internal.updateLegend(axesHandle);
            obj.addSelectable(axesHandle,"points","train",[],xScores(:,component),yScores(:,component));
            for name = ["test" "val"]
                if any(names == name)
                    external = obj.getXScores(name);
                    externalY = obj.getYScores(name);
                    obj.addSelectable(axesHandle,"points",name,[], ...
                        external(:,component),externalY(:,component));
                end
            end
        end

        function addXYControls(obj, figureHandle, component)
            %addXYControls - Component menu and step buttons below the view
            S = patworks.plotting.Style;
            items = cellstr(obj.ComponentLabel+string(1:obj.NumComponents));
            shared = {'Units','normalized','FontName',S.FontName,'FontSize',10};
            uicontrol(figureHandle,'Style','text',shared{:}, ...
                'Position',[0.02 0.018 0.15 0.045],'String','Component', ...
                'HorizontalAlignment','right','BackgroundColor','white', ...
                'Tag','PATworksXYControlLabel');
            uicontrol(figureHandle,'Style','popupmenu',shared{:}, ...
                'Position',[0.18 0.02 0.17 0.055],'String',items,'Value',component, ...
                'Tooltip','Component of the X and Y scores','Tag','PATworksXYComponent', ...
                'Callback',@(source,~) obj.setXYScoresComponent(figureHandle,source.Value));
            uicontrol(figureHandle,'Style','pushbutton',shared{:}, ...
                'Position',[0.63 0.02 0.16 0.055],'String','< Previous', ...
                'Tooltip','One component back','Tag','PATworksXYPrevious', ...
                'Callback',@(~,~) obj.stepXYComponent(figureHandle,-1));
            uicontrol(figureHandle,'Style','pushbutton',shared{:}, ...
                'Position',[0.80 0.02 0.16 0.055],'String','Next >', ...
                'Tooltip','One component on','Tag','PATworksXYNext', ...
                'Callback',@(~,~) obj.stepXYComponent(figureHandle,1));
        end

        function stepXYComponent(obj, figureHandle, step)
            %stepXYComponent - One component back or on; nothing at the ends
            state = getappdata(figureHandle,'PATworksXYView');
            component = state.Component+step;
            if component >= 1 && component <= obj.NumComponents
                obj.setXYScoresComponent(figureHandle,component);
            end
        end

        function label = blockScoreLabel(obj, block, component)
            %blockScoreLabel - "X-LV1 (58.4% X)": block, component, variance
            label = block+"-"+obj.ComponentLabel+string(component);
            if block == "X"
                variance = obj.getExplainedXVarianceRatio();
            else
                variance = obj.getExplainedYVarianceRatio();
            end
            if numel(variance) >= component && isfinite(variance(component))
                label = label+string(sprintf(' (%.1f%% %s)', ...
                    100*variance(component),char(block)));
            end
        end

        function figureHandle = drawCooksDistance(obj, colorBy, options, config)
            %drawCooksDistance - Cook's distance of the calibration samples
            %   Returns [] when regressionInfluence refuses the model or the
            %   data (its patworks:* errors), so the other figures of inspect
            %   are still created; any other error is a defect and is passed on.
            figureHandle = [];
            influence = obj.calibrationInfluence();
            if isempty(influence)
                return
            end
            cooks = obj.cooksDistance(influence,options.Response);
            defined = isfinite(cooks);
            if ~any(defined)
                return
            end
            sampleRows = find(defined);
            cooks = cooks(defined);
            colors = obj.targetColors(colorBy,'train',1,options.Response);
            if ~isempty(colors)
                colors = colors(defined);
            end
            annotations = obj.annotationValues(options.AnnotateBy,'train');
            if ~isempty(annotations)
                annotations = annotations(defined);
            end
            S = patworks.plotting.Style;
            [figureHandle,axesHandle] = patworks.plotting.setupFigure( ...
                FigSize=config.DistancesFigSize,Visible=options.Visible,Mode="scatter");
            hold(axesHandle,'on');
            % Needles from zero, in one line object behind the markers.
            needleX = [sampleRows sampleRows NaN(numel(sampleRows),1)].';
            needleY = [zeros(numel(sampleRows),1) cooks NaN(numel(sampleRows),1)].';
            plot(axesHandle,needleX(:),needleY(:),'-', ...
                'Color',[patworks.plotting.internal.colorRgb(S.ZeroLineColor) 0.55], ...
                'LineWidth',0.9,'HandleVisibility','off','HitTest','off', ...
                'PickableParts','none','Tag','PATworksCooksNeedles');
            axesHandle.ColorOrderIndex = 1;
            plotObject = patworks.plotting.DistancesPlot(cooks,X=sampleRows, ...
                ColorBy=colors,ColorMode=options.ColorMode,Annotations=annotations, ...
                SampleIDs=compose("Sample %d",sampleRows),Label=obj.cohortLabel("train"), ...
                Marker=S.DatasetMarkers.train,ConfidenceLines=[NaN influence.Threshold]);
            if isempty(colors)
                plotObject.render(axesHandle,Color=S.DatasetColors.train, ...
                    Marker=S.DatasetMarkers.train);
            else
                plotObject.render(axesHandle);
            end
            obj.addSelectable(axesHandle,"points","train",sampleRows,sampleRows,cooks);
            % The 4/N screening line of regressionInfluence, labelled.
            set(findall(axesHandle,'Tag','PATworksDistanceYLimit'), ...
                'Label',sprintf('4/N = %.3g',influence.Threshold), ...
                'LabelHorizontalAlignment','right');
            ylim(axesHandle,[0 1.1*max([cooks;influence.Threshold])]);
            xlabel(axesHandle,'Calibration Sample Index');
            ylabel(axesHandle,'Cook''s Distance');
            caption = "Cook's Distance";
            if size(obj.Datasets.train.Y,2) > 1
                caption = caption+" (Response "+string(options.Response)+")";
            end
            title(axesHandle,caption);
        end

        function figureHandle = drawQYDistances(obj, names, options, config)
            obj.ensureDetectors();
            figureHandle = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                Visible=options.Visible);
            patworks.plotting.internal.lightFigure(figureHandle);
            axesHandle = axes(figureHandle);
            hold(axesHandle,'on');
            for index = 1:numel(names)
                data = obj.getDataset(names(index));
                predictions = obj.getPredictions(names(index));
                residual = data.Y(:,options.Response)- ...
                    predictions(:,options.Response);
                q = obj.QDetectorCache.predictResiduals(data.X,Metadata=obj.Metadata);
                [cohortColor,cohortMarker] = obj.cohortStyle(names(index));
                plotObject = patworks.plotting.DistancesPlot(q,X=residual, ...
                    ColorBy=obj.targetColors( ...
                    options.ColorBy,names(index),numel(names),options.Response), ...
                    Annotations=obj.annotationValues(options.AnnotateBy,names(index)), ...
                    Label=obj.cohortLabel(names(index)),Color=cohortColor,Marker=cohortMarker, ...
                    ColorMode=options.ColorMode);
                plotObject.render(axesHandle);
                obj.addSelectable(axesHandle,"points",names(index),[],residual,q);
            end
            % Out of the legend, as the limit lines of the sibling views.
            % NaN (the components reproduce X exactly) draws none.
            if isfinite(obj.QResidualsLimit)
                yline(axesHandle,obj.QResidualsLimit,'--', ...
                    sprintf('%g %% limit',100*obj.Confidence), ...
                    'LabelHorizontalAlignment','right','FontSize',10, ...
                    'Color',patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor), ...
                    'LineWidth',1.4,'Alpha',0.85,'HandleVisibility','off', ...
                    'Tag','PATworksDistanceYLimit');
            end
            patworks.plotting.internal.includeInLimits(axesHandle, ...
                findall(axesHandle,'Tag','PATworksDistanceYLimit'));
            xlabel(axesHandle,"Reference − predicted"+obj.unitSuffix(options.Response),'Interpreter','none');
            ylabel(axesHandle,'Q residuals');
            title(axesHandle,'Q Residuals vs Y Residuals');
            obj.sizeFigure(figureHandle,config.DistancesFigSize);
        end

        function text = unitSuffix(obj, response)
            %unitSuffix - " (mg)", or "" for a response without a known unit
            text = "";
            if response <= numel(obj.ResponseUnits) && strlength(obj.ResponseUnits(response)) > 0
                text = " ("+obj.ResponseUnits(response)+")";
            end
        end

        function colors = targetColors(obj, specification, dataset, count, target)
            colors = obj.colorValues(specification,dataset,count);
            if (ischar(specification) || isstring(specification)) && ...
                    isscalar(string(specification)) && string(specification) == "y"
                data = obj.getDataset(dataset);
                colors = data.Y(:,target);
            end
        end
    end

    methods (Static, Access = private)
        function index = targetIndex(index, count)
            if index > count
                error('patworks:inspector:InvalidTarget', ...
                    'Response must select one of %d response columns.',count);
            end
        end
    end
end

function out = cohortLabels(metadata,datasets,rowCounts,name)
    out = [];
    if isempty(fieldnames(metadata)), return; end
    id = "patworks:inspector:Validation"+name;
    if ~isequal(sort(datasets),sort(fieldnames(metadata)))
        error(id,'Supply one %s field for every retained cohort.',name);
    end
    values = cell(size(datasets));
    for i = 1:numel(datasets)
        column = metadata.(datasets{i});
        if ~isvector(column) || numel(column)~=rowCounts(i)
            error(id,'%s must match the observations in %s.',name,datasets{i});
        end
        values{i} = column(:);
    end
    out = vertcat(values{:});
end
