function h = searchPath(result, options)
    %searchPath - Draw how a model-selection search arrived at its recipe
    %   H = patworks.plot.searchPath(RESULT) answers "which choices led to
    %   the chosen model, and how close were the alternatives?". Each stage
    %   of the search is a column and each option of that stage a node,
    %   labelled with its step name ("SG 15 · d1 · poly 2", "none", "5 LV").
    %   A node's colour is the best cross-validated score reached by any
    %   model that used that option (viridis, colorbar in score units). The
    %   chosen model's path is a thick dark line through its nodes; faint
    %   lines show the TopK next-best models. Use it after a search to see
    %   which stages mattered: a column whose nodes share one colour hardly
    %   changed the result.
    %
    %   RESULT may be:
    %       - patworks.modelSelection.screenPLS: one column per stage (named
    %         and labelled as in RESULT.Models), then the number of LVs;
    %         scores are RMSECV
    %       - plsPathSearch / plsdaPathSearch: preprocessing candidates,
    %         then the number of LVs
    %       - gridSearch / randomSearch: one column per varying parameter
    %         (the component count last)
    %   Columns with more than MaxNodes options show the best ones (always
    %   including the chosen option) and collapse the rest into "+N more".
    %
    %   Options:
    %       TopK     - number of next-best models drawn as faint lines
    %                  (default 10; 0 for none)
    %       Chosen   - the model to trace: a ModelID of a screenPLS result
    %                  or a Results row of other searches (default: the
    %                  search's choice, BestModelID or BestIndex)
    %       MaxNodes - most nodes per column (default 12)
    %       Units    - response units for the score label, e.g. "mg"
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per node (Stage, StageName, Option, OptionIndex,
    %   BestScore, NumModels, OnChosenPath, Collapsed = number of options
    %   merged into a "+N more" node). H.Info holds NumStages, StageNames,
    %   ChosenRow, ChosenPath (option index per stage), ChosenScore,
    %   ScoreName, Direction, NumModels, NumPaths and Kind.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       windows = struct('Window', {7, 11, 15});
    %       factory = @(c) patworks.Pipeline({patworks.preprocessing.SavGol( ...
    %           Window=c.Window, PolyOrder=2, Derivative=1)});
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       search = patworks.modelSelection.plsPathSearch(factory, windows, 1:6, ...
    %           cal.X, cal.Y, Splits=s);
    %       h = patworks.plot.searchPath(search, Units=cal.ResponseUnits(1));
    %       h.Data(h.Data.OnChosenPath, :)
    %
    %   See also patworks.plot.pipeline, patworks.plot.screening,
    %       patworks.plot.candidates, patworks.modelSelection.screenPLS
    arguments
        result (1,1) struct
        options.TopK (1,1) double {mustBeInteger, mustBeNonnegative} = 10
        options.Chosen double {mustBeScalarOrEmpty} = []
        options.MaxNodes (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.MaxNodes, 2)} = 12
        options.Units (1,1) string = ""
        options.Title (1,1) string = "How the recipe was chosen"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    trail = readSearch(result, options.Units, options.Chosen);
    numStages = numel(trail.StageNames);
    numModels = size(trail.Choices, 1);
    signed = trail.Scores;
    if trail.Direction == "maximize"
        signed = -signed;
    end
    signed(~isfinite(signed)) = Inf;

    % ---- best score and model count per option, then the shown nodes
    nodes = struct('Stage', {}, 'Option', {}, 'Members', {}, 'Best', {}, 'Count', {}, 'Collapsed', {});
    nodeOf = cell(1, numStages);   % per stage: option index -> node index
    for s = 1:numStages
        numOptions = numel(trail.Options{s});
        choice = trail.Choices(:, s);
        valid = choice >= 1 & choice <= numOptions;
        best = accumarray(choice(valid), signed(valid), [numOptions 1], @min, Inf);
        count = accumarray(choice(valid), 1, [numOptions 1]);
        shown = (1:numOptions).';
        collapsed = zeros(0, 1);
        if numOptions > options.MaxNodes
            [~, order] = sortrows([best, (1:numOptions).'], [1 2]);
            keep = order(1:options.MaxNodes - 1);
            chosenOption = trail.Choices(trail.ChosenRow, s);
            if ~ismember(chosenOption, keep)
                keep(end) = chosenOption;
            end
            shown = sort(keep);
            collapsed = setdiff((1:numOptions).', shown);
        end
        map = zeros(numOptions, 1);
        for j = 1:numel(shown)
            map(shown(j)) = numel(nodes) + 1;
            nodes(end+1) = struct('Stage', s, 'Option', trail.Options{s}(shown(j)), ... %#ok<AGROW>
                'Members', shown(j), 'Best', best(shown(j)), 'Count', count(shown(j)), 'Collapsed', 0);
        end
        if ~isempty(collapsed)
            map(collapsed) = numel(nodes) + 1;
            nodes(end+1) = struct('Stage', s, 'Option', "+" + numel(collapsed) + " more", ... %#ok<AGROW>
                'Members', collapsed.', 'Best', min(best(collapsed)), 'Count', sum(count(collapsed)), ...
                'Collapsed', numel(collapsed));
        end
        nodeOf{s} = map;
    end
    numNodes = numel(nodes);
    nodeStage = [nodes.Stage].';
    nodeBest = [nodes.Best].';
    nodeBest(~isfinite(nodeBest)) = NaN;
    if trail.Direction == "maximize"
        nodeBest = -nodeBest;
    end

    % ---- node positions: one column per stage, centred vertically
    perStage = accumarray(nodeStage, 1, [numStages 1]);
    tallest = max(perStage);
    spacing = 0.80 / max(tallest - 1, 1);
    nodeX = nodeStage;
    nodeY = zeros(numNodes, 1);
    for s = 1:numStages
        members = find(nodeStage == s);
        offset = (tallest - numel(members)) * spacing / 2;
        nodeY(members) = 0.90 - offset - (0:numel(members) - 1).' * spacing;
        if tallest == 1
            nodeY(members) = 0.5;
        end
    end

    % ---- model paths as node indices
    pathNodes = zeros(numModels, numStages);
    for s = 1:numStages
        choice = trail.Choices(:, s);
        valid = choice >= 1 & choice <= numel(nodeOf{s});
        pathNodes(valid, s) = nodeOf{s}(choice(valid));
    end
    chosenNodes = pathNodes(trail.ChosenRow, :);
    onChosen = false(numNodes, 1);
    onChosen(chosenNodes(chosenNodes > 0)) = true;
    others = otherPaths(pathNodes, signed, trail.ChosenRow, options.TopK);

    % ---- figure
    S = patworks.plotting.Style;
    if isempty(options.Parent)
        figWidth = min(18, max(8.6, 2.3 * numStages + 2.8));
        figHeight = min(14, max(5.0, 0.42 * tallest + 2.2));
        [fig, ax] = patworks.plotting.setupFigure(FigSize=[figWidth figHeight], ...
            Visible=options.Visible, Mode="default");
        owns = true;
    else
        [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    end
    hold(ax, 'on');
    xlim(ax, [0.7, numStages + 0.95]);
    ylim(ax, [-0.14, 1.09]);
    ax.XAxis.Visible = 'off';
    ax.YAxis.Visible = 'off';
    ax.XGrid = 'off';
    ax.YGrid = 'off';
    ax.Box = 'off';
    ax.Color = 'none';
    try
        disableDefaultInteractivity(ax);
    catch
    end

    graphics = struct('Others', [], 'Chosen', [], 'Nodes', [], 'Missing', [], 'Rings', [], ...
        'Labels', gobjects(numNodes, 1), 'Headers', gobjects(numStages, 1), 'Colorbar', [], ...
        'Note', []);
    if ~isempty(others)
        [x, y] = polylines(others, nodeX, nodeY);
        graphics.Others = plot(ax, x, y, '-', 'Color', [0.30 0.35 0.45 0.25], 'LineWidth', 1.2, ...
            'HandleVisibility', 'off');
    end
    if all(chosenNodes > 0)
        graphics.Chosen = plot(ax, nodeX(chosenNodes), nodeY(chosenNodes), '-', ...
            'Color', [0.10 0.10 0.12], 'LineWidth', 3.2, 'HandleVisibility', 'off');
    end
    scored = isfinite(nodeBest);
    palette = patworks.plotting.internal.colorMap('viridis');
    colormap(ax, palette);
    if any(scored)
        graphics.Nodes = scatter(ax, nodeX(scored), nodeY(scored), 120, nodeBest(scored), 'filled', ...
            'MarkerEdgeColor', [0.30 0.30 0.32], 'LineWidth', 0.8, 'HandleVisibility', 'off');
        low = min(nodeBest(scored)); high = max(nodeBest(scored));
        if high > low
            clim(ax, [low high]);
        end
    end
    if any(~scored)
        graphics.Missing = scatter(ax, nodeX(~scored), nodeY(~scored), 120, [0.80 0.80 0.82], 'filled', ...
            'MarkerEdgeColor', [0.55 0.55 0.58], 'LineWidth', 0.8, 'HandleVisibility', 'off');
    end
    if any(onChosen)
        graphics.Rings = scatter(ax, nodeX(onChosen), nodeY(onChosen), 260, [0.10 0.10 0.12], 'o', ...
            'LineWidth', 1.6, 'HandleVisibility', 'off');
    end
    labelFont = 9;
    if tallest > 9
        labelFont = 8;
    end
    for n = 1:numNodes
        weight = 'normal';
        if onChosen(n)
            weight = 'bold';
        end
        color = [0.20 0.20 0.22];
        if nodes(n).Collapsed > 0
            color = [0.45 0.45 0.48];
        end
        if nodeStage(n) < numStages
            % Above the node: the lines to the next stage start at its right.
            place = {nodeX(n), nodeY(n) + min(0.035, 0.3 * spacing), nodes(n).Option, ...
                'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom'};
            if tallest <= 9
                place = [place, {'BackgroundColor', [1 1 1], 'Margin', 1}]; %#ok<AGROW>
            end
        else
            place = {nodeX(n) + 0.07, nodeY(n), nodes(n).Option, ...
                'HorizontalAlignment', 'left', 'VerticalAlignment', 'middle'};
        end
        graphics.Labels(n) = text(ax, place{:}, 'FontName', S.FontName, ...
            'FontSize', labelFont, 'FontWeight', weight, 'Color', color, 'Interpreter', 'none');
    end
    for s = 1:numStages
        graphics.Headers(s) = text(ax, s, 1.02, trail.StageNames(s), 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'bottom', 'FontName', S.FontName, 'FontSize', 10, ...
            'FontWeight', 'bold', 'Color', [0.25 0.25 0.28], 'Interpreter', 'none');
    end
    if any(scored)
        graphics.Colorbar = colorbar(ax);
        graphics.Colorbar.Label.String = "Best " + trail.ScoreLabel + ", " + trail.Better;
        graphics.Colorbar.Label.Interpreter = 'none';
        graphics.Colorbar.FontSize = S.ColorbarFontSize;
    end

    chosenScore = trail.Scores(trail.ChosenRow);
    scoreText = trail.ScoreName + " " + patworks.plot.internal.formatValue(chosenScore);
    if strlength(trail.Units) > 0
        scoreText = scoreText + " " + trail.Units;
    end
    note = "Chosen (thick line): " + scoreText;
    if ~isempty(others)
        note(2, 1) = "Faint lines: the next " + size(others, 1) + " best models";
    end
    if any([nodes.Collapsed] > 0)
        note(end+1, 1) = """+N more"" merges the remaining options of a column";
    end
    graphics.Note = text(ax, 0.75, -0.04, note, 'HorizontalAlignment', 'left', ...
        'VerticalAlignment', 'top', 'FontName', S.FontName, 'FontSize', S.AnnotationFontSize, ...
        'Color', [0.30 0.30 0.32], 'Interpreter', 'none', 'Tag', 'PATworksMetricsBox');

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = trail.Kind + "  ·  " + numModels + " models";
        failed = nnz(~isfinite(trail.Scores));
        if failed > 0
            subtitleText = subtitleText + "  ·  " + failed + " failed";
        end
        subtitleText = subtitleText + "  ·  node colour = best " + trail.ScoreName + " with that option";
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText);
    ax.Title.Visible = 'on';
    ax.Subtitle.Visible = 'on';

    optionIndex = NaN(numNodes, 1);
    for n = 1:numNodes
        if nodes(n).Collapsed == 0
            optionIndex(n) = nodes(n).Members;
        end
    end
    % Every column as numNodes-by-1, whatever the orientation of the stage
    % names (row or column) and of the node fields.
    column = @(v) reshape(v, [], 1);
    data = table(column(nodeStage), column(trail.StageNames(nodeStage)), column([nodes.Option]), ...
        column(optionIndex), column(nodeBest), column([nodes.Count]), column(onChosen), ...
        column([nodes.Collapsed]), ...
        'VariableNames', {'Stage', 'StageName', 'Option', 'OptionIndex', 'BestScore', 'NumModels', ...
        'OnChosenPath', 'Collapsed'});
    info = struct('NumStages', numStages, 'StageNames', trail.StageNames, 'ChosenRow', trail.ChosenRow, ...
        'ChosenPath', trail.Choices(trail.ChosenRow, :), 'ChosenScore', chosenScore, ...
        'ScoreName', trail.ScoreName, 'Direction', trail.Direction, 'NumModels', numModels, ...
        'NumPaths', size(others, 1), 'Kind', trail.Kind);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

% ======================================================================
function trail = readSearch(result, units, chosen)
    % Stages, option labels, per-model choices and scores of any search.
    trail = struct('Kind', "", 'StageNames', strings(1, 0), 'Options', {{}}, 'Choices', [], ...
        'Scores', [], 'ChosenRow', 1, 'Direction', "minimize", 'ScoreName', "RMSECV", ...
        'ScoreLabel', "RMSECV", 'Better', "lower is better", 'Units', units);
    if all(isfield(result, {'Models', 'ChoiceMatrix', 'StageCells'})) && istable(result.Models)
        trail = readScreen(result, trail, chosen);
    elseif isfield(result, 'Results') && istable(result.Results) && ...
            all(ismember({'PreprocessingCandidate', 'NumComponents', 'Parameters'}, ...
            result.Results.Properties.VariableNames))
        trail = readComponentPath(result, trail, chosen);
    elseif isfield(result, 'Results') && istable(result.Results) && ...
            ismember('Parameters', result.Results.Properties.VariableNames)
        trail = readGrid(result, trail, chosen);
    else
        error('patworks:plot:SearchResult', ['Supply a screenPLS, plsPathSearch, ' ...
            'plsdaPathSearch, gridSearch or randomSearch result.']);
    end
end

function trail = readScreen(result, trail, chosen)
    models = result.Models;
    if ~all(ismember({'ModelID', 'PipelineID', 'NumComponents', 'RMSECV'}, models.Properties.VariableNames))
        error('patworks:plot:SearchResult', 'The screenPLS result has no Models table.');
    end
    stageCells = result.StageCells;
    numStages = numel(stageCells);
    axisValues = [];
    axisUnits = "";
    if isfield(result, 'Metadata') && isstruct(result.Metadata)
        if isfield(result.Metadata, 'XAxis') && isnumeric(result.Metadata.XAxis)
            axisValues = double(reshape(result.Metadata.XAxis, 1, []));
        end
        if isfield(result.Metadata, 'XAxisUnits')
            axisUnits = string(result.Metadata.XAxisUnits);
        end
    end
    optionLabels = cell(1, numStages + 1);
    hasLabels = isfield(result, 'StageLabels') && iscell(result.StageLabels) && ...
        numel(result.StageLabels) == numStages;
    for s = 1:numStages
        choices = stageCells{s};
        if hasLabels && numel(result.StageLabels{s}) == numel(choices)
            % The labels of the screen's Models table, so the plot and the
            % table name the options alike.
            labels = reshape(string(result.StageLabels{s}), 1, []);
        else
            labels = strings(1, numel(choices));
            for j = 1:numel(choices)
                labels(j) = patworks.plot.internal.stepName(choices{j}, Detail=true, ...
                    Axis=axisValues, Units=axisUnits);
            end
        end
        optionLabels{s} = uniqueLabels(labels);
    end
    components = unique(double(models.NumComponents)).';
    optionLabels{end} = components + " LV";
    [~, lv] = ismember(double(models.NumComponents), components);
    trail.Kind = "screenPLS";
    stageNames = "Stage " + (1:numStages);
    if isfield(result, 'StageNames') && numel(result.StageNames) == numStages
        stageNames = reshape(string(result.StageNames), 1, []);
    end
    trail.StageNames = [stageNames, "Latent variables"];
    trail.Options = optionLabels;
    trail.Choices = [result.ChoiceMatrix(models.PipelineID, :), lv];
    scoreName = "RMSECV";
    if isfield(result, 'ScoreColumn') && ismember(string(result.ScoreColumn), ...
            string(models.Properties.VariableNames))
        scoreName = string(result.ScoreColumn);
    end
    scores = double(models.(scoreName));
    scores(~isfinite(scores)) = NaN;
    if ismember('Status', models.Properties.VariableNames)
        scores(string(models.Status) ~= "passed") = NaN;
    end
    trail.Scores = scores;
    if isempty(chosen)
        if ~isfield(result, 'BestModelID')
            error('patworks:plot:Chosen', 'The result has no BestModelID; name the model with Chosen=.');
        end
        chosen = result.BestModelID;
    end
    row = find(models.ModelID == chosen(1), 1);
    if isempty(row)
        error('patworks:plot:Chosen', 'Model %g is not in the screening table.', chosen(1));
    end
    trail.ChosenRow = row;
    trail.ScoreLabel = "RMSECV";
    if scoreName ~= "RMSECV"
        trail.Kind = "screenPLSDA";
        trail.ScoreName = "Balanced error";
        trail.ScoreLabel = "CV balanced error rate";
    elseif strlength(trail.Units) > 0
        trail.ScoreLabel = "RMSECV (" + trail.Units + ")";
    end
end

function trail = readComponentPath(result, trail, chosen)
    sc = patworks.plot.internal.dScoring(result, trail.Units);
    t = result.Results;
    candidate = double(t.PreprocessingCandidate);
    [ids, first] = unique(candidate, 'stable');
    [ids, order] = sort(ids);
    first = first(order);
    recipes = cell(numel(ids), 1);
    for k = 1:numel(ids)
        parameters = t.Parameters{first(k)};
        recipe = parameters;
        if isstruct(parameters) && isscalar(parameters) && isfield(parameters, 'Preprocessing')
            recipe = parameters.Preprocessing;
        end
        if ~isstruct(recipe) || ~isscalar(recipe)
            recipe = struct('Preprocessing', {recipe});
        end
        recipes{k} = recipe;
    end
    [~, candidateIndex] = ismember(candidate, ids);
    components = unique(double(t.NumComponents)).';
    [~, lv] = ismember(double(t.NumComponents), components);
    trail.Kind = "Component path search";
    trail.StageNames = ["Preprocessing", "Latent variables"];
    trail.Options = {uniqueLabels(recipeLabels(recipes)), components + " LV"};
    trail.Choices = [candidateIndex, lv];
    trail = applyScoring(trail, sc);
    trail.ChosenRow = chosenRow(result, chosen, height(t));
end

function trail = readGrid(result, trail, chosen)
    sc = patworks.plot.internal.dScoring(result, trail.Units);
    t = result.Results;
    columns = patworks.plot.internal.dParameters(t.Parameters);
    stages = columns([columns.Varying]);
    if isempty(stages)
        stages = columns;
    end
    names = [stages.Name];
    isCount = patworks.plot.internal.isComponentCount(names);
    stages = [stages(~isCount); stages(isCount)];
    numStages = numel(stages);
    choices = zeros(height(t), numStages);
    optionLabels = cell(1, numStages);
    stageNames = strings(1, numStages);
    for s = 1:numStages
        column = stages(s);
        if column.IsNumeric
            [values, firstRow] = unique(column.Values);
            labels = column.Text(firstRow).';
            [~, choices(:, s)] = ismember(column.Values, values);
        else
            [labels, ~, choices(:, s)] = unique(column.Text, 'stable');
            labels = labels.';
        end
        optionLabels{s} = uniqueLabels(labels);
        stageNames(s) = column.Name;
        if patworks.plot.internal.isComponentCount(column.Name) && column.IsNumeric
            optionLabels{s} = values.' + " LV";
            stageNames(s) = "Latent variables";
        end
    end
    if isempty(stages)
        choices = (1:height(t)).';
        optionLabels = {"Candidate " + (1:height(t))};
        stageNames = "Candidate";
    end
    trail.Kind = "Grid search";
    if isfield(result, 'CandidateIndices')
        trail.Kind = "Random search";
    end
    trail.StageNames = stageNames;
    trail.Options = optionLabels;
    trail.Choices = choices;
    trail = applyScoring(trail, sc);
    trail.ChosenRow = chosenRow(result, chosen, height(t));
end

function trail = applyScoring(trail, sc)
    trail.Scores = sc.Scores;
    trail.Direction = sc.Direction;
    trail.ScoreName = sc.Name;
    trail.ScoreLabel = sc.Label;
    trail.Better = sc.Better;
    if ~any(lower(sc.Metric) == ["rmse", "mae", "sep", "syx"])
        trail.Units = "";
    end
end

function row = chosenRow(result, chosen, count)
    row = result.BestIndex;
    if ~isempty(chosen)
        row = chosen(1);
    end
    if ~(row >= 1 && row <= count && row == round(row))
        error('patworks:plot:Chosen', 'Chosen must be a row of the search Results (1..%d).', count);
    end
end

function labels = recipeLabels(recipes)
    % "Name" when the recipes have one, else the settings that vary.
    columns = patworks.plot.internal.dParameters(recipes);
    labels = strings(1, numel(recipes));
    names = [columns.Name];
    if any(names == "Name")
        labels = columns(names == "Name").Text.';
        return
    end
    varying = columns([columns.Varying]);
    if isempty(varying)
        varying = columns;
    end
    for k = 1:numel(recipes)
        if isscalar(varying) && varying.Name == "Preprocessing"
            labels(k) = varying.Text(k);   % a step or pipeline object: its name
        else
            pieces = strings(1, numel(varying));
            for j = 1:numel(varying)
                pieces(j) = varying(j).Name + " " + varying(j).Text(k);
            end
            labels(k) = strjoin(pieces, ", ");
        end
    end
end

function labels = uniqueLabels(labels)
    % Repeated labels get " (2)", " (3)", ... so every node is distinct.
    labels = reshape(string(labels), 1, []);
    for k = 2:numel(labels)
        if any(labels(1:k-1) == labels(k))
            labels(k) = labels(k) + " (" + k + ")";
        end
    end
end

function others = otherPaths(pathNodes, signed, chosenRow, topK)
    % Node paths of the TopK best other models with distinct paths.
    others = zeros(0, size(pathNodes, 2));
    if topK == 0
        return
    end
    finite = find(isfinite(signed));
    [~, order] = sort(signed(finite));
    ranked = finite(order);
    ranked = ranked(ranked ~= chosenRow);
    chosenPath = pathNodes(chosenRow, :);
    for r = reshape(ranked, 1, [])
        candidate = pathNodes(r, :);
        if any(candidate == 0) || isequal(candidate, chosenPath) || ...
                (~isempty(others) && any(all(others == candidate, 2)))
            continue
        end
        others(end+1, :) = candidate; %#ok<AGROW>
        if size(others, 1) >= topK
            break
        end
    end
end

function [x, y] = polylines(paths, nodeX, nodeY)
    % One NaN-separated polyline per path, for a single plot call.
    [count, numStages] = size(paths);
    x = NaN(1, count * (numStages + 1));
    y = x;
    for k = 1:count
        span = (k - 1) * (numStages + 1) + (1:numStages);
        x(span) = nodeX(paths(k, :));
        y(span) = nodeY(paths(k, :));
    end
end
