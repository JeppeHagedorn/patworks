classdef Workbench < patworks.app.internal.AppWindow
    %Workbench - One workflow across the app windows: stages, hand-offs, one script
    %   WB = patworks.app.Workbench(D) opens a workbench on the
    %   patworks.SpectralData D. Its sidebar lists the stages of a workflow
    %   in order: Data, Explore, CV scheme, Preprocessing, Variable
    %   selection, Model / Classification, Diagnostics and Validation, each
    %   with its status (not started, done, stale in coral, skipped), a
    %   one-line summary and Open and Clear. Open launches the stage's
    %   window on the current state; when you press its primary button the
    %   result is stored in the stage (an undoable step of the workbench).
    %   The main area is the assembled script, read-only: the workbench has
    %   no plots of its own, and generateCode(WB) is that script.
    %
    %   WB = patworks.app.Workbench(Workflow=WS) opens the workbench on a
    %   patworks.app.WorkflowState WS, for example one read back with
    %   patworks.app.WorkflowState.load.
    %
    %   The workbench decides nothing. It fits, transforms, predicts and
    %   scores nothing; it never opens the next stage by itself, never
    %   reruns a stale stage (it shows it in coral: reopen the stage) and
    %   curates only through the Data window. Every window it opens gets
    %   the inputs of its stage from the state (the data, Curation=,
    %   Recipe=, Splits=) and Restore= when the stage was set by that
    %   window before, so it reopens as it was.
    %
    %   Several windows can be open at once, one per stage; Open on a stage
    %   whose window is open brings that window to the front. A window keeps
    %   the stamps of its inputs from when it was opened
    %   (WorkflowState/inputStamps): a result handed back after an
    %   upstream stage changed is stored, and marked stale at once. The
    %   windows open beside the sidebar, over the script, so the stages stay
    %   in reach (also on a tablet). Closing the workbench closes them (and
    %   asks first when one holds changes that were not handed back).
    %
    %   Options:
    %       Workflow - a patworks.app.WorkflowState to open (instead of D)
    %       DataName - name of D in the script (default: the name of the
    %                  variable passed, else "data")
    %       Task     - "regression" (default) or "classification"; the
    %                  Classification window sets it too
    %       Response - regression: the column of D.Y to model (default 1)
    %       Title    - window title (default "Workbench")
    %       Position - [left bottom width height] in pixels
    %       Visible  - "on" (default) or "off"; the stage windows follow it
    %
    %   Methods (every control calls one of them):
    %       open(WB, STAGE, Window=W) - open the window of STAGE ("data",
    %                         "explore", "splits", "recipe", "selection",
    %                         "model", "diagnostics", "validation"; the
    %                         last two need a fitted model; W "Model" or
    %                         "Classification" for
    %                         the model stage, default by the task) and
    %                         return it; an open one is brought to the front
    %       clearStage(WB, STAGE)  - forget a stage (undoable)
    %       reviewFlags(WB, C)     - open Data with the current curation
    %                         merged with the proposal C (a patworks.Curation
    %                         keyed on the original data, e.g. from
    %                         Diagnostics); nothing changes until Data hands
    %                         back
    %       window(WB, STAGE)      - the open window of STAGE, or []
    %       overview(WB)           - the sidebar as a table
    %       save(WB, FILE), load(WB, FILE) - the WorkflowState in a MAT file
    %       undo(WB), redo(WB)     - step through hand-offs and clears
    %       result(WB)             - the patworks.app.WorkflowState
    %       generateCode(WB)       - the assembled script
    %       commit(WB), close(WB)
    %
    %   Properties:
    %       Workflow   - the patworks.app.WorkflowState
    %       Proposal   - the curation proposal "Review flags in Data" uses:
    %                    the one last given to reviewFlags until Data hands
    %                    back, else the scans the Diagnostics stage flagged,
    %                    with their reasons, while that stage is not stale
    %                    ([] none). Only the flags: the exclusions the
    %                    curation had when Diagnostics opened are not in it
    %       OpenStages - the stages with an open window, in workflow order
    %       Script     - the script shown (generateCode, or why it cannot
    %                    be written)
    %       Figure, Timings, Status, IsDirty, CanUndo, CanRedo
    %
    %   Events:
    %       Committed - "Use workflow" was pressed; the event data's Result
    %                   is result(WB)
    %
    %   Notes:
    %       eval(generateCode(WB)) with D in the workspace makes every
    %       current stage from Data to Model / Classification again
    %       (curated, cal, y, pca, ..., splits, recipe, selector, model,
    %       fitted, cv, each isequal to the stage; see
    %       WorkflowState/generateCode). The Diagnostics and Validation
    %       stages are recorded in the workflow but not rebuilt by the
    %       script: it notes them as comments (their own Copy as code
    %       writes their tables). A model chosen after its predictions of
    %       the test rows were seen is marked in the script; nothing is
    %       blocked. Diagnostics opens on the original data with
    %       Curation= (its flags keyed over the original data) and
    %       Model=, the workflow's unfitted model, which its
    %       cross-validation refits; Validation on the curated data with
    %       TestSeen= from the workflow and Curation= (its scan labels
    %       counted over the original data). A hand-off the workflow
    %       cannot store (an error in the status bar) leaves the window
    %       with its changes not handed back. Guide: docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       wb = patworks.app.Workbench(d, Visible="off");
    %       app = open(wb, "recipe");
    %       addStep(app, "SNV");
    %       commit(app);                 % the recipe is in the workflow
    %       disp(generateCode(wb))       % eval makes recipe (isequal to wb.Workflow.Recipe)
    %       close(wb)                    % closes the Preprocessing window too
    %
    %   See also patworks.app.WorkflowState, patworks.app.Data,
    %       patworks.app.Model, patworks.Curation

    properties (Dependent, SetAccess = private)
        Workflow     % The patworks.app.WorkflowState
        Proposal     % Curation proposal for "Review flags in Data" ([] = none)
        OpenStages   % Stages with an open window, in workflow order
        Script       % The script shown
    end

    properties (Constant)
        % The stages of the sidebar, in workflow order.
        StageKeys = ["data" "explore" "splits" "recipe" "selection" "model" "diagnostics" "validation"]
    end

    properties (Access = private)
        Registry = []             % stageRegistry(): one entry per stage
        Children = struct('Key', {}, 'Window', {}, 'App', {}, 'Stamps', {}, 'Listeners', {})
        ScriptText (1,1) string = ""
        ScriptProblem (1,1) string = ""
        UI = struct()
        Current (1,1) double = 1  % Stage row the keyboard acts on
        WindowCloseFcn = []       % The base close request (asks about own changes)
    end

    methods
        function obj = Workbench(data, options)
            arguments
                data = []
                options.Workflow {mustBeScalarOrEmpty} = []
                options.DataName {mustBeTextScalar} = ""
                options.Task {mustBeTextScalar, mustBeMember(options.Task, ["regression", "classification"])} = "regression"
                options.Response (1,1) {mustBeNumeric, mustBeInteger, mustBePositive} = 1
                options.Title {mustBeTextScalar} = "Workbench"
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            ws = options.Workflow;
            if ~isempty(ws)
                if ~(isa(ws, 'patworks.app.WorkflowState') && isscalar(ws))
                    error('patworks:app:Workflow', 'Workflow must be a patworks.app.WorkflowState.');
                end
                if ~isempty(data)
                    error('patworks:app:Workflow', 'Give the data or Workflow=, not both.');
                end
            else
                if isempty(data)
                    error('patworks:app:NoData', ...
                        'Give a patworks.SpectralData, or a patworks.app.WorkflowState as Workflow=.');
                end
                if ~(isa(data, 'patworks.SpectralData') && isscalar(data))
                    error('patworks:app:WorkbenchData', ...
                        'The workbench works on a patworks.SpectralData (wrap a matrix with patworks.SpectralData).');
                end
                name = string(options.DataName);
                if strlength(name) == 0
                    try
                        name = string(inputname(1));
                    catch
                        name = "";   % an expression: the default name
                    end
                end
                if strlength(name) == 0
                    name = "data";
                end
                ws = patworks.app.WorkflowState(data, DataName=name, Task=options.Task, ...
                    Response=options.Response);
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.Registry = stageRegistry();
            first = struct('Workflow', ws, 'Proposal', []);
            obj.apply(first);
            obj.State = first;

            obj.buildWindow(string(options.Title), PrimaryText="Use workflow", HelpTopic="APPS", ...
                Position=options.Position);
            try
                obj.buildControls();
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.showWindow(visible, started);
        end

        function delete(obj)
            %DELETE - Close the stage windows, then the workbench
            obj.closeChildren();
        end

        function close(obj)
            %CLOSE - Close the workbench and every stage window it opened
            %   CLOSE(WB) closes the open stage windows without asking
            %   (from code), deletes the workbench's listeners and closes
            %   the workbench. result(WB) and generateCode(WB) still work.
            if ~isvalid(obj)
                return
            end
            obj.closeChildren();
            close@patworks.app.internal.AppWindow(obj);
        end

        function value = get.Workflow(obj)
            value = obj.State.Workflow;
        end

        function value = get.Proposal(obj)
            % Given to reviewFlags (until Data hands back), else the flags
            % of the Diagnostics stage while that stage is current.
            value = obj.State.Proposal;
            if isempty(value)
                value = flagsProposal(obj.State.Workflow);
            end
        end

        function value = get.OpenStages(obj)
            keys = string({obj.Children.Key});
            value = obj.StageKeys(ismember(obj.StageKeys, keys));
        end

        function value = get.Script(obj)
            if obj.ScriptProblem ~= ""
                value = "% The script cannot be written: " + obj.ScriptProblem;
            else
                value = obj.ScriptText;
            end
        end

        function app = open(obj, stage, options)
            %open - Open the window of a stage on the current state
            %   APP = open(WB, STAGE) opens the window of STAGE ("data",
            %   "explore", "splits", "recipe", "selection", "model") with
            %   the stage's inputs from the workflow, and Restore= when that
            %   window set the stage before. Its stamps of the inputs are
            %   kept: when you press its primary button, the result is
            %   accepted with them (a stage whose inputs changed meanwhile
            %   is stale at once). APP = open(WB, "model", Window=W) opens
            %   "Model" or "Classification" (default: by the task). A stage
            %   whose window is open is not opened again: that window is
            %   brought to the front and returned. Stages that are not
            %   available yet raise patworks:app:NotAvailable.
            %
            %   See also window, clearStage
            arguments
                obj (1,1) patworks.app.Workbench
                stage {mustBeTextScalar}
                options.Window {mustBeTextScalar} = ""
            end
            obj.requireWindow();
            [k, windowName] = obj.resolve(stage, options.Window);
            entry = obj.Registry(k);
            index = obj.childIndex(entry.Key);
            if index > 0
                app = obj.Children(index).App;
                obj.focusChild(app);
                obj.setStatus(obj.Children(index).Window + " is already open for " + entry.Label + ...
                    ": brought to the front.");
                return
            end
            app = obj.launch(k, windowName, obj.Workflow);
        end

        function app = window(obj, stage)
            %window - The open window of a stage, or []
            %
            %   See also open, OpenStages
            arguments
                obj (1,1) patworks.app.Workbench
                stage {mustBeTextScalar}
            end
            k = obj.resolve(stage, "");
            index = obj.childIndex(obj.Registry(k).Key);
            app = [];
            if index > 0
                app = obj.Children(index).App;
            end
        end

        function clearStage(obj, stage)
            %clearStage - Forget a stage (undoable)
            %   clearStage(WB, STAGE) empties STAGE of the workflow
            %   (WorkflowState/clearStage); the stages that used it become
            %   stale. Clearing "data" removes the curation. Undo brings it
            %   back. An open window of the stage stays open.
            %
            %   See also open, undo
            arguments
                obj (1,1) patworks.app.Workbench
                stage {mustBeTextScalar}
            end
            obj.requireWindow();
            k = obj.resolve(stage, "");
            entry = obj.Registry(k);
            if ~entry.Available
                error('patworks:app:NotAvailable', '%s is not available yet: %s', entry.Label, entry.Reason);
            end
            candidate = obj.State;
            candidate.Workflow = candidate.Workflow.clearStage(entry.Stage);
            obj.transact("Cleared " + entry.Label, candidate);
        end

        function app = reviewFlags(obj, proposal)
            %reviewFlags - Review a curation proposal in the Data window
            %   APP = reviewFlags(WB, C) opens the Data window with the
            %   current curation merged with the proposal C: a
            %   patworks.Curation of the scans to leave out, with their
            %   reasons. Scans are keyed as patworks.Curation keys them,
            %   SampleID and Occurrence counted over the original data
            %   (WB.Workflow.Original), also when the curation has removed
            %   rows; a scan excluded already keeps its reason. Every
            %   proposed scan is shown excluded
            %   with its reason, for you to keep or take back. The workflow
            %   changes only when Data hands back. C is kept as WB.Proposal
            %   until Data hands back. reviewFlags(WB) uses WB.Proposal
            %   (patworks:app:NoProposal without one, and
            %   patworks:app:StaleProposal when the Diagnostics flags were
            %   made on inputs that have changed since). A proposal for
            %   other data raises patworks:app:Proposal. When Data is open
            %   already it is brought to the front instead.
            %
            %   See also patworks.Curation/excludeRows, open
            arguments
                obj (1,1) patworks.app.Workbench
                proposal = []
            end
            obj.requireWindow();
            given = ~isempty(proposal);
            if ~given
                proposal = obj.Proposal;
                if isempty(proposal) && hasFlags(obj.Workflow) && obj.Workflow.isStale("diagnostics")
                    error('patworks:app:StaleProposal', ['The Diagnostics flags were made on inputs ' ...
                        'that have changed since: reopen Diagnostics to flag the current data.']);
                end
            end
            if isempty(proposal)
                error('patworks:app:NoProposal', 'There is no curation proposal to review.');
            end
            if ~(isa(proposal, 'patworks.Curation') && isscalar(proposal))
                error('patworks:app:Proposal', 'The proposal must be a patworks.Curation.');
            end
            k = obj.resolve("data", "");
            index = obj.childIndex("data");
            if index > 0
                app = obj.Children(index).App;
                obj.focusChild(app);
                obj.setStatus("Data is open: hand it back or close it, then review the flags.");
                return
            end
            ws = obj.Workflow;
            merged = mergeProposal(ws, proposal);
            app = obj.launch(k, "Data", ws.setCuration(merged));
            if given
                % Kept until Data hands back, so the button reopens it (not
                % a change of the workflow: nothing to undo). The flags of
                % Diagnostics are not kept: they are offered only while
                % that stage is current.
                obj.State.Proposal = proposal;
                obj.draw();
            end
            obj.setStatus("Review the flags in Data: " + height(proposal.ExcludedSamples) + ...
                " flagged scan(s) shown excluded with their reasons.");
        end

        function value = overview(obj)
            %overview - The sidebar as a table
            %   T = overview(WB) has one row per stage: Stage, Label,
            %   Status ("not started", "done", "stale", "skipped" or "not
            %   available yet"), Summary and Window (the open window, or "").
            %
            %   See also WorkflowState/status
            arguments
                obj (1,1) patworks.app.Workbench
            end
            ws = obj.Workflow;
            count = numel(obj.Registry);
            [stages, labels, statuses, summaries, windows] = deal(strings(count, 1));
            for k = 1:count
                entry = obj.Registry(k);
                stages(k) = entry.Key;
                labels(k) = entry.Label;
                [statuses(k), summaries(k)] = obj.stageStatus(ws, k);
                index = obj.childIndex(entry.Key);
                if index > 0
                    windows(k) = obj.Children(index).Window;
                end
            end
            value = table(stages, labels, statuses, summaries, windows, ...
                'VariableNames', {'Stage', 'Label', 'Status', 'Summary', 'Window'});
        end

        function save(obj, file)
            %save - Save the workflow in a MAT file (WorkflowState/save)
            %
            %   See also load, patworks.app.WorkflowState.load
            arguments
                obj (1,1) patworks.app.Workbench
                file {mustBeTextScalar, mustBeNonzeroLengthText}
            end
            save(obj.Workflow, file);
            obj.setStatus("Saved the workflow in " + string(file) + ".");
        end

        function load(obj, file)
            %load - Open a workflow saved by save (undoable)
            %   load(WB, FILE) replaces the workflow by the one in FILE
            %   (patworks.app.WorkflowState.load). Close the stage windows
            %   first (patworks:app:WindowsOpen): they were opened on the
            %   workflow being replaced.
            %
            %   See also save
            arguments
                obj (1,1) patworks.app.Workbench
                file {mustBeTextScalar, mustBeNonzeroLengthText}
            end
            obj.requireWindow();
            if ~isempty(obj.Children)
                error('patworks:app:WindowsOpen', ...
                    'Close the open windows (%s) before opening another workflow.', ...
                    strjoin(string({obj.Children.Window}), ", "));
            end
            ws = patworks.app.WorkflowState.load(file);
            [~, name, extension] = fileparts(string(file));
            obj.transact("Opened the workflow " + name + extension, struct('Workflow', ws, 'Proposal', []));
        end

        function value = result(obj)
            %RESULT - The patworks.app.WorkflowState
            %
            %   See also generateCode
            value = obj.State.Workflow;
        end

        function code = generateCode(obj)
            %generateCode - The assembled script (WorkflowState/generateCode)
            %   CODE = generateCode(WB) reads the original data from the
            %   variable named WB.Workflow.DataName and makes every current
            %   stage from Data to Model / Classification again with public
            %   API calls; stale stages are comments, and the Diagnostics
            %   and Validation stages are noted as comments only.
            %
            %   See also patworks.app.WorkflowState/generateCode
            code = generateCode(obj.State.Workflow);
        end

        function names = dirtyWindows(obj)
            %dirtyWindows - The open stage windows with changes not handed back
            %   NAMES = dirtyWindows(WB): closing the workbench asks about
            %   these windows before closing them.
            names = strings(1, 0);
            for k = 1:numel(obj.Children)
                app = obj.Children(k).App;
                if isvalid(app) && ~app.IsClosed && app.IsDirty
                    names(end+1) = obj.Children(k).Window; %#ok<AGROW>
                end
            end
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Nothing is computed: the script of the candidate is written.
            if ~(isstruct(candidate) && isfield(candidate, 'Workflow') && ...
                    isa(candidate.Workflow, 'patworks.app.WorkflowState'))
                error('patworks:app:Workflow', 'The workbench state needs a WorkflowState.');
            end
            try
                code = generateCode(candidate.Workflow);
                problem = "";
            catch failure
                code = "";
                problem = string(failure.message);
            end
            obj.ScriptText = code;
            obj.ScriptProblem = problem;
        end

        function draw(obj)
            if ~isfield(obj.UI, 'Stages')
                return
            end
            T = patworks.app.internal.AppTheme;
            ws = obj.Workflow;
            for k = 1:numel(obj.Registry)
                entry = obj.Registry(k);
                ui = obj.UI.Stages{k};
                [status, summary] = obj.stageStatus(ws, k);
                index = obj.childIndex(entry.Key);
                text = status;
                if strlength(summary) > 0
                    text = text + " · " + summary;
                end
                if index > 0
                    text = text + " · " + obj.Children(index).Window + " open";
                end
                color = T.MutedText;
                if status == "stale"
                    color = T.Error;
                    text = text + " (its inputs changed: reopen it)";
                elseif status == "done"
                    color = T.Text;
                end
                set(ui.Status, 'Text', char(text), 'FontColor', color, 'Tooltip', char(text));
                for b = 1:numel(ui.Open)
                    set(ui.Open{b}, 'Enable', matlab.lang.OnOffSwitchState(entry.Available));
                end
                set(ui.Clear, 'Enable', matlab.lang.OnOffSwitchState(entry.Available && ...
                    ismember(status, ["done" "stale"])));
                background = T.Sidebar;
                if k == obj.Current
                    background = T.ListSelection;
                end
                set(ui.Block, 'BackgroundColor', background);
            end
            obj.phase("stages");
            proposal = obj.Proposal;
            hasProposal = ~isempty(proposal);
            obj.UI.Review.Enable = matlab.lang.OnOffSwitchState(hasProposal);
            if hasProposal
                obj.UI.Review.Tooltip = sprintf('Open Data with the %d flagged scan(s) shown excluded for review', ...
                    height(proposal.ExcludedSamples));
            elseif hasFlags(ws) && ws.isStale("diagnostics")
                obj.UI.Review.Tooltip = ['The Diagnostics flags were made on inputs that have ' ...
                    'changed since: reopen Diagnostics'];
            else
                obj.UI.Review.Tooltip = 'No proposal yet: Diagnostics proposes flags';
            end
            lines = cellstr(splitlines(obj.Script));
            if ~isequal(obj.UI.Script.Value, lines)
                obj.UI.Script.Value = lines;
            end
            obj.phase("script");
        end

        function navigate(obj, offset)
            % Arrow keys move the stage the keyboard acts on.
            target = min(numel(obj.Registry), max(1, obj.Current + offset));
            if target ~= obj.Current
                obj.Current = target;
                obj.draw();
                obj.setStatus("Stage " + obj.Registry(target).Label + ": Enter opens it.");
            end
        end

        function removeSelection(obj)
            % Delete clears the stage the keyboard is on (undoable).
            entry = obj.Registry(obj.Current);
            if entry.Available
                obj.clearStage(entry.Key);
            end
        end

        function keys = scriptAreaKeys(obj)
            % The stage keys (arrows, 1-8) still choose a stage while the
            % read-only script has focus; choosing changes no result.
            % Enter, Space and Delete stay the script's own.
            keys = ["uparrow" "downarrow" string(1:numel(obj.Registry))];
        end

        function tf = hasPlots(~)
            % No data plots: no Toolbar row in the help.
            tf = false;
        end

        function handled = onKey(obj, event)
            % Enter or Space opens the current stage; 1-8 pick a stage.
            handled = false;
            key = lower(string(event.Key));
            if ~isempty(event.Modifier)
                return
            end
            if ismember(key, ["return" "space"])
                entry = obj.Registry(obj.Current);
                if entry.Available
                    obj.open(entry.Key);
                end
                handled = true;
            elseif strlength(key) == 1 && any(key == string(1:numel(obj.Registry)))
                obj.navigate(double(key) - obj.Current);
                handled = true;
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo the last hand-off or clear"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓  or  1-8", "Choose a stage"; ...
                "Enter", "Open the stage (or bring its window to the front)"; ...
                "Delete", "Clear the stage"; ...
                "Ctrl+C", "Copy the script"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Open", "Open the stage's window on the current state"; ...
                "Clear", "Forget the stage (Undo brings it back)"; ...
                "Script", "Read-only: select and copy, or Copy as code"];
        end

        function text = describeResult(~, value)
            text = "the workflow (" + numel(value.staleStages()) + " stale stage(s))";
        end

        function tf = sameResult(~, a, b)
            % The workflow is the result; the proposal kept for review is not.
            tf = isequal(a.Workflow, b.Workflow);
        end
    end

    methods (Hidden)
        function onCascadeAnswer(obj, choice)
            % The answer to the close prompt about stage windows that hold
            % changes not handed back. "Close all" (1) closes them, then
            % asks about the workbench's own changes as its close button
            % does when no stage window holds any (the base close).
            if ~(choice == 1 && isvalid(obj))
                return
            end
            obj.closeChildren();
            if obj.hasWindow()
                obj.draw();
            end
            if isa(obj.WindowCloseFcn, 'function_handle') && obj.hasWindow()
                obj.WindowCloseFcn(obj.Figure, []);
            else
                obj.close();
            end
        end
    end

    methods (Access = private)
        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            side = obj.Layout.Sidebar;
            count = numel(obj.Registry);
            side.RowHeight = [repmat({'fit'}, 1, count), {T.HeadingHeight, T.RowHeight, T.RowHeight}];
            side.ColumnWidth = {'1x'};
            side.RowSpacing = 2;
            side.Scrollable = 'on';
            obj.UI.Stages = cell(1, count);
            for k = 1:count
                entry = obj.Registry(k);
                block = uigridlayout(side, [2 4], 'RowHeight', {T.RowHeight, 'fit'}, ...
                    'ColumnWidth', {'1x', 'fit', 'fit', 'fit'}, 'Padding', [4 3 4 3], ...
                    'RowSpacing', 2, 'ColumnSpacing', 4, 'BackgroundColor', T.Sidebar, ...
                    'Tag', char("Stage_" + entry.Key));
                block.Layout.Row = k;
                name = uilabel(block, 'Text', sprintf('%d  %s', k, entry.Label), 'FontName', T.FontName, ...
                    'FontWeight', 'bold', 'FontColor', T.Text, 'Tag', char("StageName_" + entry.Key));
                name.Layout.Row = 1;
                name.Layout.Column = 1;
                labels = entry.Buttons;
                buttons = cell(1, numel(labels));
                for b = 1:numel(labels)
                    windowName = entry.Windows(min(b, numel(entry.Windows)));
                    tip = "Open " + windowName + " on the current state";
                    if ~entry.Available
                        tip = entry.Reason;
                    end
                    buttons{b} = uibutton(block, 'Text', labels(b), 'FontSize', T.FontSize, ...
                        'Tag', char("Open_" + entry.Key + "_" + b), 'Tooltip', char(tip), ...
                        'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.openFromButton(k, windowName)));
                    buttons{b}.Layout.Row = 1;
                    buttons{b}.Layout.Column = 4 - numel(labels) + b - 1;
                end
                clearButton = uibutton(block, 'Text', 'Clear', 'FontSize', T.FontSize, ...
                    'Tag', char("Clear_" + entry.Key), 'Tooltip', 'Forget this stage (Undo brings it back)', ...
                    'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.clearStage(entry.Key)));
                clearButton.Layout.Row = 1;
                clearButton.Layout.Column = 4;
                status = uilabel(block, 'Text', '', 'FontName', T.FontName, 'FontSize', T.StatusFontSize, ...
                    'FontColor', T.MutedText, 'WordWrap', 'on', 'Tag', char("StageStatus_" + entry.Key));
                status.Layout.Row = 2;
                status.Layout.Column = [1 4];
                obj.UI.Stages{k} = struct('Block', block, 'Name', name, 'Open', {buttons}, ...
                    'Clear', clearButton, 'Status', status);
            end
            heading = T.heading(side, 'Flags and files');
            heading.Layout.Row = count + 1;
            obj.UI.Review = uibutton(side, 'Text', 'Review flags in Data', 'Tag', 'ReviewFlags', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.reviewFlags()));
            obj.UI.Review.Layout.Row = count + 2;
            files = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            files.Layout.Row = count + 3;
            uibutton(files, 'Text', 'Save…', 'Tag', 'SaveWorkflow', ...
                'Tooltip', 'Save the workflow in a MAT file', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.saveFromDialog()));
            uibutton(files, 'Text', 'Open…', 'Tag', 'LoadWorkflow', ...
                'Tooltip', 'Open a workflow saved before', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.loadFromDialog()));

            obj.UI.Script = uitextarea(obj.Layout.Plots, 'Editable', 'off', 'Value', {''}, ...
                'FontName', T.codeFont(), 'FontSize', T.CodeFontSize, 'FontColor', T.Text, ...
                'BackgroundColor', T.Background, 'Tag', 'Script', ...
                'Tooltip', 'The assembled script (read-only): Copy as code copies it');

            % The close button closes the stage windows too (asking first
            % about changes they did not hand back).
            obj.WindowCloseFcn = obj.Figure.CloseRequestFcn;
            obj.Figure.CloseRequestFcn = @(~, ~) obj.guarded(@() obj.requestWorkbenchClose());
        end

        function [k, windowName] = resolve(obj, stage, windowName)
            % Registry row of STAGE (a stage key, label or window name) and
            % the window to open there.
            stage = string(stage);
            windowName = string(windowName);
            keys = [obj.Registry.Key];
            k = find(strcmpi(keys, stage), 1);
            if isempty(k)
                for j = 1:numel(obj.Registry)
                    if any(strcmpi(obj.Registry(j).Windows, stage)) || strcmpi(obj.Registry(j).Label, stage)
                        k = j;
                        if strlength(windowName) == 0 && any(strcmpi(obj.Registry(j).Windows, stage))
                            windowName = obj.Registry(j).Windows(strcmpi(obj.Registry(j).Windows, stage));
                        end
                        break
                    end
                end
            end
            if isempty(k)
                error('patworks:app:UnknownStage', 'Unknown stage "%s"; use one of: %s.', ...
                    stage, strjoin(keys, ", "));
            end
            entry = obj.Registry(k);
            if nargout < 2
                return
            end
            if ~entry.Available
                error('patworks:app:NotAvailable', '%s is not available yet: %s', entry.Label, entry.Reason);
            end
            if strlength(windowName) == 0
                windowName = entry.Windows(1);
                if entry.Key == "model" && obj.Workflow.Task == "classification"
                    windowName = "Classification";
                end
            end
            match = strcmpi(entry.Windows, windowName);
            if ~any(match)
                error('patworks:app:UnknownWindow', 'The %s stage opens %s, not "%s".', ...
                    entry.Label, strjoin(entry.Windows, " or "), windowName);
            end
            windowName = entry.Windows(match);
        end

        function app = launch(obj, k, windowName, ws)
            % Open WINDOWNAME of stage K on the workflow WS, keep the
            % stamps of its inputs and listen for its hand-off and close.
            entry = obj.Registry(k);
            ticket = [];
            if entry.Stage ~= "data"
                ticket = inputStamps(obj.Workflow, entry.Stage);
            end
            restore = restoreFor(ws.Restores.(entry.Stage), windowName);
            common = {'Position', obj.childPosition(), 'Visible', obj.childVisible()};
            app = entry.Launch(ws, windowName, restore, common);
            key = entry.Key;
            listeners = {listener(app, 'Committed', @(~, event) obj.onCommitted(key, event)), ...
                listener(app.Figure, 'ObjectBeingDestroyed', @(~, ~) obj.onChildClosed(key))};
            obj.Children(end+1) = struct('Key', key, 'Window', windowName, 'App', app, ...
                'Stamps', ticket, 'Listeners', {listeners});
            obj.refreshView("Opened " + windowName);
            obj.focusChild(app);
        end

        function onCommitted(obj, key, event)
            % A stage window handed back: accept its result (undoable).
            if ~isvalid(obj) || obj.IsClosed
                return
            end
            try
                obj.acceptFrom(key, event.Result);
            catch problem
                % Not stored: the window keeps its changes (still not
                % handed back) and says why; the workbench says it too.
                index = obj.childIndex(key);
                if index > 0 && isvalid(obj.Children(index).App)
                    rejectHandOff(obj.Children(index).App, ...
                        "the workbench did not take it: " + string(problem.message));
                end
                obj.guarded(@() rethrow(problem));
            end
        end

        function acceptFrom(obj, key, result)
            index = obj.childIndex(key);
            if index == 0
                return
            end
            child = obj.Children(index);
            k = find([obj.Registry.Key] == key, 1);
            entry = obj.Registry(k);
            candidate = obj.State;
            [candidate.Workflow, stamps] = entry.Accept(candidate.Workflow, child.Window, result, child.Stamps);
            if key == "data"
                candidate.Proposal = [];   % reviewed: Data handed back
            end
            obj.transact("Accepted " + child.Window, candidate);
            % The window's ticket from now on: a stage it set for its own
            % hand-off (the splits it used) is one of its inputs, so a
            % second hand-off from the same window is current.
            obj.Children(index).Stamps = stamps;
            if candidate.Workflow.isStale(entry.Stage)
                obj.setStatus("Accepted " + child.Window + ", stale: its inputs changed while it was open. " + ...
                    "Reopen " + entry.Label + " to make it current.");
            end
        end

        function onChildClosed(obj, key)
            % A stage window was closed (or deleted): forget it.
            if ~isvalid(obj)
                return
            end
            index = obj.childIndex(key);
            if index == 0
                return
            end
            child = obj.Children(index);
            deleteListeners(child.Listeners);
            obj.Children(index) = [];
            if ~obj.IsClosed && obj.hasWindow()
                try
                    obj.refreshView(child.Window + " closed");
                catch
                    % Only the sidebar is out of date; the next update draws it.
                end
            end
        end

        function closeChildren(obj)
            % Close every stage window from code (no prompts) and delete
            % the listeners first, so no callback reaches the workbench.
            children = obj.Children;
            obj.Children = obj.Children([]);
            for k = 1:numel(children)
                deleteListeners(children(k).Listeners);
                app = children(k).App;
                if isvalid(app)
                    close(app);
                end
            end
        end

        function requestWorkbenchClose(obj)
            % The close button: ask about stage windows with changes not
            % handed back, then about the workbench's own (the base close).
            dirty = obj.dirtyWindows();
            if ~isempty(dirty) && obj.hasWindow() && logical(obj.Figure.Visible)
                uiconfirm(obj.Figure, sprintf(['%s: the last changes were not handed back. ' ...
                    'Close with the workbench anyway?'], strjoin(dirty, ", ")), 'Close', ...
                    'Options', {'Close all', 'Cancel'}, 'DefaultOption', 2, 'CancelOption', 2, ...
                    'Icon', 'warning', 'CloseFcn', @(~, event) obj.onCascadeAnswer(event.SelectedOptionIndex));
                return
            end
            if isa(obj.WindowCloseFcn, 'function_handle')
                obj.WindowCloseFcn(obj.Figure, []);
            else
                obj.close();
            end
        end

        function index = childIndex(obj, key)
            index = find(string({obj.Children.Key}) == key, 1);
            if isempty(index)
                index = 0;
            end
        end

        function focusChild(~, app)
            % Bring a visible stage window to the front.
            if isvalid(app) && ~isempty(app.Figure) && isvalid(app.Figure) && ...
                    strcmp(app.Figure.Visible, 'on')
                figure(app.Figure);
            end
        end

        function position = childPosition(obj)
            % Beside the sidebar, over the script, so the stages stay in
            % reach; never narrower than a window's sidebar and plots.
            position = [];
            if ~obj.hasWindow()
                return
            end
            T = patworks.app.internal.AppTheme;
            outer = obj.Figure.Position;
            width = max(outer(3) - T.SidebarWidth, T.SidebarWidth + T.MinPlotSize(1));
            left = outer(1) + T.SidebarWidth;
            screen = get(groot, 'ScreenSize');
            if numel(screen) == 4 && screen(3) >= 640 && left + width > screen(1) + screen(3)
                left = max(screen(1), screen(1) + screen(3) - width);
            end
            position = [left, outer(2), width, max(outer(4), T.MinPlotSize(2))];
        end

        function value = childVisible(obj)
            value = "off";
            if obj.hasWindow()
                value = string(obj.Figure.Visible);
            end
        end

        function [status, summary] = stageStatus(obj, ws, k)
            % Status and one-line summary of registry row K.
            entry = obj.Registry(k);
            summary = "";
            if ~entry.Available
                status = "not available yet";
                summary = entry.Reason;
                return
            end
            if isSet(ws, entry.Stage)
                status = ws.status(entry.Stage);
                if entry.Stage == "data"
                    status = "done";
                end
                summary = entry.Summary(ws);
                return
            end
            status = "not started";
            for j = k + 1:numel(obj.Registry)
                later = obj.Registry(j);
                if later.Available && isSet(ws, later.Stage)
                    status = "skipped";
                    return
                end
            end
        end

        function openFromButton(obj, k, windowName)
            obj.Current = k;
            obj.open(obj.Registry(k).Key, Window=windowName);
        end

        function saveFromDialog(obj)
            [file, folder] = uiputfile('*.mat', 'Save the workflow', 'workflow.mat');
            if isequal(file, 0)
                return
            end
            obj.save(fullfile(folder, file));
        end

        function loadFromDialog(obj)
            [file, folder] = uigetfile('*.mat', 'Open a saved workflow');
            if isequal(file, 0)
                return
            end
            obj.load(fullfile(folder, file));
        end
    end
