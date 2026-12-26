classdef WorkflowState
    %WorkflowState - The decisions of an app workflow, with stale tracking
    %   WS = patworks.app.WorkflowState(D) starts a workflow on the
    %   patworks.SpectralData D. WS holds what the app windows hand back,
    %   one stage at a time: the curation (Data), what was explored
    %   (Explore), the CV splits (CVScheme), the preprocessing recipe
    %   (Preprocessing), the variable selection (VariableSelection) and the
    %   model with its fit and CV (Model or Classification). It has no
    %   graphics and fits nothing: every fitted value comes from a window
    %   (or from your own call), and generateCode(WS) writes one script of
    %   public API calls that makes them again.
    %
    %   The original data is kept as given; Data is always
    %   apply(Curation, Original), never stored twice. Everything learned
    %   from data is learned on the calibration rows (Role "calibration",
    %   or every row without roles) by the windows; the state only records.
    %
    %   Stale tracking. Every stage has a stamp that changes when its value
    %   changes; a stage records the stamps of its inputs when it is set.
    %   isStale(WS, STAGE) is true when an input changed since (or an
    %   upstream stage is itself stale). Nothing is recomputed: a stale
    %   stage keeps its value until you set it again. The inputs are
    %       explore   - the rows and columns of Data
    %       splits    - the rows of Data
    %       recipe    - the columns of Data (the axis)
    %       selection - the rows and columns of Data, the task (and
    %                   response: a selection is chosen for one y),
    %                   splits, recipe
    %       model     - the rows and columns of Data, the task (and
    %                   response), splits, recipe, selection
    %       diagnostics, validation - the inputs of the model and the model
    %   A curation that only excludes scans keeps the recipe current; one
    %   that cuts axis ranges keeps the splits current. Several windows can
    %   be open at once: take T = inputStamps(WS, STAGE) when a window
    %   opens and pass InputStamps=T when its result is accepted. If an
    %   input changed while the window was open, the stage is stale as soon
    %   as it is accepted.
    %
    %   Options:
    %       DataName - the name of the original data in the generated
    %                  script (default: the name of the variable passed,
    %                  else "data")
    %       Task     - "regression" (default) or "classification"
    %       Response - regression: the column of D.Y to model (default 1)
    %
    %   Properties (read-only; set them with the methods):
    %       Original, DataName  - the data as given and its script name
    %       Curation            - the patworks.Curation record
    %       Data                - apply(Curation, Original) (dependent)
    %       Calibration         - the calibration rows of Data (dependent)
    %       Task, Response      - what the model predicts
    %       Explore             - the accepted result of patworks.app.Explore
    %                             (PCA, Fitted, T2, Q, Map, Samples)
    %       Splits, SplitsScheme - makeSplits struct over the calibration
    %                             rows, and the makeSplits options that make
    %                             it ([]: the splits are written as given)
    %       Recipe              - unfitted preprocessing Pipeline ([] = none)
    %       Selection           - struct: Kind ("none", "selector" or
    %                             "ranges"), Step (the unfitted step after
    %                             the recipe) and Ranges (axis units)
    %       Model, Fitted, CV   - unfitted Pipeline, its fit on the
    %                             calibration rows and its crossValidate
    %       CVOptions           - the crossValidate options of CV besides
    %                             Splits (Scoring, NJobs, Seed, ...); []:
    %                             read from CV, its sample weights
    %                             (PooledWeights) included
    %       ModelCurve          - the CV curve the Model or Classification
    %                             window handed back with the model
    %                             (result(APP).Curve: one row per tuning
    %                             value); [] when set by setModel. Shown,
    %                             never written in the script
    %       Source              - how Original was read from a file
    %                             (fromFile): struct with Reader
    %                             ("readTable" or "importSpectra"), File
    %                             (absolute path) and Options (the
    %                             reader's name-value options); [] when
    %                             the data was given
    %       Diagnostics, Validation - the accepted results of those windows
    %                             (without Restore); the script notes them
    %                             as comments (their windows write their
    %                             own code). Accepting Validation records
    %                             that the test rows were seen
    %       Restores            - the Restore field of the window result
    %                             that set each stage, one field per stage:
    %                             reopen the window with Restore= (never
    %                             compared, not in the script). A setter
    %                             call empties it: the window no longer
    %                             shows the stage's value
    %       TestSeenAt          - revision at which test-row results were
    %                             first accepted (0: never)
    %       Revision, Stamps    - the counter and the stamp of every aspect.
    %                             Revisions only increase and are never
    %                             handed out twice in a MATLAB session
    %                             (also not after an older state is used
    %                             again, as undo does, or after load), so
    %                             a stamp names one value of its aspect.
    %                             They are large numbers (they start from
    %                             the clock); compare them, do not count
    %                             on their values
    %       FormatVersion       - the version of this record
    %
    %   Methods (each returns a new state; value semantics):
    %       accept(WS, WINDOW, R, InputStamps=T) - store result R of the
    %                         window WINDOW ("Data", "Explore", "CVScheme",
    %                         "Preprocessing", "VariableSelection", "Model",
    %                         "Classification", "Diagnostics", "Validation")
    %       setCuration(WS, C), setSplits(WS, S, Scheme=O),
    %       setRecipe(WS, P), setSelection(WS, KIND, STEP, Ranges=R),
    %       setModel(WS, M, Fitted=F, CV=CV, CVOptions=O, Splits=S,
    %                Response=K, Task=T, TestSeen=TF),
    %       setExplore(WS, R), setTask(WS, TASK, Response=K)
    %                       - set one stage directly (each takes
    %                         InputStamps= except setCuration and setTask)
    %       WorkflowState.fromFile(FILE) - start a workflow on the spectra
    %                         of a file read by patworks.io (the script
    %                         reads the file again)
    %       useDefaultSplits(WS) - the splits every window uses by default
    %                         (patworks.app.internal.defaultSplits)
    %       clearStage(WS, STAGE) - forget a stage (data: no curation)
    %       save(WS, FILE), WorkflowState.load(FILE) - a MAT file
    %   Use:
    %       inputStamps(WS, STAGE)  - the stamps of the stage's inputs now
    %       isStale(WS, STAGE), status(WS, STAGE), staleStages(WS),
    %       overview(WS)            - status of every stage (a table)
    %       responses(WS)           - y of the calibration rows
    %       modelRecipe(WS)         - Recipe and the selection step in one
    %                                 Pipeline: Recipe= of the model windows
    %       generateCode(WS)        - the whole workflow as one script
    %       exportStudy(WS, FOLDER) - the script, the data (or its
    %                                 fingerprints), the stage values,
    %                                 tables and a manifest in a new
    %                                 folder; patworks.app.replayStudy
    %                                 runs it again and checks it
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       ws = patworks.app.WorkflowState(d);
    %       ws = setCuration(ws, patworks.Curation().excludeRange(1880, 2250));
    %       ws = useDefaultSplits(ws);
    %       ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
    %       model = patworks.Pipeline([ws.Recipe.Steps, {patworks.regression.PLS(NumComponents=3)}]);
    %       ws = setModel(ws, model, Fitted=fit(model, ws.Calibration, responses(ws)));
    %       ws = setCuration(ws, patworks.Curation());   % the cut is undone
    %       isStale(ws, "model")                         % true: reopen Model
    %       disp(generateCode(ws))
    %
    %   See also patworks.Curation, patworks.app.Data, patworks.app.Model,
    %       patworks.app.replayStudy, patworks.app.internal.defaultSplits

    properties (Constant)
        % The stages in workflow order.
        StageNames = ["data" "explore" "splits" "recipe" "selection" "model" "diagnostics" "validation"]
        % The windows accept takes results of.
        WindowNames = ["Data" "Explore" "CVScheme" "Preprocessing" "VariableSelection" ...
            "Model" "Classification" "Diagnostics" "Validation"]
    end

    properties (SetAccess = private)
        FormatVersion (1,1) double = 1
        Original = []
        DataName (1,1) string = "data"
        Curation (1,1) patworks.Curation = patworks.Curation()
        Task (1,1) string = "regression"
        Response (1,1) double = 1
        Explore = []
        Splits = []
        SplitsScheme = []
        Recipe = []
        Selection = struct('Kind', "none", 'Step', [], 'Ranges', zeros(0, 2))
        Model = []
        Fitted = []
        CV = []
        CVOptions = []
        Diagnostics = []
        Validation = []
        ModelCurve = []
        Source = []
        Restores = struct('data', [], 'explore', [], 'splits', [], 'recipe', [], ...
            'selection', [], 'model', [], 'diagnostics', [], 'validation', [])
        TestSeenAt (1,1) double = 0
        ModelAcceptedAt (1,1) double = 0
        Revision (1,1) double = 0
        Stamps = struct('rows', 0, 'columns', 0, 'task', 0, 'explore', 0, 'splits', 0, ...
            'recipe', 0, 'selection', 0, 'model', 0, 'diagnostics', 0, 'validation', 0)
        Inputs = struct('explore', [], 'splits', [], 'recipe', [], 'selection', [], 'model', [], ...
            'diagnostics', [], 'validation', [])
    end

    properties (Dependent)
        Data          % apply(Curation, Original)
        Calibration   % the calibration rows of Data
    end

    methods
        function obj = WorkflowState(data, options)
            %WorkflowState - Start a workflow on a SpectralData
            arguments
                data (1,1) patworks.SpectralData
                options.DataName {mustBeTextScalar} = ""
                options.Task {mustBeTextScalar, mustBeMember(options.Task, ["regression", "classification"])} = "regression"
                options.Response (1,1) {mustBeNumeric, mustBeInteger, mustBePositive} = 1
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
            if ~isvarname(name)
                error('patworks:app:VariableName', '"%s" is not a valid MATLAB variable name.', name);
            end
            obj.Original = data;
            obj.DataName = name;
            obj.Task = string(options.Task);
            obj.Response = double(options.Response);
            obj = obj.bump("rows");
            obj = obj.bump("columns");
            obj = obj.bump("task");
        end

        function value = get.Data(obj)
            value = obj.Curation.apply(obj.Original);
        end

        function value = get.Calibration(obj)
            value = obj.Data;
            isCal = patworks.app.internal.calibrationRows(value, ...
                Purpose="the workflow fits on those rows");
            if ~all(isCal)
                value = value.role("calibration");
            end
        end

        function y = responses(obj)
            %responses - The responses of the calibration rows
            %   Y = responses(WS) is Calibration.Y(:, Response) for
            %   regression and string(Calibration.classLabels()) for
            %   classification: the y the model windows fit on. A
            %   regression on data without Y is an error
            %   (patworks:app:NoResponse), as is a Response that is not a
            %   column of Y (patworks:app:Response); the stages that do
            %   not read y (curation, Explore, splits without labels,
            %   recipe) work without them.
            %
            %   See also setTask
            arguments
                obj (1,1) patworks.app.WorkflowState
            end
            cal = obj.Calibration;
            if obj.Task == "classification"
                y = string(cal.classLabels());
            else
                Y = cal.Y;
                if isempty(Y)
                    error('patworks:app:NoResponse', ...
                        'The data has no response (Y) to model: only the stages without y can be set.');
                end
                if obj.Response > size(Y, 2)
                    error('patworks:app:Response', ...
                        'Response %d is not a column of Y (the data has %d response(s)): use setTask(WS, "regression", Response=K).', ...
                        obj.Response, size(Y, 2));
                end
                y = Y(:, obj.Response);
            end
        end

        % ---- stamps ---------------------------------------------------------

        function value = inputStamps(obj, stage)
            %inputStamps - The current stamps of a stage's inputs
            %   T = inputStamps(WS, STAGE) is a struct, one field per input
            %   of STAGE (see the class help). Take it when a window opens
            %   and pass it as InputStamps= when its result is accepted.
            %
            %   See also isStale, accept
            arguments
                obj (1,1) patworks.app.WorkflowState
                stage {mustBeTextScalar}
            end
            stage = checkStage(stage);
            value = struct();
            aspects = inputsOf(stage);
            for k = 1:numel(aspects)
                value.(aspects(k)) = obj.Stamps.(aspects(k));
            end
        end

        function tf = isStale(obj, stage)
            %isStale - True when an input of a stage changed after it was set
            %   TF = isStale(WS, STAGE) is true when STAGE is set and one of
            %   its inputs has another stamp than when it was set, or an
            %   upstream stage is stale. An empty stage and "data" are
            %   never stale.
            %
            %   See also inputStamps, status, staleStages
            arguments
                obj (1,1) patworks.app.WorkflowState
                stage {mustBeTextScalar}
            end
            stage = checkStage(stage);
            tf = false;
            if stage == "data" || isempty(obj.Inputs.(stage))
                return
            end
            if ~isequal(obj.Inputs.(stage), obj.inputStamps(stage))
                tf = true;
                return
            end
            upstream = intersect(inputsOf(stage), ...
                patworks.app.WorkflowState.StageNames, 'stable');
            for k = 1:numel(upstream)
                if obj.isStale(upstream(k))
                    tf = true;
                    return
                end
            end
        end

        function value = status(obj, stage)
            %status - "empty", "done" or "stale"
            %   S = status(WS, STAGE). The data stage is always "done".
            %
            %   See also isStale, overview
            arguments
                obj (1,1) patworks.app.WorkflowState
                stage {mustBeTextScalar}
            end
            stage = checkStage(stage);
            if stage ~= "data" && isempty(obj.Inputs.(stage))
                value = "empty";
            elseif obj.isStale(stage)
                value = "stale";
            else
                value = "done";
            end
        end

        function value = staleStages(obj)
            %staleStages - The stages that are stale, in workflow order
            %
            %   See also isStale
            arguments
                obj (1,1) patworks.app.WorkflowState
            end
            names = patworks.app.WorkflowState.StageNames;
            value = names(arrayfun(@(s) obj.isStale(s), names));
        end

        function value = overview(obj)
            %overview - One row per stage: Stage, Status, Stamp, Inputs
            %   T = overview(WS) is a table for a sidebar: the stage, its
            %   status ("empty", "done", "stale"), its stamp and its inputs.
            %
            %   See also status
            arguments
                obj (1,1) patworks.app.WorkflowState
            end
            names = patworks.app.WorkflowState.StageNames.';
            count = numel(names);
            [statuses, inputs] = deal(strings(count, 1));
            stamps = zeros(count, 1);
            for k = 1:count
                statuses(k) = obj.status(names(k));
                inputs(k) = strjoin(inputsOf(names(k)), ", ");
                if names(k) == "data"
                    stamps(k) = max(obj.Stamps.rows, obj.Stamps.columns);
                else
                    stamps(k) = obj.Stamps.(names(k));
                end
            end
            value = table(names, statuses, stamps, inputs, ...
                'VariableNames', {'Stage', 'Status', 'Stamp', 'Inputs'});
        end

        % ---- setting stages -------------------------------------------------

        function obj = accept(obj, window, result, options)
            %accept - Store the result of an app window in its stage
            %   WS = accept(WS, WINDOW, R) stores R = result(APP) of the
            %   window WINDOW:
            %       "Data"              - R.Curation; R.Data must be
            %                             apply(R.Curation, WS.Original)
            %                             (patworks:app:OtherData)
            %       "Explore"           - R without Restore (PCA, Fitted,
            %                             T2, Q, Map, Samples)
            %       "CVScheme"          - R.Splits and R.Scheme (a bare split
            %                             struct is taken as R.Splits)
            %       "Preprocessing"     - R.Recipe
            %       "VariableSelection" - R.Selection (Kind, Step, Ranges);
            %                             with current inputs R.Splits must
            %                             be WS.Splits and R.Recipe the
            %                             recipe with the step. R.Decision
            %                             "none" (nothing accepted or
            %                             dismissed) changes no stage
            %       "Model"             - R.Model, R.Fitted, R.CV,
            %                             R.CVOptions, R.Splits (the CV
            %                             splits: with current inputs they
            %                             must be WS.Splits, and R.Model
            %                             must start with modelRecipe(WS))
            %                             and R.Response; task "regression"
            %       "Classification"    - the same; task "classification";
            %                             R.Response (the class column)
            %                             must be that of WS.Original
            %       "Diagnostics", "Validation" - R without Restore
            %   A model result with test results (TestPredicted or
            %   TestReport) records that the test rows were seen. R.Restore
            %   is kept in WS.Restores. WS = accept(..., InputStamps=T)
            %   records T, taken by inputStamps when the window opened, as
            %   the stage's inputs.
            %
            %   See also inputStamps, isStale
            arguments
                obj (1,1) patworks.app.WorkflowState
                window {mustBeTextScalar}
                result
                options.InputStamps = []
            end
            window = string(window);
            if ~ismember(window, patworks.app.WorkflowState.WindowNames)
                error('patworks:app:UnknownWindow', 'Unknown window "%s"; use one of: %s.', ...
                    window, strjoin(patworks.app.WorkflowState.WindowNames, ", "));
            end
            ticket = options.InputStamps;
            restore = [];
            if isstruct(result) && isscalar(result) && isfield(result, 'Restore')
                restore = result.Restore;
            end
            switch window
                case "Data"
                    needFields(result, ["Data" "Curation"], window);
                    if ~isa(result.Curation, 'patworks.Curation') || ...
                            ~isequaln(result.Data, curatedOrEmpty(result.Curation, obj.Original))
                        error('patworks:app:OtherData', ...
                            'The Data result is for other data: open Data on WS.Original.');
                    end
                    obj = obj.setCuration(result.Curation);
                    stage = "data";
                case "Explore"
                    needFields(result, ["PCA" "Fitted"], window);
                    value = result;
                    if isfield(value, 'Restore')
                        value = rmfield(value, 'Restore');
                    end
                    obj = obj.setExplore(value, InputStamps=ticket);
                    stage = "explore";
                case "CVScheme"
                    scheme = [];
                    if isstruct(result) && isscalar(result) && isfield(result, 'Splits') && ...
                            ~isfield(result, 'TrainIndices')
                        splits = result.Splits;
                        if isfield(result, 'Scheme')
                            scheme = result.Scheme;
                        end
                    else
                        splits = result;
                    end
                    obj = obj.setSplits(splits, Scheme=scheme, InputStamps=ticket);
                    stage = "splits";
                case "Preprocessing"
                    needFields(result, "Recipe", window);
                    obj = obj.setRecipe(result.Recipe, InputStamps=ticket);
                    stage = "recipe";
                case "VariableSelection"
                    needFields(result, "Selection", window);
                    selection = result.Selection;
                    needFields(selection, ["Kind" "Step" "Ranges"], window + " Selection");
                    stage = "selection";
                    if isfield(result, 'Decision') && string(result.Decision) == "none"
                        % Nothing accepted or dismissed: no decision to
                        % record. The stage stays as it was; the window can
                        % be reopened where it was left.
                        obj.Restores.(stage) = restore;
                        return
                    end
                    if obj.isCurrent(stage, ticket)
                        obj.checkSelectionInputs(result, selection);
                    end
                    obj = obj.setSelection(selection.Kind, selection.Step, ...
                        Ranges=selection.Ranges, InputStamps=ticket);
                case {"Diagnostics", "Validation"}
                    % Kept as handed back (without Restore); nothing
                    % downstream reads them. Validation predictions of the
                    % test rows mean those rows have been seen.
                    stage = lower(window);
                    if ~(isstruct(result) && isscalar(result))
                        error('patworks:app:ResultShape', ...
                            'This is not result(APP) of patworks.app.%s.', window);
                    end
                    value = result;
                    if isfield(value, 'Restore')
                        value = rmfield(value, 'Restore');
                    end
                    changed = ~isequaln(obj.(window), value);
                    obj.(window) = value;
                    obj = obj.record(stage, changed, ticket);
                    if window == "Validation" && obj.TestSeenAt == 0 && ...
                            isfield(value, 'TestPredicted') && ~isempty(value.TestPredicted)
                        obj.TestSeenAt = obj.Revision;
                    end
                otherwise   % Model, Classification
                    needFields(result, ["Model" "Fitted" "CV"], window);
                    task = "regression";
                    if window == "Classification"
                        task = "classification";
                    end
                    seen = false;
                    for field = ["TestPredicted" "TestReport"]
                        seen = seen || (isfield(result, field) && ~isempty(result.(field)));
                    end
                    extra = {};
                    if isfield(result, 'CVOptions')
                        extra = [extra, {'CVOptions', result.CVOptions}];
                    end
                    if isfield(result, 'Splits')
                        extra = [extra, {'Splits', result.Splits}];
                    end
                    if isfield(result, 'Response') && ~isempty(result.Response)
                        extra = [extra, {'Response', result.Response}];
                    end
                    if obj.isCurrent("model", ticket) && isa(result.Model, 'patworks.Pipeline')
                        % The model windows put the workflow's recipe and
                        % selection in front of the estimator.
                        steps = result.Model.Steps;
                        if ~isequaln(steps(1:end-1), obj.inputSteps())
                            error('patworks:app:OtherRecipe', ['The model was made with another ' ...
                                'recipe than modelRecipe(WS): open the window with Recipe=modelRecipe(WS).']);
                        end
                    end
                    args = [{'Fitted', result.Fitted, 'CV', result.CV, 'Task', task, ...
                        'TestSeen', seen, 'InputStamps', ticket}, extra];
                    obj = obj.setModel(result.Model, args{:});
                    if isfield(result, 'Curve') && istable(result.Curve)
                        obj.ModelCurve = result.Curve;
                    end
                    stage = "model";
            end
            obj.Restores.(stage) = restore;
        end

        function obj = setCuration(obj, curation)
            %setCuration - The curation of the original data
            %   WS = setCuration(WS, C) records the patworks.Curation C. It
            %   must apply to Original (the same errors as apply). Scans
            %   excluded or taken back change the rows; cut ranges change
            %   the columns; a new reason alone changes neither.
            %
            %   See also patworks.Curation
            arguments
                obj (1,1) patworks.app.WorkflowState
                curation (1,1) patworks.Curation
            end
            curation.apply(obj.Original);   % the same checks, the same errors
            data = obj.Original;
            old = obj.Curation;
            rowsChanged = ~isequal(old.keepRows(data), curation.keepRows(data));
            columnsChanged = ~isequal(old.keepColumns(data.Axis), curation.keepColumns(data.Axis));
            obj.Curation = curation;
            obj.Restores.data = [];   % accept sets it again for a window result
            if rowsChanged
                obj = obj.bump("rows");
            end
            if columnsChanged
                obj = obj.bump("columns");
            end
        end

        function obj = setTask(obj, task, options)
            %setTask - Regression or classification, and the response
            %   WS = setTask(WS, TASK, Response=K): TASK is "regression" or
            %   "classification"; K is the column of Y to model
            %   (regression). A change makes the model stale.
            %
            %   See also responses
            arguments
                obj (1,1) patworks.app.WorkflowState
                task {mustBeTextScalar, mustBeMember(task, ["regression", "classification"])}
                options.Response (1,1) {mustBeNumeric, mustBeInteger, mustBePositive} = obj.Response
            end
            task = string(task);
            response = double(options.Response);
            if task ~= obj.Task || response ~= obj.Response
                obj.Task = task;
                obj.Response = response;
                obj = obj.bump("task");
            end
        end

        function obj = setExplore(obj, result, options)
            %setExplore - What was explored (result of patworks.app.Explore)
            %   WS = setExplore(WS, R, InputStamps=T) keeps R as it is.
            %   Nothing downstream depends on it.
            %
            %   See also accept
            arguments
                obj (1,1) patworks.app.WorkflowState
                result
                options.InputStamps = []
            end
            changed = ~isequaln(obj.Explore, result);
            obj.Explore = result;
            obj = obj.record("explore", changed, options.InputStamps);
            obj.Restores.explore = [];   % accept sets it again for a window result
        end

        function obj = setSplits(obj, splits, options)
            %setSplits - The CV splits over the calibration rows
            %   WS = setSplits(WS, S) stores the makeSplits struct S; the
            %   script writes it out as given. WS = setSplits(WS, S,
            %   Scheme=O) also stores O, a struct of makeSplits options
            %   (Method, NumFolds, Groups, Labels, Seed, ...) that makes S
            %   from the calibration rows; the script calls makeSplits with
            %   them (Groups equal to the SampleIDs is written
            %   cal.SampleID, Labels equal to the responses y; the Seed of
            %   a random method is always written). With current inputs, S
            %   must index the calibration rows and O must make S
            %   (patworks:app:SplitsScheme).
            %
            %   S is checked by the rules crossValidate applies before
            %   anything is stored (patworks:app:Splits): every split has
            %   nonempty, distinct training and validation rows that are
            %   finite integers from 1 (or a logical mask with one element
            %   per row), training and validation do not overlap, and gap
            %   rows (GapIndices) overlap neither. A logical mask is kept
            %   as the column of its row numbers; numeric indices are kept
            %   as given, in their order.
            %
            %   See also useDefaultSplits, patworks.modelSelection.makeSplits
            arguments
                obj (1,1) patworks.app.WorkflowState
                splits
                options.Scheme = []
                options.InputStamps = []
            end
            if ~isstruct(splits) || isempty(splits) || ~isfield(splits, 'TrainIndices') || ...
                    ~isfield(splits, 'TestIndices')
                error('patworks:app:Splits', ...
                    'Splits must be a split struct (TrainIndices, TestIndices) from makeSplits.');
            end
            scheme = options.Scheme;
            if ~isempty(scheme) && ~(isstruct(scheme) && isscalar(scheme))
                error('patworks:app:SplitsScheme', ...
                    'Scheme must be a struct of makeSplits options, or [].');
            end
            current = obj.isCurrent("splits", options.InputStamps);
            if current
                count = obj.Calibration.NumSamples;
                largest = cellfun(@(v) max([reshape(double(v), [], 1); 0]), ...
                    [{splits.TrainIndices}, {splits.TestIndices}]);
                if any(largest > count)
                    error('patworks:app:SplitsRows', ...
                        'The splits index more rows than the %d calibration rows.', count);
                end
            else
                count = splitsExtent(splits);   % made on other rows: as many as they index
            end
            splits = checkedSplits(splits, count);
            if current
                if ~isempty(scheme)
                    pairs = schemePairs(scheme);
                    remade = patworks.modelSelection.makeSplits(count, pairs{:});
                    if ~isequaln(remade, splits)
                        error('patworks:app:SplitsScheme', ...
                            'makeSplits with the Scheme options does not make these splits.');
                    end
                end
            end
            changed = ~isequaln(obj.Splits, splits) || ~isequaln(obj.SplitsScheme, scheme);
            obj.Splits = splits;
            obj.SplitsScheme = scheme;
            obj = obj.record("splits", changed, options.InputStamps);
            obj.Restores.splits = [];   % accept sets it again for a window result
        end

        function obj = useDefaultSplits(obj)
            %useDefaultSplits - The default design of the windows as the splits
            %   WS = useDefaultSplits(WS) sets the splits of
            %   patworks.app.internal.defaultSplits on the calibration rows:
            %   venetian blinds, 5 splits, Groups=SampleIDs when they
            %   repeat, Labels=classes for classification. It is the
            %   design a window shows when it gets no splits.
            %
            %   See also setSplits, patworks.app.internal.defaultSplits
            arguments
                obj (1,1) patworks.app.WorkflowState
            end
            cal = obj.Calibration;
            args = {'SampleIDs', cal.SampleID};
            y = [];
            if obj.Task == "classification"
                y = obj.responses();
                args = [args, {'Classes', y}];
            end
            design = patworks.app.internal.defaultSplits(cal.NumSamples, args{:});
            scheme = struct('Method', "venetian", 'NumFolds', design.NumFolds);
            if design.Grouped
                scheme.Groups = cal.SampleID;
            end
            if design.Stratified
                scheme.Labels = y;
            end
            obj = obj.setSplits(design.Splits, Scheme=scheme);
        end

        function obj = setRecipe(obj, recipe, options)
            %setRecipe - The unfitted preprocessing recipe
            %   WS = setRecipe(WS, P, InputStamps=T): P is an unfitted
            %   patworks.Pipeline of preprocessing steps, or [] for none.
            %   Keep the variable selection out of it (setSelection).
            %
            %   See also setSelection, modelRecipe
            arguments
                obj (1,1) patworks.app.WorkflowState
                recipe
                options.InputStamps = []
            end
            if ~(isempty(recipe) && isnumeric(recipe)) && ~(isa(recipe, 'patworks.Pipeline') && isscalar(recipe))
                error('patworks:app:Recipe', 'The recipe must be an unfitted patworks.Pipeline or [].');
            end
            if isnumeric(recipe)
                recipe = [];
            end
            changed = ~isequaln(obj.Recipe, recipe);
            obj.Recipe = recipe;
            obj = obj.record("recipe", changed, options.InputStamps);
            obj.Restores.recipe = [];   % accept sets it again for a window result
        end

        function obj = setSelection(obj, kind, step, options)
            %setSelection - The variable selection after the recipe
            %   WS = setSelection(WS, KIND, STEP, Ranges=R, InputStamps=T):
            %   KIND "selector" (STEP is an unfitted selector, refitted in
            %   every fold), "ranges" (STEP keeps the accepted ranges R,
            %   n-by-2 in axis units) or "none" (STEP is []: decided
            %   against a selection).
            %
            %   See also setRecipe, modelRecipe
            arguments
                obj (1,1) patworks.app.WorkflowState
                kind {mustBeTextScalar, mustBeMember(kind, ["none", "selector", "ranges"])}
                step
                options.Ranges (:,2) {mustBeNumeric, mustBeReal} = zeros(0, 2)
                options.InputStamps = []
            end
            kind = string(kind);
            if kind == "none"
                if ~isempty(step)
                    error('patworks:app:Selection', 'A selection of kind "none" has no step.');
                end
                step = [];
            elseif ~(isa(step, 'patworks.Transformer') && isscalar(step))
                error('patworks:app:Selection', 'The selection step must be one unfitted Transformer.');
            end
            value = struct('Kind', kind, 'Step', step, 'Ranges', double(options.Ranges));
            changed = ~isequaln(obj.Selection, value);
            obj.Selection = value;
            obj = obj.record("selection", changed, options.InputStamps);
            obj.Restores.selection = [];   % accept sets it again for a window result
        end

        function obj = setModel(obj, model, options)
            %setModel - The model, its fit and its cross-validation
            %   WS = setModel(WS, M, Fitted=F, CV=CV, CVOptions=O) stores the
            %   unfitted Pipeline M, F = fit(M, Calibration, responses(WS))
            %   and CV = crossValidate(M, Calibration, y, Splits=Splits,
            %   O{:}) ([] when not run); O is a struct of the other
            %   crossValidate options (Scoring, NJobs, Seed, ...; [] to
            %   read them from CV). Task=TASK and Response=K set the task
            %   and the response (default: the current ones); for
            %   classification K is the class column the classifier was
            %   fitted on, which must be that of WS.Original with current
            %   inputs (patworks:app:Response). Splits=S
            %   names the splits the CV used. With current inputs a CV
            %   needs the splits and must use them (patworks:app:NoSplits,
            %   patworks:app:CVSplits). TestSeen=true records that results
            %   on the test rows were seen when the model was chosen.
            %
            %   With current inputs the state checks what it can check, so
            %   that generateCode makes the same values again:
            %     - the CV scored the rows of WS.Splits: CV.Splits, its
            %       TrainIndices, TestIndices and PooledSampleIndices, the
            %       fold count and the rows of every fold's predictions
            %       must be those of WS.Splits, fold by fold and in order
            %       (patworks:app:CVSplits); a CV that keeps none of
            %       CV.Splits, TestIndices or PooledSampleIndices cannot
            %       be checked: run it again with Splits=WS.Splits
            %       (patworks:app:CVUnverified)
            %     - the CV scored responses(WS) (PooledTruth,
            %       patworks:app:CVResponse)
            %     - the sample weights the CV was scored with
            %       (PooledWeights): O.SampleWeights must give them
            %       (patworks:app:CVOptions); with O = [] they are read
            %       from CV in calibration-row order (a row validated
            %       more than once must have one weight; a row never
            %       validated does not enter the score and is written
            %       with weight 0)
            %     - F is fit(M, Calibration, responses(WS)): F and that fit
            %       predict the calibration rows alike (relative 1e-8),
            %       else patworks:app:FittedModel. This fits M once more
            %       when F is new
            %     - a regression response that is not a column of Y
            %       (patworks:app:Response, patworks:app:NoResponse)
            %   A refused call leaves WS as it was (value semantics).
            %
            %   See also accept, generateCode
            arguments
                obj (1,1) patworks.app.WorkflowState
                model {mustBeScalarOrEmpty}
                options.Fitted = []
                options.CV = []
                options.CVOptions = []
                options.Splits = []
                options.Response {mustBeScalarOrEmpty} = []
                options.Task {mustBeTextScalar, mustBeMember(options.Task, ["", "regression", "classification"])} = ""
                options.TestSeen (1,1) logical = false
                options.InputStamps = []
            end
            if isempty(model) || ~isobject(model)
                error('patworks:app:Model', 'The model must be an unfitted estimator or Pipeline.');
            end
            cv = options.CV;
            if ~isempty(cv) && ~(isstruct(cv) && isscalar(cv) && all(isfield(cv, {'Scoring', 'Seed'})))
                error('patworks:app:CV', 'CV must be a crossValidate result or [].');
            end
            cvOptions = options.CVOptions;
            if ~isempty(cvOptions) && ~(isstruct(cvOptions) && isscalar(cvOptions))
                error('patworks:app:CV', 'CVOptions must be a struct of crossValidate options or [].');
            end
            if ~isempty(options.Splits) && ~isstruct(options.Splits)
                error('patworks:app:Splits', 'Splits must be the split struct the CV used, or [].');
            end
            task = string(options.Task);
            if strlength(task) == 0
                task = obj.Task;
            end
            response = obj.Response;
            classColumn = [];
            if ~isempty(options.Response)
                if task == "classification"
                    if ~((isstring(options.Response) || ischar(options.Response)) && ...
                            isscalar(string(options.Response)))
                        error('patworks:app:Response', ...
                            'For classification Response is the class column of the data (text).');
                    end
                    classColumn = string(options.Response);
                else
                    if ~(isnumeric(options.Response) && isreal(options.Response) && ...
                            isfinite(options.Response) && options.Response == fix(options.Response) && ...
                            options.Response >= 1)
                        error('patworks:app:Response', 'Response must be a column number of Y.');
                    end
                    response = double(options.Response);
                end
            end
            obj = obj.setTask(task, Response=response);
            ticket = options.InputStamps;
            if ~isempty(ticket) && isstruct(ticket) && isfield(ticket, 'task')
                ticket.task = obj.Stamps.task;   % the model decides the task
            end
            current = obj.isCurrent("model", ticket);
            if current && ~isempty(classColumn) && classColumn ~= string(obj.Original.ClassColumn)
                error('patworks:app:Response', ...
                    'The classifier was fitted on the classes of "%s", not on the class column of WS.Original ("%s").', ...
                    classColumn, string(obj.Original.ClassColumn));
            end
            if current && ~isempty(options.Splits)
                if isempty(obj.Splits)
                    error('patworks:app:NoSplits', ...
                        'Set the splits first (useDefaultSplits or CVScheme): the model must use them.');
                end
                if ~isequaln(options.Splits, obj.Splits)
                    error('patworks:app:CVSplits', 'The model was made on other splits than WS.Splits.');
                end
            end
            if current && task == "regression"
                obj.responses();   % a response that is not a column of Y: a named error here
            end
            if ~isempty(cv) && current
                if isempty(obj.Splits)
                    error('patworks:app:NoSplits', ...
                        'Set the splits first (useDefaultSplits or CVScheme): the CV must use them.');
                end
                count = obj.Calibration.NumSamples;
                obj.checkCVDesign(cv, count);
                obj.checkCVResponses(cv);
                if isempty(cvOptions)
                    [~, note, ok] = inferredCVOptions(cv, count);
                    if ~ok
                        error('patworks:app:CVOptions', ['The CV was scored with sample weights that ' ...
                            'cannot be written for the calibration rows (%s): pass CVOptions= with ' ...
                            'its SampleWeights, or run the CV again.'], note);
                    end
                else
                    checkCVOptions(cv, cvOptions, count);
                end
            end
            if current && ~isempty(options.Fitted) && ~(isequaln(model, obj.Model) && ...
                    isequaln(options.Fitted, obj.Fitted) && obj.status("model") == "done")
                obj.checkFitted(model, options.Fitted);   % a model accepted before was checked then
            end
            changed = ~isequaln(obj.Model, model) || ~isequaln(obj.Fitted, options.Fitted) || ...
                ~isequaln(obj.CV, cv) || ~isequaln(obj.CVOptions, cvOptions);
            obj.Model = model;
            obj.Fitted = options.Fitted;
            obj.CV = cv;
            obj.CVOptions = cvOptions;
            obj.ModelCurve = [];   % accept keeps the curve a window handed back
            obj = obj.record("model", changed, ticket);
            obj.Restores.model = [];   % accept sets it again for a window result
            obj.ModelAcceptedAt = obj.Revision;
            if options.TestSeen && obj.TestSeenAt == 0
                obj.TestSeenAt = obj.Revision;
            end
        end

        function obj = clearStage(obj, stage)
            %clearStage - Forget a stage
            %   WS = clearStage(WS, STAGE) empties STAGE; the stages that
            %   used it become stale. Clearing "data" removes the curation
            %   (the original is kept).
            %
            %   See also status
            arguments
                obj (1,1) patworks.app.WorkflowState
                stage {mustBeTextScalar}
            end
            stage = checkStage(stage);
            if stage == "data"
                obj = obj.setCuration(patworks.Curation());
                return
            end
            if isempty(obj.Inputs.(stage))
                return
            end
            switch stage
                case "explore"
                    obj.Explore = [];
                case "splits"
                    obj.Splits = [];
                    obj.SplitsScheme = [];
                case "recipe"
                    obj.Recipe = [];
                case "selection"
                    obj.Selection = struct('Kind', "none", 'Step', [], 'Ranges', zeros(0, 2));
                case "model"
                    obj.Model = [];
                    obj.Fitted = [];
                    obj.CV = [];
                    obj.CVOptions = [];
                    obj.ModelCurve = [];
                    obj.ModelAcceptedAt = 0;
                case "diagnostics"
                    obj.Diagnostics = [];
                case "validation"
                    obj.Validation = [];
            end
            obj.Inputs.(stage) = [];
            obj.Restores.(stage) = [];
            obj = obj.bump(stage);
        end

        function value = modelRecipe(obj)
            %modelRecipe - The recipe and the selection step in one Pipeline
            %   P = modelRecipe(WS) is the unfitted Pipeline of the recipe
            %   steps followed by the selection step ([] when there is
            %   neither): pass it as Recipe= to Model and Classification.
            %
            %   See also setRecipe, setSelection
            arguments
                obj (1,1) patworks.app.WorkflowState
            end
            steps = obj.inputSteps();
            value = [];
            if ~isempty(steps)
                value = patworks.Pipeline(steps);
            end
        end

        % ---- script and file ------------------------------------------------

        function code = generateCode(obj)
            %generateCode - The whole workflow as one MATLAB script
            %   CODE = generateCode(WS) reads the original data from the
            %   variable named DataName (a workflow started by fromFile
            %   first reads it from the file with the same patworks.io
            %   call, isequal to Original) and defines, with public API only:
            %       curated  - apply(Curation, Original) (Data)
            %       cal, y   - the calibration rows and their responses
            %       pca, pcaFitted - Explore.PCA and Explore.Fitted
            %       t2, q    - Explore.T2 and Explore.Q (their limits)
            %       exploreSamples - Explore.Samples (the selected scans)
            %       splits   - Splits
            %       recipe   - Recipe ([] for none)
            %       selector - Selection.Step
            %       model, fitted, cv - Model, Fitted, CV
            %   for the stages that are set, each identical (isequal) to
            %   the property of WS; seeds are written out. That is the
            %   whole isequal contract: the Diagnostics and Validation
            %   stages are recorded in WS but only noted as comments (the
            %   script makes no diagnostics or validation variable; their
            %   windows' Copy as code makes their tables), an Explore Map
            %   from UMAP or t-SNE is not written, and the stamps,
            %   Restores and TestSeenAt are bookkeeping of WS, not part of
            %   any stage. A stale stage is written as comments (it was
            %   made from other inputs and would not give the stored value). The model is written as
            %   recipe.Steps, then selector, then its other steps, so
            %   Pipeline([recipe.Steps, {selector}]) is the recipe the model
            %   windows got (VariableSelection's Recipe). An object whose
            %   constructor call cannot be written is an error
            %   (patworks:app:NoCode).
            %
            %   See also patworks.Curation/generateCode
            arguments
                obj (1,1) patworks.app.WorkflowState
            end
            assigned = ["curated" "cal" "y" "splits" "recipe" "selector" "model" "fitted" ...
                "cv" "excluded" "ids" "scan" "cut" "pca" "pcaFitted" "t2" "q" "exploreRows" ...
                "exploreIDs" "exploreScans" "exploreSamples"];
            lines = ["% Workflow assembled by patworks.app.WorkflowState", ...
                "% The original data " + obj.DataName + " is read, never changed."];
            if ~isempty(obj.Source)
                lines = [lines, obj.sourceLines()];
            end
            [name, lines] = patworks.app.internal.scriptName(obj.DataName, lines, assigned);
            lines = [lines, "", obj.Curation.generateCode(name, obj.Original), ...
                "curated = " + name + "Curated;"];
            isCal = patworks.app.internal.calibrationRows(obj.Data, ...
                Purpose="the workflow fits on those rows");
            if all(isCal)
                lines(end+1) = "cal = curated;   % every row is a calibration row";
            else
                lines(end+1) = "cal = curated.role(""calibration"");";
            end
            hasModel = ~isempty(obj.Inputs.model);
            scheme = obj.SplitsScheme;
            y = [];
            usesY = hasModel;
            if ~hasModel && isstruct(scheme) && ~isempty(obj.Inputs.splits) && ...
                    any(isfield(scheme, {'Labels', 'Classes'}))
                % The splits read y only when they are stratified by it.
                known = obj.knownResponses();
                labels = [];
                for field = ["Labels" "Classes"]
                    if isfield(scheme, field)
                        labels = scheme.(field);
                    end
                end
                usesY = ~isempty(known) && isequaln(labels, known);
            end
            if usesY
                y = obj.responses();
                if obj.Task == "classification"
                    lines(end+1) = "y = string(cal.classLabels());";
                else
                    lines(end+1) = "y = cal.Y(:, " + obj.Response + ");";
                end
            end

            if ~isempty(obj.Inputs.explore)
                lines = [lines, "", obj.block("explore", obj.exploreLines())];
            end
            if ~isempty(obj.Inputs.splits)
                lines = [lines, "", obj.block("splits", obj.splitsLines(y))];
            end
            if ~isempty(obj.Inputs.recipe)
                if isempty(obj.Recipe)
                    body = "recipe = [];   % no preprocessing";
                else
                    body = ["% Preprocessing recipe (unfitted; refitted inside every training fold)", ...
                        pipelineLines("recipe", obj.Recipe)];
                end
                lines = [lines, "", obj.block("recipe", body)];
            end
            if ~isempty(obj.Inputs.selection)
                lines = [lines, "", obj.block("selection", obj.selectionLines())];
            end
            if hasModel
                lines = [lines, "", obj.block("model", obj.modelLines())];
            end
            if ~isempty(obj.Inputs.diagnostics)
                lines = [lines, "", obj.block("diagnostics", obj.reviewLines("Diagnostics"))];
            end
            if ~isempty(obj.Inputs.validation)
                lines = [lines, "", obj.block("validation", obj.reviewLines("Validation"))];
            end
            code = strjoin(lines, newline);
        end

        function save(obj, file)
            %save - Save the state in a MAT file
            %   save(WS, FILE) saves WS as the variable workflow in the
            %   MAT-file FILE. Read it back with WorkflowState.load(FILE).
            %
            %   See also load
            arguments
                obj (1,1) patworks.app.WorkflowState
                file {mustBeTextScalar, mustBeNonzeroLengthText}
            end
            contents = struct('workflow', obj); %#ok<NASGU> saved by name
            save(char(file), '-struct', 'contents');
        end

        function folder = exportStudy(obj, folder, options)
            %exportStudy - Write the workflow as a portable study folder that replays verified
            %   FOLDER = exportStudy(WS, FOLDER) writes the workflow into the
            %   new (or empty) folder FOLDER and returns its absolute path:
            %       study.m           - a header that loads the data copy,
            %                           then generateCode(WS) as it is
            %       manifest.json     - the MATLAB and PATworks versions,
            %                           the time, SHA-256 fingerprints of the
            %                           data (spectra, axis, responses,
            %                           sample IDs and roles; spectra and
            %                           responses also by row), axis and
            %                           units, the curation with its
            %                           reasons, the status of every stage,
            %                           the split memberships (training,
            %                           validation and gap rows of every
            %                           fold, in order), the seeds, the
            %                           resolved crossValidate options (the
            %                           sample weights included), the code
            %                           of recipe, selection and model, the
            %                           CV score, the predictions of a few
            %                           calibration rows (the reference),
            %                           what was left out and why, and the
            %                           SHA-256 of every other file
            %       data/original.mat - WS.Original (CopyData=true)
            %       data/rows.csv, data/axis.csv - the record of every row
            %                           and axis value (fingerprints,
            %                           curation, calibration rows)
            %       study.mat         - the values of the current stages
            %                           (curation, splits, recipe,
            %                           selection, model, fitted, cv, ...)
            %       tables/*.csv      - the CV predictions and fold scores
            %                           and the tables of Diagnostics and
            %                           Validation
            %   patworks.app.replayStudy(FOLDER) runs the script again, in a
            %   fresh session or after the folder was moved, and checks it
            %   against the manifest. A stale stage is marked stale in the
            %   manifest, is comments in the script and is neither exported
            %   nor checked as if current.
            %
            %   A FOLDER that is a file or holds anything is refused
            %   (patworks:app:StudyExists): a study is never overwritten.
            %   The bundle is written into a temporary folder next to
            %   FOLDER, the manifest last, and then renamed, so a failure
            %   leaves no bundle behind (patworks:app:StudyWrite). WS is not
            %   changed. A source file that does not exist is an error
            %   (patworks:app:StudySource).
            %
            %   Options:
            %       CopyData      - true (default) copies WS.Original into
            %                       data/original.mat; false keeps only its
            %                       fingerprints, for data that must not
            %                       leave its place: replayStudy then needs
            %                       Data=
            %       Sources       - paths of the original input files: their
            %                       location, size and SHA-256 are recorded
            %                       (none by default; the file a workflow
            %                       was read from by fromFile is added
            %                       when it exists)
            %       ReferenceRows - the number of calibration rows, spread
            %                       over the calibration set, whose
            %                       predictions are kept as the reference
            %                       (default 5)
            %
            %   See also patworks.app.replayStudy, generateCode, save
            arguments
                obj (1,1) patworks.app.WorkflowState
                folder {mustBeTextScalar, mustBeNonzeroLengthText}
                options.CopyData (1,1) logical = true
                options.Sources (1,:) string = strings(1, 0)
                options.ReferenceRows (1,1) {mustBeNumeric, mustBeInteger, mustBePositive} = 5
            end
            folder = patworks.app.internal.writeStudy(folder);   % an occupied folder: refused first
            files = options.Sources;
            if ~isempty(obj.Source) && isfile(obj.Source.File) && ~ismember(obj.Source.File, files)
                files(end+1) = obj.Source.File;   % the file the data was read from
            end
            sources = studySources(files);
            % The study reads its copy of the data (or Data= on replay), not the file.
            plain = obj;
            plain.Source = [];
            code = plain.generateCode();   % objects without code: patworks:app:NoCode before anything is written
            data = obj.Original;
            name = obj.DataName;
            created = string(datetime("now", "TimeZone", "UTC", "Format", "yyyy-MM-dd'T'HH:mm:ss'Z'"));
            release = "R" + string(version('-release'));
            print = patworks.app.internal.studyFingerprint(data, Classes=(obj.Task == "classification"));
            cal = obj.Calibration;
            count = cal.NumSamples;
            calIDs = string(cal.SampleID(:));
            isDone = @(stage) obj.status(stage) == "done";
            modelDone = isDone("model");

            m = struct();
            m.Format = "patworks-study";
            m.FormatVersion = 1;
            m.Complete = true;
            m.Created = created;
            m.MATLAB = struct('Version', string(version), 'Release', release, 'Platform', string(computer));
            m.PATworks = patworks.version;
            m.DataName = name;
            m.Task = obj.Task;
            m.Response = obj.Response;

            info = struct();
            if options.CopyData
                info.Mode = "copy";
                info.File = "data/original.mat";
            else
                info.Mode = "reference";
                info.File = "";
            end
            info.Sources = sources;
            info.Name = data.Name;
            info.AxisName = data.AxisName;
            info.AxisUnits = data.AxisUnits;
            info.ResponseNames = data.ResponseNames;
            info.ResponseUnits = data.ResponseUnits;
            info.NumSamples = print.NumSamples;
            info.NumVariables = print.NumVariables;
            info.NumResponses = print.NumResponses;
            info.AxisRange = [min(data.Axis), max(data.Axis)];
            info.Provenance = patworks.app.internal.jsonSafe(data.Provenance);
            info.RowsFile = "data/rows.csv";
            info.AxisFile = "data/axis.csv";
            info.Hashes = rmfield(print, {'NumSamples', 'NumVariables', 'NumResponses', 'RowX', 'RowY'});
            m.Data = info;

            curation = obj.Curation;
            keepRows = reshape(curation.keepRows(data), [], 1);
            keepColumns = reshape(curation.keepColumns(data.Axis), [], 1);
            record = struct();
            record.ExcludedSamples = table2struct(curation.ExcludedSamples);
            record.ExcludedRanges = curation.ExcludedRanges;
            record.RowsKept = nnz(keepRows);
            record.ColumnsKept = nnz(keepColumns);
            m.Curation = record;

            names = patworks.app.WorkflowState.StageNames;
            stages = struct('Stage', {}, 'Status', {}, 'InScript', {}, 'Exported', {}, 'Note', {});
            stale = strings(1, 0);
            for k = 1:numel(names)
                stage = names(k);
                state = obj.status(stage);
                note = "";
                if stage == "data"
                    inScript = "run";
                    note = "the curation of the original data";
                elseif state == "empty"
                    inScript = "none";
                elseif ismember(stage, ["diagnostics" "validation"])
                    inScript = "comments";
                    note = "noted as comments in the script; its tables are in tables/";
                elseif state == "stale"
                    inScript = "comments";
                else
                    inScript = "run";
                end
                if state == "stale"
                    stale(end+1) = stage; %#ok<AGROW>
                    note = "made from inputs that changed since: comments in the script, its value " + ...
                        "not exported; reopen its window and export again";
                end
                stages(end+1) = struct('Stage', stage, 'Status', state, 'InScript', inScript, ... %#ok<AGROW>
                    'Exported', state == "done", 'Note', note);
            end
            m.Stages = stages;

            splitsRecord = struct('Status', obj.status("splits"), 'Scheme', [], 'Folds', []);
            seeds = struct('Splits', [], 'CV', []);
            scheme = obj.SplitsScheme;
            if isstruct(scheme) && isscalar(scheme)
                splitsRecord.Scheme = patworks.app.internal.jsonSafe(scheme);
                method = "kfold";
                if isfield(scheme, 'Method')
                    method = lower(string(scheme.Method));
                end
                if isfield(scheme, 'Seed')
                    seeds.Splits = scheme.Seed;
                elseif ~ismember(method, ["venetian" "contiguous" "loo" "predefined" "time" "group-time"])
                    seeds.Splits = 2300;   % makeSplits' default, written out by the script
                end
            end
            if isDone("splits")
                folds = struct('Fold', {}, 'Train', {}, 'Validation', {}, 'Gap', {});
                for k = 1:numel(obj.Splits)
                    one = obj.Splits(k);
                    gap = zeros(1, 0);
                    if isfield(one, 'GapIndices') && ~isempty(one.GapIndices)
                        gap = studyRow(one.GapIndices);
                    end
                    folds(end+1) = struct('Fold', k, 'Train', studyRow(one.TrainIndices), ... %#ok<AGROW>
                        'Validation', studyRow(one.TestIndices), 'Gap', gap);
                end
                splitsRecord.Folds = folds;
            end
            m.Splits = splitsRecord;

            m.Recipe = strings(1, 0);
            if isDone("recipe") && ~isempty(obj.Recipe)
                m.Recipe = stepCodes(obj.Recipe.Steps);
            end
            selection = struct('Status', obj.status("selection"), 'Kind', obj.Selection.Kind, ...
                'Step', "", 'Ranges', obj.Selection.Ranges);
            if isDone("selection") && ~isempty(obj.Selection.Step)
                selection.Step = codeFor(obj.Selection.Step);
            end
            m.Selection = selection;
            m.Model = "";
            if modelDone
                m.Model = codeFor(obj.Model);
            end

            cvValues = [];
            cvNote = "";
            cvInScript = true;
            m.CV = [];
            if modelDone && ~isempty(obj.CV)
                cv = obj.CV;
                if isempty(obj.CVOptions)
                    [cvValues, cvNote, cvInScript] = inferredCVOptions(cv, count);
                else
                    cvValues = obj.CVOptions;
                end
                record = struct();
                record.Score = double(cv.Score);
                record.FoldScores = [];
                if isfield(cv, 'FoldScores')
                    record.FoldScores = reshape(double(cv.FoldScores), 1, []);
                end
                record.Scoring = patworks.app.internal.jsonSafe(cv.Scoring);
                record.Aggregation = "";
                if isfield(cv, 'Aggregation')
                    record.Aggregation = patworks.app.internal.jsonSafe(cv.Aggregation);
                end
                record.Seed = cv.Seed;
                record.Options = patworks.app.internal.jsonSafe(cvValues);
                record.InScript = cvInScript;
                record.Note = cvNote;
                m.CV = record;
                seeds.CV = cv.Seed;
            end
            m.Seeds = seeds;

            m.Reference = [];
            if modelDone && ~isempty(obj.Fitted)
                rows = unique(round(linspace(1, count, min(double(options.ReferenceRows), count))));
                predicted = predict(obj.Fitted, cal.rows(rows));
                reference = struct();
                reference.Rows = rows;
                reference.SampleIDs = reshape(calIDs(rows), 1, []);
                reference.PredictionSize = size(predicted);
                if isnumeric(predicted) || islogical(predicted)
                    reference.Predictions = reshape(double(predicted), 1, []);
                else
                    reference.Predictions = reshape(string(predicted), 1, []);
                end
                m.Reference = reference;
            end
            m.Tolerance = struct('Prediction', 1e-8, 'Score', 1e-8, 'Rule', ...
                "|replayed - recorded| <= tolerance * max(1, |recorded|), element by element");
            m.TestRowsSeen = obj.TestSeenAt > 0;

            omitted = ["Figures and report outputs: views of the stages that their windows make again " + ...
                "(writeReport), not inputs to the model"; ...
                "Window layouts (Restores), stamps and revisions: bookkeeping of the session"];
            if ~isempty(stale)
                omitted(end+1) = "The value of the stale stage(s) " + strjoin(stale, ", ") + ...
                    ": made from inputs that changed since (see Stages)";
            end
            if isDone("explore") && isstruct(obj.Explore) && isfield(obj.Explore, 'Map') && ...
                    ~isempty(obj.Explore.Map)
                omitted(end+1) = "The Explore map (UMAP or t-SNE): not written by generateCode";
            end
            if ~options.CopyData
                omitted(end+1) = "The original data (CopyData=false): only its fingerprints. Derived " + ...
                    "values are in the bundle: fitted model parameters, CV truth and predictions, the " + ...
                    "reference predictions and the SampleIDs";
            end
            if ~cvInScript
                omitted(end+1) = "The crossValidate call is a comment in study.m: " + cvNote;
            end
            m.Omitted = omitted;

            % The files, all made before anything is written.
            files = struct('Path', {}, 'Kind', {}, 'Value', {}, 'Role', {}, 'Optional', {});
            header = studyHeader(name, created, release, options.CopyData);
            files(end+1) = studyFile("study.m", "text", [header; splitlines(string(code))], ...
                "the executable script: a header that reads the data, then generateCode", false);
            if options.CopyData
                copy = struct();
                copy.(name) = data;
                files(end+1) = studyFile("data/original.mat", "mat", copy, ...
                    "the original data as the variable " + name + "; checked by its fingerprints", false);
            end
            n = print.NumSamples;
            ids = string(data.SampleID(:));
            ids(ismissing(ids)) = "";
            roles = repmat("", n, 1);
            if ismember('Role', data.Samples.Properties.VariableNames)
                roles = string(data.Samples.Role(:));
                roles(ismissing(roles)) = "";
            end
            calibrationRow = zeros(n, 1);
            kept = find(keepRows);
            isCal = patworks.app.internal.calibrationRows(obj.Data, Purpose="the workflow fits on those rows");
            calibrationRow(kept(isCal)) = (1:nnz(isCal)).';
            rowLines = ["Row,XSHA256,YSHA256,Kept,CalibrationRow,SampleID,Role"; ...
                string((1:n).') + "," + print.RowX + "," + print.RowY + "," + string(double(keepRows)) + ...
                "," + string(calibrationRow) + "," + csvText(ids) + "," + csvText(roles)];
            files(end+1) = studyFile("data/rows.csv", "text", rowLines, ...
                "one line per original row: fingerprints, curation, calibration row", false);
            axisValues = reshape(double(data.Axis), [], 1);
            axisLines = "Index,Value,Kept";
            if ~isempty(axisValues)
                axisLines = [axisLines; string((1:numel(axisValues)).') + "," + ...
                    compose("%.17g", axisValues) + "," + string(double(keepColumns))];
            end
            files(end+1) = studyFile("data/axis.csv", "text", axisLines, ...
                "one line per axis value (exact) and whether the curation keeps it", false);

            values = struct();
            values.curation = obj.Curation;
            if isDone("explore")
                values.explore = obj.Explore;
            end
            if isDone("splits")
                values.splits = obj.Splits;
                values.splitsScheme = obj.SplitsScheme;
            end
            if isDone("recipe")
                values.recipe = obj.Recipe;
            end
            if isDone("selection")
                values.selection = obj.Selection;
            end
            if modelDone
                values.model = obj.Model;
                values.fitted = obj.Fitted;
                values.cv = obj.CV;
                values.cvOptions = cvValues;
            end
            for window = ["Diagnostics" "Validation"]
                if isDone(lower(window))
                    values.(lower(window)) = obj.(window);
                end
            end
            files(end+1) = studyFile("study.mat", "mat", values, ...
                "the values of the current stages, exact", false);

            if modelDone && ~isempty(obj.CV)
                [predictionTable, foldTable] = cvTables(obj.CV, obj.Splits, calIDs);
                if ~isempty(predictionTable)
                    files(end+1) = studyFile("tables/cv_predictions.csv", "table", predictionTable, ...
                        "every held-out appearance of the CV, in fold order", true);
                end
                if ~isempty(foldTable)
                    files(end+1) = studyFile("tables/cv_folds.csv", "table", foldTable, ...
                        "the score of every CV fold", true);
                end
            end
            for window = ["Diagnostics" "Validation"]
                stage = lower(window);
                result = obj.(window);
                if ~(isDone(stage) && isstruct(result) && isscalar(result))
                    continue
                end
                fields = string(fieldnames(result)).';
                for field = fields
                    if istable(result.(field))
                        files(end+1) = studyFile("tables/" + stage + "_" + field + ".csv", "table", ... %#ok<AGROW>
                            result.(field), "the " + field + " table of the accepted " + window + " result", true);
                    end
                end
            end
            folder = patworks.app.internal.writeStudy(folder, files, m);
        end
    end

    methods (Static)
        function obj = fromFile(file, options)
            %fromFile - Start a workflow on the spectra read from a file
            %   WS = patworks.app.WorkflowState.fromFile(FILE) reads FILE
            %   with patworks.io and starts a workflow on the data:
            %   patworks.io.importSpectra (tables, JCAMP-DX, SPC, OPUS,
            %   MRSpectra; see its help), or patworks.io.readTable when an
            %   option of a tidy table is given. WS.Source records the call
            %   and generateCode(WS) begins with it, so the script reads
            %   the file again and makes every stage from it (eval of the
            %   script needs no variable in the workspace). The file is
            %   named by its absolute path.
            %
            %   Options:
            %       ResponseColumns - tidy table: the columns of the
            %                         responses (Y), or "auto": every
            %                         numeric column that is neither a
            %                         spectrum nor SampleID (the script
            %                         names them). Default []: none
            %       AxisName, AxisUnits - tidy table: axis name and units
            %       Method          - importSpectra's Method (default
            %                         "auto": by the extension)
            %       DataName        - the name of the data in the script
            %                         (default: the file name made a
            %                         valid variable name)
            %       Task, Response  - as for the constructor
            %
            %   A missing file raises patworks:app:ImportFile; table
            %   options for a file that is not a table raise
            %   patworks:app:ImportOptions; the readers' own errors
            %   (patworks:io:...) pass through.
            %
            %   Example:
            %       file = string(tempname) + ".csv";
            %       T = [table(["s1"; "s2"; "s3"], [1.5; 2.5; 3.5], VariableNames=["SampleID" "Fat"]), ...
            %           array2table(rand(3, 4), VariableNames=string(1100:2:1106))];
            %       writetable(T, file);
            %       ws = patworks.app.WorkflowState.fromFile(file, ResponseColumns="Fat", DataName="milk");
            %       disp(generateCode(ws))   % begins: milk = patworks.io.readTable(...)
            %       delete(file);
            %
            %   See also patworks.io.importSpectra, patworks.io.readTable,
            %       patworks.app.Workbench/importData
            arguments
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
            file = string(file);
            if ~isfile(file)
                error('patworks:app:ImportFile', 'The file "%s" does not exist.', file);
            end
            file = string(patworks.internal.canonicalPath(file));
            [~, base, extension] = fileparts(file);
            tabular = ismember(lower(extension), [".csv" ".tsv" ".txt" ".dat" ".xlsx" ".xls" ".xlsm"]);
            responses = options.ResponseColumns;
            if (isstring(responses) || ischar(responses)) && isequal(string(responses), "auto")
                responses = strings(1, 0);
                if tabular
                    responses = responseCandidates(file);
                end
            end
            tableOptions = struct();
            if ~isempty(responses)
                tableOptions.ResponseColumns = reshape(string(responses), 1, []);
            end
            if strlength(options.AxisName) > 0
                tableOptions.AxisName = string(options.AxisName);
            end
            if strlength(options.AxisUnits) > 0
                tableOptions.AxisUnits = string(options.AxisUnits);
            end
            method = string(options.Method);
            if isempty(fieldnames(tableOptions))
                source = struct('Reader', "importSpectra", 'File', file, 'Options', struct());
                if method ~= "auto"
                    source.Options.Method = method;
                end
            else
                if ~tabular || ~ismember(method, ["auto" "table"])
                    error('patworks:app:ImportOptions', ['ResponseColumns, AxisName and AxisUnits ' ...
                        'are for a tidy table (CSV, TSV, TXT or Excel), read by patworks.io.readTable.']);
                end
                source = struct('Reader', "readTable", 'File', file, 'Options', tableOptions);
            end
            data = readSource(source);
            name = string(options.DataName);
            if strlength(name) == 0
                name = string(matlab.lang.makeValidName(base));
            end
            obj = patworks.app.WorkflowState(data, DataName=name, Task=options.Task, ...
                Response=options.Response);
            obj.Source = source;
        end

        function obj = load(file)
            %load - Read a state saved by save
            %   WS = patworks.app.WorkflowState.load(FILE) returns the
            %   variable workflow of the MAT-file FILE.
            %
            %   See also save
            arguments
                file {mustBeTextScalar, mustBeNonzeroLengthText}
            end
            listed = whos('-file', char(file));
            if ~any(strcmp({listed.name}, 'workflow'))
                error('patworks:app:WorkflowFile', '%s holds no saved WorkflowState.', file);
            end
            contents = load(char(file), 'workflow');
            if ~isa(contents.workflow, 'patworks.app.WorkflowState')
                error('patworks:app:WorkflowFile', '%s holds no saved WorkflowState.', file);
            end
            obj = contents.workflow;
            for stage = ["diagnostics" "validation"]   % saved before these stages existed
                if ~isfield(obj.Stamps, stage)
                    obj.Stamps.(stage) = 0;
                    obj.Inputs.(stage) = [];
                    obj.Restores.(stage) = [];
                end
            end
            if obj.FormatVersion > 1
                error('patworks:app:WorkflowFormat', ...
                    'The file is from a newer PATworks (format %d).', obj.FormatVersion);
            end
        end

        function obj = loadobj(obj)
            %loadobj - A state read from a MAT file: later stamps stay above its own
            %   The revisions handed out after loading are above
            %   WS.Revision, so a stamp of the loaded state is never
            %   handed out again in this session.
            if isa(obj, 'patworks.app.WorkflowState')
                nextRevision(obj.Revision, false);
            end
        end
    end

    methods (Access = private)
        function obj = bump(obj, aspect)
            % A revision never handed out before (nextRevision), so a
            % stamp is never reused: an undo that puts an older state back
            % and a change made after it give the stage another stamp than
            % any window took from the undone branch.
            obj.Revision = nextRevision(obj.Revision);
            obj.Stamps.(aspect) = obj.Revision;
        end

        function obj = record(obj, stage, changed, ticket)
            % Store the stage's inputs (the ticket, else now) and bump its
            % stamp when its value changed or it was empty.
            current = obj.inputStamps(stage);
            if isempty(ticket)
                ticket = current;
            else
                checkTicket(stage, ticket);
            end
            wasEmpty = isempty(obj.Inputs.(stage));
            obj.Inputs.(stage) = ticket;
            if changed || wasEmpty
                obj = obj.bump(stage);
            end
        end

        function tf = isCurrent(obj, stage, ticket)
            % True without a ticket or with one equal to the stamps now.
            tf = isempty(ticket) || isequal(ticket, obj.inputStamps(stage));
        end

        function steps = inputStepsOf(~, recipe)
            % The steps of a recipe (none for []).
            steps = cell(1, 0);
            if ~isempty(recipe)
                steps = recipe.Steps;
            end
        end

        function steps = inputSteps(obj)
            % Recipe steps, then the selection step.
            steps = cell(1, 0);
            if ~isempty(obj.Recipe)
                steps = obj.Recipe.Steps;
            end
            if ~isempty(obj.Selection.Step)
                steps = [steps, {obj.Selection.Step}];
            end
        end

        function lines = sourceLines(obj)
            % The reader call of fromFile: it makes Original again.
            source = obj.Source;
            args = "";
            fields = string(fieldnames(source.Options)).';
            for field = fields
                args = args + ", " + field + "=" + codeFor(source.Options.(field));
            end
            call = "patworks.io." + source.Reader + "(" + stringCode(source.File) + args + ");";
            if source.Reader == "importSpectra"
                call = "[~, " + obj.DataName + "] = " + call;
            else
                call = obj.DataName + " = " + call;
            end
            lines = ["% Read from the file (the same call gives the same data):", call];
        end

        function lines = block(obj, stage, body)
            % A stage's lines; commented out with a note when it is stale.
            lines = body;
            if obj.isStale(stage)
                lines = ["% STALE: the " + stage + " stage was made from inputs that have changed since;", ...
                    "% reopen its window. Kept as comments, not run:", "% " + body];
            end
        end

        function lines = splitsLines(obj, y)
            scheme = obj.SplitsScheme;
            if isempty(scheme)
                lines = ["% CV splits over the calibration rows, as given", ...
                    "splits = " + codeFor(obj.Splits) + ";"];
                return
            end
            cal = obj.Calibration;
            names = string(fieldnames(scheme)).';
            parts = strings(1, numel(names));
            for k = 1:numel(names)
                value = scheme.(names(k));
                if ismember(names(k), ["Groups" "FoldIDs"]) && isequal(value, cal.SampleID)
                    text = "cal.SampleID";
                elseif ismember(names(k), ["Labels" "Classes"]) && ~isempty(y) && isequal(value, y)
                    text = "y";
                else
                    text = samplesColumnCode(cal, value);
                    if strlength(text) == 0
                        text = codeFor(value);
                    end
                end
                parts(k) = names(k) + "=" + text;
            end
            method = "kfold";
            if isfield(scheme, 'Method')
                method = lower(string(scheme.Method));
            end
            if ~isfield(scheme, 'Seed') && ~ismember(method, ...
                    ["venetian" "contiguous" "loo" "predefined" "time" "group-time"])
                parts(end+1) = "Seed=2300";   % makeSplits' default, written out
            end
            lines = ["% CV splits over the calibration rows", ...
                "splits = patworks.modelSelection.makeSplits(cal.NumSamples, " + strjoin(parts, ", ") + ");"];
        end

        function y = knownResponses(obj)
            % responses(WS), or [] when the data has none to read.
            try
                y = obj.responses();
            catch
                y = [];
            end
        end

        function checkSelectionInputs(obj, result, selection)
            % A VariableSelection result made on WS.Splits and WS.Recipe.
            if isfield(result, 'Splits') && ~isempty(result.Splits)
                if isempty(obj.Splits)
                    error('patworks:app:NoSplits', ...
                        'Set the splits first and open VariableSelection with Splits=WS.Splits.');
                end
                if ~isequaln(result.Splits, obj.Splits)
                    error('patworks:app:CVSplits', ...
                        'The selection was made on other splits than WS.Splits.');
                end
            end
            if isfield(result, 'Recipe')
                expected = obj.Recipe;
                if ~isempty(selection.Step)
                    expected = patworks.Pipeline([obj.inputStepsOf(obj.Recipe), {selection.Step}]);
                end
                if ~isequaln(result.Recipe, expected)
                    error('patworks:app:OtherRecipe', ['The selection was made with another ' ...
                        'recipe than WS.Recipe: open VariableSelection with Recipe=WS.Recipe.']);
                end
            end
        end

        function checkCVDesign(obj, cv, count)
            % The CV scored the rows of WS.Splits: the same training,
            % validation and gap rows, fold by fold and in order (a row
            % validated in several folds counts in each). Everything the
            % result keeps is compared; it must keep the validation rows.
            try
                design = patworks.modelSelection.internal.validateSplits(obj.Splits, max(count, 2));
            catch
                error('patworks:app:CVSplits', ...
                    'WS.Splits are not splits of the %d calibration rows: set the splits again.', count);
            end
            folds = numel(design);
            tested = reshape({design.TestIndices}, [], 1);
            verified = false;
            if isfield(cv, 'Splits') && ~isempty(cv.Splits)
                used = [];
                if isstruct(cv.Splits)
                    try
                        used = patworks.modelSelection.internal.validateSplits(cv.Splits, max(count, 2));
                    catch
                        used = [];
                    end
                end
                if isempty(used)
                    cvSplitsError("its Splits are not splits of the " + count + " calibration rows");
                end
                if numel(used) ~= folds
                    cvSplitsError(numel(used) + " folds instead of " + folds);
                end
                for k = 1:folds
                    if ~isequal(used(k).TrainIndices, design(k).TrainIndices)
                        cvSplitsError("other training rows in fold " + k);
                    end
                    if ~isequal(used(k).TestIndices, design(k).TestIndices)
                        cvSplitsError("other validation rows in fold " + k);
                    end
                    if ~isequal(gapRows(used(k)), gapRows(design(k)))
                        cvSplitsError("other gap rows in fold " + k);
                    end
                end
                verified = true;
            end
            if isfield(cv, 'TrainIndices') && iscell(cv.TrainIndices) && ~isempty(cv.TrainIndices) && ...
                    ~sameRows(cv.TrainIndices, reshape({design.TrainIndices}, [], 1))
                cvSplitsError("other training rows (TrainIndices)");
            end
            if isfield(cv, 'TestIndices') && iscell(cv.TestIndices) && ~isempty(cv.TestIndices)
                if ~sameRows(cv.TestIndices, tested)
                    cvSplitsError("other validation rows (TestIndices)");
                end
                verified = true;
            end
            if isfield(cv, 'PooledSampleIndices') && ~isempty(cv.PooledSampleIndices)
                if ~(isnumeric(cv.PooledSampleIndices) && ...
                        isequal(indexColumn(cv.PooledSampleIndices), vertcat(tested{:})))
                    cvSplitsError("other validation rows (PooledSampleIndices)");
                end
                verified = true;
            end
            if isfield(cv, 'FoldScores') && numel(cv.FoldScores) ~= folds
                cvSplitsError(numel(cv.FoldScores) + " fold scores for " + folds + " folds");
            end
            if isfield(cv, 'SplitPredictions') && iscell(cv.SplitPredictions) && ~isempty(cv.SplitPredictions)
                predicted = cellfun(@(p) size(p, 1), reshape(cv.SplitPredictions, [], 1));
                if ~isequal(predicted, cellfun(@numel, tested))
                    cvSplitsError("other predictions per fold (SplitPredictions)");
                end
            end
            if isfield(cv, 'TestCounts') && ~isempty(cv.TestCounts)
                coverage = accumarray(vertcat(tested{:}), 1, [count, 1]);
                if ~(isnumeric(cv.TestCounts) && isequal(indexColumn(cv.TestCounts), coverage))
                    cvSplitsError("other validation counts per row (TestCounts)");
                end
            end
            if ~verified
                error('patworks:app:CVUnverified', ['The CV keeps no validation rows (Splits, ' ...
                    'TestIndices or PooledSampleIndices), so it cannot be checked against WS.Splits: ' ...
                    'run crossValidate again with Splits=WS.Splits.']);
            end
        end

        function checkCVResponses(obj, cv)
            % The CV scored responses(WS) (its PooledTruth).
            if ~isfield(cv, 'PooledTruth') || ~isfield(cv, 'PooledSampleIndices') || ...
                    isempty(cv.PooledSampleIndices)
                return
            end
            y = obj.responses();
            expected = y(indexColumn(cv.PooledSampleIndices), :);
            truth = cv.PooledTruth;
            if isnumeric(expected)
                same = (isnumeric(truth) || islogical(truth)) && isequaln(double(truth), double(expected));
            else
                same = isequal(size(truth), size(expected)) && ...
                    isequal(reshape(string(truth), [], 1), reshape(string(expected), [], 1));
            end
            if ~same
                error('patworks:app:CVResponse', ['The CV scored other responses than responses(WS) ' ...
                    '(PooledTruth): run it on the calibration rows and their y.']);
            end
        end

        function checkFitted(obj, model, fitted)
            % FITTED predicts the calibration rows as fit(MODEL, cal, y),
            % the fit the script makes (relative 1e-8; labels exactly).
            cal = obj.Calibration;
            y = obj.responses();
            try
                expected = predict(fit(model, cal, y), cal);
            catch cause
                error('patworks:app:FittedModel', ...
                    'The model cannot be fitted on the calibration rows to check the fitted model: %s', ...
                    cause.message);
            end
            try
                got = predict(fitted, cal);
            catch cause
                error('patworks:app:FittedModel', ...
                    'The fitted model does not predict the calibration rows: %s', cause.message);
            end
            same = isequal(size(got), size(expected));
            if same && isnumeric(expected)
                same = isnumeric(got);
                if same
                    scale = max([1; abs(double(expected(:)))]);
                    got = double(got(:));
                    expected = double(expected(:));
                    same = all(abs(got - expected) <= 1e-8 * scale | (isnan(got) & isnan(expected)));
                end
            elseif same
                same = isequal(string(got), string(expected));
            end
            if ~same
                error('patworks:app:FittedModel', ['The fitted model is not fit(M, Calibration, ' ...
                    'responses(WS)): it predicts the calibration rows otherwise than that fit, which ' ...
                    'the script makes. Pass the fit on those rows and responses.']);
            end
        end

        function text = optionCode(obj, name, value)
            % Code for a crossValidate option: per-row Groups and
            % SampleWeights as the calibration column they equal, if any.
            text = "";
            if any(name == ["Groups" "SampleWeights"])
                cal = obj.Calibration;
                if name == "Groups" && isequal(value, cal.SampleID)
                    text = "cal.SampleID";
                else
                    text = samplesColumnCode(cal, value);
                end
            end
            if strlength(text) == 0
                text = codeFor(value);
            end
        end

        function lines = exploreLines(obj)
            explored = obj.Explore;
            lines = "% Explore: the PCA looked at in patworks.app.Explore (nothing below uses it)";
            if ~isfield(explored, 'PCA') || isempty(explored.PCA)
                return
            end
            % Name the latent model Explore handed back (PCA, RotatedPCA or SparsePCA).
            model = explored.PCA;
            if isa(model, 'patworks.Pipeline') && ~isempty(model.Steps)
                model = model.Steps{end};
            end
            if isa(model, 'patworks.decomposition.RotatedPCA')
                lines = "% Explore: the rotated PCA (RotatedPCA) looked at in patworks.app.Explore (nothing below uses it)";
            elseif isa(model, 'patworks.decomposition.SparsePCA')
                lines = "% Explore: the sparse PCA (SparsePCA) looked at in patworks.app.Explore (nothing below uses it)";
            end
            if isa(explored.PCA, 'patworks.Pipeline')
                lines = [lines, pipelineLines("pca", explored.PCA)];
            else
                lines(end+1) = "pca = " + codeFor(explored.PCA) + ";";
            end
            if isfield(explored, 'Fitted') && ~isempty(explored.Fitted)
                lines(end+1) = "pcaFitted = fit(pca, cal);   % on the calibration rows";
                if isfield(explored, 'T2') && ~isempty(explored.T2)
                    lines(end+1) = "t2 = fit(patworks.outliers.HotellingT2(pcaFitted" + ...
                        confidenceArgument(explored.T2) + "), cal);   % limit: t2.PredictionLimit";
                end
                if isfield(explored, 'Q') && ~isempty(explored.Q)
                    lines(end+1) = "q = fit(patworks.outliers.QResiduals(pcaFitted" + ...
                        confidenceArgument(explored.Q) + "), cal);    % limit: q.CriticalValue";
                end
            end
            if isfield(explored, 'Samples') && istable(explored.Samples) && ...
                    all(ismember(["Row" "SampleID" "Occurrence"], ...
                    string(explored.Samples.Properties.VariableNames)))
                rows = reshape(double(explored.Samples.Row), [], 1);
                scans = reshape(double(explored.Samples.Occurrence), [], 1);
                if isempty(rows)
                    lines = [lines, "exploreRows = zeros(0, 1);   % the scans selected in Explore (rows of curated)", ...
                        "exploreScans = zeros(0, 1);"];
                else
                    lines = [lines, "exploreRows = " + mat2str(rows) + ";   % the scans selected in Explore (rows of curated)", ...
                        "exploreScans = " + mat2str(scans) + ";   % their scan of the SampleID, counted in " + obj.DataName + ...
                        " (as patworks.Curation counts)"];
                end
                lines = [lines, "exploreIDs = string(curated.SampleID(:));", ...
                    "exploreSamples = table(exploreRows, exploreIDs(exploreRows), exploreScans, ...", ...
                    "    'DimensionNames', {'Sample', 'Variables'}, 'VariableNames', {'Row', 'SampleID', 'Occurrence'});"];
            end
        end

        function lines = reviewLines(obj, window)
            % Diagnostics and Validation look at the model; the script
            % notes what was looked at (their own Copy as code makes it).
            value = obj.(window);
            lines = "% " + window + " (patworks.app." + window + ") looked at the fitted model;";
            if window == "Diagnostics"
                count = 0;
                if isstruct(value) && isfield(value, 'Flags') && istable(value.Flags)
                    count = height(value.Flags);
                end
                lines = [lines, "% " + count + " scan(s) flagged: a proposal, applied only through Data " + ...
                    "(the curation above)."];
            else
                lines = [lines, "% its statistics are on rows other than the calibration rows " + ...
                    "(the test rows are seen from here on)."];
            end
            lines(end+1) = "% Reopen the window (or its Copy as code) for the tables; nothing here is run.";
        end

        function lines = selectionLines(obj)
            selection = obj.Selection;
            switch selection.Kind
                case "none"
                    lines = "% Variable selection: none (decided against one)";
                case "selector"
                    lines = ["% Variable selection: a selector after the recipe, refitted inside every fold", ...
                        "selector = " + codeFor(selection.Step) + ";"];
                otherwise
                    lines = ["% Variable selection: the ranges " + codeFor(selection.Ranges) + ...
                        " (axis units), kept as fixed columns after the recipe", ...
                        "selector = " + codeFor(selection.Step) + ";"];
            end
        end

        function lines = modelLines(obj)
            model = obj.Model;
            lines = "% The model (" + obj.Task + "), fitted on the calibration rows";
            if obj.TestSeenAt > 0 && obj.ModelAcceptedAt >= obj.TestSeenAt
                lines(end+1) = "% Note: this model was accepted after results on the test rows were seen.";
            end
            prefix = obj.inputSteps();
            parts = strings(1, 0);
            if ~isempty(obj.Recipe)
                parts(end+1) = "recipe.Steps";
            end
            if ~isempty(obj.Selection.Step)
                parts(end+1) = "{selector}";
            end
            count = numel(prefix);
            if isa(model, 'patworks.Pipeline') && ~isempty(parts) && numel(model.Steps) > count && ...
                    isequaln(model.Steps(1:count), prefix)
                rest = model.Steps(count + 1:end);
                codes = strings(1, numel(rest));
                for k = 1:numel(rest)
                    codes(k) = codeFor(rest{k});
                end
                body = "    " + codes;
                body(1:end-1) = body(1:end-1) + ", ...";
                body(end) = body(end) + "}]);";
                lines = [lines, "model = patworks.Pipeline([" + strjoin(parts, ", ") + ", { ...", body];
            elseif isa(model, 'patworks.Pipeline')
                if ~isempty(parts)
                    lines(end+1) = "% The model does not start with the recipe and selection above.";
                end
                lines = [lines, pipelineLines("model", model)];
            else
                lines(end+1) = "model = " + codeFor(model) + ";";
            end
            if ~isempty(obj.Fitted)
                lines(end+1) = "fitted = fit(model, cal, y);";
            end
            cv = obj.CV;
            if ~isempty(cv) && ~isempty(obj.CVOptions)
                args = "Splits=splits";
                names = string(fieldnames(obj.CVOptions)).';
                for k = 1:numel(names)
                    args = args + ", " + names(k) + "=" + obj.optionCode(names(k), obj.CVOptions.(names(k)));
                end
                if ~isfield(obj.CVOptions, 'Seed')
                    args = args + ", Seed=" + codeFor(cv.Seed);
                end
                lines = [lines, "cv = patworks.modelSelection.crossValidate(model, cal, y, ...", ...
                    "    " + args + ");"];
            elseif ~isempty(cv)
                % The options read from the result: Scoring, Aggregation,
                % NJobs, Seed, ReturnModels, ReturnIndices, the sample
                % weights (PooledWeights, in calibration-row order) and
                % the Groups checked.
                [values, note, ok] = inferredCVOptions(cv, obj.Calibration.NumSamples);
                args = "Splits=splits";
                names = string(fieldnames(values)).';
                for k = 1:numel(names)
                    args = args + ", " + names(k) + "=" + obj.optionCode(names(k), values.(names(k)));
                end
                call = ["cv = patworks.modelSelection.crossValidate(model, cal, y, ...", ...
                    "    " + args + ");"];
                if ok
                    if strlength(note) > 0
                        lines(end+1) = "% SampleWeights: " + note;
                    end
                    lines = [lines, call];
                else
                    lines = [lines, "% The CV was scored with sample weights that cannot be written for " + ...
                        "the calibration rows (" + note + ");", ...
                        "% without them crossValidate gives another score than the stored CV, so it is not run:", ...
                        "% " + call];
                end
            end
        end
    end
end

function value = nextRevision(atLeast, take)
    % NEXTREVISION(R) is a revision above R and above every revision handed
    % out in this MATLAB session; NEXTREVISION(R, false) only notes R (a
    % loaded state). Stamps are revisions, so none is handed out twice:
    % the Workbench undoes by putting an older WorkflowState back, and a
    % window's InputStamps from the undone branch must not match a stage
    % set after the undo. The counter starts from the clock in
    % milliseconds, so it also stays above the states saved in an earlier
    % session or kept across "clear classes" (one change per millisecond
    % would be needed to catch up with it).
    persistent last
    if isempty(last)
        last = floor(1000 * posixtime(datetime("now", "TimeZone", "UTC")));
    end
    last = max(last, atLeast);
    if nargin > 1 && ~take
        value = last;
        return
    end
    last = last + 1;
    value = last;
end

function stage = checkStage(stage)
    stage = string(stage);
    if ~ismember(stage, patworks.app.WorkflowState.StageNames)
        error('patworks:app:UnknownStage', 'Unknown stage "%s"; use one of: %s.', ...
            stage, strjoin(patworks.app.WorkflowState.StageNames, ", "));
    end
end

function names = inputsOf(stage)
    switch stage
        case "explore"
            names = ["rows" "columns"];
        case "splits"
            names = "rows";
        case "recipe"
            names = "columns";
        case "selection"
            names = ["rows" "columns" "task" "splits" "recipe"];
        case "model"
            names = ["rows" "columns" "task" "splits" "recipe" "selection"];
        case {"diagnostics", "validation"}
            names = ["rows" "columns" "task" "splits" "recipe" "selection" "model"];
        otherwise
            names = strings(1, 0);
    end
end

function checkTicket(stage, ticket)
    expected = inputsOf(stage);
    if ~(isstruct(ticket) && isscalar(ticket)) || ...
            ~isempty(setxor(string(fieldnames(ticket)), expected))
        error('patworks:app:InputStamps', ...
            'InputStamps must be inputStamps(WS, "%s"): a struct with fields %s.', ...
            stage, strjoin(expected, ", "));
    end
end

function needFields(result, fields, window)
    if ~(isstruct(result) && isscalar(result)) || ~all(ismember(fields, string(fieldnames(result))))
        error('patworks:app:ResultShape', ...
            'This is not result(APP) of patworks.app.%s (it needs the fields %s).', ...
            window, strjoin(fields, ", "));
    end
end

function pairs = schemePairs(scheme)
    names = fieldnames(scheme).';
    pairs = cell(1, 2 * numel(names));
    for k = 1:numel(names)
        pairs{2*k-1} = names{k};
        pairs{2*k} = scheme.(names{k});
    end
end

function lines = pipelineLines(name, pipeline)
    % NAME = patworks.Pipeline({ ... }) with one step per line.
    steps = pipeline.Steps;
    codes = strings(1, numel(steps));
    for k = 1:numel(steps)
        codes(k) = codeFor(steps{k});
    end
    body = "    " + codes;
    body(1:end-1) = body(1:end-1) + ", ...";
    body(end) = body(end) + "});";
    lines = [name + " = patworks.Pipeline({ ...", body];
end

function text = codeFor(value)
    % MATLAB source text (one line) that evaluates to VALUE.
    if isa(value, 'function_handle')
        text = string(func2str(value));
        if startsWith(text, "@")
            error('patworks:app:NoCode', ...
                'An anonymous function cannot be written as code: %s.', text);
        end
        text = "@" + text;
    elseif iscategorical(value) && ismatrix(value)
        % The labels and the categories (in order), so isequal holds.
        text = "categorical(" + codeFor(string(value)) + ", " + ...
            codeFor(reshape(string(categories(value)), 1, [])) + ")";
        if isordinal(value)
            text = extractBefore(text, strlength(text)) + ", Ordinal=true)";
        end
    elseif isdatetime(value) && ismatrix(value)
        text = "datetime(" + codeFor(posixtime(value)) + ", ConvertFrom=""posixtime""";
        if strlength(string(value.TimeZone)) > 0
            text = text + ", TimeZone=" + codeFor(string(value.TimeZone));
        end
        text = text + ")";
    elseif isobject(value) && ~isstring(value)
        text = objectCode(value);
    elseif ~ismatrix(value) || issparse(value)
        error('patworks:app:NoCode', 'A %s of size %s cannot be written as code.', ...
            class(value), mat2str(size(value)));
    elseif isnumeric(value) || islogical(value)
        text = numericCode(value);
    elseif isstring(value)
        text = arrayCode(value, @(s) stringCode(s), "strings");
    elseif ischar(value)
        if isempty(value)
            text = "''";
        elseif size(value, 1) == 1
            text = "'" + string(strrep(value, '''', '''''')) + "'";
        else
            error('patworks:app:NoCode', 'A char matrix cannot be written as code.');
        end
    elseif iscell(value)
        if isequal(size(value), [0 0])
            text = "{}";
        elseif isempty(value)
            text = "cell(" + size(value, 1) + ", " + size(value, 2) + ")";
        else
            parts = strings(size(value));
            for k = 1:numel(value)
                parts(k) = codeFor(value{k});
            end
            text = "{" + joinRows(parts) + "}";
        end
    elseif isstruct(value)
        text = structCode(value);
    else
        error('patworks:app:NoCode', 'A %s cannot be written as code.', class(value));
    end
end

function text = stringCode(s)
    if ismissing(s)
        text = "string(missing)";
    else
        text = """" + replace(s, """", """""") + """";
    end
end

function text = arrayCode(value, element, emptyMaker)
    % Scalars bare; other arrays in brackets; empty as maker(r, c).
    if isempty(value)
        text = emptyMaker + "(" + size(value, 1) + ", " + size(value, 2) + ")";
        return
    end
    parts = strings(size(value));
    for k = 1:numel(value)
        parts(k) = element(value(k));
    end
    if isscalar(value)
        text = parts;
    else
        text = "[" + joinRows(parts) + "]";
    end
end

function text = joinRows(parts)
    % Elements of a row joined by ", ", rows by "; ".
    rows = strings(size(parts, 1), 1);
    for r = 1:size(parts, 1)
        rows(r) = strjoin(parts(r, :), ", ");
    end
    text = strjoin(rows, "; ");
end

function text = numericCode(value)
    if islogical(value)
        if isempty(value)
            text = "false(" + size(value, 1) + ", " + size(value, 2) + ")";
        else
            text = arrayCode(value, @(v) string(v), "false");
        end
        return
    end
    kind = class(value);
    if isa(value, 'double') && isequal(size(value), [0 0])
        text = "[]";
        return
    end
    if isempty(value)
        text = "zeros(" + size(value, 1) + ", " + size(value, 2) + ", """ + kind + """)";
        if isa(value, 'double')
            text = "zeros(" + size(value, 1) + ", " + size(value, 2) + ")";
        end
        return
    end
    if ~isreal(value)
        text = string(mat2str(value, 17, 'class'));
        return
    end
    asDouble = double(value);
    if isvector(asDouble) && numel(asDouble) > 2 && all(asDouble == round(asDouble)) && ...
            all(diff(asDouble(:)) == 1)
        text = asDouble(1) + ":" + asDouble(end);
        if iscolumn(asDouble)
            text = "(" + text + ").'";
        end
    else
        text = arrayCode(asDouble, @(v) scalarCode(v), "zeros");
    end
    if ~isa(value, 'double')
        text = kind + "(" + text + ")";
    end
end

function text = scalarCode(v)
    % Shortest decimal text that reads back as V.
    if isnan(v)
        text = "NaN";
    elseif isinf(v)
        text = "Inf";
        if v < 0
            text = "-Inf";
        end
    else
        text = string(sprintf('%.15g', v));
        if str2double(text) ~= v
            text = string(sprintf('%.17g', v));
        end
    end
end

function text = structCode(value)
    names = string(fieldnames(value)).';
    if isempty(names)
        if ~isscalar(value)
            error('patworks:app:NoCode', 'A struct array without fields cannot be written as code.');
        end
        text = "struct()";
        return
    end
    if ~isempty(value) && ~isvector(value)
        error('patworks:app:NoCode', 'A struct matrix cannot be written as code.');
    end
    separator = ", ";
    if iscolumn(value) && ~isscalar(value)
        separator = "; ";
    end
    parts = strings(1, numel(names));
    for k = 1:numel(names)
        values = strings(1, numel(value));
        for j = 1:numel(value)
            values(j) = codeFor(value(j).(names(k)));
        end
        parts(k) = "'" + names(k) + "', {" + strjoin(values, separator) + "}";
    end
    if isempty(value) && ~isequal(size(value), [0 0])
        error('patworks:app:NoCode', 'An empty struct of size %s cannot be written as code.', ...
            mat2str(size(value)));
    end
    text = "struct(" + strjoin(parts, ", ") + ")";
end

function text = objectCode(value)
    % The constructor call CLASS(Name=value, ...) of an unfitted
    % object: the public properties that differ from CLASS(),
    % checked by calling it.
    if ~isscalar(value)
        error('patworks:app:NoCode', 'An array of %s cannot be written as code.', class(value));
    end
    name = string(class(value));
    if isa(value, 'patworks.Pipeline')
        codes = strings(1, numel(value.Steps));
        for k = 1:numel(value.Steps)
            codes(k) = codeFor(value.Steps{k});
        end
        text = "patworks.Pipeline({" + strjoin(codes, ", ") + "})";
        checkCode(text, value);
        return
    end
    try
        reference = feval(char(name));
    catch
        error('patworks:app:NoCode', '%s() cannot be called, so a %s cannot be written as code.', ...
            name, name);
    end
    props = publicProperties(value);
    [full, short] = deal(strings(1, 0));
    for k = 1:numel(props)
        current = value.(props(k));
        if sameValue(current, reference.(props(k)))
            continue
        end
        part = props(k) + "=" + codeFor(current);
        full(end+1) = part; %#ok<AGROW>
        if ~(isnumeric(current) && isempty(current))
            short(end+1) = part; %#ok<AGROW>
        end
    end
    % Without the empty settings first (often derived), else all.
    text = name + "(" + strjoin(short, ", ") + ")";
    if ~rebuilds(text, value)
        text = name + "(" + strjoin(full, ", ") + ")";
        checkCode(text, value);
    end
end

function checkCode(text, value)
    if ~rebuilds(text, value)
        error('patworks:app:NoCode', ...
            'The %s cannot be written as a constructor call (%s does not rebuild it).', ...
            class(value), text);
    end
end

function tf = rebuilds(text, value)
    % True when TEXT evaluates to an object with the same class and
    % public properties as VALUE.
    try
        make = str2func("@() " + text);
        rebuilt = make();
    catch
        tf = false;
        return
    end
    tf = strcmp(class(rebuilt), class(value));
    props = publicProperties(value);
    for k = 1:numel(props)
        if ~tf
            return
        end
        tf = sameValue(rebuilt.(props(k)), value.(props(k)));
    end
end

function names = publicProperties(value)
    meta = metaclass(value);
    list = meta.PropertyList;
    keep = false(numel(list), 1);
    for k = 1:numel(list)
        p = list(k);
        keep(k) = ~p.Dependent && ~p.Constant && ~p.Hidden && ...
            ischar(p.GetAccess) && strcmp(p.GetAccess, 'public');
    end
    names = string({list(keep).Name});
end

function tf = sameValue(a, b)
    % isequaln, with function handles compared by their text.
    if isa(a, 'function_handle') && isa(b, 'function_handle') && isscalar(a) && isscalar(b)
        tf = strcmp(func2str(a), func2str(b));
    else
        tf = isequaln(a, b);
    end
end

function splits = checkedSplits(splits, count)
    % SPLITS checked by the rules crossValidate applies (validateSplits on
    % COUNT rows), with each logical mask replaced by the column of its row
    % numbers; numeric indices stay as given, in their order.
    try
        checked = patworks.modelSelection.internal.validateSplits(splits, max(count, 2));
    catch cause
        error('patworks:app:Splits', 'These are not valid CV splits: %s', cause.message);
    end
    fields = intersect(["TrainIndices" "TestIndices" "GapIndices"], string(fieldnames(splits)).', 'stable');
    for k = 1:numel(splits)
        for field = fields
            if islogical(splits(k).(field))
                splits(k).(field) = checked(k).(field);
            end
        end
    end
end

function count = splitsExtent(splits)
    % The rows splits made on other rows index (their largest index, or
    % the length of their masks; at least 2).
    count = 2;
    fields = intersect(["TrainIndices" "TestIndices" "GapIndices"], string(fieldnames(splits)).', 'stable');
    for k = 1:numel(splits)
        for field = fields
            value = splits(k).(field);
            if islogical(value)
                count = max(count, numel(value));
            elseif isnumeric(value) && isreal(value)
                value = double(value(isfinite(value)));
                if ~isempty(value)
                    count = max(count, ceil(max(value(:))));
                end
            end
        end
    end
end

function value = indexColumn(value)
    value = double(reshape(value, [], 1));
end

function rows = gapRows(split)
    % The gap rows of a checked split (none without GapIndices).
    rows = zeros(0, 1);
    if isfield(split, 'GapIndices') && ~isempty(split.GapIndices)
        rows = indexColumn(split.GapIndices);
    end
end

function tf = sameRows(given, expected)
    % A cell of row indices (a CV result's TrainIndices or TestIndices)
    % holds EXPECTED, fold by fold and in order.
    given = reshape(given, [], 1);
    tf = numel(given) == numel(expected);
    for k = 1:numel(given)
        if ~tf
            return
        end
        tf = isnumeric(given{k}) && isequal(indexColumn(given{k}), expected{k});
    end
end

function cvSplitsError(what)
    error('patworks:app:CVSplits', ['The CV was run on other splits than WS.Splits (%s): ' ...
        'the script would score other rows. Run it with Splits=WS.Splits.'], what);
end

function [values, note, ok] = inferredCVOptions(cv, count)
    % The crossValidate options besides Splits that remake CV, read from
    % it. Sample weights are put back in calibration-row order from
    % PooledWeights (one per validated appearance); OK is false (NOTE
    % says why) when that cannot be done.
    values = struct('Scoring', cv.Scoring);
    if isfield(cv, 'Aggregation')
        values.Aggregation = cv.Aggregation;
    end
    jobs = 1;
    if isfield(cv, 'Execution') && isstruct(cv.Execution) && ...
            isfield(cv.Execution, 'NJobsRequested') && isnumeric(cv.Execution.NJobsRequested)
        jobs = cv.Execution.NJobsRequested;
    end
    values.NJobs = jobs;
    values.Seed = cv.Seed;
    if isfield(cv, 'FittedModels') && ~isempty(cv.FittedModels)
        values.ReturnModels = true;
    end
    if isfield(cv, 'TrainIndices') && isempty(cv.TrainIndices)
        values.ReturnIndices = false;
    end
    note = "";
    ok = true;
    if isfield(cv, 'PooledWeights') && ~isempty(cv.PooledWeights)
        [weights, note] = rowWeights(cv, count);
        ok = ~isempty(weights);
        if ok
            values.SampleWeights = weights;
        end
    end
    if isfield(cv, 'Groups') && ~isempty(cv.Groups)
        values.Groups = cv.Groups;
    end
end

function [weights, note] = rowWeights(cv, count)
    % One weight per calibration row from PooledWeights (in the order of
    % PooledSampleIndices). Rows never validated do not enter any score:
    % weight 0. [] with NOTE when the weights cannot be placed.
    weights = [];
    note = "";
    pooled = cv.PooledWeights;
    if ~isfield(cv, 'PooledSampleIndices') || ~isnumeric(cv.PooledSampleIndices) || ...
            ~isnumeric(pooled) || numel(cv.PooledSampleIndices) ~= numel(pooled)
        note = "the result has no row for every weight";
        return
    end
    rows = indexColumn(cv.PooledSampleIndices);
    pooled = double(pooled(:));
    if any(rows < 1 | rows > count | rows ~= fix(rows))
        note = "its rows are not rows of the " + count + " calibration rows";
        return
    end
    [validated, first] = unique(rows);
    values = zeros(count, 1);
    values(validated) = pooled(first);
    if ~isequal(values(rows), pooled)
        note = "a row validated in several folds has different weights";
        return
    end
    if ~any(values > 0)
        note = "no validated row has a positive weight";
        return
    end
    weights = values;
    missing = count - numel(validated);
    if missing > 0
        note = missing + " calibration row(s) never validated are written with weight 0 " + ...
            "(their weights enter no score)";
    end
end

function checkCVOptions(cv, options, count)
    % Explicit crossValidate options that remake CV: its sample weights
    % (PooledWeights) and its Seed.
    pooled = [];
    if isfield(cv, 'PooledWeights')
        pooled = cv.PooledWeights;
    end
    given = [];
    if isfield(options, 'SampleWeights')
        given = options.SampleWeights;
    end
    if isempty(pooled) && ~isempty(given)
        error('patworks:app:CVOptions', ...
            'CVOptions has SampleWeights, but the CV was scored without sample weights.');
    elseif ~isempty(pooled) && isempty(given)
        error('patworks:app:CVOptions', ['The CV was scored with sample weights, but CVOptions ' ...
            'has no SampleWeights: the script would score without them.']);
    elseif ~isempty(given)
        if ~(isnumeric(given) && isvector(given) && numel(given) == count) || ...
                ~isfield(cv, 'PooledSampleIndices') || ~isnumeric(cv.PooledSampleIndices)
            error('patworks:app:CVOptions', ...
                'CVOptions SampleWeights must hold one weight per calibration row (%d).', count);
        end
        weights = double(given(:));
        if ~isequal(weights(indexColumn(cv.PooledSampleIndices)), double(pooled(:)))
            error('patworks:app:CVOptions', ['CVOptions SampleWeights are not the weights the CV ' ...
                'was scored with (PooledWeights).']);
        end
    end
    if isfield(options, 'Seed') && isfield(cv, 'Seed') && ~isequal(double(options.Seed), double(cv.Seed))
        error('patworks:app:CVOptions', 'CVOptions Seed=%g is not the Seed of the CV (%g).', ...
            double(options.Seed), double(cv.Seed));
    end
end

function value = curatedOrEmpty(curation, data)
    % apply(CURATION, DATA), or [] when the curation does not apply to DATA.
    try
        value = curation.apply(data);
    catch
        value = [];
    end
end

function text = samplesColumnCode(cal, value)
    % cal.Samples.NAME when VALUE is a Samples column of cal ("" otherwise),
    % so a scheme grouped or stratified by a column (categorical, datetime,
    % ...) is written as the column it reads.
    text = "";
    samples = cal.Samples;
    names = string(samples.Properties.VariableNames);
    for k = 1:numel(names)
        if isequaln(samples.(names(k)), value)
            if isvarname(names(k))
                text = "cal.Samples." + names(k);
            else
                text = "cal.Samples.(""" + names(k) + """)";
            end
            return
        end
    end
end

function text = confidenceArgument(detector)
    % ", Confidence=0.99" for limits Explore set at another level than the
    % default 95 %, else "" (the script of a default Explore is unchanged).
    text = "";
    if isprop(detector, 'Confidence') && detector.Confidence ~= 0.95
        text = ", Confidence=" + patworks.app.internal.EstimatorCatalogue.literal(detector.Confidence);
    end
end

% ---- study export (exportStudy) -------------------------------------------

function sources = studySources(files)
    % Location (as given and resolved), size and SHA-256 of each source file.
    sources = struct('Location', {}, 'Resolved', {}, 'Bytes', {}, 'SHA256', {});
    for k = 1:numel(files)
        file = files(k);
        if ~isfile(file)
            error('patworks:app:StudySource', ...
                'The source file "%s" does not exist: Sources= names the original input files.', file);
        end
        info = dir(file);
        sources(end+1) = struct('Location', file, ... %#ok<AGROW>
            'Resolved', string(fullfile(info(1).folder, info(1).name)), ...
            'Bytes', info(1).bytes, 'SHA256', patworks.internal.handoffFileHash(file));
    end
end

function value = studyRow(rows)
    % Row numbers as a double row vector (a logical mask as its rows).
    if islogical(rows)
        rows = find(rows);
    end
    value = reshape(double(rows), 1, []);
end

function codes = stepCodes(steps)
    codes = strings(1, numel(steps));
    for k = 1:numel(steps)
        codes(k) = codeFor(steps{k});
    end
end

function entry = studyFile(path, kind, value, role, optional)
    % One file of the bundle (patworks.app.internal.writeStudy).
    entry = struct();
    entry.Path = string(path);
    entry.Kind = string(kind);
    entry.Value = value;
    entry.Role = string(role);
    entry.Optional = optional;
end

function text = csvText(values)
    % Quoted CSV fields.
    text = """" + replace(values, """", """""") + """";
end

function lines = studyHeader(name, created, release, copy)
    % The lines of study.m before generateCode: read the data copy, or stop.
    lines = ["% PATworks study, exported " + created + " with PATworks " + patworks.version + ...
        " in MATLAB " + release + "."; ...
        "% Replay and verify it in a fresh MATLAB session (folder: the folder of this file):"; ...
        "%     report = patworks.app.replayStudy(folder);"; ...
        "% manifest.json records the data fingerprints, the splits, seeds and options and"; ...
        "% the reference predictions the replay is checked against."; ...
        "if ~exist(""" + name + """, ""var"")"];
    if copy
        lines = [lines; ...
            "    studyFile = load(fullfile(fileparts(mfilename(""fullpath"")), ""data"", ""original.mat""), """ + ...
            name + """);"; ...
            "    " + name + " = studyFile." + name + ";"; ...
            "    clear studyFile"];
    else
        lines = [lines; ...
            "    error(""patworks:app:StudyNeedsData"", ""This study keeps no copy of its data: load it " + ...
            "into the variable " + name + " (see manifest.json, Data) and run this script again."");"];
    end
    lines = [lines; "end"; ""];
end

function [predictions, folds] = cvTables(cv, splits, ids)
    % Every held-out appearance of a CV result, and its fold scores.
    predictions = [];
    folds = [];
    if isfield(cv, 'FoldScores') && ~isempty(cv.FoldScores) && isnumeric(cv.FoldScores)
        scores = double(cv.FoldScores(:));
        folds = table((1:numel(scores)).', scores, 'VariableNames', {'Fold', 'Score'});
    end
    if ~all(isfield(cv, {'PooledSampleIndices', 'PooledPredictions', 'PooledTruth'})) || ...
            isempty(cv.PooledSampleIndices) || ~isnumeric(cv.PooledSampleIndices)
        return
    end
    rows = indexColumn(cv.PooledSampleIndices);
    count = numel(rows);
    if size(cv.PooledPredictions, 1) ~= count || size(cv.PooledTruth, 1) ~= count || ...
            any(rows < 1 | rows > numel(ids) | rows ~= fix(rows))
        return
    end
    fold = NaN(count, 1);
    if isstruct(splits) && isfield(splits, 'TestIndices')
        sizes = arrayfun(@(s) numel(s.TestIndices), splits);
        if sum(sizes) == count
            fold = repelem((1:numel(sizes)).', sizes(:));
        end
    end
    predictions = table((1:count).', fold, rows, ids(rows), cv.PooledTruth, cv.PooledPredictions, ...
        'VariableNames', {'Appearance', 'Fold', 'CalibrationRow', 'SampleID', 'Truth', 'Predicted'});
    if isfield(cv, 'PooledWeights') && isnumeric(cv.PooledWeights) && numel(cv.PooledWeights) == count
        predictions.Weight = double(cv.PooledWeights(:));
    end
end

function data = readSource(source)
    % Read the data as the script of a workflow from fromFile does.
    fields = string(fieldnames(source.Options)).';
    args = cell(1, 2 * numel(fields));
    for k = 1:numel(fields)
        args(2 * k - 1:2 * k) = {char(fields(k)), source.Options.(fields(k))};
    end
    if source.Reader == "readTable"
        data = patworks.io.readTable(source.File, args{:});
    else
        [~, data] = patworks.io.importSpectra(source.File, args{:});
    end
end

function names = responseCandidates(file)
    % The numeric columns of a tidy table that are neither spectra nor
    % SampleID: ResponseColumns="auto" (none for a table readTable
    % cannot read).
    names = strings(1, 0);
    try
        data = patworks.io.readTable(file);
    catch
        return
    end
    samples = data.Samples;
    for name = string(samples.Properties.VariableNames)
        value = samples.(name);
        if name ~= "SampleID" && isnumeric(value) && size(value, 2) == 1 && any(isfinite(value))
            names(end+1) = name; %#ok<AGROW>
        end
    end
end
