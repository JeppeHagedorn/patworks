classdef PreprocessingApp < handle
    %PreprocessingApp - Build a preprocessing recipe interactively on live spectra
    %   APP = patworks.inspector.PreprocessingApp(CAL) opens an app on the
    %   calibration spectra CAL (a patworks.SpectralData or a matrix with
    %   samples in rows). Add preprocessing steps from a list, reorder or
    %   remove them and edit their settings; the raw and the preprocessed
    %   spectra are redrawn after every change, and the Code box holds the
    %   patworks.Pipeline script that gives the same result. Use it to try
    %   recipes on your spectra; use PreprocessingInspector to review a
    %   pipeline that is already fitted.
    %
    %   Experimental: this is a prototype for judging how a PATworks app
    %   looks and responds. Names and layout may change.
    %
    %   APP = patworks.inspector.PreprocessingApp() opens the calibration
    %   spectra of the bundled beer data.
    %
    %   APP = patworks.inspector.PreprocessingApp(X, Y, Name=Value) colours
    %   the spectra by Y and sets the options below.
    %
    %   Inputs:
    %       CAL - calibration spectra: SpectralData or numeric matrix
    %       Y   - one number per spectrum, used only to colour the spectra
    %             (default: the first response of a SpectralData)
    %
    %   Options:
    %       Axis       - one coordinate per variable ([] = the axis of the
    %                    data, else 1..p)
    %       Steps      - names of the steps to start with, e.g.
    %                    ["SNV" "SavGol"] (default none); see catalogue
    %       Renderer   - "batched" (default) draws the spectra of one colour
    %                    level as one line object, at most 64 objects;
    %                    "lines" draws one line object per spectrum (slower)
    %       MaxSpectra - largest number of spectra drawn (default 500); a
    %                    larger set is drawn as an evenly spaced subset, the
    %                    steps are always fitted on all spectra
    %       Visible    - "on" (default) or "off" (create the app hidden)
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
    %       processed(APP, K)              - spectra after the first K steps
    %                                        (default: all steps)
    %       generateCode(APP)              - the recipe as a MATLAB script
    %       resetView(APP)                 - show the full axis again
    %       delete(APP)                    - close the app
    %       patworks.inspector.PreprocessingApp.catalogue() - table of the
    %                                        steps the app offers
    %   Every change through these methods does what the same action in the
    %   window does. A change that a step rejects (for example PolyOrder not
    %   below Window) raises that step's error and leaves the recipe as it was.
    %
    %   Properties:
    %       Figure          - the app window
    %       Steps           - struct array: Name, Class, Values (the settings)
    %       Pipeline        - the fitted patworks.Pipeline ([] without steps)
    %       Selected        - index of the selected step (0 = none)
    %       Timings         - table with one row per change: Action, Step,
    %                         ComputeMs (fit and transform), DrawMs (window
    %                         update) and TotalMs
    %       StartupSeconds  - time from the call until the window was drawn
    %       Status          - text of the status line
    %       Renderer, PreviewSelected, NumShown - display state
    %
    %   Notes:
    %       Each step is fitted on the spectra it is given. Pass calibration
    %       spectra only, and refit the recipe inside cross-validation
    %       (patworks.modelSelection.crossValidate) to judge a model.
    %       A change to step K refits steps K and later; earlier results are
    %       reused. Drag to pan and scroll to zoom along the axis; the
    %       vertical range follows the part of the axis that is visible.
    %       DrawMs is the time MATLAB takes to bring the window up to date
    %       (drawnow). It depends on the graphics hardware: measure it with a
    %       visible window on the computer you work on
    %       (tools/benchmarkPreprocessingApp.m).
    %       Guide: docs/PREPROCESSING.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       app = patworks.inspector.PreprocessingApp(d.role("calibration"), Steps=["SNV" "SavGol"], Visible="off");
    %       setOption(app, 2, "Window", 21);
    %       disp(generateCode(app))
    %       delete(app)
    %
    %   See also patworks.inspector.PreprocessingInspector, patworks.Pipeline,
    %       patworks.plot.spectra, patworks.plot.preprocessing

    properties (SetAccess = private)
        Figure                              % The app window (uifigure)
        Steps                               % Recipe: Name, Class, Values per step
        Selected (1,1) double = 0           % Selected step (0 = none)
        Renderer (1,1) string = "batched"   % "batched" or "lines"
        PreviewSelected (1,1) logical = false % Show the spectra after the selected step
        Timings                             % One row per change
        StartupSeconds (1,1) double = NaN   % Call to first drawn window
        Status (1,1) string = ""            % Text of the status line
    end

    properties (Dependent, SetAccess = private)
        Pipeline   % Fitted patworks.Pipeline of the recipe ([] without steps)
        NumShown   % Number of spectra drawn
    end

    properties (Access = private)
        X                       % Calibration spectra, n-by-p
        ColorValues = []        % One value per spectrum, or []
        ColorLabel (1,1) string = ""
        RawAxis                 % Display axis of the raw spectra, 1-by-p
        AxisLabel (1,1) string = "Variable"
        DataName (1,1) string = ""
        InputKind (1,1) string = "matrix"   % "matrix", "matrix+axis" or "data"
        Stages = cell(1,0)      % Stages{k+1}: spectra after k steps
        StageMeta = cell(1,0)   % StageMeta{k+1}: metadata after k steps
        Fitted = cell(1,0)      % Fitted steps
        Shown = []              % Rows of X that are drawn
        Groups = {}             % Rows of Shown per line object
        GroupColors = zeros(0,3)
        ColorLimits = []
        Library                 % Step catalogue
        UI = struct()           % Controls
        Axes                    % [raw processed]
        Lines = cell(1,2)       % Line objects per axes
        DrawnAxis = cell(1,2)
        DrawnData = cell(1,2)
        DrawnCount (1,1) double = -1   % Steps behind the drawn spectra (-1 = redraw)
        IsLinked (1,1) logical = false
    end

    methods
        function obj = PreprocessingApp(data, y, options)
            arguments
                data = []
                y = []
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Steps {mustBeText} = strings(1,0)
                options.Renderer {mustBeTextScalar, mustBeMember(options.Renderer, ["batched", "lines"])} = "batched"
                options.MaxSpectra (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 500
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            visible = patworks.internal.onOff(options.Visible);
            obj.Steps = emptySteps();
            obj.Timings = emptyTimings();
            obj.Renderer = string(options.Renderer);
            obj.Library = stepLibrary();
            context = obj.readData(data, y, options.Axis);
            count = size(obj.X, 1);
            obj.Shown = unique(round(linspace(1, count, min(count, double(options.MaxSpectra)))));
            obj.buildGroups();

            names = reshape(string(options.Steps), 1, []);
            obj.Stages = {obj.X};
            obj.StageMeta = {context};
            steps = emptySteps();
            for k = 1:numel(names)
                % The starting settings of a step can depend on the axis that reaches it.
                steps(end+1) = obj.newStep(names(k), k); %#ok<AGROW>
                [obj.Stages, obj.StageMeta, obj.Fitted] = obj.evaluate(steps, k);
            end
            obj.Steps = steps;
            obj.Selected = numel(steps);

            try
                obj.build();
                obj.drawStage(1, obj.X, obj.RawAxis);
                obj.fitY(1);
                obj.refresh("opened", true);
                obj.Figure.Visible = char(visible);
                drawnow;
            catch problem
                if obj.hasWindow()
                    delete(obj.Figure);
                end
                rethrow(problem);
            end
            obj.StartupSeconds = toc(started);
            obj.setStatus(sprintf('opened in %.1f s', obj.StartupSeconds));
        end

        function delete(obj)
            %DELETE - Close the app window
            %   DELETE(APP) closes the window; APP is no longer usable.
            %
            %   See also patworks.inspector.PreprocessingApp
            if ~isempty(obj.Figure) && isvalid(obj.Figure)
                delete(obj.Figure);
            end
        end

        function pipeline = get.Pipeline(obj)
            pipeline = [];
            if ~isempty(obj.Fitted)
                pipeline = patworks.Pipeline.fromFittedSteps(obj.Fitted);
            end
        end

        function count = get.NumShown(obj)
            count = numel(obj.Shown);
        end

        function addStep(obj, name, position)
            %addStep - Insert a step from the catalogue into the recipe
            %   addStep(APP, NAME) adds the step NAME (see catalogue) at the
            %   end with the app's starting settings and selects it.
            %
            %   addStep(APP, NAME, POSITION) inserts it as step POSITION.
            %
            %   See also removeStep, setOption, catalogue
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
                name {mustBeTextScalar}
                position (1,1) double {mustBeInteger, mustBePositive} = numel(obj.Steps) + 1
            end
            if position > numel(obj.Steps) + 1
                error('patworks:inspector:StepIndex', ...
                    'Position must be between 1 and %d.', numel(obj.Steps) + 1);
            end
            step = obj.newStep(string(name), position);
            steps = [obj.Steps(1:position-1), step, obj.Steps(position:end)];
            obj.apply(steps, position, position, "add " + step.Name, true);
        end

        function removeStep(obj, index)
            %removeStep - Remove a step from the recipe
            %   removeStep(APP, K) removes step K and refits the later steps.
            %
            %   See also addStep, moveStep
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
                index (1,1) double
            end
            obj.mustBeStep(index);
            name = obj.Steps(index).Name;
            steps = obj.Steps;
            steps(index) = [];
            obj.apply(steps, index, min(index, numel(steps)), "remove " + name, true);
        end

        function moveStep(obj, index, offset)
            %moveStep - Move a step earlier or later in the recipe
            %   moveStep(APP, K, OFFSET) moves step K by OFFSET places
            %   (-1 = one earlier, +1 = one later) and keeps it selected.
            %
            %   See also addStep, removeStep
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
                index (1,1) double
                offset (1,1) double {mustBeInteger}
            end
            obj.mustBeStep(index);
            target = index + offset;
            obj.mustBeStep(target);
            order = 1:numel(obj.Steps);
            order(index) = [];
            order = [order(1:target-1), index, order(target:end)];
            obj.apply(obj.Steps(order), min(index, target), target, ...
                "move " + obj.Steps(index).Name, true);
        end

        function setOption(obj, index, name, value)
            %setOption - Change one setting of a step
            %   setOption(APP, K, NAME, VALUE) sets option NAME of step K to
            %   VALUE (the value the step's constructor takes) and refits
            %   step K and the later steps.
            %
            %   See also addStep, catalogue
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
                index (1,1) double
                name {mustBeTextScalar}
                value
            end
            obj.changeOption(index, string(name), value, true);
        end

        function selectStep(obj, index)
            %selectStep - Select the step whose settings are shown
            %   selectStep(APP, K) selects step K; K = 0 clears the selection.
            %
            %   See also previewSelected, setOption
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
                index (1,1) double
            end
            if index ~= 0
                obj.mustBeStep(index);
            end
            obj.Selected = index;
            obj.refresh("select step " + index, true);
        end

        function previewSelected(obj, enabled)
            %previewSelected - Show the spectra after the selected step
            %   previewSelected(APP, true) draws the spectra after the
            %   selected step; previewSelected(APP, false) draws them after
            %   the last step (the default).
            %
            %   See also selectStep, processed
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
                enabled (1,1) logical = true
            end
            obj.PreviewSelected = enabled;
            obj.refresh("preview", false);
        end

        function spectra = processed(obj, count)
            %PROCESSED - Spectra after the first steps of the recipe
            %   XP = PROCESSED(APP) returns all calibration spectra after
            %   every step. XP = PROCESSED(APP, K) returns them after the
            %   first K steps (K = 0: the raw spectra).
            %
            %   See also generateCode, patworks.Pipeline
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
                count (1,1) double {mustBeInteger, mustBeNonnegative} = numel(obj.Steps)
            end
            if count > numel(obj.Steps)
                error('patworks:inspector:StepIndex', ...
                    'The recipe has %d steps.', numel(obj.Steps));
            end
            spectra = obj.Stages{count + 1};
        end

        function code = generateCode(obj)
            %generateCode - The recipe as a MATLAB script
            %   CODE = generateCode(APP) returns a string with the
            %   patworks.Pipeline that reproduces the app's result: Xcal is
            %   the calibration matrix (cal for a SpectralData, axisValues
            %   for an Axis passed to the app).
            %
            %   See also processed, patworks.Pipeline
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
            end
            lines = "% Recipe built in patworks.inspector.PreprocessingApp";
            if isempty(obj.Steps)
                code = strjoin([lines, "% Add a step to build a recipe."], newline);
                return
            end
            calls = strings(1, numel(obj.Steps));
            for k = 1:numel(obj.Steps)
                calls(k) = obj.stepCall(obj.Steps(k));
            end
            lines(end+1) = "recipe = patworks.Pipeline({ ...";
            lines = [lines, "    " + calls(1:end-1) + ", ...", "    " + calls(end) + "});"];
            switch obj.InputKind
                case "data"
                    lines(end+1) = "fitted = fit(recipe, cal);   % cal: calibration SpectralData";
                    lines(end+1) = "pre = transform(fitted, cal);";
                case "matrix+axis"
                    lines(end+1) = "context = struct(""XAxis"", axisValues);";
                    lines(end+1) = "fitted = fit(recipe, Xcal, [], Metadata=context);";
                    lines(end+1) = "Xpre = transform(fitted, Xcal, Metadata=context);";
                otherwise
                    lines(end+1) = "fitted = fit(recipe, Xcal);   % Xcal: calibration spectra";
                    lines(end+1) = "Xpre = transform(fitted, Xcal);";
            end
            code = strjoin(lines, newline);
        end

        function resetView(obj)
            %resetView - Show the full axis in both plots
            %   resetView(APP) undoes zooming and panning.
            %
            %   See also previewSelected
            arguments
                obj (1,1) patworks.inspector.PreprocessingApp
            end
            if ~obj.hasWindow()
                return
            end
            if obj.IsLinked
                xlim(obj.Axes(1), [min(obj.RawAxis), max(obj.RawAxis)]);
            else
                set(obj.Axes, 'XLimMode', 'auto');
            end
            obj.fitY(1);
            obj.fitY(2);
        end
    end

    methods (Static)
        function steps = catalogue()
            %CATALOGUE - Table of the steps the app offers
            %   T = patworks.inspector.PreprocessingApp.catalogue() returns
            %   one row per step: Name, Group, Class and Options (the names
            %   of the settings the app can edit).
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

    methods (Access = private)
        function context = readData(obj, data, y, axisValues)
            % Unwrap the input into spectra, axis, colour values and metadata.
            if isnumeric(data) && isempty(data)
                bundled = patworks.datasets.load("beer");
                data = bundled.role("calibration");
            end
            context = struct();
            if isa(data, 'patworks.SpectralData')
                obj.X = patworks.internal.matrix(data.X);
                obj.RawAxis = data.Axis;
                obj.AxisLabel = axisLabel(data);
                obj.DataName = data.Name;
                obj.InputKind = "data";
                context = metadata(data);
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
                error('patworks:inspector:TooFewVariables', ...
                    'The app needs spectra with at least two variables.');
            end
            if ~isempty(axisValues)
                if ~isvector(axisValues) || numel(axisValues) ~= width
                    error('patworks:inspector:AxisSize', ...
                        'Axis must contain one coordinate per variable.');
                end
                obj.RawAxis = reshape(double(axisValues), 1, []);
                context.XAxis = obj.RawAxis;
                if obj.InputKind == "matrix"
                    obj.InputKind = "matrix+axis";
                    obj.AxisLabel = "Axis value";
                end
            end
            if ~isempty(y)
                if ~(isnumeric(y) || islogical(y)) || ~isreal(y) || ~isvector(y) || ...
                        numel(y) ~= size(obj.X, 1)
                    error('patworks:inspector:TargetSize', ...
                        'Y must hold one real number per spectrum.');
                end
                obj.ColorValues = double(y(:));
                if strlength(obj.ColorLabel) == 0
                    obj.ColorLabel = "y";
                end
            end
        end

        function buildGroups(obj)
            % One line object per group: colour levels ("batched") or spectra ("lines").
            count = numel(obj.Shown);
            datasetColors = patworks.plotting.Style.DatasetColors;
            base = validatecolor(datasetColors.train);
            values = [];
            if ~isempty(obj.ColorValues)
                values = obj.ColorValues(obj.Shown);
            end
            finite = isfinite(values);
            if ~any(finite)
                colors = repmat(base, count, 1);
                level = ones(count, 1);
            else
                low = min(values(finite));
                high = max(values(finite));
                obj.ColorLimits = [low, high];
                if high == low
                    obj.ColorLimits = [low - 0.5, high + 0.5];
                end
                map = patworks.plotting.internal.colorMap('viridis');
                levels = min(64, count);
                relative = (values - obj.ColorLimits(1)) / diff(obj.ColorLimits);
                level = min(levels, 1 + floor(relative * levels));
                centre = (level - 0.5) / levels;
                if obj.Renderer == "lines"
                    centre = relative;
                end
                colors = repmat([0.6 0.6 0.6], count, 1);
                colors(finite, :) = map(1 + round(centre(finite) * (size(map, 1) - 1)), :);
                level(~finite) = levels + 1;
            end
            if obj.Renderer == "lines"
                obj.Groups = num2cell(1:count);
                obj.GroupColors = colors;
                return
            end
            used = unique(level).';
            obj.Groups = cell(1, numel(used));
            obj.GroupColors = zeros(numel(used), 3);
            for g = 1:numel(used)
                members = find(level == used(g)).';
                obj.Groups{g} = members;
                obj.GroupColors(g, :) = colors(members(1), :);
            end
        end

        function [stages, meta, fitted] = evaluate(obj, steps, from)
            % Refit steps FROM..end on the cached result of the earlier steps.
            stages = obj.Stages(1:from);
            meta = obj.StageMeta(1:from);
            fitted = obj.Fitted(1:from-1);
            for k = from:numel(steps)
                [stages{k+1}, fitted{k}] = fitTransform(obj.makeStep(steps(k)), ...
                    stages{k}, [], Metadata=meta{k});
                meta{k+1} = fitted{k}.transformMetadata(meta{k});
            end
        end

        function apply(obj, steps, from, selected, action, rebuild)
            % Evaluate a candidate recipe; commit and redraw only when it runs.
            timer = tic;
            [stages, meta, fitted] = obj.evaluate(steps, from);
            compute = toc(timer);
            obj.Steps = steps;
            obj.Stages = stages;
            obj.StageMeta = meta;
            obj.Fitted = fitted;
            obj.Selected = selected;
            obj.DrawnCount = -1;
            obj.refresh(action, rebuild, from, compute);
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

        function changeOption(obj, index, name, value, rebuild)
            obj.mustBeStep(index);
            entry = obj.lookup(obj.Steps(index).Name);
            match = optionNames(entry.Options) == name;
            if ~any(match)
                error('patworks:inspector:UnknownOption', ...
                    '%s has no setting %s in this app.', entry.Name, name);
            end
            steps = obj.Steps;
            steps(index).Values.(name) = normalizeValue(entry.Options(match), value);
            obj.apply(steps, index, obj.Selected, "set " + entry.Name + " " + name, rebuild);
        end

        function entry = lookup(obj, name)
            match = [obj.Library.Name] == string(name);
            if ~any(match)
                error('patworks:inspector:UnknownStep', ...
                    'Unknown step "%s". Choose one of: %s.', string(name), ...
                    strjoin([obj.Library.Name], ", "));
            end
            entry = obj.Library(match);
        end

        function mustBeStep(obj, index)
            if ~(isfinite(index) && index == fix(index) && index >= 1 && index <= numel(obj.Steps))
                error('patworks:inspector:StepIndex', ...
                    'Step must be an index between 1 and %d.', numel(obj.Steps));
            end
        end

        function text = stepCall(~, step)
            names = string(fieldnames(step.Values)).';
            parts = strings(1, numel(names));
            for k = 1:numel(names)
                parts(k) = names(k) + "=" + literal(step.Values.(names(k)));
            end
            text = step.Class + "()";
            if ~isempty(parts)
                text = step.Class + "(" + strjoin(parts, ", ") + ")";
            end
        end

        function text = stepLabel(~, index, step)
            names = string(fieldnames(step.Values)).';
            text = index + "  " + step.Name;
            if ~isempty(names)
                parts = strings(1, numel(names));
                for k = 1:numel(names)
                    parts(k) = names(k) + " " + erase(literal(step.Values.(names(k))), """");
                end
                text = text + "  ·  " + strjoin(parts, ", ");
            end
        end

        function tf = hasWindow(obj)
            tf = ~isempty(obj.Figure) && isvalid(obj.Figure);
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
                step = obj.Fitted{k};
                width = size(obj.Stages{k + 1}, 2);
                if ismethod(step, 'getSupport') && numel(step.getSupport()) == numel(axisValues)
                    axisValues = axisValues(step.getSupport());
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
            if numel(obj.Shown) < count
                text = text + "  ·  " + numel(obj.Shown) + " drawn";
            end
            text = char(text);
        end

        % ---- window ----------------------------------------------------

        function build(obj)
            sidebarColor = [0.955 0.962 0.972];
            fig = uifigure('Name', 'PATworks | Preprocessing', 'Visible', 'off', ...
                'Position', [80 60 1320 800]);
            obj.Figure = fig;
            patworks.plotting.internal.lightFigure(fig);
            fig.CloseRequestFcn = @(~,~) delete(obj);

            main = uigridlayout(fig, [2 2]);
            main.RowHeight = {'1x', 26};
            main.ColumnWidth = {350, '1x'};
            main.Padding = [0 0 0 0];
            main.RowSpacing = 0;
            main.ColumnSpacing = 0;
            main.BackgroundColor = 'white';

            side = uigridlayout(main, [12 1]);
            side.Layout.Row = 1;
            side.Layout.Column = 1;
            side.RowHeight = {28, 18, 30, 16, '1x', 30, 16, 126, 22, 16, '1x', 30};
            side.Padding = [16 12 16 14];
            side.RowSpacing = 7;
            side.BackgroundColor = sidebarColor;

            uilabel(side, 'Text', 'Preprocessing', 'FontSize', 19, 'FontWeight', 'bold');
            summary = obj.dataSummary();
            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, ...
                'FontColor', [0.38 0.41 0.46], 'Tag', 'Summary');
            library = obj.Library;
            obj.UI.Add = uidropdown(side, 'Tag', 'AddStep', ...
                'Items', cellstr(["Add a step …", [library.Group] + ":  " + [library.Name]]), ...
                'ItemsData', 0:numel(library), 'Value', 0, ...
                'ValueChangedFcn', @(source,~) obj.guarded(@() obj.onAddChosen(source)));
            heading(side, 'RECIPE');
            obj.UI.List = uilistbox(side, 'Tag', 'StepList', 'Items', {}, ...
                'ValueChangedFcn', @(source,~) obj.guarded(@() obj.selectStep(source.Value)));

            row = uigridlayout(side, [1 3]);
            row.Padding = [0 0 0 0];
            row.ColumnWidth = {44, 44, '1x'};
            row.BackgroundColor = sidebarColor;
            obj.UI.Up = uibutton(row, 'Text', '↑', 'Tag', 'MoveUp', 'Tooltip', 'Move the step earlier', ...
                'ButtonPushedFcn', @(~,~) obj.guarded(@() obj.moveStep(obj.Selected, -1)));
            obj.UI.Down = uibutton(row, 'Text', '↓', 'Tag', 'MoveDown', 'Tooltip', 'Move the step later', ...
                'ButtonPushedFcn', @(~,~) obj.guarded(@() obj.moveStep(obj.Selected, 1)));
            obj.UI.Remove = uibutton(row, 'Text', 'Remove step', 'Tag', 'Remove', ...
                'ButtonPushedFcn', @(~,~) obj.guarded(@() obj.removeStep(obj.Selected)));

            heading(side, 'SETTINGS');
            obj.UI.Settings = uigridlayout(side, [1 2]);
            obj.UI.Settings.Padding = [0 0 0 0];
            obj.UI.Settings.RowSpacing = 6;
            obj.UI.Settings.BackgroundColor = sidebarColor;
            obj.UI.Preview = uicheckbox(side, 'Tag', 'Preview', ...
                'Text', 'Show the spectra after the selected step', 'Value', obj.PreviewSelected, ...
                'ValueChangedFcn', @(source,~) obj.guarded(@() obj.previewSelected(source.Value)));
            heading(side, 'CODE');
            codeFont = 'monospace';
            if ispc
                codeFont = 'Consolas';
            elseif ismac
                codeFont = 'Menlo';
            end
            obj.UI.Code = uitextarea(side, 'Tag', 'Code', 'Editable', 'off', ...
                'FontName', codeFont, 'FontSize', 11, 'WordWrap', 'off');

            row = uigridlayout(side, [1 2]);
            row.Padding = [0 0 0 0];
            row.BackgroundColor = sidebarColor;
            obj.UI.Copy = uibutton(row, 'Text', 'Copy code', 'Tag', 'CopyCode', ...
                'ButtonPushedFcn', @(~,~) obj.guarded(@() obj.onCopy()));
            obj.UI.Reset = uibutton(row, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'ButtonPushedFcn', @(~,~) obj.guarded(@() obj.resetView()));

            panel = uipanel(main, 'BorderType', 'none', 'BackgroundColor', 'white');
            panel.Layout.Row = 1;
            panel.Layout.Column = 2;
            layout = tiledlayout(panel, 2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Axes = [nexttile(layout), nexttile(layout)];

            statusBar = uigridlayout(main, [1 1]);
            statusBar.Layout.Row = 2;
            statusBar.Layout.Column = [1 2];
            statusBar.Padding = [16 3 16 3];
            statusBar.BackgroundColor = [0.925 0.933 0.945];
            obj.UI.Status = uilabel(statusBar, 'Text', '', 'Tag', 'Status', 'FontColor', [0.25 0.28 0.33]);

            obj.createLines();
            ylabel(obj.Axes(1), 'Raw');
            ylabel(obj.Axes(2), 'Preprocessed');
            xlabel(obj.Axes(2), obj.AxisLabel);
            title(obj.Axes(1), "Raw spectra", 'FontWeight', 'bold');
            if ~isempty(obj.ColorLimits)
                set(obj.Axes, 'CLim', obj.ColorLimits);
                colormap(obj.Axes(1), patworks.plotting.internal.colorMap('viridis'));
                colormap(obj.Axes(2), patworks.plotting.internal.colorMap('viridis'));
                scale = colorbar(obj.Axes(1));
                scale.Layout.Tile = 'east';
                scale.Label.String = obj.ColorLabel;
            end
        end

        function createLines(obj)
            count = numel(obj.Groups);
            lineWidth = 1.5;
            alpha = 0.75;
            if numel(obj.Shown) > 100
                lineWidth = 1;
                alpha = 0.6;
            end
            colors = num2cell([obj.GroupColors, repmat(alpha, count, 1)], 2);
            for index = 1:2
                ax = obj.Axes(index);
                hold(ax, 'on');
                lines = plot(ax, nan(2, count), nan(2, count), 'LineWidth', lineWidth);
                set(lines, {'Color'}, colors);
                obj.Lines{index} = lines;
                patworks.plotting.internal.styleAxes(ax, Mode="spectral", Compact=true);
                ax.TitleHorizontalAlignment = 'left';
                ax.Interactions = [panInteraction('Dimensions', 'x'), zoomInteraction('Dimensions', 'x')];
                ax.XAxis.LimitsChangedFcn = @(~,~) obj.fitY(index);
            end
            % One legend entry for the cohort, not one per spectrum: the app
            % holds calibration spectra, which PATworks legends call Train.
            ax = obj.Axes(1);
            set(obj.Lines{1}, 'HandleVisibility', 'off');
            line(ax, NaN, NaN, 'LineWidth', 1.5, 'DisplayName', 'Train', 'Tag', 'PATworksCohortKey', ...
                'Color', validatecolor(patworks.plotting.Style.DatasetColors.train));
            patworks.plotting.internal.updateLegend(ax, 'Location', 'northeast');
        end

        function drawStage(obj, index, spectra, axisValues)
            % Update the line objects of one plot in place (NaN joins spectra).
            shown = spectra(obj.Shown, :);
            count = numel(obj.Groups);
            xData = cell(count, 1);
            yData = cell(count, 1);
            xRow = [axisValues, NaN];
            for g = 1:count
                members = obj.Groups{g};
                block = [shown(members, :), nan(numel(members), 1)].';
                yData{g} = block(:).';
                xData{g} = repmat(xRow, 1, numel(members));
            end
            set(obj.Lines{index}, {'XData', 'YData'}, [xData, yData]);
            obj.DrawnAxis{index} = axisValues;
            obj.DrawnData{index} = shown;
        end

        function fitY(obj, index)
            % Fit the vertical range to the spectra inside the visible axis range.
            if ~isvalid(obj) || ~obj.hasWindow() || isempty(obj.DrawnData{index})
                return
            end
            ax = obj.Axes(index);
            limits = ax.XLim;
            inside = obj.DrawnAxis{index} >= limits(1) & obj.DrawnAxis{index} <= limits(2);
            if ~any(inside)
                inside(:) = true;
            end
            values = obj.DrawnData{index}(:, inside);
            low = min(values, [], 'all');
            high = max(values, [], 'all');
            if ~(isfinite(low) && isfinite(high))
                return
            end
            margin = 0.04 * (high - low);
            if margin == 0
                margin = 0.05 * max(abs(high), 1);
            end
            ax.YLim = [low - margin, high + margin];
        end

        function syncLink(obj, axisValues)
            % Zoom both plots together while they share the raw axis range.
            shared = min(axisValues) >= min(obj.RawAxis) && max(axisValues) <= max(obj.RawAxis);
            if shared == obj.IsLinked
                return
            end
            if shared
                linkaxes(obj.Axes, 'x');
            else
                linkaxes(obj.Axes, 'off');
                set(obj.Axes, 'XLimMode', 'auto');
            end
            obj.IsLinked = shared;
        end

        function refresh(obj, action, rebuild, step, compute)
            % Bring the window in line with the recipe and log the timing.
            arguments
                obj
                action (1,1) string
                rebuild (1,1) logical
                step (1,1) double = obj.Selected
                compute (1,1) double = 0
            end
            timer = tic;
            if obj.hasWindow()
                obj.refreshList();
                if rebuild
                    obj.refreshSettings();
                end
                obj.UI.Preview.Value = obj.PreviewSelected;
                obj.UI.Code.Value = cellstr(splitlines(obj.generateCode()));
                count = obj.displayStage();
                if count ~= obj.DrawnCount
                    % The spectra are sent to the window only when they changed.
                    axisValues = obj.stageAxis(count);
                    obj.drawStage(2, obj.Stages{count + 1}, axisValues);
                    obj.syncLink(axisValues);
                    obj.fitY(2);
                    title(obj.Axes(2), obj.stageTitle(count), 'FontWeight', 'bold');
                    obj.DrawnCount = count;
                end
                drawnow;
            end
            draw = toc(timer);
            obj.Timings(end+1, :) = {action, step, 1000 * compute, 1000 * draw, 1000 * (compute + draw)};
            obj.setStatus(sprintf('%s  ·  %.0f ms  (compute %.0f, draw %.0f)', ...
                action, 1000 * (compute + draw), 1000 * compute, 1000 * draw));
        end

        function text = stageTitle(obj, count)
            total = numel(obj.Steps);
            if total == 0
                text = "No steps yet: raw spectra";
            elseif count == total
                text = "After all " + total + " steps";
                if total == 1
                    text = "After " + obj.Steps(1).Name;
                end
            else
                text = "After step " + count + " of " + total + ": " + obj.Steps(count).Name;
            end
        end

        function refreshList(obj)
            count = numel(obj.Steps);
            labels = strings(1, count);
            for k = 1:count
                labels(k) = obj.stepLabel(k, obj.Steps(k));
            end
            if count == 0
                set(obj.UI.List, 'Items', {}, 'ItemsData', []);
            else
                set(obj.UI.List, 'Items', cellstr(labels), 'ItemsData', 1:count);
                if obj.Selected > 0
                    obj.UI.List.Value = obj.Selected;
                else
                    obj.UI.List.Value = {};
                end
            end
            state = matlab.lang.OnOffSwitchState(obj.Selected > 0);
            obj.UI.Remove.Enable = state;
            obj.UI.Up.Enable = matlab.lang.OnOffSwitchState(obj.Selected > 1);
            obj.UI.Down.Enable = matlab.lang.OnOffSwitchState(obj.Selected > 0 && obj.Selected < count);
        end

        function refreshSettings(obj)
            % One labelled control per setting of the selected step.
            grid = obj.UI.Settings;
            delete(grid.Children);
            if obj.Selected == 0
                grid.RowHeight = {24};
                grid.ColumnWidth = {'1x'};
                uilabel(grid, 'Text', 'Add a step to edit its settings.', ...
                    'FontColor', [0.45 0.48 0.53]);
                return
            end
            step = obj.Steps(obj.Selected);
            entry = obj.lookup(step.Name);
            if isempty(entry.Options)
                grid.RowHeight = {24};
                grid.ColumnWidth = {'1x'};
                uilabel(grid, 'Text', step.Name + " has no settings.", ...
                    'FontColor', [0.45 0.48 0.53]);
                return
            end
            grid.RowHeight = repmat({26}, 1, numel(entry.Options));
            grid.ColumnWidth = {130, '1x'};
            for option = entry.Options
                value = step.Values.(option.Name);
                label = option.Name;
                changed = @(source,~) obj.guarded(@() obj.onOptionEdited(source, option));
                if option.Kind == "power10"
                    label = "log10 " + option.Name;
                end
                uilabel(grid, 'Text', label);
                switch option.Kind
                    case "choice"
                        control = uidropdown(grid, 'Items', cellstr(option.Choices), ...
                            'Value', char(value));
                    case "flag"
                        control = uicheckbox(grid, 'Text', '', 'Value', value);
                    case "position"
                        control = uieditfield(grid, 'numeric', 'Value', value);
                    case "power10"
                        control = uispinner(grid, 'Limits', widen(option.Limits, log10(value)), ...
                            'Step', option.Step, 'Value', log10(value));
                    otherwise
                        control = uispinner(grid, 'Limits', widen(option.Limits, value), ...
                            'Step', option.Step, 'Value', value);
                        if option.Kind == "integer"
                            control.RoundFractionalValues = 'on';
                            control.ValueDisplayFormat = '%d';
                        end
                end
                set(control, 'Tag', "option:" + option.Name, 'ValueChangedFcn', changed, ...
                    'Interruptible', 'off');
            end
        end

        function setStatus(obj, text)
            obj.Status = text;
            if obj.hasWindow()
                obj.UI.Status.Text = text;
            end
        end

        function guarded(obj, action)
            % A rejected change is reported in the status line, not thrown.
            try
                action();
            catch problem
                obj.refreshList();
                obj.refreshSettings();
                obj.setStatus("Not applied: " + string(problem.message));
            end
        end

        function onAddChosen(obj, dropdown)
            index = dropdown.Value;
            dropdown.Value = 0;
            if index > 0
                obj.addStep(obj.Library(index).Name, obj.Selected + 1);
            end
        end

        function onOptionEdited(obj, control, option)
            value = control.Value;
            if option.Kind == "power10"
                value = 10 ^ value;
            end
            obj.changeOption(obj.Selected, option.Name, value, false);
        end

        function onCopy(obj)
            try
                clipboard('copy', char(obj.generateCode()));
                obj.setStatus("Code copied to the clipboard.");
            catch
                obj.setStatus("No clipboard here: copy the code from the box.");
            end
        end
    end
end

function steps = emptySteps()
    steps = repmat(struct('Name', "", 'Class', "", 'Values', struct()), 1, 0);
end

function timings = emptyTimings()
    timings = table('Size', [0 5], ...
        'VariableTypes', ["string", "double", "double", "double", "double"], ...
        'VariableNames', ["Action", "Step", "ComputeMs", "DrawMs", "TotalMs"]);
end

function heading(parent, text)
    uilabel(parent, 'Text', text, 'FontSize', 10, 'FontWeight', 'bold', ...
        'FontColor', [0.45 0.48 0.53]);
end

function text = literal(value)
    % MATLAB source text of a setting value.
    if islogical(value)
        text = string(value);
    elseif isstring(value)
        text = """" + value + """";
    else
        text = string(sprintf('%.15g', value));
    end
end

function value = normalizeValue(option, value)
    % Store settings in the class the step's constructor expects.
    switch option.Kind
        case "choice"
            if ~(ischar(value) || isstring(value)) || ~isscalar(string(value)) || ...
                    ~ismember(string(value), option.Choices)
                error('patworks:inspector:OptionValue', ...
                    '%s must be one of: %s.', option.Name, strjoin(option.Choices, ", "));
            end
            value = string(value);
        case "flag"
            if ~(islogical(value) || isnumeric(value)) || ~isscalar(value)
                error('patworks:inspector:OptionValue', '%s must be true or false.', option.Name);
            end
            value = logical(value);
        otherwise
            if ~isnumeric(value) || ~isscalar(value) || ~isreal(value) || ~isfinite(value)
                error('patworks:inspector:OptionValue', ...
                    '%s must be one finite real number.', option.Name);
            end
            value = double(value);
            if option.Kind == "power10" && value <= 0
                error('patworks:inspector:OptionValue', '%s must be positive.', option.Name);
            end
    end
end

function names = optionNames(options)
    names = strings(1, 0);
    if ~isempty(options)
        names = [options.Name];
    end
end

function limits = widen(limits, value)
    % A value set from code may lie outside the range the control offers.
    limits = [min(limits(1), value), max(limits(2), value)];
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
