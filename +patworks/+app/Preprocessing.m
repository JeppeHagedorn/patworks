classdef Preprocessing < patworks.app.internal.AppWindow
    %Preprocessing - Build a preprocessing recipe interactively on live spectra
    %   APP = patworks.app.Preprocessing(CAL) opens a window on the
    %   calibration spectra CAL (a patworks.SpectralData or a matrix with
    %   samples in rows). Add preprocessing steps from a list, reorder or
    %   remove them and edit their settings; the raw and the preprocessed
    %   spectra are redrawn after every change, and the Code box holds the
    %   patworks.Pipeline script that gives the same result. "Use recipe"
    %   hands the recipe back (result, Committed event). Use it to try
    %   recipes on your spectra; use PreprocessingInspector to review a
    %   pipeline that is already fitted.
    %
    %   Experimental: names and layout may change until the apps are
    %   released (docs/APPS.md).
    %
    %   APP = patworks.app.Preprocessing() opens the calibration spectra of
    %   the bundled beer data.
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
    %       Y   - one number per spectrum, used only to colour the spectra
    %             (default: the first response of a SpectralData)
    %
    %   Options:
    %       Axis       - one coordinate per variable, with a matrix only
    %                    ([] = the axis of the data, else 1..p). A
    %                    SpectralData carries its own axis: giving Axis
    %                    with one is an error (patworks:app:AxisWithData)
    %       Steps      - names of the steps to start with, e.g.
    %                    ["SNV" "SavGol"] (default none); see catalogue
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
    %                    a SpectralData and Xcal for a matrix)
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
    %       setOption(APP, K, NAME, VALUE) - change one setting of step K
    %       selectStep(APP, K)             - select step K (0 = none)
    %       previewSelected(APP, TF)       - show the spectra after the
    %                                        selected step instead of after
    %                                        the last one
    %       showAllLines(APP, TF)          - draw every spectrum as a line
    %                                        at all times
    %       processed(APP, K)              - spectra after the first K steps
    %                                        (default: all steps)
    %       result(APP)                    - struct: Recipe (unfitted
    %                                        Pipeline), Fitted (fitted on
    %                                        CAL) and Processed
    %       generateCode(APP)              - the recipe as a MATLAB script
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
    %       Steps           - struct array: Name, Class, Values (the settings)
    %       Selected        - index of the selected step (0 = none)
    %       Pipeline        - the recipe fitted with patworks.Pipeline/fit
    %                         on CAL ([] without steps)
    %       PreviewSelected - the lower plot shows the selected step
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
    %       Each step is fitted on the spectra it is given. Pass calibration
    %       spectra only, and refit the recipe inside cross-validation
    %       (patworks.modelSelection.crossValidate) to judge a model.
    %       While you edit, a change to step K refits steps K and later on
    %       the cached result of the earlier steps; result and Pipeline
    %       refit the whole recipe with Pipeline/fit, so they are identical
    %       to what generateCode gives. Drag to pan and scroll to zoom along
    %       the axis, double-click to see all of it again; the vertical
    %       range follows the part of the axis that is visible. Keyboard
    %       shortcuts and mouse actions: F1 in the window.
    %       Guide: docs/APPS.md and docs/PREPROCESSING.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       app = patworks.app.Preprocessing(d.role("calibration"), Steps=["SNV" "SavGol"], Visible="off");
    %       setOption(app, 2, "Window", 21);
    %       r = result(app);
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
    end

    properties (SetAccess = private, Hidden)
        Views = struct('Raw', [], 'Processed', [], 'Scale', [])   % SpectraView of each plot, ColorScale
    end

    properties (Access = private)
        Input                   % The data as given (for fit and result)
        X                       % Calibration spectra, n-by-p
        ColorValues = []        % One value per spectrum, or []
        ColorLabel (1,1) string = ""
        RawAxis                 % Display axis of the raw spectra, 1-by-p
        AxisLabel (1,1) string = "Variable"
        DataName (1,1) string = ""
        VariableName (1,1) string = ""   % Name of the data in the generated code
        SignalLabel (1,1) string = ""    % What the spectra measure (y label)
        Cohort = "Calibration"           % Cohort of each spectrum (legend)
        SampleIDs = strings(0, 1)        % Names in the data tips
        InputKind (1,1) string = "matrix"   % "matrix", "matrix+axis" or "data"
        Library                 % Step catalogue
        Stages = cell(1, 0)     % Stages{k+1}: spectra after k steps (preview cache)
        StageMeta = cell(1, 0)  % StageMeta{k+1}: metadata after k steps
        StageStamps = zeros(1, 0)   % Identity of each cached stage
        StampCount (1,1) double = 0
        FittedSteps = cell(1, 0)    % Steps fitted on the cache
        StepSupport = cell(1, 0)    % getSupport() of each fitted step, [] for a step without one
        FittedPipeline = []         % Pipeline/fit of the recipe, made on demand
        UI = struct()           % Controls
        Form = []               % SettingsForm of the selected step
        ListLabels = strings(1, 0)
        TintedItem (1,1) double = 0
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
                options.Steps {mustBeText} = strings(1, 0)
                options.LineBudget (1,1) double {mustBePositive} = 2e5
                options.IdleDelay (1,1) double {mustBePositive} = 0.7
                options.VariableName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Preprocessing"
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
            context = obj.readData(data, y, options.Axis);
            obj.Stages = {obj.X};
            obj.StageMeta = {context};
            obj.StageStamps = obj.newStamp();
            obj.State = struct('Steps', emptySteps(), 'Selected', 0);
            names = reshape(string(options.Steps), 1, []);
            for k = 1:numel(names)
                % The starting settings of a step can depend on the axis that reaches it.
                candidate = obj.State;
                candidate.Steps(end+1) = obj.newStep(names(k), k);
                candidate.Selected = k;
                obj.apply(candidate);
                obj.State = candidate;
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
        end

        function steps = get.Steps(obj)
            steps = obj.State.Steps;
        end

        function index = get.Selected(obj)
            index = obj.State.Selected;
        end

        function pipeline = get.Pipeline(obj)
            if isempty(obj.State.Steps)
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
            obj.PreviewSelected = enabled;
            action = "Showing the spectra after every step";
            if enabled
                action = "Showing the spectra after the selected step";
            end
            obj.refreshView(action);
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
            %   first K steps (K = 0: the raw spectra). These are the
            %   spectra the window draws; result(APP) gives the output of
            %   the fitted Pipeline.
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
            %       Recipe    - the unfitted patworks.Pipeline ([] without steps)
            %       Fitted    - fit(Recipe, CAL) ([] without steps)
            %       Processed - transform(Fitted, CAL) (CAL without steps)
            %   They are identical (isequal) to what generateCode(APP) makes.
            %
            %   See also generateCode, commit
            arguments
                obj (1,1) patworks.app.Preprocessing
            end
            value = struct('Recipe', [], 'Fitted', [], 'Processed', obj.Input);
            if isempty(obj.Steps)
                return
            end
            [value.Recipe, fitArgs] = obj.recipe();
            value.Fitted = obj.Pipeline;
            value.Processed = transform(value.Fitted, obj.Input, fitArgs{2:end});
        end

        function code = generateCode(obj)
            %generateCode - The recipe as a MATLAB script
            %   CODE = generateCode(APP) returns a string with the
            %   patworks.Pipeline that reproduces result(APP). It imports
            %   patworks.preprocessing, so the steps have their short names.
            %   The data is the variable you passed to the app (cal for a
            %   SpectralData and Xcal for a matrix when it had no name, see
            %   VariableName); an Axis passed to the app is axisValues. It
            %   defines recipe, fitted and Xpre (pre for a SpectralData).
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
            calls = strings(1, numel(obj.Steps));
            for k = 1:numel(obj.Steps)
                calls(k) = stepCall(obj.Steps(k));
            end
            lines(end+1) = "import patworks.preprocessing.*";
            lines(end+1) = "recipe = patworks.Pipeline({ ...";
            lines = [lines, "    " + calls(1:end-1) + ", ...", "    " + calls(end) + "});"];
            name = obj.codeName();
            switch obj.InputKind
                case "data"
                    lines(end+1) = "fitted = fit(recipe, " + name + ");";
                    lines(end+1) = "pre = transform(fitted, " + name + ");";
                case "matrix+axis"
                    lines(end+1) = "context = struct(""XAxis"", axisValues(:).');";
                    lines(end+1) = "fitted = fit(recipe, " + name + ", [], Metadata=context);";
                    lines(end+1) = "Xpre = transform(fitted, " + name + ", Metadata=context);";
                otherwise
                    lines(end+1) = "fitted = fit(recipe, " + name + ");";
                    lines(end+1) = "Xpre = transform(fitted, " + name + ");";
            end
            code = strjoin(lines, newline);
        end

        function resetView(obj)
            %resetView - Show the full axis in both plots
            %   resetView(APP) undoes zooming and panning.
            %
            %   See also previewSelected
            arguments
                obj (1,1) patworks.app.Preprocessing
            end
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
            named = cellfun(@(a) (isStringScalar(a) || (ischar(a) && isrow(a))) && ...
                strcmpi(a, 'VariableName'), varargin);
            if nargin >= 1 && ~any(named)
                name = "";
                try
                    name = string(inputname(1));
                catch
                end
                if strlength(name) > 0
                    varargin = [varargin, {'VariableName', name}];
                end
            end
            app = patworks.app.Preprocessing(varargin{:});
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
            from = firstChange(previous, candidate.Steps);
            [stages, meta, fitted, support] = obj.evaluate(candidate.Steps, from);
            stamps = obj.StageStamps(1:from);
            for k = from + 1:numel(stages)
                stamps(k) = obj.newStamp();
            end
            obj.Stages = stages;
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
            obj.UI.Preview.Value = obj.PreviewSelected;
            obj.UI.AllLines.Value = obj.Views.Processed.AllLines;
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
                if isempty(obj.Steps)
                    bottom.setPrompt("Add a step to see the preprocessed spectra");
                else
                    axisValues = obj.stageAxis(count);
                    % Every stage keeps the rows: the same cohorts and names.
                    bottom.setData(obj.Stages{count + 1}, axisValues, Cohort=obj.Cohort, ...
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
                    label = "After step " + count;
                    if ~strcmp(bottom.Axes.YLabel.String, label)
                        bottom.Axes.YLabel.String = label;   % the text object stays; only its string changes
                    end
                end
                obj.DrawnStage = stage;
            end
            bottom.setTitle(obj.stageTitle(count));
            obj.phase("lower plot: link, labels, title");
        end

        function tf = sameResult(~, a, b)
            % The selected step is part of the view, not of the recipe.
            tf = isequal(a.Steps, b.Steps);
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

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓", "Select the previous or next step"; ...
                "Delete", "Remove the selected step"; ...
                "Ctrl+C", "Copy the recipe as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help"];
        end
    end

    methods (Access = private)
        function context = readData(obj, data, y, axisValues)
            % Unwrap the input into spectra, axis, colour values and metadata.
            if isnumeric(data) && isempty(data)
                bundled = patworks.datasets.load("beer");
                data = bundled.role("calibration");
            end
            obj.Input = data;
            context = struct();
            if isa(data, 'patworks.SpectralData')
                obj.X = patworks.internal.matrix(data.X);
                obj.RawAxis = data.Axis;
                obj.AxisLabel = axisLabel(data);
                obj.DataName = data.Name;
                obj.InputKind = "data";
                context = metadata(data);
                if isfield(data.Info, 'SignalLabel')
                    obj.SignalLabel = string(data.Info.SignalLabel);
                end
                samples = data.Samples;
                if ismember('Role', samples.Properties.VariableNames)
                    roles = string(samples.Role);
                    roles(ismissing(roles) | strlength(roles) == 0) = "calibration";
                    obj.Cohort = upper(extractBefore(roles, 2)) + extractAfter(roles, 1);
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
            if numel(obj.SampleIDs) ~= size(obj.X, 1)
                obj.SampleIDs = "Spectrum " + string((1:size(obj.X, 1)).');
            end
            if ~isempty(y)
                if ~(isnumeric(y) || islogical(y)) || ~isreal(y) || ~isvector(y) || ...
                        numel(y) ~= size(obj.X, 1)
                    error('patworks:app:TargetSize', ...
                        'Y must hold one real number per spectrum.');
                end
                obj.ColorValues = double(y(:));
                if strlength(obj.ColorLabel) == 0
                    obj.ColorLabel = "y";
                end
            end
        end

        function [recipe, fitArgs] = recipe(obj)
            % The unfitted Pipeline, built as generateCode writes it, and
            % the extra arguments of fit for the kind of input.
            steps = cell(1, numel(obj.Steps));
            for k = 1:numel(obj.Steps)
                steps{k} = obj.makeStep(obj.Steps(k));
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

        function [stages, meta, fitted, support] = evaluate(obj, steps, from)
            % Refit steps FROM..end on the cached result of the earlier steps.
            stages = obj.Stages(1:from);
            meta = obj.StageMeta(1:from);
            fitted = obj.FittedSteps(1:from-1);
            support = obj.StepSupport(1:from-1);
            for k = from:numel(steps)
                [stages{k+1}, fitted{k}] = fitTransform(obj.makeStep(steps(k)), ...
                    stages{k}, [], Metadata=meta{k});
                meta{k+1} = fitted{k}.transformMetadata(meta{k});
                % Recorded once per fit, so drawing never asks the step.
                support{k} = [];
                if ismethod(fitted{k}, 'getSupport')
                    support{k} = fitted{k}.getSupport();
                end
            end
        end

        function step = newStep(obj, name, position)
            entry = obj.lookup(name);
            meta = obj.StageMeta{position};
            width = size(obj.Stages{position}, 2);
            values = struct();
            for option = entry.Options
                value = option.Default;
                if option.Kind == "position"
                    % Axis values when an axis reaches the step, else indices
                    % (End is then the first variable not kept).
                    range = [1, width + 1];
                    if isfield(meta, 'XAxis') && numel(meta.XAxis) == width
                        range = [min(meta.XAxis), max(meta.XAxis)];
                    end
                    value = range(1 + (value == "last"));
                end
                values.(option.Name) = value;
            end
            step = struct('Name', entry.Name, 'Class', entry.Class, 'Values', values);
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
                count = obj.Selected;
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
            if strlength(obj.DataName) > 0
                text = obj.DataName + "  ·  " + text;
            end
        end

        function text = stageTitle(obj, count)
            total = numel(obj.Steps);
            if total == 0
                text = "Preprocessed spectra";
            elseif count == total
                text = "After all " + total + " steps";
                if total == 1
                    text = "After " + obj.Steps(1).Name;
                end
            else
                text = "After step " + count + " of " + total + ": " + obj.Steps(count).Name;
            end
        end

        % ---- window ----------------------------------------------------

        function buildControls(obj, lineBudget)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            side.RowHeight = {row, row, heading, '1x', row, heading, 'fit', ...
                heading, row, row, heading, '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;

            summary = obj.dataSummary();
            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, ...
                'FontColor', T.MutedText, 'Tag', 'Summary');
            library = obj.Library;
            obj.UI.Add = uidropdown(side, 'Tag', 'AddStep', ...
                'Items', cellstr(["Add a step …", [library.Group] + ":  " + [library.Name]]), ...
                'ItemsData', 0:numel(library), 'Value', 0, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onAddChosen(source)));
            T.heading(side, 'Recipe');
            obj.UI.List = uilistbox(side, 'Tag', 'StepList', 'Items', {}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.selectStep(source.Value)));

            % The buttons sit 4 px below the list, as every row of the sidebar.
            buttons = uigridlayout(side, [1 3], 'ColumnWidth', {44, 44, '1x'}, ...
                'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.Up = uibutton(buttons, 'Text', '↑', 'Tag', 'MoveUp', 'Tooltip', 'Move the step earlier', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.moveStep(obj.Selected, -1)));
            obj.UI.Down = uibutton(buttons, 'Text', '↓', 'Tag', 'MoveDown', 'Tooltip', 'Move the step later', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.moveStep(obj.Selected, 1)));
            obj.UI.Remove = uibutton(buttons, 'Text', 'Remove step', 'Tag', 'Remove', ...
                'Tooltip', 'Remove the selected step (Delete)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.removeStep(obj.Selected)));

            T.heading(side, 'Settings');
            obj.Form = patworks.app.internal.SettingsForm(side, ...
                Callback=@(name, value) obj.guarded(@() obj.onOptionEdited(name, value)));
            obj.own(obj.Form);

            T.heading(side, 'View');
            previewRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.Preview = uicheckbox(previewRow, 'Tag', 'Preview', ...
                'Text', 'Show after the selected step', 'Value', obj.PreviewSelected, ...
                'Tooltip', 'The lower plot shows the spectra after the selected step, not after every step', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.previewSelected(source.Value)));
            options = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            % Within the line budget every edit draws every line: no choice
            % to offer, its row closes and Reset view joins the row above.
            dense = numel(obj.X) > lineBudget;
            obj.UI.AllLines = uicheckbox(options, 'Tag', 'AllLines', 'Text', 'Draw every line while editing', ...
                'Tooltip', 'Above the line budget, edits show a density image of every spectrum first', ...
                'Visible', matlab.lang.OnOffSwitchState(dense), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showAllLines(source.Value)));
            resetParent = previewRow;
            if dense
                resetParent = options;
            else
                side.RowHeight{10} = 0;
            end
            obj.UI.Reset = uibutton(resetParent, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show the whole axis (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));
            obj.UI.Reset.Layout.Column = 2;

            T.heading(side, 'Code');
            obj.UI.Code = uitextarea(side, 'Tag', 'Code', 'Editable', 'off', ...
                'FontName', T.codeFont(), 'FontSize', T.CodeFontSize, 'WordWrap', 'on');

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
                YLabel=rawLabel, Tag="RawView");
            processedView = patworks.app.internal.SpectraView(stack, common{:}, ...
                YLabel="After step 1", XLabel=obj.AxisLabel, Tag="ProcessedView");
            if ~isempty(limits)
                % One colour bar in the east tile spans both plots.
                scale = patworks.app.internal.ColorScale([raw.Axes, processedView.Axes], limits, ...
                    obj.ColorLabel, Tag="ColorScale");
                obj.own(scale);
                obj.Views.Scale = scale;
            end
            obj.addView(raw);
            obj.addView(processedView);
            raw.ResetFcn = @() obj.guarded(@() obj.resetView());
            raw.XLimitsChangedFcn = @(limits) obj.followRange(processedView, limits);
            processedView.XLimitsChangedFcn = @(limits) obj.followRange(raw, limits);
            processedView.ResetFcn = raw.ResetFcn;
            obj.Views.Raw = raw;
            obj.Views.Processed = processedView;
            raw.setData(obj.X, obj.RawAxis, Cohort=obj.Cohort, SampleIDs=obj.SampleIDs);
            obj.DrawnStage = [NaN NaN];
        end

        function name = codeName(obj)
            % The data's name in the generated code.
            name = obj.VariableName;
            if strlength(name) == 0 || ~isvarname(name)
                name = "Xcal";
                if obj.InputKind == "data"
                    name = "cal";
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
                    obj.UI.List.Value = obj.Selected;
                else
                    obj.UI.List.Value = {};
                end
            end
            if obj.Selected ~= obj.TintedItem
                % A light accent tint on the selected step.
                T = patworks.app.internal.AppTheme;
                removeStyle(obj.UI.List);
                if obj.Selected > 0
                    addStyle(obj.UI.List, uistyle('BackgroundColor', T.ListSelection), ...
                        'item', obj.Selected);
                end
                obj.TintedItem = obj.Selected;
            end
            obj.UI.Remove.Enable = matlab.lang.OnOffSwitchState(obj.Selected > 0);
            obj.UI.Up.Enable = matlab.lang.OnOffSwitchState(obj.Selected > 1);
            obj.UI.Down.Enable = matlab.lang.OnOffSwitchState(obj.Selected > 0 && obj.Selected < count);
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
                obj.Form.showError(string(problem.message));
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
    steps = repmat(struct('Name', "", 'Class', "", 'Values', struct()), 1, 0);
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
