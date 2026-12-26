classdef ScreeningRatioPlot < patworks.plotting.BasePlot
    %ScreeningRatioPlot - Draw screened PLS pipelines by RMSECV and RMSECV/RMSEC
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.screening. OBJ = patworks.plotting.
    %   ScreeningRatioPlot(RESULT) draws every pipeline of a screenPLS result
    %   at (RMSECV, RMSECV/RMSEC): low and to the left is accurate without
    %   overfitting. It marks the Pareto front, the MaxRatio and RMSECVLimit
    %   limits and the selected model.
    %
    %   Options:
    %       ColorBy         - "components" (default), "variables", "r2",
    %                         "family" (preprocessing) or "selection"
    %       MaxRatio        - ratio limit (default from RESULT.Thresholds, else
    %                         1.25)
    %       RMSECVLimit     - RMSECV limit (default from RESULT.Thresholds,
    %                         else 1.05 x the best RMSECV)
    %                         These two are the limits drawn and the limits
    %                         the summary box counts the sweet spot with
    %       SelectedModelID - model to mark (default RESULT.BestModelID)
    %       ShowPareto      - draw the Pareto front (default true)
    %       ShowThresholds  - draw the two limits (default true)
    %       ShowMetrics     - draw the summary box (default true)
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       stages = {{[], patworks.preprocessing.SNV()}, {[], patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1)}};
    %       result = patworks.modelSelection.screenPLS(stages, 1:6, cal.X, cal.Y, NJobs=1);
    %       v = patworks.plotting.ScreeningRatioPlot(result, ColorBy="family");
    %       v.show(Visible="off");
    %
    %   See also patworks.plot.screening, patworks.modelSelection.screenPLS, patworks.inspector.ScreeningInspector

    properties (SetAccess = private)
        ScreeningResult
        ColorBy = "components"
        MaxRatio = 1.25
        RMSECVLimit = NaN
        ShowPareto = true
        ShowThresholds = true
        ShowMetrics = true
        SelectedModelID = []
    end

    methods
        function obj = ScreeningRatioPlot(screeningResult, options)
            arguments
                screeningResult (1,1) struct
                options.ColorBy (1,1) string {mustBeMember(options.ColorBy, ...
                    ["components", "variables", "r2", "family", "selection"])} = "components"
                options.MaxRatio double {mustBeScalarOrEmpty, mustBePositive, mustBeFinite} = []
                options.RMSECVLimit double {mustBeScalarOrEmpty, mustBePositive, mustBeFinite} = []
                options.ShowPareto (1,1) logical = true
                options.ShowThresholds (1,1) logical = true
                options.ShowMetrics (1,1) logical = true
                options.SelectedModelID double {mustBeScalarOrEmpty, mustBeInteger, mustBePositive} = []
            end
            if ~isfield(screeningResult, 'Models') || ~istable(screeningResult.Models)
                error('patworks:plotting:InvalidScreeningResult', ...
                    'Supply a result struct returned by patworks.modelSelection.screenPLS.');
            end
            obj.ScreeningResult = screeningResult;
            obj.ColorBy = options.ColorBy;
            if ~isempty(options.MaxRatio)
                obj.MaxRatio = double(options.MaxRatio);
            elseif isfield(screeningResult, 'Thresholds') && isfield(screeningResult.Thresholds, 'MaxRatio')
                obj.MaxRatio = double(screeningResult.Thresholds.MaxRatio);
            end
            if ~isempty(options.RMSECVLimit)
                obj.RMSECVLimit = double(options.RMSECVLimit);
            elseif isfield(screeningResult, 'Thresholds') && isfield(screeningResult.Thresholds, 'RMSECVLimit')
                obj.RMSECVLimit = double(screeningResult.Thresholds.RMSECVLimit);
            else
                passed = screeningResult.Models.Status == "passed";
                obj.RMSECVLimit = 1.05 * min(screeningResult.Models.RMSECV(passed));
            end
            obj.ShowPareto = options.ShowPareto;
            obj.ShowThresholds = options.ShowThresholds;
            obj.ShowMetrics = options.ShowMetrics;
            if ~isempty(options.SelectedModelID)
                obj.SelectedModelID = double(options.SelectedModelID);
            elseif isfield(screeningResult, 'BestModelID')
                obj.SelectedModelID = double(screeningResult.BestModelID);
            end
        end

        function data = getData(obj)
            %getData - Return the plotted models, limits and Pareto front
            %   DATA = getData(OBJ): SweetSpot marks the models inside
            %   MaxRatio and RMSECVLimit of this plot (when there are none,
            %   the Pareto models within RMSECVLimit); InSweetSpot is the
            %   screen's own column, from its own thresholds.
            T = obj.ScreeningResult.Models;
            valid = T.Status == "passed" & isfinite(T.RMSECV) & isfinite(T.Ratio);
            Tv = T(valid, :);
            paretoMask = Tv.IsPareto;
            [~, pOrd] = sort(Tv.RMSECV(paretoMask));
            pIdx = find(paretoMask);
            pIdx = pIdx(pOrd);
            % The rule of screenPLS with the limits of this plot.
            sweet = Tv.RMSECV <= obj.RMSECVLimit & Tv.Ratio <= obj.MaxRatio;
            if ~any(sweet)
                sweet = Tv.IsPareto & Tv.RMSECV <= obj.RMSECVLimit;
            end
            data = struct( ...
                'ModelID', Tv.ModelID, ...
                'Recipe', Tv.Recipe, ...
                'Family', Tv.Family, ...
                'VarSelection', Tv.VarSelection, ...
                'RMSECV', Tv.RMSECV, ...
                'RMSEC', Tv.RMSEC, ...
                'Ratio', Tv.Ratio, ...
                'NumComponents', Tv.NumComponents, ...
                'NumVariables', Tv.NumVariables, ...
                'R2CV', Tv.R2CV, ...
                'IsPareto', Tv.IsPareto, ...
                'InSweetSpot', Tv.InSweetSpot, ...
                'SweetSpot', sweet, ...
                'ParetoX', Tv.RMSECV(pIdx), ...
                'ParetoY', Tv.Ratio(pIdx), ...
                'MaxRatio', obj.MaxRatio, ...
                'RMSECVLimit', obj.RMSECVLimit, ...
                'SelectedModelID', obj.SelectedModelID);
        end
    end

    methods (Access = protected)
        function mode = axesMode(~)
            mode = "scatter";
        end

        function dimensions = defaultFigureSize(~)
            dimensions = [10.4, 5.8];
        end

        function labels = defaultLabels(~)
            labels = struct( ...
                'Title', "Pipeline Screening: Overfit Ratio vs. Cross-Validation Error", ...
                'XLabel', "RMSECV", ...
                'YLabel', "Overfit Ratio (RMSECV / RMSEC)");
        end

        function renderCore(obj, ax, options)
            S = patworks.plotting.Style;
            fig = ancestor(ax, 'figure');
            d = obj.getData();
            if isempty(d.ModelID)
                return
            end

            szData = patworks.plotting.internal.option(options, 'SizeData', 34);
            alphaVal = patworks.plotting.internal.option(options, 'Alpha', 0.68);
            showCard = patworks.plotting.internal.option(options, 'ShowMetrics', obj.ShowMetrics);

            isContinuous = ismember(obj.ColorBy, ["components", "variables", "r2"]);
            if isContinuous
                switch obj.ColorBy
                    case "components"
                        cVals = double(d.NumComponents);
                        cbTitle = "# Latent Variables";
                    case "variables"
                        cVals = double(d.NumVariables);
                        cbTitle = "# Variables";
                    otherwise
                        cVals = double(d.R2CV);
                        cbTitle = "R^2 (CV)";
                end
                vMap = patworks.plotting.internal.colorMap('viridis');
                colormap(ax, vMap);
                sc = scatter(ax, d.RMSECV, d.Ratio, szData, cVals, 'filled', ...
                    'MarkerFaceAlpha', alphaVal, 'MarkerEdgeAlpha', min(1, alphaVal + 0.1), ...
                    'DisplayName', 'Screened Models', 'Tag', 'PATworksScreeningCloud');
                attachCloudTips(sc, d);
                cb = colorbar(ax);
                cb.FontName = S.FontName;
                cb.FontSize = S.ColorbarFontSize;
                cb.Label.String = cbTitle;
                cb.Label.FontName = S.FontName;
                cb.Label.FontSize = S.ColorbarFontSize;
                cb.Label.Interpreter = 'none';
            else
                if obj.ColorBy == "family"
                    catsRaw = d.Family;
                else
                    catsRaw = d.VarSelection;
                end
                [groupLabels, groupIdx] = collapseTopCategories(catsRaw, 9);
                palette = patworks.plotting.internal.colorMap('tab10');
                for g = 1:numel(groupLabels)
                    mask = groupIdx == g;
                    col = palette(mod(g - 1, size(palette, 1)) + 1, :);
                    mk = S.CycleMarkers{mod(g - 1, numel(S.CycleMarkers)) + 1};
                    scG = scatter(ax, d.RMSECV(mask), d.Ratio(mask), szData, col, 'filled', ...
                        'Marker', mk, 'MarkerFaceAlpha', alphaVal, ...
                        'DisplayName', char(groupLabels(g)), ...
                        'Tag', 'PATworksScreeningSeries');
                    subD = sliceStruct(d, mask);
                    attachCloudTips(scG, subD);
                end
            end

            % Neutral Ratio = 1.0 reference line
            yline(ax, 1.0, '--', 'Color', S.ReferenceColor, 'LineWidth', 1.1, ...
                'DisplayName', 'Ideal Ratio = 1.0', 'Tag', 'PATworksRatioUnity');

            % Coral #E15759 Sweet-Spot Cutoff Lines
            if obj.ShowThresholds
                coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
                if isfinite(obj.MaxRatio)
                    yline(ax, obj.MaxRatio, '-.', 'Color', coral, 'LineWidth', 1.4, ...
                        'DisplayName', sprintf('Max Ratio (%.2f)', obj.MaxRatio), ...
                        'Tag', 'PATworksMaxRatioLine');
                end
                if isfinite(obj.RMSECVLimit)
                    xline(ax, obj.RMSECVLimit, ':', 'Color', coral, 'LineWidth', 1.4, ...
                        'DisplayName', sprintf('RMSECV Cutoff (%.4g)', obj.RMSECVLimit), ...
                        'Tag', 'PATworksRMSECVLimitLine');
                end
            end

            % Non-dominated Pareto frontier curve & markers
            if obj.ShowPareto && numel(d.ParetoX) >= 1
                plot(ax, d.ParetoX, d.ParetoY, '-', ...
                    'Color', [0.15, 0.20, 0.28, 0.85], 'LineWidth', 1.6, ...
                    'DisplayName', 'Pareto Frontier', 'Tag', 'PATworksParetoLine');
                pMask = d.IsPareto;
                scP = scatter(ax, d.RMSECV(pMask), d.Ratio(pMask), szData * 1.45, ...
                    [0.12, 0.16, 0.22], 'LineWidth', 1.3, ...
                    'MarkerFaceColor', 'none', ...
                    'DisplayName', 'Pareto Optimal', 'Tag', 'PATworksParetoPoints');
                attachCloudTips(scP, sliceStruct(d, pMask));
            end

            % Highlight selected / recommended winning model
            if ~isempty(obj.SelectedModelID)
                selMask = d.ModelID == obj.SelectedModelID;
                if any(selMask)
                    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
                    scSel = scatter(ax, d.RMSECV(selMask), d.Ratio(selMask), szData * 2.5, ...
                        coral, 'filled', 'Marker', 'p', ...
                        'MarkerEdgeColor', [0.15, 0.15, 0.15], 'LineWidth', 1.1, ...
                        'DisplayName', sprintf('Selected (#%d)', obj.SelectedModelID), ...
                        'Tag', 'PATworksSelectedModelMarker');
                    attachCloudTips(scSel, sliceStruct(d, selMask));
                end
            end

            % Set sensible padded Y-limits so extreme overfit outliers (Ratio > 5) don't squash sweet spot
            q98 = prctileFallback(d.Ratio, 0.98);
            yTop = max([obj.MaxRatio * 1.25, min(max(d.Ratio) * 1.05, max(2.0, q98 * 1.12))]);
            yBot = min(0.85, min(d.Ratio) * 0.96);
            ylim(ax, [yBot, yTop]);
            patworks.plotting.internal.includeInLimits(ax, ...
                findall(ax, 'Tag', 'PATworksRMSECVLimitLine'));

            if ~isContinuous || obj.ShowPareto || obj.ShowThresholds
                patworks.plotting.internal.enableInteractiveLegend(ax, 'Location', 'northeast');
            end

            if showCard
                nSweet = nnz(d.SweetSpot);
                lines = [ ...
                    sprintf("Screened: %d models (%d sweet-spot)", numel(d.ModelID), nSweet); ...
                    sprintf("Min RMSECV: %.4g", min(d.RMSECV))];
                if ~isempty(obj.SelectedModelID) && any(d.ModelID == obj.SelectedModelID)
                    idxSel = find(d.ModelID == obj.SelectedModelID, 1);
                    lines(end + 1, 1) = sprintf("Selected #%d (%d LVs, %d vars): RMSECV=%.4g, Ratio=%.2f", ...
                        d.ModelID(idxSel), d.NumComponents(idxSel), d.NumVariables(idxSel), ...
                        d.RMSECV(idxSel), d.Ratio(idxSel));
                end
                patworks.plotting.internal.metricsBox(ax, lines, Location="northwest");
            end
            if ~isempty(fig)
                patworks.plotting.internal.lightFigure(fig);
            end
        end
    end
