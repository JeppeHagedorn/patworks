classdef ResponseSurface < patworks.app.internal.AppWindow
    %ResponseSurface - App window: analyse an experiment, choose and confirm a setting
    %   APP = patworks.app.ResponseSurface(PLAN, RESULTS) fits the results of
    %   an experiment planned with patworks.doe.design and shows where your
    %   goals are met, what drives each response, how well the model
    %   describes the runs, and the best setting it finds. PLAN is the
    %   struct of design, RESULTS the table of patworks.doe.joinResults or a
    %   numeric matrix with one row per run in standard order and one column
    %   per response. NaN marks a result that is not there yet: that run is
    %   left out for that response only.
    %
    %   APP = patworks.app.ResponseSurface(SCHEMA, RUNS, Y) takes an
    %   experiment that was not planned here: a patworks.doe.FactorSchema, a
    %   table with one column per factor and the results.
    %
    %   APP = patworks.app.ResponseSurface() opens a simulated example.
    %
    %   The window has four pages (the buttons at the top left, or the keys
    %   1 to 4):
    %       Goals   - set a goal and limits for each response; the map shows
    %                 where they are met, the table the best setting
    %       Model   - which terms the model of a response has, the analysis
    %                 of variance and the residuals
    %       Confirm - make a few new runs at the setting, compare them with
    %                 what the model predicts, and add them to the data
    %       Next runs - which runs to make next, as patworks.doe.suggestRuns
    %                 proposes them, a table for their results, and advice on
    %                 when to stop. Nothing is computed before you ask
    %
    %   Options:
    %       ResponseNames - names of the responses; with a table the columns
    %                       to use (default [], all result columns)
    %       ResponseUnits - one unit per response (default [], none)
    %       Goals         - one per response: "none", "maximize", "minimize",
    %                       "target" or "limit" (default [], no goals yet)
    %       Limits        - one row [low high] per response, -Inf or Inf where
    %                       there is no limit (default [], no limits)
    %       Targets       - one value per response, for the goal "target"
    %                       (default [])
    %       Importance    - positive weight per response (default [], equal)
    %       Model         - "linear", "interactions", "purequadratic" or
    %                       "quadratic" for all responses (default "", the
    %                       model of the plan, or the largest one that leaves a
    %                       run to judge the scatter)
    %       WholePlots    - one label per run: runs done in groups because a
    %                       factor was hard to change (default [], as planned)
    %       Blocks        - one block label per run (default [], as planned)
    %       BlockEffects  - "fixed" or "random" (default "", as planned, and
    %                       "fixed" without a plan)
    %       ConstraintFcn - @(runs) one logical value per row: the settings
    %                       that can be run, in place of the condition of the
    %                       plan (default [], that of the plan)
    %       VariableName, RunsName, ResultsName - names of your variables in the
    %                       generated code (default "", as passed)
    %       Title         - window title (default "Response surface")
    %       Restore       - the Restore field of result(APP): open the window as
    %                       it was (default [])
    %       Position      - [left bottom width height] in pixels (default [])
    %       Visible       - "on" (default) or "off"
    %
    %   Methods:
    %       showPage(APP, NAME)       - "goals", "model", "confirm" or "next"
    %                                   (1, 2, 3, 4)
    %       selectResponse(APP, NAME) - the response that is shown (up, down)
    %       setGoal(APP, NAME, Goal=, Limits=, Target=, Importance=)
    %       setRequire(APP, WHAT)     - keep the "prediction" or the
    %                                   "interval" (the range of a new run)
    %                                   inside the limits
    %       setMap(APP, FACTORS)      - the factors of the map
    %       setSlice(APP, NAME, VALUE) - the value of another factor
    %       colorBy(APP, NAME)        - colour the map by a response, or by the
    %                                   "chance" that a new run meets every limit
    %       showBest(APP)             - the map through the best setting (B)
    %       useSetting(APP, SETTING)  - a setting of your own; without SETTING
    %                                   the point you clicked on the map
    %       setModel(APP, NAME, MODEL), setTerm(APP, NAME, TERM, TF)
    %       setGrouped(APP, TF)       - account for groups of runs
    %       startConfirmation(APP, M), setConfirmation(APP, VALUES)
    %       saveConfirmationSheet(APP, FILE), readConfirmation(APP, FILE)
    %       addConfirmation(APP)      - make these runs part of the data
    %       suggestRuns(APP, N)       - ask for the next N runs (R); cancelSearch
    %                                   stops it
    %       setWorthRun(APP, GAIN)    - the smallest gain that is worth a run,
    %                                   for the advice on when to stop
    %       selectRun(APP, K), setNextRun(APP, K, SETTING)
    %       setNextResults(APP, VALUES, States=S)
    %       saveNextSheet(APP, FILE), readNextResults(APP, FILE) - their run
    %                                   sheet, also later for results that
    %                                   are still missing
    %       addRuns(APP)              - make the suggested runs part of the data
    %       dropRuns(APP)             - forget the suggested runs
    %       confirmBest(APP)          - take the setting recommended there to
    %                                   Confirm
    %       result(APP), generateCode(APP), commit(APP), undo, redo, close
    %       patworks.app.ResponseSurface.pick(...) - open, wait, return result
    %
    %   Notes:
    %       Each response has its own model, because its terms and its missing
    %       runs can differ. Every number comes from a public function of
    %       patworks.doe called with the values on screen; "Copy as code" gives
    %       the script that reproduces result(APP).
    %
    %       "Range of a new run" is the 95 % prediction interval of one run,
    %       for each response by itself. A setting where every limit is met is
    %       a statement about the fitted model: at the edge of that area about
    %       every second run misses the limit. Keep the range inside, or colour
    %       the map by the chance, to see how safe a setting is, and confirm it
    %       with new runs. Guide: docs/APPS.md.
    %
    %       With fewer than five factors the map goes through the best setting
    %       when the window opens, and follows it when you change a goal, a
    %       limit or a model. Region in result(APP) and the script use that slice.
    %       After setSlice the map stays where you put it, and showBest brings
    %       it back. With five factors or more it stays until you move it.
    %
    %       Of a plan with rounds (patworks.doe.addRuns, joinResults) the window
    %       takes the settings that were really used, and no result of a run
    %       that failed, was withdrawn or skipped. A run that was made outside
    %       the range of a factor is left out of the models, which are made for
    %       the range studied.
    %
    %       Next runs uses a smooth model of its own
    %       (patworks.doe.GaussianProcessModel), so its best setting can differ
    %       from that of Goals. Confirmation runs planned with confirmBest are
    %       compared with this smooth model.
    %
    %   Example:
    %       app = patworks.app.ResponseSurface(Visible="off");
    %       setGoal(app, "Impurity", Limits=[-Inf 1.2]);
    %       setRequire(app, "interval");
    %       r = result(app);
    %       disp(r.Best.Setting)
    %       disp(r.Goals)
    %       close(app)
    %
    %   See also patworks.doe.design, patworks.doe.joinResults,
    %       patworks.doe.fitResponseSurface, patworks.doe.findBestSetting,
    %       patworks.doe.goalRegion, patworks.doe.confirmRuns,
    %       patworks.doe.suggestRuns, patworks.doe.addRuns

    properties (Dependent, SetAccess = private)
        Goals         % Table Response, Goal, Low, High, Target, Importance
        Require       % "prediction" or "interval": what stays inside the limits
        MapFactors    % Factors of the map
        Slice         % Struct: values of the other factors
        Setting       % The setting in force (table with one row)
        ColorBy       % Name of the response that colours the map, or "chance"
        Grouped       % Groups of runs are accounted for
    end

    properties (SetAccess = private)
        ResponseNames (1,:) string = strings(1, 0)   % Names of the responses
        Page (1,1) string = "goals"                  % Page shown: "goals", "model", "confirm" or "next"
        Response (1,1) double = 1                    % Number of the response shown
        ResidualView (1,1) string = "order"          % Second residual plot: "order" or "normal"
        SelectedRun (1,1) double = 1                 % Suggested run that is explained, by its row
        IsRunning (1,1) logical = false              % The next runs are being computed
    end

    properties (Constant)
        Confidence = 0.95        % Level of every range in the window
        NumSimulations = 2000    % Simulated runs per point of the chance map
        MaxTerms = 14            % Terms shown in the plot of what drives a response
        SearchLater = 5          % From this many factors the plots are drawn before the search
        MaxCurves = 8            % Factors with a curve on the page Next runs
    end

    properties (SetAccess = private, Hidden)
        Axes = struct()          % Map, Effects, Fit, Residuals, Order, Confirm
        Views = struct()         % ScatterViews: Fit, Residuals, Order
        Headers = struct()       % TileHeaders: Map, Effects, Confirm
        Graphics = struct()      % Lines, surface and legends of the own plots
        Proposal = []            % Setting of the point clicked on the map
        Counters = struct('Fits', 0, 'Regions', 0, 'Shares', 0, 'Searches', 0, 'Chances', 0, ...
            'Suggestions', 0, 'SmoothFits', 0)
    end

    properties (Hidden)
        ProgressFcn = []         % FCN(APP, INFO) after each step of suggestRuns (tests)
    end

    properties (Access = private)
        % Of the experiment, whatever runs it has:
        Schema = []                     % The factors
        Units = strings(1, 0)           % Unit of each response, "" without
        Constraint = []                 % The settings that can be run: [] or a function handle
        PlanModel (1,1) string = ""     % Model type of the plan, "" without
        PlanTerms = []                  % Exponent rows of the model of the plan, [] without
        % Its runs and results as they were at opening. Read them with dataOf.
        Given = struct()
        Base = []                       % Plan and results of Given as patworks.doe takes them, see recordOf
        NamedTerms = struct()           % Terms of each model type
        StartModels = {}                % The models the window opened with
        OpeningNotes = strings(1, 0)    % What had to be changed at opening
        GroupNote (1,1) string = ""     % Why the groups are not accounted for
        ModelNotes = strings(1, 0)      % Per response: why another model was taken
        CentreSetting = []              % The middle of the region
        Data                            % containers.Map: rounds key -> Given with these rounds
        Fits                            % containers.Map: model key -> fit and analysis
        Bests                           % containers.Map: goals key -> findBestSetting
        Shares                          % containers.Map: limits key -> RegionShare, NumRegionPoints
        Chances                         % containers.Map: slice key -> designSpaceMC and mask
        Suggestions                     % containers.Map: what was asked -> suggestRuns
        Smooths                         % containers.Map: rounds and responses -> GaussianProcessModel
        CancelRequested (1,1) logical = false
        ColorChoice (1,1) string = ""   % What the user asked for, see ColorBy
        Highlighted (1,1) double = 0    % Row of the experiment marked in the plots
        ProposalView = []               % Axes and slice of the map when it was clicked
        MapGesture = struct('Point', [], 'Pixel', [], 'UpFcn', [])   % A press on the map, until its release
        StampCache (1,1) string = ""
        DataStampCache (1,1) string = ""
        ConditionStampCache (1,1) string = ""
        View = struct()                 % What the state gives, see apply
        HasOpened (1,1) logical = false % The first frame was shown
        UI = struct()
        Side = struct('Handle', {}, 'Height', {}, 'Shown', {})
        Drawn = struct()                % What each tile shows now
    end

    methods
        function obj = ResponseSurface(plan, results, y, options)
            arguments
                plan = []
                results = []
                y = []
                options.ResponseNames {mustBeText} = strings(1, 0)
                options.ResponseUnits {mustBeText} = strings(1, 0)
                options.Goals {mustBeText} = strings(1, 0)
                options.Limits {mustBeNumeric, mustBeReal} = []
                options.Targets {mustBeNumeric, mustBeReal} = []
                options.Importance {mustBeNumeric, mustBeReal} = []
                options.Model {mustBeTextScalar, mustBeMember(options.Model, ...
                    ["" "linear" "interactions" "purequadratic" "quadratic"])} = ""
                options.WholePlots = []
                options.Blocks = []
                options.BlockEffects {mustBeTextScalar, mustBeMember(options.BlockEffects, ...
                    ["" "fixed" "random"])} = ""
                options.ConstraintFcn = []
                options.VariableName {mustBeTextScalar} = ""
                options.RunsName {mustBeTextScalar} = ""
                options.ResultsName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Response surface"
                options.Restore {patworks.app.internal.AppWindow.mustBeRestore} = []
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            passed = strings(1, 3);
            for k = 1:min(nargin, 3)
                try
                    passed(k) = string(inputname(k));
                catch
                    % An expression: the default name is used.
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            for cache = ["Data" "Fits" "Bests" "Shares" "Chances" "Suggestions" "Smooths"]
                obj.(cache) = containers.Map('KeyType', 'char', 'ValueType', 'any');
            end
            part = tic;
            options = obj.readInputs(plan, results, y, options, passed);
            obj.openingPhase("read input", part);
            part = tic;
            candidate = obj.startState(options);
            obj.openingPhase("first state", part);
            part = tic;
            if ~obj.useRestore(options.Restore)
                obj.apply(candidate);
                if obj.View.Source == "best" && obj.awayText(obj.View.Setting, candidate) ~= ""
                    % The map goes through the best setting (what is computed is kept).
                    candidate.Slice = obj.sliceThrough(candidate.Axes, obj.View.Setting);
                    obj.apply(candidate);
                end
                obj.State = candidate;
            end
            obj.openingPhase("compute", part);

            part = tic;
            obj.buildWindow(string(options.Title), PrimaryText="Use model", HelpTopic="APPS", ...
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
            if isvalid(obj)
                obj.HasOpened = true;
                if obj.View.IsSearching
                    obj.finishSearch();
                    drawnow
                end
            end
        end

        % ---- properties ----------------------------------------------------

        function value = get.Goals(obj)
            state = obj.State;
            value = table(obj.ResponseNames.', state.Goals.', state.Limits(:, 1), state.Limits(:, 2), ...
                state.Targets.', state.Importance.', ...
                VariableNames=["Response" "Goal" "Low" "High" "Target" "Importance"]);
        end

        function value = get.Require(obj)
            value = obj.State.Require;
        end

        function value = get.MapFactors(obj)
            value = obj.State.Axes;
        end

        function value = get.Slice(obj)
            value = obj.State.Slice;
        end

        function value = get.Setting(obj)
            obj.finishSearch();
            value = obj.View.Setting;
        end

        function value = get.ColorBy(obj)
            value = obj.ColorChoice;
            if value == "chance" && obj.chanceReason() ~= ""
                value = obj.ResponseNames(obj.Response);
            end
        end

        function value = get.Grouped(obj)
            value = obj.State.Grouped;
        end

        % ---- view ----------------------------------------------------------

        function showPage(obj, name)
            %showPage - Show the page "goals", "model", "confirm" or "next" (keys 1 to 4)
            arguments
                obj (1,1) patworks.app.ResponseSurface
                name {mustBeTextScalar, mustBeMember(name, ["goals" "model" "confirm" "next"])}
            end
            obj.requireWindow();
            if string(name) == obj.Page
                return
            end
            obj.Page = string(name);
            obj.refreshView("Page: " + pageTitle(obj.Page), 0, obj.EditBudgetMs);
        end

        function selectResponse(obj, response)
            %selectResponse - Show another response, by name or number (up and down keys)
            %   The goal controls, the plots and the Model page are for this
            %   response, and the map takes its colour (unless it shows the
            %   chance).
            arguments
                obj (1,1) patworks.app.ResponseSurface
                response
            end
            obj.requireWindow();
            r = obj.responseIndex(response);
            if r == obj.Response && (obj.ColorChoice == "chance" || obj.ColorChoice == obj.ResponseNames(r))
                return
            end
            obj.Response = r;
            if obj.ColorChoice ~= "chance"
                obj.ColorChoice = obj.ResponseNames(r);
            end
            obj.refreshView("Response: " + obj.ResponseNames(r), 0, obj.SelectBudgetMs);
        end

        function colorBy(obj, name)
            %colorBy - Colour the map by a response, or by the "chance"
            %   colorBy(APP, NAME) colours the map by the prediction of
            %   response NAME. colorBy(APP, "chance") shows the chance that a
            %   new run meets every limit (patworks.doe.designSpaceMC). It
            %   needs limits, a map of two factors, and runs that were not
            %   made in groups.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                name {mustBeTextScalar}
            end
            obj.requireWindow();
            name = string(name);
            if name == "chance"
                reason = obj.chanceReason();
                if reason ~= ""
                    error('patworks:app:NotAvailable', '%s', reason);
                end
            else
                name = obj.ResponseNames(obj.responseIndex(name));
            end
            if name == obj.ColorChoice
                return
            end
            stopwatch = tic;
            if name == "chance" && obj.Page == "goals"
                obj.chanceNow();             % kept: the map takes it from there
            end
            compute = toc(stopwatch);
            obj.ColorChoice = name;
            obj.refreshView("Map coloured by " + name, compute, obj.EditBudgetMs);
        end

        function setResidualView(obj, name)
            %setResidualView - The second residual plot: "order" or "normal"
            arguments
                obj (1,1) patworks.app.ResponseSurface
                name {mustBeTextScalar, mustBeMember(name, ["order" "normal"])}
            end
            obj.requireWindow();
            if string(name) == obj.ResidualView
                return
            end
            obj.ResidualView = string(name);
            obj.refreshView("Residuals: " + obj.ResidualView, 0, obj.SelectBudgetMs);
        end

        function highlightRun(obj, row)
            %highlightRun - Mark one run in the plots and name it (0 clears)
            %   ROW is the row of the experiment in standard order.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                row (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            obj.requireWindow();
            D = obj.dataOf(obj.State);
            if row > height(D.Runs)
                error('patworks:app:PointIndex', 'The experiment has runs 1 to %d.', height(D.Runs));
            end
            obj.Highlighted = row;
            text = "No run marked";
            if row > 0
                text = D.RunIDs(row) + ": " + obj.settingText(D.Runs(row, :));
            end
            obj.refreshView(text, 0, obj.SelectBudgetMs);
        end

        function resetView(obj)
            %resetView - Show every plot in full again
            arguments
                obj (1,1) patworks.app.ResponseSurface
            end
            obj.requireWindow();
            if ~obj.hasWindow()
                return
            end
            for name = ["MapLimits" "Effects" "Curves" "Progress"]
                obj.Drawn.(name) = "";
            end
            for name = string(fieldnames(obj.Views)).'
                obj.Views.(name).resetView();
            end
            obj.refreshView("View reset", 0, obj.SelectBudgetMs);
        end

        % ---- goals (undo) ----------------------------------------------------

        function setGoal(obj, response, options)
            %setGoal - The goal, limits, target and importance of one response
            %   setGoal(APP, NAME, Goal=G) sets the goal of response NAME (or
            %   its number): "maximize", "minimize", "target", "limit" (only
            %   keep the limits) or "none".
            %
            %   setGoal(APP, NAME, Limits=[LOW HIGH]) sets its limits, -Inf or
            %   Inf where there is none. A response without a goal gets the
            %   goal "limit" with its first limit, and "none" when its last
            %   limit goes.
            %
            %   Options:
            %       Goal       - see above (default "", as it is)
            %       Limits     - [low high] (default [], as they are)
            %       Target     - the value to come close to; the goal becomes
            %                    "target" (default NaN, as it is)
            %       Importance - positive weight against the other goals
            %                    (default NaN, as it is)
            %
            %   A map that goes through the best setting moves to the new one
            %   (see the notes of the class).
            arguments
                obj (1,1) patworks.app.ResponseSurface
                response
                options.Goal {mustBeTextScalar, mustBeMember(options.Goal, ...
                    ["" "none" "maximize" "minimize" "target" "limit"])} = ""
                options.Limits {mustBeNumeric, mustBeReal} = []
                options.Target (1,1) {mustBeNumeric, mustBeReal} = NaN
                options.Importance (1,1) {mustBeNumeric, mustBeReal} = NaN
            end
            obj.requireWindow();
            r = obj.responseIndex(response);
            name = obj.ResponseNames(r);
            state = obj.State;
            goal = string(options.Goal);
            if goal ~= ""
                state.Goals(r) = goal;
                if goal == "none"
                    state.Limits(r, :) = [-Inf Inf];
                end
            end
            if ~isempty(options.Limits)
                state.Limits(r, :) = checkedLimits(options.Limits, name);
            end
            limited = any(isfinite(state.Limits(r, :)));
            if ~isnan(options.Target)
                state.Targets(r) = double(options.Target);
                if goal == ""
                    state.Goals(r) = "target";
                end
            end
            if limited && state.Goals(r) == "none"
                state.Goals(r) = "limit";
            elseif ~limited && state.Goals(r) == "limit"
                if goal == "limit"
                    error('patworks:app:OptionValue', ...
                        'Type a limit for %s first (at least or at most).', name);
                end
                state.Goals(r) = "none";
            end
            if state.Goals(r) == "target"
                if isnan(state.Targets(r))
                    state.Targets(r) = obj.defaultTarget(r, state.Limits(r, :));
                end
                if ~(state.Targets(r) > state.Limits(r, 1) && state.Targets(r) < state.Limits(r, 2))
                    error('patworks:app:OptionValue', ...
                        'The target of %s must lie between its limits.', name);
                end
            else
                state.Targets(r) = NaN;
            end
            if ~isnan(options.Importance)
                if ~(options.Importance > 0 && isfinite(options.Importance))
                    error('patworks:app:OptionValue', 'Importance must be a positive number.');
                end
                state.Importance(r) = double(options.Importance);
            end
            [state, compute] = obj.followBest(state);
            obj.edit("Goal of " + name + ": " + obj.goalText(state, r), state, compute);
        end

        function setRequire(obj, what)
            %setRequire - What has to stay inside the limits
            %   setRequire(APP, "prediction") asks that the prediction keeps
            %   the limits; about every second run at a limit then misses it.
            %   setRequire(APP, "interval") asks it of the whole range of a
            %   new run, for each response by itself. It needs runs that are
            %   left to judge the scatter.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                what {mustBeTextScalar, mustBeMember(what, ["prediction" "interval"])}
            end
            obj.requireWindow();
            state = obj.State;
            state.Require = string(what);
            if state.Require == "interval" && ~obj.hasRanges(obj.View, state)
                error('patworks:app:NotAvailable', ...
                    ['No runs are left to judge the scatter, so there is no range of a new run ' ...
                    'to keep inside.']);
            end
            text = "The prediction has to keep the limits";
            if state.Require == "interval"
                text = "The range of a new run has to keep the limits";
            end
            [state, compute] = obj.followBest(state);
            obj.edit(text, state, compute);
        end

        function setMap(obj, factors)
            %setMap - The factors of the map
            %   setMap(APP, FACTORS) takes one or two numeric factors, or
            %   three parts of one mixture for a triangle. The other factors
            %   get sliders, which start at the setting in force.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                factors {mustBeText}
            end
            obj.requireWindow();
            factors = reshape(string(factors), 1, []);
            schema = obj.Schema;
            if all(schema.Types == "categorical")
                if ~isscalar(factors) || ~ismember(factors, schema.Names)
                    error('patworks:app:OptionValue', 'Name one of the factors: %s.', ...
                        strjoin(schema.Names, ", "));
                end
            else
                % Only the names: the values of the other factors follow from them.
                patworks.doe.goalRegion(obj.View.Models, Factors=factors, GridSize=5, ...
                    IncludeRegionShare=false);
            end
            state = obj.State;
            state.Axes = factors;
            state.Slice = obj.sliceThrough(factors, obj.View.Setting);
            obj.edit("Map of " + strjoin(factors, " and "), state);
        end

        function setSlice(obj, name, value)
            %setSlice - The value of a factor that is not on the map
            %   setSlice(APP, NAME, VALUE) moves the map to VALUE of factor
            %   NAME: a number, or a label of a category.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                name {mustBeTextScalar}
                value
            end
            obj.requireWindow();
            name = string(name);
            state = obj.State;
            state.Slice = obj.slicedAt(state, name, value);
            obj.edit("Map at " + obj.valueText(name, state.Slice.(name)), state);
        end

        function showBest(obj)
            %showBest - Use the best setting and move the map through it (B)
            arguments
                obj (1,1) patworks.app.ResponseSurface
            end
            obj.requireWindow();
            obj.finishSearch();
            best = obj.View.Best;
            if isempty(best)
                error('patworks:app:NotAvailable', 'Set a goal or a limit first: there is no best setting yet.');
            end
            state = obj.State;
            state.Setting = "best";
            state.Slice = obj.sliceThrough(state.Axes, best.Setting);
            obj.edit("Best setting: " + obj.settingText(best.Setting), state);
        end

        function useSetting(obj, setting)
            %useSetting - Take a setting of your own instead of the best one
            %   useSetting(APP, SETTING) takes a table with one row or a
            %   struct with one value per factor. useSetting(APP) takes the
            %   point clicked on the map. showBest goes back to the best
            %   setting.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                setting = []
            end
            obj.requireWindow();
            if isempty(setting)
                setting = obj.Proposal;
                if isempty(setting)
                    error('patworks:app:NotAvailable', 'Click a point on the map first.');
                end
            end
            setting = obj.checkedSetting(setting);
            state = obj.State;
            state.Setting = setting;
            state.Slice = obj.sliceThrough(state.Axes, setting);
            obj.edit("Your setting: " + obj.settingText(setting), state);
        end

        % ---- models (undo) ---------------------------------------------------

        function setModel(obj, response, name)
            %setModel - The type of model of one response
            %   setModel(APP, RESPONSE, NAME) takes "linear", "interactions"
            %   (products of two factors), "purequadratic" (squares) or
            %   "quadratic" (both). For a mixture "linear" and "quadratic".
            arguments
                obj (1,1) patworks.app.ResponseSurface
                response
                name {mustBeTextScalar, mustBeMember(name, ...
                    ["linear" "interactions" "purequadratic" "quadratic"])}
            end
            obj.requireWindow();
            r = obj.responseIndex(response);
            name = string(name);
            if ~ismember(name, obj.modelTypes())
                error('patworks:app:NotAvailable', ...
                    'With a mixture the model is linear or quadratic: products alone depend on the part left out.');
            end
            state = obj.State;
            state.Models{r} = name;
            [state, compute] = obj.followBest(state);
            obj.edit("Model of " + obj.ResponseNames(r) + ": " + lower(modelTitle(name)), state, compute);
        end

        function setTerm(obj, response, term, kept)
            %setTerm - Keep a term in the model of one response, or leave it out
            %   setTerm(APP, RESPONSE, TERM, false) leaves TERM out, such as
            %   "Temperature:pH" or "Time^2"; true takes it back. The labels
            %   of a category go together. A term is refused while a larger
            %   one that contains it is kept (patworks:app:TermHierarchy):
            %   leave that out first.
            %
            %   Terms chosen after seeing the data can have p-values that are too
            %   small and ranges that are too narrow; the window says so.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                response
                term {mustBeTextScalar}
                kept (1,1) logical
            end
            obj.requireWindow();
            r = obj.responseIndex(response);
            if any(obj.Schema.Types == "mixture")
                error('patworks:app:NotAvailable', ...
                    'With a mixture the terms belong together: choose the linear or the quadratic model.');
            end
            list = obj.termList(obj.State.Models{r});
            unit = list.Unit(find(list.Names == string(term), 1));
            if isempty(unit)
                unit = find(list.UnitNames == string(term), 1);
            end
            if isempty(unit)
                error('patworks:app:OptionValue', '%s is not a term here. The terms are: %s.', ...
                    string(term), strjoin(list.UnitNames(2:end), ", "));
            end
            name = list.UnitNames(unit);
            signature = list.Signature;
            if ~any(signature(unit, :))
                error('patworks:app:NotAvailable', 'The intercept always stays in the model.');
            end
            rows = list.Unit == unit;
            inModel = false(numel(list.UnitNames), 1);
            inModel(list.Unit(list.Kept)) = true;
            if kept == inModel(unit)
                return
            end
            if kept
                parts = all(signature <= signature(unit, :), 2) & any(signature, 2);
                parts(unit) = false;
                missing = find(parts & ~inModel, 1);
                if ~isempty(missing)
                    error('patworks:app:TermHierarchy', 'Keep %s first.', list.UnitNames(missing));
                end
            else
                larger = all(signature >= signature(unit, :), 2);
                larger(unit) = false;
                blocking = find(larger & inModel, 1);
                if ~isempty(blocking)
                    error('patworks:app:TermHierarchy', 'Leave out %s first.', list.UnitNames(blocking));
                end
            end
            list.Kept(rows) = kept;
            state = obj.State;
            state.Models{r} = obj.namedModel(list.Terms(list.Kept, :));
            action = "left out of";
            if kept
                action = "back in";
            end
            [state, compute] = obj.followBest(state);
            obj.edit(name + " " + action + " the model of " + obj.ResponseNames(r), state, compute);
        end

        function setGrouped(obj, grouped)
            %setGrouped - Account for groups of runs (whole plots, blocks) or not
            arguments
                obj (1,1) patworks.app.ResponseSurface
                grouped (1,1) logical
            end
            obj.requireWindow();
            if grouped && ~hasGroups(obj.dataOf(obj.State))
                error('patworks:app:NotAvailable', 'The runs of this experiment are not in groups.');
            end
            state = obj.State;
            state.Grouped = grouped;
            text = "Ranges assume independent runs";
            if grouped
                text = "Groups of runs accounted for";
            end
            [state, compute] = obj.followBest(state);
            obj.edit(text, state, compute);
        end

        % ---- confirmation ----------------------------------------------------

        function startConfirmation(obj, numRuns)
            %startConfirmation - Plan new runs at the setting in force
            %   startConfirmation(APP, M) makes room for M new runs
            %   (default 3) at the setting in force. Fill in their results in
            %   the table, with setConfirmation or from a file
            %   (readConfirmation). Earlier values are dropped.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                numRuns (1,1) double {mustBeInteger, mustBePositive, ...
                    mustBeLessThanOrEqual(numRuns, 99)} = 3
            end
            obj.requireWindow();
            obj.finishSearch();
            state = obj.State;
            state.Confirm = obj.confirmAt(state, obj.View.Setting, NaN(numRuns, numel(obj.ResponseNames)));
            obj.Page = "confirm";
            obj.edit(numRuns + " confirmation runs at " + obj.settingText(obj.View.Setting), state);
        end

        function setConfirmation(obj, values)
            %setConfirmation - The results of the new runs
            %   setConfirmation(APP, VALUES) takes one row per new run and one
            %   column per response, NaN where there is no result.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                values {mustBeNumeric, mustBeReal, mustBeNonempty}
            end
            obj.requireWindow();
            if size(values, 2) ~= numel(obj.ResponseNames) || ~ismatrix(values) || any(isinf(values), 'all')
                error('patworks:app:ResponseValues', ...
                    'Give one column per response (%d) and one row per new run, with NaN where a result is missing.', ...
                    numel(obj.ResponseNames));
            end
            obj.finishSearch();
            state = obj.State;
            setting = obj.View.Setting;
            if ~isempty(state.Confirm)
                setting = state.Confirm.Setting;
            end
            state.Confirm = obj.confirmAt(state, setting, double(values));
            obj.edit("Results of " + size(values, 1) + " confirmation runs", state);
        end

        function saveConfirmationSheet(obj, file, options)
            %saveConfirmationSheet - Write a sheet for the new runs (CSV)
            %   saveConfirmationSheet(APP, FILE) writes one row per
            %   confirmation run with its RunID (CONF-01, ...), the setting
            %   and an empty column per response. A file that exists is not
            %   replaced unless Overwrite=true (default false).
            arguments
                obj (1,1) patworks.app.ResponseSurface
                file {mustBeTextScalar}
                options.Overwrite (1,1) logical = false
            end
            obj.requireWindow();
            confirm = obj.State.Confirm;
            if isempty(confirm)
                error('patworks:app:NotAvailable', 'Plan the confirmation runs first (startConfirmation).');
            end
            file = string(file);
            if isfile(file) && ~options.Overwrite
                error('patworks:app:FileExists', '%s exists already; choose another name.', file);
            end
            sheet = obj.confirmationRuns(confirm.Setting, size(confirm.Values, 1));
            values = strings(size(confirm.Values));
            known = ~isnan(confirm.Values);
            if any(known, 'all')
                values(known) = compose("%.15g", confirm.Values(known));
            end
            sheet = [table(sheet.RunIDs, VariableNames="RunID"), sheet.PhysicalRuns, ...
                array2table(values, VariableNames=obj.ResponseNames)];
            writetable(sheet, file, FileType="text", Delimiter=",");
            obj.setStatus("Sheet saved: " + file);
        end

        function readConfirmation(obj, file)
            %readConfirmation - Read the results of the new runs back
            %   readConfirmation(APP, FILE) reads a filled confirmation sheet
            %   (patworks.doe.joinResults: runs in any order, decimal comma or
            %   point). The comparison is made at the planned setting, and
            %   the window says so when the sheet names another. For
            %   addConfirmation the setting in the sheet counts.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                file {mustBeTextScalar}
            end
            obj.requireWindow();
            obj.finishSearch();
            setting = obj.View.Setting;
            numRuns = 1;
            if ~isempty(obj.State.Confirm)
                setting = obj.State.Confirm.Setting;
                numRuns = size(obj.State.Confirm.Values, 1);
            end
            state = warning('off', 'patworks:doe:SettingsDiffer');
            restore = onCleanup(@() warning(state)); %#ok<NASGU>
            [measured, info, record] = patworks.doe.joinResults(obj.confirmationRuns(setting, 99), ...
                string(file), ResponseNames=obj.ResponseNames);
            values = measured{:, 2:end};
            states = unusedStates(record.RunStates);
            last = max([numRuns; find(any(~isnan(values), 2) | states ~= "")]);
            candidate = obj.State;
            candidate.Confirm = obj.confirmAt(candidate, setting, values(1:last, :));
            candidate.Confirm.SettingsDiffer = ~isempty(info.ChangedSettings);
            candidate.Confirm.Made = record.MadeRuns(1:last, :);
            candidate.Confirm.States = states(1:last);
            obj.Page = "confirm";
            obj.edit("Read " + nnz(any(~isnan(values), 2)) + " confirmation runs", candidate);
            if ~isempty(info.ChangedSettings)
                obj.setStatus("The sheet names another setting than the one planned here; the comparison is " + ...
                    "made at the planned one.", "error");
            end
        end

        function addConfirmation(obj, options)
            %addConfirmation - Make the confirmation runs part of the data
            %   addConfirmation(APP) adds the runs with a result to the
            %   experiment, at the settings that were really used. All pages
            %   then use them, and Confirm is empty: these runs cannot
            %   confirm a model that was fitted with them. Runs without a
            %   result are left out. It is one change, which undo takes back.
            %   The plan and results in result(APP) hold the new runs.
            %
            %   Options:
            %       AnotherDay - true (default): the runs were made on another
            %                    day than the ones before and get a block of
            %                    their own in the plan. false: they belong to
            %                    the block of the run that was made last
            %
            %   The models allow for blocks only while "Account for groups of
            %   runs" is on (setGrouped); adding runs does not change that.
            %   Experiments with whole plots take no new runs here.
            %
            %   See also readConfirmation, setGrouped, patworks.doe.addRuns
            arguments
                obj (1,1) patworks.app.ResponseSurface
                options.AnotherDay (1,1) logical = true
            end
            obj.requireWindow();
            obj.finishSearch();
            reason = obj.addReason();
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s', reason);
            end
            state = obj.State;
            [made, values, states] = confirmedRuns(state.Confirm);
            entry = newRound("confirmation", state.Confirm.Setting(ones(height(made), 1), :), made, values, states);
            entry.Note = obj.verdict();
            if ~options.AnotherDay
                entry.Block = lastBlock(obj.recordOf(state));
            end
            state.Confirm = [];
            state.Next = [];                 % its advice was for the runs of before
            obj.addRound(entry, state, "Added " + plural(height(made), "confirmation run"));
        end

        % ---- next runs -------------------------------------------------------

        function suggestRuns(obj, numRuns)
            %suggestRuns - Ask which runs to make next (R on the page Next runs)
            %   suggestRuns(APP, N) fits a smooth model to all runs and asks
            %   patworks.doe.suggestRuns for N runs (1 to 8, default 3) with
            %   the goals and limits of the page Goals. The answer can also be
            %   that it is time to stop, or that results are missing. This
            %   takes from a few seconds to a minute; Esc, Stop or
            %   cancelSearch ends it, and nothing is changed then. No other
            %   change is possible meanwhile (patworks:app:Busy).
            %
            %   In a round of 3 or more runs the last one fills the largest gap
            %   between all runs, in case there is a second peak. This is done
            %   only with one response to be high or low, and no limits.
            %
            %   See also cancelSearch, setWorthRun, addRuns, patworks.doe.suggestRuns
            arguments
                obj (1,1) patworks.app.ResponseSurface
                numRuns (1,1) double {mustBeInteger, mustBeInRange(numRuns, 1, 8)} = 3
            end
            obj.requireFree();
            obj.finishSearch();
            reason = obj.suggestReason();
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s', reason);
            end
            obj.showPage("next");
            ask = obj.askOf(obj.State, numRuns);
            key = askKey(ask);
            stopwatch = tic;
            isKnown = isKey(obj.Suggestions, key);
            if isKnown
                answer = obj.Suggestions(key);
            else
                answer = obj.runSuggestion(ask);
                if isempty(answer)
                    return                       % stopped, or the window is gone
                end
            end
            state = obj.State;
            count = height(answer.Settings);
            values = NaN(count, numel(obj.ResponseNames));
            ids = strings(0, 1);
            if count > 0
                entry = newRound("suggested", answer.Settings, answer.Settings, values, strings(count, 1));
                plan = obj.withRound(obj.recordOf(state), answer.Settings, entry, isempty(state.Rounds));
                ids = plan.RunIDs(end-count+1:end);
            end
            if ~isKnown
                obj.Suggestions(key) = answer;
                if ~isempty(answer.Model)            % for the page Confirm
                    obj.Smooths(smoothKey(ask.Runs, answer.Question.ResponseNames)) = answer.Model;
                end
            end
            state.Next = struct('Ask', ask, 'Key', string(key), 'RunIDs', ids, ...
                'Settings', answer.Settings, 'Made', answer.Settings, ...
                'Values', values, 'States', strings(count, 1));
            obj.SelectedRun = 1;
            if obj.hasWindow()
                obj.UI.NextCount.Value = numRuns;
            end
            action = plural(count, "run") + " suggested";
            if count == 0
                action = "Answer: " + answer.Status;
            end
            if ~isKnown
                action = action + sprintf(" in %.1f s", toc(stopwatch));
            end
            obj.edit(action, state);
        end

        function cancelSearch(obj)
            %cancelSearch - Stop computing the next runs; nothing is changed (Esc)
            arguments
                obj (1,1) patworks.app.ResponseSurface
            end
            if obj.IsRunning
                obj.CancelRequested = true;
                obj.setStatus("Stopping ...");
            end
        end

        function setWorthRun(obj, gain, response)
            %setWorthRun - The smallest gain that is worth more runs
            %   setWorthRun(APP, GAIN) takes GAIN in the unit of the response
            %   shown, or of the first response with a goal when that one has
            %   none. NaN or [] clears it. There is advice to stop only with a
            %   gain; without one the chance is given for the scatter of one
            %   run. setWorthRun(APP, GAIN, NAME) sets that of response NAME:
            %   with several goals every one needs a gain. It counts for the
            %   next call of suggestRuns.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                gain {mustBeNumeric, mustBeReal}
                response = []
            end
            obj.requireFree();
            r = obj.worthResponse(obj.State);
            if ~isempty(response)
                r = obj.responseIndex(response);
            end
            if r == 0 || ~isGoal(obj.State.Goals(r))
                error('patworks:app:NotAvailable', ...
                    'A gain needs a response that is to be high, low or close to a value: set its goal first.');
            end
            if isempty(gain)
                gain = NaN;
            end
            if ~isscalar(gain) || ~(isnan(gain) || gain > 0 && isfinite(gain))
                error('patworks:app:OptionValue', 'A gain worth a run is one positive number.');
            end
            state = obj.State;
            state.Worth(r) = double(gain);
            text = "No gain worth a run given";
            if ~isnan(gain)
                text = "A gain worth a run: " + obj.withUnit(gain, r) + " of " + obj.ResponseNames(r);
            end
            obj.edit(text, state);
        end

        function selectRun(obj, k)
            %selectRun - Explain suggested run K and mark it in the curves (left, right)
            arguments
                obj (1,1) patworks.app.ResponseSurface
                k (1,1) double {mustBeInteger, mustBePositive}
            end
            obj.requireWindow();
            next = obj.nextRun(k);
            obj.SelectedRun = k;
            obj.refreshView(next.RunIDs(k) + ": " + obj.settingText(next.Made(k, :)), 0, obj.SelectBudgetMs);
        end

        function setNextRun(obj, k, setting)
            %setNextRun - Change the setting of suggested run K before it is made
            %   setNextRun(APP, K, SETTING) takes a table with one row or a
            %   struct with one value per factor. The expected range is then
            %   that of the new setting.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                k (1,1) double {mustBeInteger, mustBePositive}
                setting
            end
            obj.requireFree();
            next = obj.nextRun(k);
            setting = obj.checkedSetting(setting);
            next.Settings(k, :) = setting;
            next.Made(k, :) = setting;
            state = obj.State;
            state.Next = next;
            obj.SelectedRun = k;
            obj.edit(next.RunIDs(k) + ": " + obj.settingText(setting), state);
        end

        function setNextResults(obj, values, options)
            %setNextResults - The results of the suggested runs
            %   setNextResults(APP, VALUES) takes one row per suggested run
            %   and one column per response, NaN where there is no result yet.
            %   They count when addRuns makes them part of the data.
            %
            %   Options:
            %       States - one word per run (default [], none): "" for a run
            %                that is waiting or was made, "failed" when it
            %                gave nothing usable, "withdrawn" when you know
            %                that its result is wrong, such as a mixed-up
            %                sample, "skipped" when it will not be made. The
            %                results of the last three are not used. Do not
            %                withdraw a result only because it surprises you
            arguments
                obj (1,1) patworks.app.ResponseSurface
                values {mustBeNumeric, mustBeReal}
                options.States {mustBeText, mustBeVector(options.States, "allow-all-empties")} = strings(0, 1)
            end
            obj.requireFree();
            next = obj.nextRun(1);
            count = height(next.Settings);
            if ~isequal(size(values), [count, numel(obj.ResponseNames)]) || any(isinf(values), 'all')
                error('patworks:app:ResponseValues', ...
                    'Give one row per suggested run (%d) and one column per response (%d), NaN without a result.', ...
                    count, numel(obj.ResponseNames));
            end
            states = lower(strip(reshape(string(options.States), [], 1)));
            if isempty(states)
                states = strings(count, 1);
            end
            if numel(states) ~= count || ~all(ismember(states, ["" "waiting" "made" "failed" "withdrawn" "skipped"]))
                error('patworks:app:OptionValue', ...
                    'States needs "", "failed", "withdrawn" or "skipped" for each suggested run (%d).', count);
            end
            next.Values = double(values);
            next.States = unusedStates(states);
            state = obj.State;
            state.Next = next;
            obj.edit("Results of the suggested runs", state);
        end

        function saveNextSheet(obj, file, options)
            %saveNextSheet - Write the run sheet of the suggested runs (CSV)
            %   saveNextSheet(APP, FILE) writes the suggested runs in the
            %   order to make them, with a column State, a column Note and one
            %   column per response to fill in (patworks.doe.planRunSheet).
            %   Without suggested runs it writes the runs that were added here
            %   and still miss a result. A file that exists is not replaced
            %   unless Overwrite=true (default false). AnotherDay is that of
            %   addRuns.
            %
            %   See also readNextResults, addRuns
            arguments
                obj (1,1) patworks.app.ResponseSurface
                file {mustBeTextScalar}
                options.Overwrite (1,1) logical = false
                options.AnotherDay (1,1) logical = true
            end
            obj.requireWindow();
            late = obj.lateRuns(obj.State);
            if isempty(late)
                next = obj.nextRun(1);
            end
            file = string(file);
            if isfile(file) && ~options.Overwrite
                error('patworks:app:FileExists', '%s exists already; choose another name.', file);
            end
            if isempty(late)
                sheet = patworks.doe.planRunSheet(obj.grownPlan(obj.State, options.AnotherDay), Rounds="last");
                [ids, states, given] = deal(next.RunIDs, next.States, next.Values);
            else
                [plan, results] = obj.recordOf(obj.State);
                sheet = patworks.doe.planRunSheet(plan);
                sheet = sheet(ismember(sheet.RunID, late), :);
                [ids, states, given] = deal(plan.RunIDs, unusedStates(plan.RunStates), results{:, 2:end});
            end
            [~, rows] = ismember(sheet.RunID, ids);
            sheet.State = states(rows);
            values = strings(size(given));
            known = ~isnan(given);
            if any(known, 'all')
                values(known) = compose("%.15g", given(known));
            end
            sheet = [sheet, array2table(values(rows, :), VariableNames=obj.ResponseNames)];
            writetable(sheet, file, FileType="text", Delimiter=",");
            obj.setStatus("Sheet saved: " + file);
        end

        function readNextResults(obj, file)
            %readNextResults - Read the results of suggested runs from their sheet
            %   readNextResults(APP, FILE) reads a filled sheet of
            %   saveNextSheet (patworks.doe.joinResults: runs in any order,
            %   decimal comma or point). The settings in the sheet count when
            %   they are not the suggested ones. The sheet of a round that is
            %   in the data already fills in what was missing there.
            %
            %   See also saveNextSheet, addRuns
            arguments
                obj (1,1) patworks.app.ResponseSurface
                file {mustBeTextScalar}
            end
            obj.requireFree();
            obj.finishSearch();
            [candidate, numRead, note] = obj.withSheet(obj.State, string(file));
            if numRead == 0
                obj.setStatus("The sheet has no new results. " + note, "error");
                return
            end
            for k = nextRows(candidate):-1:1
                if ~sameSettings(obj.Schema, candidate.Next.Settings(k, :), candidate.Next.Made(k, :))
                    obj.SelectedRun = k;             % the note says that it was made elsewhere
                end
            end
            [candidate, compute] = obj.followBest(candidate);
            obj.edit("Read " + plural(numRead, "run"), candidate, compute);
            if note ~= ""
                obj.setStatus("Read " + plural(numRead, "run") + ". " + note, "error");
            end
        end

        function addRuns(obj, options)
            %addRuns - Make the suggested runs part of the data
            %   addRuns(APP) adds the suggested runs with their results, at
            %   the settings that were really used. All pages then use them.
            %   A run without a result stays in the plan and counts as
            %   waiting; readNextResults can fill it in later. It is one
            %   change, which undo takes back. The plan and results in
            %   result(APP) hold the new runs.
            %
            %   Options:
            %       AnotherDay - true (default): this round was made on another
            %                    day than the runs before and gets a block of
            %                    its own. false: it belongs to the block of the
            %                    run that was made last
            %
            %   See also setNextResults, dropRuns, patworks.doe.addRuns
            arguments
                obj (1,1) patworks.app.ResponseSurface
                options.AnotherDay (1,1) logical = true
            end
            obj.requireFree();
            obj.finishSearch();
            reason = obj.addNextReason();
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s', reason);
            end
            state = obj.State;
            [plan, entry] = obj.grownPlan(state, options.AnotherDay);
            entry.Predicted = plan.History(end).Predicted;
            entry.Covariance = plan.History(end).Covariance;
            state.Next = [];
            obj.addRound(entry, state, "Added " + plural(height(entry.Settings), "suggested run"));
        end

        function dropRuns(obj)
            %dropRuns - Forget the suggested runs and the results typed for them
            arguments
                obj (1,1) patworks.app.ResponseSurface
            end
            obj.requireFree();
            state = obj.State;
            state.Next = [];
            obj.edit("Suggested runs dropped", state);
        end

        function confirmBest(obj, numRuns)
            %confirmBest - Take the setting recommended on Next runs to Confirm
            %   confirmBest(APP, M) makes it the setting in force and plans M
            %   new runs there (default 3). They are compared with the smooth
            %   model that recommended it, not with the models of page Model.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                numRuns (1,1) double {mustBeInteger, mustBePositive, ...
                    mustBeLessThanOrEqual(numRuns, 99)} = 3
            end
            obj.requireFree();
            obj.finishSearch();
            best = obj.recommended(obj.State);
            if isempty(best)
                error('patworks:app:NotAvailable', 'Ask for the next runs first: they come with the best setting.');
            end
            setting = obj.checkedSetting(best.Setting);
            state = obj.State;
            state.Setting = setting;
            state.Slice = obj.sliceThrough(state.Axes, setting);
            state.Confirm = [];
            state.Confirm = obj.confirmAt(state, setting, NaN(numRuns, numel(obj.ResponseNames)));
            obj.Page = "confirm";
            obj.edit(numRuns + " confirmation runs at " + obj.settingText(setting), state);
        end

        % ---- result ----------------------------------------------------------

        function value = result(obj)
            %RESULT - The models, the analysis, the goals and the setting in force
            %   R = RESULT(APP) is a struct with fields
            %       Models        - cell row, one ResponseSurfaceModel per
            %                       response
            %       ResponseNames - their names
            %       Analysis      - cell row of the structs of analyze
            %       Goals         - table Response, Goal, Low, High, Target,
            %                       Importance
            %       Best          - struct of findBestSetting; [] without goals
            %       Region        - struct of goalRegion for the map shown; []
            %                       when all factors are categories
            %       Chance        - struct of designSpaceMC while the map shows
            %                       the chance, else []. Its field Joint is true
            %                       when the scatter of the responses was taken
            %                       together
            %       Setting       - table with one row: the setting in force
            %       SettingPrediction - struct Predicted, Lower, Upper: the
            %                       prediction and the range of one new run there
            %       Confirmation  - table of confirmRuns, or []
            %       Plan, Results - the plan with the runs that were added here,
            %                       and the results of all runs, as joinResults
            %                       returns them; [] while none was added
            %       Next          - struct of patworks.doe.suggestRuns for the
            %                       runs on the page Next runs, with your
            %                       changes in Settings; [] without. Results
            %                       typed there are not in it before addRuns
            %       Restore       - reopens the window as it is (Restore=)
            obj.finishSearch();
            view = obj.View;
            value = struct();
            value.Models = view.Models;
            value.ResponseNames = obj.ResponseNames;
            value.Analysis = view.Analysis;
            value.Goals = obj.Goals;
            value.Best = view.Best;
            value.Region = view.Region;
            value.Chance = [];
            if obj.ColorBy == "chance"
                value.Chance = obj.chanceNow().Result;
            end
            value.Setting = view.Setting;
            value.SettingPrediction = view.SettingPrediction;
            value.Confirmation = view.Confirmation;
            [value.Plan, value.Results] = deal([]);
            if ~isempty(obj.State.Rounds)
                [value.Plan, value.Results] = obj.recordOf(obj.State);
            end
            value.Next = obj.answerOf(obj.State);
            if ~isempty(value.Next)
                value.Next.Settings = obj.State.Next.Settings;
                if obj.State.Next.Ask.Condition == obj.conditionStamp()        % else that of then is not known
                    value.Next.ConstraintFcn = patworks.doe.internal.planConstraint(obj.recordOf(obj.State), ...
                        obj.Constraint);
                end
            end
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The script that reproduces result(APP)
            %   CODE = generateCode(APP) assigns models, analysis, limits,
            %   region, best (with a goal), setting, predicted, lower and
            %   upper, and chance, confirmation and next when the window has them.
            %   The variables of the experiment keep their names. The example
            %   starts with the calls that make it. Runs that were added here
            %   are written out; allPlan and allResults hold all runs.
            obj.finishSearch();
            state = obj.State;
            view = obj.View;
            count = numel(obj.ResponseNames);
            names = obj.scriptNames();
            lines = [names.Lines, "% One model per response"];
            lines(end+1) = "models = cell(1, " + count + ");";
            for r = 1:count
                entry = view.Entries{r};
                whole = all(entry.Use);
                if ~whole
                    lines(end+1) = "use = ~isnan(" + obj.responseCode(r, names, false) + ");   % " + ...
                        nnz(entry.Use) + " of " + numel(entry.Use) + " runs have a result for " + ...
                        oneLine(obj.ResponseNames(r)); %#ok<AGROW>
                end
                lines(end+1) = "models{" + r + "} = patworks.doe.fitResponseSurface(" + names.Schema + ", " + ...
                    names.Runs(1 + ~whole) + ", ..."; %#ok<AGROW>
                lines(end+1) = "    " + obj.responseCode(r, names, ~whole) + ", " + ...
                    modelCode(state.Models{r}) + obj.groupCode(entry.Use, state.Grouped, names) + ");"; %#ok<AGROW>
            end
            lines(end+1) = "analysis = cellfun(@(m, name) m.analyze(ResponseNames=name), models, {" + ...
                strjoin(quoted(obj.ResponseNames), ", ") + "}, UniformOutput=false);";

            lines = [lines, "", "% Where the limits are met: one row [low high] per response", ...
                "limits = " + numericCode(state.Limits) + ";"];
            constraint = "";
            if ~isempty(obj.Constraint)
                constraint = ", ConstraintFcn=" + names.Constraint;
            end
            require = "";
            if state.Require ~= "prediction"
                require = ", Require=" + quoted(state.Require);
            end
            if isempty(view.Region)
                lines(end+1) = "region = [];   % no numeric factor to map";
            else
                text = "region = patworks.doe.goalRegion(models, Limits=limits, Factors=" + ...
                    stringCode(state.Axes);
                if ~isempty(fieldnames(state.Slice))
                    text = text + ", ..." + newline + "    Fixed=" + structCode(state.Slice);
                end
                lines(end+1) = text + require + constraint + ");";
            end
            if obj.ColorBy == "chance"
                lines = [lines, obj.chanceCode(state, names)];
            end

            lines = [lines, ""];
            if ~isempty(view.Best)
                text = "best = patworks.doe.findBestSetting(models, Goals=" + stringCode(state.Goals) + ...
                    ", Limits=limits";
                if any(state.Goals == "target")
                    text = text + ", ..." + newline + "    Targets=" + numericCode(state.Targets);
                end
                if any(state.Importance ~= 1)
                    text = text + ", ..." + newline + "    Importance=" + numericCode(state.Importance);
                end
                lines = [lines, "% The setting that meets the goals best", text + require + constraint + ");"];
            end
            switch view.Source
                case "best"
                    lines(end+1) = "setting = best.Setting;";
                case "own"
                    lines(end+1) = "setting = " + tableCode(view.Setting) + ";   % your own setting";
                otherwise
                    lines(end+1) = "setting = " + tableCode(view.Setting) + ";   % the middle of the region";
            end
            lines = [lines, "% Prediction and range of one new run at this setting", ...
                "[predicted, lower, upper] = cellfun(@(m) m.predict(setting, Interval=""prediction""), models);"];

            isSmooth = ~isempty(view.Confirmation) && ~isempty(smoothNames(state.Confirm));
            if isSmooth || ~isempty(state.Next)
                [record, more] = obj.recordCode(names.Record);
                if ~isempty(more)
                    lines = [lines, "", "% The plan and the results of all runs", more];
                end
            end
            if ~isempty(view.Confirmation)
                target = "setting";
                lines = [lines, "", "% New runs against the range that the model gives for their mean"];
                if ~isequaln(state.Confirm.Setting, view.Setting)
                    target = "confirmedAt";
                    lines(end+1) = "confirmedAt = " + tableCode(state.Confirm.Setting) + ";";
                end
                if isSmooth
                    lines = [lines, obj.smoothCode(record, target)];
                else
                    lines(end+1) = "confirmation = patworks.doe.confirmRuns(models, " + target + ", " + ...
                        numericCode(state.Confirm.Values) + ", ..." + newline + "    ResponseNames=" + ...
                        stringCode(obj.ResponseNames) + ");";
                end
            end
            if ~isempty(state.Next)
                lines = [lines, obj.nextCode(names, record)];
            end
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the result
            %   R = patworks.app.ResponseSurface.pick(PLAN, RESULTS, ...)
            %   opens the window like patworks.app.ResponseSurface and waits.
            %   R is result(APP) when you press "Use model" and [] when you
            %   close the window.
            %
            %   See also result, commit
            names = strings(1, 3);
            for k = 1:min(nargin, 3)
                try
                    names(k) = string(inputname(k));
                catch
                    % An expression: the default name is used.
                end
            end
            if nargin >= 2 && isa(varargin{1}, 'patworks.doe.FactorSchema')
                args = patworks.app.internal.AppWindow.pickArguments(varargin, names(1), "RunsName", names(2));
                given = cellfun(@(a) (ischar(a) || isStringScalar(a)) && strcmpi(a, 'ResultsName'), args);
                if nargin >= 3 && names(3) ~= "" && ~any(given) && ...
                        (isnumeric(varargin{3}) || istable(varargin{3}))
                    args = [args, {'ResultsName', names(3)}];
                end
            else
                args = patworks.app.internal.AppWindow.pickArguments(varargin, names(1), "ResultsName", names(2));
            end
            app = patworks.app.ResponseSurface(args{:});
            value = app.waitForResult();
        end
    end

    methods (Hidden)
        function addRound(obj, entry, state, action)
            %addRound - Add a round of runs to the data (one change)
            %   addRound(APP, ENTRY, STATE, ACTION) puts ENTRY, a struct of
            %   newRound, after the rounds of STATE, the state to go to.
            %   ACTION names the change; the number of runs is added to it.
            reason = obj.roundsReason();
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s', reason);
            end
            entry.Stamp = patworks.app.internal.AppWindow.fingerprint(rmfield(entry, 'Stamp'));
            if isempty(state.Rounds)
                state.Rounds = entry;
            else
                state.Rounds(end+1) = entry;
            end
            total = height(obj.dataOf(state).Runs);         % refuses a run that cannot be added
            [state, compute] = obj.followBest(state);
            obj.edit(action + ": " + total + " runs", state, compute);
        end

        function clickMap(obj, x, y)
            %clickMap - What a click at (X, Y) of the map does: propose that setting
            obj.requireWindow();
            [setting, reason] = obj.settingAt(x, y);
            if isempty(setting)
                obj.setStatus(reason, "error");
                return
            end
            obj.Proposal = setting;
            obj.ProposalView = struct('Axes', obj.State.Axes, 'Slice', obj.State.Slice);
            predicted = obj.predictionsAt(setting, obj.View.Models);
            parts = obj.ResponseNames;
            for r = 1:numel(parts)
                parts(r) = parts(r) + " " + obj.withUnit(predicted(r), r);
            end
            obj.refreshView("Clicked: " + obj.settingText(setting) + " · " + strjoin(parts, " · ") + ...
                " · Use my setting takes it", 0, obj.SelectBudgetMs);
        end

        function simulateMapGesture(obj, kind, from, to)
            %simulateMapGesture - A mouse gesture on the map without a mouse (for tests)
            %   simulateMapGesture(APP, KIND, FROM) presses the button and
            %   lets it go at the point FROM of the map; KIND is the
            %   SelectionType, "normal" or "open" (the second press of a
            %   double-click). With TO the pointer moves there in between.
            arguments
                obj (1,1) patworks.app.ResponseSurface
                kind (1,1) string
                from (1,2) double
                to (1,2) double = from
            end
            pixel = [100 100];
            obj.pressMap(obj.Figure, kind, from, pixel);
            obj.releaseMap(obj.Figure, pixel + 10*~isequal(from, to));
        end

        function dragSlice(obj, name, value)
            %dragSlice - What moving a slider does before it is let go: only the map
            obj.requireWindow();
            state = obj.State;
            state.Slice = obj.slicedAt(state, name, value);
            field = obj.UI.SliceFields.(name);
            field.Value = state.Slice.(name);
            if obj.ColorBy == "chance"
                return   % simulated when the slider is let go
            end
            obj.drawMap(obj.regionFor(state, obj.View.Models), state);
            drawnow limitrate
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Fit what is not fitted yet, search the best setting, map the slice.
            % With many factors the search takes a second or more: then draw
            % shows the plots first and calls finishSearch (IsSearching).
            obj.requireIdle();
            count = numel(obj.ResponseNames);
            D = obj.dataOf(candidate);
            view = struct();
            view.Entries = cell(1, count);
            view.Models = cell(1, count);
            view.Analysis = cell(1, count);
            for r = 1:count
                entry = obj.fitted(D, r, candidate.Models{r}, candidate.Grouped);
                view.Entries{r} = entry;
                view.Models{r} = entry.Model;
                view.Analysis{r} = entry.Analysis;
            end
            if candidate.Require == "interval" && ~obj.hasRanges(view, candidate)
                error('patworks:app:NotAvailable', ...
                    ['No runs would be left to judge the scatter, so the range of a new run cannot ' ...
                    'be kept inside. Choose "Keep only the prediction inside" first.']);
            end
            view.SearchProblem = "";
            [view.Best, view.IsSearching] = obj.knownBest(candidate);
            if view.IsSearching && numel(obj.Schema.Names) < obj.SearchLater
                view.Best = obj.searchBest(candidate, view.Models);
                view.IsSearching = false;
            end
            view = obj.withSetting(view, candidate);
            view.Region = obj.regionFor(candidate, view.Models);
            if ~isempty(view.Region) && any(isfinite(candidate.Limits), 'all')
                share = obj.shareFor(candidate, view.Models);
                view.Region.RegionShare = share.RegionShare;
                view.Region.NumRegionPoints = share.NumRegionPoints;
            end
            view.Confirmation = [];
            if ~isempty(candidate.Confirm) && any(~isnan(candidate.Confirm.Values), 'all')
                view.Confirmation = obj.compared(candidate, view.Models);
            end
            obj.View = view;
            if obj.Highlighted > height(D.Runs)
                obj.Highlighted = 0;                 % an added run that is gone
            end
        end

        function draw(obj)
            obj.syncControls();
            obj.phase("controls");
            switch obj.Page
                case "goals"
                    obj.drawMap(obj.View.Region, obj.State);
                    obj.phase("map");
                    obj.drawEffects();
                    obj.phase("effects");
                    obj.drawFit();
                    obj.phase("measured against predicted");
                    obj.drawBest();
                    obj.phase("best setting");
                case "model"
                    obj.drawTables();
                    obj.phase("tables");
                    obj.drawResiduals();
                    obj.phase("residuals");
                case "confirm"
                    obj.drawConfirmation();
                    obj.phase("confirmation");
                otherwise
                    obj.drawCurves();
                    obj.phase("curves");
                    obj.drawProgress();
                    obj.phase("progress");
                    obj.drawNextTable();
                    obj.phase("suggested runs");
            end
            if obj.View.IsSearching && obj.HasOpened
                drawnow nocallbacks     % show the plots; no other edit starts here
                obj.finishSearch();
                obj.phase("search of the best setting");
            end
        end

        function fields = restoreFields(obj)
            % The view settings, the searches and the region shares: reopened
            % with the same inputs these are not computed again. The fits are
            % quick and are made again.
            fields = struct('Page', obj.Page, 'Response', obj.Response, 'ColorBy', obj.ColorChoice, ...
                'ResidualView', obj.ResidualView, 'Highlighted', obj.Highlighted, ...
                'BestKeys', {keys(obj.Bests)}, 'Bests', {values(obj.Bests)}, ...
                'ShareKeys', {keys(obj.Shares)}, 'Shares', {values(obj.Shares)}, ...
                'DataStamp', obj.dataStamp(), 'Answer', {obj.answerOf(obj.State)});
        end

        function state = restoreState(obj, restore, sameInput)
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            needed = ["Models" "Grouped" "Goals" "Limits" "Targets" "Importance" "Require" "Axes" "Slice" ...
                "Setting" "Confirm"];
            if ~isstruct(state) || ~all(isfield(state, cellstr(needed))) || ...
                    numel(state.Models) ~= numel(obj.ResponseNames)
                error('patworks:app:RestoreFormat', 'it has another number of responses');
            end
            names = obj.Schema.Names;
            if ~all(ismember([state.Axes, string(fieldnames(state.Slice)).'], names))
                error('patworks:app:RestoreFormat', 'it has other factors');
            end
            if ~isfield(state, 'Rounds')
                state.Rounds = struct([]);             % saved by 1.3.0
            end
            fields = restore.Fields;
            if ~isfield(state, 'Next')
                state.Next = [];
                state.Worth = NaN(1, numel(obj.ResponseNames));
            end
            if istable(state.Setting)
                try
                    obj.checkedSetting(state.Setting);     % another constraint can exclude it
                catch problem
                    if isempty(state.Rounds) && isempty(state.Next)
                        rethrow(problem);
                    end
                    state.Setting = "best";            % the runs are worth more than this setting
                end
            end
            if ~(isempty(state.Rounds) && isempty(state.Next)) && ~(isfield(fields, 'DataStamp') && ...
                    fields.DataStamp ~= "" && isequal(string(fields.DataStamp), obj.dataStamp()))
                error('patworks:app:RestoreFormat', 'it has runs that were added to other data');
            end
            if ~isempty(state.Next)
                if isfield(fields, 'Answer') && isstruct(fields.Answer)
                    obj.Suggestions(char(state.Next.Key)) = fields.Answer;
                else
                    state.Next = [];               % it would take too long to compute it again
                end
            end
            D = obj.dataOf(state);
            state.Grouped = state.Grouped && hasGroups(D);
            if isfield(fields, 'Page') && ismember(fields.Page, ["goals" "model" "confirm" "next"])
                obj.Page = fields.Page;
            end
            if isfield(fields, 'Response') && fields.Response <= numel(obj.ResponseNames)
                obj.Response = fields.Response;
                obj.ColorChoice = obj.ResponseNames(obj.Response);
            end
            if isfield(fields, 'ColorBy') && ismember(fields.ColorBy, [obj.ResponseNames, "chance"])
                obj.ColorChoice = fields.ColorBy;
            end
            if isfield(fields, 'ResidualView') && ismember(fields.ResidualView, ["order" "normal"])
                obj.ResidualView = fields.ResidualView;
            end
            if sameInput
                if isfield(fields, 'Highlighted') && fields.Highlighted <= height(D.Runs)
                    obj.Highlighted = fields.Highlighted;
                end
                refill(obj.Bests, fields, 'BestKeys', 'Bests');
                refill(obj.Shares, fields, 'ShareKeys', 'Shares');
            end
        end

        function stamp = inputStamp(obj)
            % Everything a fit, a search or a map depends on. A constraint
            % counts by its text and the values it holds (linearConstraint
            % always has the same text): the bytes of a function handle differ
            % between sessions. A value that cannot be compared gives no
            % stamp, and nothing computed is reused. It is the stamp of what
            % the window was opened with, whatever the state.
            if obj.StampCache == ""
                D = obj.Given;
                [constraint, isKnown] = conditionParts(obj.Constraint);
                if ~isKnown
                    stamp = "";
                    return
                end
                obj.StampCache = patworks.app.internal.AppWindow.fingerprint(obj.Schema.toStruct(), D.Runs, ...
                    D.Y, D.Names, D.WholePlots, D.Blocks, D.BlockEffects, constraint);
            end
            stamp = obj.StampCache;
        end

        function stamp = dataStamp(obj)
            % The stamp of the runs and results of the opening: added runs
            % belong to them, whatever settings are allowed.
            if obj.DataStampCache == ""
                D = obj.Given;
                obj.DataStampCache = patworks.app.internal.AppWindow.fingerprint(obj.Schema.toStruct(), D.Runs, ...
                    D.FullY, D.Names, D.WholePlots, D.Blocks, D.BlockEffects);
            end
            stamp = obj.DataStampCache;
        end

        function stamp = conditionStamp(obj)
            % Names the condition on the settings, "" without one: suggested
            % runs answer the question with this condition. One that cannot be
            % compared between sessions has another name in every window.
            if obj.ConditionStampCache == "" && ~isempty(obj.Constraint)
                [parts, isKnown] = conditionParts(obj.Constraint);
                if isKnown
                    obj.ConditionStampCache = patworks.app.internal.AppWindow.fingerprint(parts);
                else
                    [~, name] = fileparts(tempname);
                    obj.ConditionStampCache = "window " + name;
                end
            end
            stamp = obj.ConditionStampCache;
        end

        function text = describeResult(obj, ~)
            text = numel(obj.ResponseNames) + " models and the setting " + obj.settingText(obj.View.Setting);
        end

        function navigate(obj, offset)
            % Up and down: the previous or next response.
            r = min(max(obj.Response + offset, 1), numel(obj.ResponseNames));
            if r ~= obj.Response
                obj.selectResponse(r);
            end
        end

        function handled = onKey(obj, event)
            handled = true;
            plain = isempty(event.Modifier);
            isNext = plain && obj.Page == "next";
            switch lower(string(event.Key))
                case {"1", "numpad1"}
                    handled = plain;
                    if plain, obj.showPage("goals"); end
                case {"2", "numpad2"}
                    handled = plain;
                    if plain, obj.showPage("model"); end
                case {"3", "numpad3"}
                    handled = plain;
                    if plain, obj.showPage("confirm"); end
                case {"4", "numpad4"}
                    handled = plain;
                    if plain, obj.showPage("next"); end
                case "r"
                    handled = isNext;
                    if isNext && ~obj.IsRunning, obj.onSuggest(); end
                case {"leftarrow", "rightarrow"}
                    count = nextRows(obj.State);
                    handled = isNext && count > 0;
                    if handled
                        step = 1 - 2*(lower(string(event.Key)) == "leftarrow");
                        obj.selectRun(min(max(obj.SelectedRun + step, 1), count));
                    end
                case "b"
                    handled = plain;
                    if plain, obj.showBest(); end
                case "escape"
                    handled = obj.IsRunning || ~isempty(obj.Proposal) || obj.Highlighted > 0;
                    if obj.IsRunning
                        obj.cancelSearch();
                    elseif handled
                        obj.Proposal = [];
                        obj.highlightRun(0);
                    end
                otherwise
                    handled = false;
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "1, 2, 3, 4", "Goals, Model, Confirm, Next runs"; ...
                "↑ ↓", "Show the previous or next response"; ...
                "B", "The map through the best setting"; ...
                "R", "Page Next runs: suggest runs"; ...
                "← →", "Page Next runs: the previous or next suggested run"; ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "Ctrl+C", "Copy as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Stop suggesting runs; hide this help; clear the clicked point and the marked run"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click the map", "Propose that setting (Use my setting takes it)"; ...
                "Click a point", "Name the run and mark it in every plot"; ...
                "Click a goal", "Show that response"; ...
                "Drag", "Pan a plot"; ...
                "Scroll, pinch", "Zoom"; ...
                "Double-click", "Show the whole plot again"];
        end

        function height = minimumPlotHeight(~)
            height = 600;
        end

        function tf = hasRuns(~)
            tf = true;                       % suggestRuns can be stopped
        end

        function stopRun(obj)
            obj.cancelSearch();
        end
    end

    methods (Access = private)
        % ---- input -------------------------------------------------------

        function options = readInputs(obj, plan, results, y, options, passed)
            % Read the experiment. Into properties: Schema, Units, Constraint,
            % PlanModel and PlanTerms. Into Given, which dataOf returns:
            %   Runs (the settings used), RunIDs, Position (when each run was
            %   made, []), Y (runs by responses, NaN = no result to fit),
            %   Names, WholePlots, Blocks ([] or numbers), BlockEffects,
            %   Outside (runs made outside a bound: their results are in FullY
            %   and not in Y), NumGiven (runs of the opening), Key (of the
            %   rounds, "" here), Plan ([] for a table of runs), BlockLabels (of
            %   the option Blocks), and for the code: Kind, Preamble, PlanName,
            %   RunsName, ResultsName, RunColumns, RunsField, Forms, Columns,
            %   Wrap, Joined, PlanRead, IsSheet, *FromPlan.
            % OPTIONS come back with one row or value per response.
            D = struct('Kind', "plan", 'Preamble', strings(1, 0), 'Joined', false, 'PlanRead', false, ...
                'IsSheet', false, 'RunColumns', strings(1, 0), 'RunsField', "", 'Plan', [], 'Key', "", ...
                'PlotsFromPlan', false, 'BlocksFromPlan', false, 'ConstraintFromPlan', false);
            D.PlanName = pickName(options.VariableName, passed(1), "plan");
            D.RunsName = pickName(options.RunsName, passed(2), "runs");
            D.ResultsName = pickName(options.ResultsName, passed(2), "results");
            if isempty(plan)
                if ~isempty(results) || ~isempty(y)
                    error('patworks:app:DataType', ...
                        'Give the plan (or the factor schema and the runs) before the results.');
                end
                example = patworks.app.internal.exampleExperiment();
                plan = example.Plan;
                results = example.Results;
                D.Kind = "example";
                D.Preamble = example.Code;
                D.PlanName = "plan";
                D.ResultsName = "results";
                if isempty(options.ResponseNames)
                    if isempty(options.ResponseUnits)
                        options.ResponseUnits = example.ResponseUnits;
                    end
                    if isempty(options.Goals) && isempty(options.Limits)
                        options.Goals = example.Goals;
                        options.Limits = example.Limits;
                    end
                end
            end
            if isa(plan, 'patworks.doe.FactorSchema') && isscalar(plan)
                D.Kind = "runs";
                D.PlanName = pickName(options.VariableName, passed(1), "factors");
                D.ResultsName = pickName(options.ResultsName, passed(3), "y");
                D = readRuns(D, plan, results);
                source = y;
            elseif isstruct(plan) && isscalar(plan) && all(isfield(plan, {'Schema', 'PhysicalRuns', 'RunIDs'}))
                if ~isempty(y)
                    error('patworks:app:DataType', ...
                        'With a plan the results are the second input; a third one is not used.');
                end
                D = readPlan(D, plan);
                source = results;
            else
                error('patworks:app:DataType', ...
                    ['Give a plan of patworks.doe.design and its results, or a patworks.doe.FactorSchema, ' ...
                    'the table of runs and the results.']);
            end
            if isempty(source)
                error('patworks:app:NoResults', 'There are no results yet: give one value per run and response.');
            end
            D = readResponses(D, source, reshape(string(options.ResponseNames), 1, []));
            D = withoutOutside(D, D.Schema);
            D.NumGiven = height(D.Runs);
            D = readStructure(D, options);
            count = numel(D.Names);
            units = reshape(string(options.ResponseUnits), 1, []);
            if isempty(units)
                units = strings(1, count);
            elseif numel(units) ~= count
                error('patworks:app:OptionValue', 'ResponseUnits needs one unit per response (%d).', count);
            end
            units(ismissing(units)) = "";
            options = checkedGoals(options, D.Names);
            obj.Schema = D.Schema;
            obj.Units = units;
            obj.Constraint = D.Constraint;
            obj.PlanModel = D.PlanModel;
            obj.PlanTerms = D.PlanTerms;
            obj.Given = rmfield(D, {'Schema', 'Constraint', 'PlanModel', 'PlanTerms'});
        end

        function D = dataOf(obj, state)
            % The runs and results that STATE stands for, with the fields of
            % Given (see readInputs): the only source of them. What computes
            % for a candidate asks for that candidate, because obj.State is
            % still the old one then; what draws asks for the state it draws.
            % With rounds D.Plan and D.Results are the extended ones.
            D = obj.Given;
            key = roundsKey(state);
            if key == ""
                return
            end
            if ~isKey(obj.Data, char(key))
                obj.Data(char(key)) = obj.withRounds(state.Rounds, key);
            end
            D = obj.Data(char(key));
        end

        function D = withRounds(obj, rounds, key)
            % Given with the runs of ROUNDS, made by the calls that the script
            % writes (roundCode): addRuns for every round, then joinResults.
            D = obj.Given;
            state = warning('off', 'patworks:doe:SettingsDiffer');       % said by the window
            restore = onCleanup(@() warning(state)); %#ok<NASGU>
            state2 = warning('off', 'patworks:doe:ResultsMissing');
            restore2 = onCleanup(@() warning(state2)); %#ok<NASGU>
            [plan, results] = obj.recordOf([]);
            for k = 1:numel(rounds)
                plan = obj.withRound(plan, suggestionOf(rounds(k)), rounds(k), k == 1);
                if ~isempty(rounds(k).Predicted)
                    plan.History(end).Predicted = rounds(k).Predicted;
                    plan.History(end).Covariance = rounds(k).Covariance;
                end
            end
            added = roundResults(obj.Schema, rounds, plan.RunIDs(D.NumGiven+1:end), D.Names);
            [results, ~, plan] = patworks.doe.joinResults(plan, {results, added}, ResponseNames=D.Names);
            D = withPlan(D, plan);
            count = height(D.Runs);
            D.RunIDs = reshape(string(plan.RunIDs), [], 1);
            if D.Kind == "runs"
                % A table of runs has the names "Run 1", ... here. They go on:
                % Run 18 is RUN-000018 of the plan and of its sheets.
                D.RunIDs = "Run " + (1:count).';
            elseif ~isempty(D.Position)
                D.Position = zeros(count, 1);
                D.Position(plan.RunOrder) = (1:count).';
            end
            D.Y = results{:, 2:end};
            D.Results = results;
            D = withoutOutside(D, obj.Schema);
            D.Blocks = groupNumbers(plan.Blocks, count, "Blocks");
            if numel(unique(D.Blocks)) < 2
                D.Blocks = [];
            end
            D.BlocksFromPlan = ~isempty(D.Blocks);
            D.Key = key;
        end

        function [plan, results] = recordOf(obj, state)
            % The plan and the results of STATE as addRuns, joinResults and
            % suggestRuns take them. A table of runs becomes a plan here. The
            % results hold every value, those of runs outside a bound as well.
            % The plan has the condition of the window, not another one of its
            % own: every round shall be asked for under the same condition.
            D = obj.dataOf(state);
            if D.Key ~= ""
                plan = D.Plan;
                results = D.Results;
                return
            end
            if isempty(obj.Base)
                if D.Kind == "runs"
                    args = {};
                    if ~isempty(D.Blocks)
                        args = {'Block', D.Blocks};
                    end
                    plan = patworks.doe.addRuns(obj.Schema, D.Runs, args{:}, Randomize=false);
                else
                    plan = D.Plan;
                    if ~isempty(D.BlockLabels)
                        plan.Blocks = D.BlockLabels;
                    end
                    if obj.replacesCondition()
                        plan.Region.ConstraintFcn = obj.Constraint;
                    end
                end
                results = [table(reshape(string(plan.RunIDs), [], 1), VariableNames="RunID"), ...
                    array2table(D.FullY, VariableNames=D.Names)];
                obj.Base = struct('Plan', plan, 'Results', {results});
            end
            plan = obj.Base.Plan;
            results = obj.Base.Results;
        end

        function tf = replacesCondition(obj)
            % Was the window opened with another condition than the plan holds?
            plan = obj.Given.Plan;
            tf = ~isempty(obj.Constraint) && ~obj.Given.ConstraintFromPlan && isfield(plan, 'Region') && ...
                isfield(plan.Region, 'ConstraintFcn') && ~isempty(plan.Region.ConstraintFcn);
        end

        function plan = withRound(obj, plan, runs, entry, isFirst)
            % PLAN with RUNS as its next round, and the options in ENTRY (see
            % newRound); roundCode writes the same. The condition of the window
            % goes into the plan with the first round. It says what can be
            % suggested, not what was made: runs that were planned under
            % another condition are added all the same.
            args = {'Type', entry.Type, 'Randomize', entry.Randomize, 'Note', entry.Note};
            if ~isempty(entry.Block)
                args = [args, {'Block', entry.Block}];
            end
            keeps = obj.keepsCondition(entry);
            if ~keeps
                args = [args, {'ConstraintFcn', @(t) true(height(t), 1)}];
            elseif isFirst && ~isempty(obj.Constraint) && ~obj.Given.ConstraintFromPlan
                args = [args, {'ConstraintFcn', obj.Constraint}];
            end
            plan = patworks.doe.addRuns(plan, runs, args{:});
            if ~keeps
                plan.Region.ConstraintFcn = obj.Constraint;
                plan.Diagnostics = patworks.doe.diagnostics(plan);
                if plan.Provenance.Family == "given"
                    plan.Provenance.ConstraintFunction = string(func2str(obj.Constraint));
                end
            end
        end

        function tf = keepsCondition(obj, entry)
            % Does every run of a round, as planned, keep the condition of now?
            tf = all(patworks.doe.internal.feasibleRuns(obj.Constraint, entry.Settings));
        end

        function reason = roundsReason(obj)
            % Why no run can be added to this experiment ("" = it can).
            D = obj.Given;
            reason = "";
            reserved = [patworks.doe.internal.sheetColumns(), obj.Schema.Names];
            factor = find(ismember(obj.Schema.Names, patworks.doe.internal.sheetColumns("rounds")), 1);
            response = find(ismember(obj.ResponseNames, reserved), 1);
            if ~isempty(D.WholePlots) || ~isempty(D.Plan) && patworks.doe.internal.hasWholePlots(D.Plan)
                reason = "Runs cannot be added to an experiment with whole plots: runs of one group belong " + ...
                    "together. Plan the next runs with patworks.doe.design (ForcedRuns and WholePlots).";
            elseif ~isempty(factor)
                reason = "Runs cannot be added while a factor is called " + obj.Schema.Names(factor) + ...
                    ": the run sheet has a column of this name.";
            elseif ~isempty(response)
                reason = "Runs cannot be added while a response is called " + obj.ResponseNames(response) + ...
                    ": the run sheet has a column of this name.";
            elseif isempty(obj.Constraint) && ~isempty(D.Plan)
                try
                    patworks.doe.internal.planConstraint(D.Plan);
                catch problem
                    reason = string(problem.message);
                end
            end
        end

        function reason = addReason(obj)
            % Why the confirmation runs cannot be added now ("" = they can).
            reason = obj.roundsReason();
            if reason == "" && isempty(obj.View.Confirmation)
                reason = "Fill in the results of the new runs first.";
            elseif reason == "" && nextRows(obj.State) > 0
                % The run IDs of the suggested runs are the next ones.
                reason = "Add the suggested runs of the page Next runs to the data first, or drop them there.";
            end
        end

        function state = startState(obj, options)
            % The models the window opens with, the map and the slice.
            D = obj.Given;
            schema = obj.Schema;
            for name = ["linear" "interactions" "purequadratic" "quadratic"]
                [~, info] = patworks.doe.modelMatrix(schema, D.Runs(find(~D.Outside, 1), :), Model=name);
                obj.NamedTerms.(name) = info.Terms;
            end
            wanted = string(options.Model);
            grouped = hasGroups(D);
            [specs, refusal] = obj.chooseModels(D, grouped, wanted);
            if grouped && (refusal ~= "" || any(cellfun(@isempty, specs)))
                [separate, ~] = obj.chooseModels(D, false, wanted);
                % A response without enough runs is no reason to ignore the groups.
                if refusal ~= "" || any(cellfun(@isempty, specs) & ~cellfun(@isempty, separate))
                    if refusal == ""
                        refusal = "The terms of the model cannot be told from the groups of runs.";
                    end
                    obj.GroupNote = "Groups of runs are not accounted for: " + refusal;
                    specs = separate;
                    grouped = false;
                end
            end
            fits = ~cellfun(@isempty, specs);
            numValues = sum(~isnan(D.Y), 1);
            needed = size(obj.NamedTerms.linear, 1);
            if ~any(fits)
                error('patworks:app:NoResults', ...
                    '%d of %d runs have results; the smallest model needs at least %d, at different settings.', ...
                    max(numValues), size(D.Y, 1), needed);
            end
            for r = find(~fits)
                obj.OpeningNotes(end+1) = D.Names(r) + " is left out: " + numValues(r) + " of " + ...
                    size(D.Y, 1) + " runs have a result, too few for a model.";
            end
            if ~all(fits)
                D.Y = D.Y(:, fits);
                D.FullY = D.FullY(:, fits);
                for name = ["Names" "Forms" "Columns" "Wrap"]
                    D.(name) = D.(name)(fits);
                end
                D.IsSheet = D.Joined;                % the table has a column more
                obj.Units = obj.Units(fits);
                for name = ["Goals" "Targets" "Importance"]
                    options.(name) = options.(name)(fits);
                end
                options.Limits = options.Limits(fits, :);
                specs = specs(fits);
                obj.Given = D;
                remove(obj.Fits, keys(obj.Fits));    % they are numbered by response
            end
            obj.ResponseNames = D.Names;
            obj.ColorChoice = D.Names(1);
            count = numel(D.Names);
            obj.StartModels = specs;
            first = obj.firstModel(wanted);
            obj.ModelNotes = strings(1, count);
            for r = 1:count
                if ~isempty(first) && ~isequal(specs{r}, first)
                    start = "The planned model";
                    if wanted ~= ""
                        start = "The model asked for";
                    end
                    obj.ModelNotes(r) = start + " cannot be estimated from the runs measured so far; " + ...
                        "this is the next smaller one.";
                end
            end

            state = struct();
            state.Models = specs;
            state.Grouped = grouped;
            state.Goals = options.Goals;
            state.Limits = options.Limits;
            state.Targets = options.Targets;
            state.Importance = options.Importance;
            state.Require = "prediction";
            state.Axes = schema.Names(1);
            state.Slice = struct();
            state.Setting = "best";
            state.Confirm = [];
            state.Rounds = struct([]);
            state.Next = [];
            state.Worth = NaN(1, count);
            if any(schema.Types ~= "categorical")
                entry = obj.fitted(D, 1, specs{1}, grouped);
                region = patworks.doe.goalRegion(entry.Model, GridSize=5, IncludeRegionShare=false);
                state.Axes = region.Factors;
            end
            obj.CentreSetting = centreOf(schema, D.Runs(~D.Outside, :), obj.Constraint);
            models = cell(1, count);
            for r = 1:count
                models{r} = obj.fitted(D, r, specs{r}, grouped).Model;
            end
            state.Slice = obj.sliceThrough(state.Axes, obj.CentreSetting);
            for r = find(state.Goals == "target" & isnan(state.Targets))
                state.Targets(r) = obj.targetFrom(r, state.Limits(r, :), ...
                    models{r}.predict(obj.CentreSetting));
            end
        end

        function first = firstModel(obj, wanted)
            % The model asked for: the option, else that of the plan ([] without).
            first = [];
            if wanted ~= ""
                first = wanted;
            elseif ~isempty(obj.PlanTerms)
                first = obj.namedModel(obj.PlanTerms);
            elseif obj.PlanModel ~= ""
                first = obj.PlanModel;
            end
        end

        function [specs, refusal] = chooseModels(obj, D, grouped, wanted)
            % The first model of each response that its runs in D can estimate.
            % REFUSAL says why the groups of runs cannot be accounted for.
            count = size(D.Y, 2);
            specs = cell(1, count);
            refusal = "";
            first = obj.firstModel(wanted);
            smaller = fliplr(obj.modelTypes());
            smaller = smaller(smaller ~= "purequadratic");
            limit = Inf;
            list = {};
            spare = zeros(1, 0);
            if ~isempty(first)
                limit = size(obj.termsOf(first), 1);
                list = {first};
                spare = 0;
            end
            for name = smaller
                if size(obj.termsOf(name), 1) < limit
                    list{end+1} = name; %#ok<AGROW>
                    spare(end+1) = 1; %#ok<AGROW> a run left to judge the scatter
                end
            end
            list{end+1} = "linear";
            spare(end+1) = 0;
            for r = 1:count
                numRuns = nnz(~isnan(D.Y(:, r)));
                for k = 1:numel(list)
                    if numRuns < size(obj.termsOf(list{k}), 1) + spare(k) || numRuns == 0
                        continue
                    end
                    try
                        obj.fitted(D, r, list{k}, grouped);
                    catch problem
                        if ~startsWith(problem.identifier, 'patworks:doe:')
                            rethrow(problem);
                        end
                        if grouped && ~strcmp(problem.identifier, 'patworks:doe:RankDeficient')
                            refusal = string(problem.message);
                            return
                        end
                        continue
                    end
                    specs{r} = list{k};
                    break
                end
            end
        end

        % ---- models --------------------------------------------------------

        function names = modelTypes(obj)
            % Model types offered, the smallest first.
            names = ["linear" "interactions" "purequadratic" "quadratic"];
            if any(obj.Schema.Types == "mixture")
                names = ["linear" "quadratic"];
            end
        end

        function terms = termsOf(obj, spec)
            % Exponent rows of a model type, or SPEC itself.
            terms = spec;
            if isstring(spec)
                terms = obj.NamedTerms.(spec);
            end
        end

        function spec = namedModel(obj, terms)
            % The name of the model type with these terms, else TERMS.
            spec = terms;
            types = ["linear" "quadratic" "interactions" "purequadratic"];
            if obj.PlanModel ~= ""
                types = [obj.PlanModel, types];   % two types can be the same model
            end
            for name = types(ismember(types, obj.modelTypes()))
                if isequal(terms, obj.NamedTerms.(name))
                    spec = name;
                    return
                end
            end
        end

        function list = termList(obj, spec)
            % The terms the Model page lists: those of the quadratic model, of
            % the plan and of SPEC. Kept marks those of SPEC; Unit numbers the
            % terms that go together (the labels of a category), with one row
            % of Signature (exponent per factor) and one name per unit.
            schema = obj.Schema;
            current = obj.termsOf(spec);
            rows = obj.NamedTerms.quadratic;
            more = [obj.PlanTerms; current];
            if ~isempty(more)
                more = more(~ismember(more, rows, 'rows'), :);
                rows = [rows; unique(more, 'rows', 'stable')];
            end
            [~, info] = patworks.doe.modelMatrix(schema, obj.CentreSetting, Terms=rows);
            source = info.BasisFactorIndices;
            exponents = zeros(size(rows, 1), numel(schema.Names));
            for f = 1:numel(schema.Names)
                exponents(:, f) = sum(rows(:, source == f), 2);
                if schema.Types(f) == "categorical"
                    exponents(:, f) = min(exponents(:, f), 1);
                end
            end
            [signature, ~, unit] = unique(exponents, 'rows', 'stable');
            unitNames = strings(1, size(signature, 1));
            for u = 1:numel(unitNames)
                parts = strings(1, 0);
                for f = find(signature(u, :))
                    part = schema.Names(f);
                    if signature(u, f) > 1
                        part = part + "^" + signature(u, f);
                    end
                    parts(end+1) = part; %#ok<AGROW>
                end
                unitNames(u) = "Intercept";
                if ~isempty(parts)
                    unitNames(u) = strjoin(parts, ":");
                end
            end
            list = struct('Terms', rows, 'Names', reshape(info.TermNames, [], 1), ...
                'Kept', ismember(rows, current, 'rows'), 'Unit', unit, 'Signature', signature, ...
                'UnitNames', unitNames);
        end

        function entry = fitted(obj, D, r, spec, grouped)
            % The fit and the analysis of one response of D, made once.
            key = fitKey(r, spec, grouped, D.Key);
            if isKey(obj.Fits, key)
                entry = obj.Fits(key);
                return
            end
            use = ~isnan(D.Y(:, r));
            args = [specArgs(spec), groupArgs(D, use, grouped)];
            % A variance that is estimated as zero is said in the window.
            state = warning('off', 'patworks:doe:ZeroVarianceComponent');
            restore = onCleanup(@() warning(state)); %#ok<NASGU>
            model = patworks.doe.fitResponseSurface(obj.Schema, D.Runs(use, :), D.Y(use, r), args{:});
            entry = struct();
            entry.Model = model;
            entry.Analysis = model.analyze(ResponseNames=D.Names(r));
            % Predictions at the runs for an average block, as on the map: with
            % fixed blocks FittedResponse has the effect of each block in it.
            entry.AtRuns = model.predict(D.Runs(use, :));
            entry.Use = use;
            entry.Key = string(key);
            values = D.Y(use, r);
            entry.IsConstant = max(values) - min(values) <= 1e-12*max(abs(values));
            entry.IsMixed = model.ErrorStructure.Type == "mixed";
            entry.HasRange = entry.IsMixed || model.DFE > 0;
            % A fit that passes through every run has runs to spare and still
            % no scatter to judge by.
            entry.HasError = any(~isnan(entry.Analysis.Coefficients.StandardError));
            obj.Fits(key) = entry;
            obj.Counters.Fits = obj.Counters.Fits + 1;
        end

        function tf = hasRanges(~, view, state)
            % Can the range of a new run be given for every response with limits?
            limited = any(isfinite(state.Limits), 2).';
            has = cellfun(@(entry) entry.HasRange, view.Entries);
            tf = all(has(limited));
        end

        function [predicted, lower, upper, newRunError] = predictionsAt(~, setting, models)
            % Prediction, range and standard error of one new run per response.
            [predicted, lower, upper, newRunError] = deal(NaN(1, numel(models)));
            for r = 1:numel(models)
                [predicted(r), lower(r), upper(r), details] = models{r}.predict(setting, Interval="prediction");
                newRunError(r) = details.StandardError(1);
            end
        end

        % ---- goals and settings --------------------------------------------

        function key = goalsKey(~, state)
            key = char(strjoin([modelsKey(state), strjoin(state.Goals, ","), numberKey(state.Limits), ...
                numberKey(state.Targets), numberKey(state.Importance), state.Require], "|"));
        end

        function [best, isMissing] = knownBest(obj, state)
            % The best setting for these goals and models when it was searched
            % before. [] without a goal, and when it IsMissing.
            best = [];
            isMissing = false;
            if all(state.Goals == "none")
                return
            end
            key = obj.goalsKey(state);
            isMissing = ~isKey(obj.Bests, key);
            if ~isMissing
                best = obj.Bests(key);
            end
        end

        function best = searchBest(obj, state, models)
            % findBestSetting for these goals and models.
            args = {'Goals', state.Goals, 'Limits', state.Limits};
            if any(state.Goals == "target")
                args = [args, {'Targets', state.Targets}];
            end
            if any(state.Importance ~= 1)
                args = [args, {'Importance', state.Importance}];
            end
            best = patworks.doe.findBestSetting(models, args{:}, Require=state.Require, ...
                ConstraintFcn=obj.Constraint);
            obj.Bests(obj.goalsKey(state)) = best;
            obj.Counters.Searches = obj.Counters.Searches + 1;
        end

        function finishSearch(obj)
            % The search that apply put off, and what shows its setting.
            if ~obj.View.IsSearching
                return
            end
            view = obj.View;
            try
                view.Best = obj.searchBest(obj.State, view.Models);
            catch problem
                view.SearchProblem = string(problem.message);
            end
            view.IsSearching = false;
            obj.View = obj.withSetting(view, obj.State);
            if obj.hasWindow()
                obj.syncControls();
                if obj.Page == "goals"
                    obj.drawMap(obj.View.Region, obj.State);
                    obj.drawBest();
                end
            end
        end

        function view = withSetting(obj, view, state)
            % The setting the plots mark: your own, the best one, or the
            % middle. While the best one is searched, that of before.
            if istable(state.Setting)
                view.Setting = state.Setting;
                view.Source = "own";
            elseif ~isempty(view.Best)
                view.Setting = view.Best.Setting;
                view.Source = "best";
            else
                view.Setting = obj.CentreSetting;
                view.Source = "centre";
                if view.IsSearching
                    view.Source = "searching";
                    if isfield(obj.View, 'Setting')
                        view.Setting = obj.View.Setting;
                    end
                end
            end
            [predicted, lower, upper, view.NewRunError] = obj.predictionsAt(view.Setting, view.Models);
            view.SettingPrediction = struct('Predicted', predicted, 'Lower', lower, 'Upper', upper);
        end

        function region = regionFor(obj, state, models)
            % goalRegion for the map, without the share of all settings.
            region = [];
            if all(obj.Schema.Types == "categorical")
                return
            end
            region = patworks.doe.goalRegion(models, Limits=state.Limits, Factors=state.Axes, ...
                Fixed=state.Slice, Require=state.Require, ConstraintFcn=obj.Constraint, ...
                IncludeRegionShare=false);
            obj.Counters.Regions = obj.Counters.Regions + 1;
        end

        function share = shareFor(obj, state, models)
            % The share of all settings that keep the limits. It does not depend
            % on the slice, so it is computed once per set of limits.
            key = char(strjoin([modelsKey(state), numberKey(state.Limits), state.Require], "|"));
            if isKey(obj.Shares, key)
                share = obj.Shares(key);
                return
            end
            region = patworks.doe.goalRegion(models, Limits=state.Limits, Require=state.Require, ...
                ConstraintFcn=obj.Constraint, GridSize=5);
            share = struct('RegionShare', region.RegionShare, 'NumRegionPoints', region.NumRegionPoints);
            obj.Shares(key) = share;
            obj.Counters.Shares = obj.Counters.Shares + 1;
        end

        function reason = chanceReason(obj)
            % Why the map cannot show the chance ("" = it can).
            state = obj.State;
            entries = obj.View.Entries;
            reason = "";
            if ~any(isfinite(state.Limits), 'all')
                reason = "The chance needs at least one limit.";
            elseif any(cellfun(@(entry) entry.IsMixed, entries))
                reason = "The chance is not computed for runs that were made in groups.";
            elseif ~all(cellfun(@(entry) entry.HasRange, entries))
                reason = "No runs are left to judge the scatter, so there is no chance to compute.";
            elseif isempty(obj.View.Region) || numel(state.Axes) ~= 2
                reason = "The chance needs a map of two factors.";
            end
        end

        function [models, joint, together] = chanceModels(obj, state, view)
            % One joint fit when all responses have the same terms and runs:
            % their scatter is then taken together, as in the runs. Not when
            % the runs cannot show how the responses vary together.
            models = view.Models;
            together = numel(models) > 1 && ...
                all(cellfun(@(spec) isequal(spec, state.Models{1}), state.Models)) && ...
                all(cellfun(@(entry) isequal(entry.Use, view.Entries{1}.Use), view.Entries));
            joint = together || isscalar(models);
            if together
                D = obj.dataOf(state);
                use = view.Entries{1}.Use;
                args = [specArgs(state.Models{1}), groupArgs(D, use, state.Grouped)];
                fit = patworks.doe.fitResponseSurface(obj.Schema, D.Runs(use, :), D.Y(use, :), args{:});
                if hasJointScatter(fit)
                    models = fit;
                else
                    together = false;
                    joint = false;
                end
            end
        end

        function chance = chanceNow(obj)
            % designSpaceMC for the map, and which of its points can be run.
            state = obj.State;
            region = obj.View.Region;
            key = char(strjoin([modelsKey(state), numberKey(state.Limits), strjoin(state.Axes, ","), ...
                structCode(region.Fixed)], "|"));
            if isKey(obj.Chances, key)
                chance = obj.Chances(key);
                return
            end
            [models, joint] = obj.chanceModels(state, obj.View);
            result = patworks.doe.designSpaceMC(models, state.Limits, PlotFactors=region.Factors, ...
                FixedValues=region.Fixed, NumSimulations=obj.NumSimulations, ...
                ResponseNames=obj.ResponseNames, Seed=2300);
            result.Joint = joint;
            % designSpaceMC knows no constraint: the same grid of goalRegion does.
            mask = patworks.doe.goalRegion(obj.View.Models, Factors=state.Axes, Fixed=state.Slice, ...
                GridSize=size(result.Grid1, 1), ConstraintFcn=obj.Constraint, IncludeRegionShare=false);
            chance = struct();
            chance.Result = result;
            chance.Feasible = mask.Feasible & result.Feasible;
            obj.Chances(key) = chance;
            obj.Counters.Chances = obj.Counters.Chances + 1;
        end

        function target = defaultTarget(obj, r, limits)
            target = obj.targetFrom(r, limits, obj.View.SettingPrediction.Predicted(r));
        end

        function target = targetFrom(~, ~, limits, predicted)
            % A first target: the prediction in three digits, or the middle of
            % the limits when it lies outside them.
            target = str2double(sprintf('%.3g', predicted));
            if target > limits(1) && target < limits(2)
                return
            end
            if all(isfinite(limits))
                target = mean(limits);
            elseif isfinite(limits(1))
                target = limits(1) + max(0.01*abs(limits(1)), 0.01);
            else
                target = limits(2) - max(0.01*abs(limits(2)), 0.01);
            end
        end

        function slice = sliceThrough(obj, axes, setting)
            % The values of the factors that are not on the map, from SETTING.
            % One part of a mixture takes the remainder and is not in SLICE.
            schema = obj.Schema;
            slice = struct();
            free = freeFactors(schema, axes);
            for f = free
                slice.(schema.Names(f)) = setting.(schema.Names(f));
            end
            for f = free(schema.Types(free) == "mixture")
                % Room for the parts on the map (their sum must stay above 0).
                name = schema.Names(f);
                range = sliceRange(schema, axes, slice, f);
                slice.(name) = min(max(slice.(name), range(1)), range(2));
            end
        end

        function [state, elapsed] = followBest(obj, state)
            % A map that goes through the setting in force goes through the new
            % best one as well. A slice the user chose stays, and with many
            % factors the search comes after the plots. ELAPSED: the seconds it took.
            elapsed = 0;
            if ~ismember(obj.View.Source, ["best" "centre"]) || istable(state.Setting) || ...
                    numel(obj.Schema.Names) >= obj.SearchLater || ...
                    obj.awayText(obj.View.Setting, obj.State) ~= ""
                return
            end
            setting = obj.CentreSetting;
            if any(state.Goals ~= "none")
                stopwatch = tic;                       % all of it is kept for apply
                [best, isMissing] = obj.knownBest(state);
                if isMissing
                    count = numel(obj.ResponseNames);
                    D = obj.dataOf(state);
                    entries = cell(1, count);
                    for r = 1:count
                        entries{r} = obj.fitted(D, r, state.Models{r}, state.Grouped);
                    end
                    if state.Require == "interval" && ~obj.hasRanges(struct('Entries', {entries}), state)
                        return                         % apply refuses it and says why
                    end
                    best = obj.searchBest(state, cellfun(@(entry) entry.Model, entries, UniformOutput=false));
                end
                elapsed = toc(stopwatch);
                setting = best.Setting;
            end
            state.Slice = obj.sliceThrough(state.Axes, setting);
        end

        function slice = slicedAt(obj, state, name, value)
            % STATE.Slice with VALUE for factor NAME, checked.
            schema = obj.Schema;
            slice = state.Slice;
            name = string(name);
            if isempty(fieldnames(slice))
                error('patworks:app:OptionValue', 'Every factor is on the map already.');
            elseif ~isfield(slice, name)
                error('patworks:app:OptionValue', 'The map can be moved along: %s.', ...
                    strjoin(string(fieldnames(slice)), ", "));
            end
            f = find(schema.Names == name, 1);
            if schema.Types(f) == "categorical"
                if ~(ischar(value) || isStringScalar(value)) || ~ismember(string(value), schema.Levels{f})
                    error('patworks:app:OptionValue', '%s is one of: %s.', name, strjoin(schema.Levels{f}, ", "));
                end
                slice.(name) = string(value);
                return
            end
            range = sliceRange(schema, state.Axes, slice, f);
            slack = 1e-9*diff(schema.Bounds(f, :));
            if ~isnumeric(value) || ~isscalar(value) || ~(value >= range(1) - slack && value <= range(2) + slack)
                error('patworks:app:OptionValue', '%s can go from %.6g to %.6g here.', name, range(1), range(2));
            end
            slice.(name) = min(max(double(value), range(1)), range(2));
        end

        function setting = checkedSetting(obj, setting)
            % A table with one row, the factors in order, inside the region.
            schema = obj.Schema;
            if isstruct(setting) && isscalar(setting)
                setting = struct2table(setting, AsArray=true);
            end
            if ~istable(setting) || height(setting) ~= 1 || ...
                    ~all(ismember(schema.Names, string(setting.Properties.VariableNames)))
                error('patworks:app:OptionValue', 'A setting is a table with one row and the columns %s.', ...
                    strjoin(schema.Names, ", "));
            end
            values = struct();
            for f = 1:numel(schema.Names)
                name = schema.Names(f);
                if schema.Types(f) == "categorical"
                    values.(name) = string(setting.(name));
                else
                    values.(name) = double(setting.(name));
                end
            end
            setting = settingTable(schema, values);
            schema.encode(setting);
            if ~patworks.doe.internal.feasibleRuns(obj.Constraint, setting)
                error('patworks:app:OptionValue', '%s cannot be run: it breaks the limit on the settings.', ...
                    obj.settingText(setting));
            end
        end

        function [setting, reason] = settingAt(obj, x, y)
            % The setting of a point of the map, in steps that can be set.
            schema = obj.Schema;
            state = obj.State;
            region = obj.View.Region;
            setting = [];
            reason = "";
            if isempty(region)                       % only categories: the nearest label
                name = state.Axes(1);
                levels = schema.Levels{schema.Names == name};
                at = round(x);
                if ~(at >= 1 && at <= numel(levels))
                    reason = "Click near one of the labels.";
                    return
                end
                values = state.Slice;
                values.(name) = levels(at);
                [setting, reason] = obj.allowedSetting(values);
                return
            end
            step = patworks.doe.internal.roundingStep(schema, []);
            values = region.Fixed;
            [~, on] = ismember(state.Axes, schema.Names);
            if numel(on) == 3
                total = 1;
                for f = setdiff(find(schema.MixtureGroups == schema.MixtureGroups(on(1))), on)
                    total = total - values.(schema.Names(f));
                end
                third = y/(sqrt(3)/2);
                second = x - third/2;
                bounds = schema.Bounds(on, :).';
                point = total*[1 - second - third, second, third];
                if any(point < bounds(1, :) - step(on) | point > bounds(2, :) + step(on))
                    reason = "That point is outside the region studied.";
                    return
                end
                point = [0, roundTo(point(2:3), step(on(2:3)))];
                point = min(max(point, bounds(1, :)), bounds(2, :));
                point(1) = round(total - point(2) - point(3), 12);
                slack = 1e-11;
            else
                bounds = schema.Bounds(on, :).';
                point = [x, y];
                point = roundTo(point(1:numel(on)), step(on));
                slack = step(on);
            end
            if any(point < bounds(1, :) - slack | point > bounds(2, :) + slack | isnan(point))
                reason = "That point is outside the region studied.";
                return
            end
            point = min(max(point, bounds(1, :)), bounds(2, :));
            for k = 1:numel(on)
                values.(schema.Names(on(k))) = point(k);
            end
            [values, blendable] = closed(schema, values, state.Axes);
            if ~blendable
                reason = "The parts of the mixture cannot add up to 1 there.";
                return
            end
            [setting, reason] = obj.allowedSetting(values);
        end

        function [setting, reason] = allowedSetting(obj, values)
            % The setting of a struct of values, or [] and why it cannot be run.
            reason = "";
            try
                setting = obj.checkedSetting(settingTable(obj.Schema, values));
            catch problem
                setting = [];
                reason = string(problem.message);
            end
        end

        function edit(obj, action, candidate, elapsed)
            % One change the user can undo. The clicked point goes with it.
            % ELAPSED: seconds already spent on computing CANDIDATE.
            if nargin < 4
                elapsed = 0;
            end
            if isequaln(candidate, obj.State)
                obj.Proposal = [];
                obj.refreshView(action, 0, obj.SelectBudgetMs);
                return
            end
            obj.transact(action, candidate, Elapsed=elapsed);
            obj.finishSearch();              % done already, unless the window is gone
            if ~isempty(obj.Proposal)
                obj.Proposal = [];
                obj.syncControls();
                obj.drawProposal(obj.State);
            end
        end

        function r = responseIndex(obj, response)
            % The number of a response given by name or number.
            r = 0;
            if isnumeric(response) && isscalar(response) && ismember(response, 1:numel(obj.ResponseNames))
                r = double(response);
            elseif ischar(response) || isStringScalar(response)
                found = find(obj.ResponseNames == string(response), 1);
                if ~isempty(found)
                    r = found;
                end
            end
            if r == 0
                error('patworks:app:Response', 'The responses are: %s.', strjoin(obj.ResponseNames, ", "));
            end
        end

        % ---- generated code ------------------------------------------------

        function names = scriptNames(obj)
            % The variables of the experiment as the script names them, with
            % the lines that make or rename them.
            D = obj.Given;
            assigned = ["models" "analysis" "limits" "region" "best" "setting" "predicted" "lower" "upper" ...
                "use" "joint" "chance" "confirmation" "confirmedAt" "measured" "allowed" "allowedWith" ...
                "allPlan" "oldResults" "newRuns" "newResults" "allResults" "usedResults" "smooth" "next"];
            lines = D.Preamble;
            if ~isempty(lines)
                lines(end+1) = "";
            end
            names = struct();
            [names.Plan, lines] = patworks.app.internal.scriptName(D.PlanName, lines, assigned);
            [names.Results, lines] = patworks.app.internal.scriptName(D.ResultsName, lines, assigned);
            if D.Kind == "runs"
                [runs, lines] = patworks.app.internal.scriptName(D.RunsName, lines, assigned);
                names.Schema = names.Plan;
                names.Runs = [runs, runs + "(use, :)"];
                if ~isempty(D.RunColumns)
                    columns = stringCode(D.RunColumns);
                    names.Runs = [runs + "(:, " + columns + ")", runs + "(use, " + columns + ")"];
                end
            else
                names.Schema = names.Plan + ".Schema";
                names.Runs = names.Plan + "." + D.RunsField + ["", "(use, :)"];
            end
            for name = ["Forms" "Columns" "Wrap"]        % how a response is taken from names.Results
                names.(name) = D.(name);
            end
            names.Constraint = "";
            if D.ConstraintFromPlan
                names.Constraint = names.Plan + ".Region.ConstraintFcn";       % of the plan as it was given
            end
            if D.PlanRead
                % The sheet says which runs count and at which settings.
                lines = [lines, "[measured, ~, allPlan] = patworks.doe.joinResults(" + names.Plan + ", " + ...
                    names.Results + ", ...", "    ResponseNames=" + stringCode(D.Columns) + ");"];
                names.Results = "measured";
                names.Plan = "allPlan";
                names.Runs = "allPlan.MadeRuns" + ["", "(use, :)"];
            elseif D.Joined
                lines(end+1) = "measured = patworks.doe.joinResults(" + names.Plan + ", " + names.Results + ...
                    ", ResponseNames=" + stringCode(D.Columns) + ");";
                names.Results = "measured";
            end
            if ~isempty(obj.Constraint) && ~D.ConstraintFromPlan
                names.Constraint = "allowed";
                lines = [lines, handleCode(obj.Constraint)];
            end
            [names, lines] = obj.roundCode(names, lines);
            names.Record = names;                        % with the runs outside a bound
            outside = find(obj.dataOf(obj.State).Outside);
            if ~isempty(outside)
                lines = [lines, "% Runs made outside the range studied, for which these models do not hold", ...
                    "usedResults = " + obj.resultsCode(names, strings(1, 0)) + ";", ...
                    "usedResults{" + numericCode(outside.') + ", :} = NaN;", ""];
                names = asTable(names, "usedResults", obj.ResponseNames);
            end
            names.Lines = lines;
        end

        function [names, lines] = roundCode(obj, names, lines)
            % The lines that add the rounds to the plan and the results, as
            % withRounds does it, and the names from then on.
            D = obj.Given;
            rounds = obj.State.Rounds;
            if isempty(rounds)
                return
            end
            lines = [lines, "", "% Runs added in the window"];
            [record, more] = obj.recordCode(names);
            lines = [lines, more];
            plan = record.Plan;
            old = record.Results;
            for k = 1:numel(rounds)
                entry = rounds(k);
                lines(end+1) = "newRuns = " + columnsCode(entry.Settings) + ";"; %#ok<AGROW>
                if ~isempty(entry.Question)
                    lines = [lines, suggestionCode("newRuns", "newRuns", entry.Question, entry.StopChance, ...
                        entry.Kinds)]; %#ok<AGROW>
                end
                text = "allPlan = patworks.doe.addRuns(" + plan + ", newRuns, Type=" + quoted(entry.Type);
                plan = "allPlan";
                if ~isempty(entry.Block)
                    text = text + ", Block=" + valueCode(entry.Block);
                end
                if ~entry.Randomize
                    text = text + ", Randomize=false";
                end
                keeps = obj.keepsCondition(entry);
                if ~keeps
                    text = text + ", ConstraintFcn=@(t) true(height(t), 1)";
                elseif k == 1 && ~isempty(obj.Constraint) && ~D.ConstraintFromPlan
                    text = text + ", ConstraintFcn=" + names.Constraint;
                end
                if entry.Note ~= ""
                    text = text + ", ..." + newline + "    Note=" + quoted(oneLine(entry.Note));
                end
                lines(end+1) = text + ");"; %#ok<AGROW>
                if ~keeps
                    lines = [lines, "% They were planned under another condition than the one of now", ...
                        "allPlan.Region.ConstraintFcn = " + names.Constraint + ";", ...
                        "allPlan.Diagnostics = patworks.doe.diagnostics(allPlan);"]; %#ok<AGROW>
                    if obj.dataOf(obj.State).Plan.Provenance.Family == "given"
                        lines(end+1) = "allPlan.Provenance.ConstraintFunction = string(func2str(" + ...
                            names.Constraint + "));"; %#ok<AGROW>
                    end
                end
                if ~isempty(entry.Predicted)
                    lines = [lines, "allPlan.History(end).Predicted = " + plainCode(entry.Predicted) + ";", ...
                        "allPlan.History(end).Covariance = " + plainCode(entry.Covariance) + ";"]; %#ok<AGROW>
                end
            end
            ids = obj.dataOf(obj.State).Plan.RunIDs(D.NumGiven+1:end);
            lines = [lines, "newResults = " + columnsCode(roundResults(obj.Schema, rounds, ids, D.Names)) + ";", ...
                "[allResults, ~, allPlan] = patworks.doe.joinResults(allPlan, {" + old + ", newResults}, ...", ...
                "    ResponseNames=" + stringCode(D.Names) + ");", ""];
            names.Plan = "allPlan";
            names.Runs = "allPlan.MadeRuns" + ["", "(use, :)"];
            names = asTable(names, "allResults", D.Names);
        end

        function [record, lines] = recordCode(obj, names)
            % The names of the plan and of the results of all runs in the
            % script (Plan, Runs, Results), as recordOf gives them for the
            % present state, and the lines that make them from NAMES.
            D = obj.Given;
            lines = strings(1, 0);
            record = struct('Plan', names.Plan, 'Runs', names.Plan + "." + D.RunsField, 'Results', names.Results);
            if names.Results == "allResults"
                record.Runs = names.Plan + ".MadeRuns";
                return                                   % rounds were added: all is made
            end
            if D.Kind == "runs"
                block = "";
                if ~isempty(D.Blocks)
                    block = ", Block=" + numericCode(D.Blocks);
                end
                lines(end+1) = "allPlan = patworks.doe.addRuns(" + names.Plan + ", " + names.Runs(1) + block + ...
                    ", Randomize=false);";
                record.Plan = "allPlan";
                record.Runs = "allPlan.MadeRuns";
            elseif ~isempty(D.BlockLabels)
                if names.Plan ~= "allPlan"
                    lines(end+1) = "allPlan = " + names.Plan + ";";
                end
                lines(end+1) = "allPlan.Blocks = " + numericCode(D.BlockLabels) + ";";
                record.Plan = "allPlan";
                record.Runs = "allPlan." + D.RunsField;
            end
            if obj.replacesCondition()
                if record.Plan ~= "allPlan"
                    lines(end+1) = "allPlan = " + names.Plan + ";";
                end
                lines(end+1) = "allPlan.Region.ConstraintFcn = " + names.Constraint + ";";
                record.Plan = "allPlan";
                record.Runs = "allPlan." + D.RunsField;
            end
            if ~D.IsSheet
                record.Results = "oldResults";
                lines(end+1) = "oldResults = " + obj.resultsCode(names, record.Plan + ".RunIDs") + ";";
            end
        end

        function lines = smoothCode(obj, record, target)
            % The comparison of new runs with the smooth model, as in compared.
            confirm = obj.State.Confirm;
            used = smoothNames(confirm);
            [isUsed, order] = smoothOrder(obj.ResponseNames, used);
            lines = "smooth = patworks.doe.GaussianProcessModel(" + record.Plan + ".Schema, " + record.Runs + ...
                ", ..." + newline + "    " + record.Results + "{:, " + stringCode(used) + "}, Blocks=" + ...
                record.Plan + ".Blocks, ResponseNames=" + stringCode(used) + ");";
            parts = "smooth";
            if ~all(isUsed)
                parts = "{smooth, " + strjoin("models{" + find(~isUsed) + "}", ", ") + "}";
            end
            lines(end+1) = "confirmation = patworks.doe.confirmRuns(" + parts + ", " + target + ", " + ...
                numericCode(confirm.Values(:, order)) + ", ..." + newline + "    ResponseNames=" + ...
                stringCode(obj.ResponseNames(order)) + ");";
            if ~all(isUsed)
                back(order) = 1:numel(order);
                lines(end+1) = "confirmation = confirmation(" + numericCode(back) + ", :);";
            end
        end

        function lines = nextCode(obj, names, record)
            % The call of suggestRuns whose answer the page Next runs shows. When
            % results were read since, or the condition is another one, no
            % call gives this answer: then the runs are written out, with what
            % addRuns takes of the answer.
            next = obj.State.Next;
            ask = next.Ask;
            answer = obj.answerOf(obj.State);
            if ask.Runs ~= roundsKey(obj.State) || ask.Condition ~= obj.conditionStamp()
                lines = ["", "% The runs of the page Next runs. They were suggested before the last results", ...
                    "% were read; suggestRuns can give others now."];
                if ask.Runs == roundsKey(obj.State)
                    lines(2:3) = ["% The runs of the page Next runs. They were suggested in a window that may have", ...
                        "% had another condition on the settings; suggestRuns can give others now."];
                end
                if height(next.Settings) == 0
                    lines(end+1) = "next = [];   % there was no run to make";
                else
                    lines = [lines, suggestionCode("next", columnsCode(next.Settings), answer.Question, ...
                        answer.Stop.Chance, answer.Details.Kind)];
                end
                return
            end
            text = "next = patworks.doe.suggestRuns(" + record.Plan + ", " + record.Results + ", Goals=" + ...
                stringCode(ask.Goals) + ", ..." + newline + "    Limits=" + numericCode(ask.Limits);
            if any(ask.Goals == "target")
                text = text + ", Targets=" + numericCode(ask.Targets);
            end
            if any(ask.Importance ~= 1)
                text = text + ", Importance=" + numericCode(ask.Importance);
            end
            text = text + ", NumRuns=" + ask.NumRuns;
            if any(~isnan(ask.Worth))
                text = text + ", WorthwhileGain=" + numericCode(ask.Worth);
            end
            text = text + ", ..." + newline + "    ResponseNames=" + stringCode(obj.ResponseNames) + ...
                ", ResponseUnits=" + stringCode(obj.Units);
            if ~isempty(obj.Constraint)
                text = text + ", ConstraintFcn=" + names.Constraint;
            end
            lines = ["", "% Which runs to make next (this can take a minute)", text + ");"];
            for k = 1:height(next.Settings)
                if ~isequaln(next.Settings(k, :), answer.Settings(k, :))
                    lines(end+1) = "next.Settings(" + k + ", :) = " + tableCode(next.Settings(k, :)) + ...
                        ";   % changed by hand"; %#ok<AGROW>
                end
            end
        end

        function text = resultsCode(obj, names, runIDs)
            % The results as a table in the script, after a column RunID (the
            % code RUNIDS) when that is given.
            columns = runIDs;
            for r = 1:numel(obj.ResponseNames)
                columns(end+1) = obj.responseCode(r, names, false); %#ok<AGROW>
            end
            labels = obj.ResponseNames;
            if ~isempty(runIDs)
                labels = ["RunID", labels];
            end
            text = "table(" + strjoin(columns, ", ") + ", ..." + newline + "    VariableNames=" + ...
                stringCode(labels) + ")";
        end

        function text = responseCode(~, r, names, subset)
            % The results of one response in the script (SUBSET: of the runs use).
            base = names.Results;
            rows = "";
            if subset
                rows = "(use)";
            end
            switch names.Forms(r)
                case "table"
                    text = base + "." + fieldCode(names.Columns(r)) + rows;
                case "matrix"
                    text = base + "(:, " + names.Columns(r) + ")";
                    if subset
                        text = base + "(use, " + names.Columns(r) + ")";
                    end
                case "row"
                    text = "reshape(" + base + rows + ", [], 1)";
                otherwise
                    text = base + rows;
            end
            if names.Wrap(r)
                text = "double(" + text + ")";
            end
        end

        function text = groupCode(obj, use, grouped, names)
            % WholePlots and Blocks of a fit in the script, "" without groups.
            D = obj.dataOf(obj.State);
            text = "";
            if ~grouped
                return
            end
            rows = "";
            if ~all(use)
                rows = "(use)";
            end
            if ~isempty(D.WholePlots)
                labels = numericCode(D.WholePlots(use));
                if D.PlotsFromPlan
                    labels = names.Plan + ".WholePlots" + rows;
                end
                text = text + ", ..." + newline + "    WholePlots=" + labels;
            end
            if blocksUsed(D, use)
                labels = numericCode(D.Blocks(use));
                if D.BlocksFromPlan
                    labels = names.Plan + ".Blocks" + rows;
                end
                text = text + ", ..." + newline + "    Blocks=" + labels + ", BlockEffects=" + quoted(D.BlockEffects);
            end
        end

        function lines = chanceCode(obj, state, names)
            % designSpaceMC for the map, with one joint fit where that is right.
            [~, joint, together] = obj.chanceModels(state, obj.View);
            lines = ["", "% Chance that a new run meets every limit"];
            target = "models";
            if together
                use = obj.View.Entries{1}.Use;
                whole = all(use);
                if ~whole
                    lines(end+1) = "use = ~isnan(" + obj.responseCode(1, names, false) + ");";
                end
                columns = strings(1, numel(obj.ResponseNames));
                for r = 1:numel(columns)
                    columns(r) = obj.responseCode(r, names, ~whole);
                end
                lines(end+1) = "joint = patworks.doe.fitResponseSurface(" + names.Schema + ", " + ...
                    names.Runs(1 + ~whole) + ", ..." + newline + "    [" + strjoin(columns, ", ") + "], " + ...
                    modelCode(state.Models{1}) + obj.groupCode(use, state.Grouped, names) + ");";
                target = "joint";
            end
            lines(end+1) = "chance = patworks.doe.designSpaceMC(" + target + ...
                ", limits, PlotFactors=region.Factors, ..." + newline + ...
                "    FixedValues=region.Fixed, NumSimulations=" + obj.NumSimulations + ...
                ", ResponseNames=" + stringCode(obj.ResponseNames) + ", Seed=2300);";
            note = "false;   % assumes the scatter of one response is independent of the others";
            if joint
                note = "true;   % the scatter of the responses taken together";
            end
            lines(end+1) = "chance.Joint = " + note;
        end

        % ---- texts -----------------------------------------------------------

        function text = withUnit(obj, value, r)
            % "89.3 %": a value of response R in four digits.
            text = shortNumber(value);
            if strlength(obj.Units(r)) > 0
                text = text + " " + obj.Units(r);
            end
        end

        function text = valueText(obj, name, value)
            % "Time 35 min": the value of a factor.
            schema = obj.Schema;
            f = find(schema.Names == name, 1);
            if schema.Types(f) == "categorical"
                text = name + " " + string(value);
                return
            end
            text = name + " " + sprintf("%.6g", value);
            unit = schema.Units(f);
            if ~ismissing(unit) && strlength(unit) > 0
                text = text + " " + unit;
            end
        end

        function text = settingText(obj, setting)
            % "Temperature 60 degC, pH 6.5, Time 40 min".
            names = obj.Schema.Names;
            parts = strings(1, numel(names));
            for f = 1:numel(names)
                parts(f) = obj.valueText(names(f), setting.(names(f)));
            end
            text = strjoin(parts, ", ");
        end

        function text = goalText(obj, state, r)
            % "as high as possible, at least 85 %".
            text = goalWord(state.Goals(r));
            text = lower(extractBefore(text, 2)) + extractAfter(text, 1);
            if state.Goals(r) == "target"
                text = text + " " + obj.withUnit(state.Targets(r), r);
            end
            limits = obj.limitsText(state, r);
            if limits ~= ""
                text = text + ", " + limits;
            end
        end

        function text = limitsText(obj, state, r)
            % "at least 85 %, at most 90 %", "" without limits.
            limits = state.Limits(r, :);
            parts = strings(1, 0);
            if isfinite(limits(1))
                parts(end+1) = "at least " + obj.withUnit(limits(1), r);
            end
            if isfinite(limits(2))
                parts(end+1) = "at most " + obj.withUnit(limits(2), r);
            end
            text = "";
            if ~isempty(parts)
                text = strjoin(parts, ", ");
            end
        end

        function text = newRunNote(obj)
            % For whom the range of a new run holds ("" = any new run).
            text = "";
            entry = obj.View.Entries{obj.Response};
            if entry.IsMixed
                text = "for a run in a new group";
                if entry.Model.ErrorStructure.BlockEffects == "fixed"
                    text = "for a new group, average block";
                end
            elseif entry.Model.ErrorStructure.Type == "fixed-blocks"
                text = "for an average block";
            end
        end

        function [text, kind] = bestNote(obj)
            % What to know about the setting in force, the gravest first.
            % KIND is "error", "warning" or "info".
            view = obj.View;
            state = obj.State;
            kind = "info";
            if view.Source == "centre"
                text = "Set a goal for at least one response. Shown is the middle of the region.";
                if view.SearchProblem ~= ""
                    kind = "error";
                    text = "No best setting: " + view.SearchProblem + " Shown is the middle of the region.";
                end
                return
            end
            if view.Source == "searching"
                text = "Searching the best setting ...";
                return
            end
            prediction = view.SettingPrediction;
            isInterval = state.Require == "interval";
            isOwn = view.Source == "own";
            [missed, outside, crossing, near, reach] = deal(strings(1, 0));
            for r = find(any(isfinite(state.Limits), 2).')
                limits = state.Limits(r, :);
                predicted = prediction.Predicted(r);
                name = obj.ResponseNames(r);
                words = obj.missText(r, limits, predicted, predicted);
                if words ~= ""
                    missed(end+1) = name + " " + words; %#ok<AGROW>
                end
                rangeWords = obj.missText(r, limits, prediction.Lower(r), prediction.Upper(r));
                if rangeWords ~= ""
                    outside(end+1) = name + " " + rangeWords; %#ok<AGROW>
                    reach(end+1) = name + " by up to " + obj.withUnit(max(limits(1) - prediction.Lower(r), ...
                        prediction.Upper(r) - limits(2)), r); %#ok<AGROW>
                    if words == ""
                        crossing(end+1) = name; %#ok<AGROW>
                        if min(abs(predicted - limits)) <= 0.1*view.NewRunError(r)
                            near(end+1) = name; %#ok<AGROW>
                        end
                    end
                end
            end
            broken = missed;
            if isInterval && ~isOwn
                broken = outside;
            end
            if ~isempty(broken)
                % The search does not prove that there is none: "was found".
                kind = "error";
                if isOwn
                    text = "Your setting misses a limit: " + strjoin(broken, ", ") + ".";
                elseif isInterval
                    text = "No setting was found that keeps every range inside. Closest: " + ...
                        obj.settingText(view.Setting) + "; range of " + strjoin(broken, ", ") + ".";
                else
                    text = "No setting was found that meets every limit. Closest: " + ...
                        obj.settingText(view.Setting) + "; " + strjoin(broken, ", ") + ".";
                end
                return
            elseif isOwn && isInterval && ~isempty(outside)
                kind = "warning";
                text = "At your setting the range of a new run crosses a limit: " + strjoin(reach, ", ") + ".";
                return
            end
            parts = strings(1, 0);
            unjudged = ~cellfun(@(entry) entry.HasRange, view.Entries);
            if any(unjudged)
                kind = "warning";
                text = "No runs are left to judge the scatter";
                if ~all(unjudged)
                    text = text + " of " + strjoin(obj.ResponseNames(unjudged), " and ");
                end
                parts = text + ": how far a new run can lie from this prediction is not known.";
            end
            if ~isempty(crossing)
                kind = "warning";
                parts = [parts, crossText(crossing, near)];
            end
            if isOwn
                words = "Your own setting";
                if ~isempty(view.Best)
                    words = words + "; Show best goes back to the one found";
                end
                parts = [parts, words + "."];
            else
                edges = obj.edgeFactors(view.Setting);
                if ~isempty(edges) && any(ismember(state.Goals, ["maximize" "minimize" "target"]))
                    parts = [parts, "At the edge of the range of " + strjoin(edges, ", ") + ...
                        ": better settings may lie outside the region studied."];
                end
                if kind == "info"        % there is room for four lines: warnings first
                    parts = [parts, scoreText(view.Best, obj.ResponseNames)];
                end
            end
            text = strjoin(parts, " ");
        end

        function text = missText(obj, r, limits, low, high)
            % "0.05 % too high": how far the values from LOW to HIGH of
            % response R leave its limits, "" when they do not.
            tolerance = 1e-9*max(1, abs(obj.View.SettingPrediction.Predicted(r)));
            text = "";
            if low < limits(1) - tolerance
                text = obj.withUnit(limits(1) - low, r) + " too low";
            elseif high > limits(2) + tolerance
                text = obj.withUnit(high - limits(2), r) + " too high";
            end
        end

        function names = edgeFactors(obj, setting)
            % The process factors that stand at an end of their range.
            schema = obj.Schema;
            names = strings(1, 0);
            for f = find(schema.Types == "continuous")
                bounds = schema.Bounds(f, :);
                if min(abs(setting.(schema.Names(f)) - bounds)) <= 1e-9*diff(bounds)
                    names(end+1) = schema.Names(f); %#ok<AGROW>
                end
            end
        end

        function text = fitNotes(obj, r)
            % What the Model page says about the model of response R. What the
            % user should act on starts with "Caution".
            entry = obj.View.Entries{r};
            D = obj.dataOf(obj.State);
            statistics = entry.Analysis.Statistics;
            parts = strings(1, 0);
            if ~isequal(obj.State.Models{r}, obj.StartModels{r})
                parts(end+1) = "Caution: Terms were chosen after seeing the data; p-values can be too small " + ...
                    "and ranges too narrow.";
                key = fitKey(r, obj.StartModels{r}, obj.State.Grouped, D.Key);
                if isKey(obj.Fits, key)
                    before = obj.Fits(key).Analysis.Statistics.PredictedR2;
                    if statistics.PredictedR2 < before - 0.01
                        parts(end+1) = "Caution: Predicted R² was " + shortNumber(before) + " with the terms " + ...
                            "at opening and is " + shortNumber(statistics.PredictedR2) + " now: this model " + ...
                            "predicts new runs less well.";
                    end
                end
            elseif obj.ModelNotes(r) ~= "" && D.Key == ""
                parts(end+1) = "Caution: " + obj.ModelNotes(r);
            elseif obj.ModelNotes(r) ~= ""
                parts(end+1) = "Caution: " + obj.ModelNotes(r) + " With the added runs you can try it again.";
            end
            if hasGroups(D) && ~obj.State.Grouped
                note = "Ranges assume independent runs.";
                if obj.GroupNote ~= ""
                    note = obj.GroupNote + " " + note;
                elseif ~hasGroups(obj.Given)
                    note = "Added runs were made on another day, and this model does not allow for that. " + ...
                        """Account for groups of runs"" switches it on.";
                end
                parts(end+1) = "Caution: " + note;
            end
            if any(D.Outside)
                parts(end+1) = "Caution: " + outsideText(D);
            end
            [note, misfit] = misfitText(entry);
            if misfit
                note = "Caution: " + note;
            end
            if note ~= ""
                parts(end+1) = note;
            end
            if statistics.PredictedR2 < statistics.R2 - 0.2
                parts(end+1) = "Caution: The model follows these runs better than it predicts new ones.";
            end
            if ~entry.HasRange
                parts(end+1) = "Caution: No runs are left to judge the scatter: no ranges, no p-values.";
            elseif ~entry.HasError
                parts(end+1) = "Caution: The model fits these runs exactly: no scatter to judge, no ranges, " + ...
                    "no p-values.";
            end
            notes = reshape(entry.Analysis.Notes, 1, []);
            said = ["(saturated)", "exactly, so there is no estimate of the error"];
            notes = notes(~contains(notes, said));               % said above in plain words
            if hasGroups(D)                                      % the groups are known already
                notes = replace(notes, " If factors were hard to change or runs fall into blocks, " + ...
                    "fit with WholePlots or Blocks.", "");
            end
            notes = replace(notes, "fit with WholePlots or Blocks.", "open this window with WholePlots or Blocks.");
            text = strjoin(["", parts, notes], newline);
            text = extractAfter(text, 1);
        end

        function text = statisticsText(obj, r)
            % The fit statistics of response R, one per line.
            entry = obj.View.Entries{r};
            s = entry.Analysis.Statistics;
            total = numel(entry.Use);
            lines = "Runs            " + nnz(entry.Use) + " of " + total;
            if entry.IsMixed
                [groups, runs] = scatterParts(entry.Model);
                lines = [lines, "Scatter groups  " + obj.withUnit(groups, r), ...
                    "Scatter runs    " + obj.withUnit(runs, r)];
                if any(entry.Model.VarianceComponents.AtZero)
                    lines(end+1) = "(one of them is estimated as 0)";
                end
            else
                lines = [lines, "Scatter         " + obj.withUnit(s.ResidualSD, r), ...
                    "Runs to spare   " + s.DFE, ...
                    "R²              " + shortNumber(s.R2), ...
                    "Predicted R²    " + shortNumber(s.PredictedR2)];
            end
            text = strjoin(lines, newline);
        end

        function text = summaryText(obj)
            % Two lines above the page buttons.
            D = obj.dataOf(obj.State);
            count = numel(obj.ResponseNames);
            runs = plural(height(D.Runs), "run");
            if height(D.Runs) > D.NumGiven
                runs = D.NumGiven + " + " + (height(D.Runs) - D.NumGiven) + " runs";
            end
            text = plural(numel(obj.Schema.Names), "factor") + " · " + runs + " · " + plural(count, "response");
            used = sum(~isnan(D.Y), 1);
            short = find(used < height(D.Runs));
            second = "Every run has its results";
            if ~isempty(short)
                second = strjoin(D.Names(short) + " " + used(short) + " of " + height(D.Runs) + " runs", ", ");
            end
            if D.Kind == "example"
                second = "Simulated example · " + lower(extractBefore(second, 2)) + extractAfter(second, 1);
            end
            if any(D.Outside)
                second = outsideText(D);
            end
            if ~isempty(obj.OpeningNotes)
                second = strjoin(obj.OpeningNotes, " ");
            end
            text = text + newline + second;
        end

        % ---- side bar --------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            schema = obj.Schema;
            side = obj.Layout.Sidebar;
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            side.Scrollable = 'on';   % many factors: one slider each
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};
            label = @(parent, text) uilabel(parent, 'Text', text, 'FontColor', T.Text);

            obj.UI.Summary = uilabel(side, 'Text', '', 'Tag', 'Summary', 'FontColor', T.MutedText, ...
                'VerticalAlignment', 'top');               % filled by syncControls
            obj.addSide(obj.UI.Summary, 34);
            names = ["goals" "model" "confirm" "next"];
            tips = ["Goals, the map and the best setting (1)", "The model of the response shown (2)", ...
                "New runs at the setting (3)", "Which runs to make next, and when to stop (4)"];
            pages = uigridlayout(side, [1 4], 'ColumnWidth', {'1x', '1x', '1x', '1x'}, plain{:});
            obj.UI.Pages = gobjects(1, 4);
            for k = 1:numel(names)
                obj.UI.Pages(k) = uibutton(pages, 'Text', pageTitle(names(k)), 'Tag', "Page:" + names(k), ...
                    'Tooltip', tips(k), 'UserData', names(k), ...
                    'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.showPage(names(k))));
            end
            obj.addSide(pages, row);

            % Goals page
            obj.addSide(T.heading(side, 'Goals (click a row to show that response)'), heading, "goals");
            obj.UI.Goals = uitable(side, 'Tag', 'GoalTable', 'RowName', {}, 'SelectionType', 'row', ...
                'Multiselect', 'off', 'FontSize', T.StatusFontSize, ...
                'ColumnName', {'Response', 'Goal', 'Limits'}, 'ColumnWidth', {'5x', '6x', '6x'}, ...
                'CellSelectionCallback', @(~, event) obj.guarded(@() obj.onGoalPicked(event)));
            obj.UI.MarkedGoal = [];
            obj.addSide(obj.UI.Goals, 30 + 22*min(max(numel(obj.ResponseNames), 2), 5), "goals");
            goalRow = uigridlayout(side, [1 4], 'ColumnWidth', {'fit', '1x', 'fit', 52}, plain{:});
            label(goalRow, 'Goal');
            codes = ["none" "maximize" "minimize" "target" "limit"];
            obj.UI.Goal = uidropdown(goalRow, 'Tag', 'Goal', 'Items', cellstr(goalWord(codes)), ...
                'ItemsData', cellstr(codes), 'Tooltip', 'What you want of the response shown', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setGoal(obj.Response, Goal=source.Value)));
            label(goalRow, 'Importance');
            obj.UI.Importance = uieditfield(goalRow, 'numeric', 'Tag', 'Importance', 'Value', 1, 'Limits', [0 Inf], ...
                'LowerLimitInclusive', 'off', 'UpperLimitInclusive', 'off', 'ValueDisplayFormat', '%.4g', ...
                'Tooltip', 'Weight of this goal against the others (1 = equal)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() ...
                obj.setGoal(obj.Response, Importance=source.Value)));
            obj.addSide(goalRow, row, "goals");
            limitRow = uigridlayout(side, [1 4], 'ColumnWidth', {'fit', '1x', 'fit', '1x'}, plain{:});
            label(limitRow, 'At least');
            obj.UI.Low = uieditfield(limitRow, 'text', 'Tag', 'LimitLow', ...
                'Tooltip', 'Lower limit of the response shown; empty = no limit', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onLimitsEdited()));
            label(limitRow, 'At most');
            obj.UI.High = uieditfield(limitRow, 'text', 'Tag', 'LimitHigh', ...
                'Tooltip', 'Upper limit of the response shown; empty = no limit', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onLimitsEdited()));
            obj.addSide(limitRow, row, "goals");
            targetRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            label(targetRow, 'Close to');
            obj.UI.Target = uieditfield(targetRow, 'text', 'Tag', 'Target', ...
                'Tooltip', 'The value the response should come close to', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setGoal(obj.Response, ...
                Target=typedNumber(source.Value, NaN))));
            obj.addSide(targetRow, row, "target");

            obj.addSide(T.heading(side, 'Map (tap it to try a setting)'), heading, "goals");
            colorRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            label(colorRow, 'Colour by');
            obj.UI.ColorBy = uidropdown(colorRow, 'Tag', 'ColorBy', ...
                'Items', cellstr([obj.ResponseNames, "Chance to meet every limit"]), ...
                'ItemsData', cellstr([obj.ResponseNames, "chance"]), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.colorBy(source.Value)));
            obj.addSide(colorRow, row, "goals");
            obj.buildMapAxes(side, plain, label);
            obj.UI.Sliders = struct();
            obj.UI.SliceFields = struct();
            for f = 1:numel(schema.Names)
                obj.buildSliceRow(side, plain, f);
            end
            buttonRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, plain{:});
            obj.UI.ShowBest = uibutton(buttonRow, 'Text', 'Show best', 'Tag', 'ShowBest', ...
                'Tooltip', 'Use the best setting and move the map through it (B)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.showBest()));
            obj.UI.UseSetting = uibutton(buttonRow, 'Text', 'Use my setting', 'Tag', 'UseSetting', ...
                'Tooltip', 'Take the point you clicked on the map', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.useSetting()));
            obj.addSide(buttonRow, row, "goals");

            % Model page
            obj.addSide(T.heading(side, 'Model of the response shown'), heading, "model");
            responseRow = uigridlayout(side, [1 2], 'ColumnWidth', {60, '1x'}, plain{:});
            label(responseRow, 'Response');
            obj.UI.Response = uidropdown(responseRow, 'Tag', 'Response', 'Items', cellstr(obj.ResponseNames), ...
                'ItemsData', cellstr(obj.ResponseNames), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.selectResponse(source.Value)));
            obj.addSide(responseRow, row, "model");
            modelRow = uigridlayout(side, [1 2], 'ColumnWidth', {60, '1x'}, plain{:});
            label(modelRow, 'Terms');
            obj.UI.Model = uidropdown(modelRow, 'Tag', 'Model', 'Items', {' '}, 'ItemsData', {'own'}, ...
                'Tooltip', 'The type of model; single terms are kept or left out in the table', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onModelChosen(source.Value)));
            obj.addSide(modelRow, row, "model");
            obj.UI.Grouped = uicheckbox(side, 'Text', 'Account for groups of runs', 'Tag', 'Grouped', ...
                'FontColor', T.Text, 'Tooltip', ['Runs made in one group (a whole plot, a day, a batch) ' ...
                'resemble each other; the ranges allow for it'], ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setGrouped(source.Value)));
            obj.addSide(obj.UI.Grouped, row, "groups");
            residualRow = uigridlayout(side, [1 2], 'ColumnWidth', {60, '1x'}, plain{:});
            label(residualRow, 'Residuals');
            obj.UI.Residuals = uidropdown(residualRow, 'Tag', 'ResidualView', ...
                'Items', {'In run order', 'Normal plot'}, 'ItemsData', {'order', 'normal'}, ...
                'Tooltip', 'The second plot of the residuals', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setResidualView(source.Value)));
            obj.addSide(residualRow, row, "model");
            obj.addSide(T.heading(side, 'Estimated from your runs'), heading, "model");
            obj.UI.Statistics = uilabel(side, 'Text', '', 'Tag', 'Statistics', 'FontColor', T.Text, ...
                'FontName', T.codeFont(), 'FontSize', T.CodeFontSize, 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.Statistics, 80, "model");
            obj.addSide(T.heading(side, 'Notes'), heading, "model");
            obj.UI.Notes = uitextarea(side, 'Value', {''}, 'Editable', 'off', 'Tag', 'Notes', ...
                'FontName', T.FontName, 'FontSize', T.StatusFontSize, 'FontColor', T.Text, ...
                'BackgroundColor', T.Sidebar, 'WordWrap', 'on');
            obj.addSide(obj.UI.Notes, 190, "model");

            % Confirm page
            obj.addSide(T.heading(side, 'Confirmation runs'), heading, "confirm");
            obj.UI.ConfirmAt = uilabel(side, 'Text', '', 'Tag', 'ConfirmSetting', 'FontColor', T.Text, ...
                'WordWrap', 'on', 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.ConfirmAt, T.wrappedHeight(repmat('n', 1, 14*numel(schema.Names) + 12)), "confirm");
            runRow = uigridlayout(side, [1 3], 'ColumnWidth', {'fit', 64, '1x'}, plain{:});
            label(runRow, 'New runs');
            obj.UI.NumRuns = uispinner(runRow, 'Tag', 'NumRuns', 'Limits', [1 99], 'Value', 3, ...
                'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d');
            obj.UI.Start = uibutton(runRow, 'Text', 'Plan these runs', 'Tag', 'StartConfirmation', ...
                'Tooltip', 'Make room for new runs at the setting in force; earlier values are dropped', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.startConfirmation(obj.UI.NumRuns.Value)));
            obj.addSide(runRow, row, "confirm");
            fileRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, plain{:});
            obj.UI.Save = uibutton(fileRow, 'Text', 'Save sheet...', 'Tag', 'SaveSheet', ...
                'Tooltip', 'Write a CSV file with one row per new run', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.saveFromDialog()));
            obj.UI.Read = uibutton(fileRow, 'Text', 'Read results...', 'Tag', 'ReadSheet', ...
                'Tooltip', 'Read the filled sheet; in MATLAB Online upload it first', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.readFromDialog()));
            obj.addSide(fileRow, row, "confirm");
            obj.addSide(T.heading(side, 'Verdict'), heading, "confirm");
            obj.UI.Verdict = uilabel(side, 'Text', '', 'Tag', 'Verdict', 'FontColor', T.Text, ...
                'WordWrap', 'on', 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.Verdict, 170, "confirm");
            obj.UI.AnotherDay = uicheckbox(side, 'Text', 'Made on another day', 'Tag', 'AnotherDay', ...
                'Value', true, 'FontColor', T.Text, 'Tooltip', ['Runs of one day can all lie a little higher or ' ...
                'lower. On: the new runs are a block of their own in the plan. Off: they belong to the block of ' ...
                'the last run']);
            obj.addSide(obj.UI.AnotherDay, row, "confirm");
            obj.UI.AddConfirmation = uibutton(side, 'Text', 'Add these runs to the data', ...
                'Tag', 'AddConfirmation', 'ButtonPushedFcn', @(~, ~) obj.guarded(@() ...
                obj.addConfirmation(AnotherDay=logical(obj.UI.AnotherDay.Value))));
            obj.addSide(obj.UI.AddConfirmation, row, "confirm");

            obj.buildNextSide(side, plain, label);

            part = tic;
            obj.buildPlots();
            obj.openingPhase("plots", part);      % part of "side bar and controls"
            obj.layoutSidebar();
        end

        function buildNextSide(obj, side, plain, label)
            % The side bar of the page Next runs.
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            obj.addSide(T.heading(side, 'Next runs'), T.HeadingHeight, "next");
            responseRow = uigridlayout(side, [1 2], 'ColumnWidth', {60, '1x'}, plain{:});
            label(responseRow, 'Response');
            obj.UI.NextResponse = uidropdown(responseRow, 'Tag', 'NextResponse', ...
                'Items', cellstr(obj.ResponseNames), 'ItemsData', cellstr(obj.ResponseNames), ...
                'Tooltip', 'The response of both plots and of the expected range', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.selectResponse(source.Value)));
            obj.addSide(responseRow, row, "next");
            obj.UI.NextGoals = uilabel(side, 'Text', '', 'Tag', 'NextGoals', 'FontColor', T.Text, ...
                'WordWrap', 'on', 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.NextGoals, row, "next");
            obj.UI.NextGoalsRow = numel(obj.Side);          % its height follows the text
            runRow = uigridlayout(side, [1 3], 'ColumnWidth', {'fit', 64, '1x'}, plain{:});
            label(runRow, 'Runs');
            count = 3;
            if ~isempty(obj.State.Next)
                count = obj.State.Next.Ask.NumRuns;
            end
            obj.UI.NextCount = uispinner(runRow, 'Tag', 'NextCount', 'Limits', [1 8], 'Value', count, ...
                'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d', 'Tooltip', ...
                ['Runs in this round. With 3 or more, one response to be high or low, and no limits, the last ' ...
                'run fills the largest gap between all runs, in case there is a second peak']);
            obj.UI.Suggest = uibutton(runRow, 'Text', 'Suggest runs', 'Tag', 'SuggestRuns', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onSuggest()));
            obj.addSide(runRow, row, "next");
            fileRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, plain{:});
            obj.UI.SaveNext = uibutton(fileRow, 'Text', 'Save sheet...', 'Tag', 'SaveNextSheet', ...
                'Tooltip', 'Write a CSV file with one row per suggested run', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.saveNextFromDialog()));
            obj.UI.ReadNext = uibutton(fileRow, 'Text', 'Read results...', 'Tag', 'ReadNextSheet', ...
                'Tooltip', 'Read the filled sheet; in MATLAB Online upload it first', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.readNextFromDialog()));
            obj.addSide(fileRow, row, "next");
            obj.UI.NextDay = uicheckbox(side, 'Text', 'This round is another day', 'Tag', 'NextDay', ...
                'Value', true, 'FontColor', T.Text, 'Tooltip', ['Runs of one day can all lie a little higher or ' ...
                'lower. On: this round is a block of its own in the plan. Off: it belongs to the block of the ' ...
                'last run']);
            obj.addSide(obj.UI.NextDay, row, "next");
            addRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, plain{:});
            obj.UI.AddNext = uibutton(addRow, 'Text', 'Add to the data', 'Tag', 'AddNextRuns', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() ...
                obj.addRuns(AnotherDay=logical(obj.UI.NextDay.Value))));
            obj.UI.DropNext = uibutton(addRow, 'Text', 'Drop these runs', 'Tag', 'DropNextRuns', ...
                'Tooltip', 'Forget the suggested runs and what was typed for them', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.dropRuns()));
            obj.addSide(addRow, row, "next");
            obj.addSide(T.heading(side, 'Is it time to stop?'), T.HeadingHeight, "next");
            worthRow = uigridlayout(side, [1 3], 'ColumnWidth', {'fit', 56, '1x'}, plain{:});
            label(worthRow, 'A gain worth a run');
            obj.UI.Worth = uieditfield(worthRow, 'text', 'Tag', 'WorthRun', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setWorthRun(typedNumber(source.Value, NaN))));
            obj.UI.WorthUnit = label(worthRow, '');
            obj.addSide(worthRow, row, "next");
            obj.UI.Advice = uitextarea(side, 'Value', {''}, 'Editable', 'off', 'Tag', 'Advice', ...
                'FontName', T.FontName, 'FontSize', T.StatusFontSize, 'FontColor', T.Text, ...
                'BackgroundColor', T.Sidebar, 'WordWrap', 'on');
            obj.addSide(obj.UI.Advice, '1x', "next");       % the height that is left, see layoutSidebar
            obj.UI.ConfirmBest = uibutton(side, 'Text', 'Confirm the best setting', 'Tag', 'ConfirmBest', ...
                'Tooltip', 'Plan new runs at the setting recommended here, on the page Confirm', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.confirmBest()));
            obj.addSide(obj.UI.ConfirmBest, row, "next");
        end

        function buildMapAxes(obj, side, plain, label)
            % The menus that choose the factors of the map.
            schema = obj.Schema;
            numeric = schema.Names(schema.Types ~= "categorical");
            texts = {'Across', 'Up', 'Third'};       % 'Left', 'Right', 'Top' in a triangle
            tags = {'MapAcross', 'MapUp', 'MapThird'};
            items = {numeric, ["(none)", numeric], ["(none)", schema.Names(schema.Types == "mixture")]};
            rows = {1, 3};
            if numel(numeric) > 1
                rows{1} = [1 2];
            end
            if isempty(numeric)
                items{1} = schema.Names;
            end
            obj.UI.MapAxes = gobjects(1, 3);
            obj.UI.MapAxesLabels = gobjects(1, 3);
            % The third part of a triangle has a row of its own: three menus
            % beside each other are too narrow for the names.
            for row = 1:1 + hasTriangle(schema)
                shown = rows{row};
                axesRow = uigridlayout(side, [1 2*numel(shown)], ...
                    'ColumnWidth', repmat({'fit', '1x'}, 1, numel(shown)), plain{:});
                for k = shown
                    obj.UI.MapAxesLabels(k) = label(axesRow, texts{k});
                    obj.UI.MapAxes(k) = uidropdown(axesRow, 'Tag', tags{k}, 'Items', cellstr(items{k}), ...
                        'ItemsData', cellstr(items{k}), 'Tooltip', 'A factor of the map', ...
                        'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onAxisChosen(k, string(source.Value))));
                end
                obj.addSide(axesRow, patworks.app.internal.AppTheme.RowHeight, "goals");
            end
        end

        function buildSliceRow(obj, side, plain, f)
            % The slider and field, or the menu, of one factor that is not on the map.
            T = patworks.app.internal.AppTheme;
            schema = obj.Schema;
            name = schema.Names(f);
            unit = "";
            if ~ismissing(schema.Units(f)) && strlength(schema.Units(f)) > 0
                unit = " (" + schema.Units(f) + ")";
            end
            if schema.Types(f) == "categorical"
                sliceRow = uigridlayout(side, [1 2], 'ColumnWidth', {112, '1x'}, plain{:});
                uilabel(sliceRow, 'Text', name, 'FontColor', T.Text, 'Tooltip', name);
                obj.UI.SliceFields.(name) = uidropdown(sliceRow, 'Tag', "Slice:" + name, ...
                    'Items', cellstr(schema.Levels{f}), 'Tooltip', 'The map is for this label', ...
                    'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setSlice(name, string(source.Value))));
            else
                sliceRow = uigridlayout(side, [1 3], 'ColumnWidth', {112, '1x', 62}, plain{:});
                uilabel(sliceRow, 'Text', name + unit, 'FontColor', T.Text, 'Tooltip', name + unit);
                bounds = schema.Bounds(f, :);
                obj.UI.Sliders.(name) = uislider(sliceRow, 'Tag', "Slider:" + name, 'Limits', bounds, ...
                    'Value', mean(bounds), 'MajorTicks', [], 'MinorTicks', [], ...
                    'Tooltip', 'The map is for this value', ...
                    'ValueChangingFcn', @(~, event) obj.guarded(@() obj.dragSlice(name, event.Value)), ...
                    'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setSlice(name, source.Value)));
                obj.UI.SliceFields.(name) = uieditfield(sliceRow, 'numeric', 'Tag', "Slice:" + name, ...
                    'Value', mean(bounds), 'ValueDisplayFormat', '%.5g', ...
                    'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setSlice(name, source.Value)));
            end
            obj.addSide(sliceRow, T.RowHeight, "slice" + f);
        end

        function addSide(obj, handle, height, name)
            % A sidebar row: shown always (NAME "") or while NAME is shown.
            if nargin < 4
                name = "";
            end
            obj.Side(end+1) = struct('Handle', handle, 'Height', {height}, 'Shown', string(name));
        end

        function shown = sidebarShown(obj)
            % Which named rows of the side bar are shown now.
            goals = obj.Page == "goals";
            shown = struct('goals', goals, 'model', obj.Page == "model", 'confirm', obj.Page == "confirm", ...
                'next', obj.Page == "next");
            shown.target = goals && obj.State.Goals(obj.Response) == "target";
            shown.groups = shown.model && hasGroups(obj.dataOf(obj.State));
            names = obj.Schema.Names;
            for f = 1:numel(names)
                shown.("slice" + f) = goals && isfield(obj.State.Slice, names(f));
            end
        end

        function layoutSidebar(obj)
            % The rows shown first, in order, each at its height, then the
            % row that takes the rest of the height, then one row of height 0
            % that holds everything hidden (as in the Experiment window). A
            % row of height 0 still takes its row spacing: one row per hidden
            % control would make the pages scroll in a small window. When a
            % control takes the rest of the height, the empty row takes none:
            % two such rows can add up to a fraction of a pixel too much, and
            % the side bar then keeps room for a scroll bar.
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
            rest = '1x';
            if any(cellfun(@ischar, {obj.Side(on).Height}))
                rest = 0;
            end
            heights = [{obj.Side(on).Height}, {rest}, {0}];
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

        function syncControls(obj)
            % Every control from the state; the page and rows that are shown.
            T = patworks.app.internal.AppTheme;
            state = obj.State;
            r = obj.Response;
            if ~obj.proposalHolds(state)
                obj.Proposal = [];
            end
            summary = obj.summaryText();
            if string(obj.UI.Summary.Text) ~= summary
                set(obj.UI.Summary, 'Text', summary, 'Tooltip', summary);
            end
            for k = 1:numel(obj.UI.Pages)
                button = obj.UI.Pages(k);
                if string(button.UserData) == obj.Page
                    T.primary(button);
                else
                    set(button, 'BackgroundColor', T.Background, 'FontColor', T.Text, 'FontWeight', 'normal');
                end
                area = obj.Layout.Pages(k);
                visible = matlab.lang.OnOffSwitchState(string(button.UserData) == obj.Page);
                if area.Visible ~= visible
                    area.Visible = visible;
                end
            end
            obj.buildShownPage();
            if obj.Page == "next"
                obj.UI.NextGoals.Text = obj.askedText(state);
                obj.Side(obj.UI.NextGoalsRow).Height = T.wrappedHeight(obj.UI.NextGoals.Text);
            end
            obj.layoutSidebar();
            switch obj.Page
                case "goals"
                    obj.syncGoals(state, r);
                case "model"
                    obj.syncModel(state, r);
                case "confirm"
                    obj.syncConfirmation(state);
                otherwise
                    obj.syncNext(state, r);
            end
        end

        function syncGoals(obj, state, r)
            count = numel(obj.ResponseNames);
            cells = cell(count, 3);
            for k = 1:count
                goal = goalWord(state.Goals(k));
                if state.Goals(k) == "target"
                    goal = goal + " " + obj.withUnit(state.Targets(k), k);
                end
                cells(k, :) = {char(obj.ResponseNames(k)), char(goal), char(obj.limitsText(state, k))};
            end
            if ~isequal(obj.UI.Goals.Data, cells)
                obj.UI.Goals.Data = cells;
            end
            if ~isequal(obj.UI.Goals.Selection, r)
                obj.UI.Goals.Selection = r;
            end
            if ~isequal(obj.UI.MarkedGoal, r)
                % A style shows the row also where the selection does not.
                removeStyle(obj.UI.Goals);
                addStyle(obj.UI.Goals, uistyle('BackgroundColor', ...
                    patworks.app.internal.AppTheme.ListSelection), 'row', r);
                obj.UI.MarkedGoal = r;
            end
            obj.UI.Goal.Value = char(state.Goals(r));
            obj.UI.Importance.Value = state.Importance(r);
            obj.UI.Importance.Enable = matlab.lang.OnOffSwitchState( ...
                ismember(state.Goals(r), ["maximize" "minimize" "target"]));
            obj.UI.Low.Value = char(limitText(state.Limits(r, 1)));
            obj.UI.High.Value = char(limitText(state.Limits(r, 2)));
            obj.UI.Target.Value = char(limitText(state.Targets(r)));

            obj.UI.ColorBy.Value = char(obj.ColorBy);
            reason = obj.chanceReason();
            if reason == ""
                reason = "Chance: a new run meets every limit, simulated from the scatter of your runs. " + ...
                    "The responses vary together as in your runs where these can show it; otherwise the " + ...
                    "scatter of one response is taken as independent of the others.";
            end
            obj.UI.ColorBy.Tooltip = char(reason);
            % In a triangle the menus name its corners.
            words = ["Across", "Up", "Third"];
            if numel(state.Axes) == 3
                words = ["Left", "Right", "Top"];
            end
            for k = find(isgraphics(obj.UI.MapAxes))
                obj.UI.MapAxesLabels(k).Text = words(k);
                value = "(none)";
                if k <= numel(state.Axes)
                    value = state.Axes(k);
                end
                if ismember(value, string(obj.UI.MapAxes(k).ItemsData))
                    obj.UI.MapAxes(k).Value = char(value);
                end
            end
            obj.syncSlices(state);
            obj.UI.ShowBest.Enable = matlab.lang.OnOffSwitchState(~isempty(obj.View.Best) && ...
                (obj.View.Source ~= "best" || obj.awayText(obj.View.Setting, state) ~= ""));
            obj.UI.UseSetting.Enable = matlab.lang.OnOffSwitchState(~isempty(obj.Proposal));
        end

        function syncSlices(obj, state)
            % The sliders at the slice, each limited to what the mixture allows.
            schema = obj.Schema;
            for name = string(fieldnames(state.Slice)).'
                f = find(schema.Names == name, 1);
                field = obj.UI.SliceFields.(name);
                if schema.Types(f) == "categorical"
                    field.Value = char(state.Slice.(name));
                    continue
                end
                value = state.Slice.(name);
                field.Value = value;
                slider = obj.UI.Sliders.(name);
                range = sliceRange(schema, state.Axes, state.Slice, f);
                movable = diff(range) > 1e-9*diff(schema.Bounds(f, :));
                slider.Enable = matlab.lang.OnOffSwitchState(movable);
                if movable
                    if ~isequal(slider.Limits, range)
                        slider.Limits = range;
                    end
                    slider.Value = min(max(value, range(1)), range(2));
                end
            end
        end

        function syncModel(obj, state, r)
            obj.UI.Response.Value = char(obj.ResponseNames(r));
            types = obj.modelTypes();
            titles = modelTitle(types);
            spec = state.Models{r};
            value = "own";
            if isstring(spec)
                value = spec;
            end
            if ~ismember(value, types)
                types = [types, value];
                titles = [titles, modelTitle(value)];
            end
            if ~isequal(string(obj.UI.Model.ItemsData), types)
                % Both at once: a value must always be one of the items.
                set(obj.UI.Model, 'Items', cellstr(titles), 'ItemsData', cellstr(types));
            end
            obj.UI.Model.Value = char(value);
            obj.UI.Grouped.Value = state.Grouped;
            obj.UI.Residuals.Value = char(obj.ResidualView);
            obj.UI.Statistics.Text = obj.statisticsText(r);
            obj.UI.Notes.Value = cellstr(splitlines(obj.fitNotes(r)));
        end

        function syncConfirmation(obj, state)
            T = patworks.app.internal.AppTheme;
            planned = ~isempty(state.Confirm);
            setting = obj.View.Setting;
            words = "Next setting: ";
            if planned
                setting = state.Confirm.Setting;
                words = "New runs at: ";
                if ~isequaln(setting, obj.View.Setting)
                    words = "New runs at (not the setting in force now): ";
                end
            end
            obj.UI.ConfirmAt.Text = words + obj.settingText(setting);
            obj.UI.Save.Enable = matlab.lang.OnOffSwitchState(planned);
            [text, kind] = obj.verdict();
            obj.UI.Verdict.Text = text;
            color = T.Text;
            if kind == "error"
                color = T.Error;
            end
            obj.UI.Verdict.FontColor = color;
            reason = obj.addReason();
            tip = "All pages then use these runs too; the plan and results in result(app) hold them";
            if reason ~= ""
                tip = reason;
            end
            set(obj.UI.AddConfirmation, 'Enable', matlab.lang.OnOffSwitchState(reason == ""), 'Tooltip', tip);
        end

        function [text, kind] = verdict(obj)
            % What the new runs say, in one or two sentences.
            kind = "info";
            confirm = obj.State.Confirm;
            if isempty(confirm)
                text = "Choose a setting, plan a few runs there, and compare their results with the model.";
                rounds = obj.State.Rounds;
                if ~isempty(rounds) && rounds(end).Type == "confirmation"
                    text = "The confirmation runs are now part of the data. New runs are needed to confirm the " + ...
                        "new model.";
                end
                return
            end
            result = obj.View.Confirmation;
            if isempty(result)
                text = "Fill in the results of the new runs.";
                return
            end
            known = obj.knownRuns(confirm);
            if known ~= ""
                kind = "error";
                text = "The same results are in the data already (" + known + "), so they cannot confirm the " + ...
                    "model. Add them only if they are new runs that gave equal values.";
                return
            end
            caution = "";
            basis = "";
            if ~isempty(smoothNames(confirm))
                basis = " The ranges come from the smooth model of the page Next runs.";
            end
            if confirm.SettingsDiffer
                caution = "The sheet names another setting than the planned one; compared at the planned one. ";
            end
            measured = result.NumRuns > 0;
            judged = measured & ~isnan(result.Lower) & obj.judgeable();
            limits = obj.State.Limits;
            slack = 1e-9*max(1, abs(result.Mean));
            missed = "";
            for r = find(measured & (result.Mean < limits(:, 1) - slack | result.Mean > limits(:, 2) + slack)).'
                kind = "error";
                missed = missed + " The mean of " + obj.ResponseNames(r) + ", " + ...
                    obj.withUnit(result.Mean(r), r) + ", misses its limit (" + obj.limitsText(obj.State, r) + ").";
            end
            if ~any(judged)
                text = caution + obj.noRangeText(measured) + missed;
                return
            end
            outside = result.Response(judged & ~result.Inside);
            if ~isempty(outside)
                kind = "error";
                verb = " lies outside its range";
                if numel(outside) > 1
                    verb = " lie outside their ranges";
                end
                byChance = round(100*(1 - obj.Confidence^nnz(judged)));
                text = caution + strjoin(outside.', ", ") + verb + ": the model is off at this setting, or " + ...
                    "something changed since the experiment. By chance alone a mean lies outside in about " + ...
                    byChance + " of 100 confirmations." + missed + " Add runs near this setting or refit." + basis;
                return
            end
            if all(judged)
                text = "Confirmed: every mean lies inside its range.";
                if missed ~= ""
                    text = "The new runs agree with the model: every mean lies inside its range.";
                end
            else
                text = "Inside so far: " + strjoin(result.Response(judged).', ", ") + ".";
                if ~all(measured)
                    text = text + " Not measured yet: " + strjoin(result.Response(~measured).', ", ") + ".";
                end
                if any(measured & ~judged)
                    text = text + " No range to compare with: " + ...
                        strjoin(result.Response(measured & ~judged).', ", ") + ".";
                end
            end
            text = caution + text + missed + " This holds for this setting only." + basis;
        end

        function text = knownRuns(obj, confirm)
            % The runs of a round with the settings and results of CONFIRM, ""
            % without: the sheet of runs that were added was read again, here
            % or in a window opened with the plan that has them. One value
            % alone can be equal by chance.
            text = "";
            [made, values] = confirmedRuns(confirm);
            if nnz(~isnan(values)) < 2
                return
            end
            D = obj.dataOf(obj.State);
            if ~isfield(D.Plan, 'RoundNumber')
                return
            end
            has = ~isnan(values);
            numbers = unique(D.Plan.RoundNumber);
            for number = reshape(numbers(2:end), 1, [])          % the first round is the plan itself
                rows = find(D.Plan.RoundNumber == number);
                known = D.FullY(rows, :);
                if isequal(~isnan(known), has) && ...
                        all(abs(known(has) - values(has)) <= 1e-9*max(1, abs(values(has)))) && ...
                        sameSettings(obj.Schema, D.Runs(rows, :), made)
                    text = D.RunIDs(rows(1));
                    if numel(rows) > 1
                        text = text + " to " + D.RunIDs(rows(end));
                    end
                    return
                end
            end
        end

        function tf = judgeable(obj)
            % Per response (a column): did the runs leave a scatter to judge by?
            % The smooth model always has one: its range is NaN without.
            tf = reshape(cellfun(@(entry) entry.HasError, obj.View.Entries), [], 1);
            tf = tf | ismember(obj.ResponseNames, smoothNames(obj.State.Confirm)).';
        end

        function text = noRangeText(obj, measured)
            % Why the new runs of the responses MEASURED have no range.
            text = "No runs were left to judge the scatter, so there is no range to compare with.";
            if all(cellfun(@(entry) entry.HasRange, obj.View.Entries(measured)))
                text = "The model fits the runs of the experiment exactly, so there is no scatter to compare with.";
            end
        end

        function text = newRunsText(obj, numRuns)
            % "Mean of 3 runs in one new group": what the range of the mean is for.
            text = "Mean of the new runs";
            if isscalar(numRuns)
                text = "Mean of " + plural(numRuns, "run");
            end
            structure = obj.View.Entries{1}.Model.ErrorStructure;
            used = smoothNames(obj.State.Confirm);
            if ~isempty(used)
                structure = obj.smoothModel(obj.State, used).ErrorStructure;
            end
            if structure.Type == "mixed"
                text = text + " in one new group";
                if structure.BlockEffects == "fixed"
                    text = text + " of an average block";
                end
            elseif structure.Type == "fixed-blocks"
                text = text + " for an average block";
            end
            if ~isempty(used)
                text = text + " · by the smooth model";
            end
        end

        % ---- callbacks -------------------------------------------------------

        function onGoalPicked(obj, event)
            if ~isempty(event.Indices) && event.Indices(1, 1) ~= obj.Response
                obj.selectResponse(event.Indices(1, 1));
            end
        end

        function onLimitsEdited(obj)
            obj.setGoal(obj.Response, Limits= ...
                [typedNumber(obj.UI.Low.Value, -Inf), typedNumber(obj.UI.High.Value, Inf)]);
        end

        function onAxisChosen(obj, k, name)
            % A factor that is on another axis already changes places with it.
            % A triangle becomes a map of two factors when one of them is not a
            % part of its mixture.
            schema = obj.Schema;
            factors = obj.State.Axes;
            if name == "(none)"
                obj.setMap(factors(1:min(k - 1, end)));
                return
            end
            place = min(k, numel(factors) + 1);
            other = find(factors == name, 1);
            if ~isempty(other)
                if place > numel(factors)
                    error('patworks:app:OptionValue', '%s is on the map already.', name);
                end
                factors(other) = factors(place);
            end
            factors(place) = name;
            if numel(factors) == 3
                [~, on] = ismember(factors, schema.Names);
                if ~(all(schema.Types(on) == "mixture") && isscalar(unique(schema.MixtureGroups(on))))
                    if place == 3
                        error('patworks:app:OptionValue', ...
                            'A triangle needs three parts of one mixture: choose two of them for Across and Up first.');
                    end
                    factors(3) = [];
                end
            end
            obj.setMap(factors);
        end

        function onModelChosen(obj, value)
            if value ~= "own"
                obj.setModel(obj.Response, value);
            end
        end

        function onTermEdited(obj, event)
            % A box of the coefficient table: keep the term or leave it out.
            list = obj.termList(obj.State.Models{obj.Response});
            obj.Drawn.Tables = "";   % a refused change is drawn back
            obj.setTerm(obj.Response, list.Names(event.Indices(1)), logical(event.NewData));
        end

        function onConfirmEdited(obj, event)
            % A typed result of a new run (decimal comma or point; empty = none).
            state = obj.State;
            obj.Drawn.ConfirmTable = "";
            row = event.Indices(1);
            r = event.Indices(2) - 1;
            state.Confirm.Values(row, r) = typedNumber(event.NewData, NaN);
            if isfield(state.Confirm, 'States') && ~isnan(state.Confirm.Values(row, r))
                state.Confirm.States(row) = "";                % it has a result after all
            end
            obj.edit(sprintf("CONF-%02d: %s", row, obj.ResponseNames(r)), state);
        end

        function onMapPress(obj, ax)
            fig = ancestor(ax, 'figure');
            obj.pressMap(fig, string(fig.SelectionType), ax.CurrentPoint(1, 1:2), double(fig.CurrentPoint));
        end

        function pressMap(obj, fig, kind, point, pixel)
            % Double-click resets at once and drops the setting that its first
            % click proposed; a click acts on release, so a drag that pans
            % never proposes a setting.
            if kind == "open"
                obj.Proposal = [];
                obj.guarded(@() obj.resetView());
                return
            elseif kind ~= "normal"
                return
            end
            before = fig.WindowButtonUpFcn;
            if ~isempty(obj.MapGesture.Point)
                before = obj.MapGesture.UpFcn;       % a release that never came
            end
            obj.MapGesture.Point = point;
            obj.MapGesture.Pixel = pixel;
            obj.MapGesture.UpFcn = before;
            fig.WindowButtonUpFcn = @(~, ~) obj.onMapRelease(fig);
        end

        function onMapRelease(obj, fig)
            if isvalid(obj) && isvalid(fig)
                obj.releaseMap(fig, double(fig.CurrentPoint));
            end
        end

        function releaseMap(obj, fig, pixel)
            % The end of a press: the callback of before, then the click.
            gesture = obj.MapGesture;
            if isempty(gesture.Point)
                return
            end
            obj.MapGesture = struct('Point', [], 'Pixel', [], 'UpFcn', []);
            fig.WindowButtonUpFcn = gesture.UpFcn;
            if norm(pixel - gesture.Pixel) <= 3      % pixels
                obj.guarded(@() obj.clickMap(gesture.Point(1), gesture.Point(2)));
            end
        end

        function onOwnPlotPress(obj, ax)
            fig = ancestor(ax, 'figure');
            if string(fig.SelectionType) == "open"
                obj.guarded(@() obj.resetView());
            end
        end

        function onRunClicked(obj, data)
            % A point of a run plot: the run in the experiment.
            if isempty(data.Indices)
                if obj.Highlighted > 0
                    obj.highlightRun(0);
                end
                return
            end
            rows = find(obj.View.Entries{obj.Response}.Use);
            obj.highlightRun(rows(data.Indices(1)));
        end

        function requireDialog(obj, button, method)
            % A file dialog waits for an answer: only in a window you can see.
            if ~(obj.hasWindow() && strcmp(obj.Figure.Visible, 'on'))
                error('patworks:app:NoDialog', ...
                    '%s opens a dialog only in a visible window; from code use %s.', button, method);
            end
        end

        function saveFromDialog(obj)
            obj.requireDialog("Save sheet...", "saveConfirmationSheet(app, file)");
            [file, folder] = uiputfile('*.csv', 'Save the confirmation sheet', 'confirmation.csv');
            if ~isequal(file, 0)
                obj.saveConfirmationSheet(fullfile(folder, file), Overwrite=true);   % the dialog asked
            end
        end

        function readFromDialog(obj)
            obj.requireDialog("Read results...", "readConfirmation(app, file)");
            [file, folder] = uigetfile({'*.csv;*.txt;*.xlsx', 'Result sheets'}, 'Read the confirmation results');
            if ~isequal(file, 0)
                obj.readConfirmation(fullfile(folder, file));
            end
        end

        % ---- next runs -------------------------------------------------------

        function requireIdle(obj)
            if obj.IsRunning
                error('patworks:app:Busy', 'The next runs are being computed: stop that first (Esc).');
            end
        end

        function requireFree(obj)
            obj.requireWindow();
            obj.requireIdle();
        end

        function ask = askOf(obj, state, numRuns)
            % What suggestRuns is asked for STATE. The gain is given for every
            % response with a goal, or for none.
            hasGoal = isGoal(state.Goals);
            worth = state.Worth;
            worth(~hasGoal) = NaN;
            if any(isnan(worth(hasGoal)))
                worth(:) = NaN;
            end
            ask = struct('NumRuns', numRuns, 'Goals', state.Goals, 'Limits', state.Limits, ...
                'Targets', state.Targets, 'Importance', state.Importance, 'Worth', worth, ...
                'Runs', roundsKey(state), 'Condition', obj.conditionStamp());
        end

        function tf = isStale(obj, state)
            % Were the suggested runs computed for other goals, gains, data or
            % another condition?
            tf = ~isempty(state.Next) && ~isequaln(obj.askOf(state, state.Next.Ask.NumRuns), state.Next.Ask);
        end

        function answer = answerOf(obj, state)
            % The answer of suggestRuns that STATE holds, [] without.
            answer = [];
            if ~isempty(state) && ~isempty(state.Next)
                answer = obj.Suggestions(char(state.Next.Key));
            end
        end

        function best = recommended(obj, state)
            % Its best setting (struct Best), [] without or when it is out of date.
            best = [];
            answer = obj.answerOf(state);
            if ~isempty(answer) && height(answer.Best.Setting) == 1 && ~obj.isStale(state)
                best = answer.Best;
            end
        end

        function next = nextRun(obj, k)
            % The suggested runs of the state, of which K must be one.
            next = obj.State.Next;
            count = nextRows(obj.State);
            if count == 0
                error('patworks:app:NotAvailable', 'There are no suggested runs: ask for them first (suggestRuns).');
            elseif k > count
                error('patworks:app:PointIndex', 'The suggested runs are 1 to %d.', count);
            end
        end

        function reason = suggestReason(obj)
            % Why no runs can be suggested now ("" = they can).
            reason = obj.roundsReason();
            if reason == "" && all(obj.State.Goals == "none")
                reason = "Set a goal or a limit on page Goals first. Without one, no run is better than another.";
            elseif reason == "" && isTyped(obj.State)
                reason = "Add the results to the data first, or drop these runs.";
            end
        end

        function reason = addNextReason(obj)
            % Why the suggested runs cannot be added now ("" = they can).
            reason = "";
            if nextRows(obj.State) == 0
                reason = "There are no suggested runs.";
            elseif ~isTyped(obj.State)
                reason = "Type a result for at least one run first, or choose its State.";
            end
        end

        function r = worthResponse(obj, state)
            % The response that the field "A gain worth a run" is for: the one
            % shown, else the first with a goal (0 without).
            r = obj.Response;
            if ~isGoal(state.Goals(r))
                r = max([0, find(isGoal(state.Goals), 1)]);
            end
        end

        function answer = runSuggestion(obj, ask)
            % patworks.doe.suggestRuns for ASK. [] when it was stopped or the
            % window was closed meanwhile.
            answer = [];
            [plan, results] = obj.recordOf(obj.State);
            args = {'Goals', ask.Goals, 'Limits', ask.Limits, 'NumRuns', ask.NumRuns, ...
                'ResponseNames', obj.ResponseNames, 'ResponseUnits', obj.Units};
            if any(ask.Goals == "target")
                args = [args, {'Targets', ask.Targets}];
            end
            if any(ask.Importance ~= 1)
                args = [args, {'Importance', ask.Importance}];
            end
            if any(~isnan(ask.Worth))
                args = [args, {'WorthwhileGain', ask.Worth}];
            end
            if ~isempty(obj.Constraint)
                args = [args, {'ConstraintFcn', obj.Constraint}];
            end
            obj.IsRunning = true;
            obj.CancelRequested = false;
            running = onCleanup(@() obj.endRun());
            obj.showRunning(true);
            obj.showStep("Fitting the smooth model ...");
            if obj.hasWindow()
                obj.syncNext(obj.State, obj.Response);
            end
            drawnow;
            try
                answer = patworks.doe.suggestRuns(plan, results, args{:}, ProgressFcn=@(info) obj.onRunStep(info));
            catch problem
                clear running
                if ~isvalid(obj) || obj.IsClosed
                    return                       % the window was closed meanwhile
                end
                if problem.identifier == "patworks:doe:SearchStopped"
                    obj.setStatus("Stopped. Nothing was changed.");
                    return
                end
                rethrow(problem);
            end
            clear running
            if ~isvalid(obj) || obj.IsClosed
                answer = [];
                return
            end
            obj.Counters.Suggestions = obj.Counters.Suggestions + 1;
            answer.ConstraintFcn = [];           % a saved window holds no function; result puts it back
        end

        function stop = onRunStep(obj, info)
            % Called by suggestRuns after each step.
            stop = true;
            if ~isvalid(obj)
                return
            end
            if ~obj.CancelRequested
                text = "Fitting the smooth model ...";
                if info.Phase == "search" && info.Run == 0
                    text = "Looking for the best setting ...";
                elseif info.Phase == "search"
                    text = "Choosing run " + info.Run + " of " + info.NumRuns + " ...";
                end
                obj.showStep(text);
            end
            if ~isempty(obj.ProgressFcn)
                obj.ProgressFcn(obj, info);
            end
            drawnow limitrate;
            if isvalid(obj)
                stop = obj.CancelRequested || obj.IsClosed;
            end
        end

        function showStep(obj, text)
            % What is being computed, in the status bar and as the headline.
            if obj.Status == text
                return
            end
            obj.setStatus(text);
            if obj.hasWindow() && isfield(obj.UI, 'NextHeadline')
                obj.UI.NextHeadline.Text = text;
            end
        end

        function endRun(obj)
            if isvalid(obj)
                obj.IsRunning = false;
                obj.CancelRequested = false;
                if obj.hasWindow()
                    obj.showRunning(false);
                    if obj.Page == "next"
                        obj.syncNext(obj.State, obj.Response);
                    end
                end
            end
        end

        function [plan, entry] = grownPlan(obj, state, anotherDay)
            % The plan with the suggested runs of STATE, and their round (see
            % newRound), of which addRuns gives what the model expects.
            next = state.Next;
            answer = obj.answerOf(state);
            entry = newRound("suggested", next.Settings, next.Made, next.Values, next.States);
            entry.Randomize = true;
            entry.Kinds = answer.Details.Kind;
            entry.Question = answer.Question;
            entry.StopChance = answer.Stop.Chance;
            plan = obj.recordOf(state);
            if ~anotherDay
                entry.Block = lastBlock(plan);
            end
            answer.Settings = next.Settings;               % as they are now, perhaps changed
            plan = obj.withRound(plan, answer, entry, isempty(state.Rounds));
            plan.MadeRuns(end-height(next.Made)+1:end, :) = next.Made;
        end

        function [state, numRead, note] = withSheet(obj, state, file)
            % STATE with the results of a filled sheet: those of the suggested
            % runs, and what was missing in the rounds added here. NUMREAD:
            % runs with something new. NOTE: what could not be used.
            count = nextRows(state);
            if count == 0 && isempty(state.Rounds)
                error('patworks:app:NotAvailable', ...
                    ['There are no suggested runs whose results could be read. Press Suggest runs first, or ' ...
                    'open the window with the saved Restore.']);
            end
            if count > 0
                plan = obj.grownPlan(state, true);
            else
                plan = obj.recordOf(state);
            end
            warned = warning('off', 'patworks:doe:SettingsDiffer');      % said under the table
            restore = onCleanup(@() warning(warned)); %#ok<NASGU>
            warned2 = warning('off', 'patworks:doe:ResultsMissing');
            restore2 = onCleanup(@() warning(warned2)); %#ok<NASGU>
            [measured, ~, record] = patworks.doe.joinResults(plan, file, ResponseNames=obj.ResponseNames);
            patworks.doe.internal.codeMadeRuns(obj.Schema, record.MadeRuns);   % refuses one far outside
            values = measured{:, 2:end};
            states = unusedStates(record.RunStates);
            numRead = 0;

            first = height(values) - count;
            for k = 1:count
                has = ~isnan(values(first + k, :));
                if any(has) || states(first + k) ~= ""
                    state.Next.Values(k, has) = values(first + k, has);
                    state.Next.States(k) = states(first + k);
                    state.Next.Made(k, :) = record.MadeRuns(first + k, :);
                    numRead = numRead + 1;
                end
            end

            last = obj.Given.NumGiven;
            for k = 1:numel(state.Rounds)
                entry = state.Rounds(k);
                rows = last + (1:height(entry.Settings));
                last = rows(end);
                fresh = values(rows, :);
                isOther = ~isnan(entry.Values) & ~isnan(fresh) & ...
                    abs(entry.Values - fresh) > 1e-9*max(1, abs(entry.Values));
                if any(isOther, 'all')
                    error('patworks:app:ResponseValues', ...
                        '%s has another result in the data than in this sheet. Nothing was changed.', ...
                        record.RunIDs(rows(find(any(isOther, 2), 1))));
                end
                isNew = isnan(entry.Values) & ~isnan(fresh) & entry.States == "";
                isNamed = all(isnan(entry.Values), 2) & entry.States == "" & states(rows) ~= "";
                touched = any(isNew, 2) | isNamed;
                if any(touched)
                    entry.Values(isNew) = fresh(isNew);
                    entry.States(isNamed) = states(rows(isNamed));
                    entry.Made(touched, :) = record.MadeRuns(rows(touched), :);
                    entry.Stamp = patworks.app.internal.AppWindow.fingerprint(rmfield(entry, 'Stamp'));
                    state.Rounds(k) = entry;
                    numRead = numRead + nnz(touched);
                end
            end

            note = "";
            D = obj.Given;
            late = find(any(isnan(D.FullY) & ~isnan(values(1:D.NumGiven, :)), 2));
            if ~isempty(late)
                note = "Not used: the result of " + D.RunIDs(late(1));
                if numel(late) > 1
                    note = note + " and " + (numel(late) - 1) + " more";
                end
                note = note + ", a run the window was opened with. Open it again with this result.";
            end
        end

        function [ids, isWaiting] = lateRuns(obj, state)
            % The run IDs of the runs added here that still miss a result,
            % while there are no suggested runs: their sheet can be written.
            % ISWAITING: which of them have no result at all.
            ids = strings(0, 1);
            isWaiting = false(0, 1);
            if nextRows(state) > 0 || isempty(state.Rounds)
                return
            end
            plan = obj.recordOf(state);
            values = vertcat(state.Rounds.Values);
            isLate = any(isnan(values), 2) & vertcat(state.Rounds.States) == "";
            added = plan.RunIDs(obj.Given.NumGiven+1:end);
            ids = added(isLate);
            isWaiting = all(isnan(values(isLate, :)), 2);
        end

        function confirm = confirmAt(obj, state, setting, values)
            % New runs at SETTING for state.Confirm. Smooth names the responses
            % that are compared with the smooth model: when it recommended the
            % setting, now or when the runs were planned.
            confirm = struct('Setting', setting, 'Values', values, 'SettingsDiffer', false);
            used = strings(1, 0);
            if ~isempty(state.Confirm) && sameSettings(obj.Schema, state.Confirm.Setting, setting)
                used = smoothNames(state.Confirm);
            end
            best = obj.recommended(state);
            if isempty(used) && ~isempty(best) && sameSettings(obj.Schema, best.Setting, setting)
                used = obj.answerOf(state).Question.ResponseNames;
            end
            if ~isempty(used)
                confirm.Smooth = used;
            end
        end

        function model = smoothModel(obj, state, used)
            % The smooth model of the responses USED for all runs of STATE, as
            % suggestRuns fits it.
            key = smoothKey(roundsKey(state), used);
            if ~isKey(obj.Smooths, key)
                [plan, results] = obj.recordOf(state);
                runs = plan.PhysicalRuns;
                if isfield(plan, 'MadeRuns')
                    runs = plan.MadeRuns;
                end
                obj.Smooths(key) = patworks.doe.GaussianProcessModel(plan.Schema, runs, ...
                    results{:, cellstr(used)}, Blocks=plan.Blocks, ResponseNames=used);
                obj.Counters.SmoothFits = obj.Counters.SmoothFits + 1;
            end
            model = obj.Smooths(key);
        end

        function result = compared(obj, state, models)
            % The confirmation runs of STATE against MODELS, or against the
            % smooth model for the responses that Smooth names.
            confirm = state.Confirm;
            used = smoothNames(confirm);
            if isempty(used)
                result = patworks.doe.confirmRuns(models, confirm.Setting, confirm.Values, ...
                    ResponseNames=obj.ResponseNames);
                return
            end
            [isUsed, order] = smoothOrder(obj.ResponseNames, used);
            result = patworks.doe.confirmRuns([{obj.smoothModel(state, used)}, models(~isUsed)], ...
                confirm.Setting, confirm.Values(:, order), ResponseNames=obj.ResponseNames(order));
            if ~all(isUsed)
                back(order) = 1:numel(order);
                result = result(back, :);
            end
        end

        function [predicted, lower, upper] = expectedNext(obj, state)
            % Prediction and range of one new run for each suggested run and
            % response of the window; NaN where the smooth model has none.
            [predicted, lower, upper] = deal(NaN(nextRows(state), numel(obj.ResponseNames)));
            answer = obj.answerOf(state);
            if isempty(predicted) || isempty(answer.Model)
                return
            end
            [~, at] = ismember(answer.Question.ResponseNames, obj.ResponseNames);
            [predicted(:, at), lower(:, at), upper(:, at)] = ...
                answer.Model.predict(state.Next.Made, Interval="prediction");
        end

        function syncNext(obj, state, r)
            % The side bar and the headline of the page Next runs.
            T = patworks.app.internal.AppTheme;
            onOff = @(tf) matlab.lang.OnOffSwitchState(tf);
            count = nextRows(state);
            obj.UI.NextResponse.Value = char(obj.ResponseNames(r));
            button = obj.UI.Suggest;
            if obj.IsRunning
                plainButton(button);
                set(button, 'Text', 'Stop', 'FontColor', T.Error, 'Enable', 'on', ...
                    'Tooltip', 'Stop; nothing is changed (Esc)');
            else
                reason = obj.suggestReason();
                if reason == "" && (isempty(state.Next) || obj.isStale(state))
                    T.primary(button);
                else
                    plainButton(button);
                end
                words = "Suggest runs";
                if ~isempty(state.Next)
                    words = "Suggest again";
                end
                tip = "Compute which runs to make next for the goals of page Goals (R)";
                if reason ~= ""
                    tip = reason;
                end
                set(button, 'Text', words, 'Enable', onOff(reason == ""), 'Tooltip', tip);
            end
            isLate = ~isempty(obj.lateRuns(state));
            tip = "Write a CSV file with one row per suggested run";
            if isLate
                tip = "Write a CSV file with the added runs that still miss a result";
            end
            set(obj.UI.SaveNext, 'Enable', onOff(count > 0 || isLate), 'Tooltip', tip);
            obj.UI.ReadNext.Enable = onOff(count > 0 || ~isempty(state.Rounds));
            obj.UI.NextDay.Enable = onOff(count > 0);
            obj.UI.DropNext.Enable = onOff(count > 0);
            reason = obj.addNextReason();
            if reason == ""
                T.primary(obj.UI.AddNext);
                reason = "All pages then use these runs too; the plan and results in result(app) hold them";
                set(obj.UI.AddNext, 'Enable', 'on', 'Tooltip', reason);
            else
                plainButton(obj.UI.AddNext);
                set(obj.UI.AddNext, 'Enable', 'off', 'Tooltip', reason);
            end

            obj.syncWorth(state);
            isKnown = ~isempty(obj.recommended(state));
            obj.UI.ConfirmBest.Enable = onOff(isKnown);
            [headline, kind, advice] = obj.nextWords(state);
            color = T.Text;
            if kind == "warning"
                color = T.Warning;
            end
            set(obj.UI.NextHeadline, 'Text', headline, 'Tooltip', headline, 'FontColor', color);
            lines = cellstr(splitlines(advice));
            if ~isequal(obj.UI.Advice.Value, lines)
                obj.UI.Advice.Value = lines;
            end
        end

        function syncWorth(obj, state)
            % The gain worth a run, with the scatter of one run as a hint.
            r = obj.worthResponse(state);
            field = obj.UI.Worth;
            field.Enable = matlab.lang.OnOffSwitchState(r > 0);
            [value, hint, unit] = deal("");
            tip = "Set a goal on page Goals first";
            if r > 0
                name = obj.ResponseNames(r);
                value = limitText(state.Worth(r));
                scatter = obj.scatterOf(state, r);
                if ~isnan(scatter)
                    hint = string(sprintf('%.2g', scatter));
                end
                unit = "in " + name;
                if obj.Units(r) ~= ""
                    unit = obj.Units(r) + " of " + name;
                end
                tip = "The smallest improvement of " + name + " that is worth more runs to you. Advice to stop " + ...
                    "needs it; empty: the chance is given for the scatter of one run (in grey)";
                if nnz(isGoal(state.Goals)) > 1
                    tip = tip + ". With several goals each needs one: choose the response above";
                end
            end
            set(field, 'Value', value, 'Placeholder', hint, 'Tooltip', tip);
            set(obj.UI.WorthUnit, 'Text', unit, 'Tooltip', unit);
        end

        function value = scatterOf(obj, state, r)
            % The scatter of one run of response R: of the smooth model, or of
            % the model of page Model before there is one.
            value = NaN;
            answer = obj.answerOf(state);
            if ~isempty(answer)
                row = find(answer.ModelCheck.Response == obj.ResponseNames(r), 1);
                if ~isempty(row)
                    value = answer.ModelCheck.RunSD(row);
                    return
                end
            end
            entry = obj.View.Entries{r};
            if entry.HasError && entry.IsMixed
                [~, value] = scatterParts(entry.Model);
            elseif entry.HasError
                value = entry.Analysis.Statistics.ResidualSD;
            end
        end

        function text = askedText(obj, state)
            % The goals in words, and where to change them.
            parts = strings(1, 0);
            for r = find(state.Goals ~= "none")
                words = obj.goalText(state, r);
                if state.Goals(r) == "limit"
                    words = obj.limitsText(state, r);
                end
                parts(end+1) = obj.ResponseNames(r) + " " + words + "."; %#ok<AGROW>
            end
            if isempty(parts)
                text = "No goal yet. Set one on page Goals.";
                return
            end
            text = strjoin([parts, "Change this on page Goals."], " ");
            if state.Require == "interval" && any(isfinite(state.Limits), 'all')
                text = text + " Here a limit counts as kept with a chance of 80 %.";
            end
        end

        function [headline, kind, advice] = nextWords(obj, state)
            % What to do now in one sentence, and the text of the side bar. Of
            % an answer both are the words of patworks.doe.suggestRuns, with the
            % names of the controls for those of its options.
            kind = "info";
            advice = "";
            answer = obj.answerOf(state);
            if ~isempty(answer)
                [headline, rest] = whatToDo(windowWords(answer.Advice));
                parts = [obj.bestText(answer), rest, windowWords(reshape(answer.Remarks, 1, []))];
                advice = strjoin(parts(parts ~= ""), string(newline) + newline);
            end
            if obj.IsRunning
                headline = obj.Status;
                return
            end
            reason = obj.suggestReason();
            if isTyped(state)
                headline = "Add the results to the data, then ask for the next runs.";
                isWaiting = all(isnan(state.Next.Values), 2) & state.Next.States == "";
                if any(isWaiting)
                    headline = "Type the missing results, or add the runs now: " + ...
                        strjoin(state.Next.RunIDs(isWaiting).', ", ") + " then counts as waiting.";
                    if nnz(isWaiting) > 1
                        headline = replace(headline, "then counts", "then count");
                    end
                end
            elseif reason ~= ""
                headline = reason;
            elseif isempty(answer)
                headline = "Press Suggest runs (R) to learn which runs to make next, or that it is time to stop.";
                if ~isempty(state.Rounds) && state.Rounds(end).Type == "suggested"
                    headline = "The runs are in the data. Press Suggest runs (R) for the next ones, or for the " + ...
                        "advice to stop.";
                end
                advice = "Nothing is computed before you ask. Then a smooth model of all runs is fitted, which " + ...
                    "takes from a few seconds to a minute. Stop ends it.";
            elseif obj.isStale(state)
                kind = "warning";
                what = "Goals, gain or data have changed";
                if state.Next.Ask.Condition ~= obj.conditionStamp()
                    what = "The condition on the settings may have changed";
                end
                headline = what + " since these runs were suggested. Suggest again, or make them anyway.";
                if nextRows(state) == 0
                    headline = what + " since this answer. Suggest again.";
                end
            end
            [ids, isWaiting] = obj.lateRuns(state);
            if any(isWaiting)
                parts = [advice, "Save sheet writes a sheet of the waiting runs (" + ...
                    strjoin(ids(isWaiting).', ", ") + "); Read results takes the filled one."];
                advice = strjoin(parts(parts ~= ""), string(newline) + newline);
            end
        end

        function text = bestText(obj, answer)
            % The setting recommended now, with the range of one new run.
            text = "";
            best = answer.Best;
            if height(best.Setting) == 0
                return
            end
            names = answer.Question.ResponseNames;
            parts = strings(1, 0);
            for k = find(~isnan(best.Lower))
                r = find(obj.ResponseNames == names(k), 1);
                parts(end+1) = names(k) + " " + obj.spanText(best.Lower(k), best.Upper(k), r); %#ok<AGROW>
            end
            text = "Best setting now: " + obj.settingText(best.Setting) + ".";
            if ~isempty(parts)
                text = text + " One new run there: " + strjoin(parts, ", ") + ".";
            end
        end

        function text = spanText(obj, low, high, r)
            % "87.5 to 91.1 %", in as many digits as its width deserves.
            text = patworks.doe.internal.valueText([low, high], high - low, obj.Units(r));
        end

        function text = nextNote(obj, state)
            % Why the selected run, and what is expected there.
            text = "";
            if nextRows(state) == 0
                return
            end
            k = obj.SelectedRun;
            next = state.Next;
            answer = obj.answerOf(state);
            isChanged = ~isequaln(next.Settings(k, :), answer.Settings(k, :));
            isMoved = ~sameSettings(obj.Schema, next.Settings(k, :), next.Made(k, :));
            text = next.RunIDs(k) + ": ";
            if isChanged
                text = text + "Changed by hand.";
            else
                text = text + answer.Details.Reason(k);
            end
            if isMoved
                text = text + " Made at " + obj.settingText(next.Made(k, :)) + "; that setting counts.";
            end
            [~, lower, upper] = obj.expectedNext(state);
            said = strings(1, 0);
            if ~isChanged && ~isMoved                  % the reason gives the range of the first goal
                kinds = answer.Question.Goals;
                first = [find(isGoal(kinds), 1), find(kinds == "limit", 1)];
                said = answer.Question.ResponseNames(first(1));
            end
            parts = strings(1, 0);
            for r = find(~isnan(lower(k, :)) & ~ismember(obj.ResponseNames, said))
                parts(end+1) = obj.ResponseNames(r) + " " + obj.spanText(lower(k, r), upper(k, r), r); %#ok<AGROW>
            end
            if ~isempty(parts)
                word = " Expected: ";
                if ~isempty(said)
                    word = " Also: ";
                end
                text = text + word + strjoin(parts, ", ") + ".";
            end
            chance = answer.Details.LimitChance(k);
            if ~isChanged && ~isMoved && ~isnan(chance) && any(isfinite(answer.Question.Limits), 'all')
                text = text + " Chance to keep every limit: " + percentText(chance) + ".";
            end
        end

        function onSuggest(obj)
            % Suggest runs, which is Stop while they are computed.
            if obj.IsRunning
                obj.cancelSearch();
            else
                obj.suggestRuns(obj.UI.NextCount.Value);
            end
        end

        function onNextPicked(obj, event)
            if ~isempty(event.Indices) && event.Indices(1, 1) ~= obj.SelectedRun && ...
                    event.Indices(1, 1) <= nextRows(obj.State)
                obj.selectRun(event.Indices(1, 1));
            end
        end

        function onNextEdited(obj, event)
            % A cell of the table of suggested runs: a setting, a result
            % (decimal comma or point; empty = none) or the state.
            state = obj.State;
            row = event.Indices(1);
            place = event.Indices(2) - 1;
            numFactors = numel(obj.Schema.Names);
            count = numel(obj.ResponseNames);
            if place <= numFactors
                obj.setNextRun(row, withValue(obj.Schema, state.Next.Made(row, :), place, event.NewData));
                return
            end
            r = place - numFactors - 1;
            next = state.Next;
            if r <= count
                next.Values(row, r) = typedNumber(event.NewData, NaN);
                if ~isnan(next.Values(row, r)) && ismember(next.States(row), ["failed" "skipped"])
                    next.States(row) = "";                     % it has a result after all
                end
                action = next.RunIDs(row) + ": " + obj.ResponseNames(r);
            else
                next.States(row) = unusedStates(string(event.NewData));
                action = next.RunIDs(row) + ": " + string(event.NewData);
            end
            state.Next = next;
            obj.SelectedRun = row;
            obj.edit(action, state);
        end

        function saveNextFromDialog(obj)
            obj.requireDialog("Save sheet...", "saveNextSheet(app, file)");
            name = "waiting-runs.csv";
            words = 'Save the sheet of the runs without a result';
            if isempty(obj.lateRuns(obj.State))
                obj.nextRun(1);
                plan = obj.recordOf(obj.State);
                number = 2;
                if isfield(plan, 'RoundNumber')
                    number = max(plan.RoundNumber) + 1;
                end
                name = "round" + number + ".csv";
                words = 'Save the sheet of the suggested runs';
            end
            [file, folder] = uiputfile('*.csv', words, name);
            if ~isequal(file, 0)
                obj.saveNextSheet(fullfile(folder, file), Overwrite=true, ...      % the dialog asked
                    AnotherDay=logical(obj.UI.NextDay.Value));
            end
        end

        function readNextFromDialog(obj)
            obj.requireDialog("Read results...", "readNextResults(app, file)");
            [file, folder] = uigetfile({'*.csv;*.txt;*.xlsx', 'Result sheets'}, 'Read the results of the suggested runs');
            if ~isequal(file, 0)
                obj.readNextResults(fullfile(folder, file));
            end
        end
        % ---- plots -------------------------------------------------------------

        function buildPlots(obj)
            % Four pages on top of each other; only the one shown is visible
            % and drawn. All but Goals are filled when they are first shown.
            T = patworks.app.internal.AppTheme;
            half = patworks.app.internal.TileHeader.HalfWidth;
            parent = obj.Layout.Plots;
            grid = {'Padding', [0 0 0 0], 'RowSpacing', T.Spacing, 'ColumnSpacing', T.Spacing, ...
                'BackgroundColor', T.Background};
            goals = uigridlayout(parent, [2 2], 'RowHeight', {'1.35x', '1x'}, grid{:});
            model = uigridlayout(parent, [2 2], 'RowHeight', {'1x', '1x'}, grid{:}, 'Visible', 'off');
            confirm = uigridlayout(parent, [2 1], 'RowHeight', {'1x', '1x'}, grid{:}, 'Visible', 'off');
            next = uigridlayout(parent, [3 1], 'RowHeight', {36, '2.1x', '1x'}, grid{:}, 'Visible', 'off');
            obj.Layout.Pages = [goals, model, confirm, next];
            for page = obj.Layout.Pages
                page.Layout.Row = 1;
                page.Layout.Column = 1;
            end

            [ax, obj.Headers.Map] = obj.ownPlot(goals, 1, 1, "Map", "image", 3, half);
            obj.Axes.Map = ax;
            ax.ButtonDownFcn = @(~, ~) obj.onMapPress(ax);
            obj.Graphics.Map = obj.mapGraphics(ax);
            [ax, obj.Headers.Effects] = obj.ownPlot(goals, 1, 2, "Effects", "scatter", 3, half);
            obj.Axes.Effects = ax;
            ax.ButtonDownFcn = @(~, ~) obj.onOwnPlotPress(ax);
            ax.TickLabelInterpreter = 'none';
            ax.YDir = 'reverse';
            obj.Graphics.Effects = effectGraphics(ax);

            obj.Views.Fit = obj.runPlot(goals, 2, 1, "FitPlot", "Measured against predicted", ...
                "Measured", "Predicted");
            obj.Views.Fit.setDiagonal(true);
            obj.buildBestTile(goals);
            obj.Axes.Fit = obj.Views.Fit.Axes;
            for name = ["MapLimits" "Effects" "Fit" "Tables" "Residuals" "ConfirmTable" "Curves" "Progress"]
                obj.Drawn.(name) = "";
            end
        end

        function buildShownPage(obj)
            % The plots and tables of the other pages, when the page is first shown.
            if obj.Page == "goals" || obj.Page == "model" && isfield(obj.Views, 'Residuals') || ...
                    obj.Page == "confirm" && isfield(obj.Axes, 'Confirm') || ...
                    obj.Page == "next" && isfield(obj.Axes, 'Progress')
                return
            end
            % MATLAB's own navigation goes on the new plots once their
            % ButtonDownFcn are set, as at the opening (plotsAdded).
            setappdata(obj.Figure, 'PATworksNavigationDeferred', true);
            switch obj.Page
                case "model"
                    obj.buildModelPage(obj.Layout.Pages(2));
                case "confirm"
                    obj.buildConfirmPage(obj.Layout.Pages(3));
                otherwise
                    obj.buildNextPage(obj.Layout.Pages(4));
            end
            obj.plotsAdded();
        end

        function buildModelPage(obj, model)
            % Terms, analysis of variance and the two plots of the residuals.
            obj.UI.Coefficients = obj.tableTile(model, 1, 1, "Terms of the model", 'Coefficients');
            obj.UI.Anova = obj.tableTile(model, 1, 2, "Analysis of variance", 'Anova');
            hasMixture = any(obj.Schema.Types == "mixture");
            % The terms keep a width that holds their names; in a small window
            % the table scrolls sideways, and its last columns matter least.
            terms = obj.termList("quadratic").Names;
            termWidth = min(max(6*max(strlength(terms)) + 10, 100), 180);
            if hasMixture
                set(obj.UI.Coefficients, 'ColumnName', {'Term', 'Estimate', 'p', '95 % range'}, ...
                    'ColumnWidth', {termWidth, 66, 52, 108}, 'Tooltip', ...
                    ['A part alone: the prediction for the pure part. A pair: four times the bend away ' ...
                    'from the straight line at half and half.']);
            else
                set(obj.UI.Coefficients, 'ColumnName', {'Term', 'Keep', 'Estimate', 'p', '95 % range', 'VIF'}, ...
                    'ColumnWidth', {termWidth, 44, 65, 52, 104, 40}, ...
                    'ColumnEditable', [false true false false false false], ...
                    'CellEditCallback', @(~, event) obj.guarded(@() obj.onTermEdited(event)), 'Tooltip', ...
                    ['Estimate: change of the response from the centre to the high end of a factor; from low ' ...
                    'to high it is double, except for squares. Keep: clear the box to leave a term out. ' ...
                    'VIF: 1 when a term does not depend on the others.']);
            end
            set(obj.UI.Anova, 'ColumnName', {'Source', 'DF', 'Mean sq.', 'F', 'p'}, ...
                'ColumnWidth', {'1x', 48, 66, 50, 52}, 'Tooltip', ...
                ['Mean sq.: mean square. Small p: more than scatter. Lack of fit: small p means that the ' ...
                'model misses something.']);
            obj.Views.Residuals = obj.runPlot(model, 2, 1, "ResidualPlot", "Residual against predicted", ...
                "Predicted", "Measured - predicted");
            obj.Views.Residuals.setZeroLines(true, "y");
            obj.Views.Order = obj.runPlot(model, 2, 2, "OrderPlot", "Residual in run order", ...
                "Run order", "Measured - predicted");
            obj.Graphics.NormalLine = line(obj.Views.Order.Axes, NaN, NaN, 'LineWidth', 1, 'Tag', 'NormalLine', ...
                'Color', patworks.plotting.internal.colorRgb(patworks.plotting.Style.ReferenceColor), ...
                'HandleVisibility', 'off', 'HitTest', 'off', 'PickableParts', 'none');
            obj.Axes.Residuals = obj.Views.Residuals.Axes;
            obj.Axes.Order = obj.Views.Order.Axes;
        end

        function buildConfirmPage(obj, confirm)
            % The new runs against the range for their mean, and their table.
            [ax, obj.Headers.Confirm] = obj.ownPlot(confirm, 1, 1, "Confirm", "scatter", 1, ...
                patworks.app.internal.TileHeader.FullWidth);
            obj.Axes.Confirm = ax;
            obj.Headers.Confirm.setTitle("New runs against the range the model gives for their mean");
            ax.ButtonDownFcn = @(~, ~) obj.onOwnPlotPress(ax);
            ax.TickLabelInterpreter = 'none';
            ax.YDir = 'reverse';
            obj.Graphics.Confirm = confirmGraphics(ax, numel(obj.ResponseNames));
            obj.UI.ConfirmTable = obj.tableTile(confirm, 2, 1, "Results of the new runs", 'ConfirmTable');
            count = numel(obj.ResponseNames);
            set(obj.UI.ConfirmTable, 'ColumnName', cellstr(["Run", responseLabels(obj.ResponseNames, obj.Units)]), ...
                'ColumnEditable', [false, true(1, count)], ...
                'CellEditCallback', @(~, event) obj.guarded(@() obj.onConfirmEdited(event)), ...
                'Tooltip', 'Type the results here, or read them from the filled sheet. Empty: not measured yet.');
        end

        function buildNextPage(obj, page)
            % What to do now, one curve per factor, the progress, and the runs.
            T = patworks.app.internal.AppTheme;
            half = patworks.app.internal.TileHeader.HalfWidth;
            obj.UI.NextHeadline = uilabel(page, 'Text', '', 'Tag', 'NextHeadline', 'FontName', T.FontName, ...
                'FontSize', T.FontSize, 'FontWeight', 'bold', 'FontColor', T.Text, 'WordWrap', 'on', ...
                'VerticalAlignment', 'top');
            obj.UI.NextHeadline.Layout.Row = 1;
            plots = uigridlayout(page, [1 2], 'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, ...
                'BackgroundColor', T.Background);
            plots.Layout.Row = 2;
            obj.buildCurves(plots, half);
            [ax, obj.Headers.Progress] = obj.ownPlot(plots, 1, 2, "Progress", "scatter", 3, half);
            obj.Axes.Progress = ax;
            ax.ButtonDownFcn = @(~, ~) obj.onOwnPlotPress(ax);
            ax.YLabel.Interpreter = 'none';
            obj.Graphics.Progress = progressGraphics(ax);

            tile = uigridlayout(page, [3 1], 'RowHeight', {T.RowHeight, '1x', 48}, 'Padding', [0 0 0 0], ...
                'RowSpacing', 2, 'BackgroundColor', T.Background);
            tile.Layout.Row = 3;
            obj.UI.NextTitle = uilabel(tile, 'Text', '', 'FontName', T.FontName, 'FontSize', T.FontSize, ...
                'FontWeight', 'bold', 'FontColor', T.Text, 'Tag', 'NextTitle');
            schema = obj.Schema;
            count = numel(obj.ResponseNames);
            headers = ["Run", schema.Names, "Expected", responseLabels(obj.ResponseNames, obj.Units), "State", "Why"];
            format = repmat({'char'}, 1, numel(headers));
            for f = find(schema.Types == "categorical")
                format{f + 1} = reshape(cellstr(schema.Levels{f}), 1, []);
            end
            format{end - 1} = {'waiting', 'made', 'failed', 'withdrawn', 'skipped'};
            isEditable = [false, true(1, numel(schema.Names)), false, true(1, count), true, false];
            obj.UI.NextTable = uitable(tile, 'Tag', 'NextTable', 'RowName', {}, 'FontSize', T.StatusFontSize, ...
                'ColumnName', cellstr(headers), 'ColumnFormat', format, 'ColumnEditable', isEditable, ...
                'ColumnWidth', nextWidths(headers, schema), 'Tooltip', ...
                ['Type the results here, or read them from the filled sheet. Expected: the 95 % range of one new ' ...
                'run. State: failed (nothing usable came out), withdrawn (known to be wrong) or skipped (not ' ...
                'made). A setting can be changed as well'], ...
                'CellSelectionCallback', @(~, event) obj.guarded(@() obj.onNextPicked(event)), ...
                'CellEditCallback', @(~, event) obj.guarded(@() obj.onNextEdited(event)));
            obj.UI.MarkedRun = 0;
            obj.UI.NextNote = uilabel(tile, 'Text', '', 'Tag', 'NextNote', 'FontName', T.FontName, ...
                'FontSize', T.StatusFontSize, 'WordWrap', 'on', 'VerticalAlignment', 'top', 'FontColor', T.Text);
        end

        function buildCurves(obj, parent, infoWidth)
            % One small plot per factor, all with the same scale up. Up to three
            % lie below each other, more in two columns.
            T = patworks.app.internal.AppTheme;
            schema = obj.Schema;
            number = min(numel(schema.Names), obj.MaxCurves);
            numColumns = 1 + (number > 3);
            holder = uipanel(parent, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'CurvesTile');
            holder.Layout.Row = 1;
            holder.Layout.Column = 1;
            layout = tiledlayout(holder, ceil(number/numColumns), numColumns, 'TileSpacing', 'compact', ...
                'Padding', 'compact');
            set(layout.YLabel, 'String', ' ', 'Interpreter', 'none', 'FontSize', T.points(T.FontSize), ...
                'Color', T.Text);
            curves = gobjects(1, number);
            for f = 1:number
                ax = nexttile(layout, f);
                hold(ax, 'on');
                T.styleAxes(ax, "scatter");
                ax.Tag = "Curve:" + schema.Names(f);
                ax.TickLabelInterpreter = 'none';
                % No toolbar of MATLAB: its button would lie on the name of the
                % axis above, and there is nothing to zoom into.
                setappdata(ax, 'PATworksPromptShown', true);
                ax.FontSize = T.points(T.StatusFontSize);
                set(ax.XLabel, 'Interpreter', 'none', 'String', factorLabel(schema, f), ...
                    'FontSize', T.points(T.StatusFontSize));
                if numColumns == 2 && mod(f, 2) == 0
                    ax.YTickLabel = {};          % the same scale as its neighbour
                end
                curves(f) = ax;
                graphics(f) = curveGraphics(ax); %#ok<AGROW> a few plots
                patworks.app.internal.nativeNavigation(ax);
            end
            obj.Headers.Curves = patworks.app.internal.TileHeader(curves(1), Tag="CurvesPlot", InfoLines=3, ...
                InfoWidth=infoWidth, Layout=layout);
            obj.own(obj.Headers.Curves);
            obj.Axes.Curves = curves;
            obj.Graphics.Curves = graphics;
            obj.Graphics.CurvesLegend = [];
        end

        function [ax, header] = ownPlot(obj, page, row, column, name, mode, numLines, infoWidth)
            % An axes in its own tiled layout, so that no tile moves another.
            T = patworks.app.internal.AppTheme;
            holder = uipanel(page, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', name + "Tile");
            holder.Layout.Row = row;
            holder.Layout.Column = column;
            layout = tiledlayout(holder, 1, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            ax = nexttile(layout, 1);
            hold(ax, 'on');
            T.styleAxes(ax, mode);
            ax.Tag = name + "Plot";
            header = patworks.app.internal.TileHeader(ax, Tag=name + "Plot", InfoLines=numLines, ...
                InfoWidth=infoWidth, Layout=layout);
            obj.own(header);
            patworks.app.internal.nativeNavigation(ax);
        end

        function view = runPlot(obj, page, row, column, tag, name, xText, yText)
            % A plot with one point per run; a click names the run.
            T = patworks.app.internal.AppTheme;
            holder = uipanel(page, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', tag + "Tile");
            holder.Layout.Row = row;
            holder.Layout.Column = column;
            layout = tiledlayout(holder, 1, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            view = patworks.app.internal.ScatterView(nexttile(layout, 1), Title=name, XLabel=xText, ...
                YLabel=yText, Tag=tag, MaxLabels=1, FixedHeader=true, Layout=layout, ...
                LegendLocation="corner");
            obj.own(view);
            view.ResetFcn = @() obj.guarded(@() obj.resetView());
            obj.own(listener(view, 'PointsClicked', @(~, data) obj.guarded(@() obj.onRunClicked(data))));
        end

        function [uit, label] = tableTile(~, page, row, column, name, tag)
            % A table under a bold title.
            T = patworks.app.internal.AppTheme;
            tile = uigridlayout(page, [2 1], 'RowHeight', {T.RowHeight, '1x'}, 'Padding', [0 0 0 0], ...
                'RowSpacing', 2, 'BackgroundColor', T.Background);
            tile.Layout.Row = row;
            tile.Layout.Column = column;
            label = uilabel(tile, 'Text', name, 'FontName', T.FontName, 'FontSize', T.FontSize, ...
                'FontWeight', 'bold', 'FontColor', T.Text, 'Tag', [tag 'Title']);
            uit = uitable(tile, 'Tag', tag, 'RowName', {}, 'FontSize', T.StatusFontSize);
        end

        function buildBestTile(obj, page)
            % The setting in force: factors, predictions, a note and the button.
            T = patworks.app.internal.AppTheme;
            tile = uigridlayout(page, [4 1], 'RowHeight', {T.RowHeight, '1x', 66, T.RowHeight}, ...
                'Padding', [0 0 0 0], 'RowSpacing', 2, 'BackgroundColor', T.Background);
            tile.Layout.Row = 2;
            tile.Layout.Column = 2;
            obj.UI.BestTitle = uilabel(tile, 'Text', '', 'FontName', T.FontName, 'FontSize', T.FontSize, ...
                'FontWeight', 'bold', 'FontColor', T.Text, 'Tag', 'BestTitle');
            obj.UI.Best = uitable(tile, 'Tag', 'BestTable', 'RowName', {}, 'FontSize', T.StatusFontSize, ...
                'ColumnName', {'Name', 'Value', '95 % range', 'Limits'}, ...
                'ColumnWidth', {'1x', 70, 90, 54}, 'Tooltip', ...
                ['95 % range: where one new run is expected, for each response by itself. ' ...
                'Limits: is that range inside them?']);
            obj.UI.BestNote = uilabel(tile, 'Text', '', 'Tag', 'BestNote', 'FontName', T.FontName, ...
                'FontSize', T.StatusFontSize, 'WordWrap', 'on', 'VerticalAlignment', 'top', 'FontColor', T.Text);
            buttons = uigridlayout(tile, [1 2], 'ColumnWidth', {190, '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background);
            obj.UI.KeepInside = uibutton(buttons, 'Text', 'Keep the range inside', 'Tag', 'KeepInside', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onKeepInside()));
        end

        function onKeepInside(obj)
            what = "interval";
            if obj.State.Require == "interval"
                what = "prediction";
            end
            obj.setRequire(what);
        end

        function g = mapGraphics(obj, ax)
            % Everything the map draws, made once and moved: bottom to top.
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            quiet = {'HitTest', 'off', 'PickableParts', 'none'};
            grey = patworks.plotting.internal.colorRgb(S.ReferenceColor);
            coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            colormap(ax, patworks.plotting.internal.colorMap('viridis'));
            % A flat picture: what is made later lies on top.
            ax.SortMethod = 'childorder';
            g = struct();
            g.Surface = surface(ax, [0 1; 0 1], [0 0; 1 1], zeros(2), ones(2, 2, 3), 'EdgeColor', 'none', ...
                'FaceColor', 'interp', 'Tag', 'MapSurface', quiet{:});
            % For a triangle: lines of equal share of each part, every 20 %.
            share = 0.2:0.2:0.8;
            gap = NaN(size(share));
            level = sqrt(3)/2*share;
            rest = sqrt(3)/2*(1 - share);
            x = [share/2; 1 - share/2; gap; share; (1 + share)/2; gap; 1 - share; (1 - share)/2; gap];
            y = [level; level; gap; 0*share; rest; gap; 0*share; rest; gap];
            g.Shares = line(ax, x(:), y(:), 'Color', [0.13 0.15 0.18 0.18], 'LineWidth', 0.5, 'Visible', 'off', ...
                'Tag', 'MapShares', quiet{:});
            g.Edge = line(ax, NaN, NaN, 'Color', grey, 'LineWidth', 1, 'Tag', 'MapEdge', quiet{:});
            g.Range = line(ax, NaN, NaN, 'Color', T.Accent, 'LineWidth', 0.8, 'Tag', 'MapRange', quiet{:});
            g.Mean = line(ax, NaN, NaN, 'Color', T.Accent, 'LineWidth', 2, 'Tag', 'MapMean', quiet{:});
            styles = {'-', '--', ':', '-.'};
            count = numel(obj.ResponseNames);
            g.Limits = gobjects(count, 2);
            for r = 1:count
                for side = 1:2
                    g.Limits(r, side) = line(ax, NaN, NaN, 'Color', coral, 'LineWidth', 1.8, ...
                        'LineStyle', styles{mod(r - 1, 4) + 1}, 'Tag', 'LimitContour', quiet{:});
                end
            end
            g.Runs = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', T.points(5), ...
                'Color', T.Text, 'MarkerFaceColor', [1 1 1], 'LineWidth', 1, 'Tag', 'MapRuns', quiet{:});
            % A white rim: the marks are dark, and so are the low colours.
            g.SettingRim = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', T.points(13), ...
                'Color', [1 1 1], 'LineWidth', 4.6, 'Tag', 'MapSettingRim', quiet{:});
            g.Setting = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', T.points(13), ...
                'Color', T.Selection, 'LineWidth', 2.2, 'Tag', 'MapSetting', quiet{:});
            g.ProposalRim = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', '+', 'MarkerSize', T.points(15), ...
                'Color', [1 1 1], 'LineWidth', 4, 'Tag', 'MapProposalRim', quiet{:});
            g.Proposal = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', '+', 'MarkerSize', T.points(13), ...
                'Color', T.Selection, 'LineWidth', 1.6, 'Tag', 'MapProposal', quiet{:});
            corner = {'FontName', T.FontName, 'FontSize', T.points(T.StatusFontSize), 'Color', T.Text, 'Interpreter', 'none', ...
                'Visible', 'off', 'HandleVisibility', 'off', 'Tag', 'TriangleCorner', quiet{:}};
            g.Corners = [text(ax, 0, -0.03, '', 'HorizontalAlignment', 'left', 'VerticalAlignment', 'top', corner{:}), ...
                text(ax, 1, -0.03, '', 'HorizontalAlignment', 'right', 'VerticalAlignment', 'top', corner{:}), ...
                text(ax, 0.5, sqrt(3)/2 + 0.02, '', 'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'bottom', corner{:})];
            g.Bar = colorbar(ax, 'FontName', S.FontName, 'FontSize', T.points(T.StatusFontSize), 'Tag', 'MapColorbar');
            g.Bar.Layout.Tile = 'east';
            g.Bar.Label.Interpreter = 'none';
            g.Legend = [];
        end

        function drawMap(obj, region, state)
            % The map of REGION: colours, limits, runs near the slice and the
            % setting in force. Also used while a slider moves (REGION is then
            % not that of the committed state).
            T = patworks.app.internal.AppTheme;
            g = obj.Graphics.Map;
            ax = obj.Axes.Map;
            schema = obj.Schema;
            isChance = obj.ColorBy == "chance";
            r = obj.Response;
            if ~isChance
                r = find(obj.ResponseNames == obj.ColorBy, 1);
            end
            label = responseLabels(obj.ResponseNames(r), obj.Units(r));
            kind = mapKind(region);
            set([g.Surface, g.Shares, g.Edge, g.Range, g.Mean, g.Runs, g.SettingRim, g.Setting, g.ProposalRim, ...
                g.Proposal, reshape(g.Limits, 1, [])], 'Visible', 'off');
            handles = gobjects(1, 0);
            labels = strings(1, 0);
            isTiled = kind == "plane" || kind == "triangle";
            if isTiled
                [X, Y, values, feasible, met] = obj.mapValues(region, state, r, isChance);
                [colors, limits] = mapColors(values, feasible, met, isChance, ...
                    obj.View.Entries{r}.AtRuns);
                Z = zeros(size(X));
                Z(~feasible) = NaN;                  % not drawn: white
                set(g.Surface, 'XData', X, 'YData', Y, 'ZData', Z, 'CData', colors, 'Visible', 'on');
                ax.CLim = limits;
                for k = find(any(isfinite(state.Limits), 2).')
                    for side = find(isfinite(state.Limits(k, :)))
                        level = state.Limits(k, side);
                        surfaceK = region.Predicted(:, :, k);
                        ofRange = state.Require == "interval" && ~isChance;
                        if ofRange
                            % Where the end of the range of a new run meets the
                            % limit: these lines bound the full colour.
                            ends = {region.Lower, region.Upper};
                            surfaceK = ends{side}(:, :, k);
                        end
                        surfaceK(~region.Feasible) = NaN;
                        [x, y] = contourLine(region.X, region.Y, surfaceK, level);
                        set(g.Limits(k, side), 'XData', x, 'YData', y, 'UserData', level, 'Visible', 'on');
                        handles(end+1) = g.Limits(k, side); %#ok<AGROW>
                        labels(end+1) = obj.limitLabel(k, side, level, ofRange); %#ok<AGROW>
                    end
                end
                % Named whenever a setting can be excluded, also on a slice where
                % none is: the legend must not change while a slider moves.
                mixtures = schema.Names(schema.Types == "mixture");
                if ~isempty(obj.Constraint) || any(ismember(state.Axes, mixtures))
                    [x, y] = edgeLine(region, kind);
                    set(g.Edge, 'XData', x, 'YData', y, 'Visible', 'on');
                    handles(end+1) = g.Edge;
                    labels(end+1) = "Edge of allowed area";
                    if kind == "triangle"
                        labels(end) = "Edge (grid: 20 % steps)";
                    end
                end
            else
                [handles, labels] = obj.drawMapLines(region, state, r, kind);
            end

            limitLabels = labels(startsWith(labels, [obj.ResponseNames + " at ", obj.ResponseNames + " range "]));
            [x, y] = obj.runsOnMap(state, r, kind);
            set(g.Runs, 'XData', orNaN(x), 'YData', orNaN(y), 'Visible', 'on');
            handles(end+1) = g.Runs;
            labels(end+1) = "Runs near here";
            if isempty(x)
                % The entry stays, so that the legend keeps its height.
                labels(end) = "Runs near here: none";
            end
            [x, y] = obj.onMap(obj.View.Setting, state, r, kind);
            words = struct('best', "Best setting", 'own', "Your setting", 'centre', "Middle of the region", ...
                'searching', "Last setting");
            set([g.SettingRim, g.Setting], 'XData', x, 'YData', y, 'Visible', 'on');
            set(g.Setting, 'LineWidth', 2.2, 'Color', T.Selection);
            handles(end+1) = g.Setting;
            labels(end+1) = words.(obj.View.Source);
            away = obj.awayText(obj.View.Setting, state);
            if away ~= ""
                % The setting lies on another slice: a thin ring says where.
                words = struct('best', "Best", 'own', "Yours", 'centre', "Middle", 'searching', "Last");
                labels(end) = words.(obj.View.Source) + ": at " + away;
                set(g.Setting, 'LineWidth', 1, 'Color', T.MutedText);
            end
            % Two columns, unless the limits or the factors off the map have long
            % names: neither changes while a slider moves, so the height stays.
            isLong = any(strlength(limitLabels) > 22) || hasLongValue(schema, state.Axes);
            obj.Graphics.Map.Legend = placedLegend(g.Legend, ax, handles, labels, 2 - isLong, 30);

            set([g.Corners, g.Shares], 'Visible', matlab.lang.OnOffSwitchState(kind == "triangle"));
            g.Bar.Visible = matlab.lang.OnOffSwitchState(isTiled);
            obj.placeMapAxes(ax, state, kind, label);
            if isTiled
                barText = "Predicted " + label;
                if isChance
                    barText = "Chance (%)";
                    g.Bar.Ticks = 0:10:100;
                else
                    g.Bar.Ticks = patworks.app.internal.niceTicks(limits);
                end
                if string(g.Bar.Label.String) ~= barText
                    g.Bar.Label.String = barText;
                end
            end
            obj.drawProposal(state);
            obj.describeMap(region, state, label, isChance, kind);
        end

        function [X, Y, values, feasible, met] = mapValues(obj, region, state, r, isChance)
            % What the colours show, where it can be run and where it is full colour.
            if isChance
                chance = obj.chanceNow();
                X = chance.Result.Grid1;
                Y = chance.Result.Grid2;
                values = 100*chance.Result.JointProbability;
                feasible = chance.Feasible;
                met = true(size(X));
                return
            end
            X = region.X;
            Y = region.Y;
            values = region.Predicted(:, :, r);
            feasible = region.Feasible;
            met = region.AllMet;
            if ~any(isfinite(state.Limits), 'all')
                met(:) = true;       % nothing to meet: full colour
            end
        end

        function [handles, labels] = drawMapLines(obj, region, state, r, kind)
            % One numeric factor: the prediction with the range of a new run.
            % Only categories: a dot with its range for each label.
            g = obj.Graphics.Map;
            handles = [g.Mean, g.Range];
            labels = ["Prediction", "95 % range of a new run"];
            if kind == "line"
                x = region.X;
                middle = region.Predicted(:, 1, r);
                low = region.Lower(:, 1, r);
                high = region.Upper(:, 1, r);
                hidden = ~region.Feasible;
                middle(hidden) = NaN;
                low(hidden) = NaN;
                high(hidden) = NaN;
                set(g.Mean, 'XData', x, 'YData', middle, 'LineStyle', '-', 'Marker', 'none');
                set(g.Range, 'XData', [x; NaN; x], 'YData', [low; NaN; high]);
                span = [x(1), x(end)];
            else
                [middle, low, high] = obj.labelPredictions(state, r);
                x = (1:numel(middle)).';
                set(g.Mean, 'XData', x, 'YData', middle, 'LineStyle', 'none', 'Marker', 'o', ...
                    'MarkerFaceColor', g.Mean.Color);
                xs = [x, x, NaN(size(x))].';
                ys = [low, high, NaN(size(x))].';
                set(g.Range, 'XData', xs(:), 'YData', ys(:));
                span = [0.5, numel(x) + 0.5];
            end
            set([g.Mean, g.Range], 'Visible', 'on');
            if ~obj.View.Entries{r}.HasRange
                handles = g.Mean;
                labels = "Prediction";
            end
            for side = find(isfinite(state.Limits(r, :)))
                level = state.Limits(r, side);
                set(g.Limits(r, side), 'XData', span, 'YData', [level level], 'UserData', level, 'Visible', 'on');
                handles(end+1) = g.Limits(r, side); %#ok<AGROW>
                labels(end+1) = obj.limitLabel(r, side, level, false); %#ok<AGROW>
            end
        end

        function [middle, low, high] = labelPredictions(obj, state, r)
            % Predictions for every label of the factor across, the others as in the slice.
            schema = obj.Schema;
            f = find(schema.Names == state.Axes(1), 1);
            levels = reshape(schema.Levels{f}, [], 1);
            columns = cell(1, numel(schema.Names));
            for k = 1:numel(columns)
                if k == f
                    columns{k} = levels;
                else
                    columns{k} = repmat(state.Slice.(schema.Names(k)), numel(levels), 1);
                end
            end
            settings = table(columns{:}, VariableNames=cellstr(schema.Names));
            [middle, low, high] = obj.View.Models{r}.predict(settings, Interval="prediction");
        end

        function text = limitLabel(obj, r, side, level, ofRange)
            % OFRANGE: the line is where the end of the range of a new run
            % meets the limit, not the prediction.
            words = [" at least ", " at most "];
            if ofRange
                words = " range " + ["≥ ", "≤ "];
            end
            text = obj.ResponseNames(r) + words(side) + obj.withUnit(level, r);
        end

        function [x, y] = onMap(obj, setting, state, r, kind)
            % Where a setting lies on the map (height: the prediction, for lines).
            axesNames = state.Axes;
            value = setting.(axesNames(1));
            switch kind
                case "plane"
                    x = value;
                    y = setting.(axesNames(2));
                case "triangle"
                    second = setting.(axesNames(2));
                    third = setting.(axesNames(3));
                    total = value + second + third;
                    x = (second + third/2)/total;
                    y = sqrt(3)/2*third/total;
                otherwise
                    x = value;
                    if kind == "labels"
                        schema = obj.Schema;
                        x = find(schema.Levels{schema.Names == axesNames(1)} == string(value), 1);
                    end
                    predicted = obj.predictionsAt(setting, obj.View.Models(r));
                    y = predicted(1);
            end
        end

        function [x, y] = runsOnMap(obj, state, r, kind)
            % The runs within 5 % of the slice; for lines at their measured value.
            schema = obj.Schema;
            D = obj.dataOf(state);
            near = true(height(D.Runs), 1);
            for f = freeFactors(schema, state.Axes)
                name = schema.Names(f);
                if schema.Types(f) == "categorical"
                    near = near & string(D.Runs.(name)) == state.Slice.(name);
                else
                    near = near & abs(D.Runs.(name) - state.Slice.(name)) <= 0.05*diff(schema.Bounds(f, :));
                end
            end
            isLine = kind == "line" || kind == "labels";
            if isLine
                near = near & ~isnan(D.Y(:, r));
            end
            rows = find(near).';
            [x, y] = deal(NaN(1, numel(rows)));
            for k = 1:numel(rows)
                if isLine
                    value = D.Runs.(state.Axes(1))(rows(k));
                    x(k) = k;
                    if kind == "line"
                        x(k) = value;
                    else
                        x(k) = find(schema.Levels{schema.Names == state.Axes(1)} == string(value), 1);
                    end
                    y(k) = D.Y(rows(k), r);
                else
                    [x(k), y(k)] = obj.onMap(D.Runs(rows(k), :), state, r, kind);
                end
            end
        end

        function text = awayText(obj, setting, state)
            % "Time 52.5 min" when the setting is not on this slice.
            schema = obj.Schema;
            text = "";
            for f = freeFactors(schema, state.Axes)
                name = schema.Names(f);
                value = setting.(name);
                if schema.Types(f) == "categorical"
                    away = string(value) ~= state.Slice.(name);
                else
                    away = abs(value - state.Slice.(name)) > 1e-6*diff(schema.Bounds(f, :));
                end
                if away
                    text = obj.valueText(name, value);
                    return
                end
            end
        end

        function tf = proposalHolds(obj, state)
            % Is the clicked point on the map of STATE? Another slice or other
            % axes (undo, a slider) make it a point of a map that is gone.
            tf = ~isempty(obj.Proposal) && isequaln(obj.ProposalView, ...
                struct('Axes', state.Axes, 'Slice', state.Slice));
        end

        function drawProposal(obj, state)
            % The point clicked on the map, until it is used or dropped.
            handle = [obj.Graphics.Map.ProposalRim, obj.Graphics.Map.Proposal];
            if ~obj.proposalHolds(state)
                set(handle, 'Visible', 'off');
                return
            end
            kind = mapKind(obj.View.Region);
            r = find(obj.ResponseNames == obj.ColorBy, 1);
            if isempty(r)
                r = obj.Response;
            end
            [x, y] = obj.onMap(obj.Proposal, state, r, kind);
            set(handle, 'XData', x, 'YData', y, 'Visible', 'on');
        end

        function placeMapAxes(obj, ax, state, kind, label)
            % Limits and labels of the map axes, set only when what it shows changes
            % (a zoom of the user stays).
            schema = obj.Schema;
            key = kind + "|" + strjoin(state.Axes, "|");
            isLine = kind == "line" || kind == "labels";
            if isLine
                key = key + "|" + label + "|" + numberKey(state.Limits) + "|" + modelsKey(state) + "|" + ...
                    structCode(state.Slice);
            end
            if key == obj.Drawn.MapLimits
                return
            end
            obj.Drawn.MapLimits = key;
            shown = matlab.lang.OnOffSwitchState(kind ~= "triangle");
            ax.XAxis.Visible = shown;
            ax.YAxis.Visible = shown;
            ax.Box = shown;
            set(ax, 'XGrid', shown, 'YGrid', shown);    % a triangle has lines of its own
            ax.XTickMode = 'auto';
            ax.XTickLabelMode = 'auto';
            ax.DataAspectRatioMode = 'auto';
            if kind == "triangle"
                ax.XLim = [-0.05 1.05];
                ax.YLim = [-0.1 0.97];
                ax.DataAspectRatio = [1 1 1];
                for k = 1:3
                    obj.Graphics.Map.Corners(k).String = state.Axes(k);
                end
                return
            end
            across = find(schema.Names == state.Axes(1), 1);
            ax.XLabel.Interpreter = 'none';
            ax.YLabel.Interpreter = 'none';
            ax.XLabel.String = factorLabel(schema, across);
            if kind == "labels"
                levels = schema.Levels{across};
                ax.XLim = [0.5, numel(levels) + 0.5];
                ax.XTick = 1:numel(levels);
                ax.XTickLabel = cellstr(levels);
            else
                % A white band around the region: a ring in a corner stays whole
                % and clear of the axis numbers and the button.
                bounds = schema.Bounds(across, :);
                ax.XLim = bounds + 0.04*diff(bounds)*[-1 1];
            end
            if isLine
                ax.YLabel.String = "Predicted " + label;
                values = [];
                g = obj.Graphics.Map;
                for handle = [g.Mean, g.Range, g.Runs, reshape(g.Limits, 1, [])]
                    if handle.Visible == "on"
                        values = [values, handle.YData]; %#ok<AGROW> a few lines
                    end
                end
                ax.YLim = paddedLimits(values);
            else
                up = find(schema.Names == state.Axes(2), 1);
                ax.YLabel.String = factorLabel(schema, up);
                bounds = schema.Bounds(up, :);
                ax.YLim = bounds + 0.04*diff(bounds)*[-1 1];
            end
        end

        function describeMap(obj, region, state, label, isChance, kind)
            % Title and info lines of the map. The share of all settings does not
            % depend on the slice: while a slider moves it is that of the state.
            limited = any(isfinite(state.Limits), 'all');
            isInterval = state.Require == "interval";
            heading = "Predicted " + label;
            if isChance
                heading = "Chance to meet every limit";
            elseif limited && (kind == "plane" || kind == "triangle")
                heading = "Where the predictions meet the limits";
                if isInterval
                    heading = "Where the range of a new run stays inside";
                end
            end
            % The values of the slice come last: the sliders show them too, so
            % nothing is lost where many of them do not fit.
            parts = strings(1, 0);
            if isChance
                note = "Assumes independent scatter";
                if isscalar(obj.ResponseNames)
                    note = "From the scatter of your runs";
                elseif obj.chanceNow().Result.Joint
                    note = "Responses vary together as in runs";
                end
                parts(end+1) = note;
            elseif all(state.Goals == "none")
                parts(end+1) = "Set a goal or limit to see its area";
            elseif limited && ~isempty(region)
                if isnan(region.SliceShare)
                    parts(end+1) = "No setting on this map can be run";
                else
                    words = "In full colour: ";
                    if kind == "line"                % a curve has no colours
                        words = "Prediction inside: ";
                        if isInterval
                            words = "Range inside: ";
                        end
                    end
                    parts(end+1) = words + percentText(region.SliceShare) + " of this map";
                end
                share = obj.View.Region.RegionShare;
                if ~isnan(share)
                    parts(end+1) = percentText(share) + " of all allowed settings";
                end
            elseif ~limited
                parts(end+1) = "No limits: every setting is allowed";
            end
            slice = string(fieldnames(state.Slice)).';
            for k = 1:numel(slice)
                words = obj.valueText(slice(k), state.Slice.(slice(k)));
                if k == 1
                    words = "at " + words;
                end
                parts(end+1) = words; %#ok<AGROW>
            end
            obj.Headers.Map.setTitle(heading);
            info = " ";
            if ~isempty(parts)
                info = strjoin(parts, " · ");
            end
            obj.Headers.Map.setInfo(info);
        end

        function drawEffects(obj)
            % What drives the response shown: its terms with their ranges.
            r = obj.Response;
            entry = obj.View.Entries{r};
            if entry.Key == obj.Drawn.Effects
                return
            end
            obj.Drawn.Effects = entry.Key;
            T = patworks.app.internal.AppTheme;
            g = obj.Graphics.Effects;
            ax = obj.Axes.Effects;
            obj.Headers.Effects.setTitle("What drives " + obj.ResponseNames(r));
            every = [g.Clear, g.ClearRange, g.Unclear, g.UnclearRange, g.Pure, g.PureRange];
            set(every, 'XData', NaN, 'YData', NaN);
            if entry.IsConstant
                g.Prompt.String = 'All values are equal';
                obj.showOwnPlot(ax, g, false);
                obj.Headers.Effects.setInfo(" ");
                return
            end
            terms = entry.Analysis.Coefficients;
            isBlend = height(entry.Analysis.Blending) > 0;
            if isBlend
                terms = asBends(entry.Analysis.Blending, obj.Schema);
            else
                terms = terms(terms.Term ~= "Intercept", :);
            end
            total = height(terms);
            if total == 0
                g.Prompt.String = 'The model has only an intercept';
                obj.showOwnPlot(ax, g, false);
                obj.Headers.Effects.setInfo(" ");
                return
            end
            if total > obj.MaxTerms
                size1 = abs(terms.tStatistic);
                if all(isnan(size1))
                    size1 = abs(terms.Estimate);
                end
                size1(isnan(size1)) = Inf;                % a pure part has no test: kept
                [~, order] = sort(size1, 'descend');
                terms = terms(sort(order(1:obj.MaxTerms)), :);
            end
            count = height(terms);
            y = (1:count).';
            isPure = isBlend & isnan(terms.pValue) & ~isnan(terms.Lower);
            isClear = terms.Lower > 0 | terms.Upper < 0;
            isClear = isClear & ~isPure;
            isUnclear = ~isClear & ~isPure;
            placeTerms(g.Clear, g.ClearRange, terms, y, isClear);
            placeTerms(g.Unclear, g.UnclearRange, terms, y, isUnclear);
            placeTerms(g.Pure, g.PureRange, terms, y, isPure);
            handles = gobjects(1, 0);
            labels = strings(1, 0);
            if any(isClear)
                handles(end+1) = g.Clear;
                labels(end+1) = "95 % range excludes 0";
            end
            if any(isUnclear)
                handles(end+1) = g.Unclear;
                labels(end+1) = "95 % range includes 0";
                if ~entry.HasError
                    labels(end) = "Estimate, no range";
                end
            end
            if any(isPure)
                handles(end+1) = g.Pure;
                labels(end+1) = "Prediction of the pure part";
            end
            obj.showOwnPlot(ax, g, true);
            % Three names are wider than half a 1024 px window: one column.
            obj.Graphics.Effects.Legend = placedLegend(g.Legend, ax, handles, labels, 2 - (numel(handles) > 2));
            ax.YTick = y;
            ax.YTickLabel = cellstr(termText(terms.Term));
            ax.YLim = [0.4, count + 0.6];
            ax.XLim = paddedLimits([terms.Estimate; terms.Lower; terms.Upper; 0]);
            unit = "";
            if obj.Units(r) ~= ""
                unit = " in " + obj.Units(r);
            end
            schema = obj.Schema;
            parts = strings(1, 0);
            if isBlend
                words = "Prediction or bend";
                parts = ["Pure part: its prediction" + unit, "Pair: bend at half and half"];
                % With other factors in the experiment there are rows for them
                % and for their products with the parts.
                if any(schema.Types ~= "mixture")
                    words = "Prediction, bend or change";
                end
                if any(schema.Types ~= "mixture" & schema.Types ~= "categorical")
                    parts(end+1) = "Others: from centre to high";
                end
            else
                words = "Difference";
                if any(schema.Types ~= "categorical")
                    words = "Change from centre to high";
                    parts = "Low to high: double, not for squares";
                end
            end
            for f = find(schema.Types == "categorical")
                parts(end+1) = schema.Names(f) + " compared with " + schema.Levels{f}(1); %#ok<AGROW>
            end
            if total > count
                parts(end+1) = count + " of " + total + " terms";
            end
            if ~entry.HasRange
                parts(end+1) = "No runs left to judge the scatter";
            elseif ~entry.HasError
                parts(end+1) = "The model fits these runs exactly: no scatter to judge";
            end
            obj.Headers.Effects.setInfo(strjoin(parts, " · "));
            ax.XLabel.Interpreter = 'none';
            ax.XLabel.String = words + unitText(obj.Units(r));
            set(ax.YAxis, 'FontSize', T.points(T.StatusFontSize));
        end

        function showOwnPlot(~, ax, g, shown)
            % The plot, or its message in an empty tile.
            ax.Visible = matlab.lang.OnOffSwitchState(shown);
            for name = string(fieldnames(g)).'
                if name ~= "Prompt" && ~isempty(g.(name)) && all(isvalid(g.(name)), 'all')
                    set(g.(name), 'Visible', matlab.lang.OnOffSwitchState(shown));
                end
            end
            g.Prompt.Visible = matlab.lang.OnOffSwitchState(~shown);
        end

        function drawFit(obj)
            % Measured against predicted for the response shown.
            r = obj.Response;
            entry = obj.View.Entries{r};
            view = obj.Views.Fit;
            obj.markRun(view, entry);
            if entry.Key == obj.Drawn.Fit
                return
            end
            obj.Drawn.Fit = entry.Key;
            T = patworks.app.internal.AppTheme;
            label = responseLabels(obj.ResponseNames(r), obj.Units(r));
            view.setTitle("Measured against predicted");
            view.Axes.XLabel.Interpreter = 'none';
            view.Axes.YLabel.Interpreter = 'none';
            view.Axes.XLabel.String = "Measured " + label;
            view.Axes.YLabel.String = "Predicted " + label;
            if entry.IsConstant
                view.setInfo(" ");
                view.setPrompt("All values are equal");
                return
            end
            view.setPrompt("");
            y = entry.Model.FittedResponse + entry.Model.Residuals;
            view.setPoints(y, entry.Model.FittedResponse, repmat("Runs", numel(y), 1), ...
                obj.dataOf(obj.State).RunIDs(entry.Use));
            obj.markRun(view, entry);
            statistics = entry.Analysis.Statistics;
            color = T.MutedText;
            if entry.IsMixed
                [groups, runs] = scatterParts(entry.Model);
                info = "Scatter between groups " + sprintf("%.3g", groups) + " · between runs " + ...
                    sprintf("%.3g", runs);
            else
                info = "R² " + shortNumber(statistics.R2) + " · predicted R² " + shortNumber(statistics.PredictedR2);
                if ~entry.HasRange
                    info = "R² 1 says nothing: no runs to spare";
                    color = T.Warning;
                elseif statistics.PredictedR2 < statistics.R2 - 0.2
                    info = info + " · new runs are predicted less well";
                    color = T.Warning;
                end
            end
            view.setInfo(info);
            view.Header.InfoText.Color = color;
        end

        function markRun(obj, view, entry)
            % Ring the marked run in a plot of the runs of this response.
            rows = zeros(1, 0);
            if obj.Highlighted > 0 && entry.Use(obj.Highlighted) && view.NumPoints == nnz(entry.Use)
                rows = nnz(entry.Use(1:obj.Highlighted));
            end
            if ~isequal(view.Highlighted, rows)
                view.highlight(rows);
            end
        end

        function drawBest(obj)
            % The setting in force in a table, with the range of a new run.
            T = patworks.app.internal.AppTheme;
            schema = obj.Schema;
            state = obj.State;
            view = obj.View;
            prediction = view.SettingPrediction;
            words = struct('best', "Best setting found", 'own', "Your setting", 'centre', "Middle of the region", ...
                'searching', "Searching the best setting ...");
            heading = words.(view.Source);
            note = obj.newRunNote();
            if note ~= ""
                heading = heading + " · " + note;
            end
            set(obj.UI.BestTitle, 'Text', heading, 'Tooltip', heading);
            numFactors = numel(schema.Names);
            count = numel(obj.ResponseNames);
            cells = repmat({''}, numFactors + count, 4);
            for f = 1:numFactors
                name = schema.Names(f);
                text = obj.valueText(name, view.Setting.(name));
                cells(f, 1:2) = {char(name), char(extractAfter(text, strlength(name) + 1))};
            end
            missed = zeros(1, 0);
            crossing = zeros(1, 0);
            for r = 1:count
                row = numFactors + r;
                range = "no range";
                if ~isnan(prediction.Lower(r))
                    range = shortNumber(prediction.Lower(r)) + " to " + shortNumber(prediction.Upper(r));
                end
                limits = state.Limits(r, :);
                inside = "";
                if any(isfinite(limits))
                    slack = 1e-9*max(1, abs(prediction.Predicted(r)));
                    if prediction.Predicted(r) < limits(1) - slack || prediction.Predicted(r) > limits(2) + slack
                        inside = "missed";
                        missed(end+1) = row; %#ok<AGROW>
                    elseif isnan(prediction.Lower(r))
                        inside = "–";
                    elseif prediction.Lower(r) >= limits(1) - slack && prediction.Upper(r) <= limits(2) + slack
                        inside = "inside";
                    else
                        inside = "crosses";
                        crossing(end+1) = row; %#ok<AGROW>
                    end
                end
                cells(row, :) = {char(obj.ResponseNames(r)), char(obj.withUnit(prediction.Predicted(r), r)), ...
                    char(range), char(inside)};
            end
            uit = obj.UI.Best;
            if ~isequal(uit.Data, cells)
                uit.Data = cells;
                removeStyle(uit);
                addStyle(uit, uistyle('FontWeight', 'bold'), 'row', numFactors + (1:count));
                if ~isempty(missed)
                    addStyle(uit, uistyle('FontColor', T.Error), 'cell', [missed.', repmat(4, numel(missed), 1)]);
                end
                if ~isempty(crossing)
                    addStyle(uit, uistyle('FontColor', T.Warning), 'cell', [crossing.', repmat(4, numel(crossing), 1)]);
                end
            end
            [text, kind] = obj.bestNote();
            color = T.Text;
            if kind == "error"
                color = T.Error;
            elseif kind == "warning"
                color = T.Warning;
            end
            tip = text;
            if ~isempty(view.Best)
                tip = tip + newline + view.Best.Scope;
            end
            set(obj.UI.BestNote, 'Text', text, 'FontColor', color, 'Tooltip', tip);
            isInterval = state.Require == "interval";
            words = "Keep the range inside";
            tip = "Ask that the whole range of a new run keeps the limits, not only the prediction";
            if isInterval
                words = "Keep only the prediction inside";
                tip = "Ask only that the prediction keeps the limits; about every second run at a limit misses it";
            elseif ~obj.hasRanges(view, state)
                tip = "No runs are left to judge the scatter, so there is no range";
            end
            available = isInterval || (any(isfinite(state.Limits), 'all') && obj.hasRanges(view, state));
            set(obj.UI.KeepInside, 'Text', words, 'Tooltip', tip, 'Enable', matlab.lang.OnOffSwitchState(available));
        end

        function drawTables(obj)
            % The coefficients and the analysis of variance of the response shown.
            r = obj.Response;
            entry = obj.View.Entries{r};
            if entry.Key == obj.Drawn.Tables
                return
            end
            obj.Drawn.Tables = entry.Key;
            T = patworks.app.internal.AppTheme;
            uit = obj.UI.Coefficients;
            blending = entry.Analysis.Blending;
            hasMixture = any(obj.Schema.Types == "mixture");
            terms = entry.Analysis.Coefficients;
            if hasMixture
                if height(blending) > 0
                    terms = blending;
                end
                cells = cell(height(terms), 4);
                for k = 1:height(terms)
                    cells(k, :) = {tableTerm(terms.Term(k)), char(shortNumber(terms.Estimate(k))), ...
                        char(probabilityText(terms.pValue(k))), rangeText(terms, k)};
                end
                out = zeros(0, 1);
                right = 2:4;
            else
                list = obj.termList(obj.State.Models{r});
                cells = cell(numel(list.Names), 6);
                for k = 1:numel(list.Names)
                    at = find(terms.Term == list.Names(k), 1);
                    if ~list.Kept(k) || isempty(at)
                        cells(k, :) = {tableTerm(list.Names(k)), false, '', '', '', ''};
                    else
                        cells(k, :) = {tableTerm(list.Names(k)), true, char(shortNumber(terms.Estimate(at))), ...
                            char(probabilityText(terms.pValue(at))), rangeText(terms, at), ...
                            char(blankNumber(terms.VIF(at), "%.3g"))};
                    end
                end
                out = find(~list.Kept);
                right = 3:6;
            end
            uit.Data = cells;
            removeStyle(uit);
            addStyle(uit, uistyle('HorizontalAlignment', 'right'), 'column', right);
            if ~isempty(out)
                addStyle(uit, uistyle('FontColor', T.MutedText), 'row', out);
            end

            anova = entry.Analysis.Anova;
            cells = cell(height(anova), 5);
            for k = 1:height(anova)
                df = string(anova.DF(k));
                if entry.IsMixed
                    df = df + ", " + sprintf("%.3g", anova.DenominatorDF(k));
                end
                probability = probabilityText(anova.pValue(k));
                if anova.RowType(k) == "lack-of-fit" && isnan(anova.pValue(k))
                    probability = "no check";
                end
                cells(k, :) = {tableTerm(anova.Source(k)), char(df), char(blankNumber(anova.MeanSq(k), "%.4g")), ...
                    char(blankNumber(anova.F(k), "%.4g")), char(probability)};
            end
            uit = obj.UI.Anova;
            uit.Data = cells;
            removeStyle(uit);
            addStyle(uit, uistyle('HorizontalAlignment', 'right'), 'column', 2:5);
            strong = find(ismember(anova.RowType, ["model" "residual" "total" "blocks"]));
            if ~isempty(strong)
                addStyle(uit, uistyle('FontWeight', 'bold'), 'row', strong);
            end
        end

        function drawResiduals(obj)
            % Residuals against the prediction, and in run order or as a normal plot.
            r = obj.Response;
            entry = obj.View.Entries{r};
            first = obj.Views.Residuals;
            second = obj.Views.Order;
            obj.markRun(first, entry);
            obj.markRun(second, entry);
            key = entry.Key + "|" + obj.ResidualView;
            if key == obj.Drawn.Residuals
                return
            end
            obj.Drawn.Residuals = key;
            D = obj.dataOf(obj.State);
            unit = unitText(obj.Units(r));
            residual = entry.Model.Residuals;
            count = numel(residual);
            ids = D.RunIDs(entry.Use);
            cohort = repmat("Runs", count, 1);
            isExact = entry.IsConstant || all(abs(residual) <= 1e-10*max(abs(entry.Model.FittedResponse)));
            for view = {first, second}
                view{1}.setPrompt("");
                view{1}.Axes.YLabel.String = "Measured - predicted" + unit;
            end
            obj.Graphics.NormalLine.Visible = 'off';
            if isExact
                text = "The model passes through every run";
                if entry.IsConstant
                    text = "All values are equal";
                end
                first.setPrompt(text);
                second.setPrompt(text);
                first.setInfo(" ");
                second.setInfo(" ");
                return
            end
            first.Axes.XLabel.Interpreter = 'none';
            first.Axes.XLabel.String = "Predicted " + responseLabels(obj.ResponseNames(r), obj.Units(r));
            first.holdLegend(true);                  % each legend is placed once
            second.holdLegend(true);
            first.setPoints(entry.Model.FittedResponse, residual, cohort, ids);
            first.setInfo("No pattern should be left around 0");

            if obj.ResidualView == "normal"
                [~, order] = sort(residual);
                rank = zeros(count, 1);
                rank(order) = 1:count;
                % Normal scores of Blom (1958).
                x = sqrt(2)*erfinv(2*(rank - 0.375)/(count + 0.25) - 1);
                second.setTitle("Normal plot of the residuals");
                second.Axes.XLabel.String = "Normal score";
                second.setInfo("Near the grey line: normal scatter");
                second.setZeroLines(false, "y");
                spread = sqrt(sum(residual.^2)/count)/sqrt(sum(x.^2)/count);
                ends = [min(x), max(x)];
                set(obj.Graphics.NormalLine, 'XData', ends, 'YData', spread*ends, 'Visible', 'on');
            else
                position = D.Position;
                if isempty(position)
                    x = find(entry.Use);
                    second.setTitle("Residual in row order");
                    second.Axes.XLabel.String = "Row (the run order is not known)";
                else
                    x = position(entry.Use);
                    second.setTitle("Residual in run order");
                    second.Axes.XLabel.String = "Run order";
                end
                second.setInfo("A drift shows as a slope or a wave");
                second.setZeroLines(true, "y");
            end
            second.setPoints(x, residual, cohort, ids);
            first.resetView();
            second.resetView();
            obj.markRun(first, entry);
            obj.markRun(second, entry);
            first.holdLegend(false);
            second.holdLegend(false);
        end

        function drawConfirmation(obj)
            % The new runs against the range for their mean, one line per
            % response, each scaled to its own range.
            confirm = obj.State.Confirm;
            result = obj.View.Confirmation;
            count = numel(obj.ResponseNames);
            values = zeros(0, count);
            if ~isempty(confirm)
                values = confirm.Values;
            end
            cells = cell(size(values, 1), count + 1);
            for k = 1:size(values, 1)
                cells{k, 1} = sprintf('CONF-%02d', k);
                for r = 1:count
                    cells{k, r + 1} = char(limitText(values(k, r)));
                end
            end
            key = numberKey(values) + "|" + size(values, 1);
            if key ~= obj.Drawn.ConfirmTable
                obj.Drawn.ConfirmTable = key;
                obj.UI.ConfirmTable.Data = cells;
            end

            ax = obj.Axes.Confirm;
            g = obj.Graphics.Confirm;
            judged = false(count, 1);
            if ~isempty(result)
                judged = result.NumRuns > 0 & ~isnan(result.Lower) & obj.judgeable();
            end
            if ~any(judged)
                text = "Plan the new runs, make them, and fill in their results";
                if ~isempty(result)
                    text = obj.noRangeText(result.NumRuns > 0);
                elseif ~isempty(confirm)
                    text = "Fill in the results of the new runs below";
                end
                g.Prompt.String = text;
                obj.showOwnPlot(ax, g, false);
                set(g.Ends, 'Visible', 'off');
                obj.Headers.Confirm.setInfo(" ");
                return
            end
            obj.showOwnPlot(ax, g, true);
            [rangeX, rangeY, runX, runY, meanX, meanY, outX, outY] = deal(zeros(1, 0));
            set(g.Ends, 'Visible', 'off');
            for r = find(judged).'
                middle = result.Predicted(r);
                half = (result.Upper(r) - result.Lower(r))/2;
                rangeX = [rangeX, -1, 1, NaN]; %#ok<AGROW> a few responses
                rangeY = [rangeY, r, r, NaN]; %#ok<AGROW>
                own = values(~isnan(values(:, r)), r).';
                runX = [runX, (own - middle)/half]; %#ok<AGROW>
                runY = [runY, repmat(r - 0.18, 1, numel(own))]; %#ok<AGROW> above the bar and the mean
                if result.Inside(r)
                    meanX(end+1) = (result.Mean(r) - middle)/half; %#ok<AGROW>
                    meanY(end+1) = r; %#ok<AGROW>
                else
                    outX(end+1) = (result.Mean(r) - middle)/half; %#ok<AGROW>
                    outY(end+1) = r; %#ok<AGROW>
                end
                set(g.Ends(r, 1), 'Position', [-1, r + 0.16, 0], 'Visible', 'on', ...
                    'String', shortNumber(result.Lower(r)));
                set(g.Ends(r, 2), 'Position', [1, r + 0.16, 0], 'Visible', 'on', ...
                    'String', shortNumber(result.Upper(r)));
            end
            set(g.Range, 'XData', rangeX, 'YData', rangeY);
            set(g.Runs, 'XData', orNaN(runX), 'YData', orNaN(runY));
            set(g.Mean, 'XData', orNaN(meanX), 'YData', orNaN(meanY));
            set(g.Outside, 'XData', orNaN(outX), 'YData', orNaN(outY));
            handles = [g.Range, g.Runs];
            labels = ["95 % range for the mean of the new runs", "New run"];
            if ~isempty(meanX)
                handles(end+1) = g.Mean;
                labels(end+1) = "Their mean, inside";
            end
            if ~isempty(outX)
                handles(end+1) = g.Outside;
                labels(end+1) = "Their mean, outside";
            end
            obj.Graphics.Confirm.Legend = placedLegend(g.Legend, ax, handles, labels);
            ax.YLim = [0.4, count + 0.6];
            ax.YTick = 1:count;
            ax.YTickLabel = cellstr(responseLabels(obj.ResponseNames, obj.Units));
            reach = max([1.2, 1.1*max(abs([runX, meanX, outX]))]);
            ax.XLim = [-reach, reach];
            ax.XTick = [-1 0 1];
            ax.XTickLabel = {'low end', 'predicted', 'high end'};
            numRuns = unique(result.NumRuns(judged));
            obj.Headers.Confirm.setInfo(obj.newRunsText(numRuns) + " · each response on its own scale");
        end

        function drawCurves(obj)
            % The response shown along every factor, the others at the setting
            % recommended now, by the smooth model of the last answer.
            state = obj.State;
            answer = obj.answerOf(state);
            r = obj.Response;
            name = obj.ResponseNames(r);
            k = [];
            text = "The curves come with the suggestion";
            if obj.roundsReason() ~= ""
                text = "No runs can be suggested here";
            end
            if ~isempty(answer)
                k = find(answer.Question.ResponseNames == name, 1);
                if isempty(k)
                    text = name + " has no goal and no limit";
                    if state.Goals(r) ~= "none"
                        text = name + " had no goal when these runs were suggested";
                    end
                elseif isempty(answer.Model) || height(answer.Best.Setting) == 0
                    text = "Too few results for a smooth model";
                    k = [];
                end
            end
            obj.SelectedRun = min(max(obj.SelectedRun, 1), max(nextRows(state), 1));
            key = "none|" + text;
            if ~isempty(k)
                key = strjoin([state.Next.Key, string(r), string(obj.SelectedRun), numberKey(state.Limits), ...
                    settingsKey(state.Next.Made)], "|");
            end
            if key == obj.Drawn.Curves
                return
            end
            obj.Drawn.Curves = key;
            axesList = obj.Axes.Curves;
            graphics = obj.Graphics.Curves;
            number = numel(axesList);
            obj.Headers.Curves.setTitle(name + ", one factor at a time");
            for f = 1:number
                obj.showOwnPlot(axesList(f), graphics(f), ~isempty(k));
            end
            if isempty(k)
                set([graphics.Prompt], 'Visible', 'off');
                set(graphics(ceil(number/2)).Prompt, 'String', text, 'Visible', 'on');
                if ~isempty(obj.Graphics.CurvesLegend)
                    obj.Graphics.CurvesLegend.Visible = 'off';
                end
                obj.Headers.Curves.setInfo(" ");
                axesList(1).Parent.YLabel.String = ' ';
                return
            end

            schema = obj.Schema;
            best = answer.Best;
            [parts, x, valid] = deal(cell(1, number));
            for f = 1:number
                [settings, x{f}, isAllowed] = alongFactor(schema, best.Setting, f);
                rows = find(isAllowed);
                rows = rows(patworks.doe.internal.feasibleRuns(obj.Constraint, settings(rows, :)));
                valid{f} = false(size(isAllowed));
                valid{f}(rows) = true;
                parts{f} = settings(rows, :);
            end
            [predicted, lower, upper] = answer.Model.predict(vertcat(parts{:}), Interval="prediction");
            expected = obj.expectedNext(state);
            level = state.Limits(r, isfinite(state.Limits(r, :)));
            limits = paddedLimits([lower(:, k); upper(:, k); predicted(:, k); level.'; expected(:, r)]);
            last = 0;
            for f = 1:number
                ax = axesList(f);
                g = graphics(f);
                count = numel(x{f});
                rows = last + (1:nnz(valid{f}));
                last = last + numel(rows);
                [middle, low, high] = deal(NaN(count, 1));
                middle(valid{f}) = predicted(rows, k);
                low(valid{f}) = lower(rows, k);
                high(valid{f}) = upper(rows, k);
                isLabel = schema.Types(f) == "categorical";
                if isLabel
                    set(g.Band, 'Visible', 'off');
                    xs = [x{f}, x{f}, NaN(count, 1)].';
                    ys = [low, high, NaN(count, 1)].';
                    set(g.Range, 'XData', xs(:), 'YData', ys(:));
                    set(g.Mean, 'XData', x{f}, 'YData', middle, 'LineStyle', 'none', 'Marker', 'o');
                    ax.XLim = [0.5, count + 0.5];
                    ax.XTick = 1:count;
                    ax.XTickLabel = cellstr(schema.Levels{f});
                else
                    set(g.Range, 'Visible', 'off');
                    pairs = find(~isnan(low(1:end-1)) & ~isnan(low(2:end)));
                    if isempty(pairs)
                        set(g.Band, 'Visible', 'off');
                    else
                        set(g.Band, 'Vertices', [x{f}, low; x{f}, high], ...
                            'Faces', [pairs, pairs + 1, pairs + 1 + count, pairs + count]);
                    end
                    set(g.Mean, 'XData', x{f}, 'YData', middle, 'LineStyle', '-', 'Marker', 'none');
                    bounds = schema.Bounds(f, :);
                    ax.XLim = bounds + 0.02*diff(bounds)*[-1 1];
                end
                ax.YLim = limits;
                if number > 6
                    ax.YTick = fewTicks(limits);     % four rows: about 40 px each at 1280x800
                end
                at = placeOn(schema, best.Setting, f);
                g.BestLine.Value = at;
                set(g.Best, 'XData', at, 'YData', best.Predicted(k));
                xs = repmat([ax.XLim, NaN], 1, numel(level));
                ys = [level; level; NaN(1, numel(level))];
                set(g.Limit, 'XData', orNaN(xs), 'YData', orNaN(ys(:).'));
                at = placeOn(schema, state.Next.Made, f);
                others = setdiff(1:numel(at), obj.SelectedRun);
                set(g.Runs, 'XData', orNaN(at(others)), 'YData', orNaN(expected(others, r)));
                chosen = intersect(1:numel(at), obj.SelectedRun);
                set(g.Selected, 'XData', orNaN(at(chosen)), 'YData', orNaN(expected(chosen, r)));
            end
            g = graphics(1);
            handles = [g.Mean, g.Band, g.Best];
            if schema.Types(1) == "categorical"
                handles(2) = g.Range;
            end
            labels = ["Prediction", "95 % range of a new run", "Best setting now"];
            if ~isempty(level)
                handles(end+1) = g.Limit;
                words = obj.limitsText(state, r);
                labels(end+1) = upper1(words);
            end
            if height(state.Next.Made) > 1
                handles = [handles, g.Runs, g.Selected];
                labels = [labels, "Suggested run", "The one selected"];
            elseif height(state.Next.Made) == 1
                handles(end+1) = g.Selected;
                labels(end+1) = "Suggested run";
            end
            obj.Graphics.CurvesLegend = placedLegend(obj.Graphics.CurvesLegend, axesList(1), handles, labels);
            axesList(1).Parent.YLabel.String = responseLabels(name, obj.Units(r));

            check = answer.ModelCheck(answer.ModelCheck.Response == name, :);
            info = "Others at the best setting";
            if height(check) == 1 && ~isnan(check.Error)
                info = info + " · Error of left-out runs " + shortNumber2(check.Error) + unitAfter(obj.Units(r));
                if ~isnan(check.QuadraticError)
                    info = info + " · Quadratic model " + shortNumber2(check.QuadraticError) + unitAfter(obj.Units(r));
                end
            end
            if number < numel(schema.Names)
                info = info + " · " + number + " of " + numel(schema.Names) + " factors";
            end
            obj.Headers.Curves.setInfo(info);
        end

        function drawProgress(obj)
            % The results of the response shown in the order made, and the best
            % run so far by all goals. It needs no model.
            state = obj.State;
            r = obj.Response;
            key = strjoin([string(r), roundsKey(state), strjoin(state.Goals, ","), numberKey(state.Limits), ...
                numberKey(state.Targets), numberKey(state.Importance)], "|");
            if key == obj.Drawn.Progress
                return
            end
            obj.Drawn.Progress = key;
            % A table of runs needs no plan here: not every one can become one.
            D = obj.dataOf(state);
            y = D.FullY;
            total = height(D.Runs);
            rounds = ones(total, 1);
            position = (1:total).';
            if isfield(D.Plan, 'RoundNumber')
                rounds = D.Plan.RoundNumber;
            end
            if isfield(D.Plan, 'RunOrder') && numel(D.Plan.RunOrder) == total
                position(D.Plan.RunOrder) = 1:total;
            end
            [~, order] = sortrows([rounds, position]);
            [isMet, best] = deal(true(total, 1), zeros(total, 1));
            hasGoals = any(state.Goals ~= "none");
            if hasGoals
                goals = patworks.doe.internal.goalSettings(struct('Goals', state.Goals, 'Limits', state.Limits, ...
                    'Targets', state.Targets, 'Importance', state.Importance), numel(state.Goals));
                progress = patworks.doe.internal.runProgress(D.RunIDs, rounds, position, y, goals);
                [~, rows] = ismember(progress.RunID, D.RunIDs);
                isMet(rows) = progress.LimitsMet;
                order = rows;                                % only runs with a result of a goal
                best = bestRows(progress.BestSoFar, rows);
            end
            isBroken = any(y < state.Limits(:, 1).' | y > state.Limits(:, 2).', 2);
            isOpen = any(~isMet(order) & ~isBroken(order));     % a response with a limit was not measured
            values = y(order, r);
            isMet = isMet(order);
            count = numel(order);
            x = (1:count).';
            g = obj.Graphics.Progress;
            ax = obj.Axes.Progress;
            isShown = any(~isnan(values));
            g.Prompt.String = "No results of " + obj.ResponseNames(r);
            obj.showOwnPlot(ax, g, isShown);
            obj.Headers.Progress.setTitle("Progress of the best result");
            if ~isShown
                obj.Headers.Progress.setInfo(" ");
                return
            end

            limited = any(isfinite(state.Limits), 'all');
            set(g.Met, 'XData', orNaN(x(isMet)), 'YData', orNaN(values(isMet)));
            set(g.Missed, 'XData', orNaN(x(~isMet)), 'YData', orNaN(values(~isMet)));
            handles = g.Met;
            labels = "Run";
            if limited
                handles = [g.Met, g.Missed];
                labels = ["Run, limits met", "Run, a limit missed"];
                if isOpen
                    labels(2) = "Run, a limit missed or not measured";
                end
            end
            info = "Set a goal to see the best run";
            [stepX, stepY] = deal(NaN);
            if any(best > 0)
                bestValues = NaN(count, 1);
                bestValues(best > 0) = y(best(best > 0), r);
                stepX = reshape([x, x + 1].', 1, []);
                stepX(end) = count + 0.5;
                stepY = repelem(bestValues, 2).';
                handles(end+1) = g.Best;
                labels(end+1) = "Best so far";
                info = "Best run: " + D.RunIDs(best(end));
                if ~isnan(bestValues(end))
                    info = info + ", " + obj.withUnit(bestValues(end), r);
                end
                info = info + " · A single good result can be luck";
            elseif hasGoals
                info = "No run has met every limit yet";
            end
            set(g.Best, 'XData', stepX, 'YData', stepY);

            [barX, barY] = expectedBars(D.Plan, order, obj.ResponseNames(r));
            set(g.Expected, 'XData', orNaN(barX), 'YData', orNaN(barY));
            if ~isempty(barX)
                handles(end+1) = g.Expected;
                labels(end+1) = "Range expected before";
            end
            level = state.Limits(r, isfinite(state.Limits(r, :)));
            ax.XLim = [0.5, count + 0.5];
            ax.YLim = paddedLimits([values; barY(:); level.']);
            ys = [level; level; NaN(1, numel(level))];
            set(g.Limit, 'XData', orNaN(repmat([ax.XLim, NaN], 1, numel(level))), 'YData', orNaN(ys(:).'));
            if ~isempty(level)
                handles(end+1) = g.Limit;
                labels(end+1) = upper1(obj.limitsText(state, r));
            end
            starts = find(diff(rounds(order)) > 0).' + 0.5;
            xs = [starts; starts; NaN(1, numel(starts))];
            ys = repmat([ax.YLim, NaN], 1, numel(starts));
            set(g.Rounds, 'XData', orNaN(xs(:).'), 'YData', orNaN(ys));
            if ~isempty(starts)
                handles(end+1) = g.Rounds;
                labels(end+1) = "New round";
            end
            steps = [1 2 5 10 20 50 100 200 500];
            step = steps(min(find([count./steps <= 8, true], 1), end));
            ax.XTick = step:step:count;
            ax.XLabel.String = "Run, in the order made";
            if isempty(D.Position)
                ax.XLabel.String = "Run, in the order given";
            end
            ax.YLabel.String = "Measured " + responseLabels(obj.ResponseNames(r), obj.Units(r));
            obj.Graphics.Progress.Legend = placedLegend(g.Legend, ax, handles, labels);
            obj.Headers.Progress.setInfo(info);
        end

        function drawNextTable(obj)
            % The suggested runs with what is typed for them.
            T = patworks.app.internal.AppTheme;
            state = obj.State;
            schema = obj.Schema;
            r = obj.Response;
            count = nextRows(state);
            numFactors = numel(schema.Names);
            numResponses = numel(obj.ResponseNames);
            cells = repmat({''}, count, numFactors + numResponses + 4);
            title = "No runs to make";
            if isempty(state.Next)
                title = "No runs suggested yet";
            elseif count > 0
                title = "Runs to make · expected: 95 % range of " + responseLabels(obj.ResponseNames(r), obj.Units(r));
                next = state.Next;
                answer = obj.answerOf(state);
                [~, lower, upper] = obj.expectedNext(state);
                for k = 1:count
                    cells{k, 1} = char(next.RunIDs(k));
                    for f = 1:numFactors
                        value = next.Made.(schema.Names(f))(k);
                        if schema.Types(f) == "categorical"
                            cells{k, f + 1} = char(string(value));
                        else
                            cells{k, f + 1} = sprintf('%.6g', value);
                        end
                    end
                    if ~isnan(lower(k, r))
                        cells{k, numFactors + 2} = char(patworks.doe.internal.valueText( ...
                            [lower(k, r), upper(k, r)], upper(k, r) - lower(k, r), ""));
                    end
                    for j = 1:numResponses
                        cells{k, numFactors + 2 + j} = char(limitText(next.Values(k, j)));
                    end
                    word = next.States(k);
                    if word == "" && any(~isnan(next.Values(k, :)))
                        word = "made";
                    elseif word == ""
                        word = "waiting";
                    end
                    cells{k, end - 1} = char(word);
                    cells{k, end} = char(kindWord(answer.Details.Kind(k)));
                    if ~isequaln(next.Settings(k, :), answer.Settings(k, :))
                        cells{k, end} = 'changed';
                    end
                end
            end
            set(obj.UI.NextTitle, 'Text', title, 'Tooltip', title);
            uit = obj.UI.NextTable;
            isOther = ~isequal(uit.Data, cells);
            if isOther
                uit.Data = cells;
            end
            row = obj.SelectedRun*(count > 0);
            if isOther || ~isequal(obj.UI.MarkedRun, row)
                obj.UI.MarkedRun = row;
                removeStyle(uit);
                if row > 0
                    addStyle(uit, uistyle('BackgroundColor', T.ListSelection), 'row', row);
                end
            end
            note = obj.nextNote(state);
            set(obj.UI.NextNote, 'Text', note, 'Tooltip', note);
        end

        function runs = confirmationRuns(obj, setting, count)
            % New runs at one setting in the form that joinResults reads.
            runs = struct('Schema', obj.Schema, 'PhysicalRuns', setting(ones(count, 1), :), ...
                'RunIDs', "CONF-" + compose("%02d", (1:count).'));
        end
    end
end

% ---- reading the experiment ----------------------------------------------

function name = pickName(given, passed, default)
    % The variable name for the script: the option, else the name passed.
    name = string(given);
    if name == ""
        name = passed;
    end
    if name == ""
        name = default;
    end
end

function D = readPlan(D, plan)
    % The runs of a plan in standard order, its model and what limits it.
    D.Schema = plan.Schema;
    D = withPlan(D, plan);
    D.RunIDs = reshape(string(plan.RunIDs), [], 1);
    count = height(D.Runs);
    D.Position = [];
    if isfield(plan, 'RunOrder') && numel(plan.RunOrder) == count
        D.Position = zeros(count, 1);
        D.Position(plan.RunOrder) = (1:count).';     % when each run was made
    end
    D.PlanModel = "";
    D.PlanTerms = [];
    if isfield(plan, 'Model') && isscalar(string(plan.Model)) && ...
            ismember(string(plan.Model), ["linear" "interactions" "purequadratic" "quadratic"])
        D.PlanModel = string(plan.Model);
    end
    if isfield(plan, 'Terms') && isnumeric(plan.Terms) && ~isempty(plan.Terms)
        D.PlanTerms = double(plan.Terms);
    end
end

function D = withPlan(D, plan)
    % The plan, and the settings of its runs: those that were really used
    % where the plan has them (joinResults, addRuns).
    D.Plan = plan;
    D.RunsField = "PhysicalRuns";
    if isfield(plan, 'MadeRuns') && istable(plan.MadeRuns) && height(plan.MadeRuns) == height(plan.PhysicalRuns)
        D.RunsField = "MadeRuns";
    end
    D.Runs = plan.(D.RunsField);
end

function D = withoutOutside(D, schema)
    % FullY keeps every result; Y has none of a run that was made outside a
    % bound, because the models take no run there. More than a tenth of the
    % range outside is an error, as in suggestRuns.
    D.FullY = D.Y;
    D.Outside = false(height(D.Runs), 1);
    if D.RunsField == "MadeRuns"
        [~, inside] = patworks.doe.internal.codeMadeRuns(schema, D.Runs);
        D.Outside = ~inside;
        D.Y(D.Outside, :) = NaN;
    end
end

function D = readRuns(D, schema, runs)
    % The factor columns of a table of runs, in the order of the schema.
    if ~istable(runs) || height(runs) == 0 || ...
            ~all(ismember(schema.Names, string(runs.Properties.VariableNames)))
        error('patworks:app:DataType', ...
            'After the factor schema comes the table of runs, with the columns %s.', strjoin(schema.Names, ", "));
    end
    D.Schema = schema;
    if ~isequal(string(runs.Properties.VariableNames), schema.Names)
        D.RunColumns = schema.Names;
        runs = runs(:, cellstr(schema.Names));
    end
    D.Runs = runs;
    D.RunIDs = "Run " + (1:height(runs)).';
    D.Position = [];
    D.PlanModel = "";
    D.PlanTerms = [];
end

function D = readResponses(D, source, wanted)
    % The results as numbers, and how the script writes each column.
    %   Forms: "table" (a column), "matrix" (a column of numbers), "vector"
    %   or "row" (all of it); Columns: its name or number; Wrap: convert to
    %   double. Joined: the script matches the rows by run ID first.
    %   PlanRead: it also takes the plan with what the sheet says of the runs.
    %   IsSheet: the table has a column RunID and the results, nothing else.
    count = height(D.Runs);
    unused = unusedStates(statesOf(D.Plan, count)) ~= "";
    if istable(source)
        known = [patworks.doe.internal.sheetColumns(), D.Schema.Names];
        names = string(source.Properties.VariableNames);
        columns = wanted;
        if isempty(columns)
            columns = names(~ismember(names, known));
        end
        if isempty(columns)
            error('patworks:app:NoResults', 'The table of results has no column with a response.');
        end
        hasIDs = ismember("RunID", names) && D.Kind ~= "runs";
        hasStates = ismember("State", names) && ~ismember("State", [D.Schema.Names, columns]);
        if hasStates && ~hasIDs && any(unusedStates(source.State) ~= "")
            error('patworks:app:DataType', ...
                ['The column State is read for a plan and a column RunID only. Make a plan of these runs ' ...
                'with patworks.doe.addRuns, or put NaN for the results that must not be used.']);
        end
        inOrder = height(source) == count && all(ismember(columns, names));
        if inOrder && hasIDs
            inOrder = isequal(reshape(string(source.RunID), [], 1), D.RunIDs);
        end
        if inOrder
            for name = columns
                inOrder = inOrder && isnumeric(source.(name)) && iscolumn(source.(name));
            end
        end
        D.IsSheet = inOrder && hasIDs && isequal(sort(names), sort(["RunID", columns]));
        isUsed = true;
        if inOrder && any(unused)
            isUsed = ~any(~isnan(source{unused, columns}), 'all');     % they have no result
        end
        if ~inOrder || (hasIDs && (hasStates || ~isUsed))
            if ~hasIDs
                error('patworks:app:Rows', ...
                    ['The table of results needs one row per run (%d) and columns of numbers, or a column ' ...
                    'RunID to match a plan.'], count);
            end
            if hasStates || D.RunsField == "MadeRuns"
                [source, ~, plan] = patworks.doe.joinResults(D.Plan, source, ResponseNames=columns);
                D = withPlan(D, plan);
                D.PlanRead = true;
                unused = false(count, 1);
            else
                source = patworks.doe.joinResults(D.Plan, source, ResponseNames=columns);
            end
            D.Joined = true;
            D.IsSheet = true;
        end
        Y = zeros(count, numel(columns));
        wrap = false(1, numel(columns));
        for k = 1:numel(columns)
            Y(:, k) = double(source.(columns(k)));
            wrap(k) = ~isa(source.(columns(k)), 'double');
        end
        D.Names = columns;
        D.Columns = columns;
        D.Forms = repmat("table", 1, numel(columns));
        D.Wrap = wrap;
    else
        if ~isnumeric(source) || ~isreal(source) || ~ismatrix(source)
            error('patworks:app:DataType', 'The results are a table or a matrix of numbers.');
        end
        form = "matrix";
        if isvector(source) && numel(source) == count
            form = "vector";
            if ~iscolumn(source)
                form = "row";
            end
            source = source(:);
        elseif size(source, 1) ~= count
            error('patworks:app:Rows', 'The results have %d rows and the experiment %d runs.', ...
                size(source, 1), count);
        end
        number = size(source, 2);
        names = wanted;
        if isempty(names)
            names = "Y" + (1:number);
        elseif numel(names) ~= number
            error('patworks:app:OptionValue', 'ResponseNames needs one name per response (%d).', number);
        end
        Y = double(source);
        D.Names = names;
        D.Columns = string(1:number);
        D.Forms = repmat(form, 1, number);
        D.Wrap = repmat(~isa(source, 'double'), 1, number);
    end
    if any(ismissing(D.Names)) || any(strlength(D.Names) == 0) || numel(unique(D.Names)) ~= numel(D.Names)
        error('patworks:app:OptionValue', 'The names of the responses must be different and not empty.');
    end
    if any(isinf(Y), 'all')
        error('patworks:app:ResponseValues', 'The results must be finite; use NaN where one is missing.');
    end
    wrong = find(unused & any(~isnan(Y), 2), 1);
    if ~isempty(wrong)
        error('patworks:app:Rows', ...
            ['The plan says that the result of %s is not to be used (%s), but there is one. Match the results ' ...
            'to the plan with patworks.doe.joinResults first.'], D.RunIDs(wrong), D.Plan.RunStates(wrong));
    end
    D.Y = Y;
end

function states = statesOf(plan, count)
    % The state of every run of a plan, "" without a plan or its record.
    states = strings(count, 1);
    if isfield(plan, 'RunStates') && numel(plan.RunStates) == count
        states = reshape(string(plan.RunStates), [], 1);
    end
end

function states = unusedStates(states)
    % Only the states of runs whose results are not used, "" for the others.
    if ~(isstring(states) || iscellstr(states) || iscategorical(states))
        states = strings(numel(states), 1);
        return
    end
    states = lower(strip(string(states)));
    states(~ismember(states, ["failed" "withdrawn" "skipped"])) = "";
end

function D = readStructure(D, options)
    % Whole plots, blocks and the constraint: the options, else the plan.
    plan = D.Plan;
    count = height(D.Runs);
    D.WholePlots = groupNumbers(options.WholePlots, count, "WholePlots");
    if isempty(D.WholePlots) && isfield(plan, 'WholePlots') && ~isempty(plan.WholePlots)
        D.WholePlots = reshape(double(plan.WholePlots), [], 1);
        D.PlotsFromPlan = true;
    end
    D.Blocks = groupNumbers(options.Blocks, count, "Blocks");
    D.BlockLabels = D.Blocks;
    if isempty(D.Blocks) && isfield(plan, 'Blocks') && numel(unique(plan.Blocks)) > 1
        D.Blocks = groupNumbers(plan.Blocks, count, "Blocks");      % the plan can hold text
        D.BlocksFromPlan = true;
    elseif numel(unique(D.Blocks)) < 2
        D.Blocks = [];
    end
    D.BlockEffects = string(options.BlockEffects);
    if D.BlockEffects == ""
        D.BlockEffects = "fixed";
        if isfield(plan, 'ErrorStructure') && isfield(plan.ErrorStructure, 'BlockEffects') && ...
                isequal(string(plan.ErrorStructure.BlockEffects), "random")
            D.BlockEffects = "random";
        end
    end
    D.Constraint = options.ConstraintFcn;
    if ~isempty(D.Constraint) && ~isa(D.Constraint, 'function_handle')
        error('patworks:app:OptionValue', 'ConstraintFcn must be a function handle.');
    end
    if isempty(D.Constraint) && isfield(plan, 'Region') && isfield(plan.Region, 'ConstraintFcn') && ...
            isa(plan.Region.ConstraintFcn, 'function_handle')
        D.Constraint = plan.Region.ConstraintFcn;
        D.ConstraintFromPlan = true;
    end
end

function numbers = groupNumbers(labels, count, name)
    % One number per run for the groups of LABELS, [] without labels.
    numbers = [];
    if isempty(labels)
        return
    end
    isLabel = isnumeric(labels) || isstring(labels) || iscellstr(labels) || iscategorical(labels);
    if ~isLabel || ~isvector(labels) || numel(labels) ~= count || any(ismissing(labels))
        error('patworks:app:OptionValue', '%s needs one label per run (%d).', name, count);
    end
    [~, ~, numbers] = unique(reshape(labels, [], 1), 'stable');
end

function options = checkedGoals(options, names)
    % One goal, pair of limits, target and importance per response.
    count = numel(names);
    limits = double(options.Limits);
    if isempty(limits)
        limits = repmat([-Inf Inf], count, 1);
    end
    if ~isequal(size(limits), [count 2])
        error('patworks:app:OptionValue', 'Limits needs one row [low high] per response (%d).', count);
    end
    for r = 1:count
        limits(r, :) = checkedLimits(limits(r, :), names(r));
    end
    goals = reshape(string(options.Goals), 1, []);
    if isempty(goals)
        goals = repmat("none", 1, count);
    elseif isscalar(goals)
        goals = repmat(goals, 1, count);
    end
    if numel(goals) ~= count || ~all(ismember(goals, ["none" "maximize" "minimize" "target" "limit"]))
        error('patworks:app:OptionValue', ...
            'Goals needs "none", "maximize", "minimize", "target" or "limit" for each response (%d).', count);
    end
    limited = any(isfinite(limits), 2).';
    goals(limited & goals == "none") = "limit";
    goals(~limited & goals == "limit") = "none";
    targets = perResponse(options.Targets, NaN, count, "Targets");
    targets(goals ~= "target") = NaN;
    wrong = find(~isnan(targets) & ~(targets > limits(:, 1).' & targets < limits(:, 2).'), 1);
    if ~isempty(wrong)
        error('patworks:app:OptionValue', 'The target of %s must lie between its limits.', names(wrong));
    end
    importance = perResponse(options.Importance, 1, count, "Importance");
    if any(~(importance > 0 & isfinite(importance)))
        error('patworks:app:OptionValue', 'Importance must be positive numbers.');
    end
    options.Goals = goals;
    options.Limits = limits;
    options.Targets = targets;
    options.Importance = importance;
end

function values = perResponse(values, default, count, name)
    if isempty(values)
        values = repmat(default, 1, count);
        return
    end
    if ~isvector(values) || numel(values) ~= count
        error('patworks:app:OptionValue', '%s needs one value per response (%d).', name, count);
    end
    values = reshape(double(values), 1, []);
end

function limits = checkedLimits(limits, name)
    if numel(limits) ~= 2 || any(isnan(limits)) || ~(limits(1) < limits(2))
        error('patworks:app:OptionValue', ...
            'The lower limit of %s must be below its upper limit.', name);
    end
    limits = reshape(double(limits), 1, 2);
end

function tf = hasGroups(D)
    % The runs were made in groups: whole plots or blocks.
    tf = ~isempty(D.WholePlots) || ~isempty(D.Blocks);
end

function tf = blocksUsed(D, use)
    % More than one block is left among the runs USE.
    tf = ~isempty(D.Blocks) && numel(unique(D.Blocks(use))) > 1;
end

function args = groupArgs(D, use, grouped)
    % WholePlots and Blocks for a fit of the runs USE.
    args = {};
    if ~grouped
        return
    end
    if ~isempty(D.WholePlots)
        args = [args, {'WholePlots', D.WholePlots(use)}];
    end
    if blocksUsed(D, use)
        args = [args, {'Blocks', D.Blocks(use), 'BlockEffects', D.BlockEffects}];
    end
end

% ---- rounds of added runs --------------------------------------------------

function entry = newRound(type, settings, made, values, states)
    % One round of added runs, plain values only (it is saved with the state).
    %   Type        "confirmation", "suggested" or "added"
    %   Settings    the runs as they were planned (table, one row per run)
    %   Made        the settings really used (table)
    %   Values      results, one column per response of the window
    %   States      "failed", "withdrawn", "skipped" or "" per run
    %   Block       label of the block; [] for a new block
    %   Randomize   the runs got a random order (addRuns)
    %   Note        text for the history of the plan
    %   Kinds       of suggested runs: the column Kind of suggestRuns
    %   Question, StopChance, Predicted, Covariance - of suggested runs, as in
    %               the History of patworks.doe.addRuns
    %   Stamp       a text that names this content, see roundsKey
    entry = struct('Type', type, 'Settings', settings, 'Made', made, 'Values', values, 'States', states, ...
        'Block', [], 'Randomize', false, 'Note', "", 'Kinds', strings(0, 1), ...
        'Question', [], 'StopChance', NaN, 'Predicted', [], ...
        'Covariance', [], 'Stamp', "");
end

function key = roundsKey(state)
    % Names the rounds of a state, "" without. A fit, a search or a map of
    % other runs has another key.
    key = "";
    if isstruct(state) && isfield(state, 'Rounds') && ~isempty(state.Rounds)
        key = strjoin([state.Rounds.Stamp], "+");
    end
end

function runs = suggestionOf(entry)
    % The runs of a round as addRuns takes them: a table, or with the
    % question they answer the fields of a result of suggestRuns.
    runs = entry.Settings;
    if ~isempty(entry.Question)
        runs = struct('Settings', runs, 'Question', entry.Question, 'Stop', struct('Chance', entry.StopChance));
        if any(entry.Kinds == "spread")            % addRuns notes which run fills the gap
            runs.Details = table(entry.Kinds, VariableNames="Kind");
        end
    end
end

function lines = suggestionCode(name, settings, question, chance, kinds)
    % The lines that make NAME, as suggestionOf makes it, from the code SETTINGS.
    lines = name + " = struct('Settings', " + settings + ", 'Question', " + plainCode(question) + ...
        ", ..." + newline + "    'Stop', struct('Chance', " + numberCode(chance) + "));";
    if any(kinds == "spread")
        lines(end+1) = name + ".Details = " + columnsCode(table(kinds, VariableNames="Kind")) + ";";
    end
end

function results = roundResults(schema, rounds, ids, names)
    % The added runs as a sheet for joinResults: RunID, the settings where
    % they are not all as planned, the State where one is known, the results.
    results = table(reshape(ids, [], 1), VariableNames="RunID");
    settings = vertcat(rounds.Settings);
    made = vertcat(rounds.Made);
    if ~isequal(settings, made)
        results = [results, made(:, cellstr(schema.Names))];
    end
    states = vertcat(rounds.States);
    if any(states ~= "")
        results.State = states;
    end
    results = [results, array2table(vertcat(rounds.Values), VariableNames=names)];
end

function [made, values, states] = confirmedRuns(confirm)
    % The confirmation runs with a result or a state, at the settings used.
    count = size(confirm.Values, 1);
    states = strings(count, 1);
    if isfield(confirm, 'States')
        states = confirm.States;
    end
    made = confirm.Setting(ones(count, 1), :);
    if isfield(confirm, 'Made')
        made = confirm.Made;
    end
    kept = any(~isnan(confirm.Values), 2) | states ~= "";
    made = made(kept, :);
    values = confirm.Values(kept, :);
    states = states(kept);
end

% ---- next runs -------------------------------------------------------------

function tf = isGoal(goals)
    % Goals that a run can improve on.
    tf = ismember(goals, ["maximize" "minimize" "target"]);
end

function key = askKey(ask)
    % Names what suggestRuns was asked, with the runs it knew.
    key = char(strjoin([ask.Runs, strjoin(ask.Goals, ","), numberKey(ask.Limits), numberKey(ask.Targets), ...
        numberKey(ask.Importance), numberKey(ask.Worth), string(ask.NumRuns), ask.Condition], "|"));
end

function key = smoothKey(rounds, names)
    key = char(strjoin([rounds, names], "|"));
end

function names = smoothNames(confirm)
    % The responses of a confirmation that the smooth model judges.
    names = strings(1, 0);
    if isstruct(confirm) && isfield(confirm, 'Smooth')
        names = confirm.Smooth;
    end
end

function [isUsed, order] = smoothOrder(names, used)
    % Which responses the smooth model judges, and all of them with these first.
    isUsed = ismember(names, used);
    order = [find(isUsed), find(~isUsed)];
end

function count = nextRows(state)
    % Number of suggested runs in STATE.
    count = 0;
    if ~isempty(state.Next)
        count = height(state.Next.Settings);
    end
end

function tf = isTyped(state)
    % Was a result or a state given for a suggested run?
    tf = ~isempty(state.Next) && (any(~isnan(state.Next.Values), 'all') || any(state.Next.States ~= ""));
end

function key = settingsKey(settings)
    key = "";
    if height(settings) > 0
        key = columnsCode(settings);
    end
end

function plainButton(button)
    % A button that is not the next thing to press.
    T = patworks.app.internal.AppTheme;
    set(button, 'BackgroundColor', T.Background, 'FontColor', T.Text, 'FontWeight', 'normal');
end

function [headline, rest] = whatToDo(advice)
    % The sentence that says what to do, for the top of the page, and the rest.
    % It is the first one; when that is a warning, the one with the runs to make
    % comes after it. A sentence ends at a point and a space: a number has no
    % space there.
    sentences = split(advice, ". ").';
    sentences(1:end-1) = sentences(1:end-1) + ".";
    taken = 1;
    if ~startsWith(sentences(1), "Make ")
        taken = [1, find(startsWith(sentences, ["Make ", "Then make "]), 1)];
    end
    headline = strjoin(sentences(taken), " ");
    sentences(taken) = [];
    rest = strjoin(sentences, " ");
end

function text = windowWords(text)
    % The advice of patworks.doe.suggestRuns for somebody who sees buttons.
    text = replace(text, ["set WorthwhileGain:", ", and compare them with confirmRuns", ...
        " If you want more runs before that, set IgnoreAdvice=true.", ...
        "fitResponseSurface, findBestSetting, confirmRuns."], ...
        ["fill in ""A gain worth a run"":", " (button Confirm the best setting)", "", ...
        "the pages Goals, Model and Confirm."]);
end

function word = kindWord(kind)
    % The column Kind of suggestRuns in the table.
    switch kind
        case "start"
            word = "first run";
        case "spread"
            word = "fill gap";
        otherwise
            word = kind;                    % refine, explore, repeat
    end
end

function text = upper1(text)
    % The first letter as a capital.
    text = upper(extractBefore(text, 2)) + extractAfter(text, 1);
end

function text = shortNumber2(value)
    % An error in two digits: "0.24", "4".
    text = string(sprintf('%.2g', value));
end

function text = unitAfter(unit)
    text = "";
    if unit ~= ""
        text = " " + unit;
    end
end

function shares = sharesOf(schema, setting, others)
    % The proportions of the parts OTHERS of a mixture; equal when all are 0.
    amounts = zeros(1, numel(others));
    for k = 1:numel(others)
        amounts(k) = setting.(schema.Names(others(k)));
    end
    shares = ones(1, numel(others))/numel(others);
    if sum(amounts) > 1e-9
        shares = amounts/sum(amounts);
    end
end

function others = otherParts(schema, f)
    % The other parts of the mixture of factor F.
    others = find(schema.Types == "mixture" & schema.MixtureGroups == schema.MixtureGroups(f));
    others = others(others ~= f);
end

function [settings, x, isInside] = alongFactor(schema, setting, f)
    % Settings along factor F (X: its values, or 1, 2, ... for labels), the
    % other factors as in SETTING. The other parts of a mixture keep their
    % proportions; ISINSIDE is false where one of them leaves its bounds.
    name = schema.Names(f);
    if schema.Types(f) == "categorical"
        values = reshape(schema.Levels{f}, [], 1);
        x = (1:numel(values)).';
    else
        x = linspace(schema.Bounds(f, 1), schema.Bounds(f, 2), 61).';
        values = x;
    end
    settings = setting(ones(numel(x), 1), :);
    settings.(name) = values;
    isInside = true(numel(x), 1);
    if schema.Types(f) ~= "mixture"
        return
    end
    others = otherParts(schema, f);
    shares = sharesOf(schema, setting, others);
    for k = 1:numel(others)
        amounts = (1 - x)*shares(k);
        bounds = schema.Bounds(others(k), :);
        isInside = isInside & amounts >= bounds(1) - 1e-9 & amounts <= bounds(2) + 1e-9;
        settings.(schema.Names(others(k))) = min(max(amounts, bounds(1)), bounds(2));
    end
end

function setting = withValue(schema, setting, f, typed)
    % SETTING with what was typed for factor F. The other parts of a mixture
    % take the rest in their proportions.
    name = schema.Names(f);
    if schema.Types(f) == "categorical"
        setting.(name) = string(typed);
        return
    end
    value = typedNumber(typed, NaN);
    if isnan(value)
        error('patworks:app:OptionValue', 'Type a value for %s.', name);
    end
    setting.(name) = value;
    if schema.Types(f) == "mixture"
        others = otherParts(schema, f);
        shares = sharesOf(schema, setting, others);
        for k = 1:numel(others)
            setting.(schema.Names(others(k))) = (1 - value)*shares(k);
        end
    end
end

function at = placeOn(schema, settings, f)
    % Where SETTINGS lie on the axis of factor F (a row).
    values = settings.(schema.Names(f));
    if schema.Types(f) == "categorical"
        [~, values] = ismember(string(values), schema.Levels{f});
    end
    at = reshape(double(values), 1, []);
end

function best = bestRows(bestSoFar, rows)
    % The row of the best run after each run (0 before there is one). A new
    % best run always changes the best value.
    best = zeros(numel(rows), 1);
    for k = 1:numel(rows)
        if k > 1
            best(k) = best(k - 1);
        end
        if ~isnan(bestSoFar(k)) && (k == 1 || ~isequaln(bestSoFar(k), bestSoFar(k - 1)))
            best(k) = rows(k);
        end
    end
end

function [x, y] = expectedBars(plan, order, name)
    % The 95 % range that was expected for a run before it was made, from the
    % history of the plan, as one line with gaps over the places of ORDER.
    [x, y] = deal(zeros(1, 0));
    if ~isfield(plan, 'History')
        return
    end
    for entry = reshape(plan.History, 1, [])
        if isempty(entry.Predicted) || ~isstruct(entry.Question)
            continue
        end
        k = find(entry.Question.ResponseNames == name, 1);
        if isempty(k)
            continue
        end
        reach = sqrt(2)*erfinv(0.95)*sqrt(diag(entry.Covariance(:, :, k)));
        for j = 1:numel(entry.RunIDs)
            place = find(plan.RunIDs(order) == entry.RunIDs(j), 1);
            if ~isempty(place)
                x = [x, place, place, NaN]; %#ok<AGROW> a few runs
                y = [y, entry.Predicted(j, k) + reach(j)*[-1 1], NaN]; %#ok<AGROW>
            end
        end
    end
end

function widths = nextWidths(headers, schema)
    % Column widths of the table of suggested runs in pixels: the bold header
    % (12 px) or the longest text (11 px). The last column takes the rest of a
    % window of 1024 px, or a fixed width when the table scrolls sideways.
    content = zeros(1, numel(headers));
    content(1) = 10;                                      % RUN-000018
    for f = 1:numel(schema.Names)
        content(f + 1) = 6;
        if schema.Types(f) == "categorical"
            content(f + 1) = max(strlength(schema.Levels{f})) + 3;     % and its arrow
        end
    end
    content(numel(schema.Names) + 2) = 12;                % 87.53 to 91.13
    content(end - 1) = 10.5;                              % withdrawn and its arrow
    widths = cell(1, numel(headers));
    for k = 1:numel(headers)
        widths{k} = ceil(max(boldPixels(headers(k)) + 14, 6*content(k) + 12));
    end
    widths{1} = 84;
    if sum([widths{1:end-1}]) + 46 <= 634
        widths{end} = '1x';
    else
        widths{end} = 66;
    end
end

function pixels = boldPixels(text)
    % A generous width of TEXT in 12 px Helvetica Bold (Arial Bold).
    letters = char(text);
    each = repmat(7.4, 1, numel(letters));
    each(ismember(letters, 'aceksvxyz0123456789')) = 6.8;
    each(letters == 'r') = 4.8;
    each(ismember(letters, 'iIjlft()[].,:;''|/ -')) = 4;
    each(ismember(letters, 'mwMW%')) = 10.8;
    each(ismember(letters, 'ABCDEGHKNOPQRSTUVXYZ')) = 8.8;
    pixels = sum(each);
end

function g = curveGraphics(ax)
    % One response along one factor: bottom to top.
    T = patworks.app.internal.AppTheme;
    S = patworks.plotting.Style;
    grey = patworks.plotting.internal.colorRgb(S.ReferenceColor);
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    tint = 0.22*T.Accent + 0.78;                          % opaque: no seams between its pieces
    quiet = {'HitTest', 'off', 'PickableParts', 'none'};
    g = struct();
    g.Band = patch(ax, 'Faces', [1 2 3 4], 'Vertices', NaN(4, 2), 'FaceColor', tint, 'EdgeColor', tint, ...
        'Tag', 'CurveBand', quiet{:});
    g.Range = line(ax, NaN, NaN, 'Color', T.Accent, 'LineWidth', 1.4, 'Tag', 'CurveRange', quiet{:});
    g.Limit = line(ax, NaN, NaN, 'Color', coral, 'LineWidth', 1.6, 'Tag', 'CurveLimit', quiet{:});
    g.BestLine = xline(ax, 0, '-', 'Color', grey, 'HandleVisibility', 'off', 'Tag', 'CurveBestLine', quiet{:});
    g.Mean = line(ax, NaN, NaN, 'Color', T.Accent, 'LineWidth', 2, 'MarkerSize', T.points(6), ...
        'MarkerFaceColor', T.Accent, 'Tag', 'CurveMean', quiet{:});
    g.Runs = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 's', 'MarkerSize', T.points(6), 'Color', T.Text, ...
        'MarkerFaceColor', [1 1 1], 'LineWidth', 1, 'Tag', 'CurveRuns', quiet{:});
    g.Selected = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 's', 'MarkerSize', T.points(7), 'Color', T.Text, ...
        'MarkerFaceColor', T.Text, 'Tag', 'CurveSelected', quiet{:});
    g.Best = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', T.points(10), ...
        'Color', T.Selection, 'LineWidth', 1.8, 'Tag', 'CurveBest', quiet{:});
    g.Prompt = promptText(ax, "CurvePrompt");
end

function g = progressGraphics(ax)
    % Results in the order made: bottom to top.
    T = patworks.app.internal.AppTheme;
    S = patworks.plotting.Style;
    grey = patworks.plotting.internal.colorRgb(S.ReferenceColor);
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    quiet = {'HitTest', 'off', 'PickableParts', 'none'};
    g = struct();
    g.Rounds = line(ax, NaN, NaN, 'Color', grey, 'LineStyle', '--', 'LineWidth', 0.8, 'Tag', 'ProgressRounds', ...
        quiet{:});
    g.Limit = line(ax, NaN, NaN, 'Color', coral, 'LineWidth', 1.6, 'Tag', 'ProgressLimit', quiet{:});
    g.Expected = line(ax, NaN, NaN, 'Color', [0.55 0.57 0.61], 'LineWidth', 3, 'Tag', 'ProgressExpected', quiet{:});
    g.Best = line(ax, NaN, NaN, 'Color', T.Accent, 'LineWidth', 1.8, 'Tag', 'ProgressBest', quiet{:});
    g.Missed = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', T.points(6), ...
        'Color', T.Accent, 'MarkerFaceColor', [1 1 1], 'LineWidth', 1.2, 'Tag', 'ProgressMissed', quiet{:});
    g.Met = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', T.points(6), ...
        'Color', T.Accent, 'MarkerFaceColor', T.Accent, 'Tag', 'ProgressMet', quiet{:});
    g.Prompt = promptText(ax, "ProgressPrompt");
    g.Legend = [];
end

function label = lastBlock(plan)
    % The block of the run that was made last: a number or text.
    label = plan.Blocks(plan.RunOrder(end));
    if isnumeric(label) || islogical(label)
        label = double(label);
    else
        label = string(label);
    end
end

function tf = sameSettings(schema, a, b)
    % The same settings, up to what is lost in a file.
    tf = height(a) == height(b);
    for f = 1:numel(schema.Names)*tf
        name = schema.Names(f);
        if schema.Types(f) == "categorical"
            tf = tf && all(string(a.(name)) == string(b.(name)));
        else
            tf = tf && all(abs(a.(name) - b.(name)) <= 1e-6*diff(schema.Bounds(f, :)));
        end
    end
end

function text = outsideText(D)
    ids = D.RunIDs(D.Outside).';
    verb = " was made outside the range of a factor and is";
    if numel(ids) > 1
        verb = " were made outside the range of a factor and are";
    end
    text = strjoin(ids, ", ") + verb + " left out of these models.";
end

% ---- settings and slices -------------------------------------------------

function setting = centreOf(schema, runs, constraint)
    % The middle of the region; the nearest run that is allowed when the
    % constraint excludes the middle.
    values = struct();
    for f = 1:numel(schema.Names)
        name = schema.Names(f);
        switch schema.Types(f)
            case "categorical"
                values.(name) = schema.Levels{f}(1);
            case "continuous"
                values.(name) = mean(schema.Bounds(f, :));
            otherwise
                members = find(schema.MixtureGroups == schema.MixtureGroups(f));
                low = schema.Bounds(members, 1);
                high = schema.Bounds(members, 2);
                middle = low + (1 - sum(low))*(high - low)/sum(high - low);
                values.(name) = middle(members == f);
        end
    end
    setting = settingTable(schema, values);
    if patworks.doe.internal.feasibleRuns(constraint, setting)
        return
    end
    allowed = runs(patworks.doe.internal.feasibleRuns(constraint, runs), :);
    if height(allowed) == 0
        return
    end
    distance = zeros(height(allowed), 1);
    for f = find(schema.Types ~= "categorical")
        name = schema.Names(f);
        distance = distance + ((double(allowed.(name)) - values.(name))/diff(schema.Bounds(f, :))).^2;
    end
    [~, nearest] = min(distance);
    for f = 1:numel(schema.Names)
        name = schema.Names(f);
        if schema.Types(f) == "categorical"
            values.(name) = string(allowed.(name)(nearest));
        else
            values.(name) = double(allowed.(name)(nearest));
        end
    end
    setting = settingTable(schema, values);
end

function setting = settingTable(schema, values)
    % A table with one row from a struct with one value per factor.
    columns = cell(1, numel(schema.Names));
    for f = 1:numel(columns)
        columns{f} = values.(schema.Names(f));
    end
    setting = table(columns{:}, VariableNames=cellstr(schema.Names));
end

function free = freeFactors(schema, axesNames)
    % Factors with a value of their own in the slice: not on the map, and not
    % the part of a mixture that takes the remainder (the last one that is
    % not on the map, unless three parts of its mixture are).
    on = ismember(schema.Names, axesNames);
    free = ~on;
    mixture = schema.Types == "mixture";
    for group = reshape(unique(schema.MixtureGroups(mixture), 'stable'), 1, [])
        members = mixture & schema.MixtureGroups == group;
        outside = find(members & ~on);
        if nnz(members & on) < 3 && ~isempty(outside)
            free(outside(end)) = false;
        end
    end
    free = find(free);
end

function tf = hasLongValue(schema, axesNames)
    % Is "Temperature 56.6 degC" long for one of the factors off the map? In a
    % window of 1024 px "Best: at " and 20 characters fit beside a limit. A
    % number is taken as four digits and a point, with a space after it.
    tf = false;
    for f = freeFactors(schema, axesNames)
        if schema.Types(f) == "categorical"
            width = max(strlength(schema.Levels{f}));
        else
            width = 6 + max(strlength(schema.Units(f)), 0);     % a missing unit: NaN
        end
        tf = tf || strlength(schema.Names(f)) + width > 20;
    end
end

function range = sliceRange(schema, axesNames, slice, f)
    % From where to where factor F can go: its bounds, and for a part of a
    % mixture what leaves room for the parts without a value in SLICE.
    range = schema.Bounds(f, :);
    if schema.Types(f) ~= "mixture"
        return
    end
    members = find(schema.Types == "mixture" & schema.MixtureGroups == schema.MixtureGroups(f));
    rest = 1;
    low = 0;
    high = 0;
    for k = members(members ~= f)
        name = schema.Names(k);
        if isfield(slice, name)
            rest = rest - slice.(name);
        else
            low = low + schema.Bounds(k, 1);
            high = high + schema.Bounds(k, 2);
        end
    end
    if nnz(ismember(schema.Names(members), axesNames)) == 3
        low = max(low, 1e-6);          % the triangle must not shrink to a point
    end
    range = [max(range(1), rest - high), min(range(2), rest - low)];
    range(2) = max(range);
end

function [values, blendable] = closed(schema, values, axesNames)
    % The part of each mixture that takes the remainder.
    blendable = true;
    mixture = schema.Types == "mixture";
    free = freeFactors(schema, axesNames);
    for group = reshape(unique(schema.MixtureGroups(mixture), 'stable'), 1, [])
        members = find(mixture & schema.MixtureGroups == group);
        open = members(~ismember(schema.Names(members), axesNames) & ~ismember(members, free));
        if isempty(open)
            continue
        end
        rest = 1;
        for k = members(members ~= open)
            rest = rest - values.(schema.Names(k));
        end
        rest = round(rest, 12);
        bounds = schema.Bounds(open, :);
        blendable = blendable && rest >= bounds(1) - 1e-12 && rest <= bounds(2) + 1e-12;
        values.(schema.Names(open)) = rest;
    end
end

function tf = hasTriangle(schema)
    % A mixture with three or more parts.
    tf = false;
    mixture = schema.Types == "mixture";
    for group = reshape(unique(schema.MixtureGroups(mixture)), 1, [])
        tf = tf || nnz(mixture & schema.MixtureGroups == group) >= 3;
    end
end

function values = roundTo(values, step)
    % Multiples of STEP, without the last digits that the product leaves.
    values = round(values./step).*step;
    for k = 1:numel(values)
        values(k) = str2double(sprintf('%.12g', values(k)));
    end
end

% ---- drawing ----------------------------------------------------------------

function kind = mapKind(region)
    % What the map tile shows: "plane", "triangle", "line" or "labels".
    if isempty(region)
        kind = "labels";
    elseif isempty(region.Y)
        kind = "line";
    elseif numel(region.Factors) == 3
        kind = "triangle";
    else
        kind = "plane";
    end
end

function [colors, limits] = mapColors(values, feasible, met, isChance, atRuns)
    % True colours of the map: viridis, mixed 62 % with white where a limit is
    % not met. The scale holds the predictions at the runs (ATRUNS) as well, so
    % that it stays nearly the same while a slider moves.
    map = patworks.plotting.internal.colorMap('viridis');
    number = size(map, 1);
    limits = [0 100];
    if ~isChance
        shown = [reshape(values(feasible), [], 1); atRuns(:)];
        limits = [0 1];
        if ~isempty(shown)
            limits = [min(shown), max(shown)];
            if ~(diff(limits) > 1e-12*max(abs(limits)))
                limits = limits(1) + max(1, abs(limits(1)))*[-0.5 0.5];
            end
        end
    end
    place = round(1 + (number - 1)*(values - limits(1))/diff(limits));
    place = min(max(place, 1), number);
    place(~feasible | isnan(place)) = 1;
    colors = zeros([size(values), 3]);
    share = ones(size(values));
    share(~met) = 0.38;
    for k = 1:3
        channel = reshape(map(place, k), size(values));
        channel = share.*channel + (1 - share);
        channel(~feasible) = 1;
        colors(:, :, k) = channel;
    end
end

function [x, y] = contourLine(X, Y, Z, level)
    % The line Z = LEVEL on the grid X, Y as one line with gaps (NaN), also
    % where the grid is a triangle.
    [x, y] = deal(NaN);
    known = Z(~isnan(Z));
    if isempty(known) || ~(min(known) < level && max(known) > level)
        return
    end
    C = contourc(Z, [level level]);          % in columns and rows of the grid
    first = 1;
    pieces = {};
    while first < size(C, 2)
        count = C(2, first);
        pieces{end+1} = [C(:, first + (1:count)), [NaN; NaN]]; %#ok<AGROW> few pieces
        first = first + count + 1;
    end
    if isempty(pieces)
        return
    end
    joined = [pieces{:}];
    x = interp2(X, joined(1, :), joined(2, :));
    y = interp2(Y, joined(1, :), joined(2, :));
end

function [x, y] = edgeLine(region, kind)
    % The edge of the settings that can be run, and the sides of a triangle.
    [x, y] = deal(NaN);
    if ~all(region.Feasible, 'all') && any(region.Feasible, 'all')
        [x, y] = contourLine(region.X, region.Y, double(region.Feasible), 0.5);
    end
    if kind == "triangle"
        x = [x, NaN, 0, 1, 0.5, 0];
        y = [y, NaN, 0, 0, sqrt(3)/2, 0];
    end
end

function g = effectGraphics(ax)
    % Points and range lines of the plot of effects.
    T = patworks.app.internal.AppTheme;
    S = patworks.plotting.Style;
    grey = [0.55 0.57 0.61];
    quiet = {'HitTest', 'off', 'PickableParts', 'none'};
    g = struct();
    g.Zero = xline(ax, 0, '-', 'Color', patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
        'HandleVisibility', 'off', 'Tag', 'EffectZero', quiet{:});
    g.Zero.LineWidth = 1;
    names = ["Clear" "Unclear" "Pure"];
    colors = {T.Accent, grey, T.Text};
    markers = {'o', 'o', 'd'};
    for k = 1:3
        g.(names(k) + "Range") = line(ax, NaN, NaN, 'Color', colors{k}, 'LineWidth', 1.6, ...
            'Tag', "Effect" + names(k) + "Range", quiet{:});
        g.(names(k)) = line(ax, NaN, NaN, 'Color', colors{k}, 'LineStyle', 'none', 'Marker', markers{k}, ...
            'MarkerSize', T.points(7), 'MarkerFaceColor', colors{k}, 'Tag', "Effect" + names(k), quiet{:});
    end
    g.Prompt = promptText(ax, "EffectsPrompt");
    g.Legend = [];
end

function g = confirmGraphics(ax, count)
    % Range, single runs and means of the confirmation plot.
    T = patworks.app.internal.AppTheme;
    S = patworks.plotting.Style;
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    quiet = {'HitTest', 'off', 'PickableParts', 'none'};
    g = struct();
    g.Range = line(ax, NaN, NaN, 'Color', T.Accent, 'LineWidth', 5, 'Tag', 'ConfirmRange', quiet{:});
    g.Mean = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'd', 'MarkerSize', T.points(10), 'Color', T.Text, ...
        'MarkerFaceColor', T.Text, 'Tag', 'ConfirmMean', quiet{:});
    g.Outside = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'd', 'MarkerSize', T.points(10), 'Color', coral, ...
        'MarkerFaceColor', coral, 'Tag', 'ConfirmOutside', quiet{:});
    g.Runs = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', T.points(6), 'Color', T.Text, ...
        'MarkerFaceColor', [1 1 1], 'LineWidth', 1.2, 'Tag', 'ConfirmRuns', quiet{:});
    g.Ends = gobjects(count, 2);
    for k = 1:2*count
        g.Ends(k) = text(ax, 0, 0, '', 'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', ...
            'FontName', T.FontName, 'FontSize', T.points(T.StatusFontSize), 'Color', T.MutedText, 'Clipping', 'on', ...
            'HandleVisibility', 'off', 'Tag', 'ConfirmEnd', quiet{:});
    end
    g.Prompt = promptText(ax, "ConfirmPrompt");
    g.Legend = [];
end

function handle = promptText(ax, tag)
    % A centred message for an empty plot.
    T = patworks.app.internal.AppTheme;
    handle = text(ax, 0.5, 0.5, '', 'Units', 'normalized', 'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'middle', 'FontName', T.FontName, 'FontSize', T.points(T.FontSize), 'Color', T.MutedText, ...
        'Interpreter', 'none', 'Visible', 'off', 'HandleVisibility', 'off', 'HitTest', 'off', ...
        'PickableParts', 'none', 'Tag', tag);
end

function terms = asBends(terms, schema)
    % A pair of parts as its bend at half and half: a quarter of its coefficient.
    parts = schema.Names(schema.Types == "mixture");
    values = ["Estimate" "Lower" "Upper"];
    for k = 1:height(terms)
        if nnz(ismember(split(terms.Term(k), ":"), parts)) == 2
            terms{k, values} = terms{k, values}/4;
        end
    end
end

function placeTerms(points, ranges, terms, y, rows)
    % Points of the terms ROWS and their ranges, as one line with gaps.
    if ~any(rows)
        return
    end
    set(points, 'XData', terms.Estimate(rows), 'YData', y(rows));
    gap = NaN(nnz(rows), 1);
    x = [terms.Lower(rows), terms.Upper(rows), gap].';
    y = [y(rows), y(rows), gap].';
    set(ranges, 'XData', x(:), 'YData', y(:));
end

function lgd = placedLegend(lgd, ax, handles, labels, numColumns, sampleWidth)
    % The legend of an own plot, made once and then changed in place. It lies
    % below the plot, because inside it would hide a part of the map; its
    % number of entries and columns must not change while a slider moves.
    % On Linux, so in MATLAB Online too, MATLAB keeps the column widths and
    % row heights it measured first, even for a new legend on the same axes,
    % so added or longer entries overlap: see measureAgain.
    % SAMPLEWIDTH: a dashed line needs more than the 14 pixels of a dot.
    S = patworks.plotting.Style;
    if nargin < 5
        numColumns = 2;
    end
    if nargin < 6
        sampleWidth = 14;
    end
    for k = 1:numel(handles)
        handles(k).DisplayName = labels(k);
    end
    if isempty(lgd) || ~isvalid(lgd)
        lgd = legend(ax, handles, cellstr(labels), 'Location', 'southoutside', 'Orientation', 'horizontal', ...
            'NumColumns', numColumns, 'Box', 'off', 'AutoUpdate', 'off', 'Interpreter', 'none', ...
            'FontName', S.FontName);
        patworks.app.internal.AppTheme.styleLegend(lgd, S.LegendFontSize - 1, [sampleWidth 10]);
        lgd.Layout.Tile = 'south';
        return
    end
    isNew = ~isequal(handles(:), lgd.PlotChildren(:));
    if isNew
        lgd.PlotChildren = handles;
    end
    if ~isequal(reshape(string(lgd.String), 1, []), labels)
        lgd.String = cellstr(labels);
        isNew = true;
    end
    if lgd.NumColumns ~= numColumns
        lgd.NumColumns = numColumns;
    end
    if lgd.Visible ~= "on"
        lgd.Visible = 'on';
    end
    if isNew
        measureAgain(lgd);
    end
end

function measureAgain(lgd)
    % Reading the position lays the legend out with the sizes kept from
    % before; another number of columns and back then measures the entries.
    lgd.Position;
    columns = lgd.NumColumns;
    lgd.NumColumns = columns + 1;
    lgd.NumColumns = columns;
end

function limits = paddedLimits(values)
    % From the smallest to the largest value with 6 % room on both sides.
    values = values(isfinite(values));
    if isempty(values)
        limits = [0 1];
        return
    end
    low = min(values);
    high = max(values);
    pad = 0.06*(high - low);
    if ~(pad > 1e-12*max(abs([low high])))
        pad = max(0.5, 0.05*abs(high));
    end
    limits = [low - pad, high + pad];
end

function ticks = fewTicks(limits)
    % Two or three round numbers inside LIMITS, for an axis with little room.
    span = diff(limits);
    steps = [1 2 5 10 20 50]*10^(floor(log10(span)) - 1);
    for step = steps
        ticks = step*(ceil(limits(1)/step - 1e-9):floor(limits(2)/step + 1e-9));
        if numel(ticks) <= 5
            break
        end
    end
    if numel(ticks) > 3
        ticks = ticks(1:2:end);
    end
end

function values = orNaN(values)
    if isempty(values)
        values = NaN;
    end
end

% ---- words ------------------------------------------------------------------

function title = pageTitle(name)
    titles = struct('goals', "Goals", 'model', "Model", 'confirm', "Confirm", 'next', "Next runs");
    title = titles.(name);
end

function words = goalWord(goals)
    % The goals in the words of the window.
    codes = ["none" "maximize" "minimize" "target" "limit"];
    texts = ["No goal yet" "As high as possible" "As low as possible" "Close to" "Only the limits"];
    [~, at] = ismember(goals, codes);
    words = texts(at);
end

function words = modelTitle(names)
    codes = ["linear" "interactions" "purequadratic" "quadratic" "own"];
    texts = ["Linear" "Linear and products" "Linear and squares" "Quadratic (products and squares)" ...
        "Own choice of terms"];
    [~, at] = ismember(names, codes);
    words = texts(at);
end

function text = termText(term)
    % A model term in plain signs, as in Experiment: "Temperature × pH", "pH²".
    text = replace(replace(string(term), ":", " × "), "^2", "²");
end

function text = tableTerm(term)
    % The same for a table cell, without the spaces: the column is narrow.
    text = string(term);
    if contains(text, [":" "^"])
        text = erase(termText(text), " ");
    end
    text = char(text);
end

function text = crossText(names, near)
    % The ranges that cross a limit. NEAR: those whose prediction is at the
    % limit, so that about every second run misses it.
    chance = "a new run may miss it.";
    if isscalar(names)
        text = "The range of " + names + " crosses its limit: ";
        if ~isempty(near)
            chance = "about one new run in two could miss it.";
        end
    else
        text = "The ranges of " + strjoin(names(1:end-1), ", ") + " and " + names(end) + " cross their limits: ";
        chance = "a new run may miss them.";
        if ~isempty(near)
            chance = "about one new run in two could miss that of " + strjoin(near, ", and as many that of ") + ".";
        end
    end
    text = text + chance;
end

function text = scoreText(best, names)
    % What the search reached, in words that hold when Desirability is NaN
    % and when it leaves out a response.
    if ~isnan(best.Desirability)
        left = names(ismember(best.Goals, ["maximize" "minimize" "target"]) & all(isnan(best.ScaleEnds), 2).');
        rated = find(~any(isnan(best.ScaleEnds), 2)).';
        if isempty(left) && isscalar(rated) && ismember(best.Goals(rated), ["maximize" "minimize"])
            text = wayText(best, names, rated);
            return
        end
        text = "Desirability " + shortNumber(best.Desirability) + " (1 = every goal reached).";
        if ~isempty(left)
            verb = " does not change inside its limits and is left out.";
            if numel(left) > 1
                verb = " do not change inside their limits and are left out.";
            end
            text = "Desirability " + shortNumber(best.Desirability) + ...
                " (1 = every goal that depends on the setting is reached). " + strjoin(left, ", ") + verb;
        end
    elseif isnan(best.Score)
        text = "Every setting that keeps the limits serves the goals equally well.";
    elseif contains(best.ScoreMeaning, "standard errors")
        text = "The nearest limit is " + shortNumber(best.Score) + " standard errors of a new run away.";
    else
        text = "The nearest limit is " + percentText(best.Score) + " of the range of that response away.";
    end
end

function text = wayText(best, names, r)
    % The desirability of one response R that should be high or low: how far
    % it is from the poor end of its scale to the good one.
    ends = best.ScaleEnds(r, :);
    word = "highest";
    if best.Goals(r) == "minimize"
        ends = flip(ends);
        word = "lowest";
    end
    last = "the " + word + " value the model predicts anywhere";
    if abs(ends(2) - best.BestAlone(r)) > 1e-6*abs(diff(ends))
        last = "its limit";
    end
    text = names(r) + " is " + percentText(best.Desirability) + " of the way from " + ...
        shortNumber(ends(1)) + " to " + shortNumber(ends(2)) + ", " + last + ".";
end

function [text, isMisfit] = misfitText(entry)
    % What the repeated runs say about the model.
    text = "";
    isMisfit = false;
    if entry.IsMixed || entry.IsConstant
        return
    end
    anova = entry.Analysis.Anova;
    numRepeats = anova.DF(anova.RowType == "pure-error");
    p = entry.Analysis.Statistics.LackOfFitP;
    if isnan(p)
        return                         % the notes of analyze say why
    end
    if p < 0.05
        text = "The model misses something (p " + probabilityWords(p) + ").";
        isMisfit = true;
        return
    end
    text = "No sign of misfit (p " + probabilityWords(p) + ")";
    if numRepeats < 5
        text = text + ", but the repeated runs leave only " + plural(numRepeats, "degree") + ...
            " of freedom to check it";
    end
    if entry.Model.ErrorStructure.Type == "fixed-blocks"
        text = text + ", counted across the blocks";
    end
    text = text + ".";
end

function tf = hasJointScatter(model)
    % Can designSpaceMC draw the responses of MODEL together? As there: at
    % least as many runs to spare as responses, and residuals of which none
    % follows from the others.
    residuals = model.Residuals;
    scale = sqrt(sum(residuals.^2, 1));
    tf = model.DFE >= size(residuals, 2) && all(isfinite(scale) & scale > 0);
    if tf
        correlation = (residuals.'*residuals)./(scale.'*scale);
        correlation = (correlation + correlation.')/2;
        [~, flag] = chol(correlation);
        tf = flag == 0 && rcond(correlation) >= 1e-12;
    end
end

function [groups, runs] = scatterParts(model)
    % Standard deviation between groups and between the runs of one group.
    parts = model.VarianceComponents;
    isRun = parts.Component == "Run";
    groups = sqrt(sum(parts.Variance(~isRun)));
    runs = sqrt(sum(parts.Variance(isRun)));
end

function labels = responseLabels(names, units)
    % "Yield (%)", or the name alone.
    labels = names;
    has = strlength(units) > 0;
    labels(has) = names(has) + " (" + units(has) + ")";
end

function label = factorLabel(schema, f)
    label = schema.Names(f);
    if ~ismissing(schema.Units(f)) && strlength(schema.Units(f)) > 0
        label = label + " (" + schema.Units(f) + ")";
    end
end

function text = unitText(unit)
    text = "";
    if strlength(unit) > 0
        text = " (" + unit + ")";
    end
end

function text = plural(count, noun)
    text = count + " " + noun;
    if count ~= 1
        text = text + "s";
    end
end

function text = shortNumber(value)
    if isnan(value)
        text = "–";
    else
        text = string(sprintf('%.4g', value));
    end
end

function text = blankNumber(value, format)
    text = "";
    if ~isnan(value)
        text = string(sprintf(format, value));
    end
end

function text = percentText(share)
    % "16 %"; small shares keep a digit, so that they do not read as none.
    percent = 100*share;
    if percent > 0 && percent < 0.095
        text = "<0.1 %";
    elseif percent > 0 && percent < 9.95
        text = string(sprintf('%.1f %%', percent));
    else
        text = string(sprintf('%.0f %%', percent));
    end
end

function text = probabilityText(p)
    if isnan(p)
        text = "";
    elseif p < 0.001
        text = "<0.001";
    else
        text = string(sprintf('%.3f', p));
    end
end

function text = probabilityWords(p)
    text = "= " + probabilityText(p);
    if p < 0.001
        text = "< 0.001";
    end
end

function text = rangeText(terms, k)
    text = '';
    if ~isnan(terms.Lower(k))
        text = char(shortNumber(terms.Lower(k)) + " to " + shortNumber(terms.Upper(k)));
    end
end

function text = limitText(value)
    % A value as typed; empty for no limit.
    text = "";
    if isfinite(value)
        text = string(sprintf('%.10g', value));
    end
end

function value = typedNumber(text, blank)
    % A typed number, with a decimal comma or point; BLANK when empty.
    text = strtrim(string(text));
    if strlength(text) == 0
        value = blank;
        return
    end
    value = str2double(replace(text, ",", "."));
    if ~(isreal(value) && isfinite(value))
        error('patworks:app:OptionValue', '"%s" is not a number. Type a number, or leave the field empty.', text);
    end
end

% ---- keys and code --------------------------------------------------------

function args = specArgs(spec)
    % The model as arguments of fitResponseSurface.
    if isstring(spec)
        args = {'Model', spec};
    else
        args = {'Terms', spec};
    end
end

function text = modelCode(spec)
    if isstring(spec)
        text = "Model=" + quoted(spec);
    else
        text = "Terms=" + numericCode(spec);
    end
end

function key = fitKey(r, spec, grouped, rounds)
    % The key of a fit in Fits: response, terms, groups accounted for, and the
    % added runs (roundsKey) when there are some.
    key = r + "|" + specKey(spec) + "|" + grouped;
    if rounds ~= ""
        key = key + "|" + rounds;
    end
    key = char(key);
end

function key = specKey(spec)
    if isstring(spec)
        key = spec;
    else
        key = "terms " + numberKey(spec);
    end
end

function key = modelsKey(state)
    parts = strings(1, numel(state.Models));
    for r = 1:numel(parts)
        parts(r) = specKey(state.Models{r});
    end
    key = strjoin([parts, string(state.Grouped)], "|");
    rounds = roundsKey(state);
    if rounds ~= ""                    % else as in 1.3.0: its saved searches are found
        key = key + "|" + rounds;
    end
end

function key = numberKey(values)
    % Every digit of the values, and the number of rows.
    key = string(sprintf('%.17g,', values)) + size(values, 1);
end

function text = quoted(values)
    text = """" + replace(string(values), """", """""") + """";
end

function text = oneLine(text)
    text = replace(replace(text, newline, " "), char(13), " ");
end

function text = stringCode(values)
    % "a", or ["a" "b"].
    text = quoted(values);
    if ~isscalar(text)
        text = "[" + strjoin(text, " ") + "]";
    end
end

function text = numberCode(value)
    % The shortest text that reads back as the same number.
    text = string(sprintf('%g', value));       % Inf, -Inf and NaN
    if ~isfinite(value)
        return
    end
    for digits = 15:17
        text = string(sprintf('%.*g', digits, value));
        if str2double(text) == value
            return
        end
    end
end

function text = numericCode(values)
    % A number, a row, a column or a matrix as MATLAB text.
    rows = strings(size(values, 1), 1);
    for k = 1:numel(rows)
        parts = strings(1, size(values, 2));
        for j = 1:numel(parts)
            parts(j) = numberCode(values(k, j));
        end
        rows(k) = strjoin(parts, " ");
    end
    text = strjoin(rows, "; ");
    if ~isscalar(values)
        text = "[" + text + "]";
    end
end

function text = valueCode(value)
    if isnumeric(value)
        text = numberCode(value);
    else
        text = quoted(value);
    end
end

function text = structCode(values)
    % struct('Time', 35, 'Catalyst', "B")
    names = string(fieldnames(values)).';
    parts = strings(1, numel(names));
    for k = 1:numel(names)
        parts(k) = "'" + names(k) + "', " + valueCode(values.(names(k)));
    end
    text = "struct()";
    if ~isempty(parts)
        text = "struct(" + strjoin(parts, ", ") + ")";
    end
end

function text = tableCode(setting)
    % table(60, 6.5, 40, VariableNames=["Temperature" "pH" "Time"])
    names = string(setting.Properties.VariableNames);
    parts = strings(1, numel(names));
    for k = 1:numel(names)
        parts(k) = valueCode(setting.(names(k)));
    end
    text = "table(" + strjoin(parts, ", ") + ", VariableNames=" + stringCode(names) + ")";
end

function text = columnsCode(data)
    % table([60; 62], ["A"; "B"], VariableNames=["Temperature" "Lot"])
    names = string(data.Properties.VariableNames);
    parts = strings(1, numel(names));
    for k = 1:numel(names)
        column = data.(names(k));
        if isnumeric(column)
            parts(k) = numericCode(double(column));
        else
            cells = quoted(string(column));
            parts(k) = strjoin(cells, "; ");
            if numel(cells) > 1
                parts(k) = "[" + parts(k) + "]";
            end
        end
    end
    text = "table(" + strjoin(parts, ", ") + ", ..." + newline + "    VariableNames=" + stringCode(names) + ")";
end

function text = plainCode(value)
    % A value of a round as MATLAB text: numbers with any number of
    % dimensions, text, true and false, and a struct of these.
    if isstruct(value) && isscalar(value)
        names = string(fieldnames(value)).';
        parts = strings(1, numel(names));
        for k = 1:numel(names)
            parts(k) = "'" + names(k) + "', " + plainCode(value.(names(k)));
        end
        text = "struct(" + strjoin(parts, ", ") + ")";
    elseif isnumeric(value) && ~ismatrix(value)
        text = "reshape(" + numericCode(reshape(double(value), 1, [])) + ", " + numericCode(size(value)) + ")";
    elseif isstring(value) && isempty(value)
        text = "strings(" + size(value, 1) + ", " + size(value, 2) + ")";
    else
        [text, known] = literalCode(value);
        if ~known
            text = "[]";
        end
    end
end

function names = asTable(names, results, columns)
    % From here the script takes the responses from the table RESULTS.
    names.Results = results;
    names.Forms = repmat("table", 1, numel(columns));
    names.Columns = columns;
    names.Wrap = false(1, numel(columns));
end

function text = fieldCode(name)
    % A table column after the dot: Yield, or ("Dry matter").
    text = name;
    if ~isvarname(name)
        text = "(" + quoted(name) + ")";
    end
end

function [text, held] = handleParts(handle)
    % The text of a function handle, and a struct of the values it holds.
    text = string(func2str(handle));
    if ~startsWith(text, "@")
        text = "@" + text;
    end
    held = struct();
    info = functions(handle);
    if isfield(info, 'workspace') && ~isempty(info.workspace) && isstruct(info.workspace{1})
        held = info.workspace{1};
    end
end

function [parts, isKnown] = conditionParts(constraint)
    % The text of a condition and the values it holds, {} without one. ISKNOWN
    % is false when a value cannot be compared with that of another session.
    parts = {};
    isKnown = true;
    if ~isempty(constraint)
        [text, held] = handleParts(constraint);
        isKnown = all(cellfun(@isPlain, struct2cell(held)));
        parts = {text, orderfields(held)};
    end
end

function tf = isPlain(value)
    % A value whose bytes are the same in every session.
    tf = isnumeric(value) || islogical(value) || ischar(value) || isstring(value) || iscellstr(value);
end

function lines = handleCode(handle)
    % The lines that make the handle "allowed" again. The values it holds are
    % passed to a function that returns it, so that no variable of yours with
    % the same name is overwritten.
    [text, held] = handleParts(handle);
    note = "   % the settings that can be run";
    names = reshape(string(fieldnames(held)), 1, []);
    if isempty(names)
        lines = "allowed = " + text + ";" + note;
        return
    end
    lines = strings(1, 0);
    given = names;
    for k = 1:numel(names)
        [code, known] = literalCode(held.(names(k)));
        if known
            given(k) = code;
        else
            lines(end+1) = "% allowed uses your variable " + names(k) + ": assign it first"; %#ok<AGROW>
        end
    end
    lines = [lines, "allowedWith = @(" + strjoin(names, ", ") + ") " + text + ";", ...
        "allowed = allowedWith(" + strjoin(given, ", ") + ");" + note];
end

function [code, known] = literalCode(value)
    % VALUE as MATLAB text that makes the same value; KNOWN is false when it
    % is too large or of another kind.
    code = "";
    known = ismatrix(value) && numel(value) <= 500 && ~issparse(value);
    if ~known
        return
    end
    if ischar(value)
        known = (isrow(value) || isempty(value)) && ~any(value < ' ');
        if known
            code = "'" + replace(string(value), "'", "''") + "'";
        end
    elseif isstring(value) && ~isempty(value)
        known = ~any(ismissing(value), 'all') && ~any(contains(value, [string(newline), string(char(13))]), 'all');
        if known
            code = matrixCode(quoted(value), "[", "]");
        end
    elseif iscellstr(value) && ~isempty(value)
        known = all(cellfun(@(c) (isrow(c) || isempty(c)) && ~any(c < ' '), value), 'all');
        if known
            code = matrixCode("'" + replace(string(value), "'", "''") + "'", "{", "}");
        end
    elseif (isnumeric(value) && isreal(value) || islogical(value)) && ...
            ~isa(value, 'int64') && ~isa(value, 'uint64')
        code = numericCode(double(value));
        if isempty(value)
            code = "zeros(" + size(value, 1) + ", " + size(value, 2) + ")";
        end
        if ~isa(value, 'double')
            code = class(value) + "(" + code + ")";
        end
    else
        known = false;
    end
end

function text = matrixCode(cells, first, last)
    % The texts CELLS as rows and columns between the brackets FIRST and LAST.
    rows = strings(size(cells, 1), 1);
    for k = 1:numel(rows)
        rows(k) = strjoin(cells(k, :), " ");
    end
    text = first + strjoin(rows, "; ") + last;
end

function refill(cache, fields, keyField, valueField)
    % The computed results of a Restore back into their cache.
    if ~isfield(fields, keyField) || ~isfield(fields, valueField)
        return
    end
    names = fields.(keyField);
    values = fields.(valueField);
    for k = 1:min(numel(names), numel(values))
        cache(char(names{k})) = values{k};
    end
end
