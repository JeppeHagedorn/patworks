function next = suggestRuns(experiment, results, options)
    %suggestRuns - Suggest which run to make next, and say when to stop
    %   NEXT = patworks.doe.suggestRuns(PLAN, RESULTS, Goals=G) reads the results
    %   that are there, says what to do now, and suggests the next runs. Make
    %   them, add them to the plan with addRuns, and ask again. Use it when runs
    %   come one after another or in small rounds and only the best setting
    %   matters.
    %
    %   NEXT = patworks.doe.suggestRuns(FACTORS, [], Goals=G) suggests the first
    %   runs for a FactorSchema, spread evenly.
    %
    %   Inputs:
    %       PLAN    - struct from design, addRuns, or the third output of
    %                 joinResults, which also knows the state of every run and the
    %                 setting that was really used
    %       FACTORS - patworks.doe.FactorSchema. With results give their settings
    %                 as Runs. There is no advice to stop without a plan
    %       RESULTS - table of joinResults, matched by RunID; runs may be missing.
    %                 Or a matrix with one row per run in standard order and one
    %                 column per response. NaN is no result, [] no result at all
    %
    %   Options:
    %       Goals          - required: one per response, or one for all:
    %                        "maximize", "minimize", "target", "limit" or "none",
    %                        as in findBestSetting. Responses with "none" are left
    %                        out of the model and of the result
    %       Limits, Targets, Importance - as in findBestSetting (default [])
    %       ResponseNames  - names, used in all texts; with a table the columns to
    %                        take (default [], all columns, or "Y1", "Y2", ...)
    %       ResponseUnits  - unit per response for the texts (default [], the
    %                        VariableUnits of the table, or none)
    %       NumRuns        - runs per round, 0 to 20 (default 1). 0 only judges.
    %                        The first runs always come together
    %       GapRun         - true (default): in a round of 3 or more runs the last
    %                        one fills the largest gap between all runs, in case
    %                        there is a second peak. Only with one response to
    %                        maximize or minimize and no limits; see Notes
    %       IgnoreAdvice   - true to get NumRuns runs also when the status is
    %                        "wait" or "stop" (default false)
    %       MaxRuns        - all runs you can afford, with those made, waiting and
    %                        failed (default [], no maximum)
    %       WorthwhileGain - smallest improvement that is worth more runs to you,
    %                        in the unit of the response; with several goals one
    %                        number per response, NaN where there is no goal.
    %                        Default []: the chance is shown for the scatter of one
    %                        run, and there is no advice to stop
    %       LimitChance    - chance with which the recommended setting must keep
    %                        all limits (default 0.8)
    %       ConstraintFcn  - condition on the settings, as in findBestSetting. The
    %                        one that the plan stores counts too (default [])
    %       Hold           - table with one row, or struct: factors that keep this
    %                        value in all suggested runs. The recommended setting
    %                        still refers to the whole region (default [], none)
    %       OnlyLevels     - true, or factor names: only the declared numeric
    %                        Levels can be set (default false)
    %       Runs           - table of the settings made, one row per run (default
    %                        [], from the plan)
    %       RunStates      - "", "made", "failed", "withdrawn" or "skipped" per run
    %                        (default [], from the plan)
    %       Blocks         - block label per run, such as the day (default [],
    %                        from the plan), or "none": no shifts between blocks
    %       Round, Step    - rounding to values that can be set, as in
    %                        findBestSetting (default true and [])
    %       Confidence     - level of the ranges (default 0.95)
    %       ProgressFcn    - function that gets a struct with Phase ("fit" or
    %                        "search"), Run, NumRuns and Step, and returns true to
    %                        stop (default [])
    %
    %   Result:
    %       Status       - "start"    make the first runs
    %                      "wait"     add results first
    %                      "continue" make the suggested runs
    %                      "stop"     little more is to be expected
    %                      "budget"   MaxRuns is reached, or leaves too few
    %                                 results for a model
    %       Advice       - the same in words, with the reasons
    %       Settings     - table with one row per suggested run, no rows with
    %                      "wait", "stop" and "budget". You may change it before
    %                      addRuns
    %       Details      - table per suggested run: Kind ("start", "refine" near
    %                      the recommended setting, "explore" farther from it,
    %                      "repeat", or "spread" for the run in the largest gap),
    %                      Gain (expected improvement; see Notes), LimitChance,
    %                      Reason
    %       Predicted, Lower, Upper - runs by responses: prediction and range of
    %                      one new run; NaN for first runs
    %       Best         - the setting recommended now: struct with Setting,
    %                      Predicted, Lower, Upper (one new run), LimitChance (all
    %                      limits, for the average of many runs), NewRunLimitChance
    %                      (for one run), LimitsMet (is LimitChance as high as
    %                      asked for?), AtBound (factors at an end of their range)
    %                      and AtUpperBound. Setting has no rows without a model
    %       Stop         - struct with Chance (that nothing is better than Best by
    %                      more than WorthwhileGain), WorthwhileGain (per
    %                      response), GainIsGiven, Previous (Chance before the last
    %                      round; NaN if there is none for the same question),
    %                      Advised, and WhyNot (what is in the way of any advice)
    %       ModelCheck   - table per response: NumRuns, RunSD (scatter of one run),
    %                      BlockSD (of the shifts between blocks), Error and R2 (each
    %                      run predicted from the others), QuadraticError,
    %                      QuadraticR2, QuadraticRunsNeeded and QuadraticServes ("yes",
    %                      "no", "cannot judge") for a second-order model,
    %                      LargestResidualRun and LargestResidual (in standard
    %                      deviations)
    %       RangeCheck   - table per round and response: were the results like the
    %                      prediction? NumRuns, Distance, PValue, Counts, IsUnlike
    %       Confirmation - table of confirmRuns for the last round of the type
    %                      "confirmation", against a model of the runs before it.
    %                      NumRuns is 0 for a response that has no result yet
    %       Progress     - table per run with a result, in the order made: RunID,
    %                      RoundNumber, LimitsMet, BestSoFar (by results alone)
    %       Model        - fitted GaussianProcessModel; [] with "start" and
    %                      without enough results
    %       Question     - what was asked: Goals, Limits, Targets, Importance,
    %                      LimitChance, WorthwhileGain, ResponseNames,
    %                      ResponseUnits, Condition and OnlyLevels (names of the
    %                      factors bound to their levels). Two rounds count as two
    %                      in a row only if this is the same
    %       NumOldRuns   - runs that are there already: made, waiting, failed or
    %                      withdrawn
    %       Remarks      - more remarks that have no room in Advice (string column)
    %       ConstraintFcn, Hold - as used
    %       ScaleEnds    - with several goals the ends of the desirability
    %       NumEvaluated - settings that were scored
    %       Scope        - what the result does not promise
    %
    %   Notes:
    %       Plan or suggestions? Decide before the first run. Take a plan for a
    %       second-order model (suggestDesign) if you can make at least 5 runs more
    %       than it has terms, all at once, and expect about one bend per factor,
    %       or if you need effects. Take suggestRuns if runs come in small rounds
    %       anyway and ridges, plateaus or several peaks are plausible. In
    %       simulations both were equal on second-order surfaces, the plan slightly
    %       better at low noise; suggestRuns was much better on curved ridges and
    %       two peaks, and worse by more than 5 % of the range in 7 % of all cases.
    %       Suggested runs crowd near the best setting. They give no effects and no
    %       evidence for a design space.
    %
    %       When to stop. "stop" needs a WorthwhileGain and a Chance of at least
    %       0.95 in two rounds in a row, with results in between. It is given only
    %       for kinds of question that were tested: one response to maximize or
    %       minimize, limits on at most one other, up to 6 factors, up to 3 with
    %       limits. It is a judgement of the model and no proof. In simulations
    %       without limits and with a gain of 10 % of the range 5 to 10 of 100 such
    %       stops were wrong (one run at a time, or rounds of 3), and fewer than 5
    %       of 100 when every round of 3 had a gap run. Most of them had missed a
    %       second peak, often with a large loss. With a limit, rounds of
    %       several runs and shifts between days were not tested. With a gain below
    %       the scatter of one run the advice hardly ever comes; then MaxRuns ends
    %       the work.
    %       Details.Gain ranks runs. It is no rule for stopping. Always confirm Best
    %       with new runs.
    %
    %       Gap run. The last run of a round of 3 or more is placed where it brings
    %       the region closest to its nearest run (Kind "spread"). It follows no
    %       result, so its Gain is often small; make it all the same. In simulations
    %       (488 problems, rounds of 3) it made false stops rarer, 5 of 184 against
    %       18 of 238, and cost one or two runs more before stopping. The gain came
    %       from 288 surfaces of the kinds for which it was developed; on 200
    %       others none was seen (2 of 66 against 1 of 80).
    %       The setting found was as good on average, but about 1 % of the range
    %       worse on surfaces with one skewed peak. A narrow peak can still lie in a
    %       gap. Larger rounds have one gap run too, which was not tested. With
    %       limits, a target, several goals, or rounds of 1 or 2 runs there is none.
    %       You may change GapRun from round to round.
    %
    %       Fewer results than 5, or one more than there are factors, are too few
    %       for a model. The first runs are max(6, 2p+2) for p factors, a mixture
    %       counted as its parts minus one. With MaxRuns they are at most half of
    %       it, but enough for a model.
    %
    %       Runs without a result are waiting: no new run is placed near them, and
    %       they count in MaxRuns. If a run will not be made, write skipped into the
    %       column State of the sheet; if it gave nothing usable, failed: nothing is
    %       then suggested within 2 % of the range of it. A withdrawn result is not
    %       used. If no run of the last round has a result, the status is "wait",
    %       so that a script can be run twice without harm.
    %
    %       Days. Every block of the plan gets its own shift, the same for all
    %       settings of the block. addRuns makes every round a new block.
    %
    %       The recommended setting has the best expected value among those that
    %       keep all limits with LimitChance. For a target it is the setting with
    %       the smallest expected distance, not just any with its mean on target.
    %       Responses count as independent at a setting. With limits a run that
    %       breaks one counts as no improvement in Gain. With several goals Gain is
    %       a step of the desirability, with limits only a share of the range.
    %
    %       The ranges are somewhat too narrow with few, noisy runs: a range of 95 %
    %       held 86 to 92 % in simulations. Simulated were 2 to 6 factors, 5 to 36
    %       runs, one or two responses and one category with three labels. More is
    %       allowed but not tested. The scatter is taken to be the same everywhere.
    %
    %       The same data give the same answer, and the random numbers of your
    %       session do not change. A call takes from a few seconds to a minute.
    %       Plans with whole plots are refused; keep a hard-to-change factor fixed
    %       for a batch with Hold instead.
    %
    %   Method: noisy expected improvement on the log scale with a Gaussian
    %   process per response (GaussianProcessModel). The runs of a round are chosen
    %   one after the other, each counting as made for the next.
    %
    %   Errors:
    %       patworks:doe:SuggestInput   - PLAN, Runs or RunStates cannot be used
    %       patworks:doe:ResultsMissing - runs had results before and have none now
    %       patworks:doe:RunBudget      - MaxRuns is too small for a model
    %       patworks:doe:GoalSettings   - goals, limits, targets, gain or steps do
    %                                     not fit
    %       patworks:doe:SearchFactors  - Hold or OnlyLevels cannot be used
    %       patworks:doe:MixedModelNotSupported - a plan with whole plots
    %       patworks:doe:SearchStopped  - ProgressFcn returned true
    %
    %   References:
    %       Letham, B., Karrer, B., Ottoni, G. and Bakshy, E. (2019). Constrained
    %         Bayesian optimization with noisy experiments. Bayesian Analysis 14,
    %         495-519.
    %       Ament, S., Daulton, S., Eriksson, D., Balandat, M. and Bakshy, E.
    %         (2023). Unexpected improvements to expected improvement for Bayesian
    %         optimization. Advances in Neural Information Processing Systems 36.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[40 80; 5 8]);
    %       next = patworks.doe.suggestRuns(factors, [], Goals="maximize");
    %       plan = patworks.doe.addRuns(factors, next);
    %       runs = plan.PhysicalRuns;
    %       yield = 90 - 0.02*(runs.Temperature - 62).^2 - 6*(runs.pH - 6.4).^2;
    %       results = table(plan.RunIDs, round(yield, 1), VariableNames=["RunID","Yield"]);
    %       next = patworks.doe.suggestRuns(plan, results, Goals="maximize", ...
    %           ResponseUnits="%", WorthwhileGain=1, NumRuns=2);
    %       next.Advice
    %       next.Settings
    %       next.Best.Setting
    %       plan = patworks.doe.addRuns(plan, next);
    %
    %   See also addRuns, joinResults, findBestSetting, confirmRuns, suggestDesign,
    %   patworks.doe.GaussianProcessModel
    arguments
        experiment
        results
        options.Goals = []
        options.Limits = []
        options.Targets = []
        options.Importance = []
        options.ResponseNames = []
        options.ResponseUnits = []
        options.NumRuns (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, ...
            mustBeInRange(options.NumRuns, 0, 20)} = 1
        options.GapRun (1,1) logical = true
        options.IgnoreAdvice (1,1) logical = false
        options.MaxRuns = []
        options.WorthwhileGain = []
        options.LimitChance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.LimitChance, 0), mustBeLessThan(options.LimitChance, 1)} = 0.8
        options.ConstraintFcn = []
        options.Hold = []
        options.OnlyLevels = false
        options.Runs = []
        options.RunStates = []
        options.Blocks = []
        options.Round (1,1) logical = true
        options.Step = []
        options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.ProgressFcn = []
    end
    if ~isempty(options.ProgressFcn) && ~isa(options.ProgressFcn, 'function_handle')
        error('patworks:doe:ProgressFcn', 'ProgressFcn must be a function handle.');
    end
    % What was asked, and what is there. "record" holds one row per run.
    record = recordOf(experiment, options);
    schema = record.Schema;
    condition = patworks.doe.internal.planConstraint(experiment, options.ConstraintFcn);
    [y, names, units, hasValue] = measuredValues(results, record, options);
    goals = patworks.doe.internal.goalSettings(options, size(y, 2));
    gain = worthwhileGain(options.WorthwhileGain, goals);
    state = statesOf(record.States, hasValue, record.RunIDs);
    y(ismember(state, ["failed", "withdrawn", "skipped"]), :) = NaN;
    isUsed = goals.Kind ~= "none";
    y = y(:, isUsed);
    names = names(isUsed);
    units = units(isUsed);
    gain = gain(isUsed);
    goals = patworks.doe.internal.goalSettings(struct('Goals', goals.Kind(isUsed), ...
        'Limits', goals.Limits(isUsed, :), 'Targets', goals.Targets(isUsed), ...
        'Importance', goals.Importance(isUsed)), nnz(isUsed));
    question = struct('Goals', goals.Kind, 'Limits', goals.Limits, 'Targets', goals.Targets, ...
        'Importance', goals.Importance, 'LimitChance', double(options.LimitChance), ...
        'WorthwhileGain', gain, 'ResponseNames', names, 'ResponseUnits', units, ...
        'Condition', conditionText(experiment, options.ConstraintFcn));

    % How many runs a model needs, how many come first, how many are left.
    [~, ~, space] = patworks.doe.internal.processCoordinates(schema, zeros(0, numel(schema.Names)));
    needed = space.MinRuns;
    maxRuns = runBudget(options.MaxRuns, space);
    numFirst = max(6, 2*space.NumFactors + 2);
    if ~isempty(maxRuns), numFirst = max(needed, min(numFirst, floor(maxRuns/2))); end
    numUsed = nnz(state ~= "skipped");
    room = Inf;
    if ~isempty(maxRuns), room = max(maxRuns - numUsed, 0); end

    % Results so far, and those that can still come. The last round counts as
    % waiting when it has no result but at least one is still to come.
    isOpen = ismember(state, ["", "made"]);
    counts = sum(~isnan(y), 1);
    reachable = min(counts + sum(isnan(y) & isOpen, 1));
    hasResult = any(~isnan(y), 2);
    isLast = record.RoundNumber == max([record.RoundNumber(state ~= "skipped"); -Inf]);
    isWaiting = any(isLast) && ~any(hasResult(isLast)) && any(isOpen(isLast));

    % Where runs may lie: REGION is all of it, NEAR what Hold leaves.
    region = patworks.doe.internal.searchFactors(schema, condition, [], options.OnlyLevels);
    near = region;
    if ~isempty(options.Hold)
        near = patworks.doe.internal.searchFactors(schema, condition, options.Hold, options.OnlyLevels);
    end
    [stepBest, stepRuns] = deal(zeros(1, 0));
    if options.Round
        stepBest = patworks.doe.internal.roundingStep(region.Schema, options.Step);
        stepRuns = patworks.doe.internal.roundingStep(near.Schema, options.Step);
    end
    % Levels also bind the recommended setting, so they belong to the question.
    question.OnlyLevels = schema.Names(region.Schema.Types ~= schema.Types);
    coded = patworks.doe.internal.codeMadeRuns(schema, record.MadeRuns);
    there = coded(state ~= "skipped", :);
    failed = coded(state == "failed", :);

    % The model, the recommended setting and what speaks for or against it.
    numResponses = numel(names);
    numEvaluated = 0;
    model = [];
    best = noSetting(schema, numResponses);
    stop = struct('Chance', NaN, 'WorthwhileGain', gain, 'GainIsGiven', ~all(isnan(gain)), ...
        'Previous', NaN, 'Advised', false, 'WhyNot', "");
    [check, doubtful] = deal([]);
    [rounds, missed] = patworks.doe.internal.rangeCheck(record, y, names, true(1, numResponses));
    confirmation = noConfirmation();
    [confirmed, confirmedSetting] = deal("");
    isTrusted = true;
    canSearch = false;
    if min(counts) >= needed
        reportFit(options);
        model = patworks.doe.GaussianProcessModel(schema, record.MadeRuns, y, ...
            Blocks=record.Blocks, ResponseNames=names);
        [check, doubtful] = patworks.doe.internal.modelCheck(model, record.RunIDs);
        followed = ismember(goals.Kind, ["maximize", "minimize", "target"]);
        if ~any(followed), followed = goals.Limited; end
        isConstant = [model.Processes.IsConstant];
        canSearch = ~all(isConstant(followed));
        isTrusted = ~any(missed.TooSure) && ...
            ~(goals.HasGoal && any(check.R2(followed) < 0));
    end
    settled = goals;
    if canSearch
        fits = model.Processes;
        settled = patworks.doe.internal.processGoals(fits, goals, region, there);
        found = patworks.doe.internal.bestByChance(fits, settled, region, there, ...
            LimitChance=double(options.LimitChance), Failed=failed, Step=stepBest, ...
            ProgressFcn=options.ProgressFcn);
        numEvaluated = settled.NumEvaluated + found.NumEvaluated;
        [predicted, lower, upper] = model.predict(found.Setting, Interval="prediction", ...
            Confidence=options.Confidence);
        best = struct('Setting', found.Setting, 'Predicted', predicted, 'Lower', lower, ...
            'Upper', upper, 'LimitChance', found.LimitChance, ...
            'NewRunLimitChance', found.NewRunLimitChance, 'LimitsMet', found.LimitsMet, ...
            'AtBound', found.AtBound, 'AtUpperBound', found.AtUpperBound);
        if ~stop.GainIsGiven
            stop.WorthwhileGain = model.RunSD;
            stop.WorthwhileGain(~followed | ~goals.HasGoal) = NaN;
        end
        used = stop.WorthwhileGain;
        used(isnan(used)) = 0;                   % a response that never changed gains nothing
        stop.Chance = patworks.doe.internal.stopChance(fits, settled, region, found.Coded, there, ...
            used, Failed=failed);
        [confirmation, confirmed, confirmedSetting] = confirmationOf(record, y, names, goals, options);
    end
    % The last run of a round fills the largest gap where that was tested.
    canFillGap = isscalar(goals.Kind) && ismember(goals.Kind, ["maximize", "minimize"]) && ...
        ~any(goals.Limited);
    facts = struct('GainIsGiven', stop.GainIsGiven, 'HasPlan', record.HasPlan, ...
        'History', {record.History}, 'ResultRounds', unique(record.RoundNumber(hasResult)).', ...
        'IsWaiting', isWaiting, 'LimitsMet', best.LimitsMet, 'Confirmed', confirmed, ...
        'IsTrusted', isTrusted);
    [stop.Advised, stop.Previous, stop.WhyNot] = patworks.doe.internal.stopAdvice( ...
        stop.Chance, question, goals, space.NumFactors, facts);

    % What to do now, and how many runs that means.
    waiting = record.RunIDs(isOpen & ~hasResult);
    wanted = min(double(options.NumRuns), room);
    numNew = 0;
    stage = "";
    if isempty(model)
        if reachable + room < needed
            [status, stage] = deal("budget", "few");
        elseif reachable < numFirst && room > 0
            status = "start";
            numNew = min(numFirst - reachable, room);
            stage = "first";
            if any(ismember(state, ["failed", "withdrawn", "skipped"])), stage = "lost"; end
        else
            [status, stage] = deal("wait", "few");
        end
    elseif isWaiting
        [status, stage] = deal("wait", "round");
    elseif ~canSearch && room > 0
        [status, stage] = deal("start", "equal");
        numNew = wanted;
    elseif room == 0
        status = "budget";
        if ~canSearch
            stage = "equal";
        elseif ~isempty(waiting)
            stage = "waiting";
        end
    elseif stop.Advised
        status = "stop";
    else
        status = "continue";
        numNew = wanted;
    end
    if options.IgnoreAdvice && ismember(status, ["wait", "stop"]), numNew = wanted; end

    % The runs.
    settings = best.Setting([], :);
    details = noDetails();
    [predicted, lower, upper] = deal(zeros(0, numResponses));
    if numNew > 0 && canSearch
        found = patworks.doe.internal.searchRuns(fits, settled, near, there, numNew, ...
            Best=found.Coded, Failed=failed, Step=stepRuns, ...
            GapRun=options.GapRun && canFillGap && numNew >= 3, ProgressFcn=options.ProgressFcn);
        settings = found.Settings;
        numEvaluated = numEvaluated + found.NumEvaluated;
        [predicted, lower, upper] = model.predict(settings, Interval="prediction", ...
            Confidence=options.Confidence);
        details = table(found.Kind, found.Gain, found.LimitChance, ...
            reasonsOf(found, goals, names, units, predicted, lower, upper), ...
            VariableNames=["Kind", "Gain", "LimitChance", "Reason"]);
    elseif numNew > 0
        settings = patworks.doe.internal.startRuns(near, numNew, there, Failed=failed, Step=stepRuns);
        [predicted, lower, upper] = deal(NaN(numNew, numResponses));
        details = table(repmat("start", numNew, 1), NaN(numNew, 1), NaN(numNew, 1), ...
            repmat("Spread evenly over the region; no result is used.", numNew, 1), ...
            VariableNames=["Kind", "Gain", "LimitChance", "Reason"]);
    end
    if status == "start", model = []; end

    % The same in words.
    facts = struct('Names', names, 'Units', units, 'Goals', goals, 'Results', y, ...
        'Waiting', waiting, 'Best', [], 'LimitChance', double(options.LimitChance));
    if canSearch
        facts.Best = best;
        facts.OutOfReach = settled.OutOfReach;
        facts.Doubtful = doubtful;
        facts.Ranges = missed;
        facts.Check = check;
    end
    remarks = patworks.doe.internal.suggestionRemarks(facts);
    gapRuns = "no";
    if canFillGap && patworks.doe.internal.everyRoundHasGapRun(record.History, record.RunIDs(hasResult))
        gapRuns = "every";
    elseif canFillGap && room >= 3
        gapRuns = "possible";
        if ~options.GapRun, gapRuns = "off"; end
    end
    facts = struct('Status', status, 'Stage', stage, 'NumNew', numNew, 'MaxRuns', maxRuns, ...
        'NumOld', numUsed, 'NumFailed', nnz(state == "failed"), ...
        'NumWithdrawn', nnz(state == "withdrawn"), 'NumSkipped', nnz(state == "skipped"), ...
        'Waiting', waiting, 'LastRound', nnz(isLast), 'Needed', needed, 'Counts', counts, ...
        'Reachable', reachable, 'IgnoresAdvice', options.IgnoreAdvice, ...
        'HasPlan', record.HasPlan, 'Goals', goals, 'Names', names, 'Units', units, ...
        'Remarks', remarks, 'Stop', stop, 'IsTrusted', isTrusted, 'Best', best, ...
        'Predicted', predicted(1:min(1, end), :), 'Gain', details.Gain(1:min(1, end)), ...
        'RunSD', NaN(1, numResponses), 'Confirmed', confirmed, 'Confirmation', confirmation, ...
        'ConfirmedSetting', confirmedSetting, 'GapRuns', gapRuns);
    if ~isempty(check), facts.RunSD = check.RunSD.'; end
    [advice, remarks] = patworks.doe.internal.suggestionText(facts);
    if isempty(check), check = noCheck(); end

    next = struct('Status', status, 'Advice', advice, 'Settings', settings, 'Details', details, ...
        'Predicted', predicted, 'Lower', lower, 'Upper', upper, 'Best', best, 'Stop', stop, ...
        'ModelCheck', check, 'RangeCheck', rounds, 'Confirmation', confirmation, ...
        'Progress', patworks.doe.internal.runProgress(record.RunIDs, record.RoundNumber, ...
        record.RunOrder, y, goals), 'Model', model, 'Question', question, 'Remarks', remarks, ...
        'NumOldRuns', numUsed, 'ConstraintFcn', condition, 'Hold', {options.Hold}, ...
        'ScaleEnds', settled.Ends, 'NumEvaluated', numEvaluated, 'Scope', scopeOf(canSearch, settled, names));
