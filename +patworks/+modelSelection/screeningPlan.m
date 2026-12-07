function plan = screeningPlan(stages, options)
    %screeningPlan - List the pipelines a screen will evaluate, as a table you can edit
    %   PLAN = patworks.modelSelection.screeningPlan(STAGES) expands STAGES
    %   (one list of candidate steps per stage, [] meaning "skip this stage")
    %   into one row per pipeline. Check height(PLAN) before you screen,
    %   delete rows, append the rows of another plan or add your own columns,
    %   then pass PLAN to screenPLS in place of STAGES. Use it when "every
    %   combination of these lists" is not exactly what you want to screen.
    %
    %   Inputs:
    %       STAGES - a struct with one field per stage, in the order the steps
    %                are applied, e.g.
    %                    stages.Smoothing = {[], patworks.preprocessing.SavGol(Window=15)};
    %                    stages.Scatter   = {[], patworks.preprocessing.SNV()};
    %                or a cell row of stages (named Stage1, Stage2, ...). A
    %                stage holds unfitted steps (a Pipeline counts as one
    %                step), [] for "skip", and cells of steps such as the
    %                output of stepGrid or intervalSteps:
    %                {[], stepGrid(@patworks.preprocessing.SavGol, Window=[7 11])}
    %
    %   Options:
    %       Exclude      - @(c) returning true for combinations to leave out. c
    %                      has one string field per stage: the label of the
    %                      option used ("None" when skipped), e.g.
    %                      Exclude=@(c) c.Scaling == "AutoScale" && c.Scatter == "None".
    %                      A function of two inputs, @(c, steps), also gets the
    %                      steps (steps.Smoothing is the step or []), e.g.
    %                      @(c, s) ~isempty(s.Smoothing) && s.Smoothing.Derivative == 2
    %       Labels       - names for the options: a struct with one string array
    %                      per stage, one name per option in the order given
    %                      (or a cell with one array per stage, [] to keep the
    %                      generated names), e.g.
    %                      Labels=struct('Wavelengths', ["Full", "VIP > 1"]).
    %                      Default: generated from the settings, such as
    %                      "SavGol(W=11,P=2,D=1)", "SNV" or "None"
    %       Metadata     - struct with XAxis (e.g. D.metadata()) to label
    %                      intervals in axis units (default struct())
    %       Mode         - "grid" (default: every combination) or "random" (a
    %                      seeded sample of NumPipelines distinct combinations)
    %       MaxPipelines - "grid": error when the plan would have more rows
    %                      (default 250000)
    %       NumPipelines - "random": number of pipelines to draw (default 500,
    %                      or all of them when there are fewer)
    %       Seed         - seed of the "random" draw (default 2300)
    %
    %   Result:
    %       PLAN - table with one row per pipeline: one categorical column per
    %              stage with the label of its option, Recipe (the labels of
    %              the steps used, joined by " -> "; "Raw" when every stage is
    %              skipped) and Steps (one struct per row holding the step or
    %              [] of each stage; its field order is the order the steps are
    %              applied). screenPLS copies the stage columns, and any column
    %              you add, to its Models table.
    %
    %   Notes:
    %       Rows are in grid order (the first stage varies fastest). Options
    %       that are the same step are listed once; different steps with the
    %       same generated name get " #2", " #3", ... Names given in Labels
    %       must differ within a stage.
    %       Stage names become table variables: they must differ from the
    %       Models columns (Recipe, RMSECV, ...) and from "Steps",
    %       "Variables", "Properties" and "Row".
    %       Plans with the same stage names concatenate: [planA; planB]. To
    %       compare step orders, reorder the stages for the second plan
    %       (orderfields(stages, [1 3 2])) and add a column to tell the two
    %       apart, e.g. planA.Order = repmat("scatter first", height(planA), 1).
    %       Write the stages by assignment as above: struct('Scatter', {a, b})
    %       makes a struct array with one element per option.
    %
    %   Example:
    %       sg = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
    %           Window=[11 21], PolyOrder=2, Derivative=0:2);
    %       stages = struct();
    %       stages.Smoothing = {[], sg};
    %       stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
    %       stages.Scaling = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};
    %       plan = patworks.modelSelection.screeningPlan(stages, ...
    %           Exclude=@(c) c.Scatter == "None" && c.Scaling == "AutoScale");
    %       fprintf("%d pipelines\n", height(plan));
    %       plan(plan.Smoothing == "None" & plan.Scatter == "MSC", :) = [];
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       screen = patworks.modelSelection.screenPLS(plan, 1:6, cal, NJobs=1);
    %       groupsummary(screen.Models, "Scatter", "min", "RMSECV")
    %
    %   See also screenPLS, stepGrid, intervalSteps, reconstructScreenedPipeline

    arguments
        stages {mustBeNonempty}
        options.Exclude = []
        options.Labels = struct()
        options.Metadata (1,1) struct = struct()
        options.Mode (1,1) string {mustBeMember(options.Mode, ["grid", "random"])} = "grid"
        options.MaxPipelines double {mustBeScalarOrEmpty, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
        options.NumPipelines double {mustBeScalarOrEmpty, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeFinite} = 2300
    end

    exclude = options.Exclude;
    if ~isempty(exclude) && ~(isa(exclude, 'function_handle') && isscalar(exclude))
        error('patworks:modelSelection:InvalidExclude', ...
            'Exclude must be a function handle @(c) tf or @(c, steps) tf.');
    end
    if ~isempty(exclude) && nargin(exclude) == 0
        error('patworks:modelSelection:InvalidExclude', ...
            'Exclude must accept the option labels: @(c) tf or @(c, steps) tf.');
    end

    [names, optionSets, labelSets] = normalizeStages(stages, options.Labels, options.Metadata);
    sizes = cellfun(@numel, optionSets);
    total = prod(double(sizes));

    if options.Mode == "grid"
        maxPipes = options.MaxPipelines;
        if isempty(maxPipes)
            maxPipes = 250000;
        end
        enumerationLimit = maxPipes;
        if ~isempty(exclude)
            enumerationLimit = max(maxPipes, 5e6);
        end
        if total > enumerationLimit
            error('patworks:modelSelection:MaxPipelinesExceeded', ...
                ['The stages define %.0f pipelines, more than MaxPipelines (%d). ' ...
                 'Narrow the stages, leave combinations out with Exclude, or use Mode="random".'], ...
                total, maxPipes);
        end
        choice = fullCartesianIndices(sizes);
        if ~isempty(exclude)
            choice = choice(~excluded(choice, names, labelSets, optionSets, exclude), :);
        end
        if size(choice, 1) > maxPipes
            error('patworks:modelSelection:MaxPipelinesExceeded', ...
                ['The plan has %d pipelines, more than MaxPipelines (%d). ' ...
                 'Narrow the stages, leave combinations out with Exclude, or use Mode="random".'], ...
                size(choice, 1), maxPipes);
        end
    else
        k = options.NumPipelines;
        if isempty(k)
            k = options.MaxPipelines;   % MaxPipelines was the draw size up to 0.20
        end
        if isempty(k)
            k = 500;
        end
        choice = randomChoices(sizes, total, k, options.Seed, ...
            names, labelSets, optionSets, exclude);
    end

    if isempty(choice)
        error('patworks:modelSelection:EmptyPlan', ...
            'Exclude left no pipeline to screen.');
    end
    plan = buildPlanTable(choice, names, optionSets, labelSets);
    plan.Properties.UserData = struct('TotalCombinations', total, ...
        'Mode', options.Mode, 'Seed', options.Seed);
end

% ======================================================================
function [names, optionSets, labelSets] = normalizeStages(stages, labelOption, metadata)
    if isstruct(stages)
        if ~isscalar(stages)
            error('patworks:modelSelection:InvalidStages', ...
                ['Give the stages as one struct (stages.Scatter = {...}). ' ...
                 'struct(''Scatter'', {a, b}) makes one struct element per option.']);
        end
        names = string(fieldnames(stages)).';
        raw = struct2cell(stages).';
    elseif iscell(stages)
        raw = reshape(stages, 1, []);
        names = "Stage" + (1:numel(raw));
    else
        error('patworks:modelSelection:InvalidStages', ...
            'Supply the stages as a struct with one field per stage or a cell row of stages.');
    end
    if isempty(raw)
        error('patworks:modelSelection:InvalidStages', 'Supply at least one stage.');
    end
    patworks.modelSelection.internal.checkStageNames(names);
    userLabels = resolveLabels(labelOption, names);

    nStages = numel(raw);
    optionSets = cell(1, nStages);
    labelSets = cell(1, nStages);
    for s = 1:nStages
        opts = flattenStage(raw{s});
        if isempty(opts)
            error('patworks:modelSelection:EmptyStage', ...
                'Stage "%s" holds no step candidates.', names(s));
        end
        given = userLabels{s};
        if isempty(given)
            labels = strings(1, numel(opts));
            for j = 1:numel(opts)
                labels(j) = patworks.modelSelection.internal.describeScreeningStep(opts{j}, metadata);
            end
        else
            given = reshape(string(given), 1, []);
            if numel(given) ~= numel(opts)
                error('patworks:modelSelection:LabelCount', ...
                    'Stage "%s" has %d options but %d labels.', names(s), numel(opts), numel(given));
            end
            if any(ismissing(given)) || any(strlength(given) == 0)
                error('patworks:modelSelection:InvalidLabels', ...
                    'Labels of stage "%s" must be nonempty text.', names(s));
            end
            labels = given;
        end
        [optionSets{s}, labelSets{s}] = dedupeOptions(opts, labels, ~isempty(given), names(s));
    end
end

function labels = resolveLabels(labelOption, names)
    labels = cell(1, numel(names));
    if isempty(labelOption) || (isstruct(labelOption) && isscalar(labelOption) && ...
            isempty(fieldnames(labelOption)))
        return
    end
    if isstruct(labelOption) && isscalar(labelOption)
        fields = string(fieldnames(labelOption));
        unknown = setdiff(fields, names);
        if ~isempty(unknown)
            error('patworks:modelSelection:InvalidLabels', ...
                'Labels names no stage "%s"; the stages are %s.', unknown(1), strjoin(names, ", "));
        end
        for f = reshape(fields, 1, [])
            labels{names == f} = labelOption.(char(f));
        end
    elseif iscell(labelOption) && numel(labelOption) == numel(names)
        labels = reshape(labelOption, 1, []);
    else
        error('patworks:modelSelection:InvalidLabels', ...
            'Labels must be a struct with one field per stage or a cell with one entry per stage.');
    end
    for s = 1:numel(labels)
        value = labels{s};
        if ~isempty(value) && ~(isstring(value) || ischar(value) || iscellstr(value))
            error('patworks:modelSelection:InvalidLabels', ...
                'Labels of stage "%s" must be text.', names(s));
        end
        if ischar(value)
            labels{s} = string(value);
        end
    end
end

function opts = flattenStage(stage)
    % A stage is a cell of steps; one nested cell level (stepGrid output) is
    % flattened; [] and "none" mean "skip this stage".
    if isempty(stage)
        opts = {[]};
        return
    end
    if ~iscell(stage)
        opts = {stage};
    else
        opts = cell(1, 0);
        for k = 1:numel(stage)
            item = stage{k};
            if iscell(item)
                opts = [opts, reshape(item, 1, [])]; %#ok<AGROW>
            else
                opts{end + 1} = item; %#ok<AGROW>
            end
        end
    end
    for k = 1:numel(opts)
        item = opts{k};
        if isempty(item) || ((isstring(item) || ischar(item)) && strcmpi(string(item), "none"))
            opts{k} = [];
        else
            patworks.modelSelection.internal.checkScreeningStep(item);
        end
    end
end

function [kept, keptLabels] = dedupeOptions(opts, labels, userGiven, stageName)
    kept = cell(1, 0);
    keptLabels = strings(1, 0);
    keptBase = strings(1, 0);
    for j = 1:numel(opts)
        base = labels(j);
        same = find(keptBase == base);
        duplicate = false;
        for i = same
            if isequaln(kept{i}, opts{j})
                duplicate = true;
                break
            end
        end
        if duplicate
            continue
        end
        label = base;
        if ~isempty(same)
            if userGiven
                error('patworks:modelSelection:DuplicateLabel', ...
                    'Stage "%s" names two different options "%s".', stageName, base);
            end
            index = 2;
            label = base + " #" + index;
            while any(keptLabels == label)
                index = index + 1;
                label = base + " #" + index;
            end
        end
        kept{end + 1} = opts{j}; %#ok<AGROW>
        keptLabels(end + 1) = label; %#ok<AGROW>
        keptBase(end + 1) = base; %#ok<AGROW>
    end
end

function drop = excluded(choice, names, labelSets, optionSets, exclude)
    nRows = size(choice, 1);
    nStages = numel(names);
    drop = false(nRows, 1);
    withSteps = nargin(exclude) ~= 1;
    fields = cellstr(names);
    labels = cell2struct(repmat({""}, nStages, 1), fields, 1);
    steps = cell2struct(cell(nStages, 1), fields, 1);
    for r = 1:nRows
        for s = 1:nStages
            labels.(fields{s}) = labelSets{s}(choice(r, s));
            if withSteps
                steps.(fields{s}) = optionSets{s}{choice(r, s)};
            end
        end
        if withSteps
            tf = exclude(labels, steps);
        else
            tf = exclude(labels);
        end
        if ~(islogical(tf) || isnumeric(tf)) || ~isscalar(tf)
            error('patworks:modelSelection:InvalidExclude', ...
                'Exclude must return a logical scalar.');
        end
        drop(r) = logical(tf);
    end
end

function choice = randomChoices(sizes, total, k, seed, names, labelSets, optionSets, exclude)
    if isempty(exclude)
        if k >= total && total <= 250000
            choice = fullCartesianIndices(sizes);   % every row, in grid order
        else
            choice = sampleUniqueRows(sizes, min(k, total), seed, []);
        end
        return
    end
    if total <= 1e6
        candidates = fullCartesianIndices(sizes);
        candidates = candidates(~excluded(candidates, names, labelSets, optionSets, exclude), :);
        stream = RandStream('mrg32k3a', 'Seed', double(seed));
        take = min(k, size(candidates, 1));
        perm = randperm(stream, size(candidates, 1), take);
        choice = candidates(sort(perm), :);
    else
        accept = @(row) ~excluded(row, names, labelSets, optionSets, exclude);
        choice = sampleUniqueRows(sizes, k, seed, accept);
    end
end

function plan = buildPlanTable(choice, names, optionSets, labelSets)
    nPipes = size(choice, 1);
    nStages = numel(names);
    stepCells = cell(nStages, nPipes);
    skipped = false(nPipes, nStages);
    plan = table();
    for s = 1:nStages
        opts = optionSets{s};
        stepCells(s, :) = opts(choice(:, s));
        isNone = cellfun(@isempty, opts);
        skipped(:, s) = reshape(isNone(choice(:, s)), [], 1);
        stageLabels = labelSets{s};
        plan.(char(names(s))) = categorical(reshape(stageLabels(choice(:, s)), [], 1), stageLabels);
    end
    recipe = strings(nPipes, 1);
    for p = 1:nPipes
        used = find(~skipped(p, :));
        if isempty(used)
            recipe(p) = "Raw";
        else
            parts = strings(1, numel(used));
            for k = 1:numel(used)
                parts(k) = labelSets{used(k)}(choice(p, used(k)));
            end
            recipe(p) = strjoin(parts, " -> ");
        end
    end
    plan.Recipe = recipe;
    plan.Steps = num2cell(cell2struct(stepCells, cellstr(names), 1));
end

function mat = fullCartesianIndices(sizes)
    k = numel(sizes);
    ranges = arrayfun(@(s) 1:s, sizes, UniformOutput=false);
    grids = cell(1, k);
    [grids{:}] = ndgrid(ranges{:});
    mat = zeros(numel(grids{1}), k);
    for col = 1:k
        mat(:, col) = grids{col}(:);
    end
end

function mat = sampleUniqueRows(sizes, kSample, seed, accept)
    % Distinct grid rows drawn with a local stream, without listing the grid.
    stream = RandStream('mrg32k3a', 'Seed', double(seed));
    nStages = numel(sizes);
    mat = zeros(kSample, nStages);
    seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    filled = 0;
    attempts = 0;
    maxAttempts = max(1000, 20 * kSample);
    if ~isempty(accept)
        maxAttempts = 5 * maxAttempts;
    end
    while filled < kSample && attempts < maxAttempts
        attempts = attempts + 1;
        row = zeros(1, nStages);
        for s = 1:nStages
            row(s) = randi(stream, sizes(s));
        end
        key = sprintf('%d,', row);
        if ~isKey(seen, key)
            seen(key) = true;
            if isempty(accept) || accept(row)
                filled = filled + 1;
                mat(filled, :) = row;
            end
        end
    end
    mat = sortrows(mat(1:filled, :));
end
