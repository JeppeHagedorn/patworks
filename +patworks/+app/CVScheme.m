classdef CVScheme < patworks.app.internal.AppWindow
    %CVScheme - Choose and inspect a cross-validation scheme before it is used
    %   APP = patworks.app.CVScheme(D) opens a small window on the
    %   patworks.SpectralData D to choose a cross-validation scheme and see
    %   at a glance whether it is honest: a sample-by-split map (training,
    %   test, unused, gap), an integrity check (are groups or replicate
    %   scans in training and test of the same split?), the spread of y in
    %   each test set against all rows, and an optional second scheme held
    %   for comparison. "Use splits" hands back the split struct exactly as
    %   patworks.modelSelection.makeSplits makes it (result(APP).Splits),
    %   with its checks and the makeSplits options (Scheme); generateCode
    %   writes that makeSplits call.
    %
    %   The splits index the rows cross-validation runs on: for a
    %   SpectralData with a Role column, the calibration rows
    %   (D.role("calibration"), see Rows); with Curation=C, the rows of
    %   C.apply(D), so excluded scans are in no split.
    %
    %   APP = patworks.app.CVScheme() opens the bundled beer data (its 40
    %   calibration spectra).
    %
    %   APP = patworks.app.CVScheme(Y, Groups=G, SampleIDs=IDS, Time=T)
    %   opens a vector of responses Y (one per row) with optional group
    %   labels, sample IDs and time stamps, each one value per row. The
    %   generated code calls makeSplits(numel(y), ...) and names the vectors
    %   groups, classes and sampleIDs. Repeated SampleIDs (replicate scans)
    %   are kept together by default, as for a SpectralData.
    %
    %   APP = patworks.app.CVScheme(D, Splits=S) opens the split struct S
    %   (from makeSplits or written by hand, on the same rows) to inspect
    %   it; the method "supplied" keeps it, and the code reproduces it
    %   (with Method="predefined" and FoldIDs when every row is tested once,
    %   in fold order).
    %
    %   R = patworks.app.CVScheme.pick(D, ...) opens the window and waits: R
    %   is result(APP) when you press "Use splits", [] when you close it.
    %
    %   Options (the makeSplits options are its own, with the same defaults):
    %       Method           - "venetian" (default: the shared default
    %                          design of the app windows, defaultSplits:
    %                          at most 5 splits, fewer for fewer samples or
    %                          groups or a smaller class), "kfold", "random",
    %                          "contiguous", "group", "stratified", "loo",
    %                          "holdout", "time", "group-time", or
    %                          "supplied" (the default with Splits)
    %       NumFolds, NumRepeats, Seed, BlockSize, TestFraction, Gap - as in
    %                          makeSplits (5, 1, 2300, 1, 0.2, 0); without
    %                          Method, NumFolds is that of the default
    %                          design
    %       InitialTrainSize, TestSize - "time" designs; [] or 0 = the
    %                          makeSplits default
    %       Groups           - Samples column (a vector with Y) of groups:
    %                          batches, or specimens with replicate scans.
    %                          Not given, with no Method, and the
    %                          SampleIDs repeat: SampleID (sampleIDs with a
    %                          vector Y)
    %       KeepGroupsTogether - pass Groups to makeSplits, so each group
    %                          stays in one fold (default true); false
    %                          only checks the scheme against them
    %       Classes          - Samples column (a vector with Y) of classes
    %                          to balance (makeSplits Labels)
    %       Time             - Samples column (a vector with Y) of time
    %                          stamps: sort the map by time and check that
    %                          the rows are in time order for time designs
    %       SampleIDs        - one ID per element of Y (with Y only); the
    %                          code names them sampleIDs, a column offered
    %                          under Groups
    %       Rows             - "calibration" (default) or "all": the rows of
    %                          a SpectralData with several roles to split;
    %                          with "all", rows with a blank Role among
    %                          others are split too (cohort "No role"),
    %                          and "calibration" is then refused
    %                          (patworks:app:MissingRole)
    %       Curation         - patworks.Curation of the data (from
    %                          patworks.app.Data): its excluded scans are in
    %                          no split
    %       Splits           - split struct to inspect
    %       SortBy           - order of the map's rows: "row" (default),
    %                          "y", "group", "time" or "fold" (the split
    %                          that tests each row)
    %       VariableName     - name of the data in the code (default: the
    %                          name of the variable you passed, else data,
    %                          or y for a vector)
    %       Restore          - result(APP).Restore of an earlier CVScheme
    %                          window: reopen as it was (its schemes and the
    %                          held one reused when the inputs are the same)
    %       Title, Position, Visible
    %
    %   Methods (every control calls one of them):
    %       setMethod(APP, M)          - the makeSplits method (or "supplied")
    %       setOption(APP, NAME, V)    - NumFolds, NumRepeats, Seed,
    %                                    BlockSize, TestFraction,
    %                                    InitialTrainSize, TestSize or Gap
    %       setGroups(APP, COLUMN)     - Groups column ("" = none)
    %       keepGroupsTogether(APP, TF) - pass Groups to makeSplits or only
    %                                    check against them
    %       setClasses(APP, COLUMN)    - Classes column ("" = none)
    %       setRows(APP, ROWS)         - "calibration" or "all"
    %       sortRows(APP, BY)          - order of the map (a view; undo
    %                                    skips it)
    %       holdForCompare(APP), clearCompare(APP) - keep the summary of
    %                                    this scheme beside the next one
    %       result(APP)                - struct: Splits (the split struct),
    %                                    Checks, Scheme (the makeSplits
    %                                    options), Restore
    %       generateCode(APP)          - the makeSplits call as a script
    %       commit(APP), undo(APP), redo(APP), close(APP)
    %
    %   Properties:
    %       Method, Settings (struct of the eight numeric options), Groups,
    %       KeepGroups, Classes, Rows, SortBy, Splits, Checks (what the
    %       integrity panel says: leaking groups and SampleIDs per split,
    %       test sizes, how often each row is tested), Held (the scheme held
    %       for comparison, or []), NumRows, Figure, Timings, Status,
    %       IsDirty, CanUndo, CanRedo
    %
    %   Events:
    %       Committed - "Use splits" was pressed; the event data's Result is
    %                   result(APP)
    %
    %   Notes:
    %       The window computes nothing of its own: every scheme is made by
    %       makeSplits with the options shown in the code. A group that has
    %       rows in training and in test of one split, or a SampleID with
    %       replicate scans on both sides, makes the cross-validation error
    %       too optimistic: the window names them in coral and marks their
    %       rows beside the map. It suggests, never changes the scheme
    %       itself. Mouse and keys: F1 in the window. Guide: docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("glucose");
    %       app = patworks.app.CVScheme(d, Groups="Batch", KeepGroupsTogether=false, Visible="off");
    %       disp(numel(app.Checks.LeakingGroups))   % number of batches that are split
    %       setMethod(app, "group");
    %       s = result(app).Splits;
    %       disp(generateCode(app))
    %       close(app)
    %
    %   See also patworks.modelSelection.makeSplits, patworks.plot.splits,
    %       patworks.modelSelection.crossValidate, patworks.app.Data

    properties (Dependent, SetAccess = private)
        Method        % makeSplits method, or "supplied"
        Settings      % NumFolds, NumRepeats, Seed, BlockSize, TestFraction, InitialTrainSize, TestSize, Gap
        Groups        % Column of the groups ("" = none)
        KeepGroups    % Groups go to makeSplits (else they are only checked)
        Classes       % Column of the classes to balance ("" = none)
        Rows          % "calibration" or "all"
        SortBy        % Order of the map's rows
        Splits        % The split struct (as result)
        Checks        % What the integrity panel reports
        NumRows       % Rows the splits index
    end

    properties (SetAccess = private)
        Held = []     % Scheme held for comparison: Label and Summary, or []
    end

    properties (SetAccess = private, Hidden)
        Graphics = struct()   % Axes and graphics objects of the plots
    end

    properties (Constant, Hidden)
        MethodNames = ["kfold", "random", "venetian", "contiguous", "group", "stratified", ...
            "loo", "holdout", "time", "group-time"]
        MethodLabels = ["K-fold (shuffled)", "Random (shuffled, classes)", "Venetian blinds", ...
            "Contiguous blocks", "Group (whole groups)", "Stratified (classes)", "Leave one out", ...
            "Holdout", "Time (forward)", "Group-time (forward, whole groups)"]
        OptionNames = ["NumFolds", "NumRepeats", "Seed", "BlockSize", "TestFraction", ...
            "InitialTrainSize", "TestSize", "Gap"]
        SortNames = ["row", "y", "group", "time", "fold"]
        SortLabels = ["Row order", "y", "Group", "Time", "Test fold"]
        SummaryLabels = ["Scheme", "Splits", "Held out per split", "Test rows per split", "Groups", ...
            "Replicate scans", "Test-set y (medians)", "Cohorts in test"]
        MaxGroupLines = 20   % Most groups named and parted by white lines on the map
    end

    properties (Access = private)
        InputKind (1,1) string = "data"   % "data", "bundled" or "vector"
        VariableName (1,1) string = ""
        Original = []                     % The SpectralData as given
        Record = []                       % patworks.Curation
        Subsets = struct()                % calibration / all: N, Y, IDs, Cohort, Samples
        HasRoles (1,1) logical = false
        RolesIncomplete (1,1) logical = false   % Some Role blank (Rows="all" only)
        Columns = strings(1, 0)           % Samples columns offered as groups and classes
        TimeSource (1,1) string = ""      % Column (or vector name) of the time stamps
        ResponseLabel (1,1) string = "y"
        Supplied = []                     % struct: Kind, Splits, FoldIDs, Roles, Repeat, Fold, HasGap
        Cache = []                        % containers.Map: settings key -> computed scheme
        Current = struct()                % Splits, Checks of the state
        UI = struct()
        Form = []
        Press = struct('Kind', "", 'Point', [], 'Pixel', [], 'UpFcn', [])   % A press on the map or strip, until its release
    end

    methods
        function obj = CVScheme(data, options)
            arguments
                data = []
                options.Method {mustBeTextScalar} = ""
                options.NumFolds {mustBeNumeric, mustBeReal, mustBeScalarOrEmpty, mustBeInteger, mustBeGreaterThanOrEqual(options.NumFolds, 2)} = []
                options.NumRepeats (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 1
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.BlockSize (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 1
                options.TestFraction (1,1) {mustBeNumeric, mustBeReal, mustBeGreaterThan(options.TestFraction, 0), mustBeLessThan(options.TestFraction, 1)} = 0.2
                options.InitialTrainSize {mustBeNumeric, mustBeReal, mustBeScalarOrEmpty, mustBeInteger, mustBeNonnegative} = 0
                options.TestSize {mustBeNumeric, mustBeReal, mustBeScalarOrEmpty, mustBeInteger, mustBeNonnegative} = 0
                options.Gap (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative} = 0
                options.Groups = []
                options.KeepGroupsTogether (1,1) logical = true
                options.Classes = ""
                options.Time = ""
                options.SampleIDs = []
                options.Rows {mustBeTextScalar} = "calibration"
                options.Curation (1,1) {mustBeA(options.Curation, 'patworks.Curation')} = patworks.Curation()
                options.Splits {patworks.app.CVScheme.mustBeSplits} = []
                options.SortBy {mustBeTextScalar} = "row"
                options.VariableName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "CV scheme"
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
            obj.Cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            groupsGiven = ~(isnumeric(options.Groups) && isempty(options.Groups));
            if ~groupsGiven
                options.Groups = "";
            end
            [groups, classes] = obj.readInput(data, options);
            obj.readSupplied(options.Splits, options.Rows);

            method = lower(string(options.Method));
            numFolds = double(options.NumFolds);
            if method == ""
                method = "venetian";
                if ~isempty(obj.Supplied)
                    method = "supplied";
                else
                    [groups, folds] = obj.defaultDesign(options.Rows, groups, groupsGiven, ...
                        options.KeepGroupsTogether, classes);
                    if isempty(numFolds)
                        numFolds = folds;
                    end
                end
            end
            if isempty(numFolds)
                numFolds = 5;   % the makeSplits default
            end
            obj.checkMethod(method);
            settings = struct('NumFolds', numFolds, ...
                'NumRepeats', double(options.NumRepeats), 'Seed', double(options.Seed), ...
                'BlockSize', double(options.BlockSize), 'TestFraction', double(options.TestFraction), ...
                'InitialTrainSize', orZero(options.InitialTrainSize), ...
                'TestSize', orZero(options.TestSize), 'Gap', double(options.Gap));
            first = struct('Method', method, 'Settings', settings, 'Groups', groups, ...
                'KeepGroups', options.KeepGroupsTogether, 'Classes', classes, ...
                'Rows', obj.checkRows(options.Rows), 'Sort', obj.checkSort(options.SortBy));
            % Restore=: the state of an earlier result (its splits and
            % checks reused when the inputs are the same); otherwise the
            % options, where settings makeSplits rejects are an error.
            if ~obj.useRestore(options.Restore)
                obj.apply(first);
                obj.State = first;
            end

            obj.buildWindow(string(options.Title), PrimaryText="Use splits", HelpTopic="APPS", ...
                Position=options.Position);
            try
                obj.buildControls();
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.showWindow(visible, started);
        end

        function value = get.Method(obj)
            value = obj.State.Method;
        end

        function value = get.Settings(obj)
            value = obj.State.Settings;
        end

        function value = get.Groups(obj)
            value = obj.State.Groups;
        end

        function value = get.KeepGroups(obj)
            value = obj.State.KeepGroups;
        end

        function value = get.Classes(obj)
            value = obj.State.Classes;
        end

        function value = get.Rows(obj)
            value = obj.State.Rows;
        end

        function value = get.SortBy(obj)
            value = obj.State.Sort;
        end

        function value = get.Splits(obj)
            value = obj.Current.Splits;
        end

        function value = get.Checks(obj)
            value = obj.Current.Checks;
        end

        function value = get.NumRows(obj)
            value = obj.subset(obj.State.Rows).N;
        end

        function setMethod(obj, method)
            %setMethod - Make the splits with another makeSplits method
            %   setMethod(APP, M) sets the method ("kfold", "random",
            %   "venetian", "contiguous", "group", "stratified", "loo",
            %   "holdout", "time", "group-time", or "supplied" when the
            %   window was opened with Splits=). The settings the method
            %   does not use are kept for later. "group" and "group-time"
            %   need Groups, "stratified" needs Classes.
            arguments
                obj (1,1) patworks.app.CVScheme
                method {mustBeTextScalar}
            end
            obj.requireWindow();
            method = lower(string(method));
            obj.checkMethod(method);
            candidate = obj.State;
            candidate.Method = method;
            obj.transact("Method " + method, candidate);
        end

        function setOption(obj, name, value)
            %setOption - Change one makeSplits setting
            %   setOption(APP, NAME, VALUE) sets NumFolds, NumRepeats, Seed,
            %   BlockSize, TestFraction, InitialTrainSize, TestSize or Gap
            %   (0 = the makeSplits default for InitialTrainSize and
            %   TestSize) and makes the splits again. A value makeSplits
            %   rejects leaves the scheme as it was.
            arguments
                obj (1,1) patworks.app.CVScheme
                name {mustBeTextScalar}
                value (1,1) {mustBeNumeric, mustBeReal, mustBeFinite}
            end
            obj.requireWindow();
            name = string(name);
            if ~ismember(name, obj.OptionNames)
                error('patworks:app:UnknownOption', ...
                    'Choose one of %s.', strjoin(obj.OptionNames, ", "));
            end
            candidate = obj.State;
            candidate.Settings.(name) = double(value);
            obj.transact(name + " → " + numberText(double(value)), candidate);
        end

        function setGroups(obj, column)
            %setGroups - The groups: a Samples column ("" = none)
            %   setGroups(APP, COLUMN) checks the scheme against the groups
            %   in COLUMN (batches, or SampleID for replicate scans) and,
            %   with KeepGroups, passes them to makeSplits so that each
            %   group stays in one fold.
            arguments
                obj (1,1) patworks.app.CVScheme
                column {mustBeTextScalar}
            end
            obj.requireWindow();
            column = obj.checkColumn(column, "Groups");
            candidate = obj.State;
            candidate.Groups = column;
            if candidate.Sort == "group" && column == ""
                candidate.Sort = "row";
            end
            action = "No groups";
            if column ~= ""
                action = "Groups: " + column;
            end
            obj.transact(action, candidate);
        end

        function keepGroupsTogether(obj, keep)
            %keepGroupsTogether - Pass Groups to makeSplits, or only check against them
            %   keepGroupsTogether(APP, true) keeps every group in one fold
            %   (makeSplits Groups=); false makes the splits without the
            %   groups and only reports groups split across training and
            %   test. "group" and "group-time" always use them, "time"
            %   never.
            arguments
                obj (1,1) patworks.app.CVScheme
                keep (1,1) logical
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.KeepGroups = keep;
            action = "Groups only checked";
            if keep
                action = "Groups kept together";
            end
            obj.transact(action, candidate);
        end

        function setClasses(obj, column)
            %setClasses - The classes to balance over the folds ("" = none)
            %   setClasses(APP, COLUMN) passes the classes in COLUMN to
            %   makeSplits as Labels with "stratified" (which needs them),
            %   "random", "holdout", "contiguous" and "venetian".
            arguments
                obj (1,1) patworks.app.CVScheme
                column {mustBeTextScalar}
            end
            obj.requireWindow();
            column = obj.checkColumn(column, "Classes");
            candidate = obj.State;
            candidate.Classes = column;
            action = "No classes";
            if column ~= ""
                action = "Classes: " + column;
            end
            obj.transact(action, candidate);
        end

        function setRows(obj, rows)
            %setRows - Split the calibration rows or all rows
            %   setRows(APP, "calibration") splits D.role("calibration");
            %   setRows(APP, "all") every row, whatever its role (the
            %   cohorts in each test set are then counted).
            arguments
                obj (1,1) patworks.app.CVScheme
                rows {mustBeTextScalar}
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Rows = obj.checkRows(rows);
            obj.transact("Rows: " + candidate.Rows, candidate);
        end

        function sortRows(obj, by)
            %sortRows - Order of the map's rows (a view; undo skips it)
            %   sortRows(APP, BY) with "row", "y", "group" (needs Groups),
            %   "time" (needs Time) or "fold" (the split that tests each
            %   row first). The splits do not change.
            arguments
                obj (1,1) patworks.app.CVScheme
                by {mustBeTextScalar}
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Sort = obj.checkSort(by);
            obj.transact("Map sorted by " + lower(obj.SortLabels(obj.SortNames == candidate.Sort)), ...
                candidate, Record=false);
        end

        function holdForCompare(obj)
            %holdForCompare - Keep this scheme's summary beside the next one
            %   holdForCompare(APP) copies the integrity summary of the
            %   scheme shown into the compare column; change the scheme to
            %   compare the two side by side. clearCompare removes it. A
            %   view: undo skips it.
            arguments
                obj (1,1) patworks.app.CVScheme
            end
            obj.requireWindow();
            obj.Held = struct('Label', obj.schemeLabel(obj.State), ...
                'Summary', obj.summarize(obj.State, obj.Current.Checks));
            obj.refreshView("Held " + obj.Held.Label + " for comparison", 0, obj.SelectBudgetMs);
        end

        function clearCompare(obj)
            %clearCompare - Remove the held scheme
            arguments
                obj (1,1) patworks.app.CVScheme
            end
            obj.requireWindow();
            obj.Held = [];
            obj.refreshView("Comparison cleared", 0, obj.SelectBudgetMs);
        end

        function value = result(obj)
            %RESULT - The splits, their checks and the makeSplits options that make them
            %   R = RESULT(APP) returns a struct with
            %       Splits  - the 1-by-K split struct with TrainIndices and
            %                 TestIndices (and GapIndices, Repeat and Fold
            %                 when the design has them), rows of the data
            %                 the splits index (see NumRows); identical
            %                 (isequal) to splits in generateCode(APP).
            %                 Pass it as Splits= to crossValidate, the app
            %                 windows and the others
            %       Checks  - what the integrity panel reports (Checks)
            %       Scheme  - the makeSplits options that make Splits from
            %                 NumRows rows, a struct (Method, NumFolds,
            %                 Groups, Labels, Seed, ... as values):
            %                 makeSplits(NumRows, Name, Value, ...) of its
            %                 fields gives Splits. Supplied splits in fold
            %                 order: Method "predefined" with FoldIDs; other
            %                 supplied splits: []
            %       Restore - reopens the window as it is (Restore=)
            %
            %   See also generateCode, patworks.modelSelection.makeSplits
            arguments
                obj (1,1) patworks.app.CVScheme
            end
            value = struct('Splits', obj.Current.Splits, 'Checks', obj.Current.Checks, ...
                'Scheme', obj.schemeOf(obj.State), 'Restore', obj.restorePoint());
        end

        function code = generateCode(obj)
            %generateCode - The scheme as a MATLAB script
            %   CODE = generateCode(APP) loads (for the bundled data) and
            %   curates (with Curation=) the data, takes its calibration
            %   rows (cal = D.role("calibration")) when it has other roles,
            %   and calls patworks.modelSelection.makeSplits with the
            %   options of the scheme; it defines splits, identical to
            %   result(APP). With a vector Y the script uses numel(y) and
            %   the vectors groups and classes. Supplied splits are written
            %   as fold IDs (makeSplits Method="predefined" when they are
            %   numbered in row order) or, for other designs, as one text
            %   row per split.
            %
            %   See also result
            arguments
                obj (1,1) patworks.app.CVScheme
            end
            state = obj.State;
            [lines, reference] = obj.sourceLines(state.Rows);
            lines = ["% Cross-validation scheme chosen in patworks.app.CVScheme", lines];
            if state.Method == "supplied"
                lines = [lines, obj.suppliedLines(reference)];
            else
                opts = obj.splitArguments(state);
                texts = [opts.Name] + "=" + [opts.Code];
                lines = [lines, callLines("splits = patworks.modelSelection.makeSplits(" + ...
                    obj.countCode(reference) + ", ", texts)];
            end
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the splits you hand back
            %   R = patworks.app.CVScheme.pick(D, ...) opens the window like
            %   patworks.app.CVScheme(D, ...) and waits. R is result(APP)
            %   when you press "Use splits" and [] when you close the
            %   window; the window closes either way.
            %
            %   Example:
            %       % r = patworks.app.CVScheme.pick(cal);   % waits; r.Splits
            %
            %   See also result, commit
            name = "";
            try
                name = string(inputname(1));   % the caller's name for the data
            catch
                % An expression, or no input: the window's default name.
            end
            args = patworks.app.internal.AppWindow.pickArguments(varargin, name);
            app = patworks.app.CVScheme(args{:});
            value = app.waitForResult();
        end
    end

    methods (Static, Hidden)
        function mustBeSplits(value)
            %mustBeSplits - Empty, or a struct (the split struct of makeSplits)
            if ~(isempty(value) && isnumeric(value)) && ~isstruct(value)
                error('patworks:app:Splits', ...
                    'Splits must be a split struct (TrainIndices, TestIndices) from makeSplits.');
            end
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Make (or recall) the splits and their checks for CANDIDATE.
            obj.checkSort(candidate.Sort, candidate);
            key = obj.cacheKey(candidate);
            if isKey(obj.Cache, key)
                obj.Current = obj.Cache(key);
                return
            end
            rows = obj.subset(candidate.Rows);
            if candidate.Method == "supplied"
                if isempty(obj.Supplied)
                    error('patworks:app:NoSuppliedSplits', ...
                        'Open the window with Splits= to inspect supplied splits.');
                end
                if rows.N ~= obj.Supplied.N
                    error('patworks:app:Splits', ...
                        'The supplied splits are for %d rows, not %d.', obj.Supplied.N, rows.N);
                end
                splits = obj.suppliedSplits();
            else
                opts = obj.splitArguments(candidate);
                pairs = reshape([cellstr([opts.Name]); {opts.Value}], 1, []);
                splits = patworks.modelSelection.makeSplits(rows.N, pairs{:});
            end
            computed = struct('Splits', splits, 'Checks', obj.check(splits, rows, candidate));
            if obj.Cache.Count >= 64
                remove(obj.Cache, keys(obj.Cache));
            end
            obj.Cache(key) = computed;
            obj.Current = computed;
        end

        function draw(obj)
            obj.syncControls();
            obj.phase("controls");
            order = obj.rowOrder(obj.State);
            obj.drawMap(order);
            obj.phase("map");
            obj.drawSpread();
            obj.phase("y per test set");
            obj.drawChecks();
            obj.phase("integrity");
        end

        function tf = sameResult(~, a, b)
            % The map's order is a view, not part of the scheme.
            tf = isequal(rmfield(a, 'Sort'), rmfield(b, 'Sort'));
        end

        function text = describeResult(~, value)
            text = numel(value.Splits) + " splits";
        end

        function fields = restoreFields(obj)
            % The scheme held for comparison and every scheme made so far:
            % reopened with the same inputs, nothing is made again.
            fields = struct('Held', obj.Held, 'CacheKeys', {keys(obj.Cache)}, ...
                'Cache', {values(obj.Cache)});
        end

        function state = restoreState(obj, restore, sameInput)
            % The held scheme of RESTORE (a summary of its data) and its
            % splits and checks, only when the inputs have the stamp they had.
            fields = restore.Fields;
            if sameInput && isfield(fields, 'Held') && (isempty(fields.Held) || ...
                    (isstruct(fields.Held) && all(isfield(fields.Held, {'Label', 'Summary'}))))
                obj.Held = fields.Held;
            end
            if sameInput && isfield(fields, 'CacheKeys') && isfield(fields, 'Cache')
                names = fields.CacheKeys;
                computed = fields.Cache;
                for k = 1:min(numel(names), numel(computed))
                    obj.Cache(char(names{k})) = computed{k};
                end
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
        end

        function stamp = inputStamp(obj)
            % The data, its curation and supplied splits: what every scheme depends on.
            stamp = patworks.app.internal.AppWindow.fingerprint(obj.InputKind, obj.Original, ...
                obj.Record, obj.Subsets, obj.Supplied, obj.TimeSource);
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "Ctrl+C", "Copy the makeSplits call"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help"];
        end

        function rows = mouseActions(~)
            rows = ["Click the map", "Name the sample and its role in that split"; ...
                "Drag", "Pan"; ...
                "Scroll, pinch", "Zoom"];
        end
    end

    methods (Access = private)
        function [groups, folds] = defaultDesign(obj, rowsName, groups, groupsGiven, keepGroups, classes)
            % The default design of every app window (defaultSplits):
            % venetian blinds, at most 5 splits (fewer for fewer samples, or
            % a smaller class); the replicate scans of one SampleID kept in
            % one split (Groups SampleID, or sampleIDs with a vector Y and
            % SampleIDs=); balanced by class with Classes.
            rows = obj.subset(obj.checkRows(rowsName));
            ids = [];
            idColumn = "SampleID";
            if obj.InputKind == "vector"
                idColumn = "sampleIDs";
            end
            if groupsGiven
                if keepGroups && groups ~= ""
                    ids = rows.Samples.(groups);
                end
            elseif ismember(idColumn, obj.Columns)
                ids = rows.Samples.(idColumn);
            end
            labels = [];
            if classes ~= ""
                labels = rows.Samples.(classes);
            end
            design = patworks.app.internal.defaultSplits(rows.N, SampleIDs=ids, Classes=labels);
            folds = design.NumFolds;
            if ~groupsGiven && design.Grouped
                groups = idColumn;
            end
        end

        function [groups, classes] = readInput(obj, data, options)
            % The data, its row subsets and the sources of groups, classes and time.
            [data, bundled] = patworks.app.internal.WindowInput.orBundled(data, "beer");
            if bundled
                obj.InputKind = "bundled";
                obj.VariableName = "data";
            end
            groups = "";
            classes = "";
            if isa(data, 'patworks.SpectralData') && isscalar(data)
                if obj.InputKind ~= "bundled"
                    obj.InputKind = "data";
                end
                if ~isempty(options.SampleIDs)
                    error('patworks:app:SampleIDs', ...
                        'A SpectralData carries its SampleIDs; pass SampleIDs only with a vector Y.');
                end
                if strlength(obj.VariableName) == 0 || ~isvarname(obj.VariableName)
                    obj.VariableName = "data";
                end
                obj.Original = data;
                obj.Record = options.Curation;
                curated = data;
                if ~isequal(options.Curation, patworks.Curation())
                    curated = options.Curation.apply(data);
                end
                samples = curated.Samples;
                % The rule every window shares: blank roles are all
                % calibration or an error, never silently dropped. With
                % Rows="all" every row is split whatever its role, so
                % some blank roles are no guess: they are shown as "No
                % role" and only the calibration rows are refused.
                splitAll = lower(string(options.Rows)) == "all";
                try
                    isCal = patworks.app.internal.calibrationRows(curated, ...
                        Required=~splitAll, ...
                        Purpose="the splits index those rows (or open with Rows=""all"")");
                catch problem
                    if ~(splitAll && problem.identifier == "patworks:app:MissingRole")
                        rethrow(problem);
                    end
                    obj.RolesIncomplete = true;
                    isCal = true(curated.NumSamples, 1);
                end
                obj.HasRoles = any(isCal) && any(~isCal);
                obj.Subsets.all = describeRows(curated);
                obj.Subsets.calibration = obj.Subsets.all;
                if obj.HasRoles
                    obj.Subsets.calibration = describeRows(curated.role("calibration"));
                end
                if curated.NumResponses > 0
                    obj.ResponseLabel = responseLabel(curated, 1);
                end
                names = string(samples.Properties.VariableNames);
                usable = arrayfun(@(name) isLabelColumn(samples.(name)), names);
                obj.Columns = names(usable);
                groups = obj.columnOption(options.Groups, "Groups");
                classes = obj.columnOption(options.Classes, "Classes");
                obj.TimeSource = obj.columnOption(options.Time, "Time");
            elseif (isnumeric(data) || islogical(data)) && isvector(data) && numel(data) >= 2
                if ~isreal(data)
                    error('patworks:app:Data', 'Y must be real.');
                end
                obj.InputKind = "vector";
                obj.Record = patworks.Curation();
                if strlength(obj.VariableName) == 0 || ~isvarname(obj.VariableName)
                    obj.VariableName = "y";
                end
                if ~isequal(options.Curation, patworks.Curation())
                    error('patworks:app:Curation', ...
                        'A Curation needs the SpectralData it was made on; pass that instead of Y.');
                end
                count = numel(data);
                samples = table(string((1:count).'), 'VariableNames', {'SampleID'});
                if ~isempty(options.SampleIDs)
                    ids = options.SampleIDs;
                    if ~isvector(ids) || numel(ids) ~= count
                        error('patworks:app:SampleIDs', 'SampleIDs must hold one ID per element of Y (%d).', count);
                    end
                    samples.SampleID = string(ids(:));
                    % The script's vector sampleIDs: offered as Groups, and
                    % the default groups when IDs repeat (replicate scans).
                    samples.sampleIDs = ids(:);
                end
                [samples, groups] = vectorColumn(samples, options.Groups, "groups", count);
                [samples, classes] = vectorColumn(samples, options.Classes, "classes", count);
                [samples, obj.TimeSource] = vectorColumn(samples, options.Time, "time", count);
                obj.Columns = string(samples.Properties.VariableNames);
                obj.Columns(obj.Columns == "SampleID" | obj.Columns == "time") = [];
                obj.ResponseLabel = obj.VariableName;
                obj.Subsets.all = struct('N', count, 'Y', double(data(:)), ...
                    'IDs', samples.SampleID, 'Cohort', repmat("Calibration", count, 1), ...
                    'Samples', samples);
                obj.Subsets.calibration = obj.Subsets.all;
            else
                error('patworks:app:Data', ...
                    'Open a patworks.SpectralData or a vector of responses Y (at least two).');
            end
        end

        function name = columnOption(obj, value, option)
            % A Samples column named by a SpectralData option ("" = none).
            if ~(isStringScalar(value) || (ischar(value) && (isrow(value) || isempty(value))))
                error("patworks:app:" + option, ...
                    '%s must name a Samples column of the data.', option);
            end
            name = string(value);
            if name ~= "" && ~ismember(name, string(obj.Subsets.all.Samples.Properties.VariableNames))
                error("patworks:app:" + option, ...
                    'The data has no Samples column %s.', name);
            end
        end

        function readSupplied(obj, splits, rows)
            % A supplied split struct: how its code is written, and its rows.
            if isempty(splits)
                return
            end
            rows = obj.checkRows(rows);
            count = obj.subset(rows).N;
            names = string(fieldnames(splits)).';
            allowed = ["TrainIndices", "TestIndices", "GapIndices", "Repeat", "Fold"];
            if ~all(ismember(["TrainIndices", "TestIndices"], names)) || ~all(ismember(names, allowed))
                error('patworks:app:Splits', ...
                    'Splits must have TrainIndices and TestIndices (and only GapIndices, Repeat or Fold besides).');
            end
            try
                [splits, coverage] = patworks.modelSelection.internal.validateSplits(splits, count);
            catch problem
                error('patworks:app:Splits', 'Splits do not fit the %d rows: %s', count, problem.message);
            end
            hasGap = isfield(splits, 'GapIndices');
            hasRepeat = isfield(splits, 'Repeat') || isfield(splits, 'Fold');
            if hasRepeat && ~all(isfield(splits, {'Repeat', 'Fold'}))
                error('patworks:app:Splits', 'Splits must have both Repeat and Fold, or neither.');
            end
            K = numel(splits);
            partition = ~hasGap && ~hasRepeat && all(coverage == 1) && ...
                all(arrayfun(@(s) numel(s.TrainIndices) + numel(s.TestIndices) == count, splits));
            info = struct('N', count, 'Kind', "general", 'FoldIDs', [], 'Roles', '', ...
                'Repeat', [], 'Fold', [], 'HasGap', hasGap);
            if partition
                folds = zeros(count, 1);
                for k = 1:K
                    folds(splits(k).TestIndices) = k;
                end
                info.FoldIDs = folds;
                info.Kind = "partition";
                if isequal(reshape(unique(folds, 'stable'), 1, []), 1:K)
                    info.Kind = "predefined";
                end
            else
                roles = repmat('0', K, count);
                for k = 1:K
                    roles(k, splits(k).TrainIndices) = '1';
                    roles(k, splits(k).TestIndices) = '2';
                    if hasGap
                        roles(k, splits(k).GapIndices) = '3';
                    end
                end
                info.Roles = roles;
                if hasRepeat
                    info.Repeat = cellfun(@double, {splits.Repeat});
                    info.Fold = cellfun(@double, {splits.Fold});
                end
            end
            obj.Supplied = info;
        end

        function splits = suppliedSplits(obj)
            % The supplied splits, made the way suppliedLines writes them.
            info = obj.Supplied;
            switch info.Kind
                case "predefined"
                    splits = patworks.modelSelection.makeSplits(info.N, Method="predefined", ...
                        FoldIDs=info.FoldIDs);
                case "partition"
                    foldIDs = info.FoldIDs;
                    splits = struct('TrainIndices', {}, 'TestIndices', {});
                    for k = 1:max(foldIDs)
                        splits(k).TrainIndices = find(foldIDs ~= k);
                        splits(k).TestIndices = find(foldIDs == k);
                    end
                otherwise
                    roles = string(cellstr(info.Roles));
                    splits = struct('TrainIndices', {}, 'TestIndices', {});
                    for k = 1:numel(roles)
                        r = char(roles(k));
                        splits(k).TrainIndices = find(r == '1').';
                        splits(k).TestIndices = find(r == '2').';
                        if info.HasGap
                            splits(k).GapIndices = find(r == '3').';
                        end
                        if ~isempty(info.Repeat)
                            splits(k).Repeat = info.Repeat(k);
                            splits(k).Fold = info.Fold(k);
                        end
                    end
            end
        end

        function lines = suppliedLines(obj, reference)
            % Script lines that make the supplied splits.
            info = obj.Supplied;
            switch info.Kind
                case "predefined"
                    % The script assigns foldIDs before it counts the rows of the data.
                    [reference, lines] = patworks.app.internal.scriptName(reference, strings(1, 0), "foldIDs");
                    lines = [lines, vectorLines("foldIDs", info.FoldIDs, "the fold of each row, as supplied"), ...
                        "splits = patworks.modelSelection.makeSplits(" + obj.countCode(reference) + ...
                        ", Method=""predefined"", FoldIDs=foldIDs);"];
                case "partition"
                    lines = [vectorLines("foldIDs", info.FoldIDs, "the fold of each row, as supplied"), ...
                        "splits = struct('TrainIndices', {}, 'TestIndices', {});", ...
                        "for k = 1:max(foldIDs)", ...
                        "    splits(k).TrainIndices = find(foldIDs ~= k);", ...
                        "    splits(k).TestIndices = find(foldIDs == k);", ...
                        "end"];
                otherwise
                    rows = "    """ + string(cellstr(info.Roles)) + """";
                    lines = ["% The supplied splits, one text row per split: 1 training, 2 test, 3 gap, 0 unused", ...
                        "roles = [ ...", reshape(rows, 1, []), "    ];"];
                    if ~isempty(info.Repeat)
                        lines = [lines, "repeat = [" + strjoin(string(info.Repeat), " ") + "];", ...
                            "fold = [" + strjoin(string(info.Fold), " ") + "];"];
                    end
                    lines = [lines, "splits = struct('TrainIndices', {}, 'TestIndices', {});", ...
                        "for k = 1:numel(roles)", ...
                        "    r = char(roles(k));", ...
                        "    splits(k).TrainIndices = find(r == '1').';", ...
                        "    splits(k).TestIndices = find(r == '2').';"];
                    if info.HasGap
                        lines(end+1) = "    splits(k).GapIndices = find(r == '3').';";
                    end
                    if ~isempty(info.Repeat)
                        lines = [lines, "    splits(k).Repeat = repeat(k);", "    splits(k).Fold = fold(k);"];
                    end
                    lines(end+1) = "end";
            end
        end

        function opts = splitArguments(obj, state)
            % The makeSplits options of STATE: Name, Value (for the call)
            % and Code (as the script writes it), in one list.
            method = state.Method;
            settings = state.Settings;
            opts = struct('Name', {}, 'Value', {}, 'Code', {});
            opts(end+1) = argument("Method", char(method), """" + method + """");
            if ismember(method, ["kfold", "random", "group", "stratified", "venetian", ...
                    "contiguous", "time", "group-time"])
                opts(end+1) = numeric("NumFolds", settings.NumFolds);
            end
            if method == "venetian" && settings.BlockSize ~= 1
                opts(end+1) = numeric("BlockSize", settings.BlockSize);
            end
            shuffled = ismember(method, ["kfold", "random", "group", "stratified", "holdout"]);
            if shuffled && settings.NumRepeats ~= 1
                opts(end+1) = numeric("NumRepeats", settings.NumRepeats);
            end
            if method == "holdout"
                opts(end+1) = numeric("TestFraction", settings.TestFraction);
            end
            if shuffled
                opts(end+1) = numeric("Seed", settings.Seed);
            end
            if ismember(method, ["time", "group-time"])
                for name = ["InitialTrainSize", "TestSize", "Gap"]
                    if settings.(name) ~= 0
                        opts(end+1) = numeric(name, settings.(name)); %#ok<AGROW>
                    end
                end
            end
            rows = obj.subset(state.Rows);
            needsGroups = ismember(method, ["group", "group-time"]);
            if needsGroups && state.Groups == ""
                error('patworks:app:NeedsGroups', ...
                    'Method %s needs groups: choose a column under Groups first.', method);
            end
            if state.Groups ~= "" && (needsGroups || (state.KeepGroups && method ~= "time"))
                opts(end+1) = argument("Groups", rows.Samples.(state.Groups), ...
                    obj.columnCode(state.Groups, state.Rows));
            end
            if method == "stratified" && state.Classes == ""
                error('patworks:app:NeedsClasses', ...
                    'Method stratified needs classes: choose a column under Classes first.');
            end
            if state.Classes ~= "" && obj.usesClasses(method)
                opts(end+1) = argument("Labels", rows.Samples.(state.Classes), ...
                    obj.columnCode(state.Classes, state.Rows));
            end
        end

        function scheme = schemeOf(obj, state)
            % The makeSplits options of STATE as a struct of values ([]
            % for supplied splits that makeSplits cannot make).
            if state.Method == "supplied"
                scheme = [];
                if obj.Supplied.Kind == "predefined"
                    scheme = struct('Method', "predefined", 'FoldIDs', obj.Supplied.FoldIDs);
                end
                return
            end
            opts = obj.splitArguments(state);
            scheme = struct();
            for k = 1:numel(opts)
                scheme.(char(opts(k).Name)) = opts(k).Value;
            end
            scheme.Method = string(scheme.Method);
        end

        function checks = check(obj, splits, rows, state)
            % What the integrity panel reports, from the splits alone.
            count = rows.N;
            K = numel(splits);
            testSizes = arrayfun(@(s) numel(s.TestIndices), splits(:));
            trainSizes = arrayfun(@(s) numel(s.TrainIndices), splits(:));
            gapSizes = zeros(K, 1);
            if isfield(splits, 'GapIndices')
                gapSizes = arrayfun(@(s) numel(s.GapIndices), splits(:));
            end
            tested = zeros(count, 1);
            for k = 1:K
                tested(splits(k).TestIndices) = tested(splits(k).TestIndices) + 1;
            end
            checks = struct('NumSplits', K, 'NumRows', count, 'TestSizes', testSizes, ...
                'TrainSizes', trainSizes, 'GapSizes', gapSizes, ...
                'UnusedSizes', count - testSizes - trainSizes - gapSizes, 'TimesTested', tested, 'GroupColumn', state.Groups, ...
                'LeakingGroups', strings(0, 1), 'GroupLeaksPerSplit', zeros(K, 1), ...
                'NumGroups', 0, 'LeakingSampleIDs', strings(0, 1), ...
                'SampleIDLeaksPerSplit', zeros(K, 1), 'Replicates', false, ...
                'LeakingRows', false(count, 1), 'InTimeOrder', true, ...
                'CohortNames', strings(1, 0), 'TestCohorts', zeros(K, 0));
            if state.Groups ~= ""
                [names, codes] = labelCodes(rows.Samples.(state.Groups));
                [checks.LeakingGroups, checks.GroupLeaksPerSplit, leaking] = leaks(splits, codes, names);
                checks.NumGroups = numel(names);
                checks.LeakingRows = checks.LeakingRows | leaking;
            end
            [names, codes] = labelCodes(rows.IDs);
            checks.Replicates = numel(names) < count;
            if checks.Replicates
                [checks.LeakingSampleIDs, checks.SampleIDLeaksPerSplit, leaking] = leaks(splits, codes, names);
                checks.LeakingRows = checks.LeakingRows | leaking;
            end
            if obj.TimeSource ~= "" && ismember(state.Method, ["time", "group-time"])
                checks.InTimeOrder = issorted(rows.Samples.(obj.TimeSource));
            end
            cohorts = unique(rows.Cohort, 'stable');
            if numel(cohorts) > 1
                counts = zeros(K, numel(cohorts));
                for k = 1:K
                    counts(k, :) = sum(rows.Cohort(splits(k).TestIndices) == cohorts.', 1);
                end
                checks.CohortNames = reshape(cohorts, 1, []);
                checks.TestCohorts = counts;
            end
        end

        function summary = summarize(obj, state, checks)
            % One column of the integrity table: a text per SummaryLabels row.
            summary = strings(numel(obj.SummaryLabels) - 1, 1);
            summary(1) = obj.schemeLabel(state);
            tested = checks.TimesTested;
            text = checks.NumSplits + " · ";
            if all(tested == 1)
                text = text + "every row tested once";
            elseif all(tested == tested(1)) && tested(1) > 0
                text = text + "every row tested " + tested(1) + "×";
            else
                text = text + nnz(tested == 0) + " of " + numel(tested) + " rows never tested";
            end
            summary(2) = text;
            sizes = checks.TestSizes;
            if numel(sizes) <= 10
                summary(3) = strjoin(string(sizes.'), " ");
            else
                summary(3) = rangeText(sizes) + " (mean " + numberText(mean(sizes)) + ")";
            end
            if checks.GroupColumn == ""
                summary(4) = "none chosen";
            elseif isempty(checks.LeakingGroups)
                summary(4) = checks.NumGroups + " groups · none split";
            else
                summary(4) = numel(checks.LeakingGroups) + " of " + checks.NumGroups + ...
                    " split across training and test";
            end
            if ~checks.Replicates
                summary(5) = "one scan per SampleID";
            elseif isempty(checks.LeakingSampleIDs)
                summary(5) = "replicates kept together";
            else
                summary(5) = numel(checks.LeakingSampleIDs) + " SampleIDs in training and test";
            end
            rows = obj.subset(state.Rows);
            if any(isfinite(rows.Y))
                splits = obj.splitsOf(state, checks);
                medians = nan(1, numel(splits));
                for k = 1:numel(splits)
                    values = rows.Y(splits(k).TestIndices);
                    values = values(isfinite(values));
                    if ~isempty(values)
                        medians(k) = median(values);
                    end
                end
                finite = rows.Y(isfinite(rows.Y));
                summary(6) = numberText(min(medians)) + "–" + numberText(max(medians)) + ...
                    " (all rows " + numberText(median(finite)) + ")";
            else
                summary(6) = "no y";
            end
            if ~isempty(checks.CohortNames)
                parts = strings(1, numel(checks.CohortNames));
                for c = 1:numel(checks.CohortNames)
                    values = checks.TestCohorts(:, c);
                    parts(c) = checks.CohortNames(c) + " " + rangeText(values);
                end
                summary(7) = strjoin(parts, " · ");
            else
                summary(7) = "one cohort";
            end
            summary = [summary(1:2); heldOutText(checks); summary(3:end)];
        end

        function splits = splitsOf(obj, state, checks)
            % The splits that CHECKS describe (the current ones, or recalled).
            splits = obj.Current.Splits;
            if ~isequal(checks, obj.Current.Checks)
                computed = obj.Cache(obj.cacheKey(state));
                splits = computed.Splits;
            end
        end

        function [text, problem] = verdict(obj)
            % The integrity line above the table: coral when something leaks.
            checks = obj.Current.Checks;
            state = obj.State;
            parts = strings(1, 0);
            if ~isempty(checks.LeakingGroups)
                part = "Leakage: " + numel(checks.LeakingGroups) + " of " + checks.NumGroups + " " + ...
                    state.Groups + " groups are in training and test of the same split (" + ...
                    listText(checks.LeakingGroups) + ").";
                if ~state.KeepGroups || state.Method == "time"
                    part = part + " Keep groups together, or use Method group.";
                end
                parts(end+1) = part;
            end
            if ~isempty(checks.LeakingSampleIDs)
                parts(end+1) = "Replicate scans of " + numel(checks.LeakingSampleIDs) + ...
                    " SampleIDs (" + listText(checks.LeakingSampleIDs) + ") are split across " + ...
                    "training and test, so cross-validation will look better than it is; " + ...
                    "group the folds by SampleID.";
            end
            if ~checks.InTimeOrder
                parts(end+1) = "The rows are not in time order (" + obj.TimeSource + ...
                    "): forward splits would train on later rows.";
            end
            problem = ~isempty(parts);
            if problem
                text = strjoin(parts, " ");
            elseif state.Groups ~= "" || checks.Replicates
                text = "No leakage found: no group and no replicate SampleID is in training and test of one split.";
            else
                text = "No groups to check: choose the batch or specimen column under Groups.";
            end
        end

        function text = schemeLabel(obj, state)
            method = state.Method;
            settings = state.Settings;
            switch method
                case "supplied"
                    text = "supplied";
                case "loo"
                    text = "leave one out";
                    if state.Groups ~= "" && state.KeepGroups
                        text = "leave one group out";
                    end
                case "holdout"
                    text = "holdout " + numberText(100 * settings.TestFraction) + "%";
                otherwise
                    text = replace(method, "kfold", "k-fold") + " · " + settings.NumFolds + " folds";
            end
            if ismember(method, ["kfold", "random", "group", "stratified", "holdout"])
                if settings.NumRepeats > 1
                    text = text + " × " + settings.NumRepeats;
                end
                text = text + " · seed " + settings.Seed;
            end
            if method == "venetian" && settings.BlockSize > 1
                text = text + " · blocks of " + settings.BlockSize;
            end
            if ismember(method, ["time", "group-time"]) && settings.Gap > 0
                text = text + " · gap " + settings.Gap;
            end
            if state.Groups ~= "" && (ismember(method, ["group", "group-time"]) || ...
                    (state.KeepGroups && ~ismember(method, ["time", "supplied"])))
                text = text + " · by " + state.Groups;
            end
            if state.Classes ~= "" && obj.usesClasses(method)
                text = text + " · " + state.Classes + " balanced";
            end
        end

        function order = rowOrder(obj, state)
            % Rows of the subset in the order of the map.
            rows = obj.subset(state.Rows);
            count = rows.N;
            switch state.Sort
                case "y"
                    [~, order] = sort(rows.Y);
                case "group"
                    [~, codes] = labelCodes(rows.Samples.(state.Groups));
                    [~, order] = sortrows([codes, (1:count).']);
                case "time"
                    [~, order] = sort(rows.Samples.(obj.TimeSource));
                case "fold"
                    first = inf(count, 1);
                    splits = obj.Current.Splits;
                    for k = numel(splits):-1:1
                        first(splits(k).TestIndices) = k;
                    end
                    [~, order] = sortrows([first, (1:count).']);
                otherwise
                    order = (1:count).';
            end
            order = order(:);
        end

        function value = checkSort(obj, by, state)
            % A valid sort order (with STATE: available for that state).
            value = lower(string(by));
            if ~ismember(value, obj.SortNames)
                error('patworks:app:SortBy', 'Sort the rows by %s.', strjoin(obj.SortNames, ", "));
            end
            if nargin < 3
                return
            end
            if value == "group" && state.Groups == ""
                error('patworks:app:SortBy', 'Choose Groups first to sort the rows by group.');
            end
            if value == "time" && obj.TimeSource == ""
                error('patworks:app:SortBy', 'Open the window with Time= to sort the rows by time.');
            end
            if value == "y" && ~any(isfinite(obj.subset(state.Rows).Y))
                error('patworks:app:SortBy', 'The data has no y to sort by.');
            end
        end

        function value = checkRows(obj, rows)
            value = lower(string(rows));
            if ~ismember(value, ["calibration", "all"])
                error('patworks:app:Rows', 'Split the "calibration" rows or "all" rows.');
            end
            if obj.RolesIncomplete
                % Some rows have no Role: only every row can be split.
                if value == "calibration"
                    error('patworks:app:MissingRole', ...
                        ['Some rows have no Role, so there are no calibration rows to split: ' ...
                        'give every row a Role, or keep Rows="all".']);
                end
                return
            end
            if ~obj.HasRoles
                value = "calibration";   % one set of rows: both are the same
            end
        end

        function checkMethod(obj, method)
            if ~ismember(method, [obj.MethodNames, "supplied"])
                error('patworks:app:Method', 'Choose a method: %s.', ...
                    strjoin([obj.MethodNames, "supplied"], ", "));
            end
            if method == "supplied" && isempty(obj.Supplied)
                error('patworks:app:NoSuppliedSplits', ...
                    'Open the window with Splits= to inspect supplied splits.');
            end
        end

        function column = checkColumn(obj, column, option)
            column = string(column);
            if column ~= "" && ~ismember(column, obj.Columns)
                error("patworks:app:" + option, '%s must be one of: %s.', option, ...
                    strjoin(["""""", obj.Columns], ", "));
            end
        end

        function tf = usesClasses(~, method)
            tf = ismember(method, ["stratified", "random", "holdout", "contiguous", "venetian"]);
        end

        function rows = subset(obj, which)
            rows = obj.Subsets.(char(which));
        end

        function key = cacheKey(~, state)
            key = jsonencode(rmfield(state, 'Sort'));
        end

        function [lines, reference] = sourceLines(obj, rows)
            % Lines that make the data the splits index, and its name.
            lines = strings(1, 0);
            reference = obj.VariableName;
            if obj.InputKind == "vector"
                return
            end
            if obj.InputKind == "bundled"
                lines(end+1) = patworks.app.internal.WindowInput.loadLine(reference, "beer");
            end
            if ~isequal(obj.Record, patworks.Curation())
                % The curation lines assign these before they last read the data.
                [reference, lines] = patworks.app.internal.scriptName(reference, lines, ...
                    ["excluded", "ids", "scan", "cut"]);
                lines = [lines, splitlines(obj.Record.generateCode(reference, obj.Original)).'];
                reference = reference + "Curated";
            end
            if obj.HasRoles && rows == "calibration"
                lines(end+1) = "cal = " + reference + ".role(""calibration"");";
                reference = "cal";
            end
        end

        function text = countCode(obj, reference)
            if obj.InputKind == "vector"
                text = "numel(" + reference + ")";
            else
                text = reference + ".NumSamples";
            end
        end

        function text = columnCode(obj, column, rows)
            % The script's expression for a column of groups or classes.
            if obj.InputKind == "vector"
                text = column;
                return
            end
            [~, reference] = obj.sourceLines(rows);
            if isvarname(column)
                text = reference + ".Samples." + column;
            else
                text = reference + ".Samples.(""" + column + """)";
            end
        end

        % ---- controls ------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            rowsHeight = 0;
            if obj.HasRoles
                rowsHeight = row;
            end
            summary = obj.dataSummary();
            side.RowHeight = {T.wrappedHeight(summary), rowsHeight, heading, row, 'fit', heading, row, row, row, ...
                heading, row, row, heading, '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;

            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'Summary');
            everything = obj.Subsets.all.N;
            calibration = obj.Subsets.calibration.N;
            obj.UI.Rows = labelled(side, "Rows", @(grid) uidropdown(grid, 'Tag', 'Rows', ...
                'Items', {sprintf('Calibration rows (%d)', calibration), sprintf('All rows (%d)', everything)}, ...
                'ItemsData', {'calibration', 'all'}, 'Value', 'calibration', ...
                'Tooltip', 'Split the calibration rows (the usual case) or every row, whatever its role', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setRows(source.Value))));
            obj.UI.Rows.Parent.Visible = matlab.lang.OnOffSwitchState(obj.HasRoles);

            T.heading(side, 'Scheme');
            items = obj.MethodLabels;
            data = obj.MethodNames;
            if ~isempty(obj.Supplied)
                items(end+1) = "Supplied splits";
                data(end+1) = "supplied";
            end
            obj.UI.Method = labelled(side, "Method", @(grid) uidropdown(grid, 'Tag', 'Method', ...
                'Items', cellstr(items), 'ItemsData', cellstr(data), 'Value', char(obj.State.Method), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setMethod(source.Value))));
            obj.Form = patworks.app.internal.SettingsForm(side, ...
                Callback=@(name, value) obj.guarded(@() obj.onOptionEdited(name, value)), ...
                EmptyText="");
            obj.own(obj.Form);

            T.heading(side, 'Groups and classes');
            choices = ["(none)", obj.Columns];
            obj.UI.Groups = labelled(side, "Groups", @(grid) uidropdown(grid, 'Tag', 'Groups', ...
                'Items', cellstr(choices), 'ItemsData', cellstr(choices), ...
                'Tooltip', 'Batches, or SampleID for replicate scans: checked for leakage', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setGroups(noneAsEmpty(source.Value)))));
            obj.UI.Keep = uicheckbox(side, 'Tag', 'KeepGroups', 'Text', 'Keep groups together', ...
                'Tooltip', 'Pass the groups to makeSplits, so that each group stays in one fold', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.keepGroupsTogether(source.Value)));
            obj.UI.Classes = labelled(side, "Classes", @(grid) uidropdown(grid, 'Tag', 'Classes', ...
                'Items', cellstr(choices), 'ItemsData', cellstr(choices), ...
                'Tooltip', 'Classes to balance over the folds (stratified, random, holdout, contiguous, venetian)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setClasses(noneAsEmpty(source.Value)))));

            T.heading(side, 'View');
            obj.UI.Sort = labelled(side, "Sort rows by", @(grid) uidropdown(grid, 'Tag', 'SortBy', ...
                'Items', cellstr(obj.SortLabels), 'ItemsData', cellstr(obj.SortNames), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.sortRows(source.Value))));
            buttons = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.Hold = uibutton(buttons, 'Text', 'Hold for compare', 'Tag', 'HoldCompare', ...
                'Tooltip', 'Keep this scheme''s summary beside the next one', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.holdForCompare()));
            obj.UI.Clear = uibutton(buttons, 'Text', 'Clear compare', 'Tag', 'ClearCompare', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.clearCompare()));

            T.heading(side, 'Code');
            obj.UI.Code = uitextarea(side, 'Tag', 'Code', 'Editable', 'off', ...
                'FontName', T.codeFont(), 'FontSize', T.CodeFontSize, 'WordWrap', 'off');

            obj.buildPlots();
            obj.buildIntegrity();
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            obj.Layout.Plots.RowHeight = {'1x', 'fit'};
            stack = obj.plotStack(3);
            stack.Parent.Layout.Row = 1;
            tab = patworks.plotting.internal.colorMap('tab10');
            colors = [0.91 0.92 0.93; tab(1, :); tab(2, :); tab(5, :)];

            map = nexttile(stack, [2 1]);
            prepareAxes(map, "MapAxes", "Splits");
            map.YDir = 'reverse';
            map.TickDir = 'out';   % no tick over the share strip
            map.XAxis.TickLength = [0 0];   % none through the info line above (the box mirrors them)
            map.Layer = 'top';
            map.XGrid = 'off';
            map.YGrid = 'off';
            colormap(map, colors);
            g = struct();
            g.Map = map;
            g.Colors = colors;
            g.Image = image(map, 'CData', zeros(1, 1, 'uint8'), 'CDataMapping', 'direct', ...
                'XData', [1 1], 'YData', [1 1], 'Tag', 'SplitMap', ...
                'ButtonDownFcn', @(~, event) obj.guarded(@() obj.onPress("map", event)));
            quiet = {'HitTest', 'off', 'PickableParts', 'none', 'HandleVisibility', 'off'};
            g.GroupLines = line(map, NaN, NaN, 'Color', [1 1 1], 'LineWidth', 1.5, ...
                'Tag', 'GroupSeparators', quiet{:});
            g.RepeatLines = line(map, NaN, NaN, 'Color', [1 1 1], 'LineWidth', 2.5, ...
                'Tag', 'RepeatSeparators', quiet{:});
            g.LeakStrip = line(map, NaN, NaN, 'Color', T.Error, 'LineWidth', 5, ...
                'Tag', 'LeakStrip', quiet{:});
            % The share strip above the map: one stacked bar per split
            % (unused, training, test, gap), and its percentage.
            g.Shares = gobjects(1, 4);
            for k = 1:4
                g.Shares(k) = patch(map, 'Faces', [], 'Vertices', zeros(0, 2), 'FaceColor', colors(k, :), ...
                    'EdgeColor', 'none', 'Tag', "Share" + k, 'HandleVisibility', 'off', ...
                    'ButtonDownFcn', @(~, event) obj.guarded(@() obj.onPress("share", event)));
            end
            g.ShareLabels = gobjects(1, 0);
            names = ["Unused", "Training", "Test", "Gap"];
            g.Keys = gobjects(1, 4);
            for k = 1:4
                g.Keys(k) = line(map, NaN, NaN, 'LineStyle', 'none', 'Marker', 's', ...
                    'MarkerSize', 9, 'MarkerFaceColor', colors(k, :), ...
                    'MarkerEdgeColor', [0.35 0.37 0.38], 'DisplayName', names(k), quiet{1:4});
            end
            g.LeakKey = line(map, NaN, NaN, 'Color', T.Error, 'LineWidth', 5, ...
                'DisplayName', 'Leaking rows', quiet{1:4});
            g.MapLegend = legend(map, g.Keys(2:3), 'Location', 'northoutside', ...
                'Orientation', 'horizontal', 'AutoUpdate', 'off', 'Box', 'off', ...
                'FontName', S.FontName);
            T.styleLegend(g.MapLegend, S.LegendFontSize);

            spread = nexttile(stack);
            prepareAxes(spread, "SpreadAxes", "y in each test set");
            g.Spread = spread;
            g.Band = patch(spread, NaN(1, 4), NaN(1, 4), T.DensityLight, 'EdgeColor', 'none', ...
                'DisplayName', 'All rows (range)', 'Tag', 'AllRowsBand', quiet{1:4});
            g.Median = line(spread, NaN, NaN, 'LineStyle', '--', 'Color', S.ReferenceColor, ...
                'LineWidth', 1, 'DisplayName', 'All rows (median)', 'Tag', 'AllRowsMedian', quiet{1:4});
            g.Ranges = line(spread, NaN, NaN, 'Color', [0.45 0.47 0.5], 'LineWidth', 1, ...
                'DisplayName', 'Test range', 'Tag', 'TestRanges', quiet{1:4});
            % Under the test rows: over them it hid the rows near the median
            % (with many rows per split it comes on top: drawSpread).
            g.Medians = line(spread, NaN, NaN, 'Color', T.Text, 'LineWidth', 2.5, ...
                'DisplayName', 'Test median', 'Tag', 'TestMedians', quiet{1:4});
            g.Dots = line(spread, NaN, NaN, 'LineStyle', 'none', 'Marker', 's', 'MarkerSize', 4, ...
                'MarkerFaceColor', tab(2, :), 'MarkerEdgeColor', 'none', ...
                'DisplayName', 'Test rows', 'Tag', 'TestValues', quiet{1:4});
            g.Prompt = text(spread, 0.5, 0.5, 'No y: the spread of y per test set needs a response.', ...
                'Units', 'normalized', 'HorizontalAlignment', 'center', 'FontName', T.FontName, ...
                'FontSize', T.points(T.FontSize), 'Color', T.MutedText, 'Visible', 'off', quiet{:});
            g.SpreadLegend = legend(spread, [g.Band, g.Median, g.Dots, g.Ranges, g.Medians], ...
                'Location', 'northoutside', 'Orientation', 'horizontal', 'AutoUpdate', 'off', ...
                'Box', 'off', 'FontName', S.FontName);
            T.styleLegend(g.SpreadLegend, S.LegendFontSize);
            ylabel(spread, obj.ResponseLabel);
            g.MediansOnTop = false;
            g.Drawn = struct('Order', [], 'Key', "");
            obj.Graphics = g;
        end

        function buildIntegrity(obj)
            % The integrity panel under the plots: a verdict line and a
            % table of this scheme (and the held one).
            T = patworks.app.internal.AppTheme;
            count = numel(obj.SummaryLabels);
            panel = uigridlayout(obj.Layout.Plots, [2 1], 'RowHeight', {'fit', 'fit'}, ...
                'Padding', [0 0 0 0], 'RowSpacing', T.Spacing / 2, 'BackgroundColor', T.Background, ...
                'Tag', 'Integrity');
            panel.Layout.Row = 2;
            obj.UI.Verdict = uilabel(panel, 'Text', '', 'Tag', 'Verdict', 'FontName', T.FontName, ...
                'FontWeight', 'bold', 'WordWrap', 'on', 'FontColor', T.Text);
            grid = uigridlayout(panel, [count + 1, 3], 'RowHeight', repmat({18}, 1, count + 1), ...
                'ColumnWidth', {150, '1x', '1x'}, 'Padding', [0 0 0 0], 'RowSpacing', 0, ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background, 'Tag', 'SummaryTable');
            obj.UI.Table = grid;
            obj.UI.Cells = gobjects(count + 1, 3);
            for r = 1:count + 1
                for c = 1:3
                    weight = 'normal';
                    color = T.Text;
                    if r == 1 || c == 1
                        weight = 'bold';
                        color = T.Heading;
                    end
                    obj.UI.Cells(r, c) = uilabel(grid, 'Text', '', 'FontName', T.FontName, ...
                        'FontSize', T.StatusFontSize, 'FontWeight', weight, 'FontColor', color, ...
                        'Tag', sprintf('Summary%d_%d', r, c));
                end
            end
            obj.UI.Cells(1, 2).Text = 'This scheme';
            for r = 1:count
                obj.UI.Cells(r + 1, 1).Text = obj.SummaryLabels(r);
            end
        end

        function syncControls(obj)
            state = obj.State;
            setValue(obj.UI.Rows, char(state.Rows));
            setValue(obj.UI.Method, char(state.Method));
            obj.Form.show(state.Method, methodSpecs(state.Method), state.Settings);
            setValue(obj.UI.Groups, char(emptyAsNone(state.Groups)));
            setValue(obj.UI.Classes, char(emptyAsNone(state.Classes)));
            forced = ismember(state.Method, ["group", "group-time"]);
            never = ismember(state.Method, ["time", "supplied"]);
            keep = (state.KeepGroups || forced) && ~never && state.Groups ~= "";
            setValue(obj.UI.Keep, keep);
            obj.UI.Keep.Enable = matlab.lang.OnOffSwitchState(state.Groups ~= "" && ~forced && ~never);
            obj.UI.Classes.Enable = matlab.lang.OnOffSwitchState(obj.usesClasses(state.Method));
            setValue(obj.UI.Sort, char(state.Sort));
            obj.UI.Clear.Enable = matlab.lang.OnOffSwitchState(~isempty(obj.Held));
            code = cellstr(splitlines(obj.generateCode()));
            if ~isequal(obj.UI.Code.Value, code)
                obj.UI.Code.Value = code;
            end
        end

        function drawMap(obj, order)
            % The sample-by-split image, its separators and the leak strip.
            g = obj.Graphics;
            state = obj.State;
            splits = obj.Current.Splits;
            checks = obj.Current.Checks;
            rows = obj.subset(state.Rows);
            count = rows.N;
            K = numel(splits);
            codes = zeros(count, K, 'uint8');
            for k = 1:K
                codes(splits(k).TrainIndices, k) = 1;
                codes(splits(k).TestIndices, k) = 2;
                if isfield(splits, 'GapIndices')
                    codes(splits(k).GapIndices, k) = 3;
                end
            end
            codes = codes(order, :);
            leaking = checks.LeakingRows(order);
            margin = 0;
            if any(leaking)
                margin = max(0.4, 0.03 * K);
            end
            limits = [0.5 - margin, K + 0.5];
            set(g.Image, 'CData', codes, 'XData', [1 K], 'YData', [1 count]);
            showLabels = K <= 25;
            band = obj.drawShares(checks, count, showLabels);
            g = obj.Graphics;   % drawShares may have added labels
            set(g.Map, 'XLim', limits, 'YLim', [0.5 - band, count + 0.5]);
            g.Spread.XLim = limits;
            [ticks, labels, xText] = splitTicks(splits, state.Method);
            set([g.Map, g.Spread], 'XTick', ticks, 'XTickLabel', labels, 'XTickLabelRotation', 0);
            xlabel(g.Spread, xText);

            % White lines between repeats and, sorted by group, between groups.
            [x, y] = deal(NaN);
            if isfield(splits, 'Repeat')
                perRepeat = nnz([splits.Repeat] == 1);
                edges = perRepeat + 0.5 : perRepeat : K;
                x = reshape([edges; edges; nan(size(edges))], 1, []);
                y = repmat([0.5 - band, count + 0.5, NaN], 1, numel(edges));
            end
            set(g.RepeatLines, 'XData', x, 'YData', y);
            [x, y] = deal(NaN);
            yText = "Sample (row order)";
            yTicks = 'auto';
            yLabels = 'auto';
            if state.Sort == "group"
                [names, groupCodes] = labelCodes(rows.Samples.(state.Groups));
                sorted = groupCodes(order);
                edges = (find(diff(sorted) ~= 0) + 0.5).';
                x = repmat([0.5, K + 0.5, NaN], 1, numel(edges));
                y = reshape([edges; edges; nan(size(edges))], 1, []);
                if numel(names) > obj.MaxGroupLines
                    % Groups a few pixels high: the lines would cover them.
                    [x, y] = deal(NaN);
                end
                yText = "Sample, grouped by " + state.Groups;
                if numel(names) <= obj.MaxGroupLines
                    yTicks = accumarray(sorted, (1:count).', [], @mean).';
                    yLabels = cellstr(names);
                end
            elseif state.Sort ~= "row"
                yText = "Sample, sorted by " + lower(obj.SortLabels(obj.SortNames == state.Sort));
            end
            set(g.GroupLines, 'XData', x, 'YData', y);
            g.Map.YTickMode = 'auto';
            g.Map.YTickLabelMode = 'auto';
            if ~ischar(yTicks)
                set(g.Map, 'YTick', yTicks, 'YTickLabel', yLabels);
            else
                % No tick in the share strip above the first row.
                ticks = g.Map.YTick;
                g.Map.YTick = ticks(ticks >= 1);
            end
            ylabel(g.Map, yText);

            % Coral beside the rows of groups and SampleIDs that leak.
            [x, y] = deal(NaN);
            if any(leaking)
                [starts, stops] = runs(leaking);
                middle = 0.5 - margin / 2;
                x = repmat([middle, middle, NaN], 1, numel(starts));
                y = reshape([starts - 0.5; stops + 0.5; nan(size(starts))], 1, []);
            end
            set(g.LeakStrip, 'XData', x, 'YData', y);
            present = [any(codes(:) == 0), true, true, any(codes(:) == 3)];
            keys = g.Keys(present);
            if any(leaking)
                g.LeakKey.DisplayName = "Leaking rows · " + nnz(leaking);
                keys = [keys, g.LeakKey];
            end
            if ~isequal(keys(:), g.MapLegend.PlotChildren(:))
                g.MapLegend.PlotChildren = keys;
            end
            g.Map.Title.String = "Splits · " + obj.schemeLabel(state);
            info = obj.subtitle(state, checks);
            if count > 200
                % The map is about 240 px high in a 1024 px window: which
                % rows it draws depends on its height.
                info = info + " · more rows than pixels: zoom in for single rows";
            end
            g.Map.Subtitle.String = info;
            obj.Graphics = g;
        end

        function drawSpread(obj)
            % Test-set y of every split against the range of all rows.
            g = obj.Graphics;
            rows = obj.subset(obj.State.Rows);
            splits = obj.Current.Splits;
            K = numel(splits);
            y = rows.Y;
            hasY = any(isfinite(y));
            g.Prompt.Visible = matlab.lang.OnOffSwitchState(~hasY);
            g.SpreadLegend.Visible = matlab.lang.OnOffSwitchState(hasY);
            if ~hasY
                set([g.Dots, g.Ranges, g.Medians, g.Median], 'XData', NaN, 'YData', NaN);
                set(g.Band, 'XData', NaN(1, 4), 'YData', NaN(1, 4));
                return
            end
            finite = y(isfinite(y));
            low = min(finite);
            high = max(finite);
            limits = g.Spread.XLim;
            set(g.Band, 'XData', limits([1 2 2 1]), 'YData', [low low high high]);
            set(g.Median, 'XData', limits, 'YData', median(finite) * [1 1]);
            dotsX = cell(1, K);
            dotsY = cell(1, K);
            ranges = nan(3, 3 * K);
            medians = nan(3, 3 * K);
            for k = 1:K
                test = splits(k).TestIndices;
                values = y(test);
                keep = isfinite(values);
                values = values(keep);
                test = test(keep);
                % A fixed offset per row, so the points of one split spread
                % sideways the same way every time.
                dotsX{k} = k + 0.07 * (mod(test(:), 7) - 3);
                dotsY{k} = values(:);
                if ~isempty(values)
                    ranges(:, k) = [min(values); max(values); NaN];
                    medians(:, k) = [k - 0.4; k + 0.4; NaN];
                    ranges(:, K + k) = [k; k; NaN];
                    medians(:, K + k) = median(values) * [1; 1; NaN];
                end
            end
            set(g.Dots, 'XData', vertcat(dotsX{:}), 'YData', vertcat(dotsY{:}));
            set(g.Ranges, 'XData', reshape(ranges(:, K + (1:K)), 1, []), ...
                'YData', reshape(ranges(:, 1:K), 1, []));
            set(g.Medians, 'XData', reshape(medians(:, 1:K), 1, []), ...
                'YData', reshape(medians(:, K + (1:K)), 1, []));
            % Few rows: the median under them. So many that they hide it: over them.
            onTop = sum(cellfun(@numel, dotsY)) > 25 * K;
            if onTop ~= g.MediansOnTop
                front = [g.Dots, g.Medians];
                uistack(front(1 + onTop), 'top');
                obj.Graphics.MediansOnTop = onTop;
            end
            pad = 0.05 * max(high - low, 1e-6 * max(1, abs(high)));
            g.Spread.YLim = [low - pad, high + pad];
        end

        function drawChecks(obj)
            % The verdict line and the summary table (with the held scheme).
            T = patworks.app.internal.AppTheme;
            [text, problem] = obj.verdict();
            color = T.Text;
            if problem
                color = T.Error;
            elseif obj.State.Groups == "" && ~obj.Current.Checks.Replicates
                color = T.MutedText;
            end
            set(obj.UI.Verdict, 'Text', text, 'FontColor', color, 'Tooltip', text);
            summary = obj.summarize(obj.State, obj.Current.Checks);
            count = numel(summary);
            held = ~isempty(obj.Held);
            for r = 1:count
                obj.UI.Cells(r + 1, 2).Text = summary(r);
                obj.UI.Cells(r + 1, 2).Tooltip = summary(r);
                if held
                    obj.UI.Cells(r + 1, 3).Text = obj.Held.Summary(r);
                    obj.UI.Cells(r + 1, 3).Tooltip = obj.Held.Summary(r);
                else
                    obj.UI.Cells(r + 1, 3).Text = '';
                end
            end
            groupsLabel = "Groups";
            if obj.State.Groups ~= ""
                groupsLabel = "Groups (" + obj.State.Groups + ")";
            end
            obj.UI.Cells(6, 1).Text = groupsLabel;
            leak = [~isempty(obj.Current.Checks.LeakingGroups), ~isempty(obj.Current.Checks.LeakingSampleIDs)];
            obj.UI.Cells(6, 2).FontColor = T.Text + (T.Error - T.Text) * leak(1);
            obj.UI.Cells(7, 2).FontColor = T.Text + (T.Error - T.Text) * leak(2);
            if held
                obj.UI.Cells(1, 3).Text = "Held · " + obj.Held.Label;
            else
                obj.UI.Cells(1, 3).Text = "Hold for compare: keep this beside the next";
            end
            if held
                obj.UI.Cells(1, 3).FontWeight = 'bold';
            else
                obj.UI.Cells(1, 3).FontWeight = 'normal';
            end
            heights = repmat({18}, 1, count + 1);
            if isempty(obj.Current.Checks.CohortNames) && (~held || obj.Held.Summary(end) == "one cohort")
                heights{end} = 0;
            end
            if ~isequal(obj.UI.Table.RowHeight, heights)
                obj.UI.Table.RowHeight = heights;
            end
        end

        function text = subtitle(obj, state, checks)
            rows = obj.subset(state.Rows);
            text = rows.N + " rows";
            if obj.RolesIncomplete
                text = rows.N + " rows (every row; some have no Role)";
            elseif obj.HasRoles
                if state.Rows == "calibration"
                    text = rows.N + " calibration rows";
                else
                    text = rows.N + " rows (every role)";
                end
            end
            if ~isequal(obj.Record, patworks.Curation())
                excluded = height(obj.Record.ExcludedSamples);
                text = text + " · " + excluded + " excluded scans in no split";
            end
            text = text + " · " + checks.NumSplits + " splits";
        end

        function text = dataSummary(obj)
            rows = obj.Subsets.all;
            if obj.InputKind == "vector"
                text = obj.VariableName + " · " + rows.N + " values";
                return
            end
            name = obj.Original.Name;
            if strlength(name) == 0
                name = obj.VariableName;
            end
            text = name + " · " + rows.N + " rows";
            if obj.HasRoles
                text = text + " (" + obj.Subsets.calibration.N + " calibration)";
            end
            if any(isfinite(rows.Y))
                text = text + newline + "y: " + obj.ResponseLabel;
            end
        end

        function onOptionEdited(obj, name, value)
            % A rejected value: the message under the settings and in the status line.
            obj.Form.clearError();
            try
                obj.setOption(name, value);
            catch problem
                obj.Form.showError(string(problem.message), name, value);
                rethrow(problem);
            end
        end

        function band = drawShares(obj, checks, count, showLabels)
            % Stacked bars of each split's shares above the map, in the
            % map's colours, with the test share written above them (up to
            % 25 splits). BAND is the height (in rows) they take.
            T = patworks.app.internal.AppTheme;
            g = obj.Graphics;
            K = checks.NumSplits;
            unit = max(count, 8) / 100;
            barHeight = 9 * unit;
            textHeight = 7 * unit * showLabels;
            band = barHeight + textHeight + unit;
            bottom = 0.5 - unit;
            top = bottom - barHeight;
            % Shares from the bottom up: test, training, gap, unused.
            sizes = [checks.TestSizes, checks.TrainSizes, checks.GapSizes, checks.UnusedSizes] / count;
            edges = bottom - barHeight * [zeros(K, 1), cumsum(sizes, 2)];
            x0 = (1:K).' - 0.42;
            x1 = (1:K).' + 0.42;
            order = [3 2 4 1];   % colour (patch) of each stacked part
            for part = 1:4
                low = edges(:, part);
                high = edges(:, part + 1);
                keep = high < low;
                vertices = [x0(keep), low(keep); x1(keep), low(keep); x1(keep), high(keep); x0(keep), high(keep)];
                m = nnz(keep);
                faces = (1:m).' + [0, m, 2 * m, 3 * m];
                set(g.Shares(order(part)), 'Vertices', vertices, 'Faces', faces);
            end
            % One label per split, reused between draws.
            need = K * showLabels;
            for k = numel(g.ShareLabels) + 1:need
                g.ShareLabels(k) = text(g.Map, k, 0, '', 'HorizontalAlignment', 'center', ...
                    'VerticalAlignment', 'middle', 'FontName', T.FontName, 'FontSize', T.points(9), ...
                    'Color', T.Text, 'Clipping', 'on', 'HitTest', 'off', 'PickableParts', 'none', ...
                    'HandleVisibility', 'off', 'Tag', 'ShareLabel');
            end
            spaced = K <= 12;
            for k = 1:numel(g.ShareLabels)
                if k <= need
                    share = percentText(100 * checks.TestSizes(k) / count, spaced);
                    set(g.ShareLabels(k), 'Position', [k, top - textHeight / 2, 0], 'String', share, ...
                        'Visible', 'on');
                else
                    g.ShareLabels(k).Visible = 'off';
                end
            end
            obj.Graphics = g;
        end

        function onPress(obj, kind, event)
            % A press on the map or the held-out strip acts on release, and
            % only when the pointer moved at most 3 pixels: a drag pans
            % (MATLAB's own) and never rewrites the status bar.
            fig = obj.Figure;
            if isempty(fig) || ~isvalid(fig) || string(fig.SelectionType) == "open"
                return
            end
            saved = fig.WindowButtonUpFcn;
            if obj.Press.Kind ~= ""
                saved = obj.Press.UpFcn;   % a release that never arrived keeps what it saved
            end
            obj.Press = struct('Kind', kind, 'Point', event.IntersectionPoint, ...
                'Pixel', double(fig.CurrentPoint), 'UpFcn', {saved});
            fig.WindowButtonUpFcn = @(~, ~) obj.guarded(@() obj.onRelease());
        end

        function onRelease(obj)
            % End of a press: restore the figure's callback, then act on a click.
            press = obj.Press;
            obj.Press = struct('Kind', "", 'Point', [], 'Pixel', [], 'UpFcn', []);
            fig = obj.Figure;
            if isempty(fig) || ~isvalid(fig)
                return
            end
            fig.WindowButtonUpFcn = press.UpFcn;
            if press.Kind == ""
                return
            end
            pixel = double(fig.CurrentPoint);
            if numel(pixel) >= 2 && numel(press.Pixel) >= 2 && norm(pixel(1:2) - press.Pixel(1:2)) > 3
                return   % a drag: it panned
            end
            event = struct('IntersectionPoint', press.Point);
            if press.Kind == "map"
                obj.onMapClick(event);
            else
                obj.onShareClick(event);
            end
        end

        function onShareClick(obj, event)
            % Name the shares of the split whose bar was clicked.
            checks = obj.Current.Checks;
            split = round(event.IntersectionPoint(1));
            if split < 1 || split > checks.NumSplits
                return
            end
            obj.setStatus(shareText(checks, split));
        end

        function onMapClick(obj, event)
            % Name the sample under the pointer and its role in that split.
            point = event.IntersectionPoint;
            splits = obj.Current.Splits;
            order = obj.rowOrder(obj.State);
            split = round(point(1));
            position = round(point(2));
            if split < 1 || split > numel(splits) || position < 1 || position > numel(order)
                return
            end
            row = order(position);
            rows = obj.subset(obj.State.Rows);
            role = "unused";
            if ismember(row, splits(split).TrainIndices)
                role = "training";
            elseif ismember(row, splits(split).TestIndices)
                role = "test";
            elseif isfield(splits, 'GapIndices') && ismember(row, splits(split).GapIndices)
                role = "gap";
            end
            text = rows.IDs(row) + " · row " + row;
            if isfinite(rows.Y(row))
                text = text + " · " + obj.ResponseLabel + " = " + numberText(rows.Y(row));
            end
            if obj.State.Groups ~= ""
                text = text + " · " + obj.State.Groups + " " + ...
                    string(rows.Samples.(obj.State.Groups)(row));
            end
            text = text + " · split " + split + ": " + role;
            obj.setStatus(text);
        end
    end
end

% ---- data ---------------------------------------------------------------

function rows = describeRows(data)
    % N, first response, IDs, cohorts and sample table of a SpectralData.
    count = data.NumSamples;
    y = nan(count, 1);
    if data.NumResponses > 0
        y = double(data.Y(:, 1));
    end
    samples = data.Samples;
    cohort = repmat("Calibration", count, 1);
    if ismember('Role', samples.Properties.VariableNames)
        roles = string(samples.Role);
        blank = ismissing(roles) | strlength(roles) == 0;
        if all(blank)
            roles(:) = "calibration";   % no roles given: every row is calibration
        else
            roles(blank) = "no role";   % only with Rows="all": named, never guessed
        end
        cohort = upper(extractBefore(roles, 2)) + extractAfter(roles, 1);
    end
    rows = struct('N', count, 'Y', y, 'IDs', string(data.SampleID), 'Cohort', cohort, ...
        'Samples', samples);
end

function tf = isLabelColumn(values)
    % A column makeSplits can take as Groups or Labels.
    tf = isvector(values) && (isnumeric(values) || islogical(values) || isstring(values) || ...
        iscellstr(values) || iscategorical(values));
end

function [samples, name] = vectorColumn(samples, values, name, count)
    % A vector option given with Y: a column of the sample table.
    if (isStringScalar(values) || ischar(values)) && strlength(string(values)) == 0
        name = "";
        return
    end
    if ~isLabelColumn(values) && ~isdatetime(values) || ~isvector(values) || numel(values) ~= count
        error("patworks:app:" + upper(extractBefore(name, 2)) + extractAfter(name, 1), ...
            'With a vector Y, %s must hold one value per element of Y (%d).', name, count);
    end
    samples.(name) = values(:);
end

function [names, codes] = labelCodes(values)
    % Distinct labels (sorted) and the code of each row.
    if isnumeric(values) || islogical(values) || isdatetime(values)
        [unique_, ~, codes] = unique(values(:));
        names = string(unique_);
    else
        text = string(values(:));
        text(ismissing(text)) = "<missing>";
        [names, ~, codes] = unique(text);
    end
    codes = codes(:);
end

function [names, perSplit, rows] = leaks(splits, codes, labels)
    % Labels with rows in training and test of one split, how many per
    % split, and the rows of those labels.
    count = numel(labels);
    perSplit = zeros(numel(splits), 1);
    any_ = false(count, 1);
    for k = 1:numel(splits)
        train = false(count, 1);
        test = false(count, 1);
        train(codes(splits(k).TrainIndices)) = true;
        test(codes(splits(k).TestIndices)) = true;
        both = train & test;
        perSplit(k) = nnz(both);
        any_ = any_ | both;
    end
    names = labels(any_);
    names = names(:);
    rows = any_(codes);
end

% ---- settings -------------------------------------------------------------

function specs = methodSpecs(method)
    % The settings form of a method: only the options it uses.
    folds = spec("NumFolds", "integer", [2 1000], 1);
    repeats = spec("NumRepeats", "integer", [1 100], 1);
    seed = spec("Seed", "integer", [0 4294967295], 1);
    switch method
        case {"kfold", "random", "group", "stratified"}
            specs = [folds, repeats, seed];
        case "venetian"
            specs = [folds, spec("BlockSize", "integer", [1 1000], 1)];
        case "contiguous"
            specs = folds;
        case "holdout"
            specs = [spec("TestFraction", "number", [0.01 0.99], 0.05), repeats, seed];
        case {"time", "group-time"}
            specs = [folds, spec("InitialTrainSize", "integer", [0 1e6], 1), ...
                spec("TestSize", "integer", [0 1e6], 1), spec("Gap", "integer", [0 1e6], 1)];
        otherwise
            specs = [];
    end
end

function value = spec(name, kind, limits, step)
    value = struct('Name', name, 'Kind', kind, 'Limits', limits, 'Step', step, ...
        'Choices', strings(1, 0));
end

function value = argument(name, value, code)
    value = struct('Name', string(name), 'Value', {value}, 'Code', string(code));
end

function value = numeric(name, number)
    value = argument(name, number, numberLiteral(number));
end

function value = orZero(value)
    if isempty(value)
        value = 0;
    end
    value = double(value);
end

% ---- text -----------------------------------------------------------------

function lines = callLines(head, texts)
    % head + the arguments, wrapped after about 90 characters.
    lines = strings(1, 0);
    current = head;
    for k = 1:numel(texts)
        piece = texts(k);
        if k < numel(texts)
            piece = piece + ", ";
        else
            piece = piece + ");";
        end
        if strlength(current) + strlength(piece) > 92 && strlength(strtrim(current)) > 0 && ...
                ~endsWith(current, "(")
            lines(end+1) = strip(current, 'right') + " ..."; %#ok<AGROW>
            current = "    ";
        end
        current = current + piece;
    end
    lines(end+1) = current;
end

function lines = vectorLines(name, values, comment)
    % name = [...].'; with at most 25 numbers per line.
    text = string(values(:).');
    chunks = strings(1, 0);
    for first = 1:25:numel(text)
        chunks(end+1) = strjoin(text(first:min(first + 24, numel(text))), " "); %#ok<AGROW>
    end
    if isscalar(chunks)
        lines = name + " = [" + chunks + "].';   % " + comment;
        return
    end
    lines = [name + " = [ ...   % " + comment, "    " + chunks(1:end-1) + " ...", ...
        "    " + chunks(end) + "].';"];
end

function text = numberLiteral(value)
    % The shortest decimal text that reads back as VALUE.
    if value == fix(value) && abs(value) < 1e15
        text = string(sprintf('%d', value));
        return
    end
    for digits = 1:17
        text = string(sprintf('%.*g', digits, value));
        if str2double(text) == value
            return
        end
    end
end

function text = percentText(value, spaced)
    % 25 %, 2.5 %, 33.3 % (no space when SPACED is false).
    text = string(sprintf('%.3g', value));
    if nargin < 2 || spaced
        text = text + " %";
    else
        text = text + "%";
    end
end

function text = shareText(checks, k)
    % "Split 3: 10 test (25 %), 30 training (75 %)", and unused and gap rows.
    count = checks.NumRows;
    parts = [checks.TestSizes(k) + " test", checks.TrainSizes(k) + " training", ...
        checks.UnusedSizes(k) + " unused", checks.GapSizes(k) + " gap"];
    sizes = [checks.TestSizes(k), checks.TrainSizes(k), checks.UnusedSizes(k), checks.GapSizes(k)];
    keep = sizes > 0 | (1:4) <= 2;
    shares = strings(1, 4);
    for part = 1:4
        shares(part) = percentText(100 * sizes(part) / count);
    end
    parts = parts(keep) + " (" + shares(keep) + ")";
    text = "Split " + k + ": " + strjoin(parts, ", ");
end

function text = heldOutText(checks)
    % "25 % (10 of 40 rows) · training 75 %". Ranges when the splits differ:
    % the training share is then given only when it is not all the rest.
    count = checks.NumRows;
    test = checks.TestSizes;
    train = checks.TrainSizes;
    if min(test) == max(test)
        if test(1) == 1
            text = "1 row (" + percentText(100 / count) + ")";
        else
            text = percentText(100 * test(1) / count) + " (" + test(1) + " of " + count + " rows)";
        end
    else
        text = percentRange(test, count) + " (" + min(test) + "–" + max(test) + " of " + count + " rows)";
    end
    if min(test) == max(test) || any(checks.UnusedSizes > 0) || any(checks.GapSizes > 0)
        text = text + " · training " + percentRange(train, count);
    end
    never = nnz(checks.TimesTested == 0);
    if never > 0
        text = text + " · " + never + " never tested";
    end
end

function text = percentRange(sizes, count)
    if min(sizes) == max(sizes)
        text = percentText(100 * sizes(1) / count);
    else
        text = string(sprintf('%.3g', 100 * min(sizes) / count)) + "–" + ...
            percentText(100 * max(sizes) / count);
    end
end

function text = numberText(value)
    text = string(sprintf('%.3g', value));
end

function text = rangeText(values)
    if min(values) == max(values)
        text = string(min(values));
    else
        text = min(values) + "–" + max(values);
    end
end

function text = listText(names)
    % The first five names, and how many more.
    names = reshape(string(names), 1, []);
    text = strjoin(names(1:min(5, end)), ", ");
    if numel(names) > 5
        text = text + ", … " + (numel(names) - 5) + " more";
    end
end

function [ticks, labels, name] = splitTicks(splits, method)
    % Ticks of the split axis: every split up to 20, else about ten.
    K = numel(splits);
    ticks = 1:K;
    if K > 20
        ticks = unique(round(linspace(1, K, 10)));
    end
    if isfield(splits, 'Repeat')
        labels = string([splits(ticks).Repeat]) + "·" + string([splits(ticks).Fold]);
        name = "Repeat · fold";
    else
        labels = string(ticks);
        name = "Fold";
        if method == "holdout"
            name = "Repeat";
        elseif method == "loo"
            name = "Split (one left out)";
        elseif ismember(method, ["time", "group-time"])
            name = "Fold (training before test)";
        elseif method == "supplied"
            name = "Split";
        end
    end
    labels = cellstr(labels);
end

function [starts, stops] = runs(mask)
    % First and last positions of each run of true in MASK (rows).
    mask = reshape(mask, 1, []);
    edges = diff([false, mask, false]);
    starts = find(edges == 1);
    stops = find(edges == -1) - 1;
end

% ---- controls -------------------------------------------------------------

function control = labelled(parent, label, make)
    % A row of the sidebar: a label and the control MAKE(GRID) beside it.
    T = patworks.app.internal.AppTheme;
    grid = uigridlayout(parent, [1 2], 'ColumnWidth', {96, '1x'}, 'Padding', [0 0 0 0], ...
        'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
    uilabel(grid, 'Text', label, 'FontName', T.FontName, 'FontColor', T.Text);
    control = make(grid);
end

function prepareAxes(ax, tag, titleText)
    T = patworks.app.internal.AppTheme;
    hold(ax, 'on');
    T.styleAxes(ax, "image");
    ax.Tag = tag;
    patworks.app.internal.nativeNavigation(ax);   % MATLAB's toolbar and default zoom and pan
    ax.TitleHorizontalAlignment = 'left';
    set(ax.Title, 'String', titleText, 'FontSize', T.points(T.FontSize), 'FontWeight', 'bold', 'Color', T.Text);
    set(ax.Subtitle, 'String', '', 'FontSize', T.points(T.HeaderFontSize - 1), 'FontWeight', 'normal', ...
        'Color', T.MutedText);
end

function setValue(control, value)
    if ~isequal(control.Value, value)
        control.Value = value;
    end
end

function value = noneAsEmpty(value)
    value = string(value);
    if value == "(none)"
        value = "";
    end
end

function value = emptyAsNone(value)
    if value == ""
        value = "(none)";
    end
end
