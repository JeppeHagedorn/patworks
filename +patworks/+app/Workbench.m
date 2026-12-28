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
    %   The main area has two tabs. Summary (shown first) gives each
    %   stage's key outputs as stored in the workflow: the data size,
    %   exclusions and cuts, the splits, the recipe, the model with its
    %   chosen tuning value, RMSEC, RMSECV and RMSEP and their RPDC, RPDCV
    %   and RPDP (always as SD/RMSE), a small CV curve
    %   and predicted-vs-reference plot (drawn from the stored CV, made
    %   only when there is a model), the flags of Diagnostics and the
    %   Validation statistics; a stale stage is in coral ("reopen it to
    %   update"). Script is the assembled script, read-only:
    %   generateCode(WB).
    %
    %   WB = patworks.app.Workbench() opens an empty workbench: Import…
    %   (importData) reads spectra from a file and starts the workflow on
    %   them; the script then begins with that patworks.io call.
    %
    %   Compare (on the Model / Classification row) cross-validates
    %   preprocessing recipes x models on the workflow's splits; the
    %   candidate it hands back sets two stages at once, the recipe and
    %   the model (one undoable step). It is off, with the reason in its
    %   tooltip, for a classification task or when the Variable selection
    %   stage holds a selector (Compare puts each recipe straight before
    %   the model). Its Restore is kept with the model stage, so Compare
    %   reopens as it was while the Preprocessing window reopens on the
    %   recipe alone.
    %
    %   Predict new data… (openPredict) applies the workflow's fitted
    %   regression model to new spectra in patworks.app.Predict, with
    %   the calibration rows and the CV of the model stage for the T², Q,
    %   range and chart checks. New data come from a file read with
    %   patworks.io, as Import… reads it, or from a SpectralData. Predict
    %   is not a stage: what it shows is not stored in the workflow and is
    %   not in the script (its own Copy as code writes it).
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
    %       Workflow - a patworks.app.WorkflowState to open (instead of D;
    %                  neither: an empty workbench, see importData)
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
    %                         last two need a fitted model; W "Model",
    %                         "Classification" or "Compare" for
    %                         the model stage, default by the task) and
    %                         return it; an open one is brought to the front
    %       openPredict(WB, NEWDATA) - open patworks.app.Predict on the
    %                         workflow's fitted regression model and
    %                         NEWDATA (a patworks.SpectralData or a file
    %                         name read with patworks.io); Reference=
    %                         (default "auto": the modelled response of
    %                         NEWDATA when it has it) and Order= as for
    %                         Predict
    %       clearStage(WB, STAGE)  - forget a stage (undoable)
    %       reviewFlags(WB, C)     - open Data with the current curation
    %                         merged with the proposal C (a patworks.Curation
    %                         keyed on the original data, e.g. from
    %                         Diagnostics); nothing changes until Data hands
    %                         back
    %       window(WB, STAGE)      - the open window of STAGE, or []
    %       overview(WB)           - the sidebar as a table
    %       summary(WB)            - the Summary tab as a table (Details:
    %                         each stage's outputs)
    %       showView(WB, V)        - show "summary" or "script"
    %       importData(WB, FILE, ...) - read FILE with patworks.io and
    %                         start the workflow on it (undoable; options
    %                         of WorkflowState.fromFile, e.g.
    %                         ResponseColumns=)
    %       save(WB, FILE), load(WB, FILE) - the WorkflowState in a MAT file
    %       undo(WB), redo(WB)     - step through hand-offs and clears
    %       result(WB)             - the patworks.app.WorkflowState ([]
    %                         before any data)
    %       generateCode(WB)       - the assembled script
    %       commit(WB), close(WB)
    %
    %   Properties:
    %       Workflow   - the patworks.app.WorkflowState ([] before any data)
    %       Proposal   - the curation proposal "Review flags in Data" uses:
    %                    the one last given to reviewFlags until Data hands
    %                    back, else the scans the Diagnostics stage flagged,
    %                    with their reasons, while that stage is not stale
    %                    ([] none). Only the flags: the exclusions the
    %                    curation had when Diagnostics opened are not in it
    %       OpenStages - the stages with an open window, in workflow order
    %       Script     - the script shown (generateCode, or why it cannot
    %                    be written)
    %       View       - the main area shown: "summary" or "script"
    %       Figure, Timings, Status, IsDirty, CanUndo, CanRedo
    %
    %   Events:
    %       Committed - "Use workflow" was pressed; the event data's Result
    %                   is result(WB)
    %
    %   Notes:
    %       eval(generateCode(WB)) with D in the workspace (after
    %       importData: with the file in place) makes every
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
        View         % The main area shown: "summary" or "script"
    end

    properties (Constant)
        % The stages of the sidebar, in workflow order.
        StageKeys = ["data" "explore" "splits" "recipe" "selection" "model" "diagnostics" "validation"]
    end

    properties (SetAccess = private, Hidden)
        PlotsSeconds = []         % Time to draw the Summary plots after the first frame
    end

    properties (Access = private)
        Registry = []             % stageRegistry(): one entry per stage
        Children = struct('Key', {}, 'Window', {}, 'App', {}, 'Stamps', {}, 'Origin', {}, 'Listeners', {})
        LastOrigin (1,1) double = 1   % Origin of the latest imported or opened workflow
        ScriptText (1,1) string = ""
        ScriptProblem (1,1) string = ""
        UI = struct()
        Current (1,1) double = 1  % Stage row the keyboard acts on
        WindowCloseFcn = []       % The base close request (asks about own changes)
        SummaryKey = []           % What the Summary plots show (summaryPlotKey and the curve)
        Opening (1,1) logical = false       % The first frame is being drawn
        PlotsPending (1,1) logical = false  % Summary plots left out of the first frame
        PlotTimer = []            % Draws them just after the window shows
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
                    ws = [];   % opens empty: Import… reads a file
                elseif ~(isa(data, 'patworks.SpectralData') && isscalar(data))
                    error('patworks:app:WorkbenchData', ...
                        'The workbench works on a patworks.SpectralData (wrap a matrix with patworks.SpectralData).');
                else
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
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.Registry = stageRegistry();
            % Origin numbers the workflow a state descends from: import and
            % load start a new one, so a window opened on one cannot hand
            % back into another that undo or redo brought back.
            first = struct('Workflow', ws, 'Proposal', [], 'Origin', 1);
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
            obj.Opening = true;
            obj.showWindow(visible, started);
            obj.Opening = false;
            if isempty(ws)
                obj.setStatus("No data yet: press Import… to read spectra from a file.");
            end
            if obj.PlotsPending
                obj.startPlotTimer(0.05);
            end
        end

        function delete(obj)
            %DELETE - Close the stage windows, then the workbench
            obj.stopPlotTimer();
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
            obj.stopPlotTimer();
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
            if isempty(value) && ~isempty(obj.State.Workflow)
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

        function value = get.View(obj)
            value = "summary";
            if isfield(obj.UI, 'Tabs') && isvalid(obj.UI.Tabs) && obj.UI.Tabs.SelectedTab == obj.UI.ScriptTab
                value = "script";
            end
        end

        function showView(obj, view)
            %showView - Show the Summary or the Script in the main area
            %   showView(WB, "summary") shows each stage's outputs (the
            %   default); showView(WB, "script") the assembled script. The
            %   tabs above the main area do the same.
            %
            %   See also summary, generateCode
            arguments
                obj (1,1) patworks.app.Workbench
                view {mustBeTextScalar, mustBeMember(view, ["summary" "script"])}
            end
            obj.requireWindow();
            tab = obj.UI.SummaryTab;
            if view == "script"
                tab = obj.UI.ScriptTab;
            end
            if obj.UI.Tabs.SelectedTab ~= tab
                obj.UI.Tabs.SelectedTab = tab;
                obj.onTabChanged();
            end
        end

        function app = openPredict(obj, newData, options)
            %openPredict - Apply the workflow's model to new data in the Predict window
            %   APP = openPredict(WB, NEWDATA) opens patworks.app.Predict
            %   with the fitted model of the model stage, the calibration
            %   rows it was fitted on (WB.Workflow.Calibration), its
            %   response and the CV of the stage. NEWDATA is a
            %   patworks.SpectralData, or the name of a file read as
            %   Import… reads one (WorkflowState.fromFile: patworks.io,
            %   numeric table columns besides the spectra as responses;
            %   a file of the same type as the imported one is read with
            %   its Method, AxisName and AxisUnits). The axis ranges cut
            %   in the Data stage are cut from NEWDATA too (the model was
            %   fitted without them; a numeric matrix as wide as the
            %   original data is cut by the original axis); the excluded
            %   samples are rows of the calibration data and are not.
            %   Predict… in the sidebar picks the file with a dialog (a
            %   visible window only). The model stage must hold a current
            %   regression model (patworks:app:NoModel,
            %   patworks:app:NotAvailable when stale, patworks:app:Task for
            %   a classifier). Nothing is stored in the workflow; one
            %   Predict window is open at a time (patworks:app:WindowsOpen).
            %
            %   Options:
            %       Reference - reference values of the new rows, [] for
            %                   none, or "auto" (default): NEWDATA's
            %                   response of the same name as the modelled
            %                   one; only when the responses of the data
            %                   or of NEWDATA have no names (the defaults
            %                   y, y1, y2, ...), the same column when
            %                   NEWDATA has as many responses as the data.
            %                   A named response that NEWDATA lacks gives
            %                   no reference (the status line says so)
            %       Order     - as Order= of patworks.app.Predict
            %
            %   See also patworks.app.Predict, importData
            arguments
                obj (1,1) patworks.app.Workbench
                newData
                options.Reference = "auto"
                options.Order = []
            end
            obj.requireWindow();
            obj.requireData();
            ws = obj.Workflow;
            if ws.Task ~= "regression"
                error('patworks:app:Task', ['Predict applies a regression model: the task is ' ...
                    'classification (use Validation for a classifier).']);
            end
            requireFitted(ws, "Predict");
            if ws.isStale("model")
                error('patworks:app:NotAvailable', ['The model stage is stale: reopen Model so that ' ...
                    'the model fits the current calibration rows, then predict.']);
            end
            index = obj.childIndex("predict");
            if index > 0
                error('patworks:app:WindowsOpen', ...
                    'Predict is open: close it before predicting other data.');
            end
            if (ischar(newData) || isstring(newData)) && isscalar(string(newData))
                readArgs = sourceOptionsFor(ws, newData);
                newData = patworks.app.WorkflowState.fromFile(newData, readArgs{:}).Original;
            end
            [newData, cut] = curatedColumns(ws, newData);
            reference = options.Reference;
            noReference = false;
            if (ischar(reference) || isstring(reference)) && isequal(string(reference), "auto")
                [reference, noReference] = referenceFor(ws, newData);
            end
            args = {'Calibration', ws.Calibration, 'Response', ws.Response};
            if ~isempty(ws.CV)
                args = [args, {'CV', ws.CV}];
            end
            if ~isempty(reference)
                args = [args, {'Reference', reference}];
            end
            if ~isempty(options.Order)
                args = [args, {'Order', options.Order}];
            end
            variableName = "newData";
            if cut
                variableName = "newDataCurated";   % newData without the cut ranges
            end
            app = patworks.app.Predict(ws.Fitted, newData, args{:}, 'Position', obj.childPosition(), ...
                'Visible', obj.childVisible(), 'VariableName', variableName, 'FittedName', "fitted", ...
                'CalibrationName', "cal");
            listeners = {listener(app, 'Committed', @(~, event) obj.onCommitted("predict", event)), ...
                listener(app.Figure, 'ObjectBeingDestroyed', @(~, ~) obj.onChildClosed("predict"))};
            % Predict's ticket: the model stamp it applies (see
            % closeOutdatedPredict).
            obj.Children(end+1) = struct('Key', "predict", 'Window', "Predict", 'App', app, ...
                'Stamps', struct('model', ws.Stamps.model), 'Origin', obj.State.Origin, ...
                'Listeners', {listeners});
            obj.refreshView("Opened Predict");
            if noReference
                obj.setStatus("Opened Predict without references: the new data has no response named " + ...
                    string(ws.Original.ResponseNames(ws.Response)) + " (pass Reference= to give them).");
            end
            obj.focusChild(app);
        end

        function value = summary(obj)
            %summary - The outputs of every stage, as the Summary tab shows them
            %   T = summary(WB) has one row per stage: Stage, Label, Status
            %   (as overview) and Details, a string array of the stage's
            %   key outputs read from the workflow (nothing is fitted or
            %   predicted):
            %   the data size, exclusions and cuts; the splits design; the
            %   recipe steps; the model, its chosen tuning value, RMSEC,
            %   RMSECV and RMSEP when they are stored (the curve the Model
            %   window handed back, the CV and the Validation statistics),
            %   and RPDC, RPDCV and RPDP (SD/RMSE: reference SD over the
            %   RMSE of the same rows) from the Validation statistics and
            %   the stored CV pairs;
            %   the flags of Diagnostics and the cohorts of Validation. A
            %   stale stage's Details end with "stale: its inputs changed,
            %   reopen it to update".
            %
            %   See also overview
            arguments
                obj (1,1) patworks.app.Workbench
            end
            value = overview(obj);
            ws = obj.Workflow;
            details = cell(height(value), 1);
            for k = 1:height(value)
                details{k} = stageDetails(ws, value.Stage(k), value.Status(k));
            end
            value.Details = details;
            value.Window = [];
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
            %   "Model", "Classification" or "Compare" (default: by the
            %   task; Compare is regression only and needs a workflow
            %   without a variable selector, else
            %   patworks:app:NotAvailable). A stage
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
            obj.requireData();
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
            obj.requireData();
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
            obj.requireData();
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
            obj.LastOrigin = obj.LastOrigin + 1;
            obj.transact("Opened the workflow " + name + extension, ...
                struct('Workflow', ws, 'Proposal', [], 'Origin', obj.LastOrigin));
        end

        function importData(obj, file, options)
            %importData - Start the workflow on the spectra of a file (undoable)
            %   importData(WB, FILE) reads FILE with patworks.io
            %   (WorkflowState.fromFile: importSpectra, or readTable for a
            %   tidy table with options) and starts a new workflow on it,
            %   replacing the current one; undo brings the old one back.
            %   The script then begins with the same reader call, so
            %   eval(generateCode(WB)) reads the file again and makes every
            %   stage from it. Close the stage windows first
            %   (patworks:app:WindowsOpen). Import… in the sidebar picks
            %   FILE with a dialog and, for a tidy table with numeric
            %   columns besides the spectra, asks whether they are the
            %   responses.
            %
            %   Options (WorkflowState.fromFile): ResponseColumns (names,
            %   or "auto"), AxisName, AxisUnits, Method, DataName, Task,
            %   Response
            %
            %   See also patworks.app.WorkflowState.fromFile,
            %       patworks.io.importSpectra, patworks.io.readTable
            arguments
                obj (1,1) patworks.app.Workbench
                file {mustBeTextScalar, mustBeNonzeroLengthText}
                options.ResponseColumns {mustBeA(options.ResponseColumns, ["string" "char" "cell" "double"])} = []
                options.AxisName {mustBeTextScalar} = ""
                options.AxisUnits {mustBeTextScalar} = ""
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ...
                    ["auto", "jcamp", "spc", "opus", "mrspectra", "table", "text"])} = "auto"
                options.DataName {mustBeTextScalar} = ""
                options.Task {mustBeTextScalar, mustBeMember(options.Task, ["regression", "classification"])} = "regression"
                options.Response (1,1) {mustBeNumeric, mustBeInteger, mustBePositive} = 1
            end
            obj.requireWindow();
            if ~isempty(obj.Children)
                error('patworks:app:WindowsOpen', ...
                    'Close the open windows (%s) before importing other data.', ...
                    strjoin(string({obj.Children.Window}), ", "));
            end
            args = namedArguments(options);
            ws = patworks.app.WorkflowState.fromFile(file, args{:});
            [~, name, extension] = fileparts(string(file));
            obj.Current = 1;
            obj.LastOrigin = obj.LastOrigin + 1;
            obj.transact("Imported " + name + extension, ...
                struct('Workflow', ws, 'Proposal', [], 'Origin', obj.LastOrigin));
            data = ws.Original;
            text = sprintf('Imported %s: %d spectra × %d variables', name + extension, ...
                data.NumSamples, data.NumVariables);
            if ~isempty(data.Y)
                text = text + ", responses " + strjoin(string(data.ResponseNames), ", ");
            else
                text = text + ", no responses (Y)";
            end
            obj.setStatus(text + ". Open Data to curate it.");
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
            %   variable named WB.Workflow.DataName (or from its file, after
            %   importData) and makes every current
            %   stage from Data to Model / Classification again with public
            %   API calls; stale stages are comments, and the Diagnostics
            %   and Validation stages are noted as comments only. Before
            %   any data it is a comment.
            %
            %   See also patworks.app.WorkflowState/generateCode
            if isempty(obj.State.Workflow)
                code = noDataScript();
                return
            end
            code = generateCode(obj.State.Workflow);
        end

        function names = dirtyWindows(obj)
            %dirtyWindows - The open stage windows with changes not handed back
            %   NAMES = dirtyWindows(WB): closing the workbench asks about
            %   these windows before closing them.
            %   Predict is not among them: its hand-off stores nothing.
            names = strings(1, 0);
            for k = 1:numel(obj.Children)
                app = obj.Children(k).App;
                if obj.Children(k).Key ~= "predict" && isvalid(app) && ~app.IsClosed && app.IsDirty
                    names(end+1) = obj.Children(k).Window; %#ok<AGROW>
                end
            end
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Nothing is computed: the script of the candidate is written.
            if ~(isstruct(candidate) && isfield(candidate, 'Workflow') && ...
                    (isa(candidate.Workflow, 'patworks.app.WorkflowState') || isempty(candidate.Workflow)))
                error('patworks:app:Workflow', 'The workbench state needs a WorkflowState.');
            end
            problem = "";
            if isempty(candidate.Workflow)
                code = noDataScript();
            else
                try
                    code = generateCode(candidate.Workflow);
                catch failure
                    code = "";
                    problem = string(failure.message);
                end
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
            hasData = ~isempty(ws);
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
                available = entry.Available && hasData;
                for b = 1:numel(ui.Open)
                    reason = "";
                    if available
                        reason = windowReason(ws, entry.Windows(min(b, numel(entry.Windows))));
                    end
                    tip = ui.Tips(b);
                    if reason ~= ""
                        tip = reason;
                    end
                    set(ui.Open{b}, 'Enable', matlab.lang.OnOffSwitchState(available && reason == ""), ...
                        'Tooltip', char(tip));
                end
                set(ui.Clear, 'Enable', matlab.lang.OnOffSwitchState(available && ...
                    ismember(status, ["done" "stale"])));
                background = T.Sidebar;
                if k == obj.Current
                    background = T.ListSelection;
                end
                set([ui.Name, ui.Status], 'BackgroundColor', background);
            end
            obj.phase("stages");
            proposal = obj.Proposal;
            hasProposal = ~isempty(proposal);
            obj.UI.Review.Enable = matlab.lang.OnOffSwitchState(hasProposal);
            obj.UI.Save.Enable = matlab.lang.OnOffSwitchState(hasData);
            reason = predictReason(ws);
            tip = "Apply the fitted model to new spectra from a file (Predict: T², Q, range and chart checks)";
            if reason ~= ""
                tip = reason;
            end
            set(obj.UI.Predict, 'Enable', matlab.lang.OnOffSwitchState(reason == ""), 'Tooltip', char(tip));
            if hasProposal
                obj.UI.Review.Tooltip = sprintf('Open Data with the %d flagged scan(s) shown excluded for review', ...
                    height(proposal.ExcludedSamples));
            elseif hasData && hasFlags(ws) && ws.isStale("diagnostics")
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
            obj.drawSummary();
            obj.phase("summary");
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
            if entry.Available && ~isempty(obj.Workflow)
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
                if entry.Available && ~isempty(obj.Workflow)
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
                "Import…", "Start the workflow on the spectra of a file"; ...
                "Compare", "Recipes × models on the same splits: sets Preprocessing and Model"; ...
                "Predict new data…", "Apply the fitted model to new spectra (not stored)"; ...
                "Summary", "Each stage's outputs; stale stages in coral"; ...
                "Script", "Read-only: select and copy, or Copy as code"];
        end

        function text = describeResult(~, value)
            if isempty(value)
                text = "no workflow (no data yet)";
                return
            end
            text = "the workflow (" + numel(value.staleStages()) + " stale stage(s))";
        end

        function refreshView(obj, action, varargin)
            % Draw (the base refreshView), then close a Predict window
            % whose model is no longer the workbench's current one.
            refreshView@patworks.app.internal.AppWindow(obj, action, varargin{:});
            obj.closeOutdatedPredict();
        end

        function tf = sameResult(~, a, b)
            % The workflow is the result; the proposal kept for review is
            % not. A stage can hold NaN (a statistic that is not defined):
            % isequaln, so a workflow with NaN equals itself.
            tf = isequaln(a.Workflow, b.Workflow);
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
            % One grid for every stage (two rows each: name and buttons,
            % then the status): a grid per stage made the window slow to
            % open.
            side.RowHeight = [repmat({T.RowHeight, 'fit'}, 1, count), ...
                {T.HeadingHeight, T.RowHeight, T.RowHeight, T.RowHeight}];
            % Name, up to three window buttons, Clear.
            side.ColumnWidth = {'1x', 'fit', 'fit', 'fit', 'fit'};
            side.RowSpacing = 2;
            side.ColumnSpacing = 4;
            side.Scrollable = 'on';
            obj.UI.Stages = cell(1, count);
            for k = 1:count
                entry = obj.Registry(k);
                row = 2 * k - 1;
                name = uilabel(side, 'Text', sprintf(' %d  %s', k, entry.Short), 'FontName', T.FontName, ...
                    'FontWeight', 'bold', 'FontColor', T.Text, 'Tag', char("StageName_" + entry.Key), ...
                    'Tooltip', char(entry.Label));
                labels = entry.Buttons;
                name.Layout.Row = row;
                % Up to the first button: a row with fewer buttons keeps
                % the width the Model row's three take from the others.
                last = max(1, 4 - numel(labels));
                if last > 1
                    name.Layout.Column = [1 last];
                else
                    name.Layout.Column = 1;
                end
                buttons = cell(1, numel(labels));
                tips = strings(1, numel(labels));
                for b = 1:numel(labels)
                    windowName = entry.Windows(min(b, numel(entry.Windows)));
                    tip = "Open " + windowName + " on the current state";
                    if windowName == "Compare"
                        tip = "Compare preprocessing recipes × models on the same splits; the candidate you use sets Preprocessing and Model";
                    end
                    if ~entry.Available
                        tip = entry.Reason;
                    end
                    tips(b) = tip;
                    buttons{b} = uibutton(side, 'Text', labels(b), 'FontSize', T.FontSize, ...
                        'Tag', char("Open_" + entry.Key + "_" + b), 'Tooltip', char(tip), ...
                        'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.openFromButton(k, windowName)));
                    buttons{b}.Layout.Row = row;
                    buttons{b}.Layout.Column = 5 - numel(labels) + b - 1;
                end
                clearButton = uibutton(side, 'Text', 'Clear', 'FontSize', T.FontSize, ...
                    'Tag', char("Clear_" + entry.Key), 'Tooltip', 'Forget this stage (Undo brings it back)', ...
                    'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.clearStage(entry.Key)));
                clearButton.Layout.Row = row;
                clearButton.Layout.Column = 5;
                status = uilabel(side, 'Text', '', 'FontName', T.FontName, 'FontSize', T.StatusFontSize, ...
                    'FontColor', T.MutedText, 'WordWrap', 'on', 'VerticalAlignment', 'top', ...
                    'Tag', char("StageStatus_" + entry.Key));
                status.Layout.Row = row + 1;
                status.Layout.Column = [1 5];
                obj.UI.Stages{k} = struct('Name', name, 'Open', {buttons}, 'Clear', clearButton, ...
                    'Status', status, 'Tips', tips);
            end
            first = 2 * count;
            heading = T.heading(side, 'Flags, files and new data');
            heading.Layout.Row = first + 1;
            heading.Layout.Column = [1 5];
            obj.UI.Review = uibutton(side, 'Text', 'Review flags in Data', 'Tag', 'ReviewFlags', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.reviewFlags()));
            obj.UI.Review.Layout.Row = first + 2;
            obj.UI.Review.Layout.Column = [1 5];
            files = uigridlayout(side, [1 3], 'ColumnWidth', {'1x', '1x', '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            files.Layout.Row = first + 3;
            files.Layout.Column = [1 5];
            obj.UI.Import = uibutton(files, 'Text', 'Import…', 'Tag', 'ImportData', ...
                'Tooltip', 'Read spectra from a file (CSV, Excel, JCAMP-DX, SPC, OPUS) and start the workflow on them', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.importFromDialog()));
            obj.UI.Save = uibutton(files, 'Text', 'Save…', 'Tag', 'SaveWorkflow', ...
                'Tooltip', 'Save the workflow in a MAT file', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.saveFromDialog()));
            uibutton(files, 'Text', 'Open…', 'Tag', 'LoadWorkflow', ...
                'Tooltip', 'Open a workflow saved before', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.loadFromDialog()));
            obj.UI.Predict = uibutton(side, 'Text', 'Predict new data…', 'Tag', 'PredictNewData', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.predictFromDialog()));
            obj.UI.Predict.Layout.Row = first + 4;
            obj.UI.Predict.Layout.Column = [1 5];

            % The main area: the Summary of the stages (default) and the
            % assembled script. The Summary plots are made when first needed.
            tabs = uitabgroup(obj.Layout.Plots, 'Tag', 'MainTabs', ...
                'SelectionChangedFcn', @(~, ~) obj.guarded(@() obj.onTabChanged()));
            summaryTab = uitab(tabs, 'Title', 'Summary', 'Tag', 'SummaryTab', 'BackgroundColor', T.Background);
            scriptTab = uitab(tabs, 'Title', 'Script', 'Tag', 'ScriptTab', 'BackgroundColor', T.Background);
            % The key figures in one line on top, then the stages' text
            % with the plots beside it (column 2, width 0 without them),
            % so at 1280 x 800 the plots are above the fold.
            page = uigridlayout(summaryTab, [2 2], 'RowHeight', {'fit', 'fit'}, 'ColumnWidth', {'1x', 0}, ...
                'Padding', [3 2 3 2] * T.Spacing, 'RowSpacing', T.Spacing, 'ColumnSpacing', 2 * T.Spacing, ...
                'BackgroundColor', T.Background, 'Scrollable', 'on', 'Tag', 'SummaryPage');
            obj.UI.KeyFigures = uilabel(page, 'Text', '', 'Interpreter', 'html', 'WordWrap', 'on', ...
                'VerticalAlignment', 'top', 'FontName', T.FontName, 'FontSize', T.FontSize + 1, ...
                'FontColor', T.Text, 'Tag', 'SummaryKeyFigures');
            obj.UI.KeyFigures.Layout.Row = 1;
            obj.UI.KeyFigures.Layout.Column = [1 2];
            obj.UI.SummaryText = uilabel(page, 'Text', '', 'Interpreter', 'html', 'WordWrap', 'on', ...
                'VerticalAlignment', 'top', 'FontName', T.FontName, 'FontSize', T.FontSize, ...
                'FontColor', T.Text, 'Tag', 'SummaryText');
            obj.UI.SummaryText.Layout.Row = 2;
            obj.UI.SummaryText.Layout.Column = 1;
            obj.UI.SummaryPage = page;
            obj.UI.SummaryPlots = [];
            obj.UI.Tabs = tabs;
            obj.UI.SummaryTab = summaryTab;
            obj.UI.ScriptTab = scriptTab;
            scriptGrid = uigridlayout(scriptTab, [1 1], 'Padding', [0 0 0 0], 'BackgroundColor', T.Background);
            obj.UI.Script = uitextarea(scriptGrid, 'Editable', 'off', 'Value', {''}, ...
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
            obj.requireData();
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
            reason = windowReason(obj.Workflow, windowName);
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s is not available here: %s', windowName, reason);
            end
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
                'Stamps', ticket, 'Origin', obj.State.Origin, 'Listeners', {listeners});
            obj.refreshView("Opened " + windowName);
            obj.focusChild(app);
        end

        function onCommitted(obj, key, event)
            % A stage window handed back: accept its result (undoable).
            if ~isvalid(obj) || obj.IsClosed
                return
            end
            if key == "predict"
                % Predict is not a stage: nothing is stored.
                count = 0;
                if isstruct(event.Result) && isfield(event.Result, 'Predictions')
                    count = height(event.Result.Predictions);
                end
                obj.setStatus(sprintf(['Predict handed back %d prediction(s): result(app) of the ' ...
                    'Predict window has them (not stored in the workflow).'], count));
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
            obj.requireData();
            if child.Origin ~= obj.State.Origin
                error('patworks:app:OtherWorkflow', ['%s was opened on another workflow (undo or ' ...
                    'redo went back across an import or an opened workflow): close it and open it ' ...
                    'again on this one.'], child.Window);
            end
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
            % second hand-off from the same window is current. The
            % transaction can close Predict (closeOutdatedPredict), which
            % shifts the list: look the window up again.
            index = obj.childIndex(key);
            if index > 0
                obj.Children(index).Stamps = stamps;
            end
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

        function closeOutdatedPredict(obj)
            % Predict applies the model the stage held when it opened. When
            % that model changes or goes stale (or undo or redo brings
            % back another workflow), Predict is closed: it stores
            % nothing, and Predict new data… opens it on the current model.
            index = obj.childIndex("predict");
            if index == 0 || obj.IsClosed
                return
            end
            child = obj.Children(index);
            ws = obj.Workflow;
            if ~isempty(ws) && child.Origin == obj.State.Origin && ...
                    ws.Stamps.model == child.Stamps.model && ws.status("model") == "done"
                return
            end
            deleteListeners(child.Listeners);
            obj.Children(index) = [];
            if isvalid(child.App)
                close(child.App);
            end
            obj.setStatus("Closed Predict: the model stage changed since it opened. " + ...
                "Predict new data… opens it on the current model.");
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
            if isempty(ws)
                status = "not available yet";
                if entry.Key == "data"
                    summary = "no data yet: Import… a file";
                end
                return
            end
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
            obj.requireDialog("Save…", "save(wb, file)");
            [file, folder] = uiputfile('*.mat', 'Save the workflow', 'workflow.mat');
            if isequal(file, 0)
                return
            end
            obj.save(fullfile(folder, file));
        end

        function loadFromDialog(obj)
            obj.requireDialog("Open…", "load(wb, file)");
            [file, folder] = uigetfile('*.mat', 'Open a saved workflow');
            if isequal(file, 0)
                return
            end
            obj.load(fullfile(folder, file));
        end

        function requireData(obj)
            if isempty(obj.Workflow)
                error('patworks:app:NoData', ...
                    'There is no data yet: import a file (importData, or Import…) first.');
            end
        end

        function requireDialog(obj, button, method)
            % A file dialog waits for an answer: only in a window you can
            % see, so a hidden window (tests, scripts) never blocks.
            if ~(obj.hasWindow() && strcmp(obj.Figure.Visible, 'on'))
                error('patworks:app:NoDialog', ...
                    '%s opens a dialog only in a visible window; from code use %s.', button, method);
            end
        end

        function importFromDialog(obj)
            % Import…: pick a file; for a tidy table with numeric columns
            % besides the spectra, ask whether they are the responses.
            % Dialogs only in a window you can see: a hidden one (tests,
            % scripts) never waits for an answer.
            obj.requireDialog("Import…", "importData(wb, file)");
            if ~isempty(obj.Children)
                error('patworks:app:WindowsOpen', ...
                    'Close the open windows (%s) before importing other data.', ...
                    strjoin(string({obj.Children.Window}), ", "));
            end
            filters = {'*.csv;*.tsv;*.txt;*.xlsx;*.xls;*.xlsm;*.jdx;*.dx;*.jcamp;*.spc;*.opus;*.mrspectra', ...
                'Spectra files'; '*.*', 'All files (OPUS: .0, .1, ...)'};
            [file, folder] = uigetfile(filters, 'Import spectra');
            figure(obj.Figure);
            if isequal(file, 0)
                return
            end
            path = string(fullfile(folder, file));
            [~, ~, extension] = fileparts(path);
            candidates = strings(1, 0);
            if ismember(lower(extension), [".csv" ".tsv" ".txt" ".dat" ".xlsx" ".xls" ".xlsm"])
                probe = patworks.app.WorkflowState.fromFile(path, ResponseColumns="auto");
                candidates = reshape(string(probe.Original.ResponseNames), 1, []);
                if isempty(probe.Original.Y)
                    candidates = strings(1, 0);
                end
            end
            if isempty(candidates)
                obj.importData(path);
                return
            end
            question = sprintf(['%s has numeric columns besides the spectra: %s. ' ...
                'Are they the responses (Y) to model?'], file, strjoin(candidates, ", "));
            uiconfirm(obj.Figure, question, 'Import', 'Options', {'Use as responses', 'Spectra only', 'Cancel'}, ...
                'DefaultOption', 1, 'CancelOption', 3, 'Icon', 'question', ...
                'CloseFcn', @(~, event) obj.guarded(@() obj.onImportAnswer(path, candidates, ...
                event.SelectedOptionIndex)));
        end

        function predictFromDialog(obj)
            % Predict new data…: pick a file of new spectra (patworks.io,
            % as Import… reads one) and open Predict on it.
            obj.requireDialog("Predict new data…", "openPredict(wb, newData)");
            obj.requireData();
            reason = predictReason(obj.Workflow);
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s', reason);
            end
            filters = {'*.csv;*.tsv;*.txt;*.xlsx;*.xls;*.xlsm;*.jdx;*.dx;*.jcamp;*.spc;*.opus;*.mrspectra', ...
                'Spectra files'; '*.*', 'All files (OPUS: .0, .1, ...)'};
            [file, folder] = uigetfile(filters, 'New spectra to predict');
            figure(obj.Figure);
            if isequal(file, 0)
                return
            end
            obj.openPredict(string(fullfile(folder, file)));
        end

        function onImportAnswer(obj, path, candidates, choice)
            if choice == 1
                obj.importData(path, ResponseColumns=candidates);
            elseif choice == 2
                obj.importData(path);
            end
        end

        function onTabChanged(obj)
            % The Summary is drawn when it is shown.
            if obj.hasWindow() && ~obj.IsClosed
                obj.drawSummary();
            end
        end

        function drawSummary(obj)
            % The Summary tab: one HTML label (cheap) and, when a model
            % with stored CV results is in the workflow, two small plots
            % made on first need and redrawn only when what they show
            % changes: the model or validation stage, the task, or the
            % stored curve (a window can hand back the same model with
            % another curve; the model stage then keeps its stamp).
            if ~isfield(obj.UI, 'Tabs') || obj.UI.Tabs.SelectedTab ~= obj.UI.SummaryTab
                return
            end
            ws = obj.Workflow;
            table_ = obj.summary();
            html = summaryHtml(ws, table_);
            if ~strcmp(obj.UI.SummaryText.Text, html)
                obj.UI.SummaryText.Text = html;
            end
            figures = keyFiguresHtml(ws);
            if ~strcmp(obj.UI.KeyFigures.Text, figures)
                obj.UI.KeyFigures.Text = figures;
            end
            % The color of the label: a span in its HTML text is not shown.
            T = patworks.app.internal.AppTheme;
            color = T.Text;
            if ~isempty(ws) && ws.status("model") == "stale"
                color = T.Error;
            end
            if ~isequal(obj.UI.KeyFigures.FontColor, color)
                obj.UI.KeyFigures.FontColor = color;
            end
            key = summaryPlotKey(ws);
            show = strlength(key) > 0;
            drawn = {key};
            if show
                drawn = {key, ws.ModelCurve};
            end
            if isequaln(drawn, obj.SummaryKey)
                return
            end
            if show && obj.Opening
                % The plots are drawn just after the window shows (the
                % first frame stays as quick as without them).
                obj.PlotsPending = true;
                return
            end
            obj.SummaryKey = drawn;
            obj.PlotsPending = false;   % the timer has nothing left to draw
            if show && isempty(obj.UI.SummaryPlots)
                obj.UI.SummaryPlots = buildSummaryPlots(obj.UI.SummaryPage);
            end
            if show
                obj.UI.SummaryPage.ColumnWidth = {'1.2x', '1x'};
                drawSummaryPlots(obj.UI.SummaryPlots, ws);
            else
                obj.UI.SummaryPage.ColumnWidth = {'1x', 0};
            end
        end

        function drawPendingPlots(obj)
            % The Summary plots left out of the first frame.
            if ~isvalid(obj) || obj.IsClosed || ~obj.hasWindow() || ~obj.PlotsPending
                return
            end
            obj.PlotsPending = false;
            stopwatch = tic;
            obj.drawSummary();
            drawnow;
            obj.PlotsSeconds = toc(stopwatch);
        end

        function startPlotTimer(obj, delay)
            % One shot: the timer deletes itself after it.
            obj.PlotTimer = timer('ExecutionMode', 'singleShot', 'StartDelay', delay, ...
                'Tag', 'PATworksWorkbenchPlots', 'Name', 'PATworksWorkbenchPlots', ...
                'TimerFcn', @(~, ~) obj.onPlotTimer(), 'StopFcn', @(t, ~) delete(t));
            start(obj.PlotTimer);
        end

        function onPlotTimer(obj)
            if ~isvalid(obj)
                return
            end
            if obj.PlotsPending && obj.hasWindow() && patworks.app.internal.isDrawing()
                obj.startPlotTimer(0.2);
            else
                obj.guarded(@() obj.drawPendingPlots());
            end
        end

        function stopPlotTimer(obj)
            plotTimer = obj.PlotTimer;
            obj.PlotTimer = [];
            if ~isempty(plotTimer) && isvalid(plotTimer)
                try
                    stop(plotTimer);
                    delete(plotTimer);
                catch
                    % Deleted already (its own callback ran last).
                end
            end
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
        stageEntry("model", "Model / Classification", "model", ["Model" "Classification" "Compare"], ...
            ["Model" "Classify" "Compare"], @launchModel, @acceptModel, @modelSummary, "Model")
        stageEntry("diagnostics", "Diagnostics", "diagnostics", "Diagnostics", "Open", ...
            @launchDiagnostics, @acceptResult, @diagnosticsSummary)
        stageEntry("validation", "Validation", "validation", "Validation", "Open", ...
            @launchValidation, @acceptResult, @validationSummary)];
