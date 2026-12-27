classdef Compare < patworks.app.internal.AppWindow
    %Compare - Cross-validate preprocessing recipes × models on the same splits
    %   APP = patworks.app.Compare(D) opens a window on a patworks.SpectralData
    %   D that compares candidates: every preprocessing recipe of a small
    %   set (none, SNV, MSC, a Savitzky-Golay first derivative and SNV
    %   followed by it) combined with every chosen model of the catalogue
    %   (PLS by default). Press Run (R) to cross-validate each candidate
    %   over the tuning grid of its model, all on the same splits; the
    %   leaderboard ranks them by RMSECV at the tuning value a rule
    %   chooses (the lowest RMSECV, or van der Voet's test for component
    %   counts), with RPDCV (SD/RMSE: the SD of the references over
    %   RMSECV on the same CV pairs). Every candidate is scored on the same
    %   rows, so their RPDCV compare directly and rank as RMSECV does.
    %   Select a row to see its CV curve among the others and its
    %   predicted against reference values; "Use candidate" hands back
    %   the recipe, the unfitted model Pipeline (recipe + model, as
    %   patworks.app.Model returns it), its fit and its CV.
    %
    %   Nothing is chosen for you: the leaderboard only ranks. Every
    %   candidate is fitted on the rows with Role "calibration" only, and
    %   cross-validation refits the whole Pipeline, the recipe included, in
    %   every training fold (patworks.modelSelection.crossValidate), so the
    %   comparison is free of leakage. Rows with another role (test,
    %   validation, ...) are predicted by the selected candidate fitted on
    %   the calibration rows.
    %
    %   APP = patworks.app.Compare() opens the bundled beer data (40
    %   calibration and 20 test spectra).
    %
    %   APP = patworks.app.Compare(X, Y, Name=Value) takes calibration
    %   spectra X (samples in rows) and their reference values Y.
    %
    %   R = patworks.app.Compare.pick(D, ...) opens the window and waits: R
    %   is result(APP) when you press "Use candidate", [] when you close the
    %   window.
    %
    %   Options:
    %       Recipes      - the recipes compared: a cell array of unfitted
    %                      patworks.Pipeline objects of preprocessing steps
    %                      ([] for no preprocessing). Default:
    %                      patworks.app.Compare.defaultRecipes()
    %       RecipeNames  - one name per recipe (default: "None" or the
    %                      step names, e.g. "SNV + SavGol")
    %       Estimators   - the models compared, by catalogue name (default
    %                      "PLS"; see patworks.app.Compare.catalogue()).
    %                      Each model has its default settings
    %       Rule         - how each candidate's tuning value is chosen:
    %                      "lowest" (lowest RMSECV, default) or
    %                      "vanDerVoet" (component counts; other models
    %                      use the lowest RMSECV)
    %       Response, Curation, Splits, Axis, Test, TestY, VariableName,
    %       YName        - as for patworks.app.Model (Splits default: the
    %                      shared design, venetian blinds with 5 splits)
    %       Restore      - result(APP).Restore of an earlier Compare
    %                      window: reopen as it was (its CV runs reused when
    %                      the inputs are the same)
    %       Title, Position, Visible - as for every app window
    %
    %   Methods:
    %       runCrossValidation(APP)       - cross-validate every candidate
    %                                       value not yet computed (R)
    %       cancelRun(APP)                - stop a run after the current value (Esc)
    %       setEstimators(APP, NAMES)     - the models compared
    %       setGrid(APP, NAME, FROM, TO, COUNT) - the tuning grid of model
    %                                       NAME (shared by every recipe)
    %       setRule(APP, RULE)            - "lowest" or "vanDerVoet"
    %       selectCandidate(APP, RECIPE, NAME) - select a run candidate:
    %                                       RECIPE by number or name, NAME
    %                                       a model ([] clears)
    %       selectRow(APP, K)             - select row K of the leaderboard
    %                                       (a click on it; ↑ ↓ step)
    %       highlightSample(APP, K)       - mark row K of the data in the
    %                                       predicted plot (0 = none)
    %       resetView(APP)                - every point visible again
    %       result(APP), generateCode(APP), commit(APP), undo, redo, close
    %       patworks.app.Compare.catalogue()      - the models offered
    %       patworks.app.Compare.defaultRecipes() - the default recipes
    %
    %   Properties:
    %       Leaderboard (the ranked table), Estimators, Rule, Grids,
    %       Selected (struct Recipe, Estimator; [] before a selection),
    %       RecipeNames, NumCandidates, Highlighted, IsRunning, RunSeconds,
    %       Timings, Status, IsDirty
    %
    %   Notes:
    %       A candidate enters the ranking once every value of its grid is
    %       cross-validated; a run that is cancelled keeps what was
    %       computed. A candidate whose fit or CV fails (a derivative window
    %       longer than the spectra) is marked "failed" and left out.
    %       Each value is cross-validated once and kept: changing the rule,
    %       the selection, undo and redo are instant. Copy as code gives the
    %       script that reproduces result(APP) exactly. Guide: docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       app = patworks.app.Compare(d, Visible="off");
    %       setGrid(app, "PLS", 1, 6);
    %       runCrossValidation(app);
    %       disp(app.Leaderboard)
    %       selectRow(app, 1);      % the best-ranked candidate
    %       r = result(app);        % Recipe, Model, Fitted, CV, Curve, Leaderboard, ...
    %       close(app)
    %
    %   See also patworks.app.Model, patworks.modelSelection.crossValidate,
    %       patworks.modelSelection.screenPLS, patworks.app.WorkflowState

    properties (Dependent, SetAccess = private)
        Estimators    % Models compared (catalogue names, row)
        Rule          % "lowest" or "vanDerVoet"
        Grids         % Struct: the tuning grid of every catalogue model
        Selected      % Struct Recipe (number) and Estimator (name); [] before a selection
        Leaderboard   % The candidates ranked by RMSECV (table)
        NumCandidates % Recipes × models compared
    end

    properties (SetAccess = private)
        RecipeNames (1,:) string = strings(1, 0)   % Name of each recipe
        Highlighted (1,1) double = 0        % Marked row (0 = none)
        IsRunning (1,1) logical = false     % A cross-validation run is in progress
        RunSeconds (1,1) double = NaN       % Duration of the last run
    end

    properties (Constant)
        VanDerVoetAlpha = 0.05   % Significance level of the van der Voet rule
    end

    properties (SetAccess = private, Hidden)
        Axes = struct('Curves', [], 'Predicted', [])   % The two plots
        Views = struct('Predicted', [])                 % ScatterView of predicted vs reference
        Headers = struct('Curves', [])                  % TileHeader of the curves
        Graphics = struct()                             % Lines of the curves plot
    end

    properties (Hidden)
        ProgressFcn = []         % FCN(APP, K, COUNT) after each value of a run (tests)
    end

    properties (Access = private)
        CalInput
        OtherInput = []
        OtherRoles = strings(1, 0)
        YCal
        YOther = zeros(0, 1)
        IsCal (:,1) logical = false(0, 1)
        Cohort (:,1) string = strings(0, 1)
        SampleIDs (:,1) string = strings(0, 1)
        Keys = patworks.app.internal.SampleSelection()
        Bundled (1,1) logical = false
        StampCache (1,1) string = ""
        InputKind (1,1) string = "matrix"
        MetaArgs = {}
        AxisValues = []
        ResponseIndex (1,1) double = 1
        ResponseLabel (1,1) string = "y"
        ResponseUnits (1,1) string = ""
        DataName (1,1) string = ""
        VariableName (1,1) string = ""
        YName (1,1) string = ""
        Recipes = {}                 % Unfitted Pipelines, [] for none
        RecipesGiven (1,1) logical = false
        Splits
        SplitsGiven (1,1) logical = false
        DefaultDesign = []
        DataContext = struct('NumTrain', 0, 'NumVariables', 0)
        LegendsMeasured (1,1) logical = false   % measureLegends has run
        Points                   % containers.Map: point key -> Fitted, CalPredicted, RMSEC, CV
        Failures                 % containers.Map: point key -> error message
        SummaryCache             % containers.Map: candidate key -> chosen value and statistics
        CancelRequested (1,1) logical = false
        GridEstimator (1,1) string = ""   % The model whose grid the sidebar edits
        View = struct()
        UI = struct()
        TableCells = {}
    end

    methods
        function obj = Compare(data, y, options)
            arguments
                data = []
                y = []
                options.Recipes = []
                options.RecipeNames {mustBeText} = strings(1, 0)
                options.Estimators {mustBeText} = "PLS"
                options.Rule {mustBeTextScalar, mustBeMember(options.Rule, ["lowest", "vanDerVoet"])} = "lowest"
                options.Response {mustBeScalarOrEmpty} = 1
                options.Curation (1,1) {mustBeA(options.Curation, 'patworks.Curation')} = patworks.Curation()
                options.Splits {mustBeA(options.Splits, ["struct", "double"])} = []
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Test {mustBeNumeric, mustBeReal} = []
                options.TestY {mustBeNumeric, mustBeReal} = []
                options.VariableName {mustBeTextScalar} = ""
                options.YName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Compare"
                options.Restore {patworks.app.internal.AppWindow.mustBeRestore} = []
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            obj.VariableName = string(options.VariableName);
            if strlength(obj.VariableName) == 0 && nargin >= 1
                try
                    obj.VariableName = string(inputname(1));
                catch
                    % An expression: the default name is used.
                end
            end
            obj.YName = string(options.YName);
            if strlength(obj.YName) == 0 && nargin >= 2
                try
                    obj.YName = string(inputname(2));
                catch
                    % An expression: ycal.
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.Points = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.Failures = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.SummaryCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.readData(data, y, options);
            obj.readRecipes(options.Recipes, options.RecipeNames);
            obj.readSplits(options.Splits);
            candidate = obj.startState(options.Estimators, options.Rule);
            if ~obj.useRestore(options.Restore)
                obj.apply(candidate);
                obj.State = candidate;
            end
            obj.GridEstimator = obj.State.Estimators(1);

            obj.buildWindow(string(options.Title), PrimaryText="Use candidate", HelpTopic="APPS", ...
                Position=options.Position);
            try
                obj.buildControls();
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.showWindow(visible, started);
        end

        % ---- properties ----------------------------------------------------

        function value = get.Estimators(obj)
            value = obj.State.Estimators;
        end

        function value = get.Rule(obj)
            value = obj.State.Rule;
        end

        function value = get.Grids(obj)
            value = obj.State.Grids;
        end

        function value = get.Selected(obj)
            value = [];
            if obj.State.SelectedRecipe > 0
                value = struct('Recipe', obj.State.SelectedRecipe, 'Estimator', obj.State.SelectedModel);
            end
        end

        function value = get.Leaderboard(obj)
            value = obj.leaderboardFor(obj.State);
        end

        function value = get.NumCandidates(obj)
            value = numel(obj.Recipes) * numel(obj.State.Estimators);
        end

        % ---- decisions (undo) ---------------------------------------------

        function setEstimators(obj, names)
            %setEstimators - The models compared (catalogue names)
            %   setEstimators(APP, NAMES) compares every recipe with each
            %   model in NAMES (see catalogue), in the catalogue's order.
            %   Results of models left out are kept for when they come
            %   back. A selected candidate of a model left out is
            %   unselected.
            arguments
                obj (1,1) patworks.app.Compare
                names {mustBeText}
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Estimators = checkEstimators(names);
            if isequal(candidate.Estimators, obj.State.Estimators)
                return
            end
            action = "Models → " + strjoin(candidate.Estimators, ", ");
            if candidate.SelectedRecipe > 0 && ~ismember(candidate.SelectedModel, candidate.Estimators)
                [candidate.SelectedRecipe, candidate.SelectedModel] = deal(0, "");
                action = action + " (selection cleared)";
            end
            obj.transact(action, candidate);
        end

        function setGrid(obj, name, from, to, count)
            %setGrid - The tuning grid of one model, shared by every recipe
            %   setGrid(APP, NAME, FROM, TO) cross-validates the integers
            %   FROM:TO (component or neighbour counts) for model NAME. For a
            %   parameter on a log scale, setGrid(APP, NAME, FROM, TO, COUNT)
            %   takes COUNT values from 10^FROM to 10^TO. A selected
            %   candidate of that model whose new grid is not run yet is
            %   unselected.
            arguments
                obj (1,1) patworks.app.Compare
                name {mustBeTextScalar}
                from (1,1) double {mustBeReal, mustBeFinite}
                to (1,1) double {mustBeReal, mustBeFinite}
                count (1,1) double = NaN
            end
            obj.requireWindow();
            C = patworks.app.internal.EstimatorCatalogue;
            entry = C.lookup(name, "regression");
            tuning = entry.Tuning;
            if isnan(count)
                count = obj.State.Grids.(entry.Name).Count;
            end
            candidate = obj.State;
            candidate.Grids.(entry.Name) = C.checkGrid(tuning, from, to, count);
            if isequal(candidate.Grids, obj.State.Grids)
                return
            end
            action = entry.Name + " grid → " + C.gridText(candidate.Grids.(entry.Name));
            if candidate.SelectedModel == entry.Name && ...
                    obj.candidateSummary(candidate, candidate.SelectedRecipe, entry.Name).Status ~= "done"
                [candidate.SelectedRecipe, candidate.SelectedModel] = deal(0, "");
                action = action + " (selection cleared: run it)";
            end
            obj.GridEstimator = entry.Name;
            obj.transact(action, candidate);
        end

        function setRule(obj, rule)
            %setRule - How each candidate's tuning value is chosen
            %   setRule(APP, "lowest") takes the grid value with the lowest
            %   RMSECV; setRule(APP, "vanDerVoet") the fewest components
            %   whose CV errors are not significantly larger
            %   (patworks.metrics.randomizationTest, p >= 0.05) for models
            %   with component counts, the lowest RMSECV for the others.
            arguments
                obj (1,1) patworks.app.Compare
                rule {mustBeTextScalar, mustBeMember(rule, ["lowest", "vanDerVoet"])}
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Rule = string(rule);
            if candidate.Rule == obj.State.Rule
                return
            end
            obj.transact("Rule → " + ruleLabel(candidate.Rule), candidate);
        end

        function selectCandidate(obj, recipe, name)
            %selectCandidate - Select a candidate whose grid is cross-validated
            %   selectCandidate(APP, RECIPE, NAME) selects recipe RECIPE
            %   (its number or name) with model NAME. It must be run
            %   (patworks:app:NotRun). selectCandidate(APP, []) clears the
            %   selection.
            arguments
                obj (1,1) patworks.app.Compare
                recipe
                name = ""
            end
            obj.requireWindow();
            candidate = obj.State;
            if isempty(recipe)
                if candidate.SelectedRecipe == 0
                    return
                end
                [candidate.SelectedRecipe, candidate.SelectedModel] = deal(0, "");
                obj.transact("Selection cleared", candidate);
                return
            end
            index = obj.recipeIndex(recipe);
            entry = patworks.app.internal.EstimatorCatalogue.lookup(name, "regression");
            if ~ismember(entry.Name, candidate.Estimators)
                error('patworks:app:NotCompared', '%s is not one of the models compared (%s).', ...
                    entry.Name, strjoin(candidate.Estimators, ", "));
            end
            if obj.candidateSummary(candidate, index, entry.Name).Status ~= "done"
                error('patworks:app:NotRun', '%s · %s is not cross-validated: run it first (R).', ...
                    obj.RecipeNames(index), entry.Name);
            end
            if candidate.SelectedRecipe == index && candidate.SelectedModel == entry.Name
                return
            end
            [candidate.SelectedRecipe, candidate.SelectedModel] = deal(index, entry.Name);
            obj.transact("Selected " + obj.RecipeNames(index) + " · " + entry.Name, candidate);
        end

        function selectRow(obj, row)
            %selectRow - Select row K of the leaderboard (a click on the row)
            arguments
                obj (1,1) patworks.app.Compare
                row (1,1) double {mustBeInteger, mustBePositive}
            end
            obj.requireWindow();
            board = obj.leaderboardFor(obj.State);
            if row > height(board)
                error('patworks:app:CandidateIndex', 'The leaderboard has rows 1 to %d.', height(board));
            end
            obj.selectCandidate(board.RecipeIndex(row), board.Model(row));
        end

        % ---- runs and view ---------------------------------------------

        function runCrossValidation(obj)
            %runCrossValidation - Cross-validate every candidate value not yet computed
            %   runCrossValidation(APP) runs patworks.modelSelection.crossValidate
            %   of every candidate Pipeline (recipe + model) at each value of
            %   the model's grid, on the same splits, and fits it on all
            %   calibration rows (RMSEC). Values already computed are not run
            %   again. The status bar shows the progress; cancelRun (Esc, or
            %   the Cancel button) stops after the current value and keeps
            %   what was computed. A candidate that fails is marked "failed"
            %   and the run goes on with the next.
            arguments
                obj (1,1) patworks.app.Compare
            end
            obj.requireWindow();
            if obj.IsRunning
                return
            end
            state = obj.State;
            plan = obj.runPlan(state);
            if isempty(plan)
                obj.refreshView("Already cross-validated: every candidate is kept", 0, obj.SelectBudgetMs);
                return
            end
            obj.IsRunning = true;
            obj.CancelRequested = false;
            running = onCleanup(@() obj.endRun());
            obj.syncRunButton();
            stopwatch = tic;
            done = 0;
            failed = 0;
            total = numel(plan);
            for k = 1:total
                if obj.CancelRequested || obj.IsClosed
                    break
                end
                step = plan(k);
                if obj.candidateFailed(state, step.Recipe, step.Model)
                    done = done + 1;   % the candidate failed at an earlier value
                    continue
                end
                entry = patworks.app.internal.EstimatorCatalogue.lookup(step.Model, "regression");
                obj.setStatus(sprintf('Cross-validating %s · %s, %s = %s (%d of %d) …', ...
                    obj.RecipeNames(step.Recipe), step.Model, entry.Tuning.Name, shortNumber(step.Value), ...
                    k, total));
                drawnow limitrate;
                try
                    obj.computePoint(step.Recipe, step.Model, step.Value, true);
                catch problem
                    obj.Failures(obj.pointKey(step.Recipe, step.Model, step.Value)) = string(problem.message);
                    failed = failed + 1;
                end
                done = done + 1;
                if ~isempty(obj.ProgressFcn)
                    obj.ProgressFcn(obj, done, total);
                end
            end
            seconds = toc(stopwatch);
            cancelled = obj.CancelRequested && done < total;
            obj.RunSeconds = seconds;
            obj.IsRunning = false;
            clear running
            if obj.IsClosed
                return   % closed during the run: what was computed stays cached
            end
            obj.apply(obj.State);
            action = sprintf('Cross-validated %d candidate values in %.1f s', done, seconds);
            if failed > 0
                action = sprintf('%s; %d candidate(s) failed', action, failed);
            end
            if cancelled
                action = sprintf('Cancelled: %d of %d values cross-validated (%.1f s); run again for the rest', ...
                    done, total, seconds);
            end
            obj.refreshView(string(action), seconds, Inf);
        end

        function cancelRun(obj)
            %cancelRun - Stop a cross-validation run after the current value
            arguments
                obj (1,1) patworks.app.Compare
            end
            if obj.IsRunning
                obj.CancelRequested = true;
                obj.setStatus("Cancelling after the current value …");
            end
        end

        function highlightSample(obj, index)
            %highlightSample - Mark one sample in the predicted plot and name it
            %   highlightSample(APP, K) rings row K of the data (for a
            %   matrix the calibration rows, then the Test rows). K = 0
            %   clears the mark (Esc). Not a change: undo skips it.
            arguments
                obj (1,1) patworks.app.Compare
                index (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            obj.requireWindow();
            if index > numel(obj.IsCal)
                error('patworks:app:SampleIndex', 'Samples are rows 1 to %d.', numel(obj.IsCal));
            end
            obj.Highlighted = index;
            action = "Sample mark cleared";
            if index > 0
                action = obj.sampleText(index);
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function resetView(obj)
            %resetView - Show every point and curve again after zooming
            arguments
                obj (1,1) patworks.app.Compare
            end
            obj.requireWindow();
            if obj.hasWindow()
                obj.Views.Predicted.resetView();
                set(obj.Axes.Curves, 'XLimMode', 'auto', 'YLimMode', 'auto');
                obj.drawCurves(true);
            end
        end

        function value = commit(obj)
            %COMMIT - Hand back the selected candidate (Use candidate)
            %   VALUE = COMMIT(APP) returns result(APP) and fires Committed.
            %   A candidate must be selected (patworks:app:NoCandidate).
            %
            %   See also result
            obj.requireWindow();
            if obj.State.SelectedRecipe == 0
                error('patworks:app:NoCandidate', ...
                    'Select a candidate in the leaderboard first (nothing is chosen for you).');
            end
            value = commit@patworks.app.internal.AppWindow(obj);
        end

        % ---- result -----------------------------------------------------

        function value = result(obj)
            %RESULT - The selected candidate, its fit and CV, and the leaderboard
            %   R = RESULT(APP) returns a struct with
            %       Recipe      - the selected recipe: an unfitted
            %                     patworks.Pipeline, or [] for none
            %       RecipeName  - its name
            %       Model       - the unfitted patworks.Pipeline: the recipe
            %                     steps and the model at the chosen value
            %                     (as result(...).Model of patworks.app.Model)
            %       Fitted      - fit(Model, CAL, Y)
            %       CV          - crossValidate(Model, CAL, Y, Splits=...)
            %       Curve       - the selected candidate's CV curve: tuning
            %                     value, RMSECV, RMSEC and FoldRMSE
            %       TestPredicted - predict(Fitted, TEST) of the rows that
            %                     are not calibration ([] when there are none)
            %       Leaderboard - every candidate ranked: Rank, Recipe,
            %                     Model, Tuning, Value (chosen by Rule),
            %                     NumComponents (NaN for other parameters),
            %                     RMSECV, RMSEC, R2CV, BiasCV,
            %                     ReferenceSD and RPDCV (SD/RMSE) (of the
            %                     CV predictions at Value), Rule (the rule
            %                     used), Status ("done", "failed" or "not
            %                     run") and RecipeIndex
            %       Response    - the column of Y modelled (1 for a vector Y)
            %       Splits      - the CV splits over the calibration rows
            %       CVOptions   - the crossValidate options of every CV run:
            %                     Scoring "rmse", NJobs 1, Seed 2300
            %       Restore     - reopens the window as it is (Restore=)
            %   Before a selection Recipe, Model, Fitted, CV, Curve and
            %   TestPredicted are []. All but Restore are identical
            %   (isequal) to recipe, recipeName, model, fitted, cv, curve,
            %   testPredicted, leaderboard, response, splits and cvOptions
            %   of generateCode(APP).
            %
            %   See also generateCode, commit
            arguments
                obj (1,1) patworks.app.Compare
            end
            state = obj.State;
            value = struct('Recipe', [], 'RecipeName', "", 'Model', [], 'Fitted', [], 'CV', [], ...
                'Curve', [], 'TestPredicted', []);
            if state.SelectedRecipe > 0
                r = state.SelectedRecipe;
                name = state.SelectedModel;
                summary = obj.candidateSummary(state, r, name);
                point = obj.pointAt(r, name, summary.Value);
                value.Recipe = obj.Recipes{r};
                value.RecipeName = obj.RecipeNames(r);
                value.Model = obj.makeModel(r, name, summary.Value);
                value.Fitted = point.Fitted;
                value.CV = point.CV;
                value.Curve = summary.Curve;
                if ~isempty(obj.OtherInput)
                    value.TestPredicted = obj.predictRows(point.Fitted, obj.OtherInput);
                end
            end
            value.Leaderboard = obj.leaderboardFor(state);
            value.Response = obj.ResponseIndex;
            value.Splits = obj.Splits;
            value.CVOptions = struct('Scoring', "rmse", 'NJobs', 1, 'Seed', 2300);
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The comparison and the selected candidate as a script
            %   CODE = generateCode(APP) uses only public API. It reads the
            %   data you passed (see VariableName), recipes (the Recipes you
            %   passed, a cell array; the default recipes are written out)
            %   and splits (the Splits you passed; otherwise made with
            %   makeSplits). It cross-validates every candidate that was run
            %   (complete or failed) and defines leaderboard and curves
            %   (one CV curve per candidate), and with a selection recipe,
            %   recipeName, model, fitted, cv, curve and testPredicted,
            %   identical to result(APP).
            %
            %   See also result
            arguments
                obj (1,1) patworks.app.Compare
            end
            C = patworks.app.internal.EstimatorCatalogue;
            state = obj.State;
            [calName, testName, lines] = obj.codeInputs();
            meta = "";
            if obj.InputKind == "matrix+axis"
                meta = ", Metadata=context";
            end

            % The recipes, the models and their grids.
            if obj.RecipesGiven
                lines(end+1) = "% recipes: the cell array of unfitted recipes passed as Recipes=";
            else
                [~, recipeCode] = patworks.app.Compare.defaultRecipes();
                body = "    " + recipeCode;
                body(1:end-1) = body(1:end-1) + ", ...";
                lines = [lines, "recipes = { ...", body(1:end-1), body(end) + "};"];
            end
            lines = [lines, "recipeNames = " + stringRow(obj.RecipeNames) + ";", ...
                "recipeSteps = cell(1, numel(recipes));", ...
                "for r = 1:numel(recipes)", ...
                "    if ~isempty(recipes{r})", ...
                "        recipeSteps{r} = recipes{r}.Steps;", ...
                "    end", ...
                "end"];
            names = state.Estimators;
            constructors = strings(1, numel(names));
            [grids, tuningNames, rules] = deal(strings(1, numel(names)));
            for e = 1:numel(names)
                entry = C.lookup(names(e), "regression");
                constructors(e) = "@(value) " + C.constructorText(entry, "value", C.defaults(entry));
                grids(e) = C.gridText(state.Grids.(names(e)));
                tuningNames(e) = entry.Tuning.Name;
                rules(e) = ruleFor(entry, state.Rule);
            end
            if isscalar(names)
                lines(end+1) = "makeEstimator = {" + constructors + "};";
            else
                body = "    " + constructors;
                body(1:end-1) = body(1:end-1) + ", ...";
                lines = [lines, "makeEstimator = { ...", body(1:end-1), body(end) + "};"];
            end
            lines = [lines, ...
                "estimators = " + stringRow(names) + ";", ...
                "tuningNames = " + stringRow(tuningNames) + ";", ...
                "grids = {" + strjoin(grids, ", ") + "};", ...
                "rules = " + stringRow(rules) + ";   % how each model's value is chosen", ...
                "makeModel = @(r, e, value) patworks.Pipeline([recipeSteps{r}, {makeEstimator{e}(value)}]);"];

            % The leaderboard: every candidate, the ones run cross-validated.
            [ranAll, ran] = obj.ranCandidates(state);
            groups = "";
            if ~isempty(obj.replicateIDs())
                groups = ", Groups=" + calName + ".SampleID";
            end
            cvCall = "patworks.modelSelection.crossValidate(%s, " + calName + ", y, Splits=splits, " + ...
                "Scoring=""rmse"", NJobs=1" + meta + ");";
            lines = [lines, "", ...
                "% Every candidate (recipe × model) on the same splits; the recipe is refitted in every fold", ...
                "[e0, r0] = ndgrid(1:numel(estimators), 1:numel(recipes));", ...
                "r0 = r0(:);", ...
                "e0 = e0(:);", ...
                "count = numel(r0);", ...
                "leaderboard = table(nan(count, 1), reshape(recipeNames(r0), [], 1), reshape(estimators(e0), [], 1), ...", ...
                "    reshape(tuningNames(e0), [], 1), nan(count, 1), nan(count, 1), nan(count, 1), nan(count, 1), ...", ...
                "    nan(count, 1), nan(count, 1), nan(count, 1), nan(count, 1), reshape(rules(e0), [], 1), ...", ...
                "    repmat(""not run"", count, 1), r0, ...", ...
                "    VariableNames=[""Rank"" ""Recipe"" ""Model"" ""Tuning"" ""Value"" ""NumComponents"" ""RMSECV"" ...", ...
                "    ""RMSEC"" ""R2CV"" ""BiasCV"" ""ReferenceSD"" ""RPDCV"" ""Rule"" ""Status"" ""RecipeIndex""]);", ...
                "notes = repmat({''}, 1, width(leaderboard));", ...
                "notes{string(leaderboard.Properties.VariableNames) == ""RPDCV""} = '" + rpdNote() + "';", ...
                "leaderboard.Properties.VariableDescriptions = notes;", ...
                "curves = cell(count, 1);", ...
                "folds = numel(splits);"];
            if ranAll
                lines(end+1) = "for c = 1:count   % every candidate was run";
            else
                lines(end+1) = "for c = " + indexRow(ran) + "   % the candidates run";
            end
            lines = [lines, ...
                "    [r, e] = deal(r0(c), e0(c));", ...
                "    grid = grids{e};", ...
                "    n = numel(grid);", ...
                "    curve = table(grid(:), nan(n, 1), nan(n, 1), nan(n, folds), ...", ...
                "        VariableNames=[tuningNames(e) ""RMSECV"" ""RMSEC"" ""FoldRMSE""]);", ...
                "    oof = cell(n, 1);", ...
                "    pooled = cell(n, 1);", ...
                "    try", ...
                "        for k = 1:n", ...
                "            candidate = makeModel(r, e, grid(k));", ...
                "            calFit = fit(candidate, " + calName + ", y" + meta + ");", ...
                "            curve.RMSEC(k) = patworks.metrics.rmse(y, predict(calFit, " + calName + meta + "));", ...
                "            cvk = " + sprintf(cvCall, "candidate"), ...
                "            curve.RMSECV(k) = cvk.Score;", ...
                "            curve.FoldRMSE(k, :) = cvk.FoldScores.';", ...
                "            oof{k} = cvk.OutOfFoldPredictions;", ...
                "            pooled{k} = {cvk.PooledTruth, cvk.PooledPredictions};", ...
                "        end", ...
                "    catch", ...
                "        leaderboard.Status(c) = ""failed"";", ...
                "        continue", ...
                "    end", ...
                "    % The value: the lowest RMSECV, or van der Voet's (fewest components not significantly worse)", ...
                "    [~, best] = min(curve.RMSECV);", ...
                "    chosen = best;", ...
                "    if rules(e) == ""vanDerVoet"" && isempty(oof{best})", ...
                "        leaderboard.Rule(c) = ""lowest"";   % the test needs every row predicted once", ...
                "    elseif rules(e) == ""vanDerVoet""", ...
                "        for k = 1:best - 1", ...
                "            voet = patworks.metrics.randomizationTest(y, oof{k}, oof{best}" + groups + ", Tail=""left"");", ...
                "            if voet.PValue >= " + obj.VanDerVoetAlpha, ...
                "                chosen = k;", ...
                "                break", ...
                "            end", ...
                "        end", ...
                "    end", ...
                "    leaderboard.Value(c) = grid(chosen);", ...
                "    if tuningNames(e) == ""NumComponents""", ...
                "        leaderboard.NumComponents(c) = grid(chosen);", ...
                "    end", ...
                "    leaderboard.RMSECV(c) = curve.RMSECV(chosen);", ...
                "    leaderboard.RMSEC(c) = curve.RMSEC(chosen);", ...
                "    p = oof{chosen};", ...
                "    if ~isempty(p)", ...
                "        known = ~isnan(p);", ...
                "        leaderboard.R2CV(c) = patworks.metrics.r2(y(known), p(known));", ...
                "        leaderboard.BiasCV(c) = mean(p(known) - y(known));", ...
                "    end", ...
                "    % RPDCV = SD of the references / RMSECV on this candidate's own CV pairs", ...
                "    agreement = patworks.metrics.regressionStatistics(pooled{chosen}{:});", ...
                "    leaderboard.ReferenceSD(c) = agreement.Summary.ReferenceSD;", ...
                "    leaderboard.RPDCV(c) = agreement.Summary.RPD;", ...
                "    leaderboard.Status(c) = ""done"";", ...
                "    curves{c} = curve;", ...
                "end", ...
                "% Ranked by RMSECV at the chosen value (ties in candidate order)", ...
                "done = find(leaderboard.Status == ""done"");", ...
                "[~, byScore] = sort(leaderboard.RMSECV(done));", ...
                "order = [done(byScore); find(leaderboard.Status ~= ""done"")];", ...
                "leaderboard = leaderboard(order, :);", ...
                "leaderboard.Rank(1:numel(done)) = (1:numel(done)).';"];

            if state.SelectedRecipe > 0
                r = state.SelectedRecipe;
                name = state.SelectedModel;
                e = find(names == name, 1);
                summary = obj.candidateSummary(state, r, name);
                c = (r - 1) * numel(names) + e;
                lines = [lines, "", ...
                    "% The selected candidate: " + obj.RecipeNames(r) + " · " + name + ", " + ...
                        summary.TuningName + " = " + shortNumber(summary.Value) + " (" + ruleLabel(summary.Rule) + ")", ...
                    "recipe = recipes{" + r + "};", ...
                    "recipeName = recipeNames(" + r + ");", ...
                    "model = makeModel(" + r + ", " + e + ", grids{" + e + "}(" + summary.Index + "));", ...
                    "fitted = fit(model, " + calName + ", y" + meta + ");", ...
                    "cv = " + sprintf(cvCall, "model"), ...
                    "curve = curves{" + c + "};"];
                if strlength(testName) > 0
                    lines(end+1) = "testPredicted = predict(fitted, " + testName + meta + ");";
                end
            end
            lines = [lines, "", ...
                "% Handed back with the candidate: the response, and the CV options above (Seed: the default)", ...
                "response = " + obj.ResponseIndex + ";", ...
                "cvOptions = struct('Scoring', ""rmse"", 'NJobs', 1, 'Seed', 2300);"];
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the candidate you hand back
            %   R = patworks.app.Compare.pick(D, ...) opens the window like
            %   patworks.app.Compare(D, ...) and waits. R is result(APP)
            %   when you press "Use candidate" and [] when you close the
            %   window.
            %
            %   See also result, commit
            name = "";
            try
                name = string(inputname(1));
            catch
                % An expression, or no input.
            end
            second = "";
            try
                second = string(inputname(2));
            catch
                % An expression, or fewer inputs.
            end
            args = patworks.app.internal.AppWindow.pickArguments(varargin, name, "YName", second);
            app = patworks.app.Compare(args{:});
            value = app.waitForResult();
        end

        function models = catalogue()
            %CATALOGUE - Table of the models the window can compare
            %   T = patworks.app.Compare.catalogue() is
            %   patworks.app.Model.catalogue(): Name, Class, Description,
            %   Tuning and Settings (the window uses their defaults).
            models = patworks.app.Model.catalogue();
        end

        function [recipes, code, names] = defaultRecipes()
            %defaultRecipes - The recipes compared when none are given
            %   [RECIPES, CODE, NAMES] = patworks.app.Compare.defaultRecipes()
            %   returns a cell row: none ([]), SNV, MSC, a Savitzky-Golay
            %   first derivative (Window 15, PolyOrder 2) and SNV followed by
            %   that derivative; CODE is the MATLAB text of each and NAMES
            %   their names.
            code = ["[]", ...
                "patworks.Pipeline({patworks.preprocessing.SNV()})", ...
                "patworks.Pipeline({patworks.preprocessing.MSC()})", ...
                "patworks.Pipeline({patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)})", ...
                "patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)})"];
            names = ["None", "SNV", "MSC", "SG 1st deriv.", "SNV + SG 1st deriv."];
            derivative = patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1);
            recipes = {[], patworks.Pipeline({patworks.preprocessing.SNV()}), ...
                patworks.Pipeline({patworks.preprocessing.MSC()}), patworks.Pipeline({derivative}), ...
                patworks.Pipeline({patworks.preprocessing.SNV(), derivative})};
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Check the selection; compute the leaderboard and what draw shows.
            if obj.IsRunning
                error('patworks:app:Running', 'Wait for the cross-validation run, or cancel it.');
            end
            C = patworks.app.internal.EstimatorCatalogue;
            for name = candidate.Estimators
                C.lookup(name, "regression");
            end
            view = struct('Board', obj.leaderboardFor(candidate), 'Selected', false, 'Summary', [], ...
                'Point', [], 'Reference', [], 'Predicted', [], 'CalSource', "CV", 'Statistics', table());
            if candidate.SelectedRecipe > 0
                r = candidate.SelectedRecipe;
                name = candidate.SelectedModel;
                if r > numel(obj.Recipes) || ~ismember(name, candidate.Estimators)
                    error('patworks:app:NotCompared', 'The selected candidate is not compared.');
                end
                summary = obj.candidateSummary(candidate, r, name);
                if summary.Status ~= "done"
                    error('patworks:app:NotRun', '%s · %s is not cross-validated: run it first (R).', ...
                        obj.RecipeNames(r), name);
                end
                point = obj.pointAt(r, name, summary.Value);
                view.Selected = true;
                view.Summary = summary;
                view.Point = point;
                calPredicted = point.CalPredicted;
                view.CalSource = "fit";
                if ~isempty(point.CV.OutOfFoldPredictions)
                    calPredicted = point.CV.OutOfFoldPredictions;
                    view.CalSource = "CV";
                end
                count = numel(obj.IsCal);
                view.Reference = zeros(count, 1);
                view.Reference(obj.IsCal) = obj.YCal;
                view.Reference(~obj.IsCal) = obj.YOther;
                view.Predicted = zeros(count, 1);
                view.Predicted(obj.IsCal) = calPredicted;
                if ~isempty(obj.OtherInput)
                    view.Predicted(~obj.IsCal) = obj.predictRows(point.Fitted, obj.OtherInput);
                end
                view.Statistics = obj.statistics(view);
            end
            obj.View = view;
        end

        function fields = restoreFields(obj)
            % The view settings and every fit and CV run so far: reopened
            % with the same inputs, nothing is computed again.
            fields = struct('Highlighted', obj.Highlighted, 'GridEstimator', obj.GridEstimator, ...
                'PointKeys', {keys(obj.Points)}, 'Points', {values(obj.Points)}, ...
                'FailureKeys', {keys(obj.Failures)}, 'Failures', {values(obj.Failures)}, ...
                'SummaryKeys', {keys(obj.SummaryCache)}, 'Summaries', {values(obj.SummaryCache)});
        end

        function state = restoreState(obj, restore, sameInput)
            % The marked row (a row of those inputs) and the runs of
            % RESTORE only when the inputs have the stamp they had.
            fields = restore.Fields;
            if sameInput && isfield(fields, 'Highlighted') && isnumeric(fields.Highlighted) && ...
                    isscalar(fields.Highlighted) && fields.Highlighted <= numel(obj.IsCal)
                obj.Highlighted = fields.Highlighted;
            end
            if sameInput
                refill(obj.Points, fields, 'PointKeys', 'Points');
                refill(obj.Failures, fields, 'FailureKeys', 'Failures');
                refill(obj.SummaryCache, fields, 'SummaryKeys', 'Summaries');
                % Summaries saved before RPDCV was added are made again from the runs.
                for key = string(keys(obj.SummaryCache))
                    if ~isfield(obj.SummaryCache(char(key)), 'RPDCV')
                        remove(obj.SummaryCache, char(key));
                    end
                end
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            state.Estimators = checkEstimators(state.Estimators);
        end

        function stamp = inputStamp(obj)
            % Data, references, recipes and CV design: what every cached result depends on.
            if obj.StampCache == ""
                obj.StampCache = patworks.app.internal.AppWindow.fingerprint(obj.CalInput, obj.YCal, ...
                    obj.OtherInput, obj.YOther, obj.Recipes, obj.Splits, obj.MetaArgs, obj.ResponseIndex);
            end
            stamp = obj.StampCache;
        end

        function draw(obj)
            obj.syncControls();
            obj.phase("controls");
            obj.syncTable();
            obj.phase("leaderboard");
            obj.drawCurves(false);
            obj.phase("CV curves");
            obj.drawPredictions();
            obj.phase("predicted vs reference");
            obj.measureLegends();
        end

        function measureLegends(obj)
            % Both legends first appear in an open window, after a run,
            % where MATLAB can keep a size taken before their texts were
            % laid out (stretched rows, a box narrower than its text). A
            % passing change of the font size after the first frame makes
            % it measure them again; repeated while the predictions legend
            % (three short rows) is taller than wide. Once per window.
            shown = obj.Axes.Predicted.Legend;
            if obj.LegendsMeasured || isempty(shown) || shown.Visible == "off"
                return
            end
            obj.LegendsMeasured = true;
            both = [shown, obj.Axes.Curves.Legend];
            sizes = [both.FontSize];
            holder = getpixelposition(obj.Layout.Stack.Parent);
            drawnow;
            for pass = 1:5
                for change = [0.5 0]
                    if ~all(isvalid(both))
                        return   % closed while drawing
                    end
                    for k = 1:numel(both)
                        both(k).FontSize = sizes(k) + change;
                    end
                    drawnow;
                end
                if ~isvalid(shown)
                    return
                end
                box = shown.Position(3:4) .* holder(3:4);   % normalized to the panel
                if box(2) < box(1)
                    break
                end
                pause(0.1);
            end
            obj.phase(sprintf("legend sizes (pass %d, %.0f x %.0f px)", pass, box));
        end

        function text = describeResult(obj, value)
            text = "the candidate";
            if ~isempty(value.Model)
                summary = obj.View.Summary;
                text = value.RecipeName + " · " + obj.State.SelectedModel + " with " + summary.TuningName + ...
                    " = " + shortNumber(summary.Value);
            end
        end

        function navigate(obj, offset)
            % ↑ ↓: the previous or next run row of the leaderboard.
            board = obj.View.Board;
            done = find(board.Status == "done");
            if isempty(done)
                return
            end
            current = obj.selectedRow(board);
            if current == 0
                target = done(1);
            else
                position = find(done == current, 1) + offset;
                target = done(min(numel(done), max(1, position)));
            end
            if target ~= current
                obj.selectRow(target);
            end
        end

        function tf = hasRuns(~)
            tf = true;
        end

        function stopRun(obj)
            obj.cancelRun();
        end

        function handled = onKey(obj, event)
            % R runs; Esc stops a run, else clears the mark.
            handled = false;
            switch lower(string(event.Key))
                case "escape"
                    if obj.IsRunning
                        handled = true;
                        obj.cancelRun();
                    else
                        handled = obj.Highlighted > 0;
                        if handled
                            obj.highlightSample(0);
                        end
                    end
                case "r"
                    handled = isempty(event.Modifier);
                    if handled
                        obj.runCrossValidation();
                    end
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓", "Select the previous or next candidate of the leaderboard"; ...
                "R", "Run cross-validation of every candidate"; ...
                "Ctrl+C", "Copy the comparison as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Stop a run; hide this help, clear the named sample"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click a row", "Select that candidate (it must be run)"; ...
                "Click a point", "Name the sample and ring it (Esc or a click on empty space clears)"; ...
                "Drag", "Pan a plot"; ...
                "Scroll, pinch", "Zoom"; ...
                "Double-click", "Show every point again (or Reset view)"];
        end
    end

    methods (Access = private)
        % ---- inputs -------------------------------------------------------

        function readData(obj, data, y, options)
            W = patworks.app.internal.WindowInput;
            [data, obj.Bundled] = W.orBundled(data, "beer");
            if isa(data, 'patworks.SpectralData')
                obj.readSpectralData(data, y, options);
            else
                obj.readMatrix(data, y, options);
            end
            obj.Keys = patworks.app.internal.SampleSelection(obj.SampleIDs);
            if isa(data, 'patworks.SpectralData') && ~isequal(options.Curation, patworks.Curation())
                obj.Keys = patworks.app.internal.SampleSelection.fromCuration(obj.SampleIDs, options.Curation);
            end
            if any(~isfinite(obj.YCal))
                error('patworks:app:ResponseValues', 'Every calibration row needs a finite reference value.');
            end
            if numel(obj.YCal) < 3
                error('patworks:app:TooFewSamples', 'The window needs at least three calibration rows.');
            end
        end

        function readSpectralData(obj, data, y, options)
            if ~isempty(y)
                error('patworks:app:YWithData', ...
                    'A SpectralData carries its responses; choose one with Response=.');
            end
            if ~isempty(options.Axis) || ~isempty(options.Test) || ~isempty(options.TestY)
                error('patworks:app:OptionWithData', ...
                    'A SpectralData carries its axis and test rows (Role); pass Axis, Test and TestY only with a matrix.');
            end
            if data.NumResponses == 0
                error('patworks:app:NoResponse', 'The data has no response (Y) to model.');
            end
            response = options.Response;
            if isstring(response) || ischar(response)
                index = find(data.ResponseNames == string(response), 1);
                if isempty(index)
                    error('patworks:app:Response', 'No response named "%s" (the data has %s).', ...
                        string(response), strjoin(data.ResponseNames, ", "));
                end
                response = index;
            end
            if ~(isnumeric(response) && isscalar(response) && response == fix(response) && ...
                    response >= 1 && response <= data.NumResponses)
                error('patworks:app:Response', 'Response must be a number from 1 to %d or a response name.', ...
                    data.NumResponses);
            end
            obj.ResponseIndex = double(response);
            obj.ResponseLabel = data.responseLabel(obj.ResponseIndex);
            obj.ResponseUnits = data.ResponseUnits(obj.ResponseIndex);
            obj.DataName = data.Name;
            obj.InputKind = "data";
            W = patworks.app.internal.WindowInput;
            [isCal, roles, obj.Cohort] = W.roles(data, "the candidates are fitted on those rows");
            obj.IsCal = isCal;
            obj.SampleIDs = W.sampleIDs(data);
            [obj.CalInput, obj.OtherInput, obj.OtherRoles] = W.split(data, isCal, roles);
            Y = data.Y(:, obj.ResponseIndex);
            if any(~isCal)
                obj.YOther = Y(~isCal);
            end
            obj.YCal = obj.CalInput.Y(:, obj.ResponseIndex);
            obj.AxisValues = data.Axis;
            obj.DataContext.NumVariables = data.NumVariables;
        end

        function readMatrix(obj, X, y, options)
            if ~(isnumeric(X) && ismatrix(X) && isreal(X))
                error('patworks:app:DataType', 'Pass a patworks.SpectralData or a numeric matrix X.');
            end
            [count, width] = size(X);
            if isempty(y) || ~(isnumeric(y) && isreal(y) && isvector(y) && numel(y) == count)
                error('patworks:app:TargetSize', 'Y must hold one reference value per row of X (%d).', count);
            end
            if ~(isnumeric(options.Response) && isequal(options.Response, 1))
                error('patworks:app:OptionWithData', 'Response= is for a SpectralData; pass Y with a matrix.');
            end
            obj.CalInput = X;
            obj.YCal = y(:);
            obj.IsCal = true(count, 1);
            obj.Cohort = repmat("Calibration", count, 1);
            obj.SampleIDs = "Sample " + string((1:count).');
            obj.AxisValues = 1:width;
            obj.DataContext.NumVariables = width;
            if ~isempty(options.TestY) && isempty(options.Test)
                error('patworks:app:TestSize', 'TestY needs Test, the test spectra it belongs to.');
            end
            if ~isempty(options.Test)
                test = options.Test;
                if ~ismatrix(test) || size(test, 2) ~= width
                    error('patworks:app:TestSize', 'Test must have one column per variable of X (%d).', width);
                end
                tests = size(test, 1);
                testY = nan(tests, 1);
                if ~isempty(options.TestY)
                    if ~isvector(options.TestY) || numel(options.TestY) ~= tests
                        error('patworks:app:TestSize', 'TestY must hold one value per test spectrum.');
                    end
                    testY = double(options.TestY(:));
                end
                obj.OtherInput = test;
                obj.YOther = testY;
                obj.IsCal = [obj.IsCal; false(tests, 1)];
                obj.Cohort = [obj.Cohort; repmat("Test", tests, 1)];
                obj.SampleIDs = [obj.SampleIDs; "Test " + string((1:tests).')];
            end
            if ~isempty(options.Axis)
                if ~isvector(options.Axis) || numel(options.Axis) ~= width
                    error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                end
                obj.AxisValues = reshape(double(options.Axis), 1, []);
                obj.InputKind = "matrix+axis";
                obj.MetaArgs = {'Metadata', struct('XAxis', obj.AxisValues)};
            end
        end

        function readRecipes(obj, recipes, names)
            % The recipes compared: a cell row of unfitted Pipelines ([] for none).
            if isnumeric(recipes) && isempty(recipes)
                [recipes, ~, defaults] = patworks.app.Compare.defaultRecipes();
            else
                obj.RecipesGiven = true;
                if isa(recipes, 'patworks.Pipeline')
                    recipes = num2cell(recipes);
                end
                if ~iscell(recipes) || isempty(recipes)
                    error('patworks:app:Recipes', ...
                        'Recipes must be a cell array of unfitted patworks.Pipeline objects ([] for none).');
                end
                recipes = reshape(recipes, 1, []);
                defaults = strings(1, numel(recipes));
                for k = 1:numel(recipes)
                    patworks.app.internal.checkRecipe(recipes{k});
                    if isempty(recipes{k})
                        recipes{k} = [];
                        defaults(k) = "None";
                    else
                        steps = cellfun(@(s) string(regexprep(class(s), '^.*\.', '')), recipes{k}.Steps);
                        defaults(k) = strjoin(steps, " + ");
                    end
                end
                defaults = uniqueNames(defaults);
            end
            names = reshape(string(names), 1, []);
            if isempty(names)
                names = defaults;
            elseif numel(names) ~= numel(recipes) || numel(unique(names)) < numel(names) || ...
                    any(strlength(names) == 0)
                error('patworks:app:RecipeNames', 'RecipeNames must give %d different names, one per recipe.', ...
                    numel(recipes));
            end
            obj.Recipes = recipes;
            obj.RecipeNames = names;
            % The default grids are capped by the fewest variables a recipe
            % leaves (fitted once on the calibration rows to count them).
            widths = arrayfun(@(k) obj.recipeWidth(k), 1:numel(recipes));
            obj.DataContext.ModelVariables = min(widths);
        end

        function width = recipeWidth(obj, k)
            width = obj.DataContext.NumVariables;
            if isempty(obj.Recipes{k})
                return
            end
            try
                fitted = fit(obj.Recipes{k}, obj.CalInput, obj.YCal, obj.MetaArgs{:});
                out = transform(fitted, obj.CalInput, obj.MetaArgs{:});
                if isa(out, 'patworks.SpectralData')
                    width = out.NumVariables;
                else
                    width = size(out, 2);
                end
            catch
                % The run reports the problem with the recipe (a failed candidate).
            end
        end

        function readSplits(obj, splits)
            count = numel(obj.YCal);
            if isempty(splits)
                ids = [];
                if obj.InputKind == "data"
                    ids = obj.CalInput.SampleID;
                end
                obj.DefaultDesign = patworks.app.internal.defaultSplits(count, SampleIDs=ids);
                splits = obj.DefaultDesign.Splits;
            else
                if ~isstruct(splits) || ~all(isfield(splits, {'TrainIndices', 'TestIndices'}))
                    error('patworks:app:Splits', ...
                        'Splits must be a struct array with TrainIndices and TestIndices (makeSplits).');
                end
                for k = 1:numel(splits)
                    rows = [splits(k).TrainIndices(:); splits(k).TestIndices(:)];
                    if isempty(splits(k).TrainIndices) || ~isnumeric(rows) || ...
                            any(rows ~= fix(rows) | rows < 1 | rows > count)
                        error('patworks:app:Splits', 'Split %d must index the %d calibration rows.', k, count);
                    end
                end
                obj.SplitsGiven = true;
            end
            obj.Splits = splits;
            obj.DataContext.NumTrain = min(arrayfun(@(s) numel(s.TrainIndices), splits));
        end

        function state = startState(obj, estimators, rule)
            % Every catalogue model with its default grid; none selected.
            C = patworks.app.internal.EstimatorCatalogue;
            grids = struct();
            for entry = reshape(C.entries("regression"), 1, [])
                grids.(entry.Name) = entry.Tuning.Grid(obj.DataContext);
            end
            state = struct('Estimators', checkEstimators(estimators), 'Grids', grids, ...
                'Rule', string(rule), 'SelectedRecipe', 0, 'SelectedModel', "");
        end

        function index = recipeIndex(obj, recipe)
            % A recipe by number or name (patworks:app:UnknownRecipe).
            if (isstring(recipe) || ischar(recipe)) && isscalar(string(recipe))
                index = find(obj.RecipeNames == string(recipe), 1);
            elseif isnumeric(recipe) && isscalar(recipe) && recipe == fix(recipe) && ...
                    recipe >= 1 && recipe <= numel(obj.Recipes)
                index = double(recipe);
            else
                index = [];
            end
            if isempty(index)
                error('patworks:app:UnknownRecipe', 'Choose a recipe by number (1 to %d) or name (%s).', ...
                    numel(obj.Recipes), strjoin(obj.RecipeNames, ", "));
            end
        end

        % ---- computation (public API only) ------------------------------

        function model = makeModel(obj, r, name, value)
            % The Pipeline makeModel(r, e, value) of the generated code builds.
            C = patworks.app.internal.EstimatorCatalogue;
            entry = C.lookup(name, "regression");
            estimator = C.build(entry, value, C.defaults(entry));
            steps = {};
            if ~isempty(obj.Recipes{r})
                steps = obj.Recipes{r}.Steps;
            end
            model = patworks.Pipeline([steps, {estimator}]);
        end

        function key = pointKey(~, r, name, value)
            key = char(sprintf('%d|%s|%.17g', r, name, value));
        end

        function values = predictRows(obj, fitted, rows)
            if isempty(obj.MetaArgs)
                values = predict(fitted, rows);
            else
                values = predict(fitted, rows, Metadata=obj.MetaArgs{2});
            end
        end

        function point = pointAt(obj, r, name, value)
            point = obj.Points(obj.pointKey(r, name, value));
        end

        function point = computePoint(obj, r, name, value, withCV)
            % The fit on all calibration rows (RMSEC) and the CV, in the
            % order of the generated code; each is computed once.
            key = obj.pointKey(r, name, value);
            if isKey(obj.Points, key)
                point = obj.Points(key);
            else
                model = obj.makeModel(r, name, value);
                fitted = fit(model, obj.CalInput, obj.YCal, obj.MetaArgs{:});
                calPredicted = obj.predictRows(fitted, obj.CalInput);
                point = struct('Fitted', fitted, 'CalPredicted', calPredicted, ...
                    'RMSEC', patworks.metrics.rmse(obj.YCal, calPredicted), 'CV', []);
            end
            if withCV && isempty(point.CV)
                model = obj.makeModel(r, name, value);
                point.CV = patworks.modelSelection.crossValidate(model, obj.CalInput, obj.YCal, ...
                    obj.MetaArgs{:}, Splits=obj.Splits, Scoring="rmse", NJobs=1);
            end
            obj.Points(key) = point;
        end

        function plan = runPlan(obj, state)
            % Every candidate value without a CV, candidate by candidate
            % (recipe-major, models in order), skipping failed candidates.
            plan = struct('Recipe', {}, 'Model', {}, 'Value', {});
            C = patworks.app.internal.EstimatorCatalogue;
            for r = 1:numel(obj.Recipes)
                for name = state.Estimators
                    if obj.candidateFailed(state, r, name)
                        continue
                    end
                    for value = C.gridValues(state.Grids.(name))
                        key = obj.pointKey(r, name, value);
                        if ~(isKey(obj.Points, key) && ~isempty(obj.Points(key).CV))
                            plan(end+1) = struct('Recipe', r, 'Model', name, 'Value', value); %#ok<AGROW>
                        end
                    end
                end
            end
        end

        function [message, failed] = failureOf(obj, state, r, name)
            % The first failure of a candidate's grid ("" when none).
            message = "";
            failed = false;
            values = patworks.app.internal.EstimatorCatalogue.gridValues(state.Grids.(name));
            for value = values
                key = obj.pointKey(r, name, value);
                if isKey(obj.Failures, key)
                    message = obj.Failures(key);
                    failed = true;
                    return
                end
            end
        end

        function tf = candidateFailed(obj, state, r, name)
            [~, tf] = obj.failureOf(state, r, name);
        end

        function summary = candidateSummary(obj, state, r, name)
            % Status of a candidate, and once every grid value is
            % cross-validated its curve, chosen value and statistics.
            C = patworks.app.internal.EstimatorCatalogue;
            entry = C.lookup(name, "regression");
            grid = C.gridValues(state.Grids.(name));
            rule = ruleFor(entry, state.Rule);
            summary = struct('Status', "not run", 'Computed', 0, 'Total', numel(grid), 'Message', "", ...
                'Curve', [], 'TuningName', entry.Tuning.Name, 'Rule', rule, 'Index', NaN, 'Value', NaN, ...
                'RMSECV', NaN, 'RMSEC', NaN, 'R2CV', NaN, 'BiasCV', NaN, 'ReferenceSD', NaN, ...
                'RPDCV', NaN, 'NumPairs', 0);
            [message, failed] = obj.failureOf(state, r, name);
            if failed
                summary.Status = "failed";
                summary.Message = message;
                return
            end
            computed = false(size(grid));
            for k = 1:numel(grid)
                key = obj.pointKey(r, name, grid(k));
                computed(k) = isKey(obj.Points, key) && ~isempty(obj.Points(key).CV);
            end
            summary.Computed = nnz(computed);
            if ~all(computed)
                return
            end
            key = sprintf('%d|%s|%s|%s', r, name, C.gridText(state.Grids.(name)), state.Rule);
            if isKey(obj.SummaryCache, key)
                summary = obj.SummaryCache(key);
                return
            end
            folds = numel(obj.Splits);
            [rmsecv, rmsec] = deal(nan(numel(grid), 1));
            foldRMSE = nan(numel(grid), folds);
            oof = cell(numel(grid), 1);
            for k = 1:numel(grid)
                point = obj.pointAt(r, name, grid(k));
                rmsecv(k) = point.CV.Score;
                rmsec(k) = point.RMSEC;
                foldRMSE(k, :) = point.CV.FoldScores.';
                oof{k} = point.CV.OutOfFoldPredictions;
            end
            summary.Status = "done";
            summary.Curve = table(grid(:), rmsecv, rmsec, foldRMSE, ...
                'VariableNames', [entry.Tuning.Name, "RMSECV", "RMSEC", "FoldRMSE"]);
            [~, best] = min(rmsecv);
            chosen = best;
            if rule == "vanDerVoet" && isempty(oof{best})
                summary.Rule = "lowest";
                summary.Message = "van der Voet needs every row predicted once (a partition): lowest RMSECV";
            elseif rule == "vanDerVoet"
                groupArgs = {};
                groups = obj.replicateIDs();
                if ~isempty(groups)
                    groupArgs = {'Groups', groups};
                end
                for k = 1:best - 1
                    test = patworks.metrics.randomizationTest(obj.YCal, oof{k}, oof{best}, ...
                        groupArgs{:}, Tail="left");
                    if test.PValue >= obj.VanDerVoetAlpha
                        chosen = k;
                        break
                    end
                end
            end
            summary.Index = chosen;
            summary.Value = grid(chosen);
            summary.RMSECV = rmsecv(chosen);
            summary.RMSEC = rmsec(chosen);
            p = oof{chosen};
            if ~isempty(p)
                y = obj.YCal;
                known = ~isnan(p);
                summary.R2CV = patworks.metrics.r2(y(known), p(known));
                summary.BiasCV = mean(p(known) - y(known));
            end
            % RPDCV on this candidate's own CV pairs, the pairs of its RMSECV.
            cv = obj.pointAt(r, name, grid(chosen)).CV;
            agreement = patworks.metrics.regressionStatistics(cv.PooledTruth, cv.PooledPredictions);
            summary.ReferenceSD = agreement.Summary.ReferenceSD;
            summary.RPDCV = agreement.Summary.RPD;
            summary.NumPairs = agreement.Summary.N;
            obj.SummaryCache(key) = summary;
        end

        function board = leaderboardFor(obj, state)
            % The ranked table of the generated code (leaderboard).
            names = state.Estimators;
            [e0, r0] = ndgrid(1:numel(names), 1:numel(obj.Recipes));
            r0 = r0(:);
            e0 = e0(:);
            count = numel(r0);
            C = patworks.app.internal.EstimatorCatalogue;
            [tuningNames, rules] = deal(strings(1, numel(names)));
            for e = 1:numel(names)
                entry = C.lookup(names(e), "regression");
                tuningNames(e) = entry.Tuning.Name;
                rules(e) = ruleFor(entry, state.Rule);
            end
            board = table(nan(count, 1), reshape(obj.RecipeNames(r0), [], 1), reshape(names(e0), [], 1), ...
                reshape(tuningNames(e0), [], 1), nan(count, 1), nan(count, 1), nan(count, 1), nan(count, 1), ...
                nan(count, 1), nan(count, 1), nan(count, 1), nan(count, 1), reshape(rules(e0), [], 1), ...
                repmat("not run", count, 1), r0, ...
                VariableNames=["Rank" "Recipe" "Model" "Tuning" "Value" "NumComponents" "RMSECV" ...
                "RMSEC" "R2CV" "BiasCV" "ReferenceSD" "RPDCV" "Rule" "Status" "RecipeIndex"]);
            notes = repmat({''}, 1, width(board));
            notes{string(board.Properties.VariableNames) == "RPDCV"} = rpdNote();
            board.Properties.VariableDescriptions = notes;
            for c = 1:count
                summary = obj.candidateSummary(state, r0(c), names(e0(c)));
                if summary.Status == "failed"
                    board.Status(c) = "failed";
                elseif summary.Status == "done"
                    board.Rule(c) = summary.Rule;
                    board.Value(c) = summary.Value;
                    if tuningNames(e0(c)) == "NumComponents"
                        board.NumComponents(c) = summary.Value;
                    end
                    board.RMSECV(c) = summary.RMSECV;
                    board.RMSEC(c) = summary.RMSEC;
                    board.R2CV(c) = summary.R2CV;
                    board.BiasCV(c) = summary.BiasCV;
                    board.ReferenceSD(c) = summary.ReferenceSD;
                    board.RPDCV(c) = summary.RPDCV;
                    board.Status(c) = "done";
                end
            end
            done = find(board.Status == "done");
            [~, byScore] = sort(board.RMSECV(done));
            order = [done(byScore); find(board.Status ~= "done")];
            board = board(order, :);
            board.Rank(1:numel(done)) = (1:numel(done)).';
        end

        function [ranAll, ran] = ranCandidates(obj, state)
            % The candidates the code runs (complete or failed), in candidate order.
            names = state.Estimators;
            count = numel(obj.Recipes) * numel(names);
            ran = false(1, count);
            for r = 1:numel(obj.Recipes)
                for e = 1:numel(names)
                    status = obj.candidateSummary(state, r, names(e)).Status;
                    ran((r - 1) * numel(names) + e) = status == "done" || status == "failed";
                end
            end
            ranAll = all(ran);
            ran = find(ran);
        end

        function ids = replicateIDs(obj)
            % The calibration SampleIDs when some repeat (replicate scans), else [].
            ids = [];
            if obj.InputKind == "data"
                candidate = obj.CalInput.SampleID;
                if numel(unique(string(candidate))) < numel(candidate)
                    ids = candidate;
                end
            end
        end

        function stats = statistics(obj, view)
            labels = obj.Cohort;
            labels(obj.IsCal) = "Calibration (" + view.CalSource + ")";
            known = isfinite(view.Reference);
            stats = table();
            if nnz(known) >= 2
                summary = patworks.metrics.regressionStatistics(view.Reference(known), ...
                    view.Predicted(known), Cohorts=labels(known));
                stats = summary.Summary(:, {'Cohort', 'N', 'RMSE', 'Bias', 'R2', 'ReferenceSD', 'RPD'});
            end
        end

        function row = selectedRow(obj, board)
            row = 0;
            if obj.State.SelectedRecipe > 0
                hit = find(board.RecipeIndex == obj.State.SelectedRecipe & board.Model == obj.State.SelectedModel, 1);
                if ~isempty(hit)
                    row = hit;
                end
            end
        end

        function endRun(obj)
            if isvalid(obj)
                obj.IsRunning = false;
                obj.CancelRequested = false;
                if obj.hasWindow()
                    obj.syncRunButton();
                end
            end
        end

        % ---- code ---------------------------------------------------------

        function [calName, testName, lines] = codeInputs(obj)
            lines = "% Candidates compared in patworks.app.Compare";
            testName = "";
            W = patworks.app.internal.WindowInput;
            fallback = "Xcal";
            if obj.InputKind == "data"
                fallback = "cal";
                if ~isempty(obj.OtherInput)
                    fallback = "data";
                end
            end
            name = W.codeName(obj.VariableName, fallback);
            if obj.InputKind ~= "data" || isempty(obj.OtherInput)
                taken = ["y", "splits", "recipes", "recipeNames", "recipeSteps", "r", "makeEstimator", ...
                    "estimators", "tuningNames", "grids", "rules", "makeModel", "e0", "r0", "count", ...
                    "leaderboard", "curves", "folds", "c", "e", "grid", "n", "curve", "oof", "k", ...
                    "candidate", "calFit", "cvk", "best", "chosen", "voet", "p", "known", "done", ...
                    "byScore", "order", "recipe", "recipeName", "model", "fitted", "cv", "testPredicted", ...
                    "test", "context", "response", "cvOptions", "notes", "pooled", "agreement"];
                [name, lines] = patworks.app.internal.scriptName(name, lines, taken);
            end
            calName = name;
            if obj.Bundled
                lines(end+1) = W.loadLine(name, "beer");
            end
            if obj.InputKind == "data"
                if ~isempty(obj.OtherInput)
                    [calName, testName] = deal("cal", "test");
                    lines = [lines, W.splitLines(name, obj.OtherRoles)];
                end
                lines(end+1) = "y = " + calName + ".Y(:, " + obj.ResponseIndex + ");   % " + obj.ResponseLabel;
            else
                yName = W.codeName(obj.YName, "ycal");
                lines(end+1) = "y = " + yName + "(:);";
                if ~isempty(obj.OtherInput)
                    testName = "Xtest";
                end
                if obj.InputKind == "matrix+axis"
                    lines(end+1) = "context = struct(""XAxis"", axisValues(:).');";
                end
            end
            if ~obj.SplitsGiven
                rows = calName + ".NumSamples";
                if obj.InputKind ~= "data"
                    rows = "size(" + calName + ", 1)";
                end
                lines(end+1) = "splits = " + obj.DefaultDesign.Call(rows, calName + ".SampleID", "") + ";";
            end
        end

        % ---- window -------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            side.RowHeight = {row, 50, heading, 'fit', heading, row, heading, row, row, row, heading, row, ...
                heading, 'fit', heading, row, '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};

            summary = obj.dataSummary();
            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, ...
                'FontColor', T.MutedText, 'Tag', 'Summary');
            inputs = obj.inputSummary();
            obj.UI.Inputs = uilabel(side, 'Text', inputs, 'Tooltip', inputs, 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'Inputs', 'VerticalAlignment', 'top');

            T.heading(side, sprintf('Recipes (%d, refitted in every fold)', numel(obj.Recipes)));
            obj.UI.Recipes = uilabel(side, 'Text', obj.recipeText(), 'Tag', 'Recipes', ...
                'FontColor', T.Text, 'VerticalAlignment', 'top', 'WordWrap', 'on');

            T.heading(side, 'Models');
            list = patworks.app.internal.EstimatorCatalogue.entries("regression");
            modelRow = uigridlayout(side, [1 numel(list)], 'ColumnWidth', repmat({'fit'}, 1, numel(list)), plain{:});
            obj.UI.ModelBoxes = gobjects(1, numel(list));
            for k = 1:numel(list)
                obj.UI.ModelBoxes(k) = uicheckbox(modelRow, 'Text', char(list(k).Name), ...
                    'Tag', char("Estimator:" + list(k).Name), 'FontColor', T.Text, ...
                    'Tooltip', char(list(k).Description), ...
                    'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onModelsEdited()));
            end

            T.heading(side, 'Tuning grid (shared by every recipe)');
            ofRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            uilabel(ofRow, 'Text', 'Grid of', 'FontColor', T.Text);
            obj.UI.GridOf = uidropdown(ofRow, 'Tag', 'GridOf', 'Items', {''}, ...
                'Tooltip', 'The model whose grid the spinners below set', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onGridOfChanged(source.Value)));
            gridRow = uigridlayout(side, [1 6], 'ColumnWidth', {'fit', '1x', 'fit', '1x', 'fit', '1x'}, plain{:});
            obj.UI.FromLabel = uilabel(gridRow, 'Text', 'From', 'FontColor', T.Text, 'Tag', 'GridFromLabel');
            obj.UI.From = uispinner(gridRow, 'Tag', 'GridFrom', 'Limits', [-Inf Inf], ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGridEdited()));
            uilabel(gridRow, 'Text', 'to', 'FontColor', T.Text);
            obj.UI.To = uispinner(gridRow, 'Tag', 'GridTo', 'Limits', [-Inf Inf], ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGridEdited()));
            obj.UI.CountLabel = uilabel(gridRow, 'Text', 'values', 'FontColor', T.Text);
            obj.UI.Count = uispinner(gridRow, 'Tag', 'GridCount', 'Limits', [2 50], ...
                'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGridEdited()));
            runRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            obj.UI.Run = uibutton(runRow, 'Text', 'Run cross-validation', 'Tag', 'Run', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onRunPressed()));
            obj.UI.RunInfo = uilabel(runRow, 'Text', '', 'FontColor', T.MutedText, 'Tag', 'RunInfo');

            T.heading(side, 'Tuning value of each candidate');
            ruleRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            uilabel(ruleRow, 'Text', 'Rule', 'FontColor', T.Text);
            obj.UI.Rule = uidropdown(ruleRow, 'Tag', 'Rule', ...
                'Items', {'Lowest RMSECV', 'van der Voet (p ≥ 0.05; component counts)'}, ...
                'ItemsData', {'lowest', 'vanDerVoet'}, ...
                'Tooltip', ['The value each candidate is ranked at: the lowest RMSECV, or the fewest ' ...
                'components whose CV errors are not significantly larger (patworks.metrics.randomizationTest)'], ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setRule(source.Value)));

            T.heading(side, 'Selected candidate');
            obj.UI.Stats = uilabel(side, 'Text', '', 'Tag', 'Statistics', 'FontColor', T.Text, ...
                'FontName', T.codeFont(), 'FontSize', T.CodeFontSize, 'VerticalAlignment', 'top', ...
                'WordWrap', 'off');

            T.heading(side, 'View');
            viewRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, plain{:});
            uilabel(viewRow, 'Text', 'Curves of the selected model', 'FontColor', T.MutedText);
            uibutton(viewRow, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show every point again (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));

            obj.buildPlots();
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            % The leaderboard as tall as its rows from the start: a height
            % changed in the first draw left the legends below measured
            % for the old size (stretched boxes and rows).
            rowCount = numel(obj.Recipes) * numel(obj.State.Estimators);
            area = uigridlayout(obj.Layout.Plots, [2 1], 'RowHeight', {leaderboardHeight(rowCount), '1x'}, ...
                'Padding', [0 0 0 0], 'RowSpacing', T.Spacing, 'BackgroundColor', T.Background);
            obj.Layout.Board = area;
            obj.UI.Table = uitable(area, 'Tag', 'Leaderboard', 'RowName', {}, 'SelectionType', 'row', ...
                'Multiselect', 'off', 'FontSize', T.StatusFontSize, ...
                'ColumnName', {'#', 'Recipe', 'Model', 'Value', 'RMSECV', 'RMSEC', 'R²CV', 'Bias', 'RPDCV (SD/RMSE)', 'Status'}, ...
                'ColumnWidth', {22, '9x', 50, 47, 67, 59, 46, 58, 123, '5x'}, ...   % bold header + 15 px, else it is cut
                'CellSelectionCallback', @(~, event) obj.guarded(@() obj.onTablePicked(event)));
            obj.UI.Table.Layout.Row = 1;
            holder = uipanel(area, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'PlotArea');
            holder.Layout.Row = 2;
            layout = tiledlayout(holder, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Layout.Stack = layout;

            ax = nexttile(layout, 1);
            hold(ax, 'on');
            patworks.plotting.internal.styleAxes(ax, Mode="scatter", Compact=true);
            ax.Tag = 'CurvesPlot';
            ax.XTickLabelRotation = 0;   % else MATLAB turns the values when the tile is narrow
            % A zoom or pan gives a log axis the ticks of the view.
            ax.XAxis.LimitsChangedFcn = @(~, ~) patworks.app.internal.placeLogTicks(ax);
            set(ax.Title, 'String', ' ');
            set(ax.Subtitle, 'String', ' ');
            obj.Headers.Curves = patworks.app.internal.TileHeader(ax, Title="CV curves", Tag="CurvesPlot", ...
                InfoLines=2, InfoWidth=patworks.app.internal.TileHeader.HalfWidth);
            obj.own(obj.Headers.Curves);
            patworks.app.internal.nativeNavigation(ax);
            ax.ButtonDownFcn = @(~, ~) obj.onCurvesPress(ax);
            ylabel(ax, "RMSECV" + unitsText(obj.ResponseUnits));
            g.Prompt = text(ax, 0.5, 0.5, '', 'Units', 'normalized', 'HorizontalAlignment', 'center', ...
                'FontName', T.FontName, 'FontSize', T.FontSize, 'Color', T.MutedText, 'Tag', 'CurvesPrompt', ...
                'BackgroundColor', T.Background, 'Margin', 3, 'Visible', 'off', ...   % no grid lines through it
                'HandleVisibility', 'off', 'HitTest', 'off', 'PickableParts', 'none');
            g.Lines = gobjects(1, 0);
            g.Legend = [];
            g.Drawn = "";
            obj.Graphics = g;
            obj.Axes.Curves = ax;

            obj.Views.Predicted = patworks.app.internal.ScatterView(nexttile(layout, 2), ...
                Title="Predicted vs reference", XLabel="Reference " + obj.ResponseLabel, ...
                YLabel="Predicted " + obj.ResponseLabel, Tag="PredictedPlot", MaxLabels=1, FixedHeader=true, ...
                LegendLocation="corner", LegendRow=0.03);
            obj.Views.Predicted.setDiagonal(true);
            obj.Axes.Predicted = obj.Views.Predicted.Axes;
            obj.own(obj.Views.Predicted);
            obj.Views.Predicted.ResetFcn = @() obj.guarded(@() obj.resetView());
            obj.own(listener(obj.Views.Predicted, 'PointsClicked', ...
                @(~, data) obj.guarded(@() obj.onPointsClicked(data))));
        end

        function syncControls(obj)
            C = patworks.app.internal.EstimatorCatalogue;
            state = obj.State;
            list = C.entries("regression");
            for k = 1:numel(list)
                on = ismember(list(k).Name, state.Estimators);
                if obj.UI.ModelBoxes(k).Value ~= on
                    obj.UI.ModelBoxes(k).Value = on;
                end
            end
            items = cellstr(state.Estimators);
            if ~isequal(obj.UI.GridOf.Items, items)
                obj.UI.GridOf.Items = items;
            end
            if ~ismember(obj.GridEstimator, state.Estimators)
                obj.GridEstimator = state.Estimators(1);
            end
            obj.UI.GridOf.Value = char(obj.GridEstimator);
            entry = C.lookup(obj.GridEstimator, "regression");
            grid = state.Grids.(obj.GridEstimator);
            isLog = entry.Tuning.Scale == "log";
            if isLog
                obj.UI.FromLabel.Text = 'log10 from';
                set([obj.UI.From, obj.UI.To], 'Step', 0.5);
            else
                obj.UI.FromLabel.Text = 'From';
                set([obj.UI.From, obj.UI.To], 'Step', 1);
            end
            if obj.UI.From.Value ~= grid.From
                obj.UI.From.Value = grid.From;
            end
            if obj.UI.To.Value ~= grid.To
                obj.UI.To.Value = grid.To;
            end
            set([obj.UI.Count, obj.UI.CountLabel], 'Visible', matlab.lang.OnOffSwitchState(isLog));
            if isLog && obj.UI.Count.Value ~= grid.Count
                obj.UI.Count.Value = grid.Count;
            end
            set([obj.UI.From, obj.UI.To], 'Tooltip', char(entry.Tuning.Label + " of " + entry.Name));
            if ~strcmp(obj.UI.Rule.Value, state.Rule)
                obj.UI.Rule.Value = char(state.Rule);
            end
            obj.syncRunButton();
            obj.UI.Stats.Text = obj.statisticsText();
        end

        function syncRunButton(obj)
            T = patworks.app.internal.AppTheme;
            obj.showRunning(obj.IsRunning);
            if obj.IsRunning
                set(obj.UI.Run, 'Text', 'Cancel', 'Tooltip', 'Stop after the current value (Esc)', ...
                    'FontColor', T.Error);
                return
            end
            set(obj.UI.Run, 'Text', 'Run cross-validation', 'FontColor', T.Text, ...
                'Tooltip', 'Cross-validate every candidate value not yet computed (R)');
            info = obj.NumCandidates + " candidates · " + numel(obj.Splits) + " splits";
            if ~isnan(obj.RunSeconds)
                info = info + sprintf(' · %.1f s', obj.RunSeconds);
            end
            obj.UI.RunInfo.Text = char(info);
        end

        function syncTable(obj)
            % The leaderboard rows (ranked); the selected row selected.
            T = patworks.app.internal.AppTheme;
            board = obj.View.Board;
            count = height(board);
            cells = cell(count, 10);
            for k = 1:count
                summary = obj.candidateSummary(obj.State, board.RecipeIndex(k), board.Model(k));
                status = board.Status(k);
                if status == "not run" && summary.Computed > 0
                    status = summary.Computed + " of " + summary.Total;
                elseif status == "done" && board.Rule(k) ~= obj.State.Rule
                    status = "done (min)";   % ranked at the lowest RMSECV (tooltip)
                end
                value = "";
                if ~isnan(board.Value(k))
                    value = shortNumber(board.Value(k));
                    if ~isnan(board.NumComponents(k))
                        unit = " LV";
                        if board.Model(k) == "PCR"
                            unit = " PC";   % the components of a PCA
                        end
                        value = value + unit;
                    end
                end
                cells(k, :) = {char(rankText(board.Rank(k))), char(board.Recipe(k)), char(board.Model(k)), ...
                    char(value), char(numberText(board.RMSECV(k))), char(numberText(board.RMSEC(k))), ...
                    char(numberText(board.R2CV(k))), char(numberText(board.BiasCV(k))), ...
                    char(numberText(board.RPDCV(k))), char(status)};
            end
            uit = obj.UI.Table;
            boardHeight = leaderboardHeight(count);
            if ~isequal(obj.Layout.Board.RowHeight{1}, boardHeight)
                obj.Layout.Board.RowHeight{1} = boardHeight;
            end
            if ~isequal(cells, obj.TableCells)
                obj.TableCells = cells;
                uit.Data = cells;
                removeStyle(uit);
                failed = find(board.Status == "failed");
                if ~isempty(failed)
                    addStyle(uit, uistyle('FontColor', T.Error), 'row', failed);
                end
                waiting = find(board.Status == "not run");
                if ~isempty(waiting)
                    addStyle(uit, uistyle('FontColor', T.MutedText), 'row', waiting);
                end
                addStyle(uit, uistyle('HorizontalAlignment', 'right'), 'column', [1 5 6 7 8 9]);
            end
            row = obj.selectedRow(board);
            if row == 0
                if ~isempty(uit.Selection)
                    uit.Selection = [];
                end
            elseif ~isequal(uit.Selection, row)
                uit.Selection = row;
            end
            tips = "Click a run row to select it (↑ ↓ step). Ranked by RMSECV at the value the rule chooses." + newline + ...
                "RPDCV = SD of the references / RMSECV (SD/RMSE), on the same rows for every candidate.";
            if any(board.Status == "done" & board.Rule ~= obj.State.Rule)
                tips = tips + newline + "done (min): ranked at the lowest RMSECV; the van der Voet rule does not apply.";
            end
            failedRows = find(board.Status == "failed");
            for k = reshape(failedRows, 1, [])
                summary = obj.candidateSummary(obj.State, board.RecipeIndex(k), board.Model(k));
                tips = tips + newline + board.Recipe(k) + " · " + board.Model(k) + " failed: " + summary.Message;
            end
            uit.Tooltip = char(tips);
        end

        function drawCurves(obj, force)
            % The RMSECV curves of every recipe for the shown model; the
            % selected candidate thick with its RMSEC dashed.
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            C = patworks.app.internal.EstimatorCatalogue;
            g = obj.Graphics;
            ax = obj.Axes.Curves;
            state = obj.State;
            name = state.Estimators(1);
            if state.SelectedRecipe > 0
                name = state.SelectedModel;
            end
            entry = C.lookup(name, "regression");
            grid = C.gridValues(state.Grids.(name));
            curves = cell(1, numel(obj.Recipes));
            summaries = cell(1, numel(obj.Recipes));
            hasPoints = false;
            for r = 1:numel(obj.Recipes)
                values = nan(numel(grid), 2);
                for k = 1:numel(grid)
                    key = obj.pointKey(r, name, grid(k));
                    if isKey(obj.Points, key) && ~isempty(obj.Points(key).CV)
                        point = obj.Points(key);
                        values(k, :) = [point.CV.Score, point.RMSEC];
                        hasPoints = true;
                    end
                end
                curves{r} = values;
                summaries{r} = obj.candidateSummary(state, r, name);
            end
            key = string(name) + "|" + C.gridText(state.Grids.(name)) + "|" + state.Rule + "|" + ...
                state.SelectedRecipe + "|" + string(obj.Points.Count) + "|" + numel(obj.Failures);
            if ~force && key == g.Drawn
                return
            end
            g.Drawn = key;
            % The old curves go once the legend names the new ones: the
            % legend is made once and its entries swapped in place (a new
            % legend costs about a second to build and measure).
            previous = g.Lines;
            g.Lines = gobjects(1, 0);
            palette = patworks.plotting.internal.colorMap('tab10');
            palette = palette([1 2 3 5 6 10 9 7 8], :);   % no coral: it marks limits and failures
            handles = gobjects(1, 0);
            labels = strings(1, 0);
            selected = state.SelectedRecipe;
            if state.SelectedModel ~= name
                selected = 0;
            end
            common = {'HitTest', 'off', 'PickableParts', 'none'};
            for r = 1:numel(obj.Recipes)
                color = palette(mod(r - 1, size(palette, 1)) + 1, :);
                values = curves{r};
                isSelected = r == selected;
                width = 1.25;
                marker = 4;
                if isSelected
                    width = 2.5;
                    marker = 6;
                end
                h = line(ax, grid, values(:, 1), 'Color', color, 'LineWidth', width, 'Marker', 'o', ...
                    'MarkerSize', marker, 'MarkerFaceColor', color, 'Tag', 'CandidateCurve', ...
                    'UserData', obj.RecipeNames(r), common{:});
                g.Lines(end+1) = h;
                handles(end+1) = h; %#ok<AGROW>
                label = obj.RecipeNames(r);
                if summaries{r}.Status == "failed"
                    label = label + " (failed)";
                end
                labels(end+1) = label; %#ok<AGROW>
                if summaries{r}.Status == "done"
                    g.Lines(end+1) = line(ax, summaries{r}.Value, summaries{r}.RMSECV, 'LineStyle', 'none', ...
                        'Marker', 'd', 'MarkerSize', 9, 'Color', color, 'MarkerFaceColor', [1 1 1], ...
                        'LineWidth', 1.5, 'Tag', 'ChosenValue', common{:});
                end
                if isSelected
                    g.Lines(end+1) = line(ax, grid, values(:, 2), 'Color', color, 'LineWidth', 1.25, ...
                        'LineStyle', '--', 'Tag', 'SelectedRMSEC', common{:});
                    handles(end+1) = g.Lines(end); %#ok<AGROW>
                    labels(end+1) = "RMSEC"; %#ok<AGROW>
                    ring = line(ax, summaries{r}.Value, summaries{r}.RMSECV, 'LineStyle', 'none', ...
                        'Marker', 'o', 'MarkerSize', 14, 'Color', T.Selection, 'LineWidth', 1.5, ...
                        'Tag', 'SelectedValue', common{:});
                    g.Lines(end+1) = ring;
                end
            end
            key = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'd', 'MarkerSize', 8, ...
                'Color', T.MutedText, 'MarkerFaceColor', [1 1 1], 'LineWidth', 1.25, 'Tag', 'ChosenKey', common{:});
            g.Lines(end+1) = key;
            handles(end+1) = key;
            labels(end+1) = "Chosen value";
            % Inside the plot, top right, in two columns (the curves fall
            % to the right): an outside legend in this row of tiles is
            % measured by the tiled layout and upset the legend of the
            % predictions beside it (as in the Model window).
            if isempty(g.Legend) || ~isvalid(g.Legend)
                g.Legend = legend(ax, handles, cellstr(labels), 'Location', 'northeast', 'Box', 'off', ...
                    'AutoUpdate', 'off', 'FontSize', S.LegendFontSize - 2, ...
                    'NumColumns', min(numel(handles), 2));
                patworks.plotting.internal.enableInteractiveLegend(g.Legend);
            else
                g.Legend.PlotChildren = handles;
                g.Legend.String = cellstr(labels);
                g.Legend.NumColumns = min(numel(handles), 2);
                g.Legend.Visible = 'on';
            end
            delete(previous(isgraphics(previous)));
            if entry.Tuning.Scale == "log"
                ax.XScale = 'log';
                ax.XLim = [grid(1) / 10^0.25, grid(end) * 10^0.25];
                patworks.app.internal.placeLogTicks(ax);
            else
                ax.XScale = 'linear';
                ax.XTickLabelMode = 'auto';
                ax.XLim = [grid(1) - 0.5, grid(end) + 0.5];
                ax.XTick = grid(unique(round(linspace(1, numel(grid), min(numel(grid), 12)))));
            end
            ax.XLabel.String = entry.Tuning.Label;
            if hasPoints
                g.Prompt.Visible = 'off';
                values = cell2mat(curves(:));
                ax.YLimMode = 'manual';
                % Headroom for the two-column legend above the curves.
                ax.YLim = [0, 1.4 * max(values(:), [], 'omitnan')];
            else
                g.Prompt.String = {'Run cross-validation (R)', sprintf('%d candidates, the same %d splits', ...
                    numel(obj.Recipes) * numel(state.Estimators), numel(obj.Splits))};
                g.Prompt.Visible = 'on';
                g.Legend.Visible = 'off';
                ax.YLimMode = 'manual';
                ax.YLim = [0 1];
            end
            obj.Graphics = g;
            obj.Headers.Curves.setTitle("CV curves · " + entry.Name);
            info = numel(obj.Recipes) + " recipes · " + numel(obj.Splits) + " splits · " + ruleLabel(state.Rule);
            if selected > 0
                info = info + " · selected: " + obj.RecipeNames(selected);
            elseif numel(state.Estimators) > 1
                info = info + " · select a row for another model";
            end
            obj.Headers.Curves.setInfo(info);
        end

        function drawPredictions(obj)
            view = obj.View;
            target = obj.Views.Predicted;
            if ~view.Selected
                target.setTitle("Predicted vs reference");
                target.setInfo("");
                target.setPrompt("Select a run candidate in the leaderboard");
                return
            end
            target.holdLegend(true);
            target.setCohortLabel("Calibration", "Calibration (" + view.CalSource + ")");
            target.setPrompt("");
            target.setPoints(view.Reference, view.Predicted, obj.Cohort, obj.SampleIDs);
            summary = view.Summary;
            target.setTitle("Predicted vs reference · " + obj.RecipeNames(obj.State.SelectedRecipe) + ...
                " · " + obj.State.SelectedModel + " " + shortNumber(summary.Value));
            note = "Calibration: CV predictions";
            if view.CalSource == "fit"
                note = "Calibration: fitted, not CV";
            end
            if ~isempty(obj.OtherInput)
                note = note + " · " + strjoin(unique(obj.Cohort(~obj.IsCal), 'stable').', "/") + ...
                    ": calibration fit";
            end
            target.setInfo(note);
            rows = zeros(1, 0);
            if obj.Highlighted > 0
                rows = obj.Highlighted;
            end
            target.highlight(rows);
            target.holdLegend(false);
        end

        function onTablePicked(obj, event)
            if isempty(event.Indices)
                return
            end
            row = event.Indices(1, 1);
            board = obj.View.Board;
            if row < 1 || row > height(board)
                return
            end
            if board.Status(row) ~= "done"
                obj.setStatus(board.Recipe(row) + " · " + board.Model(row) + ...
                    " is not cross-validated: run it first (R).", "error");
                obj.syncTable();
                return
            end
            if row ~= obj.selectedRow(board)
                obj.selectRow(row);
            end
        end

        function onPointsClicked(obj, data)
            if isempty(data.Indices)
                if obj.Highlighted > 0
                    obj.highlightSample(0);
                end
            else
                obj.highlightSample(data.Indices(1));
            end
        end

        function onCurvesPress(obj, ax)
            fig = ancestor(ax, 'figure');
            if string(fig.SelectionType) == "open"
                obj.guarded(@() obj.resetView());
            end
        end

        function onRunPressed(obj)
            if obj.IsRunning
                obj.cancelRun();
            else
                obj.runCrossValidation();
            end
        end

        function onModelsEdited(obj)
            list = patworks.app.internal.EstimatorCatalogue.entries("regression");
            on = arrayfun(@(b) logical(b.Value), obj.UI.ModelBoxes);
            if ~any(on)
                error('patworks:app:NoEstimator', 'Compare at least one model.');
            end
            obj.setEstimators([list(on).Name]);
        end

        function onGridOfChanged(obj, name)
            obj.GridEstimator = string(name);
            obj.refreshView("Grid of " + obj.GridEstimator, 0, obj.SelectBudgetMs);
        end

        function onGridEdited(obj)
            count = NaN;
            entry = patworks.app.internal.EstimatorCatalogue.lookup(obj.GridEstimator, "regression");
            if entry.Tuning.Scale == "log"
                count = obj.UI.Count.Value;
            end
            obj.setGrid(obj.GridEstimator, obj.UI.From.Value, obj.UI.To.Value, count);
        end

        % ---- text ---------------------------------------------------------

        function text = sampleText(obj, index)
            text = obj.Keys.label(index);
            if ~obj.IsCal(index)
                text = text + " · " + obj.Cohort(index);
            end
            view = obj.View;
            if view.Selected
                source = "";
                if obj.IsCal(index)
                    source = " (" + view.CalSource + ")";
                end
                text = text + " · reference " + shortNumber(view.Reference(index)) + ...
                    " · predicted " + shortNumber(view.Predicted(index)) + source;
            end
        end

        function text = statisticsText(obj)
            view = obj.View;
            if ~view.Selected
                text = "None: run, then click a row";
                return
            end
            summary = view.Summary;
            r = obj.State.SelectedRecipe;
            % As in the Model window: each error with the RPD of its set, and
            % the RPD denominator (SD/RMSE) named in the last line.
            point = obj.pointAt(r, obj.State.SelectedModel, summary.Value);
            rpdc = patworks.metrics.rpd(obj.YCal, point.CalPredicted);
            lines = [obj.RecipeNames(r) + " · " + obj.State.SelectedModel, ...
                summary.TuningName + " = " + shortNumber(summary.Value) + " (" + ruleLabel(summary.Rule) + ")", ...
                "RMSEC   " + column9(shortNumber(summary.RMSEC)) + "RPDC " + shortNumber(rpdc) + ...
                    " (fit, " + nnz(obj.IsCal) + ")", ...
                "RMSECV  " + column9(shortNumber(summary.RMSECV)) + "RPDCV " + shortNumber(summary.RPDCV) + ...
                    " (CV, " + summary.NumPairs + ")", ...
                "  R²CV " + shortNumber(summary.R2CV) + " · bias " + shortNumber(summary.BiasCV)];
            stats = view.Statistics;
            for k = 1:height(stats)
                name = string(stats.Cohort(k));
                if startsWith(name, "Calibration")
                    continue
                end
                lines(end+1) = "RMSEP   " + column9(shortNumber(stats.RMSE(k))) + "RPDP " + ...
                    shortNumber(stats.RPD(k)) + " (" + lower(name) + ", " + stats.N(k) + ")"; %#ok<AGROW>
            end
            lines(end+1) = "RPD = SD/RMSE (reference SD of the same rows)";
            if strlength(summary.Message) > 0
                lines(end+1) = "Note: " + summary.Message;
            end
            text = strjoin(lines, newline);
        end

        function text = recipeText(obj)
            text = strjoin(compose("%d  %s", (1:numel(obj.RecipeNames)).', obj.RecipeNames(:)), newline);
        end

        function text = dataSummary(obj)
            calibration = nnz(obj.IsCal);
            text = calibration + " calibration";
            if any(~obj.IsCal)
                text = text + " + " + nnz(~obj.IsCal) + " " + ...
                    strjoin(lower(unique(obj.Cohort(~obj.IsCal), 'stable')).', "/");
            end
            text = text + " · " + obj.DataContext.NumVariables + " variables";
            if strlength(obj.DataName) > 0
                text = obj.DataName + "  ·  " + text;
            end
        end

        function text = inputSummary(obj)
            splits = numel(obj.Splits) + " splits (given)";
            if ~obj.SplitsGiven
                splits = obj.DefaultDesign.Label + " (default)";
            end
            text = "y: " + obj.ResponseLabel + newline + "CV: " + splits + ", the same for every candidate";
        end
    end
end

% ---- local functions -----------------------------------------------------

function names = checkEstimators(names)
    % Catalogue names, unique, in the catalogue's order (patworks:app:UnknownModel, NoEstimator).
    names = reshape(string(names), 1, []);
    if isempty(names) || all(strlength(names) == 0)
        error('patworks:app:NoEstimator', 'Compare at least one model.');
    end
    list = patworks.app.internal.EstimatorCatalogue.entries("regression");
    order = zeros(1, numel(names));
    for k = 1:numel(names)
        order(k) = find([list.Name] == patworks.app.internal.EstimatorCatalogue.lookup(names(k), "regression").Name);
    end
    names = [list(unique(order)).Name];
end

function rule = ruleFor(entry, rule)
    % The rule a model's value is chosen by: van der Voet only for component counts.
    if rule == "vanDerVoet" && ~any(entry.Suggest == "vanDerVoet")
        rule = "lowest";
    end
    rule = string(rule);
end

function text = ruleLabel(rule)
    if rule == "vanDerVoet"
        text = "van der Voet";
    else
        text = "lowest RMSECV";
    end
end

function text = rpdNote()
    % Description of the leaderboard's RPDCV: its denominator.
    text = 'RPDCV = reference SD / RMSECV (SD/RMSE)';
end

function text = column9(text)
    % Left-aligned in a column of 9 characters.
    text = text + string(repmat(' ', 1, max(1, 9 - strlength(text))));
end

function names = uniqueNames(names)
    % "SNV", "SNV" -> "SNV", "SNV (2)".
    for k = 2:numel(names)
        base = names(k);
        n = 1;
        while any(names(1:k-1) == names(k))
            n = n + 1;
            names(k) = base + " (" + n + ")";
        end
    end
end

function text = stringRow(values)
    text = "[" + strjoin("""" + replace(values, """", """""") + """", " ") + "]";
end

function text = indexRow(values)
    if isempty(values)
        text = "[]";
    elseif isscalar(values)
        text = string(values);
    else
        text = "[" + strjoin(string(values), " ") + "]";
    end
end

function text = shortNumber(value)
    if isnan(value)
        text = "–";
    else
        text = string(sprintf('%.4g', value));
    end
end

function text = numberText(value)
    if isnan(value)
        text = "";
    else
        text = string(sprintf('%.4g', value));
    end
end

function text = rankText(value)
    if isnan(value)
        text = "";
    else
        text = string(value);
    end
end

function text = unitsText(units)
    text = "";
    if strlength(units) > 0
        text = " (" + units + ")";
    end
end

function pixels = leaderboardHeight(count)
    % Header and border plus one row per candidate (at least three, at most
    % ten shown; more scroll), so the plots get the rest of the height.
    pixels = 30 + 22 * min(max(count, 3), 10);
end

function refill(cache, fields, keyField, valueField)
    if ~isfield(fields, keyField) || ~isfield(fields, valueField)
        return
    end
    names = fields.(keyField);
    values = fields.(valueField);
    for k = 1:min(numel(names), numel(values))
        cache(char(names{k})) = values{k};
    end
end
