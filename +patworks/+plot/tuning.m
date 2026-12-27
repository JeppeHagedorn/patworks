function h = tuning(result, data, options)
    %tuning - Plot the cross-validated score over the tuned hyperparameters
    %   H = patworks.plot.tuning(RESULT) answers "how sensitive is the
    %   model to its settings, and is the chosen one on a plateau or an
    %   edge?". RESULT is a completed patworks.modelSelection.gridSearch or
    %   randomSearch result (plsPathSearch results work too). The score is
    %   the search's SelectionScore (MeanScore when absent); failed
    %   candidates are left out of lines and drawn light grey in maps.
    %
    %   - One tuned parameter: score against the parameter value, with
    %     +/- 1 SD across folds when the result stores fold scores, and the
    %     chosen setting ringed.
    %   - Two parameters on a complete grid (gridSearch): a viridis heatmap
    %     of the score with the value printed in each cell (up to 49
    %     cells) and the chosen cell ringed. Incomplete grids (randomSearch)
    %     become a scatter coloured by score.
    %   - More parameters: the first two that vary are drawn (or those named
    %     in Parameters) and every point shows the best score over the
    %     other parameters, which the subtitle names.
    %
    %   A numeric parameter whose positive values span two decades or
    %   more (SVM BoxConstraint, KernelScale, Whittaker lambda) is drawn
    %   on a log axis. Text, struct or object values (preprocessing
    %   recipes) are drawn as categories in the order of the search; unequal
    %   objects with the same short name are numbered ("EMSC", "EMSC (2)").
    %   Whether lower or higher is better follows the search's Direction.
    %
    %   H = patworks.plot.tuning(RESULT,D) takes the response units for the
    %   score label from the SpectralData D.
    %
    %   Options:
    %       Parameters - one or two parameter names to draw (default: the
    %                    first two that vary)
    %       LogScale   - "auto" (default), "none", or the names of the
    %                    parameters to draw on a log axis
    %       Units      - response units for the score label (default from D)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per drawn point or cell: one column per drawn
    %   parameter, Score, StdScore (NaN without fold scores), Candidate (row
    %   of RESULT.Results that gives the point) and IsBest, true for the
    %   drawn setting that holds the chosen candidate. After a search with
    %   ScoreTolerance the chosen candidate need not have the best score of
    %   its setting: the point shows that best score, the card gives the
    %   score of the chosen candidate as well, and H.Info.ChosenIsDrawn is
    %   false.
    %
    %   H.Info holds Layout ("line", "heatmap" or "scatter"), Parameters,
    %   Summarised, LogScale, Scoring, Direction, BestIndex, ChosenIsDrawn,
    %   BestParameters, BestScore, BestFoldSD, NumCandidates, NumFailed and,
    %   for heatmaps, Grid (score per cell, one row per value of the second
    %   parameter), GridX and GridY.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       grid = struct('KernelScale', [0.3 1 3 10 30], 'BoxConstraint', [0.1 1 10 100]);
    %       factory = @(p) patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.classification.SVMDA(Kernel="rbf", KernelScale=p.KernelScale, ...
    %           BoxConstraint=p.BoxConstraint)});
    %       labels = string(cal.Y > median(cal.Y));
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
    %       result = patworks.modelSelection.gridSearch(factory, ...
    %           patworks.modelSelection.parameterGrid(grid), cal.X, labels, ...
    %           Splits=s, Scoring="balancedAccuracy");
    %       patworks.plot.tuning(result);
    %
    %   See also patworks.modelSelection.gridSearch,
    %       patworks.modelSelection.randomSearch, patworks.plot.candidates
    arguments
        result (1,1) struct
        data = []
        options.Parameters string = strings(0, 1)
        options.LogScale string = "auto"
        options.Units (1,1) string = missing
        options.Title (1,1) string = "Tuning landscape"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    units = "";
    if ~ismissing(options.Units)
        units = options.Units;
    elseif isa(data, 'patworks.SpectralData') && data.NumResponses >= 1
        units = data.ResponseUnits(1);
    end
    sc = patworks.plot.internal.dScoring(result, units);
    t = result.Results;
    columns = patworks.plot.internal.dParameters(t.Parameters);
    allNames = [columns.Name];
    varyingNames = allNames([columns.Varying]);

    % ---- which parameters to draw, which to summarise
    chosen = reshape(options.Parameters, 1, []);
    if isempty(chosen)
        if isempty(varyingNames)
            if isempty(allNames)
                error('patworks:plot:NoParameters', 'The search candidates have no parameters to plot.');
            end
            chosen = allNames(1);
        else
            chosen = varyingNames(1:min(2, numel(varyingNames)));
        end
    end
    if numel(chosen) > 2 || numel(unique(chosen)) ~= numel(chosen)
        error('patworks:plot:Parameter', 'Parameters takes one or two distinct parameter names.');
    end
    unknown = chosen(~ismember(chosen, allNames));
    if ~isempty(unknown)
        error('patworks:plot:Parameter', 'The search has no parameter "%s" (%s).', ...
            unknown(1), strjoin(allNames, ", "));
    end
    summarised = varyingNames(~ismember(varyingNames, chosen));
    drawn = columns(arrayfun(@(name) find(allNames == name, 1), chosen));

    % ---- best score over the summarised parameters, per drawn setting
    scores = sc.Scores;
    best = result.BestIndex;
    key = drawn(1).Key;
    if numel(drawn) > 1
        key = key + char(31) + drawn(2).Key;
    end
    [~, ~, groupOf] = unique(key, 'stable');
    count = max(groupOf);
    representative = zeros(count, 1);
    for g = 1:count
        rows = find(groupOf == g);
        values = scores(rows);
        if all(isnan(values))
            representative(g) = rows(1);
        elseif sc.Direction == "maximize"
            [~, at] = max(values);
            representative(g) = rows(at);
        else
            [~, at] = min(values);
            representative(g) = rows(at);
        end
    end
    bestGroup = groupOf(best);
    if scores(best) == scores(representative(bestGroup))
        representative(bestGroup) = best;   % the chosen one of equal scores
    end
    chosenIsDrawn = representative(bestGroup) == best;
    value = scores(representative);
    spread = foldSpread(t);
    sd = spread(representative);
    bestSD = NaN;
    if isfield(result, 'BestCV') && isstruct(result.BestCV) && isfield(result.BestCV, 'FoldScores') ...
            && numel(result.BestCV.FoldScores) > 1
        bestSD = std(double(result.BestCV.FoldScores));
    end

    % ---- coordinates (numeric values, or category positions) and log axes
    positions = zeros(count, numel(drawn));
    tickValues = cell(1, numel(drawn));
    tickText = cell(1, numel(drawn));
    isLog = false(1, numel(drawn));
    for j = 1:numel(drawn)
        if drawn(j).IsNumeric
            v = drawn(j).Values(representative);
            positions(:, j) = v;
            tickValues{j} = unique(v);
            tickText{j} = compose("%g", tickValues{j});
            isLog(j) = wantsLog(options.LogScale, drawn(j).Name, drawn(j).Values);
        else
            [levels, ~, code] = unique(drawn(j).Text(representative), 'stable');
            positions(:, j) = code;
            tickValues{j} = (1:numel(levels)).';
            tickText{j} = levels;
            if any(options.LogScale == drawn(j).Name)
                error('patworks:plot:LogScale', 'Parameter "%s" is not numeric.', drawn(j).Name);
            end
        end
    end
    bestPosition = positions(bestGroup, :);
    bestScore = scores(best);

    layout = "line";
    if numel(drawn) == 2
        layout = "scatter";
        if count == numel(tickValues{1}) * numel(tickValues{2})
            layout = "heatmap";
        end
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    tab = patworks.plotting.internal.colorMap('tab10');
    viridis = patworks.plotting.internal.colorMap('viridis');
    failedGrey = [0.86 0.87 0.88];
    graphics = struct('Line', [], 'ErrorBars', [], 'Cells', [], 'Failed', [], 'Points', [], ...
        'CellText', gobjects(0, 1), 'Colorbar', [], 'Best', [], 'Metrics', []);
    info = struct();
    switch layout
        case "line"
            [x, order] = sort(positions(:, 1));
            y = value(order);
            keep = isfinite(y);
            graphics.Line = plot(ax, x(keep), y(keep), '-o', 'Color', tab(1, :), ...
                'MarkerFaceColor', tab(1, :), 'MarkerEdgeColor', [1 1 1], 'MarkerSize', 6.5, ...
                'LineWidth', S.LineWidth, 'DisplayName', sc.Name);
            patworks.plotting.internal.attachDataTips(graphics.Line, {}, ...
                XLabel=drawn(1).Name, YLabel=sc.Name);
            if any(isfinite(sd))
                graphics.ErrorBars = errorbar(ax, x(keep), y(keep), sd(order(keep)), ...
                    'LineStyle', 'none', 'Color', tab(1, :), 'CapSize', 4, 'HandleVisibility', 'off');
            end
            graphics.Best = plot(ax, bestPosition(1), value(bestGroup), 'o', 'MarkerSize', 13, ...
                'MarkerEdgeColor', [0.15 0.15 0.15], 'LineWidth', 1.6, 'HandleVisibility', 'off');
            setTicks(ax, 'x', tickValues{1}, tickText{1}, ~drawn(1).IsNumeric);
            if isLog(1)
                ax.XScale = 'log';
            end
            padAxis(ax, 'x', tickValues{1}, isLog(1), ~drawn(1).IsNumeric);
            yText = sc.Label + ", " + sc.Better;
            order = order(:);
        case "heatmap"
            xEdges = cellEdges(tickValues{1}, isLog(1));
            yEdges = cellEdges(tickValues{2}, isLog(2));
            [~, ia] = ismember(positions(:, 1), tickValues{1});
            [~, ib] = ismember(positions(:, 2), tickValues{2});
            xl = xEdges(ia); xr = xEdges(ia + 1);
            yl = yEdges(ib); yu = yEdges(ib + 1);
            ok = isfinite(value);
            if any(ok)
                graphics.Cells = cellPatch(ax, xl(ok), xr(ok), yl(ok), yu(ok), value(ok), []);
            end
            if any(~ok)
                graphics.Failed = cellPatch(ax, xl(~ok), xr(~ok), yl(~ok), yu(~ok), [], failedGrey);
            end
            colormap(ax, viridis);
            finite = value(ok);
            if ~isempty(finite) && max(finite) > min(finite)
                clim(ax, [min(finite) max(finite)]);
            end
            if count <= 49
                graphics.CellText = cellLabels(ax, positions, value, ax.CLim, S);
            end
            if isLog(1)
                ax.XScale = 'log';
            end
            if isLog(2)
                ax.YScale = 'log';
            end
            xlim(ax, [xEdges(1) xEdges(end)]);
            ylim(ax, [yEdges(1) yEdges(end)]);
            setTicks(ax, 'x', tickValues{1}, tickText{1}, true);
            setTicks(ax, 'y', tickValues{2}, tickText{2}, true);
            ax.XGrid = 'off'; ax.YGrid = 'off'; ax.Layer = 'top';
            graphics.Best = ring(ax, bestPosition);
            cellScores = NaN(numel(tickValues{2}), numel(tickValues{1}));
            cellScores(sub2ind(size(cellScores), ib, ia)) = value;
            info.Grid = cellScores;
            info.GridX = tickText{1};
            info.GridY = tickText{2};
            yText = drawn(2).Name;
            order = (1:count).';
        otherwise   % scatter of an incomplete (random) design
            ok = isfinite(value);
            graphics.Points = scatter(ax, positions(ok, 1), positions(ok, 2), 70, value(ok), ...
                'filled', 'MarkerEdgeColor', [1 1 1], 'LineWidth', 0.5);
            patworks.plotting.internal.attachDataTips(graphics.Points, {sc.Name, value(ok)}, ...
                XLabel=drawn(1).Name, YLabel=drawn(2).Name);
            if any(~ok)
                graphics.Failed = scatter(ax, positions(~ok, 1), positions(~ok, 2), 70, failedGrey, ...
                    'filled', 'MarkerEdgeColor', [0.6 0.6 0.6], 'DisplayName', "Failed");
            end
            colormap(ax, viridis);
            finite = value(ok);
            if ~isempty(finite) && max(finite) > min(finite)
                clim(ax, [min(finite) max(finite)]);
            end
            for j = 1:2
                letter = 'x';
                if j == 2
                    letter = 'y';
                end
                setTicks(ax, letter, tickValues{j}, tickText{j}, ~drawn(j).IsNumeric);
                if isLog(j)
                    ax.([upper(letter) 'Scale']) = 'log';
                end
                padAxis(ax, letter, tickValues{j}, isLog(j), ~drawn(j).IsNumeric);
            end
            graphics.Best = ring(ax, bestPosition);
            yText = drawn(2).Name;
            order = (1:count).';
    end
    if layout ~= "line"
        graphics.Colorbar = colorbar(ax);
        graphics.Colorbar.Label.String = sc.Label + ", " + sc.Better;
        graphics.Colorbar.Label.Interpreter = 'none';
        graphics.Colorbar.FontSize = S.ColorbarFontSize;
    end

    % ---- texts
    bestText = strings(1, numel(drawn));
    for j = 1:numel(drawn)
        bestText(j) = drawn(j).Name + " = " + drawn(j).Text(best);
    end
    scoreText = sc.Name + " " + patworks.plot.internal.formatValue(bestScore);
    if isfinite(bestSD)
        scoreText = scoreText + " ± " + patworks.plot.internal.formatValue(bestSD) + " (fold SD)";
    end
    scoreText = scoreText + sc.UnitText;
    otherText = strings(0, 1);
    if ~isempty(summarised)
        pieces = strings(1, numel(summarised));
        for j = 1:numel(summarised)
            column = columns(allNames == summarised(j));
            pieces(j) = summarised(j) + " = " + column.Text(best);
        end
        otherText = "with " + strjoin(pieces, ", ");
        if ~chosenIsDrawn
            drawnText = patworks.plot.internal.formatValue(value(bestGroup)) + sc.UnitText;
            otherText(2, 1) = "Point drawn: best over " + strjoin(summarised, ", ") + ...
                ", " + sc.Name + " " + drawnText;
        end
    end
    if layout ~= "heatmap"
        graphics.Metrics = patworks.plot.internal.card(ax, ...
            ["Chosen: " + strjoin(bestText, ", "); scoreText; otherText]);
    end

    failed = nnz(isnan(scores));
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        pieces = strings(0, 1);
        if isfield(result, 'BestEstimator') && ~isempty(result.BestEstimator)
            modelText = patworks.plot.internal.describeModel(result.BestEstimator);
            if strlength(modelText) > 0
                pieces(end+1) = modelText;
            end
        end
        searchText = sprintf("%d candidates", height(t));
        if isfield(result, 'CandidateIndices')
            searchText = sprintf("random search, %d candidates", height(t));
        end
        if failed > 0
            searchText = searchText + sprintf(" (%d failed)", failed);
        end
        pieces(end+1) = searchText;
        if isfinite(sc.NumFolds)
            pieces(end+1) = sprintf("%d CV folds", sc.NumFolds);
        end
        if ~isempty(summarised)
            pieces(end+1) = "best over " + strjoin(summarised, ", ");
        end
        if layout == "heatmap"
            pieces(end+1) = "chosen " + strjoin(bestText, ", ") + ": " + scoreText;
            if ~chosenIsDrawn && ~isempty(summarised)
                pieces(end) = pieces(end) + " (cell: best, " + drawnText + ")";
            end
        end
        subtitleText = strjoin(pieces, "  ·  ");
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, drawn(1).Name, yText);

    % ---- Data and Info
    rows = representative(order);
    variables = cell(1, numel(drawn));
    for j = 1:numel(drawn)
        variables{j} = drawn(j).Values(rows);
    end
    fixed = numel(chosen) + (1:4);   % rename these, never the parameter names
    names = matlab.lang.makeUniqueStrings([chosen, "Score", "StdScore", "Candidate", "IsBest"], fixed);
    data = table(variables{:}, value(order), sd(order), rows, groupOf(rows) == bestGroup, ...
        'VariableNames', cellstr(names));
    bestParameters = t.Parameters{best};
    if isfield(result, 'BestParameters')
        bestParameters = result.BestParameters;
    end
    info.Layout = layout;
    info.Parameters = chosen;
    info.Summarised = summarised;
    info.LogScale = isLog;
    info.Scoring = sc.Metric;
    info.Direction = sc.Direction;
    info.BestIndex = best;
    info.ChosenIsDrawn = chosenIsDrawn;
    info.BestParameters = bestParameters;
    info.BestScore = bestScore;
    info.BestFoldSD = bestSD;
    info.NumCandidates = height(t);
    info.NumFailed = failed;
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function spread = foldSpread(t)
    % SD of the fold scores per candidate when the search stores them.
    spread = NaN(height(t), 1);
    names = t.Properties.VariableNames;
    if ismember('StdScore', names)
        spread = double(t.StdScore);
    elseif ismember('FoldScores', names)
        folds = t.FoldScores;
        for k = 1:height(t)
            if iscell(folds)
                values = double(folds{k});
            else
                values = double(folds(k, :));
            end
            if numel(values) > 1
                spread(k) = std(values, 'omitnan');
            end
        end
    end
