function [plan, sheet] = addRuns(plan, runs, options)
    %addRuns - Add a round of runs to a plan, or begin a plan from given runs
    %   PLAN = patworks.doe.addRuns(PLAN, NEXT) adds the runs that
    %   patworks.doe.suggestRuns proposes to a plan. The runs that are already
    %   in the plan keep their run IDs, order, types, blocks and settings, so
    %   sheets that are filled in stay valid.
    %
    %   PLAN = patworks.doe.addRuns(PLAN, T) adds the settings of a table: runs
    %   of your own choice, or repeats of one setting to confirm it.
    %
    %   PLAN = patworks.doe.addRuns(FACTORS, ...) begins a plan from a
    %   FactorSchema: with the first runs of suggestRuns, or with a table of
    %   runs that were made without a plan.
    %
    %   [PLAN, SHEET] = patworks.doe.addRuns(...) also returns the run sheet of
    %   the new runs only (planRunSheet with Rounds="last").
    %
    %   Inputs:
    %       PLAN    - struct from patworks.doe.design or patworks.doe.addRuns
    %       FACTORS - patworks.doe.FactorSchema
    %       NEXT    - result of patworks.doe.suggestRuns. You may change
    %                 NEXT.Settings before this call
    %       T       - table of physical settings, one column per factor and one
    %                 row per run
    %
    %   Options:
    %       Type          - "suggested" (default for NEXT), "added" (default
    %                       for T) or "confirmation": runs that check a setting
    %       Block         - block label of the new runs, one for all or one per
    %                       run. Runs of one block were made under the same
    %                       conditions, such as on one day. Default: a new
    %                       label, which is the next number, or "Round 3" in the
    %                       third round of a plan with text labels. For the
    %                       same day as before give plan.Blocks(end)
    %       ConstraintFcn - function that returns one logical value per row of
    %                       a table of runs (see design). It is stored in the
    %                       plan in place of the condition that is there.
    %                       Default []: the plan keeps its condition, and a new
    %                       plan takes that of NEXT
    %       Randomize     - put the new runs into a random order within their
    %                       block (default true)
    %       Seed          - number that fixes the random order (default 1).
    %                       Every round has its own order
    %       Note          - remark that is kept in PLAN.History (default "")
    %
    %   Result: the plan, with these changes. Everything that takes a plan of
    %   design takes this one too.
    %       PhysicalRuns, CodedRuns, RunIDs, RunOrder, Blocks, RunTypes,
    %       ReplicateGroup, ReplicateIndex - with the new runs at the end
    %       ModelInfo, Diagnostics - for all runs
    %       Region.ConstraintFcn - see the option
    %       RoundNumber - round of every run: 1 for the plan of design or the
    %                     first runs, then 2, 3, ... for every call of addRuns
    %       RunStates   - "", "made", "failed", "withdrawn" or "skipped" for
    %                     every run; "" for the new ones. joinResults fills it
    %       MadeRuns    - settings really used, as far as known (joinResults);
    %                     the planned ones otherwise
    %       History     - struct array, one per call of addRuns: RoundNumber,
    %                     Type, RunIDs, Note, Question and StopChance (of NEXT;
    %                     [] and NaN for a table), GapRun (ID of the run that
    %                     fills the largest gap, see suggestRuns; "" without
    %                     one), Predicted and Covariance (what the model of NEXT
    %                     expects, see Notes) and PlannedRuns
    %
    %   Notes:
    %       A new run with the setting of an older one is a repeat: it joins
    %       the ReplicateGroup of that run and gets the next ReplicateIndex.
    %       Settings count as equal when they differ by at most 1e-6 of the
    %       range of the factor.
    %
    %       New runs must lie inside the bounds and keep the condition of the
    %       plan. Older runs are not checked against a new condition. A condition
    %       that was given to suggestRuns only is not stored in an existing plan.
    %
    %       The model terms of the plan stay. A plan that begins here has a
    %       linear model and the family "given"; for another model set
    %       plan.Model and plan.Terms and call diagnostics. Too few runs for the
    %       model are no error; Diagnostics.IsFullRank is then false.
    %
    %       History(k).Predicted holds one row per run and one column per
    %       response, and Covariance(:,:,r) the covariance of all runs of the
    %       round for response r, including the scatter of a single run and the
    %       shift of the block. They are computed here from NEXT.Model for the
    %       settings as they are now; empty without a model.
    %
    %       If you remove rows of NEXT.Settings and not the same rows of
    %       NEXT.Details, GapRun is "": it is then not known which run is left.
    %
    %       RoundNumber counts calls, Blocks says what was made under the same
    %       conditions. Give plan.Blocks to a fit, never plan.RoundNumber.
    %
    %       Plans with hard-to-change factors or whole plots are refused. For
    %       them give ForcedRuns and WholePlots to design.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Seed=1);
    %       center = table([50; 50], [6; 6], VariableNames=["Temperature","pH"]);
    %       [plan, sheet] = patworks.doe.addRuns(plan, center, Note="is there curvature?")
    %
    %   See also design, suggestRuns, planRunSheet, exportPlan, joinResults
    arguments
        plan
        runs
        options.Type {mustBeTextScalar, mustBeMember(options.Type, ...
            ["", "suggested", "added", "confirmation"])} = ""
        options.Block = []
        options.ConstraintFcn = []
        options.Randomize (1,1) {mustBeA(options.Randomize, 'logical')} = true
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, ...
            mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 1
        options.Note {mustBeTextScalar} = ""
    end
    begins = isa(plan, 'patworks.doe.FactorSchema') && isscalar(plan);
    if begins
        schema = plan;
    else
        checkPlan(plan);
        schema = plan.Schema;
    end
    reserved = intersect(schema.Names, patworks.doe.internal.sheetColumns("rounds"), 'stable');
    if ~isempty(reserved)
        error('patworks:doe:AddedRuns', ...
            'Rename the factor %s: a plan with rounds has a run-sheet column of this name.', ...
            reserved(1));
    end
    [settings, result] = newSettings(schema, runs);
    if begins && result.HasOldRuns
        error('patworks:doe:AddedRuns', ...
            ['The suggestions rest on runs that are in no plan. Begin the plan with these runs, ' ...
            'plan = addRuns(factors, T), and then add the suggested ones to it.']);
    end
    coded = schema.encode(settings);

    condition = options.ConstraintFcn;
    if begins && isempty(condition), condition = result.ConstraintFcn; end
    isNewCondition = begins || ~isempty(condition);
    if isempty(condition)
        condition = patworks.doe.internal.planConstraint(plan);
    else
        condition = patworks.doe.internal.planConstraint([], condition);
    end
    if any(~patworks.doe.internal.feasibleRuns(condition, settings))
        error('patworks:doe:InfeasibleForcedRun', ...
            'A new run violates the condition of the plan (ConstraintFcn).');
    end

    if begins, plan = emptyPlan(schema, options); end
    if isNewCondition, plan = withCondition(plan, condition); end
    type = string(options.Type);
    if type == "", type = result.Type; end

    % The new rows. Those that are there are only copied.
    old = height(plan.PhysicalRuns);
    count = height(settings);
    if ~isfield(plan, 'RoundNumber'), plan.RoundNumber = ones(old, 1); end
    if ~isfield(plan, 'RunStates'), plan.RunStates = strings(old, 1); end
    if ~isfield(plan, 'MadeRuns'), plan.MadeRuns = plan.PhysicalRuns; end
    number = max([0; plan.RoundNumber]) + 1;
    newIDs = nextRunIDs(plan.RunIDs, count);
    blocks = extendedBlocks(plan.Blocks, options.Block, count, number);
    newBlocks = blocks(old+1:end);
    stream = RandStream('mrg32k3a', 'Seed', double(options.Seed));
    stream.Substream = number;
    order = patworks.doe.internal.executionOrder(coded, newBlocks, strings(1, 0), [], ...
        options.Randomize, stream);
    [group, index] = replicateNumbers(schema, plan, coded);

    plan.PhysicalRuns = [plan.PhysicalRuns; settings];
    plan.CodedRuns = schema.encode(plan.PhysicalRuns);
    plan.RunIDs = [plan.RunIDs; newIDs];
    plan.RunOrder = [plan.RunOrder; old + order];
    plan.Blocks = blocks;
    plan.RunTypes = [plan.RunTypes; repmat(type, count, 1)];
    plan.ReplicateGroup = [plan.ReplicateGroup; group];
    plan.ReplicateIndex = [plan.ReplicateIndex; index];
    plan.RoundNumber = [plan.RoundNumber; repmat(number, count, 1)];
    plan.RunStates = [plan.RunStates; strings(count, 1)];
    plan.MadeRuns = [plan.MadeRuns; settings];

    average = [];
    covariance = [];
    if ~isempty(result.Model)
        labels = newBlocks;
        if ~isnumeric(labels), labels = string(labels); end
        [average, covariance] = result.Model.jointPrediction(settings, Blocks=labels);
    end
    entry = struct('RoundNumber', number, 'Type', type, 'RunIDs', newIDs, ...
        'Note', string(options.Note), 'Question', {result.Question}, ...
        'StopChance', result.StopChance, 'GapRun', "", ...
        'Predicted', average, 'Covariance', covariance, ...
        'PlannedRuns', settings);
    if any(result.IsGapRun), entry.GapRun = newIDs(find(result.IsGapRun, 1)); end
    if isfield(plan, 'History') && ~isempty(plan.History)
        plan.History = [reshape(plan.History, [], 1); entry];
    else
        plan.History = entry;
    end

    [~, plan.ModelInfo] = patworks.doe.modelMatrix(schema, plan.PhysicalRuns, ...
        Model=plan.Model, Terms=plan.Terms);
    plan.Terms = plan.ModelInfo.Terms;
    plan.Diagnostics = patworks.doe.diagnostics(plan);
    sheet = patworks.doe.planRunSheet(plan, Rounds="last");