end

% ---- the stage registry ------------------------------------------------------

function registry = stageRegistry()
    % One entry per stage of the sidebar, in workflow order. A stage plugs
    % in with one entry: Key, Label, Stage (the WorkflowState stage),
    % Windows (window class names in patworks.app), Buttons (one label per
    % window), Launch(WS, WINDOW, RESTORE, COMMON) -> the window opened on
    % the workflow WS, [WS, STAMPS] = Accept(WS, WINDOW, RESULT, STAMPS) ->
    % the workflow with the result stored, Summary(WS) -> one line, Available and
    % Reason (why it is not available yet). Accept also returns the
    % window's stamps for its next hand-off.
    registry = [ ...
        stageEntry("data", "Data", "data", "Data", "Open", @launchData, @acceptData, @dataSummary)
        stageEntry("explore", "Explore", "explore", "Explore", "Open", @launchExplore, @acceptResult, @exploreSummary)
        stageEntry("splits", "CV scheme", "splits", "CVScheme", "Open", @launchCVScheme, @acceptResult, @splitsSummary)
        stageEntry("recipe", "Preprocessing", "recipe", "Preprocessing", "Open", @launchPreprocessing, @acceptResult, @recipeSummary)
        stageEntry("selection", "Variable selection", "selection", "VariableSelection", "Open", ...
            @launchVariableSelection, @acceptWithSplits, @selectionSummary)
        stageEntry("model", "Model / Classification", "model", ["Model" "Classification"], ["Model" "Classify"], ...
            @launchModel, @acceptWithSplits, @modelSummary)
        stageEntry("diagnostics", "Diagnostics", "diagnostics", "Diagnostics", "Open", ...
            @launchDiagnostics, @acceptResult, @diagnosticsSummary)
        stageEntry("validation", "Validation", "validation", "Validation", "Open", ...
            @launchValidation, @acceptResult, @validationSummary)];
