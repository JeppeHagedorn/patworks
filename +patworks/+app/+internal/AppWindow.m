classdef (Abstract) AppWindow < handle
    %AppWindow - Base class of PATworks app windows: layout, edits, undo, keys, status
    %   Every patworks.app window derives from AppWindow, which implements
    %   the window contract of docs/design/GUI_SPEC.md (section 3) once:
    %
    %   - a light uifigure with a sidebar (inputs and settings) on the
    %     left, the plots on the right and a status bar at the bottom;
    %   - transactional edits: transact(W, ACTION, CANDIDATE) evaluates a
    %     candidate state, commits and draws it only when it runs, and
    %     records the compute and draw time in Timings and the status bar;
    %   - undo and redo over the committed state (at most 50 steps);
    %   - keyboard shortcuts that stay out of the way while a text field
    %     has focus, and a help panel that lists them (F1);
    %   - a primary action that fires the Committed event with result(),
    %     "Copy as code" with generateCode(), and a clean close.
    %
    %   A window keeps everything the user decides in one value, State (a
    %   struct, usually). A subclass implements:
    %       apply(W, CANDIDATE) - compute what CANDIDATE needs (fits,
    %                             transforms) and keep it; throw to reject
    %                             CANDIDATE. W.State is still the old value
    %                             while apply runs, and a throw must leave
    %                             W unchanged.
    %       draw(W)             - bring the window up to date with W.State;
    %                             update graphics and controls in place.
    %       result(W)           - the value objects the window hands back.
    %       generateCode(W)     - a script of public API calls that
    %                             reproduces result(W).
    %   and may override navigate(W, OFFSET) (arrow keys),
    %   removeSelection(W) (Delete) and shortcuts(W) (help panel rows).
    %
    %   A subclass constructor calls buildWindow, fills W.Layout.Sidebar and
    %   W.Layout.Plots, and ends with showWindow.
    %
    %   Methods:
    %       undo(W), redo(W)   - step back or forward through committed states
    %       commit(W)          - fire Committed with result(W); returns it
    %       copyCode(W)        - put generateCode(W) on the clipboard
    %       showHelp(W, TF)    - show or hide the shortcut panel
    %       close(W), delete(W) - close the window (no prompt from code)
    %
    %   Properties:
    %       Figure          - the uifigure
    %       Timings         - one row per update: Action, ComputeMs, DrawMs, TotalMs
    %       StartupSeconds  - call to first drawn window
    %       Status          - text of the status bar
    %       IsDirty         - changes not yet committed
    %       CanUndo, CanRedo, HelpShown
    %
    %   Events:
    %       Committed - the user pressed the primary action; the event data
    %                   (patworks.app.internal.CommittedData) has Result
    %
    %   Example:
    %       w = patworks.app.Preprocessing(Visible="off");
    %       addStep(w, "SNV"); undo(w); redo(w);
    %       w.Timings
    %       delete(w)
    %
    %   See also patworks.app.internal.AppTheme,
    %       patworks.app.internal.SpectraView, patworks.app.Preprocessing

    events
        Committed   % The primary action ran; the data's Result is result()
    end

    properties (SetAccess = private)
        Figure                               % The window (uifigure)
        Timings                              % Action, ComputeMs, DrawMs, TotalMs per update
        StartupSeconds (1,1) double = NaN    % Call to first drawn window
        Status (1,1) string = ""             % Text of the status bar
        IsDirty (1,1) logical = false        % Changes since opening or the last commit
        HelpShown (1,1) logical = false      % The shortcut panel is open
    end

    properties (Dependent, SetAccess = private)
        CanUndo   % There is a state to go back to
        CanRedo   % There is an undone state to go forward to
    end

    properties (Constant)
        MaxHistory = 50   % Undo steps kept
    end

    properties (Access = protected)
        State = []                % Committed state: everything the user decided
        Layout = struct()         % Containers: Sidebar and Plots (uigridlayouts)
    end

    properties (Access = private)
        UndoStack = {}
        RedoStack = {}
        Chrome = struct()         % Status bar, footer and help controls
        Parts = {}                % Handle objects deleted with the window
        FigureListener = []
        PrimaryText (1,1) string = "Use"
        HelpTopic (1,1) string = "APPS"
    end

    methods (Abstract)
        value = result(obj)
        code = generateCode(obj)
    end

    methods (Abstract, Access = protected)
        apply(obj, candidate)
        draw(obj)
    end

    methods
        function obj = AppWindow()
            obj.Timings = table('Size', [0 4], ...
                'VariableTypes', ["string", "double", "double", "double"], ...
                'VariableNames', ["Action", "ComputeMs", "DrawMs", "TotalMs"]);
        end

        function delete(obj)
            %DELETE - Close the window and release its timers and listeners
            if ~isempty(obj.FigureListener) && isvalid(obj.FigureListener)
                delete(obj.FigureListener);
            end
            obj.releaseParts();
            if obj.hasWindow()
                delete(obj.Figure);
            end
        end

        function close(obj)
            %CLOSE - Close the window
            %   CLOSE(W) closes the window without asking, as delete(W)
            %   does. Closing the window with its close button asks first
            %   when there are changes that were not committed.
            delete(obj);
        end

        function tf = get.CanUndo(obj)
            tf = ~isempty(obj.UndoStack);
        end

        function tf = get.CanRedo(obj)
            tf = ~isempty(obj.RedoStack);
        end

        function undo(obj)
            %UNDO - Go back to the state before the last change (Ctrl+Z)
            %   UNDO(W) restores the committed state before the last change
            %   and redraws. Up to 50 changes can be undone.
            %
            %   See also redo
            if ~obj.CanUndo
                obj.setStatus("Nothing to undo.");
                return
            end
            obj.travel(obj.UndoStack{end}, "undo");
        end

        function redo(obj)
            %REDO - Repeat the last undone change (Ctrl+Shift+Z)
            %
            %   See also undo
            if ~obj.CanRedo
                obj.setStatus("Nothing to redo.");
                return
            end
            obj.travel(obj.RedoStack{end}, "redo");
        end

        function value = commit(obj)
            %COMMIT - Hand back the result: fire Committed (the primary button)
            %   VALUE = COMMIT(W) returns result(W) and notifies listeners
            %   of the Committed event with the same value.
            %
            %   See also result
            value = obj.result();
            obj.IsDirty = false;
            notify(obj, 'Committed', patworks.app.internal.CommittedData(value));
            obj.setStatus(obj.PrimaryText + ": committed. result(app) returns it.");
        end

        function copyCode(obj)
            %copyCode - Copy generateCode(W) to the clipboard (Ctrl+C)
            %
            %   See also generateCode
            code = obj.generateCode();
            try
                clipboard('copy', char(code));
                obj.setStatus("Code copied to the clipboard.");
            catch
                obj.setStatus("No clipboard here: use generateCode(app).");
            end
        end

        function showHelp(obj, shown)
            %showHelp - Show or hide the keyboard shortcut panel (F1)
            %   showHelp(W) toggles the panel; showHelp(W, TF) sets it.
            arguments
                obj
                shown (1,1) logical = ~obj.HelpShown
            end
            obj.HelpShown = shown;
            if obj.hasWindow()
                width = 0;
                if shown
                    width = 260;
                end
                area = obj.Chrome.Area;
                area.ColumnWidth = {'1x', width};
                obj.Chrome.HelpPanel.Visible = matlab.lang.OnOffSwitchState(shown);
            end
        end
    end

    methods (Access = protected)
        function buildWindow(obj, title, options)
            %buildWindow - Create the hidden figure and the standard layout
            %   buildWindow(W, TITLE, PrimaryText=T, HelpTopic=G) creates the
            %   window: W.Layout.Sidebar (a uigridlayout below the title)
            %   and W.Layout.Plots (a uigridlayout right of it) are for the
            %   subclass to fill. G names the guide (docs/G.md).
            arguments
                obj
                title (1,1) string
                options.PrimaryText (1,1) string = "Use"
                options.HelpTopic (1,1) string = "APPS"
            end
            T = patworks.app.internal.AppTheme;
            obj.PrimaryText = options.PrimaryText;
            obj.HelpTopic = options.HelpTopic;
            fig = uifigure('Name', char("PATworks | " + title), 'Visible', 'off', ...
                'Position', T.windowPosition(T.WindowSize));
            obj.Figure = fig;
            patworks.plotting.internal.lightFigure(fig);
            fig.CloseRequestFcn = @(~, ~) obj.requestClose();
            fig.WindowKeyPressFcn = @(~, event) obj.guarded(@() obj.onKeyPress(event));
            obj.FigureListener = listener(fig, 'ObjectBeingDestroyed', @(~, ~) obj.releaseParts());

            main = uigridlayout(fig, [2 2], 'RowHeight', {'1x', T.StatusHeight}, ...
                'ColumnWidth', {T.SidebarWidth, '1x'}, 'Padding', [0 0 0 0], ...
                'RowSpacing', 0, 'ColumnSpacing', 0, 'BackgroundColor', T.Background);

            side = uigridlayout(main, [3 1], 'RowHeight', {T.RowHeight + T.Spacing, '1x', T.RowHeight}, ...
                'Padding', [2 2 2 2] * T.Spacing, 'RowSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            side.Layout.Row = 1;
            side.Layout.Column = 1;
            uilabel(side, 'Text', title, 'FontName', T.FontName, 'FontSize', T.TitleFontSize, ...
                'FontWeight', 'bold', 'FontColor', T.Text, 'Tag', 'WindowTitle');
            obj.Layout.Sidebar = uigridlayout(side, [1 1], 'Padding', [0 0 0 0], ...
                'RowSpacing', T.Spacing, 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            footer = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.Chrome.Copy = uibutton(footer, 'Text', 'Copy as code', 'Tag', 'CopyCode', ...
                'Tooltip', 'Copy the script that reproduces the result (Ctrl+C)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.copyCode()));
            obj.Chrome.Primary = uibutton(footer, 'Text', obj.PrimaryText, 'Tag', 'Primary', ...
                'Tooltip', 'Hand the result back (Committed event, result(app))', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.commit()));
            T.primary(obj.Chrome.Primary);

            area = uigridlayout(main, [1 2], 'ColumnWidth', {'1x', 0}, 'Padding', [2 1 2 1] * T.Spacing, ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background);
            area.Layout.Row = 1;
            area.Layout.Column = 2;
            obj.Chrome.Area = area;
            obj.Layout.Plots = uigridlayout(area, [1 1], 'Padding', [0 0 0 0], ...
                'RowSpacing', T.Spacing, 'BackgroundColor', T.Background);
            obj.buildHelp(area);

            statusBar = uigridlayout(main, [1 5], 'ColumnWidth', {'1x', 'fit', 52, 52, 28}, ...
                'Padding', [2 0 2 0] * T.Spacing + [0 2 0 2], 'ColumnSpacing', T.Spacing / 2, ...
                'BackgroundColor', T.StatusBackground);
            statusBar.Layout.Row = 2;
            statusBar.Layout.Column = [1 2];
            obj.Chrome.Status = uilabel(statusBar, 'Text', '', 'Tag', 'Status', 'FontName', T.FontName, ...
                'FontSize', T.StatusFontSize, 'FontColor', T.MutedText);
            obj.Chrome.Timing = uilabel(statusBar, 'Text', '', 'Tag', 'Timing', 'FontName', T.FontName, ...
                'FontSize', T.StatusFontSize, 'FontColor', T.MutedText, 'HorizontalAlignment', 'right');
            obj.Chrome.Undo = uibutton(statusBar, 'Text', 'Undo', 'Tag', 'Undo', 'FontSize', T.StatusFontSize, ...
                'Tooltip', 'Undo the last change (Ctrl+Z)', 'Enable', 'off', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.undo()));
            obj.Chrome.Redo = uibutton(statusBar, 'Text', 'Redo', 'Tag', 'Redo', 'FontSize', T.StatusFontSize, ...
                'Tooltip', 'Redo (Ctrl+Shift+Z)', 'Enable', 'off', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.redo()));
            obj.Chrome.Help = uibutton(statusBar, 'Text', '?', 'Tag', 'Help', 'FontSize', T.StatusFontSize, ...
                'FontWeight', 'bold', 'Tooltip', 'Keyboard shortcuts (F1)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.showHelp()));
        end

        function showWindow(obj, visible, started)
            %showWindow - Draw the first frame, show the window, record start-up time
            %   showWindow(W, VISIBLE, STARTED) draws, makes the window
            %   visible when VISIBLE is "on" and records the time since the
            %   tic STARTED as StartupSeconds.
            try
                obj.refreshView("opened", 0);
                obj.Figure.Visible = char(visible);
                drawnow;
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.StartupSeconds = toc(started);
            obj.setStatus(sprintf('Opened in %.1f s. Press F1 for shortcuts.', obj.StartupSeconds));
        end

        function transact(obj, action, candidate, options)
            %transact - Evaluate a candidate state; commit and draw it only if it runs
            %   transact(W, ACTION, CANDIDATE) calls apply(W, CANDIDATE)
            %   (which throws to reject it, leaving W unchanged), makes
            %   CANDIDATE the state, records the old state for undo, draws
            %   and logs ACTION with its compute and draw time.
            %   Record=false skips the undo history (selection changes).
            arguments
                obj
                action (1,1) string
                candidate
                options.Record (1,1) logical = true
            end
            stopwatch = tic;
            obj.apply(candidate);
            compute = toc(stopwatch);
            previous = obj.State;
            obj.State = candidate;
            if options.Record && ~isequal(previous, candidate)
                obj.UndoStack{end+1} = previous;
                if numel(obj.UndoStack) > obj.MaxHistory
                    obj.UndoStack(1) = [];
                end
                obj.RedoStack = {};
                obj.IsDirty = true;
            end
            obj.refreshView(action, compute);
        end

        function refreshView(obj, action, compute)
            %refreshView - Draw the window and log ACTION with its timing
            %   refreshView(W, ACTION) draws without a state change (a view
            %   option); refreshView(W, ACTION, COMPUTE) also logs COMPUTE
            %   seconds of computation.
            arguments
                obj
                action (1,1) string
                compute (1,1) double = 0
            end
            stopwatch = tic;
            if obj.hasWindow()
                obj.draw();
                obj.Chrome.Undo.Enable = matlab.lang.OnOffSwitchState(obj.CanUndo);
                obj.Chrome.Redo.Enable = matlab.lang.OnOffSwitchState(obj.CanRedo);
                drawnow;
            end
            drawn = toc(stopwatch);
            obj.Timings(end+1, :) = {action, 1000 * compute, 1000 * drawn, 1000 * (compute + drawn)};
            obj.setStatus(action);
            obj.setTiming(sprintf('%.0f ms  (compute %.0f · draw %.0f)', ...
                1000 * (compute + drawn), 1000 * compute, 1000 * drawn));
        end

        function guarded(obj, action)
            %guarded - Run a user action; report a failure in the status bar
            %   guarded(W, FCN) runs FCN. An error is shown in the status
            %   bar (in coral) instead of being thrown, and the controls are
            %   drawn again from the state, which a rejected change left as
            %   it was. Wrap every control callback in it.
            try
                action();
            catch problem
                obj.setStatus("Not applied: " + string(problem.message), "error");
                if isvalid(obj) && obj.hasWindow()
                    try
                        obj.draw();
                    catch
                        % The message above already says what went wrong.
                    end
                end
            end
        end

        function setStatus(obj, text, kind)
            %setStatus - Show TEXT in the status bar; KIND "error" shows it in coral
            arguments
                obj
                text (1,1) string
                kind (1,1) string {mustBeMember(kind, ["info", "error"])} = "info"
            end
            if ~isvalid(obj)
                return
            end
            obj.Status = text;
            if obj.hasWindow()
                T = patworks.app.internal.AppTheme;
                color = T.MutedText;
                if kind == "error"
                    color = T.Error;
                end
                set(obj.Chrome.Status, 'Text', char(text), 'FontColor', color, 'Tooltip', char(text));
            end
        end

        function own(obj, part)
            %own - Delete the handle object PART (a view, a timer) with the window
            obj.Parts{end+1} = part;
        end

        function tf = hasWindow(obj)
            %hasWindow - True while the figure exists
            tf = ~isempty(obj.Figure) && isvalid(obj.Figure);
        end

        function navigate(~, ~)
            %navigate - Arrow keys: move the selection by OFFSET (-1 up, +1 down)
        end

        function removeSelection(~)
            %removeSelection - Delete key: remove the selected item
        end

        function rows = shortcuts(~)
            %shortcuts - Rows of the help panel: [key, what it does]
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓", "Move the selection"; ...
                "Delete", "Remove the selected item"; ...
                "Ctrl+C", "Copy as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help"];
        end

        function component = focusedComponent(obj)
            %focusedComponent - The control that has keyboard focus ([] if none)
            component = [];
            if obj.hasWindow()
                component = obj.Figure.CurrentObject;
            end
        end
    end

    methods (Access = private)
        function travel(obj, target, action)
            % Undo or redo: evaluate TARGET like any change, then move the stacks.
            stopwatch = tic;
            obj.apply(target);
            compute = toc(stopwatch);
            if action == "undo"
                obj.RedoStack{end+1} = obj.State;
                obj.UndoStack(end) = [];
            else
                obj.UndoStack{end+1} = obj.State;
                obj.RedoStack(end) = [];
            end
            obj.State = target;
            obj.IsDirty = true;
            obj.refreshView(action, compute);
        end

        function onKeyPress(obj, event)
            % Window-wide shortcuts. Keys typed into a text field are the
            % field's own, and a list or spinner with focus moves itself.
            key = lower(string(event.Key));
            modifiers = lower(string(event.Modifier));
            command = any(modifiers == "control" | modifiers == "command");
            shift = any(modifiers == "shift");
            focus = obj.focusedComponent();
            if isTextEntry(focus)
                return
            end
            switch key
                case "z"
                    if command && shift
                        obj.redo();
                    elseif command
                        obj.undo();
                    end
                case "y"
                    if command
                        obj.redo();
                    end
                case "c"
                    if command
                        obj.copyCode();
                    end
                case {"delete", "backspace"}
                    if ~command
                        obj.removeSelection();
                    end
                case {"uparrow", "downarrow"}
                    if ~movesItself(focus)
                        obj.navigate(1 - 2 * (key == "uparrow"));
                    end
                case "f1"
                    obj.showHelp();
                case "escape"
                    obj.showHelp(false);
            end
        end

        function buildHelp(obj, area)
            T = patworks.app.internal.AppTheme;
            rows = obj.shortcuts();
            count = size(rows, 1);
            panel = uigridlayout(area, [count + 3, 2], ...
                'RowHeight', [{T.RowHeight}, repmat({T.RowHeight - 4}, 1, count), {'1x', T.RowHeight}], ...
                'ColumnWidth', {96, '1x'}, 'Padding', [2 2 2 2] * T.Spacing, ...
                'RowSpacing', T.Spacing / 2, 'BackgroundColor', T.Sidebar, 'Visible', 'off', ...
                'Tag', 'HelpPanel');
            panel.Layout.Column = 2;
            heading = T.heading(panel, 'Keyboard shortcuts');
            heading.Layout.Column = [1 2];
            for k = 1:count
                uilabel(panel, 'Text', rows(k, 1), 'FontName', T.FontName, 'FontWeight', 'bold', ...
                    'FontColor', T.Text);
                uilabel(panel, 'Text', rows(k, 2), 'FontName', T.FontName, 'FontColor', T.Text, ...
                    'WordWrap', 'on');
            end
            spacer = uilabel(panel, 'Text', '');
            spacer.Layout.Column = [1 2];
            guide = uibutton(panel, 'Text', 'Open the guide', 'Tag', 'OpenGuide', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.openGuide()));
            guide.Layout.Column = [1 2];
            obj.Chrome.HelpPanel = panel;
        end

        function openGuide(obj)
            root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
            page = fullfile(root, 'doc', 'html', obj.HelpTopic + ".html");
            if ~isfile(page)
                page = fullfile(root, 'docs', obj.HelpTopic + ".md");
            end
            web(char(page));
        end

        function setTiming(obj, text)
            if obj.hasWindow()
                obj.Chrome.Timing.Text = text;
            end
        end

        function requestClose(obj)
            % The window's close button: ask before losing uncommitted changes.
            if ~(obj.IsDirty && obj.hasWindow() && logical(obj.Figure.Visible))
                delete(obj);
                return
            end
            uiconfirm(obj.Figure, 'The last changes were not handed back. Close anyway?', ...
                'Close', 'Options', {char(obj.PrimaryText + " and close"), 'Close', 'Cancel'}, ...
                'DefaultOption', 1, 'CancelOption', 3, 'Icon', 'warning', ...
                'CloseFcn', @(~, event) obj.onCloseAnswer(event.SelectedOptionIndex));
        end

        function onCloseAnswer(obj, choice)
            if choice == 1
                obj.commit();
            end
            if choice <= 2
                delete(obj);
            end
        end

        function releaseParts(obj)
            for k = 1:numel(obj.Parts)
                part = obj.Parts{k};
                if isvalid(part)
                    delete(part);
                end
            end
            obj.Parts = {};
        end
    end
end

function tf = isTextEntry(component)
    % Keys belong to the component while text can be typed into it.
    tf = false;
    if isempty(component) || ~isvalid(component)
        return
    end
    tf = isa(component, 'matlab.ui.control.EditField') || ...
        isa(component, 'matlab.ui.control.NumericEditField') || ...
        isa(component, 'matlab.ui.control.TextArea') || ...
        isa(component, 'matlab.ui.control.Spinner') || ...
        (isa(component, 'matlab.ui.control.DropDown') && logical(component.Editable));
end

function tf = movesItself(component)
    % Controls that already move their own value with the arrow keys.
    tf = ~isempty(component) && isvalid(component) && ( ...
        isa(component, 'matlab.ui.control.ListBox') || ...
        isa(component, 'matlab.ui.control.DropDown') || ...
        isa(component, 'matlab.ui.control.Slider'));
end
