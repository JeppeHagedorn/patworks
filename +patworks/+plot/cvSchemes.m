function h = cvSchemes(data, schemes, options)
    %cvSchemes - Compare cross-validation designs side by side
    %   H = patworks.plot.cvSchemes(D,SCHEMES) answers "which samples does
    %   each design test together, and does any design split a group?".
    %   There is one row per scheme and one column per sample; a cell's
    %   colour is the fold (split) in which the sample is tested, and
    %   samples a scheme never tests are light grey. There are nine fold
    %   colours: with more folds they repeat, the subtitle says so and the
    %   legend does not list the folds. D is the SpectralData the rows refer to, or the
    %   number of samples. patworks.plot.splits shows one design in detail
    %   (training, test and gap per split).
    %
    %   With more than 350 samples a screen has too few pixels for one
    %   column per sample. Each scheme then gets one thin lane per fold,
    %   fold 1 at the top, and each column stands for a few samples (the
    %   subtitle says how many): a lane has colour where the fold tests at
    %   least one of them. Whole blocks give steps; folds that alternate
    %   from sample to sample show in every lane. With too many folds for lanes
    %   (more than 20 per scheme or 120 in all) the grid keeps one column
    %   per sample and the subtitle asks to zoom in.
    %
    %   SCHEMES may be:
    %       - a scalar struct whose fields are split arrays from
    %         patworks.modelSelection.makeSplits (field names label rows),
    %       - a cell array of split arrays (label them with Names),
    %       - one split array,
    %       - a string array of makeSplits methods, e.g. ["venetian"
    %         "contiguous" "random" "group"], generated here with the
    %         common NumFolds and Seed; "group" and "group-time" use Groups
    %         (or the GroupBy column) and "stratified" uses Labels.
    %   A sample tested in several splits (repeats) shows the first one.
    %
    %   Options:
    %       GroupBy  - a Samples column of D (e.g. "Batch"): samples are
    %                  ordered by group, groups separated by lines (white;
    %                  grey between fold lanes), and each row label counts
    %                  the groups that appear in both training and test of
    %                  a split (leakage)
    %       Names    - row labels (default field names or methods)
    %       NumFolds - folds for generated schemes (default 5)
    %       Seed     - seed for generated schemes (default 2300)
    %       Groups   - group of each sample for generated "group" schemes
    %                  (default the GroupBy column)
    %       Labels   - class of each sample for generated "stratified" schemes
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per scheme and sample (Scheme, Position,
    %   RowNumber, SampleID, [Group], TestFold, TestCount). H.Info holds
    %   Names, NumSplits, Coverage (fraction of samples tested at least
    %   once), SharedGroups (per scheme; empty without GroupBy), FoldCodes
    %   (the scheme-by-sample grid, 0 = not tested), SamplesPerColumn (1
    %   unless lanes are drawn), Order and Plans.
    %
    %   Example:
    %       d = patworks.datasets.load("glucose");
    %       patworks.plot.cvSchemes(d, ["venetian" "contiguous" "random" "group"], ...
    %           GroupBy="Batch", NumFolds=4);
    %
    %   See also patworks.modelSelection.makeSplits, patworks.plot.splits
    arguments
        data
        schemes
        options.GroupBy (1,1) string = missing
        options.Names string = strings(0, 1)
        options.NumFolds (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.NumFolds, 2)} = 5
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative} = 2300
        options.Groups = []
        options.Labels = []
        options.Title (1,1) string = "Cross-validation designs"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = [];
    if isa(data, 'patworks.SpectralData')
        d = data;
        n = d.NumSamples;
    elseif isnumeric(data) && isscalar(data) && data >= 2 && data == round(data)
        n = double(data);
    else
        error('patworks:plot:Data', 'Supply the SpectralData the splits refer to, or the number of samples.');
    end

    groupValues = strings(0, 1);
    if ~ismissing(options.GroupBy)
        if isempty(d) || ~ismember(options.GroupBy, d.Samples.Properties.VariableNames)
            error('patworks:plot:GroupBy', 'GroupBy must name a Samples column of the SpectralData D.');
        end
        groupValues = string(d.Samples.(options.GroupBy));
    end
    [plans, names] = readSchemes(schemes, n, options, groupValues);
    if ~isempty(options.Names)
        if numel(options.Names) ~= numel(plans)
            error('patworks:plot:Names', 'Names needs one label per scheme (%d).', numel(plans));
        end
        names = reshape(options.Names, [], 1);
    end
    count = numel(plans);

    % ---- fold that tests each sample, per scheme
    folds = zeros(count, n);
    testCounts = zeros(count, n);
    numSplits = zeros(count, 1);
    for s = 1:count
        [list, coverage] = patworks.modelSelection.internal.validateSplits(plans{s}, n);
        plans{s} = list;
        numSplits(s) = numel(list);
        testCounts(s, :) = reshape(coverage, 1, []);
        for k = numel(list):-1:1        % backwards, so the first split wins
            folds(s, toRows(list(k).TestIndices, n)) = k;
        end
    end

    order = (1:n).';
    groupCode = [];
    groups = strings(0, 1);
    sharedGroups = [];
    if ~isempty(groupValues)
        [groups, ~, groupCode] = unique(groupValues);
        [~, order] = sortrows([groupCode, (1:n).']);
        sharedGroups = zeros(count, 1);
        for s = 1:count
            leaking = false(numel(groups), 1);
            for k = 1:numel(plans{s})
                trainGroups = groupCode(toRows(plans{s}(k).TrainIndices, n));
                testGroups = groupCode(toRows(plans{s}(k).TestIndices, n));
                leaking(intersect(trainGroups, testGroups)) = true;
            end
            sharedGroups(s) = nnz(leaking);
        end
    end
    codes = folds(:, order);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    maxFolds = max([1; numSplits]);
    numColours = 9;                     % distinct colours of roleStyle: tab10 without coral
    palette = zeros(maxFolds, 3);
    for k = 1:maxFolds
        palette(k, :) = patworks.plot.internal.roleStyle("Fold " + k, k);   % never coral
    end
    untested = [0.91 0.92 0.93];
    graphics = struct();
    % More samples than pixels: MATLAB would draw only some of the columns,
    % and folds that alternate would show a pattern that is not the design.
    crowded = n > 350;
    levels = 1:maxFolds;
    if any(codes(:) == 0)
        levels(end+1) = 0;              % a last lane for samples never tested
    end
    useLanes = crowded && maxFolds <= 20 && count * numel(levels) <= 120;
    samplesPerColumn = 1;
    lineColor = [1 1 1];
    if useLanes
        samplesPerColumn = ceil(n / 350);
        lineColor = [0.55 0.57 0.58];   % white lines would vanish between the lanes
        [lanes, columns] = foldLanes(codes, levels, samplesPerColumn);
        half = 0.5 / numel(levels);
        graphics.Image = image(ax, 'XData', columns, 'YData', [0.5 + half, count + 0.5 - half], ...
            'CData', lanes, 'CDataMapping', 'scaled');
        colormap(ax, [1 1 1; untested; palette]);   % -1: the fold tests none of the samples
        clim(ax, [-1.5, maxFolds + 0.5]);
    else
        graphics.Image = image(ax, 'XData', [1 n], 'YData', [1 count], 'CData', codes, ...
            'CDataMapping', 'scaled');
        colormap(ax, [untested; palette]);
        clim(ax, [-0.5, maxFolds + 0.5]);
    end
    ax.YDir = 'reverse';
    xlim(ax, [0.5, n + 0.5]);
    ylim(ax, [0.5, count + 0.5]);
    ax.Layer = 'top';
    ax.XGrid = 'off';
    ax.YGrid = 'off';

    rowLabels = names + " (" + numSplits + " splits)";
    if ~isempty(sharedGroups)
        rowLabels = names + " (" + numSplits + " splits, " + sharedGroups + " shared)";
    end
    yticks(ax, 1:count);
    yticklabels(ax, rowLabels);
    ax.TickLabelInterpreter = 'none';
    graphics.SchemeSeparators = gobjects(0, 1);
    for s = 1:count - 1
        graphics.SchemeSeparators(end+1, 1) = yline(ax, s + 0.5, '-', 'Color', lineColor, ...
            'LineWidth', 3 - 1.5 * useLanes, 'HandleVisibility', 'off');
    end

    graphics.GroupSeparators = gobjects(0, 1);
    xText = "Sample (row order)";
    if ~isempty(groupCode)
        sortedCode = groupCode(order);
        edges = find(diff(sortedCode) ~= 0) + 0.5;
        for k = 1:numel(edges)
            graphics.GroupSeparators(end+1, 1) = xline(ax, edges(k), '-', 'Color', lineColor, ...
                'LineWidth', 1.5 - useLanes, 'HandleVisibility', 'off');
        end
        if numel(groups) <= 30
            centres = accumarray(sortedCode, (1:n).', [], @mean);
            xticks(ax, centres);
            xticklabels(ax, groups);
        end
        xText = "Sample, grouped by " + options.GroupBy;
    end

    graphics.Keys = gobjects(0, 1);
    keyLabels = strings(0, 1);
    if maxFolds <= numColours
        for k = 1:maxFolds
            graphics.Keys(end+1, 1) = plot(ax, NaN, NaN, 's', 'MarkerSize', 9, ...
                'MarkerEdgeColor', [0.35 0.37 0.38], 'MarkerFaceColor', palette(k, :), ...
                'LineStyle', 'none', 'DisplayName', "Fold " + k);
            keyLabels(end+1, 1) = "Fold " + k; %#ok<AGROW>
        end
    end
    if any(codes(:) == 0)
        graphics.Keys(end+1, 1) = plot(ax, NaN, NaN, 's', 'MarkerSize', 9, ...
            'MarkerEdgeColor', [0.35 0.37 0.38], 'MarkerFaceColor', untested, ...
            'LineStyle', 'none', 'DisplayName', "Not tested");
        keyLabels(end+1, 1) = "Not tested";
    end
    graphics.Legend = [];
    if ~isempty(graphics.Keys)
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Keys, cellstr(keyLabels), 'Location', 'northoutside', ...
            'Orientation', 'horizontal');
        if isgraphics(graphics.Legend)
            graphics.Legend.Box = 'off';
        end
    end

    coverage = mean(testCounts > 0, 2);
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = sprintf("%d designs", count);
        if ~isempty(groupCode)
            subtitleText = subtitleText + sprintf("  ·  %d %s groups", numel(groups), options.GroupBy);
        end
        if maxFolds > numColours
            subtitleText = subtitleText + "  ·  fold colours repeat";
        end
        if useLanes
            subtitleText = subtitleText + sprintf("  ·  one lane per fold, columns of %d samples", ...
                samplesPerColumn);
        elseif crowded
            subtitleText = subtitleText + "  ·  narrow columns: zoom in to see each sample";
        end
        if ~isempty(d)
            subtitleText = subtitleText + "  ·  " + patworks.plot.internal.describeData(d);
        else
            subtitleText = subtitleText + sprintf("  ·  n = %d", n);
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, "");

    ids = string((1:n).');
    if ~isempty(d)
        ids = string(d.SampleID);
    end
    schemeColumn = repelem(names, n, 1);
    positionColumn = repmat((1:n).', count, 1);
    rowColumn = repmat(order, count, 1);
    idColumn = repmat(ids(order), count, 1);
    sortedCounts = testCounts(:, order);
    data = table(schemeColumn, positionColumn, rowColumn, idColumn, ...
        reshape(codes.', [], 1), reshape(sortedCounts.', [], 1), ...
        'VariableNames', {'Scheme', 'Position', 'RowNumber', 'SampleID', 'TestFold', 'TestCount'});
    if ~isempty(groupCode)
        data.Group = repmat(groups(groupCode(order)), count, 1);
        data = movevars(data, 'Group', 'After', 'SampleID');
    end
    info = struct('Names', names, 'NumSplits', numSplits, 'Coverage', coverage, ...
        'SharedGroups', sharedGroups, 'FoldCodes', codes, ...
        'SamplesPerColumn', samplesPerColumn, 'Order', order);
    info.Plans = plans;
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [lanes, columns] = foldLanes(codes, levels, width)
    % One row per scheme and level (a fold, or 0 for "not tested") and one
    % column per WIDTH samples: the level where at least one of these samples
    % has it, else -1. COLUMNS holds the centres of the first and last column.
    [count, n] = size(codes);
    numColumns = ceil(n / width);
    column = ceil((1:n) / width);
    numLevels = numel(levels);
    lanes = -ones(count * numLevels, numColumns);
    for s = 1:count
        for k = 1:numLevels
            hit = unique(column(codes(s, :) == levels(k)));
            lanes((s - 1) * numLevels + k, hit) = levels(k);
        end
    end
    columns = [0.5 + 0.5 * width, (numColumns - 0.5) * width + 0.5];
end

function [plans, names] = readSchemes(schemes, n, options, groupValues)
    if isstring(schemes) || ischar(schemes) || iscellstr(schemes)
        methodNames = reshape(string(schemes), [], 1);
        plans = cell(numel(methodNames), 1);
        for k = 1:numel(methodNames)
            plans{k} = generate(methodNames(k), n, options, groupValues);
        end
        names = methodNames;
    elseif isstruct(schemes) && all(isfield(schemes, {'TrainIndices', 'TestIndices'}))
        plans = {schemes};
        names = "Scheme 1";
    elseif isstruct(schemes) && isscalar(schemes)
        names = string(fieldnames(schemes));
        plans = cell(numel(names), 1);
        for k = 1:numel(names)
            plans{k} = schemes.(names(k));
        end
    elseif iscell(schemes)
        plans = reshape(schemes, [], 1);
        names = "Scheme " + string((1:numel(plans)).');
    else
        error('patworks:plot:Schemes', ['Supply split arrays from makeSplits (a struct of them, ' ...
            'a cell array or one array) or a string array of makeSplits methods.']);
    end
    if isempty(plans)
        error('patworks:plot:Schemes', 'Supply at least one cross-validation scheme.');
    end
    for k = 1:numel(plans)
        if ~isstruct(plans{k}) || ~all(isfield(plans{k}, {'TrainIndices', 'TestIndices'}))
            error('patworks:plot:Schemes', 'Scheme %d is not a split array (TrainIndices, TestIndices).', k);
        end
    end
end

function plan = generate(method, n, options, groupValues)
    groups = options.Groups;
    if isempty(groups) && ~isempty(groupValues)
        groups = groupValues;
    end
    switch method
        case {"group", "group-time"}
            if isempty(groups)
                error('patworks:plot:Groups', ...
                    'Method "%s" needs Groups=<one value per sample> or GroupBy=<Samples column>.', method);
            end
            plan = patworks.modelSelection.makeSplits(n, Method=method, Groups=groups, ...
                NumFolds=options.NumFolds, Seed=options.Seed);
        case "stratified"
            if isempty(options.Labels)
                error('patworks:plot:Labels', 'Method "stratified" needs Labels=<one class per sample>.');
            end
            plan = patworks.modelSelection.makeSplits(n, Method=method, Labels=options.Labels, ...
                NumFolds=options.NumFolds, Seed=options.Seed);
        case "loo"
            plan = patworks.modelSelection.makeSplits(n, Method=method);
        otherwise
            plan = patworks.modelSelection.makeSplits(n, Method=method, ...
                NumFolds=options.NumFolds, Seed=options.Seed);
    end
end

function rows = toRows(index, n)
    % Split indices may be logical masks or row numbers.
    if islogical(index)
        rows = find(index(:));
    else
        rows = double(index(:));
    end
    rows = rows(rows >= 1 & rows <= n);
end