end

function checkPlan(plan)
    needed = {'Schema', 'PhysicalRuns', 'RunIDs', 'RunOrder', 'Blocks', 'RunTypes', ...
        'ReplicateGroup', 'ReplicateIndex', 'Model', 'Terms', 'Provenance'};
    if ~(isstruct(plan) && isscalar(plan) && all(isfield(plan, needed)))
        error('patworks:doe:PlanInput', ...
            'Supply a plan of patworks.doe.design or patworks.doe.addRuns, or a FactorSchema.');
    end
    if patworks.doe.internal.hasWholePlots(plan)
        error('patworks:doe:MixedModelNotSupported', ...
            ['addRuns does not take plans with hard-to-change factors or whole plots. The runs ' ...
            'of one whole plot are not independent, and new runs in a free order would not ' ...
            'keep them together. Give ForcedRuns and WholePlots to design instead.']);
    end
end

function [settings, result] = newSettings(schema, runs)
    % The new runs as a plain table in the order of the schema, and what comes
    % with a result of suggestRuns.
    result = struct('Type', "added", 'Model', [], 'Question', [], 'StopChance', NaN, ...
        'ConstraintFcn', [], 'HasOldRuns', false, 'IsGapRun', false);
    settings = runs;
    status = "";
    if isstruct(runs) && isscalar(runs) && isfield(runs, 'Settings') && istable(runs.Settings)
        settings = runs.Settings;
        result.Type = "suggested";
        for name = ["Model", "Question", "ConstraintFcn"]
            if isfield(runs, name), result.(name) = runs.(name); end
        end
        if isfield(runs, 'Stop') && isfield(runs.Stop, 'Chance')
            result.StopChance = runs.Stop.Chance;
        end
        result.HasOldRuns = ~isempty(result.Model) || ...
            isfield(runs, 'NumOldRuns') && runs.NumOldRuns > 0;
        if isfield(runs, 'Status'), status = string(runs.Status); end
        if isfield(runs, 'Details') && istable(runs.Details) && ...
                height(runs.Details) == height(settings) && ...
                ismember("Kind", string(runs.Details.Properties.VariableNames))
            result.IsGapRun = runs.Details.Kind == "spread";
        end
    elseif ~istable(runs)
        error('patworks:doe:AddedRuns', ...
            'Give the result of suggestRuns or a table with one column per factor.');
    end
    if height(settings) == 0 && status ~= ""
        error('patworks:doe:AddedRuns', ...
            'The result of suggestRuns has no runs to add; its status is "%s".', status);
    elseif height(settings) == 0
        error('patworks:doe:AddedRuns', 'There is no run to add: the table has no rows.');
    end
    names = string(settings.Properties.VariableNames);
    absent = setdiff(schema.Names, names, 'stable');
    surplus = setdiff(names, schema.Names, 'stable');
    if ~isempty(absent)
        error('patworks:doe:AddedRuns', 'The new runs have no column for the factor %s.', absent(1));
    elseif ~isempty(surplus)
        error('patworks:doe:AddedRuns', ...
            ['The new runs have a column %s, which is no factor. Give the factor columns only; ' ...
            'results go through joinResults.'], surplus(1));
    end
    source = settings;
    settings = table();
    for k = 1:numel(schema.Names)
        value = source.(schema.Names(k));
        if schema.Types(k) == "categorical" && (iscellstr(value) || iscategorical(value))
            value = string(value);
        elseif schema.Types(k) ~= "categorical" && isnumeric(value)
            value = double(value);
        end
        settings.(schema.Names(k)) = value;          % encode refuses what is left
    end
