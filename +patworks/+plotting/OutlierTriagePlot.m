classdef OutlierTriagePlot < patworks.plotting.Display & handle
    %OutlierTriagePlot - Sort PLS calibration samples by T², Q and Cook's distance
    %   Lower-level interactive view used by the inspectors; for a standard
    %   figure use patworks.plot.outlierMap. OBJ = patworks.plotting.
    %   OutlierTriagePlot(MODEL, XCAL, YCAL) scales T² and Q by their limits
    %   and Cook's distance by 4/N for a fitted PLS model or pipeline, and
    %   puts every sample in one class: "inlier" (all <= 1), "good-leverage"
    %   (T² > 1 only), "spectral-residual" (Q > 1) or
    %   "influential-assay-suspect" (Cook's > 1). OBJ.show() draws them in 2-D
    %   or 3-D with buttons to switch.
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
    %   Notes:
    %       TargetIndex= (option and property) is a deprecated alias of Response.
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
                options.TargetIndex (1,1) double {mustBeInteger,mustBePositive}   % deprecated alias of Response
                options.ViewMode (1,1) string {mustBeMember(options.ViewMode,["2d","3d"])} = "2d"
                options.SampleIDs = []
                options.TestSampleIDs = []
                options.OriginalRows = []
                options.TestOriginalRows = []
                options.Metadata (1,1) struct = struct()
            end
            options = patworks.internal.deprecatedOption(options, "TargetIndex", "Response", "patworks.plotting.OutlierTriagePlot", 1);

            XTrain = patworks.internal.matrix(XTrain);
            nCal = size(XTrain, 1);
            YTrain = patworks.regression.internal.responseMatrix(YTrain, nCal);
            if options.Response > size(YTrain, 2)
                error('patworks:plotting:InvalidTarget', 'Response (%d) exceeds response columns (%d).', ...
                    options.Response, size(YTrain, 2));
            end

            obj.Confidence = options.Confidence;
            obj.ViewMode = options.ViewMode;
            obj.Response = options.Response;

            % Fit Q and T^2 detectors on calibration cohort
            t2Det = patworks.outliers.HotellingT2(model, Confidence=options.Confidence).fit( ...
                XTrain, YTrain, Metadata=options.Metadata);
            qDet = patworks.outliers.QResiduals(model, Confidence=options.Confidence).fit( ...
                XTrain, YTrain, Metadata=options.Metadata);
            infData = patworks.inspector.regressionInfluence(model, XTrain, YTrain, ...
                Metadata=options.Metadata, Method="conditional");

            t2Lim = max(t2Det.CriticalValue, realmin);
            qLim = max(qDet.CriticalValue, realmin);
            cookLim = 4 / nCal;

            t2Cal = double(t2Det.predictResiduals(XTrain, Metadata=options.Metadata));
            qCal = double(qDet.predictResiduals(XTrain, Metadata=options.Metadata));
            cookMat = double(infData.CooksDistance); % samples x responses x path
            cookCal = reshape(cookMat(:, options.Response, end), nCal, 1);
            resCal = reshape(double(infData.Residuals(:, options.Response, end)), nCal, 1);
            levCal = reshape(double(infData.Leverage(:, end)), nCal, 1);
            pEff = double(infData.ComponentCounts(end)) + 1;
            mseCal = max(sum(resCal.^2) / max(1, nCal - pEff), realmin);
            studCal = abs(resCal) ./ sqrt(mseCal * max(1 - levCal, eps));

            calIDs = resolveIDs(options.SampleIDs, nCal, "Cal");
            calOrig = resolveOrigRows(options.OriginalRows, nCal);

            cohorts = repmat("calibration", nCal, 1);
            sampleIDs = calIDs;
            origRows = calOrig;
            cohortRows = (1:nCal).';
            redT2 = t2Cal(:) / t2Lim;
            redQ = qCal(:) / qLim;
            normCook = cookCal(:) / cookLim;
            studRes = studCal(:);

            if ~isempty(options.XTest)
                if isempty(options.YTest)
                    error('patworks:plotting:MissingTestResponses', 'Supply YTest alongside XTest for outlier triage.');
                end
                XTest = patworks.internal.matrix(options.XTest);
                nTe = size(XTest, 1);
                YTest = patworks.regression.internal.responseMatrix(options.YTest, nTe, size(YTrain, 2));
                t2Te = double(t2Det.predictResiduals(XTest, Metadata=options.Metadata)) / t2Lim;
                qTe = double(qDet.predictResiduals(XTest, Metadata=options.Metadata)) / qLim;

                % Pseudo-Cook influence on held-out observations from standardized Y error & leverage
                yPredTe = double(model.predict(XTest, Metadata=options.Metadata));
                eTe = YTest(:, options.Response) - yPredTe(:, options.Response);
                nLV = numel(infData.ComponentCounts);
                % Leverage per unit of T^2, read from the calibration cohort.
                % t2Te is the reduced value (divided by the F-based limit),
                % so it is scaled back first.
                levPerT2 = 1 / max(1, nCal - 1);
                if any(t2Cal > 0)
                    fitted = t2Cal(:) \ max(levCal - 1/nCal, 0);
                    if isfinite(fitted) && fitted > 0
                        levPerT2 = fitted;
                    end
                end
                hTe = min(0.95, 1/nCal + (t2Te(:) * t2Lim) * levPerT2);
                studTe = abs(eTe) ./ sqrt(mseCal * (1 + hTe));
                cookTe = ((eTe.^2 ./ (max(1, nLV + 1) * mseCal)) .* (hTe ./ ((1 - hTe).^2))) / cookLim;

                teIDs = resolveIDs(options.TestSampleIDs, nTe, "Test");
                teOrig = resolveOrigRows(options.TestOriginalRows, nTe);

                cohorts = [cohorts; repmat("test", nTe, 1)];
                sampleIDs = [sampleIDs; teIDs];
                origRows = [origRows; teOrig];
                cohortRows = [cohortRows; (1:nTe).'];
                redT2 = [redT2; t2Te(:)];
                redQ = [redQ; qTe(:)];
                normCook = [normCook; cookTe(:)];
                studRes = [studRes; studTe(:)];
            end

            nAll = numel(redT2);
            inputRows = (1:nAll).';
            archetype = classifyArchetypes(redT2, redQ, normCook, studRes);

            obj.SampleMap = table(cohorts, sampleIDs, origRows, inputRows, cohortRows, ...
                'VariableNames', {'Cohort','SampleID','OriginalRow','InputRow','CohortRow'});
            obj.TriageTable = table(cohorts, sampleIDs, origRows, redT2, redQ, normCook, studRes, archetype, ...
                'VariableNames', {'Cohort','SampleID','OriginalRow','ReducedT2','ReducedQ','NormalizedCooksD','AbsStudentizedY','Archetype'});
            obj.Limits = struct('T2Critical', t2Lim, 'QCritical', qLim, 'CooksDCutoff', cookLim, ...
                'Confidence', options.Confidence);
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
                        sc = scatter3(ax, T.ReducedT2(rows), T.ReducedQ(rows), T.NormalizedCooksD(rows), ...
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
                maxZ = max([1.4; T.NormalizedCooksD * 1.08]);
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
                xline(ax, 1.0, '--', 'Color', redCol, 'LineWidth', 1.5, 'DisplayName', 'T^2 Limit (1.0)');
                yline(ax, 1.0, '-.', 'Color', redCol, 'LineWidth', 1.5, 'DisplayName', 'Q Limit (1.0)');
                if options.AnnotateFlagged
                    flagged = find(T.Archetype ~= "inlier");
                    if ~isempty(flagged)
                        patworks.plotting.annotatePoints(ax, T.ReducedT2(flagged), ...
                            T.ReducedQ(flagged), T.SampleID(flagged));
                    end
                end
            end

            xlabel(ax, sprintf('Reduced Hotelling T^2 (T^2 / T^2_{%.0f%%})', 100*obj.Confidence), 'FontName', S.FontName);
            ylabel(ax, sprintf('Reduced Q Residual (Q / Q_{%.0f%%})', 100*obj.Confidence), 'FontName', S.FontName);
            title(ax, options.Title, 'FontName', S.FontName, 'FontSize', S.TitleFontSize, ...
                'FontWeight', 'bold', 'Interpreter', 'none');

            lgd = legend(ax, 'Location', 'best');
            patworks.plotting.internal.enableInteractiveLegend(lgd);

            nGoodLev = nnz(T.Archetype == "good-leverage");
            nQ = nnz(T.Archetype == "spectral-residual");
            nCook = nnz(T.Archetype == "influential-assay-suspect");
            if ~is3D
                lines = [ ...
                    sprintf('Samples: %d | Conf: %.0f%%', height(T), 100*obj.Confidence), ...
                    sprintf('Keep Leverage: %d | Q-Out: %d | Cook-Suspect: %d', nGoodLev, nQ, nCook)];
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
                dz = (T.NormalizedCooksD(groupRows) - pt(3)) / max(diff(zlim(obj.ActiveAxes)), realmin);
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
                hSel = scatter3(obj.ActiveAxes, T.ReducedT2(rows), T.ReducedQ(rows), T.NormalizedCooksD(rows), ...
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

    properties (Dependent, Hidden, SetAccess = private)
        TargetIndex % deprecated: use Response
    end

    methods
        function value = get.TargetIndex(obj)
            value = obj.Response;
        end

        function obj = set.TargetIndex(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Response = value;
        end
    end
end

function arch = classifyArchetypes(redT2, redQ, normCook, studRes)
    n = numel(redT2);
    arch = repmat("inlier", n, 1);
    highT2 = redT2 > 1.0;
    highQ = redQ > 1.0;
    % Require both Cook's D > 4/N and a substantive Y residual (|r_stud| > 2)
    % so clean extreme-concentration leverage anchors stay "good-leverage".
    highAssay = (normCook > 1.0) & (studRes > 2.0);
    arch(highT2 & ~highQ & ~highAssay) = "good-leverage";
    arch(highQ & ~highAssay) = "spectral-residual";
    arch(highAssay) = "influential-assay-suspect";
end

function ids = resolveIDs(val, n, prefix)
    if isempty(val)
        ids = prefix + " " + string(1:n).';
    else
        ids = reshape(string(val), n, 1);
    end
end

function rows = resolveOrigRows(val, n)
    if isempty(val)
        rows = (1:n).';
    else
        rows = reshape(double(val), n, 1);
    end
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
