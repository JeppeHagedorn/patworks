classdef Experiment < patworks.app.internal.AppWindow
    %Experiment - Plan an experiment: which runs to do, what they can show, and their results
    %   APP = patworks.app.Experiment(SCHEMA) opens a window on the factors
    %   in SCHEMA (patworks.doe.FactorSchema). Say what you want to learn -
    %   which factors matter, how the response changes, or where it is best
    %   - and the window suggests a type of plan and a number of runs, says
    %   why, and makes the plan. It shows where the runs are, how precisely
    %   the plan predicts, what size of effect it can detect, and the run
    %   sheet in the order to run. Use it before you go to the laboratory;
    %   type or read the results into the same window afterwards.
    %
    %   APP = patworks.app.Experiment() opens an example with three factors
    %   (temperature, pH and time), to change into your own.
    %
    %   APP = patworks.app.Experiment(PLAN) shows an existing plan of
    %   patworks.doe.design as it is. The first change of a factor, a limit
    %   or a design setting makes a new plan and says so.
    %
    %   R = patworks.app.Experiment.pick(...) opens the window and waits: R
    %   is result(APP) when you press "Use plan", [] when you close the
    %   window.
    %
    %   Options:
    %       Goal          - what you want to learn: "predict" (default), how
    %                       the response changes over the whole region;
    %                       "optimize", where it is best; "screen", which
    %                       factors matter
    %       Constraint    - limits on combinations of factors, such as
    %                       "Temperature + 10*pH <= 140"; several as a string
    %                       array or separated by ";" (default none)
    %       HardToChange  - names of factors that are costly to change
    %                       (default none). The plan then sets them once per
    %                       group of runs
    %       Results       - table of results with a column RunID, for a PLAN
    %                       (default none; see patworks.doe.joinResults)
    %       ResponseNames - names of the results to measure (default "Result",
    %                       or the columns of Results)
    %       ResponseUnits - their units (default "")
    %       EffectSize    - assumed: the effect worth finding, in units of the
    %                       scatter of one run (default 2)
    %       ResidualSD    - assumed: the scatter (standard deviation) of
    %                       repeated runs (default 1, everything in units of
    %                       the scatter)
    %       VariableName  - name of PLAN in the generated code (default: the
    %                       name of the variable you passed, else "plan")
    %       Restore       - result(APP).Restore of an earlier Experiment
    %                       window: reopen it as it was (default [])
    %       Title         - window title (default "Experiment")
    %       Position      - [left bottom width height] in pixels (default []:
    %                       centered)
    %       Visible       - "on" (default) or "off"
    %
    %   Methods (the changes can be undone):
    %       addFactor(APP, NAME, Type=, Bounds=, Levels=, Unit=, HardToChange=)
    %       setFactor(APP, NAME, Name=, Type=, Bounds=, Levels=, Unit=, HardToChange=)
    %       removeFactor(APP, NAME)
    %       setConstraint(APP, TEXT)     - limits on combinations ("" for none)
    %       setGoal(APP, GOAL)           - "screen", "predict" or "optimize"
    %       setDesign(APP, Family=, Model=, NumRuns=, CenterPoints=, Replicates=,
    %                 NumBlocks=, BlockEffects=, NumWholePlots=, Generators=,
    %                 Seed=, NumStarts=) - fix a setting; the rest is suggested
    %       useSuggestion(APP)           - drop the settings you fixed
    %       searchPlan(APP)              - search a plan that takes long (R)
    %       cancelSearch(APP)            - stop it; the plan stays as it was (Esc)
    %       setAssumed(APP, EffectSize=, Unit=, ResidualSD=, WholePlotVarianceRatio=,
    %                  BlockVarianceRatio=) - the numbers you assume
    %       holdPlan(APP), releasePlan(APP) - keep a plan to compare with (H)
    %       setResponses(APP, NAMES, UNITS) - what is measured
    %       setResult(APP, RUNID, RESPONSE, VALUE) - type one result
    %       readResults(APP, FILE), clearResults(APP)
    %     and, without a change of the plan:
    %       showFactors(APP, NAMES)      - the factors of the first plot (T: next)
    %       showPage(APP, PAGE)          - "factors", "plan" or "results" (1, 2, 3)
    %       saveRunSheet(APP, FILE)      - write the run sheet (.csv)
    %       analyse(APP)                 - open the results in the window
    %                                      patworks.app.ResponseSurface
    %       result(APP), generateCode(APP), commit(APP), undo, redo, close
    %
    %   Properties:
    %       Plan (as from patworks.doe.design, [] while there is none), Schema,
    %       Suggestion (as from patworks.doe.suggestDesign), Goal, Problem (why
    %       there is no plan), Check (the sentences between the plots),
    %       Assumed, Results, Held, Shown, Page, IsRunning, Timings, Status,
    %       IsDirty
    %
    %   Notes:
    %       Every number comes from a public function, called with the values
    %       on the screen: suggestDesign, design, predictionError, designPower
    %       and planRunSheet. "Copy as code" gives the script.
    %
    %       Numbers under "Assumed" are yours, not estimates: nobody knows the
    %       scatter before the runs are done. The chance of finding an effect
    %       is as good as they are.
    %
    %       Factors and limits are typed one at a time, so they are kept while
    %       they do not make a plan yet; the line between the plots says what is
    %       missing. A design setting that cannot give a plan is refused and the
    %       plan stays.
    %
    %       A search that would take several seconds waits for "Search". Its
    %       result depends on the Seed and the number of starts only.
    %
    %       With results in the window the plan is fixed: clearResults(APP)
    %       removes them. A result file is read with patworks.doe.joinResults;
    %       in MATLAB Online, upload it to MATLAB Drive first.
    %
    %       "How precisely it predicts" shows the standard error of the
    %       predicted mean. A single new run scatters around it as well, by
    %       the scatter of one run.
    %
    %       The settings of PLAN are taken over for the first new plan. What the
    %       window has no control for is not, such as your own model terms or
    %       runs given in advance; the page Plan names it.
    %
    %       A plan with rounds (patworks.doe.addRuns) opens with all its runs.
    %       A new plan does not keep the added ones. Runs that were not planned
    %       by a family are named "Given runs": single settings cannot change
    %       then, but Use suggestion starts a new plan. The sheets of the
    %       rounds can be read one after the other. The column State of a sheet
    %       says which runs failed, were withdrawn or skipped; their results
    %       are not used. The states and the settings really used are kept in
    %       PLAN (RunStates, MadeRuns).
    %
    %       A constraint function inside PLAN is kept and used for new plans
    %       until you type a limit. It cannot be saved in Restore: reopen the
    %       window with the same PLAN. Guide: docs/APPS.md.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH","Time"], ...
    %           Bounds=[40 80; 5 8; 10 60], Units=["degC","","min"]);
    %       app = patworks.app.Experiment(factors, Goal="predict", Visible="off");
    %       setDesign(app, NumRuns=20);     % you decide the number of runs
    %       disp(app.Check)
    %       r = result(app);                % Plan, RunSheet, Precision, Power, ...
    %       head(r.RunSheet)
    %       close(app)
    %
    %   See also patworks.doe.suggestDesign, patworks.doe.design,
    %       patworks.doe.predictionError, patworks.doe.designPower,
    %       patworks.doe.joinResults, patworks.app.Compare

    properties (Dependent, SetAccess = private)
        Schema       % The factors (patworks.doe.FactorSchema); [] while they do not go together
        Plan         % The plan (struct of patworks.doe.design); [] while there is none
        Suggestion   % What suggestDesign says for the settings in force; [] while it cannot say
        Goal         % "screen", "predict" or "optimize"
        Problem      % Why there is no plan ("" with a plan)
        Assumed      % EffectSize, EffectUnit, ResidualSD, WholePlotVarianceRatio, BlockVarianceRatio
        Held         % Struct Plan, Precision, Power of the held plan ([] for none)
        Results      % Measured results in standard order (table); empty without any
        Shown        % Factors of the first plot
        Check        % The sentences between the plots, as plain text
    end

    properties (SetAccess = private)
        Page (1,1) string = "factors"       % Side bar page: "factors", "plan" or "results"
        IsRunning (1,1) logical = false     % A search is in progress
    end

    properties (Constant)
        % Candidate settings x model terms x runs x starts up to which a plan
        % is searched at once. A constant, so that what the window does does
        % not depend on the speed of the computer.
        SearchBudget = 5e7
        MaxBars = 14         % Terms drawn as bars; more are drawn as dots in three rows
    end

    properties (SetAccess = private, Hidden)
        Axes = struct('Runs', [], 'Precision', [], 'Power', [])
        Headers = struct('Runs', [], 'Precision', [], 'Power', [])
        Graphics = struct()
        ChildWindow = []                    % The window the results were sent to last
    end

    properties (Hidden)
        ProgressFcn = []                    % FCN(APP, INFO) after each pass of a search (tests)
    end

    properties (Constant, Access = private)
        CheckHeight = 60                    % Pixels for the sentences between the plots: four lines
    end

    properties (Access = private)
        InputKind (1,1) string = "example"  % "example", "schema" or "plan"
        InputFactors = struct([])
        InputPlan = []                      % The plan passed, its constraint function as text
        ScriptFcn = []                      % The constraint function of that plan
        ScriptText (1,1) string = ""        % Its text
        VariableName (1,1) string = "plan"
        StampCache (1,1) string = ""
        CancelRequested (1,1) logical = false
        Numbers = struct('This', [], 'Held', [])   % Precision and power of the plan and the held plan
        SelectedFactor (1,1) string = ""
        EntryRun (1,1) string = ""
        EntryFor = {"", []}                 % The runs and results for which EntryRun was offered
        SentAt (1,1) string = ""            % When the results were sent to ResponseSurface
        SentState = []
        Menu = struct('Key', [], 'Families', [])
        UI = struct()
        Side = struct('Handle', {}, 'Height', {}, 'Shown', {})
        SheetNames = {}
        Drawn = struct('Runs', [], 'Numbers', [])  % What the plots show now ([]: draw them again)
    end

    methods
        function obj = Experiment(input, options)
            arguments
                input = []
                options.Goal {mustBeTextScalar, mustBeMember(options.Goal, ...
                    ["screen", "predict", "optimize"])} = "predict"
                options.Constraint {mustBeText} = ""
                options.HardToChange {mustBeText} = strings(1, 0)
                options.Results {mustBeA(options.Results, 'table')} = table()
                options.ResponseNames {mustBeText} = strings(1, 0)
                options.ResponseUnits {mustBeText} = strings(1, 0)
                options.EffectSize (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 2
                options.ResidualSD (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 1
                options.VariableName {mustBeTextScalar} = ""
                options.Restore {patworks.app.internal.AppWindow.mustBeRestore} = []
                options.Title {mustBeTextScalar} = "Experiment"
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            name = string(options.VariableName);
            if strlength(name) == 0 && nargin >= 1
                try
                    name = string(inputname(1));
                catch
                    % An expression: the default name is used.
                end
            end
            if ~isempty(name) && strlength(name) > 0
                obj.VariableName = name;
            end
            visible = patworks.internal.onOff(options.Visible);
            part = tic;
            obj.readInput(input, options);
            obj.openingPhase("read input", part);
            part = tic;
            restored = obj.useRestore(options.Restore);
            if restored
                obj.openingPhase("restored state", part);
            else
                candidate = obj.startState(options);
                obj.openingPhase("first state", part);
                part = tic;
                obj.apply(candidate);
                obj.State = candidate;
                obj.openingPhase("compute", part);
            end
            obj.SelectedFactor = firstOf(obj.SelectedFactor, factorNames(obj.State.Factors));

            part = tic;
            obj.buildWindow(string(options.Title), PrimaryText="Use plan", HelpTopic="APPS", ...
                Position=options.Position);
            obj.openingPhase("window", part);
            part = tic;
            try
                obj.buildControls();
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.openingPhase("side bar and controls", part);
            obj.showWindow(visible, started);
            if obj.State.Problem ~= "" && ~obj.State.Waiting
                obj.setStatus(obj.State.Problem, "error");
            end
        end

        % ---- properties ----------------------------------------------------

        function value = get.Schema(obj)
            value = obj.State.Schema;
        end

        function value = get.Plan(obj)
            value = obj.fullPlan(obj.State.Plan, obj.State.Constraint, obj.State.ScriptLimit);
        end

        function value = get.Suggestion(obj)
            value = obj.State.Suggestion;
            if ~isempty(value) && isfield(value.Options, 'ConstraintFcn')
                value.Options.ConstraintFcn = obj.limitFcn(obj.State.Schema, obj.State.Constraint, ...
                    obj.State.ScriptLimit);
            end
        end

        function value = get.Goal(obj)
            value = obj.State.Goal;
        end

        function value = get.Problem(obj)
            value = obj.State.Problem;
        end

        function value = get.Assumed(obj)
            value = obj.State.Assumed;
        end

        function value = get.Held(obj)
            value = [];
            held = obj.State.Held;
            if ~isempty(held)
                numbers = obj.Numbers.Held;
                value = struct('Plan', obj.fullPlan(held.Plan, held.Recipe.Constraint, ...
                    held.Recipe.ScriptLimit), 'Precision', numbers.Precision, 'Power', {numbers.Power});
            end
        end

        function value = get.Results(obj)
            value = table();
            if hasResults(obj.State)
                value = resultTable(obj.State);
            end
        end

        function value = get.Shown(obj)
            value = obj.State.Shown;
        end

        function value = get.Check(obj)
            value = strjoin(obj.checkLine(), " ");
        end

        % ---- factors and limits ----------------------------------------------

        function addFactor(obj, name, options)
            %addFactor - Add a factor to the experiment
            %   addFactor(APP, NAME, Bounds=[LOW HIGH], Unit=U) adds a factor
            %   that can take any value between LOW and HIGH (default [0 1]).
            %   Text that is no MATLAB name is changed into one ("Reaction
            %   time" becomes ReactionTime), and the status bar says so.
            %
            %   Options:
            %       Type         - "continuous" (default), "categorical" (named
            %                      settings) or "mixture" (a part of a mixture,
            %                      as a fraction; the parts add up to 1)
            %       Bounds       - [low high] (default [0 1])
            %       Levels       - the labels of a category (default ["A" "B"]),
            %                      or the only settings that a continuous factor
            %                      can take (default [] = any)
            %       Unit         - its unit (default "")
            %       HardToChange - it is costly to change (default false)
            %
            %   See also setFactor, removeFactor
            arguments
                obj (1,1) patworks.app.Experiment
                name {mustBeTextScalar}
                options.Type {mustBeTextScalar} = "continuous"
                options.Bounds = []
                options.Levels = []
                options.Unit {mustBeTextScalar} = ""
                options.HardToChange (1,1) logical = false
            end
            obj.requireEditable();
            candidate = obj.State;
            [name, note] = obj.validName(name, factorNames(candidate.Factors));
            factor = newFactor(name);
            factor = editFactor(factor, options);
            candidate.Factors = [candidate.Factors, factor];
            if options.HardToChange
                candidate.Hard = [candidate.Hard, name];
            end
            previous = obj.SelectedFactor;
            obj.SelectedFactor = name;
            try
                obj.change("Added factor " + name + note, candidate, "factors");
            catch problem
                obj.SelectedFactor = previous;
                rethrow(problem);
            end
        end

        function setFactor(obj, name, options)
            %setFactor - Change a factor
            %   setFactor(APP, NAME, Bounds=[LOW HIGH]) changes what is named
            %   and leaves the rest: Name (a new name; a typed limit follows
            %   it), Type, Bounds, Levels, Unit and HardToChange, as in
            %   addFactor.
            %
            %   See also addFactor, removeFactor
            arguments
                obj (1,1) patworks.app.Experiment
                name {mustBeTextScalar}
                options.Name {mustBeTextScalar}
                options.Type {mustBeTextScalar}
                options.Bounds
                options.Levels
                options.Unit {mustBeTextScalar}
                options.HardToChange (1,1) logical
            end
            obj.requireEditable();
            candidate = obj.State;
            k = obj.factorIndex(name);
            old = candidate.Factors(k).Name;
            factor = editFactor(candidate.Factors(k), options);
            action = "Factor " + old;
            if isfield(options, 'HardToChange')
                candidate.Hard = candidate.Hard(candidate.Hard ~= old);
                if options.HardToChange
                    candidate.Hard = [candidate.Hard, old];
                    action = action + " is hard to change";
                end
                candidate.Hard = orderedLike(candidate.Hard, factorNames(candidate.Factors));
            end
            if isfield(options, 'Name') && string(options.Name) ~= old
                others = factorNames(candidate.Factors);
                [new, note] = obj.validName(options.Name, others(others ~= old));
                factor.Name = new;
                candidate.Hard(candidate.Hard == old) = new;
                candidate.Shown(candidate.Shown == old) = new;
                if ~isempty(candidate.Constraint)
                    candidate.Constraint = regexprep(candidate.Constraint, "\<" + old + "\>", new);
                end
                action = action + " → " + new + note;
            end
            candidate.Factors(k) = factor;
            previous = obj.SelectedFactor;
            obj.SelectedFactor = factor.Name;
            try
                obj.change(action + ": " + rangeText(factor), candidate, "factors");
            catch problem
                obj.SelectedFactor = previous;
                rethrow(problem);
            end
        end

        function removeFactor(obj, name)
            %removeFactor - Take a factor out of the experiment
            %   removeFactor(APP, NAME) also drops what depended on it, such as
            %   the number of groups of the only hard-to-change factor. A limit
            %   that names it stays, to be corrected.
            %
            %   See also addFactor
            arguments
                obj (1,1) patworks.app.Experiment
                name {mustBeTextScalar}
            end
            obj.requireEditable();
            candidate = obj.State;
            k = obj.factorIndex(name);
            name = candidate.Factors(k).Name;
            candidate.Factors(k) = [];
            candidate.Hard = candidate.Hard(candidate.Hard ~= name);
            names = factorNames(candidate.Factors);
            previous = obj.SelectedFactor;
            if previous == name
                obj.SelectedFactor = "";
                if ~isempty(names)
                    obj.SelectedFactor = names(min(k, numel(names)));
                end
            end
            try
                obj.change("Removed factor " + name, candidate, "factors");
            catch problem
                obj.SelectedFactor = previous;
                rethrow(problem);
            end
        end

        function setConstraint(obj, text)
            %setConstraint - Limits on combinations of factors
            %   setConstraint(APP, "Temperature + 10*pH <= 140") keeps every run
            %   within the limit. Give several as a string array or separated
            %   by ";"; "" removes them. See patworks.doe.linearConstraint for
            %   what can be written.
            arguments
                obj (1,1) patworks.app.Experiment
                text {mustBeText}
            end
            obj.requireFree();
            conditions = splitConditions(text);
            candidate = obj.State;
            if ~isempty(conditions)
                % Whether it can be read does not depend on the ranges.
                patworks.doe.linearConstraint(looseSchema(candidate.Factors), conditions);
            end
            if isequal(conditions, candidate.Constraint) && candidate.ScriptLimit == ""
                return
            end
            candidate.Constraint = conditions;
            candidate.ScriptLimit = "";
            action = "No limits on combinations";
            if ~isempty(conditions)
                action = "Limit: " + strjoin(conditions, "; ");
            end
            obj.change(action, candidate, "factors");
        end

        % ---- goal and design ---------------------------------------------------

        function setGoal(obj, goal)
            %setGoal - What you want to learn
            %   setGoal(APP, "screen") - which factors matter;
            %   setGoal(APP, "predict") - how the response changes over the
            %   whole region; setGoal(APP, "optimize") - where it is best.
            %   Settings that you fixed yourself stay.
            %
            %   See also useSuggestion
            arguments
                obj (1,1) patworks.app.Experiment
                goal {mustBeTextScalar, mustBeMember(goal, ["screen", "predict", "optimize"])}
            end
            obj.requireEditable();
            candidate = obj.State;
            candidate.Goal = string(goal);
            if candidate.Goal == obj.State.Goal
                return
            end
            if candidate.Given
                candidate.Chosen = struct();     % the settings of the plan you opened
            end
            obj.change("Goal: " + goalText(candidate.Goal), candidate, "design");
        end

        function useSuggestion(obj)
            %useSuggestion - Drop the design settings that you fixed
            %   useSuggestion(APP) lets patworks.doe.suggestDesign decide the
            %   family, the model, the runs, center runs and repeats again.
            %   Blocks, seed and starts stay.
            %
            %   See also setDesign, setGoal
            arguments
                obj (1,1) patworks.app.Experiment
            end
            obj.requireEditable();
            candidate = obj.State;
            candidate.Chosen = struct();
            if isequaln(candidate, obj.State) && ~candidate.Given
                obj.setStatus("The suggestion is in use.");
                return
            end
            obj.change("Suggestion in use", candidate, "factors");
        end

        function setDesign(obj, options)
            %setDesign - Fix one or more settings of the design
            %   setDesign(APP, NumRuns=20) fixes the number of runs; what you
            %   do not fix follows the suggestion for it. [] or "" gives a
            %   setting back to the suggestion. A setting that cannot give a
            %   plan is refused and the plan stays.
            %
            %   Options:
            %       Family, Model, NumRuns, CenterPoints, Replicates,
            %       NumWholePlots, Generators - see patworks.doe.suggestDesign.
            %                       A family of fixed size drops a number of
            %                       runs that you chose before
            %       NumBlocks     - number of blocks, such as days or lots
            %       BlockEffects  - "fixed": you want to compare just these
            %                       blocks; "random": they stand for many more
            %       Seed          - number that fixes the random order and the
            %                       search
            %       NumStarts     - random starts of a search; more is slower and
            %                       finds the best plan more surely
            %
            %   See also useSuggestion, searchPlan
            arguments
                obj (1,1) patworks.app.Experiment
                options.Family {mustBeTextScalar}
                options.Model {mustBeTextScalar}
                options.NumRuns {mustBeNumeric}
                options.CenterPoints {mustBeNumeric}
                options.Replicates {mustBeNumeric}
                options.NumBlocks (1,1) double {mustBeInteger, mustBePositive}
                options.BlockEffects {mustBeTextScalar, mustBeMember(options.BlockEffects, ...
                    ["fixed", "random"])}
                options.NumWholePlots {mustBeNumeric}
                options.Generators {mustBeTextScalar}
                options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, ...
                    mustBeLessThanOrEqual(options.Seed, 4294967295)}
                options.NumStarts (1,1) double {mustBeInteger, mustBePositive}
            end
            obj.requireEditable();
            candidate = obj.State;
            chosen = candidate.Chosen;
            done = strings(1, 0);
            for name = reshape(string(fieldnames(options)), 1, [])
                value = options.(name);
                if ismember(name, ["NumBlocks", "BlockEffects", "Seed", "NumStarts"])
                    if ischar(value)
                        value = string(value);
                    end
                    candidate.Settings.(name) = value;
                    done(end+1) = settingText(name, value); %#ok<AGROW>
                    continue
                end
                value = checkedSetting(name, value);
                if isempty(value)
                    if isfield(chosen, name)
                        chosen = rmfield(chosen, name);
                    end
                    done(end+1) = settingText(name, "suggested"); %#ok<AGROW>
                else
                    chosen.(name) = value;
                    done(end+1) = settingText(name, value); %#ok<AGROW>
                end
            end
            if isempty(done)
                return
            end
            if isfield(options, 'Family') && isfield(chosen, 'Family')
                if ~sizeIsFree(chosen.Family) && ~isfield(options, 'NumRuns') && isfield(chosen, 'NumRuns')
                    chosen = rmfield(chosen, 'NumRuns');
                end
                if chosen.Family ~= "fractional-factorial" && isfield(chosen, 'Generators')
                    chosen = rmfield(chosen, 'Generators');
                end
            end
            candidate.Chosen = chosen;
            obj.change(strjoin(done, ", "), candidate, "design");
        end

        function searchPlan(obj)
            %searchPlan - Search the runs of an optimal plan (R)
            %   searchPlan(APP) runs the search for the settings on the screen.
            %   A search that takes less than about a second runs by itself
            %   when a setting changes; a longer one waits for this method.
            %   The status bar counts the starts. Esc, Stop or cancelSearch
            %   ends the search, and the plan and the settings stay as they
            %   were. No other change is possible while it runs
            %   (patworks:app:Busy).
            %
            %   See also cancelSearch, setDesign
            arguments
                obj (1,1) patworks.app.Experiment
            end
            obj.requireEditable();
            mustBePlanned(obj.State);
            [candidate, problem] = obj.prepare(obj.State);
            if ~isempty(problem)
                error('patworks:app:NoPlan', 'There is nothing to search yet: %s', problem.message);
            end
            if ~isSearched(candidate.Options.Family)
                candidate = obj.State;
                candidate.Given = false;
                if isequaln(candidate, obj.State)
                    obj.setStatus("This plan follows from the factors: there is nothing to search.");
                else
                    obj.change("New plan", candidate, "design");
                end
                return
            end
            limit = obj.limitFcn(candidate.Schema, candidate.Constraint, candidate.ScriptLimit);
            obj.IsRunning = true;
            obj.CancelRequested = false;
            running = onCleanup(@() obj.endRun());
            obj.syncSearchButton();
            obj.setStatus(sprintf('Search: start 1 of %d', candidate.Options.NumStarts));
            stopwatch = tic;
            drawnow;
            try
                plan = makePlan(candidate.Schema, candidate.Options, limit, limitText(candidate), ...
                    @(info) obj.onSearchPass(info));
            catch problem
                clear running
                if ~isvalid(obj) || obj.IsClosed
                    return                  % the window was closed during the search
                end
                if problem.identifier == "patworks:doe:SearchStopped"
                    obj.setStatus("Search stopped. Nothing was changed.");
                    return
                end
                rethrow(scriptLimitProblem(problem, candidate));
            end
            clear running
            if ~isvalid(obj) || obj.IsClosed
                return
            end
            candidate = obj.withPlan(candidate, plan);
            action = sprintf("Search finished: %d starts in %.1f s", candidate.Options.NumStarts, toc(stopwatch));
            if obj.State.Given
                action = action + " · " + newPlanNote(obj.State.Plan);
            end
            obj.transact(action, candidate);
        end

        function cancelSearch(obj)
            %cancelSearch - Stop the search; nothing is changed (Esc)
            arguments
                obj (1,1) patworks.app.Experiment
            end
            if obj.IsRunning
                obj.CancelRequested = true;
                obj.setStatus("Stopping the search …");
            end
        end

        function setAssumed(obj, options)
            %setAssumed - The numbers that you assume before the runs are done
            %   setAssumed(APP, EffectSize=E, ResidualSD=S) sets the effect
            %   worth finding and the scatter of one run. The two change what
            %   is said about the plan, not the plan.
            %
            %   Options:
            %       EffectSize - the change of the response that you do not want
            %                    to miss
            %       Unit       - "scatter": EffectSize counts scatters;
            %                    "response": it is in units of the response
            %       ResidualSD - standard deviation of repeated runs
            %       WholePlotVarianceRatio - variance between groups of runs with
            %                    one setting of the hard-to-change factors,
            %                    divided by the variance between runs. 4 means
            %                    that groups scatter twice as much as runs
            %       BlockVarianceRatio - the same for blocks of the kind
            %                    "random"
            %     The two ratios change the plan.
            arguments
                obj (1,1) patworks.app.Experiment
                options.EffectSize (1,1) double {mustBeReal, mustBeFinite, mustBePositive}
                options.Unit {mustBeTextScalar, mustBeMember(options.Unit, ["scatter", "response"])}
                options.ResidualSD (1,1) double {mustBeReal, mustBeFinite, mustBePositive}
                options.WholePlotVarianceRatio (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative}
                options.BlockVarianceRatio (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative}
            end
            obj.requireFree(false);
            candidate = obj.State;
            for name = ["EffectSize", "ResidualSD", "WholePlotVarianceRatio", "BlockVarianceRatio"]
                if isfield(options, name)
                    candidate.Assumed.(name) = options.(name);
                end
            end
            if isfield(options, 'Unit')
                candidate.Assumed.EffectUnit = string(options.Unit);
            end
            if isequaln(candidate, obj.State)
                return
            end
            old = obj.State.Assumed;
            new = candidate.Assumed;
            changesPlan = (new.WholePlotVarianceRatio ~= old.WholePlotVarianceRatio && ...
                ~isempty(candidate.Hard)) || (new.BlockVarianceRatio ~= old.BlockVarianceRatio && ...
                candidate.Settings.NumBlocks > 1 && candidate.Settings.BlockEffects == "random");
            action = "Assumed: effect " + effectText(candidate) + ", scatter " + shortNumber(new.ResidualSD);
            if changesPlan
                obj.requireEditable();
                obj.change("Assumed: variance ratio of groups " + shortNumber(new.WholePlotVarianceRatio) + ...
                    ", of blocks " + shortNumber(new.BlockVarianceRatio), candidate, "design");
            else
                obj.transact(action, candidate);
            end
        end

        % ---- compare -----------------------------------------------------------

        function holdPlan(obj)
            %holdPlan - Keep this plan and compare the next ones with it (H)
            %   holdPlan(APP) draws the plan in gray behind the plans you make
            %   next and compares their expected prediction errors.
            %
            %   See also releasePlan
            arguments
                obj (1,1) patworks.app.Experiment
            end
            obj.requireFree(false);
            state = obj.State;
            if isempty(state.Plan)
                error('patworks:app:NoPlan', 'There is no plan to hold yet.');
            end
            if ~isempty(state.Held) && isequaln(state.Held.Plan, state.Plan)
                obj.setStatus("This plan is already held.");
                return
            end
            candidate = state;
            recipe = struct('Factors', state.Factors, 'Constraint', state.Constraint, ...
                'ScriptLimit', state.ScriptLimit, 'Options', state.Options, 'Given', state.Given);
            candidate.Held = struct('Plan', state.Plan, 'Label', planLabel(state.Plan), 'Recipe', recipe);
            obj.transact("Held this plan (" + candidate.Held.Label + ")", candidate);
        end

        function releasePlan(obj)
            %releasePlan - Compare with no plan any more
            %
            %   See also holdPlan
            arguments
                obj (1,1) patworks.app.Experiment
            end
            obj.requireFree(false);
            if isempty(obj.State.Held)
                obj.setStatus("No plan is held.");
                return
            end
            candidate = obj.State;
            candidate.Held = [];
            obj.transact("Released the held plan", candidate);
        end

        % ---- results -------------------------------------------------------------

        function setResponses(obj, names, units)
            %setResponses - What is measured in every run
            %   setResponses(APP, ["Yield" "Impurity"], ["%" "%"]) names the
            %   results and their units (default ""). Values stay with their
            %   name; when only the names change, with their column.
            arguments
                obj (1,1) patworks.app.Experiment
                names {mustBeText}
                units {mustBeText} = strings(1, 0)
            end
            obj.requireFree(false);
            candidate = obj.State;
            names = checkedResponses(names, factorNames(candidate.Factors));
            units = checkedUnits(units, numel(names));
            old = candidate.Responses;
            values = NaN(size(old.Values, 1), numel(names));
            [known, at] = ismember(names, old.Names);
            values(:, known) = old.Values(:, at(known));
            if numel(names) == numel(old.Names)
                values = old.Values;
                if any(known) && ~all(known == (at == 1:numel(names)))
                    values(:, known) = old.Values(:, at(known));   % the order changed
                    values(:, ~known) = NaN;
                end
            end
            lost = nnz(~isnan(old.Values)) - nnz(~isnan(values));
            candidate.Responses = struct('Names', names, 'Units', units, 'Values', values, ...
                'File', "", 'Note', "");
            if isequal(names, old.Names)
                candidate.Responses.File = old.File;
                candidate.Responses.Note = old.Note;
            end
            candidate.Plan = withoutLostResults(candidate.Plan, values);
            if isequaln(candidate, obj.State)
                return
            end
            action = "Responses: " + strjoin(names, ", ");
            if lost > 0
                action = action + sprintf(" (%d results removed)", lost);
            end
            obj.transact(action, candidate);
        end

        function setResult(obj, runID, response, value)
            %setResult - Type the result of one run
            %   setResult(APP, "RUN-000003", "Yield", 78.4) stores the value;
            %   NaN removes it.
            %
            %   See also readResults, clearResults
            arguments
                obj (1,1) patworks.app.Experiment
                runID {mustBeTextScalar}
                response {mustBeTextScalar}
                value (1,1) double {mustBeReal}
            end
            obj.requireFree(false);
            candidate = obj.State;
            if isempty(candidate.Plan)
                error('patworks:app:NoPlan', 'Results belong to the runs of a plan, and there is no plan yet.');
            end
            row = find(candidate.Plan.RunIDs == string(runID), 1);
            if isempty(row)
                error('patworks:app:RunID', 'The plan has no run %s.', string(runID));
            end
            column = find(candidate.Responses.Names == string(response), 1);
            if isempty(column)
                error('patworks:app:Response', '%s is not one of the responses (%s).', string(response), ...
                    strjoin(candidate.Responses.Names, ", "));
            end
            if isinf(value)
                error('patworks:app:Value', 'A result must be a finite number.');
            end
            if isequaln(candidate.Responses.Values(row, column), value)
                return
            end
            candidate.Responses.Values(row, column) = value;
            candidate.Responses.File = "";
            if ~isnan(value) && isfield(candidate.Plan, 'RunStates') && candidate.Plan.RunStates(row) ~= ""
                candidate.Plan.RunStates(row) = "made";      % it has a result after all
            end
            candidate.Plan = withoutLostResults(candidate.Plan, candidate.Responses.Values);
            text = shortNumber(value);
            if isnan(value)
                text = "removed";
            end
            obj.transact(string(runID) + ", " + string(response) + ": " + text, candidate);
        end

        function readResults(obj, file)
            %readResults - Read the results from a filled run sheet
            %   readResults(APP, FILE) matches the rows of a .csv, .txt, .tsv or
            %   Excel file to the runs by their RunID
            %   (patworks.doe.joinResults). Runs that are not measured yet may be
            %   empty or left out. Every column that is not part of the run
            %   sheet is a response. Of a plan with rounds the sheets can be
            %   read one after the other: the results that are there stay, and
            %   a value in the new sheet takes the place of an older one.
            %
            %   See also saveRunSheet, setResult
            arguments
                obj (1,1) patworks.app.Experiment
                file {mustBeTextScalar}
            end
            obj.requireFree(false);
            candidate = obj.State;
            if isempty(candidate.Plan)
                error('patworks:app:NoPlan', 'Results belong to the runs of a plan, and there is no plan yet.');
            end
            quiet = silence(); %#ok<NASGU>
            source = string(file);
            isMore = hasRounds(candidate.Plan) && hasResults(candidate);
            if isMore
                source = {resultTable(candidate), source};
            end
            [results, info, candidate.Plan] = readSheets(candidate.Plan, source, []);
            names = reshape(string(info.ResponseNames), 1, []);
            units = strings(1, numel(names));
            [known, at] = ismember(names, candidate.Responses.Names);
            units(known) = candidate.Responses.Units(at(known));
            note = "";
            if ~isempty(info.ChangedSettings)
                words = "the planned settings are used.";
                if isfield(candidate.Plan, 'MadeRuns')
                    words = "the plan keeps both, and the analysis takes those of the file.";
                end
                note = sprintf("The settings of %d runs in the file differ from the plan (%s); %s", ...
                    numel(info.ChangedSettings), shortList(info.ChangedSettings), words);
            end
            candidate.Responses = struct('Names', names, 'Units', units, 'Values', results{:, 2:end}, ...
                'File', string(file), 'Note', note);
            if isMore
                candidate.Responses.File = "";         % the values come from more than this file
            end
            measured = nnz(any(~isnan(candidate.Responses.Values), 2));
            obj.transact(sprintf("Read the results of %d of %d runs: %s", measured, ...
                numel(candidate.Plan.RunIDs), strjoin(names, ", ")), candidate);
        end

        function clearResults(obj)
            %clearResults - Remove every result, so that the plan can change again
            arguments
                obj (1,1) patworks.app.Experiment
            end
            obj.requireFree(false);
            if ~hasResults(obj.State)
                obj.setStatus("There are no results.");
                return
            end
            candidate = obj.State;
            candidate.Responses.Values(:) = NaN;
            candidate.Responses.File = "";
            candidate.Responses.Note = "";
            candidate.Plan = withoutLostResults(candidate.Plan, candidate.Responses.Values);
            obj.EntryFor = {"", []};                % the field starts again with the first run
            obj.transact("Removed the results", candidate);
        end

        function saveRunSheet(obj, file)
            %saveRunSheet - Write the run sheet to a new .csv file
            %   saveRunSheet(APP, FILE) writes the runs in the order to run,
            %   with an empty column for every response
            %   (patworks.doe.exportPlan). Fill it in at the instrument and
            %   read it with readResults. An existing file is never
            %   overwritten.
            arguments
                obj (1,1) patworks.app.Experiment
                file {mustBeTextScalar}
            end
            obj.requireWindow();
            if isempty(obj.State.Plan)
                error('patworks:app:NoPlan', 'There is no plan to write yet.');
            end
            [~, ~, extension] = fileparts(string(file));
            if lower(extension) ~= ".csv"
                error('patworks:app:File', 'Give the run sheet a name that ends in .csv.');
            end
            patworks.doe.exportPlan(obj.State.Plan, string(file), ResponseNames=obj.State.Responses.Names);
            obj.setStatus("Run sheet written to " + string(file));
        end

        function surface = analyse(obj)
            %analyse - Open the results in the Response surface window
            %   SURFACE = analyse(APP) opens patworks.app.ResponseSurface on the
            %   plan and its results. At least one response needs as many
            %   results as the model has terms. The two windows are
            %   independent: a later change here does not reach the other.
            arguments
                obj (1,1) patworks.app.Experiment
            end
            obj.requireWindow();
            state = obj.State;
            if isempty(state.Plan)
                error('patworks:app:NoPlan', 'There is no plan yet.');
            end
            count = 0;
            if ~isempty(state.Responses.Names)
                count = max(sum(~isnan(state.Responses.Values), 1));
            end
            needed = size(state.Plan.Terms, 1);
            if count < needed
                error('patworks:app:NoResults', ...
                    '%d of %d runs have results; the model needs at least %d.', count, ...
                    numel(state.Plan.RunIDs), needed);
            end
            if ~surfaceWindowExists()
                error('patworks:app:NotAvailable', ...
                    ['This version of PATworks has no Response surface window. Use result(app).Plan and ' ...
                    'result(app).Results with patworks.doe.fitResponseSurface.']);
            end
            visible = "on";
            if obj.hasWindow()
                visible = string(obj.Figure.Visible);
            end
            surface = patworks.app.ResponseSurface(obj.Plan, resultTable(state), ...
                ResponseUnits=state.Responses.Units, VariableName="plan", ResultsName="results", ...
                Visible=visible);
            obj.ChildWindow = surface;
            obj.SentAt = string(datetime("now", "Format", "HH:mm"));
            obj.SentState = {state.Plan, state.Responses};
            if obj.hasWindow()
                obj.syncResultsPage();
            end
            obj.setStatus("Results sent at " + obj.SentAt + ".");
        end

        % ---- view -----------------------------------------------------------------

        function showFactors(obj, names)
            %showFactors - The factors of the plot "Where the runs are"
            %   showFactors(APP, ["Time" "pH"]) draws Time across and pH up.
            %   Three parts of a mixture are drawn as a triangle. Not a change:
            %   undo skips it.
            arguments
                obj (1,1) patworks.app.Experiment
                names {mustBeText}
            end
            obj.requireWindow();
            names = reshape(string(names), 1, []);
            if isempty(obj.State.Schema)
                error('patworks:app:NoPlan', 'The factors do not go together yet: %s', obj.State.Problem);
            end
            views = factorViews(obj.State.Schema);
            fits = cellfun(@(v) isequal(sort(v), sort(names)), views);
            if ~any(fits)
                error('patworks:app:Factor', ...
                    'Show two different factors of the experiment, or the three parts of a mixture.');
            end
            candidate = obj.State;
            candidate.Shown = names;
            obj.transact("Showing " + strjoin(names, ", "), candidate, Record=false);
        end

        function showPage(obj, name)
            %showPage - Show a page of the side bar (1, 2, 3)
            %   showPage(APP, PAGE) with "factors", "plan" or "results". Not a
            %   change: undo skips it.
            arguments
                obj (1,1) patworks.app.Experiment
                name {mustBeTextScalar, mustBeMember(name, ["factors", "plan", "results"])}
            end
            obj.requireWindow();
            obj.Page = string(name);
            if obj.Page == "results"
                obj.offerNextRun();
            end
            obj.refreshView("Page: " + obj.Page, 0, obj.SelectBudgetMs);
        end

        function value = commit(obj)
            %COMMIT - Hand back the plan (Use plan)
            %   VALUE = COMMIT(APP) returns result(APP) and fires Committed.
            %   There must be a plan (patworks:app:NoPlan).
            %
            %   See also result
            obj.requireFree(false);
            if isempty(obj.State.Plan)
                error('patworks:app:NoPlan', 'There is no plan yet: %s', obj.State.Problem);
            end
            value = commit@patworks.app.internal.AppWindow(obj);
        end

        % ---- result -----------------------------------------------------------------

        function value = result(obj)
            %RESULT - The plan, what it can show, and its results
            %   VALUE = RESULT(APP) is a struct:
            %       Factors       - patworks.doe.FactorSchema ([] while the
            %                       factors do not go together)
            %       Plan          - struct of patworks.doe.design ([] without)
            %       RunSheet      - patworks.doe.planRunSheet(Plan)
            %       Suggestion    - struct of patworks.doe.suggestDesign
            %       Precision     - struct of patworks.doe.predictionError
            %       Power         - table of patworks.doe.designPower
            %       Assumed       - struct with the numbers you assumed:
            %                       EffectSize, EffectUnit, ResidualSD,
            %                       WholePlotVarianceRatio, BlockVarianceRatio
            %       Held          - struct Plan, Precision, Power of the held
            %                       plan, or []
            %       Results       - results in the standard order of the plan
            %                       (table with RunID), empty without any
            %       ResponseUnits - their units
            %       Restore       - reopens the window as it is
            %
            %   See also generateCode, commit
            arguments
                obj (1,1) patworks.app.Experiment
            end
            value = struct('Factors', obj.Schema, 'Plan', obj.Plan, 'RunSheet', [], ...
                'Suggestion', obj.Suggestion, 'Precision', [], 'Power', [], 'Assumed', obj.Assumed, ...
                'Held', obj.Held, 'Results', obj.Results, 'ResponseUnits', obj.State.Responses.Units, ...
                'Restore', obj.restorePoint());
            if ~isempty(value.Plan)
                value.RunSheet = patworks.doe.planRunSheet(value.Plan);
                value.Precision = obj.Numbers.This.Precision;
                value.Power = obj.Numbers.This.Power;
            end
        end

        function code = generateCode(obj)
            %generateCode - The plan and its numbers as a script
            %   CODE = generateCode(APP) uses only public functions. It defines
            %   factors, suggestion, plan, runSheet, precision and power, with a
            %   held plan heldPlan, heldPrecision and heldPower, and with results
            %   the table results and responseUnits, equal to result(APP). Every
            %   setting is written out, so the script does not follow a later
            %   change of the suggestions. While there is no plan the script
            %   ends in a comment that says why.
            %
            %   See also result
            arguments
                obj (1,1) patworks.app.Experiment
            end
            code = strjoin(obj.scriptLines(), newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the plan you hand back
            %   R = patworks.app.Experiment.pick(...) opens the window like
            %   patworks.app.Experiment(...) and waits. R is result(APP) when
            %   you press "Use plan" and [] when you close the window.
            %
            %   See also result, commit
            name = "";
            try
                name = string(inputname(1));
            catch
                % An expression, or no input.
            end
            args = patworks.app.internal.AppWindow.pickArguments(varargin, name);
            app = patworks.app.Experiment(args{:});
            value = app.waitForResult();
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % The precision and the power of the plan and of the held plan;
            % kept from before when neither the plan nor the assumed numbers
            % changed. Plans are made in complete, before the transaction.
            if obj.IsRunning
                error('patworks:app:Busy', 'A search is running: stop it first (Esc).');
            end
            numbers = struct('This', [], 'Held', []);
            if ~isempty(candidate.Plan)
                numbers.This = obj.numbersOf(candidate.Plan, candidate.Constraint, ...
                    candidate.ScriptLimit, candidate.Assumed);
            end
            if ~isempty(candidate.Held)
                recipe = candidate.Held.Recipe;
                numbers.Held = obj.numbersOf(candidate.Held.Plan, recipe.Constraint, ...
                    recipe.ScriptLimit, candidate.Assumed);
            end
            obj.Numbers = numbers;
        end

        function draw(obj)
            obj.syncSidebar();
            obj.phase("side bar");
            % The plots only when something they show changed: another page or
            % a typed result leaves them, and your zoom, as they are.
            state = obj.State;
            shows = {state.Plan, state.Schema, state.Shown, state.Held, state.Constraint, state.Waiting};
            if ~isequaln(shows, obj.Drawn.Runs)
                obj.Drawn.Runs = [];                % drawn again if this draw fails
                obj.drawRuns();
                obj.Drawn.Runs = shows;
            end
            obj.phase("runs");
            shows = {obj.Numbers, state.Waiting, unitPhrase(state), effectText(state)};
            if ~isequaln(shows, obj.Drawn.Numbers)
                obj.Drawn.Numbers = [];
                obj.drawPrecision();
                obj.drawPower();
                obj.Drawn.Numbers = shows;
            end
            obj.phase("precision and power");
            obj.syncSheet();
            obj.syncCheckLine();
            obj.phase("run sheet");
        end

        function fields = restoreFields(obj)
            fields = struct('Page', obj.Page, 'SelectedFactor', obj.SelectedFactor, ...
                'Numbers', obj.Numbers);
        end

        function state = restoreState(obj, restore, sameInput)
            fields = restore.Fields;
            if isfield(fields, 'Page') && ismember(fields.Page, ["factors", "plan", "results"])
                obj.Page = fields.Page;
            end
            if isfield(fields, 'SelectedFactor')
                obj.SelectedFactor = fields.SelectedFactor;
            end
            % The numbers carry the plan and the assumptions they belong to,
            % so they are right for any input (numbersOf compares both).
            if isfield(fields, 'Numbers')
                obj.Numbers = fields.Numbers;
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
        end

        function stamp = inputStamp(obj)
            stamp = obj.StampCache;
        end

        function tf = sameResult(~, a, b)
            % The factors shown in the first plot are only the view.
            tf = isequaln(rmfield(a, 'Shown'), rmfield(b, 'Shown'));
        end

        function text = describeResult(~, value)
            text = "the plan (" + planLabel(value.Plan) + ")";
        end

        function navigate(obj, offset)
            % Arrow keys: the factor whose settings the side bar shows.
            names = factorNames(obj.State.Factors);
            if obj.Page ~= "factors" || isempty(names)
                return
            end
            k = find(names == obj.SelectedFactor, 1);
            if isempty(k)
                k = 1;
            else
                k = min(max(k + offset, 1), numel(names));
            end
            obj.selectFactor(names(k));
        end

        function removeSelection(obj)
            if obj.Page == "factors" && obj.SelectedFactor ~= ""
                obj.removeFactor(obj.SelectedFactor);
            end
        end

        function height = minimumPlotHeight(~)
            height = 560;
        end

        function tf = hasRuns(~)
            tf = true;
        end

        function stopRun(obj)
            obj.cancelSearch();
        end

        function handled = onKey(obj, event)
            handled = true;
            modifiers = lower(string(event.Modifier));
            if any(ismember(modifiers, ["control", "command", "meta", "alt"]))
                handled = false;
                return
            end
            switch lower(string(event.Key))
                case {"1", "numpad1"}
                    obj.showPage("factors");
                case {"2", "numpad2"}
                    obj.showPage("plan");
                case {"3", "numpad3"}
                    obj.showPage("results");
                case "r"
                    obj.searchPlan();
                case "h"
                    obj.holdPlan();
                case "t"
                    obj.showNextFactors();
                case "leftarrow"
                    obj.moreRuns(-1);
                case "rightarrow"
                    obj.moreRuns(1);
                case "escape"
                    obj.cancelSearch();
                otherwise
                    handled = false;
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "1 2 3", "Factors, Plan, Results"; ...
                "← →", "One run fewer or more (optimal and Latin hypercube plans)"; ...
                "R", "Search the plan"; ...
                "Esc", "Stop the search, hide this help"; ...
                "H", "Hold this plan to compare with"; ...
                "T", "Next two factors in the first plot"; ...
                "↑ ↓", "Select a factor (page Factors)"; ...
                "Delete", "Remove the selected factor (page Factors)"; ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "Ctrl+C", "Copy as code"; ...
                "F1", "Show or hide this help"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Tap a circle", "Settings and run numbers"; ...
                "Tap a bar or dot", "The term and its chance"; ...
                "Type in the run sheet", "The result of a run"; ...
                "Drag", "Pan"; ...
                "Scroll, pinch", "Zoom"; ...
                "Double-click", "Reset the view"];
        end
    end

    methods (Access = private)
        % ---- input -------------------------------------------------------------

        function readInput(obj, input, options)
            % The factors, or the plan with its constraint function put aside.
            if isempty(input) && ~isa(input, 'patworks.doe.FactorSchema')
                obj.InputKind = "example";
                schema = patworks.doe.FactorSchema(["Temperature", "pH", "Time"], ...
                    Bounds=[40 80; 5 8; 10 60], Units=["degC", "", "min"]);
                obj.InputFactors = factorsOf(schema);
                key = "example";
            elseif isa(input, 'patworks.doe.FactorSchema') && isscalar(input)
                obj.InputKind = "schema";
                obj.InputFactors = factorsOf(input);
                key = input.toStruct();
            elseif isstruct(input) && isscalar(input) && all(isfield(input, ...
                    {'Schema', 'PhysicalRuns', 'RunIDs', 'RunOrder', 'Model', 'Terms', 'Provenance', ...
                    'Diagnostics'}))
                if any(strip(string(options.Constraint)) ~= "", 'all') || ~isempty(options.HardToChange)
                    error('patworks:app:ExperimentInput', ...
                        ['Constraint and HardToChange describe a plan that is still to be made. A given ' ...
                        'plan is shown as it is; change it in the window.']);
                end
                obj.InputKind = "plan";
                obj.InputFactors = factorsOf(input.Schema);
                if isfield(input, 'Region') && ~isempty(input.Region.ConstraintFcn)
                    obj.ScriptFcn = input.Region.ConstraintFcn;
                    obj.ScriptText = string(func2str(obj.ScriptFcn));
                end
                obj.InputPlan = packed(input, obj.ScriptText);
                key = obj.InputPlan;
            else
                error('patworks:app:ExperimentInput', ...
                    ['Give the factors (patworks.doe.FactorSchema) or a plan (struct of ' ...
                    'patworks.doe.design), or nothing for an example.']);
            end
            obj.StampCache = patworks.app.internal.AppWindow.fingerprint(obj.InputKind, key, options.Results);
        end

        function state = startState(obj, options)
            state = struct('Factors', obj.InputFactors, 'Schema', [], 'Problem', "", 'Waiting', false, ...
                'Given', false, 'Hard', reshape(string(options.HardToChange), 1, []), ...
                'Constraint', splitConditions(options.Constraint), 'ScriptLimit', obj.ScriptText, ...
                'Goal', string(options.Goal), 'Chosen', struct(), ...
                'Settings', struct('NumBlocks', 1, 'BlockEffects', "fixed", 'Seed', 2300, 'NumStarts', 10), ...
                'Suggestion', [], 'Options', [], 'Plan', [], ...
                'Assumed', struct('EffectSize', options.EffectSize, 'EffectUnit', "scatter", ...
                'ResidualSD', options.ResidualSD, 'WholePlotVarianceRatio', 1, 'BlockVarianceRatio', 1), ...
                'Shown', strings(1, 0), 'Held', [], 'Responses', struct());
            names = factorNames(state.Factors);
            state.Hard = state.Hard(state.Hard ~= "");
            unknown = state.Hard(~ismember(state.Hard, names));
            if ~isempty(unknown)
                error('patworks:app:Factor', '%s is not one of the factors (%s).', unknown(1), ...
                    strjoin(names, ", "));
            end
            responses = reshape(string(options.ResponseNames), 1, []);
            readNames = isempty(responses);
            if readNames
                responses = "Result";
                if ismember("Result", names)
                    responses = "Measured";
                end
            end
            responses = checkedResponses(responses, names);
            units = options.ResponseUnits;
            if readNames && ~isempty(options.Results)
                units = strings(1, 0);          % read with the names below
            end
            state.Responses = struct('Names', responses, 'Units', checkedUnits(units, numel(responses)), ...
                'Values', NaN(0, numel(responses)), 'File', "", 'Note', "");
            if obj.InputKind == "plan"
                state = obj.openPlan(state);
            else
                state = obj.complete(state, "factors");
            end
            if isempty(options.Results)
                return
            end
            if isempty(state.Plan)
                error('patworks:app:NoPlan', 'Results belong to the runs of a plan: %s', state.Problem);
            end
            quiet = silence(); %#ok<NASGU>
            chosen = [];
            if ~readNames
                chosen = responses;
            end
            [results, info, state.Plan] = readSheets(state.Plan, options.Results, chosen);
            found = reshape(string(info.ResponseNames), 1, []);
            state.Responses = struct('Names', found, 'Units', checkedUnits(options.ResponseUnits, numel(found)), ...
                'Values', results{:, 2:end}, 'File', "", 'Note', "");
        end

        function state = openPlan(obj, state)
            % The plan as it was given, and its settings as if you had chosen
            % them, so that the next change alters one thing. What the window
            % has no setting for is named on the page Plan (lostParts).
            plan = obj.InputPlan;
            made = plan.Provenance;
            errors = valueOf(plan, 'ErrorStructure', struct());
            state.Schema = plan.Schema;
            state.Plan = plan;
            state.Given = true;
            chosen = struct('Family', string(valueOf(made, 'Family', "full-factorial")), ...
                'Model', string(plan.Model));
            state.Hard = reshape(string(valueOf(made, 'HardToChange', strings(1, 0))), 1, []);
            first = isFirstRound(plan);                % what the family planned
            if sizeIsFree(chosen.Family) || chosen.Family == "plackett-burman"
                chosen.NumRuns = nnz(first);
            end
            if isempty(state.Hard)
                chosen.CenterPoints = valueOf(made, 'CenterPoints', 0);
            end
            if valueOf(made, 'Replicates', 1) > 1
                chosen.Replicates = made.Replicates;
            end
            settings = valueOf(made, 'AlgorithmSettings', struct());
            if chosen.Family == "fractional-factorial"
                chosen.Generators = string(valueOf(settings, 'Generators', ""));
            end
            plots = valueOf(plan, 'WholePlots', []);
            if ~isempty(plots) && ~isempty(state.Hard) && valueOf(errors, 'Structured', false)
                % Without a mixed-model structure the groups only order the
                % runs: the plan states no ratio (0), and it has too few
                % groups. Then the suggested number and the usual 1 hold.
                chosen.NumWholePlots = numel(unique(plots));
                state.Assumed.WholePlotVarianceRatio = ratioOf(errors, 'WholePlotVarianceRatio');
            end
            effects = string(valueOf(errors, 'BlockEffects', "none"));
            if effects == "none" && keepsBlocks(plan)
                state.Settings.NumBlocks = numel(unique(plan.Blocks(first)));
            end
            if effects ~= "none"
                state.Settings.NumBlocks = numel(unique(plan.Blocks(first)));
                state.Settings.BlockEffects = effects;
                if effects == "random"
                    state.Assumed.BlockVarianceRatio = ratioOf(errors, 'BlockVarianceRatio');
                end
            end
            state.Settings.Seed = double(valueOf(made, 'Seed', 2300));
            state.Settings.NumStarts = double(valueOf(settings, 'NumStarts', 10));
            state.Chosen = chosen;
            if chosen.Family ~= "given"                % no family suggests such runs
                [prepared, problem] = obj.prepare(state);
                if isempty(problem)
                    state.Suggestion = prepared.Suggestion;
                end
            end
            state.Shown = shownFactors(state.Shown, state.Schema, []);
            state.Responses.Values = NaN(height(plan.PhysicalRuns), numel(state.Responses.Names));
        end

        % ---- from decisions to a plan ----------------------------------------------

        function change(obj, action, candidate, kind)
            % A change that can alter the plan. KIND "factors": kept also when
            % it makes no plan yet (a draft); "design": refused then, unless
            % there is no plan anyway.
            if isequaln(candidate, obj.State)
                obj.refreshView("No change");
                return
            end
            [candidate, notes] = obj.complete(candidate, kind);
            if ~isempty(notes)
                action = action + " · " + strjoin(notes, "; ");
            end
            obj.transact(action, candidate);
            if candidate.Waiting
                obj.setStatus(action + ". " + candidate.Problem);
            elseif candidate.Problem ~= ""
                obj.setStatus("No plan yet: " + candidate.Problem, "error");
            end
        end

        function [state, notes] = complete(obj, state, kind)
            % Schema, suggestion and plan for the decisions in STATE, or the
            % reason why there is no plan. An error leaves everything as it is.
            mustBePlanned(state);
            notes = strings(1, 0);
            if kind == "factors"
                [state, notes] = dropLost(state, obj.State);
            end
            if ~isempty(obj.State) && obj.State.Given
                notes(end+1) = newPlanNote(obj.State.Plan);
            end
            [state, problem] = obj.prepare(state);
            if isempty(problem)
                cost = searchCost(state);
                if cost > obj.SearchBudget
                    state.Waiting = true;
                    state.Problem = "Press Search on the page Plan (R) to make this plan; the search takes " + ...
                        "several seconds or more.";
                else
                    limit = obj.limitFcn(state.Schema, state.Constraint, state.ScriptLimit);
                    try
                        plan = makePlan(state.Schema, state.Options, limit, limitText(state), []);
                    catch problem
                        problem = scriptLimitProblem(problem, state);
                        mustBeOurs(problem);
                    end
                end
            end
            if ~isempty(problem)
                hasPlan = ~isempty(obj.State) && ~isempty(obj.State.Plan);
                if kind == "design" && hasPlan
                    rethrow(problem);
                end
                state.Problem = oneLine(problem.message);
            elseif ~state.Waiting
                state = obj.withPlan(state, plan);
                return
            end
            state.Shown = shownFactors(state.Shown, state.Schema, obj.State);
            state.Responses.Values = NaN(0, numel(state.Responses.Names));
        end

        function state = withPlan(obj, state, plan)
            state.Plan = plan;
            state.Problem = "";
            state.Waiting = false;
            state.Shown = shownFactors(state.Shown, state.Schema, obj.State);
            state.Responses.Values = NaN(height(plan.PhysicalRuns), numel(state.Responses.Names));
            state.Responses.File = "";
            state.Responses.Note = "";
        end

        function [state, problem] = prepare(obj, state)
            % The schema, the suggestion and the options of design, without the
            % plan; PROBLEM is the exception that says what is in the way.
            state.Given = false;
            state.Waiting = false;
            state.Problem = "";
            [state.Schema, state.Suggestion, state.Options, state.Plan] = deal([]);
            problem = [];
            try
                state.Schema = schemaOf(state.Factors);
                limit = obj.limitFcn(state.Schema, state.Constraint, state.ScriptLimit);
                given = suggestArguments(state);
                if ~isempty(limit)
                    given.ConstraintFcn = limit;
                end
                given = namedargs2cell(given);
                suggestion = patworks.doe.suggestDesign(state.Schema, given{:});
            catch problem
                problem = scriptLimitProblem(problem, state);
                mustBeOurs(problem);
                return
            end
            if isfield(suggestion.Options, 'ConstraintFcn')
                suggestion.Options.ConstraintFcn = limitText(state);
            end
            state.Suggestion = suggestion;
            state.Options = designOptions(suggestion.Options, state);
        end

        function [limit, missing] = limitFcn(obj, schema, conditions, script)
            % The constraint function for typed conditions, or the one of the
            % plan that was passed; [] without a limit. MISSING: it belongs to
            % a plan this window was not opened with. The function returned
            % then raises an error, so that the limit is never lost silently.
            limit = [];
            missing = false;
            if ~isempty(conditions)
                limit = patworks.doe.linearConstraint(schema, conditions);
            elseif script ~= ""
                limit = obj.ScriptFcn;
                missing = isempty(limit) || script ~= obj.ScriptText;
                if missing
                    limit = @missingLimit;
                end
            end
        end

        function plan = fullPlan(obj, plan, conditions, script)
            % The plan with its constraint function in place of the text.
            if ~isempty(plan) && isfield(plan, 'Region') && ~isempty(plan.Region.ConstraintFcn)
                plan.Region.ConstraintFcn = obj.limitFcn(plan.Schema, conditions, script);
            end
        end

        function numbers = numbersOf(obj, plan, conditions, script, assumed)
            % Precision and power of a plan at the assumed numbers.
            sd = assumed.ResidualSD;
            effect = effectSize(assumed);
            for known = {obj.Numbers.This, obj.Numbers.Held}
                numbers = known{1};
                if ~isempty(numbers) && numbers.SD == sd && numbers.Effect == effect && ...
                        isequaln(withoutRecord(numbers.Plan), withoutRecord(plan))
                    return
                end
            end
            numbers = struct('Plan', plan, 'SD', sd, 'Effect', effect, 'Precision', [], 'Power', [], ...
                'PrecisionNote', "", 'PowerNote', "");
            [~, missing] = obj.limitFcn(plan.Schema, conditions, script);
            plan = obj.fullPlan(plan, conditions, script);
            quiet = silence(); %#ok<NASGU>
            if missing
                numbers.PrecisionNote = "The limit of this plan is not available here.";
            else
                try
                    numbers.Precision = patworks.doe.predictionError(plan, ResidualSD=sd);
                catch problem
                    mustBeOurs(problem);
                    numbers.PrecisionNote = oneLine(problem.message);
                end
            end
            try
                numbers.Power = patworks.doe.designPower(plan, EffectSize=effect, ResidualSD=sd);
            catch problem
                mustBeOurs(problem);
                numbers.PowerNote = oneLine(problem.message);
            end
        end

        % ---- what can be done now ----------------------------------------------------

        function requireFree(obj, checkResults)
            % No search in progress and, unless CHECKRESULTS is false, no
            % results that belong to the plan.
            obj.requireWindow();
            if obj.IsRunning
                error('patworks:app:Busy', 'A search is running: stop it first (Esc).');
            end
            if (nargin < 2 || checkResults) && hasResults(obj.State)
                error('patworks:app:HasResults', ...
                    'Results are entered for this plan. Remove them or start a new window.');
            end
        end

        function requireEditable(obj)
            % As requireFree, and new plans can be made: a limit from a script
            % must be at hand.
            obj.requireFree();
            if obj.limitIsMissing()
                error('patworks:app:NoConstraint', '%s', missingLimitText());
            end
        end

        function tf = limitIsMissing(obj)
            [~, tf] = obj.limitFcn(obj.State.Schema, strings(1, 0), obj.State.ScriptLimit);
        end

        function stop = onSearchPass(obj, info)
            % Called by design after each pass of the search.
            stop = true;
            if ~isvalid(obj)
                return
            end
            if ~obj.CancelRequested
                obj.setStatus(sprintf('Search: start %d of %d', info.Start, info.NumStarts));
            end
            if ~isempty(obj.ProgressFcn)
                obj.ProgressFcn(obj, info);
            end
            drawnow limitrate;
            if isvalid(obj)
                stop = obj.CancelRequested || obj.IsClosed;
            end
        end

        function endRun(obj)
            if isvalid(obj)
                obj.IsRunning = false;
                obj.CancelRequested = false;
                if obj.hasWindow()
                    obj.syncSearchButton();
                end
            end
        end

        function moreRuns(obj, offset)
            % Left and right: only where the number of runs is free.
            suggestion = obj.State.Suggestion;
            if isempty(suggestion) || ~sizeIsFree(suggestion.Family)
                return
            end
            count = suggestion.NumRuns;
            if obj.State.Given
                count = height(obj.State.Plan.PhysicalRuns);
            end
            % Only whole repeats of the plan can be added.
            obj.setDesign(NumRuns=count + offset * max(1, settingsInForce(obj.State).Replicates));
        end

        function tf = showsExample(obj)
            % The factors are still those of the example, not your own.
            tf = obj.InputKind == "example" && isequaln(obj.State.Factors, obj.InputFactors);
        end

        function showNextFactors(obj)
            if isempty(obj.State.Schema)
                return
            end
            views = factorViews(obj.State.Schema);
            at = find(cellfun(@(v) isequal(v, obj.State.Shown), views), 1);
            if isempty(at)
                at = 0;
            end
            obj.showFactors(views{mod(at, numel(views)) + 1});
        end

        function selectFactor(obj, name)
            obj.SelectedFactor = name;
            obj.refreshView("Selected " + name, 0, obj.SelectBudgetMs);
        end

        function k = factorIndex(obj, name)
            names = factorNames(obj.State.Factors);
            k = find(names == string(name), 1);
            if isempty(k)
                error('patworks:app:Factor', '%s is not one of the factors (%s).', string(name), ...
                    strjoin(names, ", "));
            end
        end

        function [name, note] = validName(obj, text, taken)
            % A MATLAB name for the text, not in use yet, and what was changed.
            text = strip(string(text));
            if text == ""
                error('patworks:app:Factor', 'Give the factor a name.');
            end
            name = string(matlab.lang.makeValidName(text));
            note = "";
            if name ~= text
                note = " (""" + text + """ as a MATLAB name)";
            end
            if ismember(name, patworks.doe.internal.sheetColumns())
                error('patworks:app:Factor', '%s is a column of the run sheet; choose another name.', name);
            elseif ismember(name, taken)
                error('patworks:app:Factor', 'There is already a factor %s.', name);
            elseif ismember(name, obj.State.Responses.Names)
                error('patworks:app:Factor', '%s is already the name of a response.', name);
            end
        end

        % ---- code ----------------------------------------------------------------------

        function lines = scriptLines(obj)
            state = obj.State;
            held = state.Held;
            lines = "% Experiment planned in patworks.app.Experiment";
            if obj.showsExample()
                lines(end+1) = "% It was opened with example factors: replace them with your own";
            end

            % The plan that was passed, when something still comes from it.
            source = "";
            heldGiven = ~isempty(held) && (held.Recipe.Given || held.Recipe.ScriptLimit ~= "");
            if state.Given || state.ScriptLimit ~= "" || heldGiven
                source = obj.VariableName;
                lines(end+1) = "% " + source + ": the plan the window was opened with";
                if ~(state.Given && source == "plan")
                    [source, lines] = patworks.app.internal.scriptName(source, lines, ["factors", ...
                        "allowed", "suggestion", "plan", "runSheet", "precision", "power", "heldFactors", ...
                        "heldPlan", "heldPrecision", "heldPower", "results", "responseUnits"]);
                end
            end

            % Factors, limits and the suggestion.
            if state.Given
                if source ~= "plan"
                    lines(end+1) = "plan = " + source + ";";
                end
                lines = [lines, recordCode("plan", state.Plan, obj.InputPlan)];
                lines(end+1) = "factors = plan.Schema;";
            elseif ~isempty(state.Schema)
                lines = [lines, factorCode("factors", state.Schema)];
            end
            limit = "";
            if ~isempty(state.Constraint) && ~isempty(state.Suggestion)
                limit = "allowed";
                lines(end+1) = "allowed = " + constraintCode("factors", state.Constraint) + ";";
            elseif state.ScriptLimit ~= ""
                limit = source + ".Region.ConstraintFcn";
            end
            if ~isempty(state.Suggestion)
                given = suggestArguments(state);
                if limit ~= ""
                    given.ConstraintFcn = "";
                end
                lines = [lines, callCode("suggestion = patworks.doe.suggestDesign(", ...
                    ["factors", argumentCode(given, limit)], ");")];
            elseif state.Given
                lines(end+1) = "suggestion = [];";
            end

            % The plan and what it can show.
            if ~isempty(state.Plan)
                if ~state.Given
                    lines = [lines, designCode("plan", "factors", state.Options, limit), ...
                        recordCode("plan", state.Plan, withoutRecord(state.Plan))];
                end
                lines = [lines, "runSheet = patworks.doe.planRunSheet(plan);", ...
                    numbersCode("precision", "power", "plan", obj.Numbers.This, state)];
            end
            if ~isempty(held)
                lines = [lines, "", "% The plan held to compare with", ...
                    obj.heldCode(held, source, limit)];
            end
            if hasResults(state)
                lines = [lines, "", resultCode(state)];
            end
            if ~isempty(state.Plan)
                lines(end+1) = "responseUnits = " + stringRow(state.Responses.Units) + ";";
            else
                lines(end+1) = "% No plan yet: " + oneLine(state.Problem);
            end
        end

        function lines = heldCode(obj, held, source, limit)
            recipe = held.Recipe;
            state = obj.State;
            lines = strings(1, 0);
            if recipe.Given
                lines(end+1) = "heldPlan = " + source + ";";
                known = obj.InputPlan;
                if source == "plan" && state.Given
                    known = state.Plan;                % the lines above have changed it
                end
                lines = [lines, recordCode("heldPlan", held.Plan, known)];
            else
                factors = "factors";
                if ~isequaln(held.Plan.Schema, state.Schema)
                    factors = "heldFactors";
                    lines = [lines, factorCode(factors, held.Plan.Schema)];
                end
                if recipe.ScriptLimit ~= ""
                    limit = source + ".Region.ConstraintFcn";
                elseif isempty(recipe.Constraint)
                    limit = "";
                elseif ~(limit == "allowed" && factors == "factors" && ...
                        isequal(recipe.Constraint, state.Constraint))
                    limit = constraintCode(factors, recipe.Constraint);
                end
                lines = [lines, designCode("heldPlan", factors, recipe.Options, limit), ...
                    recordCode("heldPlan", held.Plan, withoutRecord(held.Plan))];
            end
            lines = [lines, numbersCode("heldPrecision", "heldPower", "heldPlan", obj.Numbers.Held, state)];
        end

        % ---- side bar --------------------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            side = obj.Layout.Sidebar;
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            side.Scrollable = 'on';
            obj.UI.Primary = findall(obj.Figure, 'Tag', 'Primary');

            obj.UI.Summary = uilabel(side, 'Text', '', 'FontColor', T.MutedText, 'Tag', 'Summary');
            obj.addSide(obj.UI.Summary, T.RowHeight, "");
            row = obj.sideRow({'1x', '1x', '1x'}, "");
            pages = ["factors", "plan", "results"];
            texts = ["Factors", "Plan", "Results"];
            obj.UI.Pages = gobjects(1, 3);
            for k = 1:3
                obj.UI.Pages(k) = uibutton(row, 'Text', texts(k), 'Tag', char("Page:" + pages(k)), ...
                    'Tooltip', sprintf('Show the page %s (%d)', texts(k), k), ...
                    'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.showPage(pages(k))));
            end
            obj.buildFactorsPage();
            obj.buildPlanPage();
            obj.buildResultsPage();
            obj.layoutSidebar();
            part = tic;
            obj.buildPlots();
            obj.openingPhase("plots", part);        % part of "side bar and controls"
        end

        function buildFactorsPage(obj)
            T = patworks.app.internal.AppTheme;
            side = obj.Layout.Sidebar;
            obj.UI.FactorTable = uitable(side, 'Tag', 'FactorTable', 'RowName', {}, ...
                'SelectionType', 'row', 'Multiselect', 'off', 'FontSize', T.StatusFontSize, ...
                'ColumnName', {'Factor', 'Range or labels', 'Unit', 'Hard'}, ...
                'ColumnWidth', {'1x', 112, 46, 46}, ...
                'Tooltip', 'Tap a factor to change it in the fields below', ...
                'CellSelectionCallback', @(~, event) obj.guarded(@() obj.onFactorPicked(event)));
            obj.addSide(obj.UI.FactorTable, 156, "factors");
            obj.UI.FactorTableSide = numel(obj.Side);
            obj.UI.MarkedRow = [];
            row = obj.sideRow({'1x', '1x'}, "factors");
            obj.UI.AddFactor = uibutton(row, 'Text', 'Add a factor', 'Tag', 'AddFactor', ...
                'Tooltip', 'Add a factor; name it and give its range below', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onAddPressed()));
            obj.UI.RemoveFactor = uibutton(row, 'Text', 'Remove', 'Tag', 'RemoveFactor', ...
                'Tooltip', 'Remove the selected factor (Delete)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.removeFactor(obj.SelectedFactor)));

            row = obj.sideRow({44, '1x', 104}, "factors");
            obj.sideLabel(row, 'Name');
            obj.UI.FactorName = uieditfield(row, 'text', 'Tag', 'FactorName', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() ...
                obj.setFactor(obj.SelectedFactor, Name=source.Value)));
            obj.UI.FactorType = uidropdown(row, 'Tag', 'FactorType', ...
                'Items', {'Number', 'Category', 'Mixture part'}, ...
                'ItemsData', {'continuous', 'categorical', 'mixture'}, ...
                'Tooltip', ['Number: any value in a range. Category: named settings. Mixture part: a ' ...
                'fraction; the parts add up to 1'], ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() ...
                obj.setFactor(obj.SelectedFactor, Type=source.Value)));
            row = obj.sideRow({44, '1x', 34, '1x'}, "numeric");
            obj.sideLabel(row, 'Low');
            obj.UI.Low = uieditfield(row, 'numeric', 'Tag', 'FactorLow', 'ValueDisplayFormat', '%.6g', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onBoundsEdited()));
            obj.sideLabel(row, 'High');
            obj.UI.High = uieditfield(row, 'numeric', 'Tag', 'FactorHigh', 'ValueDisplayFormat', '%.6g', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onBoundsEdited()));
            row = obj.sideRow({120, '1x'}, "numeric");
            obj.sideLabel(row, 'Only these settings');
            obj.UI.Settings = uieditfield(row, 'text', 'Tag', 'FactorSettings', ...
                'Tooltip', 'The only settings the factor can take; leave empty for any value in the range', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() ...
                obj.setFactor(obj.SelectedFactor, Levels=numberList(source.Value))));
            row = obj.sideRow({44, '1x'}, "category");
            obj.sideLabel(row, 'Labels');
            obj.UI.Labels = uieditfield(row, 'text', 'Tag', 'FactorLabels', 'Placeholder', 'A, B, C', ...
                'Tooltip', 'The named settings, separated by commas', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() ...
                obj.setFactor(obj.SelectedFactor, Levels=textList(source.Value))));
            row = obj.sideRow({44, '1x', 130}, "factors");
            obj.sideLabel(row, 'Unit');
            obj.UI.Unit = uieditfield(row, 'text', 'Tag', 'FactorUnit', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() ...
                obj.setFactor(obj.SelectedFactor, Unit=source.Value)));
            obj.UI.Hard = uicheckbox(row, 'Text', 'Hard to change', 'Tag', 'FactorHard', 'FontColor', T.Text, ...
                'Tooltip', 'Costly to change: the plan sets it once per group of runs', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() ...
                obj.setFactor(obj.SelectedFactor, HardToChange=logical(source.Value))));

            obj.addSide(T.heading(side, 'Limits on combinations (optional)'), T.HeadingHeight, "factors");
            row = obj.sideRow({'1x'}, "factors");
            obj.UI.Constraint = uieditfield(row, 'text', 'Tag', 'Constraint', ...
                'Tooltip', 'Sums of numbers and factors with <= or >=; several limits separated by ;', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setConstraint(source.Value)));
            row = obj.sideRow({'1x'}, "scriptLimit");
            obj.UI.RemoveLimit = uibutton(row, 'Text', 'Remove the limit of your script', ...
                'Tag', 'RemoveLimit', 'Tooltip', 'Make new plans without the limit that was set in your script', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.setConstraint("")));
            obj.UI.ConstraintNote = uilabel(side, 'Text', '', 'Tag', 'ConstraintNote', 'WordWrap', 'on', ...
                'FontSize', T.HeaderFontSize, 'FontColor', T.MutedText, 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.ConstraintNote, 48, "factors");
        end

        function buildPlanPage(obj)
            T = patworks.app.internal.AppTheme;
            side = obj.Layout.Sidebar;
            obj.addSide(T.heading(side, 'What do you want to learn?'), T.HeadingHeight, "plan");
            row = obj.sideRow({'1x', '1x', '1x'}, "plan");
            goals = ["screen", "predict", "optimize"];
            texts = ["Screen", "Predict", "Optimize"];
            tips = ["Which factors matter", "How the response changes over the whole region", ...
                "Where the response is best"];
            obj.UI.Goals = gobjects(1, 3);
            for k = 1:3
                obj.UI.Goals(k) = uibutton(row, 'Text', texts(k), 'Tag', char("Goal:" + goals(k)), ...
                    'Tooltip', tips(k), 'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.setGoal(goals(k))));
            end
            obj.UI.Reason = uilabel(side, 'Text', '', 'Tag', 'Reason', 'WordWrap', 'on', ...
                'FontSize', T.HeaderFontSize, 'FontColor', T.MutedText, 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.Reason, 48, "plan");

            row = uigridlayout(side, [1 2], 'RowHeight', {'1x'}, 'ColumnWidth', {'1x', 110}, ...
                'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.addSide(row, T.HeadingHeight, "plan");
            T.heading(row, 'Design');
            obj.UI.UseSuggestion = uibutton(row, 'Text', 'Use suggestion', 'Tag', 'UseSuggestion', ...
                'Tooltip', 'Drop the settings you chose and take the suggested ones', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.useSuggestion()));
            row = obj.sideRow({52, '1x'}, "plan");
            obj.sideLabel(row, 'Family');
            [families, labels] = familyNames();
            obj.UI.Family = uidropdown(row, 'Tag', 'Family', 'Items', cellstr(labels), ...
                'ItemsData', cellstr(families), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setDesign(Family=source.Value)));
            row = obj.sideRow({52, '1x'}, "plan");
            obj.sideLabel(row, 'Model');
            obj.UI.Model = uidropdown(row, 'Tag', 'Model', 'Items', cellstr(modelNames("continuous")), ...
                'Tooltip', ['Assumed: what the response can depend on. Interaction: one factor changes ' ...
                'the effect of another'], ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setDesign(Model=modelOf(source.Value))));
            row = obj.sideRow({52, '1x', 72, 56}, "plan");
            obj.sideLabel(row, 'Runs');
            obj.UI.NumRuns = uispinner(row, 'Tag', 'NumRuns', 'Limits', [1 Inf], 'Step', 1, ...
                'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%.0f', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setDesign(NumRuns=source.Value)));
            obj.sideLabel(row, 'Center runs');
            obj.UI.CenterPoints = obj.wholeField(row, 'CenterPoints', ...
                'Runs with every factor in the middle; their repeats show the scatter', ...
                @(value) obj.setDesign(CenterPoints=value));
            row = obj.sideRow({72, '1x', 48, 56}, "plan");
            obj.sideLabel(row, 'Repeat plan');
            obj.UI.Replicates = obj.wholeField(row, 'Replicates', 'How often the whole plan is done', ...
                @(value) obj.setDesign(Replicates=value));
            obj.sideLabel(row, 'Blocks');
            obj.UI.NumBlocks = obj.wholeField(row, 'NumBlocks', ...
                'Days, lots or operators over which the runs are divided (1: none)', ...
                @(value) obj.setDesign(NumBlocks=value));
            row = obj.sideRow({44, '1x', 80, 48}, "planGroups");
            obj.sideLabel(row, 'Groups');
            obj.UI.NumWholePlots = obj.wholeField(row, 'NumWholePlots', ...
                'How often the hard-to-change factors are set', @(value) obj.setDesign(NumWholePlots=value));
            obj.sideLabel(row, 'Assumed ratio');
            obj.UI.WholePlotRatio = obj.ratioField(row, 'WholePlotRatio', 'groups', ...
                @(value) obj.setAssumed(WholePlotVarianceRatio=value));
            row = obj.sideRow({58, '1x', 80, 48}, "planBlocks");
            obj.sideLabel(row, 'Block kind');
            obj.UI.BlockEffects = uidropdown(row, 'Tag', 'BlockEffects', ...
                'Items', {'just these', 'a sample'}, 'ItemsData', {'fixed', 'random'}, ...
                'Tooltip', ['Just these: you want results for these blocks. A sample: they stand for all ' ...
                'days or lots to come'], ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setDesign(BlockEffects=source.Value)));
            obj.UI.BlockRatioLabel = obj.sideLabel(row, 'Assumed ratio');
            obj.UI.BlockRatio = obj.ratioField(row, 'BlockRatio', 'blocks', ...
                @(value) obj.setAssumed(BlockVarianceRatio=value));
            obj.UI.RatioNote = uilabel(side, 'Text', '', 'Tag', 'RatioNote', 'FontSize', T.HeaderFontSize, ...
                'FontColor', T.MutedText);
            obj.addSide(obj.UI.RatioNote, 16, "planRatio");
            row = obj.sideRow({72, '1x'}, "planGenerators");
            obj.sideLabel(row, 'Generators');
            obj.UI.Generators = uieditfield(row, 'text', 'Tag', 'Generators', ...
                'Tooltip', ['How the added factors of a fraction are built from the first ones; empty: ' ...
                'the standard fraction'], ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setDesign(Generators=source.Value)));
            row = obj.sideRow({'1x', 32, 60, 38, 46}, "plan");
            obj.UI.Search = uibutton(row, 'Text', 'Search', 'Tag', 'Search', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onSearchPressed()));
            obj.sideLabel(row, 'Seed');
            obj.UI.Seed = obj.wholeField(row, 'Seed', ...
                'Fixes the random order of the runs and the search: the same seed gives the same plan', ...
                @(value) obj.setDesign(Seed=value));
            obj.sideLabel(row, 'Starts');
            obj.UI.NumStarts = obj.wholeField(row, 'NumStarts', ...
                'Random starts of the search: more is slower and finds the best plan more surely', ...
                @(value) obj.setDesign(NumStarts=value));

            obj.addSide(T.heading(side, 'Assumed (you decide)'), T.HeadingHeight, "plan");
            row = obj.sideRow({120, '1x', 104}, "plan");
            obj.sideLabel(row, 'Effect worth finding');
            obj.UI.EffectSize = uieditfield(row, 'numeric', 'Tag', 'EffectSize', 'Limits', [0 Inf], ...
                'ValueDisplayFormat', '%.6g', ...
                'Tooltip', 'The change of the response between low and high that you do not want to miss', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setAssumed(EffectSize=source.Value)));
            obj.UI.EffectUnit = uidropdown(row, 'Tag', 'EffectUnit', 'Items', {'× scatter', 'response unit'}, ...
                'ItemsData', {'scatter', 'response'}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setAssumed(Unit=source.Value)));
            row = obj.sideRow({120, '1x', 104}, "plan");
            obj.sideLabel(row, 'Scatter of one run');
            obj.UI.ResidualSD = uieditfield(row, 'numeric', 'Tag', 'ResidualSD', 'Limits', [0 Inf], ...
                'ValueDisplayFormat', '%.6g', ...
                'Tooltip', 'Standard deviation of repeated runs. Leave 1 to judge everything in units of the scatter', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setAssumed(ResidualSD=source.Value)));
            obj.UI.ScatterUnit = obj.sideLabel(row, '');

            obj.addSide(T.heading(side, 'Compare'), T.HeadingHeight, "plan");
            row = obj.sideRow({'1x', '1x'}, "plan");
            obj.UI.Hold = uibutton(row, 'Text', 'Hold this plan', 'Tag', 'HoldPlan', ...
                'Tooltip', 'Keep this plan in gray and compare the next ones with it (H)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.holdPlan()));
            obj.UI.Release = uibutton(row, 'Text', 'Release', 'Tag', 'ReleasePlan', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.releasePlan()));
        end

        function buildResultsPage(obj)
            T = patworks.app.internal.AppTheme;
            side = obj.Layout.Sidebar;
            obj.addSide(T.heading(side, 'What is measured'), T.HeadingHeight, "results");
            row = obj.sideRow({72, '1x'}, "results");
            obj.sideLabel(row, 'Responses');
            obj.UI.ResponseNames = uieditfield(row, 'text', 'Tag', 'ResponseNames', ...
                'Placeholder', 'Yield, Impurity', 'Tooltip', 'Names separated by commas', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onResponsesEdited()));
            row = obj.sideRow({72, '1x'}, "results");
            obj.sideLabel(row, 'Units');
            obj.UI.ResponseUnits = uieditfield(row, 'text', 'Tag', 'ResponseUnits', 'Placeholder', '%, %', ...
                'Tooltip', 'One unit per response, separated by commas', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onResponsesEdited()));
            obj.addSide(T.heading(side, 'Run sheet as a file'), T.HeadingHeight, "results");
            row = obj.sideRow({'1x', '1x'}, "results");
            obj.UI.Save = uibutton(row, 'Text', 'Save run sheet…', 'Tag', 'SaveRunSheet', ...
                'Tooltip', 'Write a .csv file with empty columns for the results', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.saveFromDialog()));
            obj.UI.Read = uibutton(row, 'Text', 'Read results…', 'Tag', 'ReadResults', ...
                'Tooltip', ['Read a filled run sheet; rows are matched by RunID. In MATLAB Online upload ' ...
                'it to MATLAB Drive first'], ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.readFromDialog()));
            obj.addSide(T.heading(side, 'Type one result'), T.HeadingHeight, "results");
            row = obj.sideRow({104, '1x', 72}, "results");
            obj.UI.EntryRun = uidropdown(row, 'Tag', 'EntryRun', 'Items', {'-'}, ...
                'Tooltip', 'The run, in the order to run', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onEntryRun(source.Value)));
            obj.UI.EntryResponse = uidropdown(row, 'Tag', 'EntryResponse', 'Items', {'-'}, ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.syncEntry()));
            obj.UI.EntryValue = uieditfield(row, 'text', 'Tag', 'EntryValue', 'Placeholder', 'value', ...
                'Tooltip', 'The result; the next run without a result comes up', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onEntryValue(source.Value)));
            obj.UI.Count = uilabel(side, 'Text', '', 'Tag', 'ResultCount', 'FontColor', T.Text);
            obj.addSide(obj.UI.Count, T.RowHeight, "results");
            row = obj.sideRow({'1x', 110}, "results");
            obj.UI.Analyse = uibutton(row, 'Text', 'Analyze results', 'Tag', 'Analyse', ...
                'Tooltip', 'Open the plan and its results in the Response surface window', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.analyse()));
            obj.UI.ClearResults = uibutton(row, 'Text', 'Remove results', 'Tag', 'ClearResults', ...
                'Tooltip', 'Remove every result, so that the plan can change again', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.clearResults()));
            obj.UI.ResultNote = uilabel(side, 'Text', '', 'Tag', 'ResultNote', 'WordWrap', 'on', ...
                'FontSize', T.HeaderFontSize, 'FontColor', T.MutedText, 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.ResultNote, 64, "results");
        end

        function row = sideRow(obj, widths, shown)
            % A row of controls in the side bar, on the page SHOWN ("" for all).
            T = patworks.app.internal.AppTheme;
            row = uigridlayout(obj.Layout.Sidebar, [1 numel(widths)], 'RowHeight', {'1x'}, ...
                'ColumnWidth', widths, 'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, ...
                'BackgroundColor', T.Sidebar);
            obj.addSide(row, T.RowHeight, shown);
        end

        function label = sideLabel(~, row, text)
            T = patworks.app.internal.AppTheme;
            label = uilabel(row, 'Text', text, 'FontColor', T.Text);
        end

        function field = wholeField(obj, row, tag, tip, action)
            % A field for a whole number; ACTION gets its value.
            field = uieditfield(row, 'numeric', 'Tag', tag, 'Limits', [0 Inf], ...
                'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%.0f', 'Tooltip', tip, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() action(source.Value)));
        end

        function field = ratioField(obj, row, tag, what, action)
            tip = sprintf(['Assumed: variance between %s divided by the variance between runs. 4 means ' ...
                'that the scatter between %s is twice the scatter of a run'], what, what);
            field = uieditfield(row, 'numeric', 'Tag', tag, 'Limits', [0 Inf], ...
                'ValueDisplayFormat', '%.4g', 'Tooltip', tip, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() action(source.Value)));
        end

        function addSide(obj, handle, height, shown)
            % A side bar row: always there (SHOWN "") or only on a page.
            obj.Side(end+1) = struct('Handle', handle, 'Height', height, 'Shown', string(shown));
        end

        function shown = sidebarShown(obj)
            % Which rows belong to the page and to the settings in force.
            state = obj.State;
            onFactors = obj.Page == "factors";
            onPlan = obj.Page == "plan";
            category = false;
            k = find(factorNames(state.Factors) == obj.SelectedFactor, 1);
            if ~isempty(k)
                category = state.Factors(k).Type == "categorical";
            end
            family = settingsInForce(state).Family;
            shown = struct('factors', onFactors, 'numeric', onFactors && ~category, ...
                'category', onFactors && category, ...
                'scriptLimit', onFactors && state.ScriptLimit ~= "", 'plan', onPlan, ...
                'planGroups', onPlan && ~isempty(state.Hard), ...
                'planBlocks', onPlan && state.Settings.NumBlocks > 1, ...
                'planRatio', onPlan && ratioNote(state) ~= "", ...
                'planGenerators', onPlan && family == "fractional-factorial", ...
                'results', obj.Page == "results");
        end

        function layoutSidebar(obj)
            % The rows shown first, in order, then the row that takes the rest
            % of the height, then one row of height 0 that holds everything
            % hidden. A row of height 0 still takes its row spacing: one row
            % per hidden control would make the page Plan scroll.
            shown = obj.sidebarShown();
            side = obj.Layout.Sidebar;
            count = numel(obj.Side);
            on = true(1, count);
            for k = 1:count
                if obj.Side(k).Shown ~= ""
                    on(k) = shown.(obj.Side(k).Shown);
                end
            end
            order = [find(on), find(~on)];
            visibleCount = nnz(on);
            heights = [{obj.Side(on).Height}, {'1x'}, {0}];
            if ~isequal(side.RowHeight, heights)
                % Rows go only after the controls in them have moved.
                spare = max(0, numel(side.RowHeight) - numel(heights));
                side.RowHeight = [heights, repmat({0}, 1, spare)];
            end
            for r = 1:count
                place = r;
                if r > visibleCount
                    place = visibleCount + 2;
                end
                handle = obj.Side(order(r)).Handle;
                if handle.Layout.Row ~= place
                    handle.Layout.Row = place;
                end
                visible = matlab.lang.OnOffSwitchState(on(order(r)));
                if handle.Visible ~= visible
                    handle.Visible = visible;
                end
            end
            if numel(side.RowHeight) ~= numel(heights)
                side.RowHeight = heights;
            end
        end

        function syncSidebar(obj)
            % Every control from the state.
            T = patworks.app.internal.AppTheme;
            state = obj.State;
            names = factorNames(state.Factors);
            obj.SelectedFactor = firstOf(obj.SelectedFactor, names);
            text = countText(numel(names), "factor") + " · no plan yet";
            if ~isempty(state.Plan)
                text = countText(numel(names), "factor") + " · " + planLabel(state.Plan);
            end
            if obj.showsExample()
                text = "Example: " + text;
            end
            put(obj.UI.Summary, 'Text', char(text));
            put(obj.UI.Summary, 'Tooltip', char(text));
            put(obj.UI.Primary, 'Enable', onOff(~isempty(state.Plan)));
            pages = ["factors", "plan", "results"];
            for k = 1:3
                markButton(obj.UI.Pages(k), pages(k) == obj.Page);
            end
            switch obj.Page
                case "factors"
                    obj.syncFactorsPage(T);
                case "plan"
                    obj.syncPlanPage(T);
                otherwise
                    obj.syncResultsPage();
            end
            obj.layoutSidebar();
        end

        function syncFactorsPage(obj, T)
            state = obj.State;
            count = numel(state.Factors);
            names = factorNames(state.Factors);
            cells = cell(count, 4);
            for k = 1:count
                factor = state.Factors(k);
                hard = '';
                if ismember(factor.Name, state.Hard)
                    hard = 'yes';
                end
                cells(k, :) = {char(factor.Name), char(rangeText(factor, false)), char(factor.Unit), hard};
            end
            list = obj.UI.FactorTable;
            if size(list.Data, 1) ~= count
                put(list, 'Selection', []);         % its row may be gone
            end
            put(list, 'Data', cells);
            row = find(names == obj.SelectedFactor, 1);
            if isempty(row)
                put(list, 'Selection', []);
            else
                put(list, 'Selection', row);
            end
            % The selection alone is not visible in every browser before the
            % first tap: a style marks the row whose fields stand below.
            if ~isequal(obj.UI.MarkedRow, row)
                removeStyle(list);
                if ~isempty(row)
                    addStyle(list, uistyle('BackgroundColor', T.ListSelection), 'row', row);
                end
                obj.UI.MarkedRow = row;
            end
            % Room for five to nine factors: 46 px of header and frame, 22 px a row.
            obj.Side(obj.UI.FactorTableSide).Height = 46 + 22 * min(max(count, 5), 9);
            controls = [obj.UI.FactorName, obj.UI.Unit];
            for control = controls
                put(control, 'Enable', onOff(~isempty(row)));
            end
            put(obj.UI.RemoveFactor, 'Enable', onOff(~isempty(row)));
            put(obj.UI.FactorType, 'Enable', onOff(~isempty(row)));
            put(obj.UI.Hard, 'Enable', onOff(~isempty(row)));
            put(obj.UI.Low, 'Enable', onOff(~isempty(row)));
            put(obj.UI.High, 'Enable', onOff(~isempty(row)));
            if isempty(row)
                put(obj.UI.Settings, 'Enable', onOff(false));
            else
                factor = state.Factors(row);
                put(obj.UI.FactorName, 'Value', char(factor.Name));
                put(obj.UI.FactorType, 'Value', char(factor.Type));
                put(obj.UI.Low, 'Value', factor.Low);
                put(obj.UI.High, 'Value', factor.High);
                put(obj.UI.Settings, 'Value', char(strjoin(numbersAsText(factor.Settings), ", ")));
                % A part of a mixture takes a range only.
                put(obj.UI.Settings, 'Enable', onOff(factor.Type ~= "mixture"));
                hint = "not for a mixture part";
                if factor.Type ~= "mixture"
                    hint = "optional: " + strjoin(numbersAsText( ...
                        [factor.Low, (factor.Low + factor.High) / 2, factor.High]), ", ");
                end
                put(obj.UI.Settings, 'Placeholder', char(hint));
                put(obj.UI.Labels, 'Value', char(strjoin(factor.Labels, ", ")));
                put(obj.UI.Unit, 'Value', char(factor.Unit));
                put(obj.UI.Hard, 'Value', ismember(factor.Name, state.Hard));
            end
            put(obj.UI.Constraint, 'Value', char(strjoin(state.Constraint, "; ")));
            put(obj.UI.Constraint, 'Placeholder', char(limitHint(state.Factors)));
            note = "Runs outside the limits are not planned. Separate several limits by ;";
            color = T.MutedText;
            if obj.limitIsMissing()
                note = missingLimitText();
                color = T.Error;
            elseif state.ScriptLimit ~= ""
                note = "Set in your script: " + state.ScriptLimit + ". New plans keep it until you type a limit.";
            end
            put(obj.UI.ConstraintNote, 'Text', char(note));
            put(obj.UI.ConstraintNote, 'Tooltip', char(note));
            put(obj.UI.ConstraintNote, 'FontColor', color);
        end

        function syncPlanPage(obj, T)
            state = obj.State;
            goals = ["screen", "predict", "optimize"];
            for k = 1:3
                markButton(obj.UI.Goals(k), goals(k) == state.Goal);
            end
            reason = "";
            if state.Given
                reason = "This is the plan you opened. The first change of a setting makes a new plan.";
                lost = lostParts(state.Plan);
                if ~isempty(lost)
                    reason = "This is the plan you opened. A new plan will not keep: " + strjoin(lost, ", ") + ".";
                end
                if hasGivenRuns(state)
                    reason = "This is the plan you opened. " + givenText();
                end
            elseif ~isempty(state.Suggestion)
                reason = state.Suggestion.Reason;
            end
            color = T.MutedText;
            if state.Problem ~= ""
                reason = state.Problem;
                if ~state.Waiting
                    color = T.Error;
                end
            end
            put(obj.UI.Reason, 'Text', char(reason));
            put(obj.UI.Reason, 'Tooltip', char(reason));
            put(obj.UI.Reason, 'FontColor', color);
            put(obj.UI.UseSuggestion, 'Enable', onOff(~isempty(fieldnames(state.Chosen)) || state.Given));

            now = settingsInForce(state);
            suggested = obj.syncFamilyMenu(now.Family);
            obj.syncModelMenu(now, suggested);
            free = now.Family == "" || sizeIsFree(now.Family);
            put(obj.UI.NumRuns, 'Value', max(1, now.NumRuns));
            put(obj.UI.NumRuns, 'Step', max(1, now.Replicates));
            put(obj.UI.NumRuns, 'Enable', onOff(free));
            tip = "Number of runs, center runs included (← → one fewer or more)";
            if hasGivenRuns(state)
                tip = givenText();
            elseif ~free
                tip = "The size of this family follows from the factors; choose an optimal plan to set the runs";
            end
            put(obj.UI.NumRuns, 'Tooltip', char(tip));
            put(obj.UI.CenterPoints, 'Value', now.CenterPoints);
            put(obj.UI.Replicates, 'Value', now.Replicates);
            put(obj.UI.NumBlocks, 'Value', state.Settings.NumBlocks);
            put(obj.UI.NumWholePlots, 'Value', now.NumWholePlots);
            put(obj.UI.WholePlotRatio, 'Value', state.Assumed.WholePlotVarianceRatio);
            put(obj.UI.BlockEffects, 'Value', char(state.Settings.BlockEffects));
            sampled = state.Settings.BlockEffects == "random";
            put(obj.UI.BlockRatio, 'Value', state.Assumed.BlockVarianceRatio);
            put(obj.UI.BlockRatio, 'Visible', onOff(sampled));
            put(obj.UI.BlockRatioLabel, 'Visible', onOff(sampled));
            put(obj.UI.RatioNote, 'Text', char(ratioNote(state)));
            put(obj.UI.Generators, 'Value', char(now.Generators));
            put(obj.UI.Seed, 'Value', state.Settings.Seed);
            put(obj.UI.NumStarts, 'Value', state.Settings.NumStarts);
            for name = ["Family", "Model", "CenterPoints", "Replicates", "NumBlocks", "Seed", "NumStarts"]
                put(obj.UI.(name), 'Enable', onOff(~hasGivenRuns(state)));
            end
            obj.syncSearchButton();
            put(obj.UI.EffectSize, 'Value', state.Assumed.EffectSize);
            put(obj.UI.EffectUnit, 'Value', char(state.Assumed.EffectUnit));
            put(obj.UI.ResidualSD, 'Value', state.Assumed.ResidualSD);
            put(obj.UI.ScatterUnit, 'Text', char(responseUnit(state)));
            put(obj.UI.Hold, 'Enable', onOff(~isempty(state.Plan)));
            put(obj.UI.Release, 'Enable', onOff(~isempty(state.Held)));
            tip = "No plan is held";
            if ~isempty(state.Held)
                tip = "Compare no longer with the held plan (" + state.Held.Label + ")";
            end
            put(obj.UI.Release, 'Tooltip', char(tip));
        end

        function suggested = syncFamilyMenu(obj, family)
            % The families with what fits the factors, and the suggested one.
            % Kept until something changes that the table depends on.
            state = obj.State;
            if family == "given"
                if ~isequal(obj.UI.Family.Items, {'Given runs'})
                    set(obj.UI.Family, 'Items', {'Given runs'}, 'ItemsData', {'given'});
                end
                put(obj.UI.Family, 'Value', 'given');
                put(obj.UI.Family, 'Tooltip', char(givenText()));
                suggested = "";
                return
            end
            bare = state;
            bare.Chosen = struct();
            key = {state.Factors, state.Constraint, state.ScriptLimit, state.Hard, state.Goal, ...
                state.Settings.NumBlocks, state.Settings.BlockEffects};
            if ~isequaln(key, obj.Menu.Key)
                menu = struct('Key', {key}, 'Families', [], 'Suggested', "", 'Model', "");
                if ~isempty(state.Schema) && ~obj.limitIsMissing()
                    try
                        given = suggestArguments(bare);
                        limit = obj.limitFcn(state.Schema, state.Constraint, state.ScriptLimit);
                        if ~isempty(limit)
                            given.ConstraintFcn = limit;
                        end
                        given = namedargs2cell(given);
                        [suggestion, menu.Families] = patworks.doe.suggestDesign(state.Schema, given{:});
                        menu.Suggested = suggestion.Family;
                        menu.Model = suggestion.Model;
                    catch problem
                        % The reason stands above the menu.
                        mustBeOurs(scriptLimitProblem(problem, state));
                    end
                end
                obj.Menu = menu;
            end
            menu = obj.Menu;
            [families, labels] = familyNames();
            tips = strings(1, 0);
            for k = 2:numel(families)
                if ~isempty(menu.Families)
                    row = find(menu.Families.Family == families(k), 1);
                    if ~menu.Families.Available(row)
                        labels(k) = labels(k) + " (does not fit)";
                    end
                    if ~menu.Families.Available(row) || families(k) == family
                        tips(end+1) = familyLabel(families(k)) + ": " + menu.Families.Reason(row); %#ok<AGROW>
                    end
                end
                if families(k) == menu.Suggested
                    labels(k) = labels(k) + " (suggested)";
                end
            end
            if ~isequal(obj.UI.Family.ItemsData, cellstr(families))
                set(obj.UI.Family, 'Items', cellstr(labels), 'ItemsData', cellstr(families));
            end
            put(obj.UI.Family, 'Items', cellstr(labels));
            if family == ""
                family = families(1);
            end
            put(obj.UI.Family, 'Value', char(family));
            put(obj.UI.Family, 'Tooltip', char(strjoin(tips, newline)));
            suggested = "";
            if menu.Suggested == family
                suggested = menu.Model;
            end
        end

        function syncModelMenu(obj, now, suggested)
            kind = "continuous";
            if any(arrayfun(@(f) f.Type == "mixture", obj.State.Factors))
                kind = "mixture";
            end
            labels = modelNames(kind, now.Model);
            value = modelLabel(now.Model);
            if now.Model ~= "" && now.Model == suggested
                labels(labels == value) = value + " (suggested)";
                value = value + " (suggested)";
            end
            % The items first: the value must be one of them.
            menu = obj.UI.Model;
            if ~isequal(menu.Items, cellstr(labels))
                menu.Items = cellstr(labels);
            end
            put(menu, 'Value', char(value));
        end

        function syncSearchButton(obj)
            T = patworks.app.internal.AppTheme;
            button = obj.UI.Search;
            if obj.IsRunning
                set(button, 'Text', 'Stop', 'Enable', 'on', 'BackgroundColor', plainButton(), ...
                    'FontColor', T.Error, 'Tooltip', 'Stop the search; the plan stays as it was (Esc)');
            else
                family = settingsInForce(obj.State).Family;
                markButton(button, obj.State.Waiting);
                put(button, 'Text', 'Search');
                put(button, 'Enable', onOff(isSearched(family)));
                put(button, 'Tooltip', 'Search the runs of an optimal plan (R)');
            end
            obj.showRunning(obj.IsRunning);
        end

        function syncResultsPage(obj)
            state = obj.State;
            responses = state.Responses;
            has = ~isempty(state.Plan);
            put(obj.UI.ResponseNames, 'Value', char(strjoin(responses.Names, ", ")));
            put(obj.UI.ResponseUnits, 'Value', char(strjoin(responses.Units, ", ")));
            put(obj.UI.Save, 'Enable', onOff(has));
            put(obj.UI.Read, 'Enable', onOff(has));
            obj.syncEntry();
            text = "No results yet";
            if ~has
                text = "No plan yet";
            elseif hasResults(state)
                counts = sum(~isnan(responses.Values), 1);
                text = sprintf("%d of %d runs have results", max(counts), size(responses.Values, 1));
                if min(counts) < max(counts)
                    text = strjoin(responses.Names + " " + counts, ", ") + ...
                        " of " + size(responses.Values, 1) + " runs";
                end
            end
            put(obj.UI.Count, 'Text', char(text));
            put(obj.UI.Count, 'Tooltip', char(text));
            put(obj.UI.ClearResults, 'Enable', onOff(hasResults(state)));
            label = "Analyze results";
            tip = "Open the plan and its results in the Response surface window";
            if ~surfaceWindowExists()
                label = "Analyze: not in this version";
                tip = "This version of PATworks has no Response surface window; use " + ...
                    "patworks.doe.fitResponseSurface with result(app).Plan and result(app).Results";
            end
            put(obj.UI.Analyse, 'Text', char(label));
            put(obj.UI.Analyse, 'Tooltip', char(tip));
            put(obj.UI.Analyse, 'Enable', onOff(hasResults(state)));
            note = "Fill the file at the instrument and read it back, or type the results in the run sheet.";
            if obj.SentAt ~= ""
                note = "Results sent at " + obj.SentAt + ".";
                if ~isequaln(obj.SentState, {state.Plan, responses})
                    note = note + " They changed since: analyze again.";
                end
            end
            if responses.Note ~= ""
                note = responses.Note;
            end
            put(obj.UI.ResultNote, 'Text', char(note));
            put(obj.UI.ResultNote, 'Tooltip', char(note));
        end

        function offerNextRun(obj)
            % The first run, in the order to run, without a value of the
            % response shown: a typed value must not replace a measured one.
            state = obj.State;
            if isempty(state.Plan) || ~obj.hasWindow()
                return
            end
            runs = executionOrder(state.Plan);
            [~, rows] = ismember(runs, state.Plan.RunIDs);
            column = find(state.Responses.Names == string(obj.UI.EntryResponse.Value), 1);
            if isempty(column)
                column = 1;
            end
            values = state.Responses.Values;
            open = isnan(values(rows, column));
            next = find(open, 1);
            before = obj.EntryFor{2};
            if isequal(obj.EntryFor{1}, runs) && isequal(size(before), size(values))
                emptied = find(open & ~isnan(before(rows, column)));
                if isscalar(emptied)
                    next = emptied;                 % undone: this result is typed again
                end
            end
            if ~isempty(next)
                obj.EntryRun = runs(next);
            end
        end

        function syncEntry(obj)
            % The run and the response that a typed value belongs to.
            state = obj.State;
            runs = "-";
            if ~isempty(state.Plan)
                runs = executionOrder(state.Plan);
            end
            % Other runs or results, undo too: offer the next run. One picked in
            % the menu stays until then.
            shows = {runs, state.Responses.Values};
            if ~ismember(obj.EntryRun, runs) || ~isequaln(shows, obj.EntryFor)
                obj.offerNextRun();
                obj.EntryFor = shows;
            end
            obj.EntryRun = firstOf(obj.EntryRun, runs);
            menu = obj.UI.EntryRun;
            if ~isequal(menu.Items, cellstr(runs))
                menu.Items = cellstr(runs);
            end
            put(menu, 'Value', char(obj.EntryRun));
            menu = obj.UI.EntryResponse;
            if ~isequal(menu.Items, cellstr(state.Responses.Names))
                menu.Items = cellstr(state.Responses.Names);
            end
            value = '';
            if ~isempty(state.Plan)
                row = find(state.Plan.RunIDs == obj.EntryRun, 1);
                column = find(state.Responses.Names == string(menu.Value), 1);
                value = char(shortNumber(state.Responses.Values(row, column), ""));
            end
            put(obj.UI.EntryValue, 'Value', value);
            put(obj.UI.EntryValue, 'Enable', onOff(~isempty(state.Plan)));
        end

        % ---- what the controls do ------------------------------------------------------------

        function onFactorPicked(obj, event)
            names = factorNames(obj.State.Factors);
            if ~isempty(event.Indices) && event.Indices(1, 1) <= numel(names)
                name = names(event.Indices(1, 1));
                if name ~= obj.SelectedFactor
                    obj.selectFactor(name);
                end
            end
        end

        function onAddPressed(obj)
            taken = [factorNames(obj.State.Factors), obj.State.Responses.Names];
            number = numel(obj.State.Factors) + 1;
            while ismember("Factor" + number, taken)
                number = number + 1;
            end
            obj.addFactor("Factor" + number);
        end

        function onBoundsEdited(obj)
            % Low and High are typed one after the other: while they do not
            % make a range the fields keep what was typed.
            low = obj.UI.Low.Value;
            high = obj.UI.High.Value;
            if low >= high
                obj.setStatus("Low must be below high: type the other end of the range, too.", "error");
                return
            end
            obj.setFactor(obj.SelectedFactor, Bounds=[low high]);
        end

        function onResponsesEdited(obj)
            names = textList(obj.UI.ResponseNames.Value);
            units = strip(reshape(split(string(obj.UI.ResponseUnits.Value), ","), 1, []));
            units(end+1:numel(names)) = "";
            obj.setResponses(names, units(1:numel(names)));
        end

        function onEntryRun(obj, run)
            obj.EntryRun = string(run);
            obj.syncEntry();
        end

        function onEntryValue(obj, text)
            % Store the value, then offer the next run without one.
            response = string(obj.UI.EntryResponse.Value);
            run = obj.EntryRun;                     % the draw in setResult moves on already
            obj.setResult(run, response, typedNumber(text));
            state = obj.State;
            runs = executionOrder(state.Plan);
            column = find(state.Responses.Names == response, 1);
            [~, rows] = ismember(runs, state.Plan.RunIDs);
            open = isnan(state.Responses.Values(rows, column));
            at = find(runs == run, 1);
            next = find(open(at+1:end), 1) + at;
            if isempty(next)
                next = find(open, 1);
            end
            if ~isempty(next)
                obj.EntryRun = runs(next);
                obj.syncEntry();
            end
        end

        function onSheetEdited(obj, event)
            % A result typed in the run sheet.
            runs = executionOrder(obj.State.Plan);
            columns = numel(obj.SheetNames) - numel(obj.State.Responses.Names);
            response = obj.State.Responses.Names(event.Indices(2) - columns);
            obj.setResult(runs(event.Indices(1)), response, typedNumber(event.NewData));
        end

        function onSearchPressed(obj)
            if obj.IsRunning
                obj.cancelSearch();
            else
                obj.searchPlan();
            end
        end

        function saveFromDialog(obj)
            obj.requireDialog("Save run sheet…", "saveRunSheet(app, file)");
            [file, folder] = uiputfile('*.csv', 'Save the run sheet', 'run-sheet.csv');
            figure(obj.Figure);
            if ~isequal(file, 0)
                obj.saveRunSheet(string(fullfile(folder, file)));
            end
        end

        function readFromDialog(obj)
            obj.requireDialog("Read results…", "readResults(app, file)");
            [file, folder] = uigetfile({'*.csv;*.txt;*.tsv;*.xlsx;*.xlsm;*.xls', 'Run sheets with results'}, ...
                'Read the results');
            figure(obj.Figure);
            if ~isequal(file, 0)
                obj.readResults(string(fullfile(folder, file)));
            end
        end

        function requireDialog(obj, button, method)
            % A file dialog waits for an answer: only in a window you can see.
            if ~(obj.hasWindow() && strcmp(obj.Figure.Visible, 'on'))
                error('patworks:app:NoDialog', ...
                    '%s opens a dialog only in a visible window; from code use %s.', button, method);
            end
        end

        % ---- plots ---------------------------------------------------------------------------

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            % One panel around all plots: what the app gallery compares and cuts.
            whole = uipanel(obj.Layout.Plots, 'BorderType', 'none', 'BackgroundColor', T.Background, ...
                'Tag', 'PlotArea');
            area = uigridlayout(whole, [3 2], 'RowHeight', {'1x', obj.CheckHeight, '1x'}, ...
                'ColumnWidth', {'1x', '1x'}, 'Padding', [0 0 0 0], 'RowSpacing', T.Spacing, ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background);

            % Where the runs are, with the menu of factors under the plot.
            cell_ = uigridlayout(area, [2 1], 'RowHeight', {'1x', T.RowHeight}, 'Padding', [0 0 0 0], ...
                'RowSpacing', 0, 'BackgroundColor', T.Background);
            place(cell_, 1, 1);
            ax = obj.newPlot(cell_, "Runs", "Where the runs are");
            row = uigridlayout(cell_, [1 4], 'RowHeight', {'1x'}, 'ColumnWidth', {'1x', 40, 190, '1x'}, ...
                'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background);
            place(row, 2, 1);
            label = uilabel(row, 'Text', 'Show', 'FontColor', T.Text, 'HorizontalAlignment', 'right');
            place(label, 1, 2);
            obj.UI.Shown = uidropdown(row, 'Tag', 'ShownFactors', 'Items', {'-'}, ...
                'Tooltip', 'The factors of this plot (T: next)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onShownPicked(source)));
            place(obj.UI.Shown, 1, 3);
            obj.Graphics.Runs = gobjects(1, 0);
            grid(ax, 'on');

            % How precisely it predicts: two lines and their legend, kept.
            ax = obj.newPlot(area, "Precision", "How precisely it predicts");
            place(ax.Parent.Parent, 1, 2);
            xlabel(ax, 'Share of the region (%)');
            ylabel(ax, 'Standard error of the prediction');
            common = {'HitTest', 'on', 'LineWidth', 2};
            obj.Graphics.HeldCurve = line(ax, NaN, NaN, 'Color', heldColor(), 'LineStyle', '--', ...
                'Tag', 'HeldCurve', common{:});
            obj.Graphics.ThisCurve = line(ax, NaN, NaN, 'Color', T.Accent, 'Tag', 'ThisCurve', common{:});
            obj.Graphics.Legend = [];

            % The sentences on the plan: what to watch in color, the rest under
            % it. Two labels, because a label shows one color only.
            row = uigridlayout(area, [2 1], 'RowHeight', {0, '1x'}, 'Padding', [0 0 0 0], ...
                'RowSpacing', 0, 'BackgroundColor', T.Background);
            place(row, 2, [1 2]);
            obj.UI.CheckRow = row;
            obj.UI.Check = uilabel(row, 'Text', '', 'Tag', 'Check', 'WordWrap', 'on', ...
                'FontSize', T.HeaderFontSize, 'FontColor', T.Warning, 'VerticalAlignment', 'top');
            place(obj.UI.Check, 1, 1);
            obj.UI.CheckInfo = uilabel(row, 'Text', '', 'Tag', 'CheckInfo', 'WordWrap', 'on', ...
                'FontSize', T.HeaderFontSize, 'FontColor', T.Text, 'VerticalAlignment', 'top');
            place(obj.UI.CheckInfo, 2, 1);

            % What it can detect.
            ax = obj.newPlot(area, "Power", "What it can detect");
            obj.UI.PowerCell = ax.Parent.Parent;
            place(obj.UI.PowerCell, 3, 1);
            xlabel(ax, 'Chance of finding the effect (%)');
            ax.TickLabelInterpreter = 'none';
            obj.Graphics.Power = gobjects(1, 0);

            % The run sheet.
            cell_ = uigridlayout(area, [3 1], 'RowHeight', {18, 28, '1x'}, 'Padding', [0 0 0 0], ...
                'RowSpacing', 0, 'BackgroundColor', T.Background);
            place(cell_, 3, 2);
            obj.UI.SheetCell = cell_;
            uilabel(cell_, 'Text', 'Run sheet, in the order to run', 'FontName', T.FontName, ...
                'FontWeight', 'bold', 'FontSize', T.FontSize, 'FontColor', T.Text, 'Tag', 'SheetTitle');
            obj.UI.SheetNote = uilabel(cell_, 'Text', '', 'Tag', 'SheetNote', 'WordWrap', 'on', ...
                'FontSize', T.HeaderFontSize - 1, 'FontColor', T.MutedText, 'VerticalAlignment', 'top');
            obj.UI.Sheet = uitable(cell_, 'Tag', 'RunSheet', 'RowName', {}, 'FontSize', T.StatusFontSize, ...
                'Tooltip', 'Type the results in the last columns', ...
                'CellEditCallback', @(~, event) obj.guarded(@() obj.onSheetEdited(event)));
        end

        function ax = newPlot(obj, parent, name, title_)
            % One axes in its own panel, with the header of the app plots and a
            % text in the middle for a plot that has nothing to show.
            T = patworks.app.internal.AppTheme;
            holder = uipanel(parent, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'PlotCell');
            layout = tiledlayout(holder, 1, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            ax = nexttile(layout, 1);
            hold(ax, 'on');
            T.styleAxes(ax, "scatter");
            ax.Layer = 'bottom';        % the grid must not cross the numbers in bars and circles
            tag = name + "Plot";
            ax.Tag = char(tag);
            header = patworks.app.internal.TileHeader(ax, Title=title_, Tag=tag, InfoLines=2, ...
                InfoWidth=patworks.app.internal.TileHeader.HalfWidth, Layout=layout);
            obj.own(header);
            patworks.app.internal.nativeNavigation(ax);
            obj.Axes.(name) = ax;
            obj.Headers.(name) = header;
            obj.Graphics.(name + "Prompt") = text(ax, 0.5, 0.5, '', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center', 'FontName', T.FontName, 'FontSize', T.points(T.FontSize), ...
                'Color', T.MutedText, 'Tag', char(name + "Prompt"), 'HandleVisibility', 'off', ...
                'HitTest', 'off', 'PickableParts', 'none');
        end

        function prompt(obj, name, words)
            % The text of a plot without data ("" with data).
            handle = obj.Graphics.(name + "Prompt");
            lines = char(words);
            if contains(words, newline)
                lines = cellstr(splitlines(words));
            end
            put(handle, 'String', lines);
            put(handle, 'Visible', onOff(words ~= ""));
            % No grid through the text; rulers draws that of the runs again.
            if words ~= "" || name ~= "Runs"
                set(handle.Parent, 'XGrid', onOff(words == ""), 'YGrid', onOff(words == ""));
            end
        end

        function words = emptyWords(obj)
            % What a plot says while there is no plan.
            words = "No plan yet";
            if obj.State.Waiting
                words = "Press Search on the page Plan (R)";
            end
        end

        function onShownPicked(obj, source)
            obj.Drawn.Runs = [];                    % a refused choice puts the menu back
            views = factorViews(obj.State.Schema);
            obj.showFactors(views{source.Value});
        end

        function drawRuns(obj)
            % Settings of the shown factors: a circle per setting with the
            % number of its runs.
            state = obj.State;
            ax = obj.Axes.Runs;
            old = obj.Graphics.Runs;
            delete(old(isgraphics(old)));
            obj.Graphics.Runs = gobjects(1, 0);
            schema = state.Schema;
            menu = obj.UI.Shown;
            if isempty(schema)
                if ~isequal(menu.Items, {'-'})
                    set(menu, 'ItemsData', [], 'Items', {'-'});
                end
                menu.Enable = 'off';
                obj.Headers.Runs.setInfo("");
                rulers(ax, false);
                obj.prompt("Runs", obj.emptyWords());
                return
            end
            views = factorViews(schema);
            labels = cellfun(@(v) char(strjoin(v, " × ")), views, 'UniformOutput', false);
            if ~isequal(menu.Items, labels)
                set(menu, 'ItemsData', [], 'Items', labels);
                menu.ItemsData = 1:numel(views);
            end
            menu.Enable = onOff(numel(views) > 1);
            shown = state.Shown;
            menu.Value = find(cellfun(@(v) isequal(sort(v), sort(shown)), views), 1);
            obj.setRunsAxes(ax, schema, shown);
            info = "";
            if ~isempty(state.Held) && all(ismember(shown, state.Held.Plan.Schema.Names)) && ...
                    sameTypes(schema, state.Held.Plan.Schema, shown)
                % One size, larger than every circle, so that no ring is hidden.
                [xy, count] = settingsOf(state.Held.Plan, shown);
                if ~isempty(state.Plan)
                    [~, now] = settingsOf(state.Plan, shown);
                    count = [count; now];
                end
                h = scatter(ax, xy(:, 1), xy(:, 2), circleArea(max(count)) + 160, ...
                    'MarkerEdgeColor', heldColor(), 'MarkerFaceColor', 'none', 'LineWidth', 1.5, ...
                    'Tag', 'HeldRuns', 'HitTest', 'off', 'PickableParts', 'none');
                obj.Graphics.Runs(end+1) = h;
                info = " · rings: held plan";
            end
            if obj.drawLimits(ax, schema, shown)
                info = info + " · red: your limit";
            end
            if isempty(state.Plan)
                obj.Headers.Runs.setInfo("");
                obj.prompt("Runs", obj.emptyWords());
                return
            end
            bounds = schema.Bounds(ismember(schema.Names, shown), :);
            if numel(shown) == 3 && any(bounds > 0 & bounds < 1, 'all') && ~contains(info, "rings")
                info = " · dark: low and high" + info;      % no room for it beside the rings
            end
            obj.prompt("Runs", "");
            [xy, count, ids, settings] = settingsOf(state.Plan, shown);
            T = patworks.app.internal.AppTheme;
            h = scatter(ax, xy(:, 1), xy(:, 2), circleArea(count), T.Accent, 'filled', 'Tag', 'Runs');
            rows = cell(numel(shown) + 2, 2);
            for k = 1:numel(shown)
                rows(k, :) = {char(shown(k)), settings(:, k)};
            end
            rows(end-1, :) = {'Runs', string(count)};
            rows(end, :) = {'Run numbers', ids};
            patworks.plotting.internal.attachDataTips(h, rows, ReplaceXY=true);
            obj.Graphics.Runs(end+1) = h;
            for k = 1:numel(count) * ~isscalar(shown)
                obj.Graphics.Runs(end+1) = text(ax, xy(k, 1), xy(k, 2), sprintf('%d', count(k)), ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', 'Color', [1 1 1], ...
                    'FontName', T.FontName, 'FontSize', T.points(T.FontSize), 'FontWeight', 'bold', ...
                    'Clipping', 'on', 'HitTest', 'off', 'PickableParts', 'none', 'Tag', 'RunCount');
            end
            others = schema.Names(~ismember(schema.Names, shown));
            text_ = "Number = runs at that point";
            if isscalar(shown)
                text_ = "One dot per run";
            elseif isscalar(others)
                text_ = text_ + ", over all " + others;
            elseif numel(others) == 2
                text_ = text_ + ", over all " + others(1) + " and " + others(2);
            elseif ~isempty(others)
                text_ = text_ + ", over the other " + numel(others) + " factors";
            end
            [~, cut] = patworks.app.internal.TileHeader.breakInfo(text_ + info, 2, ...
                patworks.app.internal.TileHeader.HalfWidth);
            if cut
                text_ = "Number = runs at that point";   % so that both lines stay whole
            end
            obj.Headers.Runs.setInfo(text_ + info);
        end

        function setRunsAxes(obj, ax, schema, shown)
            % Limits, ticks and names for the shown factors; both limits are
            % set, so the plot looks the same before and after its first layout.
            T = patworks.app.internal.AppTheme;
            [~, at] = ismember(shown, schema.Names);
            triangle = numel(shown) == 3;
            rulers(ax, ~triangle);
            ax.DataAspectRatioMode = 'auto';
            if triangle
                % Equal sides: a step means the same for every part. The room
                % beside the triangle keeps the title near the left edge.
                ax.XLim = [-0.22 1.22];
                ax.YLim = [-0.1 0.97];
                ax.DataAspectRatio = [1 1 1];
                levels = 0.2:0.2:0.8;
                [gx, gy] = partLines(repmat(levels.', 1, 3));
                [ex, ey] = triangleXY([1 0 0; 0 1 0; 0 0 1; 1 0 0]);
                bounds = schema.Bounds(at, :).';             % low; high of every part
                bounds(bounds <= 0 | bounds >= 1) = NaN;
                [bx, by] = partLines(bounds);
                common = {'HitTest', 'off', 'PickableParts', 'none', 'HandleVisibility', 'off'};
                parts = [line(ax, gx, gy, 'Color', T.Border, 'LineWidth', 0.5, 'Tag', 'PartGrid', common{:}), ...
                    line(ax, bx, by, 'Color', T.Text, 'LineWidth', 0.75, 'Tag', 'PartBounds', common{:}), ...
                    line(ax, ex, ey, 'Color', T.Text, 'LineWidth', 1.25, 'Tag', 'Triangle', common{:})];
                obj.Graphics.Runs = [obj.Graphics.Runs, parts];
                aligned = {'left', 'right', 'center'};
                placed = {'top', 'top', 'bottom'};
                corner = [-0.06 -0.02; 1.06 -0.02; 0.5 0.885];
                for k = 1:3
                    obj.Graphics.Runs(end+1) = text(ax, corner(k, 1), corner(k, 2), ...
                        char(shorten(shown(k), 20)), 'HorizontalAlignment', aligned{k}, ...
                        'VerticalAlignment', placed{k}, 'FontName', T.FontName, ...
                        'FontSize', T.points(T.HeaderFontSize), 'Color', T.Text, 'Interpreter', 'none', ...
                        'Tag', 'PartName', common{:});
                end
                return
            end
            setRuler(ax, 'X', schema, at(1), obj.State.Plan);
            if isscalar(shown)
                highest = 1;
                for plan = {obj.State.Plan, heldPlanOf(obj.State)}
                    if ~isempty(plan{1}) && ismember(shown, plan{1}.Schema.Names)
                        [xy, count] = settingsOf(plan{1}, shown);
                        highest = max([highest; xy(:, 2); count]);
                    end
                end
                ax.YLim = [0, highest + 1];
                ax.YTick = unique(round(linspace(1, highest, min(highest, 6))));
                ax.YTickLabelMode = 'auto';
                ax.YLabel.String = 'Runs';
            else
                setRuler(ax, 'Y', schema, at(2), obj.State.Plan);
            end
        end

        function drawn = drawLimits(obj, ax, schema, shown)
            % The edge of every typed limit that involves shown factors only;
            % DRAWN says whether there is one.
            drawn = false;
            conditions = obj.State.Constraint;
            if isempty(conditions)
                return
            end
            try
                [~, info] = patworks.doe.linearConstraint(schema, conditions);
            catch
                return                      % the check line says what is wrong
            end
            [~, at] = ismember(shown, schema.Names);
            other = true(1, numel(schema.Names));
            other(at) = false;
            for k = 1:numel(info.Limit)
                weights = info.Coefficients(k, at);
                if any(info.Coefficients(k, other)) || ~any(weights)
                    continue
                end
                xy = limitLine(ax, weights, info.Limit(k));
                if ~isempty(xy)
                    drawn = true;
                    obj.Graphics.Runs(end+1) = line(ax, xy(:, 1), xy(:, 2), ...
                        'Color', patworks.app.internal.AppTheme.Error, 'LineWidth', 1.5, 'Tag', 'LimitLine', ...
                        'HitTest', 'off', 'PickableParts', 'none');
                end
            end
        end

        function drawPrecision(obj)
            % Error of the prediction against the share of the region.
            state = obj.State;
            g = obj.Graphics;
            ax = obj.Axes.Precision;
            curves = {obj.Numbers.This, obj.Numbers.Held};
            lines = [g.ThisCurve, g.HeldCurve];
            names = ["This plan", "Held plan"];
            highest = 0;
            has = false(1, 2);
            for k = 1:2
                x = NaN;
                y = NaN;
                if ~isempty(curves{k}) && ~isempty(curves{k}.Precision) && ...
                        ~isnan(curves{k}.Precision.LargestError)
                    precision = curves{k}.Precision;
                    x = 100 * precision.Share;
                    y = precision.StandardError;
                    has(k) = true;
                    highest = max(highest, max(y));
                    names(k) = names(k) + ", " + countText(height(curves{k}.Plan.PhysicalRuns), "run");
                end
                set(lines(k), 'XData', x, 'YData', y);
                if has(k)
                    patworks.plotting.internal.attachDataTips(lines(k), {'Share of the region (%)', ...
                        string(round(x)); 'Standard error up to', compose("%.3g", y)}, ReplaceXY=true);
                end
            end
            ax.XLim = [0 100];
            ax.YLim = [0, 1.08 * highest + (highest == 0)];
            if isempty(g.Legend)
                g.Legend = legend(ax, lines, cellstr(names), 'Location', 'northwest', 'Box', 'on', ...
                    'AutoUpdate', 'off');
                patworks.plotting.internal.enableInteractiveLegend(g.Legend);
                % White without a frame: no grid line runs through the names.
                set(g.Legend, 'Color', [1 1 1], 'EdgeColor', 'none');
                patworks.app.internal.AppTheme.styleLegend(g.Legend, g.Legend.FontSize);
                obj.Graphics.Legend = g.Legend;
            end
            if any(has)
                if ~isequal(g.Legend.String, cellstr(names(has)))
                    g.Legend.PlotChildren = lines(has);
                    g.Legend.String = cellstr(names(has));
                end
            end
            put(g.Legend, 'Visible', onOff(any(has)));

            words = "";
            info = "Lower and flatter is better · " + unitPhrase(state);
            if isempty(state.Plan)
                words = obj.emptyWords();
                info = "";
            elseif ~has(1)
                words = "This plan cannot estimate the model";
                if curves{1}.PrecisionNote ~= ""
                    words = "The prediction error is not available";
                end
                info = "";
            end
            obj.prompt("Precision", words);
            obj.Headers.Precision.setInfo(info);
        end

        function drawPower(obj)
            % The chance to find an effect of the assumed size, term by term.
            state = obj.State;
            T = patworks.app.internal.AppTheme;
            ax = obj.Axes.Power;
            old = obj.Graphics.Power;
            delete(old(isgraphics(old)));
            obj.Graphics.Power = gobjects(1, 0);
            words = "";
            power = [];
            if isempty(state.Plan)
                words = obj.emptyWords();
            else
                power = obj.Numbers.This.Power;
                if isempty(power)
                    words = "This plan cannot estimate the model";
                elseif all(isnan(power.Power))
                    words = noPowerText(state.Plan);
                end
            end
            obj.prompt("Power", words);
            ax.XLim = [0 100];
            ax.YDir = 'reverse';
            if words ~= ""
                ax.YLim = [0 1];
                ax.YTick = [];
                obj.Headers.Power.setInfo("");
                return
            end
            chance = 100 * power.Power;
            count = numel(chance);
            common = {'HitTest', 'off', 'PickableParts', 'none', 'HandleVisibility', 'off'};
            held = NaN(count, 1);
            if ~isempty(state.Held) && ~isempty(obj.Numbers.Held.Power)
                [known, at] = ismember(power.Term, obj.Numbers.Held.Power.Term);
                held(known) = 100 * obj.Numbers.Held.Power.Power(at(known));
            end
            shown = ~isnan(held);
            schema = state.Plan.Schema;
            term = termWords(power.Term, schema);
            info = "Finding " + replace(effectText(state), " ", char(160));    % stays in one line
            if all(schema.Types == "categorical")
                info = info + " between labels";
            else
                info = info + ", low to high";
            end
            if any(shown)
                info = info + " · black: held plan";
            elseif any(schema.Types == "mixture")
                info = info + " · narrow ranges: smaller effects";
            elseif any(contains(power.Term, "^"))
                info = info + " · squares: size of the bend";
            end
            handles = gobjects(1, 0);
            if count <= obj.MaxBars
                rows = count;
                labels = shorten(term, 22);
                bars = barh(ax, (1:count).', chance, 0.65, 'FaceColor', T.Accent, 'EdgeColor', 'none', ...
                    'Tag', 'PowerBars');
                patworks.plotting.internal.attachDataTips(bars, {'Term', term; ...
                    'Effect', effectMeaning(power.Term, schema); ...
                    'Chance', compose("%.0f %%", chance); 'Found with 80 % chance from', ...
                    compose("%.3g", power.DetectableEffect)}, ReplaceXY=true);
                handles(end+1) = bars;
                for k = find(~isnan(chance)).'
                    [x, inside] = percentPlace(chance(k), held(k));
                    color = T.Text;
                    if inside
                        color = [1 1 1];
                    end
                    handles(end+1) = text(ax, x, k, sprintf('%.0f %%', chance(k)), 'Color', color, ...
                        'HorizontalAlignment', 'left', 'FontName', T.FontName, ...
                        'FontSize', T.points(T.HeaderFontSize - 1), 'Clipping', 'on', 'Tag', 'PowerValue', common{:}); %#ok<AGROW>
                end
                place_ = (1:count).';
            else
                kind = 1 + contains(power.Term, ":") + 2 * contains(power.Term, "^");
                kinds = ["Main effects", "Interactions", "Squares", "Other"];
                [present, ~, place_] = unique(min(kind, 4));
                labels = reshape(kinds(present), [], 1) + " (" + accumarray(place_, 1) + ")";
                rows = numel(present);
                dots = scatter(ax, chance, place_, 60, T.Accent, 'filled', 'MarkerFaceAlpha', 0.45, ...
                    'Tag', 'PowerDots');
                patworks.plotting.internal.attachDataTips(dots, {'Term', term; ...
                    'Effect', effectMeaning(power.Term, schema); ...
                    'Chance', compose("%.0f %%", chance)}, ReplaceXY=true);
                handles(end+1) = dots;
                [lowest, at] = min(chance);
                info = "Equal terms share a dot · lowest: ";
                if any(shown)
                    info = info + sprintf("%.0f %%", lowest) + " · black: held plan";
                else
                    ties = chance < lowest + 0.5;
                    who = shorten(term(at), 20);
                    if nnz(ties) > 1 && isscalar(unique(place_(ties)))
                        who = lower(kinds(present(place_(at))));     % "squares", "all squares"
                        if nnz(ties) == nnz(place_ == place_(at))
                            who = "all " + who;
                        end
                    end
                    info = info + who + sprintf(" (%.0f %%)", lowest);
                end
            end
            if any(shown)
                x = [held(shown), held(shown), NaN(nnz(shown), 1)].';
                y = [place_(shown) - 0.36, place_(shown) + 0.36, NaN(nnz(shown), 1)].';
                handles(end+1) = line(ax, x(:), y(:), 'Color', [0 0 0], 'LineWidth', 2, 'Tag', 'HeldPower', ...
                    common{:});
            end
            handles(end+1) = line(ax, [80 80], [-0.4, rows + 0.6], 'Color', T.Error, 'LineStyle', '--', ...
                'LineWidth', 1.25, 'Tag', 'PowerGoal', common{:});
            handles(end+1) = text(ax, 78.5, 0.05, '80 %', 'Color', T.Error, 'HorizontalAlignment', 'right', ...
                'FontName', T.FontName, 'FontSize', T.points(T.HeaderFontSize - 1), 'Tag', 'PowerGoalText', common{:});
            obj.Graphics.Power = handles;
            ax.YLim = [-0.4, rows + 0.6];
            ax.YTick = 1:rows;
            ax.YTickLabel = cellstr(labels);
            obj.Headers.Power.setInfo(info);
        end

        function syncSheet(obj)
            % The runs in the order to run, with the results to type in.
            state = obj.State;
            sheet = obj.UI.Sheet;
            % To type results the sheet takes the place of the power plot too.
            isWide = obj.Page == "results" && ~isempty(state.Plan);
            put(obj.UI.PowerCell, 'Visible', onOff(~isWide));
            columns = 2;
            if isWide
                columns = [1 2];
            end
            if ~isequal(obj.UI.SheetCell.Layout.Column, columns)
                obj.UI.SheetCell.Layout.Column = columns;
            end
            names = {'#', 'Run'};
            cells = cell(0, 2);
            note = "";
            if ~isempty(state.Plan)
                runs = patworks.doe.planRunSheet(state.Plan);
                count = height(runs);
                parts = {string((1:count).'), string(runs.RunID)};
                if hasRounds(state.Plan)
                    names{end+1} = 'Round';
                    parts{end+1} = string(runs.RoundNumber);
                end
                if state.Settings.NumBlocks > 1 || numel(unique(runs.Block)) > 1
                    names{end+1} = 'Block';
                    parts{end+1} = string(runs.Block);
                end
                if ismember('WholePlot', runs.Properties.VariableNames) && ~isempty(state.Hard)
                    names{end+1} = 'Group';
                    parts{end+1} = string(runs.WholePlot);
                    note = "Set " + strjoin(state.Hard, ", ") + " anew at the start of every group, " + ...
                        "even if it does not change.";
                end
                for k = 1:numel(state.Schema.Names)
                    name = state.Schema.Names(k);
                    names{end+1} = char(withUnit(name, state.Schema.Units(k))); %#ok<AGROW>
                    parts{end+1} = columnText(runs.(name)); %#ok<AGROW>
                end
                [~, rows] = ismember(string(runs.RunID), state.Plan.RunIDs);
                unused = unusedStates(state.Plan);
                if any(unused ~= "")
                    names{end+1} = 'State';
                    parts{end+1} = unused(rows);
                end
                for k = 1:numel(state.Responses.Names)
                    names{end+1} = char(withUnit(state.Responses.Names(k), state.Responses.Units(k))); %#ok<AGROW>
                    parts{end+1} = shortNumber(state.Responses.Values(rows, k), ""); %#ok<AGROW>
                end
                parts = cellfun(@(part) reshape(part, [], 1), parts, 'UniformOutput', false);
                cells = cellstr([parts{:}]);
                if note == ""
                    note = "Do the runs in this order. Type the results on the page Results (3).";
                    if isWide
                        note = "Do the runs in this order. Type the results in the last " + ...
                            countText(numel(state.Responses.Names), "column", false) + ".";
                    end
                end
            elseif state.Waiting
                note = obj.emptyWords();
            else
                note = "No plan yet";
            end
            put(obj.UI.SheetNote, 'Text', char(note));
            measured = numel(state.Responses.Names) * ~isempty(state.Plan);
            widths = obj.sheetWidths(names, cells, measured, isWide);
            if ~isequal(names, obj.SheetNames)
                obj.SheetNames = names;
                set(sheet, 'Data', {}, 'ColumnName', names, 'ColumnWidth', widths, ...
                    'ColumnEditable', (1:numel(names)) > numel(names) - measured);
            else
                put(sheet, 'ColumnWidth', widths);
            end
            if ~isequal(sheet.Data, cells)
                sheet.Data = cells;
            end
        end

        function widths = sheetWidths(obj, names, cells, measured, isWide)
            % Column widths that cut no header and no value. Where room is
            % left the result columns (or the last one) take it. In pixels: a
            % '1x' column would vanish when the window is made narrower.
            pixels = max(40, cellfun(@headerPixels, names));
            for k = 1:numel(names) * ~isempty(cells)
                [~, longest] = max(strlength(string(cells(:, k))));
                pixels(k) = max(pixels(k), headerPixels(cells{longest, k}));
            end
            pixels(1) = max(30, headerPixels(sprintf('%d', size(cells, 1))));
            room = obj.plotWidth();
            if ~isWide
                room = (room - patworks.app.internal.AppTheme.Spacing) / 2;
            end
            count = max(1, measured);
            free = floor((room - 20 - sum(pixels)) / count);         % 20: scroll bar and frame
            pixels(end-count+1:end) = pixels(end-count+1:end) + max(free, 0);
            widths = num2cell(pixels);
        end

        function width = plotWidth(obj, window)
            % Width of the plot area: the window (or one WINDOW pixels wide)
            % without the side bar, the padding and the frame. Found without a
            % layout pass.
            T = patworks.app.internal.AppTheme;
            if nargin < 2
                window = obj.Figure.Position(3);
            end
            width = window - T.SidebarWidth - 4 * T.Spacing - 1;
        end

        % ---- the sentences between the plots ----------------------------------------------------

        function syncCheckLine(obj)
            % What to watch in the color of the gravest sentence, the rest in
            % the text color. The height is counted from the text: a row that
            % MATLAB fits itself can keep the height of a first layout. It is
            % counted for a window of 1024 pixels, so that no line is cut when
            % the window is made narrower.
            T = patworks.app.internal.AppTheme;
            [texts, levels] = obj.checkLine();
            colors = [T.Text; T.Warning; T.Error];
            isWarning = levels > 0;
            warnings = strjoin(texts(isWarning), " ");
            height = 0;
            if any(isWarning)
                put(obj.UI.Check, 'FontColor', colors(max(levels) + 1, :));
                % Plain text has 0.92 to 0.94 of the bold width, and a line
                % ends up to a word early.
                room = min(obj.plotWidth(), obj.plotWidth(1024)) - 30;
                lines = ceil(0.95 * textPixels(warnings, T.HeaderFontSize) / max(room, 100));
                height = min(14 * lines + 2, obj.CheckHeight);
            end
            put(obj.UI.CheckRow, 'RowHeight', {height, '1x'});
            put(obj.UI.Check, 'Text', char(warnings));
            put(obj.UI.CheckInfo, 'Text', char(strjoin(texts(~isWarning), " ")));
            put(obj.UI.Check, 'Tooltip', char(strjoin(texts, newline)));
            put(obj.UI.CheckInfo, 'Tooltip', char(strjoin(texts, newline)));
        end

        function [texts, levels] = checkLine(obj)
            % What to know about the plan, the worst first. LEVELS: 0 for
            % information, 1 for a caution, 2 for a fault.
            state = obj.State;
            texts = strings(1, 0);
            levels = zeros(1, 0);
            if isempty(state.Plan)
                texts = state.Problem;
                levels = 2 * ~state.Waiting;
                return
            end
            plan = state.Plan;
            made = plan.Provenance;
            info = plan.Diagnostics;
            family = string(valueOf(made, 'Family', ""));
            numbers = obj.Numbers.This;
            if info.IsFullRank
                add(sprintf("All %d model terms can be estimated.", size(plan.Terms, 1)), 0);
            else
                add("The plan cannot tell apart some of the model terms.", 2);
            end
            structure = valueOf(plan, 'ErrorStructure', struct('Structured', false));
            spare = info.ResidualDegreesOfFreedom;
            if structure.Structured
                % What is left between groups or blocks says nothing on the runs.
                spare = valueOf(info, 'RunDegreesOfFreedom', spare);
            end
            isRepeated = numel(unique(plan.ReplicateGroup)) < numel(plan.ReplicateGroup);
            if info.IsFullRank && spare <= 0
                add("No runs are left to judge the scatter.", 1);
            elseif info.IsFullRank && spare <= 3
                add("Only " + countText(spare, "run") + " left to judge the scatter.", 1);
            elseif info.IsFullRank
                what = "scatter and fit";
                if ~isRepeated
                    what = "the scatter";
                end
                add(sprintf("%d runs are left to judge %s.", spare, what), 0);
            end
            if ~isRepeated
                add("No repeated runs, so a poor fit cannot be told from scatter.", 1);
            end
            if valueOf(info, 'WholePlotDegreesOfFreedom', NaN) < 3
                add("Too few groups to judge the scatter between them.", 1);
            end
            if valueOf(info, 'BlockDegreesOfFreedom', NaN) < 3
                add("Too few blocks to judge the scatter between them.", 1);
            end
            if ~isempty(numbers.Power)
                [found, missed] = chanceText(numbers.Power, plan.Schema, effectText(state));
                add(found, 0);
                for k = 1:numel(missed)
                    add(missed(k), 1);
                end
            end
            if ~isempty(valueOf(made, 'HardToChange', strings(1, 0))) && ~structure.Structured
                add("This assumes fully independent runs; the real chance is lower for the hard factors.", 1);
            end
            if hasIdleBlocks(plan)
                add("The blocks are not part of the assumed model, so the chances shown ignore them.", 1);
            end
            if ~isempty(numbers.Precision) && numbers.Precision.Source == "plan-runs"
                add("The limits leave little room: the prediction error is judged at the runs only.", 1);
            end
            if isfield(made, 'Search') && all(isfield(made.Search, {'Converged', 'BestStart'})) && ...
                    ~made.Search.Converged(made.Search.BestStart)
                % One value per start: only the start that gave the plan counts.
                add("The search ended before it settled: a larger number of starts may find a better plan.", 1);
            end
            removed = valueOf(made, 'RejectedCandidateCount', 0);
            if removed > 0 && ~isSearched(family)
                add("The limits removed " + countText(removed, "run") + " of this regular plan; an " + ...
                    "I-optimal plan is made for the limits.", 1);
            end
            % What can be told apart, as the regular plan has it.
            apart = "";
            if isfield(made, 'Screening')
                apart = string(valueOf(made.Screening, 'AliasStatement', ""));
            elseif isfield(made, 'Resolution')
                apart = resolutionText(made.Resolution);
            end
            if apart ~= "" && removed > 0
                add("Effects that the regular plan tells apart may now be mixed; " + ...
                    "patworks.doe.aliasMatrix shows which.", 1);
            else
                add(apart, 0);
            end
            if apart == "" && ~isempty(numbers.Power) && any(~isnan(numbers.Power.Power)) && ...
                    ~any(contains(numbers.Power.Term, ":")) && ...
                    numel(plan.Schema.Names) > 1 && ~all(plan.Schema.Types == "mixture")
                words = "Products of factors (interactions) are not in the model: a real one lowers these chances";
                if family == "definitive-screening"
                    words = words + " and can pass for a square";
                end
                add(words + ".", 1);
            end
            add(obj.heldText(), 0);
            [levels, order] = sort(levels, 'descend');
            texts = texts(order);

            function add(sentence, level)
                if ~ismissing(sentence) && sentence ~= ""
                    texts(end+1) = sentence;
                    levels(end+1) = level;
                end
            end
        end

        function sentence = heldText(obj)
            % This plan against the held one. The average errors are compared
            % only over the same region.
            state = obj.State;
            sentence = "";
            if isempty(state.Held)
                return
            end
            before = state.Held.Plan;
            plan = state.Plan;
            if ~isequal(sort(before.Schema.Names), sort(plan.Schema.Names))
                sentence = "The held plan has other factors, so only the runs are compared.";
                return
            elseif ~isequaln(bareFactors(before.Schema), bareFactors(plan.Schema))
                sentence = "The held plan has other ranges or settings, so only the runs are compared.";
                return
            elseif limitOf(before) ~= limitOf(plan)
                sentence = "The held plan has other limits, so the prediction errors are not compared.";
                return
            end
            this = obj.Numbers.This.Precision;
            held = obj.Numbers.Held.Precision;
            if isempty(this) || isempty(held) || isnan(this.AverageError) || isnan(held.AverageError)
                return
            end
            sameRegion = this.Source == held.Source && this.Source ~= "plan-runs" && ...
                isequaln(predictionRunsOf(before), predictionRunsOf(plan));
            if ~sameRegion && ~isequaln(before, plan)
                sentence = "The held plan is judged at other settings, so the prediction errors are not compared.";
                return
            end
            models = "";
            if isequal(before.Schema.Names, plan.Schema.Names)
                sameModel = isequal(sortrows(before.Terms), sortrows(plan.Terms));
            else
                % Another order of the factors: the columns of Terms differ.
                sameModel = before.Model == plan.Model && height(before.Terms) == height(plan.Terms);
            end
            if ~sameModel
                models = ", each for its own model";
            end
            percent = round(100 * (this.AverageError / held.AverageError - 1));
            if percent == 0
                sentence = "Expected prediction error the same as with the held plan" + models + ".";
            else
                word = "higher";
                if percent < 0
                    word = "lower";
                end
                sentence = sprintf("Expected prediction error %d %% %s than with the held plan", ...
                    abs(percent), word) + models + ".";
            end
        end
    end
end

% --- Factors ----------------------------------------------------------------------------------

function names = factorNames(factors)
    names = strings(1, 0);
    if ~isempty(factors)
        names = reshape([factors.Name], 1, []);
    end
end

function factor = newFactor(name)
    factor = struct('Name', string(name), 'Type', "continuous", 'Low', 0, 'High', 1, ...
        'Labels', ["A", "B"], 'Settings', [], 'Unit', "", 'Group', "");
end

function factors = factorsOf(schema)
    % The factors of a schema, one struct per factor.
    count = numel(schema.Names);
    factors = repmat(newFactor(""), 1, count);
    for k = 1:count
        factors(k).Name = schema.Names(k);
        factors(k).Type = schema.Types(k);
        factors(k).Unit = schema.Units(k);
        factors(k).Group = schema.MixtureGroups(k);
        if schema.Types(k) == "categorical"
            factors(k).Labels = reshape(string(schema.Levels{k}), 1, []);
        else
            factors(k).Low = schema.Bounds(k, 1);
            factors(k).High = schema.Bounds(k, 2);
            factors(k).Settings = schema.Levels{k};
        end
    end
end

function factor = editFactor(factor, options)
    % A factor with the edits in OPTIONS, checked on its own: whether the
    % factors go together is seen later.
    if isfield(options, 'Type')
        type = string(options.Type);
        if ~ismember(type, ["continuous", "categorical", "mixture"])
            error('patworks:app:Factor', ...
                'The type of a factor is "continuous", "categorical" or "mixture", not "%s".', type);
        end
        if type ~= factor.Type
            factor.Settings = [];
            factor.Group = "";
            if type == "mixture" && (factor.Low < 0 || factor.High > 1)
                factor.Low = 0;
                factor.High = 1;
            end
        end
        factor.Type = type;
    end
    if isfield(options, 'Unit')
        factor.Unit = strip(string(options.Unit));
    end
    if isfield(options, 'Bounds') && ~isempty(options.Bounds)
        bounds = options.Bounds;
        if factor.Type == "categorical"
            error('patworks:app:Factor', '%s is a category: give its labels (Levels), not Bounds.', ...
                factor.Name);
        elseif ~(isnumeric(bounds) && isreal(bounds) && numel(bounds) == 2 && all(isfinite(bounds)))
            error('patworks:app:Factor', 'Give the range of %s as two numbers, low and high.', factor.Name);
        elseif bounds(1) >= bounds(2)
            error('patworks:app:Factor', 'The low end of %s (%g) must be below the high end (%g).', ...
                factor.Name, bounds(1), bounds(2));
        elseif factor.Type == "mixture" && (bounds(1) < 0 || bounds(2) > 1)
            error('patworks:app:Factor', 'Parts of a mixture are fractions between 0 and 1.');
        end
        factor.Low = double(bounds(1));
        factor.High = double(bounds(2));
    end
    if isfield(options, 'Levels')
        levels = options.Levels;
        if factor.Type == "categorical"
            if ~isempty(levels)
                labels = strip(reshape(string(levels), 1, []));
                if numel(labels) < 2 || any(ismissing(labels) | labels == "") || ...
                        numel(unique(labels)) ~= numel(labels)
                    error('patworks:app:Factor', 'A category needs two or more different labels.');
                end
                factor.Labels = labels;
            end
        elseif isempty(levels)
            factor.Settings = [];
        elseif factor.Type == "mixture"
            error('patworks:app:Factor', 'A part of a mixture takes a range, not listed settings.');
        else
            if ~(isnumeric(levels) && isreal(levels) && all(isfinite(levels(:))))
                error('patworks:app:Factor', 'The settings of %s must be numbers.', factor.Name);
            end
            levels = unique(double(reshape(levels, 1, [])));
            if numel(levels) < 2
                error('patworks:app:Factor', 'List two or more settings of %s, or none.', factor.Name);
            end
            factor.Settings = levels;
        end
    end
    if factor.Type == "continuous" && ~isempty(factor.Settings) && ...
            (factor.Settings(1) < factor.Low || max(factor.Settings) > factor.High)
        error('patworks:app:Factor', 'A listed setting of %s lies outside its range (%g to %g).', ...
            factor.Name, factor.Low, factor.High);
    end
end

function schema = schemaOf(factors)
    % The FactorSchema, or an error that says in plain words what is missing.
    if isempty(factors)
        error('patworks:app:Factors', 'There is no factor yet: add one.');
    end
    types = [factors.Type];
    mixture = types == "mixture";
    groups = [factors.Group];
    groups(mixture & groups == "") = "mixture";
    for group = reshape(unique(groups(mixture)), 1, [])    % none without a mixture
        parts = mixture & groups == group;
        low = sum([factors(parts).Low]);
        high = sum([factors(parts).High]);
        if nnz(parts) < 2
            error('patworks:app:Factors', ...
                'A mixture has two or more parts: make another factor a mixture part, too.');
        elseif high < 1 - 1e-12
            error('patworks:app:Factors', ...
                'The upper limits of the parts add up to %.4g; they must reach 1.', high);
        elseif low > 1 + 1e-12
            error('patworks:app:Factors', ...
                'The lower limits of the parts add up to %.4g; they may not pass 1.', low);
        end
    end
    count = numel(factors);
    bounds = [reshape([factors.Low], [], 1), reshape([factors.High], [], 1)];
    levels = cell(1, count);
    for k = 1:count
        if types(k) == "categorical"
            bounds(k, :) = NaN;
            levels{k} = factors(k).Labels;
        elseif ~isempty(factors(k).Settings)
            levels{k} = factors(k).Settings;
        end
    end
    schema = patworks.doe.FactorSchema(factorNames(factors), Types=types, Bounds=bounds, Levels=levels, ...
        Units=[factors.Unit], MixtureGroups=groups);
end

function schema = looseSchema(factors)
    % A schema to read a limit with, also while the factors do not go
    % together: what a limit means does not depend on the ranges.
    if isempty(factors)
        error('patworks:app:Factors', 'There is no factor to limit yet: add one.');
    end
    for k = 1:numel(factors)
        if factors(k).Type == "mixture"
            factors(k).Type = "continuous";
        end
        factors(k).Group = "";
    end
    schema = schemaOf(factors);
end

function views = factorViews(schema)
    % What the first plot can show: three parts of a mixture as a triangle,
    % then every two factors, or the only one.
    names = schema.Names;
    views = {};
    for group = reshape(unique(schema.MixtureGroups(schema.Types == "mixture"), 'stable'), 1, [])
        parts = names(schema.MixtureGroups == group);
        if numel(parts) == 3
            views{end+1} = parts; %#ok<AGROW>
        end
    end
    for first = 1:numel(names)
        for second = first+1:numel(names)
            views{end+1} = names([first, second]); %#ok<AGROW>
        end
    end
    if isscalar(names)
        views = {names};
    end
end

function shown = shownFactors(shown, schema, before)
    % The factors shown now, if they still can be, else the first view. A
    % triangle that was not possible in the state BEFORE is shown at once.
    if isempty(schema)
        return
    end
    views = factorViews(schema);
    isNew = numel(views{1}) == 3;
    if isNew && ~isempty(before) && ~isempty(before.Schema)
        earlier = factorViews(before.Schema);
        isNew = numel(earlier{1}) ~= 3;
    end
    if isNew || ~any(cellfun(@(v) isequal(sort(v), sort(shown)), views))
        shown = views{1};
    end
end

function tf = sameTypes(a, b, names)
    % The named factors have the same type (and labels) in both schemas.
    [~, i] = ismember(names, a.Names);
    [~, j] = ismember(names, b.Names);
    tf = isequal(a.Types(i), b.Types(j));
    for k = 1:numel(names)
        if a.Types(i(k)) == "categorical"
            tf = tf && isequal(a.Levels{i(k)}, b.Levels{j(k)});
        end
    end
end

function text = rangeText(factor, withUnit)
    % "40 to 80 degC", "40, 60, 80" or "A, B".
    if factor.Type == "categorical"
        text = strjoin(factor.Labels, ", ");
        return
    end
    text = shortNumber(factor.Low) + " to " + shortNumber(factor.High);
    if ~isempty(factor.Settings)
        text = strjoin(numbersAsText(factor.Settings), ", ");
    end
    if (nargin < 2 || withUnit) && factor.Unit ~= ""
        text = text + " " + factor.Unit;
    end
end

% --- From decisions to a plan -------------------------------------------------------------------

function conditions = splitConditions(text)
    % One condition per element; none for empty text.
    text = strjoin(reshape(string(text), 1, []), ";");
    conditions = strip(reshape(split(text, ";"), 1, []));
    conditions = conditions(conditions ~= "");
    conditions = reshape(conditions, 1, []);
end

function text = limitHint(factors)
    % An example of a limit in the names of the numeric factors.
    text = "no limit";
    if isempty(factors)
        return
    end
    numeric = factorNames(factors([factors.Type] ~= "categorical"));
    if all(ismember(["Temperature", "pH"], numeric))
        text = "Temperature + 10*pH <= 140";
    elseif numel(numeric) > 1
        text = numeric(1) + " + " + numeric(2) + " <= …";
    end
end

function text = limitText(state)
    % The limits in force as text: typed ones, or the function of a script.
    text = state.ScriptLimit;
    if ~isempty(state.Constraint)
        text = strjoin(state.Constraint, "; ");
    end
end

function allowed = missingLimit(~)
    % Stands in for the constraint function of a script that is not here.
    allowed = false; %#ok<NASGU>
    error('patworks:app:NoConstraint', '%s', missingLimitText());
end

function text = missingLimitText()
    text = "The limit was set in your script and is not saved. Open the window with the plan, or type the limit here.";
end

function [state, notes] = dropLost(state, before)
    % Choices that lost what they were about go, and NOTES says so.
    notes = strings(1, 0);
    chosen = state.Chosen;
    hard = ~isempty(state.Hard);
    if isfield(chosen, 'NumWholePlots') && ~hard
        chosen = rmfield(chosen, 'NumWholePlots');
        notes(end+1) = "the number of groups follows the suggestion again";
    end
    if isfield(chosen, 'Generators') && ~isempty(before) && ...
            numel(before.Factors) ~= numel(state.Factors)
        chosen = rmfield(chosen, 'Generators');
        notes(end+1) = "the generators follow the suggestion again";
    end
    if isfield(chosen, 'CenterPoints') && chosen.CenterPoints > 0 && (hard || ~hasMiddle(state))
        chosen = rmfield(chosen, 'CenterPoints');
        notes(end+1) = "no center runs any more";
    end
    if isfield(chosen, 'Replicates') && chosen.Replicates > 1 && hard
        chosen = rmfield(chosen, 'Replicates');
        notes(end+1) = "the search repeats runs itself";
    end
    state.Chosen = chosen;
end

function tf = hasMiddle(state)
    % A run with every factor in the middle exists and is allowed.
    tf = true;
    factors = state.Factors;
    if isempty(factors)
        return
    end
    middle = ([factors.Low] + [factors.High]) / 2;
    for k = 1:numel(factors)
        range = factors(k).High - factors(k).Low;
        if factors(k).Type == "categorical" || (~isempty(factors(k).Settings) && ...
                ~any(abs(factors(k).Settings - middle(k)) < 1e-9 * range))
            tf = false;
            return
        end
    end
    if ~isempty(state.Constraint) && all([factors.Type] == "continuous")
        try
            [~, info] = patworks.doe.linearConstraint(schemaOf(factors), state.Constraint);
            tf = all(info.Coefficients * middle.' <= info.Limit + 1e-9 * (1 + abs(info.Limit)));
        catch problem
            mustBeOurs(problem);        % the limit cannot be read: said elsewhere
        end
    end
end

function given = suggestArguments(state)
    % The arguments of suggestDesign for the decisions, without the limits.
    given = struct('Goal', state.Goal);
    for name = ["Family", "Model", "NumRuns", "CenterPoints", "Replicates", "NumWholePlots", "Generators"]
        if isfield(state.Chosen, name)
            given.(name) = state.Chosen.(name);
        end
    end
    if state.Settings.NumBlocks > 1
        given.NumBlocks = state.Settings.NumBlocks;
        given.BlockEffects = state.Settings.BlockEffects;
    end
    if ~isempty(state.Hard)
        given.HardToChange = state.Hard;
    end
end

function options = designOptions(options, state)
    % The options of design: what was suggested, and what only you can say.
    if isSearched(options.Family)
        options.NumStarts = state.Settings.NumStarts;
    end
    options.Seed = state.Settings.Seed;
    if isfield(options, 'HardToChange')
        options.WholePlotVarianceRatio = state.Assumed.WholePlotVarianceRatio;
    end
    if isfield(options, 'BlockEffects') && options.BlockEffects == "random"
        options.BlockVarianceRatio = state.Assumed.BlockVarianceRatio;
    end
end

function plan = makePlan(schema, options, limit, limitText, progress)
    % The plan, its constraint function replaced by the text of the limit.
    % PROGRESS is the ProgressFcn of patworks.doe.design ([] for none).
    if ~isempty(limit)
        options.ConstraintFcn = limit;
    end
    if ~isempty(progress)
        options.ProgressFcn = progress;
    end
    given = namedargs2cell(options);
    quiet = silence(); %#ok<NASGU>
    plan = packed(patworks.doe.design(schema, given{:}), limitText);
end

function plan = packed(plan, limitText)
    % A state holds no function handles: they do not survive a save.
    if isfield(plan, 'Region') && ~isempty(plan.Region.ConstraintFcn)
        plan.Region.ConstraintFcn = limitText;
    end
end

% --- A plan that was given -------------------------------------------------------------------------

function parts = lostParts(plan)
    % What a new plan does not take over from a plan that was given, because
    % the window has no setting for it, in words.
    made = plan.Provenance;
    schema = plan.Schema;
    family = string(valueOf(made, 'Family', ""));
    settings = valueOf(made, 'AlgorithmSettings', struct());
    parts = strings(1, 0);
    if family == "given"
        parts = "its " + countText(height(plan.PhysicalRuns), "run");
        return
    end
    if hasRounds(plan)
        parts(end+1) = "its " + countText(nnz(~isFirstRound(plan)), "added run");
    end

    % The terms of the named model; the square of a factor with two settings
    % may be left out, as suggestDesign does.
    [~, info] = patworks.doe.modelMatrix(schema, plan.PhysicalRuns, Model=plan.Model);
    two = schema.Types == "continuous" & cellfun(@numel, schema.Levels) == 2;
    flat = any(info.Terms(:, two(info.BasisFactorIndices)) == 2, 2);
    terms = sortrows(plan.Terms);
    if ~isequal(terms, sortrows(info.Terms)) && ~isequal(terms, sortrows(info.Terms(~flat, :)))
        parts(end+1) = "its own model terms";
    end
    if isfield(plan, 'PotentialTerms')
        parts(end+1) = "its possible extra terms";
    end
    forced = valueOf(made, 'ForcedRunCount', 0);
    if forced > 0
        parts(end+1) = countText(forced, "run") + " given in advance";
    end
    if ~isempty(predictionRunsOf(plan))
        parts(end+1) = "the settings it was to predict";
    end
    structured = valueOf(valueOf(plan, 'ErrorStructure', struct()), 'Structured', false);
    plots = valueOf(plan, 'WholePlots', []);
    if ~structured && ~isempty(plots)
        parts(end+1) = "its " + countText(numel(unique(plots)), "group");
    end
    if hasIdleBlocks(plan) && ~keepsBlocks(plan) && numel(unique(plan.Blocks(isFirstRound(plan)))) > 1
        parts(end+1) = "its blocks";
    end
    if ~valueOf(made, 'Randomized', true)
        parts(end+1) = "its fixed order of runs";
    end

    switch family
        case "central-composite"
            if string(valueOf(settings, 'CompositeType', "faced")) ~= "faced"
                parts(end+1) = "its inscribed shape";
            end
        case "plackett-burman"
            if valueOf(settings, 'FoldOver', false)
                parts(end+1) = "its reversed runs (fold-over)";
            end
        case "definitive-screening"
            if valueOf(settings, 'FakeFactors', 2) ~= 2
                parts(end+1) = "its number of free columns";
            end
        case "latin-hypercube"
            if string(valueOf(settings, 'HypercubeCriterion', "random")) ~= "random"
                parts(end+1) = "its even spread of the runs (maximin)";
            end
    end
    mixture = schema.Types == "mixture";
    if any(mixture) && (family == "mixture" || isSearched(family))
        usual = "auto";
        if family == "mixture" && any(schema.Bounds(mixture, :) ~= [0 1], 'all')
            usual = "vertices";
        elseif family == "mixture"
            usual = ["auto", "lattice"];
        end
        points = string(valueOf(settings, 'MixturePoints', usual(1)));
        if ~ismember(points, usual) || valueOf(settings, 'MixtureDegree', 3) ~= 3
            parts(end+1) = "its choice of blends";
        end
    end
end

function note = newPlanNote(plan)
    % What happened to the plan that was given, for the status bar.
    note = "a new plan in place of the one you opened";
    lost = lostParts(plan);
    if ~isempty(lost)
        note = note + ", without " + strjoin(lost, ", ");
    end
end

function tf = hasIdleBlocks(plan)
    % Blocks that only order the runs: the plan does not allow for them.
    effects = valueOf(valueOf(plan, 'ErrorStructure', struct()), 'BlockEffects', "none");
    tf = string(effects) == "none" && numel(unique(valueOf(plan, 'Blocks', 1))) > 1;
end

function tf = keepsBlocks(plan)
    % Such blocks can become blocks of a new plan of the same family. Those
    % of added runs are no part of the plan.
    made = plan.Provenance;
    tf = hasIdleBlocks(plan) && ~hasRounds(plan) && isSearched(string(valueOf(made, 'Family', ""))) && ...
        valueOf(made, 'Replicates', 1) == 1;
end

function tf = hasRounds(plan)
    % Runs were added after the first ones (patworks.doe.addRuns).
    tf = max(valueOf(plan, 'RoundNumber', 1)) > 1;
end

function first = isFirstRound(plan)
    % The runs of the plan before any were added, one logical per run.
    first = true(height(plan.PhysicalRuns), 1);
    if hasRounds(plan)
        first = reshape(plan.RoundNumber == 1, [], 1);
    end
end

function tf = hasGivenRuns(state)
    % The runs of the plan in the window were not planned by a family.
    tf = state.Given && string(valueOf(state.Plan.Provenance, 'Family', "")) == "given";
end

function text = givenText()
    text = "These runs were not planned by a family. Start a new plan for that (Use suggestion).";
end

function mustBePlanned(state)
    % A single setting of runs that were not planned by a family has no meaning.
    if isfield(state.Chosen, 'Family') && state.Chosen.Family == "given"
        error('patworks:app:Design', '%s', givenText());
    end
end

function plan = withoutRecord(plan)
    % The plan without what the sheets say about its runs.
    for name = ["RunStates", "MadeRuns"]
        if isfield(plan, name)
            plan = rmfield(plan, name);
        end
    end
end

function states = unusedStates(plan)
    % "failed", "withdrawn" or "skipped" per run, "" where a result counts.
    states = strings(height(plan.PhysicalRuns), 1);
    if isfield(plan, 'RunStates')
        states = reshape(string(plan.RunStates), [], 1);
        states(~ismember(states, ["failed", "withdrawn", "skipped"])) = "";
    end
end

function plan = withoutLostResults(plan, values)
    % A run whose results were removed is not "made" any more: it waits for them.
    if isfield(plan, 'RunStates')
        plan.RunStates(plan.RunStates == "made" & all(isnan(values), 2)) = "";
    end
end

function runs = predictionRunsOf(plan)
    runs = valueOf(valueOf(plan, 'Region', struct()), 'PredictionRuns', []);
end

function text = limitOf(plan)
    % The limits of a plan in a state, where they are text ("" for none).
    text = string(valueOf(valueOf(plan, 'Region', struct()), 'ConstraintFcn', ""));
end

function factors = bareFactors(schema)
    % The factors by name, without their units: what a comparison depends on.
    factors = factorsOf(schema);
    [~, order] = sort([factors.Name]);
    factors = factors(order);
    [factors.Unit] = deal("");
    for k = find(arrayfun(@(f) isempty(f.Settings), factors))
        factors(k).Settings = [];            % 0-by-0 and 1-by-0 are the same here
    end
end

function plan = heldPlanOf(state)
    plan = [];
    if ~isempty(state.Held)
        plan = state.Held.Plan;
    end
end

function cost = searchCost(state)
    % Candidate settings x terms x runs x starts of a search; 0 without one.
    cost = 0;
    if isSearched(state.Options.Family)
        [~, count] = patworks.doe.internal.candidateGrid(state.Schema, 3, true, 50000, "auto");
        cost = double(count) * state.Suggestion.NumTerms * state.Suggestion.NumRuns * ...
            state.Settings.NumStarts;
    end
end

function tf = isSearched(family)
    tf = any(family == ["d-optimal", "i-optimal"]);
end

function tf = sizeIsFree(family)
    % Families that make a plan of any size.
    tf = isSearched(family) || family == "latin-hypercube";
end

function now = settingsInForce(state)
    % What the controls of the page Plan show: the settings of the plan, else
    % the ones suggested, else the ones chosen.
    now = struct('Family', "", 'Model', "", 'NumRuns', 1, 'CenterPoints', 0, 'Replicates', 1, ...
        'NumWholePlots', 0, 'Generators', "");
    source = state.Chosen;
    if state.Given
        now.NumRuns = height(state.Plan.PhysicalRuns);
        now.NumWholePlots = numel(unique(valueOf(state.Plan, 'WholePlots', [])));
    elseif ~isempty(state.Suggestion)
        source = state.Suggestion.Options;
        source.NumRuns = state.Suggestion.NumRuns;
    end
    for name = reshape(string(fieldnames(now)), 1, [])
        if isfield(source, name)
            now.(name) = source.(name);
        end
    end
end

function value = checkedSetting(name, value)
    % A design setting as suggestDesign takes it; [] gives it back to the
    % suggestion. Text settings are strings.
    if ismember(name, ["Family", "Model", "Generators"])
        value = strip(string(value));
        if value == "" || value == "suggested"
            value = [];
            return
        end
        allowed = value;
        if name == "Family"
            allowed = familyNames();
        elseif name == "Model"
            allowed = ["linear", "interactions", "quadratic", "purequadratic"];
        end
        if ~ismember(value, allowed)
            error('patworks:app:Design', '%s cannot be "%s"; use one of %s.', name, value, ...
                strjoin(allowed(allowed ~= "suggested"), ", "));
        end
        return
    end
    if isempty(value)
        value = [];
        return
    end
    least = 1;
    if name == "CenterPoints"
        least = 0;
    elseif name == "NumWholePlots"
        least = 2;
    end
    if ~(isscalar(value) && isreal(value) && isfinite(value) && value == fix(value) && value >= least)
        error('patworks:app:Design', '%s must be a whole number of at least %d.', ...
            settingName(name), least);
    end
    value = double(value);
end

function value = valueOf(record, name, default)
    % A field that an older plan may not have, or DEFAULT.
    value = default;
    if isstruct(record) && isfield(record, name) && ~isempty(record.(name))
        value = record.(name);
    end
end

function value = ratioOf(errors, name)
    % A variance ratio of a plan (1 when it states none).
    value = double(valueOf(errors, name, 1));
    if isnan(value)
        value = 1;
    end
end

function problem = scriptLimitProblem(problem, state)
    % The constraint function of a script can fail with other factors than it
    % was written for, with an error of MATLAB. That is no bug: say what to do.
    if state.ScriptLimit == "" || ~isempty(state.Constraint) || startsWith(problem.identifier, 'patworks:')
        return
    end
    reason = regexprep(oneLine(problem.message), "\.$", "");
    problem = addCause(MException('patworks:app:NoConstraint', '%s', ...
        "The limit set in your script does not work with these factors (" + reason + ...
        "). Type the limit here instead, or remove it."), problem);
end

function mustBeOurs(problem)
    % Errors of the toolbox say what is wrong with the input; others are bugs.
    if ~startsWith(problem.identifier, 'patworks:')
        rethrow(problem);
    end
end

function guard = silence()
    % Turn off the warnings that the window says in its own words, between the
    % plots or on the page Results, until GUARD is cleared.
    previous = [ ...
        warning('query', 'patworks:doe:ErrorDegreesOfFreedom'), ...
        warning('query', 'patworks:doe:PowerAssumption'), ...
        warning('query', 'patworks:doe:PredictionRegion'), ...
        warning('query', 'patworks:doe:SearchNotConverged'), ...
        warning('query', 'patworks:doe:SettingsDiffer'), ...
        warning('query', 'patworks:doe:ResultsMissing')];
    for k = 1:numel(previous)
        warning('off', previous(k).identifier);
    end
    guard = onCleanup(@() warning(previous));
end

% --- Results --------------------------------------------------------------------------------------

function tf = hasResults(state)
    tf = any(~isnan(state.Responses.Values), 'all');
end

function results = resultTable(state)
    % The results as patworks.doe.joinResults returns them.
    results = [table(state.Plan.RunIDs, VariableNames="RunID"), ...
        array2table(state.Responses.Values, VariableNames=state.Responses.Names)];
end

function [results, info, plan] = readSheets(plan, source, names)
    % joinResults for a file or table, or a cell of them of which the last
    % counts. The plan takes the states and the settings used when it has a
    % record of its runs, or when the sheet marks one as not to be used. Else
    % it stays as it was, as before version 1.4.0.
    args = {'ResponseNames', names, 'Conflicts', "last"};
    if any(isfield(plan, {'RoundNumber', 'RunStates', 'MadeRuns'}))
        [results, info, plan] = patworks.doe.joinResults(plan, source, args{:});
        return
    end
    [results, info] = patworks.doe.joinResults(plan, source, args{:});
    try
        [~, ~, known] = patworks.doe.joinResults(plan, source, args{:});
    catch
        return             % a factor cell that is no setting: only its planned one is known
    end
    if any(unusedStates(known) ~= "")
        plan = known;
    end
end

function names = checkedResponses(names, factors)
    names = strip(reshape(string(names), 1, []));
    if isempty(names) || any(ismissing(names) | names == "") || numel(unique(names)) ~= numel(names)
        error('patworks:app:Response', 'Give every response a name of its own.');
    end
    reserved = [patworks.doe.internal.sheetColumns(), "Properties", "Row", "Variables", "RowNames", ...
        "VariableNames", ":"];
    taken = names(ismember(names, [reserved, factors]));
    if ~isempty(taken)
        error('patworks:app:Response', '%s is a factor or a column of the run sheet; choose another name.', ...
            taken(1));
    end
end

function units = checkedUnits(units, count)
    % One unit per response; one for all, or none.
    units = strip(reshape(string(units), 1, []));
    units(ismissing(units)) = "";
    if isempty(units)
        units = strings(1, count);
    elseif isscalar(units)
        units = repmat(units, 1, count);
    elseif numel(units) ~= count
        error('patworks:app:Response', 'Give one unit per response (%d), not %d.', count, numel(units));
    end
end

function order = executionOrder(plan)
    % The run identifiers in the order to run.
    sheet = patworks.doe.planRunSheet(plan);
    order = reshape(string(sheet.RunID), 1, []);
end

function value = typedNumber(text)
    % A typed result; a decimal comma is read, too, and empty text is no result.
    if isnumeric(text)
        value = double(text);
        return
    end
    text = strip(string(text));
    value = NaN;
    if text == ""
        return
    end
    value = str2double(replace(text, ",", "."));
    if isnan(value) || ~isreal(value)
        error('patworks:app:Value', '"%s" is not a number.', text);
    end
end

function tf = surfaceWindowExists()
    tf = ~isempty(meta.class.fromName('patworks.app.ResponseSurface'));
end

% --- What the plots draw --------------------------------------------------------------------------

function [xy, count, ids, settings] = settingsOf(plan, shown)
    % The distinct settings of the shown factors: where they are drawn, how
    % many runs each has and which. Settings closer than 2 % of the range are
    % one: their circles would lie on each other. With one factor: one row per
    % run, stacked.
    schema = plan.Schema;
    n = height(plan.PhysicalRuns);
    values = zeros(n, numel(shown));
    keys = values;
    words = strings(n, numel(shown));
    for k = 1:numel(shown)
        at = find(schema.Names == shown(k), 1);
        column = plan.PhysicalRuns.(shown(k));
        if schema.Types(at) == "categorical"
            [~, values(:, k)] = ismember(string(column), schema.Levels{at});
            keys(:, k) = values(:, k);
            words(:, k) = string(column);
        else
            values(:, k) = double(column);
            keys(:, k) = (values(:, k) - schema.Bounds(at, 1)) / diff(schema.Bounds(at, :));
            words(:, k) = shortNumber(values(:, k));
        end
    end
    [~, first, group] = uniquetol(keys, 0.02, 'ByRows', true, 'DataScale', 1);
    if isscalar(shown)
        height_ = zeros(n, 1);
        for k = 1:numel(first)
            same = group == k;
            height_(same) = 1:nnz(same);
        end
        xy = [values, height_];
        count = ones(n, 1);
        ids = plan.RunIDs;
        settings = words;
        return
    end
    count = accumarray(group, 1);
    ids = strings(numel(first), 1);
    for k = 1:numel(first)
        ids(k) = shortList(plan.RunIDs(group == k));
    end
    settings = words(first, :);
    for k = 1:numel(first)
        same = words(group == k, :);
        differs = any(same ~= same(1, :), 1);
        settings(k, differs) = "about " + settings(k, differs);
    end
    xy = values(first, :);
    if numel(shown) == 3
        [x, y] = triangleXY(xy);
        xy = [x, y];
    end
end

function [x, y] = triangleXY(parts)
    % Three fractions as a point: the first part is 1 at the lower left corner,
    % the second at the lower right one, the third at the top.
    parts = parts ./ sum(parts, 2);
    x = parts(:, 2) + parts(:, 3) / 2;
    y = sqrt(3) / 2 * parts(:, 3);
end

function [x, y] = partLines(values)
    % Lines across the triangle where part K has the values in column K (NaN:
    % none), as one line with gaps.
    x = NaN;
    y = NaN;
    for part = 1:3
        others = setdiff(1:3, part);
        for value = reshape(values(~isnan(values(:, part)), part), 1, [])
            ends = zeros(2, 3);
            ends(:, part) = value;
            ends(1, others(1)) = 1 - value;
            ends(2, others(2)) = 1 - value;
            [px, py] = triangleXY(ends);
            x = [x; px; NaN]; %#ok<AGROW>
            y = [y; py; NaN]; %#ok<AGROW>
        end
    end
end

function xy = limitLine(ax, weights, limit)
    % Where weights*(shown factors) = limit crosses the plot: two points, or
    % none. The function is linear, so its sign at the corners tells.
    if numel(weights) == 3
        [x, y] = triangleXY(eye(3));
        corners = [x, y];
        value = weights(:) - limit;
    else
        corners = [ax.XLim([1 2 2 1]).', ax.YLim([1 1 2 2]).'];
        value = corners(:, 1:numel(weights)) * weights(:) - limit;
    end
    xy = zeros(0, 2);
    count = numel(value);
    for k = 1:count
        next = mod(k, count) + 1;
        if (value(k) < 0) ~= (value(next) < 0)
            share = value(k) / (value(k) - value(next));
            xy(end+1, :) = corners(k, :) + share * (corners(next, :) - corners(k, :)); %#ok<AGROW>
        end
    end
end

function area = circleArea(count)
    % Marker area in square points: room for the number, growing with it.
    area = min(180 + 45 * (reshape(count, [], 1) - 1), 630);
end

function setRuler(ax, which, schema, k, plan)
    % Limits, ticks and name of one axis for factor K, with room for circles.
    % The ticks are the levels of PLAN when these are few and round: MATLAB's
    % own depend on the system and can miss every level.
    bounds = schema.Bounds(k, :);
    name = char(withUnit(schema.Names(k), schema.Units(k)));
    if schema.Types(k) == "categorical"
        count = numel(schema.Levels{k});
        ax.([which 'Lim']) = [0.5, count + 0.5];
        ax.([which 'Tick']) = 1:count;
        ax.([which 'TickLabel']) = cellstr(shorten(schema.Levels{k}, 14));
    else
        ax.([which 'Lim']) = bounds + [-0.14 0.14] * diff(bounds);
        ticks = levelTicks(plan, schema.Names(k), bounds);
        if isempty(ticks)
            ax.([which 'TickMode']) = 'auto';
        else
            ax.([which 'Tick']) = ticks;
        end
        ax.([which 'TickLabelMode']) = 'auto';
    end
    label = ax.([which 'Label']);
    label.Interpreter = 'none';
    label.String = name;
end

function ticks = levelTicks(plan, name, bounds)
    % The 2 to 5 levels of the numeric factor NAME in PLAN (a row), when each
    % lies within BOUNDS and has at most 4 digits and they are at least 12 %
    % of the range apart; else empty.
    ticks = zeros(1, 0);
    if isempty(plan) || ~ismember(name, plan.Schema.Names) || ...
            plan.Schema.Types(plan.Schema.Names == name) == "categorical"
        return
    end
    levels = unique(double(plan.PhysicalRuns.(name)(:))).';
    if numel(levels) >= 2 && numel(levels) <= 5 && all(levels >= bounds(1) & levels <= bounds(2)) && ...
            all(diff(levels) >= 0.12 * diff(bounds)) && ...
            all(abs(levels - round(levels, 4, 'significant')) <= 1e-9 * max(abs(levels)))
        ticks = levels;
    end
end

function rulers(ax, shown)
    % Axis lines, ticks and grid, or a bare plot (the triangle has its own).
    ax.XAxis.Visible = onOff(shown);
    ax.YAxis.Visible = onOff(shown);
    ax.Box = onOff(shown);
    ax.XGrid = onOff(shown);
    ax.YGrid = onOff(shown);
    ax.TickLabelInterpreter = 'none';
end

function [x, inside] = percentPlace(chance, held)
    % Where the percentage of a bar starts: inside a bar that is long enough
    % for it also in a narrow window, else right of the bar. It never meets
    % the line at 80 % or the tick of the held plan (NaN: none).
    room = 23;                               % percent of the axis for "84 %"
    inside = chance >= 25;
    x = chance + 1.5;
    if inside
        x = 1.5;
        if held <= x + room
            % Between the tick and the end of the bar, or right of the bar.
            inside = chance - held >= room + 2;
            x = held + 1.5;
            if ~inside
                x = chance + 1.5;
            end
        end
    end
    if ~inside && held >= chance && held <= x + room
        x = held + 1.5;
    end
end

function words = noPowerText(plan)
    % Why no chance can be given, and what to add.
    info = plan.Diagnostics;
    words = "No runs left to judge the scatter: add runs";
    if ~valueOf(valueOf(plan, 'ErrorStructure', struct()), 'Structured', false)
        return
    end
    if valueOf(info, 'WholePlotDegreesOfFreedom', NaN) < 1
        words = "Too few groups to judge" + newline + "the scatter between them: add groups";
    elseif valueOf(info, 'BlockDegreesOfFreedom', NaN) < 1
        words = "Too few blocks to judge" + newline + "the scatter between them: add blocks";
    end
end

function color = heldColor()
    color = [0.45 0.45 0.45];
end

function color = plainButton()
    color = [0.96 0.96 0.96];
end

function markButton(button, marked)
    % The button of the page or the goal in force is filled.
    T = patworks.app.internal.AppTheme;
    if marked
        set(button, 'BackgroundColor', T.Accent, 'FontColor', [1 1 1]);
    else
        set(button, 'BackgroundColor', plainButton(), 'FontColor', T.Text);
    end
end

function place(handle, row, column)
    handle.Layout.Row = row;
    handle.Layout.Column = column;
end

function put(handle, name, value)
    % Set a property only when it changes: a browser window redraws for each.
    if ~isequal(get(handle, name), value)
        set(handle, name, value);
    end
end

function state = onOff(tf)
    state = matlab.lang.OnOffSwitchState(tf);
end

function pixels = headerPixels(text)
    % Width of a column whose bold 12 px header must not be cut, with the room
    % MATLAB takes beside the text.
    pixels = ceil(textPixels(text, 12)) + 16;
end

function pixels = textPixels(text, fontSize)
    % Width of a text in Helvetica Bold, from its character widths (thousandths
    % of the font size). Not measured on screen, so it is the same everywhere.
    persistent widths
    if isempty(widths)
        widths = 611 * ones(1, 65536);
        widths(double('abcdefghijklmnopqrstuvwxyz')) = [556 611 556 611 556 333 611 611 278 278 556 278 ...
            889 611 611 611 611 389 556 333 611 556 778 556 556 500];
        widths(double('ABCDEFGHIJKLMNOPQRSTUVWXYZ')) = [722 722 722 722 667 611 778 722 278 556 722 611 ...
            833 722 778 667 778 722 667 611 722 667 944 667 667 611];
        widths(double('0123456789')) = 556;
        widths(double(' .,/')) = 278;
        widths(double('()-')) = 333;
        widths(double('%')) = 889;
    end
    pixels = fontSize * sum(widths(double(char(text)))) / 1000;
end

% --- Words -----------------------------------------------------------------------------------------

function [names, labels] = familyNames()
    % The families as design names them and as the menu shows them.
    names = ["suggested", "full-factorial", "fractional-factorial", "plackett-burman", ...
        "definitive-screening", "central-composite", "box-behnken", "latin-hypercube", "mixture", ...
        "d-optimal", "i-optimal"];
    labels = ["As suggested", "Full factorial", "Fraction of a factorial", "Plackett-Burman", ...
        "Definitive screening", "Central composite", "Box-Behnken", "Latin hypercube", ...
        "Regular mixture", "D-optimal", "I-optimal"];
end

function text = familyLabel(family)
    [names, labels] = familyNames();
    text = family;
    if family == "given"
        text = "Given runs";
    elseif ismember(family, names)
        text = labels(names == family);
    end
end

function [labels, models] = modelLabels()
    models = ["", "linear", "interactions", "purequadratic", "quadratic"];
    labels = ["As suggested", "Main effects only", "Main effects + interactions", "Main effects + squares", ...
        "Full quadratic"];
end

function labels = modelNames(kind, current)
    % The entries of the model menu. Interactions without squares mean nothing
    % for a mixture (the parts add up to 1), so they are left out there.
    [labels, models] = modelLabels();
    if kind == "mixture" && ~(nargin > 1 && current == "interactions")
        labels = labels(models ~= "interactions");
    end
end

function text = modelLabel(model)
    [labels, models] = modelLabels();
    text = labels(models == model);
end

function model = modelOf(label)
    % The model of a menu entry, "" for the suggested one.
    [labels, models] = modelLabels();
    model = models(labels == erase(string(label), " (suggested)"));
end

function text = settingName(name)
    names = ["Family", "Model", "NumRuns", "CenterPoints", "Replicates", "NumBlocks", "BlockEffects", ...
        "NumWholePlots", "Generators", "Seed", "NumStarts"];
    texts = ["Family", "Model", "Runs", "Center runs", "Repeat plan", "Blocks", "Block kind", "Groups", ...
        "Generators", "Seed", "Starts"];
    text = texts(names == name);
end

function text = settingText(name, value)
    % A design setting for the status bar: "Runs: 20".
    if name == "Family"
        value = familyLabel(value);
    elseif name == "Model" && value ~= "suggested"
        value = modelLabel(value);
    elseif name == "BlockEffects"
        kinds = ["just these", "a sample"];
        value = kinds(1 + (value == "random"));
    end
    text = settingName(name) + ": " + string(value);
end

function text = ratioNote(state)
    % What the assumed ratios on the page Plan are, "" when none is shown.
    what = strings(1, 0);
    if ~isempty(state.Hard)
        what(end+1) = "groups";
    end
    if state.Settings.NumBlocks > 1 && state.Settings.BlockEffects == "random"
        what(end+1) = "blocks";
    end
    text = "";
    if ~isempty(what)
        text = "Ratio: variance between " + strjoin(what, " or ") + " / between runs";
    end
end

function text = goalText(goal)
    texts = ["screen: which factors matter", "predict: how the response changes", ...
        "optimize: where the response is best"];
    text = texts(["screen", "predict", "optimize"] == goal);
end

function text = planLabel(plan)
    text = countText(height(plan.PhysicalRuns), "run") + ", " + ...
        familyLabel(string(valueOf(plan.Provenance, 'Family', "")));
end

function text = countText(count, noun, withOne)
    % "1 run", "17 runs"; "column" without the number 1 when WITHONE is false.
    text = count + " " + noun;
    if count ~= 1
        text = text + "s";
    elseif nargin > 2 && ~withOne
        text = noun;
    end
end

function value = effectSize(assumed)
    % The effect worth finding in the unit of the response.
    value = assumed.EffectSize;
    if assumed.EffectUnit == "scatter"
        value = assumed.EffectSize * assumed.ResidualSD;
    end
end

function text = effectText(state)
    % "2 × scatter", or the size in the unit of the response.
    text = shortNumber(state.Assumed.EffectSize);
    if state.Assumed.EffectUnit == "scatter"
        text = text + " × scatter";
    elseif responseUnit(state) ~= ""
        text = text + " " + responseUnit(state);
    end
end

function unit = responseUnit(state)
    % The unit that all responses share, else "".
    unit = "";
    units = unique(state.Responses.Units);
    if isscalar(units)
        unit = units;
    end
end

function text = unitPhrase(state)
    text = "in units of the response";
    if state.Assumed.ResidualSD == 1 && state.Assumed.EffectUnit == "scatter"
        text = "in units of the scatter";
    elseif responseUnit(state) ~= ""
        text = "in " + responseUnit(state);
    end
end

function text = termText(term)
    % A model term in plain signs: "Temperature × pH", "pH²".
    text = replace(replace(string(term), ":", " × "), "^2", "²");
end

function text = termWords(term, schema)
    % termText with words for the parts of a mixture: the model names them all
    % together by their group, which is no name that you gave.
    text = termText(term);
    group = unique(schema.MixtureGroups(schema.Types == "mixture"));
    if isscalar(group)
        text = replace(" " + text + " ", " " + group + " ", " one part ");
        text = strip(replace(text, " " + group + "² ", " blending of two parts "));
        text = regexprep(text, "^(o(?=ne part)|b(?=lending of two parts))", "${upper($1)}");
    end
end

function text = effectMeaning(term, schema)
    % What patworks.doe.designPower takes as the size of the effect of a term.
    text = repmat("the change from low to high", numel(term), 1);
    text(ismember(term, schema.Names(schema.Types == "categorical"))) = "the difference of two labels";
    text(contains(term, ":")) = "how much one factor raises or lowers the effect of the other";
    text(contains(term, "^")) = "how far the middle lies off the mean of both ends";
    group = unique(schema.MixtureGroups(schema.Types == "mixture"));
    text(ismember(term, group)) = "the change from the least to the most of one part";
    text(ismember(term, group + "^2")) = "how far a blend of two parts lies off the straight line";
end

function [found, missed] = chanceText(power, schema, effect)
    % The chances of the plot in words: what is FOUND ("" when the main
    % effects are too often missed) and what is MISSED too often, below the
    % line at 80 %. Numbers are rounded as on the bars.
    found = "";
    missed = strings(1, 0);
    isMain = ~contains(power.Term, [":", "^"]);
    main = power(isMain, :);
    others = power(~isMain, :);
    [lowest, at] = min(main.Power);
    if isempty(lowest) || isnan(lowest)
        return
    end
    who = "A main effect of " + effect;
    if all(schema.Types == "mixture")
        who = "For one part, an effect of " + effect;
    elseif max(main.Power) - lowest > 0.05
        who = who + " in " + replace(termWords(main.Term(at), schema), "One part", "one part of the mixture");
    end
    least = min(others.Power);
    hasWeak = ~isempty(least) && least < 0.8;                 % a NaN is no chance
    if lowest < 0.8
        missed = who + sprintf(" would be missed in about %d of 100 experiments.", round(100 * (1 - lowest)));
    elseif hasWeak
        found = who + sprintf(" is found in about %d of 100 experiments.", round(100 * lowest));
    else
        share = round(100 * min(power.Power));
        found = "An effect of " + effect + sprintf(" is found in about %d of 100 experiments or more.", share);
        if share >= 100
            found = "An effect of " + effect + " is found in nearly every experiment.";
        end
    end
    if hasWeak && (lowest >= 0.8 || least < lowest - 0.05)
        missed(end+1) = weakestWords(others, schema) + ...
            sprintf(" would be missed in about %d of 100.", round(100 * (1 - least)));
    end
end

function text = weakestWords(power, schema)
    % The terms with the lowest chance: all of a kind, one, or one and how
    % many more. Chances that differ by less than 0.5 % count as equal, as
    % in the info line of the plot: rounding must not choose a term.
    ties = find(power.Power < min(power.Power) + 0.005);
    text = termWords(power.Term(ties(1)), schema);
    if isscalar(ties)
        return
    end
    isProduct = contains(power.Term, ":");
    if all(isProduct(ties)) && numel(ties) == nnz(isProduct)
        text = "Each product of two factors";
    elseif ~any(isProduct(ties)) && numel(ties) == nnz(~isProduct)
        text = "Each square";
    elseif numel(ties) == 2
        text = text + " and one other term";
    else
        text = text + " and " + (numel(ties) - 1) + " other terms";
    end
end

function text = resolutionText(resolution)
    % What the resolution of a fraction means.
    text = "";
    if ~isnumeric(resolution) || ~isscalar(resolution) || isnan(resolution)
        return
    end
    if resolution <= 3
        text = "Resolution III: main effects cannot be told from two-factor interactions.";
    elseif resolution == 4
        text = "Resolution IV: main effects are clear, but some two-factor interactions cannot be told apart.";
    else
        text = "Resolution V or more: main effects and two-factor interactions can be told apart.";
    end
end

function text = withUnit(name, unit)
    text = string(name);
    if unit ~= ""
        text = text + " (" + unit + ")";
    end
end

function text = shorten(text, most)
    % At most MOST characters, the last one "…" when some were cut.
    for k = find(reshape(strlength(text) > most, 1, []))
        text(k) = extractBefore(text(k), most) + "…";
    end
end

function text = shortNumber(value, nothing)
    % Numbers for people, six digits; NOTHING for NaN.
    text = strings(size(value));
    for k = 1:numel(value)
        text(k) = sprintf("%.6g", value(k));
    end
    if nargin > 1
        text(isnan(value)) = nothing;
    end
end

function texts = numbersAsText(values)
    texts = reshape(shortNumber(values), 1, []);
end

function text = columnText(column)
    % A column of the run sheet as text.
    text = string(column);
    if isnumeric(column)
        text = shortNumber(double(column));
    end
end

function text = shortList(items)
    items = reshape(string(items), 1, []);
    text = strjoin(items(1:min(4, end)), ", ");
    if numel(items) > 4
        text = text + " and " + (numel(items) - 4) + " more";
    end
end

function items = textList(text)
    % "A, B, C" as strings.
    items = strip(reshape(split(string(text), [",", ";"]), 1, []));
    items = reshape(items(items ~= ""), 1, []);
end

function values = numberList(text)
    % "40, 60, 80" as numbers; with ";" between them a comma is a decimal mark.
    text = string(text);
    if contains(text, ";")
        items = split(replace(text, ",", "."), ";");
    else
        items = split(replace(text, ",", " "));
    end
    items = strip(reshape(items, 1, []));
    items = items(items ~= "");
    values = [];
    if ~isempty(items)
        values = str2double(items);
        if any(isnan(values))
            error('patworks:app:Value', '"%s" is not a number.', items(find(isnan(values), 1)));
        end
    end
end

function text = oneLine(text)
    text = strip(regexprep(string(text), '\s+', ' '));
end

function value = firstOf(value, values)
    % VALUE when it is one of VALUES, else the first of them ("" for none).
    if ~ismember(value, values)
        value = "";
        if ~isempty(values)
            value = values(1);
        end
    end
end

function values = orderedLike(values, order)
    values = reshape(order(ismember(order, values)), 1, []);
end

% --- Code --------------------------------------------------------------------------------------------

function lines = factorCode(name, schema)
    % The call of FactorSchema, with the arguments that are not the default.
    args = stringRow(schema.Names);
    if any(schema.Types ~= "continuous")
        args(end+1) = "Types=" + stringRow(schema.Types);
    end
    args(end+1) = "Bounds=" + matrixText(schema.Bounds);
    if ~all(cellfun(@isempty, schema.Levels))
        items = strings(1, numel(schema.Levels));
        for k = 1:numel(items)
            items(k) = "[]";
            if isstring(schema.Levels{k})
                items(k) = stringRow(schema.Levels{k});
            elseif ~isempty(schema.Levels{k})
                items(k) = matrixText(schema.Levels{k});
            end
        end
        args(end+1) = "Levels={" + strjoin(items, ", ") + "}";
    end
    if any(schema.Units ~= "")
        args(end+1) = "Units=" + stringRow(schema.Units);
    end
    if any(schema.MixtureGroups ~= "" & schema.MixtureGroups ~= "mixture")
        args(end+1) = "MixtureGroups=" + stringRow(schema.MixtureGroups);
    end
    lines = callCode(name + " = patworks.doe.FactorSchema(", args, ");");
end

function text = constraintCode(factors, conditions)
    text = "patworks.doe.linearConstraint(" + factors + ", " + stringRow(conditions) + ")";
end

function args = argumentCode(given, limit)
    % A struct of arguments as Name=value texts; LIMIT is the code of ConstraintFcn.
    names = reshape(string(fieldnames(given)), 1, []);
    args = strings(1, 0);
    for name = names
        value = given.(name);
        if name == "ConstraintFcn"
            text = limit;
        elseif isstring(value) || ischar(value)
            text = stringRow(string(value));
        elseif islogical(value)
            text = string(value);
        elseif name == "Blocks"
            % Runs of one block stand together: 1, 1, 1, 2, 2, ...
            sizes = accumarray(value(:), 1);
            text = "repelem((1:" + numel(sizes) + ").', " + matrixText(sizes) + ")";
        elseif isscalar(value)
            text = numberText(value);
        else
            text = matrixText(value);
        end
        args(end+1) = name + "=" + text; %#ok<AGROW>
    end
end

function lines = designCode(name, factors, options, limit)
    lines = strings(1, 0);
    if isfield(options, 'WholePlotVarianceRatio')
        lines(end+1) = "% assumed: variance between groups / between runs = " + ...
            numberText(options.WholePlotVarianceRatio);
    end
    if isfield(options, 'BlockVarianceRatio')
        lines(end+1) = "% assumed: variance between blocks / between runs = " + ...
            numberText(options.BlockVarianceRatio);
    end
    lines = [lines, callCode(name + " = patworks.doe.design(", ...
        [factors, argumentCode(options, limit)], ");")];
end

function lines = numbersCode(precision, power, plan, numbers, state)
    % Precision and power, with the assumed numbers written out.
    sd = numberText(state.Assumed.ResidualSD);
    effect = numberText(state.Assumed.EffectSize);
    note = "effect " + effect;
    if state.Assumed.EffectUnit == "scatter"
        note = note + " x scatter";
        if state.Assumed.ResidualSD ~= 1
            effect = effect + "*" + sd;
        end
    end
    note = note + ", scatter of one run " + sd;
    lines = [precision + " = patworks.doe.predictionError(" + plan + ", ResidualSD=" + sd + ");", ...
        power + " = patworks.doe.designPower(" + plan + ", EffectSize=" + effect + ", ResidualSD=" + sd + ...
        ");   % assumed: " + note];
    if isempty(numbers.Precision)
        lines(1) = precision + " = [];   % " + numbers.PrecisionNote;
    end
    if isempty(numbers.Power)
        lines(2) = power + " = [];   % " + numbers.PowerNote;
    end
end

function lines = recordCode(name, plan, known)
    % What the sheets say about the runs of a plan, where the plan KNOWN,
    % which the variable NAME holds so far, does not say it.
    lines = strings(1, 0);
    if isfield(plan, 'RunStates') && ~(isfield(known, 'RunStates') && isequal(known.RunStates, plan.RunStates))
        cells = """" + reshape(string(plan.RunStates), 1, []) + """;";
        cells(end) = extractBefore(cells(end), strlength(cells(end))) + "];";
        lines = wrapCode(name + ".RunStates = [", cells, "");
    elseif isfield(known, 'RunStates') && ~isfield(plan, 'RunStates')
        lines = name + " = rmfield(" + name + ", ""RunStates"");";
    end
    if isfield(plan, 'MadeRuns') && ~(isfield(known, 'MadeRuns') && isequal(known.MadeRuns, plan.MadeRuns))
        lines(end+1) = name + ".MadeRuns = " + name + ".PhysicalRuns;";
        for factor = plan.Schema.Names
            planned = plan.PhysicalRuns.(factor);
            made = plan.MadeRuns.(factor);
            for row = find(made ~= planned).'
                if isnumeric(made)
                    value = numberText(double(made(row)));
                else
                    value = stringRow(made(row));
                end
                lines(end+1) = name + ".MadeRuns.(""" + factor + """)(" + row + ") = " + value + ";"; %#ok<AGROW>
            end
        end
    elseif isfield(known, 'MadeRuns') && ~isfield(plan, 'MadeRuns')
        lines(end+1) = name + " = rmfield(" + name + ", ""MadeRuns"");";
    end
end

function lines = resultCode(state)
    % The results: read from the file they came from, else written out in the
    % standard order of the plan.
    responses = state.Responses;
    if responses.File ~= ""
        lines = callCode("results = patworks.doe.joinResults(", ["plan", stringRow(responses.File), ...
            "ResponseNames=" + stringRow(responses.Names)], ");");
        return
    end
    pieces = "plan.RunIDs,";
    count = size(responses.Values, 1);
    for k = 1:size(responses.Values, 2)
        column = strings(1, count);
        for row = 1:count
            column(row) = numberText(responses.Values(row, k));
        end
        column = column + ";";
        column(1) = "[" + column(1);
        column(end) = extractBefore(column(end), strlength(column(end))) + "],";
        pieces = [pieces, column]; %#ok<AGROW>
    end
    pieces(end+1) = "VariableNames=" + stringRow(["RunID", responses.Names]);
    lines = wrapCode("results = table(", pieces, ");");
end

function lines = callCode(first, args, last)
    args(1:end-1) = args(1:end-1) + ",";
    lines = wrapCode(first, args, last);
end

function lines = wrapCode(first, pieces, last)
    % FIRST, the pieces with blanks between them, and LAST, broken between
    % pieces into lines of about 100 characters.
    lines = first + pieces(1);
    for piece = pieces(2:end)
        if strlength(lines(end)) + strlength(piece) > 98
            lines(end) = lines(end) + " ...";
            lines(end+1) = "    " + piece; %#ok<AGROW>
        else
            lines(end) = lines(end) + " " + piece;
        end
    end
    lines(end) = lines(end) + last;
end

function text = stringRow(values)
    % ["a" "b"], or "a" for one.
    values = """" + replace(reshape(string(values), 1, []), """", """""") + """";
    text = strjoin(values, " ");
    if numel(values) ~= 1
        text = "[" + text + "]";
    end
end

function text = matrixText(values)
    rows = strings(size(values, 1), 1);
    for k = 1:numel(rows)
        row = strings(1, size(values, 2));
        for j = 1:numel(row)
            row(j) = numberText(values(k, j));
        end
        rows(k) = strjoin(row, " ");
    end
    text = "[" + strjoin(rows, "; ") + "]";
end

function text = numberText(value)
    % The shortest of two formats that gives the number back exactly.
    text = string(sprintf('%.15g', value));
    if ~isnan(value) && str2double(text) ~= value
        text = string(sprintf('%.17g', value));
    end
end