end

function plan = emptyPlan(schema, options)
    % A plan without runs, with the fields of patworks.doe.design.
    none = schema.decode(array2table(zeros(0, numel(schema.Names)), ...
        VariableNames=cellstr(schema.Names)));
    provenance = struct('Family', "given", 'Engine', "none", 'Seed', double(options.Seed), ...
        'Randomized', options.Randomize, 'HardToChange', strings(1, 0), 'Replicates', 1, ...
        'CenterPoints', 0, 'ForcedRunCount', 0, 'CandidateCount', 0, ...
        'RejectedCandidateCount', 0, 'ConstraintApplied', false, ...
        'SelectedCandidateIndices', [], 'GlobalOptimumCertified', false, ...
        'RandomizationScope', "Within the blocks of one round", ...
        'AssumedForcedWholePlots', [], 'AlgorithmSettings', struct(), 'ConstraintFunction', "");
    plan = struct('Schema', schema, 'PhysicalRuns', none, 'CodedRuns', none, ...
        'RunIDs', strings(0, 1), 'RunOrder', zeros(0, 1), 'Blocks', zeros(0, 1), ...
        'RunTypes', strings(0, 1), 'ReplicateGroup', zeros(0, 1), ...
        'ReplicateIndex', zeros(0, 1), 'Model', "linear", 'Terms', [], 'ModelInfo', [], ...
        'Provenance', provenance);
    plan.Region = struct('ConstraintFcn', [], 'PredictionRuns', none, ...
        'MixtureDegree', 3, 'FallbackRuns', none);
    plan.WholePlots = [];
    plan.ErrorStructure = struct('Structured', false, 'WholePlotVarianceRatio', 0, ...
        'BlockEffects', "none", 'BlockVarianceRatio', 0);
    plan.Diagnostics = [];