end

function tf = wantsLog(request, name, values)
    positive = values(isfinite(values));
    possible = ~isempty(positive) && all(positive > 0);
    if isscalar(request) && request == "auto"
        tf = possible && max(positive) / min(positive) >= 100 * (1 - 1e-9);   % 30/0.3 rounds down
    elseif isscalar(request) && request == "none"
        tf = false;
    else
        tf = any(request == name);
        if tf && ~possible
            error('patworks:plot:LogScale', 'Parameter "%s" has values <= 0 and cannot use a log axis.', name);
        end
    end
end

function edges = cellEdges(values, isLog)
    % Cell boundaries half way between neighbouring grid values (geometric on log axes).
    position = reshape(double(values), 1, []);
    if isLog
        position = log10(position);
    end
    if isscalar(position)
        edges = position + [-0.5 0.5];
    else
        middle = (position(1:end-1) + position(2:end)) / 2;
        edges = [position(1) - (middle(1) - position(1)), middle, ...
            position(end) + (position(end) - middle(end))];
    end
    if isLog
        edges = 10.^edges;
    end
    edges = edges(:);
end

function handle = cellPatch(ax, xl, xr, yl, yu, values, color)
    % One patch object for all cells (fast for any grid size).
    k = numel(xl);
    vertices = [xl yl; xr yl; xr yu; xl yu];
    order = reshape(1:4*k, k, 4);
    if isempty(color)
        handle = patch(ax, 'Faces', order, 'Vertices', vertices, 'FaceVertexCData', values(:), ...
            'FaceColor', 'flat', 'EdgeColor', [1 1 1], 'LineWidth', 0.8, 'HandleVisibility', 'off');
    else
        handle = patch(ax, 'Faces', order, 'Vertices', vertices, 'FaceColor', color, ...
            'EdgeColor', [1 1 1], 'LineWidth', 0.8, 'HandleVisibility', 'off');
    end
