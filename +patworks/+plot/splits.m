function h = splits(plan, data, options)
    %splits - Plot which samples are in which cross-validation split
    %   H = patworks.plot.splits(S,D) answers "which samples (or batches)
    %   are in which CV fold?". S is the split array from
    %   patworks.modelSelection.makeSplits (TrainIndices, TestIndices and
    %   optionally GapIndices, Repeat, Fold), or a result that stores it
    %   (a crossValidate or nestedValidate result). D is the
    %   SpectralData the rows refer to, or the number of samples.
    %
    %   The plot is a grid with one row per split and one column per
    %   sample: training blue, test orange, unused light grey (gap purple
    %   for time plans). With more than 350 samples a screen may have too
    %   few pixels for each column; when samples then change role within
    %   fewer columns than the screen can show, the subtitle asks to zoom in.
    %
    %   Options:
    %       GroupBy - a Samples column (e.g. "Batch"): samples are ordered
    %                 by group, groups are separated and labelled, and
    %                 H.Info.SharedGroups counts groups that appear in both
    %                 training and test of a split (leakage check)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per drawn column (Position, RowNumber, SampleID,
    %   [Group], TestCount and Roles, the 0/1/2/3 codes per split).
    %   H.Info.RoleCodes is the drawn split-by-sample grid.
    %
    %   Example:
    %       d = patworks.datasets.load("glucose");
    %       [~, ~, batch] = unique(d.Samples.Batch);
    %       s = patworks.modelSelection.makeSplits(d.NumSamples, Method="group", ...
    %           Groups=batch, NumFolds=5);
    %       patworks.plot.splits(s, d, GroupBy="Batch");
    %
    %   See also patworks.modelSelection.makeSplits, patworks.modelSelection.crossValidate
    arguments
        plan struct
        data = []
        options.GroupBy (1,1) string = missing
        options.Title (1,1) string = "Cross-validation splits"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    list = readPlan(plan);
    [n, d] = sampleCount(data, plan, list);
    [list, coverage] = patworks.modelSelection.internal.validateSplits(list, n);
    K = numel(list);
    hasGap = isfield(list, 'GapIndices');

    roles = zeros(K, n);
    for k = 1:K
        roles(k, list(k).TrainIndices) = 1;
        roles(k, list(k).TestIndices) = 2;
        if hasGap
            roles(k, list(k).GapIndices) = 3;
        end
    end

    ids = (1:n).';
    if ~isempty(d)
        ids = d.SampleID;
    end
    order = (1:n).';
    groups = strings(0, 1);
    groupCode = [];
    if ~ismissing(options.GroupBy)
        if isempty(d) || ~ismember(options.GroupBy, d.Samples.Properties.VariableNames)
            error('patworks:plot:GroupBy', ...
                'GroupBy must name a Samples column of the SpectralData D.');
        end
        values = string(d.Samples.(options.GroupBy));
        [groups, ~, groupCode] = unique(values);
        [~, order] = sortrows([groupCode, (1:n).']);
    end
    grid = roles(:, order);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    tab = patworks.plotting.internal.colorMap('tab10');
    colors = [0.91 0.92 0.93; ...
        patworks.plot.internal.roleStyle("calibration", 1); ...
        patworks.plot.internal.roleStyle("test", 1); ...
        tab(5, :)];
    roleNames = ["Unused", "Training", "Test", "Gap"];
    graphics = struct();
    graphics.Image = image(ax, 'XData', [1 n], 'YData', [1 K], 'CData', grid, ...
        'CDataMapping', 'scaled');
    colormap(ax, colors);
    clim(ax, [-0.5 3.5]);
    ax.YDir = 'reverse';
    xlim(ax, [0.5 n + 0.5]);
    ylim(ax, [0.5 K + 0.5]);
    ax.Layer = 'top';
    ax.XGrid = 'off';
    ax.YGrid = 'off';

    hasRepeats = all(isfield(list, {'Repeat', 'Fold'}));
    ticks = unique(round(linspace(1, K, min(K, 12))));
    yticks(ax, ticks);
    yText = "Split";
    if hasRepeats
        yticklabels(ax, "R" + string([list(ticks).Repeat]) + " / F" + string([list(ticks).Fold]));
        yText = "Repeat / fold";
    end

    graphics.Separators = gobjects(0, 1);
    xText = "Sample (row order)";
    sharedGroups = [];
    if ~isempty(groupCode)
        sortedCode = groupCode(order);
        edges = find(diff(sortedCode) ~= 0) + 0.5;
        for k = 1:numel(edges)
            graphics.Separators(end+1, 1) = xline(ax, edges(k), '-', 'Color', [1 1 1], ...
                'LineWidth', 1.5, 'HandleVisibility', 'off');
        end
        if numel(groups) <= 30
            centres = accumarray(sortedCode, (1:n).', [], @mean);
            xticks(ax, centres);
            xticklabels(ax, groups);
            ax.TickLabelInterpreter = 'none';
        end
        xText = "Sample, grouped by " + options.GroupBy;
        sharedGroups = zeros(K, 1);
        for k = 1:K
            sharedGroups(k) = numel(intersect(groupCode(list(k).TrainIndices), ...
                groupCode(list(k).TestIndices)));
        end
    end

    present = [any(grid(:) == 0), true, true, hasGap && any(grid(:) == 3)];
    graphics.Keys = gobjects(0, 1);
    for code = find(present)
        graphics.Keys(end+1, 1) = plot(ax, NaN, NaN, 's', 'MarkerSize', 9, ...
            'MarkerEdgeColor', [0.35 0.37 0.38], 'MarkerFaceColor', colors(code, :), ...
            'LineStyle', 'none', 'DisplayName', roleNames(code));
    end
    graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
        graphics.Keys, cellstr(roleNames(present)), 'Location', 'northoutside', ...
        'Orientation', 'horizontal');
    if isgraphics(graphics.Legend)
        graphics.Legend.Box = 'off';
    end

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = sprintf("%d splits", K);
        if ~isempty(groupCode)
            subtitleText = subtitleText + sprintf("  ·  %d %s groups", numel(groups), options.GroupBy);
        end
        if hasNarrowRuns(grid)
            subtitleText = subtitleText + "  ·  narrow columns: zoom in to see each sample";
        end
        if ~isempty(d)
            subtitleText = subtitleText + "  ·  " + patworks.plot.internal.describeData(d);
        else
            subtitleText = subtitleText + sprintf("  ·  n = %d", n);
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, yText);

    data = table((1:n).', order, ids(order), coverage(order), grid.', ...
        'VariableNames', {'Position', 'RowNumber', 'SampleID', 'TestCount', 'Roles'});
    if ~isempty(groupCode)
        data.Group = groups(groupCode(order));
        data = movevars(data, 'Group', 'After', 'SampleID');
    end
    summary = table((1:K).', sum(roles == 1, 2), sum(roles == 2, 2), sum(roles == 0, 2), ...
        'VariableNames', {'Split', 'TrainCount', 'TestCount', 'UnusedCount'});
    if ~isempty(sharedGroups)
        summary.SharedGroups = sharedGroups;
    end
    info = struct('NumSplits', K, 'NumSamples', n, 'RoleNames', roleNames, ...
        'RoleCodes', grid, 'Order', order, 'TestCounts', coverage, ...
        'SplitSummary', summary, 'SharedGroups', sharedGroups);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function narrow = hasNarrowRuns(grid)
    % True when a row of GRID changes role within fewer columns than a screen
    % shows: narrower than one of 350 parts of the width (as in cvSchemes).
    % MATLAB then draws only some of the columns, and folds that alternate
    % can show a pattern that is not the design.
    [K, n] = size(grid);
    narrow = false;
    if n <= 350
        return
    end
    for k = 1:K
        lengths = diff([0, find(diff(grid(k, :)) ~= 0), n]);
        narrow = narrow || min(lengths) < n / 350;
    end
end

function list = readPlan(plan)
    if isscalar(plan) && isfield(plan, 'TestCounts')
        % A crossValidate / nestedValidate result.
        if isfield(plan, 'OuterSplits') && ~isempty(plan.OuterSplits)
            list = plan.OuterSplits;
        elseif isfield(plan, 'Splits') && ~isempty(plan.Splits)
            list = plan.Splits;
        else
            list = patworks.modelSelection.internal.legacyValidationSplits( ...
                plan, numel(plan.TestCounts));
        end
        if isempty(list)
            error('patworks:plot:Splits', ['This result does not store its split membership; ' ...
                'pass the split array from makeSplits instead.']);
        end
    elseif all(isfield(plan, {'TrainIndices', 'TestIndices'}))
        list = plan;
    else
        error('patworks:plot:Splits', ['Supply a split array from makeSplits (TrainIndices, ' ...
            'TestIndices) or a crossValidate result.']);
    end
    if ~isstruct(list)
        error('patworks:plot:Splits', 'The stored splits must be a structure array.');
    end
end

function [n, d] = sampleCount(data, plan, list)
    d = [];
    if isa(data, 'patworks.SpectralData')
        d = data;
        n = d.NumSamples;
    elseif isnumeric(data) && isscalar(data)
        n = double(data);
    elseif isempty(data)
        if isscalar(plan) && isfield(plan, 'TestCounts') && ~isempty(plan.TestCounts)
            n = numel(plan.TestCounts);
        else
            n = 0;
            for k = 1:numel(list)
                n = max([n; indexMax(list(k).TrainIndices); indexMax(list(k).TestIndices)]);
            end
        end
    else
        error('patworks:plot:Data', ...
            'Supply the SpectralData the splits refer to, or the number of samples.');
    end
end

function m = indexMax(index)
    if islogical(index)
        m = numel(index);
    elseif isempty(index)
        m = 0;
    else
        m = max(double(index(:)));
    end
end