end

function plan = withCondition(plan, condition)
    % Store the condition where diagnostics and planConstraint read it.
    if ~isfield(plan, 'Region')                      % a plan of version 1.2.0
        none = plan.PhysicalRuns([], :);
        plan.Region = struct('ConstraintFcn', [], 'PredictionRuns', none, ...
            'MixtureDegree', 3, 'FallbackRuns', none);
    end
    plan.Region.ConstraintFcn = condition;
    if plan.Provenance.Family == "given"             % else it tells how design made the plan
        plan.Provenance.ConstraintApplied = ~isempty(condition);
        plan.Provenance.ConstraintFunction = "";
        if ~isempty(condition)
            plan.Provenance.ConstraintFunction = string(func2str(condition));
        end
    end
end

function ids = nextRunIDs(existing, count)
    % The next numbers after the runs of the plan and after the highest number
    % in use.
    existing = reshape(string(existing), [], 1);
    numbered = existing(startsWith(existing, "RUN-"));
    highest = max([numel(existing); str2double(extractAfter(numbered, "RUN-"))]);
    ids = compose("RUN-%06d", highest + (1:count).');
end

function blocks = extendedBlocks(old, given, count, number)
    % The labels of the plan, in their own class, with those of the new runs.
    old = reshape(old, [], 1);
    isNumbered = isnumeric(old) || islogical(old);
    if isempty(given)
        given = nextLabel(old, isNumbered, number);
    end
    if ischar(given) && isrow(given), given = string(given); end
    valid = (isnumeric(given) || islogical(given) || isstring(given) || iscellstr(given) || ...
        iscategorical(given)) && isvector(given) && any(numel(given) == [1, count]) && ...
        ~any(ismissing(given));
    if valid && isnumeric(given), valid = isreal(given) && all(isfinite(given)); end
    if ~valid
        error('patworks:doe:Blocks', ...
            'Block must be one label for all new runs, or one per run: finite numbers or text.');
    end
    given = reshape(given, [], 1);
    if isscalar(given), given = repmat(given, count, 1); end
    if islogical(given), given = double(given); end
    if isempty(old)
        blocks = given;
    elseif isNumbered
        if ~isnumeric(given)
            error('patworks:doe:Blocks', ...
                'The block labels of the plan are numbers, so Block must be a number too.');
        end
        if islogical(old), old = double(old); end    % true and 2 are two labels
        added = cast(given, class(old));
        if any(double(added) ~= double(given))
            error('patworks:doe:Blocks', ...
                'Block does not fit the class of the block labels of the plan (%s).', class(old));
        end
        blocks = [old; added];
    elseif iscategorical(old)
        labels = cellstr(string(given));
        known = categories(old);
        unknown = setdiff(labels, known, 'stable');
        if ~isempty(unknown) && isordinal(old)
            old = addcats(old, unknown, 'After', known{end});
        elseif ~isempty(unknown)
            old = addcats(old, unknown);
        end
        blocks = old;
        blocks(numel(old) + (1:count), 1) = labels;
    elseif iscell(old)
        blocks = [old; cellstr(string(given))];
    else
        blocks = [old; string(given)];
    end
end

function label = nextLabel(old, isNumbered, number)
    if isNumbered
        label = floor(max([0; double(old)])) + 1;
        return
    end
    used = string(old);
    while any(used == "Round " + number), number = number + 1; end
    label = "Round " + number;
end

function [group, index] = replicateNumbers(schema, plan, coded)
    % A new run joins the group of the first run with its setting, or gets a
    % new number. design numbers the groups by sorted setting instead, which
    % would change those of the old runs.
    tolerance = zeros(1, numel(schema.Names));       % labels must be equal
    tolerance(schema.Types == "continuous") = 2e-6;  % the coded range is 2
    mixture = schema.Types == "mixture";
    tolerance(mixture) = 1e-6*diff(schema.Bounds(mixture, :), 1, 2);
    before = schema.encode(plan.PhysicalRuns);
    values = [before{:, :}; coded{:, :}];
    old = height(before);
    highest = max([0; plan.ReplicateGroup]);
    groups = [plan.ReplicateGroup; zeros(height(coded), 1)];
    indices = [plan.ReplicateIndex; zeros(height(coded), 1)];
    for row = old+1:size(values, 1)
        same = find(all(abs(values(1:row-1, :) - values(row, :)) <= tolerance, 2), 1);
        if isempty(same)
            highest = highest + 1;
            groups(row) = highest;
            indices(row) = 1;
        else
            groups(row) = groups(same);
            indices(row) = max(indices(groups(1:row-1) == groups(same))) + 1;
        end
    end
    group = groups(old+1:end);
    index = indices(old+1:end);
end