end

function entry = stageEntry(key, label, stage, windows, buttons, launch, accept, summary)
    entry = struct('Key', string(key), 'Label', string(label), 'Stage', string(stage), ...
        'Windows', string(windows), 'Buttons', string(buttons), 'Launch', launch, 'Accept', accept, ...
        'Summary', summary, 'Available', true, 'Reason', "");
end

function entry = unavailableEntry(key, label, reason)
    entry = struct('Key', string(key), 'Label', string(label), 'Stage', "", ...
        'Windows', string(label), 'Buttons', "Open", 'Launch', [], 'Accept', [], ...
        'Summary', [], 'Available', false, 'Reason', string(reason));
end

% ---- launching: the inputs of each stage --------------------------------------

function app = launchData(ws, ~, restore, common)
    % Data works on the original; the curation is the stage's own.
    if ~isempty(restore) && isfield(restore, 'State') && isstruct(restore.State) && ...
            isfield(restore.State, 'Curation') && ~isequal(restore.State.Curation, ws.Curation)
        restore = [];   % the curation changed since (cleared or undone)
    end
    app = patworks.app.Data(ws.Original, common{:}, Curation=ws.Curation, VariableName=ws.DataName, ...
        Restore=restore);
end

function app = launchExplore(ws, ~, restore, common)
    % The original and the curation, so a scan is keyed (SampleID,
    % Occurrence) over the original data, as patworks.Curation keys it.
    app = patworks.app.Explore(ws.Original, common{:}, Curation=ws.Curation, VariableName=ws.DataName, ...
        Restore=restore);
