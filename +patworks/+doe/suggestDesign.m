function [suggestion, families] = suggestDesign(schema, options)
    %suggestDesign - Suggest a type of plan and a number of runs
    %   S = patworks.doe.suggestDesign(SCHEMA, Goal=G) suggests how to plan an
    %   experiment with the factors in SCHEMA: the family of the design, the
    %   model, the number of runs, center runs and repeats. Use it when you know
    %   what you want to learn but not which plan does it. S.Options holds the
    %   options of patworks.doe.design:
    %       settings = namedargs2cell(S.Options);
    %       plan = patworks.doe.design(SCHEMA, settings{:}, Seed=1);
    %
    %   S = patworks.doe.suggestDesign(SCHEMA, ..., Family=F, NumRuns=N) keeps
    %   what you have already decided and chooses the rest to go with it.
    %
    %   [S, FAMILIES] = patworks.doe.suggestDesign(...) also says for every
    %   family of design whether it suits these factors, and why not.
    %
    %   Inputs:
    %       SCHEMA - patworks.doe.FactorSchema
    %
    %   Options (what is left out follows the rule in Notes):
    %       Goal          - "predict" (default): predict well over the whole
    %                       region; "optimize": find the best settings;
    %                       "screen": find out which factors matter
    %       Family        - family of the design, see design (default "" =
    %                       suggested)
    %       Model         - "linear", "interactions", "quadratic" or
    %                       "purequadratic" (default "" = suggested)
    %       NumRuns       - total number of runs (default [] = suggested)
    %       CenterPoints  - number of center runs (default [] = suggested)
    %       Replicates    - how often the plan is repeated (default [] =
    %                       suggested)
    %       NumBlocks     - number of blocks, such as days or lots, over which
    %                       the runs are divided (default 1)
    %       BlockEffects  - "fixed" (default) or "random", see design; used
    %                       with two or more blocks
    %       HardToChange  - names of factors that are costly to change (default
    %                       none). The plan then sets them once per group of
    %                       runs (split plot)
    %       NumWholePlots - number of these groups (default [] = suggested)
    %       ConstraintFcn - @(runs) logical column of allowed settings (default
    %                       none), see linearConstraint
    %       Generators    - for Family="fractional-factorial" (default "" = a
    %                       standard fraction, for 3 to 11 factors)
    %       MaxCandidates - largest number of candidate settings (default 50000)
    %
    %   Result:
    %       S - struct with
    %           Goal      - as given
    %           Family, Model, NumRuns - the suggestion
    %           LeastRuns - fewest runs with which this family can estimate the
    %                       model, for the settings in force
    %           NumTerms  - number of terms of the model
    %           Reason    - why this plan (string)
    %           Options   - struct of design options, complete except for Seed
    %                       and the assumed WholePlotVarianceRatio and
    %                       BlockVarianceRatio
    %       FAMILIES - table with one row per family: Family, Available, Model
    %                  (as given, else the one that suits the family),
    %                  LeastRuns, SuggestedRuns (NaN when not available) and
    %                  Reason (what the family does, or why it is not
    %                  available). A given NumRuns is not used here
    %
    %   Notes:
    %       The rule, first line that applies. Special means: mixture parts, a
    %       hard-to-change factor, blocks, a constraint, or a category with
    %       three or more labels.
    %         one factor to screen: as for "predict"
    %         "predict" or "optimize", two or more factors without mixture
    %           parts, with more candidate settings than MaxCandidates (ten or
    %           more continuous factors, or long lists of Levels): screen first
    %         "optimize", six or more factors, at least one continuous, not
    %           special, unless NumRuns is enough for a "quadratic" model:
    %           screen first
    %         "predict" or "optimize": "i-optimal", "quadratic"
    %         "screen", special: "d-optimal", "linear"
    %         "screen", 2 or 3 factors: "full-factorial", "interactions"
    %         "screen", 4 to 48 factors, at least one continuous:
    %           "definitive-screening", "purequadratic"
    %         "screen", categories with two labels only: "plackett-burman",
    %           "linear"
    %       A given Model that the plan of a screening line cannot estimate, or
    %       a given NumRuns, gives a "d-optimal" plan instead. A given
    %       "interactions" or "quadratic" model is never replaced by screening.
    %
    %       An optimal plan gets min(7,P+4) runs more than the model has terms
    %       (P factors). Fewer make every interval wide, more help slowly. Three
    %       of the runs are center runs, where a center exists, so that at least
    %       two degrees of freedom show the scatter of repeated runs. Plans from
    %       a table are repeated until at least 3 runs are left to judge the
    %       scatter.
    %
    %       With blocks there is one run more per further block and no center
    %       run: a setting repeated once in every block measures the blocks, not
    %       the scatter. Center runs that you ask for stand together in the last
    %       block. A hard-to-change factor gets four groups more than its own
    %       terms need, and at least two runs per group.
    %
    %       A continuous factor with two listed settings (Levels) gets no
    %       squared term: Options.Terms then holds the terms, and the reason
    %       says so. LeastRuns is about estimation only; a plan of that size
    %       leaves few or no runs to judge the scatter.
    %
    %       When no plan fits, the error patworks:doe:NoSuggestion says what is
    %       in the way, and patworks:doe:RunBudget how many runs are needed.
    %
    %       For a "d-optimal" plan without blocks and groups you can add
    %       PotentialTerms (see design), to keep possible interactions out of
    %       the way of the main effects.
    %
    %   References:
    %       Goos, P. and Jones, B. (2011). Optimal Design of Experiments. Wiley
    %         (I-optimal plans to predict, D-optimal plans to screen).
    %       Jones, B. and Nachtsheim, C.J. (2011). A class of three-level
    %         designs for definitive screening in the presence of second-order
    %         effects. J. Quality Technology 43, 1-15.
    %       Fries, A. and Hunter, W.G. (1980). Minimum aberration 2^(k-p)
    %         designs. Technometrics 22, 601-608 (standard fractions).
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH","Time"], Bounds=[40 80; 5 8; 10 60]);
    %       [s, families] = patworks.doe.suggestDesign(factors, Goal="predict");
    %       s.Reason
    %       settings = namedargs2cell(s.Options);
    %       plan = patworks.doe.design(factors, settings{:}, Seed=1);   % 17 runs
    %       families(:, ["Family","Available","SuggestedRuns","Reason"])
    %
    %   See also design, FactorSchema, linearConstraint, predictionError, designPower
    arguments
        schema (1,1) patworks.doe.FactorSchema
        options.Goal {mustBeTextScalar,mustBeMember(options.Goal, ...
            ["screen","predict","optimize"])} = "predict"
        options.Family {mustBeTextScalar,mustBeMember(options.Family, ...
            ["","full-factorial","fractional-factorial","plackett-burman", ...
            "definitive-screening","central-composite","box-behnken", ...
            "latin-hypercube","d-optimal","i-optimal","mixture"])} = ""
        options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
            ["","linear","interactions","quadratic","purequadratic"])} = ""
        options.NumRuns {mustBeWholeOrEmpty(options.NumRuns,1)} = []
        options.CenterPoints {mustBeWholeOrEmpty(options.CenterPoints,0)} = []
        options.Replicates {mustBeWholeOrEmpty(options.Replicates,1)} = []
        options.NumBlocks (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
        options.BlockEffects {mustBeTextScalar,mustBeMember(options.BlockEffects, ...
            ["fixed","random"])} = "fixed"
        options.HardToChange = strings(1,0)
        options.NumWholePlots {mustBeWholeOrEmpty(options.NumWholePlots,2)} = []
        options.ConstraintFcn = []
        options.Generators {mustBeTextScalar} = ""
        options.MaxCandidates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 50000
    end
    task = readTask(schema, options);
    [family, model, reason] = chooseFamily(task);
    choice = sizePlan(task, family, model, task.NumRuns);
    if ~isempty(choice.Repeated)
        reason = reason + sprintf(" Every run is done %d times, so that the scatter can be judged.", ...
            choice.Repeated);
    end
    if isscalar(choice.Flat)
        reason = reason + " " + choice.Flat + ...
            " has two settings only, so its curvature cannot be seen.";
    elseif ~isempty(choice.Flat)
        reason = reason + " " + strjoin(choice.Flat, ", ") + ...
            " have two settings only, so their curvature cannot be seen.";
    end
    suggestion = struct('Goal', task.Goal, 'Family', family, 'Model', model, ...
        'NumRuns', choice.NumRuns, 'LeastRuns', choice.LeastRuns, ...
        'NumTerms', choice.NumTerms, 'Reason', reason, 'Options', choice.Options);
    if nargout > 1, families = familyTable(task); end
end

% --- What is asked ----------------------------------------------------------

function task = readTask(schema, options)
    % The options and what the rule needs to know of the factors.
    constraint = options.ConstraintFcn;
    if ~isempty(constraint) && ~isa(constraint, 'function_handle')
        error('patworks:doe:Constraint','ConstraintFcn must be a function handle or empty.');
    end
    hard = hardFactors(schema, options.HardToChange);
    if ~isempty(options.NumWholePlots) && isempty(hard)
        error('patworks:doe:WholePlots', ...
            'NumWholePlots needs HardToChange: the factors that keep one setting in a group of runs.');
    end
    continuous = schema.Types == "continuous";
    category = schema.Types == "categorical";
    mixture = schema.Types == "mixture";
    numSettings = cellfun(@numel, schema.Levels);        % 0: any setting in the bounds
    single = schema.Names(numSettings == 1 & ~mixture);
    if ~isempty(single)
        error('patworks:doe:NoSuggestion', ...
            'A factor needs two or more settings; %s has one.', strjoin(single, ", "));
    end
    numBlocks = double(options.NumBlocks);
    task = struct('Schema', schema, 'Goal', string(options.Goal), ...
        'Family', string(options.Family), 'Model', string(options.Model), ...
        'NumRuns', double(options.NumRuns), 'CenterPoints', double(options.CenterPoints), ...
        'Replicates', double(options.Replicates), 'NumBlocks', numBlocks, ...
        'BlockEffects', string(options.BlockEffects), 'Hard', hard, ...
        'NumWholePlots', double(options.NumWholePlots), ...
        'Generators', strip(string(options.Generators)), ...
        'Limit', double(options.MaxCandidates), 'NumFactors', numel(schema.Names), ...
        'Continuous', continuous, 'NumSettings', numSettings, ...
        'HasMixture', any(mixture), 'Structured', numBlocks > 1 || ~isempty(hard));
    task.ConstraintFcn = constraint;
    task.Special = task.Structured || task.HasMixture || ~isempty(constraint) || ...
        any(numSettings(category) > 2);

    [task.Center, noCenter] = middle(task);
    task.HasCenter = noCenter == "";
    if ~task.HasCenter && ~isempty(task.CenterPoints) && task.CenterPoints > 0
        error('patworks:doe:NoSuggestion', ...
            'This region has no center run: %s. Leave CenterPoints out.', noCenter);
    end

    % The settings among which the optimal families choose: for a mixture with
    % bounds first its vertices, then the lattice, as in design.
    [runs, ~, status] = patworks.doe.internal.candidateGrid(schema, 3, true, task.Limit, "auto");
    task.TooMany = any(status == ["too-large", "lattice-too-large"]);
    task.Bounded = any(schema.Bounds(mixture, :) ~= [0 1], 'all');
    task.Candidates = {runs};
    if task.Bounded
        task.Candidates{2} = patworks.doe.internal.candidateGrid( ...
            schema, 3, true, task.Limit, "lattice");
    end
    for k = 1:numel(task.Candidates)
        runs = task.Candidates{k};
        task.Candidates{k} = runs(patworks.doe.internal.feasibleRuns(constraint, runs), :);
    end
end

function hard = hardFactors(schema, hard)
    if ~(isstring(hard) || ischar(hard) || iscellstr(hard) || ...
            (isnumeric(hard) && isempty(hard)))
        error('patworks:doe:HardToChange','HardToChange must be a list of factor names.');
    end
    hard = reshape(string(hard), 1, []);
    if any(ismissing(hard)) || ~all(ismember(hard, schema.Names)) || ...
            numel(unique(hard)) ~= numel(hard)
        error('patworks:doe:HardToChange','Declare unique known hard-to-change factor names.');
    end
end

function [center, why] = middle(task)
    % One center run, or no row and the reason why there is none.
    schema = task.Schema; why = "";
    off = missingSettings(task, 0);
    if any(schema.Types == "categorical")
        why = "a category has no middle";
    elseif ~isempty(off)
        why = "the listed settings of " + strjoin(off, ", ") + " leave out the middle";
    end
    center = patworks.doe.internal.centerRuns(schema, double(why == ""));
    if any(~patworks.doe.internal.feasibleRuns(task.ConstraintFcn, center))
        why = "the constraint excludes the middle of the region";
        center = center([], :);
    end
end

function names = missingSettings(task, needed)
    % Continuous factors whose listed settings leave out a coded value in the
    % row NEEDED. Without listed settings a factor can take any value.
    schema = task.Schema; missing = false(1, task.NumFactors);
    for k = find(task.Continuous & task.NumSettings > 0)
        codes = 2*(schema.Levels{k}.' - schema.Bounds(k, 1))/diff(schema.Bounds(k, :)) - 1;
        missing(k) = ~all(any(abs(codes - needed) < 1e-9, 1));
    end
    names = schema.Names(missing);
end

% --- The rule ---------------------------------------------------------------

function [family, model, reason] = chooseFamily(task)
    model = task.Model; goal = task.Goal; numFactors = task.NumFactors;
    if task.Family ~= ""
        family = task.Family; reason = purpose(family);
        if model == "", model = usualModel(family, goal, numFactors); end
        return
    end

    before = "";                             % why the question was changed
    mayScreen = any(model == ["", "linear", "purequadratic"]) && numFactors > 1;
    if goal == "screen" && numFactors == 1
        goal = "predict"; before = "With one factor there is nothing to screen. ";
    elseif goal ~= "screen" && mayScreen && task.TooMany && ~task.HasMixture
        goal = "screen";
        before = sprintf("There are more than %d combinations of settings to choose from, " + ...
            "so first find the factors that matter. ", task.Limit);
    elseif goal == "optimize" && mayScreen && numFactors >= 6 && ~task.Special && ...
            any(task.Continuous)
        needed = leastFree(task, size(modelTerms(task, "quadratic"), 1), centerCount(task));
        if isempty(task.NumRuns) || task.NumRuns < needed
            goal = "screen";
            before = sprintf("A plan for a quadratic model in %d factors needs at least %d runs. " + ...
                "Screen first, then optimize the factors that matter. ", numFactors, needed);
        end
    end

    if goal ~= "screen"
        family = "i-optimal"; fallback = "quadratic";
    elseif task.Special
        family = "d-optimal"; fallback = "linear";
    elseif numFactors <= 3
        family = "full-factorial"; fallback = "interactions";
    elseif any(task.Continuous)
        family = "definitive-screening"; fallback = "purequadratic";
    else
        family = "plackett-burman"; fallback = "linear";
    end
    if model == "", model = fallback; end
    reason = purpose(family);
    if goal == "screen" && ~task.Special
        if ~isempty(task.NumRuns) || ~any(model == ["linear", fallback]) || ...
                ~takesFactors(task, family)
            family = "d-optimal"; reason = purpose(family);
            if ~isempty(task.NumRuns)
                reason = extractBefore(reason, strlength(reason)) + ...
                    ", with the number of runs you chose.";
            end
        elseif family == "full-factorial"
            reason = sprintf("With so few factors every combination of low and high fits in %d runs.", ...
                2^numFactors);
        end
    elseif task.Special
        reason = extractBefore(reason, strlength(reason)) + conditions(task) + ".";
    end
    reason = before + reason;
end

function yes = takesFactors(task, family)
    % Whether the runs of a screening family can be written down for the factors.
    if family == "full-factorial"            % no larger than two settings per factor
        yes = all(task.NumSettings(task.Continuous) == 0 | task.NumSettings(task.Continuous) == 2);
        return
    end
    [~, why] = patworks.doe.internal.tableRuns(task.Schema, family, "", MaxCandidates=task.Limit);
    yes = why == "" && isempty(missingSettings(task, usedSettings(family)));
end

function text = conditions(task)
    % What makes a case special, as the end of a sentence.
    parts = strings(1, 0);
    if ~isempty(task.ConstraintFcn) || task.HasMixture, parts(end+1) = "within your limits"; end
    if task.NumBlocks > 1, parts(end+1) = sprintf("in %d blocks", task.NumBlocks); end
    if ~isempty(task.Hard), parts(end+1) = "with few changes of " + strjoin(task.Hard, ", "); end
    text = "";
    if ~isempty(parts), text = " " + strjoin(parts, ", "); end
end

function model = usualModel(family, goal, numFactors)
    % The model that goes with a family that was asked for.
    model = "quadratic";
    switch family
        case "full-factorial"
            model = "interactions";
        case "fractional-factorial"
            model = "linear";
            if numFactors == 5, model = "interactions"; end      % resolution V
        case "definitive-screening"
            model = "purequadratic";
        case "plackett-burman"
            model = "linear";
        case {"d-optimal", "mixture"}
            if goal == "screen", model = "linear"; end
    end
end

function text = purpose(family)
    switch family
        case "full-factorial"
            text = "Runs every combination of the settings.";
        case "fractional-factorial"
            text = "Runs a balanced part of all combinations of low and high; some effects cannot be told apart.";
        case "plackett-burman"
            text = "Shows the main effects of many two-level factors in few runs.";
        case "definitive-screening"
            text = "Finds the factors that matter, and shows curvature, in few runs.";
        case "central-composite"
            text = "Runs every combination of low and high, and the middle of every side, to show curvature.";
        case "box-behnken"
            text = "Uses three settings per factor and leaves out the corners of the region.";
        case "latin-hypercube"
            text = "Spreads the runs over the whole ranges, without a model in mind.";
        case "d-optimal"
            text = "Chooses the runs that estimate the effects best.";
        case "i-optimal"
            text = "Chooses the runs that give the lowest average prediction error over your region.";
        otherwise                            % mixture
            text = "Runs a regular set of blends, crossed with the other factors.";
    end
end

function families = familyTable(task)
    names = ["full-factorial"; "fractional-factorial"; "plackett-burman"; ...
        "definitive-screening"; "central-composite"; "box-behnken"; "latin-hypercube"; ...
        "mixture"; "d-optimal"; "i-optimal"];
    count = numel(names);
    available = false(count, 1); least = NaN(count, 1); suggested = NaN(count, 1);
    models = repmat(task.Model, count, 1); reasons = strings(count, 1);
    for k = 1:count
        if task.Model == "", models(k) = usualModel(names(k), task.Goal, task.NumFactors); end
        try
            choice = sizePlan(task, names(k), models(k), []);
            available(k) = true;
            least(k) = choice.LeastRuns; suggested(k) = choice.NumRuns;
            reasons(k) = purpose(names(k));
        catch problem
            if ~startsWith(problem.identifier, 'patworks:doe:'), rethrow(problem); end
            reasons(k) = string(problem.message);
        end
    end
    columns = ["Family", "Available", "Model", "LeastRuns", "SuggestedRuns", "Reason"];
    families = table(names, available, models, least, suggested, reasons, VariableNames=columns);
end

% --- The size of a plan -----------------------------------------------------

function choice = sizePlan(task, family, model, numRuns)
    % Runs and design options for a family and a model. NUMRUNS is the number
    % the user wants, or []. Raises an error when the family does not fit.
    [terms, flat] = modelTerms(task, model);
    settings = struct('Family', family, 'Model', model);
    if ~isempty(flat), settings.Terms = terms; end               % replaces Model
    if ~isempty(task.ConstraintFcn), settings.ConstraintFcn = task.ConstraintFcn; end
    if task.Limit ~= 50000, settings.MaxCandidates = task.Limit; end
    if any(family == ["d-optimal", "i-optimal"])
        choice = sizeOptimal(task, model, terms, settings, numRuns);
    elseif family == "latin-hypercube"
        checkHypercube(task);
        centers = valueOr(task.CenterPoints, 0);
        choice = sizeFree(task, model, terms, centers, settings, numRuns);
    else
        choice = sizeTable(task, family, model, terms, settings, numRuns);
    end
    choice.NumTerms = size(terms, 1);
    choice.Flat = flat;
end

function [terms, flat] = modelTerms(task, model)
    % Exponents of the model, without the square of a factor that has two
    % settings only. FLAT names the factors that lost a square.
    [~, info] = patworks.doe.modelMatrix(task.Schema, task.Center([], :), Model=model);
    terms = info.Terms;
    two = task.Continuous & task.NumSettings == 2;
    lost = any(terms(:, two(info.BasisFactorIndices)) == 2, 2);
    terms = terms(~lost, :);
    flat = strings(1, 0);
    if any(lost), flat = task.Schema.Names(two); end
end

function choice = sizeOptimal(task, model, terms, settings, numRuns)
    centers = centerCount(task);
    candidates = usableCandidates(task, model, terms, centers);
    settings.AvoidDuplicates = false;        % repeated runs show the scatter
    settings.NumStarts = 10;
    if task.Structured
        choice = sizeStructured(task, model, candidates, centers, settings, numRuns);
    else
        choice = sizeFree(task, model, terms, centers, settings, numRuns);
    end
end

function centers = centerCount(task)
    % Center runs of a searched plan.
    centers = task.CenterPoints;
    if isempty(centers), centers = 3*double(task.HasCenter && ~task.Structured); end
end

function [least, replicates] = leastFree(task, numTerms, centers)
    % Fewest independent runs that estimate NUMTERMS terms. All center runs
    % together carry one term.
    replicates = valueOr(task.Replicates, 1);
    least = replicates*(numTerms - min(centers, 1)) + centers;
end

function candidates = usableCandidates(task, model, terms, centers)
    % The candidate settings, checked to be enough for the model.
    if task.TooMany
        error('patworks:doe:NoSuggestion', ...
            ['The factors have more than MaxCandidates (%d) combinations of candidate settings. ' ...
            'Study fewer factors at a time, or list two settings (Levels) for some of them.'], ...
            task.Limit);
    end
    schema = task.Schema;
    middleRow = zeros(0, size(terms, 1));
    if centers > 0, middleRow = patworks.doe.modelMatrix(schema, task.Center, Terms=terms); end
    for k = 1:numel(task.Candidates)
        runs = task.Candidates{k};
        if isempty(runs), continue; end
        [matrix, info] = patworks.doe.modelMatrix(schema, runs, Terms=terms);
        if patworks.doe.internal.modelRank([matrix; middleRow], schema) == size(terms, 1)
            candidates = struct('Runs', runs, 'Index', (1:height(runs)).', 'Matrix', matrix, ...
                'FixedMatrix', matrix([], :), 'ModelInfo', info);
            return
        end
    end
    if all(cellfun(@isempty, task.Candidates))
        error('patworks:doe:NoSuggestion','No candidate setting meets every limit.');
    end
    if ~isempty(task.ConstraintFcn), refuseFewSettings(task, model, terms, info); end
    error('patworks:doe:NoSuggestion','The allowed settings cannot estimate %s.', modelName(model));
end

function choice = sizeFree(task, model, terms, centers, settings, numRuns)
    % Independent runs whose number can be chosen.
    numTerms = size(terms, 1);
    [least, replicates] = leastFree(task, numTerms, centers);
    if isempty(numRuns)
        searched = numTerms + spareRuns(task) - centers;
        numRuns = max(least, replicates*ceil(searched/replicates) + centers);
    end
    if numRuns < least
        parts = [counted(centers, "center run", 1), counted(replicates, "replicate", 2)];
        refuseRuns(task, model, numTerms, parts, least);
    end
    if mod(numRuns - centers, replicates) ~= 0
        error('patworks:doe:RunBudget', ...
            '%d runs without the %d center runs cannot be divided into %d equal replicates.', ...
            numRuns, centers, replicates);
    end
    settings.NumRuns = numRuns; settings.CenterPoints = centers; settings.Replicates = replicates;
    choice = struct('NumRuns', numRuns, 'LeastRuns', least, 'Options', settings, 'Repeated', []);
end

function choice = sizeStructured(task, model, candidates, centers, settings, numRuns)
    % Runs in blocks, in groups with one setting of the hard-to-change factors,
    % or both.
    numTerms = size(candidates.Matrix, 2); numBlocks = task.NumBlocks;
    contrasts = 0;                           % fixed block effects are fitted, too
    if task.BlockEffects == "fixed", contrasts = numBlocks - 1; end
    if ~isempty(task.Replicates) && task.Replicates > 1
        error('patworks:doe:NoSuggestion', ...
            ['With blocks or groups of runs the search chooses repeats itself; raise NumRuns ' ...
            'instead of Replicates.']);
    end
    if centers > 0 && ~isempty(task.Hard)
        error('patworks:doe:NoSuggestion', ...
            ['With a hard-to-change factor the search repeats runs itself, inside and between ' ...
            'groups; leave CenterPoints out.']);
    end
    least = max(numTerms + contrasts + max(centers - 1, 0), numBlocks);
    wanted = numTerms + spareRuns(task) + numBlocks - 1;
    plots = task.NumWholePlots;
    if ~isempty(task.Hard)
        numHard = hardTerms(task, candidates);
        leastPlots = max(numHard + contrasts, numBlocks);
        if ~isempty(plots) && plots < leastPlots
            others = "";
            if numBlocks > 1, others = sprintf(" in %d blocks", numBlocks); end
            error('patworks:doe:WholePlots', ...
                ['%s has %d terms in the hard-to-change factors alone; a plan%s needs at least ' ...
                '%d groups of runs.'], capital(modelName(model)), numHard, others, leastPlots);
        end
        given = ~isempty(plots);
        if given
            least = max(least, plots);
        else                                 % the same number in every block
            plots = numBlocks*ceil((numHard + 4 + numBlocks - 1)/numBlocks);
        end
        if isempty(numRuns)
            numRuns = plots*max(2, ceil(wanted/plots));
        elseif ~given && 2*plots > numRuns   % two runs per group, if possible
            plots = max(leastPlots, numBlocks*floor(numRuns/(2*numBlocks)));
        end
        settings.HardToChange = task.Hard;
        settings.NumWholePlots = plots;
    elseif isempty(numRuns)
        numRuns = max(wanted, least);
    end
    if numRuns < least
        parts = [counted(centers, "center run", 1), counted(contrasts + 1, "block", 2)];
        if ~isempty(task.NumWholePlots), parts = [parts, counted(plots, "group", 1)]; end
        refuseRuns(task, model, numTerms, parts, least);
    end
    settings.NumRuns = numRuns; settings.CenterPoints = centers;
    if numBlocks > 1
        sizes = floor(numRuns/numBlocks) + double((1:numBlocks).' <= mod(numRuns, numBlocks));
        if centers > 0 && sizes(end) < centers + 2
            error('patworks:doe:NoSuggestion', ...
                ['The %d center runs stand together in the last block, which has %d runs and ' ...
                'needs %d. Raise NumRuns, or leave CenterPoints out.'], ...
                centers, sizes(end), centers + 2);
        end
        settings.Blocks = repelem((1:numBlocks).', sizes);
        settings.BlockEffects = task.BlockEffects;
    end
    choice = struct('NumRuns', numRuns, 'LeastRuns', least, 'Options', settings, 'Repeated', []);
end

function count = hardTerms(task, candidates)
    % Terms in the hard-to-change factors alone, the constant included, counted
    % as design counts them.
    none = candidates.Runs([], :);
    fixed = struct('Runs', none, 'WholePlot', zeros(0, 1), 'NumPlots', 0, ...
        'Open', false(0, 1), 'Names', strings(0, 1));
    groups = patworks.doe.internal.structuredCandidates(task.Schema, candidates, fixed, ...
        task.Hard, @(runs) true(height(runs), 1));
    count = groups.NumHardTerms;
end

function choice = sizeTable(task, family, model, terms, settings, numRuns)
    % Families whose runs are written down: only repeats and center runs can be
    % chosen, and the size of a Plackett-Burman plan.
    if task.Structured
        error('patworks:doe:NoSuggestion', ...
            'Blocks and groups of runs are planned by the d-optimal and i-optimal families only.');
    end
    used = usedSettings(family);
    off = missingSettings(task, used);
    if ~isempty(off)
        range = "the low and high end of every range";
        if any(used == 0), range = "the low end, the middle and the high end of every range"; end
        error('patworks:doe:NoSuggestion', ...
            'It uses %s; the listed settings of %s leave some out.', range, strjoin(off, ", "));
    end
    centers = task.CenterPoints;
    if isempty(centers)
        centers = 3*double(task.HasCenter && any(family == ["full-factorial", ...
            "fractional-factorial", "central-composite", "box-behnken"]));
    end
    replicates = task.Replicates;
    generators = ""; points = "lattice"; requested = [];
    if family == "fractional-factorial"
        generators = task.Generators;
        if generators == ""
            generators = patworks.doe.internal.standardGenerators(task.NumFactors);
        end
        if generators == ""
            error('patworks:doe:NoSuggestion', ...
                'No standard fraction is listed for %d factors; give Generators.', task.NumFactors);
        end
        settings.Generators = generators;
    elseif family == "mixture" && task.Bounded
        points = "vertices";                 % the lattice can miss a bounded region
        settings.MixturePoints = points;
    elseif family == "plackett-burman" && ~isempty(numRuns)
        replicates = valueOr(replicates, 1);
        requested = (numRuns - centers)/replicates;
    elseif family == "plackett-burman" && isempty(task.ConstraintFcn)
        sizes = 8:4:48;                      % at least three runs more than terms
        requested = sizes(find(sizes >= min(task.NumFactors + 4, 48), 1));
    end
    [runs, why, ~, problem] = patworks.doe.internal.tableRuns(task.Schema, family, generators, ...
        NumRuns=requested, MixturePoints=points, MaxCandidates=task.Limit);
    if why ~= ""
        if any(problem.identifier == ["patworks:doe:Generators", "patworks:doe:RunBudget"])
            throw(problem);                  % a given value is wrong
        end
        error('patworks:doe:NoSuggestion','%s', why);
    end
    runs = runs(patworks.doe.internal.feasibleRuns(task.ConstraintFcn, runs), :);
    count = height(runs);
    if count == 0
        error('patworks:doe:NoSuggestion','No run of this plan meets every limit.');
    end
    needed = double(~estimates(task, runs, terms));      % 1: only with a center run
    if needed && ~(task.HasCenter && estimates(task, [runs; task.Center], terms))
        error('patworks:doe:NoSuggestion','It cannot estimate %s.', modelName(model));
    end
    if isempty(task.CenterPoints)
        centers = max(centers, needed);
    elseif centers < needed
        error('patworks:doe:NoSuggestion', ...
            'It needs a center run to estimate %s; CenterPoints is 0.', modelName(model));
    end
    numTerms = size(terms, 1); repeated = [];
    if isempty(replicates)
        replicates = max(1, ceil((3 + numTerms - centers)/count));
        if replicates > 1, repeated = replicates; end
    end
    total = replicates*count + centers;
    if ~isempty(numRuns) && numRuns ~= total
        error('patworks:doe:RunBudget', ...
            ['The size of a %s plan follows from the factors: %d runs here. Use Replicates or ' ...
            'CenterPoints, or an optimal plan.'], family, total);
    end
    if family == "plackett-burman" && isempty(task.ConstraintFcn)
        count = smallestPlackettBurman(task, terms, count);
    end
    least = valueOr(task.Replicates, 1)*count + max(valueOr(task.CenterPoints, 0), needed);
    settings.CenterPoints = centers; settings.Replicates = replicates;
    if ~isempty(requested), settings.NumRuns = total; end
    choice = struct('NumRuns', total, 'LeastRuns', least, 'Options', settings, ...
        'Repeated', repeated);
end

function used = usedSettings(family)
    % Coded settings that a family needs of every continuous factor.
    used = zeros(1, 0);
    if any(family == ["fractional-factorial", "plackett-burman"])
        used = [-1 1];
    elseif any(family == ["central-composite", "box-behnken", "definitive-screening"])
        used = [-1 0 1];
    end
end

function smallest = smallestPlackettBurman(task, terms, count)
    % Fewest runs of this family that estimate the model; COUNT runs do.
    for smallest = 8:4:count
        if smallest <= task.NumFactors, continue; end
        runs = patworks.doe.internal.tableRuns(task.Schema, "plackett-burman", "", NumRuns=smallest);
        if estimates(task, runs, terms), return; end
    end
end

function checkHypercube(task)
    why = "";
    if task.Structured
        why = "Blocks and groups of runs are planned by the d-optimal and i-optimal families only.";
    elseif ~all(task.Continuous)
        why = "This family takes continuous factors only.";
    elseif any(task.NumSettings > 0)
        why = "It spreads the runs over the whole ranges, not over listed settings.";
    elseif ~isempty(task.ConstraintFcn)
        why = "A constraint removes some of its runs, so their number cannot be kept.";
    end
    if why ~= "", error('patworks:doe:NoSuggestion','%s', why); end
end

function yes = estimates(task, runs, terms)
    yes = height(runs) >= size(terms, 1) && patworks.doe.internal.modelRank( ...
        patworks.doe.modelMatrix(task.Schema, runs, Terms=terms), task.Schema) == size(terms, 1);
end

function count = spareRuns(task)
    % Runs beyond the terms of the model, to judge the scatter and the fit.
    count = min(7, task.NumFactors + 4);
end

% --- Words ------------------------------------------------------------------

function refuseRuns(task, model, numTerms, parts, least)
    % Name the numbers, so that the user can correct them.
    condition = "";
    if ~isempty(parts), condition = "with " + strjoin(parts, " and ") + " "; end
    error('patworks:doe:RunBudget', ...
        '%s in %s has %d terms; %sthe plan needs at least %d runs.', capital(modelName(model)), ...
        counted(task.NumFactors, "factor", 1), numTerms, condition, least);
end

function refuseFewSettings(task, model, terms, info)
    % Name the first continuous factor of which the limits leave fewer
    % settings than the model needs: two for a slope, three for a square.
    for k = find(task.Continuous)
        used = info.BasisFactorIndices == k;
        needed = 1 + max(terms(:, used), [], 'all');
        name = task.Schema.Names(k);
        left = cellfun(@(runs) runs.(name), task.Candidates, 'UniformOutput', false);
        left = unique(vertcat(left{:}));
        if numel(left) >= needed, continue; end
        remedy = "Set the range of " + name + " to the allowed part instead";
        if task.NumSettings(k) > 0, remedy = "List other settings of " + name; end
        if needed == 3 && numel(left) == 2
            remedy = remedy + ", or choose a model without squares";
        end
        error('patworks:doe:NoSuggestion', ...
            'The limits leave only %s of %s to choose from (%s); %s needs %d. %s.', ...
            counted(numel(left), "setting", 1), name, ...
            strjoin(compose("%.6g", left).', " and "), modelName(model), needed, remedy);
    end
end

function text = counted(number, noun, lowest)
    % "3 center runs"; no text below LOWEST.
    text = strings(1, 0);
    if number < lowest, return; end
    text = sprintf("%d %s", number, noun);
    if number > 1, text = text + "s"; end
end

function text = modelName(model)
    text = "a " + model + " model";
    if model == "interactions", text = "a model with interactions"; end
    if model == "purequadratic", text = "a model with squares"; end
end

function text = capital(text)
    text = upper(extractBefore(text, 2)) + extractAfter(text, 1);
end

function value = valueOr(value, default)
    if isempty(value), value = default; end
end

function mustBeWholeOrEmpty(value, lowest)
    %mustBeWholeOrEmpty - [] or one integer of at least LOWEST
    if isempty(value), return; end
    mustBeNumeric(value); mustBeReal(value); mustBeScalarOrEmpty(value);
    mustBeFinite(value); mustBeInteger(value); mustBeGreaterThanOrEqual(value,lowest);
end
