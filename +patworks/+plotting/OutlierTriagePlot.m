classdef OutlierTriagePlot < patworks.plotting.Display & handle
    %OutlierTriagePlot - Sort PLS calibration samples by T², Q and Cook's distance
    %   Lower-level interactive view used by the inspectors; for a standard
    %   figure use patworks.plot.outlierMap. OBJ = patworks.plotting.
    %   OutlierTriagePlot(MODEL, XCAL, YCAL) scales T² and Q by their limits
    %   and Cook's distance by 4/N for a fitted PLS model or pipeline, and
    %   puts every sample in one class: "inlier" (all <= 1), "good-leverage"
    %   (T² > 1 only), "spectral-residual" (Q > 1) or
    %   "influential-assay-suspect" (Cook's > 1 and |studentized| > 2). OBJ.show()
    %   draws them in 2-D or 3-D with buttons to switch. Test samples have no
    %   Cook's distance (NaN: they are not in the fit); their assay class
    %   comes from the prediction-form studentized residual, their T² from
    %   the new-row limit, and the 3-D view draws them at Cook's = 0.
    %   T² (N-1 score variances) and its two limits (calibration rows:
    %   HotellingT2.CalibrationLimit; test rows: PredictionLimit) are those
    %   of patworks.outliers.HotellingT2, sampleDiagnostics and the
    %   inspectors; docs/DIAGNOSTICS.md lists which tool uses which limit.
    %
    %   Options:
    %       XTest, YTest       - test cohort (YTest required with XTest)
    %       Confidence         - T² and Q limit level (default 0.95)
    %       Response           - response column (default 1)
    %       ViewMode           - "2d" (default) or "3d"
    %       SampleIDs, TestSampleIDs, OriginalRows, TestOriginalRows -
    %                            sample names and source rows
    %       Metadata           - passed to the model
    %       show also takes Visible, FigSize ([9.2 6.4]), Title,
    %       AnnotateFlagged (label flagged samples, default true) and
    %       ShowControls (2-D/3-D buttons, default true)
    %
    %   Properties:
    %       TriageTable - one row per sample with the scaled statistics and
    %                     class; Limits; Selection
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal.X, cal.Y);
    %       v = patworks.plotting.OutlierTriagePlot(model, cal.X, cal.Y, XTest=test.X, YTest=test.Y);
    %       v.show(Visible="off");
    %       groupcounts(v.TriageTable, "Archetype")
    %       v.closeFigures();
    %
    %   See also patworks.plot.outlierMap, patworks.plot.distances, SelectionLink

    properties (SetAccess = private)
        Confidence = 0.95
        ViewMode = "2d"
        Response = 1
        TriageTable = table()
        Limits = struct()
        Selection = struct('Cohort',{},'SampleID',{},'OriginalRow',{}, ...
            'InputRow',{},'CohortRow',{})
    end

    properties (Access = private)
        SampleMap = table()
        ScatterHandles = gobjects(0)
        ScatterRows = {}
        SelectedGraphics = gobjects(0)
        OwnedFigures = gobjects(0)
        ActiveAxes = gobjects(0)
    end

    events
        SelectionChanged
    end

    methods
        function obj = OutlierTriagePlot(model, XTrain, YTrain, options)
            arguments
                model
                XTrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                YTrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.XTest = []
                options.YTest = []
                options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
                options.Response (1,1) double {mustBeInteger,mustBePositive} = 1
                options.ViewMode (1,1) string {mustBeMember(options.ViewMode,["2d","3d"])} = "2d"
                options.SampleIDs = []
                options.TestSampleIDs = []
                options.OriginalRows = []
                options.TestOriginalRows = []
                options.Metadata (1,1) struct = struct()
            end

            obj.Confidence = options.Confidence;
            obj.ViewMode = options.ViewMode;
            obj.Response = options.Response;
            triage = patworks.diagnostics.internal.outlierTriage(model, XTrain, YTrain, ...
                XTest=options.XTest, YTest=options.YTest, Confidence=options.Confidence, ...
                Response=options.Response, SampleIDs=options.SampleIDs, ...
                TestSampleIDs=options.TestSampleIDs, OriginalRows=options.OriginalRows, ...
                TestOriginalRows=options.TestOriginalRows, Metadata=options.Metadata);
            obj.SampleMap = triage.SampleMap;
            obj.TriageTable = triage.TriageTable;
            obj.Limits = triage.Limits;
        end

        function data = getData(obj)
            data = struct('TriageTable', obj.TriageTable, 'Limits', obj.Limits, ...
                'ViewMode', obj.ViewMode, 'Selection', obj.Selection);
        end

        function map = getSampleMap(obj)
            map = obj.SampleMap;
        end

        function selected = selectSamples(obj, identities, originalRows)
            arguments
                obj
                identities
                originalRows = []
            end
            if nargin >= 3 && ~isempty(originalRows)
                rows = lookupCohortRows(obj.SampleMap, identities, originalRows);
            elseif isstruct(identities)
                rows = zeros(numel(identities), 1);
                for k = 1:numel(identities)
                    rows(k) = lookupCohortRows(obj.SampleMap, identities(k).Cohort, identities(k).OriginalRow);
                end
            elseif isempty(identities)
                rows = zeros(0, 1);
            else
                ids = reshape(string(identities), [], 1);
                rows = zeros(numel(ids), 1);
                for k = 1:numel(ids)
                    found = find(obj.SampleMap.SampleID == ids(k));
                    if isempty(found)
                        error('patworks:plotting:UnknownDiagnosticSample', 'Sample ID "%s" is absent.', ids(k));
                    elseif numel(found) > 1
                        error('patworks:plotting:AmbiguousDiagnosticSample', 'Select ambiguous sample ID "%s" by cohort and original row.', ids(k));
                    end
                    rows(k) = found;
                end
            end
            rows = unique(rows, 'stable');
            sel = table2struct(obj.SampleMap(rows, :)).';
            if isempty(sel)
                sel = struct('Cohort',{},'SampleID',{},'OriginalRow',{},'InputRow',{},'CohortRow',{});
            end
            changed = ~isequal(obj.Selection, sel);
            obj.Selection = sel;
            obj.refreshSelectionHighlight();
            if changed
                notify(obj, 'SelectionChanged');
            end
            selected = obj.exportSelected();
        end

        function selected = exportSelected(obj)
            if isempty(obj.Selection)
                selected = obj.TriageTable(zeros(0,1), :);
            else
                rows = [obj.Selection.InputRow].';
                selected = obj.TriageTable(rows, :);
            end
        end

        function setViewMode(obj, mode)
            arguments
                obj
                mode (1,1) string {mustBeMember(mode,["2d","3d"])}
            end
            obj.ViewMode = mode;
            if ~isempty(obj.ActiveAxes) && isgraphics(obj.ActiveAxes, 'axes')
                obj.render(obj.ActiveAxes);
            end
        end

        function [fig, ax] = show(obj, options)
            arguments
                obj
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.FigSize (1,2) double {mustBePositive,mustBeFinite} = [9.2 6.4]
                options.Title (1,1) string = "PLS 3-Way Outlier Triage (T^2, Q, Cook's D)"
                options.AnnotateFlagged (1,1) logical = true
                options.ShowControls (1,1) logical = true
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            [fig, ax] = patworks.plotting.setupFigure(FigSize=options.FigSize, Visible=options.Visible);
            fig.Name = char(options.Title);
            obj.OwnedFigures(end+1) = fig;
            if options.ShowControls
                ax.Position = [0.11 0.17 0.82 0.74];
                obj.attachControlBar(fig);
            end
            obj.render(ax, Title=options.Title, AnnotateFlagged=options.AnnotateFlagged);
        end

        function [fig, ax] = render(obj, ax, options)
            arguments
                obj
                ax (1,1) matlab.graphics.axis.Axes
                options.Title (1,1) string = "PLS 3-Way Outlier Triage (T^2, Q, Cook's D)"
                options.AnnotateFlagged (1,1) logical = true
            end
            fig = ancestor(ax, 'figure');
            obj.ActiveAxes = ax;
            cla(ax, 'reset');
            S = patworks.plotting.Style;
            tab10 = patworks.plotting.internal.colorMap('tab10');
            redCol = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            patworks.plotting.internal.styleAxes(ax, Mode="scatter");
            hold(ax, 'on');

            T = obj.TriageTable;
            cats = ["inlier", "good-leverage", "spectral-residual", "influential-assay-suspect"];
            catLabels = ["Inlier", "Good Leverage (Keep)", "Spectral Residual (Q)", "Assay / Influence Suspect (Cook's D)"];
            catColors = [tab10(1,:); tab10(3,:); tab10(2,:); redCol];

            obj.ScatterHandles = gobjects(0);
            obj.ScatterRows = {};

            is3D = (obj.ViewMode == "3d");
            for c = 1:numel(cats)
                for cohort = ["calibration", "test"]
                    mask = (T.Archetype == cats(c)) & (T.Cohort == cohort);
                    if ~any(mask), continue; end
                    rows = find(mask);
                    mk = 'o';
                    lbl = catLabels(c);
                    if cohort == "test"
                        mk = 's';
                        lbl = catLabels(c) + " (Test)";
                    end
                    sizes = min(180, max(44, 44 + 28 * sqrt(max(0, T.NormalizedCooksD(rows)))));
                    if is3D
                        sc = scatter3(ax, T.ReducedT2(rows), T.ReducedQ(rows), cookAxis(T.NormalizedCooksD(rows)), ...
                            sizes, mk, 'MarkerFaceColor', catColors(c,:), ...
                            'MarkerEdgeColor', catColors(c,:)*0.7, 'MarkerFaceAlpha', 0.84, ...
                            'LineWidth', 1.0, 'DisplayName', lbl);
                        sc.ButtonDownFcn = @(~, evt) obj.handlePointClick(rows, evt);
                    else
                        sc = scatter(ax, T.ReducedT2(rows), T.ReducedQ(rows), ...
                            sizes, mk, 'MarkerFaceColor', catColors(c,:), ...
                            'MarkerEdgeColor', catColors(c,:)*0.7, 'MarkerFaceAlpha', 0.82, ...
                            'LineWidth', 1.0, 'DisplayName', lbl);
                        patworks.plotting.internal.attachDataTips(sc, ...
                            {'Sample', T.SampleID(rows); ...
                             'Cohort', T.Cohort(rows); ...
                             'Cook D / (4/N)', T.NormalizedCooksD(rows); ...
                             'Archetype', T.Archetype(rows)}, ...
                            XLabel="Reduced T^2", YLabel="Reduced Q");
                        sc.ButtonDownFcn = @(~, evt) obj.handlePointClick(rows, evt);
                    end
                    obj.ScatterHandles(end+1) = sc;
                    obj.ScatterRows{end+1} = rows;
                end
            end

            if is3D
                maxX = max([1.4; T.ReducedT2 * 1.08]);
                maxY = max([1.4; T.ReducedQ * 1.08]);
                maxZ = max([1.4; cookAxis(T.NormalizedCooksD) * 1.08]);
                % Reference threshold lines in 3-D box
                plot3(ax, [1 1], [0 maxY], [0 0], '--', 'Color', redCol, 'LineWidth', 1.4, 'HandleVisibility', 'off');
                plot3(ax, [0 maxX], [1 1], [0 0], '-.', 'Color', redCol, 'LineWidth', 1.4, 'HandleVisibility', 'off');
                pPlane = patch(ax, [0 maxX maxX 0], [0 0 maxY maxY], [1 1 1 1], redCol, ...
                    'FaceAlpha', 0.08, 'EdgeColor', redCol, 'LineStyle', ':', ...
                    'DisplayName', 'Cook''s D = 4/N Plane');
                pPlane.HitTest = 'off';
                pPlane.PickableParts = 'none';
                zlabel(ax, 'Normalized Cook''s D (D / (4/N))', 'FontName', S.FontName);
                xlim(ax, [0 maxX]); ylim(ax, [0 maxY]); zlim(ax, [0 maxZ]);
                view(ax, [-36, 24]);
                rotate3d(ax, 'on');
            else
                limitT2 = xline(ax, 1.0, '--', 'Color', redCol, 'LineWidth', 1.5, 'DisplayName', 'T^2 Limit (1.0)');
                limitQ = yline(ax, 1.0, '-.', 'Color', redCol, 'LineWidth', 1.5, 'DisplayName', 'Q Limit (1.0)');
                patworks.plotting.internal.includeInLimits(ax, [limitT2; limitQ]);
                if options.AnnotateFlagged
                    flagged = find(T.Archetype ~= "inlier");
                    if ~isempty(flagged)
                        patworks.plotting.annotatePoints(ax, T.ReducedT2(flagged), ...
                            T.ReducedQ(flagged), T.SampleID(flagged));
                    end
                end
            end

            xlabel(ax, sprintf('Reduced Hotelling T^2 (T^2 / T^2_{%g%%})', 100*obj.Confidence), 'FontName', S.FontName);
            ylabel(ax, sprintf('Reduced Q Residual (Q / Q_{%g%%})', 100*obj.Confidence), 'FontName', S.FontName);
            title(ax, options.Title, 'FontName', S.FontName, 'FontSize', S.TitleFontSize, ...
                'FontWeight', 'bold', 'Interpreter', 'none');

            lgd = legend(ax, 'Location', 'best');
            patworks.plotting.internal.enableInteractiveLegend(lgd);

            nGoodLev = nnz(T.Archetype == "good-leverage");
            nQ = nnz(T.Archetype == "spectral-residual");
            nCook = nnz(T.Archetype == "influential-assay-suspect");
            if ~is3D
                lines = [ ...
                    sprintf("Samples: %d | Conf: %g%%", height(T), 100*obj.Confidence), ...
                    sprintf("Keep Leverage: %d | Q-Out: %d | Cook-Suspect: %d", nGoodLev, nQ, nCook)];
                patworks.plotting.internal.metricsBox(ax, lines, Location="northeast");
            end

            obj.refreshSelectionHighlight();
        end

        function closeFigures(obj)
            close(obj.OwnedFigures(isgraphics(obj.OwnedFigures, 'figure')));
            obj.OwnedFigures = gobjects(0);
        end
    end

    methods (Access = private)
        function attachControlBar(obj, fig)
            uicontrol(fig, 'Style', 'pushbutton', 'Units', 'normalized', ...
                'Position', [0.11 0.02 0.16 0.055], 'String', '2D Bubble Triage', ...
                'FontName', 'Helvetica', 'FontSize', 10, ...
                'Callback', @(~,~) obj.setViewMode("2d"));
            uicontrol(fig, 'Style', 'pushbutton', 'Units', 'normalized', ...
                'Position', [0.28 0.02 0.18 0.055], 'String', '3D (T^2, Q, Cook''s D)', ...
                'FontName', 'Helvetica', 'FontSize', 10, ...
                'Callback', @(~,~) obj.setViewMode("3d"));
            uicontrol(fig, 'Style', 'pushbutton', 'Units', 'normalized', ...
                'Position', [0.47 0.02 0.15 0.055], 'String', 'Clear Selection', ...
                'FontName', 'Helvetica', 'FontSize', 10, ...
                'Callback', @(~,~) obj.selectSamples([]));
        end

        function handlePointClick(obj, groupRows, evt)
            if isempty(obj.ActiveAxes) || ~isgraphics(obj.ActiveAxes, 'axes'), return; end
            T = obj.TriageTable;
            pt = evt.IntersectionPoint;
            if obj.ViewMode == "3d"
                dx = (T.ReducedT2(groupRows) - pt(1)) / max(diff(xlim(obj.ActiveAxes)), realmin);
                dy = (T.ReducedQ(groupRows) - pt(2)) / max(diff(ylim(obj.ActiveAxes)), realmin);
                dz = (cookAxis(T.NormalizedCooksD(groupRows)) - pt(3)) / max(diff(zlim(obj.ActiveAxes)), realmin);
                [~, rel] = min(dx.^2 + dy.^2 + dz.^2);
            else
                dx = (T.ReducedT2(groupRows) - pt(1)) / max(diff(xlim(obj.ActiveAxes)), realmin);
                dy = (T.ReducedQ(groupRows) - pt(2)) / max(diff(ylim(obj.ActiveAxes)), realmin);
                [~, rel] = min(dx.^2 + dy.^2);
            end
            clickedRow = groupRows(rel);
            fig = ancestor(obj.ActiveAxes, 'figure');
            currentRows = [obj.Selection.InputRow];
            if ~isempty(fig) && strcmpi(fig.SelectionType, 'extend')
                if ismember(clickedRow, currentRows)
                    nextRows = setdiff(currentRows, clickedRow, 'stable');
                else
                    nextRows = [currentRows, clickedRow];
                end
            else
                nextRows = clickedRow;
            end
            keys = table2struct(obj.SampleMap(nextRows, {'Cohort','OriginalRow'})).';
            obj.selectSamples(keys);
        end

        function refreshSelectionHighlight(obj)
            delete(obj.SelectedGraphics(isgraphics(obj.SelectedGraphics)));
            obj.SelectedGraphics = gobjects(0);
            if isempty(obj.Selection) || isempty(obj.ActiveAxes) || ~isgraphics(obj.ActiveAxes, 'axes')
                return
            end
            rows = [obj.Selection.InputRow].';
            T = obj.TriageTable;
            held = ishold(obj.ActiveAxes);
            hold(obj.ActiveAxes, 'on');
            if obj.ViewMode == "3d"
                hSel = scatter3(obj.ActiveAxes, T.ReducedT2(rows), T.ReducedQ(rows), cookAxis(T.NormalizedCooksD(rows)), ...
                    210, 'o', 'MarkerEdgeColor', [0.1 0.1 0.1], 'MarkerFaceColor', 'none', ...
                    'LineWidth', 2.2, 'HandleVisibility', 'off', 'HitTest', 'off', 'PickableParts', 'none');
            else
                hSel = scatter(obj.ActiveAxes, T.ReducedT2(rows), T.ReducedQ(rows), ...
                    210, 'o', 'MarkerEdgeColor', [0.1 0.1 0.1], 'MarkerFaceColor', 'none', ...
                    'LineWidth', 2.2, 'HandleVisibility', 'off', 'HitTest', 'off', 'PickableParts', 'none');
            end
            if ~held, hold(obj.ActiveAxes, 'off'); end
            obj.SelectedGraphics = hSel;
        end
    end
end

function z = cookAxis(values)
    % Test rows have no Cook's distance (a row outside the fit has no
    % deletion influence): draw them on the floor of the 3-D view.
    z = values;
    z(isnan(z)) = 0;
end

function rows = lookupCohortRows(map, cohort, origRows)
    cName = lower(string(cohort));
    if cName == "train", cName = "calibration"; end
    origRows = reshape(double(origRows), [], 1);
    rows = zeros(numel(origRows), 1);
    for k = 1:numel(origRows)
        found = find(lower(map.Cohort) == cName & map.OriginalRow == origRows(k), 1);
        if isempty(found)
            error('patworks:plotting:UnknownDiagnosticSample', ...
                'Cohort "%s" row %d is absent from this triage display.', cName, origRows(k));
        end
        rows(k) = found;
    end
end