end

function app = launchCVScheme(ws, ~, restore, common)
    args = {};
    if isempty(restore) && ~isempty(ws.Splits) && isempty(ws.SplitsScheme) && ~ws.isStale("splits")
        args = {'Splits', ws.Splits};   % splits set as given: show them
    end
    app = patworks.app.CVScheme(ws.Data, args{:}, common{:}, VariableName="curated", Restore=restore);
end

function app = launchPreprocessing(ws, ~, restore, common)
    args = {};
    if ~isempty(ws.Recipe)
        args = {'Recipe', ws.Recipe};
    end
    app = patworks.app.Preprocessing(ws.Data, args{:}, common{:}, VariableName="curated", Restore=restore);
end

function app = launchVariableSelection(ws, ~, restore, common)
    args = [{'Recipe', ws.Recipe, 'Splits', ws.Splits}, responseArgs(ws)];
    app = patworks.app.VariableSelection(ws.Data, args{:}, common{:}, VariableName="curated", ...
        Restore=restore);
end

function app = launchModel(ws, windowName, restore, common)
    % The curated data is modelled; Curation= only names the scans as the
    % curation does (counted over the original data).
    args = {'Recipe', ws.modelRecipe(), 'Splits', ws.Splits, 'Curation', ws.Curation};
    if windowName == "Classification"
        app = patworks.app.Classification(ws.Data, args{:}, common{:}, VariableName="curated", ...
            Restore=restore);
    else
        args = [args, responseArgs(ws)];
        app = patworks.app.Model(ws.Data, args{:}, common{:}, VariableName="curated", Restore=restore);
    end
