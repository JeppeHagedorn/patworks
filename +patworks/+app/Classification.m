classdef Classification < patworks.app.internal.AppWindow
    %Classification - Choose a classifier and its tuning value by cross-validation
    %   APP = patworks.app.Classification(D) opens a window on a
    %   patworks.SpectralData D with a class column (D.classLabels(): a
    %   Samples.Class column, or ClassColumn). Choose a classifier (PLS-DA,
    %   SIMCA, SVM-DA, k-NN, ...) and its settings, press Run
    %   cross-validation to get the cross-validated error (1 - balanced
    %   accuracy, or 1 - accuracy) for every value of its main tuning
    %   parameter, and pick the value. The window shows the CV curve, the
    %   confusion matrix with the per-class figures of merit
    %   (patworks.metrics.classificationReport) and a plot for the kind of
    %   model: the Coomans plot of two classes for SIMCA, the latent
    %   variable scores for PLS-DA, the class scores of two classes for
    %   SVM-DA (votes) and k-NN (vote shares). "Use classifier" hands back
    %   the unfitted Pipeline (recipe + classifier), the Pipeline fitted on
    %   the calibration rows, the CV result and the reports.
    %
    %   The classifier is fitted on the rows with Role "calibration" only.
    %   Rows with another role (test, validation, ...) are predicted by the
    %   classifier fitted on the calibration rows; nothing is fitted on them.
    %   Cross-validation refits the whole Pipeline, the recipe included, in
    %   every training fold (patworks.modelSelection.crossValidate), so the
    %   CV error is free of leakage. The default folds are venetian blinds
    %   balanced by class, with the scans of a repeated SampleID kept
    %   together (makeSplits(Method="venetian", Labels=, Groups=)), written
    %   in the code.
    %
    %   A SIMCA model accepts or rejects every sample for every class: a
    %   sample may be accepted by several classes or by none, and the window
    %   shows it so ("no class", "A + B"), never forced into a class. Its
    %   report gives each class model's sensitivity (own members accepted)
    %   and specificity (other samples rejected), from the memberships of the
    %   cross-validation folds' models.
    %
    %   APP = patworks.app.Classification() opens the bundled iris data.
    %
    %   APP = patworks.app.Classification(X, LABELS, Name=Value) takes
    %   calibration spectra X (samples in rows) and their classes LABELS.
    %
    %   R = patworks.app.Classification.pick(D, ...) opens the window and
    %   waits: R is result(APP) when you press "Use classifier", [] when you
    %   close the window.
    %
    %   Options:
    %       Curation     - SpectralData only: the patworks.Curation that
    %                      made D from its original (D = apply(C,
    %                      original)), e.g. from patworks.app.Data. It only
    %                      names the scans: "scan 2" counts over the
    %                      original data, as patworks.Curation does. D is
    %                      still the data modelled (default: none)
    %       Recipe       - an unfitted patworks.Pipeline of preprocessing
    %                      steps (e.g. result(...).Recipe of
    %                      patworks.app.Preprocessing); default none. It is
    %                      refitted in every training fold
    %       Splits       - the CV design, a makeSplits struct array over the
    %                      calibration rows (default: makeSplits(N,
    %                      Method="venetian", NumFolds=K, Labels=y), K = 5
    %                      or the size of the smallest class; Groups=
    %                      SampleID added when SampleIDs repeat)
    %       Estimator    - the classifier to start with, by catalogue name
    %                      (default "PLSDA"; see
    %                      patworks.app.Classification.catalogue())
    %       Axis, Test, TestLabels - with a matrix X only: one coordinate per
    %                      variable, test spectra and their classes
    %       VariableName - name of the data in the generated code (default:
    %                      the name of the variable you passed, else data,
    %                      cal or Xcal); matrix LABELS are named after their
    %                      variable too (else labels)
    %       LabelName    - name of the LABELS variable in the generated code
    %                      (default: the name of the variable you passed,
    %                      else labels); pick passes it on
    %       Restore      - result(APP).Restore of an earlier Classification
    %                      window: reopen as it was (its CV runs reused
    %                      when the inputs are the same)
    %       Title, Position, Visible - as for every app window
    %
    %   Methods:
    %       setModel(APP, NAME)            - another classifier (its default
    %                                        settings and grid)
    %       setSetting(APP, NAME, VALUE)   - one setting of the classifier
    %       setGrid(APP, FROM, TO, COUNT)  - the grid of the tuning parameter
    %                                        (FROM:TO, or COUNT values from
    %                                        10^FROM to 10^TO for "log")
    %       setValue(APP, VALUE)           - the chosen tuning value (a grid value)
    %       setValue(APP, VALUE, VALUE2)   - the chosen pair (2-D tuning)
    %       stepValue(APP, OFFSET)         - previous (-1) or next (+1) value (← →)
    %       setTuning2D(APP, TF)           - also tune the classifier's second
    %                                        parameter (SVM-DA rbf: C ×
    %                                        KernelScale), every pair of two
    %                                        grids; false: back to one
    %       setGrid2(APP, FROM, TO, COUNT) - the grid of the second parameter
    %       stepValue2(APP, OFFSET)        - previous or next value of the
    %                                        second parameter (↓ ↑)
    %       runCrossValidation(APP)        - cross-validate every grid value
    %                                        not yet computed (R)
    %       cancelRun(APP)                 - stop a run after the current value
    %       useSuggestion(APP, "lowest")   - choose the value with the lowest
    %                                        CV error
    %       setErrorMetric(APP, NAME)      - the CV curve shows 1 - "balanced"
    %                                        accuracy (default) or "accuracy"
    %       showReport(APP, COHORT)        - confusion matrix and report of
    %                                        "calibration" (CV) or "test" rows
    %       setClassPair(APP, A, B)        - the two classes of the model plot
    %       highlightSample(APP, K)        - mark row K and name it (0 = none)
    %       resetView(APP)                 - every point visible again
    %       result(APP), generateCode(APP), commit(APP), undo, redo, close
    %       patworks.app.Classification.catalogue() - table of the classifiers
    %
    %   Properties:
    %       ModelName, Settings, Grid, Value, TuningName, Curve (table, []
    %       before a run), Suggestions, Tuning2D, Grid2, Value2, TuningName2
    %       (the second parameter), Classes, ErrorMetric, ReportCohort,
    %       ClassPair, Highlighted, IsRunning, RunSeconds, Timings, Status,
    %       IsDirty
    %
    %   Notes:
    %       Nothing is chosen for you: the curve marks the lowest CV error
    %       (the first of ties: the fewest components), the value
    %       plsdaPathSearch would choose; "Use" beside it sets it, as a change
    %       you can undo. 2-D tuning (setTuning2D; SVM-DA with the rbf
    %       kernel tunes KernelScale beside the box constraint C)
    %       cross-validates every pair of the two grids and shows the CV
    %       error as a heatmap; a click on a cell chooses that pair. The
    %       Curve then has one row per pair (the first value varying
    %       fastest), and the lowest CV error is the first of ties in that
    %       order. Each grid value is cross-validated once and kept,
    %       so changing the value, undo and redo, and going back to settings
    %       that were run are instant. Copy as code gives the script that
    %       reproduces result(APP) exactly. Guide: docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       app = patworks.app.Classification(d, Estimator="SIMCA", Visible="off");
    %       runCrossValidation(app);
    %       r = result(app);       % Model, Fitted, CV, Curve, Report, TestPredicted, TestReport
    %       disp(r.Report.PerClass(:, ["Class" "Sensitivity" "Specificity"]))
    %       disp(generateCode(app))
    %       close(app)
    %
    %   See also patworks.metrics.classificationReport,
    %       patworks.modelSelection.crossValidate, patworks.plot.classScores,
    %       patworks.app.Model

    properties (Dependent, SetAccess = private)
        ModelName    % Name of the classifier in the catalogue ("PLSDA")
        Settings     % Struct of the classifier's settings
        Grid         % Tuning values cross-validated (row)
        Value        % The chosen tuning value
        TuningName   % Name of the tuning parameter ("NumComponents")
        Curve        % Table over the grid ([] before a run)
        Suggestions  % Struct: Lowest, Lowest2 (NaN before a run, Lowest2 with one parameter)
        Tuning2D     % Two parameters are tuned (every pair of Grid and Grid2)
        Grid2        % Values of the second parameter ([] with one)
        Value2       % The chosen value of the second parameter (NaN with one)
        TuningName2  % Name of the classifier's second parameter ("" when it has none)
        Classes      % Classes of the fitted classifier (string column)
    end

    properties (SetAccess = private)
        Highlighted (1,1) double = 0            % Marked row (0 = none)
        IsRunning (1,1) logical = false         % A cross-validation run is in progress
        RunSeconds (1,1) double = NaN           % Duration of the last run
        ErrorMetric (1,1) string = "balanced"   % CV error: 1 - "balanced" accuracy or 1 - "accuracy"
        ReportCohort (1,1) string = "calibration"   % Confusion and report of "calibration" or "test"
        ClassPair (1,2) string = ["" ""]        % Classes on the axes of the model plot
    end

    properties (SetAccess = private, Hidden)
        Axes = struct('Curve', [], 'Confusion', [], 'ModelView', [])   % The three plots
        Views = struct('ModelView', [])   % ScatterView of the model plot
        Headers = struct('Curve', [], 'Confusion', [])   % TileHeader (title and info line) of the other plots
        Graphics = struct()      % Lines, cells and marks of the plots
        Heatmap = []             % TuningHeatmap of 2-D tuning (in the CV curve's tile)
        CVRuns (1,1) double = 0  % crossValidate calls so far (tests)
    end

    properties (Hidden)
        ProgressFcn = []         % FCN(APP, K, COUNT) after each grid value of a run (tests)
    end

    properties (Access = private)
        CalInput                 % Calibration data as the code uses it
        OtherInput = []          % Other rows (SpectralData or Test matrix), or []
        OtherRoles = strings(1, 0)
        FullData = []            % Every row as SpectralData (the Coomans plot)
        YCal (:,1) string = strings(0, 1)     % Calibration classes
        YOther (:,1) string = strings(0, 1)   % Classes of the other rows (missing when unknown)
        OtherKnown (1,1) logical = false      % Every other row has a class
        IsCal (:,1) logical = false(0, 1)
        Cohort (:,1) string = strings(0, 1)
        SampleIDs (:,1) string = strings(0, 1)
        Keys = patworks.app.internal.SampleSelection()   % Row, SampleID and scan of every row (labels)
        Bundled (1,1) logical = false     % Opened with no data: the bundled data set
        StampCache (1,1) string = ""     % inputStamp, computed once (the inputs never change)
        InputKind (1,1) string = "matrix"     % "data", "matrix" or "matrix+axis"
        MetaArgs = {}
        AxisValues = []
        DataName (1,1) string = ""
        VariableName (1,1) string = ""
        LabelName (1,1) string = ""
        Recipe = []
        Splits
        SplitsGiven (1,1) logical = false
        DefaultDesign = []                  % defaultSplits design when no Splits are given
        DataContext = struct('NumTrain', 0, 'NumVariables', 0, 'NumClasses', 0, 'MinClassTrain', 0)
        Points                   % containers.Map: point key -> fit, CV and their predictions
        CancelRequested (1,1) logical = false
        View = struct()
        UI = struct()
        Form = []
        DrawnCurve (1,1) string = ""
        PendingPick = []         % The last heatmap click's pick: struct(Mark, After), withdrawn by a double-click
        DrawnModelView (1,1) string = ""
        DrawnConfusion (1,1) string = ""
    end

    methods
        function obj = Classification(data, labels, options)
            arguments
                data = []
                labels = []
                options.Recipe {mustBeScalarOrEmpty} = []
                options.Curation (1,1) {mustBeA(options.Curation, 'patworks.Curation')} = patworks.Curation()
                options.Splits {mustBeA(options.Splits, ["struct", "double"])} = []
                options.Estimator {mustBeTextScalar} = "PLSDA"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Test {mustBeNumeric, mustBeReal} = []
                options.TestLabels = []
                options.VariableName {mustBeTextScalar} = ""
                options.LabelName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Classification"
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
                    % An expression: the default name is used.
                end
            end
            obj.LabelName = string(options.LabelName);
            if strlength(obj.LabelName) == 0 && nargin >= 2
                try
                    obj.LabelName = string(inputname(2));
                catch
                    % An expression: labels.
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.Points = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.readData(data, labels, options);
            obj.readRecipe(options.Recipe);
            obj.readSplits(options.Splits);
            entry = patworks.app.internal.EstimatorCatalogue.lookup(options.Estimator, "classification");
            candidate = obj.startState(entry);
            if ~obj.useRestore(options.Restore)
                obj.apply(candidate);
                obj.State = candidate;
            end

            obj.buildWindow(string(options.Title), PrimaryText="Use classifier", HelpTopic="APPS", ...
                Position=options.Position);
            try
                obj.buildControls();
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.showWindow(visible, started);
        end

        % ---- properties ----------------------------------------------------

        function name = get.ModelName(obj)
            name = obj.State.Model;
        end

        function values = get.Settings(obj)
            values = obj.State.Settings;
        end

        function values = get.Grid(obj)
            values = patworks.app.internal.EstimatorCatalogue.gridValues(obj.State.Grid);
        end

        function value = get.Value(obj)
            grid = obj.Grid;
            value = grid(obj.State.Index);
        end

        function name = get.TuningName(obj)
            name = obj.entry().Tuning.Name;
        end

        function curve = get.Curve(obj)
            curve = obj.curveFor(obj.State);
        end

        function value = get.Suggestions(obj)
            value = obj.suggestionsFor(obj.State);
        end

        function tf = get.Tuning2D(obj)
            tf = ~isempty(obj.State.Grid2);
        end

        function values = get.Grid2(obj)
            values = [];
            if ~isempty(obj.State.Grid2)
                values = patworks.app.internal.EstimatorCatalogue.gridValues(obj.State.Grid2);
            end
        end

        function value = get.Value2(obj)
            value = obj.chosen2(obj.State);
        end

        function name = get.TuningName2(obj)
            name = "";
            entry = obj.entry();
            if ~isempty(entry.Tuning2)
                name = entry.Tuning2.Name;
            end
        end

        function value = get.Classes(obj)
            value = obj.View.Classes;
        end

        % ---- decisions (undo) ---------------------------------------------

        function setModel(obj, name)
            %setModel - Switch to another classifier of the catalogue
            %   setModel(APP, NAME) chooses the classifier NAME (see
            %   catalogue) with its default settings, its default grid and
            %   the grid value nearest its usual start. Undo brings the
            %   previous classifier back with its settings.
            arguments
                obj (1,1) patworks.app.Classification
                name {mustBeTextScalar}
            end
            obj.requireWindow();
            entry = patworks.app.internal.EstimatorCatalogue.lookup(name, "classification");
            if entry.Name == obj.State.Model
                return
            end
            obj.transact("Classifier → " + entry.Name, obj.startState(entry));
        end

        function setSetting(obj, name, value)
            %setSetting - Change one setting of the classifier
            %   setSetting(APP, NAME, VALUE) sets option NAME (see the
            %   Settings property) to VALUE. Results cross-validated for
            %   other settings are kept for when you go back to them.
            arguments
                obj (1,1) patworks.app.Classification
                name {mustBeTextScalar}
                value
            end
            obj.requireWindow();
            name = string(name);
            entry = obj.entry();
            specs = entry.Settings;
            match = arrayfun(@(s) s.Name == name, specs);
            if ~any(match)
                error('patworks:app:UnknownOption', '%s has no setting %s in this app.', entry.Name, name);
            end
            value = normalizeSetting(specs(match), value);
            candidate = obj.State;
            candidate.Settings.(name) = value;
            action = entry.Name + " " + name + " → " + ...
                erase(patworks.app.internal.EstimatorCatalogue.literal(value), """");
            if ~isempty(candidate.Grid2) && ...
                    ~patworks.app.internal.EstimatorCatalogue.hasTuning2(entry, candidate.Settings)
                % The second parameter no longer acts (KernelScale of a linear kernel).
                [candidate.Grid2, candidate.Index2] = deal([], 0);
                action = action + " (2-D tuning off)";
            end
            obj.transact(action, candidate);
        end

        function setGrid(obj, from, to, count)
            %setGrid - Set the grid of the tuning parameter
            %   setGrid(APP, FROM, TO) cross-validates the integers FROM:TO
            %   (components or neighbours). For a parameter on a log scale,
            %   setGrid(APP, FROM, TO, COUNT) takes COUNT values from 10^FROM
            %   to 10^TO (logspace). The chosen value moves to the nearest
            %   value of the new grid.
            arguments
                obj (1,1) patworks.app.Classification
                from (1,1) double {mustBeReal, mustBeFinite}
                to (1,1) double {mustBeReal, mustBeFinite}
                count (1,1) double = NaN
            end
            obj.requireWindow();
            C = patworks.app.internal.EstimatorCatalogue;
            tuning = obj.entry().Tuning;
            limits = tuning.Limits;
            if tuning.Scale == "log"
                if isnan(count)
                    count = obj.State.Grid.Count;
                end
                if ~(count == fix(count) && count >= 2 && count <= 50)
                    error('patworks:app:Grid', 'A log grid needs 2 to 50 values.');
                end
            else
                count = 0;
                if from ~= fix(from) || to ~= fix(to)
                    error('patworks:app:Grid', '%s takes whole numbers.', tuning.Name);
                end
            end
            if from >= to || from < limits(1) || to > limits(2)
                error('patworks:app:Grid', ...
                    'The grid of %s must run upwards within %g to %g.', tuning.Name, limits(1), limits(2));
            end
            if tuning.Scale == "integer" && to - from + 1 > 50
                error('patworks:app:Grid', 'A grid has at most 50 values.');
            end
            candidate = obj.State;
            candidate.Grid = struct('Scale', tuning.Scale, 'From', from, 'To', to, 'Count', count);
            candidate.Index = nearestIndex(C.gridValues(candidate.Grid), obj.Value, tuning.Scale);
            obj.transact("Grid → " + C.gridText(candidate.Grid), candidate);
        end

        function setValue(obj, value, value2)
            %setValue - Choose the tuning value (one of the grid values)
            %   setValue(APP, VALUE) chooses VALUE, which must be a value of
            %   the grid (patworks:app:NotInGrid). After a run nothing is
            %   computed again. With 2-D tuning, setValue(APP, VALUE,
            %   VALUE2) chooses the pair (VALUE2 a value of Grid2); without
            %   VALUE2 the second value stays.
            arguments
                obj (1,1) patworks.app.Classification
                value (1,1) double {mustBeReal}
                value2 (1,1) double {mustBeReal} = NaN
            end
            obj.requireWindow();
            C = patworks.app.internal.EstimatorCatalogue;
            index = gridIndex(obj.Grid, value, obj.TuningName, C.gridText(obj.State.Grid));
            if isnan(value2)
                obj.chooseIndex(index);
                return
            end
            if ~obj.Tuning2D
                error('patworks:app:NoTuning2D', ...
                    'One parameter is tuned: setValue takes one value (setTuning2D turns on the second).');
            end
            index2 = gridIndex(obj.Grid2, value2, obj.TuningName2, C.gridText(obj.State.Grid2));
            obj.chooseCell(index, index2);
        end

        function stepValue(obj, offset)
            %stepValue - Choose the previous (-1) or next (+1) grid value
            arguments
                obj (1,1) patworks.app.Classification
                offset (1,1) double {mustBeInteger}
            end
            obj.requireWindow();
            index = min(numel(obj.Grid), max(1, obj.State.Index + offset));
            if index ~= obj.State.Index
                obj.chooseIndex(index);
            end
        end

        function stepValue2(obj, offset)
            %stepValue2 - Choose the previous (-1) or next (+1) value of the second parameter (↓ ↑)
            arguments
                obj (1,1) patworks.app.Classification
                offset (1,1) double {mustBeInteger}
            end
            obj.requireWindow();
            if ~obj.Tuning2D
                return
            end
            index2 = min(numel(obj.Grid2), max(1, obj.State.Index2 + offset));
            if index2 ~= obj.State.Index2
                obj.chooseCell(obj.State.Index, index2);
            end
        end

        function setTuning2D(obj, tf)
            %setTuning2D - Tune the classifier's second parameter too (every pair of two grids)
            %   setTuning2D(APP, true) cross-validates the second tuning
            %   parameter (TuningName2; SVM-DA with the rbf kernel:
            %   KernelScale) together with the first, over every pair of
            %   Grid and Grid2 (setGrid2; its default runs one decade either
            %   side of sqrt(number of variables), where the "auto" median
            %   heuristic lands for autoscaled data). The chosen second
            %   value starts in the middle of its grid. setTuning2D(APP,
            %   false) goes back to one parameter (the option at its
            %   default). Classifiers with one parameter, or whose settings
            %   leave the second one without effect (a linear kernel),
            %   refuse true (patworks:app:NoTuning2D).
            arguments
                obj (1,1) patworks.app.Classification
                tf (1,1) logical
            end
            obj.requireWindow();
            C = patworks.app.internal.EstimatorCatalogue;
            entry = obj.entry();
            if tf == obj.Tuning2D
                return
            end
            candidate = obj.State;
            if tf
                if isempty(entry.Tuning2)
                    error('patworks:app:NoTuning2D', '%s has one tuning parameter (%s).', ...
                        entry.Name, entry.Tuning.Name);
                end
                if ~C.hasTuning2(entry, candidate.Settings)
                    need = entry.Tuning2.Requires;
                    error('patworks:app:NoTuning2D', '%s acts only with %s "%s".', ...
                        entry.Tuning2.Name, need.Setting, need.Value);
                end
                candidate.Grid2 = entry.Tuning2.Grid(obj.DataContext);
                candidate.Index2 = ceil(numel(C.gridValues(candidate.Grid2)) / 2);
                action = "2-D tuning: " + entry.Tuning.Name + " × " + entry.Tuning2.Name;
            else
                [candidate.Grid2, candidate.Index2] = deal([], 0);
                action = "2-D tuning off";
            end
            obj.transact(action, candidate);
        end

        function setGrid2(obj, from, to, count)
            %setGrid2 - Set the grid of the second tuning parameter (2-D tuning)
            %   setGrid2(APP, FROM, TO, COUNT) takes COUNT values from
            %   10^FROM to 10^TO (a log parameter; COUNT kept when omitted).
            %   The chosen value moves to the nearest value of the new grid.
            arguments
                obj (1,1) patworks.app.Classification
                from (1,1) double {mustBeReal, mustBeFinite}
                to (1,1) double {mustBeReal, mustBeFinite}
                count (1,1) double = NaN
            end
            obj.requireWindow();
            if ~obj.Tuning2D
                error('patworks:app:NoTuning2D', 'One parameter is tuned: setTuning2D(APP, true) first.');
            end
            C = patworks.app.internal.EstimatorCatalogue;
            tuning = obj.entry().Tuning2;
            if isnan(count)
                count = obj.State.Grid2.Count;
            end
            candidate = obj.State;
            candidate.Grid2 = C.checkGrid(tuning, from, to, count);
            candidate.Index2 = nearestIndex(C.gridValues(candidate.Grid2), obj.Value2, tuning.Scale);
            obj.transact("Grid of " + tuning.Name + " → " + C.gridText(candidate.Grid2), candidate);
        end

        function useSuggestion(obj, rule)
            %useSuggestion - Choose the value with the lowest CV error
            %   useSuggestion(APP, "lowest") chooses the grid value with the
            %   lowest CV error of the curve's metric (the first of ties).
            %   It needs a run (patworks:app:NoSuggestion).
            arguments
                obj (1,1) patworks.app.Classification
                rule {mustBeTextScalar, mustBeMember(rule, "lowest")} = "lowest" %#ok<INUSA>
            end
            obj.requireWindow();
            suggestions = obj.Suggestions;
            if isnan(suggestions.Lowest)
                error('patworks:app:NoSuggestion', 'No suggestion: run cross-validation first.');
            end
            obj.setValue(suggestions.Lowest, suggestions.Lowest2);
        end

        % ---- runs and view ---------------------------------------------

        function runCrossValidation(obj)
            %runCrossValidation - Cross-validate every grid value not yet computed
            %   runCrossValidation(APP) runs patworks.modelSelection.crossValidate
            %   of the Pipeline (recipe + classifier) at each grid value on
            %   the splits (Scoring="balancedAccuracy"), and fits it on all
            %   calibration rows. Values already computed for these settings
            %   are not run again. The status bar shows the progress;
            %   cancelRun (or the Cancel button) stops after the current
            %   value and keeps what was computed.
            arguments
                obj (1,1) patworks.app.Classification
            end
            obj.requireWindow();
            if obj.IsRunning
                return
            end
            state = obj.State;
            [values, values2] = obj.cellValues(state);
            missing = find(arrayfun(@(k) ~obj.hasCV(state, values(k), values2(k)), 1:numel(values)));
            if isempty(missing)
                obj.refreshView("Already cross-validated: every grid value is kept", 0, obj.SelectBudgetMs);
                return
            end
            name2 = obj.TuningName2;
            obj.IsRunning = true;
            obj.CancelRequested = false;
            running = onCleanup(@() obj.endRun());
            obj.syncRunButton();
            stopwatch = tic;
            done = 0;
            for k = missing
                if obj.CancelRequested || obj.IsClosed
                    break
                end
                at = obj.TuningName + " = " + shortNumber(values(k));
                if ~isnan(values2(k))
                    at = at + ", " + name2 + " = " + shortNumber(values2(k));
                end
                obj.setStatus(sprintf('Cross-validating %s (%d of %d) …', at, done + 1, numel(missing)));
                drawnow limitrate;
                obj.computePoint(state, values(k), true, values2(k));
                done = done + 1;
                if ~isempty(obj.ProgressFcn)
                    obj.ProgressFcn(obj, done, numel(missing));
                end
            end
            seconds = toc(stopwatch);
            cancelled = obj.CancelRequested && done < numel(missing);
            obj.RunSeconds = seconds;
            obj.IsRunning = false;
            clear running
            if obj.IsClosed
                return   % closed during the run: what was computed stays cached
            end
            obj.apply(obj.State);
            action = sprintf('Cross-validated %d values of %s in %.1f s', done, obj.TuningName, seconds);
            if ~isempty(state.Grid2)
                action = sprintf('Cross-validated %d pairs of %s and %s in %.1f s', done, ...
                    obj.TuningName, name2, seconds);
            end
            if cancelled
                action = sprintf('Cancelled: %d of %d values cross-validated (%.1f s); run again for the rest', ...
                    done, numel(missing), seconds);
            end
            obj.refreshView(string(action), seconds, Inf);
        end

        function cancelRun(obj)
            %cancelRun - Stop a cross-validation run after the current value
            arguments
                obj (1,1) patworks.app.Classification
            end
            if obj.IsRunning
                obj.CancelRequested = true;
                obj.setStatus("Cancelling after the current value …");
            end
        end

        function setErrorMetric(obj, name)
            %setErrorMetric - The CV curve shows 1 - balanced accuracy or 1 - accuracy
            %   setErrorMetric(APP, "balanced") (default) or "accuracy". A
            %   view option: the result does not change, undo skips it.
            arguments
                obj (1,1) patworks.app.Classification
                name {mustBeTextScalar, mustBeMember(name, ["balanced", "accuracy"])}
            end
            obj.requireWindow();
            obj.ErrorMetric = string(name);
            obj.View.Suggestions = obj.suggestionsFor(obj.State);
            obj.DrawnCurve = "";
            obj.refreshView("CV error: 1 − " + obj.metricName(), 0, obj.SelectBudgetMs);
        end

        function showReport(obj, cohort)
            %showReport - Confusion matrix and report of the calibration (CV) or test rows
            arguments
                obj (1,1) patworks.app.Classification
                cohort {mustBeTextScalar, mustBeMember(cohort, ["calibration", "test"])}
            end
            obj.requireWindow();
            cohort = string(cohort);
            if cohort == "test" && ~obj.OtherKnown
                error('patworks:app:NoTestClasses', ...
                    'There are no test rows with known classes to report on.');
            end
            obj.ReportCohort = cohort;
            obj.refreshView("Report: " + cohort + " rows", 0, obj.SelectBudgetMs);
        end

        function setClassPair(obj, a, b)
            %setClassPair - The two classes on the axes of the model plot
            arguments
                obj (1,1) patworks.app.Classification
                a {mustBeTextScalar}
                b {mustBeTextScalar}
            end
            obj.requireWindow();
            pair = [string(a), string(b)];
            classes = obj.View.Classes;
            if ~all(ismember(pair, classes)) || pair(1) == pair(2)
                error('patworks:app:ClassPair', 'Choose two different classes of the model (%s).', ...
                    strjoin(classes.', ", "));
            end
            obj.ClassPair = pair;
            obj.refreshView("Classes " + pair(1) + " and " + pair(2), 0, obj.EditBudgetMs);
        end

        function highlightSample(obj, index)
            %highlightSample - Mark one sample in the model plot and name it
            %   highlightSample(APP, K) rings row K (a row of the data; for a
            %   matrix the calibration rows, then the Test rows) and names
            %   it, its true class and its predicted class(es) in the status
            %   bar. K = 0 clears the mark (Esc). Not a change: undo skips it.
            arguments
                obj (1,1) patworks.app.Classification
                index (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            obj.requireWindow();
            if index > numel(obj.IsCal)
                error('patworks:app:SampleIndex', 'Samples are rows 1 to %d.', numel(obj.IsCal));
            end
            obj.Highlighted = index;
            action = "Sample mark cleared";
            if index > 0
                action = obj.sampleText(index);
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function resetView(obj)
            %resetView - Show every point again after zooming
            arguments
                obj (1,1) patworks.app.Classification
            end
            obj.requireWindow();
            if obj.hasWindow()
                obj.DrawnModelView = "";
                obj.Heatmap.resetView();
                obj.refreshView("View reset", 0, obj.SelectBudgetMs);
            end
        end

        % ---- result -----------------------------------------------------

        function value = result(obj)
            %RESULT - The chosen classifier, fitted on the calibration rows, and its CV
            %   R = RESULT(APP) returns a struct with
            %       Model      - the unfitted patworks.Pipeline: the recipe
            %                    steps and the classifier at the chosen value
            %       Fitted     - fit(Model, CAL, Y)
            %       CV         - crossValidate(Model, CAL, Y, Splits=...,
            %                    Scoring="balancedAccuracy") ([] before the
            %                    chosen value is cross-validated)
            %       Curve      - table over the grid: the tuning value,
            %                    BalancedAccuracyCV, AccuracyCV,
            %                    BalancedAccuracyFit, AccuracyFit and
            %                    FoldBalancedAccuracy; [] until every grid
            %                    value is run. With 2-D tuning one row per
            %                    pair: both tuning values, then the same
            %                    columns
            %       Report     - classificationReport of the CV predictions
            %                    (SIMCA: of the folds' memberships); [] before
            %                    a run
            %       TestPredicted - predict(Fitted, TEST) of the rows that
            %                    are not calibration ([] when there are none)
            %       TestReport - classificationReport of the test rows when
            %                    every one has a class, else []
            %       Response   - where the classes come from: the class
            %                    column of a SpectralData (its ClassColumn,
            %                    "" for the default Samples.Class), or
            %                    "labels" for a label vector
            %       Splits     - the CV splits over the calibration rows
            %       CVOptions  - the crossValidate options of every CV run:
            %                    Scoring "balancedAccuracy", NJobs 1, Seed
            %                    2300 (its default), and ReturnModels true
            %                    when the held-out memberships are read from
            %                    the folds' models (SIMCA), besides
            %                    Splits=Splits
            %       Restore    - reopens the window as it is (Restore=)
            %   All but Restore are identical (isequal) to model, fitted,
            %   cv, curve, report, testPredicted, testReport, response,
            %   splits and cvOptions of generateCode(APP).
            arguments
                obj (1,1) patworks.app.Classification
            end
            state = obj.State;
            value2 = obj.chosen2(state);
            point = obj.pointAt(state, obj.Value, value2);
            value = struct('Model', obj.makeModel(state, obj.Value, value2), 'Fitted', point.Fitted, ...
                'CV', point.CV, 'Curve', obj.curveFor(state), 'Report', point.Report, ...
                'TestPredicted', point.TestPredicted, 'TestReport', point.TestReport, ...
                'Response', obj.responseSource(), 'Splits', [], 'CVOptions', obj.cvOptions(point), ...
                'Restore', obj.restorePoint());
            value.Splits = obj.Splits;
        end

        function code = generateCode(obj)
            %generateCode - The classifier, its fit, its cross-validation and reports as a script
            %   CODE = generateCode(APP) uses only public API. It reads the
            %   data you passed (see VariableName), recipe and splits (when
            %   you passed them; otherwise the splits are made with
            %   makeSplits), and defines makeModel, grid (and grid2 with
            %   2-D tuning), curve (after a run), model, fitted, cv, report,
            %   testPredicted and testReport, identical to result(APP).
            arguments
                obj (1,1) patworks.app.Classification
            end
            C = patworks.app.internal.EstimatorCatalogue;
            state = obj.State;
            entry = obj.entry();
            tuning = entry.Tuning.Name;
            point = obj.pointAt(state, obj.Value, obj.Value2);
            [calName, testName, lines] = obj.codeInputs();
            meta = "";
            if obj.InputKind == "matrix+axis"
                meta = ", Metadata=context";
            end
            twoD = ~isempty(state.Grid2);
            inputs = "value";
            if twoD
                estimator = C.constructorText(entry, "value", state.Settings, "value2");
                inputs = "value, value2";
            else
                estimator = C.constructorText(entry, "value", state.Settings);
            end
            if isempty(obj.Recipe)
                lines = [lines, "makeModel = @(" + inputs + ") patworks.Pipeline({ ...", ...
                    "    " + estimator + "});"];
            else
                lines = [lines, "makeModel = @(" + inputs + ") patworks.Pipeline([recipe.Steps, { ...", ...
                    "    " + estimator + "}]);"];
            end
            grid = obj.Grid;
            count = numel(grid);
            lines(end+1) = "grid = " + C.gridText(state.Grid) + ";   % " + tuning;
            % 1-D: the curve over grid(k); 2-D: over every pair (first(k), second(k)).
            [values, names, loop, candidate] = deal("grid(:), ", """" + tuning + """", ...
                "for k = 1:numel(grid)", "    candidate = makeModel(grid(k));");
            if twoD
                tuning2 = entry.Tuning2.Name;
                lines(end+1) = "grid2 = " + C.gridText(state.Grid2) + ";   % " + tuning2;
                count = count * numel(obj.Grid2);
                [values, names, loop, candidate] = deal("first(:), second(:), ", ...
                    """" + tuning + """ """ + tuning2 + """", "for k = 1:height(curve)", ...
                    "    candidate = makeModel(first(k), second(k));");
            end
            cvCall = "patworks.modelSelection.crossValidate(%s, " + calName + ", y, ...";
            cvArgs = "    Splits=splits, Scoring=""balancedAccuracy"", NJobs=1" + meta;
            if ~isempty(obj.curveFor(state))
                folds = numel(obj.Splits);
                nans = "nan(" + count + ", 1), ";
                lines = [lines, "", ...
                    "% Cross-validated and fitted scores over the grid"];
                if twoD
                    lines(end) = "% Cross-validated and fitted scores over every pair of the two grids";
                    lines(end+1) = "[first, second] = ndgrid(grid, grid2);";
                end
                lines = [lines, ...
                    "curve = table(" + values + nans + nans + nans + nans + ...
                        "nan(" + count + ", " + folds + "), VariableNames=[" + names + ...
                        " ""BalancedAccuracyCV"" ""AccuracyCV"" ""BalancedAccuracyFit"" ""AccuracyFit"" ""FoldBalancedAccuracy""]);", ...
                    loop, ...
                    candidate, ...
                    "    cvk = " + sprintf(cvCall, "candidate"), ...
                    "    " + cvArgs + ");", ...
                    "    curve.BalancedAccuracyCV(k) = cvk.Score;", ...
                    "    curve.FoldBalancedAccuracy(k, :) = cvk.FoldScores.';", ...
                    "    curve.AccuracyCV(k) = patworks.metrics.accuracy(cvk.PooledTruth, cvk.PooledPredictions);", ...
                    "    calPredicted = predict(fit(candidate, " + calName + ", y" + meta + "), " + calName + meta + ");", ...
                    "    curve.BalancedAccuracyFit(k) = patworks.metrics.balancedAccuracy(y, calPredicted);", ...
                    "    curve.AccuracyFit(k) = patworks.metrics.accuracy(y, calPredicted);", ...
                    "end"];
            end
            chosen = "% The chosen classifier: " + tuning + " = " + shortNumber(obj.Value);
            make = "model = makeModel(grid(" + state.Index + "));";
            if twoD
                chosen = chosen + ", " + tuning2 + " = " + shortNumber(obj.Value2);
                make = "model = makeModel(grid(" + state.Index + "), grid2(" + state.Index2 + "));";
            end
            lines = [lines, "", chosen, make, ...
                "fitted = fit(model, " + calName + ", y" + meta + ");"];
            if ~isempty(point.CV)
                returnModels = "";
                if ~isempty(point.CVMembership)
                    returnModels = ", ReturnModels=true";
                end
                lines = [lines, "cv = " + sprintf(cvCall, "model"), cvArgs + returnModels + ");"];
                if isempty(point.CVMembership)
                    lines(end+1) = "report = patworks.metrics.classificationReport(cv.PooledTruth, cv.PooledPredictions);";
                else
                    rowsText = calName + ".rows(rows)";
                    if obj.InputKind ~= "data"
                        rowsText = calName + "(rows, :)";
                    end
                    lines = [lines, ...
                        "% SIMCA: every class model accepts or rejects each held-out row", ...
                        "classes = fitted.Steps{end}.Classes;", ...
                        "membership = false(numel(y), numel(classes));", ...
                        "for f = 1:numel(cv.FittedModels)", ...
                        "    rows = cv.TestIndices{f};", ...
                        "    foldDetails = diagnostics(cv.FittedModels{f}, " + rowsText + meta + ");", ...
                        "    membership(rows, :) = foldDetails.Membership;", ...
                        "end", ...
                        "report = patworks.metrics.classificationReport(y, membership, Classes=classes);"];
                end
            end
            if strlength(testName) > 0
                lines(end+1) = "testPredicted = predict(fitted, " + testName + meta + ");";
                if obj.OtherKnown
                    if obj.isMembership(entry)
                        lines = [lines, "testDetails = diagnostics(fitted, " + testName + meta + ");", ...
                            "testReport = patworks.metrics.classificationReport(testY, " + ...
                            "testDetails.Membership, Classes=fitted.Steps{end}.Classes);"];
                    else
                        lines(end+1) = "testReport = patworks.metrics.classificationReport(testY, testPredicted);";
                    end
                end
            end
            options = "cvOptions = struct('Scoring', ""balancedAccuracy"", 'NJobs', 1, 'Seed', 2300);";
            if ~isempty(point.CVMembership)
                options = [options, "cvOptions.ReturnModels = true;"];
            end
            lines = [lines, "", ...
                "% Handed back with the classifier: where the classes come from, and the CV options", ...
                "% above (Seed: the default)", ...
                "response = """ + obj.responseSource() + """;", options];
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the classifier you hand back
            %   R = patworks.app.Classification.pick(D, ...) opens the window
            %   like patworks.app.Classification(D, ...) and waits. R is
            %   result(APP) when you press "Use classifier" and [] when you
            %   close the window.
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
            args = patworks.app.internal.AppWindow.pickArguments(varargin, name, "LabelName", second);
            app = patworks.app.Classification(args{:});
            value = app.waitForResult();
        end

        function models = catalogue()
            %CATALOGUE - Table of the classifiers the window offers
            %   T = patworks.app.Classification.catalogue() returns one row
            %   per classifier: Name, Class, Description, Tuning (the
            %   parameter on the CV curve), Settings (the other options
            %   shown), Kind ("labels" or "membership") and View (the model
            %   plot).
            list = patworks.app.internal.EstimatorCatalogue.entries("classification");
            count = numel(list);
            [tuning, settings, views] = deal(strings(count, 1));
            for k = 1:count
                tuning(k) = list(k).Tuning.Name;
                settings(k) = strjoin([list(k).Settings.Name], ", ");
                views(k) = list(k).View.Kind;
            end
            models = table([list.Name].', [list.Class].', [list.Description].', tuning, settings, ...
                [list.Kind].', views, ...
                'VariableNames', {'Name', 'Class', 'Description', 'Tuning', 'Settings', 'Kind', 'View'});
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Fit (or find) the classifier at the chosen value; compute what draw shows.
            if obj.IsRunning
                error('patworks:app:Running', 'Wait for the cross-validation run, or cancel it.');
            end
            C = patworks.app.internal.EstimatorCatalogue;
            entry = C.lookup(candidate.Model, "classification");
            grid = C.gridValues(candidate.Grid);
            value = grid(candidate.Index);
            grid2 = [];
            if ~isempty(candidate.Grid2)
                if ~C.hasTuning2(entry, candidate.Settings)
                    error('patworks:app:NoTuning2D', '%s has no second tuning parameter with these settings.', ...
                        entry.Name);
                end
                grid2 = C.gridValues(candidate.Grid2);
            end
            value2 = obj.chosen2(candidate);
            point = obj.computePoint(candidate, value, false, value2);
            view = struct('Entry', entry, 'Grid', grid, 'Value', value, 'Point', point, ...
                'Grid2', grid2, 'Value2', value2);
            view.Classes = reshape(string(point.Fitted.Steps{end}.Classes), [], 1);
            count = numel(obj.IsCal);
            view.Truth = strings(count, 1);
            view.Truth(obj.IsCal) = obj.YCal;
            view.Truth(~obj.IsCal) = obj.YOther;
            view.CalSource = "fit";
            calLabels = point.CalPredicted;
            calMembership = point.FitMembership;
            membership = obj.isMembership(entry);
            if ~isempty(point.CV) && ~isempty(point.CV.OutOfFoldPredictions) && ...
                    (~membership || ~isempty(point.CVMembership))
                view.CalSource = "CV";
                calLabels = point.CV.OutOfFoldPredictions;
                calMembership = point.CVMembership;
            end
            view.Labels = strings(count, 1);
            view.Labels(obj.IsCal) = string(calLabels);
            view.Labels(~obj.IsCal) = string(point.TestPredicted);
            view.Membership = [];
            if membership
                view.Membership = false(count, numel(view.Classes));
                view.Membership(obj.IsCal, :) = calMembership;
                view.Membership(~obj.IsCal, :) = point.TestMembership;
            end
            view.Reports = struct('Calibration', point.FitReport, 'CalibrationSource', "fit", ...
                'Test', point.TestReport);
            if ~isempty(point.Report)
                view.Reports.Calibration = point.Report;
                view.Reports.CalibrationSource = "CV";
            end
            view.Curve = obj.curveFor(candidate);
            view.Suggestions = obj.suggestionsFor(candidate);
            obj.View = view;
            if ~all(ismember(obj.ClassPair, view.Classes))
                obj.ClassPair = view.Classes(1:2).';
            end
        end

        function fields = restoreFields(obj)
            % The view settings and every fit and CV run so far: reopened
            % with the same inputs, nothing is computed again.
            fields = struct('Highlighted', obj.Highlighted, 'ErrorMetric', obj.ErrorMetric, ...
                'ReportCohort', obj.ReportCohort, 'ClassPair', obj.ClassPair, ...
                'PointKeys', {keys(obj.Points)}, 'Points', {values(obj.Points)});
        end

        function state = restoreState(obj, restore, sameInput)
            % The view settings of RESTORE; its fits and CV runs, and the
            % marked row (a row of those inputs), only when the inputs
            % have the stamp they had.
            fields = restore.Fields;
            if isfield(fields, 'ErrorMetric') && ismember(string(fields.ErrorMetric), ["balanced", "accuracy"])
                obj.ErrorMetric = string(fields.ErrorMetric);
            end
            if isfield(fields, 'ReportCohort') && (string(fields.ReportCohort) == "calibration" || ...
                    (string(fields.ReportCohort) == "test" && any(~obj.IsCal)))
                obj.ReportCohort = string(fields.ReportCohort);
            end
            if isfield(fields, 'ClassPair') && numel(fields.ClassPair) == 2
                obj.ClassPair = reshape(string(fields.ClassPair), 1, 2);   % apply checks it
            end
            if sameInput && isfield(fields, 'Highlighted') && isnumeric(fields.Highlighted) && ...
                    isscalar(fields.Highlighted) && fields.Highlighted <= numel(obj.IsCal)
                obj.Highlighted = fields.Highlighted;
            end
            if sameInput
                refill(obj.Points, fields, 'PointKeys', 'Points');
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            if isstruct(state) && ~isfield(state, 'Grid2')
                [state.Grid2, state.Index2] = deal([], 0);   % a Restore from before 2-D tuning
            end
        end

        function stamp = inputStamp(obj)
            % Data, references, recipe and CV design: what every cached result depends on.
            if obj.StampCache == ""
                obj.StampCache = patworks.app.internal.AppWindow.fingerprint(obj.CalInput, obj.YCal, obj.OtherInput, obj.YOther, obj.Recipe, obj.Splits, obj.MetaArgs);
            end
            stamp = obj.StampCache;
        end

        function draw(obj)
            obj.syncControls();
            obj.phase("controls");
            obj.drawCurve();
            obj.phase("CV curve");
            obj.drawConfusion();
            obj.phase("confusion and report");
            obj.drawModelView();
            obj.phase("model plot");
        end

        function text = describeResult(obj, ~)
            text = "the " + obj.ModelName + " classifier with " + obj.TuningName + " = " + ...
                shortNumber(obj.Value);
            if obj.Tuning2D
                text = text + ", " + obj.TuningName2 + " = " + shortNumber(obj.Value2);
            end
        end

        function navigate(obj, offset)
            % ↑ chooses the next (larger) grid value, ↓ the previous one;
            % with 2-D tuning they step the second value (up the heatmap).
            if obj.Tuning2D
                obj.stepValue2(-offset);
            else
                obj.stepValue(-offset);
            end
        end

        function tf = hasRuns(~)
            % Long runs: the status bar has Stop.
            tf = true;
        end

        function stopRun(obj)
            obj.cancelRun();
        end

        function handled = onKey(obj, event)
            % ← → step through the grid; R runs; Esc stops a run, else clears the mark.
            handled = false;
            plain = isempty(event.Modifier);
            switch lower(string(event.Key))
                case "escape"
                    if obj.IsRunning
                        handled = true;
                        obj.cancelRun();
                    else
                        handled = obj.Highlighted > 0;
                        if handled
                            obj.highlightSample(0);
                        end
                    end
                case "leftarrow"
                    handled = true;
                    obj.stepValue(-1);
                case "rightarrow"
                    handled = true;
                    obj.stepValue(1);
                case "r"
                    handled = plain;
                    if handled
                        obj.runCrossValidation();
                    end
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "← → ↑ ↓", "Previous or next value of the grid"; ...
                "↑ ↓ (2-D)", "Previous or next value of the second parameter"; ...
                "R", "Run cross-validation"; ...
                "Ctrl+C", "Copy the classifier as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Stop a run; hide this help, clear the named sample"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click a point", "Name the sample, its true and predicted class (Esc or a click on empty space clears)"; ...
                "Click a cell", "List the samples of a confusion-matrix cell"; ...
                "Click a tuning cell", "2-D tuning: choose that pair of values"; ...
                "Drag", "Pan a plot"; ...
                "Scroll, pinch", "Zoom a plot"; ...
                "Double-click", "Show every point again (or Reset view)"];
        end
    end

    methods (Hidden)
        function rows = clickCell(obj, row, column)
            %clickCell - The samples of one confusion-matrix cell, named in the status bar
            %   ROWS = clickCell(APP, I, J) for true class I (row) and
            %   assigned class J (column, the last one "Not assigned").
            %   When the cell counts held-out predictions of splits that do
            %   not test every row exactly once, ROWS are the samples those
            %   predictions belong to (one sample may count several times).
            arguments
                obj
                row (1,1) double {mustBeInteger, mustBePositive}
                column (1,1) double {mustBeInteger, mustBePositive}
            end
            report = obj.shownReport();
            if row > numel(report.RowClasses) || column > numel(report.ColumnClasses)
                rows = zeros(0, 1);
                return
            end
            if obj.showsHeldOutCounts()
                [rows, counted] = obj.heldOutCell(report, row, column);
                what = counted + " held-out predictions of " + numel(rows) + " samples";
            else
                shown = obj.shownRows();
                truth = obj.View.Truth;
                accepted = obj.acceptance(report);
                noClass = ~any(accepted, 2);
                inRow = shown & truth == report.RowClasses(row);
                if column == numel(report.ColumnClasses)
                    inCell = inRow & noClass;
                else
                    inCell = inRow & accepted(:, column);
                end
                rows = find(inCell);
                what = numel(rows) + " samples";
            end
            names = obj.SampleIDs(rows);
            if numel(names) > 8
                names = [names(1:8); "…"];
            end
            message = "True " + report.RowClasses(row) + " · not assigned: " + what;
            if column < numel(report.ColumnClasses)
                message = "True " + report.RowClasses(row) + " · assigned " + report.ColumnClasses(column) + ...
                    ": " + what;
            end
            if ~isempty(rows)
                message = message + " (" + strjoin(names.', ", ") + ")";
            end
            obj.setStatus(message);
        end
    end

    methods (Access = private)
        % ---- inputs -------------------------------------------------------

        function readData(obj, data, labels, options)
            W = patworks.app.internal.WindowInput;
            [data, obj.Bundled] = W.orBundled(data, "iris");
            if isa(data, 'patworks.SpectralData')
                obj.readSpectralData(data, labels, options);
            else
                obj.readMatrix(data, labels, options);
            end
            obj.Keys = patworks.app.internal.SampleSelection(obj.SampleIDs);
            if isa(data, 'patworks.SpectralData') && ~isequal(options.Curation, patworks.Curation())
                % Scans named as patworks.Curation names them: counted
                % over the original data the curation was applied to.
                obj.Keys = patworks.app.internal.SampleSelection.fromCuration(obj.SampleIDs, options.Curation);
            end
            if any(ismissing(obj.YCal) | strlength(obj.YCal) == 0)
                error('patworks:app:ClassLabels', 'Every calibration row needs a class.');
            end
            if numel(obj.YCal) < 3
                error('patworks:app:TooFewSamples', 'The window needs at least three calibration rows.');
            end
            classes = unique(obj.YCal);
            if numel(classes) < 2
                error('patworks:app:ClassLabels', 'The calibration rows need at least two classes.');
            end
            obj.DataContext.NumClasses = numel(classes);
            known = obj.YOther(~ismissing(obj.YOther) & strlength(obj.YOther) > 0);
            obj.OtherKnown = ~isempty(obj.YOther) && numel(known) == numel(obj.YOther);
        end

        function readSpectralData(obj, data, labels, options)
            if ~isempty(labels)
                error('patworks:app:LabelsWithData', ...
                    'A SpectralData carries its classes in its class column (Samples.Class or ClassColumn).');
            end
            if ~isempty(options.Axis) || ~isempty(options.Test) || ~isempty(options.TestLabels)
                error('patworks:app:OptionWithData', ...
                    'A SpectralData carries its axis and test rows (Role); pass Axis, Test and TestLabels only with a matrix.');
            end
            if ~data.hasClassLabels()
                error('patworks:app:NoClassLabels', ...
                    'The data has no class column: add a Samples column named "Class", or set ClassColumn.');
            end
            obj.DataName = data.Name;
            obj.InputKind = "data";
            obj.FullData = data;
            % The rule every window shares (blank roles, missing calibration).
            W = patworks.app.internal.WindowInput;
            [isCal, roles, obj.Cohort] = W.roles(data, "the classifier is fitted on those rows");
            obj.IsCal = isCal;
            obj.SampleIDs = W.sampleIDs(data);
            everyLabel = string(data.classLabels());
            [obj.CalInput, obj.OtherInput, obj.OtherRoles] = W.split(data, isCal, roles);
            if any(~isCal)
                obj.YOther = everyLabel(~isCal);
            end
            obj.YCal = everyLabel(isCal);
            obj.AxisValues = data.Axis;
            obj.DataContext.NumVariables = data.NumVariables;
        end

        function readMatrix(obj, X, labels, options)
            if ~(isnumeric(X) && ismatrix(X) && isreal(X))
                error('patworks:app:DataType', 'Pass a patworks.SpectralData or a numeric matrix X.');
            end
            [count, width] = size(X);
            if isempty(labels) || ~isvector(labels) || numel(labels) ~= count
                error('patworks:app:LabelSize', 'LABELS must hold one class per row of X (%d).', count);
            end
            obj.CalInput = X;
            obj.YCal = classText(labels);
            obj.IsCal = true(count, 1);
            obj.Cohort = repmat("Calibration", count, 1);
            obj.SampleIDs = "Sample " + string((1:count).');
            obj.AxisValues = 1:width;
            obj.DataContext.NumVariables = width;
            if ~isempty(options.TestLabels) && isempty(options.Test)
                error('patworks:app:TestSize', 'TestLabels needs Test, the test spectra they belong to.');
            end
            allX = X;
            if ~isempty(options.Test)
                test = options.Test;
                if ~ismatrix(test) || size(test, 2) ~= width
                    error('patworks:app:TestSize', ...
                        'Test must have one column per variable of X (%d).', width);
                end
                tests = size(test, 1);
                testLabels = strings(tests, 1);
                testLabels(:) = missing;
                if ~isempty(options.TestLabels)
                    if ~isvector(options.TestLabels) || numel(options.TestLabels) ~= tests
                        error('patworks:app:TestSize', 'TestLabels must hold one class per test spectrum.');
                    end
                    testLabels = classText(options.TestLabels);
                end
                obj.OtherInput = test;
                obj.YOther = testLabels;
                obj.IsCal = [obj.IsCal; false(tests, 1)];
                obj.Cohort = [obj.Cohort; repmat("Test", tests, 1)];
                obj.SampleIDs = [obj.SampleIDs; "Test " + string((1:tests).')];
                allX = [X; test];
            end
            if ~isempty(options.Axis)
                if ~isvector(options.Axis) || numel(options.Axis) ~= width
                    error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                end
                obj.AxisValues = reshape(double(options.Axis), 1, []);
                obj.InputKind = "matrix+axis";
                obj.MetaArgs = {'Metadata', struct('XAxis', obj.AxisValues)};
            end
            obj.FullData = patworks.SpectralData(allX, Axis=obj.AxisValues, SampleIDs=obj.SampleIDs);
        end

        function readRecipe(obj, recipe)
            if isempty(recipe)
                return
            end
            patworks.app.internal.checkRecipe(recipe);   % the check every window shares
            obj.Recipe = recipe;
            % The default grids are capped by the variables the model gets:
            % after the recipe (a selector narrows them), fitted on the
            % calibration rows only, once, to count them.
            obj.DataContext.ModelVariables = obj.recipeWidth();
        end

        function width = recipeWidth(obj)
            % Variables after the recipe fitted on the calibration rows
            % (the data's width when the recipe cannot be fitted here).
            width = obj.DataContext.NumVariables;
            try
                fitted = fit(obj.Recipe, obj.CalInput, obj.YCal, obj.MetaArgs{:});
                out = transform(fitted, obj.CalInput, obj.MetaArgs{:});
                if isa(out, 'patworks.SpectralData')
                    width = out.NumVariables;
                else
                    width = size(out, 2);
                end
            catch
                % The CV reports the problem with the recipe when it runs.
            end
        end

        function readSplits(obj, splits)
            count = numel(obj.YCal);
            [classes, ~, codes] = unique(obj.YCal);
            if isempty(splits)
                smallest = min(accumarray(codes, 1));
                if smallest < 2
                    error('patworks:app:ClassSize', ...
                        'Every class needs at least two calibration rows for cross-validation (%s has one).', ...
                        strjoin(classes(accumarray(codes, 1) < 2).', ", "));
                end
                ids = [];
                if obj.InputKind == "data"
                    ids = obj.CalInput.SampleID;
                end
                obj.DefaultDesign = patworks.app.internal.defaultSplits(count, SampleIDs=ids, ...
                    Classes=obj.YCal);
                splits = obj.DefaultDesign.Splits;
            else
                if ~isstruct(splits) || ~all(isfield(splits, {'TrainIndices', 'TestIndices'}))
                    error('patworks:app:Splits', ...
                        'Splits must be a struct array with TrainIndices and TestIndices (makeSplits).');
                end
                for k = 1:numel(splits)
                    rows = [splits(k).TrainIndices(:); splits(k).TestIndices(:)];
                    if isempty(splits(k).TrainIndices) || ~isnumeric(rows) || ...
                            any(rows ~= fix(rows) | rows < 1 | rows > count)
                        error('patworks:app:Splits', ...
                            'Split %d must index the %d calibration rows.', k, count);
                    end
                end
                obj.SplitsGiven = true;
            end
            obj.Splits = splits;
            obj.DataContext.NumTrain = min(arrayfun(@(s) numel(s.TrainIndices), splits));
            smallest = Inf;
            for k = 1:numel(splits)
                inTrain = accumarray(codes(splits(k).TrainIndices(:)), 1, [numel(classes) 1]);
                smallest = min(smallest, min(inTrain));
            end
            obj.DataContext.MinClassTrain = smallest;
        end

        function state = startState(obj, entry)
            % A classifier with its default settings and grid, at its usual start value.
            C = patworks.app.internal.EstimatorCatalogue;
            grid = entry.Tuning.Grid(obj.DataContext);
            values = C.gridValues(grid);
            state = struct('Model', entry.Name, 'Settings', C.defaults(entry), ...
                'Grid', grid, 'Index', nearestIndex(values, entry.Tuning.Start, entry.Tuning.Scale), ...
                'Grid2', [], 'Index2', 0);
        end

        % ---- computation (public API only) ------------------------------

        function value = entry(obj)
            value = patworks.app.internal.EstimatorCatalogue.lookup(obj.State.Model, "classification");
        end

        function tf = isMembership(~, entry)
            tf = entry.Kind == "membership";
        end

        function model = makeModel(obj, state, value, value2)
            % The Pipeline makeModel(value) (2-D: makeModel(value, value2)) of the generated code builds.
            if nargin < 4
                value2 = NaN;
            end
            entry = patworks.app.internal.EstimatorCatalogue.lookup(state.Model, "classification");
            estimator = patworks.app.internal.EstimatorCatalogue.build(entry, value, state.Settings, value2);
            if isempty(obj.Recipe)
                model = patworks.Pipeline({estimator});
            else
                model = patworks.Pipeline([obj.Recipe.Steps, {estimator}]);
            end
        end

        function key = pointKey(~, state, value, value2)
            % One key per classifier, settings and tuning value(s); a pair
            % of 2-D tuning adds its second value (one value: the key as before).
            settings = "";
            for name = string(fieldnames(state.Settings)).'
                settings = settings + name + "=" + ...
                    patworks.app.internal.EstimatorCatalogue.literal(state.Settings.(name)) + ";";
            end
            key = state.Model + "|" + settings + "|" + sprintf('%.17g', value);
            if nargin >= 4 && ~isnan(value2)
                key = key + "|2=" + sprintf('%.17g', value2);
            end
            key = char(key);
        end

        function value = chosen2(~, state)
            % The chosen second value (NaN with one tuning parameter).
            value = NaN;
            if ~isempty(state.Grid2)
                values = patworks.app.internal.EstimatorCatalogue.gridValues(state.Grid2);
                value = values(state.Index2);
            end
        end

        function [values, values2] = cellValues(~, state)
            % Every tuning value (2-D: every pair, the first varying
            % fastest, as ndgrid of the code); VALUES2 NaN with one.
            C = patworks.app.internal.EstimatorCatalogue;
            values = reshape(C.gridValues(state.Grid), [], 1);
            values2 = nan(size(values));
            if ~isempty(state.Grid2)
                [values, values2] = ndgrid(values, C.gridValues(state.Grid2));
                values = values(:);
                values2 = values2(:);
            end
        end

        function out = callRows(obj, method, fitted, rows)
            % predict, transform, diagnostics, ... as the code calls them (Metadata=context with an axis).
            if isempty(obj.MetaArgs)
                out = feval(method, fitted, rows);
            else
                out = feval(method, fitted, rows, Metadata=obj.MetaArgs{2});
            end
        end

        function tf = hasCV(obj, state, value, value2)
            if nargin < 4
                value2 = NaN;
            end
            key = obj.pointKey(state, value, value2);
            tf = isKey(obj.Points, key) && ~isempty(obj.Points(key).CV);
        end

        function point = pointAt(obj, state, value, value2)
            if nargin < 4
                value2 = NaN;
            end
            point = obj.Points(obj.pointKey(state, value, value2));
        end

        function point = computePoint(obj, state, value, withCV, value2)
            % The fit on all calibration rows (and with WITHCV the CV), as
            % the generated code computes them; each is computed once.
            if nargin < 5
                value2 = NaN;
            end
            key = obj.pointKey(state, value, value2);
            entry = patworks.app.internal.EstimatorCatalogue.lookup(state.Model, "classification");
            membership = obj.isMembership(entry);
            if isKey(obj.Points, key)
                point = obj.Points(key);
            else
                model = obj.makeModel(state, value, value2);
                fitted = fit(model, obj.CalInput, obj.YCal, obj.MetaArgs{:});
                calPredicted = obj.callRows('predict', fitted, obj.CalInput);
                point = struct('Fitted', fitted, 'CalPredicted', calPredicted, ...
                    'BalancedFit', patworks.metrics.balancedAccuracy(obj.YCal, calPredicted), ...
                    'AccuracyFit', patworks.metrics.accuracy(obj.YCal, calPredicted), ...
                    'FitMembership', [], 'FitReport', [], 'CV', [], 'AccuracyCV', NaN, ...
                    'CVMembership', [], 'Report', [], 'TestPredicted', [], ...
                    'TestMembership', [], 'TestReport', []);
                classes = fitted.Steps{end}.Classes;
                if membership
                    point.FitMembership = obj.membershipOf(fitted, obj.CalInput);
                    point.FitReport = patworks.metrics.classificationReport(obj.YCal, ...
                        point.FitMembership, Classes=classes);
                else
                    point.FitReport = patworks.metrics.classificationReport(obj.YCal, calPredicted);
                end
                if ~isempty(obj.OtherInput)
                    point.TestPredicted = obj.callRows('predict', fitted, obj.OtherInput);
                    if membership
                        point.TestMembership = obj.membershipOf(fitted, obj.OtherInput);
                    end
                    if obj.OtherKnown
                        if membership
                            point.TestReport = patworks.metrics.classificationReport(obj.YOther, ...
                                point.TestMembership, Classes=classes);
                        else
                            point.TestReport = patworks.metrics.classificationReport(obj.YOther, ...
                                point.TestPredicted);
                        end
                    end
                end
            end
            if withCV && isempty(point.CV)
                point = obj.crossValidatePoint(point, state, value, membership, value2);
            end
            obj.Points(key) = point;
        end

        function point = crossValidatePoint(obj, point, state, value, membership, value2)
            % crossValidate as the code calls it; SIMCA keeps the folds'
            % models to read every held-out row's membership, when the
            % splits test every row exactly once.
            model = obj.makeModel(state, value, value2);
            returnModels = {};
            if membership && obj.splitsArePartition()
                returnModels = {'ReturnModels', true};
            end
            obj.CVRuns = obj.CVRuns + 1;
            cv = patworks.modelSelection.crossValidate(model, obj.CalInput, obj.YCal, ...
                obj.MetaArgs{:}, returnModels{:}, Splits=obj.Splits, Scoring="balancedAccuracy", NJobs=1);
            classes = point.Fitted.Steps{end}.Classes;
            cvMembership = [];
            if ~isempty(returnModels) && cv.IsPartition
                cvMembership = false(numel(obj.YCal), numel(classes));
                for f = 1:numel(cv.FittedModels)
                    if ~isequal(cv.FittedModels{f}.Steps{end}.Classes, classes)
                        cvMembership = [];
                        break
                    end
                    rows = cv.TestIndices{f};
                    cvMembership(rows, :) = obj.membershipOf(cv.FittedModels{f}, obj.sliceCal(rows));
                end
            end
            if ~isempty(returnModels) && isempty(cvMembership)
                % A fold's model has other classes, so there is no membership
                % of every row: the folds' models are not kept.
                obj.CVRuns = obj.CVRuns + 1;
                cv = patworks.modelSelection.crossValidate(model, obj.CalInput, obj.YCal, ...
                    obj.MetaArgs{:}, Splits=obj.Splits, Scoring="balancedAccuracy", NJobs=1);
            end
            point.CV = cv;
            point.AccuracyCV = patworks.metrics.accuracy(cv.PooledTruth, cv.PooledPredictions);
            point.CVMembership = cvMembership;
            if isempty(cvMembership)
                point.Report = patworks.metrics.classificationReport(cv.PooledTruth, cv.PooledPredictions);
            else
                point.Report = patworks.metrics.classificationReport(obj.YCal, cvMembership, Classes=classes);
            end
        end

        function tf = splitsArePartition(obj)
            % Every calibration row is tested exactly once (crossValidate's IsPartition).
            tested = zeros(numel(obj.YCal), 1);
            for k = 1:numel(obj.Splits)
                rows = obj.Splits(k).TestIndices(:);
                tested(rows) = tested(rows) + 1;
            end
            tf = all(tested == 1);
        end

        function membership = membershipOf(obj, fitted, rows)
            % diagnostics(FITTED, ROWS).Membership, as the code reads it.
            details = obj.callRows('diagnostics', fitted, rows);
            membership = details.Membership;
        end

        function rows = sliceCal(obj, index)
            if obj.InputKind == "data"
                rows = obj.CalInput.rows(index);
            else
                rows = obj.CalInput(index, :);
            end
        end

        function curve = curveFor(obj, state)
            % The curve table of the generated code, when every grid value
            % (2-D: every pair) has its CV.
            curve = [];
            [grid, grid2] = obj.cellValues(state);
            count = numel(grid);
            [balancedCV, accuracyCV, balancedFit, accuracyFit] = deal(nan(count, 1));
            foldScores = nan(count, numel(obj.Splits));
            for k = 1:count
                key = obj.pointKey(state, grid(k), grid2(k));
                if ~isKey(obj.Points, key) || isempty(obj.Points(key).CV)
                    return
                end
                point = obj.Points(key);
                balancedCV(k) = point.CV.Score;
                foldScores(k, :) = point.CV.FoldScores.';
                accuracyCV(k) = point.AccuracyCV;
                balancedFit(k) = point.BalancedFit;
                accuracyFit(k) = point.AccuracyFit;
            end
            entry = patworks.app.internal.EstimatorCatalogue.lookup(state.Model, "classification");
            scores = ["BalancedAccuracyCV", "AccuracyCV", "BalancedAccuracyFit", "AccuracyFit", ...
                "FoldBalancedAccuracy"];
            if isempty(state.Grid2)
                curve = table(grid(:), balancedCV, accuracyCV, balancedFit, accuracyFit, foldScores, ...
                    'VariableNames', [entry.Tuning.Name, scores]);
            else
                curve = table(grid, grid2, balancedCV, accuracyCV, balancedFit, accuracyFit, foldScores, ...
                    'VariableNames', [entry.Tuning.Name, entry.Tuning2.Name, scores]);
            end
        end

        function value = suggestionsFor(obj, state)
            % The grid value with the lowest CV error of the shown metric
            % (first of ties); 2-D: the pair, first of ties in the curve's order.
            value = struct('Lowest', NaN, 'Lowest2', NaN);
            curve = obj.curveFor(state);
            if isempty(curve)
                return
            end
            [~, best] = max(curve.(obj.cvColumn()));
            value.Lowest = curve{best, 1};
            if ~isempty(state.Grid2)
                value.Lowest2 = curve{best, 2};
            end
        end

        function name = cvColumn(obj)
            name = "BalancedAccuracyCV";
            if obj.ErrorMetric == "accuracy"
                name = "AccuracyCV";
            end
        end

        function name = metricName(obj)
            name = "balanced accuracy";
            if obj.ErrorMetric == "accuracy"
                name = "accuracy";
            end
        end

        function chooseIndex(obj, index)
            candidate = obj.State;
            candidate.Index = index;
            grid = obj.Grid;
            obj.transact(obj.TuningName + " → " + shortNumber(grid(index)), candidate);
        end

        function pickCell(obj, index, index2)
            % A click on a heatmap cell chooses the pair; the history before
            % it is kept, because the first click of a double-click arrives
            % as a click and the double-click withdraws it.
            mark = obj.historyMark();
            obj.PendingPick = [];
            obj.chooseCell(index, index2);
            if ~isequal(obj.State, mark.State)
                obj.PendingPick = struct('Mark', mark, 'After', obj.State);
            end
        end

        function onHeatmapDoubleClick(obj, picked)
            % A double-click only shows every cell again: the pair its first
            % click chose is withdrawn (state, undo history and the unsaved
            % mark as before), as if that click had never happened.
            pending = obj.PendingPick;
            obj.PendingPick = [];
            if picked && ~isempty(pending) && isequal(obj.State, pending.After)
                obj.withdrawChange(pending.Mark, "Double-click: every cell shown, the pair unchanged");
            end
            obj.resetView();
        end

        function chooseCell(obj, index, index2)
            % The pair of grid positions INDEX (first) and INDEX2 (second) of 2-D tuning.
            candidate = obj.State;
            candidate.Index = index;
            candidate.Index2 = index2;
            grid = obj.Grid;
            grid2 = obj.Grid2;
            obj.transact(obj.TuningName + " → " + shortNumber(grid(index)) + ", " + ...
                obj.TuningName2 + " → " + shortNumber(grid2(index2)), candidate);
        end

        function endRun(obj)
            if isvalid(obj)
                obj.IsRunning = false;
                obj.CancelRequested = false;
                if obj.hasWindow()
                    obj.syncRunButton();
                end
            end
        end

        % ---- what the views show -----------------------------------------

        function report = shownReport(obj)
            report = obj.View.Reports.Calibration;
            if obj.ReportCohort == "test" && ~isempty(obj.View.Reports.Test)
                report = obj.View.Reports.Test;
            end
        end

        function tf = shownRows(obj)
            tf = obj.IsCal;
            if obj.ReportCohort == "test" && ~isempty(obj.View.Reports.Test)
                tf = ~obj.IsCal;
            end
        end

        function tf = showsHeldOutCounts(obj)
            % The confusion shown counts the pooled held-out predictions,
            % while no row has its one cross-validated prediction: splits
            % that are no partition, or SIMCA folds with other classes.
            onTest = obj.ReportCohort == "test" && ~isempty(obj.View.Reports.Test);
            tf = ~onTest && obj.View.Reports.CalibrationSource == "CV" && obj.View.CalSource == "fit";
        end

        function [rows, counted] = heldOutCell(obj, report, row, column)
            % The rows of the data behind a cell of the pooled held-out
            % confusion, and the number of predictions it counts.
            cv = obj.View.Point.CV;
            truth = string(cv.PooledTruth(:));
            labels = string(cv.PooledPredictions(:));
            labels(ismissing(labels)) = "";
            assigned = "";   % the last column: not assigned
            if column < numel(report.ColumnClasses)
                assigned = report.ColumnClasses(column);
            end
            hit = truth == report.RowClasses(row) & labels == assigned;
            counted = nnz(hit);
            calibration = find(obj.IsCal);
            rows = calibration(unique(cv.PooledSampleIndices(hit)));
        end

        function accepted = acceptance(obj, report)
            % Rows by the classes of REPORT: accepted (membership) or assigned (labels).
            view = obj.View;
            if report.Mode == "membership"
                accepted = view.Membership;
            else
                accepted = view.Labels == reshape(report.Classes, 1, []);
            end
        end

        % ---- code ---------------------------------------------------------

        function value = responseSource(obj)
            % The class column of a SpectralData, or "labels" for a label vector.
            value = "labels";
            if obj.InputKind == "data"
                value = string(obj.CalInput.ClassColumn);
            end
        end

        function value = cvOptions(~, point)
            % The crossValidate options of crossValidatePoint (Seed: its
            % default); ReturnModels when the folds' models give the CV
            % memberships (SIMCA on a partition).
            value = struct('Scoring', "balancedAccuracy", 'NJobs', 1, 'Seed', 2300);
            if ~isempty(point.CVMembership)
                value.ReturnModels = true;
            end
        end

        function [calName, testName, lines] = codeInputs(obj)
            % The data lines of the script and the names of the calibration and other rows.
            lines = "% Classifier chosen in patworks.app.Classification";
            testName = "";
            W = patworks.app.internal.WindowInput;
            fallback = "Xcal";
            if obj.InputKind == "data"
                fallback = "cal";
                if ~isempty(obj.OtherInput)
                    fallback = "data";
                end
            end
            name = W.codeName(obj.VariableName, fallback);
            if obj.InputKind ~= "data" || isempty(obj.OtherInput)
                % The data is read again after the script assigns these.
                taken = ["y", "testY", ...
                    "splits", "makeModel", "grid", "curve", "k", "f", "candidate", "cvk", "calFit", ...
                    "calPredicted", "foldDetails", "rows", "model", "fitted", "cv", "classes", ...
                    "membership", "report", "testPredicted", "testReport", "testDetails", "test", ...
                    "context", "nans", "response", "cvOptions"];
                if ~isempty(obj.State.Grid2)
                    taken = [taken, "grid2", "first", "second"];
                end
                [name, lines] = patworks.app.internal.scriptName(name, lines, taken);
            end
            calName = name;
            if obj.Bundled
                lines(end+1) = W.loadLine(name, "iris");
            end
            if obj.InputKind == "data"
                if ~isempty(obj.OtherInput)
                    [calName, testName] = deal("cal", "test");
                    lines = [lines, W.splitLines(name, obj.OtherRoles)];
                end
                lines(end+1) = "y = string(" + calName + ".classLabels());";
                if obj.OtherKnown
                    lines(end+1) = "testY = string(test.classLabels());";
                end
            else
                labelName = W.codeName(obj.LabelName, "labels");
                lines(end+1) = "y = string(" + labelName + "(:));";
                if ~isempty(obj.OtherInput)
                    testName = "Xtest";
                    if obj.OtherKnown
                        lines(end+1) = "testY = string(testLabels(:));";
                    end
                end
                if obj.InputKind == "matrix+axis"
                    lines(end+1) = "context = struct(""XAxis"", axisValues(:).');";
                end
            end
            if ~obj.SplitsGiven
                lines(end+1) = "splits = " + obj.DefaultDesign.Call("numel(y)", calName + ".SampleID", "y") + ";";
            end
        end

        % ---- window -------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            % Rows 8, 9 and 13 (2-D tuning) take room only for a classifier
            % with a second parameter (8) and while it is tuned (9, 13).
            side.RowHeight = {2 * row, 50, heading, row, 'fit', heading, row, 0, 0, row, heading, row, ...
                0, row, heading, row, row, row, row, '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};

            summary = obj.dataSummary();
            % Wrapped: the full text without a hover tooltip (touch screens).
            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'Summary', 'VerticalAlignment', 'top');
            inputs = obj.inputSummary();
            obj.UI.Inputs = uilabel(side, 'Text', inputs, 'Tooltip', inputs, 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'Inputs', 'VerticalAlignment', 'top');

            T.heading(side, 'Classifier');
            list = patworks.app.internal.EstimatorCatalogue.entries("classification");
            modelRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            uilabel(modelRow, 'Text', 'Model', 'FontColor', T.Text);
            obj.UI.Model = uidropdown(modelRow, 'Tag', 'Model', ...
                'Items', cellstr([list.Name] + "  ·  " + [list.Description]), ...
                'ItemsData', cellstr([list.Name]), 'Value', char(obj.State.Model), ...
                'Tooltip', 'The classifier at the end of the Pipeline', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setModel(source.Value)));
            obj.Form = patworks.app.internal.SettingsForm(side, ...
                Callback=@(name, value) obj.guarded(@() obj.onSettingEdited(name, value)), ...
                EmptyText="");
            obj.own(obj.Form);

            T.heading(side, 'Tuning grid (cross-validated)');
            gridRow = uigridlayout(side, [1 6], 'ColumnWidth', {'fit', '1x', 'fit', '1x', 'fit', '1x'}, ...
                plain{:});
            obj.UI.FromLabel = uilabel(gridRow, 'Text', 'From', 'FontColor', T.Text, 'Tag', 'GridFromLabel');
            obj.UI.From = uispinner(gridRow, 'Tag', 'GridFrom', 'Limits', [-Inf Inf], ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGridEdited()));
            uilabel(gridRow, 'Text', 'to', 'FontColor', T.Text);
            obj.UI.To = uispinner(gridRow, 'Tag', 'GridTo', 'Limits', [-Inf Inf], ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGridEdited()));
            obj.UI.CountLabel = uilabel(gridRow, 'Text', 'values', 'FontColor', T.Text);
            obj.UI.Count = uispinner(gridRow, 'Tag', 'GridCount', 'Limits', [2 50], ...
                'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGridEdited()));
            obj.UI.Tune2D = uicheckbox(side, 'Tag', 'Tuning2D', 'Text', '2-D: also tune', ...
                'FontColor', T.Text, 'Visible', 'off', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setTuning2D(source.Value)));
            grid2Row = uigridlayout(side, [1 6], 'ColumnWidth', {'fit', '1x', 'fit', '1x', 'fit', '1x'}, ...
                plain{:}, 'Visible', 'off');
            uilabel(grid2Row, 'Text', 'log10 from', 'FontColor', T.Text);
            obj.UI.From2 = uispinner(grid2Row, 'Tag', 'Grid2From', 'Limits', [-Inf Inf], 'Step', 0.5, ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGrid2Edited()));
            uilabel(grid2Row, 'Text', 'to', 'FontColor', T.Text);
            obj.UI.To2 = uispinner(grid2Row, 'Tag', 'Grid2To', 'Limits', [-Inf Inf], 'Step', 0.5, ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGrid2Edited()));
            uilabel(grid2Row, 'Text', 'values', 'FontColor', T.Text);
            obj.UI.Count2 = uispinner(grid2Row, 'Tag', 'Grid2Count', 'Limits', [2 50], ...
                'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d', ...
                'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.onGrid2Edited()));
            obj.UI.Grid2Row = grid2Row;
            runRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            obj.UI.Run = uibutton(runRow, 'Text', 'Run cross-validation', 'Tag', 'Run', ...
                'Tooltip', 'Cross-validate every grid value not yet computed (R)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onRunPressed()));
            obj.UI.RunInfo = uilabel(runRow, 'Text', '', 'FontColor', T.MutedText, 'Tag', 'RunInfo');

            T.heading(side, 'Chosen value');
            valueRow = uigridlayout(side, [1 4], 'ColumnWidth', {'fit', '1x', 28, 28}, plain{:});
            obj.UI.ValueLabel = uilabel(valueRow, 'Text', '', 'FontColor', T.Text, 'Tag', 'ValueLabel');
            obj.UI.Value = uidropdown(valueRow, 'Tag', 'Value', 'Items', {''}, 'ItemsData', 1, ...
                'Tooltip', 'The value of the handed-back classifier (← →)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.chooseIndex(source.Value)));
            obj.UI.Previous = uibutton(valueRow, 'Text', '◀', 'Tag', 'PreviousValue', ...
                'Tooltip', 'Previous grid value (←)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.stepValue(-1)));
            obj.UI.Next = uibutton(valueRow, 'Text', '▶', 'Tag', 'NextValue', ...
                'Tooltip', 'Next grid value (→)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.stepValue(1)));
            value2Row = uigridlayout(side, [1 4], 'ColumnWidth', {'fit', '1x', 28, 28}, plain{:}, ...
                'Visible', 'off');
            obj.UI.Value2Label = uilabel(value2Row, 'Text', '', 'FontColor', T.Text, 'Tag', 'Value2Label');
            obj.UI.Value2 = uidropdown(value2Row, 'Tag', 'Value2', 'Items', {''}, 'ItemsData', 1, ...
                'Tooltip', 'The second value of the handed-back classifier (↓ ↑, or click a cell)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.chooseCell(obj.State.Index, source.Value)));
            obj.UI.Previous2 = uibutton(value2Row, 'Text', '▼', 'Tag', 'PreviousValue2', ...
                'Tooltip', 'Previous value of the second parameter (↓)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.stepValue2(-1)));
            obj.UI.Next2 = uibutton(value2Row, 'Text', '▲', 'Tag', 'NextValue2', ...
                'Tooltip', 'Next value of the second parameter (↑)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.stepValue2(1)));
            obj.UI.Value2Row = value2Row;
            suggestRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 48}, plain{:});
            obj.UI.LowestText = uilabel(suggestRow, 'Text', '', 'FontColor', T.Text, 'Tag', 'SuggestionText');
            obj.UI.UseLowest = uibutton(suggestRow, 'Text', 'Use', 'Tag', 'UseLowest', 'Enable', 'off', ...
                'Tooltip', 'Choose this value (a change you can undo)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.useSuggestion("lowest")));

            T.heading(side, 'View');
            metricRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            uilabel(metricRow, 'Text', 'CV error', 'FontColor', T.Text);
            obj.UI.Metric = uidropdown(metricRow, 'Tag', 'ErrorMetric', ...
                'Items', {'1 − balanced accuracy', '1 − accuracy'}, 'ItemsData', {'balanced', 'accuracy'}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setErrorMetric(source.Value)));
            cohortRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            uilabel(cohortRow, 'Text', 'Confusion of', 'FontColor', T.Text);
            items = {'Calibration (CV)'};
            data = {'calibration'};
            if obj.OtherKnown
                items{end+1} = 'Test rows (calibration model)';
                data{end+1} = 'test';
            end
            obj.UI.Cohort = uidropdown(cohortRow, 'Tag', 'ReportCohort', 'Items', items, 'ItemsData', data, ...
                'Enable', matlab.lang.OnOffSwitchState(obj.OtherKnown), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showReport(source.Value)));
            pairRow = uigridlayout(side, [1 4], 'ColumnWidth', {'fit', '1x', 'fit', '1x'}, plain{:});
            obj.UI.PairLabel = uilabel(pairRow, 'Text', 'Classes', 'FontColor', T.Text);
            obj.UI.ClassA = uidropdown(pairRow, 'Tag', 'ClassA', 'Items', {''}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setClassPair(source.Value, obj.ClassPair(2))));
            uilabel(pairRow, 'Text', 'vs', 'FontColor', T.Text);
            obj.UI.ClassB = uidropdown(pairRow, 'Tag', 'ClassB', 'Items', {''}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setClassPair(obj.ClassPair(1), source.Value)));
            uibutton(side, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show every point again (or double-click the plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));

            obj.buildPlots();
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            area = obj.Layout.Plots;
            area.RowHeight = {'1x', 'fit'};
            area.ColumnWidth = {'1x'};
            holder = uipanel(area, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'PlotArea');
            holder.Layout.Row = 1;
            layout = tiledlayout(holder, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Layout.Stack = layout;
            blue = validatecolor(S.DatasetColors.train);
            common = {'HitTest', 'off', 'PickableParts', 'none'};

            % CV curve: fold range, CV error, fit error, the chosen and suggested values.
            ax = nexttile(layout, 1, [1 2]);
            obj.Axes.Curve = styledAxes(ax, "CurvePlot", "Cross-validation");
            % A zoom or pan gives a log axis the ticks of the view.
            ax.XAxis.LimitsChangedFcn = @(~, ~) patworks.app.internal.placeLogTicks(ax);
            obj.Headers.Curve = patworks.app.internal.TileHeader(ax, Title="Cross-validation", Tag="CurvePlot");
            obj.own(obj.Headers.Curve);
            g.FoldRange = line(ax, NaN, NaN, 'Color', [blue 0.35], 'LineWidth', 4, ...
                'Tag', 'FoldRange', common{:});
            g.ErrorCV = line(ax, NaN, NaN, 'Color', blue, 'LineWidth', S.LineWidth, 'Marker', 'o', ...
                'MarkerFaceColor', blue, 'MarkerSize', 5, 'Tag', 'ErrorCV', common{:});
            g.ErrorFit = line(ax, NaN, NaN, 'Color', blue, 'LineWidth', 1, 'LineStyle', '--', ...
                'Tag', 'ErrorFit', common{:});
            g.Chosen = xline(ax, 1, 'Color', T.Selection, 'LineWidth', 1.25, 'Tag', 'Chosen', common{:});
            g.Lowest = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'v', 'MarkerSize', 8, ...
                'Color', T.Selection, 'MarkerFaceColor', T.Selection, 'Tag', 'Lowest', common{:});
            g.Prompt = text(ax, 0.5, 0.5, '', 'Units', 'normalized', 'HorizontalAlignment', 'center', ...
                'FontName', T.FontName, 'FontSize', T.points(T.FontSize), 'Color', T.MutedText, ...
                'BackgroundColor', T.Background, 'Margin', 3, 'Visible', 'off', ...   % no grid lines through it
                'Tag', 'CurvePrompt', 'HandleVisibility', 'off', common{:});
            g.CurveLegend = legend(ax, [g.ErrorCV, g.ErrorFit, g.FoldRange, g.Chosen, g.Lowest], ...
                {'CV error', 'Fit error', 'Fold range', 'Chosen', 'Lowest CV error'}, ...
                'Location', 'northoutside', 'Orientation', 'horizontal', 'Box', 'off', ...
                'AutoUpdate', 'off');
            patworks.plotting.internal.enableInteractiveLegend(g.CurveLegend);
            T.styleLegend(g.CurveLegend, g.CurveLegend.FontSize);
            g.CurveHandles = [g.ErrorCV, g.ErrorFit, g.FoldRange, g.Chosen, g.Lowest];
            % 2-D tuning: the CV error of every pair as cells in the same tile.
            obj.Heatmap = patworks.app.internal.TuningHeatmap(ax);
            obj.own(obj.Heatmap);
            obj.Heatmap.CellClickedFcn = @(i, j) obj.guarded(@() obj.pickCell(i, j));
            obj.Heatmap.ResetFcn = @(picked) obj.guarded(@() obj.onHeatmapDoubleClick(picked));

            % Confusion matrix: one cell per true and assigned class.
            ax = nexttile(layout, 3);
            obj.Axes.Confusion = styledAxes(ax, "ConfusionPlot", "Confusion matrix");
            obj.Headers.Confusion = patworks.app.internal.TileHeader(ax, Title="Confusion matrix", ...
                Tag="ConfusionPlot", InfoLines=2, InfoWidth=patworks.app.internal.TileHeader.HalfWidth);
            obj.own(obj.Headers.Confusion);
            set(ax, 'YDir', 'reverse', 'Box', 'on', 'XGrid', 'off', 'YGrid', 'off');
            g.Cells = image(ax, 'CData', zeros(1, 1, 3), 'Tag', 'ConfusionCells', ...
                'ButtonDownFcn', @(~, ~) obj.onConfusionPress());
            g.CellText = gobjects(0, 1);
            ax.ButtonDownFcn = @(~, ~) obj.onConfusionPress();

            % The model plot: rebuilt when the model, value or classes change.
            % Its legend (every class and cohort, the limits, the selected
            % sample) is wider than its tile: one row under both tiles.
            view = patworks.app.internal.ScatterView(nexttile(layout, 4), Title="Model", ...
                Tag="ModelPlot", MaxLabels=1, FixedHeader=true, LegendLocation="layout");
            obj.Views.ModelView = view;
            obj.Axes.ModelView = view.Axes;
            obj.own(view);
            view.ResetFcn = @() obj.guarded(@() obj.resetView());
            obj.own(listener(view, 'PointsClicked', @(~, data) obj.guarded(@() obj.onPointsClicked(data))));
            obj.Graphics = g;

            % The per-class report under the plots.
            reportArea = uigridlayout(area, [2 1], 'RowHeight', {T.RowHeight, 112}, ...
                'Padding', [0 0 0 0], 'RowSpacing', 2, 'BackgroundColor', T.Background);
            reportArea.Layout.Row = 2;
            obj.UI.ReportArea = reportArea;
            obj.UI.ReportTitle = uilabel(reportArea, 'Text', '', 'Tag', 'ReportTitle', ...
                'FontName', T.FontName, 'FontSize', T.FontSize, 'FontWeight', 'bold', 'FontColor', T.Text);
            obj.UI.Report = uitable(reportArea, 'Tag', 'ReportTable', 'RowName', {}, ...
                'FontSize', T.HeaderFontSize, 'ColumnSortable', false);
        end

        function syncControls(obj)
            state = obj.State;
            view = obj.View;
            entry = view.Entry;
            if ~strcmp(obj.UI.Model.Value, state.Model)
                obj.UI.Model.Value = char(state.Model);
            end
            obj.Form.show(entry.Name, entry.Settings, state.Settings);
            tuning = entry.Tuning;
            grid = state.Grid;
            isLog = tuning.Scale == "log";
            if isLog
                obj.UI.FromLabel.Text = 'log10 from';
            else
                obj.UI.FromLabel.Text = 'From';
            end
            step = 1;
            if isLog
                step = 0.5;
            end
            set([obj.UI.From, obj.UI.To], 'Step', step);
            if obj.UI.From.Value ~= grid.From
                obj.UI.From.Value = grid.From;
            end
            if obj.UI.To.Value ~= grid.To
                obj.UI.To.Value = grid.To;
            end
            set([obj.UI.Count, obj.UI.CountLabel], 'Visible', matlab.lang.OnOffSwitchState(isLog));
            if isLog && obj.UI.Count.Value ~= grid.Count
                obj.UI.Count.Value = grid.Count;
            end
            items = cellstr(compose("%.4g", view.Grid));
            if ~isequal(obj.UI.Value.Items, items)
                set(obj.UI.Value, 'Items', items, 'ItemsData', 1:numel(view.Grid));
            end
            obj.UI.Value.Value = state.Index;
            obj.UI.ValueLabel.Text = char(tuning.Name);
            obj.UI.Previous.Enable = matlab.lang.OnOffSwitchState(state.Index > 1);
            obj.UI.Next.Enable = matlab.lang.OnOffSwitchState(state.Index < numel(view.Grid));
            obj.syncTuning2(entry, state);
            s = view.Suggestions;
            twoD = ~isnan(view.Value2);
            lowest = "Lowest CV error: run cross-validation first";
            if ~isnan(s.Lowest)
                lowest = "Lowest CV error: " + tuning.Name + " = " + shortNumber(s.Lowest);
            end
            label = lowest;
            if twoD && ~isnan(s.Lowest)
                % Two values only, as in the map's info line: the names of
                % both parameters do not fit in the sidebar (tooltip).
                label = "Lowest CV error: " + shortNumber(s.Lowest) + " × " + shortNumber(s.Lowest2);
                lowest = lowest + ", " + entry.Tuning2.Name + " = " + shortNumber(s.Lowest2);
            end
            obj.UI.LowestText.Text = label;
            tip = "The best cross-validated " + obj.metricName() + ...
                " (the first of ties), as plsdaPathSearch chooses";
            if twoD
                tip = lowest + ": the best cross-validated " + obj.metricName() + ...
                    " (the first of ties, the first value varying fastest)";
            end
            obj.UI.LowestText.Tooltip = tip;
            chosen = ~isnan(s.Lowest) && s.Lowest == view.Value && (~twoD || s.Lowest2 == view.Value2);
            obj.UI.UseLowest.Enable = matlab.lang.OnOffSwitchState(~isnan(s.Lowest) && ~chosen);
            obj.syncRunButton();
            if ~strcmp(obj.UI.Metric.Value, obj.ErrorMetric)
                obj.UI.Metric.Value = char(obj.ErrorMetric);
            end
            if ~strcmp(obj.UI.Cohort.Value, obj.ReportCohort)
                obj.UI.Cohort.Value = char(obj.ReportCohort);
            end
            pairShown = view.Entry.View.Kind ~= "latent";
            names = cellstr(view.Classes);
            if ~isequal(obj.UI.ClassA.Items, names)
                set([obj.UI.ClassA, obj.UI.ClassB], 'Items', names);
            end
            obj.UI.ClassA.Value = char(obj.ClassPair(1));
            obj.UI.ClassB.Value = char(obj.ClassPair(2));
            set([obj.UI.ClassA, obj.UI.ClassB, obj.UI.PairLabel], ...
                'Enable', matlab.lang.OnOffSwitchState(pairShown));
        end

        function syncTuning2(obj, entry, state)
            % The 2-D rows: the switch for a classifier with a second
            % parameter, its grid and its chosen value while it is tuned.
            C = patworks.app.internal.EstimatorCatalogue;
            has = ~isempty(entry.Tuning2);
            on = ~isempty(state.Grid2);
            obj.showRow(obj.UI.Tune2D, has);
            obj.showRow(obj.UI.Grid2Row, on);
            obj.showRow(obj.UI.Value2Row, on);
            if has
                tuning2 = entry.Tuning2;
                available = C.hasTuning2(entry, state.Settings);
                obj.UI.Tune2D.Text = char("2-D: also tune " + tuning2.Name);
                tip = "Cross-validate every pair of " + entry.Tuning.Name + " and " + tuning2.Name + ...
                    " (heatmap; click a cell to choose). The default " + tuning2.Name + ...
                    " grid assumes autoscaled variables (Scale on): around sqrt(number of variables)";
                if ~available
                    tip = tuning2.Name + " acts only with " + tuning2.Requires.Setting + " """ + ...
                        tuning2.Requires.Value + """";
                end
                set(obj.UI.Tune2D, 'Value', on, 'Enable', matlab.lang.OnOffSwitchState(available || on), ...
                    'Tooltip', char(tip));
            end
            if ~on
                return
            end
            grid2 = state.Grid2;
            if obj.UI.From2.Value ~= grid2.From
                obj.UI.From2.Value = grid2.From;
            end
            if obj.UI.To2.Value ~= grid2.To
                obj.UI.To2.Value = grid2.To;
            end
            if obj.UI.Count2.Value ~= grid2.Count
                obj.UI.Count2.Value = grid2.Count;
            end
            values2 = obj.View.Grid2;
            items = cellstr(compose("%.4g", values2));
            if ~isequal(obj.UI.Value2.Items, items)
                set(obj.UI.Value2, 'Items', items, 'ItemsData', 1:numel(values2));
            end
            obj.UI.Value2.Value = state.Index2;
            obj.UI.Value2Label.Text = char(entry.Tuning2.Name);
            obj.UI.Previous2.Enable = matlab.lang.OnOffSwitchState(state.Index2 > 1);
            obj.UI.Next2.Enable = matlab.lang.OnOffSwitchState(state.Index2 < numel(values2));
        end

        function showRow(obj, component, shown)
            % A sidebar row that takes no room while it is hidden.
            T = patworks.app.internal.AppTheme;
            component.Visible = matlab.lang.OnOffSwitchState(shown);
            index = component.Layout.Row;
            if ~isequal(obj.Layout.Sidebar.RowHeight{index}, shown * T.RowHeight)
                obj.Layout.Sidebar.RowHeight{index} = shown * T.RowHeight;
            end
        end

        function syncRunButton(obj)
            T = patworks.app.internal.AppTheme;
            obj.showRunning(obj.IsRunning);
            if obj.IsRunning
                set(obj.UI.Run, 'Text', 'Cancel', 'Tooltip', 'Stop after the current value', ...
                    'FontColor', T.Error);
                return
            end
            set(obj.UI.Run, 'Text', 'Run cross-validation', 'FontColor', T.Text, ...
                'Tooltip', 'Cross-validate every grid value not yet computed (R)');
            info = numel(obj.Splits) + " splits";
            if ~isnan(obj.RunSeconds)
                info = info + sprintf(' · last run %.1f s', obj.RunSeconds);
            end
            obj.UI.RunInfo.Text = char(info);
        end

        function drawCurve(obj)
            % The axis and the curve change only with the model, its
            % settings, the grid or the metric; choosing a value moves the mark.
            % Two tuned parameters: the heatmap instead (drawHeatmap).
            g = obj.Graphics;
            ax = obj.Axes.Curve;
            view = obj.View;
            if ~isnan(view.Value2)
                obj.drawHeatmap();
                return
            end
            if obj.Heatmap.Shown
                obj.Heatmap.hide();
                obj.DrawnCurve = "";
                g.Chosen.Visible = 'on';
            end
            tuning = view.Entry.Tuning;
            grid = view.Grid;
            curve = view.Curve;
            s = view.Suggestions;
            g.Chosen.Value = view.Value;
            key = string(obj.pointKey(obj.State, NaN)) + "|" + ...
                patworks.app.internal.EstimatorCatalogue.gridText(obj.State.Grid) + "|" + ...
                ~isempty(curve) + "|" + obj.ErrorMetric;
            if key ~= obj.DrawnCurve
                obj.DrawnCurve = key;
                drawCurveAxis(ax, tuning, grid);
                obj.setCurveLegend(g.CurveHandles, {'CV error', 'Fit error', ...
                    sprintf('Fold range (%d)', numel(obj.Splits)), 'Chosen', 'Lowest CV error'});
                g = obj.Graphics;
                ax.YLabel.String = "1 − " + obj.metricName();
                if isempty(curve)
                    set([g.ErrorCV, g.ErrorFit, g.FoldRange, g.Lowest], 'XData', NaN, 'YData', NaN);
                    g.Prompt.String = sprintf('Run cross-validation (R) for the %d values of %s', ...
                        numel(grid), tuning.Name);
                    g.Prompt.Visible = 'on';
                    ax.YLimMode = 'manual';
                    ax.YLim = [0 1];
                else
                    g.Prompt.Visible = 'off';
                    values = curve{:, 1};
                    if obj.ErrorMetric == "accuracy"
                        [cvError, fitError] = deal(1 - curve.AccuracyCV, 1 - curve.AccuracyFit);
                        set(g.FoldRange, 'XData', NaN, 'YData', NaN);
                        high = cvError;
                    else
                        [cvError, fitError] = deal(1 - curve.BalancedAccuracyCV, 1 - curve.BalancedAccuracyFit);
                        folds = 1 - curve.FoldBalancedAccuracy;
                        low = min(folds, [], 2);
                        high = max(folds, [], 2);
                        xs = [values, values, nan(size(values))].';
                        ys = [low, high, nan(size(values))].';
                        set(g.FoldRange, 'XData', xs(:), 'YData', ys(:));
                    end
                    set(g.ErrorCV, 'XData', values, 'YData', cvError);
                    set(g.ErrorFit, 'XData', values, 'YData', fitError);
                    set(g.Lowest, 'XData', s.Lowest, 'YData', cvError(values == s.Lowest));
                    ax.YLimMode = 'manual';
                    % No tick at the top, beside the info line.
                    limits = patworks.app.internal.openLimits(0, max([0.045; high; cvError; fitError]), 0.08);
                    ax.YLim = [0, limits(2)];
                end
            end
            subtitle = view.Entry.Name + " · " + numel(obj.Splits) + " splits · not cross-validated yet";
            if ~isempty(curve)
                column = obj.cvColumn();
                subtitle = view.Entry.Name + " · " + numel(obj.Splits) + " splits · CV error " + ...
                    shortNumber(1 - curve.(column)(curve{:, 1} == view.Value)) + " at " + ...
                    tuning.Name + " = " + shortNumber(view.Value);
            end
            obj.Headers.Curve.setInfo(subtitle);
        end

        function drawHeatmap(obj)
            % 2-D tuning: the CV error of every pair as cells, the chosen
            % pair framed, the lowest marked; a click on a cell chooses it.
            g = obj.Graphics;
            view = obj.View;
            entry = view.Entry;
            C = patworks.app.internal.EstimatorCatalogue;
            grid = view.Grid;
            grid2 = view.Grid2;
            curve = view.Curve;
            s = view.Suggestions;
            key = "2-D|" + string(obj.pointKey(obj.State, NaN)) + "|" + C.gridText(obj.State.Grid) + ...
                "|" + C.gridText(obj.State.Grid2) + "|" + ~isempty(curve) + "|" + obj.ErrorMetric;
            if key ~= obj.DrawnCurve
                obj.DrawnCurve = key;
                set([g.ErrorCV, g.ErrorFit, g.FoldRange, g.Lowest], 'XData', NaN, 'YData', NaN);
                g.Chosen.Visible = 'off';
                errors = nan(numel(grid2), numel(grid));
                if isempty(curve)
                    g.Prompt.String = sprintf('Run cross-validation (R) for the %d pairs of %s and %s', ...
                        numel(errors), entry.Tuning.Name, entry.Tuning2.Name);
                    g.Prompt.Visible = 'on';
                else
                    g.Prompt.Visible = 'off';
                    errors = reshape(1 - curve.(obj.cvColumn()), numel(grid), numel(grid2)).';
                end
                obj.Heatmap.show(grid, grid2, errors, struct('X', entry.Tuning.Label, ...
                    'Y', entry.Tuning2.Label, 'Score', "1 − " + obj.metricName() + " (CV)"));
                obj.setCurveLegend([obj.Heatmap.ChosenKey, obj.Heatmap.Best], {'Chosen', 'Lowest CV error'});
            end
            best = [];
            if ~isnan(s.Lowest)
                best = [find(grid == s.Lowest, 1), find(grid2 == s.Lowest2, 1)];
            end
            obj.Heatmap.mark([obj.State.Index, obj.State.Index2], best);
            % The pair as values only (the axes name them), and a note when
            % the lowest pair is on an edge of a grid: widen that grid.
            pair = shortNumber(view.Value) + " × " + shortNumber(view.Value2);
            subtitle = entry.Name + " · " + numel(obj.Splits) + " splits · " + numel(grid) * numel(grid2) + ...
                " pairs, not cross-validated yet";
            if ~isempty(curve)
                at = curve{:, 1} == view.Value & curve{:, 2} == view.Value2;
                subtitle = entry.Name + " · " + numel(obj.Splits) + " splits · CV error " + ...
                    shortNumber(1 - curve.(obj.cvColumn())(at)) + " at " + pair + edgeNote(entry, grid, grid2, s);
            end
            obj.Headers.Curve.setInfo(subtitle);
        end

        function setCurveLegend(obj, handles, labels)
            % The legend of the curve tile names HANDLES: one legend for
            % the life of the window, its entries swapped in place (a new
            % legend costs about a second to build and measure).
            g = obj.Graphics;
            if ~isequal(g.CurveLegend.PlotChildren(:), handles(:))
                g.CurveLegend.PlotChildren = handles;
            end
            g.CurveLegend.String = labels;
        end

        function drawConfusion(obj)
            % Cells coloured by row share (viridis), with the count and the share.
            T = patworks.app.internal.AppTheme;
            g = obj.Graphics;
            ax = obj.Axes.Confusion;
            report = obj.shownReport();
            key = string(obj.pointKey(obj.State, obj.View.Value, obj.View.Value2)) + "|" + obj.ReportCohort + "|" + ...
                obj.View.Reports.CalibrationSource;
            if key == obj.DrawnConfusion
                return
            end
            obj.DrawnConfusion = key;
            counts = report.Counts;
            if report.Mode == "membership"
                % A row may be accepted by several class models: shares of its members.
                truth = obj.View.Truth(obj.shownRows());
                support = sum(truth == reshape(report.RowClasses, 1, []), 1).';
            else
                support = sum(counts, 2);
            end
            columns = report.ColumnClasses;
            keep = true(1, numel(columns));
            if ~any(counts(:, end)) && obj.View.Entry.Kind ~= "membership"
                keep(end) = false;   % no "Not assigned" column for a model that always assigns
            end
            counts = counts(:, keep);
            columns = columns(keep);
            share = counts ./ max(support, 1);
            map = patworks.plotting.internal.colorMap('viridis');
            index = 1 + round(min(max(share, 0), 1) * (size(map, 1) - 1));
            rgb = reshape(map(index, :), [size(share), 3]);
            set(g.Cells, 'CData', rgb, 'XData', [1 size(counts, 2)], 'YData', [1 size(counts, 1)]);
            delete(g.CellText(isgraphics(g.CellText)));
            g.CellText = gobjects(numel(counts), 1);
            k = 0;
            for i = 1:size(counts, 1)
                for j = 1:size(counts, 2)
                    k = k + 1;
                    color = [1 1 1];
                    if share(i, j) > 0.6
                        color = T.Text;
                    end
                    g.CellText(k) = text(ax, j, i, sprintf('%d\n%s', counts(i, j), shareText(share(i, j))), ...
                        'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                        'FontName', T.FontName, 'FontSize', T.points(T.HeaderFontSize), 'Color', color, ...
                        'HitTest', 'off', 'PickableParts', 'none', 'Tag', 'ConfusionText');
                end
            end
            set(ax, 'XLim', [0.5, size(counts, 2) + 0.5], 'YLim', [0.5, size(counts, 1) + 0.5], ...
                'XTick', 1:size(counts, 2), 'YTick', 1:size(counts, 1), ...
                'XTickLabel', cellstr(replace(columns, "Not assigned", "None")), ...
                'YTickLabel', cellstr(report.RowClasses), 'TickLabelInterpreter', 'none', ...
                'XTickLabelRotation', 0);
            ax.XLabel.String = "Assigned class";
            if report.Mode == "membership"
                ax.XLabel.String = "Accepted by class model (a row may count in several)";
            end
            ax.YLabel.String = "True class";
            source = obj.View.Reports.CalibrationSource;
            if obj.ReportCohort == "test" && ~isempty(obj.View.Reports.Test)
                obj.Headers.Confusion.setTitle("Confusion · test rows");
                obj.Headers.Confusion.setInfo("Predicted by the calibration model");
            else
                obj.Headers.Confusion.setTitle("Confusion · calibration (" + source + ")");
                obj.Headers.Confusion.setInfo("Cross-validated predictions");
                if source == "fit"
                    obj.Headers.Confusion.setInfo("Fitted, not cross-validated: run cross-validation");
                end
            end
            obj.Graphics = g;
            obj.drawReport(report);
        end

        function drawReport(obj, report)
            perClass = report.PerClass;
            ratio = @(v) cellstr(replace(compose("%.3f", v), "NaN", "–"));
            cells = [cellstr(perClass.Class), num2cell(perClass.Support), ratio(perClass.Sensitivity), ...
                ratio(perClass.Specificity), ratio(perClass.Precision), ratio(perClass.F1), ...
                ratio(perClass.MCC), num2cell(perClass.NotAssigned)];
            names = {'Class', 'N', 'Sensitivity', 'Specificity', 'Precision', 'F1', 'MCC', 'Not assigned'};
            if report.Mode == "membership"
                cells = [cells, num2cell(perClass.Multiple)];
                names{end+1} = 'Several';
            end
            % Fixed widths of the numbers: at 1024 px every column shows
            % without a horizontal scroll bar (it hid the last class).
            widths = {'1x', 36, 78, 78, 75, 50, 50, 92};
            if report.Mode == "membership"
                widths{end+1} = 58;
            end
            set(obj.UI.Report, 'Data', cells, 'ColumnName', names, 'ColumnWidth', widths);
            % Numbers right-aligned in every numeric column; the table only as
            % tall as its rows (no empty row under the last class).
            removeStyle(obj.UI.Report);
            addStyle(obj.UI.Report, uistyle('HorizontalAlignment', 'right'), 'column', 2:numel(names));
            if isfield(obj.UI, 'ReportArea') && isgraphics(obj.UI.ReportArea)
                % Header and borders 32 px: at 26 the table had a scroll bar.
                obj.UI.ReportArea.RowHeight{2} = min(112, 32 + 22 * size(cells, 1));
            end
            kind = "Per class";
            if report.Mode == "membership"
                kind = "Per class model";
            end
            if report.Mode == "membership"
                % Not the curve's balanced accuracy (strict labels): each class
                % model's acceptance of its own members, averaged.
                heading = sprintf("%s · accuracy %.3f · mean class-model sensitivity %.3f · macro F1 %.3f", ...
                    kind, report.Accuracy, report.BalancedAccuracy, report.MacroF1);
            else
                % MCC is undefined (NaN, shown as –) when every sample is
                % assigned to one class.
                heading = sprintf("%s · accuracy %.3f · balanced %.3f · macro F1 %.3f · MCC %s", kind, ...
                    report.Accuracy, report.BalancedAccuracy, report.MacroF1, ...
                    replace(sprintf("%.3f", report.MCC), "NaN", "–"));
            end
            if report.NumNotAssigned > 0 || report.Mode == "membership"
                heading = heading + sprintf(" · no class %d", report.NumNotAssigned);
            end
            if report.Mode == "membership"
                heading = heading + sprintf(" · several %d", report.NumMultiple);
            end
            obj.UI.ReportTitle.Text = char(heading);
            obj.UI.ReportTitle.Tooltip = char(heading + newline + ...
                "MCC: Matthews correlation coefficient (1 perfect, 0 chance; per class: " + ...
                "the class against all others). – means undefined: a class is never assigned " + ...
                "or never present, or all assignments or all samples are in one class");
            if report.Mode == "membership"
                obj.UI.ReportTitle.Tooltip = char(heading + newline + ...
                    "Each class model on its own: sensitivity = own members accepted, " + ...
                    "specificity = all other samples rejected. The mean class-model sensitivity " + ...
                    "counts a row accepted by its own class and others as accepted; the curve's " + ...
                    "balanced accuracy uses the strict label (one class only)");
            end
        end

        function drawModelView(obj)
            % The model-specific plot; recomputed only when what it shows changes.
            view = obj.View;
            spec = view.Entry.View;
            key = string(obj.pointKey(obj.State, view.Value, view.Value2)) + "|" + strjoin(obj.ClassPair, "|");
            target = obj.Views.ModelView;
            if key ~= obj.DrawnModelView
                obj.DrawnModelView = key;
                target.holdLegend(true);
                % What only the Coomans plot has goes first; it sets its own.
                target.setLimitLines(NaN, NaN, "");
                target.setDiagonal(false);
                target.setAxisScale("linear");
                target.setAxisLimits([], []);
                switch spec.Kind
                    case "coomans"
                        obj.drawCoomans(target);
                    case "latent"
                        obj.drawLatent(target, view, spec);
                    otherwise
                        obj.drawClassScores(target, view, spec);
                end
                target.holdLegend(false);
            end
            rows = zeros(1, 0);
            if obj.Highlighted > 0
                rows = obj.Highlighted;
            end
            target.highlight(rows);
        end

        function drawCoomans(obj, target)
            % The distances of patworks.plot.classScores of the calibration
            % model on every row, drawn in the scatter view.
            c = patworks.plot.internal.coomansData(obj.View.Point.Fitted, obj.FullData, ...
                obj.ClassPair, obj.View.Truth);
            target.setAxisScale(c.Scale);
            target.setAxisLimits(c.AxisLimits, c.AxisLimits);
            if c.Kind == "SIMCA"
                target.setLimitLines(1, 1, "Class limits");
            else
                target.setDiagonal(true, "Class boundary");
            end
            obj.scatterByClass(target, c.Plotted, c.AxisText);
            target.setTitle("Coomans plot · " + obj.ClassPair(1) + " vs " + obj.ClassPair(2));
            % The counts of each region in the subtitle.
            inside = c.Inside;
            if isempty(inside)
                nearer = c.Distances(:, 1) < c.Distances(:, 2);
                counts = sprintf("Nearer %s %d · nearer %s %d", obj.ClassPair(1), nnz(nearer), ...
                    obj.ClassPair(2), nnz(~nearer));
            else
                counts = sprintf("Only %s %d, %s %d · both %d · neither %d", obj.ClassPair(1), ...
                    nnz(inside(:, 1) & ~inside(:, 2)), obj.ClassPair(2), nnz(~inside(:, 1) & inside(:, 2)), ...
                    nnz(all(inside, 2)), nnz(~any(inside, 2)));
            end
            offScale = nnz(any(c.OffScale, 2));
            if offScale > 0
                counts = counts + sprintf(" · %d off scale", offScale);
            end
            target.setInfo(counts);
        end

        function drawLatent(obj, target, view, spec)
            % Scores of the first two components, coloured by true class.
            fitted = view.Point.Fitted;
            scores = zeros(numel(obj.IsCal), 0);
            calScores = asMatrix(obj.callRows(char(spec.Method), fitted, obj.CalInput));
            scores(obj.IsCal, 1:size(calScores, 2)) = calScores;
            if ~isempty(obj.OtherInput)
                scores(~obj.IsCal, :) = asMatrix(obj.callRows(char(spec.Method), fitted, obj.OtherInput));
            end
            if size(scores, 2) >= 2
                xy = scores(:, 1:2);
                labels = spec.Label + [" 1", " 2"];
            else
                xy = [(1:size(scores, 1)).', scores(:, 1)];
                labels = ["Sample (row of the data)", spec.Label + " 1"];
            end
            obj.scatterByClass(target, xy, labels);
            target.setTitle("Scores by true class · " + view.Entry.Name);
            target.setInfo(obj.modelViewNote());
        end

        function drawClassScores(obj, target, view, spec)
            % Two columns of the classifier's class scores (votes, vote shares).
            fitted = view.Point.Fitted;
            values = asMatrix(obj.callRows(char(spec.Method), fitted, obj.CalInput));
            scores = zeros(numel(obj.IsCal), size(values, 2));
            scores(obj.IsCal, :) = values;
            if ~isempty(obj.OtherInput)
                scores(~obj.IsCal, :) = asMatrix(obj.callRows(char(spec.Method), fitted, obj.OtherInput));
            end
            [~, pair] = ismember(obj.ClassPair, view.Classes);
            if size(scores, 2) == numel(view.Classes)
                xy = scores(:, pair);
                labels = spec.Label + " · " + obj.ClassPair;
            else
                xy = [(1:size(scores, 1)).', scores(:, 1)];
                labels = ["Sample (row of the data)", spec.Label];
            end
            obj.scatterByClass(target, xy, labels);
            target.setTitle(view.Entry.Name + " " + lower(spec.Label) + " · " + obj.ClassPair(1) + ...
                " vs " + obj.ClassPair(2));
            target.setInfo(obj.modelViewNote());
        end

        function scatterByClass(obj, target, xy, labels)
            % Every row: its cohort's marker, its true class's colour (grey
            % when unknown), one legend key per class.
            S = patworks.plotting.Style;
            truth = obj.View.Truth;
            classes = unique([obj.View.Classes; truth(~ismissing(truth))], 'stable');
            colors = zeros(numel(truth), 3);
            names = strings(0, 1);
            keys = zeros(0, 3);
            for k = 1:numel(classes)
                rows = truth == classes(k);
                if ~any(rows)
                    continue
                end
                color = patworks.plot.internal.roleStyle(classes(k), k, classes);
                colors(rows, :) = repmat(color, nnz(rows), 1);
                names(end+1, 1) = classes(k); %#ok<AGROW>
                keys(end+1, :) = color; %#ok<AGROW>
            end
            unknown = ismissing(truth);
            if any(unknown)
                grey = validatecolor(S.ReferenceColor);
                colors(unknown, :) = repmat(grey, nnz(unknown), 1);
                names(end+1, 1) = "Class unknown";
                keys(end+1, :) = grey;
            end
            target.setPoints(xy(:, 1), xy(:, 2), obj.Cohort, obj.SampleIDs);
            target.setColors(colors);
            target.setKeys(names, keys);
            target.Axes.XLabel.String = labels(1);
            target.Axes.YLabel.String = labels(2);
        end

        function text = modelViewNote(obj)
            % "Calibration model, every row · test by marker"
            text = "Calibration model, every row · not cross-validated";
            if any(~obj.IsCal)
                text = "Calibration model, every row · " + ...
                    strjoin(unique(lower(obj.Cohort(~obj.IsCal)), 'stable').', "/") + " by marker";
            end
        end

        function onPointsClicked(obj, data)
            % A click on a point names it; a click on empty space clears
            % the mark. Shift+click acts as a click.
            if isempty(data.Indices)
                if obj.Highlighted > 0
                    obj.highlightSample(0);
                end
            else
                obj.highlightSample(data.Indices(1));
            end
        end

        function onConfusionPress(obj)
            point = obj.Axes.Confusion.CurrentPoint(1, 1:2);
            obj.guarded(@() obj.clickCell(max(1, round(point(2))), obj.columnAt(round(point(1)))));
        end

        function column = columnAt(obj, shown)
            % Drawn column SHOWN as a column of the report (the "Not assigned" column may be hidden).
            column = max(1, shown);
            report = obj.shownReport();
            if column > numel(report.Classes)
                column = numel(report.ColumnClasses);
            end
        end

        function onRunPressed(obj)
            if obj.IsRunning
                obj.cancelRun();
            else
                obj.runCrossValidation();
            end
        end

        function onSettingEdited(obj, name, value)
            obj.Form.clearError();
            try
                obj.setSetting(name, value);
            catch problem
                obj.Form.showError(string(problem.message), name, value);
                rethrow(problem);
            end
        end

        function onGrid2Edited(obj)
            obj.setGrid2(obj.UI.From2.Value, obj.UI.To2.Value, obj.UI.Count2.Value);
        end

        function onGridEdited(obj)
            count = NaN;
            if obj.entry().Tuning.Scale == "log"
                count = obj.UI.Count.Value;
            end
            obj.setGrid(obj.UI.From.Value, obj.UI.To.Value, count);
        end

        % ---- text ---------------------------------------------------------

        function text = rowLabel(obj, index)
            % "S017 · row 17 · scan 2 · Test": the shared sample text, then
            % the cohort of a row that is not a calibration row.
            text = obj.Keys.label(index);
            if ~obj.IsCal(index)
                text = text + " · " + obj.Cohort(index);
            end
        end

        function text = sampleText(obj, index)
            % "S017 · row 17 · true A · predicted B (CV)", SIMCA: "accepted by A + B" or "no class".
            view = obj.View;
            source = "";
            if obj.IsCal(index)
                source = " (" + view.CalSource + ")";
            end
            truth = view.Truth(index);
            if ismissing(truth)
                truth = "unknown";
            end
            if isempty(view.Membership)
                predicted = "predicted " + view.Labels(index);
            else
                accepted = reshape(view.Classes(view.Membership(index, :)), 1, []);
                if isempty(accepted)
                    predicted = "no class";
                else
                    predicted = "accepted by " + strjoin(accepted, " + ");
                end
            end
            text = obj.rowLabel(index) + " · true " + truth + ...
                " · " + predicted + source;
        end

        function text = dataSummary(obj)
            text = nnz(obj.IsCal) + " calibration";
            if any(~obj.IsCal)
                text = text + " + " + nnz(~obj.IsCal) + " " + ...
                    strjoin(lower(unique(obj.Cohort(~obj.IsCal), 'stable')).', "/");
            end
            text = text + " · " + obj.DataContext.NumClasses + " classes · " + ...
                obj.DataContext.NumVariables + " variables";
            if strlength(obj.DataName) > 0
                text = obj.DataName + "  ·  " + text;
            end
        end

        function text = inputSummary(obj)
            recipe = "Recipe: none";
            if ~isempty(obj.Recipe)
                names = cellfun(@(s) string(regexprep(class(s), '^.*\.', '')), obj.Recipe.Steps);
                recipe = "Recipe: " + strjoin(names, " → ") + " (refitted in every fold)";
            end
            splits = numel(obj.Splits) + " splits (given)";
            if ~obj.SplitsGiven
                splits = obj.DefaultDesign.Label + " (default)";
            end
            classes = unique(obj.YCal);
            text = "Classes: " + strjoin(classes.', ", ") + newline + recipe + newline + "CV: " + splits;
        end
    end
end

% ---- local functions -----------------------------------------------------

function ax = styledAxes(ax, tag, heading)
    T = patworks.app.internal.AppTheme;
    hold(ax, 'on');
    T.styleAxes(ax, "scatter");
    ax.Tag = tag;
    ax.TitleHorizontalAlignment = 'left';
    set(ax.Title, 'String', heading, 'FontSize', T.points(T.FontSize), 'FontWeight', 'bold', 'Color', T.Text);
    % A blank subtitle from the start, not '', and outside legends without
    % a fixed NumColumns: a window opened directly at 1024x768 sometimes
    % kept a title area a line too tall (a gap between the title and the
    % subtitle of the CV curve) that a resize removed; the other windows,
    % whose outside legends have neither, never did.
    set(ax.Subtitle, 'String', ' ', 'FontSize', T.points(T.HeaderFontSize - 1), 'FontWeight', 'normal', ...
        'Color', T.MutedText);
    patworks.app.internal.nativeNavigation(ax);   % MATLAB's toolbar and default zoom and pan
end

function drawCurveAxis(ax, tuning, grid)
    % Scale, ticks, limits and label of the CV curve for a grid.
    if tuning.Scale == "log"
        ax.XScale = 'log';
        ax.XLim = [grid(1) / 10^0.25, grid(end) * 10^0.25];
        patworks.app.internal.placeLogTicks(ax);
    else
        ax.XScale = 'linear';
        ax.XTickLabelMode = 'auto';
        ax.XLim = [grid(1) - 0.5, grid(end) + 0.5];
        ax.XTick = grid(unique(round(linspace(1, numel(grid), min(numel(grid), 15)))));
    end
    ax.XLabel.String = tuning.Label;
end

function text = edgeNote(entry, grid, grid2, s)
    % " · lowest on the edge: Gamma high" when the lowest pair lies at an
    % end of a grid (the best value may lie beyond it), else "".
    text = "";
    if isnan(s.Lowest)
        return
    end
    names = [entry.Tuning.Name, entry.Tuning2.Name];
    at = [find(grid == s.Lowest, 1), find(grid2 == s.Lowest2, 1)];
    counts = [numel(grid), numel(grid2)];
    ends = strings(1, 0);
    for k = 1:2
        if at(k) == counts(k)
            ends(end+1) = names(k) + " high"; %#ok<AGROW>
        elseif at(k) == 1
            ends(end+1) = names(k) + " low"; %#ok<AGROW>
        end
    end
    if ~isempty(ends)
        text = " · lowest on the edge: " + strjoin(ends, ", ");
    end
end

function index = gridIndex(grid, value, name, gridText)
    % The position of VALUE in GRID (patworks:app:NotInGrid when it is not a grid value).
    index = find(abs(grid - value) <= 1e-9 * max(1, abs(value)), 1);
    if isempty(index)
        error('patworks:app:NotInGrid', '%s = %g is not a value of the grid (%s).', name, value, gridText);
    end
end

function index = nearestIndex(values, target, scale)
    % The grid position nearest TARGET (on a log scale for "log").
    if scale == "log"
        [~, index] = min(abs(log10(values) - log10(target)));
    else
        [~, index] = min(abs(values - target));
    end
end

function value = normalizeSetting(spec, value)
    switch spec.Kind
        case "choice"
            if ~(ischar(value) || isstring(value)) || ~isscalar(string(value)) || ...
                    ~ismember(string(value), spec.Choices)
                error('patworks:app:OptionValue', '%s must be one of: %s.', spec.Name, ...
                    strjoin(spec.Choices, ", "));
            end
            value = string(value);
        case "flag"
            if ~(islogical(value) || isnumeric(value)) || ~isscalar(value)
                error('patworks:app:OptionValue', '%s must be true or false.', spec.Name);
            end
            value = logical(value);
        otherwise
            if ~isnumeric(value) || ~isscalar(value) || ~isreal(value) || ~isfinite(value) || ...
                    value < spec.Limits(1) || value > spec.Limits(2)
                error('patworks:app:OptionValue', '%s must be one number from %g to %g.', ...
                    spec.Name, spec.Limits(1), spec.Limits(2));
            end
            value = double(value);
    end
end

function labels = classText(labels)
    % Class labels as a string column; missing stays missing.
    if ~(isnumeric(labels) || islogical(labels) || isstring(labels) || iscellstr(labels) || ...
            iscategorical(labels) || ischar(labels))
        error('patworks:app:ClassLabels', ...
            'Class labels must be numbers, logicals, strings, cell strings or categoricals.');
    end
    labels = reshape(string(labels), [], 1);
end

function values = asMatrix(values)
    if isa(values, 'patworks.SpectralData')
        values = values.X;
    end
    values = double(values);
end

function text = shareText(share)
    % "97 %"; a share that is not exactly 0 or 1 never reads 0 % or 100 %.
    percent = 100 * share;
    whole = round(percent);   % decides at a tie too, unlike '%.0f'
    if percent > 0 && whole == 0
        text = "<1 %";
    elseif percent < 100 && whole == 100
        text = ">99 %";
    else
        text = string(sprintf('%d %%', whole));
    end
end

function text = shortNumber(value)
    % Four significant digits, without trailing zeros: 0.4123, 12, 1e+04.
    if isnan(value)
        text = "–";
    else
        text = string(sprintf('%.4g', value));
    end
end

function refill(cache, fields, keyField, valueField)
    % Put the cached results of a Restore back into the containers.Map CACHE.
    if ~isfield(fields, keyField) || ~isfield(fields, valueField)
        return
    end
    names = fields.(keyField);
    values = fields.(valueField);
    for k = 1:min(numel(names), numel(values))
        cache(char(names{k})) = values{k};
    end
end
