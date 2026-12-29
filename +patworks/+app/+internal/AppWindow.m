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
    %   - keyboard shortcuts (Ctrl or Cmd; Ctrl+. for Esc) that stay out
    %     of the way while a text field has focus, and a help overlay that
    %     lists them and the mouse actions (F1; built when first shown);
    %   - MATLAB's own plot navigation on every data plot: the axes
    %     toolbar (zoom, pan, restore view, data tips) and the default
    %     interactions (scroll or pinch to zoom, drag to pan), put on at
    %     the first idle moment after the first frame (NavigationPending
    %     until then); the view is
    %     never part of the state (nativeNavigation), and a redraw with new
    %     limits makes them the view Restore View returns to (rememberView);
    %   - one idle coordinator for every spectra view of the window: an
    %     edit shows the views whose spectra changed in their fast density
    %     view, and IdleDelay seconds after the last edit one timer settles
    %     every view (all lines), without a drawnow of its own;
    %   - a primary action that fires the Committed event with result(),
    %     "Copy as code" with generateCode(), and a clean close;
    %   - a blocking pick for the command line: a subclass's static pick
    %     opens the window, waits (uiwait) and returns result() when the
    %     primary action is pressed, or [] when the window is closed.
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
    %   removeSelection(W) (Delete), onKey(W, EVENT) (any other key, and
    %   Esc after the help overlay is hidden), scriptAreaKeys(W) (the
    %   unmodified keys that still work while a read-only script area has
    %   focus; none by default), shortcuts(W) and
    %   mouseActions(W) (help rows),
    %   sameResult(W, A, B) (states that hand back the same result: going
    %   back to the committed one clears IsDirty) and describeResult(W, R)
    %   (the status line after a commit).
    %
    %   Reopening a window as it was (Restore). restorePoint(W) is a plain
    %   struct (no handles, no function handles) that reopens W as it is:
    %   a window's result() carries it as its Restore field, and the
    %   window's constructor takes it back as Restore=. It holds the
    %   window class, FormatVersion, the state, InputStamp (a fingerprint
    %   of the inputs, inputStamp(W)) and Fields, the view settings and
    %   computed results a window adds in restoreFields(W). The
    %   constructor calls useRestore(W, R): when the stamp matches the
    %   inputs the window was opened with now, restoreState(W, R, true)
    %   may reuse the computed results (a cross-validation is not run
    %   again); otherwise only the decisions and view settings are used
    %   and the rest is computed as usual. A Restore that no longer fits
    %   the data opens the window as usual and says so in the status bar.
    %
    %   A subclass constructor calls buildWindow, fills W.Layout.Sidebar,
    %   puts its plots into one tiled chart layout from plotStack(W, N)
    %   (N stacked tiles whose x axes MATLAB lines up), registers its
    %   spectra views with addView, and ends with showWindow. Its static
    %   pick calls waitForResult on a new window. A method that draws
    %   before it calls transact or refreshView holds beginBusy, so that no
    %   timer draws in the middle of it.
    %
    %   Timers: MATLAB runs the callback of a timer in the middle of other
    %   code, also inside a drawnow. What the idle and navigation timers
    %   call therefore only sets properties. Reading a position, the
    %   limits, a DisplayName, or the font size or entries of a legend lays
    %   the plot out at once; inside a drawnow that is measuring text, that
    %   stops MATLAB for good (R2026b on Linux). The test
    %   timersNeverLayOutAPlot of AppPreprocessingTest watches this.
    %
    %   Methods:
    %       undo(W), redo(W)   - step back or forward through committed states
    %       commit(W)          - fire Committed with result(W); returns it
    %       rejectHandOff(W, REASON) - for a listener of Committed that
    %                            cannot take the result: W stays dirty and
    %                            says "Not handed back: REASON"
    %       copyCode(W)        - put generateCode(W) on the clipboard
    %       showHelp(W, TF)    - show or hide the help overlay
    %       escapeKey(W)       - what Esc does (the Clear button, Ctrl+.)
    %       settle(W)          - draw every view in full now (what the idle
    %                            timer does)
    %       close(W)           - close the window (no prompt from code); W
    %                            stays usable for result(W), generateCode(W)
    %                            and its read-only properties
    %       delete(W)          - close the window and delete W
    %       restorePoint(W)    - what reopens W as it is now (Restore=)
    %
    %   Properties:
    %       Figure          - the uifigure
    %       Timings         - one row per update: Action, ComputeMs, DrawMs,
    %                         TotalMs and UpdateMs (the part of DrawMs spent
    %                         in draw, before the drawnow renders it); the
    %                         last MaxLogRows (500) updates
    %       StartupSeconds  - call to first drawn window
    %       Status          - text of the status bar
    %       IsDirty         - changes not yet committed (marked with a
    %                         bullet after the window title)
    %       IdleDelay       - seconds after the last edit before the views
    %                         settle (default 0.7; Inf = never)
    %       IsClosed        - the window was closed (close(W) or its close
    %                         button): result(W), generateCode(W) and the
    %                         read-only properties give the state at closing;
    %                         changes raise patworks:app:Closed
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
        StartupSeconds (1,1) double = NaN    % Call to first drawn window
        Status (1,1) string = ""             % Text of the status bar
        IsDirty (1,1) logical = false        % Changes since opening or the last commit
        HelpShown (1,1) logical = false      % The help overlay is open
        IdleDelay (1,1) double = 0.7         % Seconds after an edit before the views settle
        IsClosed (1,1) logical = false       % The window was closed; result() and generateCode() still work
    end

    properties (Dependent, SetAccess = private)
        Timings                              % Action, ComputeMs, DrawMs, TotalMs, UpdateMs per update (last MaxLogRows)
    end

    properties (Dependent, SetAccess = private, Hidden)
        % Action, Phase, Ms: where the draw time of each update went (last
        % MaxLogRows rows). Diagnostic only, for speed work; not an API.
        Phases
    end

    properties (SetAccess = private, Hidden)
        NumLogged (1,1) double = 0           % Timings rows logged since opening (not capped)
        % MATLAB's own toolbar and interactions are still to be put on the
        % plots: set from the first frame until the first idle moment after it.
        NavigationPending (1,1) logical = false
        Restored (1,1) string = "no"         % How Restore= was used: "no", "state" or "state+cache"
        LastKey (1,1) string = ""            % The last key the window received, as "command+z" (what the keyboard sends)
    end

    properties (Dependent, SetAccess = private)
        CanUndo   % There is a state to go back to
        CanRedo   % There is an undone state to go forward to
    end

    properties (Constant)
        MaxHistory = 50        % Undo steps kept
        % Budgets (GUI_SPEC section 5), set from the owner's MATLAB Online
        % display, where one frame costs about 110 ms however little changes.
        % The status bar shows a time within its budget muted, up to
        % WorstFactor times the budget in amber, and above that in coral:
        % an edit is muted to 300 ms (the median budget), amber to 600 ms
        % (the worst case) and coral above; a selection 150 / 300 ms.
        EditBudgetMs = 300     % An edit drawn within this is on budget
        SelectBudgetMs = 150   % A selection drawn within this is on budget
        OpenBudgetMs = 3000    % The first frame drawn within this is on budget
        WorstFactor = 2        % Budget x WorstFactor: the worst case (amber up to it, coral above)
        MaxLogRows = 500       % Rows kept in Timings and in Phases
        RestoreFormat = 1      % FormatVersion of restorePoint
    end

    properties (Access = protected)
        State = []                % Committed state: everything the user decided
        Layout = struct()         % Containers: Sidebar and Plots (uigridlayouts)
    end

    properties (Access = private)
        UndoStack = {}
        RedoStack = {}
        UndoActions = strings(1, 0)   % What each UndoStack entry undoes (the tooltip)
        RedoActions = strings(1, 0)
        Chrome = struct()         % Status bar, footer and help controls
        Parts = {}                % Handle objects deleted with the window
        FigureListener = []
        PrimaryText (1,1) string = "Use"
        HelpTopic (1,1) string = "APPS"
        Title (1,1) string = ""
        Views = {}                % Spectra views settled together
        IdleTimer = []            % The window's single idle timer
        NavigationTimer = []      % One-shot timer that puts MATLAB's navigation on the plots after the first frame
        IdleGeneration (1,1) double = 0   % Changes on every arm and stop; a callback of an older one does nothing
        Busy (1,1) double = 0     % Depth of updates in progress (beginBusy); no settle while above 0
        CommittedState = []       % State at opening or at the last commit
        Rejection = strings(1, 0) % Why a listener refused the hand-off in progress (rejectHandOff)
        Picking (1,1) logical = false
        Picked (1,1) logical = false
        PickedResult = []
        PhaseStart = []           % tic of the current phase while draw runs
        PendingPhases = cell(0, 2)
        TimingRows = cell(0, 5)   % Timings rows (cells); trimmed to MaxLogRows, so appends stay cheap
        PhaseRows = cell(0, 3)    % Phases rows (cells), likewise
        RestoreNote (1,1) string = ""   % Why a Restore was not used (status bar after opening)
        SizeNote (1,1) string = ""      % Why the window is narrower than 1024 px (MATLAB Online)
        PlotAxes = gobjects(0)    % The axes of the plot area (MATLAB's own navigation; rememberView after a redraw)
    end

    properties (Constant, Access = private)
        % The modifiers that make a shortcut: Ctrl, and Cmd (Mac and iPad
        % keyboards; MATLAB reports "command", a browser may report "meta").
        CommandModifiers = ["control", "command", "meta"]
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
        function value = get.Timings(obj)
            value = logTable(obj.TimingRows, obj.MaxLogRows, ...
                ["Action", "ComputeMs", "DrawMs", "TotalMs", "UpdateMs"], ...
                ["string", "double", "double", "double", "double"]);
        end

        function value = get.Phases(obj)
            value = logTable(obj.PhaseRows, obj.MaxLogRows, ["Action", "Phase", "Ms"], ...
                ["string", "string", "double"]);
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

        function settle(obj)
            %SETTLE - Draw every spectra view in full now, in one drawnow
            %   SETTLE(W) does what the idle timer does IdleDelay seconds
            %   after the last edit: every view that shows its density view
            %   draws all its lines. When a view changed, Timings gets a
            %   row "Settled: every line drawn" (DrawMs: the views and the
            %   drawnow after them; the timer leaves the rendering to
            %   MATLAB, so its rows have only the views).
            obj.settleViews(true);
        end

        function close(obj)
            %CLOSE - Close the window; result() and generateCode() still work
            %   CLOSE(W) closes the window without asking. W stays valid:
            %   result(W), generateCode(W), copyCode(W) and the read-only
            %   properties give the state the window had when it closed
            %   (IsClosed is true); a change (an edit, undo, commit) raises
            %   patworks:app:Closed. Closing the window with its close
            %   button does the same, and asks first when there are changes
            %   that were not committed. delete(W) also deletes W.
            if ~isvalid(obj)
                return
            end
            obj.IsClosed = true;
            obj.stopIdle();
            if ~isempty(obj.FigureListener) && isvalid(obj.FigureListener)
                delete(obj.FigureListener);
            end
            obj.FigureListener = [];
            obj.releaseParts();
            obj.HelpShown = false;
            if obj.hasWindow()
                delete(obj.Figure);
            end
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
            obj.requireWindow();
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
            obj.requireWindow();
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
            obj.requireWindow();
            value = obj.result();
            previous = obj.CommittedState;
            obj.CommittedState = obj.State;
            obj.setDirty(false);
            obj.Rejection = "";   % a listener calls rejectHandOff to refuse it
            notify(obj, 'Committed', patworks.app.internal.CommittedData(value));
            reason = obj.Rejection;
            obj.Rejection = strings(1, 0);
            if strlength(reason) > 0
                % Not taken: the changes are still not handed back.
                obj.CommittedState = previous;
                obj.setDirty(true);
                obj.setStatus("Not handed back: " + reason, "error");
                return
            end
            obj.setStatus("Handed back " + obj.describeResult(value) + ". result(app) returns it.");
            if obj.Picking
                obj.Picked = true;
                obj.PickedResult = value;
                if obj.hasWindow()
                    uiresume(obj.Figure);
                end
            end
        end

        function rejectHandOff(obj, reason)
            %rejectHandOff - A listener of Committed did not take the result
            %   rejectHandOff(W, REASON), called by a listener of the
            %   Committed event (the Workbench when it cannot store the
            %   result), keeps W's changes as not handed back: W stays
            %   dirty (its close button asks first) and its status bar
            %   shows "Not handed back: REASON" instead of "Handed back".
            arguments
                obj
                reason (1,1) string
            end
            if strlength(reason) == 0
                reason = "the result was not taken";
            end
            if ~isempty(obj.Rejection)
                obj.Rejection = reason;   % commit restores its own bookkeeping
                return
            end
            obj.setDirty(true);
            obj.setStatus("Not handed back: " + reason, "error");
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
            %showHelp - Show or hide the help overlay (F1)
            %   showHelp(W) toggles the overlay (300 px on the right of
            %   the plots, their height, scrolling when the list is longer:
            %   keyboard shortcuts, mouse actions, "Open the guide");
            %   showHelp(W, TF) sets it. Showing or hiding it changes no
            %   row or column of the window.
            arguments
                obj
                shown (1,1) logical = ~obj.HelpShown
            end
            obj.requireWindow();
            obj.HelpShown = shown;
            if obj.hasWindow()
                if shown && isempty(obj.Chrome.HelpPanel)
                    obj.buildHelp(obj.Chrome.HelpArea);
                end
                if ~isempty(obj.Chrome.HelpPanel)
                    obj.Chrome.HelpPanel.Visible = matlab.lang.OnOffSwitchState(shown);
                end
            end
        end

        function escapeKey(obj)
            %escapeKey - Do what Esc does: hide the help, stop a run or clear the selection
            %   escapeKey(W) is the Clear button of the status bar and the
            %   key Ctrl+., for keyboards without Esc (an iPad's; in MATLAB
            %   Online, Cmd+. closes the figure, so it is not used):
            %   it hides the help overlay and then does what the window
            %   does on Esc (stops a run, clears the selection or the mark,
            %   ends Brush to cut).
            obj.requireWindow();
            obj.showHelp(false);
            obj.onKey(struct('Key', 'escape', 'Modifier', {cell(1, 0)}, 'Character', char(27)));
        end

        function value = restorePoint(obj)
            %restorePoint - What reopens the window as it is now (its result's Restore)
            %   R = restorePoint(W) is a struct with Window (the class
            %   name), FormatVersion, InputStamp (fingerprint of the
            %   inputs), State (the decisions) and Fields (view settings
            %   and computed results, restoreFields). Pass it as Restore=
            %   to the window's constructor, with the same inputs, to open
            %   the window as it was. It holds no graphics handles.
            %
            %   See also useRestore
            value = struct('Window', string(class(obj)), 'FormatVersion', obj.RestoreFormat, ...
                'InputStamp', obj.inputStamp(), 'State', obj.State, 'Fields', obj.restoreFields());
        end
    end

    methods (Hidden)
        function onCloseAnswer(obj, choice)
            %onCloseAnswer - The answer to "not handed back. Close anyway?"
            %   onCloseAnswer(W, CHOICE): 1 hands the result back and
            %   closes, 2 closes, 3 (Cancel) does nothing. A hand-off that
            %   was refused (rejectHandOff) keeps the window open, with the
            %   reason in its status bar.
            if choice == 1
                obj.commit();
                % A picking window: waitForResult reads the result, then
                % closes. Still dirty: the result was not taken.
                if obj.Picking || obj.IsDirty
                    return
                end
            end
            if choice <= 2
                obj.close();
            end
        end
    end

    methods (Static, Hidden)
        function mustBePosition(value)
            %mustBePosition - Empty, or [left bottom width height] with a positive size
            if isempty(value)
                return
            end
            if ~(isnumeric(value) && isreal(value) && isvector(value) && numel(value) == 4 && ...
                    all(isfinite(value)) && all(value(3:4) > 0))
                error('patworks:app:Position', ...
                    'Position must be [left bottom width height] in pixels, with a positive width and height.');
            end
        end

        function mustBeRestore(value)
            %mustBeRestore - Empty, or a scalar struct (a window's Restore)
            if isempty(value) && isnumeric(value)
                return
            end
            if ~(isstruct(value) && isscalar(value))
                error('patworks:app:RestoreFormat', ...
                    'Restore must be the Restore field of a window''s result, or [].');
            end
        end

        function color = timingColor(totalMs, budgetMs)
            %timingColor - Colour of an update time in the status bar
            %   C = AppWindow.timingColor(MS, BUDGET): AppTheme.MutedText
            %   up to BUDGET ms, AppTheme.Warning (amber) up to WorstFactor
            %   times BUDGET, AppTheme.Error (coral) above. The one place
            %   where the status bar judges a time (GUI_SPEC section 5).
            T = patworks.app.internal.AppTheme;
            if totalMs <= budgetMs
                color = T.MutedText;
            elseif totalMs <= patworks.app.internal.AppWindow.WorstFactor * budgetMs
                color = T.Warning;
            else
                color = T.Error;
            end
        end

        function previous = pickHook(hook)
            %pickHook - Function run on a picking window before it waits (for tests)
            %   OLD = AppWindow.pickHook(FCN) makes waitForResult call
            %   FCN(W) before it waits, so a test can press the primary
            %   action or close the window without blocking; [] removes it.
            %   FCN = AppWindow.pickHook() returns the current one.
            persistent current
            previous = current;
            if nargin > 0
                current = hook;
            end
        end
    end

    methods (Static, Access = protected)
        function stamp = fingerprint(varargin)
            %fingerprint - A short text that changes when any input value changes
            %   S = AppWindow.fingerprint(A, B, ...) serializes the values
            %   and hashes the bytes (base MATLAB, no Java): their number,
            %   their sum and two polynomial hashes, sum(b(i)*g^i) mod p.
            %   Equal values give equal stamps; a changed value gives
            %   another stamp except by a very unlikely coincidence. ""
            %   when a value cannot be serialized.
            try
                bytes = getByteStreamFromArray(varargin);
            catch
                stamp = "";
                return
            end
            n = numel(bytes);
            chunk = 2^20;   % a megabyte at a time: little memory for large data
            % Both primes are below 2^26, so every product stays below 2^52
            % and every sum over a chunk below 2^46: exact in doubles.
            prime = [67108859, 67108837];
            base = [1048583, 786433];
            powers = [modularPowers(base(1), prime(1), min(chunk, n)), ...
                modularPowers(base(2), prime(2), min(chunk, n))];
            total = 0;
            hash = [0, 0];
            scale = [1, 1];   % base^(first - 1) mod prime
            for first = 1:chunk:n
                last = min(n, first + chunk - 1);
                b = double(bytes(first:last));
                b = b(:);
                count = numel(b);
                total = total + sum(b);
                for k = 1:2
                    part = mod(sum(mod(powers(1:count, k) .* b, prime(k))), prime(k));
                    hash(k) = mod(hash(k) + mod(scale(k) * part, prime(k)), prime(k));
                    scale(k) = mod(scale(k) * powers(count, k), prime(k));
                end
            end
            stamp = string(sprintf('%d-%.0f-%.0f-%.0f', n, total, hash));
        end

        function args = pickArguments(args, name, secondKey, secondName)
            %pickArguments - The inputs of a static pick, with the data's name
            %   ARGS = AppWindow.pickArguments(ARGS, NAME) adds
            %   VariableName=NAME (the name inputname(1) gave pick) unless
            %   ARGS is empty, NAME is empty or ARGS already name one, so
            %   the generated code uses the caller's variable name.
            %   ARGS = AppWindow.pickArguments(ARGS, NAME, KEY, NAME2) also
            %   adds KEY=NAME2 (the name inputname(2) gave pick, e.g.
            %   YName) when the second input is positional (not an option
            %   name) and ARGS do not name KEY already.
            arguments
                args cell
                name (1,1) string
                secondKey (1,1) string = ""
                secondName (1,1) string = ""
            end
            isText = @(a) isStringScalar(a) || (ischar(a) && isrow(a));
            named = cellfun(@(a) isText(a) && strcmpi(a, 'VariableName'), args);
            if ~isempty(args) && ~any(named) && strlength(name) > 0
                args = [args, {'VariableName', name}];
            end
            if strlength(secondKey) > 0 && strlength(secondName) > 0 && numel(args) >= 2 && ...
                    ~isText(args{2}) && ~any(cellfun(@(a) isText(a) && strcmpi(a, secondKey), args))
                args = [args, {char(secondKey), secondName}];
            end
        end
    end

    methods (Access = protected)
        function buildWindow(obj, title, options)
            %buildWindow - Create the hidden figure and the standard layout
            %   buildWindow(W, TITLE, PrimaryText=T, HelpTopic=G,
            %   IdleDelay=D, Position=P) creates the window: W.Layout.Sidebar
            %   (a uigridlayout below the title) and W.Layout.Plots (a
            %   uigridlayout right of it, see plotStack) are for the
            %   subclass to fill. G names the guide (docs/G.md); D is
            %   IdleDelay. P is [left bottom width height] in pixels, used as
            %   given ([] = AppTheme.WindowSize, centred and shrunk to the
            %   screen). The state the window holds now is the committed one
            %   (IsDirty false).
            arguments
                obj
                title (1,1) string
                options.PrimaryText (1,1) string = "Use"
                options.HelpTopic (1,1) string = "APPS"
                options.IdleDelay (1,1) double {mustBePositive} = 0.7
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
            end
            T = patworks.app.internal.AppTheme;
            obj.PrimaryText = options.PrimaryText;
            obj.HelpTopic = options.HelpTopic;
            obj.IdleDelay = options.IdleDelay;
            obj.Title = title;
            obj.CommittedState = obj.State;
            position = reshape(double(options.Position), 1, []);
            if isempty(position)
                [position, obj.SizeNote] = T.windowPosition(T.WindowSize);
            end
            fig = uifigure('Name', char("PATworks | " + title), 'Visible', 'off', ...
                'Position', position);
            obj.Figure = fig;
            % Until the first frame is shown, nativeNavigation only records
            % how each plot's interactions are set (showWindow applies it).
            setappdata(fig, 'PATworksNavigationDeferred', true);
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

            % The plots fill the cell, at least minimumPlotHeight(W) high
            % (row 1; the cell scrolls in a shorter window). The help
            % overlay lies over their right side, the height of the
            % plots, and takes part in no row's size: in a 'fit' row the
            % hidden overlay made the plots as tall as its wrapped text
            % (the Diagnostics sample table was below the window).
            minimum = obj.minimumPlotHeight();
            area = uigridlayout(main, [2 2], 'ColumnWidth', {'1x', T.HelpWidth}, ...
                'RowHeight', {minimum, '1x'}, 'Padding', [2 1 2 1] * T.Spacing, ...
                'RowSpacing', 0, 'ColumnSpacing', 0, 'BackgroundColor', T.Background, ...
                'Scrollable', matlab.lang.OnOffSwitchState(minimum > 0));
            area.Layout.Row = 1;
            area.Layout.Column = 2;
            obj.Chrome.Area = area;
            obj.Layout.Plots = uigridlayout(area, [1 1], 'Padding', [0 0 0 0], ...
                'RowSpacing', T.Spacing, 'BackgroundColor', T.Background);
            obj.Layout.Plots.Layout.Row = [1 2];
            obj.Layout.Plots.Layout.Column = [1 2];
            % The help overlay is built when first shown (showHelp): its
            % few dozen labels would otherwise slow every window's first
            % frame while hidden.
            obj.Chrome.HelpArea = area;
            obj.Chrome.HelpPanel = [];

            % Stop (windows with runs) and Clear do what Esc does, for
            % keyboards without Esc (an iPad's).
            stopWidth = 52 * obj.hasRuns();
            statusBar = uigridlayout(main, [1 7], 'ColumnWidth', {'1x', 'fit', stopWidth, 52, 52, 52, 28}, ...
                'Padding', [2 0 2 0] * T.Spacing + [0 2 0 2], 'ColumnSpacing', T.Spacing / 2, ...
                'BackgroundColor', T.StatusBackground);
            statusBar.Layout.Row = 2;
            statusBar.Layout.Column = [1 2];
            obj.Chrome.Status = uilabel(statusBar, 'Text', '', 'Tag', 'Status', 'FontName', T.FontName, ...
                'FontSize', T.StatusFontSize, 'FontColor', T.MutedText);
            obj.Chrome.Timing = uilabel(statusBar, 'Text', '', 'Tag', 'Timing', 'FontName', T.FontName, ...
                'FontSize', T.StatusFontSize, 'FontColor', T.MutedText, 'HorizontalAlignment', 'right');
            obj.Chrome.Stop = uibutton(statusBar, 'Text', 'Stop', 'Tag', 'StopRun', 'FontSize', T.StatusFontSize, ...
                'Tooltip', 'Stop the run after its current step (Esc or Ctrl+.)', 'Enable', 'off', ...
                'Visible', matlab.lang.OnOffSwitchState(obj.hasRuns()), ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.stopRun()));
            obj.Chrome.Clear = uibutton(statusBar, 'Text', 'Clear', 'Tag', 'EscapeKey', ...
                'FontSize', T.StatusFontSize, ...
                'Tooltip', 'Clear the selection or mark and hide the help: what Esc does (Ctrl+.)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.escapeKey()));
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
                obj.refreshView("opened", 0, obj.OpenBudgetMs);
                obj.Figure.Visible = char(visible);
                drawnow;
            catch problem
                delete(obj);
                rethrow(problem);
            end
            % MATLAB's own toolbar and default interactions on every
            % plot, once every ButtonDownFcn is set: at the first idle
            % moment after the first frame (they cost about as much as
            % the plots' first render, and the window needs them only
            % once the pointer is on a plot).
            obj.PlotAxes = reshape(findall(obj.Layout.Plots, 'Type', 'axes'), 1, []);
            obj.deferNavigation();
            obj.StartupSeconds = toc(started);
            obj.setStatus(sprintf('Opened in %.1f s. Press F1 for shortcuts.', obj.StartupSeconds));
            if obj.SizeNote ~= ""
                obj.setStatus(obj.SizeNote);
            end
            if obj.RestoreNote ~= ""
                obj.setStatus(obj.RestoreNote);
            end
        end

        function transact(obj, action, candidate, options)
            %transact - Evaluate a candidate state; commit and draw it only if it runs
            %   transact(W, ACTION, CANDIDATE) calls apply(W, CANDIDATE)
            %   (which throws to reject it, leaving W unchanged), makes
            %   CANDIDATE the state, records the old state for undo, draws
            %   and logs ACTION with its compute and draw time.
            %   Record=false skips the undo history (selection changes,
            %   whose budget is SelectBudgetMs instead of EditBudgetMs).
            %   Elapsed=S adds S seconds of computation that were needed to
            %   make CANDIDATE.
            arguments
                obj
                action (1,1) string
                candidate
                options.Record (1,1) logical = true
                options.Elapsed (1,1) double = 0
            end
            % No settle may run inside this edit (it would draw every line
            % of views this edit is about to switch to density, on this
            % edit's clock): the edit is Busy, and the idle timer is armed
            % again as the very last step, also after a rejected edit.
            obj.requireWindow();
            busy = obj.beginBusy(); %#ok<NASGU>
            stopwatch = tic;
            obj.apply(candidate);
            compute = options.Elapsed + toc(stopwatch);
            previous = obj.State;
            obj.State = candidate;
            if options.Record && ~isequaln(previous, candidate)   % a NaN equals itself: no change
                obj.UndoStack{end+1} = previous;
                obj.UndoActions(end+1) = action;
                if numel(obj.UndoStack) > obj.MaxHistory
                    obj.UndoStack(1) = [];
                    obj.UndoActions(1) = [];
                end
                obj.RedoStack = {};
                obj.RedoActions = strings(1, 0);
            end
            obj.setDirty(~obj.sameResult(obj.State, obj.CommittedState));
            budget = obj.EditBudgetMs;
            if ~options.Record
                budget = obj.SelectBudgetMs;
            end
            obj.refreshView(action, compute, budget);
        end

        function mark = historyMark(obj)
            %historyMark - The state and the undo and redo history now (for withdrawChange)
            mark = struct('State', {obj.State}, 'Undo', {obj.UndoStack}, 'UndoActions', obj.UndoActions, ...
                'Redo', {obj.RedoStack}, 'RedoActions', obj.RedoActions);
        end

        function withdrawChange(obj, mark, action)
            %withdrawChange - Go back to a historyMark as if the changes since were never made
            %   withdrawChange(W, MARK, ACTION) restores the state and the
            %   undo and redo history of MARK = historyMark(W) (what is
            %   withdrawn gets no redo entry), draws and logs ACTION. For a
            %   gesture that turned out not to be a decision: the click
            %   that starts a double-click.
            obj.requireWindow();
            busy = obj.beginBusy(); %#ok<NASGU>
            stopwatch = tic;
            obj.apply(mark.State);
            compute = toc(stopwatch);
            obj.State = mark.State;
            obj.UndoStack = mark.Undo;
            obj.UndoActions = mark.UndoActions;
            obj.RedoStack = mark.Redo;
            obj.RedoActions = mark.RedoActions;
            obj.setDirty(~obj.sameResult(obj.State, obj.CommittedState));
            obj.refreshView(action, compute, obj.SelectBudgetMs);
        end

        function refreshView(obj, action, compute, budget)
            %refreshView - Draw the window and log ACTION with its timing
            %   refreshView(W, ACTION) draws without a state change (a view
            %   option); refreshView(W, ACTION, COMPUTE) also logs COMPUTE
            %   seconds of computation; refreshView(W, ACTION, COMPUTE,
            %   BUDGET) shows the time in amber when it took longer than
            %   BUDGET milliseconds (default EditBudgetMs, 300) and in coral
            %   above WorstFactor times BUDGET (timingColor). Views left in
            %   their density view settle IdleDelay seconds later.
            arguments
                obj
                action (1,1) string
                compute (1,1) double = 0
                budget (1,1) double = obj.EditBudgetMs
            end
            obj.requireWindow();
            busy = obj.beginBusy(); %#ok<NASGU>
            stopwatch = tic;
            updated = 0;
            obj.PendingPhases = cell(0, 2);
            if obj.hasWindow()
                plots = obj.PlotAxes;             % draw may add plots (plotsAdded)
                views = viewKeys(plots);          % the limits before the redraw
                obj.PhaseStart = tic;
                obj.draw();
                obj.Chrome.Undo.Enable = matlab.lang.OnOffSwitchState(obj.CanUndo);
                obj.Chrome.Redo.Enable = matlab.lang.OnOffSwitchState(obj.CanRedo);
                % The tooltips name the change (Undo: Excluded C23 (failed scan)).
                undoTip = "Undo the last change (Ctrl+Z)";
                if ~isempty(obj.UndoActions)
                    undoTip = "Undo: " + obj.UndoActions(end) + " (Ctrl+Z)";
                end
                redoTip = "Redo (Ctrl+Shift+Z)";
                if ~isempty(obj.RedoActions)
                    redoTip = "Redo: " + obj.RedoActions(end) + " (Ctrl+Shift+Z)";
                end
                obj.Chrome.Undo.Tooltip = undoTip;
                obj.Chrome.Redo.Tooltip = redoTip;
                obj.phase("other updates");
                obj.PhaseStart = [];
                updated = toc(stopwatch);
                drawnow;
                obj.checkLegends();
                obj.PendingPhases(end+1, :) = {"render (drawnow)", 1000 * (toc(stopwatch) - updated)};
                % A redraw with new limits (set by the window, or automatic
                % limits of new data) drops the view MATLAB stored at the
                % user's first zoom: Restore View and double-click then
                % return to the limits of the data drawn now. A zoom by the
                % user happens outside this redraw and is kept.
                changed = viewKeys(plots) ~= views;
                if any(changed)
                    patworks.app.internal.rememberView(plots(changed));
                end
            end
            drawn = toc(stopwatch);
            total = 1000 * (compute + drawn);
            obj.logTiming({action, 1000 * compute, 1000 * drawn, total, 1000 * updated});
            pending = obj.PendingPhases;
            if ~isempty(pending)
                obj.PhaseRows = keepLast([obj.PhaseRows; ...
                    [repmat({action}, size(pending, 1), 1), pending]], obj.MaxLogRows);
            end
            obj.setStatus(action);
            obj.setTiming(sprintf('%.0f ms  (compute %.0f · draw %.0f)', ...
                total, 1000 * compute, 1000 * drawn), total, budget);
            % The idle timer is armed when BUSY is cleared, after this row.
        end

        function openingPhase(obj, name, started)
            %openingPhase - Log a step before the first draw (Phases, Action "opened")
            obj.PhaseRows(end+1, :) = {"opened", string(name), 1000 * toc(started)};
        end

        function plotsAdded(obj)
            %plotsAdded - Call after plots were made later than the opening
            %   They get MATLAB's own toolbar and default interactions at the
            %   next idle moment, as the plots of the first frame do. While
            %   the window still opens this does nothing: showWindow does it.
            if isempty(obj.PlotAxes)
                return
            end
            obj.PlotAxes = reshape(findall(obj.Layout.Plots, 'Type', 'axes'), 1, []);
            obj.deferNavigation();
        end

        function phase(obj, name, milliseconds)
            %phase - Log the time since the last phase of this update under NAME
            %   phase(W, NAME) in draw closes a phase of the update: the
            %   milliseconds since draw started or since the previous phase
            %   go to W.Phases (Action, Phase, Ms). phase(W, NAME, MS) logs
            %   a detail row of MS milliseconds measured elsewhere (part of
            %   a phase already logged; the clock is not reset). refreshView
            %   adds "other updates" and "render (drawnow)". Outside an
            %   update it does nothing.
            if isempty(obj.PhaseStart)
                return
            end
            if nargin < 3
                milliseconds = 1000 * toc(obj.PhaseStart);
                obj.PhaseStart = tic;
            end
            obj.PendingPhases(end+1, :) = {string(name), milliseconds};
        end

        function stack = plotStack(obj, count)
            %plotStack - One tiled chart layout of COUNT stacked tiles in the plot area
            %   STACK = plotStack(W, COUNT) fills W.Layout.Plots with a
            %   tiledlayout(COUNT, 1) (compact spacing and padding). Give it
            %   to the SpectraView of each tile: MATLAB keeps the inner
            %   widths of the stacked axes equal at any window size, and a
            %   colour bar in its east tile spans the stack (ColorScale).
            arguments
                obj
                count (1,1) double {mustBeInteger, mustBePositive}
            end
            T = patworks.app.internal.AppTheme;
            holder = uipanel(obj.Layout.Plots, 'BorderType', 'none', ...
                'BackgroundColor', T.Background, 'Tag', 'PlotArea');
            stack = tiledlayout(holder, count, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Layout.Stack = stack;
        end

        function addView(obj, view)
            %addView - Register a spectra view: settled when idle, deleted with the window
            obj.Views{end+1} = view;
            obj.own(view);
        end

        function value = waitForResult(obj)
            %waitForResult - Block until the primary action or close; return the result
            %   VALUE = waitForResult(W) waits (uiwait) until the user
            %   presses the primary action (VALUE = result(W)) or closes
            %   the window (VALUE = []), then closes the window. A
            %   subclass's static pick calls it on a window it opened.
            %   Tests set AppWindow.pickHook to act on the window before it
            %   waits, so nothing blocks.
            obj.Picking = true;
            hook = patworks.app.internal.AppWindow.pickHook();
            if ~isempty(hook)
                hook(obj);
            end
            if isvalid(obj) && obj.hasWindow() && ~obj.Picked
                uiwait(obj.Figure);
            end
            value = [];
            if isvalid(obj)
                if obj.Picked
                    value = obj.PickedResult;
                end
                delete(obj);
            end
        end

        function restored = useRestore(obj, restore)
            %useRestore - Open with the state of a Restore (constructor, before buildWindow)
            %   TF = useRestore(W, R) does nothing and returns false when R
            %   is empty. Otherwise it checks that R comes from this kind of
            %   window (patworks:app:RestoreWindow) in a format it reads
            %   (patworks:app:RestoreFormat), compares R.InputStamp with
            %   inputStamp(W), asks restoreState(W, R, SAME) for the state,
            %   applies it and makes it the opening state. When the state
            %   no longer fits the inputs (apply throws), the window keeps
            %   its current state, the status bar says why and TF is false.
            arguments
                obj
                restore = []
            end
            restored = false;
            if isempty(restore)
                return
            end
            required = ["Window", "FormatVersion", "InputStamp", "State", "Fields"];
            if ~isstruct(restore) || ~isscalar(restore) || ~all(isfield(restore, cellstr(required)))
                error('patworks:app:RestoreFormat', ...
                    'Restore must be the Restore field of a window''s result (fields %s).', ...
                    strjoin(required, ", "));
            end
            if string(restore.Window) ~= string(class(obj))
                error('patworks:app:RestoreWindow', 'This Restore is from %s, not %s.', ...
                    string(restore.Window), string(class(obj)));
            end
            if ~(isnumeric(restore.FormatVersion) && isscalar(restore.FormatVersion) && ...
                    restore.FormatVersion <= obj.RestoreFormat)
                error('patworks:app:RestoreFormat', ...
                    'This Restore needs a newer PATworks (format %g; this one reads up to %d).', ...
                    double(restore.FormatVersion), obj.RestoreFormat);
            end
            same = isequal(string(restore.InputStamp), string(obj.inputStamp())) && ...
                strlength(string(restore.InputStamp)) > 0;
            try
                candidate = obj.restoreState(restore, same);
                obj.apply(candidate);
            catch problem
                obj.RestoreNote = "Not reopened as it was (" + string(problem.message) + ...
                    "): opened with the usual start.";
                obj.Restored = "no";
                return
            end
            obj.State = candidate;
            obj.Restored = "state";
            if same
                obj.Restored = "state+cache";
            end
            restored = true;
        end

        function state = restoreState(~, restore, sameInput) %#ok<INUSD>
            %restoreState - The state to open with from RESTORE (hook)
            %   STATE = restoreState(W, R, SAME) returns R.State. A window
            %   overrides it to take back its view settings from R.Fields
            %   and, when SAME (the inputs have the stamp they had), the
            %   computed results it keeps there, then calls this base
            %   method. It runs before apply(W, STATE).
            state = restore.State;
        end

        function fields = restoreFields(~)
            %restoreFields - View settings and computed results a Restore keeps (hook)
            %   F = restoreFields(W) is a struct of plain values (no
            %   handles): struct() here. A window adds what it needs to
            %   reopen as it was without computing again.
            fields = struct();
        end

        function stamp = inputStamp(~)
            %inputStamp - Fingerprint of the window's inputs (hook)
            %   A window returns AppWindow.fingerprint of what it read
            %   (data, recipe, splits). "" means never the same, so a
            %   Restore's computed results are never reused.
            stamp = "";
        end

        function tf = sameResult(~, a, b)
            %sameResult - True when states A and B hand back the same result
            %   Going back (undo) to the committed state clears IsDirty.
            %   Override to ignore parts of the state that are only the
            %   view (a selection). A NaN equals itself.
            tf = isequaln(a, b);
        end

        function text = describeResult(~, ~)
            %describeResult - What a commit handed back, for the status line
            text = "the result";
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
                        busy = obj.beginBusy(); %#ok<NASGU>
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

        function requireWindow(obj)
            %requireWindow - Error patworks:app:Closed once the window was closed
            %   Call it first in every public method that changes the
            %   state or the view. (A figure deleted behind the window's
            %   back, not closed, leaves the window usable without one.)
            if obj.IsClosed
                error('patworks:app:Closed', ...
                    'The window is closed; result() and generateCode() still work.');
            end
        end

        function navigate(~, ~)
            %navigate - Arrow keys: move the selection by OFFSET (-1 up, +1 down)
        end

        function removeSelection(~)
            %removeSelection - Delete key: remove the selected item
        end

        function tf = hasPlots(~)
            %hasPlots - False for a window without data plots (no Toolbar row in its help)
            tf = true;
        end

        function height = minimumPlotHeight(~)
            %minimumPlotHeight - Least height of the plot area in pixels (0: the window's)
            %   A window whose tiles need more room than a short window
            %   leaves returns a height: its plot area is never lower, and
            %   scrolls in a window that has less. Keep it at most 654:
            %   the plot area of the default window on a 768 px screen
            %   (AppTheme.windowPosition gives 1280x698; the status bar
            %   and padding take 44 px), so the usual sizes never scroll.
            %   The default 0 makes the plots as high as the window.
            height = 0;
        end

        function tf = hasRuns(~)
            %hasRuns - True for a window with long runs: its status bar has Stop
            %   A window whose runs can be stopped (cross-validation,
            %   importance) returns true, calls showRunning(W, TF) when a
            %   run starts and ends, and implements stopRun(W). The default
            %   is false (no Stop button).
            tf = false;
        end

        function stopRun(~)
            %stopRun - Stop button: stop the run in progress (Esc does the same)
        end

        function showRunning(obj, running)
            %showRunning - Enable the Stop button of the status bar while a run is in progress
            if obj.hasWindow() && isfield(obj.Chrome, 'Stop') && isvalid(obj.Chrome.Stop)
                T = patworks.app.internal.AppTheme;
                color = T.Text;
                if running
                    color = T.Error;
                end
                set(obj.Chrome.Stop, 'Enable', matlab.lang.OnOffSwitchState(running), 'FontColor', color);
            end
        end

        function keys = scriptAreaKeys(~)
            %scriptAreaKeys - Unmodified keys that work in a read-only script area
            %   KEYS = scriptAreaKeys(W) lists the keys (event.Key, lower
            %   case) that keep their window meaning while a read-only text
            %   area (a script) has focus. Every other unmodified key is
            %   left to the text area, so reading or copying the script
            %   (arrows move the caret, Esc, Delete, Enter) never changes
            %   the window: Esc only hides the help. Ctrl+Z, Ctrl+Shift+Z,
            %   Ctrl+Y (undo and redo; Cmd for Ctrl too) and F1 always
            %   work; Ctrl+C copies the text selected in the script. The
            %   default is none.
            keys = strings(1, 0);
        end

        function handled = onKey(~, ~)
            %onKey - A key the base shortcuts did not use: HANDLED = onKey(W, EVENT)
            %   The window's key handler calls onKey(W, EVENT) for every key
            %   that is none of the base shortcuts (Ctrl+Z, Ctrl+Shift+Z,
            %   Ctrl+Y, Ctrl+C, with Cmd for Ctrl too, Delete, arrows and
            %   F1), and for Esc after it has hidden the help overlay
            %   (Ctrl+. and the Clear button arrive as Esc); never while a
            %   text field has focus. EVENT has Key and Modifier (as
            %   WindowKeyPressFcn gets them). Return true when the key did something. The
            %   default does nothing and returns false.
            handled = false;
        end

        function rows = shortcuts(~)
            %shortcuts - Keyboard rows of the help overlay: [key, what it does]
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓", "Move the selection"; ...
                "Delete", "Remove the selected item"; ...
                "Ctrl+C", "Copy as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help"];
        end

        function rows = mouseActions(~)
            %mouseActions - Mouse rows of the help overlay: [gesture, what it does]
            rows = [ ...
                "Drag", "Pan"; ...
                "Scroll, pinch", "Zoom"; ...
                "Double-click", "Reset the view (or Reset view)"];
        end

        function component = focusedComponent(obj)
            %focusedComponent - The control that has keyboard focus ([] if none)
            component = [];
            if obj.hasWindow()
                component = obj.Figure.CurrentObject;
            end
        end

        function done = beginBusy(obj)
            %beginBusy - Hold the window's timers while a method draws
            %   DONE = beginBusy(W) marks an update in progress and stops
            %   the idle timer. DONE (an onCleanup) ends it, and when the
            %   outermost update ends, arms the idle timer: the last thing
            %   an update does, even on error. transact and refreshView do
            %   this; call it in a method that draws before them.
            obj.Busy = obj.Busy + 1;
            obj.stopIdle();
            done = onCleanup(@() obj.endBusy());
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
                if ~isempty(obj.UndoActions)
                    obj.RedoActions(end+1) = obj.UndoActions(end);
                    obj.UndoActions(end) = [];
                end
            else
                obj.UndoStack{end+1} = obj.State;
                obj.RedoStack(end) = [];
                if ~isempty(obj.RedoActions)
                    obj.UndoActions(end+1) = obj.RedoActions(end);
                    obj.RedoActions(end) = [];
                end
            end
            obj.State = target;
            obj.setDirty(~obj.sameResult(obj.State, obj.CommittedState));
            label = "Undo";
            if action == "redo"
                label = "Redo";
            end
            obj.refreshView(label, compute);
        end

        function onKeyPress(obj, event)
            % Window-wide shortcuts. Keys typed into a text field are the
            % field's own, and a list or spinner with focus moves itself.
            key = lower(string(event.Key));
            modifiers = lower(string(event.Modifier));
            obj.LastKey = strjoin([modifiers(:).', key], "+");
            command = any(ismember(modifiers, obj.CommandModifiers));
            shift = any(modifiers == "shift");
            if ismember("control", modifiers) && ismember(key, ["period", "."])
                % Ctrl+. is Esc on keyboards without one (an iPad's). Not
                % Cmd+.: MATLAB Online closes the figure on it.
                key = "escape";
                command = false;
                shift = false;
                event = struct('Key', 'escape', 'Modifier', {cell(1, 0)}, 'Character', char(27));
            end
            focus = obj.focusedComponent();
            if isTextEntry(focus)
                return
            end
            if isReadOnlyText(focus)
                % A read-only script: its keys move the caret and select
                % text. Only undo/redo, F1 and the window's own
                % scriptAreaKeys keep their window meaning, so reading or
                % copying the script never changes the selection (Ctrl+C
                % copies the text selected in it; Esc only hides the help).
                passes = (command && ismember(key, ["z" "y"])) || key == "f1" || ...
                    (~command && ismember(key, obj.scriptAreaKeys()));
                if ~passes
                    if key == "escape"
                        obj.showHelp(false);
                    end
                    return
                end
            end
            handled = true;
            switch key
                case "z"
                    if command && shift
                        obj.redo();
                    elseif command
                        obj.undo();
                    else
                        handled = false;
                    end
                case "y"
                    if command
                        obj.redo();
                    else
                        handled = false;
                    end
                case "c"
                    if command
                        obj.copyCode();
                    else
                        handled = false;
                    end
                case {"delete", "backspace"}
                    if ~command
                        obj.removeSelection();
                    else
                        handled = false;
                    end
                case {"uparrow", "downarrow"}
                    if ~movesItself(focus)
                        obj.navigate(1 - 2 * (key == "uparrow"));
                    end
                case "f1"
                    obj.showHelp();
                case "escape"
                    % Esc hides the help and still reaches the window (it
                    % may clear a selection, for example).
                    obj.showHelp(false);
                    handled = false;
                otherwise
                    handled = false;
            end
            if ~handled
                obj.onKey(event);
            end
        end

        function rows = navigationRows(obj)
            % Help rows of the keys and buttons every window has.
            rows = [ ...
                "Cmd", "Works as Ctrl in every shortcut but Ctrl+."; ...
                "Ctrl+.", "Esc (not Cmd+.: MATLAB Online closes the figure)"; ...
                "Clear", "Status bar: what Esc does"];
            if obj.hasRuns()
                rows = [rows; "Stop", "Status bar: stop the run"];
            end
        end

        function useNativeNavigation(obj)
            % Every axes of the plot area gets MATLAB's own toolbar and
            % default interactions (nativeNavigation), as they were last set
            % (a view in Brush to cut keeps them off). Run once after the
            % first frame (deferNavigation), after every ButtonDownFcn is set.
            obj.NavigationPending = false;
            if ~obj.hasWindow()
                return
            end
            if isappdata(obj.Figure, 'PATworksNavigationDeferred')
                rmappdata(obj.Figure, 'PATworksNavigationDeferred');
            end
            found = findall(obj.Layout.Plots, 'Type', 'axes');
            patworks.app.internal.tracePoint('navigation begins');
            probe = patworks.app.internal.probeForced(obj.Figure, 'navigation');
            patworks.app.internal.nativeNavigation(found);
            clear probe
            patworks.app.internal.tracePoint('navigation done');
        end

        function deferNavigation(obj, delay)
            % useNativeNavigation at the first idle moment (a one-shot
            % timer: it runs when MATLAB next draws or waits), not inside
            % an update.
            if nargin < 2
                delay = 0.01;
            end
            obj.NavigationPending = true;
            if isempty(obj.NavigationTimer) || ~isvalid(obj.NavigationTimer)
                obj.NavigationTimer = timer('ExecutionMode', 'singleShot', 'StartDelay', delay, ...
                    'Tag', 'PATworksAppNavigation', 'Name', 'PATworksAppNavigation', ...
                    'TimerFcn', @(~, ~) obj.onNavigationTimer());
            end
            stop(obj.NavigationTimer);
            obj.NavigationTimer.StartDelay = delay;
            start(obj.NavigationTimer);
        end

        function onNavigationTimer(obj)
            try
                if ~isvalid(obj) || ~obj.NavigationPending
                    return
                end
                if obj.Busy > 0
                    return   % endBusy does it once the update in progress ends
                end
                if patworks.app.internal.isDrawing()
                    obj.deferNavigation(0.2);
                    return
                end
                obj.useNativeNavigation();
            catch
                % The window closed while the timer was due: nothing to do.
            end
        end

        function releaseNavigationTimer(obj)
            if ~isempty(obj.NavigationTimer) && isvalid(obj.NavigationTimer)
                stop(obj.NavigationTimer);
                delete(obj.NavigationTimer);
            end
            obj.NavigationTimer = [];
        end

        function buildHelp(obj, area)
            % An overlay over the right of the plots, their height (rows 1
            % and 2 of the cell, so it sets no row's size, shown or
            % hidden): its rows fit their text and scroll inside it.
            % HelpPanel is a 1 px frame (a grid in the border colour with
            % padding 1) around the content: a close button (×) at the top
            % right, the keys, the mouse actions, "Open the guide".
            T = patworks.app.internal.AppTheme;
            keys = obj.shortcuts();
            % Every window's list ends with the keys the base adds for
            % keyboards without Esc and for plots (an iPad's).
            extra = obj.navigationRows();
            keys = [keys; extra(~ismember(extra(:, 1), keys(:, 1)), :)];
            mouse = obj.mouseActions();
            if obj.hasPlots() && ~any(mouse(:, 1) == "Toolbar")
                % MATLAB's own axes toolbar on every plot (nativeNavigation).
                mouse = [mouse; "Toolbar", ...
                    "MATLAB's own, top right of a plot: zoom, pan, restore view, data tips"];
            end
            count = size(keys, 1) + size(mouse, 1);
            panel = uigridlayout(area, [1 1], 'RowHeight', {'1x'}, 'ColumnWidth', {'1x'}, ...
                'Padding', [1 1 1 1], 'BackgroundColor', T.Border, 'Visible', 'off', ...
                'Tag', 'HelpPanel');
            panel.Layout.Row = [1 2];
            panel.Layout.Column = 2;
            content = uigridlayout(panel, [count + 3, 3], 'RowHeight', repmat({'fit'}, 1, count + 3), ...
                'ColumnWidth', {96, '1x', T.RowHeight}, 'Padding', [2 1 1 2] * T.Spacing, ...
                'RowSpacing', T.Spacing / 2, 'ColumnSpacing', T.Spacing, ...
                'BackgroundColor', T.Sidebar, 'Scrollable', 'on', 'Tag', 'HelpContent');
            heading = T.heading(content, 'Keyboard');
            heading.Layout.Row = 1;
            heading.Layout.Column = [1 2];
            closer = uibutton(content, 'Text', '×', 'Tag', 'HelpClose', 'FontSize', T.FontSize, ...
                'Tooltip', 'Close the help (Esc)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.showHelp(false)));
            closer.Layout.Row = 1;
            closer.Layout.Column = 3;
            addRows(content, keys, 2);
            heading = T.heading(content, 'Mouse, on a plot');
            heading.Layout.Row = size(keys, 1) + 2;
            heading.Layout.Column = [1 3];
            addRows(content, mouse, size(keys, 1) + 3);
            guide = uibutton(content, 'Text', 'Open the guide', 'Tag', 'OpenGuide', ...
                'Tooltip', "docs/" + obj.HelpTopic + ".md", ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.openGuide()));
            guide.Layout.Row = count + 3;
            guide.Layout.Column = [1 3];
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

        function setTiming(obj, text, total, budget)
            % The time of the last update, coloured against its budget.
            if obj.hasWindow()
                color = patworks.app.internal.AppWindow.timingColor(total, budget);
                set(obj.Chrome.Timing, 'Text', text, 'FontColor', color);
            end
        end

        function setDirty(obj, dirty)
            % IsDirty, and a bullet after the window title while it is set.
            obj.IsDirty = dirty;
            if obj.hasWindow()
                name = "PATworks | " + obj.Title;
                if dirty
                    name = name + " " + char(8226);
                end
                if ~strcmp(obj.Figure.Name, name)
                    obj.Figure.Name = char(name);
                end
            end
        end

        function armIdle(obj, delay)
            % One single-shot timer for the window: every edit starts the
            % wait again. With a DELAY it is armed in any case.
            needed = nargin > 1;
            if ~needed
                delay = obj.IdleDelay;
            end
            for k = 1:numel(obj.Views)
                needed = needed || (isvalid(obj.Views{k}) && ...
                    (obj.Views{k}.needsSettle() || obj.Views{k}.needsLegendFit()));
            end
            if ~needed || isinf(obj.IdleDelay) || ~obj.hasWindow()
                obj.stopIdle();
                return
            end
            if isempty(obj.IdleTimer) || ~isvalid(obj.IdleTimer)
                obj.IdleTimer = timer('ExecutionMode', 'singleShot', 'StartDelay', obj.IdleDelay, ...
                    'Tag', 'PATworksAppIdle', 'Name', 'PATworksAppIdle');
            end
            stop(obj.IdleTimer);
            obj.IdleTimer.StartDelay = round(delay, 3);     % the timer counts milliseconds
            obj.IdleGeneration = obj.IdleGeneration + 1;
            generation = obj.IdleGeneration;
            obj.IdleTimer.TimerFcn = @(~, ~) obj.onIdle(generation);
            start(obj.IdleTimer);
        end

        function endBusy(obj)
            if ~isvalid(obj)
                return
            end
            obj.Busy = max(0, obj.Busy - 1);
            if obj.Busy == 0
                if obj.NavigationPending && ~isempty(obj.NavigationTimer) ...
                        && isvalid(obj.NavigationTimer) && ~strcmp(obj.NavigationTimer.Running, 'on')
                    % Its timer fired during this update.
                    obj.useNativeNavigation();
                end
                obj.armIdle();
            end
        end

        function logTiming(obj, row)
            obj.TimingRows = keepLast([obj.TimingRows; row], obj.MaxLogRows);
            obj.NumLogged = obj.NumLogged + 1;
        end

        function stopIdle(obj)
            % stop does not withdraw a callback the timer has already
            % queued (it runs at the next drawnow, perhaps inside an edit):
            % the new generation makes that callback do nothing.
            obj.IdleGeneration = obj.IdleGeneration + 1;
            if ~isempty(obj.IdleTimer) && isvalid(obj.IdleTimer)
                stop(obj.IdleTimer);
            end
        end

        function settleViews(obj, render)
            % settle, with its drawnow (RENDER) or without. The idle timer
            % goes without, as it can fire while MATLAB draws: MATLAB
            % renders the lines itself once the callback has ended.
            obj.stopIdle();
            if ~isvalid(obj) || ~obj.hasWindow()
                return
            end
            stopwatch = tic;
            changed = false;
            for k = 1:numel(obj.Views)
                view = obj.Views{k};
                if isvalid(view) && view.needsSettle()
                    view.settle();
                    changed = true;
                end
            end
            if changed
                updated = toc(stopwatch);
                drawn = updated;
                if render
                    drawnow;
                    obj.checkLegends();
                    drawn = toc(stopwatch);
                end
                obj.logTiming({"Settled: every line drawn", 0, 1000 * drawn, ...
                    1000 * drawn, 1000 * updated});
            end
            if isvalid(obj) && obj.hasWindow() && ~isinf(obj.IdleDelay)
                % A new legend may be measured before its text had a size.
                % The timer cannot check that (it would have to read the
                % position), so it has every one measured again: one step
                % each time it fires, never before MATLAB has drawn it.
                again = changed;
                for k = 1:numel(obj.Views)
                    if isvalid(obj.Views{k})
                        if ~changed && ~render
                            obj.Views{k}.fitLegend();
                        end
                        again = again || obj.Views{k}.needsLegendFit();
                    end
                end
                if again
                    obj.armIdle(min(obj.IdleDelay, 0.2));
                end
            end
        end

        function checkLegends(obj)
            % After a drawnow in code: new legends measured before their
            % text had a size are measured again.
            for k = 1:numel(obj.Views)
                if k <= numel(obj.Views) && isvalid(obj.Views{k})   % not if the window closed
                    obj.Views{k}.checkLegend();
                end
            end
        end

        function onIdle(obj, generation)
            try
                % During an update: nothing; the update arms the timer
                % again when it ends. A callback queued before the last
                % stop or arm: nothing either.
                if isvalid(obj) && obj.Busy == 0 && generation == obj.IdleGeneration
                    if patworks.app.internal.isDrawing()
                        obj.armIdle(0.2);
                    else
                        patworks.app.internal.tracePoint('idle acts');
                        probe = patworks.app.internal.probeForced(obj.Figure, 'idle');
                        obj.settleViews(false);
                        clear probe
                        patworks.app.internal.tracePoint('idle done');
                    end
                end
            catch
                % The window closed while the timer was due: nothing to draw.
            end
        end

        function requestClose(obj)
            % The window's close button: ask before losing uncommitted changes.
            if ~(obj.IsDirty && obj.hasWindow() && logical(obj.Figure.Visible))
                obj.close();
                return
            end
            uiconfirm(obj.Figure, 'The last changes were not handed back. Close anyway?', ...
                'Close', 'Options', {char(obj.PrimaryText + " and close"), 'Close', 'Cancel'}, ...
                'DefaultOption', 1, 'CancelOption', 3, 'Icon', 'warning', ...
                'CloseFcn', @(~, event) obj.onCloseAnswer(event.SelectedOptionIndex));
        end

        function releaseParts(obj)
            obj.stopIdle();   % a callback already queued draws nothing any more
            obj.NavigationPending = false;
            obj.releaseNavigationTimer();
            if ~isempty(obj.IdleTimer) && isvalid(obj.IdleTimer)
                stop(obj.IdleTimer);
                delete(obj.IdleTimer);
            end
            obj.IdleTimer = [];
            obj.Views = {};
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

function powers = modularPowers(base, prime, count)
    % [base; base^2; ...; base^count] mod PRIME, by doubling: every product
    % of two residues below 2^26 is exact.
    powers = base;
    while numel(powers) < count
        powers = [powers; mod(powers * powers(end), prime)]; %#ok<AGROW>
    end
    powers = powers(1:count);
end

function rows = keepLast(rows, limit)
    % Trim to the last LIMIT rows once there are twice as many, so most
    % appends copy no more than 2*LIMIT cell pointers.
    if size(rows, 1) >= 2 * limit
        rows = rows(end - limit + 1:end, :);
    end
end

function value = logTable(rows, limit, names, types)
    % The last LIMIT rows of a log as a table.
    rows = rows(max(1, end - limit + 1):end, :);
    value = table('Size', [size(rows, 1), numel(names)], 'VariableTypes', types, ...
        'VariableNames', names);
    if isempty(rows)
        return
    end
    for c = 1:numel(names)
        if types(c) == "string"
            value.(names(c)) = string(rows(:, c));
        else
            value.(names(c)) = cell2mat(rows(:, c));
        end
    end
end

function addRows(panel, rows, first)
    % Help rows from grid row FIRST: the key in bold, what it does wrapped
    % beside it (over the last two columns).
    T = patworks.app.internal.AppTheme;
    for k = 1:size(rows, 1)
        name = uilabel(panel, 'Text', rows(k, 1), 'FontName', T.FontName, 'FontWeight', 'bold', ...
            'FontColor', T.Text, 'VerticalAlignment', 'top');
        name.Layout.Row = first + k - 1;
        name.Layout.Column = 1;
        text = uilabel(panel, 'Text', rows(k, 2), 'FontName', T.FontName, 'FontColor', T.Text, ...
            'WordWrap', 'on', 'VerticalAlignment', 'top');
        text.Layout.Row = first + k - 1;
        text.Layout.Column = [2 3];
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
        (isa(component, 'matlab.ui.control.TextArea') && logical(component.Editable)) || ...
        isa(component, 'matlab.ui.control.Spinner') || ...
        (isa(component, 'matlab.ui.control.DropDown') && logical(component.Editable)) || ...
        (isa(component, 'matlab.ui.control.Table') && any(logical(component.ColumnEditable)));
end

function tf = isReadOnlyText(component)
    % A text area shown read-only (a script): only undo/redo, F1 and the
    % window's scriptAreaKeys work in it; Ctrl+C copies its selection.
    tf = ~isempty(component) && isvalid(component) && ...
        isa(component, 'matlab.ui.control.TextArea') && ~logical(component.Editable);
end

function keys = viewKeys(axesList)
    % One text per axes that changes when its limits or limit modes change.
    % Read before a redraw and after its drawnow, when the limits are laid
    % out already (reading them mid-update would lay out the figure).
    keys = strings(1, numel(axesList));
    for k = 1:numel(axesList)
        ax = axesList(k);
        if ~isvalid(ax)
            continue
        end
        keys(k) = string(ax.XLimMode) + "|" + string(ax.YLimMode) + "|" + ...
            strjoin(string(ax.XLim), ",") + "|" + strjoin(string(ax.YLim), ",");
    end
end

function tf = movesItself(component)
    % Controls that already move their own value with the arrow keys.
    tf = ~isempty(component) && isvalid(component) && ( ...
        isa(component, 'matlab.ui.control.ListBox') || ...
        isa(component, 'matlab.ui.control.DropDown') || ...
        isa(component, 'matlab.ui.control.Slider'));
end