end

function app = launchDiagnostics(ws, ~, restore, common)
    % The fitted model on the original data with the curation, so its
    % flags are keyed over the original data (the workbench proposes the
    % flags alone; Data applies them). Model= is the workflow's unfitted
    % model, so its cross-validation refits that very model (any
    % estimator, every setting), and Recipe= is that model's own steps
    % before the estimator: the steps Fitted was fitted with, also when
    % the model stage is stale.
    fitted = requireFitted(ws, "Diagnostics");
    model = ws.Model;
    recipe = [];
    if isa(model, 'patworks.Pipeline') && numel(model.Steps) > 1
        recipe = patworks.Pipeline(model.Steps(1:end-1));
    end
    args = [{'Recipe', recipe, 'Splits', currentSplits(ws), 'Model', model}, responseArgs(ws)];
    app = patworks.app.Diagnostics(fitted, ws.Original, args{:}, common{:}, Curation=ws.Curation, ...
        VariableName=ws.DataName, FittedName="fitted", Restore=restore);
end

function app = launchValidation(ws, ~, restore, common)
    % The fitted model on the curated rows; TestSeen names the cohorts
    % seen before the model was chosen.
    fitted = requireFitted(ws, "Validation");
    args = responseArgs(ws);
    if ~isempty(ws.CV)
        args = [args, {'CV', ws.CV}];
    end
    % The model windows (and Validation) show every row that is not a
    % calibration row: a model chosen after that saw all those cohorts.
    seen = false;
    if ws.TestSeenAt > 0 && ws.ModelAcceptedAt >= ws.TestSeenAt
        [isCal, roles] = patworks.app.internal.calibrationRows(ws.Data, ...
            Purpose="the model was fitted on those rows");
        cohorts = unique(roles(~isCal), 'stable');
        if ~isempty(cohorts)
            seen = reshape(cohorts, 1, []);
        end
    end
    % Curation= only names the scans (counted over the original data).
    app = patworks.app.Validation(fitted, ws.Data, args{:}, common{:}, TestSeen=seen, ...
        Curation=ws.Curation, VariableName="curated", FittedName="fitted", Restore=restore);