end

function entry = stageEntry(key, label, stage, windows, buttons, launch, accept, summary, short)
    % SHORT: the name in the sidebar when it differs from LABEL (a row
    % with three buttons).
    if nargin < 9
        short = label;
    end
    entry = struct('Key', string(key), 'Label', string(label), 'Stage', string(stage), ...
        'Windows', string(windows), 'Buttons', string(buttons), 'Launch', launch, 'Accept', accept, ...
        'Summary', summary, 'Available', true, 'Reason', "", 'Short', string(short));
end

function entry = unavailableEntry(key, label, reason)
    entry = struct('Key', string(key), 'Label', string(label), 'Stage', "", ...
        'Windows', string(label), 'Buttons', "Open", 'Launch', [], 'Accept', [], ...
        'Summary', [], 'Available', false, 'Reason', string(reason), 'Short', string(label));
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
    if windowName == "Compare"
        % Every recipe of Compare is put straight before the model: no
        % recipe or selector of the workflow is passed (windowReason).
        args = [{'Splits', ws.Splits, 'Curation', ws.Curation}, responseArgs(ws)];
        app = patworks.app.Compare(ws.Data, args{:}, common{:}, VariableName="curated", Restore=restore);
        return
    end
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
    steps = patworks.diagnostics.internal.modelSteps(model);   % Recipe= takes no nested Pipeline
    if numel(steps) > 1
        recipe = patworks.Pipeline(steps(1:end-1));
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
    % splits stage when the window was opened on the calibration rows of
    % now (as the default design when they are that design), so the
    % script can make them; the window's stamps then take the new splits
    % when nothing else changed while it was open, and STAMPS (the
    % window's ticket from then on) keeps them. On other rows no splits
    % stage is set: the result is stored stale, and the reopened window
    % makes its design on the rows of now.
    undecided = windowName == "VariableSelection" && isstruct(result) && isfield(result, 'Decision') && ...
        string(result.Decision) == "none";   % no stage is set: nothing to adopt
    if ~undecided && isempty(ws.Splits) && isstruct(result) && isfield(result, 'Splits') && ~isempty(result.Splits)
        stage = "selection";
        if windowName ~= "VariableSelection"
            stage = "model";
        end
        current = ws.inputStamps(stage);
        sameRows = ~(isstruct(stamps) && isfield(stamps, 'rows')) || isequal(stamps.rows, current.rows);
        if sameRows
            % The splits become the ones the window used, so only its other
            % inputs need to be those it was opened on (a splits stage set,
            % cleared or undone meanwhile does not matter).
            unchanged = isequal(withoutSplits(stamps), withoutSplits(current));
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
    end
    ws = ws.accept(windowName, result, InputStamps=stamps);
end

function [ws, stamps] = acceptModel(ws, windowName, result, stamps)
    if windowName == "Compare"
        [ws, stamps] = acceptCompare(ws, result, stamps);
    else
        [ws, stamps] = acceptWithSplits(ws, windowName, result, stamps);
    end
end

function [ws, stamps] = acceptCompare(ws, result, stamps)
    % Compare sets two stages in one step: the recipe of the chosen
    % candidate (setRecipe), then the model, its fit and CV, as a Model
    % result. STAMPS are the model stage's inputs when Compare opened;
    % the recipe stage's input (the columns) is one of them. The model
    % was made with the recipe just set, so that is its recipe input.
    % Compare's Restore is kept with the model stage (accept), the
    % recipe stage has none (setRecipe clears it).
    if ~(isstruct(result) && isscalar(result) && isfield(result, 'Model') && isfield(result, 'Recipe')) || ...
            isempty(result.Model)
        error('patworks:app:NoCandidate', 'Compare hands back a selected candidate: select one first.');
    end
    recipeTicket = [];
    if isstruct(stamps) && isfield(stamps, 'columns')
        recipeTicket = struct('columns', stamps.columns);
    end
    % A current decision against a selection (the one selection Compare
    % stays on with) holds for the recipe Compare sets: it is recorded
    % again on the new recipe, so neither it nor the model goes stale.
    keepDecision = ws.Selection.Kind == "none" && ws.status("selection") == "done";
    ws = ws.setRecipe(result.Recipe, InputStamps=recipeTicket);
    if keepDecision && ws.isStale("selection")
        ws = ws.accept("VariableSelection", struct('Selection', ws.Selection, ...
            'Restore', {ws.Restores.selection}), InputStamps=ws.inputStamps("selection"));
    end
    if isstruct(stamps) && isfield(stamps, 'recipe')
        current = ws.inputStamps("model");
        stamps.recipe = current.recipe;
    end
    [ws, stamps] = acceptWithSplits(ws, "Model", result, stamps);
end

function reason = windowReason(ws, windowName)
    % Why WINDOWNAME cannot open on the workflow WS ("" when it can).
    reason = "";
    if windowName ~= "Compare" || isempty(ws)
        return
    end
    if ws.Task == "classification"
        reason = "Compare cross-validates regression models; the task is classification.";
    elseif ~isempty(ws.Selection.Step)
        reason = "Compare puts each recipe straight before the model: clear the Variable selection stage first.";
    end
end

function reason = predictReason(ws)
    % Why Predict new data… is off ("" when it is on).
    reason = "";
    if isempty(ws)
        reason = "No data yet: Import… a file first.";
    elseif ws.Task ~= "regression"
        reason = "Predict applies a regression model; the task is classification.";
    elseif ws.status("model") == "empty"
        reason = "Set the Model stage first: Predict applies its fitted model.";
    elseif ws.status("model") == "stale"
        reason = "The model stage is stale: reopen Model, then predict.";
    end
end

function [reference, missing] = referenceFor(ws, newData)
    % The modelled response of NEWDATA: by name; by column only when the
    % responses of the data or of NEWDATA have no names (the SpectralData
    % defaults) and NEWDATA has as many responses as the data ([] when
    % none). MISSING is true when the modelled response has a name that
    % NEWDATA's named responses lack.
    reference = [];
    missing = false;
    if ~isa(newData, 'patworks.SpectralData') || isempty(newData.Y)
        return
    end
    names = string(ws.Original.ResponseNames);
    newNames = string(newData.ResponseNames);
    named = numel(names) >= ws.Response && ~defaultResponseNames(names) && ...
        strlength(names(ws.Response)) > 0;
    column = [];
    if named
        column = find(newNames == names(ws.Response), 1);
    end
    if isempty(column)
        if (~named || defaultResponseNames(newNames)) && size(newData.Y, 2) == size(ws.Original.Y, 2)
            column = ws.Response;
        else
            missing = named;
            return
        end
    end
    reference = newData.Y(:, column);
end

function tf = defaultResponseNames(names)
    % No names: empty, or the SpectralData defaults (y, or y1..yq).
    names = reshape(string(names), 1, []);
    count = numel(names);
    if count == 1
        defaults = "y";
    else
        defaults = "y" + string(1:count);
    end
    tf = all(strlength(names) == 0) || isequal(names, defaults);
end

function [newData, cut] = curatedColumns(ws, newData)
    % NEWDATA without the axis ranges cut in the Data stage: the model
    % was fitted on the curated columns. A SpectralData is cut by its own
    % axis; a numeric matrix only when it is as wide as the original data
    % (by the original axis). Anything else is left to Predict's checks.
    cut = false;
    if isempty(ws.Curation.ExcludedRanges)
        return
    end
    if isa(newData, 'patworks.SpectralData')
        keep = ws.Curation.keepColumns(newData.Axis);
        if ~all(keep) && any(keep)
            newData = newData.select(':', keep);
            cut = true;
        end
    elseif isnumeric(newData) && ismatrix(newData) && size(newData, 2) == ws.Original.NumVariables
        keep = ws.Curation.keepColumns(ws.Original.Axis);
        if ~all(keep) && any(keep)
            newData = newData(:, keep);
            cut = true;
        end
    end
end

function args = sourceOptionsFor(ws, file)
    % fromFile options for a new-data file: responses found as Import…
    % finds them and, for a file of the same type as the workflow's own,
    % its reader options (Method, AxisName, AxisUnits).
    args = {'ResponseColumns', "auto"};
    source = ws.Source;
    if ~(isstruct(source) && isfield(source, 'File') && isfield(source, 'Options'))
        return
    end
    [~, ~, extension] = fileparts(string(file));
    [~, ~, own] = fileparts(string(source.File));
    if lower(extension) ~= lower(own)
        return
    end
    given = source.Options;
    for field = ["AxisName" "AxisUnits"]
        if isfield(given, field) && strlength(string(given.(field))) > 0
            args = [args, {char(field), string(given.(field))}]; %#ok<AGROW>
        end
    end
    if isfield(given, 'Method') && string(given.Method) ~= "auto"
        method = string(given.Method);
        args = [args, {'Method', method}];
        if method ~= "table"
            args{2} = [];   % only a table reader takes response columns
        end
    end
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
        [~, pca] = patworks.internal.unnestModel(explored.PCA);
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
    [~, last] = patworks.internal.unnestModel(ws.Model);
    text = shortName(last);
    if isprop(last, 'NumComponents') && isnumeric(last.NumComponents) && isscalar(last.NumComponents)
        text = text + " " + last.NumComponents + " " + componentUnit(last);
    end
    cv = ws.CV;
    if isstruct(cv) && isfield(cv, 'Score') && isnumeric(cv.Score) && isscalar(cv.Score)
        scoring = "CV score";
        if isfield(cv, 'Scoring') && (isstring(cv.Scoring) || ischar(cv.Scoring))
            scoring = "CV " + string(cv.Scoring);
        end
        if lower(scoring) == "cv rmse"
            scoring = "RMSECV";   % the name and the digits of the summary
        end
        text = text + " · " + scoring + " " + number(cv.Score);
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

% ---- the Summary tab ------------------------------------------------------------

function code = noDataScript()
    code = "% No data yet: press Import… to read spectra from a file (importData(wb, file))," + newline + ...
        "% or open the workbench on a SpectralData: patworks.app.Workbench(d).";
end

function args = namedArguments(options)
    names = fieldnames(options);
    args = cell(1, 2 * numel(names));
    for k = 1:numel(names)
        args(2 * k - 1:2 * k) = {names{k}, options.(names{k})};
    end
end

function lines = stageDetails(ws, stage, status)
    % The key outputs of STAGE read from the workflow WS: a string row.
    if isempty(ws)
        lines = strings(1, 0);
        if stage == "data"
            lines = "No data yet. Press Import… in the sidebar to read spectra from a file " + ...
                "(CSV, Excel, JCAMP-DX, SPC, OPUS), or open the workbench on a SpectralData: " + ...
                "patworks.app.Workbench(d).";
        end
        return
    end
    if stage == "data"
        lines = dataDetails(ws);
    elseif ismember(status, ["not started" "skipped" "not available yet"])
        lines = strings(1, 0);
        return
    else
        switch stage
            case "explore"
                lines = exploreSummary(ws);
            case "splits"
                lines = splitsSummary(ws);
                if isstruct(ws.Splits) && isfield(ws.Splits, 'TestIndices')
                    sizes = arrayfun(@(s) numel(s.TestIndices), ws.Splits);
                    lines(end+1) = sprintf("%d–%d rows validated per split", min(sizes), max(sizes));
                end
            case "recipe"
                lines = recipeSummary(ws);
            case "selection"
                lines = selectionSummary(ws);
            case "model"
                lines = modelDetails(ws);
            case "diagnostics"
                lines = diagnosticsDetails(ws);
            case "validation"
                lines = validationSummary(ws);
            otherwise
                lines = strings(1, 0);
        end
    end
    if status == "stale"
        lines(end+1) = "stale: its inputs changed, reopen it to update";
    end
end

function lines = dataDetails(ws)
    original = ws.Original;
    data = ws.Data;
    source = ws.Source;
    if isstruct(source) && isfield(source, 'File')
        [~, name, extension] = fileparts(source.File);
        lines = "Read from " + name + extension + " (patworks.io." + source.Reader + ")";
    else
        lines = "The variable " + ws.DataName;
    end
    axisText = "";
    if data.NumVariables > 0
        axisText = sprintf(" (%s %g–%g", data.AxisName, min(data.Axis), max(data.Axis));
        if strlength(data.AxisUnits) > 0
            axisText = axisText + " " + data.AxisUnits;
        end
        axisText = axisText + ")";
    end
    lines(end+1) = sprintf("%d of %d spectra, %d of %d variables", data.NumSamples, ...
        original.NumSamples, data.NumVariables, original.NumVariables) + axisText;
    if ws.Task == "classification"
        lines(end+1) = "Classification of " + string(original.ClassColumn);
    elseif isempty(original.Y)
        lines(end+1) = "No responses (Y): only the stages without y can be set";
    else
        names = string(original.ResponseNames);
        modelled = "column " + ws.Response;
        if ws.Response <= numel(names)
            modelled = names(ws.Response);
        end
        lines(end+1) = "Response modelled: " + modelled;
    end
    excluded = ws.Curation.ExcludedSamples;
    if height(excluded) > 0
        shown = min(height(excluded), 6);
        parts = string(excluded.SampleID(1:shown));
        reasons = string(excluded.Reason(1:shown));
        has = strlength(reasons) > 0;
        parts(has) = parts(has) + " (" + reasons(has) + ")";
        text = height(excluded) + " excluded: " + strjoin(parts, ", ");
        if height(excluded) > shown
            text = text + ", +" + (height(excluded) - shown) + " more";
        end
        lines(end+1) = text;
    end
    ranges = ws.Curation.ExcludedRanges;
    if ~isempty(ranges)
        unit = "";
        if strlength(ws.Original.AxisUnits) > 0
            unit = " " + ws.Original.AxisUnits;
        end
        lines(end+1) = size(ranges, 1) + " cut: " + strjoin(compose("%g–%g", ranges), ", ") + unit;
    end
end

function lines = modelDetails(ws)
    [~, last] = patworks.internal.unnestModel(ws.Model);
    [name, value] = tuningOf(ws, last);
    text = shortName(last);
    if strlength(name) > 0
        text = text + " · " + name + " = " + string(sprintf('%g', value));
    end
    lines = text;
    metrics = modelMetrics(ws);
    parts = strings(1, 0);
    for k = 1:size(metrics, 1)
        parts(end+1) = metrics(k, 1) + " " + metrics(k, 2); %#ok<AGROW>
    end
    if ~isempty(parts)
        lines(end+1) = strjoin(parts, " · ");
    end
    ratios = modelRatios(ws);
    if ~isempty(ratios)
        % Two lines: with the definition in front, the last value wraps at 1024 px.
        lines(end+1) = strjoin(ratios, " · ");
        lines(end+1) = "RPD = SD/RMSE (reference SD of the same rows)";
    end
    if ws.TestSeenAt > 0 && ws.ModelAcceptedAt >= ws.TestSeenAt
        lines(end+1) = "chosen after the test rows were seen";
    end
end

function unit = componentUnit(estimator)
    % What the model counts: the principal components of PCR, else latent variables.
    unit = "LV";
    if isa(estimator, 'patworks.regression.PCR')
        unit = "PC";
    end
end

function [name, value] = tuningOf(ws, estimator)
    % The tuning parameter of the model and its chosen value: the first
    % column of the CV curve, else NumComponents.
    [name, value] = deal("", NaN);
    curve = ws.ModelCurve;
    candidates = "NumComponents";
    if istable(curve) && width(curve) > 0
        candidates = [string(curve.Properties.VariableNames{1}), candidates];
    end
    for candidate = candidates
        if isprop(estimator, candidate) && isnumeric(estimator.(candidate)) && isscalar(estimator.(candidate))
            name = candidate;
            value = double(estimator.(candidate));
            return
        end
    end
end

function metrics = modelMetrics(ws)
    % Rows [name, value text]: RMSEC, RMSECV and RMSEP from what is
    % stored (the CV curve the window handed back, the CV and a current
    % Validation stage); classification: the CV score.
    metrics = strings(0, 2);
    cv = ws.CV;
    scoring = "";
    if isstruct(cv) && isfield(cv, 'Scoring') && (isstring(cv.Scoring) || ischar(cv.Scoring))
        scoring = lower(string(cv.Scoring));
    end
    if ws.Task == "classification"
        if isstruct(cv) && isfield(cv, 'Score') && isnumeric(cv.Score) && isscalar(cv.Score)
            metrics(end+1, :) = ["CV " + scoring, number(cv.Score)];
        end
        return
    end
    rmsec = NaN;
    rmsecv = NaN;
    curve = ws.ModelCurve;
    if istable(curve) && width(curve) > 1
        [~, last] = patworks.internal.unnestModel(ws.Model);
        [name, value] = tuningOf(ws, last);
        names = string(curve.Properties.VariableNames);
        if strlength(name) > 0 && names(1) == name
            row = find(curve{:, 1} == value, 1);
            if ~isempty(row)
                if ismember("RMSEC", names), rmsec = curve.RMSEC(row); end
                if ismember("RMSECV", names), rmsecv = curve.RMSECV(row); end
            end
        end
    end
    if isstruct(cv) && isfield(cv, 'Score') && isnumeric(cv.Score) && isscalar(cv.Score) && scoring == "rmse"
        rmsecv = double(cv.Score);
    end
    rmsep = strings(0, 2);
    statistics = validationStatistics(ws);
    if istable(statistics) && all(ismember(["Cohort" "RMSE"], string(statistics.Properties.VariableNames)))
        for k = 1:height(statistics)
            cohort = string(statistics.Cohort(k));
            low = lower(cohort);
            if contains(low, "cv") || contains(low, "cross")
                if isnan(rmsecv), rmsecv = statistics.RMSE(k); end
            elseif startsWith(low, "cal")
                if isnan(rmsec), rmsec = statistics.RMSE(k); end
            else
                rmsep(end+1, :) = ["RMSEP (" + cohort + ")", number(statistics.RMSE(k))]; %#ok<AGROW>
            end
        end
    end
    if ~isnan(rmsec), metrics(end+1, :) = ["RMSEC", number(rmsec)]; end
    if ~isnan(rmsecv), metrics(end+1, :) = ["RMSECV", number(rmsecv)]; end
    if size(rmsep, 1) == 1
        rmsep(1, 1) = "RMSEP";
    end
    metrics = [metrics; rmsep];
end

function ratios = modelRatios(ws)
    % "RPDC 5.1", "RPDCV 2.9", "RPDP 3.2": the ratios (SD/RMSE) a current
    % Validation stage holds, else RPDCV of the stored CV pairs when they
    % are the pairs of its RMSECV (pooled unweighted RMSE, one response).
    ratios = strings(1, 0);
    if ws.Task == "classification"
        return
    end
    statistics = validationStatistics(ws);
    if istable(statistics) && height(statistics) > 0 && ...
            all(ismember(["Cohort" "RPD"], string(statistics.Properties.VariableNames)))
        labels = ratioLabels(statistics.Cohort);
        cohorts = string(statistics.Cohort);
        for k = 1:height(statistics)
            text = labels(k) + " " + number(statistics.RPD(k));
            if labels(k) == "RPDP" && nnz(labels == "RPDP") > 1
                text = text + " (" + cohorts(k) + ")";
            end
            ratios(end+1) = text; %#ok<AGROW>
        end
        if any(labels == "RPDCV")
            return
        end
    end
    cv = ws.CV;
    if isstruct(cv) && isscalar(cv) && ...
            all(isfield(cv, {'Scoring', 'Aggregation', 'PooledTruth', 'PooledPredictions'})) && ...
            (isstring(cv.Scoring) || ischar(cv.Scoring)) && lower(string(cv.Scoring)) == "rmse" && ...
            string(cv.Aggregation) == "pooled" && ...
            ~(isfield(cv, 'PooledWeights') && ~isempty(cv.PooledWeights)) && iscolumn(cv.PooledTruth) && ...
            isequal(size(cv.PooledTruth), size(cv.PooledPredictions))
        agreement = patworks.metrics.regressionStatistics(cv.PooledTruth, cv.PooledPredictions);
        ratios(end+1) = "RPDCV " + number(agreement.Summary.RPD);
    end
end

function labels = ratioLabels(cohorts)
    % The RPD label of each cohort of the Validation statistics (as in that window).
    cohorts = string(cohorts);
    labels = repmat("RPDP", numel(cohorts), 1);
    labels(cohorts == "Calibration (fit)") = "RPDC";
    labels(cohorts == "Calibration (CV)") = "RPDCV";
end

function statistics = validationStatistics(ws)
    % The Statistics table of a current Validation stage, else [].
    statistics = [];
    value = ws.Validation;
    if ws.status("validation") == "done" && isstruct(value) && isfield(value, 'Statistics') && ...
            istable(value.Statistics)
        statistics = value.Statistics;
    end
end

function lines = diagnosticsDetails(ws)
    lines = diagnosticsSummary(ws);
    value = ws.Diagnostics;
    if isstruct(value) && isfield(value, 'Flags') && istable(value.Flags) && height(value.Flags) > 0 && ...
            all(ismember({'SampleID', 'Reason'}, value.Flags.Properties.VariableNames))
        flags = value.Flags;
        shown = min(height(flags), 6);
        parts = string(flags.SampleID(1:shown)) + " (" + string(flags.Reason(1:shown)) + ")";
        lines(end+1) = "Flagged: " + strjoin(parts, ", ");
    end
end

function text = number(value)
    text = string(sprintf('%.4g', value));
end

function html = summaryHtml(ws, table_)
    % The Summary as one HTML label: a heading per stage (coral when
    % stale), its details and the Validation statistics as a table.
    T = patworks.app.internal.AppTheme;
    coral = hexColor(T.Error);
    muted = hexColor(T.MutedText);
    parts = strings(1, 0);
    for k = 1:height(table_)
        status = table_.Status(k);
        color = muted;
        if status == "stale"
            color = coral;
        elseif status == "done"
            color = hexColor(T.Text);
        end
        heading = sprintf('<b>%d&nbsp;&nbsp;%s</b>&nbsp;&nbsp;<span style="color:%s">%s</span>', k, ...
            escapeHtml(table_.Label(k)), color, escapeHtml(status));
        body = "";
        lines = table_.Details{k};
        for j = 1:numel(lines)
            lineColor = hexColor(T.Text);
            if status == "stale"
                lineColor = coral;
            end
            body = body + "<br>" + sprintf('<span style="color:%s">%s</span>', lineColor, escapeHtml(lines(j)));
        end
        if table_.Stage(k) == "validation" && ~isempty(ws)
            statistics = [];
            if ismember(status, ["done" "stale"]) && isstruct(ws.Validation) && isfield(ws.Validation, 'Statistics')
                statistics = ws.Validation.Statistics;
            end
            body = body + statisticsHtml(statistics, responseValues(ws));
        end
        parts(end+1) = heading + body; %#ok<AGROW>
    end
    html = char(strjoin(parts, "<br><br>"));
end

function html = keyFiguresHtml(ws)
    % One line on top of the Summary: the model, its tuning value, RMSEC,
    % RMSECV and RMSEP (or the CV score) and the flagged scans. drawSummary
    % shows the line in coral when the model stage is stale.
    if isempty(ws)
        html = '<b>No data yet</b>: press Import… to read spectra from a file.';
        return
    end
    if ws.status("model") == "empty"
        if ws.Task == "regression"
            html = '<b>No model yet</b>: open Model (or Compare) for RMSECV, RMSEP and the plots.';
        else
            html = '<b>No model yet</b>: open Classification for the cross-validated results and the plots.';
        end
        return
    end
    [~, last] = patworks.internal.unnestModel(ws.Model);
    parts = "<b>" + escapeHtml(shortName(last));
    [name, value] = tuningOf(ws, last);
    if name == "NumComponents" && isfinite(value)
        parts = parts + " · " + sprintf('%g ', value) + componentUnit(last);
    elseif strlength(name) > 0 && isfinite(value)
        parts = parts + " · " + escapeHtml(name) + " " + sprintf('%g', value);
    end
    parts = parts + "</b>";
    metrics = modelMetrics(ws);
    for k = 1:size(metrics, 1)
        parts(end+1) = escapeHtml(metrics(k, 1)) + " <b>" + metrics(k, 2) + "</b>"; %#ok<AGROW>
    end
    if ws.status("diagnostics") ~= "empty"
        count = 0;
        if hasFlags(ws)
            count = height(ws.Diagnostics.Flags);
        end
        parts(end+1) = sprintf('%d flagged', count);
    end
    html = strjoin(parts, "&nbsp;&nbsp;·&nbsp;&nbsp;");
    if ws.status("model") == "stale"
        html = html + " (stale: reopen the model)";
    end
    html = char(html);
end

function values = responseValues(ws)
    % The reference values of the modelled response ([] for classes).
    values = [];
    if ws.Task == "regression" && size(ws.Original.Y, 2) >= ws.Response
        values = ws.Original.Y(:, ws.Response);
    end
end

function html = statisticsHtml(statistics, reference)
    % The statistics as an HTML table; REFERENCE scales a bias of
    % rounding noise, which is shown as 0 (shownBias).
    html = "";
    if ~istable(statistics) || height(statistics) == 0
        return
    end
    names = string(statistics.Properties.VariableNames);
    preferred = ["Cohort" "N" "RMSE" "Bias" "SEP" "R2" "Accuracy" "BalancedAccuracy" "MacroF1"];
    columns = preferred(ismember(preferred, names));
    if isempty(columns)
        columns = names;
    end
    header = "<tr>" + strjoin("<th style=""text-align:left; padding-right:12px"">" + ...
        escapeHtml(replace(columns, "R2", "R²")) + "</th>", "") + "</tr>";
    rows = "";
    for k = 1:height(statistics)
        cells = strings(1, numel(columns));
        for j = 1:numel(columns)
            value = statistics.(columns(j))(k, :);
            if columns(j) == "Bias"
                value = patworks.app.internal.shownBias(value, reference);
            end
            if isnumeric(value) && isscalar(value)
                cells(j) = number(value);
            elseif isscalar(string(value))
                cells(j) = escapeHtml(string(value));
            end
        end
        rows = rows + "<tr>" + strjoin("<td style=""padding-right:12px"">" + cells + "</td>", "") + "</tr>";
    end
    html = "<table>" + header + rows + "</table>";
    if all(ismember(["Cohort" "ReferenceSD" "RPD"], names))
        % RPD in its own narrow table: beside the plots the first one is
        % already as wide as a 1024 px window allows. A workflow saved
        % before RPD was stored has no such columns.
        labels = ratioLabels(statistics.Cohort);
        rows = "";
        for k = 1:height(statistics)
            cells = [escapeHtml(string(statistics.Cohort(k))), number(statistics.ReferenceSD(k)), ...
                labels(k) + " " + number(statistics.RPD(k))];
            rows = rows + "<tr>" + strjoin("<td style=""padding-right:12px"">" + cells + "</td>", "") + "</tr>";
        end
        header = "<tr>" + strjoin("<th style=""text-align:left; padding-right:12px"">" + ...
            ["Cohort" "Ref SD" "RPD (SD/RMSE)"] + "</th>", "") + "</tr>";
        html = html + "<table>" + header + rows + "</table>";
    end
end

function text = escapeHtml(text)
    text = replace(string(text), ["&" "<" ">"], ["&amp;" "&lt;" "&gt;"]);
end

function text = hexColor(rgb)
    text = sprintf('#%02X%02X%02X', round(255 * rgb));
end

function key = summaryPlotKey(ws)
    % What the Summary plots show ("" for no plots): the model and
    % validation stages with their status, and the task and response the
    % plots are read by. The curve has no stamp: drawSummary compares it.
    key = "";
    if isempty(ws) || ws.status("model") == "empty"
        return
    end
    hasCurve = isCurve(ws.ModelCurve);
    hasPoints = ws.Task == "regression" && isstruct(ws.CV) && ...
        all(isfield(ws.CV, {'PooledTruth', 'PooledPredictions'}));
    if ~hasCurve && ~hasPoints
        return
    end
    key = strjoin(string([ws.Stamps.model, ws.Stamps.validation])) + " " + ws.status("model") + ...
        " " + ws.status("validation") + " " + ws.Task + " " + ws.Response;
end

function tf = isCurve(curve)
    % A curve of one tuning parameter with RMSECV (or a CV score) in its
    % second column.
    tf = istable(curve) && height(curve) > 0 && width(curve) > 1 && ...
        contains(lower(string(curve.Properties.VariableNames{2})), "cv");
end

function plots = buildSummaryPlots(page)
    T = patworks.app.internal.AppTheme;
    % Beside the stages' text (column 2), one over the other.
    grid = uigridlayout(page, [2 1], 'RowHeight', {260, 260}, 'Padding', [0 0 0 0], ...
        'RowSpacing', 2 * T.Spacing, 'BackgroundColor', T.Background, 'Tag', 'SummaryPlots');
    grid.Layout.Row = 2;
    grid.Layout.Column = 2;
    curve = uiaxes(grid, 'Tag', 'SummaryCurve');
    parity = uiaxes(grid, 'Tag', 'SummaryParity');
    plots = struct('Grid', grid, 'Curve', curve, 'Parity', parity);
end

function drawSummaryPlots(plots, ws)
    S = patworks.plotting.Style;
    stale = ws.isStale("model");
    suffix = "";
    if stale
        suffix = " (stale)";
    end
    ax = plots.Curve;
    clearAxes(ax);
    hold(ax, 'on');
    curve = ws.ModelCurve;
    if isCurve(curve)
        names = string(curve.Properties.VariableNames);
        x = double(curve{:, 1});
        handles = gobjects(0);
        labels = strings(1, 0);
        styles = {{'-o', S.DatasetColors.train}, {'--s', S.ReferenceColor}};
        used = 0;
        for j = 2:width(curve)
            values = curve{:, j};
            if ~(isnumeric(values) && size(values, 2) == 1) || used == 2
                continue
            end
            used = used + 1;
            style = styles{used};
            handles(end+1) = plot(ax, x, double(values), style{1}, 'Color', style{2}, ... %#ok<AGROW>
                'MarkerFaceColor', style{2}, 'MarkerSize', 4, 'LineWidth', S.LineWidth);
            labels(end+1) = names(j); %#ok<AGROW>
        end
        [~, last] = patworks.internal.unnestModel(ws.Model);
        [name, value] = tuningOf(ws, last);
        if strlength(name) > 0 && isfinite(value)
            handles(end+1) = xline(ax, value, ':', 'Color', S.ReferenceColor, 'LineWidth', 1.2);
            labels(end+1) = "chosen (" + string(sprintf('%g', value)) + ")";
        end
        xlabel(ax, names(1));
        if all(contains(labels(1:min(2, end)), "RMSE"))
            [~, units] = patworks.app.internal.responseText(ws.Original, ws.Response);
            ylabel(ax, "RMSE" + units);
        else
            ylabel(ax, "Score");
        end
        legendFor(ax, handles, labels, "northeast");
    else
        emptyNote(ax, 'No CV curve stored');
        ax.XTick = [];
        ax.YTick = [];
    end
    title(ax, "Cross-validation" + suffix, 'Color', titleColor(stale), 'FontWeight', 'normal');
    hold(ax, 'off');
    finishAxes(ax);

    ax = plots.Parity;
    clearAxes(ax);
    hold(ax, 'on');
    cv = ws.CV;
    if ws.Task == "regression" && isstruct(cv) && all(isfield(cv, {'PooledTruth', 'PooledPredictions'})) && ...
            size(cv.PooledPredictions, 2) >= 1
        response = 1;
        if size(cv.PooledTruth, 2) >= ws.Response
            response = ws.Response;
        end
        truth = double(cv.PooledTruth(:, min(response, size(cv.PooledTruth, 2))));
        predicted = double(cv.PooledPredictions(:, min(response, size(cv.PooledPredictions, 2))));
        handles = scatter(ax, truth, predicted, 24, 'o', 'MarkerFaceColor', S.DatasetColors.train, ...
            'MarkerEdgeColor', S.DatasetColors.train, 'MarkerFaceAlpha', S.MarkerAlpha);
        labels = "Calibration (CV)";
        allValues = [truth; predicted];
        statistics = validationStatistics(ws);
        value = ws.Validation;
        if ~isempty(statistics) && isfield(value, 'Predictions') && istable(value.Predictions) && ...
                all(ismember({'Cohort', 'Reference', 'Predicted'}, value.Predictions.Properties.VariableNames))
            rows = value.Predictions;
            test = ~startsWith(lower(string(rows.Cohort)), "cal");
            if any(test)
                reference = double(rows.Reference(test, 1));
                guess = double(rows.Predicted(test, 1));
                handles(end+1) = scatter(ax, reference, guess, 28, 's', 'MarkerFaceColor', S.DatasetColors.test, ...
                    'MarkerEdgeColor', S.DatasetColors.test, 'MarkerFaceAlpha', S.MarkerAlpha);
                labels(end+1) = "Test";
                allValues = [allValues; reference; guess];
            end
        end
        allValues = allValues(isfinite(allValues));
        if ~isempty(allValues)
            limits = [min(allValues), max(allValues)];
            if diff(limits) == 0
                limits = limits + [-1 1];
            end
            handles(end+1) = plot(ax, limits, limits, '-', 'Color', S.ReferenceColor, 'LineWidth', 1);
            labels(end+1) = "1:1";
        end
        name = patworks.app.internal.responseText(ws.Original, ws.Response);
        xlabel(ax, "Reference" + name);
        ylabel(ax, "Predicted" + name);
        legendFor(ax, handles, labels, "northwest");
    else
        emptyNote(ax, 'No regression CV predictions stored');
        ax.XTick = [];
        ax.YTick = [];
    end
    title(ax, "Predicted vs reference" + suffix, 'Color', titleColor(stale), 'FontWeight', 'normal');
    hold(ax, 'off');
    finishAxes(ax);
end

function emptyNote(ax, words)
    % A message in an empty plot. The unit is set: a text in uiaxes is in
    % pixels, not in points as in axes, so a size worked out in points
    % came out a quarter too small on Windows.
    T = patworks.app.internal.AppTheme;
    text(ax, 0.5, 0.5, words, 'Units', 'normalized', 'HorizontalAlignment', 'center', ...
        'FontUnits', 'pixels', 'FontSize', T.FontSize, 'Color', T.MutedText, 'Tag', 'SummaryNote');
end

function clearAxes(ax)
    % Empty a summary plot for a redraw; its Tag and style stay.
    cla(ax);
    legend(ax, 'off');
    xlabel(ax, '');
    ylabel(ax, '');
    ax.XTickMode = 'auto';
    ax.YTickMode = 'auto';
end

function finishAxes(ax)
    % The PATworks style, with the small legend of a summary plot.
    T = patworks.app.internal.AppTheme;
    T.styleAxes(ax, "scatter");
    if ~isempty(ax.Legend)
        T.styleLegend(ax.Legend, T.StatusFontSize);
    end
end

function legendFor(ax, handles, labels, location)
    if isempty(handles)
        return
    end
    lgd = legend(ax, handles, cellstr(labels), 'Location', location, 'Box', 'off');
    patworks.plotting.internal.enableInteractiveLegend(lgd);
end

function color = titleColor(stale)
    T = patworks.app.internal.AppTheme;
    color = T.Text;
    if stale
        color = T.Error;
    end
end