end

function attachCloudTips(handle, subD)
    % Scale guard: above 5,000 points, skip eager massive string DataTipRow arrays
    % (~4s copy cost at 40k points) and rely on fast cursor/click lookup instead.
    if numel(subD.ModelID) > 5000
        rows = { ...
            'Model ID', subD.ModelID; ...
            '# LVs', subD.NumComponents; ...
            '# Variables', subD.NumVariables; ...
            'RMSEC', subD.RMSEC; ...
            'R^2 (CV)', subD.R2CV};
    else
        rows = { ...
            'Model ID', subD.ModelID; ...
            'Recipe', subD.Recipe; ...
            '# LVs', subD.NumComponents; ...
            '# Variables', subD.NumVariables; ...
            'RMSEC', subD.RMSEC; ...
            'R^2 (CV)', subD.R2CV};
    end
    patworks.plotting.internal.attachDataTips( ...
        handle, rows, XLabel="RMSECV", YLabel="RMSECV / RMSEC");
end

function out = sliceStruct(d, mask)
    out = struct( ...
        'ModelID', d.ModelID(mask), ...
        'Recipe', d.Recipe(mask), ...
        'RMSECV', d.RMSECV(mask), ...
        'RMSEC', d.RMSEC(mask), ...
        'Ratio', d.Ratio(mask), ...
        'NumComponents', d.NumComponents(mask), ...
        'NumVariables', d.NumVariables(mask), ...
        'R2CV', d.R2CV(mask));
end

function [labels, idx] = collapseTopCategories(raw, maxCats)
    [uCats, ~, rawIdx] = unique(string(raw), 'stable');
    if numel(uCats) <= maxCats
        labels = uCats;
        idx = rawIdx;
        return
    end
    counts = accumarray(rawIdx, 1);
    [~, ord] = sort(counts, 'descend');
    keepCats = uCats(ord(1:maxCats));
    labels = [keepCats(:); "Other"];
    idx = repmat(numel(labels), numel(raw), 1);
    for k = 1:numel(keepCats)
        idx(string(raw) == keepCats(k)) = k;
    end
end

function val = prctileFallback(x, p)
    s = sort(x(isfinite(x)));
    if isempty(s)
        val = 2.0;
        return
    end
    pos = max(1, min(numel(s), ceil(p * numel(s))));
    val = s(pos);
end