end

function fitted = requireFitted(ws, windowName)
    fitted = ws.Fitted;
    if isempty(fitted)
        error('patworks:app:NoModel', '%s looks at a fitted model: set the Model / Classification stage first.', ...
            windowName);
    end
end

function splits = currentSplits(ws)
    % The workflow's splits; [] (the window's default design) when there
    % are none or they were made on other rows. (Variable selection and
    % the model windows always get ws.Splits: accept checks them.)
    splits = [];
    if ~isempty(ws.Splits) && ~ws.isStale("splits")
        splits = ws.Splits;
    end
end

function args = responseArgs(ws)
    args = {};
    if ws.Task == "regression" && ws.Response ~= 1
        args = {'Response', ws.Response};
    end
end

function restore = restoreFor(restore, windowName)
    % The stage's Restore when it comes from WINDOWNAME, else [].
    if isempty(restore) || ~isstruct(restore) || ~isfield(restore, 'Window') || ...
            string(restore.Window) ~= "patworks.app." + windowName
        restore = [];
    end
end

% ---- accepting: the hand-off of each stage ------------------------------------

function [ws, stamps] = acceptData(ws, ~, result, stamps)
    ws = ws.accept("Data", result);
end

function [ws, stamps] = acceptResult(ws, windowName, result, stamps)
    ws = ws.accept(windowName, result, InputStamps=stamps);