end

function record = recordOf(experiment, options)
    % The runs of a plan, or those given for a schema, one row each.
    record = struct('HasPlan', isstruct(experiment), 'Schema', [], 'RunIDs', [], ...
        'MadeRuns', [], 'RunOrder', [], 'RoundNumber', [], 'Blocks', [], 'States', [], 'History', []);
    if isa(experiment, 'patworks.doe.FactorSchema') && isscalar(experiment)
        schema = experiment;
        made = schema.decode(array2table(zeros(0, numel(schema.Names)), ...
            VariableNames=cellstr(schema.Names)));
        if ~isequal(options.Runs, []), made = givenRuns(options.Runs, schema); end
        number = height(made);
        record.RunIDs = strings(0, 1);
        if number > 0, record.RunIDs = compose("RUN-%06d", (1:number).'); end
        record.RunOrder = (1:number).';
        record.RoundNumber = ones(number, 1);
    elseif isstruct(experiment) && isscalar(experiment) && all(isfield(experiment, ...
            {'Schema', 'PhysicalRuns', 'RunIDs', 'RunOrder', 'Blocks'}))
        if patworks.doe.internal.hasWholePlots(experiment)
            error('patworks:doe:MixedModelNotSupported', ...
                ['suggestRuns does not take experiments with whole plots. The runs of one whole ' ...
                'plot are not independent, and this is not modelled. Keep the hard-to-change ' ...
                'factor fixed for a batch with Hold instead, in a plan without whole plots.']);
        end
        schema = experiment.Schema;
        number = height(experiment.PhysicalRuns);
        made = experiment.PhysicalRuns;
        if isfield(experiment, 'MadeRuns'), made = experiment.MadeRuns; end
        if ~isequal(options.Runs, []), made = givenRuns(options.Runs, schema); end
        if height(made) ~= number
            error('patworks:doe:SuggestInput', ...
                'Runs needs one row per run of the plan, in standard order (%d).', number);
        end
        record.RunIDs = reshape(string(experiment.RunIDs), [], 1);
        record.RunOrder(experiment.RunOrder, 1) = (1:number).';      % when each run was made
        record.RoundNumber = ones(number, 1);
        if isfield(experiment, 'RoundNumber')
            record.RoundNumber = reshape(experiment.RoundNumber, [], 1);
        end
        record.Blocks = experiment.Blocks;
        if isfield(experiment, 'RunStates'), record.States = experiment.RunStates; end
        if isfield(experiment, 'History'), record.History = experiment.History; end
    else
        error('patworks:doe:SuggestInput', ...
            'Supply a plan of patworks.doe.design or patworks.doe.addRuns, or one FactorSchema.');
    end
    record.Schema = schema;
    record.MadeRuns = made(:, cellstr(schema.Names));

    if ~isequal(options.RunStates, []), record.States = options.RunStates; end
    if isequal(record.States, []), record.States = strings(number, 1); end
    states = record.States;
    if ~(isstring(states) || iscellstr(states) || ischar(states)) || ...
            numel(string(states)) ~= number
        error('patworks:doe:SuggestInput', 'RunStates needs one word per run (%d).', number);
    end
    states = lower(strip(reshape(string(states), [], 1)));
    states(ismissing(states)) = "";
    if ~all(ismember(states, ["", "made", "failed", "withdrawn", "skipped"]))
        error('patworks:doe:SuggestInput', ...
            'RunStates takes made, failed, withdrawn, skipped, or empty text for a run without a result.');
    end
    record.States = states;

    if ~isequal(options.Blocks, [])
        record.Blocks = options.Blocks;
        isNone = (ischar(options.Blocks) || isstring(options.Blocks)) && ...
            isequal(string(options.Blocks), "none");
        if isNone
            record.Blocks = [];
        else
            patworks.doe.internal.runLabels(options.Blocks, number, "Blocks");
        end
    end
end

function runs = givenRuns(runs, schema)
    if ~istable(runs) || ~all(ismember(schema.Names, string(runs.Properties.VariableNames)))
        error('patworks:doe:SuggestInput', ...
            'Runs must be a table with one column per factor (%s).', strjoin(schema.Names, ", "));
    end
end

function [y, names, units, hasValue] = measuredValues(results, record, options)
    % Runs-by-responses, NaN where there is no result. HASVALUE: does the run
    % have any number, also of a response that ResponseNames leaves out?
    number = height(record.MadeRuns);
    names = givenText(options.ResponseNames, "ResponseNames");
    units = strings(1, 0);
    if istable(results)
        columns = string(results.Properties.VariableNames);
        place = placeOfRows(results, columns, record);
        candidates = columns(~ismember(columns, ...
            [record.Schema.Names, patworks.doe.internal.sheetColumns()]));
        if isempty(names), names = candidates; end
        if isempty(names) || ~all(ismember(names, columns))
            error('patworks:doe:ResponseSize', ...
                'The table of results needs a column for every response in ResponseNames.');
        end
        [~, column] = ismember(names, columns);
        y = NaN(number, numel(names));
        for k = 1:numel(names)
            values = results.(names(k));
            if ~isnumeric(values) || ~isreal(values) || size(values, 2) ~= 1
                error('patworks:doe:ResponseSize', ...
                    'The results of %s must be one column of numbers. Read a sheet with joinResults.', ...
                    names(k));
            end
            y(place, k) = double(values);
        end
        hasValue = any(~isnan(y), 2);
        for name = setdiff(candidates, names, 'stable')
            values = results.(name);
            if isnumeric(values) && size(values, 2) == 1
                hasValue(place) = hasValue(place) | ~isnan(values);
            end
        end
        if ~isempty(results.Properties.VariableUnits)
            known = string(results.Properties.VariableUnits);
            units = known(column);
        end
    elseif isequal(results, [])
        numResponses = numel(names);
        if numResponses == 0
            goals = options.Goals;
            if ischar(goals), goals = string(goals); end
            numResponses = max([numel(goals), size(options.Limits, 1), numel(options.Targets), ...
                numel(options.Importance), 1]);
        end
        y = NaN(number, numResponses);
        hasValue = false(number, 1);
    else
        y = results;
        if isnumeric(y) && isvector(y) && numel(y) == number, y = y(:); end
        if ~isnumeric(y) || ~isreal(y) || ~ismatrix(y) || size(y, 1) ~= number || size(y, 2) == 0
            if number == 0
                error('patworks:doe:SuggestInput', ...
                    'With a FactorSchema give the settings of the measured runs as Runs.');
            end
            error('patworks:doe:ResponseSize', ...
                ['The results need one row per run in standard order (%d) and one column per ' ...
                'response, with NaN where there is no result.'], number);
        end
        y = double(y);
        hasValue = any(~isnan(y), 2);
    end
    if any(isinf(y), 'all')
        error('patworks:doe:ResponseSize', 'The results must be finite numbers, or NaN for none.');
    end
    numResponses = size(y, 2);
    if isempty(names), names = "Y" + (1:numResponses); end
    given = givenText(options.ResponseUnits, "ResponseUnits");
    if ~isempty(given), units = given; end
    if isempty(units), units = strings(1, numResponses); end
    if numel(names) ~= numResponses || numel(unique(names)) ~= numResponses || ...
            numel(units) ~= numResponses
        error('patworks:doe:ResponseSize', ...
            'Give one different name in ResponseNames, and one unit in ResponseUnits, per response (%d).', ...
            numResponses);
    end
end

function place = placeOfRows(results, columns, record)
    % Row of the run for every row of the table of results.
    number = height(record.MadeRuns);
    if ~record.HasPlan
        if number == 0 && height(results) > 0
            error('patworks:doe:SuggestInput', ...
                'With a FactorSchema give the settings of the measured runs as Runs.');
        elseif height(results) ~= number
            error('patworks:doe:ResponseSize', ...
                'The results need one row per row of Runs (%d).', number);
        end
        place = (1:number).';
        return
    end
    if ~any(columns == "RunID")
        error('patworks:doe:RunIdentity', ...
            'The table of results needs a column RunID, as joinResults returns it.');
    end
    ids = string(results.RunID);
    [isKnown, place] = ismember(ids, record.RunIDs);
    if ~all(isKnown) || numel(unique(ids)) ~= numel(ids)
        error('patworks:doe:RunIdentity', ...
            'Every RunID of the results must belong to one run of the plan and occur once.');
    end
end

function text = givenText(text, name)
    if isequal(text, []), text = strings(1, 0); end
    if ~(ischar(text) || isstring(text) || iscellstr(text)) || ...
            ~(isvector(text) || isempty(text)) || any(ismissing(string(text)))
        error('patworks:doe:ResponseSize', '%s must be text, one per response.', name);
    end
    text = reshape(string(text), 1, []);
end

function states = statesOf(states, hasValue, runIDs)
    % The states of the plan, brought up to date with the results.
    lost = states == "made" & ~hasValue;
    if any(lost)
        shown = runIDs(find(lost, 1));
        if nnz(lost) > 1, shown = shown + " and " + (nnz(lost) - 1) + " more"; end
        error('patworks:doe:ResultsMissing', ...
            ['%s had a result before and has none now. Give the results of all rounds; to give ' ...
            'up a result write withdrawn into the column State.'], shown);
    end
    isOpen = ismember(states, ["", "made"]);
    states(isOpen) = "";
    states(isOpen & hasValue) = "made";
end

function gain = worthwhileGain(given, goals)
    % One number per response, NaN where there is no goal; all NaN if not given.
    number = numel(goals.Kind);
    withGoal = ismember(goals.Kind, ["maximize", "minimize", "target"]);
    gain = NaN(1, number);
    if isequal(given, []), return; end
    isValid = isnumeric(given) && isreal(given) && any(withGoal);
    if isValid && isscalar(given) && nnz(withGoal) == 1
        gain(withGoal) = double(given);
    elseif isValid && isvector(given) && numel(given) == number
        gain(withGoal) = double(given(withGoal));
    else
        isValid = false;
    end
    if ~isValid || ~all(gain(withGoal) > 0 & isfinite(gain(withGoal)))
        error('patworks:doe:GoalSettings', ...
            ['WorthwhileGain needs one positive number in the unit of the response with a goal; ' ...
            'with several goals one per response (%d), NaN where there is no goal.'], number);
    end
end

function number = runBudget(given, space)
    number = [];
    if isequal(given, []), return; end
    if ~isnumeric(given) || ~isreal(given) || ~isscalar(given) || ~isfinite(given) || ...
            given ~= fix(given) || given < 1
        error('patworks:doe:RunBudget', 'MaxRuns must be one positive whole number.');
    end
    number = double(given);
    if number < space.MinRuns
        error('patworks:doe:RunBudget', ...
            ['MaxRuns=%d is fewer than the %d results a model of %d factors needs. Allow more ' ...
            'runs, or screen the factors first (suggestDesign).'], number, space.MinRuns, space.NumFactors);
    end
end

function text = conditionText(experiment, extra)
    % The conditions as text ("" for none), to see whether two questions are the
    % same. The values that a function handle holds are not in it.
    parts = strings(1, 0);
    if isstruct(experiment) && isfield(experiment, 'Region') && ...
            isfield(experiment.Region, 'ConstraintFcn') && ...
            isa(experiment.Region.ConstraintFcn, 'function_handle')
        parts(end+1) = string(func2str(experiment.Region.ConstraintFcn));
    end
    if ~isempty(extra), parts(end+1) = string(func2str(extra)); end
    text = strjoin(unique(parts, 'stable'), " and ");
    if isempty(parts), text = ""; end
end

function reportFit(options)
    patworks.doe.internal.reportStep(options.ProgressFcn, ...
        struct('Phase', "fit", 'Run', 0, 'NumRuns', double(options.NumRuns), 'Step', 0));
end

function [result, verdict, setting] = confirmationOf(record, y, names, goals, options)
    % The last confirmation round against a model of the runs made before it.
    result = noConfirmation();
    verdict = "";
    setting = "";
    if isempty(record.History), return; end
    types = arrayfun(@(entry) string(entry.Type), reshape(record.History, 1, []));
    last = find(types == "confirmation", 1, 'last');
    if isempty(last), return; end
    number = record.History(last).RoundNumber;
    rows = find(record.RoundNumber == number & any(~isnan(y), 2));
    before = record.RoundNumber < number;
    schema = record.Schema;
    [~, ~, space] = patworks.doe.internal.processCoordinates(schema, zeros(0, numel(schema.Names)));
    if isempty(rows) || min(sum(~isnan(y(before, :)), 1)) < space.MinRuns, return; end

    % One setting; if the runs were made at several, the one with most of them.
    coded = patworks.doe.internal.codeMadeRuns(schema, record.MadeRuns(rows, :));
    [~, first, group] = unique(round(coded*1e7), 'rows', 'stable');
    chosen = mode(group);
    where = rows(first(chosen));
    rows = rows(group == chosen);
    blocks = record.Blocks;
    if ~isempty(blocks), blocks = blocks(before); end
    model = patworks.doe.GaussianProcessModel(schema, record.MadeRuns(before, :), y(before, :), ...
        Blocks=blocks, ResponseNames=names);
    result = patworks.doe.confirmRuns(model, record.MadeRuns(where, :), y(rows, :), ...
        Confidence=options.Confidence, ResponseNames=names);
    setting = settingText(record.MadeRuns(where, :), schema);

    % It counts for the advice until the next suggested round.
    if any(types(last+1:end) == "suggested"), return; end
    isOff = ~result.Inside & ~isnan(result.Lower);
    isBroken = result.Mean < goals.Limits(:, 1) | result.Mean > goals.Limits(:, 2);
    verdict = "agrees";
    if any(result.NumRuns == 0), verdict = "incomplete"; end
    if any(isOff)
        verdict = "differs";
    elseif any(isBroken)
        verdict = "limit";
    end
end

function text = settingText(setting, schema)
    words = strings(1, numel(schema.Names));
    for k = 1:numel(schema.Names)
        value = setting.(schema.Names(k));
        if isnumeric(value), value = string(sprintf('%.6g', value)); end
        words(k) = schema.Names(k) + " = " + string(value);
        if schema.Units(k) ~= "", words(k) = words(k) + " " + schema.Units(k); end
    end
    text = strjoin(words, ", ");
end

function texts = reasonsOf(found, goals, names, units, predicted, lower, upper)
    % One sentence per run: why this one, and what is expected there.
    k = find(ismember(goals.Kind, ["maximize", "minimize", "target"]), 1);
    if isempty(k), k = find(goals.Limited, 1); end
    peak = "peak";
    if goals.Kind(k) == "minimize", peak = "low point"; end
    texts = strings(numel(found.Kind), 1);
    for j = 1:numel(texts)
        switch found.Kind(j)
            case "repeat"
                texts(j) = "Repeats a run: no other setting promises more.";
            case "spread"
                texts(j) = "Fills the largest gap between the runs so far, in case there is a second " + ...
                    peak + ".";
            case "refine"
                texts(j) = "Close to Best; differs most in " + found.Farthest(j) + ".";
            otherwise
                texts(j) = "Explores: differs from Best most in " + found.Farthest(j) + ".";
        end
        width = upper(j, k) - lower(j, k);
        if isnan(width)
            texts(j) = texts(j) + " Expected: " + names(k) + " " + ...
                patworks.doe.internal.valueText(predicted(j, k), NaN, units(k)) + ".";
        else
            texts(j) = texts(j) + " Expected: " + names(k) + " " + ...
                patworks.doe.internal.valueText([lower(j, k), upper(j, k)], width, units(k)) + ".";
        end
    end
end

function text = scopeOf(hasModel, goals, names)
    if ~hasModel
        text = "The first runs are spread evenly and follow no result.";
        return
    end
    text = "The judgement of a smooth model of these runs, not a proof. It does not see a peak that " + ...
        "no run has come near. Confirm Best with new runs.";
    if any(goals.OutOfReach)
        text = text + " All results of " + strjoin(names(goals.OutOfReach), " and ") + ...
            " are the same and outside the limits; the other responses decided the setting.";
    end
end

function best = noSetting(schema, number)
    % Best without a model: the same fields, no row.
    setting = schema.decode(array2table(zeros(0, numel(schema.Names)), ...
        VariableNames=cellstr(schema.Names)));
    unknown = NaN(1, number);
    best = struct('Setting', setting, 'Predicted', unknown, 'Lower', unknown, 'Upper', unknown, ...
        'LimitChance', NaN, 'NewRunLimitChance', NaN, 'LimitsMet', false, ...
        'AtBound', strings(1, 0), 'AtUpperBound', false(1, 0));
end

function details = noDetails()
    details = table(strings(0, 1), zeros(0, 1), zeros(0, 1), strings(0, 1), ...
        VariableNames=["Kind", "Gain", "LimitChance", "Reason"]);
end

function result = noConfirmation()
    none = zeros(0, 1);
    result = table(strings(0, 1), none, none, none, none, none, false(0, 1), ...
        VariableNames=["Response", "NumRuns", "Mean", "Predicted", "Lower", "Upper", "Inside"]);
end

function check = noCheck()
    none = zeros(0, 1);
    words = strings(0, 1);
    check = table(words, none, none, none, none, none, none, none, none, words, words, none, ...
        VariableNames=["Response", "NumRuns", "RunSD", "BlockSD", "Error", "R2", ...
        "QuadraticError", "QuadraticR2", "QuadraticRunsNeeded", "QuadraticServes", ...
        "LargestResidualRun", "LargestResidual"]);
end
