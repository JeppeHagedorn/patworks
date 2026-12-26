classdef ScreeningInspector < handle
    %ScreeningInspector - Explore a screenPLS result and pick a model interactively
    %   INSPECTOR = patworks.inspector.ScreeningInspector(RESULT, XCAL, YCAL)
    %   keeps a screenPLS result with the calibration data it was run on.
    %   inspect(INSPECTOR) opens a three-panel dashboard: RMSECV against the
    %   RMSECV/RMSEC ratio for every screened model, predictions of the
    %   selected model, and how often each variable is used by the best
    %   ("sweet spot") models. Clicking a model selects it; fitModel and
    %   createPLSInspector refit and open it. Use it to choose among screened
    %   pipelines by eye; use patworks.plot.screening for a static figure.
    %
    %   INSPECTOR = ScreeningInspector(RESULT, CAL) takes the calibration
    %   SpectralData instead: its responses, axis and metadata are used.
    %
    %   Inputs:
    %       RESULT     - struct returned by patworks.modelSelection.screenPLS
    %       XCAL, YCAL - the calibration spectra and responses used in the
    %                    screening; XCAL may be a SpectralData (YCAL optional)
    %
    %   Options:
    %       MaxRatio        - largest RMSECV/RMSEC ratio in the sweet-spot pool
    %                         ([] = the screening's setting)
    %       RMSECVTolerance - pool models within this fraction of the best
    %                         RMSECV ([] = the screening's setting)
    %       Axis            - one coordinate per variable, also used when
    %                         refitting a model ([] = from RESULT, or 1..p;
    %                         a Metadata.XAxis you give is then kept)
    %       XTest, YTest    - test data passed on by createPLSInspector; XTest
    %                         may be a SpectralData (YTest optional)
    %       Metadata        - metadata used when refitting a model (struct())
    %   Options of inspect:
    %       ColorBy - "components" (default), "variables", "r2", "family" or
    %                 "selection"
    %       FigSize - [width height] in inches ([13.6 7.8])
    %       Visible - "on" (default) or "off"
    %
    %   Methods:
    %       inspect             - open the dashboard
    %       selectModel(ID)     - select a passed model by ModelID
    %       selectPool          - recompute the pool with new MaxRatio or
    %                             RMSECVTolerance; returns the pool table
    %       fitModel(ID)        - refit that pipeline on XCAL, YCAL (cached)
    %       recipeOf(ID)        - the unfitted preprocessing Pipeline of a
    %                             screened model (without the PLS step), for
    %                             patworks.app.Model(..., Recipe=RECIPE)
    %       createPLSInspector  - PLSInspector of the selected model
    %       summary, closeFigures
    %
    %   Properties: SelectedModelID, PoolModelIDs, MaxRatio, RMSECVTolerance,
    %   ScreeningResult, XTrain, YTrain, Axis.
    %
    %   Notes:
    %       XAxis (option and property) is a deprecated alias of Axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       stages = {{[], patworks.preprocessing.SNV()}};
    %       result = patworks.modelSelection.screenPLS(stages, 1:5, cal, NJobs=1);
    %       inspector = patworks.inspector.ScreeningInspector(result, cal);
    %       fig = inspect(inspector, Visible="off");
    %       info = summary(inspector);
    %       recipe = recipeOf(inspector);   % e.g. patworks.app.Model(cal, Recipe=recipe)
    %       fprintf("Selected model %d: %s, %d LVs\n", info.SelectedModelID, info.SelectedRecipe, info.SelectedLVs);
    %       closeFigures(inspector);
    %
    %   See also patworks.modelSelection.screenPLS, patworks.plot.screening,
    %   patworks.inspector.PLSInspector

    properties (SetAccess = private)
        ScreeningResult
        XTrain
        YTrain
        XTest = []
        YTest = []
        Axis = []
        Metadata = struct()
        MaxRatio = 1.25
        RMSECVTolerance = 0.05
        SelectedModelID = 1
        PoolModelIDs = zeros(0, 1)
    end

    properties (Access = private)
        TrackedFigures = gobjects(0)
        DashboardAxes = struct()
        FittedCache
    end

    methods
        function obj = ScreeningInspector(screeningResult, XTrain, YTrain, options)
            arguments
                screeningResult (1,1) struct
                XTrain {patworks.internal.mustBeDataInput}
                YTrain {mustBeNumeric, mustBeReal} = []
                options.XTest {mustBeTestData} = []
                options.YTest {mustBeNumeric, mustBeReal} = []
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.XAxis   % deprecated alias of Axis
                options.Metadata (1,1) struct = struct()
                options.MaxRatio double {mustBeScalarOrEmpty, mustBePositive, mustBeFinite} = []
                options.RMSECVTolerance double {mustBeScalarOrEmpty, mustBeNonnegative, mustBeFinite} = []
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.inspector.ScreeningInspector", []);
            if ~isfield(screeningResult, 'Models') || ~istable(screeningResult.Models)
                error('patworks:inspector:InvalidScreeningResult', ...
                    'Supply a result struct returned by patworks.modelSelection.screenPLS.');
            end
            if isfield(screeningResult, 'Task') && screeningResult.Task == "classification"
                error('patworks:inspector:ClassificationScreen', ...
                    ['ScreeningInspector shows regression screens. For a screenPLSDA result use ' ...
                     'patworks.plot.screening and patworks.plot.searchPath.']);
            end
            obj.ScreeningResult = screeningResult;
            if isa(XTrain, 'patworks.SpectralData')
                if isempty(YTrain)
                    YTrain = XTrain.Y;
                end
                if isempty(options.Axis)
                    options.Axis = XTrain.Axis;
                end
                if isempty(fieldnames(options.Metadata))
                    options.Metadata = XTrain.metadata();
                end
                XTrain = XTrain.X;
            end
            if isa(options.XTest, 'patworks.SpectralData')
                if isempty(options.YTest)
                    options.YTest = options.XTest.Y;
                end
                options.XTest = options.XTest.X;
            end
            if isempty(YTrain)
                error('patworks:inspector:MissingResponse', ...
                    'Supply the calibration responses YCAL, or a SpectralData with responses.');
            end
            if ~all(isfinite(XTrain), 'all') || ~all(isfinite(YTrain), 'all')
                error('patworks:inspector:InvalidTrainingData', ...
                    'The calibration spectra and responses must be finite.');
            end
            obj.XTrain = patworks.internal.matrix(XTrain);
            obj.YTrain = patworks.regression.internal.responseMatrix(YTrain, size(obj.XTrain, 1));
            if ~isempty(options.XTest) && (~ismatrix(options.XTest) || size(options.XTest, 2) ~= size(obj.XTrain, 2))
                error('patworks:inspector:InvalidTestData', ...
                    'XTest must be a matrix with the %d columns of XTrain.', size(obj.XTrain, 2));
            end
            if ~isempty(options.Axis) && (~isvector(options.Axis) || numel(options.Axis) ~= size(obj.XTrain, 2))
                error('patworks:inspector:AxisSize', ...
                    'Axis must hold one value per variable (%d).', size(obj.XTrain, 2));
            end
            obj.XTest = options.XTest;
            obj.YTest = options.YTest;
            obj.Metadata = options.Metadata;

            p = size(obj.XTrain, 2);
            if ~isempty(options.Axis)
                obj.Axis = reshape(double(options.Axis), 1, []);
                obj.Metadata.XAxis = obj.Axis;
            elseif isfield(screeningResult.Metadata, 'XAxis') && ...
                    numel(screeningResult.Metadata.XAxis) == p
                obj.Axis = reshape(double(screeningResult.Metadata.XAxis), 1, []);
                if ~isfield(obj.Metadata, 'XAxis')
                    % Refits read the positions of axis-dependent steps as
                    % the screen did.
                    obj.Metadata.XAxis = obj.Axis;
                end
            else
                obj.Axis = 1:p;
            end

            if ~isempty(options.MaxRatio)
                obj.MaxRatio = double(options.MaxRatio);
            else
                obj.MaxRatio = screeningResult.Thresholds.MaxRatio;
            end
            if ~isempty(options.RMSECVTolerance)
                obj.RMSECVTolerance = double(options.RMSECVTolerance);
            else
                obj.RMSECVTolerance = screeningResult.Thresholds.RMSECVTolerance;
            end

            obj.SelectedModelID = screeningResult.BestModelID;
            obj.FittedCache = containers.Map('KeyType', 'double', 'ValueType', 'any');
            obj.refreshPool();
        end

        function poolTable = selectPool(obj, options)
            %selectPool - Recompute sweet-spot model pool under updated cutoffs
            arguments
                obj
                options.MaxRatio (1,1) double {mustBePositive, mustBeFinite} = obj.MaxRatio
                options.RMSECVTolerance (1,1) double {mustBeNonnegative, mustBeFinite} = obj.RMSECVTolerance
            end
            obj.MaxRatio = options.MaxRatio;
            obj.RMSECVTolerance = options.RMSECVTolerance;
            obj.refreshPool();
            T = obj.ScreeningResult.Models;
            poolTable = T(ismember(T.ModelID, obj.PoolModelIDs), :);
            [~, ord] = sort(poolTable.Rank);
            poolTable = poolTable(ord, :);
            obj.redrawDashboard();
        end

        function selectModel(obj, modelID)
            %selectModel - Set active ModelID and refresh dashboard panels
            arguments
                obj
                modelID (1,1) double {mustBeInteger, mustBePositive, mustBeFinite}
            end
            T = obj.ScreeningResult.Models;
            if modelID > height(T) || T.Status(modelID) ~= "passed"
                error('patworks:inspector:InvalidModelID', ...
                    'ModelID (%d) is not a valid passed model in this screening run.', modelID);
            end
            obj.SelectedModelID = modelID;
            obj.redrawDashboard();
        end

        function fitted = fitModel(obj, modelID)
            %fitModel - Reconstruct and fit the PATworks Pipeline for modelID
            arguments
                obj
                modelID (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = obj.SelectedModelID
            end
            if isKey(obj.FittedCache, modelID)
                fitted = obj.FittedCache(modelID);
                return
            end
            template = patworks.modelSelection.reconstructScreenedPipeline( ...
                obj.ScreeningResult, modelID);
            fitted = template.fit(obj.XTrain, obj.YTrain, Metadata=obj.Metadata);
            obj.FittedCache(modelID) = fitted;
        end

        function recipe = recipeOf(obj, modelID)
            %recipeOf - Unfitted preprocessing Pipeline of a screened model
            %   RECIPE = recipeOf(INSPECTOR, ID) returns the preprocessing
            %   (and variable-selection) steps of screened model ID as an
            %   unfitted patworks.Pipeline, without the final PLS step, in
            %   the order the screen applied them. Pass it to
            %   patworks.app.Model(CAL, Recipe=RECIPE) to continue in the
            %   Model window. RECIPE is [] when the model used no
            %   preprocessing. ID defaults to SelectedModelID.
            %
            %   Fitting RECIPE on XCAL, YCAL gives the same preprocessed
            %   spectra as the preprocessing steps of fitModel(INSPECTOR, ID).
            %
            %   See also fitModel, patworks.modelSelection.reconstructScreenedPipeline
            arguments
                obj
                modelID (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = obj.SelectedModelID
            end
            template = patworks.modelSelection.reconstructScreenedPipeline( ...
                obj.ScreeningResult, modelID);
            steps = template.Steps(1:end - 1);
            if isempty(steps)
                recipe = [];
            else
                recipe = patworks.Pipeline(steps);
            end
        end

        function plsInspector = createPLSInspector(obj, modelID)
            %createPLSInspector - Open a full PLSInspector on any screened model
            arguments
                obj
                modelID (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = obj.SelectedModelID
            end
            fitted = obj.fitModel(modelID);
            nv = {'Axis', obj.Axis, 'Metadata', obj.Metadata};
            if ~isempty(obj.XTest) && ~isempty(obj.YTest)
                nv = [nv, {'XTest', obj.XTest, 'YTest', obj.YTest}];
            end
            plsInspector = patworks.inspector.PLSInspector( ...
                fitted, obj.XTrain, obj.YTrain, nv{:});
        end

        function fig = inspect(obj, options)
            %inspect - Render the 3-panel R2026b interactive screening explorer
            arguments
                obj
                options.ColorBy (1,1) string {mustBeMember(options.ColorBy, ...
                    ["components", "variables", "r2", "family", "selection"])} = "components"
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.FigSize (1,2) double {mustBePositive, mustBeFinite} = [13.6, 7.8]
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            fig = figure( ...
                'DefaultAxesColorOrder', patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap', patworks.plotting.internal.colorMap('viridis'), ...
                'Visible', options.Visible, ...
                'Units', 'inches', ...
                'Position', [0.6, 0.6, options.FigSize], ...
                'Color', 'white', ...
                'Name', 'PATworks Pipeline Screening Inspector', ...
                'NumberTitle', 'off');
            patworks.plotting.internal.lightFigure(fig);
            obj.TrackedFigures(end + 1) = fig;

            tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            axRatio = nexttile(tl, 1);
            axPred = nexttile(tl, 2);
            axCons = nexttile(tl, 3, [1, 2]);

            obj.DashboardAxes = struct( ...
                'Figure', fig, ...
                'RatioAxes', axRatio, ...
                'PredAxes', axPred, ...
                'ConsensusAxes', axCons, ...
                'ColorBy', options.ColorBy);
            obj.redrawDashboard();
        end

        function info = summary(obj)
            %summary - Return structured counts and leader metrics
            T = obj.ScreeningResult.Models;
            passed = T(T.Status == "passed", :);
            selRow = T(T.ModelID == obj.SelectedModelID, :);
            info = struct( ...
                'TotalModels', height(T), ...
                'PassedModels', height(passed), ...
                'NumPipelines', obj.ScreeningResult.NumPipelines, ...
                'ParetoCount', nnz(T.IsPareto), ...
                'SweetSpotCount', numel(obj.PoolModelIDs), ...
                'EliteCount', numel(obj.ScreeningResult.ElitePool.ModelID), ...
                'MaxRatio', obj.MaxRatio, ...
                'RMSECVTolerance', obj.RMSECVTolerance, ...
                'SelectedModelID', obj.SelectedModelID, ...
                'SelectedRecipe', selRow.Recipe, ...
                'SelectedLVs', selRow.NumComponents, ...
                'SelectedVariables', selRow.NumVariables, ...
                'SelectedRMSEC', selRow.RMSEC, ...
                'SelectedRMSECV', selRow.RMSECV, ...
                'SelectedRatio', selRow.Ratio);
        end

        function closeFigures(obj)
            valid = isgraphics(obj.TrackedFigures);
            if any(valid)
                delete(obj.TrackedFigures(valid));
            end
            obj.TrackedFigures = gobjects(0);
            obj.DashboardAxes = struct();
        end
    end

    methods (Access = private)
        function refreshPool(obj)
            T = obj.ScreeningResult.Models;
            passed = T.Status == "passed" & isfinite(T.RMSECV) & isfinite(T.Ratio);
            minCV = min(T.RMSECV(passed));
            limCV = minCV * (1 + obj.RMSECVTolerance);
            sweet = passed & T.RMSECV <= limCV & T.Ratio <= obj.MaxRatio;
            if ~any(sweet)
                sweet = T.IsPareto & T.RMSECV <= limCV;
            end
            obj.PoolModelIDs = T.ModelID(sweet);
        end

        function redrawDashboard(obj)
            if isempty(fieldnames(obj.DashboardAxes)) || ...
                    ~isgraphics(obj.DashboardAxes.Figure)
                return
            end
            S = patworks.plotting.Style;
            axRatio = obj.DashboardAxes.RatioAxes;
            axPred = obj.DashboardAxes.PredAxes;
            axCons = obj.DashboardAxes.ConsensusAxes;

            % Panel 1: RMSECV vs. RMSECV/RMSEC ratio plot with click-to-select callback
            cla(axRatio, 'reset');
            T = obj.ScreeningResult.Models;
            passed = T.Status == "passed" & isfinite(T.RMSECV);
            limCV = min(T.RMSECV(passed)) * (1 + obj.RMSECVTolerance);
            rp = patworks.plotting.ScreeningRatioPlot( ...
                obj.ScreeningResult, ...
                ColorBy=obj.DashboardAxes.ColorBy, ...
                MaxRatio=obj.MaxRatio, ...
                RMSECVLimit=limCV, ...
                SelectedModelID=obj.SelectedModelID);
            rp.render(axRatio, Title="Overfit Ratio vs. RMSECV (Click Model to Inspect)");
            scHandles = findobj(axRatio, 'Type', 'Scatter');
            for k = 1:numel(scHandles)
                scHandles(k).ButtonDownFcn = @(~, evt) obj.onRatioPointClick(evt);
            end

            % Panel 2: Selected Model Predicted vs. Actual (Cal + CV)
            cla(axPred, 'reset');
            selRow = T(T.ModelID == obj.SelectedModelID, :);
            fitted = obj.fitModel(obj.SelectedModelID);
            yCalPred = double(fitted.predict(obj.XTrain, Metadata=obj.Metadata));
            yActual = obj.YTrain(:, 1);
            yCal1 = yCalPred(:, 1);

            patworks.plotting.internal.styleAxes(axPred, Mode="scatter");
            hold(axPred, 'on');
            palette = patworks.plotting.internal.colorMap('tab10');
            lims = [min([yActual; yCal1]), max([yActual; yCal1])];
            pad = max(1e-6, 0.04 * (lims(2) - lims(1)));
            lims = [lims(1) - pad, lims(2) + pad];
            plot(axPred, lims, lims, '--', 'Color', S.ReferenceColor, ...
                'LineWidth', 1.2, 'DisplayName', '1:1 Ideal');
            scatter(axPred, yActual, yCal1, 38, palette(1, :), 'filled', ...
                'MarkerFaceAlpha', 0.72, 'DisplayName', sprintf('Cal (RMSEC=%.4g)', selRow.RMSEC));

            oofIdx = find(obj.ScreeningResult.ElitePool.ModelID == obj.SelectedModelID, 1);
            if ~isempty(oofIdx) && ~isempty(obj.ScreeningResult.ElitePool.OutOfFoldPredictions{oofIdx})
                yOOF = obj.ScreeningResult.ElitePool.OutOfFoldPredictions{oofIdx}(:, 1);
                fin = isfinite(yOOF);
                scatter(axPred, yActual(fin), yOOF(fin), 42, palette(2, :), 'filled', ...
                    'Marker', 's', 'MarkerFaceAlpha', 0.80, ...
                    'DisplayName', sprintf('CV (RMSECV=%.4g)', selRow.RMSECV));
            end
            xlim(axPred, lims);
            ylim(axPred, lims);
            daspect(axPred, [1, 1, 1]);
            xlabel(axPred, 'Observed Reference', 'FontName', S.FontName, 'Interpreter', 'none');
            ylabel(axPred, 'Predicted', 'FontName', S.FontName, 'Interpreter', 'none');
            title(axPred, sprintf('Model #%d: %s (%d LVs)', ...
                obj.SelectedModelID, selRow.Recipe, selRow.NumComponents), ...
                'FontName', S.FontName, 'FontSize', S.TiledTitleFontSize, ...
                'FontWeight', 'bold', 'Interpreter', 'none');
            patworks.plotting.internal.enableInteractiveLegend(axPred, 'Location', 'southeast');
            patworks.plotting.internal.metricsBox(axPred, [ ...
                sprintf("RMSEC: %.4g | RMSECV: %.4g", selRow.RMSEC, selRow.RMSECV); ...
                sprintf("Ratio: %.2f | R^2 CV: %.4f", selRow.Ratio, selRow.R2CV)], ...
                Location="northwest");

            % Panel 3: Elite-Pool Variable Consensus & Selected Model Support
            cla(axCons, 'reset');
            patworks.plotting.internal.styleAxes(axCons, Mode="spectral");
            hold(axCons, 'on');
            ep = obj.ScreeningResult.ElitePool;
            freqPct = 100 * ep.ConsensusFrequency(:).';
            xCoord = obj.Axis(:).';

            % Mean calibration spectrum scaled to [5, 90]% for physical band context
            meanSpec = mean(obj.XTrain, 1);
            specSpan = max(meanSpec) - min(meanSpec);
            if specSpan > 0
                scaledSpec = 5 + 85 * (meanSpec - min(meanSpec)) / specSpan;
            else
                scaledSpec = repmat(50, size(meanSpec));
            end

            area(axCons, xCoord, freqPct, 'FaceColor', palette(1, :), ...
                'FaceAlpha', 0.25, 'EdgeColor', palette(1, :), 'LineWidth', 1.2, ...
                'DisplayName', sprintf('Elite Pool Selection Consensus (n=%d)', numel(ep.ModelID)));
            plot(axCons, xCoord, scaledSpec, '-', 'Color', [0.25, 0.28, 0.32, 0.75], ...
                'LineWidth', 1.2, 'DisplayName', 'Mean Spectrum (scaled)');

            % Overlay selected model's active channels if available
            selMask = obj.resolveModelSupportMask(fitted);
            if ~isempty(selMask) && any(selMask) && ~all(selMask)
                coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
                scatter(axCons, xCoord(selMask), freqPct(selMask), 22, coral, 'filled', ...
                    'DisplayName', sprintf('Model #%d Selected Channels (%d)', ...
                        obj.SelectedModelID, nnz(selMask)));
            end

            xlim(axCons, [min(xCoord), max(xCoord)]);
            ylim(axCons, [0, 105]);
            xlabel(axCons, 'Spectral Coordinate / Channel', 'FontName', S.FontName, 'Interpreter', 'none');
            ylabel(axCons, 'Inclusion Consensus (%)', 'FontName', S.FontName, 'Interpreter', 'none');
            title(axCons, 'Variable-Selection Consensus Across Top Screened Models', ...
                'FontName', S.FontName, 'FontSize', S.TiledTitleFontSize, ...
                'FontWeight', 'bold', 'Interpreter', 'none');
            patworks.plotting.internal.enableInteractiveLegend(axCons, 'Location', 'northeast');
        end

        function mask = resolveModelSupportMask(obj, fittedPipe)
            p = size(obj.XTrain, 2);
            ep = obj.ScreeningResult.ElitePool;
            eIdx = find(ep.ModelID == obj.SelectedModelID, 1);
            if ~isempty(eIdx)
                mask = ep.SupportMasks(eIdx, :);
                return
            end
            idx = 1:p;
            if isa(fittedPipe, 'patworks.Pipeline')
                for s = 1:numel(fittedPipe.Steps) - 1
                    st = fittedPipe.Steps{s};
                    if ismethod(st, 'getSupport')
                        sup = logical(st.getSupport());
                        if numel(sup) == numel(idx)
                            idx = idx(sup);
                        end
                    end
                end
            end
            mask = false(1, p);
            mask(idx) = true;
        end

        function onRatioPointClick(obj, evt)
            if ~isprop(evt, 'IntersectionPoint')
                return
            end
            pt = evt.IntersectionPoint(1:2);
            T = obj.ScreeningResult.Models;
            valid = find(T.Status == "passed" & isfinite(T.RMSECV) & isfinite(T.Ratio));
            if isempty(valid)
                return
            end
            ax = obj.DashboardAxes.RatioAxes;
            xSpan = max(eps, diff(ax.XLim));
            ySpan = max(eps, diff(ax.YLim));
            d2 = ((T.RMSECV(valid) - pt(1)) / xSpan).^2 + ((T.Ratio(valid) - pt(2)) / ySpan).^2;
            [~, nearest] = min(d2);
            obj.selectModel(T.ModelID(valid(nearest)));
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

function mustBeTestData(X)
    % Empty, a numeric matrix or a SpectralData.
    if isempty(X) || isa(X, 'patworks.SpectralData')
        return
    end
    mustBeNumeric(X);
    mustBeReal(X);
end