end

function [ws, stamps] = acceptWithSplits(ws, windowName, result, stamps)
    % Variable selection, Model and Classification cross-validate. With no
    % splits stage yet, the splits the window showed and used become the
    % splits stage (as the default design when they are that design), so
    % the script can make them; the window's stamps then take the new
    % splits when nothing else changed while it was open, and STAMPS (the
    % window's ticket from then on) keeps them.
    undecided = windowName == "VariableSelection" && isstruct(result) && isfield(result, 'Decision') && ...
        string(result.Decision) == "none";   % no stage is set: nothing to adopt
    if ~undecided && isempty(ws.Splits) && isstruct(result) && isfield(result, 'Splits') && ~isempty(result.Splits)
        stage = "selection";
        if windowName ~= "VariableSelection"
            stage = "model";
        end
        % The splits become the ones the window used, so only its other
        % inputs need to be those it was opened on (a splits stage set,
        % cleared or undone meanwhile does not matter).
        unchanged = isequal(withoutSplits(stamps), withoutSplits(ws.inputStamps(stage)));
        task = ws.Task;
        if windowName == "Classification"
            task = "classification";
        elseif windowName == "Model"
            task = "regression";
        end
        design = [];
        try
            design = useDefaultSplits(ws.setTask(task));
        catch
            % No default design here (too few rows or classes): as given.
        end
        if ~isempty(design) && isequaln(design.Splits, result.Splits)
            ws = ws.setSplits(result.Splits, Scheme=design.SplitsScheme);
        else
            ws = ws.setSplits(result.Splits);
        end
        if unchanged
            stamps = ws.inputStamps(stage);
        end
    end
    ws = ws.accept(windowName, result, InputStamps=stamps);
end

function stamps = withoutSplits(stamps)
    if isstruct(stamps) && isfield(stamps, 'splits')
        stamps = rmfield(stamps, 'splits');
    end
end

function tf = hasFlags(ws)
    % The Diagnostics stage holds flagged scans.
    value = ws.Diagnostics;
    tf = isstruct(value) && isscalar(value) && isfield(value, 'Flags') && istable(value.Flags) && ...
        height(value.Flags) > 0;
end

function proposal = flagsProposal(ws)
    % The scans the Diagnostics stage flagged, with their reasons, as a
    % patworks.Curation keyed over the original data (SampleID and
    % Occurrence, as Diagnostics names them when opened with Curation=);
    % [] when there are none or the stage is stale. Only the flags: the
    % curation Diagnostics was opened with is not in it, so a scan taken
    % back in Data since is never proposed again.
    proposal = [];
    if ~hasFlags(ws) || ws.isStale("diagnostics")
        return
    end
    flags = ws.Diagnostics.Flags;
    proposal = patworks.Curation().excludeSamples(string(flags.SampleID), ...
        Occurrence=double(flags.Occurrence), Reason=string(flags.Reason));
end

function merged = mergeProposal(ws, proposal)
    % The current curation with the scans and ranges of PROPOSAL added.
    % Scans are keyed as patworks.Curation keys them: SampleID and its
    % Occurrence counted over the original data, also when the curation
    % has removed rows. A scan the curation excludes already keeps its
    % reason.
    try
        proposal.keepRows(ws.Original);
    catch failure
        error('patworks:app:Proposal', ...
            'The proposal does not name scans of the original data (%s).', failure.message);
    end
    merged = ws.Curation;
    samples = proposal.ExcludedSamples;
    for k = 1:height(samples)
        done = merged.ExcludedSamples;
        if any(done.SampleID == samples.SampleID(k) & done.Occurrence == samples.Occurrence(k))
            continue
        end
        merged = merged.excludeSamples(samples.SampleID(k), Occurrence=samples.Occurrence(k), ...
            Reason=samples.Reason(k));
    end
    for k = 1:size(proposal.ExcludedRanges, 1)
        merged = merged.excludeRange(proposal.ExcludedRanges(k, 1), proposal.ExcludedRanges(k, 2));
    end
end

% ---- summaries -----------------------------------------------------------------

function tf = isSet(ws, stage)
    % The stage holds a decision (Data: a curation, or a Data result).
    if stage == "data"
        tf = ~isequal(ws.Curation, patworks.Curation()) || ~isempty(ws.Restores.data);
    else
        tf = ws.status(stage) ~= "empty";
    end
end

function text = dataSummary(ws)
    curation = ws.Curation;
    data = ws.Data;
    text = sprintf('%d excluded · %d cut · %d of %d spectra, %d of %d variables', ...
        height(curation.ExcludedSamples), size(curation.ExcludedRanges, 1), data.NumSamples, ...
        ws.Original.NumSamples, data.NumVariables, ws.Original.NumVariables);
    text = string(text);
end

function text = exploreSummary(ws)
    explored = ws.Explore;
    text = "PCA";
    if isstruct(explored) && isfield(explored, 'PCA') && ~isempty(explored.PCA)
        pca = explored.PCA;
        if isa(pca, 'patworks.Pipeline')
            pca = pca.Steps{end};
        end
        % The latent model Explore handed back: PCA, RotatedPCA or SparsePCA.
        [name, prefix] = deal("PCA", "PC");
        if isa(pca, 'patworks.decomposition.RotatedPCA')
            [name, prefix] = deal("Rotated PCA", "RC");
        elseif isa(pca, 'patworks.decomposition.SparsePCA')
            [name, prefix] = deal("Sparse PCA", "SPC");
        end
        text = name;
        if isprop(pca, 'NumComponents') && isnumeric(pca.NumComponents) && isscalar(pca.NumComponents)
            text = sprintf("%s %d %s", name, pca.NumComponents, prefix);
        end
    end
    if isstruct(explored) && isfield(explored, 'Samples') && istable(explored.Samples)
        text = text + " · " + height(explored.Samples) + " selected";
    end
end

function text = splitsSummary(ws)
    count = numel(ws.Splits);
    scheme = ws.SplitsScheme;
    if isstruct(scheme) && isfield(scheme, 'Method')
        text = string(scheme.Method) + " · " + count + " splits";
        if isfield(scheme, 'Groups')
            text = text + " · grouped";
        end
        if isfield(scheme, 'Labels')
            text = text + " · by class";
        end
    else
        text = count + " splits, as given";
    end
end

function text = recipeSummary(ws)
    if isempty(ws.Recipe)
        text = "no preprocessing";
        return
    end
    names = cellfun(@shortName, ws.Recipe.Steps, 'UniformOutput', false);
    text = strjoin(string(names), " → ");
end

function text = selectionSummary(ws)
    selection = ws.Selection;
    switch selection.Kind
        case "none"
            text = "none (decided against a selection)";
        case "ranges"
            text = size(selection.Ranges, 1) + " range(s) kept";
        otherwise
            text = shortName(selection.Step) + ", refitted in every fold";
    end
end

function text = modelSummary(ws)
    model = ws.Model;
    last = model;
    if isa(model, 'patworks.Pipeline') && ~isempty(model.Steps)
        last = model.Steps{end};
    end
    text = shortName(last);
    if isprop(last, 'NumComponents') && isnumeric(last.NumComponents) && isscalar(last.NumComponents)
        text = text + " " + last.NumComponents + " LV";
    end
    cv = ws.CV;
    if isstruct(cv) && isfield(cv, 'Score') && isnumeric(cv.Score) && isscalar(cv.Score)
        scoring = "score";
        if isfield(cv, 'Scoring') && (isstring(cv.Scoring) || ischar(cv.Scoring))
            scoring = string(cv.Scoring);
        end
        text = text + " · CV " + scoring + " " + string(sprintf('%.3g', cv.Score));
    end
    if ws.TestSeenAt > 0 && ws.ModelAcceptedAt >= ws.TestSeenAt
        text = text + " · chosen after the test rows were seen";
    end
end

function text = diagnosticsSummary(ws)
    value = ws.Diagnostics;
    count = 0;
    if isstruct(value) && isfield(value, 'Flags') && istable(value.Flags)
        count = height(value.Flags);
    end
    text = count + " scan(s) flagged";
    if count > 0
        text = text + " · Review flags in Data to decide";
    end
end

function text = validationSummary(ws)
    value = ws.Validation;
    text = "statistics";
    if isstruct(value) && isfield(value, 'Statistics') && istable(value.Statistics) && ...
            ismember('Cohort', value.Statistics.Properties.VariableNames)
        text = "statistics: " + strjoin(string(value.Statistics.Cohort).', ", ");
    end
end

function name = shortName(value)
    parts = split(string(class(value)), ".");
    name = parts(end);
end

function deleteListeners(listeners)
    for k = 1:numel(listeners)
        if isvalid(listeners{k})
            delete(listeners{k});
        end
    end
end
