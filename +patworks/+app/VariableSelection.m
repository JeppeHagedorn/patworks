classdef VariableSelection < patworks.app.internal.AppWindow
    %VariableSelection - Run variable selectors inside cross-validation and review how stable they are
    %   APP = patworks.app.VariableSelection(CAL) opens a window on the
    %   calibration spectra CAL (a patworks.SpectralData with one response).
    %   Choose a selector (VIP, iPLS, CARS, MC-UVE, ...) and its settings
    %   and press Run: the selector is fitted inside the training rows of
    %   every cross-validation fold, after the preprocessing recipe, and the
    %   window shows how often each variable was selected over the mean
    %   spectrum, the CV error of a PLS model with and without the selection
    %   on the same folds (every fold, not only the mean), and the regions
    %   selected at least as often as a threshold you set. Nothing is
    %   applied by itself: accept the selection as a selector step of the
    %   recipe (refitted per fold, leak-free), as fixed ranges (chosen with
    %   every calibration sample, so a CV of them is optimistic), or dismiss
    %   it. "Use selection" hands the result back (result, Committed event).
    %
    %   APP = patworks.app.VariableSelection() opens the calibration spectra
    %   of the bundled beer data.
    %
    %   APP = patworks.app.VariableSelection(D) with a SpectralData D whose
    %   Samples.Role names other roles too uses the rows with Role
    %   "calibration" only.
    %
    %   APP = patworks.app.VariableSelection(X, Y, Axis=A) takes a matrix of
    %   spectra (samples in rows), one response per row and the axis.
    %
    %   R = patworks.app.VariableSelection.pick(CAL, ...) opens the window
    %   and waits: R is result(APP) when you press "Use selection", [] when
    %   you close the window.
    %
    %   Options:
    %       Axis          - one coordinate per variable, with a matrix only
    %       Recipe        - unfitted patworks.Pipeline of preprocessing steps
    %                       fitted before the selector in every fold (default
    %                       none); the generated code calls it recipe
    %       Splits        - the CV folds (makeSplits output); the generated
    %                       code calls it splits. Default: venetian blinds,
    %                       5 splits, the scans of a repeated SampleID
    %                       (replicate scans) kept together, as the code
    %                       shows
    %       Response      - response to select for, by name or number, when
    %                       the data has several (default: the first)
    %       NumComponents - LVs of the PLS model whose CV error is compared
    %                       with and without the selection (default 3)
    %       Threshold     - selection frequency from which a variable is
    %                       proposed (default 0.8); change it in the window
    %       Selector      - selector shown first (default "VIP"); see
    %                       catalogue
    %       VariableName  - name of the data in the generated code (default:
    %                       the name of the variable you passed)
    %       YName         - name of the response vector Y in the generated
    %                       code (default: the name of the variable you
    %                       passed, else y); pick passes it on
    %       Restore       - result(APP).Restore of an earlier
    %                       VariableSelection window: reopen as it was (its
    %                       runs reused, not run again, when the inputs are
    %                       the same)
    %       Title, Position, Visible - as in every app window
    %
    %   Methods:
    %       setSelector(APP, NAME)      - choose the selector of the next run
    %       setOption(APP, NAME, VALUE) - change one of its settings
    %       setNumComponents(APP, A)    - LVs of the CV model of the next run
    %       run(APP)                    - run the selector inside the CV folds
    %                                     (slow: progress in the status bar)
    %       cancel(APP)                 - stop a run at the next fold (Esc)
    %       selectRun(APP, K)           - show run K (frequency and regions)
    %       removeRun(APP, K)           - remove run K
    %       setThreshold(APP, T)        - frequency from which regions are proposed
    %       acceptAsSelector(APP)       - accept the shown run's selector as a
    %                                     recipe step
    %       acceptAsRanges(APP)         - accept its proposed regions as fixed ranges
    %       dismiss(APP)                - dismiss the proposal
    %       showAllSelectors(APP, TF)   - list every selector, not only the
    %                                     four common ones
    %       showComparison(APP, KIND)   - lower plot: "cv" (CV error of
    %                                     every run) or "runs" (the
    %                                     selection frequency of every run,
    %                                     a heat map; V switches)
    %       resetView(APP)              - show the whole axis again
    %       result(APP), generateCode(APP), undo(APP), redo(APP), commit(APP)
    %       patworks.app.VariableSelection.catalogue() - the selectors offered
    %
    %   Properties:
    %       Runs       - table of the runs: Name, Settings, NumComponents,
    %                    RMSECV, BaselineRMSECV, Seconds
    %       Selected   - run shown (0 = none)
    %       Threshold  - selection frequency from which regions are proposed
    %       Decision   - "none", "selector", "ranges" or "dismissed"
    %       Regions    - table of the proposed regions of the shown run:
    %                    From, To (axis values), NumVariables
    %       Running    - a run is in progress
    %       Comparison - lower plot: "cv" or "runs"
    %       Timings, StartupSeconds, Status, IsDirty, CanUndo, CanRedo
    %
    %   Notes:
    %       Each run fits recipe + selector + PLS on the training rows of
    %       every fold with patworks.modelSelection.crossValidate (the CV
    %       error with the selection) and keeps the selector's mask of every
    %       fold; patworks.modelSelection.selectionStability turns the masks
    %       into selection frequencies (Resamples = the training rows of the
    %       folds). The PLS model without the selection is cross-validated
    %       on the same folds. Runs are cached by selector, settings and LVs,
    %       so undo, redo and switching between runs are instant. Runs use
    %       one worker (NJobs=1) so that the window can show progress and
    %       stop between folds. With K folds the frequencies come in steps
    %       of 1/K: they describe the selection procedure; they are not
    %       p-values.
    %       Guide: docs/APPS.md and docs/MODEL_SELECTION.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       app = patworks.app.VariableSelection(cal, Visible="off");
    %       setOption(app, "NumComponents", 3);
    %       run(app);
    %       acceptAsSelector(app);
    %       r = result(app);     % r.Recipe: the recipe ending in r.Selection.Step
    %       close(app)
    %
    %   See also patworks.modelSelection.selectionStability,
    %       patworks.modelSelection.crossValidate,
    %       patworks.featureSelection.FoldPLSSelector, patworks.app.Preprocessing

    properties (Dependent, SetAccess = private)
        Runs        % Table of the runs: Name, Settings, NumComponents, RMSECV, BaselineRMSECV, Seconds
        Selected    % Run shown (0 = none)
        Threshold   % Selection frequency from which regions are proposed
        Decision    % "none", "selector", "ranges" or "dismissed"
        Regions     % Proposed regions of the shown run: From, To, NumVariables
    end

    properties (SetAccess = private)
        Running (1,1) logical = false        % A run is in progress
        ShowAll (1,1) logical = false        % Every selector is listed
        Comparison (1,1) string = "cv"       % Lower plot: "cv" (CV error) or "runs" (selection of every run)
    end

    properties (Constant)
        MaxStripRows = 7   % Runs shown at once in the heat map (rows of about 16 px; the rest: ↑ ↓)
    end

    properties (Hidden)
        CancelAtFold (1,1) double = Inf      % Test seam: cancel when this fold starts
        FoldFcn = []                         % Test seam: FoldFcn(app, fold) when a fold starts
    end

    properties (SetAccess = private, Hidden)
        Plots = struct()                     % Axes and graphics of the window
    end

    properties (Access = private)
        Cal                         % Calibration SpectralData (what the code calls cal)
        StabilityData               % Data whose width and axis the masks have (cal, or processed)
        RecipeInput = []            % Unfitted preprocessing Pipeline, or []
        SplitsValue                 % The CV folds
        SplitsGiven (1,1) logical = false
        SplitsCall (1,1) string = ""      % makeSplits call of the default folds
        SplitsGrouped (1,1) logical = false   % default folds keep replicate SampleIDs together
        InputKind (1,1) string = "data"   % "bundled", "data" or "matrix"
        DataName (1,1) string = "data"
        YName (1,1) string = "y"
        HasAxis (1,1) logical = false
        RoleSplit (1,1) logical = false
        ResponseName (1,1) string = ""    % Set when the data has several responses
        AxisChanged (1,1) logical = false    % The recipe changes the variables (their number or axis)
        MeanSpectrum = []           % Mean calibration spectrum on the selected axis (after the recipe)
        CentringLeftOut = strings(1, 0)   % Recipe steps left out of MeanSpectrum (they centre every variable at 0)
        Library
        CVCache                     % containers.Map: run key -> struct(CV, Masks, Seconds)
        BaseCache                   % containers.Map: LVs -> crossValidate without selection
        StabilityCache              % containers.Map: run key + threshold -> selectionStability
        CancelRequested (1,1) logical = false
        Fold (1,1) double = 0       % Factory calls of the current crossValidate
        UI = struct()
        Form = []
        Linking (1,1) logical = false
        DrawnItems = struct('Selector', strings(1, 0), 'Runs', strings(1, 0), 'Regions', strings(1, 0))
    end

    methods
        function obj = VariableSelection(data, y, options)
            arguments
                data = []
                y = []
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Recipe {mustBeScalarOrEmpty} = []
                options.Splits {patworks.app.VariableSelection.mustBeSplits} = []
                options.Response {mustBeScalarOrEmpty} = []
                options.NumComponents (1,1) double {mustBeInteger, mustBePositive} = 3
                options.Threshold (1,1) double {mustBeInRange(options.Threshold, 0, 1)} = 0.8
                options.Selector {mustBeTextScalar, mustBeMember(options.Selector, ...
                    ["VIP", "iPLS", "CARS", "MC-UVE", "SPA", "CovSel", "Recursive PLS"])} = "VIP"
                options.VariableName {mustBeTextScalar} = ""
                options.YName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Variable selection"
                options.Restore {patworks.app.internal.AppWindow.mustBeRestore} = []
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            name = string(options.VariableName);
            if strlength(name) == 0 && nargin >= 1
                try
                    name = string(inputname(1));
                catch
                    % Called with an expression: the default name is used.
                end
            end
            if strlength(string(options.YName)) > 0
                obj.YName = string(options.YName);
            elseif nargin >= 2
                try
                    given = string(inputname(2));
                    if strlength(given) > 0
                        obj.YName = given;
                    end
                catch
                    % An expression: the code calls it y.
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.Library = selectorLibrary();
            obj.readData(data, y, options.Axis, options.Response, name);
            obj.readRecipe(options.Recipe);
            obj.readSplits(options.Splits);
            obj.CVCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.BaseCache = containers.Map('KeyType', 'double', 'ValueType', 'any');
            obj.StabilityCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            entry = obj.lookup(options.Selector);
            obj.ShowAll = entry.Group ~= "Common";
            obj.State = struct('Draft', obj.defaultDraft(entry), ...
                'NumComponents', double(options.NumComponents), 'Runs', emptyRuns(), ...
                'Selected', 0, 'Threshold', double(options.Threshold), ...
                'Accepted', struct('Kind', "none", 'Run', 0, 'Threshold', 0));

            obj.useRestore(options.Restore);   % Restore=: the state of an earlier result

            obj.buildWindow(string(options.Title), PrimaryText="Use selection", HelpTopic="APPS", ...
                Position=options.Position);
            try
                obj.buildControls();
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.showWindow(visible, started);
        end

        function value = get.Runs(obj)
            runs = obj.State.Runs;
            count = numel(runs);
            names = strings(count, 1);
            settings = strings(count, 1);
            components = zeros(count, 1);
            rmsecv = zeros(count, 1);
            baseline = zeros(count, 1);
            seconds = zeros(count, 1);
            for k = 1:count
                names(k) = runs(k).Name;
                settings(k) = settingsText(runs(k).Values);
                components(k) = runs(k).NumComponents;
                stored = obj.CVCache(char(obj.runKey(runs(k))));
                rmsecv(k) = stored.CV.Score;
                base = obj.BaseCache(runs(k).NumComponents);
                baseline(k) = base.Score;
                seconds(k) = stored.Seconds;
            end
            value = table(names, settings, components, rmsecv, baseline, seconds, 'VariableNames', ...
                {'Name', 'Settings', 'NumComponents', 'RMSECV', 'BaselineRMSECV', 'Seconds'});
        end

        function value = get.Selected(obj)
            value = obj.State.Selected;
        end

        function value = get.Threshold(obj)
            value = obj.State.Threshold;
        end

        function value = get.Decision(obj)
            value = obj.State.Accepted.Kind;
        end

        function value = get.Regions(obj)
            value = obj.regionsOf(obj.State.Selected, obj.State.Threshold);
        end

        function setSelector(obj, name)
            %setSelector - Choose the selector of the next run
            %   setSelector(APP, NAME) chooses NAME (see catalogue) with its
            %   starting settings. Nothing runs until run(APP).
            %
            %   See also setOption, run, catalogue
            arguments
                obj (1,1) patworks.app.VariableSelection
                name {mustBeTextScalar}
            end
            obj.requireWindow();
            obj.mustBeIdle();
            entry = obj.lookup(name);
            candidate = obj.State;
            candidate.Draft = obj.defaultDraft(entry);
            if entry.Group ~= "Common"
                obj.ShowAll = true;
            end
            obj.transact("Selector: " + entry.Name, candidate);
        end

        function setOption(obj, name, value)
            %setOption - Change one setting of the selector of the next run
            %   setOption(APP, NAME, VALUE) sets the setting NAME (as listed
            %   by catalogue) of the selector chosen for the next run.
            %
            %   See also setSelector, run
            arguments
                obj (1,1) patworks.app.VariableSelection
                name {mustBeTextScalar}
                value
            end
            obj.requireWindow();
            obj.mustBeIdle();
            name = string(name);
            entry = obj.lookup(obj.State.Draft.Name);
            match = optionNames(entry.Options) == name;
            if ~any(match)
                error('patworks:app:UnknownOption', '%s has no setting %s in this app.', ...
                    entry.Name, name);
            end
            candidate = obj.State;
            candidate.Draft.Values.(name) = normalizeValue(entry.Options(match), value);
            % The selector must accept the settings now, not at Run.
            obj.makeSelector(candidate.Draft);
            obj.transact(entry.Name + " " + name + " → " + ...
                erase(literal(candidate.Draft.Values.(name)), '"'), candidate);
        end

        function setNumComponents(obj, count)
            %setNumComponents - LVs of the PLS model of the next run's CV error
            %   setNumComponents(APP, A): the CV error with and without the
            %   selection is that of a PLS model with A latent variables.
            %
            %   See also run
            arguments
                obj (1,1) patworks.app.VariableSelection
                count (1,1) double {mustBeInteger, mustBePositive}
            end
            obj.requireWindow();
            obj.mustBeIdle();
            candidate = obj.State;
            candidate.NumComponents = count;
            obj.transact("PLS model: " + count + " LVs", candidate);
        end

        function undo(obj)
            %UNDO - Go back to the state before the last change (Ctrl+Z); not during a run
            %
            %   See also redo
            obj.requireWindow();
            obj.mustBeIdle();
            undo@patworks.app.internal.AppWindow(obj);
        end

        function redo(obj)
            %REDO - Repeat the last undone change (Ctrl+Shift+Z); not during a run
            %
            %   See also undo
            obj.requireWindow();
            obj.mustBeIdle();
            redo@patworks.app.internal.AppWindow(obj);
        end

        function run(obj)
            %RUN - Run the chosen selector inside every cross-validation fold
            %   RUN(APP) fits recipe + selector + PLS on the training rows
            %   of every fold (crossValidate), keeps each fold's selection,
            %   computes the selection frequencies (selectionStability) and
            %   cross-validates the PLS model without the selection on the
            %   same folds. It can take a while: the status bar shows the
            %   fold, and cancel(APP) (Esc, Cancel) stops it at the next fold
            %   with nothing changed. A run with the same selector, settings
            %   and LVs as an earlier one is not repeated. Undo removes it.
            %
            %   See also cancel, selectRun, result
            arguments
                obj (1,1) patworks.app.VariableSelection
            end
            obj.requireWindow();
            obj.mustBeIdle();
            spec = struct('Name', obj.State.Draft.Name, 'Values', obj.State.Draft.Values, ...
                'NumComponents', obj.State.NumComponents);
            for k = 1:numel(obj.State.Runs)
                if isequal(obj.State.Runs(k), spec)
                    obj.selectRun(k);
                    obj.setStatus("Run " + k + " already has these settings: shown.");
                    return
                end
            end
            candidate = obj.State;
            candidate.Runs(end+1) = spec;
            candidate.Selected = numel(candidate.Runs);
            obj.CancelRequested = false;
            try
                obj.transact("Ran " + spec.Name, candidate);
            catch problem
                if strcmp(problem.identifier, 'patworks:app:Cancelled')
                    obj.setStatus("Run cancelled: nothing changed.");
                    obj.redrawAfterReject();
                    return
                end
                if strcmp(problem.identifier, 'patworks:regression:TooManyComponents')
                    error('patworks:app:TooFewKept', ['A fold kept fewer variables than the %d LVs ' ...
                        'of the PLS model: lower PLS LVs or let the selector keep more.'], ...
                        spec.NumComponents);
                end
                rethrow(problem);
            end
            stored = obj.CVCache(char(obj.runKey(spec)));
            obj.setStatus(sprintf('Ran %s in %.1f s on %d folds: frequencies and CV error shown.', ...
                spec.Name, stored.Seconds, numel(obj.SplitsValue)));
        end

        function cancel(obj)
            %CANCEL - Stop the run in progress at the next fold (Esc)
            %   CANCEL(APP) asks a run to stop; it stops before its next
            %   fold and changes nothing. Without a run it does nothing.
            %
            %   See also run
            arguments
                obj (1,1) patworks.app.VariableSelection
            end
            if obj.Running
                obj.CancelRequested = true;
                obj.setStatus("Cancelling at the next fold…");
            end
        end

        function selectRun(obj, index)
            %selectRun - Show one run: its frequencies, regions and CV error
            %   selectRun(APP, K) shows run K in the frequency plot and
            %   proposes its regions; 0 shows none. Not a change: undo
            %   skips it. A click on a strip does the same.
            %
            %   See also removeRun, setThreshold
            arguments
                obj (1,1) patworks.app.VariableSelection
                index (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            obj.requireWindow();
            obj.mustBeIdle();
            if index > numel(obj.State.Runs)
                error('patworks:app:RunIndex', 'Run must be between 0 and %d.', numel(obj.State.Runs));
            end
            candidate = obj.State;
            candidate.Selected = index;
            action = "No run shown";
            if index > 0
                action = "Run " + index + ": " + obj.State.Runs(index).Name;
            end
            obj.transact(action, candidate, Record=false);
        end

        function removeRun(obj, index)
            %removeRun - Remove a run (Delete); undo brings it back at once
            %
            %   See also run, selectRun
            arguments
                obj (1,1) patworks.app.VariableSelection
                index (1,1) double {mustBeInteger, mustBePositive}
            end
            obj.requireWindow();
            obj.mustBeIdle();
            if index > numel(obj.State.Runs)
                error('patworks:app:RunIndex', 'Run must be between 1 and %d.', numel(obj.State.Runs));
            end
            candidate = obj.State;
            name = candidate.Runs(index).Name;
            candidate.Runs(index) = [];
            % Shift first, then clamp: the run shown stays shown.
            if candidate.Selected > index
                candidate.Selected = candidate.Selected - 1;
            end
            candidate.Selected = min(candidate.Selected, numel(candidate.Runs));
            accepted = candidate.Accepted;
            if accepted.Run == index
                candidate.Accepted = struct('Kind', "none", 'Run', 0, 'Threshold', 0);
            elseif accepted.Run > index
                candidate.Accepted.Run = accepted.Run - 1;
            end
            obj.transact("Removed run " + index + " (" + name + ")", candidate);
        end

        function setThreshold(obj, value)
            %setThreshold - Selection frequency from which regions are proposed
            %   setThreshold(APP, T) proposes the variables selected in at
            %   least a share T (0 to 1) of the training folds, as regions.
            %   It proposes; it applies nothing.
            %
            %   See also acceptAsRanges
            arguments
                obj (1,1) patworks.app.VariableSelection
                value (1,1) double {mustBeInRange(value, 0, 1)}
            end
            obj.requireWindow();
            obj.mustBeIdle();
            candidate = obj.State;
            candidate.Threshold = value;
            obj.transact(sprintf('Threshold → %.2f', value), candidate);
        end

        function acceptAsSelector(obj)
            %acceptAsSelector - Accept the shown run's selector as a recipe step
            %   acceptAsSelector(APP): result(APP).Recipe becomes the recipe
            %   with the selector appended (result(APP).Selection.Step).
            %   Wherever that recipe is fitted
            %   (crossValidate, a Model window, fit) the selector is fitted
            %   again on those rows: the leak-free choice. The threshold
            %   plays no part; the selector's own settings decide.
            %
            %   See also acceptAsRanges, dismiss
            arguments
                obj (1,1) patworks.app.VariableSelection
            end
            obj.requireWindow();
            obj.accept("selector");
        end

        function acceptAsRanges(obj)
            %acceptAsRanges - Accept the proposed regions as fixed ranges
            %   acceptAsRanges(APP): result(APP).Recipe becomes the recipe
            %   with a patworks.preprocessing.RangeSelector of the proposed
            %   regions (axis values, so they keep the same variables
            %   wherever the axis is), and result(APP).Selection.Ranges
            %   lists them. They were chosen with every
            %   calibration sample, so a cross-validation of a model on them
            %   is optimistic; the generated code says so.
            %
            %   See also acceptAsSelector, setThreshold
            arguments
                obj (1,1) patworks.app.VariableSelection
            end
            obj.requireWindow();
            obj.accept("ranges");
        end

        function dismiss(obj)
            %DISMISS - Dismiss the proposal: hand back no selection
            %
            %   See also acceptAsSelector, acceptAsRanges
            arguments
                obj (1,1) patworks.app.VariableSelection
            end
            obj.requireWindow();
            obj.mustBeIdle();
            candidate = obj.State;
            candidate.Accepted = struct('Kind', "dismissed", 'Run', 0, 'Threshold', 0);
            obj.transact("Dismissed the proposal", candidate);
        end

        function showAllSelectors(obj, shown)
            %showAllSelectors - List every selector, not only VIP, iPLS, CARS and MC-UVE
            arguments
                obj (1,1) patworks.app.VariableSelection
                shown (1,1) logical = true
            end
            obj.requireWindow();
            obj.ShowAll = shown;
            action = "Common selectors listed";
            if shown
                action = "Every selector listed";
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function showComparison(obj, kind)
            %showComparison - Lower plot: the CV error or the selection of every run (V)
            %   showComparison(APP, "cv") compares the runs by their CV
            %   error on the same folds; showComparison(APP, "runs") by the
            %   selection frequency of every run over the axis, one heat-map
            %   row per run (at most MaxStripRows rows, about 16 px each:
            %   the rows around the shown run, the rest with ↑ ↓ or the run
            %   list). A view setting: it is not part of the result.
            arguments
                obj (1,1) patworks.app.VariableSelection
                kind (1,1) string {mustBeMember(kind, ["cv", "runs"])}
            end
            obj.requireWindow();
            obj.Comparison = kind;
            action = "Runs compared by CV error";
            if kind == "runs"
                action = "Runs compared by their selection frequency";
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function resetView(obj)
            %resetView - Show the whole axis in the stacked plots
            arguments
                obj (1,1) patworks.app.VariableSelection
            end
            obj.requireWindow();
            if obj.hasWindow()
                obj.setLimits(obj.Plots.FullRange);
            end
        end

        function value = result(obj)
            %RESULT - The runs, the proposal and the accepted selection
            %   R = RESULT(APP) returns a struct with
            %       Data      - the calibration data (cal in the code)
            %       Splits    - the CV folds
            %       Runs      - struct array, one per run: Name, Selector
            %                   (unfitted), NumComponents, Baseline
            %                   (crossValidate without the selection), CV
            %                   (with it; FittedModels not kept) and
            %                   Stability (selectionStability of the fold
            %                   masks)
            %       Threshold - the proposal threshold
            %       Selected  - the run shown (0 = none)
            %       Regions   - its proposed regions: From, To, NumVariables
            %       Decision  - "none", "selector", "ranges" or "dismissed"
            %       Selection - the accepted selection, a struct:
            %                     Kind   - "selector", "ranges" or "none"
            %                     Step   - the unfitted step: the run's
            %                              selector, or a
            %                              patworks.preprocessing.RangeSelector
            %                              of the ranges ([] for "none");
            %                              for a matrix without Axis= an
            %                              IndexSelector of those columns
            %                     Ranges - the accepted ranges [From To]
            %                              in axis units, column numbers
            %                              without an axis (zeros(0, 2)
            %                              unless "ranges")
            %       Recipe    - the output recipe: the recipe you passed
            %                   with Selection.Step appended; the recipe you
            %                   passed ([] without one) when nothing is
            %                   accepted
            %       Restore   - reopens the window as it is (Restore=)
            %   All but Restore are identical (isequal) to the struct
            %   selection that generateCode(APP) makes.
            %
            %   See also generateCode, commit
            arguments
                obj (1,1) patworks.app.VariableSelection
            end
            runs = struct('Name', {}, 'Selector', {}, 'NumComponents', {}, 'Baseline', {}, ...
                'CV', {}, 'Stability', {});
            for k = 1:numel(obj.State.Runs)
                spec = obj.State.Runs(k);
                stored = obj.CVCache(char(obj.runKey(spec)));
                runs(k) = struct('Name', spec.Name, 'Selector', obj.makeSelector(spec), ...
                    'NumComponents', spec.NumComponents, ...
                    'Baseline', obj.BaseCache(spec.NumComponents), 'CV', stored.CV, ...
                    'Stability', obj.stabilityOf(spec, obj.State.Threshold));
            end
            accepted = obj.State.Accepted;
            selection = struct('Kind', "none", 'Step', [], 'Ranges', zeros(0, 2));
            switch accepted.Kind
                case "selector"
                    selection.Kind = "selector";
                    selection.Step = runs(accepted.Run).Selector;
                case "ranges"
                    regions = obj.regionsOf(accepted.Run, accepted.Threshold);
                    selection.Kind = "ranges";
                    selection.Ranges = [regions.From, regions.To];
                    if obj.hasAxis()
                        selection.Step = patworks.preprocessing.RangeSelector(Ranges=selection.Ranges);
                    else
                        % No axis (a matrix without Axis=): the ranges are
                        % column numbers, and so is the step.
                        columns = runs(accepted.Run).Stability.XAxis;
                        keep = any(columns(:) >= selection.Ranges(:, 1).' & ...
                            columns(:) <= selection.Ranges(:, 2).', 2).';
                        selection.Step = patworks.preprocessing.IndexSelector(Features=keep);
                    end
            end
            selectedRecipe = obj.RecipeInput;
            if ~isempty(selection.Step)
                selectedRecipe = patworks.Pipeline([obj.recipeSteps(), {selection.Step}]);
            end
            value = struct('Data', obj.Cal, 'Splits', obj.SplitsValue, 'Runs', runs, ...
                'Threshold', obj.State.Threshold, 'Selected', obj.State.Selected, ...
                'Regions', obj.regionsOf(obj.State.Selected, obj.State.Threshold), ...
                'Decision', accepted.Kind, 'Selection', selection, 'Recipe', selectedRecipe, ...
                'Restore', []);
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The runs and the decision as a MATLAB script
            %   CODE = generateCode(APP) returns a script of public API calls
            %   that makes the struct selection equal to result(APP). The
            %   data is the variable you passed (see VariableName; a matrix
            %   with its responses y and axis axisValues), the recipe and
            %   folds you passed are recipe and splits.
            %
            %   See also result
            arguments
                obj (1,1) patworks.app.VariableSelection
            end
            lines = ["% Variable selection run in patworks.app.VariableSelection", ...
                "% Each selector is fitted on the training rows of every CV fold (after the", ...
                "% recipe); the held-out rows never take part in a selection."];
            lines = [lines, obj.dataLines()];
            if obj.SplitsGiven
                lines(end+1) = "% splits: the CV folds you passed (Splits=)";
            else
                lines(end+1) = "splits = " + obj.SplitsCall + ";";
            end
            data = "cal";
            if ~isempty(obj.RecipeInput)
                lines(end+1) = "% recipe: the unfitted preprocessing Pipeline you passed (Recipe=)";
                if obj.AxisChanged
                    lines = [lines, ...
                        "% Masks count the variables after the recipe; this data gives their number and", ...
                        "% axis only (selectionStability below never looks at its values).", ...
                        "processed = transform(fit(recipe, cal), cal);"];
                    data = "processed";
                end
            end
            runs = obj.State.Runs;
            done = zeros(1, 0);
            for k = 1:numel(runs)
                count = runs(k).NumComponents;
                if ~ismember(count, done)
                    done(end+1) = count; %#ok<AGROW>
                    lines = [lines, "", ...
                        "% Without selection: PLS with " + count + " LVs on the same folds", ...
                        "baseline" + count + " = " + obj.modelCall("", count) + ";", ...
                        "cvBaseline" + count + " = patworks.modelSelection.crossValidate(baseline" + ...
                        count + ", cal, Splits=splits, NJobs=1);"]; %#ok<AGROW>
                end
                id = string(k);
                lines = [lines, "", ...
                    "% Run " + id + ": " + runs(k).Name + ", fitted inside every training fold", ...
                    "selector" + id + " = " + obj.selectorCall(runs(k)) + ";", ...
                    "model" + id + " = " + obj.modelCall("selector" + id, count) + ";", ...
                    "cv" + id + " = patworks.modelSelection.crossValidate(model" + id + ...
                        ", cal, Splits=splits, ReturnModels=true, NJobs=1);", ...
                    "masks" + id + " = cellfun(@(m) getSupport(m.Steps{numel(m.Steps) - 1}), cv" + id + ...
                        ".FittedModels, UniformOutput=false);", ...
                    "cv" + id + ".FittedModels = {};   % only the selection of each fold is kept", ...
                    "stability" + id + " = patworks.modelSelection.selectionStability( ...", ...
                    "    @(~, ~, context) masks" + id + "{context.ResampleIndex}, " + data + ", ...", ...
                    "    Resamples={splits.TrainIndices}, Threshold=" + literal(obj.State.Threshold) + ...
                        ", NJobs=1);"]; %#ok<AGROW>
            end
            lines = [lines, "", ...
                "runs = struct('Name', {}, 'Selector', {}, 'NumComponents', {}, 'Baseline', {}, ...", ...
                "    'CV', {}, 'Stability', {});"];
            for k = 1:numel(runs)
                id = string(k);
                count = string(runs(k).NumComponents);
                lines(end+1) = "runs(" + id + ") = struct('Name', """ + runs(k).Name + ...
                    """, 'Selector', selector" + id + ", 'NumComponents', " + count + ...
                    ", 'Baseline', cvBaseline" + count + ", 'CV', cv" + id + ...
                    ", 'Stability', stability" + id + ");"; %#ok<AGROW>
            end
            selected = obj.State.Selected;
            regions = obj.regionsOf(selected, obj.State.Threshold);
            if selected > 0
                lines(end+1) = "% Regions selected in at least " + percent(obj.State.Threshold) + ...
                    " of the training folds of run " + selected + " (" + runs(selected).Name + ")";
            end
            lines(end+1) = "regions = " + regionTable(regions) + ";";
            accepted = obj.State.Accepted;
            switch accepted.Kind
                case "selector"
                    lines = [lines, ...
                        "% Accepted: the selector of run " + accepted.Run + " as a recipe step. It is fitted", ...
                        "% again wherever the recipe is fitted (in every CV fold): leak-free.", ...
                        "ranges = zeros(0, 2);", ...
                        "selectionStep = selector" + accepted.Run + ";"];
                case "ranges"
                    chosen = obj.regionsOf(accepted.Run, accepted.Threshold);
                    lines = [lines, ...
                        "% Accepted: fixed ranges chosen from a selection run (run " + accepted.Run + ...
                            ", " + runs(accepted.Run).Name + ", selected", ...
                        "% in at least " + percent(accepted.Threshold) + " of the training folds)." + ...
                            " Leakage caveat: they were chosen with every", ...
                        "% calibration sample, so a cross-validation of a model on these fixed ranges is", ...
                        "% optimistic. Judge it on independent test data, or accept the selector as a", ...
                        "% recipe step instead, which is refitted inside every fold.", ...
                        "ranges = " + matrixLiteral([chosen.From, chosen.To]) + ";"];
                    if obj.hasAxis()
                        lines = [lines, ...
                            "% Axis values: they keep the same variables wherever the axis is.", ...
                            "selectionStep = patworks.preprocessing.RangeSelector(Ranges=ranges);"];
                    else
                        lines = [lines, ...
                            "% The data has no axis: the ranges are column numbers of the data.", ...
                            "columns = stability" + accepted.Run + ".XAxis;", ...
                            "keep = any(columns(:) >= ranges(:, 1).' & columns(:) <= ranges(:, 2).', 2).';", ...
                            "selectionStep = patworks.preprocessing.IndexSelector(Features=keep);"];
                    end
                case "dismissed"
                    lines = [lines, "% The proposal was dismissed: no selection is handed back.", ...
                        "ranges = zeros(0, 2);", "selectionStep = [];"];
                otherwise
                    lines = [lines, "ranges = zeros(0, 2);", "selectionStep = [];"];
            end
            kind = accepted.Kind;
            if ~ismember(kind, ["selector", "ranges"])
                kind = "none";
            end
            hasRecipe = ~isempty(obj.RecipeInput);
            if kind == "none" && hasRecipe
                lines(end+1) = "selectedRecipe = recipe;   % nothing accepted: the recipe as passed";
            elseif kind == "none"
                lines(end+1) = "selectedRecipe = [];";
            elseif hasRecipe
                lines(end+1) = "selectedRecipe = patworks.Pipeline([recipe.Steps, {selectionStep}]);";
            else
                lines(end+1) = "selectedRecipe = patworks.Pipeline({selectionStep});";
            end
            lines = [lines, ...
                "selection = struct('Data', cal, 'Splits', splits, 'Runs', runs, ...", ...
                "    'Threshold', " + literal(obj.State.Threshold) + ", 'Selected', " + selected + ...
                    ", 'Regions', regions, ...", ...
                "    'Decision', """ + accepted.Kind + """, ...", ...
                "    'Selection', struct('Kind', """ + kind + """, 'Step', selectionStep, 'Ranges', ranges), ...", ...
                "    'Recipe', selectedRecipe);"];
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the result you hand back
            %   R = patworks.app.VariableSelection.pick(CAL, ...) opens the
            %   window like the constructor and waits. R is result(APP) when
            %   you press "Use selection" and [] when you close the window.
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
            app = patworks.app.VariableSelection(args{:});
            value = app.waitForResult();
        end

        function selectors = catalogue()
            %CATALOGUE - Table of the selectors the window offers
            %   T = patworks.app.VariableSelection.catalogue() returns one
            %   row per selector: Name, Group ("Common" or "More"), Class
            %   and Options (the settings the window can edit).
            library = selectorLibrary();
            count = numel(library);
            optionText = strings(count, 1);
            for k = 1:count
                optionText(k) = strjoin(optionNames(library(k).Options), ", ");
            end
            selectors = table([library.Name].', [library.Group].', [library.Class].', optionText, ...
                'VariableNames', {'Name', 'Group', 'Class', 'Options'});
        end
    end

    methods (Static, Hidden)
        function mustBeSplits(value)
            %mustBeSplits - Empty, or a makeSplits struct array with TrainIndices and TestIndices
            if isempty(value)
                return
            end
            if ~isstruct(value) || ~all(isfield(value, {'TrainIndices', 'TestIndices'}))
                error('patworks:app:Splits', ...
                    'Splits must be the output of patworks.modelSelection.makeSplits.');
            end
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Every run of CANDIDATE needs its CV results (computed once,
            % then cached) and its frequencies at the threshold.
            runs = candidate.Runs;
            for k = 1:numel(runs)
                obj.ensureRun(runs(k));
            end
            for k = 1:numel(runs)
                obj.stabilityOf(runs(k), candidate.Threshold);
            end
            accepted = candidate.Accepted;
            if accepted.Kind == "ranges"
                if isempty(obj.regionsOf(accepted.Run, accepted.Threshold, runs))
                    error('patworks:app:NoRegions', ...
                        'No variable is selected that often: lower the threshold.');
                end
            end
        end

        function draw(obj)
            obj.syncSidebar();
            obj.phase("sidebar");
            obj.syncComparison();
            obj.syncStack();
            obj.phase("frequency plots");
            obj.syncCV();
            obj.syncRegions();
            obj.phase("CV error and regions");
        end

        function tf = sameResult(~, a, b)
            % The selector of the next run is not part of the result.
            tf = isequal(a.Runs, b.Runs) && isequal(a.Selected, b.Selected) && ...
                isequal(a.Threshold, b.Threshold) && isequal(a.Accepted, b.Accepted);
        end

        function fields = restoreFields(obj)
            % Every list setting and every run so far (its CV results and
            % frequencies): reopened with the same inputs, nothing runs again.
            fields = struct('ShowAll', obj.ShowAll, 'Comparison', obj.Comparison, ...
                'RunKeys', {keys(obj.CVCache)}, 'Runs', {values(obj.CVCache)}, ...
                'BaseKeys', {keys(obj.BaseCache)}, 'Bases', {values(obj.BaseCache)}, ...
                'StabilityKeys', {keys(obj.StabilityCache)}, ...
                'Stabilities', {values(obj.StabilityCache)});
        end

        function state = restoreState(obj, restore, sameInput)
            % The list setting of RESTORE; its runs only when the inputs
            % have the stamp they had.
            fields = restore.Fields;
            if isfield(fields, 'ShowAll') && islogical(fields.ShowAll) && isscalar(fields.ShowAll)
                obj.ShowAll = fields.ShowAll;
            end
            if isfield(fields, 'Comparison') && ismember(string(fields.Comparison), ["cv", "runs"])
                obj.Comparison = string(fields.Comparison);
            end
            if sameInput
                refill(obj.CVCache, fields, 'RunKeys', 'Runs');
                refill(obj.BaseCache, fields, 'BaseKeys', 'Bases');
                refill(obj.StabilityCache, fields, 'StabilityKeys', 'Stabilities');
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
        end

        function stamp = inputStamp(obj)
            % The calibration data, the recipe and the folds: what every run depends on.
            stamp = patworks.app.internal.AppWindow.fingerprint(obj.Cal, obj.RecipeInput, obj.SplitsValue);
        end

        function text = describeResult(~, value)
            switch value.Decision
                case "selector"
                    text = "the recipe with the selector as a step";
                case "ranges"
                    text = "the recipe with " + size(value.Selection.Ranges, 1) + " fixed ranges";
                otherwise
                    text = numel(value.Runs) + " runs and no selection";
            end
        end

        function navigate(obj, offset)
            % Arrow keys show the previous or next run.
            count = numel(obj.State.Runs);
            if count == 0
                return
            end
            target = min(count, max(1, obj.State.Selected + offset));
            if target ~= obj.State.Selected
                obj.selectRun(target);
            end
        end

        function removeSelection(obj)
            if obj.State.Selected > 0
                obj.removeRun(obj.State.Selected);
            end
        end

        function height = minimumPlotHeight(~)
            % Two stacked tiles over the 250 px comparison row, as
            % Diagnostics: 640 px leaves the default window on a 768 px
            % screen (1280x698, a 654 px plot area) and a 1024x768 window
            % (724 px) unscrolled; a shorter window scrolls rather than
            % shrinking the tiles further.
            height = 640;
        end

        function tf = hasRuns(~)
            % Long runs: the status bar has Stop.
            tf = true;
        end

        function stopRun(obj)
            obj.cancel();
        end

        function handled = onKey(obj, event)
            % Esc stops a run; R runs.
            handled = false;
            switch lower(string(event.Key))
                case "escape"
                    handled = obj.Running;
                    if handled
                        obj.cancel();
                    end
                case "r"
                    handled = isempty(event.Modifier) && ~obj.Running;
                    if handled
                        obj.run();
                    end
                case "v"
                    handled = isempty(event.Modifier);
                    if handled
                        kinds = ["cv", "runs"];
                        obj.showComparison(kinds(kinds ~= obj.Comparison));
                    end
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "R", "Run the selector inside the CV folds"; ...
                "↑ ↓", "Show the previous or next run"; ...
                "V", "Compare the runs by CV error or by their selection (heat map)"; ...
                "Delete", "Remove the shown run"; ...
                "Ctrl+C", "Copy as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help, stop a run"];
        end

        function rows = mouseActions(obj)
            rows = [mouseActions@patworks.app.internal.AppWindow(obj); ...
                "Click a heat-map row", "Show that run"];
        end
    end

    methods (Access = private)
        % ---- data -------------------------------------------------------

        function readData(obj, data, y, axisValues, response, name)
            [data, bundled] = patworks.app.internal.WindowInput.orBundled(data, "beer");
            if bundled
                obj.InputKind = "bundled";
                name = "data";
            end
            if isa(data, 'patworks.SpectralData')
                if ~isempty(axisValues)
                    error('patworks:app:AxisWithData', ...
                        'A SpectralData carries its own axis; pass Axis only with a matrix.');
                end
                if ~isempty(y)
                    error('patworks:app:YWithData', ...
                        'A SpectralData carries its own responses; pass Y only with a matrix.');
                end
                % The rule every window shares (blank roles, missing calibration).
                W = patworks.app.internal.WindowInput;
                [isCal, roles] = W.roles(data, "the selection runs on those rows");
                obj.RoleSplit = any(~isCal);
                cal = W.split(data, isCal, roles);
            else
                if ~(isnumeric(data) && ismatrix(data))
                    error('patworks:app:DataType', ...
                        'Pass a patworks.SpectralData or a numeric matrix of spectra.');
                end
                if isempty(y)
                    error('patworks:app:NoResponse', ...
                        'Pass one response per spectrum (Y): the selection is for a response.');
                end
                if ~(isnumeric(y) && isreal(y) && isvector(y) && numel(y) == size(data, 1))
                    error('patworks:app:TargetSize', 'Y must hold one real number per spectrum.');
                end
                obj.InputKind = "matrix";
                if isempty(axisValues)
                    cal = patworks.SpectralData(data, Y=y);
                else
                    if ~isvector(axisValues) || numel(axisValues) ~= size(data, 2)
                        error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                    end
                    obj.HasAxis = true;
                    cal = patworks.SpectralData(data, Y=y, Axis=axisValues);
                end
                if strlength(name) == 0
                    name = "X";
                end
            end
            if strlength(name) == 0 || ~isvarname(name)
                name = "data";
            end
            obj.DataName = name;
            if cal.NumResponses == 0
                error('patworks:app:NoResponse', ...
                    'The data has no response: the selection is for a response.');
            end
            if ~isempty(response) || cal.NumResponses > 1
                if isempty(response)
                    response = cal.ResponseNames(1);
                elseif isnumeric(response)
                    if response ~= fix(response) || response < 1 || response > cal.NumResponses
                        error('patworks:app:Response', ...
                            'Response must be a number from 1 to %d, or a response name.', cal.NumResponses);
                    end
                    response = cal.ResponseNames(response);
                end
                response = string(response);
                if ~ismember(response, cal.ResponseNames)
                    error('patworks:app:Response', 'The data has no response "%s".', response);
                end
                if cal.NumResponses > 1
                    obj.ResponseName = response;
                    cal = cal.response(response);
                end
            end
            if cal.NumSamples < 4
                error('patworks:app:TooFewSamples', 'Variable selection inside CV needs at least 4 samples.');
            end
            if cal.NumVariables < 2
                error('patworks:app:TooFewVariables', 'The window needs spectra with at least two variables.');
            end
            obj.Cal = cal;
            obj.StabilityData = cal;
            obj.MeanSpectrum = mean(double(cal.X), 1);
        end

        function readRecipe(obj, recipe)
            if isempty(recipe)
                return
            end
            % The check every window shares.
            patworks.app.internal.checkRecipe(recipe, "it is fitted inside every fold");
            obj.RecipeInput = recipe;
            % Fitted on the calibration rows only, to learn the width and
            % axis the selectors see (the generated code does the same),
            % and to show the mean spectrum the selectors select from: on
            % the axis after the recipe (derivatives that trim the ends,
            % binning and XAxisInterpolator change it), never the raw one.
            fitted = fit(recipe, obj.Cal);
            processed = transform(fitted, obj.Cal);
            if processed.NumVariables ~= obj.Cal.NumVariables || ...
                    ~isequal(double(processed.Axis(:)), double(obj.Cal.Axis(:)))
                obj.AxisChanged = true;
                obj.StabilityData = processed;
            end
            obj.MeanSpectrum = mean(double(processed.X), 1);
            % A step that centres every variable (MeanCenter, StandardScaler,
            % ParetoScaler, ...: a column offset learnt from the calibration
            % rows) makes that mean zero up to round-off, a trace with no
            % meaning. The plot then shows the mean after the other steps,
            % refitted on the calibration rows, and says which were left
            % out. Column-wise steps keep every variable, so it is still on
            % the axis the selectors select from.
            centring = false(1, numel(fitted.Steps));
            for k = 1:numel(centring)
                step = fitted.Steps{k};
                centring(k) = isa(step, 'patworks.preprocessing.internal.ColumnAffine') && ...
                    any(step.CenterValues ~= 0);
            end
            if any(centring) && numel(centring) == numel(recipe.Steps)
                kept = recipe.Steps(~centring);
                shown = obj.Cal;
                if ~isempty(kept)
                    shown = transform(fit(patworks.Pipeline(kept), obj.Cal), obj.Cal);
                end
                if shown.NumVariables == numel(obj.MeanSpectrum)
                    names = obj.recipeNames();
                    obj.CentringLeftOut = names(centring);
                    obj.MeanSpectrum = mean(double(shown.X), 1);
                end
            end
        end

        function readSplits(obj, splits)
            count = obj.Cal.NumSamples;
            if isempty(splits)
                design = patworks.app.internal.defaultSplits(count, SampleIDs=obj.Cal.SampleID);
                obj.SplitsCall = design.Call("cal.NumSamples", "cal.SampleID", "");
                obj.SplitsGrouped = design.Grouped;
                splits = design.Splits;
            else
                obj.SplitsGiven = true;
                for k = 1:numel(splits)
                    rows = [splits(k).TrainIndices(:); splits(k).TestIndices(:)];
                    if isempty(splits(k).TrainIndices) || any(rows < 1 | rows > count | rows ~= fix(rows))
                        error('patworks:app:Splits', ...
                            'Splits must hold row numbers from 1 to %d (the calibration rows).', count);
                    end
                end
            end
            obj.SplitsValue = splits;
        end

        function lines = dataLines(obj)
            % How the code makes cal from the variable you passed.
            name = obj.DataName;
            lines = strings(1, 0);
            switch obj.InputKind
                case "bundled"
                    lines(end+1) = patworks.app.internal.WindowInput.loadLine("data", "beer");
                    lines(end+1) = "cal = data.role(""calibration"");";
                case "matrix"
                    call = "cal = patworks.SpectralData(" + name + ", Y=" + obj.YName;
                    if obj.HasAxis
                        call = call + ", Axis=axisValues";
                    end
                    lines(end+1) = call + ");";
                otherwise
                    if obj.RoleSplit
                        lines(end+1) = "cal = " + name + ".role(""calibration"");";
                    elseif name ~= "cal"
                        lines(end+1) = "cal = " + name + ";";
                    end
            end
            if strlength(obj.ResponseName) > 0
                lines(end+1) = "cal = cal.response(""" + obj.ResponseName + """);";
            end
        end

        function steps = recipeSteps(obj)
            steps = cell(1, 0);
            if ~isempty(obj.RecipeInput)
                steps = obj.RecipeInput.Steps;
            end
        end

        % ---- selectors and runs -------------------------------------------

        function entry = lookup(obj, name)
            match = [obj.Library.Name] == string(name);
            if ~any(match)
                error('patworks:app:UnknownSelector', 'Unknown selector "%s". Choose one of: %s.', ...
                    string(name), strjoin([obj.Library.Name], ", "));
            end
            entry = obj.Library(match);
        end

        function draft = defaultDraft(obj, entry)
            values = struct();
            for option = entry.Options
                value = option.Default;
                if entry.Name == "iPLS" && option.Name == "Width"
                    % Windows of 50 variables, fewer on a short axis.
                    value = max(1, min(50, floor(obj.Cal.NumVariables / 4)));
                end
                values.(option.Name) = value;
            end
            draft = struct('Name', entry.Name, 'Values', values);
        end

        function selector = makeSelector(obj, spec)
            % The unfitted selector of SPEC, as selectorCall writes it.
            entry = obj.lookup(spec.Name);
            v = spec.Values;
            switch entry.Name
                case "VIP"
                    selector = patworks.featureSelection.FoldPLSSelector(Method="vip", ...
                        Threshold=v.Threshold, SupportModel=patworks.regression.PLS( ...
                        NumComponents=v.NumComponents));
                case "iPLS"
                    selector = patworks.featureSelection.IntervalPLSSelector(Strategy=v.Strategy, ...
                        Width=v.Width, MaxIntervals=v.MaxIntervals, Components=1:v.MaxComponents);
                otherwise
                    names = string(fieldnames(v)).';
                    pairs = cell(1, 2 * numel(names));
                    for k = 1:numel(names)
                        pairs{2*k-1} = char(names(k));
                        pairs{2*k} = v.(names(k));
                    end
                    selector = feval(char(entry.Class), pairs{:});
            end
        end

        function call = selectorCall(obj, spec)
            entry = obj.lookup(spec.Name);
            v = spec.Values;
            switch entry.Name
                case "VIP"
                    call = entry.Class + "(Method=""vip"", Threshold=" + literal(v.Threshold) + ...
                        ", SupportModel=patworks.regression.PLS(NumComponents=" + ...
                        literal(v.NumComponents) + "))";
                case "iPLS"
                    call = entry.Class + "(Strategy=" + literal(v.Strategy) + ", Width=" + ...
                        literal(v.Width) + ", MaxIntervals=" + literal(v.MaxIntervals) + ...
                        ", Components=1:" + literal(v.MaxComponents) + ")";
                otherwise
                    names = string(fieldnames(v)).';
                    parts = strings(1, numel(names));
                    for k = 1:numel(names)
                        parts(k) = names(k) + "=" + literal(v.(names(k)));
                    end
                    call = entry.Class + "(" + strjoin(parts, ", ") + ")";
            end
        end

        function call = modelCall(obj, selector, count)
            % The CV model: recipe, then the selector (if any), then PLS.
            pls = "patworks.regression.PLS(NumComponents=" + count + ")";
            parts = pls;
            if strlength(selector) > 0
                parts = selector + ", " + pls;
            end
            if ~isempty(obj.RecipeInput)
                call = "patworks.Pipeline([recipe.Steps, {" + parts + "}])";
            elseif strlength(selector) > 0
                call = "patworks.Pipeline({" + parts + "})";
            else
                call = pls;
            end
        end

        function model = makeModel(obj, selector, count)
            % The CV model modelCall writes.
            pls = patworks.regression.PLS(NumComponents=count);
            parts = {pls};
            if ~isempty(selector)
                parts = {selector, pls};
            end
            if ~isempty(obj.RecipeInput)
                model = patworks.Pipeline([obj.RecipeInput.Steps, parts]);
            elseif ~isempty(selector)
                model = patworks.Pipeline(parts);
            else
                model = pls;
            end
        end

        function tf = hasAxis(obj)
            % The data has an axis of its own (a matrix only with Axis=).
            tf = obj.InputKind ~= "matrix" || obj.HasAxis;
        end

        function key = runKey(obj, spec)
            key = obj.selectorCall(spec) + " | " + spec.NumComponents + " LVs";
        end

        function ensureRun(obj, spec)
            % Cross-validate with (and once per LV count without) the selector.
            key = char(obj.runKey(spec));
            needRun = ~isKey(obj.CVCache, key);
            needBase = ~isKey(obj.BaseCache, spec.NumComponents);
            if ~needRun && ~needBase
                return
            end
            obj.Running = true;
            obj.syncRunning();
            finish = onCleanup(@() obj.endRun());
            started = tic;
            if needBase
                model = obj.makeModel([], spec.NumComponents);
                obj.BaseCache(spec.NumComponents) = obj.crossValidateWithProgress(model, ...
                    "Without selection (" + spec.NumComponents + " LVs)", started, false);
            end
            if needRun
                model = obj.makeModel(obj.makeSelector(spec), spec.NumComponents);
                cv = obj.crossValidateWithProgress(model, spec.Name, started, true);
                masks = cellfun(@(m) getSupport(m.Steps{numel(m.Steps) - 1}), cv.FittedModels, ...
                    UniformOutput=false);
                cv.FittedModels = {};
                obj.CVCache(key) = struct('CV', cv, 'Masks', {masks}, 'Seconds', toc(started));
            end
            clear finish
        end

        function cv = crossValidateWithProgress(obj, model, label, started, keepModels)
            % crossValidate of MODEL. The window passes a factory that
            % returns MODEL: crossValidate calls it once per fold (and once
            % before them), so the status bar shows the fold and a Cancel
            % takes effect between folds. The result is the one
            % crossValidate gives MODEL itself.
            obj.Fold = 0;
            total = numel(obj.SplitsValue);
            factory = @() obj.nextFold(model, label, total, started);
            if keepModels
                cv = patworks.modelSelection.crossValidate(factory, obj.Cal, Splits=obj.SplitsValue, ...
                    ReturnModels=true, NJobs=1);
            else
                cv = patworks.modelSelection.crossValidate(factory, obj.Cal, Splits=obj.SplitsValue, NJobs=1);
            end
        end

        function model = nextFold(obj, model, label, total, started)
            obj.Fold = obj.Fold + 1;
            fold = min(total, max(1, obj.Fold - 1));   % the first call precedes the folds
            if obj.Fold > 1 && fold >= obj.CancelAtFold
                obj.CancelRequested = true;
            end
            if obj.Fold > 1 && ~isempty(obj.FoldFcn)
                feval(obj.FoldFcn, obj, fold);
            end
            if obj.CancelRequested || obj.IsClosed
                error('patworks:app:Cancelled', 'The run was cancelled.');
            end
            obj.setStatus(sprintf('Running %s: fold %d of %d · %.1f s  (Esc or Cancel stops it)', ...
                label, fold, total, toc(started)));
            if obj.hasWindow()
                drawnow;   % the Cancel button and Esc are handled here
            end
            if obj.CancelRequested || obj.IsClosed
                error('patworks:app:Cancelled', 'The run was cancelled.');
            end
        end

        function endRun(obj)
            if isvalid(obj)
                obj.Running = false;
                obj.syncRunning();
            end
        end

        function stability = stabilityOf(obj, spec, threshold)
            % selectionStability of the fold masks at THRESHOLD (cached).
            key = char(obj.runKey(spec) + sprintf(' | t=%.17g', threshold));
            if isKey(obj.StabilityCache, key)
                stability = obj.StabilityCache(key);
                return
            end
            stored = obj.CVCache(char(obj.runKey(spec)));
            masks = stored.Masks;
            splits = obj.SplitsValue;
            stability = patworks.modelSelection.selectionStability( ...
                @(~, ~, context) masks{context.ResampleIndex}, obj.StabilityData, ...
                Resamples={splits.TrainIndices}, Threshold=threshold, NJobs=1);
            obj.StabilityCache(key) = stability;
        end

        function regions = regionsOf(obj, index, threshold, runs)
            % Runs of consecutive variables selected at least THRESHOLD of
            % the time: From and To (axis values) and NumVariables.
            if nargin < 4
                runs = obj.State.Runs;
            end
            regions = table(zeros(0, 1), zeros(0, 1), zeros(0, 1), ...
                'VariableNames', ["From" "To" "NumVariables"]);
            if index < 1 || index > numel(runs)
                return
            end
            stability = obj.stabilityOf(runs(index), threshold);
            stable = reshape(stability.StableIndices, 1, []);
            if isempty(stable)
                return
            end
            axisValues = double(stability.XAxis);
            breaks = [0, find(diff(stable) > 1), numel(stable)];
            count = numel(breaks) - 1;
            from = zeros(count, 1);
            to = zeros(count, 1);
            sizes = zeros(count, 1);
            for k = 1:count
                members = stable(breaks(k) + 1:breaks(k + 1));
                ends = axisValues(members([1 end]));
                from(k) = min(ends);
                to(k) = max(ends);
                sizes(k) = numel(members);
            end
            regions = table(from, to, sizes, 'VariableNames', ["From" "To" "NumVariables"]);
        end

        function accept(obj, kind)
            obj.mustBeIdle();
            index = obj.State.Selected;
            if index == 0
                error('patworks:app:NoRun', 'Run a selector first, then accept its selection.');
            end
            candidate = obj.State;
            candidate.Accepted = struct('Kind', string(kind), 'Run', index, 'Threshold', 0);
            action = "Accepted run " + index + " (" + obj.State.Runs(index).Name + ") as a selector step";
            if kind == "ranges"
                candidate.Accepted.Threshold = obj.State.Threshold;
                regions = obj.regionsOf(index, obj.State.Threshold);
                action = "Accepted " + height(regions) + " fixed ranges of run " + index;
            end
            obj.transact(action, candidate);
        end

        function mustBeIdle(obj)
            if obj.Running
                error('patworks:app:Busy', 'A run is in progress: wait for it, or press Cancel (Esc).');
            end
        end

        function redrawAfterReject(obj)
            if obj.hasWindow()
                obj.draw();
            end
        end

        % ---- window -------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            side.RowHeight = {2 * row, heading, row, 'fit', heading, row, row, heading, '1x', row};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;

            obj.UI.Summary = uilabel(side, 'Text', obj.summaryText(), 'Tooltip', obj.summaryText(), ...
                'FontColor', T.MutedText, 'WordWrap', 'on', 'VerticalAlignment', 'top', 'Tag', 'Summary');
            T.heading(side, 'Selector');
            pickRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.Selector = uidropdown(pickRow, 'Tag', 'Selector', 'Items', {'VIP'}, ...
                'Tooltip', 'Selector of the next run (fitted inside every training fold)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setSelector(source.Value)));
            obj.UI.ShowAll = uicheckbox(pickRow, 'Text', 'More', 'Tag', 'ShowAll', ...
                'Tooltip', 'List every selector, not only VIP, iPLS, CARS and MC-UVE', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showAllSelectors(source.Value)));
            obj.Form = patworks.app.internal.SettingsForm(side, ...
                Callback=@(name, value) obj.guarded(@() obj.onOptionEdited(name, value)));
            obj.own(obj.Form);

            T.heading(side, 'Cross-validation');
            lvRow = uigridlayout(side, [1 2], 'ColumnWidth', {120, '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            uilabel(lvRow, 'Text', 'PLS LVs', 'FontColor', T.Text, ...
                'Tooltip', 'LVs of the PLS model whose CV error is compared with and without the selection');
            obj.UI.Components = uispinner(lvRow, 'Limits', [1 50], 'Step', 1, 'Tag', 'NumComponents', ...
                'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d', 'Value', obj.State.NumComponents, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setNumComponents(source.Value)));
            runRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 80}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.Run = uibutton(runRow, 'Text', 'Run in CV folds', 'Tag', 'Run', ...
                'Tooltip', 'Fit the selector inside every training fold (R); this can take a while', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.run()));
            obj.UI.Cancel = uibutton(runRow, 'Text', 'Cancel', 'Tag', 'Cancel', 'Enable', 'off', ...
                'Tooltip', 'Stop the run at the next fold (Esc)', 'Interruptible', 'off', ...
                'ButtonPushedFcn', @(~, ~) obj.cancel());

            T.heading(side, 'Runs');
            obj.UI.RunList = uilistbox(side, 'Tag', 'RunList', 'Items', {}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.selectRun(source.Value)));
            obj.UI.Remove = uibutton(side, 'Text', 'Remove run', 'Tag', 'RemoveRun', 'Enable', 'off', ...
                'Tooltip', 'Remove the shown run (Delete); undo brings it back without running again', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.removeRun(obj.State.Selected)));

            obj.buildPlots();
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            plots = obj.Layout.Plots;
            % Upper: the mean spectrum and the selection frequency, half the
            % height each, on one axis. Lower: the runs compared (CV error,
            % or the selection of every run as a heat map, with rows of at
            % about 16 px, MaxStripRows at once) and the proposed regions.
            plots.RowHeight = {'1x', 250};
            plots.ColumnWidth = {'1x'};
            stack = obj.plotStack(2);
            stack.Parent.Layout.Row = 1;
            stack.Parent.Layout.Column = 1;
            cal = obj.Cal;
            % The axis the selectors select on: after the recipe.
            onAxis = obj.StabilityData;
            axisValues = double(onAxis.Axis);
            label = string(onAxis.axisLabel());
            reverse = patworks.app.internal.SpectraView.isWavenumber(label);
            signal = "Intensity (a.u.)";
            if isfield(cal.Info, 'SignalLabel')
                signal = string(cal.Info.SignalLabel);
            end

            spectrum = nexttile(stack);
            frequency = nexttile(stack);
            [strips, obj.UI.RunsArea] = obj.buildStripAxes();
            stacked = [spectrum, frequency, strips];
            for ax = stacked
                hold(ax, 'on');
                T.styleAxes(ax, "spectral");
                patworks.app.internal.nativeNavigation(ax);   % MATLAB's toolbar and default zoom and pan
                ax.TitleHorizontalAlignment = 'left';
                if reverse
                    ax.XDir = 'reverse';
                end
                ax.XAxis.LimitsChangedFcn = @(source, ~) obj.followRange(source);
                ax.ButtonDownFcn = @(~, ~) obj.onAxesPress();
            end
            set(spectrum, 'XTickLabel', {});
            full = [min(axisValues), max(axisValues)];
            if full(2) <= full(1)
                full = full(1) + [-0.5 0.5];
            end
            obj.Plots.FullRange = full;

            % Title, info line and labels say what is drawn; they are set
            % once here (the recipe is fixed while the window is open).
            [heading, info, signal, entry] = obj.spectrumLabels(signal);
            title(spectrum, heading, info, 'FontSize', T.points(T.FontSize), 'Color', T.Text);
            spectrum.Title.Tag = 'SpectrumTitle';
            if strlength(info) > 0
                set(spectrum.Subtitle, 'Color', T.MutedText, 'FontWeight', 'normal', 'FontSize', T.points(11));
            end
            ylabel(spectrum, signal);
            spectrum.Tag = 'SpectrumAxes';
            meanLine = plot(spectrum, axisValues, obj.MeanSpectrum, 'Color', S.DatasetColors.train, ...
                'LineWidth', S.LineWidth, 'Tag', 'MeanSpectrum', ...
                'DisplayName', entry, 'HitTest', 'off');
            % Fixed y range: the proposed-region bands span it.
            low = min(obj.MeanSpectrum);
            high = max(obj.MeanSpectrum);
            pad = 0.06 * max(high - low, eps(max(abs([low high 1]))));
            spectrum.YLim = [low - pad, high + pad];
            green = hex(S.DatasetColors.val);
            regionKey = patch(spectrum, NaN, NaN, green, 'FaceAlpha', 0.18, ...
                'EdgeColor', 'none', 'DisplayName', 'Proposed regions', 'Tag', 'RegionKey', ...
                'HitTest', 'off');
            obj.Plots.SpectrumBands = patch(spectrum, NaN(4, 1), NaN(4, 1), green, 'FaceAlpha', 0.18, ...
                'EdgeColor', 'none', 'HitTest', 'off', 'Tag', 'RegionBands');
            uistack(obj.Plots.SpectrumBands, 'bottom');
            obj.Plots.SpectrumLegend = legend(spectrum, [meanLine, regionKey], 'Location', 'northoutside', ...
                'Orientation', 'horizontal', 'AutoUpdate', 'off', 'FontName', S.FontName, ...
                'NumColumns', 2);   % one row, at any width
            patworks.plotting.internal.enableInteractiveLegend(obj.Plots.SpectrumLegend);
            T.styleLegend(obj.Plots.SpectrumLegend, obj.Plots.SpectrumLegend.FontSize);

            ylabel(frequency, 'Frequency');
            xlabel(frequency, label);
            frequency.Tag = 'FrequencyAxes';
            % Title and info line as text the tiled layout does not measure
            % (TileHeader): the info line changes with every run, and a
            % measured subtitle that changed while a hidden window got its
            % first size left the stack laid out differently from a
            % resized window.
            obj.Plots.FrequencyHeader = patworks.app.internal.TileHeader(frequency, ...
                Title="Selection frequency over the CV training folds", Tag="Frequency");
            % The legend sits inside the plot, in the headroom above 1 that
            % no frequency reaches: a legend outside the axes is measured
            % by the tiled layout (the TileHeader rule, PHASE3_STATUS
            % section 7). Its two texts never change (syncStack). A little
            % room below 0: the label "0" ran into the first one of the
            % x axis.
            frequency.YLim = [-0.06 1.25];
            frequency.YTick = [0 0.5 1];
            frequency.YLimitMethod = 'tight';
            accent = T.Accent;
            obj.Plots.FrequencyBands = patch(frequency, NaN(4, 1), NaN(4, 1), green, 'FaceAlpha', 0.18, ...
                'EdgeColor', 'none', 'HitTest', 'off', 'Tag', 'RegionBands');
            obj.Plots.Area = patch(frequency, NaN, NaN, accent, 'FaceAlpha', 0.35, 'EdgeColor', accent, ...
                'LineWidth', 1, 'Tag', 'FrequencyArea', 'DisplayName', 'Selection frequency', 'HitTest', 'off');
            obj.Plots.ThresholdLine = plot(frequency, full, [1 1] * obj.State.Threshold, '--', ...
                'Color', hex(S.ThresholdColor), 'LineWidth', 1.25, 'Tag', 'ThresholdLine', ...
                'DisplayName', 'Frequency limit', 'HitTest', 'off');   % not the Threshold of a selector
            obj.Plots.FrequencyLegend = legend(frequency, [obj.Plots.Area, obj.Plots.ThresholdLine], ...
                'Location', 'north', 'Orientation', 'horizontal', 'AutoUpdate', 'off', ...
                'FontName', S.FontName, 'NumColumns', 2, ...
                'Box', 'off', 'Color', 'none');
            T.styleLegend(obj.Plots.FrequencyLegend, S.LegendFontSize - 1, [20 10]);
            obj.Plots.Prompt = text(frequency, 0.5, 0.5, '', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center', 'FontName', T.FontName, 'FontSize', T.points(T.FontSize), ...
                'Color', T.MutedText, 'HitTest', 'off', 'Tag', 'FrequencyPrompt');

            strips.Tag = 'StripAxes';
            strips.YDir = 'reverse';
            strips.YGrid = 'off';
            strips.TickLabelInterpreter = 'tex';
            xlabel(strips, label);
            strips.TitleHorizontalAlignment = 'left';
            title(strips, "Selection frequency of every run", " ", 'FontSize', T.points(T.FontSize), 'Color', T.Text);
            set(strips.Subtitle, 'Color', T.MutedText, 'FontWeight', 'normal', 'FontSize', T.points(11));
            obj.Plots.Strips = patch(strips, 'Faces', zeros(0, 4), 'Vertices', zeros(0, 2), ...
                'FaceVertexCData', zeros(0, 1), 'FaceColor', 'flat', 'EdgeColor', 'none', ...
                'Tag', 'FrequencyStrips', 'ButtonDownFcn', @(~, ~) obj.onStripPress());
            obj.Plots.StripFrame = plot(strips, NaN, NaN, 'Color', T.Selection, 'LineWidth', 1.5, ...
                'Tag', 'StripFrame', 'HitTest', 'off');
            obj.Plots.StripPrompt = text(strips, 0.5, 0.5, '', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center', 'FontName', T.FontName, 'FontSize', T.points(T.FontSize), ...
                'Color', T.MutedText, 'HitTest', 'off', 'Tag', 'StripPrompt');
            obj.Plots.StripRows = zeros(1, 0);
            % Beside the heat map, the only view coloured by it (not beside
            % the spectrum and the frequency plot).
            obj.Plots.Scale = patworks.app.internal.ColorScale(strips, [0 1], "Selection frequency", ...
                Tag="FrequencyScale", Tile="east");
            obj.own(obj.Plots.Scale);
            obj.Plots.Spectrum = spectrum;
            obj.Plots.Frequency = frequency;
            obj.Plots.StripAxes = strips;
            obj.Plots.All = stacked;
            obj.setLimits(full);

            % Bottom row: the CV error (left) and the proposed regions (right).
            bottom = obj.UI.Bottom;
            holder = uipanel(obj.UI.CompareArea, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'CVArea');
            holder.Layout.Row = 2;
            holder.Layout.Column = 1;
            obj.UI.CVArea = holder;
            cvLayout = tiledlayout(holder, 1, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            cvAxes = nexttile(cvLayout);
            hold(cvAxes, 'on');
            T.styleAxes(cvAxes, "scatter");
            patworks.app.internal.nativeNavigation(cvAxes);   % MATLAB's toolbar and default zoom and pan
            cvAxes.Tag = 'CVAxes';
            cvAxes.YDir = 'reverse';
            cvAxes.YGrid = 'off';
            cvAxes.TitleHorizontalAlignment = 'left';
            title(cvAxes, "CV error on the same " + numel(obj.SplitsValue) + " folds", ...
                'FontSize', T.points(T.FontSize), 'Color', T.Text);
            unit = string(cal.responseLabel(1));
            xlabel(cvAxes, "RMSE · " + unit);
            obj.Plots.FoldDots = plot(cvAxes, NaN, NaN, 'LineStyle', 'none', 'Marker', S.DatasetMarkers.train, ...
                'MarkerSize', 6, 'MarkerFaceColor', S.DatasetColors.train, 'MarkerEdgeColor', 'w', ...
                'Tag', 'FoldDots', 'DisplayName', 'Fold RMSE');
            obj.Plots.Pooled = plot(cvAxes, NaN, NaN, 'LineStyle', 'none', 'Marker', '|', ...
                'MarkerSize', 18, 'LineWidth', 2.5, 'Color', T.Selection, 'Tag', 'PooledRMSECV', ...
                'DisplayName', 'RMSECV (pooled)');
            uistack(obj.Plots.FoldDots, 'top');   % the bar is longer: both show at one value
            obj.Plots.CVLegend = legend(cvAxes, [obj.Plots.FoldDots, obj.Plots.Pooled], ...
                'Location', 'northoutside', 'Orientation', 'horizontal', 'AutoUpdate', 'off', ...
                'FontName', S.FontName);
            T.styleLegend(obj.Plots.CVLegend, S.LegendFontSize);
            obj.Plots.CVLabels = gobjects(0);
            obj.Plots.CVPrompt = text(cvAxes, 0.5, 0.5, 'Run a selector to compare', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center', 'FontName', T.FontName, 'FontSize', T.points(T.FontSize), ...
                'Color', T.MutedText, 'Tag', 'CVPrompt');
            obj.Plots.CV = cvAxes;

            panel = uigridlayout(bottom, [5 2], 'RowHeight', {T.HeadingHeight - 8, T.RowHeight, '1x', T.RowHeight, 'fit'}, ...
                'ColumnWidth', {'1x', '1x'}, 'Padding', [0 0 0 0], 'RowSpacing', T.Spacing / 2, ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background, 'Tag', 'RegionPanel');
            panel.Layout.Row = 1;
            panel.Layout.Column = 2;
            obj.UI.RegionHeading = T.heading(panel, 'Proposed regions');
            place(obj.UI.RegionHeading, 1, [1 2]);
            thresholdRow = uigridlayout(panel, [1 3], 'ColumnWidth', {'fit', 64, '1x'}, ...
                'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background);
            place(thresholdRow, 2, [1 2]);
            uilabel(thresholdRow, 'Text', 'Frequency ≥', 'FontColor', T.Text);
            obj.UI.Threshold = uispinner(thresholdRow, 'Limits', [0 1], 'Step', 0.05, ...
                'ValueDisplayFormat', '%.2f', 'Value', obj.State.Threshold, 'Tag', 'Threshold', ...
                'Tooltip', 'Propose the variables selected in at least this share of the training folds', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setThreshold(source.Value)));
            obj.UI.Dismiss = uibutton(thresholdRow, 'Text', 'Dismiss', 'Tag', 'Dismiss', ...
                'Tooltip', 'Hand back no selection', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.dismiss()));
            obj.UI.RegionList = uilistbox(panel, 'Items', {}, 'Tag', 'RegionList');
            place(obj.UI.RegionList, 3, [1 2]);
            obj.UI.AcceptSelector = uibutton(panel, 'Text', 'Accept as step', 'Tag', 'AcceptSelector', ...
                'Tooltip', ['Append the selector to the recipe: it is refitted in every fold ' ...
                'wherever the recipe is used (leak-free)'], ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.acceptAsSelector()));
            place(obj.UI.AcceptSelector, 4, 1);
            obj.UI.AcceptRanges = uibutton(panel, 'Text', 'Accept as ranges', 'Tag', 'AcceptRanges', ...
                'Tooltip', ['Keep these regions as fixed ranges (chosen with every calibration ' ...
                'sample: a CV on them is optimistic)'], ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.acceptAsRanges()));
            place(obj.UI.AcceptRanges, 4, 2);
            obj.UI.DecisionLabel = uilabel(panel, 'Text', '', 'FontColor', T.MutedText, ...
                'FontSize', T.StatusFontSize, 'WordWrap', 'on', 'Tag', 'DecisionLabel');
            place(obj.UI.DecisionLabel, 5, [1 2]);
        end

        function [strips, area] = buildStripAxes(obj)
            % The bottom row: the runs compared (left: CV error, or the
            % selection frequency of every run as a heat map, chosen above
            % it) and the proposed regions (right, 280 px: its buttons fit
            % a 1024 px window). Returns the heat map axes and its panel.
            T = patworks.app.internal.AppTheme;
            bottom = uigridlayout(obj.Layout.Plots, [1 2], 'ColumnWidth', {'1x', 280}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background);
            bottom.Layout.Row = 2;
            bottom.Layout.Column = 1;
            obj.UI.Bottom = bottom;
            compare = uigridlayout(bottom, [2 1], 'RowHeight', {T.RowHeight, '1x'}, 'Padding', [0 0 0 0], ...
                'RowSpacing', T.Spacing / 2, 'BackgroundColor', T.Background, 'Tag', 'CompareArea');
            compare.Layout.Row = 1;
            compare.Layout.Column = 1;
            obj.UI.CompareArea = compare;
            switchRow = uigridlayout(compare, [1 3], 'ColumnWidth', {'fit', 170, '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background);
            switchRow.Layout.Row = 1;
            uilabel(switchRow, 'Text', 'Compare the runs by', 'FontColor', T.Text);
            obj.UI.Compare = uidropdown(switchRow, 'Tag', 'CompareKind', ...
                'Items', {'CV error', 'Selection per run'}, 'ItemsData', {'cv', 'runs'}, ...
                'Value', char(obj.Comparison), ...
                'Tooltip', ['Lower plot: the CV error of every run, or the selection frequency of ' ...
                'every run as a heat map, one readable row each (V)'], ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showComparison(source.Value)));
            area = uipanel(compare, 'BorderType', 'none', 'BackgroundColor', T.Background, ...
                'Tag', 'RunsArea', 'Visible', 'off');
            area.Layout.Row = 2;
            area.Layout.Column = 1;
            layout = tiledlayout(area, 1, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            strips = nexttile(layout);
        end

        function [heading, info, signal, entry] = spectrumLabels(obj, signal)
            % What the spectrum plot shows: the raw mean, or the mean after
            % the recipe fitted on the calibration rows (on its axis).
            count = obj.Cal.NumSamples;
            if isempty(obj.RecipeInput)
                heading = "Mean calibration spectrum";
                info = "";
                entry = "Calibration mean · " + count;
                return
            end
            heading = "Mean calibration spectrum after the recipe";
            info = strjoin(obj.recipeNames(), " → ") + ", fitted on the " + count + " calibration rows";
            left = obj.CentringLeftOut;
            if ~isempty(left)
                % The centring steps make the mean 0; they are left out.
                heading = "Mean calibration spectrum after the recipe, without centring";
                info = info + " · mean without " + strjoin(left, ", ") + " (centring sets every variable's mean to 0)";
            end
            before = obj.Cal.NumVariables;
            after = numel(obj.MeanSpectrum);
            if after ~= before
                info = info + " · " + before + " → " + after + " variables";
            elseif obj.AxisChanged
                info = info + " · resampled axis";
            end
            entry = "Calibration mean after the recipe · " + count;
            if isempty(left)
                signal = "After the recipe (" + signal + ")";
            else
                signal = "After the recipe without " + strjoin(left, ", ") + " (" + signal + ")";
                entry = "Calibration mean without " + strjoin(left, ", ") + " · " + count;
            end
        end

        function names = recipeNames(obj)
            % Short class names of the recipe steps.
            names = strings(1, numel(obj.RecipeInput.Steps));
            for k = 1:numel(names)
                names(k) = string(regexprep(class(obj.RecipeInput.Steps{k}), '.*\.', ''));
            end
        end

        function text = summaryText(obj)
            cal = obj.Cal;
            text = cal.NumSamples + " calibration spectra × " + cal.NumVariables + " variables · " + ...
                string(cal.responseLabel(1));
            if strlength(cal.Name) > 0
                text = cal.Name + " · " + text;
            end
            folds = numel(obj.SplitsValue) + " folds";
            if obj.SplitsGiven
                folds = folds + " (given)";
            elseif obj.SplitsGrouped
                folds = folds + " (venetian, by SampleID)";
            else
                folds = folds + " (venetian)";
            end
            recipe = "no recipe";
            if ~isempty(obj.RecipeInput)
                recipe = "recipe " + strjoin(obj.recipeNames(), " → ");
            end
            text = text + newline + folds + " · " + recipe;
        end

        function syncSidebar(obj)
            library = obj.Library;
            shown = library([library.Group] == "Common" | obj.ShowAll);
            items = [shown.Name];
            draft = obj.State.Draft;
            if ~ismember(draft.Name, items)
                items(end+1) = draft.Name;
            end
            if ~isequal(items, obj.DrawnItems.Selector)
                obj.UI.Selector.Items = cellstr(items);
                obj.DrawnItems.Selector = items;
            end
            if ~strcmp(obj.UI.Selector.Value, draft.Name)
                obj.UI.Selector.Value = char(draft.Name);
            end
            obj.UI.ShowAll.Value = obj.ShowAll;
            entry = obj.lookup(draft.Name);
            obj.Form.show(draft.Name, entry.Options, draft.Values);
            if obj.UI.Components.Value ~= obj.State.NumComponents
                obj.UI.Components.Value = obj.State.NumComponents;
            end
            runs = obj.State.Runs;
            labels = strings(1, numel(runs));
            for k = 1:numel(runs)
                stored = obj.CVCache(char(obj.runKey(runs(k))));
                labels(k) = sprintf('%d  %s · %d LVs · RMSECV %.3g · %.1f s', k, runs(k).Name, ...
                    runs(k).NumComponents, stored.CV.Score, stored.Seconds);
            end
            % The settings of the shown run: in the list's tooltip.
            tip = 'Runs: click one to show it (↑ ↓); its settings show here';
            if obj.State.Selected > 0
                shown = runs(obj.State.Selected);
                tip = char(shown.Name + ": " + settingsText(shown.Values));
            end
            obj.UI.RunList.Tooltip = tip;
            if ~isequal(labels, obj.DrawnItems.Runs)
                if isempty(labels)
                    set(obj.UI.RunList, 'Items', {}, 'ItemsData', []);
                else
                    set(obj.UI.RunList, 'Items', cellstr(labels), 'ItemsData', 1:numel(labels));
                end
                obj.DrawnItems.Runs = labels;
            end
            if ~isempty(runs)
                if obj.State.Selected > 0
                    obj.UI.RunList.Value = obj.State.Selected;
                else
                    obj.UI.RunList.Value = {};
                end
            end
            obj.syncRunning();
        end

        function syncRunning(obj)
            if ~obj.hasWindow() || ~isfield(obj.UI, 'Run')
                return
            end
            idle = ~obj.Running;
            obj.showRunning(obj.Running);
            obj.UI.Run.Enable = matlab.lang.OnOffSwitchState(idle);
            obj.UI.Cancel.Enable = matlab.lang.OnOffSwitchState(obj.Running);
            obj.UI.Remove.Enable = matlab.lang.OnOffSwitchState(idle && obj.State.Selected > 0);
            % No undo or redo while a run is in progress (its commit would
            % silently revert it).
            set(findall(obj.Figure, 'Tag', 'Undo'), 'Enable', matlab.lang.OnOffSwitchState(idle && obj.CanUndo));
            set(findall(obj.Figure, 'Tag', 'Redo'), 'Enable', matlab.lang.OnOffSwitchState(idle && obj.CanRedo));
        end

        function syncStack(obj)
            runs = obj.State.Runs;
            selected = obj.State.Selected;
            threshold = obj.State.Threshold;
            obj.Plots.ThresholdLine.YData = [1 1] * threshold;
            prompt = "";
            if isempty(runs)
                prompt = "Press Run: the selector is fitted in each of the " + ...
                    numel(obj.SplitsValue) + " training folds";
            elseif selected == 0
                prompt = "Click a run in the list (or a row of the heat map) to show its frequencies";
            end
            obj.Plots.Prompt.String = prompt;
            if selected > 0
                stability = obj.stabilityOf(runs(selected), threshold);
                [x, y] = stepOutline(double(stability.XAxis), stability.SelectionFrequency);
                % The legend keeps the two names it was made with, and stays
                % on from the first frame: after a new text in a legend
                % that was already drawn, its entries were drawn over each
                % other. The info line names the selector and the threshold.
                set(obj.Plots.Area, 'XData', x, 'YData', y);
                subtitle = sprintf('%s · %d LVs · selected in ≥ %s of %d folds: %d variables', ...
                    runs(selected).Name, runs(selected).NumComponents, percent(threshold), ...
                    stability.SuccessfulResamples, numel(stability.StableIndices));
                setInfo(obj.Plots.FrequencyHeader, string(subtitle));
            else
                set(obj.Plots.Area, 'XData', NaN, 'YData', NaN);
                setInfo(obj.Plots.FrequencyHeader, "");
            end

            % Proposed regions: bands behind the spectrum and the frequency
            % (half a variable wider on each side, so one variable shows).
            regions = obj.regionsOf(selected, threshold);
            half = 0.5 * spacing(obj.StabilityData.Axis);
            from = reshape(regions.From, 1, []) - half;
            to = reshape(regions.To, 1, []) + half;
            x = NaN(4, 1);
            if ~isempty(from)
                x = [from; to; to; from];
            end
            for target = [obj.Plots.SpectrumBands, obj.Plots.FrequencyBands]
                limits = target.Parent.YLim;
                y = repmat([limits(1); limits(1); limits(2); limits(2)], 1, size(x, 2));
                set(target, 'XData', x, 'YData', y);
            end

            obj.syncStrips();
        end

        function syncComparison(obj)
            % The lower plot shown: the CV error or the heat map of the runs.
            runsShown = obj.Comparison == "runs";
            obj.UI.RunsArea.Visible = matlab.lang.OnOffSwitchState(runsShown);
            obj.UI.CVArea.Visible = matlab.lang.OnOffSwitchState(~runsShown);
            if ~strcmp(obj.UI.Compare.Value, obj.Comparison)
                obj.UI.Compare.Value = char(obj.Comparison);
            end
        end

        function syncStrips(obj)
            % The heat map: one row per run, a quad per variable coloured
            % by its frequency. At most MaxStripRows rows: the last ones,
            % or from the shown run when it is earlier; the info line says
            % which, so no row is ever squeezed below a readable height.
            runs = obj.State.Runs;
            selected = obj.State.Selected;
            threshold = obj.State.Threshold;
            count = numel(runs);
            shown = 1:count;
            if count > obj.MaxStripRows
                first = count - obj.MaxStripRows + 1;
                if selected > 0 && selected < first
                    first = selected;
                end
                shown = first:first + obj.MaxStripRows - 1;
            end
            vertices = zeros(0, 2);
            faces = zeros(0, 4);
            colours = zeros(0, 1);
            names = strings(1, numel(shown));
            for at = 1:numel(shown)
                k = shown(at);
                stability = obj.stabilityOf(runs(k), threshold);
                [v, f] = stripQuads(double(stability.XAxis), at);
                faces = [faces; f + size(vertices, 1)]; %#ok<AGROW>
                vertices = [vertices; v]; %#ok<AGROW>
                colours = [colours; stability.SelectionFrequency(:)]; %#ok<AGROW>
                names(at) = k + " " + runs(k).Name;
                if k == selected
                    names(at) = "\bf" + names(at);
                end
            end
            obj.Plots.StripRows = shown;
            set(obj.Plots.Strips, 'Faces', faces, 'Vertices', vertices, 'FaceVertexCData', colours);
            strips = obj.Plots.StripAxes;
            if isempty(runs)
                set(strips, 'YTick', [], 'YLim', [0.5 1.5]);
                info = " ";
                obj.Plots.StripPrompt.String = "Press Run: each run gets a row here";
            else
                set(strips, 'YTick', 1:numel(shown), 'YTickLabel', cellstr(names), ...
                    'YLim', [0.5, numel(shown) + 0.5]);
                info = "Click a row to show that run";
                if numel(shown) < count
                    % Short: it must fit the heat map at 1024 px.
                    info = sprintf('Runs %d–%d of %d · ↑ ↓ for others', shown(1), shown(end), count);
                end
                obj.Plots.StripPrompt.String = "";
            end
            strips.Subtitle.String = info;
            at = find(shown == selected, 1);
            if ~isempty(at)
                stability = obj.stabilityOf(runs(selected), threshold);
                ends = double(stability.XAxis([1 end]));
                set(obj.Plots.StripFrame, 'XData', ends([1 2 2 1 1]), ...
                    'YData', at + [-0.5 -0.5 0.5 0.5 -0.5]);
            else
                set(obj.Plots.StripFrame, 'XData', NaN, 'YData', NaN);
            end
        end

        function syncCV(obj)
            runs = obj.State.Runs;
            ax = obj.Plots.CV;
            delete(obj.Plots.CVLabels(isgraphics(obj.Plots.CVLabels)));
            obj.Plots.CVLabels = gobjects(0);
            obj.Plots.CVPrompt.Visible = matlab.lang.OnOffSwitchState(isempty(runs));
            obj.Plots.CVLegend.Visible = matlab.lang.OnOffSwitchState(~isempty(runs));
            if isempty(runs)
                set([obj.Plots.FoldDots, obj.Plots.Pooled], 'XData', NaN, 'YData', NaN);
                set(ax, 'YTick', [], 'YLim', [0.5 1.5]);
                return
            end
            % Rows: each LV count without selection, then every run.
            counts = unique([runs.NumComponents], 'stable');
            labels = strings(1, 0);
            results = {};
            for count = counts
                labels(end+1) = "No selection · " + count + " LVs"; %#ok<AGROW>
                results{end+1} = obj.BaseCache(count); %#ok<AGROW>
            end
            for k = 1:numel(runs)
                labels(end+1) = k + " " + runs(k).Name + " · " + runs(k).NumComponents + " LVs"; %#ok<AGROW>
                stored = obj.CVCache(char(obj.runKey(runs(k))));
                results{end+1} = stored.CV; %#ok<AGROW>
            end
            if obj.State.Selected > 0
                index = numel(counts) + obj.State.Selected;
                labels(index) = "\bf" + labels(index);
            end
            dotsX = zeros(1, 0);
            dotsY = zeros(1, 0);
            pooled = zeros(1, numel(results));
            for k = 1:numel(results)
                scores = reshape(results{k}.FoldScores, 1, []);
                dotsX = [dotsX, scores]; %#ok<AGROW>
                % Every fold at a height of its own, two folds that follow
                % each other in value at least two steps apart: dots of close
                % values lie beside each other, not on each other. A single
                % fold is in the middle.
                count = numel(scores);
                [~, order] = sort(scores);
                heights = zeros(1, count);
                heights(order) = [2:2:count, 1:2:count];
                dotsY = [dotsY, k + 0.44 / max(count - 1, 1) * (heights - (count + 1) / 2)]; %#ok<AGROW>
                pooled(k) = results{k}.Score;
            end
            set(obj.Plots.FoldDots, 'XData', dotsX, 'YData', dotsY);
            set(obj.Plots.Pooled, 'XData', pooled, 'YData', 1:numel(results));
            set(ax, 'YTick', 1:numel(results), 'YTickLabel', cellstr(labels), ...
                'YLim', [min(0.5, 0.6 - 0.12 * numel(results)), numel(results) + 0.5]);   % room for the first value
            ax.TickLabelInterpreter = 'tex';
            T = patworks.app.internal.AppTheme;
            labelsDrawn = gobjects(1, numel(results));
            for k = 1:numel(results)
                labelsDrawn(k) = text(ax, pooled(k), k - 0.32, sprintf('%.3g', pooled(k)), ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
                    'FontName', T.FontName, 'FontSize', T.points(10), 'Color', T.Text, 'HitTest', 'off', ...
                    'Tag', 'PooledLabel');
            end
            obj.Plots.CVLabels = labelsDrawn;
        end

        function syncRegions(obj)
            T = patworks.app.internal.AppTheme;
            runs = obj.State.Runs;
            selected = obj.State.Selected;
            heading = "Proposed regions";
            if selected > 0
                heading = heading + " · run " + selected + " " + runs(selected).Name;
            end
            obj.UI.RegionHeading.Text = heading;
            if obj.UI.Threshold.Value ~= obj.State.Threshold
                obj.UI.Threshold.Value = obj.State.Threshold;
            end
            regions = obj.regionsOf(selected, obj.State.Threshold);
            unit = string(obj.Cal.AxisUnits);
            items = strings(1, height(regions));
            for k = 1:height(regions)
                items(k) = regionText(regions.From(k), regions.To(k), unit, regions.NumVariables(k));
            end
            if isempty(items) && selected > 0
                items = "None selected that often: lower the threshold";
            end
            if ~isequal(items, obj.DrawnItems.Regions)
                obj.UI.RegionList.Items = cellstr(items);
                obj.DrawnItems.Regions = items;
            end
            hasRun = selected > 0 && obj.Running == false;
            obj.UI.AcceptSelector.Enable = matlab.lang.OnOffSwitchState(hasRun);
            obj.UI.AcceptRanges.Enable = matlab.lang.OnOffSwitchState(hasRun && height(regions) > 0);
            obj.UI.Dismiss.Enable = matlab.lang.OnOffSwitchState(~isempty(runs));
            accepted = obj.State.Accepted;
            switch accepted.Kind
                case "selector"
                    note = "Accepted: run " + accepted.Run + " (" + runs(accepted.Run).Name + ...
                        ") as a recipe step, refitted in every fold.";
                    color = T.Text;
                case "ranges"
                    chosen = obj.regionsOf(accepted.Run, accepted.Threshold);
                    note = "Accepted: " + height(chosen) + " fixed ranges of run " + accepted.Run + ...
                        ". Chosen with all calibration samples: a CV on them is optimistic.";
                    color = T.Error;
                case "dismissed"
                    note = "Dismissed: no selection is handed back.";
                    color = T.MutedText;
                otherwise
                    note = "Nothing accepted: proposals are never applied by themselves.";
                    color = T.MutedText;
            end
            set(obj.UI.DecisionLabel, 'Text', note, 'FontColor', color, 'Tooltip', note);
        end

        function setLimits(obj, limits)
            obj.Linking = true;
            cleanup = onCleanup(@() obj.endLinking());
            set(obj.Plots.All, 'XLim', limits);
            clear cleanup
        end

        function endLinking(obj)
            if isvalid(obj)
                obj.Linking = false;
            end
        end

        function followRange(obj, source)
            % Pan or zoom in one stacked plot moves the others.
            if obj.Linking || ~isvalid(obj)
                return
            end
            others = obj.Plots.All(obj.Plots.All ~= source.Parent);
            if any(arrayfun(@(a) ~isequal(a.XLim, source.Limits), others))
                obj.setLimits(source.Limits);
            end
        end

        function onAxesPress(obj)
            % Double-click resets the view.
            if obj.hasWindow() && strcmp(obj.Figure.SelectionType, 'open')
                obj.guarded(@() obj.resetView());
            end
        end

        function onStripPress(obj)
            point = obj.Plots.StripAxes.CurrentPoint;
            at = round(point(1, 2));
            shown = obj.Plots.StripRows;
            if at >= 1 && at <= numel(shown)
                obj.clickStrip(shown(at));
            end
        end

        function clickStrip(obj, index)
            if index >= 1 && index <= numel(obj.State.Runs)
                obj.guarded(@() obj.selectRun(index));
            end
        end

        function onOptionEdited(obj, name, value)
            obj.Form.clearError();
            try
                obj.setOption(name, value);
            catch problem
                obj.Form.showError(string(problem.message), name, value);
                rethrow(problem);
            end
        end
    end

    methods (Hidden)
        function simulateStripClick(obj, index)
            %simulateStripClick - Act as a click on strip INDEX (for tests)
            obj.clickStrip(index);
        end
    end
end

% ---- local functions ---------------------------------------------------

function runs = emptyRuns()
    runs = repmat(struct('Name', "", 'Values', struct(), 'NumComponents', 0), 1, 0);
end

function place(component, rowIndex, columns)
    component.Layout.Row = rowIndex;
    component.Layout.Column = columns;
end

function rgb = hex(code)
    code = char(code);
    rgb = [hex2dec(code(2:3)), hex2dec(code(4:5)), hex2dec(code(6:7))] / 255;
end

function value = spacing(axisValues)
    steps = abs(diff(double(axisValues)));
    value = 1;
    if ~isempty(steps)
        value = median(steps);
    end
end

function [x, y] = stepOutline(axisValues, frequency)
    % A filled step outline: each variable a flat bar between the
    % midpoints to its neighbours, closed along zero.
    [left, right] = edges(axisValues);
    x = reshape([left; right], 1, []);
    y = reshape([frequency(:).'; frequency(:).'], 1, []);
    x = [x(1), x, x(end)];
    y = [0, y, 0];
end

function [left, right] = edges(axisValues)
    axisValues = reshape(double(axisValues), 1, []);
    if numel(axisValues) == 1
        left = axisValues - 0.5;
        right = axisValues + 0.5;
        return
    end
    middle = (axisValues(1:end-1) + axisValues(2:end)) / 2;
    left = [axisValues(1) - (middle(1) - axisValues(1)), middle];
    right = [middle, axisValues(end) + (axisValues(end) - middle(end))];
end

function [vertices, faces] = stripQuads(axisValues, level)
    [left, right] = edges(axisValues);
    count = numel(left);
    low = level - 0.4;
    high = level + 0.4;
    vertices = [left(:), low * ones(count, 1); right(:), low * ones(count, 1); ...
        right(:), high * ones(count, 1); left(:), high * ones(count, 1)];
    index = (1:count).';
    faces = [index, index + count, index + 2 * count, index + 3 * count];
end

function text = percent(value)
    text = string(sprintf('%g %%', round(100 * value, 1)));
end

function text = numberText(value)
    text = string(sprintf('%.6g', value));
end

function text = settingsText(values)
    names = string(fieldnames(values)).';
    parts = strings(1, numel(names));
    for k = 1:numel(names)
        value = values.(names(k));
        if isnumeric(value)
            shown = string(sprintf('%.4g', value));
        else
            shown = erase(literal(value), """");
        end
        parts(k) = names(k) + " " + shown;
    end
    text = strjoin(parts, ", ");
end

function text = regionTable(regions)
    % Source text of the regions table, exact to the last bit.
    if height(regions) == 0
        text = "table(zeros(0, 1), zeros(0, 1), zeros(0, 1), 'VariableNames', [""From"" ""To"" ""NumVariables""])";
        return
    end
    text = "table(" + columnLiteral(regions.From) + ", " + columnLiteral(regions.To) + ", " + ...
        columnLiteral(regions.NumVariables) + ", 'VariableNames', [""From"" ""To"" ""NumVariables""])";
end

function text = columnLiteral(values)
    parts = strings(1, numel(values));
    for k = 1:numel(values)
        parts(k) = literal(values(k));
    end
    text = "[" + strjoin(parts, "; ") + "]";
end

function text = matrixLiteral(values)
    rows = strings(1, size(values, 1));
    for k = 1:size(values, 1)
        parts = strings(1, size(values, 2));
        for j = 1:size(values, 2)
            parts(j) = literal(values(k, j));
        end
        rows(k) = strjoin(parts, " ");
    end
    text = "[" + strjoin(rows, "; ") + "]";
end

function text = literal(value)
    % MATLAB source text of a value that reads back as the same value.
    if islogical(value)
        text = string(value);
    elseif isstring(value) || ischar(value)
        text = """" + string(value) + """";
    else
        text = string(sprintf('%.15g', value));
        if str2double(text) ~= value
            text = string(sprintf('%.17g', value));
        end
    end
end

function value = normalizeValue(option, value)
    % Store settings in the class the selector's constructor expects.
    switch option.Kind
        case "choice"
            if ~(ischar(value) || isstring(value)) || ~isscalar(string(value)) || ...
                    ~ismember(string(value), option.Choices)
                error('patworks:app:OptionValue', ...
                    '%s must be one of: %s.', option.Name, strjoin(option.Choices, ", "));
            end
            value = string(value);
        otherwise
            if ~isnumeric(value) || ~isscalar(value) || ~isreal(value) || ~isfinite(value)
                error('patworks:app:OptionValue', '%s must be one finite real number.', option.Name);
            end
            value = double(value);
            if value < option.Limits(1) || value > option.Limits(2)
                error('patworks:app:OptionValue', '%s must be between %g and %g.', ...
                    option.Name, option.Limits(1), option.Limits(2));
            end
            if option.Kind == "integer" && value ~= fix(value)
                error('patworks:app:OptionValue', '%s must be a whole number.', option.Name);
            end
    end
end

function names = optionNames(options)
    names = strings(1, 0);
    if ~isempty(options)
        names = [options.Name];
    end
end

function library = selectorLibrary()
    % The selectors the window offers and the settings it can edit. Every
    % one is refitted on the rows it is given, so it can run inside CV.
    library = [ ...
        libraryEntry("VIP", "Common", "FoldPLSSelector", [ ...
            optionSpec("NumComponents", "integer", 2, Limits=[1 30]), ...
            optionSpec("Threshold", "number", 1, Limits=[0 10], Step=0.1)]), ...
        libraryEntry("iPLS", "Common", "IntervalPLSSelector", [ ...
            optionSpec("Strategy", "choice", "forward", Choices=["forward", "backward", "single"]), ...
            optionSpec("Width", "integer", 50, Limits=[1 100000]), ...
            optionSpec("MaxIntervals", "integer", 3, Limits=[1 100]), ...
            optionSpec("MaxComponents", "integer", 5, Limits=[1 30])]), ...
        libraryEntry("CARS", "Common", "CARSSelector", [ ...
            optionSpec("NumIterations", "integer", 50, Limits=[2 1000]), ...
            optionSpec("NumComponents", "integer", 2, Limits=[1 30]), ...
            optionSpec("NumFolds", "integer", 5, Limits=[2 20])]), ...
        libraryEntry("MC-UVE", "Common", "MCUVESelector", [ ...
            optionSpec("Threshold", "number", 1, Limits=[0 1000], Step=0.5), ...
            optionSpec("NumComponents", "integer", 2, Limits=[1 30]), ...
            optionSpec("NumResamples", "integer", 100, Limits=[2 10000])]), ...
        libraryEntry("SPA", "More", "SPASelector", ...
            optionSpec("NumVariables", "integer", 10, Limits=[1 10000])), ...
        libraryEntry("CovSel", "More", "CovSelSelector", ...
            optionSpec("TopK", "integer", 10, Limits=[1 10000])), ...
        libraryEntry("Recursive PLS", "More", "RecursivePLSSelector", [ ...
            optionSpec("NumComponents", "integer", 2, Limits=[1 30]), ...
            optionSpec("MaxIterations", "integer", 8, Limits=[1 1000]), ...
            optionSpec("Threshold", "number", 0.01, Limits=[0.001 1], Step=0.01)])];
end

function entry = libraryEntry(name, group, className, options)
    entry = struct('Name', string(name), 'Group', string(group), ...
        'Class', "patworks.featureSelection." + string(className), 'Options', {options});
end

function option = optionSpec(name, kind, default, shape)
    arguments
        name (1,1) string
        kind (1,1) string
        default
        shape.Limits (1,2) double = [-Inf Inf]
        shape.Step (1,1) double = 1
        shape.Choices (1,:) string = strings(1,0)
    end
    option = struct('Name', name, 'Kind', kind, 'Default', {default}, ...
        'Limits', shape.Limits, 'Step', shape.Step, 'Choices', {shape.Choices});
end

function text = regionText(from, to, unit, count)
    % "1806 nm · 1 variable" for one point; "1800–1830 nm · 7 variables".
    span = numberText(from) + "–" + numberText(to);
    if from == to
        span = numberText(from);
    end
    noun = "variables";
    if count == 1
        noun = "variable";
    end
    text = strtrim(span + " " + unit) + " · " + count + " " + noun;
end

function refill(cache, fields, keyField, valueField)
    % Put the cached runs of a Restore back into the containers.Map CACHE.
    if ~isfield(fields, keyField) || ~isfield(fields, valueField)
        return
    end
    names = fields.(keyField);
    stored = fields.(valueField);
    for k = 1:min(numel(names), numel(stored))
        name = names{k};
        if ischar(name) || isstring(name)
            name = char(name);
        end
        cache(name) = stored{k};
    end
end