end

function handles = cellLabels(ax, positions, value, limits, S)
    % The score printed at each cell centre; dark text on the light end of viridis.
    span = max(limits(2) - limits(1), eps);
    handles = gobjects(numel(value), 1);
    for k = 1:numel(value)
        if ~isfinite(value(k))
            text(ax, positions(k, 1), positions(k, 2), "failed", 'HorizontalAlignment', 'center', ...
                'FontSize', S.AnnotationFontSize - 1, 'Color', [0.4 0.4 0.4]);
            continue
        end
        color = [1 1 1];
        if (value(k) - limits(1)) / span > 0.6
            color = [0.15 0.15 0.15];
        end
        handles(k) = text(ax, positions(k, 1), positions(k, 2), patworks.plot.internal.formatValue(value(k)), ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
            'FontSize', S.AnnotationFontSize - 1, 'FontName', S.FontName, 'Color', color);
    end
    handles = handles(isgraphics(handles));
end

function handles = ring(ax, position)
    % White ring with a dark outline: visible on both ends of viridis.
    handles = [ ...
        plot(ax, position(1), position(2), 'o', 'MarkerSize', 17, 'MarkerEdgeColor', [1 1 1], ...
            'LineWidth', 3, 'HandleVisibility', 'off'); ...
        plot(ax, position(1), position(2), 'o', 'MarkerSize', 17, ...
            'MarkerEdgeColor', [0.12 0.12 0.12], 'LineWidth', 1.2, 'HandleVisibility', 'off')];
end

function setTicks(ax, letter, values, labels, always)
    if always || numel(values) <= 12
        if letter == 'x'
            xticks(ax, values);
            xticklabels(ax, labels);
        else
            yticks(ax, values);
            yticklabels(ax, labels);
        end
        ax.TickLabelInterpreter = 'none';
    end
end

function padAxis(ax, letter, values, isLog, isCategory)
    % Half a step (or a quarter decade) of room around the drawn values.
    low = min(values); high = max(values);
    if isCategory
        limits = [low - 0.5, high + 0.5];
    elseif isLog
        limits = [low / 10^0.25, high * 10^0.25];
    elseif high > low
        pad = 0.06 * (high - low);
        limits = [low - pad, high + pad];
    else
        limits = low + [-0.5 0.5];
    end
    if letter == 'x'
        xlim(ax, limits);
    else
        ylim(ax, limits);
    end
end
