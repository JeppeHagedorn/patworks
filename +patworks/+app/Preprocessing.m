classdef Preprocessing < patworks.app.internal.AppWindow
    %Preprocessing - Build a preprocessing recipe interactively on live spectra
    %   APP = patworks.app.Preprocessing(CAL) opens a window on the
    %   calibration spectra CAL (a patworks.SpectralData or a matrix with
    %   samples in rows). Add preprocessing steps from a list, reorder,
    %   bypass or remove them and edit their settings; the raw and the
    %   preprocessed spectra are redrawn after every change, and the Code
    %   box holds the patworks.Pipeline script that gives the same result.
    %   "Use recipe" hands the recipe back (result, Committed event). Use it
    %   to try recipes on your spectra; use PreprocessingInspector to review
    %   a pipeline that is already fitted.
    %
    %   APP = patworks.app.Preprocessing() opens the calibration spectra of
    %   the bundled beer data.
    %
    %   APP = patworks.app.Preprocessing(D) with a SpectralData D whose
    %   Samples.Role names other roles too (test, validation, ...) fits the
    %   recipe on the rows with Role "calibration" only and shows the other
    %   rows transformed by that calibration-fitted recipe, each role a
    %   cohort of its own. Nothing is fitted on them.
    %
    %   APP = patworks.app.Preprocessing(X, Y, Name=Value) colours the
    %   spectra by Y and sets the options below.
    %
    %   R = patworks.app.Preprocessing.pick(CAL, ...) opens the window and
    %   waits: R is result(APP) when you press "Use recipe", [] when you
    %   close the window. It takes the same inputs and options.
    %
    %   Inputs:
    %       CAL - calibration spectra: SpectralData or numeric matrix
    %       Y   - one number per spectrum (per row of CAL), used only to
    %             colour the spectra (default: the first response of a
    %             SpectralData)
    %
    %   Options:
    %       Axis       - one coordinate per variable, with a matrix only
    %                    ([] = the axis of the data, else 1..p). A
    %                    SpectralData carries its own axis: giving Axis
    %                    with one is an error (patworks:app:AxisWithData)
    %       Test       - test spectra (same columns), with a matrix CAL
    %                    only: shown transformed by the recipe fitted on
    %                    CAL. A SpectralData carries its test rows in its
    %                    Role column (patworks:app:TestWithData)
    %       TestY      - one number per test spectrum, to colour them
    %       Recipe     - an unfitted patworks.Pipeline of catalogue steps to
    %                    start with (saveRecipe writes one). A step the app
    %                    does not offer, or a setting it cannot edit, raises
    %                    patworks:app:UnsupportedStep; a fitted Pipeline
    %                    raises patworks:app:FittedRecipe
    %       Steps      - names of the steps to start with, e.g.
    %                    ["SNV" "SavGol"] (default none; not with Recipe);
    %                    see catalogue
    %       LineBudget - most values (spectra x points) drawn as lines while
    %                    you edit (default 2e5). Above it, edits show a
    %                    density image of every spectrum with the 20 most
    %                    atypical spectra as lines, and every line is drawn
    %                    IdleDelay seconds after the last edit
    %       IdleDelay  - seconds without an edit before every line replaces
    %                    the density image (default 0.7; Inf = only when
    %                    you tick "Draw every line while editing")
    %       VariableName - name of the data in the generated code (default:
    %                    the name of the variable you passed, else cal for
    %                    a SpectralData, data for one with other roles and
    %                    Xcal for a matrix; Test is always Xtest)
    %       Restore    - result(APP).Restore of an earlier Preprocessing
    %                    window: reopen as it was (its fitted steps reused
    %                    when the data is the same); Recipe and Steps are
    %                    then not used
    %       Title      - window title (default "Preprocessing")
    %       Position   - [left bottom width height] of the window in pixels,
    %                    used as given (default: 1280 x 800, centred and
    %                    shrunk to fit the screen)
    %       Visible    - "on" (default) or "off" (create the window hidden)
    %
    %   Methods:
    %       addStep(APP, NAME, POSITION)   - insert a step (default: at the end)
    %       removeStep(APP, K)             - remove step K
    %       moveStep(APP, K, OFFSET)       - move step K up (-1) or down (+1)
    %       bypassStep(APP, K, TF)         - switch step K off (TF true) or
    %                                        on again without removing it
    %       setOption(APP, K, NAME, VALUE) - change one setting of step K
    %       selectStep(APP, K)             - select step K (0 = none)
    %       previewSelected(APP, TF)       - show the spectra after the
    %                                        selected step instead of after
    %                                        the last one
    %       previewBefore(APP, TF)         - show them before the selected
    %                                        step instead (TF false: after)
    %       highlightSpectrum(APP, K)      - mark spectrum K in both plots
    %                                        and name it in the status bar
    %                                        (0 = none; a click does it)
    %       colorBy(APP, WHAT)             - colour by "cohort" or by y
    %                                        ("value"; cohorts then by line
    %                                        style)
    %       showAllLines(APP, TF)          - draw every spectrum as a line
    %                                        at all times
    %       processed(APP, K)              - calibration spectra after the
    %                                        first K steps (default: all)
    %       result(APP)                    - struct: Recipe (unfitted
    %                                        Pipeline), Fitted (fitted on
    %                                        CAL), Processed,
    %                                        TestProcessed and Restore
    %       generateCode(APP)              - the recipe as a MATLAB script
    %       saveRecipe(APP, FILE)          - save the unfitted recipe in a
    %                                        .mat file (variable recipe)
    %       loadRecipe(APP, FILE)          - replace the recipe by the one
    %                                        in FILE (undo brings it back)
    %       undo(APP), redo(APP)           - step through the changes
    %       commit(APP)                    - "Use recipe": fire Committed
    %       resetView(APP)                 - show the full axis again
    %       close(APP)                     - close the window
    %       patworks.app.Preprocessing.catalogue() - table of the steps the
    %                                        app offers
    %       patworks.app.Preprocessing.pick(...) - open, wait, return the
    %                                        result ([] when closed)
    %   Every change through these methods does what the same action in the
    %   window does. A change that a step rejects (for example PolyOrder not
    %   below Window) raises that step's error and leaves the recipe as it was.
    %
    %   Properties:
    %       Figure          - the window
    %       Steps           - struct array: Name, Class, Values (the
    %                         settings), Bypassed
    %       Selected        - index of the selected step (0 = none)
    %       Pipeline        - the recipe fitted with patworks.Pipeline/fit
    %                         on CAL ([] without a step that is on)
    %       PreviewSelected - the lower plot shows the selected step
    %       PreviewBefore   - ... the spectra before it, not after it
    %       ColorBy         - "cohort" (the start with several cohorts) or
    %                         "value" (y)
    %       Highlighted     - the marked spectrum (0 = none): a row of the
    %                         data, or for a matrix CAL rows then Test rows
    %       Timings         - one row per update: Action, ComputeMs (fit and
    %                         transform), DrawMs (window update), TotalMs,
    %                         UpdateMs (the part of DrawMs before rendering)
    %       StartupSeconds  - time from the call until the window was drawn
    %       Status          - text of the status bar
    %       IsDirty, CanUndo, CanRedo
    %
    %   Events:
    %       Committed - "Use recipe" was pressed; the event data's Result
    %                   is result(APP)
    %
    %   Notes:
    %       Each step is fitted on the calibration spectra only; test and
    %       validation spectra are transformed by the fitted steps, as a
    %       fitted Pipeline transforms new data. Refit the recipe inside
    %       cross-validation (patworks.modelSelection.crossValidate) to
    %       judge a model.
    %       A bypassed step stays in the list but is left out of the fitted
    %       recipe; the generated code keeps it as a commented-out line.
    %       While you edit, a change to step K refits steps K and later on
    %       the cached result of the earlier steps; result and Pipeline
    %       refit the whole recipe with Pipeline/fit, so they are identical
    %       to what generateCode gives. Zoom and pan with MATLAB's own
    %       plot toolbar, scroll, pinch or drag (the view is not part of
    %       the result), double-click to see all of it again, click a spectrum
    %       to name it (Esc clears it); the vertical range follows the part
    %       of the axis that is visible. Keyboard shortcuts and mouse
    %       actions: F1 in the window.
    %       Guide: docs/APPS.md and docs/PREPROCESSING.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       app = patworks.app.Preprocessing(d, Steps=["SNV" "SavGol"], Visible="off");
    %       setOption(app, 2, "Window", 21);
    %       bypassStep(app, 1, true);
    %       r = result(app);       % r.TestProcessed: the test rows, transformed
    %       disp(generateCode(app))
    %       close(app)
    %
    %   See also patworks.inspector.PreprocessingInspector, patworks.Pipeline,
    %       patworks.plot.spectra, patworks.plot.preprocessing

    properties (Dependent, SetAccess = private)
        Steps      % Recipe: Name, Class, Values per step
        Selected   % Selected step (0 = none)
        Pipeline   % Recipe fitted on the calibration spectra ([] without steps)
    end

    properties (SetAccess = private)
        PreviewSelected (1,1) logical = false   % Lower plot shows the selected step
        PreviewBefore (1,1) logical = false     % ... the spectra before it, not after it
        ColorBy (1,1) string = "cohort"         % Spectra coloured by "cohort" or by "value" (y)
        Highlighted (1,1) double = 0            % Marked spectrum (0 = none)
    end

    properties (Constant, Hidden)
        MaxRestoreValues = 1e6   % A Restore keeps the fitted spectra up to this many numbers
    end

    properties (SetAccess = private, Hidden)
        Views = struct('Raw', [], 'Processed', [], 'Scale', [])   % SpectraView of each plot, ColorScale
    end

    properties (Access = private)
        Input                   % The calibration data (for fit and result)
        X                       % Calibration spectra, n-by-p
        OtherInput = []         % The other rows (test, validation, ...) as given, or []
        OtherX = zeros(0, 0)    % Their spectra, m-by-p
        OtherRoles = strings(1, 0)   % Roles of the other rows of a SpectralData (code)
        IsCal (:,1) logical = false(0, 1)   % Drawn row is a calibration row
        RowLabels = strings(0, 1)    % "row 17" of each drawn row (status bar)
        ColorValues = []        % One value per drawn spectrum, or []
        ColorLabel (1,1) string = ""
        RawAxis                 % Display axis of the raw spectra, 1-by-p
        AxisLabel (1,1) string = "Variable"
        DataName (1,1) string = ""
        VariableName (1,1) string = ""   % Name of the data in the generated code
        SignalLabel (1,1) string = ""    % What the spectra measure (y label)
        Cohort = "Calibration"           % Cohort of each drawn spectrum (legend)
        SampleIDs = strings(0, 1)        % Names of the drawn spectra (data tips, status)
        InputKind (1,1) string = "matrix"   % "matrix", "matrix+axis" or "data"
        Library                 % Step catalogue
        Stages = cell(1, 0)     % Stages{k+1}: spectra after k steps (preview cache)
        OtherStages = cell(1, 0)   % OtherStages{k+1}: the other rows after k fitted steps
        StageMeta = cell(1, 0)  % StageMeta{k+1}: metadata after k steps
        StageStamps = zeros(1, 0)   % Identity of each cached stage
        StampCount (1,1) double = 0
        FittedSteps = cell(1, 0)    % Steps fitted on the cache
        StepSupport = cell(1, 0)    % getSupport() of each fitted step, [] for a step without one
        FittedPipeline = []         % Pipeline/fit of the recipe, made on demand
        RestoredCache = []          % Fitted steps and spectra a Restore kept (used by the next apply)
        UI = struct()           % Controls
        Form = []               % SettingsForm of the selected step
        ListLabels = strings(1, 0)
        ListStyle = []          % [selected, bypassed flags] the list styles show
        DrawnStage = [NaN NaN]  % [steps, stamp] behind the lower plot
        IsLinked (1,1) logical = false
        Following (1,1) logical = false   % A plot is being moved to the other's range
    end

    methods
        function obj = Preprocessing(data, y, options)
            arguments
                data = []
                y = []
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Test {mustBeNumeric, mustBeReal} = []
                options.TestY {mustBeNumeric, mustBeReal} = []
                options.Recipe {mustBeScalarOrEmpty} = []
                options.Steps {mustBeText} = strings(1, 0)
                options.LineBudget (1,1) double {mustBePositive} = 2e5
                options.IdleDelay (1,1) double {mustBePositive} = 0.7
                options.VariableName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Preprocessing"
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
                    % Called with an expression: the default name is used.
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.Library = stepLibrary();
            context = obj.readData(data, y, options.Axis, options.Test, options.TestY);
            obj.Stages = {obj.X};
            obj.StageMeta = {context};
            obj.OtherStages = {obj.OtherX};
            obj.StageStamps = obj.newStamp();
            obj.State = struct('Steps', emptySteps(), 'Selected', 0);
            names = reshape(string(options.Steps), 1, []);
            if ~isempty(options.Recipe) && ~isempty(names)
                error('patworks:app:RecipeAndSteps', ...
                    'Give the starting recipe either as Recipe or as Steps, not both.');
            end
            % Restore=: the recipe and view of an earlier result (its
            % fitted steps reused when the data is the same); otherwise the
            % Recipe or Steps given.
            if ~obj.useRestore(options.Restore)
                if ~isempty(options.Recipe)
                    candidate = obj.State;
                    candidate.Steps = obj.stepsFromRecipe(options.Recipe);
                    candidate.Selected = numel(candidate.Steps);
                    obj.apply(candidate);
                    obj.State = candidate;
                end
                for k = 1:numel(names)
                    % The starting settings of a step can depend on the axis that reaches it.
                    candidate = obj.State;
                    candidate.Steps(end+1) = obj.newStep(names(k), k);
                    candidate.Selected = k;
                    obj.apply(candidate);
                    obj.State = candidate;
                end
            end

            obj.buildWindow(string(options.Title), PrimaryText="Use recipe", HelpTopic="APPS", ...
                IdleDelay=options.IdleDelay, Position=options.Position);
            try
                obj.buildControls(options.LineBudget);
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.showWindow(visible, started);
            % After the first frame: the settings forms of the other step
            % types in the recipe, so that selecting one only switches forms.
            obj.warmForms();
        end

        function steps = get.Steps(obj)
            steps = obj.State.Steps;
        end

        function index = get.Selected(obj)
            index = obj.State.Selected;
        end

        function pipeline = get.Pipeline(obj)
            if ~obj.hasRecipe()
                pipeline = [];
                return
            end
            if isempty(obj.FittedPipeline)
                [recipe, fitArgs] = obj.recipe();
                obj.FittedPipeline = fit(recipe, obj.Input, fitArgs{:});
            end
            pipeline = obj.FittedPipeline;
        end

        function addStep(obj, name, position)
            %addStep - Insert a step from the catalogue into the recipe
            %   addStep(APP, NAME) adds the step NAME (see catalogue) at the
            %   end with the app's starting settings and selects it. (The
            %   window's Add list inserts it after the selected step.)
            %
            %   addStep(APP, NAME, POSITION) inserts it as step POSITION.
            %
            %   See also removeStep, setOption, catalogue
            arguments
                obj (1,1) patworks.app.Preprocessing
                name {mustBeTextScalar}
                position (1,1) double {mustBeInteger, mustBePositive} = numel(obj.Steps) + 1
            end
            obj.requireWindow();
            if position > numel(obj.Steps) + 1
                error('patworks:app:StepIndex', ...
                    'Position must be between 1 and %d.', numel(obj.Steps) + 1);
            end
            candidate = obj.State;
            step = obj.newStep(string(name), position);
            candidate.Steps = [candidate.Steps(1:position-1), step, candidate.Steps(position:end)];
            candidate.Selected = position;
            obj.transact("Added " + step.Name, candidate);
        end

        function removeStep(obj, index)
            %removeStep - Remove a step from the recipe
            %   removeStep(APP, K) removes step K and refits the later steps.
            %
            %   See also addStep, moveStep
            arguments
                obj (1,1) patworks.app.Preprocessing
                index (1,1) double
            end
            obj.requireWindow();
            obj.mustBeStep(index);
            candidate = obj.State;
            name = candidate.Steps(index).Name;
            candidate.Steps(index) = [];
            candidate.Selected = min(index, numel(candidate.Steps));
            obj.transact("Removed " + name, candidate);
        end

        function moveStep(obj, index, offset)
            %moveStep - Move a step earlier or later in the recipe
            %   moveStep(APP, K, OFFSET) moves step K by OFFSET places
            %   (-1 = one earlier, +1 = one later) and keeps it selected.
            %
            %   See also addStep, removeStep
            arguments
                obj (1,1) patworks.app.Preprocessing
                index (1,1) double
                offset (1,1) double {mustBeInteger}
            end
            obj.requireWindow();
            obj.mustBeStep(index);
            target = index + offset;
            obj.mustBeStep(target);
            order = 1:numel(obj.Steps);
            order(index) = [];
            order = [order(1:target-1), index, order(target:end)];
            candidate = obj.State;
            candidate.Steps = candidate.Steps(order);
            candidate.Selected = target;
            direction = "down";
            if offset < 0
                direction = "up";
            end
            obj.transact("Moved " + obj.Steps(index).Name + " " + direction, candidate);
        end

        function bypassStep(obj, index, bypassed)
            %bypassStep - Switch a step off without removing it, or on again
            %   bypassStep(APP, K) switches step K off: it stays in the list
            %   with its settings but is left out of the fitted recipe, the
            %   spectra pass it unchanged, and the generated code keeps it as
            %   a commented-out line. bypassStep(APP, K, false) switches it
            %   on again. Undo restores the previous state.
            %
            %   See also removeStep, generateCode
            arguments
                obj (1,1) patworks.app.Preprocessing
                index (1,1) double
                bypassed (1,1) logical = true
            end
            obj.requireWindow();
            obj.mustBeStep(index);
            candidate = obj.State;
            candidate.Steps(index).Bypassed = bypassed;
            candidate.Selected = index;
            action = "Bypassed " + candidate.Steps(index).Name;
            if ~bypassed
                action = "Switched " + candidate.Steps(index).Name + " on again";
            end
            obj.transact(action, candidate);
        end

        function setOption(obj, index, name, value)
            %setOption - Change one setting of a step
            %   setOption(APP, K, NAME, VALUE) sets option NAME of step K to
            %   VALUE (the value the step's constructor takes) and refits
            %   step K and the later steps.
            %
            %   See also addStep, catalogue
            arguments
                obj (1,1) patworks.app.Preprocessing
                index (1,1) double
                name {mustBeTextScalar}
                value
            end
            obj.requireWindow();
            obj.mustBeStep(index);
            name = string(name);
            entry = obj.lookup(obj.Steps(index).Name);
            match = optionNames(entry.Options) == name;
            if ~any(match)
                error('patworks:app:UnknownOption', ...
                    '%s has no setting %s in this app.', entry.Name, name);
            end
            candidate = obj.State;
            candidate.Steps(index).Values.(name) = normalizeValue(entry.Options(match), value);
            shown = literal(candidate.Steps(index).Values.(name));
            if isnumeric(candidate.Steps(index).Values.(name))
                shown = string(sprintf('%.4g', candidate.Steps(index).Values.(name)));
            end
            obj.transact(entry.Name + " " + name + " → " + erase(shown, '"'), candidate);
        end

        function selectStep(obj, index)
            %selectStep - Select the step whose settings are shown
            %   selectStep(APP, K) selects step K; K = 0 clears the
            %   selection. Selecting is not a change of the recipe: undo
            %   skips it.
            %
            %   See also previewSelected, setOption
            arguments
                obj (1,1) patworks.app.Preprocessing
                index (1,1) double
            end
            obj.requireWindow();
            if index ~= 0
                obj.mustBeStep(index);
            end
            candidate = obj.State;
            candidate.Selected = index;
            action = "No step selected";
            if index > 0
                action = "Step " + index + ": " + obj.Steps(index).Name;
            end
            obj.transact(action, candidate, Record=false);
        end

        function previewSelected(obj, enabled)
            %previewSelected - Show the spectra after the selected step
            %   previewSelected(APP, true) draws the spectra after the
            %   selected step; previewSelected(APP, false) draws them after
            %   the last step (the default).
            %
            %   See also selectStep, processed
            arguments
                obj (1,1) patworks.app.Preprocessing
                enabled (1,1) logical = true
            end
            obj.requireWindow();
            obj.PreviewSelected = enabled;
            action = "Showing the spectra after every step";
            if enabled
                action = "Showing the spectra after the selected step";
            else
                obj.PreviewBefore = false;
            end
            obj.refreshView(action);
        end

        function previewBefore(obj, enabled)
            %previewBefore - Show the spectra before the selected step
            %   previewBefore(APP, true) draws the spectra that reach the
            %   selected step (what it is given); previewBefore(APP, false)
            %   draws them after it. Either turns previewSelected on, so
            %   switching between the two compares the step's input and
            %   output (the B key in the window).
            %
            %   See also previewSelected, selectStep
            arguments
                obj (1,1) patworks.app.Preprocessing
                enabled (1,1) logical = true
            end
            obj.requireWindow();
            obj.PreviewSelected = true;
            obj.PreviewBefore = enabled;
            action = "Showing the spectra after the selected step";
            if enabled
                action = "Showing the spectra before the selected step";
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function highlightSpectrum(obj, index)
            %highlightSpectrum - Mark one spectrum in both plots and name it
            %   highlightSpectrum(APP, K) draws spectrum K on top in both
            %   plots and names it in the status bar, for example
            %   "S017 · row 17 · y = 12.3". K counts the rows of the data
            %   (for a matrix: the CAL rows, then the Test rows).
            %   highlightSpectrum(APP, 0) clears the mark (Esc). Clicking a
            %   spectrum in the window does the same. Not a change of the
            %   recipe: undo skips it.
            %
            %   See also previewSelected
            arguments
                obj (1,1) patworks.app.Preprocessing
                index (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            obj.requireWindow();
            if index > numel(obj.IsCal)
                error('patworks:app:SpectrumIndex', ...
                    'Spectra are rows 1 to %d.', numel(obj.IsCal));
            end
            obj.Highlighted = index;
            action = "Spectrum mark cleared";
            if index > 0
                action = obj.spectrumText(index);
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function colorBy(obj, what)
            %colorBy - Colour the spectra by cohort or by their y value
            %   colorBy(APP, "cohort") colours calibration blue, test orange
            %   and validation green; colorBy(APP, "value") colours every
            %   spectrum by its y value (viridis, with a colour bar), the
            %   cohorts then told apart by line style (calibration solid,
            %   test dashed, validation dash-dot). The window starts by
            %   cohort when there are several, else by value. Not a change
            %   of the recipe: undo skips it.
            %
            %   See also highlightSpectrum
            arguments
                obj (1,1) patworks.app.Preprocessing
                what {mustBeTextScalar, mustBeMember(what, ["cohort", "value"])}
            end
            obj.requireWindow();
            what = string(what);
            if what == "value" && ~any(isfinite(obj.ColorValues))
                error('patworks:app:NoColorValues', ...
                    'There are no y values to colour by: pass Y (and TestY).');
            end
            busy = obj.beginBusy(); %#ok<NASGU>
            obj.ColorBy = what;
            values = [];
            action = "Coloured by cohort";
            if what == "value"
                values = obj.ColorValues;
                action = "Coloured by " + obj.ColorLabel;
            end
            if obj.hasWindow()
                obj.Views.Raw.setColorValues(values);
                obj.Views.Processed.setColorValues(values);
                obj.showColorBar(what == "value");
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function showAllLines(obj, enabled)
            %showAllLines - Draw every spectrum as a line, also while editing
            %   showAllLines(APP, true) turns the density view off: every
            %   edit draws every spectrum as a line, however many there are.
            %
            %   See also previewSelected
            arguments
                obj (1,1) patworks.app.Preprocessing
                enabled (1,1) logical = true
            end
            obj.requireWindow();
            busy = obj.beginBusy(); %#ok<NASGU>
            for panel = [obj.Views.Raw, obj.Views.Processed]
                if isvalid(panel)
                    panel.showAllLines(enabled);
                end
            end
            action = "Density view while editing";
            if enabled
                action = "Every line drawn while editing";
            end
            obj.refreshView(action);
        end

        function spectra = processed(obj, count)
            %PROCESSED - Spectra after the first steps of the recipe
            %   XP = PROCESSED(APP) returns all calibration spectra after
            %   every step. XP = PROCESSED(APP, K) returns them after the
            %   first K steps (K = 0: the raw spectra; a bypassed step
            %   passes them unchanged). These are the calibration spectra
            %   the window draws; result(APP) gives the output of the
            %   fitted Pipeline, also for the test rows.
            %
            %   See also result, generateCode, patworks.Pipeline
            arguments
                obj (1,1) patworks.app.Preprocessing
                count (1,1) double {mustBeInteger, mustBeNonnegative} = numel(obj.Steps)
            end
            if count > numel(obj.Steps)
                error('patworks:app:StepIndex', ...
                    'The recipe has %d steps.', numel(obj.Steps));
            end
            spectra = obj.Stages{count + 1};
        end

        function value = result(obj)
            %RESULT - The recipe, fitted on the calibration spectra, and its output
            %   R = RESULT(APP) returns a struct with
            %       Recipe        - the unfitted patworks.Pipeline of the
            %                       steps that are on ([] without one)
            %       Fitted        - fit(Recipe, CAL) ([] without a step)
            %       Processed     - transform(Fitted, CAL) (CAL without a
            %                       step)
            %       TestProcessed - transform(Fitted, TEST): the Test
            %                       matrix, or the rows of a SpectralData
            %                       with another Role than calibration (a
            %                       SpectralData, its Role column kept); []
            %                       when there are none
            %       Restore       - reopens the window as it is (Restore=)
            %   CAL is the calibration data: for a SpectralData with other
            %   roles, D.role("calibration"). Recipe, Fitted, Processed and
            %   TestProcessed are identical (isequal) to recipe, fitted,
            %   pre (Xpre) and testPre (XtestPre) of generateCode(APP).
            %
            %   See also generateCode, commit
            arguments
                obj (1,1) patworks.app.Preprocessing
            end
            value = struct('Recipe', [], 'Fitted', [], 'Processed', obj.Input, ...
                'TestProcessed', obj.OtherInput, 'Restore', []);
            if obj.hasRecipe()
                [value.Recipe, fitArgs] = obj.recipe();
                value.Fitted = obj.Pipeline;
                value.Processed = transform(value.Fitted, obj.Input, fitArgs{2:end});
                if obj.hasOthers()
                    value.TestProcessed = transform(value.Fitted, obj.OtherInput, fitArgs{2:end});
                end
            end
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The recipe as a MATLAB script
            %   CODE = generateCode(APP) returns a string with the
            %   patworks.Pipeline that reproduces result(APP). It imports
            %   patworks.preprocessing, so the steps have their short names.
            %   The data is the variable you passed to the app (cal for a
            %   SpectralData and Xcal for a matrix when it had no name, see
            %   VariableName); an Axis passed to the app is axisValues and a
            %   Test matrix Xtest. It defines recipe, fitted and Xpre (pre
            %   for a SpectralData), and XtestPre (testPre) for the test
            %   rows. A SpectralData with other roles is split first: cal =
            %   D.role("calibration") and test = D.role(...) for the rest.
            %   A bypassed step is left out of the Pipeline and named in a
            %   comment above it ("% Step 2 bypassed (not in the recipe):
            %   SavGol(...)"), so the code still gives result(APP).
            %
            %   See also result, processed, patworks.Pipeline
            arguments
                obj (1,1) patworks.app.Preprocessing
            end
            lines = "% Recipe built in patworks.app.Preprocessing";
            if isempty(obj.Steps)
                code = strjoin([lines, "% Add a step to build a recipe."], newline);
                return
            end
            count = numel(obj.Steps);
            calls = strings(1, count);
            for k = 1:count
                calls(k) = stepCall(obj.Steps(k));
            end
            bypassed = [obj.Steps.Bypassed];

            % The names of the data in the script.
            name = obj.codeName();
            calName = name;
            testName = "";
            roleLines = strings(1, 0);
            if obj.InputKind == "data"
                outName = "pre";
                testOut = "testPre";
                if obj.hasOthers()
                    [calName, testName] = deal("cal", "test");
                    roleLines = patworks.app.internal.WindowInput.splitLines(name, obj.OtherRoles);
                end
            else
                outName = "Xpre";
                testOut = "XtestPre";
                if obj.hasOthers()
                    testName = "Xtest";
                end
            end
            extra = "";
            if obj.InputKind == "matrix+axis"
                extra = ", Metadata=context";
            end

            % Bypassed steps: a comment each, above the recipe.
            off = find(bypassed);
            notes = "% Step " + off + " bypassed (not in the recipe): " + calls(off);

            if all(bypassed)
                lines = [lines, notes, "recipe = [];", "fitted = [];", roleLines, ...
                    outName + " = " + calName + ";"];
                if strlength(testName) > 0
                    lines(end+1) = testOut + " = " + testName + ";";
                end
                code = strjoin(lines, newline);
                return
            end

            % One step per line: the code box breaks lines only here.
            on = calls(~bypassed);
            body = ["    " + on(1:end-1) + ", ...", "    " + on(end) + "});"];
            lines = [lines, "import patworks.preprocessing.*", notes, ...
                "recipe = patworks.Pipeline({ ...", body, roleLines];
            if obj.InputKind == "matrix+axis"
                lines(end+1) = "context = struct(""XAxis"", axisValues(:).');";
                lines(end+1) = "fitted = fit(recipe, " + calName + ", []" + extra + ");";
            else
                lines(end+1) = "fitted = fit(recipe, " + calName + ");";
            end
            lines(end+1) = outName + " = transform(fitted, " + calName + extra + ");";
            if strlength(testName) > 0
                lines(end+1) = testOut + " = transform(fitted, " + testName + extra + ");";
            end
            code = strjoin(lines, newline);
        end

        function saveRecipe(obj, file)
            %saveRecipe - Save the unfitted recipe in a .mat file
            %   saveRecipe(APP, FILE) saves result(APP).Recipe, the unfitted
            %   patworks.Pipeline of the steps that are on, as the variable
            %   recipe in the MAT-file FILE. Load it with loadRecipe, with
            %   patworks.app.Preprocessing(..., Recipe=...), or with
            %   load(FILE).recipe in a script.
            %
            %   See also loadRecipe, result
            arguments
                obj (1,1) patworks.app.Preprocessing
                file {mustBeTextScalar, mustBeNonzeroLengthText}
            end
            if ~obj.hasRecipe()
                error('patworks:app:EmptyRecipe', ...
                    'The recipe has no step that is on: nothing to save.');
            end
            contents = struct('recipe', obj.recipe()); %#ok<NASGU> saved by name
            save(char(file), '-struct', 'contents', 'recipe');
            obj.setStatus("Saved the recipe to " + string(file));
        end

        function loadRecipe(obj, file)
            %loadRecipe - Replace the recipe by one saved in a .mat file
            %   loadRecipe(APP, FILE) reads the variable recipe (an unfitted
            %   patworks.Pipeline, as saveRecipe writes it) from the
            %   MAT-file FILE and makes it the recipe, fitted on the
            %   calibration spectra. It is one change: undo brings the
            %   previous recipe back. Steps the app does not offer raise
            %   patworks:app:UnsupportedStep and leave the recipe as it was.
            %
            %   See also saveRecipe
            arguments
                obj (1,1) patworks.app.Preprocessing
                file {mustBeTextScalar, mustBeNonzeroLengthText}
            end
            obj.requireWindow();
            file = char(file);
            if ~isfile(file) && isfile([file '.mat'])
                file = [file '.mat'];
            end
            if ~isfile(file) || ~ismember('recipe', who('-file', file))
                error('patworks:app:RecipeFile', ...
                    'No variable recipe in "%s": save one with saveRecipe.', file);
            end
            contents = load(file, 'recipe');
            candidate = obj.State;
            candidate.Steps = obj.stepsFromRecipe(contents.recipe);
            candidate.Selected = numel(candidate.Steps);
            [~, base, extension] = fileparts(file);
            obj.transact("Loaded the recipe " + string(base) + string(extension), candidate);
            obj.warmForms();
        end

        function resetView(obj)
            %resetView - Show the full axis in both plots
            %   resetView(APP) undoes zooming and panning.
            %
            %   See also previewSelected
            arguments
                obj (1,1) patworks.app.Preprocessing
            end
            obj.requireWindow();
            if ~obj.hasWindow()
                return
            end
            obj.Following = true;
            set([obj.Views.Raw.Axes, obj.Views.Processed.Axes], 'XLimMode', 'auto');
            obj.Following = false;
            obj.Views.Raw.fitY();
            obj.Views.Processed.fitY();
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the app, wait, and return the recipe you hand back
            %   R = patworks.app.Preprocessing.pick(CAL, ...) opens the
            %   window like patworks.app.Preprocessing(CAL, ...) and waits.
            %   R is result(APP) when you press "Use recipe" and [] when
            %   you close the window; the window closes either way.
            %
            %   Example:
            %       % r = patworks.app.Preprocessing.pick(cal);   % waits for you
            %
            %   See also result, commit
            name = "";
            try
                name = string(inputname(1));   % the caller's name for the data
            catch
                % An expression, or no input: the window's default name.
            end
            args = patworks.app.internal.AppWindow.pickArguments(varargin, name);
            app = patworks.app.Preprocessing(args{:});
            value = app.waitForResult();
        end

        function steps = catalogue()
            %CATALOGUE - Table of the steps the app offers
            %   T = patworks.app.Preprocessing.catalogue() returns one row
            %   per step: Name, Group, Class and Options (the names of the
            %   settings the app can edit).
            %
            %   See also addStep, setOption
            library = stepLibrary();
            count = numel(library);
            optionText = strings(count, 1);
            for k = 1:count
                optionText(k) = strjoin(optionNames(library(k).Options), ", ");
            end
            steps = table([library.Name].', [library.Group].', [library.Class].', optionText, ...
                'VariableNames', {'Name', 'Group', 'Class', 'Options'});
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Refit from the first step that differs; keep the cache only if it all runs.
            previous = obj.State.Steps;
            if ~isempty(obj.RestoredCache)
                % The fitted steps a Restore kept (same data): used once.
                cache = obj.RestoredCache;
                obj.RestoredCache = [];
                if isequal(cache.Steps, candidate.Steps)
                    obj.Stages = cache.Stages;
                    obj.OtherStages = cache.OtherStages;
                    obj.StageMeta = cache.StageMeta;
                    obj.FittedSteps = cache.FittedSteps;
                    obj.StepSupport = cache.StepSupport;
                    obj.StageStamps = obj.StampCount + (1:numel(cache.Stages));
                    obj.StampCount = obj.StageStamps(end);
                    obj.FittedPipeline = cache.Pipeline;
                    return
                end
            end
            from = firstChange(previous, candidate.Steps);
            [stages, meta, fitted, support, others] = obj.evaluate(candidate.Steps, from);
            stamps = obj.StageStamps(1:from);
            for k = from + 1:numel(stages)
                stamps(k) = obj.newStamp();
            end
            obj.Stages = stages;
            obj.OtherStages = others;
            obj.StageMeta = meta;
            obj.FittedSteps = fitted;
            obj.StepSupport = support;
            obj.StageStamps = stamps;
            if ~isequal(previous, candidate.Steps)
                obj.FittedPipeline = [];
            end
        end

        function draw(obj)
            % Update the controls and the lower plot in place.
            obj.syncList();
            obj.syncSettings();
            if obj.UI.Preview.Value ~= obj.PreviewSelected
                obj.UI.Preview.Value = obj.PreviewSelected;
            end
            side = 'After';
            if obj.PreviewBefore
                side = 'Before';
            end
            if ~strcmp(obj.UI.Compare.Value, side)
                obj.UI.Compare.Value = side;
            end
            if obj.UI.Compare.Enable ~= matlab.lang.OnOffSwitchState(obj.PreviewSelected)
                obj.UI.Compare.Enable = matlab.lang.OnOffSwitchState(obj.PreviewSelected);
            end
            if ~strcmp(obj.UI.ColorBy.Value, obj.ColorBy)
                obj.UI.ColorBy.Value = char(obj.ColorBy);
            end
            if obj.UI.AllLines.Value ~= obj.Views.Processed.AllLines
                obj.UI.AllLines.Value = obj.Views.Processed.AllLines;
            end
            code = cellstr(splitlines(obj.generateCode()));
            if ~isequal(obj.UI.Code.Value, code)
                obj.UI.Code.Value = code;
            end
            obj.phase("controls");
            count = obj.displayStage();
            bottom = obj.Views.Processed;
            stage = [count, obj.StageStamps(count + 1)];
            if ~isequal(stage, obj.DrawnStage)
                % The spectra are sent to the window only when they changed;
                % only this view goes to its density view, the raw one stays.
                % The axis is named under the lower plot, or under the raw
                % one while it is the only plot.
                rawLabel = "";
                if isempty(obj.Steps)
                    rawLabel = obj.AxisLabel;
                end
                rawAxes = obj.Views.Raw.Axes;
                if string(rawAxes.XLabel.String) ~= rawLabel
                    rawAxes.XLabel.String = rawLabel;
                end
                if isempty(obj.Steps)
                    bottom.setPrompt("Add a step to see the preprocessed spectra");
                    stage = [NaN NaN];   % the next step draws, whatever its stage
                else
                    axisValues = obj.stageAxis(count);
                    % Every stage keeps the rows: the same cohorts and names.
                    spectra = obj.displayed(count);
                    obj.syncExponent(spectra);
                    bottom.setData(spectra, axisValues, Cohort=obj.Cohort, ...
                        SampleIDs=obj.SampleIDs);
                    obj.phase("lower plot: setData");
                    parts = bottom.LastUpdateMs;
                    obj.phase("  of which spectra (" + bottom.Mode + ")", parts.Spectra);
                    obj.phase("  of which legend and marks", parts.Marks);
                    obj.phase("  of which y limits", parts.Limits);
                    % setData fitted the y range; fit it again only when
                    % linking changed the x range.
                    if obj.syncLink(axisValues)
                        bottom.fitY();
                    end
                end
                obj.DrawnStage = stage;
            end
            obj.syncHighlight();
            obj.syncCuts();
            bottom.setTitle(obj.stageTitle());
            obj.phase("lower plot: link, marks, title");
        end

        function tf = sameResult(~, a, b)
            % The selected step is part of the view, not of the recipe.
            tf = isequal(a.Steps, b.Steps);
        end

        function fields = restoreFields(obj)
            % The view settings, and the fitted steps and their spectra
            % while they are small (at most MaxRestoreValues numbers):
            % reopened on the same data, the recipe is not fitted again.
            fields = struct('PreviewSelected', obj.PreviewSelected, ...
                'PreviewBefore', obj.PreviewBefore, 'ColorBy', obj.ColorBy, ...
                'Highlighted', obj.Highlighted, 'Cache', []);
            stored = sum(cellfun(@numel, obj.Stages)) + sum(cellfun(@numel, obj.OtherStages));
            if stored <= obj.MaxRestoreValues
                fields.Cache = struct('Steps', obj.State.Steps, 'Stages', {obj.Stages}, ...
                    'OtherStages', {obj.OtherStages}, 'StageMeta', {obj.StageMeta}, ...
                    'FittedSteps', {obj.FittedSteps}, 'StepSupport', {obj.StepSupport}, ...
                    'Pipeline', obj.FittedPipeline);
            end
        end

        function state = restoreState(obj, restore, sameInput)
            % The view settings of RESTORE; its fitted steps only when the
            % data has the stamp it had.
            fields = restore.Fields;
            if isfield(fields, 'PreviewSelected') && islogical(fields.PreviewSelected)
                obj.PreviewSelected = fields.PreviewSelected;
            end
            if isfield(fields, 'PreviewBefore') && islogical(fields.PreviewBefore)
                obj.PreviewBefore = fields.PreviewBefore;
            end
            if isfield(fields, 'ColorBy') && ismember(string(fields.ColorBy), ["cohort", "value"]) && ...
                    (string(fields.ColorBy) == "cohort" || ~isempty(obj.ColorValues))
                obj.ColorBy = string(fields.ColorBy);
            end
            % The marked spectrum is a row number: on other data it would
            % mark another spectrum.
            if sameInput && isfield(fields, 'Highlighted') && isnumeric(fields.Highlighted) && ...
                    isscalar(fields.Highlighted) && fields.Highlighted <= numel(obj.IsCal)
                obj.Highlighted = fields.Highlighted;
            end
            if sameInput && isfield(fields, 'Cache') && isstruct(fields.Cache) && ...
                    numel(fields.Cache.Stages) == numel(fields.Cache.Steps) + 1
                obj.RestoredCache = fields.Cache;
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
        end

        function stamp = inputStamp(obj)
            % The calibration and other spectra, their axis and metadata.
            stamp = patworks.app.internal.AppWindow.fingerprint(obj.InputKind, obj.Input, ...
                obj.OtherInput, obj.RawAxis, obj.StageMeta{1});
        end

        function text = describeResult(obj, ~)
            if isempty(obj.Steps)
                text = "an empty recipe";
            else
                text = "the recipe " + strjoin([obj.Steps.Name], " → ");
            end
        end

        function navigate(obj, offset)
            % Arrow keys select the previous or next step.
            count = numel(obj.Steps);
            if count == 0
                return
            end
            target = min(count, max(1, obj.Selected + offset));
            if obj.Selected == 0
                target = 1 + (offset < 0) * (count - 1);
            end
            if target ~= obj.Selected
                obj.selectStep(target);
            end
        end

        function removeSelection(obj)
            % Delete removes the selected step.
            if obj.Selected > 0
                obj.removeStep(obj.Selected);
            end
        end

        function handled = onKey(obj, event)
            % Esc clears the named spectrum; B shows the spectra before or
            % after the selected step.
            handled = false;
            switch lower(string(event.Key))
                case "escape"
                    handled = obj.Highlighted > 0;
                    if handled
                        obj.highlightSpectrum(0);
                    end
                case "b"
                    handled = isempty(event.Modifier);
                    if handled
                        obj.previewBefore(~obj.PreviewBefore);
                    end
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓", "Select the previous or next step"; ...
                "Delete", "Remove the selected step"; ...
                "B", "Spectra before or after the selected step"; ...
                "Ctrl+C", "Copy the recipe as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help, clear the named spectrum"];
        end

        function rows = mouseActions(obj)
            rows = [mouseActions@patworks.app.internal.AppWindow(obj); ...
                "Click", "Name the spectrum, mark it in both plots (Esc clears)"];
        end
    end

    methods (Access = private)
        function context = readData(obj, data, y, axisValues, test, testY)
            % Unwrap the input into calibration spectra, the other rows,
            % axis, colour values and metadata.
            W = patworks.app.internal.WindowInput;
            [data, bundled] = W.orBundled(data, "beer");
            if bundled
                data = data.role("calibration");
            end
            obj.Input = data;
            context = struct();
            if isa(data, 'patworks.SpectralData')
                if ~isempty(test) || ~isempty(testY)
                    error('patworks:app:TestWithData', ...
                        'A SpectralData carries its test rows in its Role column; pass Test only with a matrix.');
                end
                count = data.NumSamples;
                obj.RowLabels = "row " + string((1:count).');
                samples = data.Samples;
                % The rule every window shares (blank roles, no calibration row).
                [obj.IsCal, roles, cohort] = W.roles(data, "the recipe is fitted on those rows");
                if ismember('Role', samples.Properties.VariableNames)
                    obj.Cohort = cohort;
                    others = ~obj.IsCal;
                    obj.RowLabels(others) = obj.RowLabels(others) + " · " + obj.Cohort(others);
                    if any(others)
                        % Split as the generated code does, with the public API.
                        [obj.Input, obj.OtherInput, obj.OtherRoles] = W.split(data, obj.IsCal, roles);
                        obj.OtherX = patworks.internal.matrix(obj.OtherInput.X);
                    end
                end
                obj.X = patworks.internal.matrix(obj.Input.X);
                obj.RawAxis = data.Axis;
                obj.AxisLabel = axisLabel(data);
                obj.DataName = data.Name;
                obj.InputKind = "data";
                context = metadata(obj.Input);
                if isfield(data.Info, 'SignalLabel')
                    obj.SignalLabel = string(data.Info.SignalLabel);
                end
                if ismember('SampleID', samples.Properties.VariableNames)
                    obj.SampleIDs = string(samples.SampleID);
                end
                if isempty(y) && data.NumResponses > 0
                    y = data.Y(:, 1);
                    obj.ColorLabel = responseLabel(data, 1);
                end
            else
                obj.X = patworks.internal.matrix(data);
                obj.RawAxis = 1:size(obj.X, 2);
                count = size(obj.X, 1);
                obj.IsCal = true(count, 1);
                obj.RowLabels = "row " + string((1:count).');
                if ~isempty(testY) && isempty(test)
                    error('patworks:app:TestSize', 'TestY needs Test, the test spectra it belongs to.');
                end
                if ~isempty(test)
                    if ~ismatrix(test) || size(test, 2) ~= size(obj.X, 2)
                        error('patworks:app:TestSize', ...
                            'Test must have one column per variable of the calibration spectra (%d).', ...
                            size(obj.X, 2));
                    end
                    if ~isempty(testY) && (~isvector(testY) || numel(testY) ~= size(test, 1))
                        error('patworks:app:TestSize', 'TestY must hold one number per test spectrum.');
                    end
                    tests = size(test, 1);
                    obj.OtherInput = test;
                    obj.OtherX = patworks.internal.matrix(test);
                    obj.IsCal = [obj.IsCal; false(tests, 1)];
                    obj.RowLabels = [obj.RowLabels; "test row " + string((1:tests).')];
                    obj.Cohort = [repmat("Calibration", count, 1); repmat("Test", tests, 1)];
                    obj.SampleIDs = ["Spectrum " + string((1:count).'); "Test " + string((1:tests).')];
                end
            end
            width = size(obj.X, 2);
            if width < 2
                error('patworks:app:TooFewVariables', ...
                    'The app needs spectra with at least two variables.');
            end
            if ~isempty(axisValues)
                if obj.InputKind == "data"
                    % The recipe and the generated code fit on the data's
                    % own axis: a second axis would make the preview differ.
                    error('patworks:app:AxisWithData', ...
                        'A SpectralData carries its own axis; pass Axis only with a matrix.');
                end
                if ~isvector(axisValues) || numel(axisValues) ~= width
                    error('patworks:app:AxisSize', ...
                        'Axis must contain one coordinate per variable.');
                end
                obj.RawAxis = reshape(double(axisValues), 1, []);
                context.XAxis = obj.RawAxis;
                if obj.InputKind == "matrix"
                    obj.InputKind = "matrix+axis";
                    obj.AxisLabel = "Axis value";
                end
            end
            obj.RawAxis = reshape(double(obj.RawAxis), 1, []);
            drawn = numel(obj.IsCal);
            if numel(obj.SampleIDs) ~= drawn
                obj.SampleIDs = "Spectrum " + string((1:drawn).');
            end
            % Y has one value per row of the data given as CAL (for a
            % SpectralData every row, whatever its role); TestY follows.
            rowsOfY = drawn - (obj.InputKind ~= "data") * size(obj.OtherX, 1);
            if ~isempty(y)
                if ~(isnumeric(y) || islogical(y)) || ~isreal(y) || ~isvector(y) || ...
                        numel(y) ~= rowsOfY
                    error('patworks:app:TargetSize', ...
                        'Y must hold one real number per spectrum.');
                end
                obj.ColorValues = double(y(:));
            end
            if obj.InputKind ~= "data" && drawn > rowsOfY && ~(isempty(y) && isempty(testY))
                calValues = nan(rowsOfY, 1);
                if ~isempty(y)
                    calValues = double(y(:));
                end
                testValues = nan(drawn - rowsOfY, 1);
                if ~isempty(testY)
                    testValues = double(testY(:));
                end
                obj.ColorValues = [calValues; testValues];
            end
            if ~isempty(obj.ColorValues) && strlength(obj.ColorLabel) == 0
                obj.ColorLabel = "y";
            end
        end

        function [recipe, fitArgs] = recipe(obj)
            % The unfitted Pipeline, built as generateCode writes it, and
            % the extra arguments of fit for the kind of input. Bypassed
            % steps are left out; call it only when hasRecipe.
            on = obj.Steps(~[obj.Steps.Bypassed]);
            steps = cell(1, numel(on));
            for k = 1:numel(on)
                steps{k} = obj.makeStep(on(k));
            end
            recipe = patworks.Pipeline(steps);
            fitArgs = {};
            if obj.InputKind == "matrix+axis"
                fitArgs = {[], 'Metadata', struct('XAxis', obj.RawAxis)};
            end
        end

        function stamp = newStamp(obj)
            obj.StampCount = obj.StampCount + 1;
            stamp = obj.StampCount;
        end

        function [stages, meta, fitted, support, others] = evaluate(obj, steps, from)
            % Refit steps FROM..end on the cached result of the earlier
            % steps (calibration rows only) and send the other rows through
            % the fitted steps. A bypassed step passes everything on.
            stages = obj.Stages(1:from);
            meta = obj.StageMeta(1:from);
            others = obj.OtherStages(1:from);
            fitted = obj.FittedSteps(1:from-1);
            support = obj.StepSupport(1:from-1);
            for k = from:numel(steps)
                if steps(k).Bypassed
                    stages{k+1} = stages{k};
                    meta{k+1} = meta{k};
                    others{k+1} = others{k};
                    fitted{k} = [];
                    support{k} = [];
                    continue
                end
                [stages{k+1}, fitted{k}] = fitTransform(obj.makeStep(steps(k)), ...
                    stages{k}, [], Metadata=meta{k});
                if obj.hasOthers()
                    others{k+1} = transform(fitted{k}, others{k}, Metadata=obj.otherMetadata(meta{k}));
                else
                    others{k+1} = zeros(0, size(stages{k+1}, 2));
                end
                meta{k+1} = fitted{k}.transformMetadata(meta{k});
                % Recorded once per fit, so drawing never asks the step.
                support{k} = [];
                if ismethod(fitted{k}, 'getSupport')
                    support{k} = fitted{k}.getSupport();
                end
            end
        end

        function meta = otherMetadata(obj, meta)
            % The metadata of a stage for the other rows: their own names.
            if isfield(meta, 'SampleIDs')
                meta.SampleIDs = obj.SampleIDs(~obj.IsCal);
            end
        end

        function tf = hasOthers(obj)
            % There are rows that are not calibration (test, validation, ...).
            tf = ~all(obj.IsCal);
        end

        function tf = hasRecipe(obj)
            % At least one step is on.
            tf = ~isempty(obj.State.Steps) && ~all([obj.State.Steps.Bypassed]);
        end

        function spectra = displayed(obj, count)
            % Every drawn row after COUNT steps, in the order of the data.
            spectra = obj.Stages{count + 1};
            if obj.hasOthers()
                calibration = spectra;
                spectra = zeros(numel(obj.IsCal), size(calibration, 2));
                spectra(obj.IsCal, :) = calibration;
                spectra(~obj.IsCal, :) = obj.OtherStages{count + 1};
            end
        end

        function text = spectrumText(obj, index)
            % "S017 · row 17 · y = 12.3": the status line of a marked spectrum.
            text = obj.SampleIDs(index) + " · " + obj.RowLabels(index);
            if numel(obj.ColorValues) == numel(obj.IsCal) && isfinite(obj.ColorValues(index))
                text = text + " · " + obj.ColorLabel + " = " + ...
                    string(sprintf('%.4g', obj.ColorValues(index)));
            end
        end

        function step = newStep(obj, name, position)
            step = defaultStep(obj.lookup(name), obj.StageMeta{position}, ...
                size(obj.Stages{position}, 2));
        end

        function steps = stepsFromRecipe(obj, pipeline)
            % The app's steps for an unfitted Pipeline of catalogue steps.
            % A position left empty (RangeSelector() keeps everything)
            % gets the value that keeps the variables RangeSelector keeps
            % on the axis that reaches the step (positionRange), so the
            % steps before it are fitted on the calibration spectra.
            if ~(isa(pipeline, 'patworks.Pipeline') && isscalar(pipeline))
                error('patworks:app:RecipeType', ...
                    'The recipe must be a patworks.Pipeline of preprocessing steps.');
            end
            given = pipeline.Steps;
            fitted = pipeline.IsFitted;
            for k = 1:numel(given)
                fitted = fitted || (isprop(given{k}, 'IsFitted') && given{k}.IsFitted);
            end
            if fitted
                error('patworks:app:FittedRecipe', ...
                    ['The recipe is fitted. Pass the unfitted Pipeline (result(app).Recipe, ' ...
                    'or the Pipeline before fit): the app fits it on the calibration spectra.']);
            end
            classes = [obj.Library.Class];
            steps = emptySteps();
            spectra = obj.Stages{1};
            meta = obj.StageMeta{1};
            for k = 1:numel(given)
                step = given{k};
                match = classes == string(class(step));
                if ~any(match)
                    error('patworks:app:UnsupportedStep', ...
                        'Step %d of the recipe, %s, is not one the app offers (see patworks.app.Preprocessing.catalogue).', ...
                        k, class(step));
                end
                entry = obj.Library(match);
                oneSided = all(ismember(["Start", "End"], optionNames(entry.Options))) && ...
                    xor(isempty(step.Start), isempty(step.End));
                spec = defaultStep(entry, meta, size(spectra, 2), oneSided);
                for option = entry.Options
                    value = step.(option.Name);
                    if ~isempty(value)
                        spec.Values.(option.Name) = normalizeValue(option, value);
                    end
                end
                rebuilt = obj.makeStep(spec);
                % Every other public setting must be the class default: the
                % app could not show, edit or reproduce it.
                fixed = setdiff(string(properties(step)).', ...
                    [optionNames(entry.Options), "IsFitted", "NumFeaturesIn", "NumFeaturesOut"]);
                for j = 1:numel(fixed)
                    if ~sameProperty(rebuilt, step, fixed(j))
                        error('patworks:app:UnsupportedStep', ...
                            'Step %d of the recipe, %s, sets %s, which the app cannot edit.', ...
                            k, entry.Name, fixed(j));
                    end
                end
                steps(end+1) = spec; %#ok<AGROW>
                if k < numel(given)
                    [spectra, fittedStep] = fitTransform(rebuilt, spectra, [], Metadata=meta);
                    meta = fittedStep.transformMetadata(meta);
                end
            end
        end

        function step = makeStep(obj, spec)
            entry = obj.lookup(spec.Name);
            pairs = cell(1, 2 * numel(entry.Options));
            for k = 1:numel(entry.Options)
                pairs{2*k-1} = char(entry.Options(k).Name);
                pairs{2*k} = spec.Values.(entry.Options(k).Name);
            end
            step = feval(char(spec.Class), pairs{:});
        end

        function entry = lookup(obj, name)
            match = [obj.Library.Name] == string(name);
            if ~any(match)
                error('patworks:app:UnknownStep', ...
                    'Unknown step "%s". Choose one of: %s.', string(name), ...
                    strjoin([obj.Library.Name], ", "));
            end
            entry = obj.Library(match);
        end

        function mustBeStep(obj, index)
            if ~(isfinite(index) && index == fix(index) && index >= 1 && index <= numel(obj.Steps))
                error('patworks:app:StepIndex', ...
                    'Step must be an index between 1 and %d.', numel(obj.Steps));
            end
        end

        function count = displayStage(obj)
            count = numel(obj.Steps);
            if obj.PreviewSelected && obj.Selected > 0
                count = obj.Selected - obj.PreviewBefore;
            end
        end

        function axisValues = stageAxis(obj, count)
            % Display axis after COUNT steps: selectors keep their axis values.
            axisValues = obj.RawAxis;
            for k = 1:count
                support = obj.StepSupport{k};
                width = size(obj.Stages{k + 1}, 2);
                if ~isempty(support) && numel(support) == numel(axisValues)
                    axisValues = axisValues(support);
                elseif width ~= numel(axisValues)
                    axisValues = 1:width;
                end
            end
        end

        function text = dataSummary(obj)
            [count, width] = size(obj.X);
            text = count + " spectra × " + width + " variables";
            if obj.hasOthers()
                % "40 calibration + 20 test spectra × 576 variables"
                names = unique(lower(obj.Cohort(~obj.IsCal)), 'stable');
                text = count + " calibration + " + nnz(~obj.IsCal) + " " + ...
                    strjoin(reshape(names, 1, []), "/") + " spectra × " + width + " variables";
            end
            if strlength(obj.DataName) > 0
                % The name on its own line: a long name never hides the counts.
                text = obj.DataName + newline + text;
            end
        end

        function text = stageTitle(obj)
            % What the lower plot shows: after every step, or before or
            % after the selected one.
            total = numel(obj.Steps);
            if total == 0
                text = "Preprocessed spectra";
                return
            end
            names = [obj.Steps.Name];
            off = [obj.Steps.Bypassed];
            names(off) = names(off) + " (bypassed)";
            selected = obj.Selected;
            if obj.PreviewSelected && selected > 0 && (obj.PreviewBefore || selected < total)
                side = "After";
                if obj.PreviewBefore
                    side = "Before";
                end
                text = side + " step " + selected + " of " + total + ": " + names(selected);
            elseif total == 1
                text = "After " + names(1);
            else
                text = "After all " + total + " steps";
                if total == 2
                    text = "After both steps";
                end
                if any(off)
                    text = text + " (" + nnz(off) + " bypassed)";
                end
            end
        end

        % ---- window ----------------------------------------------------

        function buildControls(obj, lineBudget)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            summary = obj.dataSummary();
            % The summary wraps, in a row tall enough for every line it
            % wraps to, so it is never cut (the tooltip is not seen on
            % touch screens). The sidebar has a fixed width, so the row
            % height is known before the window is drawn.
            side.RowHeight = {T.wrappedHeight(summary), row, heading, '1x', row, row, heading, 'fit', ...
                heading, row, row, row, heading, '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;

            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, ...
                'FontColor', T.MutedText, 'Tag', 'Summary', 'WordWrap', 'on', ...
                'VerticalAlignment', 'top');
            library = obj.Library;
            obj.UI.Add = uidropdown(side, 'Tag', 'AddStep', ...
                'Items', cellstr(["Add a step …", [library.Group] + ":  " + [library.Name]]), ...
                'ItemsData', 0:numel(library), 'Value', 0, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onAddChosen(source)));
            T.heading(side, 'Recipe');
            obj.UI.List = uilistbox(side, 'Tag', 'StepList', 'Items', {}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.selectStep(source.Value)));

            % The buttons sit 4 px below the list, as every row of the sidebar.
            buttons = uigridlayout(side, [1 4], 'ColumnWidth', {44, 44, '1x', '1x'}, ...
                'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.Up = uibutton(buttons, 'Text', '↑', 'Tag', 'MoveUp', 'Tooltip', 'Move the step earlier', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.moveStep(obj.Selected, -1)));
            obj.UI.Down = uibutton(buttons, 'Text', '↓', 'Tag', 'MoveDown', 'Tooltip', 'Move the step later', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.moveStep(obj.Selected, 1)));
            obj.UI.Bypass = uibutton(buttons, 'state', 'Text', 'Bypass', 'Tag', 'Bypass', ...
                'Tooltip', 'Switch the selected step off without removing it (Restore switches it on again)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.bypassStep(obj.Selected, source.Value)));
            obj.UI.Remove = uibutton(buttons, 'Text', 'Remove', 'Tag', 'Remove', ...
                'Tooltip', 'Remove the selected step (Delete)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.removeStep(obj.Selected)));
            files = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, ...
                'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            uibutton(files, 'Text', 'Save recipe…', 'Tag', 'SaveRecipe', ...
                'Tooltip', 'Save the unfitted recipe in a .mat file (variable recipe)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onSaveChosen()));
            uibutton(files, 'Text', 'Load recipe…', 'Tag', 'LoadRecipe', ...
                'Tooltip', 'Replace the recipe by one saved in a .mat file (undo brings this one back)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onLoadChosen()));

            T.heading(side, 'Settings');
            obj.Form = patworks.app.internal.SettingsForm(side, ...
                Callback=@(name, value) obj.guarded(@() obj.onOptionEdited(name, value)));
            obj.own(obj.Form);

            T.heading(side, 'View');
            % Colour by cohort or by y. Several cohorts start by cohort:
            % in y colours they are told apart only by line style.
            % A Restore brings back the colouring it had.
            hasValues = any(isfinite(obj.ColorValues));
            if obj.Restored == "no"
                obj.ColorBy = "cohort";
                if hasValues && numel(unique(obj.Cohort)) == 1
                    obj.ColorBy = "value";
                end
            end
            colorRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            uilabel(colorRow, 'Text', 'Colour by', 'FontColor', T.Text);
            items = {'Cohort'};
            choices = {'cohort'};
            if hasValues
                items{2} = char(obj.ColorLabel);
                choices{2} = 'value';
            end
            obj.UI.ColorBy = uidropdown(colorRow, 'Tag', 'ColorBy', 'Items', items, ...
                'ItemsData', choices, 'Value', char(obj.ColorBy), ...
                'Enable', matlab.lang.OnOffSwitchState(hasValues), ...
                'Tooltip', 'Colour the spectra by cohort or by the value of each sample', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.colorBy(source.Value)));
            previewRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.Preview = uicheckbox(previewRow, 'Tag', 'Preview', ...
                'Text', 'Show the selected step', 'Value', obj.PreviewSelected, ...
                'Tooltip', 'The lower plot shows the spectra before or after the selected step, not after every step', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.previewSelected(source.Value)));
            obj.UI.Compare = uiswitch(previewRow, 'slider', 'Items', {'Before', 'After'}, ...
                'Value', 'After', 'Tag', 'Compare', 'Enable', 'off', ...
                'Tooltip', 'Spectra before or after the selected step (B)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.previewBefore(strcmp(source.Value, 'Before'))));
            options = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            % Within the line budget every edit draws every line: no choice
            % to offer, only Reset view shows in this row.
            dense = numel(obj.IsCal) * size(obj.X, 2) > lineBudget;
            obj.UI.AllLines = uicheckbox(options, 'Tag', 'AllLines', 'Text', 'Draw every line while editing', ...
                'Tooltip', 'Above the line budget, edits show a density image of every spectrum first', ...
                'Visible', matlab.lang.OnOffSwitchState(dense), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showAllLines(source.Value)));
            obj.UI.Reset = uibutton(options, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show the whole axis (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));
            obj.UI.Reset.Layout.Column = 2;

            T.heading(side, 'Code');
            obj.UI.Code = uitextarea(side, 'Tag', 'Code', 'Editable', 'off', ...
                'FontName', T.codeFont(), 'FontSize', T.CodeFontSize, 'WordWrap', 'off');

            % One tiled layout for both plots: MATLAB lines up their x axes.
            stack = obj.plotStack(2);
            reverse = patworks.app.internal.SpectraView.isWavenumber(obj.AxisLabel);
            common = {'ColorValues', obj.ColorValues, 'LineBudget', lineBudget, ...
                'ReverseX', reverse};
            limits = [];
            if any(isfinite(obj.ColorValues))
                finite = obj.ColorValues(isfinite(obj.ColorValues));
                limits = [min(finite), max(finite)];
                if limits(2) <= limits(1)
                    limits = limits(1) + [-0.5 0.5];
                end
                common = [common, {'ColorLimits', limits}];
            end
            rawLabel = obj.SignalLabel;
            if strlength(rawLabel) == 0
                rawLabel = "Intensity (a.u.)";
            end
            raw = patworks.app.internal.SpectraView(stack, common{:}, Title="Raw spectra", ...
                YLabel=rawLabel, AxisLabel=obj.AxisLabel, Tag="RawView");
            processedView = patworks.app.internal.SpectraView(stack, common{:}, ...
                YLabel="Preprocessed (a.u.)", XLabel=obj.AxisLabel, Tag="ProcessedView");
            if ~isempty(limits)
                % One colour bar in the east tile spans both plots.
                scale = patworks.app.internal.ColorScale([raw.Axes, processedView.Axes], limits, ...
                    obj.ColorLabel, Tag="ColorScale");
                obj.own(scale);
                obj.Views.Scale = scale;
            end
            if obj.ColorBy == "cohort"
                raw.setColorValues([]);
                processedView.setColorValues([]);
                obj.showColorBar(false);
            end
            obj.addView(raw);
            obj.addView(processedView);
            raw.ResetFcn = @() obj.guarded(@() obj.resetView());
            raw.XLimitsChangedFcn = @(limits) obj.followRange(processedView, limits);
            processedView.XLimitsChangedFcn = @(limits) obj.followRange(raw, limits);
            processedView.ResetFcn = raw.ResetFcn;
            obj.Views.Raw = raw;
            obj.Views.Processed = processedView;
            % A click on a spectrum in either plot marks it in both and names it.
            for view = [raw, processedView]
                obj.own(listener(view, 'SpectrumClicked', ...
                    @(~, data) obj.guarded(@() obj.highlightSpectrum(data.Indices(1)))));
            end
            raw.setData(obj.displayed(0), obj.RawAxis, Cohort=obj.Cohort, SampleIDs=obj.SampleIDs);
            obj.DrawnStage = [NaN NaN];
        end

        function showColorBar(obj, shown)
            % The colour bar beside the stack only while the spectra show y.
            scale = obj.Views.Scale;
            if ~isempty(scale) && isvalid(scale) && isvalid(scale.Colorbar)
                scale.Colorbar.Visible = matlab.lang.OnOffSwitchState(shown);
            end
        end

        function syncCuts(obj)
            % Coral bands in the raw plot over the variables the recipe
            % cuts away (RangeSelector steps that are on).
            kept = obj.stageAxis(numel(obj.Steps));
            ranges = zeros(0, 2);
            raw = obj.RawAxis;
            if numel(kept) < numel(raw) && ~isempty(kept) && all(ismember(kept, raw))
                low = min(kept);
                high = max(kept);
                below = raw(raw < low);
                above = raw(raw > high);
                if ~isempty(below)
                    ranges(end+1, :) = [min(below), max(below)];
                end
                if ~isempty(above)
                    ranges(end+1, :) = [min(above), max(above)];
                end
            end
            view = obj.Views.Raw;
            if ~isequal(view.ShadedRanges, ranges)
                view.shadeRanges(ranges);
            end
        end

        function syncExponent(obj, spectra)
            % A small or large scale goes into the y label ("Preprocessed
            % (×10⁻³, a.u.)"), not into the exponent squeezed above the axis.
            ruler = obj.Views.Processed.Axes.YAxis;
            biggest = max(abs(spectra(isfinite(spectra))));
            power = 0;
            if ~isempty(biggest) && biggest > 0
                power = floor(log10(biggest));
                if power > -3 && power < 4
                    power = 0;
                end
            end
            label = "Preprocessed (a.u.)";
            % Each property is set only when it changes: a set marks the
            % axes for layout at the next drawnow even to the same value.
            if power ~= 0
                label = "Preprocessed (×10" + superscript(power) + ", a.u.)";
                if ruler.ExponentMode ~= "manual" || double(ruler.Exponent) ~= power
                    ruler.Exponent = power;
                end
            elseif ruler.ExponentMode ~= "auto"
                ruler.ExponentMode = 'auto';
            end
            try
                % The ruler's own exponent text (R2023b and later).
                shown = matlab.lang.OnOffSwitchState(power == 0);
                if ruler.SecondaryLabel.Visible ~= shown
                    ruler.SecondaryLabel.Visible = shown;
                end
            catch
                % Without it the exponent also shows above the axis.
            end
            target = obj.Views.Processed.Axes.YLabel;
            if ~strcmp(string(target.String), label)
                target.String = label;
            end
        end

        function onSaveChosen(obj)
            [name, folder] = uiputfile('*.mat', 'Save the recipe', 'recipe.mat');
            if ~isequal(name, 0)
                obj.saveRecipe(fullfile(folder, name));
            end
        end

        function onLoadChosen(obj)
            [name, folder] = uigetfile('*.mat', 'Load a recipe');
            if ~isequal(name, 0)
                obj.loadRecipe(fullfile(folder, name));
            end
        end

        function warmForms(obj)
            % Build the settings form of every step type in the recipe now,
            % hidden, so that selecting a step only switches forms.
            if ~obj.hasWindow() || isempty(obj.Steps)
                return
            end
            for name = unique([obj.Steps.Name], 'stable')
                if name ~= obj.Form.Key
                    entry = obj.lookup(name);
                    obj.Form.show(name, entry.Options, struct());
                end
            end
            obj.syncSettings();
        end

        function syncHighlight(obj)
            % The marked spectrum in every plot that shows all the rows.
            rows = zeros(1, 0);
            if obj.Highlighted > 0
                rows = obj.Highlighted;
            end
            for view = [obj.Views.Raw, obj.Views.Processed]
                if view.NumSpectra == numel(obj.IsCal) && view.Prompt == "" && ...
                        ~isequal(reshape(view.Highlighted, 1, []), rows)
                    view.highlight(rows);
                end
            end
        end

        function name = codeName(obj)
            % The data's name in the generated code.
            name = obj.VariableName;
            if strlength(name) == 0 || ~isvarname(name)
                name = "Xcal";
                if obj.InputKind == "data"
                    name = "cal";
                    if obj.hasOthers()
                        name = "data";   % split into cal and test in the code
                    end
                end
            end
        end

        function changed = syncLink(obj, axisValues)
            % Pan and zoom both plots together while they share the raw
            % axis range. Not linkaxes: it reads the limits of both axes,
            % which makes MATLAB lay the whole figure out (hundreds of ms
            % the first time). A pan or zoom in one plot moves the other
            % (followRange); automatic limits are left alone.
            shared = min(axisValues) >= min(obj.RawAxis) && max(axisValues) <= max(obj.RawAxis);
            changed = shared ~= obj.IsLinked;
            if ~changed
                return
            end
            obj.IsLinked = shared;
            raw = obj.Views.Raw.Axes;
            processedAxes = obj.Views.Processed.Axes;
            obj.Following = true;
            if shared && raw.XLimMode == "manual"
                processedAxes.XLim = raw.XLim;   % manual limits: reading them costs nothing
            elseif ~shared
                set([raw, processedAxes], 'XLimMode', 'auto');
            end
            obj.Following = false;
        end

        function followRange(obj, target, limits)
            % The user panned or zoomed one plot: show the same range in the other.
            if ~obj.IsLinked || obj.Following || ~isvalid(target) || ~isvalid(target.Axes)
                return
            end
            ax = target.Axes;
            if ax.XLimMode == "manual" && isequal(ax.XLim, limits)
                return
            end
            obj.Following = true;
            try
                ax.XLim = limits;
            catch problem
                obj.Following = false;
                rethrow(problem);
            end
            obj.Following = false;
        end

        function syncList(obj)
            count = numel(obj.Steps);
            labels = strings(1, count);
            for k = 1:count
                labels(k) = stepLabel(k, obj.Steps(k));
            end
            if ~isequal(labels, obj.ListLabels)
                if count == 0
                    set(obj.UI.List, 'Items', {}, 'ItemsData', []);
                else
                    set(obj.UI.List, 'Items', cellstr(labels), 'ItemsData', 1:count);
                end
                obj.ListLabels = labels;
            end
            if count > 0
                if obj.Selected > 0
                    setIfChanged(obj.UI.List, 'Value', obj.Selected);
                elseif ~isempty(obj.UI.List.Value)
                    obj.UI.List.Value = {};
                end
            end
            bypassed = false(1, count);
            if count > 0
                bypassed = [obj.Steps.Bypassed];
            end
            style = [obj.Selected, bypassed];
            if ~isequal(style, obj.ListStyle)
                % A light accent tint on the selected step, muted italics
                % for the bypassed ones.
                T = patworks.app.internal.AppTheme;
                removeStyle(obj.UI.List);
                if obj.Selected > 0
                    addStyle(obj.UI.List, uistyle('BackgroundColor', T.ListSelection), ...
                        'item', obj.Selected);
                end
                if any(bypassed)
                    addStyle(obj.UI.List, uistyle('FontColor', T.MutedText, 'FontAngle', 'italic'), ...
                        'item', find(bypassed));
                end
                obj.ListStyle = style;
            end
            selectedOff = obj.Selected > 0 && bypassed(max(1, obj.Selected));
            if obj.UI.Bypass.Value ~= selectedOff
                obj.UI.Bypass.Value = selectedOff;
                text = 'Bypass';
                if selectedOff
                    text = 'Restore';
                end
                obj.UI.Bypass.Text = text;
            end
            % Set only what changes: every set is a message to the page.
            setIfChanged(obj.UI.Bypass, 'Enable', matlab.lang.OnOffSwitchState(obj.Selected > 0));
            setIfChanged(obj.UI.Remove, 'Enable', matlab.lang.OnOffSwitchState(obj.Selected > 0));
            setIfChanged(obj.UI.Up, 'Enable', matlab.lang.OnOffSwitchState(obj.Selected > 1));
            setIfChanged(obj.UI.Down, 'Enable', ...
                matlab.lang.OnOffSwitchState(obj.Selected > 0 && obj.Selected < count));
        end

        function syncSettings(obj)
            % One cached form per kind of step: selecting switches forms.
            if obj.Selected == 0
                obj.Form.show("");
                return
            end
            step = obj.Steps(obj.Selected);
            entry = obj.lookup(step.Name);
            obj.Form.show(step.Name, entry.Options, step.Values);
        end

        function onAddChosen(obj, dropdown)
            index = dropdown.Value;
            dropdown.Value = 0;
            if index > 0
                obj.addStep(obj.Library(index).Name, obj.Selected + 1);
            end
        end

        function onOptionEdited(obj, name, value)
            % A rejected value: the message under the settings and in the status line.
            obj.Form.clearError();
            try
                obj.setOption(obj.Selected, name, value);
            catch problem
                obj.Form.showError(string(problem.message), name, value);
                rethrow(problem);
            end
        end
    end
end

function from = firstChange(previous, steps)
    % First step of STEPS that differs from PREVIOUS (numel(STEPS)+1: none).
    shared = min(numel(previous), numel(steps));
    from = shared + 1;
    for k = 1:shared
        if ~isequal(previous(k), steps(k))
            from = k;
            return
        end
    end
end

function steps = emptySteps()
    steps = repmat(struct('Name', "", 'Class', "", 'Values', struct(), 'Bypassed', false), 1, 0);
end

function step = defaultStep(entry, meta, width, oneSided)
    % A new step of catalogue ENTRY with the app's starting settings for
    % the spectra that reach it (WIDTH variables, metadata META). ONESIDED:
    % for a given step with exactly one of Start and End (positionRange).
    if nargin < 4
        oneSided = false;
    end
    values = struct();
    range = positionRange(meta, width, oneSided);
    for option = entry.Options
        value = option.Default;
        if option.Kind == "position"
            value = range(1 + (value == "last"));
        end
        values.(option.Name) = value;
    end
    step = struct('Name', entry.Name, 'Class', entry.Class, 'Values', values, 'Bypassed', false);
end

function range = positionRange(meta, width, oneSided)
    % Start and End that keep every variable for the spectra that reach the
    % step, by the rule RangeSelector is fitted with (resolvePositionAxis):
    % indices (End = the first variable not kept) without an axis or on the
    % index axis 1:width, axis values otherwise. ONESIDED (a given step with
    % exactly one of Start and End empty): the ends of the axis as stored,
    % which is how RangeSelector reads an empty Start or End, also on a
    % descending axis.
    range = [1, width + 1];
    if ~isfield(meta, 'XAxis')
        return
    end
    axisValues = meta.XAxis;
    if ~(isnumeric(axisValues) && isreal(axisValues) && isvector(axisValues) && ...
            numel(axisValues) == width && all(isfinite(axisValues)))
        return
    end
    axisValues = reshape(double(axisValues), 1, []);
    if isequal(axisValues, 1:width)
        return
    end
    range = [min(axisValues), max(axisValues)];
    if oneSided
        range = [axisValues(1), axisValues(end)];
    end
end

function tf = sameProperty(a, b, name)
    % Property NAME of steps A and B holds the same value (a property that
    % cannot be read before fit counts as the same).
    try
        tf = isequal(a.(name), b.(name));
    catch
        tf = true;
    end
end

function text = superscript(power)
    % "⁻³" for -3: the exponent of ×10 in a label.
    digits = '⁰¹²³⁴⁵⁶⁷⁸⁹';
    shown = num2str(abs(power));
    text = string(digits(shown - '0' + 1));
    if power < 0
        text = "⁻" + text;
    end
end

function text = stepCall(step)
    names = string(fieldnames(step.Values)).';
    parts = strings(1, numel(names));
    for k = 1:numel(names)
        parts(k) = names(k) + "=" + literal(step.Values.(names(k)));
    end
    text = step.Name + "()";
    if ~isempty(parts)
        text = step.Name + "(" + strjoin(parts, ", ") + ")";
    end
end

function text = stepLabel(index, step)
    names = string(fieldnames(step.Values)).';
    text = index + "  " + step.Name;
    if step.Bypassed
        text = index + "  ⊘ " + step.Name;
    end
    if ~isempty(names)
        parts = strings(1, numel(names));
        for k = 1:numel(names)
            value = step.Values.(names(k));
            if isnumeric(value)
                shown = string(sprintf('%.4g', value));
            else
                shown = erase(literal(value), """");
            end
            parts(k) = names(k) + " " + shown;
        end
        text = text + "  ·  " + strjoin(parts, ", ");
    end
end

function text = literal(value)
    % MATLAB source text of a setting value that reads back as the same value.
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
    % Store settings in the class the step's constructor expects.
    switch option.Kind
        case "choice"
            if ~(ischar(value) || isstring(value)) || ~isscalar(string(value)) || ...
                    ~ismember(string(value), option.Choices)
                error('patworks:app:OptionValue', ...
                    '%s must be one of: %s.', option.Name, strjoin(option.Choices, ", "));
            end
            value = string(value);
        case "flag"
            if ~(islogical(value) || isnumeric(value)) || ~isscalar(value)
                error('patworks:app:OptionValue', '%s must be true or false.', option.Name);
            end
            value = logical(value);
        otherwise
            if ~isnumeric(value) || ~isscalar(value) || ~isreal(value) || ~isfinite(value)
                error('patworks:app:OptionValue', ...
                    '%s must be one finite real number.', option.Name);
            end
            value = double(value);
            if option.Kind == "power10" && value <= 0
                error('patworks:app:OptionValue', '%s must be positive.', option.Name);
            end
    end
end

function names = optionNames(options)
    names = strings(1, 0);
    if ~isempty(options)
        names = [options.Name];
    end
end

function library = stepLibrary()
    % The steps the app offers, with the settings it can edit. Default is
    % the value a new step starts with; Limits and Step shape the control
    % (for "power10" they apply to log10 of the value).
    none = repmat(optionSpec("None", "flag", false), 1, 0);
    method = optionSpec("Method", "choice", "mean", Choices=["mean", "median"]);
    library = [ ...
        libraryEntry("SNV", "Scatter", none), ...
        libraryEntry("MSC", "Scatter", method), ...
        libraryEntry("EMSC", "Scatter", [optionSpec("Order", "integer", 2, Limits=[0 6]), method]), ...
        libraryEntry("VectorNormalizer", "Scatter", optionSpec("LNorm", "integer", 2, Limits=[1 2])), ...
        libraryEntry("SavGol", "Derivative", [ ...
            optionSpec("Window", "integer", 15, Limits=[3 301], Step=2), ...
            optionSpec("PolyOrder", "integer", 2, Limits=[0 6]), ...
            optionSpec("Derivative", "integer", 1, Limits=[0 4])]), ...
        libraryEntry("NorrisWilliamsDerivative", "Derivative", [ ...
            optionSpec("Window", "integer", 5, Limits=[3 301]), ...
            optionSpec("GapSize", "integer", 3, Limits=[1 101]), ...
            optionSpec("Derivative", "integer", 1, Limits=[1 2])]), ...
        libraryEntry("WhittakerFilter", "Smoothing", ...
            optionSpec("Lambda", "power10", 1e4, Limits=[-2 9], Step=0.5)), ...
        libraryEntry("PolynomialBaseline", "Baseline", optionSpec("Order", "integer", 2, Limits=[0 8])), ...
        libraryEntry("LinearBaseline", "Baseline", none), ...
        libraryEntry("AsLS", "Baseline", [ ...
            optionSpec("Lambda", "power10", 1e5, Limits=[0 9], Step=0.5), ...
            optionSpec("Asymmetry", "number", 0.01, Limits=[0.001 0.5], Step=0.005)]), ...
        libraryEntry("RubberbandBaseline", "Baseline", none), ...
        libraryEntry("MeanCenter", "Scaling", none), ...
        libraryEntry("StandardScaler", "Scaling", [ ...
            optionSpec("WithMean", "flag", true), optionSpec("WithStd", "flag", true)]), ...
        libraryEntry("ParetoScaler", "Scaling", optionSpec("P", "number", 0.5, Limits=[0 1], Step=0.1)), ...
        libraryEntry("RangeSelector", "Range", [ ...
            optionSpec("Start", "position", "first"), optionSpec("End", "position", "last")])];
end

function entry = libraryEntry(name, group, options)
    entry = struct('Name', string(name), 'Group', string(group), ...
        'Class', "patworks.preprocessing." + string(name), 'Options', {options});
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

function setIfChanged(target, name, value)
    % Set a property of a control only when its value changes.
    if ~isequal(target.(name), value)
        target.(name) = value;
    end
end
