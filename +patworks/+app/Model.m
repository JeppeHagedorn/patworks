classdef Model < patworks.app.internal.AppWindow
    %Model - Choose a regression model and its tuning value by cross-validation
    %   APP = patworks.app.Model(D) opens a window on a patworks.SpectralData
    %   D. Choose a model (PLS, PCR, LS-SVM, k-NN, ...) and its settings,
    %   press Run cross-validation to get the cross-validated error (RMSECV)
    %   for every value of its main tuning parameter (the number of
    %   components for PLS), and pick the value. The window shows the CV
    %   curve, predicted against reference values and the residuals. "Use
    %   model" hands back the unfitted Pipeline (recipe + model), the
    %   Pipeline fitted on the calibration rows and the CV result.
    %
    %   The model is fitted on the rows with Role "calibration" only. Rows
    %   with another role (test, validation, ...) are predicted by the model
    %   fitted on the calibration rows and drawn as cohorts of their own;
    %   nothing is fitted on them. Cross-validation refits the whole Pipeline,
    %   the preprocessing recipe included, in every training fold
    %   (patworks.modelSelection.crossValidate), so the RMSECV is free of
    %   leakage.
    %
    %   APP = patworks.app.Model() opens the bundled beer data (40
    %   calibration and 20 test spectra).
    %
    %   APP = patworks.app.Model(X, Y, Name=Value) takes calibration spectra
    %   X (samples in rows) and their reference values Y.
    %
    %   R = patworks.app.Model.pick(D, ...) opens the window and waits: R is
    %   result(APP) when you press "Use model", [] when you close the window.
    %
    %   Options:
    %       Response     - SpectralData only: the response to model, by
    %                      number or name (default 1)
    %       Curation     - SpectralData only: the patworks.Curation that
    %                      made D from its original (D = apply(C,
    %                      original)), e.g. from patworks.app.Data. It only
    %                      names the scans: "scan 2" counts over the
    %                      original data, as patworks.Curation does. D is
    %                      still the data modelled (default: none)
    %       Recipe       - an unfitted patworks.Pipeline of preprocessing
    %                      (and selection) steps, e.g. result(...).Recipe of
    %                      patworks.app.Preprocessing; default none. It is
    %                      refitted in every training fold
    %       Splits       - the CV design, a makeSplits struct array over the
    %                      calibration rows (default: venetian blinds, 5
    %                      splits, the scans of a repeated SampleID kept
    %                      together; the makeSplits call is in the code)
    %       Estimator    - the model to start with, by catalogue name
    %                      (default "PLS"; see
    %                      patworks.app.Model.catalogue())
    %       Axis, Test, TestY - with a matrix X only: one coordinate per
    %                      variable, test spectra and their reference values
    %       VariableName - name of the data in the generated code (default:
    %                      the name of the variable you passed, else data,
    %                      cal or Xcal); a matrix Y is named after its
    %                      variable too (else ycal)
    %       YName        - name of the response vector Y in the generated
    %                      code (default: the name of the variable you
    %                      passed, else ycal); pick passes it on
    %       Restore      - result(APP).Restore of an earlier Model window:
    %                      reopen as it was (its CV runs reused when the
    %                      inputs are the same)
    %       Title, Position, Visible - as for every app window
    %
    %   Methods:
    %       setModel(APP, NAME)            - another model (its default
    %                                        settings and grid)
    %       setSetting(APP, NAME, VALUE)   - one setting of the model
    %       setGrid(APP, FROM, TO, COUNT)  - the grid of the tuning parameter:
    %                                        FROM:TO for integers, COUNT values
    %                                        from 10^FROM to 10^TO for "log"
    %       setValue(APP, VALUE)           - the chosen tuning value (a grid value)
    %       setValue(APP, VALUE, VALUE2)   - the chosen pair (2-D tuning)
    %       stepValue(APP, OFFSET)         - the previous (-1) or next (+1)
    %                                        grid value (← →)
    %       setTuning2D(APP, TF)           - also tune the model's second
    %                                        parameter (LS-SVM rbf: Gamma ×
    %                                        KernelScale), every pair of two
    %                                        grids; false: back to one
    %       setGrid2(APP, FROM, TO, COUNT) - the grid of the second parameter
    %       stepValue2(APP, OFFSET)        - previous or next value of the
    %                                        second parameter (↓ ↑)
    %       runCrossValidation(APP)        - cross-validate every grid value
    %                                        not yet computed (R)
    %       cancelRun(APP)                 - stop a run after the current value
    %       useSuggestion(APP, RULE)       - choose the value an aid suggests:
    %                                        "lowest" or "vanDerVoet"
    %       highlightSample(APP, K)        - mark row K in the plots and name
    %                                        it (0 = none; a click does it)
    %       residualsAgainst(APP, WHAT)    - "reference" or "sample"
    %       resetView(APP)                 - every point visible again
    %       result(APP), generateCode(APP), commit(APP), undo, redo, close
    %       patworks.app.Model.catalogue() - table of the models offered
    %
    %   Properties:
    %       ModelName, Settings, Grid (the tuning values), Value (the chosen
    %       one), TuningName, Curve (table, [] before a run), Suggestions,
    %       Tuning2D, Grid2, Value2, TuningName2 (the second parameter),
    %       Highlighted, IsRunning, RunSeconds, Timings, Status, IsDirty
    %
    %   Notes:
    %       Nothing is chosen for you: the curve marks the lowest RMSECV and,
    %       for component counts, the value of van der Voet's randomisation
    %       test (patworks.metrics.randomizationTest, the fewest components
    %       whose CV errors are not significantly larger, p >= 0.05; when
    %       the calibration SampleIDs repeat, Groups=SampleID, so the
    %       replicate scans of a specimen count as one unit); "Use"
    %       beside a suggestion sets it, as a change you can undo.
    %       2-D tuning (setTuning2D, models with a second parameter: LS-SVM
    %       with the rbf kernel tunes KernelScale beside Gamma)
    %       cross-validates every pair of the two grids and shows the
    %       RMSECV as a heatmap; a click on a cell chooses that pair. The
    %       Curve then has one row per pair (the first value varying
    %       fastest) and the lowest RMSECV is the only aid.
    %       Each grid value is cross-validated once and kept: changing the
    %       chosen value, undo and redo, and going back to settings that were
    %       run are instant. Copy as code gives the script that reproduces
    %       result(APP) exactly. Guide: docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       app = patworks.app.Model(d, Visible="off");
    %       runCrossValidation(app);
    %       setValue(app, 4);
    %       r = result(app);       % Model, Fitted, CV, Curve, Test
    %       disp(generateCode(app))
    %       close(app)
    %
    %   See also patworks.modelSelection.crossValidate,
    %       patworks.modelSelection.makeSplits, patworks.app.Preprocessing

    properties (Dependent, SetAccess = private)
        ModelName    % Name of the model in the catalogue ("PLS")
        Settings     % Struct of the model's settings
        Grid         % Tuning values cross-validated (row)
        Value        % The chosen tuning value
        TuningName   % Name of the tuning parameter ("NumComponents")
        Curve        % Table: tuning value, RMSECV, RMSEC, FoldRMSE ([] before a run)
        Suggestions  % Struct: Lowest, Lowest2, VanDerVoet (NaN when not available)
        Tuning2D     % Two parameters are tuned (every pair of Grid and Grid2)
        Grid2        % Values of the second parameter ([] with one)
        Value2       % The chosen value of the second parameter (NaN with one)
        TuningName2  % Name of the model's second parameter ("" when it has none)
    end

    properties (SetAccess = private)
        Highlighted (1,1) double = 0        % Marked row (0 = none)
        IsRunning (1,1) logical = false     % A cross-validation run is in progress
        RunSeconds (1,1) double = NaN       % Duration of the last run
        ResidualAxis (1,1) string = "reference"   % Residuals against "reference" or "sample"
    end

    properties (Constant)
        VanDerVoetAlpha = 0.05   % Significance level of the van der Voet suggestion
    end

    properties (SetAccess = private, Hidden)
        Axes = struct('Curve', [], 'Predicted', [], 'Residuals', [])   % The three plots
        Views = struct('Predicted', [], 'Residuals', [])   % ScatterView of the two sample plots
        Headers = struct('Curve', [])      % TileHeader of the CV curve (title and info line)
        Graphics = struct()      % Lines and marks of the CV curve
        Heatmap = []             % TuningHeatmap of 2-D tuning (in the CV curve's tile)
    end

    properties (Hidden)
        ProgressFcn = []         % FCN(APP, K, COUNT) after each grid value of a run (tests)
    end

    properties (Access = private)
        CalInput                 % Calibration data as the code uses it
        OtherInput = []          % Other rows (SpectralData or Test matrix), or []
        OtherRoles = strings(1, 0)
        YCal                     % Calibration reference values (column)
        YOther = zeros(0, 1)     % Reference values of the other rows (NaN when unknown)
        IsCal (:,1) logical = false(0, 1)   % Drawn row is a calibration row
        Cohort (:,1) string = strings(0, 1) % Cohort of each row
        SampleIDs (:,1) string = strings(0, 1)
        Keys = patworks.app.internal.SampleSelection()   % Row, SampleID and scan of every row (labels)
        Bundled (1,1) logical = false     % Opened with no data: the bundled data set
        StampCache (1,1) string = ""     % inputStamp, computed once (the inputs never change)
        InputKind (1,1) string = "matrix"   % "data", "matrix" or "matrix+axis"
        MetaArgs = {}            % {'Metadata', context} for matrix+axis
        AxisValues = []
        ResponseIndex (1,1) double = 1
        ResponseLabel (1,1) string = "y"
        ResponseUnits (1,1) string = ""
        DataName (1,1) string = ""
        VariableName (1,1) string = ""
        YName (1,1) string = ""
        Recipe = []              % Unfitted Pipeline of preprocessing, or []
        Splits                   % The CV design
        SplitsGiven (1,1) logical = false
        DefaultDesign = []                  % defaultSplits design when no Splits are given
        DataContext = struct('NumTrain', 0, 'NumVariables', 0)
        Points                   % containers.Map: point key -> Fitted, CalPredicted, RMSEC, CV, TestPredicted
        SuggestionCache          % containers.Map: curve key -> suggestions
        PendingCV                % containers.Map: point key -> CV from a shared PLS path, not yet used
        CancelRequested (1,1) logical = false
        View = struct()          % What draw shows (computed by apply)
        UI = struct()
        Form = []
        DrawnCurve (1,1) string = ""     % Model, settings and grid behind the drawn curve
        PendingPick = []         % The last heatmap click's pick: struct(Mark, After), withdrawn by a double-click
    end

    methods
        function obj = Model(data, y, options)
            arguments
                data = []
                y = []
                options.Response {mustBeScalarOrEmpty} = 1
                options.Recipe {mustBeScalarOrEmpty} = []
                options.Curation (1,1) {mustBeA(options.Curation, 'patworks.Curation')} = patworks.Curation()
                options.Splits {mustBeA(options.Splits, ["struct", "double"])} = []
                options.Estimator {mustBeTextScalar} = "PLS"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Test {mustBeNumeric, mustBeReal} = []
                options.TestY {mustBeNumeric, mustBeReal} = []
                options.VariableName {mustBeTextScalar} = ""
                options.YName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Model"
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
            obj.YName = string(options.YName);
            if strlength(obj.YName) == 0 && nargin >= 2
                try
                    obj.YName = string(inputname(2));
                catch
                    % An expression: ycal.
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.Points = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.SuggestionCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.PendingCV = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.readData(data, y, options);
            obj.readRecipe(options.Recipe);
            obj.readSplits(options.Splits);
            entry = patworks.app.internal.EstimatorCatalogue.lookup(options.Estimator, "regression");
            candidate = obj.startState(entry);
            if ~obj.useRestore(options.Restore)
                obj.apply(candidate);
                obj.State = candidate;
            end

            obj.buildWindow(string(options.Title), PrimaryText="Use model", HelpTopic="APPS", ...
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

        % ---- decisions (undo) ---------------------------------------------

        function setModel(obj, name)
            %setModel - Switch to another model of the catalogue
            %   setModel(APP, NAME) chooses the model NAME (see catalogue)
            %   with its default settings, its default grid and the grid
            %   value nearest its usual start. Undo brings the previous
            %   model back with its settings.
            %
            %   See also setSetting, catalogue
            arguments
                obj (1,1) patworks.app.Model
                name {mustBeTextScalar}
            end
            obj.requireWindow();
            entry = patworks.app.internal.EstimatorCatalogue.lookup(name, "regression");
            if entry.Name == obj.State.Model
                return
            end
            obj.transact("Model → " + entry.Name, obj.startState(entry));
        end

        function setSetting(obj, name, value)
            %setSetting - Change one setting of the model
            %   setSetting(APP, NAME, VALUE) sets option NAME (see the
            %   Settings property) to VALUE. Results cross-validated for
            %   other settings are kept for when you go back to them.
            arguments
                obj (1,1) patworks.app.Model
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
            spec = specs(match);
            value = normalizeSetting(spec, value);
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
            %   (a component or neighbour count). For a parameter on a log
            %   scale, setGrid(APP, FROM, TO, COUNT) takes COUNT values from
            %   10^FROM to 10^TO (logspace). The chosen value moves to the
            %   nearest value of the new grid.
            arguments
                obj (1,1) patworks.app.Model
                from (1,1) double {mustBeReal, mustBeFinite}
                to (1,1) double {mustBeReal, mustBeFinite}
                count (1,1) double = NaN
            end
            obj.requireWindow();
            entry = obj.entry();
            tuning = entry.Tuning;
            limits = tuning.Limits;
            grid = obj.State.Grid;
            if tuning.Scale == "log"
                if isnan(count)
                    count = grid.Count;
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
            candidate.Index = nearestIndex(patworks.app.internal.EstimatorCatalogue.gridValues(candidate.Grid), ...
                obj.Value, tuning.Scale);
            obj.transact("Grid → " + patworks.app.internal.EstimatorCatalogue.gridText(candidate.Grid), candidate);
        end

        function setValue(obj, value, value2)
            %setValue - Choose the tuning value (one of the grid values)
            %   setValue(APP, VALUE) chooses VALUE, which must be a value
            %   of the grid (patworks:app:NotInGrid). After a run nothing
            %   is computed again: the cross-validated predictions of every
            %   grid value are kept. With 2-D tuning, setValue(APP, VALUE,
            %   VALUE2) chooses the pair (VALUE2 a value of Grid2); without
            %   VALUE2 the second value stays.
            arguments
                obj (1,1) patworks.app.Model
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
                obj (1,1) patworks.app.Model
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
                obj (1,1) patworks.app.Model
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
            %setTuning2D - Tune the model's second parameter too (every pair of two grids)
            %   setTuning2D(APP, true) cross-validates the second tuning
            %   parameter of the model (TuningName2; LS-SVM with the rbf
            %   kernel: KernelScale) together with the first, over every
            %   pair of Grid and Grid2 (setGrid2; its default runs one
            %   decade either side of sqrt(number of variables), where the
            %   "auto" median heuristic lands for autoscaled data). The
            %   chosen second value starts in the middle of its grid.
            %   setTuning2D(APP, false) goes back to one parameter (the
            %   option at its default). Models with one parameter, or whose
            %   settings leave the second one without effect (a linear
            %   kernel), refuse true (patworks:app:NoTuning2D).
            arguments
                obj (1,1) patworks.app.Model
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
                obj (1,1) patworks.app.Model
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
            %useSuggestion - Choose the value an aid suggests
            %   useSuggestion(APP, "lowest") chooses the grid value with the
            %   lowest RMSECV; useSuggestion(APP, "vanDerVoet") the value of
            %   van der Voet's test (models with component counts). Both
            %   need a run (patworks:app:NoSuggestion).
            arguments
                obj (1,1) patworks.app.Model
                rule {mustBeTextScalar, mustBeMember(rule, ["lowest", "vanDerVoet"])}
            end
            obj.requireWindow();
            suggestions = obj.Suggestions;
            field = "Lowest";
            if string(rule) == "vanDerVoet"
                field = "VanDerVoet";
            end
            if isnan(suggestions.(field))
                error('patworks:app:NoSuggestion', ...
                    'No %s suggestion: run cross-validation first (or the model has none).', rule);
            end
            if field == "Lowest" && obj.Tuning2D
                obj.setValue(suggestions.Lowest, suggestions.Lowest2);
                return
            end
            obj.setValue(suggestions.(field));
        end

        % ---- runs and view ---------------------------------------------

        function runCrossValidation(obj)
            %runCrossValidation - Cross-validate every grid value not yet computed
            %   runCrossValidation(APP) runs patworks.modelSelection.crossValidate
            %   of the Pipeline (recipe + model) at each grid value of the
            %   tuning parameter on the splits, and fits it on all
            %   calibration rows (RMSEC). Values already computed for these
            %   settings are not run again. The status bar shows the
            %   progress; cancelRun (or the Cancel button) stops after the
            %   current value and keeps what was computed. The time of the
            %   run is shown in the curve's subtitle (RunSeconds). For PLS
            %   tuned over NumComponents the values are first
            %   cross-validated together, one fit per fold at the largest
            %   count, with the same results (the status shows the fold); a
            %   cancel during that stops after the current fold and the
            %   first value then finishes on its own.
            arguments
                obj (1,1) patworks.app.Model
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
            obj.sharedPathCV(state, values(missing), values2(missing));
            for k = missing
                % A cancel during the shared paths still lets the current
                % (first) value finish on its own crossValidate.
                if (obj.CancelRequested && done > 0) || obj.IsClosed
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
                obj (1,1) patworks.app.Model
            end
            if obj.IsRunning
                obj.CancelRequested = true;
                obj.setStatus("Cancelling after the current value …");
            end
        end

        function highlightSample(obj, index)
            %highlightSample - Mark one sample in the plots and name it
            %   highlightSample(APP, K) rings row K (a row of the data; for a
            %   matrix the calibration rows, then the Test rows) in the
            %   predicted and residual plots and names it in the status bar.
            %   K = 0 clears the mark (Esc). Not a change: undo skips it.
            arguments
                obj (1,1) patworks.app.Model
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

        function residualsAgainst(obj, what)
            %residualsAgainst - Draw the residuals against the reference value or the sample
            arguments
                obj (1,1) patworks.app.Model
                what {mustBeTextScalar, mustBeMember(what, ["reference", "sample"])}
            end
            obj.requireWindow();
            obj.ResidualAxis = string(what);
            obj.refreshView("Residuals against " + obj.ResidualAxis, 0, obj.SelectBudgetMs);
        end

        function resetView(obj)
            %resetView - Show every point again after zooming
            arguments
                obj (1,1) patworks.app.Model
            end
            obj.requireWindow();
            if obj.hasWindow()
                obj.Views.Predicted.resetView();
                obj.Views.Residuals.resetView();
                if obj.Heatmap.Shown
                    obj.Heatmap.resetView();
                else
                    obj.Axes.Curve.YLimMode = 'auto';
                end
            end
        end

        % ---- result -----------------------------------------------------

        function value = result(obj)
            %RESULT - The chosen model, fitted on the calibration rows, and its CV
            %   R = RESULT(APP) returns a struct with
            %       Model     - the unfitted patworks.Pipeline: the recipe
            %                   steps and the model with the chosen value
            %       Fitted    - fit(Model, CAL, Y)
            %       CV        - crossValidate(Model, CAL, Y, Splits=...) ([]
            %                   before the chosen value is cross-validated)
            %       Curve     - table over the grid: the tuning value,
            %                   RMSECV, RMSEC and FoldRMSE (one column per
            %                   fold); [] until every grid value is run.
            %                   With 2-D tuning one row per pair: both
            %                   tuning values, then the same columns
            %       TestPredicted - predict(Fitted, TEST) of the rows that are
            %                   not calibration ([] when there are none)
            %       Response  - the column of Y modelled (1 for a vector Y)
            %       Splits    - the CV splits over the calibration rows
            %       CVOptions - the crossValidate options of every CV run:
            %                   Scoring "rmse", NJobs 1, Seed 2300 (its
            %                   default), besides Splits=Splits
            %       Restore   - reopens the window as it is (Restore=)
            %   All but Restore are identical (isequal) to model, fitted,
            %   cv, curve, testPredicted, response, splits and cvOptions of
            %   generateCode(APP).
            %
            %   See also generateCode, commit
            arguments
                obj (1,1) patworks.app.Model
            end
            state = obj.State;
            value2 = obj.chosen2(state);
            point = obj.pointAt(state, obj.Value, value2);
            value = struct('Model', obj.makeModel(state, obj.Value, value2), 'Fitted', point.Fitted, ...
                'CV', point.CV, 'Curve', obj.curveFor(state), 'TestPredicted', []);
            if ~isempty(obj.OtherInput)
                point = obj.withTestPrediction(obj.pointKey(state, obj.Value, value2), point);
                value.TestPredicted = point.TestPredicted;
            end
            value.Response = obj.ResponseIndex;
            value.Splits = obj.Splits;
            value.CVOptions = struct('Scoring', "rmse", 'NJobs', 1, 'Seed', 2300);
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The model, its fit and its cross-validation as a script
            %   CODE = generateCode(APP) uses only public API. It reads the
            %   data you passed (see VariableName), recipe (the Recipe you
            %   passed) and splits (the Splits you passed; otherwise they
            %   are made with makeSplits), and defines makeModel, grid
            %   (and grid2 with 2-D tuning), curve (after a run), model,
            %   fitted, cv and testPredicted, identical to result(APP).
            %
            %   See also result
            arguments
                obj (1,1) patworks.app.Model
            end
            C = patworks.app.internal.EstimatorCatalogue;
            state = obj.State;
            entry = obj.entry();
            tuning = entry.Tuning.Name;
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
            cvCall = "patworks.modelSelection.crossValidate(%s, " + calName + ", y, ...";
            cvArgs = "    Splits=splits, Scoring=""rmse"", NJobs=1" + meta + ");";
            if twoD
                tuning2 = entry.Tuning2.Name;
                lines(end+1) = "grid2 = " + C.gridText(state.Grid2) + ";   % " + tuning2;
                if ~isempty(obj.curveFor(state))
                    count = count * numel(obj.Grid2);
                    folds = numel(obj.Splits);
                    lines = [lines, "", ...
                        "% Cross-validated error over every pair of the two grids", ...
                        "[first, second] = ndgrid(grid, grid2);", ...
                        "curve = table(first(:), second(:), nan(" + count + ", 1), nan(" + count + ", 1), ...", ...
                        "    nan(" + count + ", " + folds + "), VariableNames=[""" + tuning + """ """ + ...
                            tuning2 + """ ""RMSECV"" ""RMSEC"" ""FoldRMSE""]);", ...
                        "for k = 1:height(curve)", ...
                        "    candidate = makeModel(first(k), second(k));", ...
                        "    cvk = " + sprintf(cvCall, "candidate"), ...
                        "    " + cvArgs, ...
                        "    curve.RMSECV(k) = cvk.Score;", ...
                        "    curve.FoldRMSE(k, :) = cvk.FoldScores.';", ...
                        "    calFit = fit(candidate, " + calName + ", y" + meta + ");", ...
                        "    curve.RMSEC(k) = patworks.metrics.rmse(y, predict(calFit, " + calName + meta + "));", ...
                        "end"];
                end
            elseif ~isempty(obj.curveFor(state))
                folds = numel(obj.Splits);
                lines = [lines, "", ...
                    "% Cross-validated error over the grid", ...
                    "curve = table(grid(:), nan(" + count + ", 1), nan(" + count + ", 1), ...", ...
                    "    nan(" + count + ", " + folds + "), VariableNames=[""" + tuning + ...
                        """ ""RMSECV"" ""RMSEC"" ""FoldRMSE""]);", ...
                    "for k = 1:numel(grid)", ...
                    "    candidate = makeModel(grid(k));", ...
                    "    cvk = " + sprintf(cvCall, "candidate"), ...
                    "    " + cvArgs, ...
                    "    curve.RMSECV(k) = cvk.Score;", ...
                    "    curve.FoldRMSE(k, :) = cvk.FoldScores.';", ...
                    "    calFit = fit(candidate, " + calName + ", y" + meta + ");", ...
                    "    curve.RMSEC(k) = patworks.metrics.rmse(y, predict(calFit, " + calName + meta + "));", ...
                    "end"];
            end
            chosen = "% The chosen model: " + tuning + " = " + shortNumber(obj.Value);
            make = "model = makeModel(grid(" + state.Index + "));";
            if twoD
                chosen = chosen + ", " + tuning2 + " = " + shortNumber(obj.Value2);
                make = "model = makeModel(grid(" + state.Index + "), grid2(" + state.Index2 + "));";
            end
            lines = [lines, "", chosen, make, ...
                "fitted = fit(model, " + calName + ", y" + meta + ");"];
            if obj.hasCV(state, obj.Value, obj.Value2)
                lines = [lines, "cv = " + sprintf(cvCall, "model"), cvArgs];
            end
            if strlength(testName) > 0
                lines(end+1) = "testPredicted = predict(fitted, " + testName + meta + ");";
            end
            lines = [lines, "", ...
                "% Handed back with the model: the response, and the CV options above (Seed: the default)", ...
                "response = " + obj.ResponseIndex + ";", ...
                "cvOptions = struct('Scoring', ""rmse"", 'NJobs', 1, 'Seed', 2300);"];
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the model you hand back
            %   R = patworks.app.Model.pick(D, ...) opens the window like
            %   patworks.app.Model(D, ...) and waits. R is result(APP) when
            %   you press "Use model" and [] when you close the window.
            %
            %   See also result, commit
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
            args = patworks.app.internal.AppWindow.pickArguments(varargin, name, "YName", second);
            app = patworks.app.Model(args{:});
            value = app.waitForResult();
        end

        function models = catalogue()
            %CATALOGUE - Table of the models the window offers
            %   T = patworks.app.Model.catalogue() returns one row per
            %   model: Name, Class, Description, Tuning (the parameter on
            %   the CV curve) and Settings (the other options shown).
            list = patworks.app.internal.EstimatorCatalogue.entries("regression");
            count = numel(list);
            [tuning, settings] = deal(strings(count, 1));
            for k = 1:count
                tuning(k) = list(k).Tuning.Name;
                if ~isempty(list(k).Settings)
                    settings(k) = strjoin([list(k).Settings.Name], ", ");
                end
            end
            models = table([list.Name].', [list.Class].', [list.Description].', tuning, settings, ...
                'VariableNames', {'Name', 'Class', 'Description', 'Tuning', 'Settings'});
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Fit (or find) the model at the chosen value; compute what draw shows.
            if obj.IsRunning
                error('patworks:app:Running', 'Wait for the cross-validation run, or cancel it.');
            end
            C = patworks.app.internal.EstimatorCatalogue;
            entry = C.lookup(candidate.Model, "regression");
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
            otherPredicted = zeros(0, 1);
            if ~isempty(obj.OtherInput)
                point = obj.withTestPrediction(obj.pointKey(candidate, value, value2), point);
                otherPredicted = point.TestPredicted;
            end
            view = struct('Entry', entry, 'Grid', grid, 'Value', value, 'Point', point, ...
                'Grid2', grid2, 'Value2', value2);
            calPredicted = point.CalPredicted;
            view.CalSource = "fit";
            if ~isempty(point.CV) && ~isempty(point.CV.OutOfFoldPredictions)
                calPredicted = point.CV.OutOfFoldPredictions;
                view.CalSource = "CV";
            end
            count = numel(obj.IsCal);
            view.Reference = zeros(count, 1);
            view.Reference(obj.IsCal) = obj.YCal;
            view.Reference(~obj.IsCal) = obj.YOther;
            view.Predicted = zeros(count, 1);
            view.Predicted(obj.IsCal) = calPredicted;
            view.Predicted(~obj.IsCal) = otherPredicted;
            view.Statistics = obj.statistics(view);
            view.Curve = obj.curveFor(candidate);
            view.Suggestions = obj.suggestionsFor(candidate);
            obj.View = view;
        end

        function fields = restoreFields(obj)
            % The view settings and every fit and CV run so far: reopened
            % with the same inputs, nothing is computed again.
            fields = struct('ResidualAxis', obj.ResidualAxis, 'Highlighted', obj.Highlighted, ...
                'PointKeys', {keys(obj.Points)}, 'Points', {values(obj.Points)}, ...
                'SuggestionKeys', {keys(obj.SuggestionCache)}, ...
                'Suggestions', {values(obj.SuggestionCache)});
        end

        function state = restoreState(obj, restore, sameInput)
            % The view settings of RESTORE; its fits and CV runs, and the
            % marked row (a row of those inputs), only when the inputs
            % have the stamp they had.
            fields = restore.Fields;
            if isfield(fields, 'ResidualAxis') && ismember(string(fields.ResidualAxis), ["reference", "sample"])
                obj.ResidualAxis = string(fields.ResidualAxis);
            end
            if sameInput && isfield(fields, 'Highlighted') && isnumeric(fields.Highlighted) && ...
                    isscalar(fields.Highlighted) && fields.Highlighted <= numel(obj.IsCal)
                obj.Highlighted = fields.Highlighted;
            end
            if sameInput
                refill(obj.Points, fields, 'PointKeys', 'Points');
                refill(obj.SuggestionCache, fields, 'SuggestionKeys', 'Suggestions');
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            if isstruct(state) && ~isfield(state, 'Grid2')
                [state.Grid2, state.Index2] = deal([], 0);   % a Restore from before 2-D tuning
            end
        end

        function stamp = inputStamp(obj)
            % Data, references, recipe and CV design: what every cached result depends on.
            if obj.StampCache == ""
                obj.StampCache = patworks.app.internal.AppWindow.fingerprint(obj.CalInput, obj.YCal, obj.OtherInput, obj.YOther, obj.Recipe, obj.Splits, obj.MetaArgs, obj.ResponseIndex);
            end
            stamp = obj.StampCache;
        end

        function draw(obj)
            obj.syncControls();
            obj.phase("controls");
            obj.drawCurve();
            obj.phase("CV curve");
            obj.drawPredictions();
            obj.phase("predicted and residuals");
        end

        function text = describeResult(obj, ~)
            text = "the " + obj.ModelName + " model with " + obj.TuningName + " = " + ...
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
                "Ctrl+C", "Copy the model as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Stop a run; hide this help, clear the named sample"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click", "A point: name the sample, ring it in both plots (Esc or a click on empty space clears)"; ...
                "Click a cell", "2-D tuning: choose that pair of values"; ...
                "Drag", "Pan a plot"; ...
                "Scroll, pinch", "Zoom"; ...
                "Double-click", "Show every point again (or Reset view)"];
        end
    end

    methods (Access = private)
        % ---- inputs -------------------------------------------------------

        function readData(obj, data, y, options)
            W = patworks.app.internal.WindowInput;
            [data, obj.Bundled] = W.orBundled(data, "beer");
            if isa(data, 'patworks.SpectralData')
                obj.readSpectralData(data, y, options);
            else
                obj.readMatrix(data, y, options);
            end
            obj.Keys = patworks.app.internal.SampleSelection(obj.SampleIDs);
            if isa(data, 'patworks.SpectralData') && ~isequal(options.Curation, patworks.Curation())
                % Scans named as patworks.Curation names them: counted
                % over the original data the curation was applied to.
                obj.Keys = patworks.app.internal.SampleSelection.fromCuration(obj.SampleIDs, options.Curation);
            end
            if any(~isfinite(obj.YCal))
                error('patworks:app:ResponseValues', ...
                    'Every calibration row needs a finite reference value.');
            end
            if numel(obj.YCal) < 3
                error('patworks:app:TooFewSamples', 'The window needs at least three calibration rows.');
            end
        end

        function readSpectralData(obj, data, y, options)
            if ~isempty(y)
                error('patworks:app:YWithData', ...
                    'A SpectralData carries its responses; choose one with Response=.');
            end
            if ~isempty(options.Axis) || ~isempty(options.Test) || ~isempty(options.TestY)
                error('patworks:app:OptionWithData', ...
                    'A SpectralData carries its axis and test rows (Role); pass Axis, Test and TestY only with a matrix.');
            end
            if data.NumResponses == 0
                error('patworks:app:NoResponse', 'The data has no response (Y) to model.');
            end
            response = options.Response;
            if isstring(response) || ischar(response)
                index = find(data.ResponseNames == string(response), 1);
                if isempty(index)
                    error('patworks:app:Response', 'No response named "%s" (the data has %s).', ...
                        string(response), strjoin(data.ResponseNames, ", "));
                end
                response = index;
            end
            if ~(isnumeric(response) && isscalar(response) && response == fix(response) && ...
                    response >= 1 && response <= data.NumResponses)
                error('patworks:app:Response', 'Response must be a number from 1 to %d or a response name.', ...
                    data.NumResponses);
            end
            obj.ResponseIndex = double(response);
            obj.ResponseLabel = data.responseLabel(obj.ResponseIndex);
            obj.ResponseUnits = data.ResponseUnits(obj.ResponseIndex);
            obj.DataName = data.Name;
            obj.InputKind = "data";
            % The rule every window shares (blank roles, missing calibration).
            W = patworks.app.internal.WindowInput;
            [isCal, roles, obj.Cohort] = W.roles(data, "the model is fitted on those rows");
            obj.IsCal = isCal;
            obj.SampleIDs = W.sampleIDs(data);
            [obj.CalInput, obj.OtherInput, obj.OtherRoles] = W.split(data, isCal, roles);
            Y = data.Y(:, obj.ResponseIndex);
            if any(~isCal)
                obj.YOther = Y(~isCal);
            end
            obj.YCal = obj.CalInput.Y(:, obj.ResponseIndex);
            obj.AxisValues = data.Axis;
            obj.DataContext.NumVariables = data.NumVariables;
        end

        function readMatrix(obj, X, y, options)
            if ~(isnumeric(X) && ismatrix(X) && isreal(X))
                error('patworks:app:DataType', 'Pass a patworks.SpectralData or a numeric matrix X.');
            end
            [count, width] = size(X);
            if isempty(y) || ~(isnumeric(y) && isreal(y) && isvector(y) && numel(y) == count)
                error('patworks:app:TargetSize', ...
                    'Y must hold one reference value per row of X (%d).', count);
            end
            if ~(isnumeric(options.Response) && isequal(options.Response, 1))
                error('patworks:app:OptionWithData', 'Response= is for a SpectralData; pass Y with a matrix.');
            end
            obj.CalInput = X;
            obj.YCal = y(:);
            obj.IsCal = true(count, 1);
            obj.Cohort = repmat("Calibration", count, 1);
            obj.SampleIDs = "Sample " + string((1:count).');
            obj.AxisValues = 1:width;
            obj.DataContext.NumVariables = width;
            if ~isempty(options.TestY) && isempty(options.Test)
                error('patworks:app:TestSize', 'TestY needs Test, the test spectra it belongs to.');
            end
            if ~isempty(options.Test)
                test = options.Test;
                if ~ismatrix(test) || size(test, 2) ~= width
                    error('patworks:app:TestSize', ...
                        'Test must have one column per variable of X (%d).', width);
                end
                tests = size(test, 1);
                testY = nan(tests, 1);
                if ~isempty(options.TestY)
                    if ~isvector(options.TestY) || numel(options.TestY) ~= tests
                        error('patworks:app:TestSize', 'TestY must hold one value per test spectrum.');
                    end
                    testY = double(options.TestY(:));
                end
                obj.OtherInput = test;
                obj.YOther = testY;
                obj.IsCal = [obj.IsCal; false(tests, 1)];
                obj.Cohort = [obj.Cohort; repmat("Test", tests, 1)];
                obj.SampleIDs = [obj.SampleIDs; "Test " + string((1:tests).')];
            end
            if ~isempty(options.Axis)
                if ~isvector(options.Axis) || numel(options.Axis) ~= width
                    error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                end
                obj.AxisValues = reshape(double(options.Axis), 1, []);
                obj.InputKind = "matrix+axis";
                obj.MetaArgs = {'Metadata', struct('XAxis', obj.AxisValues)};
            end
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
            if isempty(splits)
                ids = [];
                if obj.InputKind == "data"
                    ids = obj.CalInput.SampleID;
                end
                obj.DefaultDesign = patworks.app.internal.defaultSplits(count, SampleIDs=ids);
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
        end

        function state = startState(obj, entry)
            % A model with its default settings and grid, at its usual start value.
            grid = entry.Tuning.Grid(obj.DataContext);
            values = patworks.app.internal.EstimatorCatalogue.gridValues(grid);
            state = struct('Model', entry.Name, ...
                'Settings', patworks.app.internal.EstimatorCatalogue.defaults(entry), ...
                'Grid', grid, 'Index', nearestIndex(values, entry.Tuning.Start, entry.Tuning.Scale), ...
                'Grid2', [], 'Index2', 0);
        end

        % ---- computation (public API only) ------------------------------

        function value = entry(obj)
            value = patworks.app.internal.EstimatorCatalogue.lookup(obj.State.Model, "regression");
        end

        function model = makeModel(obj, state, value, value2)
            % The Pipeline makeModel(value) (2-D: makeModel(value, value2)) of the generated code builds.
            if nargin < 4
                value2 = NaN;
            end
            entry = patworks.app.internal.EstimatorCatalogue.lookup(state.Model, "regression");
            estimator = patworks.app.internal.EstimatorCatalogue.build(entry, value, state.Settings, value2);
            if isempty(obj.Recipe)
                model = patworks.Pipeline({estimator});
            else
                model = patworks.Pipeline([obj.Recipe.Steps, {estimator}]);
            end
        end

        function key = pointKey(~, state, value, value2)
            % One key per model, settings and tuning value(s); a pair of
            % 2-D tuning adds its second value (one value: the key as before).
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

        function values = predictRows(obj, fitted, rows)
            % predict as the code calls it (Metadata=context with an axis).
            if isempty(obj.MetaArgs)
                values = predict(fitted, rows);
            else
                values = predict(fitted, rows, Metadata=obj.MetaArgs{2});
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
            % the generated code computes them; each is computed once. A CV
            % that sharedPathCV left in PendingCV is the crossValidate
            % result below, computed on a shared path.
            if nargin < 5
                value2 = NaN;
            end
            key = obj.pointKey(state, value, value2);
            if isKey(obj.Points, key)
                point = obj.Points(key);
            else
                model = obj.makeModel(state, value, value2);
                fitted = fit(model, obj.CalInput, obj.YCal, obj.MetaArgs{:});
                calPredicted = obj.predictRows(fitted, obj.CalInput);
                point = struct('Fitted', fitted, 'CalPredicted', calPredicted, ...
                    'RMSEC', patworks.metrics.rmse(obj.YCal, calPredicted), 'CV', [], ...
                    'TestPredicted', []);
            end
            if withCV && isempty(point.CV)
                if isKey(obj.PendingCV, key)
                    point.CV = obj.PendingCV(key);
                    remove(obj.PendingCV, key);
                else
                    model = obj.makeModel(state, value, value2);
                    point.CV = patworks.modelSelection.crossValidate(model, obj.CalInput, obj.YCal, ...
                        obj.MetaArgs{:}, Splits=obj.Splits, Scoring="rmse", NJobs=1);
                end
            end
            obj.Points(key) = point;
        end

        function point = withTestPrediction(obj, key, point)
            % POINT (of the map's KEY) with predict(Fitted, TEST): computed
            % when the value is first shown and kept with the point (a
            % point of an older Restore has no such field). For windows
            % with rows that are not calibration.
            if isfield(point, 'TestPredicted') && ~isempty(point.TestPredicted)
                return
            end
            point.TestPredicted = obj.predictRows(point.Fitted, obj.OtherInput);
            obj.Points(key) = point;
        end

        function sharedPathCV(obj, state, values, values2)
            % The crossValidate results computePoint would compute for
            % VALUES, from one PLS fit per fold at the largest count, left
            % in PendingCV, when the model is PLS tuned over NumComponents
            % (one parameter); nothing otherwise. The status shows the
            % fold; Cancel (or closing) stops after the current fold and
            % keeps nothing of this call (runCrossValidation then finishes
            % the first value on its own crossValidate and stops).
            % Values with a problem are left to computePoint, whose
            % crossValidate raises it. A CV left unused by a cancel stays
            % in PendingCV for the next run.
            if ~isempty(state.Grid2) || any(~isnan(values2))
                return
            end
            pending = arrayfun(@(v) isKey(obj.PendingCV, obj.pointKey(state, v, NaN)), values);
            values = values(~pending);   % left by a cancelled run: used as they are
            if numel(values) < 2
                return
            end
            models = cell(1, numel(values));
            for k = 1:numel(values)
                models{k} = obj.makeModel(state, values(k), NaN);
            end
            if isempty(patworks.modelSelection.internal.componentPathTemplate(models{1}))
                return   % not a plain PLS: each value keeps its own crossValidate
            end
            progress = @(fold, folds) obj.sharedFoldDone(numel(values), fold, folds);
            progress(0, numel(obj.Splits));
            outcomes = patworks.modelSelection.internal.crossValidateCandidates(models, ...
                obj.CalInput, obj.YCal, obj.MetaArgs{:}, Splits=obj.Splits, Scoring="rmse", ...
                NJobs=1, FoldFcn=progress);
            for k = 1:numel(outcomes)
                if isempty(outcomes{k}.Problem)
                    obj.PendingCV(obj.pointKey(state, values(k), NaN)) = outcomes{k}.CV;
                end
            end
        end

        function stop = sharedFoldDone(obj, count, fold, folds)
            % Status of the shared paths after FOLD of FOLDS; true stops them.
            if fold >= folds
                stop = false;   % complete: keep every value (a cancel stops the loop after the first)
                return
            end
            stop = obj.CancelRequested || obj.IsClosed;
            if stop
                return
            end
            obj.setStatus(sprintf('Cross-validating %d values of %s on shared PLS paths: fold %d of %d …', ...
                count, obj.TuningName, fold + 1, folds));
            drawnow limitrate;
            stop = obj.CancelRequested || obj.IsClosed;
        end

        function curve = curveFor(obj, state)
            % The curve table of the generated code, when every grid value
            % (2-D: every pair) has its CV.
            curve = [];
            [grid, grid2] = obj.cellValues(state);
            count = numel(grid);
            folds = numel(obj.Splits);
            [rmsecv, rmsec] = deal(nan(count, 1));
            foldRMSE = nan(count, folds);
            for k = 1:count
                key = obj.pointKey(state, grid(k), grid2(k));
                if ~isKey(obj.Points, key) || isempty(obj.Points(key).CV)
                    return
                end
                point = obj.Points(key);
                rmsecv(k) = point.CV.Score;
                foldRMSE(k, :) = point.CV.FoldScores.';
                rmsec(k) = point.RMSEC;
            end
            entry = patworks.app.internal.EstimatorCatalogue.lookup(state.Model, "regression");
            name = entry.Tuning.Name;
            if isempty(state.Grid2)
                curve = table(grid(:), rmsecv, rmsec, foldRMSE, ...
                    'VariableNames', [name, "RMSECV", "RMSEC", "FoldRMSE"]);
            else
                curve = table(grid, grid2, rmsecv, rmsec, foldRMSE, ...
                    'VariableNames', [name, entry.Tuning2.Name, "RMSECV", "RMSEC", "FoldRMSE"]);
            end
        end

        function value = suggestionsFor(obj, state)
            % Lowest RMSECV, and van der Voet's value for models that take it.
            value = struct('Lowest', NaN, 'VanDerVoet', NaN, 'Note', "", 'Grouped', false, 'Lowest2', NaN);
            curve = obj.curveFor(state);
            if isempty(curve)
                return
            end
            if ~isempty(state.Grid2)
                % Two parameters: the pair with the lowest RMSECV (the
                % first of ties in the curve's order); no van der Voet.
                [~, best] = min(curve.RMSECV);
                value.Lowest = curve{best, 1};
                value.Lowest2 = curve{best, 2};
                return
            end
            key = [obj.pointKey(state, NaN), '|', ...
                char(patworks.app.internal.EstimatorCatalogue.gridText(state.Grid))];
            if isKey(obj.SuggestionCache, key)
                value = obj.SuggestionCache(key);
                if ~isfield(value, 'Lowest2')
                    value.Lowest2 = NaN;   % kept by a Restore from before 2-D tuning
                end
                return
            end
            grid = curve{:, 1};
            [~, best] = min(curve.RMSECV);
            value.Lowest = grid(best);
            entry = patworks.app.internal.EstimatorCatalogue.lookup(state.Model, "regression");
            if any(entry.Suggest == "vanDerVoet")
                bestCV = obj.pointAt(state, grid(best)).CV;
                if isempty(bestCV.OutOfFoldPredictions)
                    value.Note = "van der Voet needs every row predicted once (a partition)";
                else
                    value.VanDerVoet = grid(best);
                    % Replicate scans of one SampleID are one unit: their
                    % signs are flipped together (Groups=), as the CV keeps
                    % them together.
                    groups = obj.replicateIDs();
                    groupArgs = {};
                    if ~isempty(groups)
                        groupArgs = {'Groups', groups};
                        value.Grouped = true;
                    end
                    for k = 1:best - 1
                        test = patworks.metrics.randomizationTest(obj.YCal, ...
                            obj.pointAt(state, grid(k)).CV.OutOfFoldPredictions, ...
                            bestCV.OutOfFoldPredictions, groupArgs{:}, Tail="left");
                        if test.PValue >= obj.VanDerVoetAlpha
                            value.VanDerVoet = grid(k);
                            break
                        end
                    end
                end
            end
            obj.SuggestionCache(key) = value;
        end

        function ids = replicateIDs(obj)
            % The calibration SampleIDs when some repeat (replicate scans), else [].
            ids = [];
            if obj.InputKind == "data"
                candidate = obj.CalInput.SampleID;
                if numel(unique(string(candidate))) < numel(candidate)
                    ids = candidate;
                end
            end
        end

        function stats = statistics(obj, view)
            % One row per cohort: N, RMSE, bias, R², reference SD and RPD
            % (SD/RMSE) from patworks.metrics.regressionStatistics.
            labels = obj.Cohort;
            labels(obj.IsCal) = "Calibration (" + view.CalSource + ")";
            known = isfinite(view.Reference);
            stats = table();
            if nnz(known) >= 2
                summary = patworks.metrics.regressionStatistics(view.Reference(known), ...
                    view.Predicted(known), Cohorts=labels(known));
                stats = summary.Summary(:, {'Cohort', 'N', 'RMSE', 'Bias', 'R2', 'ReferenceSD', 'RPD'});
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

        % ---- code ---------------------------------------------------------

        function [calName, testName, lines] = codeInputs(obj)
            % The data lines of the script and the names of the calibration and other rows.
            lines = "% Model chosen in patworks.app.Model";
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
                taken = ["y", "splits", ...
                    "makeModel", "grid", "curve", "k", "candidate", "cvk", "calFit", "model", ...
                    "fitted", "cv", "testPredicted", "test", "context", "response", "cvOptions"];
                if ~isempty(obj.State.Grid2)
                    taken = [taken, "grid2", "first", "second"];
                end
                [name, lines] = patworks.app.internal.scriptName(name, lines, taken);
            end
            calName = name;
            if obj.Bundled
                lines(end+1) = W.loadLine(name, "beer");
            end
            if obj.InputKind == "data"
                if ~isempty(obj.OtherInput)
                    [calName, testName] = deal("cal", "test");
                    lines = [lines, W.splitLines(name, obj.OtherRoles)];
                end
                lines(end+1) = "y = " + calName + ".Y(:, " + obj.ResponseIndex + ");   % " + obj.ResponseLabel;
            else
                yName = W.codeName(obj.YName, "ycal");
                lines(end+1) = "y = " + yName + "(:);";
                if ~isempty(obj.OtherInput)
                    testName = "Xtest";
                end
                if obj.InputKind == "matrix+axis"
                    lines(end+1) = "context = struct(""XAxis"", axisValues(:).');";
                end
            end
            if ~obj.SplitsGiven
                rows = calName + ".NumSamples";
                if obj.InputKind ~= "data"
                    rows = "size(" + calName + ", 1)";
                end
                lines(end+1) = "splits = " + obj.DefaultDesign.Call(rows, calName + ".SampleID", "") + ";";
            end
        end

        % ---- window -------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            % Rows 8, 9 and 13 (2-D tuning) take room only for a model
            % with a second parameter (8) and while it is tuned (9, 13).
            side.RowHeight = {row, 50, heading, row, 'fit', heading, row, 0, 0, row, heading, row, ...
                0, row, row, heading, 'fit', heading, row, '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};

            summary = obj.dataSummary();
            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, ...
                'FontColor', T.MutedText, 'Tag', 'Summary');
            inputs = obj.inputSummary();
            obj.UI.Inputs = uilabel(side, 'Text', inputs, 'Tooltip', inputs, 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'Inputs', 'VerticalAlignment', 'top');

            T.heading(side, 'Model');
            list = patworks.app.internal.EstimatorCatalogue.entries("regression");
            modelRow = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:});
            uilabel(modelRow, 'Text', 'Model', 'FontColor', T.Text);
            obj.UI.Model = uidropdown(modelRow, 'Tag', 'Model', ...
                'Items', cellstr([list.Name] + "  ·  " + [list.Description]), ...
                'ItemsData', cellstr([list.Name]), 'Value', char(obj.State.Model), ...
                'Tooltip', 'The regressor at the end of the Pipeline', ...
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

            obj.UI.ValueHeading = T.heading(side, 'Chosen value');
            valueRow = uigridlayout(side, [1 4], 'ColumnWidth', {'fit', '1x', 28, 28}, plain{:});
            obj.UI.ValueLabel = uilabel(valueRow, 'Text', '', 'FontColor', T.Text, 'Tag', 'ValueLabel');
            obj.UI.Value = uidropdown(valueRow, 'Tag', 'Value', 'Items', {''}, 'ItemsData', 1, ...
                'Tooltip', 'The value of the handed-back model (← →)', ...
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
                'Tooltip', 'The second value of the handed-back model (↓ ↑, or click a cell)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.chooseCell(obj.State.Index, source.Value)));
            obj.UI.Previous2 = uibutton(value2Row, 'Text', '▼', 'Tag', 'PreviousValue2', ...
                'Tooltip', 'Previous value of the second parameter (↓)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.stepValue2(-1)));
            obj.UI.Next2 = uibutton(value2Row, 'Text', '▲', 'Tag', 'NextValue2', ...
                'Tooltip', 'Next value of the second parameter (↑)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.stepValue2(1)));
            obj.UI.Value2Row = value2Row;
            [obj.UI.LowestText, obj.UI.UseLowest] = suggestionRow(side, 'Lowest', ...
                @() obj.guarded(@() obj.useSuggestion("lowest")));
            [obj.UI.VoetText, obj.UI.UseVoet] = suggestionRow(side, 'VanDerVoet', ...
                @() obj.guarded(@() obj.useSuggestion("vanDerVoet")));

            T.heading(side, 'Statistics (patworks.metrics)');
            obj.UI.Stats = uilabel(side, 'Text', '', 'Tag', 'Statistics', 'FontColor', T.Text, ...
                'FontName', T.codeFont(), 'FontSize', T.CodeFontSize, 'VerticalAlignment', 'top', ...
                'WordWrap', 'off', 'Tooltip', ...
                "(fit, N), (CV, N), (pooled, N): the rows or predictions behind each number. " + ...
                "pooled: the splits do not test every row exactly once, so RMSECV is the pooled " + ...
                "error of the N held-out predictions, as on the curve.");

            T.heading(side, 'View');
            viewRow = uigridlayout(side, [1 3], 'ColumnWidth', {'fit', '1x', 'fit'}, plain{:});
            uilabel(viewRow, 'Text', 'Residuals vs', 'FontColor', T.Text);
            obj.UI.ResidualAxis = uidropdown(viewRow, 'Tag', 'ResidualAxis', ...
                'Items', {'Reference value', 'Sample (row)'}, 'ItemsData', {'reference', 'sample'}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.residualsAgainst(source.Value)));
            uibutton(viewRow, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show every point again (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));

            obj.buildPlots();
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            holder = uipanel(obj.Layout.Plots, 'BorderType', 'none', ...
                'BackgroundColor', T.Background, 'Tag', 'PlotArea');
            layout = tiledlayout(holder, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Layout.Stack = layout;
            blue = validatecolor(S.DatasetColors.train);
            common = {'HitTest', 'off', 'PickableParts', 'none'};

            % CV curve: fold range, RMSECV, RMSEC, the chosen and suggested values.
            ax = nexttile(layout, 1, [1 2]);
            obj.Axes.Curve = styledAxes(ax, "CurvePlot", "Cross-validation");
            % A zoom or pan gives a log axis the ticks of the view.
            ax.XAxis.LimitsChangedFcn = @(~, ~) patworks.app.internal.placeLogTicks(ax);
            obj.Headers.Curve = patworks.app.internal.TileHeader(ax, Title="Cross-validation", Tag="CurvePlot");
            obj.own(obj.Headers.Curve);
            ax.ButtonDownFcn = @(~, ~) obj.onCurvePress(ax);
            g.FoldRange = line(ax, NaN, NaN, 'Color', [blue 0.35], 'LineWidth', 4, ...
                'Tag', 'FoldRange', common{:});
            g.RMSECV = line(ax, NaN, NaN, 'Color', blue, 'LineWidth', S.LineWidth, 'Marker', 'o', ...
                'MarkerFaceColor', blue, 'MarkerSize', 5, 'Tag', 'RMSECV', common{:});
            g.RMSEC = line(ax, NaN, NaN, 'Color', blue, 'LineWidth', 1, 'LineStyle', '--', ...
                'Tag', 'RMSEC', common{:});
            g.Chosen = xline(ax, 1, 'Color', T.Selection, 'LineWidth', 1.25, 'Tag', 'Chosen', common{:});
            g.Voet = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'd', 'MarkerSize', 11, ...
                'Color', T.Selection, 'LineWidth', 1.25, 'Tag', 'VanDerVoet', common{:});
            g.Lowest = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'v', 'MarkerSize', 8, ...
                'Color', T.Selection, 'MarkerFaceColor', T.Selection, 'Tag', 'Lowest', common{:});
            g.Prompt = text(ax, 0.5, 0.5, '', 'Units', 'normalized', 'HorizontalAlignment', 'center', ...
                'FontName', T.FontName, 'FontSize', T.points(T.FontSize), 'Color', T.MutedText, ...
                'BackgroundColor', T.Background, 'Margin', 3, 'Visible', 'off', ...   % no grid lines through it
                'Tag', 'CurvePrompt', 'HandleVisibility', 'off', common{:});
            g.CurveLegend = legend(ax, [g.RMSECV, g.RMSEC, g.FoldRange, g.Chosen, g.Lowest, g.Voet], ...
                {'RMSECV', 'RMSEC', 'Fold RMSE range', 'Chosen', 'Lowest RMSECV', 'van der Voet'}, ...
                'Location', 'northoutside', 'Orientation', 'horizontal', 'Box', 'off', ...
                'AutoUpdate', 'off');
            patworks.plotting.internal.enableInteractiveLegend(g.CurveLegend);
            T.styleLegend(g.CurveLegend, g.CurveLegend.FontSize);
            ylabel(ax, "RMSE" + unitsText(obj.ResponseUnits));
            % 2-D tuning: the RMSECV of every pair as cells in the same tile.
            obj.Heatmap = patworks.app.internal.TuningHeatmap(ax);
            obj.own(obj.Heatmap);
            obj.Heatmap.CellClickedFcn = @(i, j) obj.guarded(@() obj.pickCell(i, j));
            obj.Heatmap.ResetFcn = @(picked) obj.guarded(@() obj.onHeatmapDoubleClick(picked));

            % Predicted vs reference and residuals: sample maps (ScatterView),
            % one marker per cohort, the 1:1 line and the zero line.
            obj.Views.Predicted = patworks.app.internal.ScatterView(nexttile(layout, 3), ...
                Title="Predicted vs reference", XLabel="Reference " + obj.ResponseLabel, ...
                YLabel="Predicted " + obj.ResponseLabel, Tag="PredictedPlot", MaxLabels=1, FixedHeader=true, ...
                LegendLocation="northwest");   % inside, as before: two rows of outside legends upset the layout
            obj.Views.Residuals = patworks.app.internal.ScatterView(nexttile(layout, 4), ...
                Title="Residuals", YLabel="Predicted − reference" + unitsText(obj.ResponseUnits), ...
                Tag="ResidualPlot", MaxLabels=1, FixedHeader=true, ...
                LegendLocation="corner", LegendRow=0.045);
            % Inside too, in a corner without a sample: an outside legend is
            % measured by the tiled layout and its entries change (the
            % selected sample), so a window opened at its size sometimes
            % kept a two-row legend band that a resize removed.
            obj.Views.Predicted.setDiagonal(true);
            obj.Views.Residuals.setZeroLines(true, "y");
            obj.Axes.Predicted = obj.Views.Predicted.Axes;
            obj.Axes.Residuals = obj.Views.Residuals.Axes;
            for view = [obj.Views.Predicted, obj.Views.Residuals]
                obj.own(view);
                view.ResetFcn = @() obj.guarded(@() obj.resetView());
                obj.own(listener(view, 'PointsClicked', @(~, data) obj.guarded(@() obj.onPointsClicked(data))));
            end
            obj.Graphics = g;
        end

        function syncControls(obj)
            state = obj.State;
            entry = obj.View.Entry;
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
            values = obj.View.Grid;
            items = cellstr(compose("%.4g", values));
            if ~isequal(obj.UI.Value.Items, items)
                set(obj.UI.Value, 'Items', items, 'ItemsData', 1:numel(values));
            end
            obj.UI.Value.Value = state.Index;
            obj.UI.ValueLabel.Text = char(tuning.Name);
            obj.UI.Previous.Enable = matlab.lang.OnOffSwitchState(state.Index > 1);
            obj.UI.Next.Enable = matlab.lang.OnOffSwitchState(state.Index < numel(values));
            obj.syncTuning2(entry, state);
            obj.syncSuggestions(entry);
            obj.syncRunButton();
            obj.UI.Stats.Text = obj.statisticsText();
            if ~strcmp(obj.UI.ResidualAxis.Value, obj.ResidualAxis)
                obj.UI.ResidualAxis.Value = char(obj.ResidualAxis);
            end
        end

        function syncTuning2(obj, entry, state)
            % The 2-D rows: the switch for a model with a second parameter,
            % its grid and its chosen value while it is tuned.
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

        function syncSuggestions(obj, entry)
            s = obj.View.Suggestions;
            name = entry.Tuning.Name;
            lowest = "Lowest RMSECV: run cross-validation first";
            twoD = ~isnan(obj.View.Value2);
            if ~isnan(s.Lowest)
                lowest = "Lowest RMSECV: " + name + " = " + shortNumber(s.Lowest);
            end
            label = lowest;
            if twoD && ~isnan(s.Lowest)
                % Two values only, as in the map's info line: the names of
                % both parameters do not fit in the sidebar (tooltip).
                label = "Lowest RMSECV: " + shortNumber(s.Lowest) + " × " + shortNumber(s.Lowest2);
                lowest = lowest + ", " + entry.Tuning2.Name + " = " + shortNumber(s.Lowest2);
            end
            obj.UI.LowestText.Text = label;
            obj.UI.LowestText.Tooltip = lowest;
            chosen = ~isnan(s.Lowest) && s.Lowest == obj.View.Value && ...
                (~twoD || s.Lowest2 == obj.View.Value2);
            obj.UI.UseLowest.Enable = matlab.lang.OnOffSwitchState(~isnan(s.Lowest) && ~chosen);
            hasVoet = any(entry.Suggest == "vanDerVoet");
            % The row of an aid the model does not have takes no room.
            obj.showRow(obj.UI.VoetText.Parent, hasVoet);
            level = "p ≥ " + sprintf("%g", obj.VanDerVoetAlpha);   % the property, not a copy
            voet = "van der Voet (" + level + "): run cross-validation first";
            if ~isnan(s.VanDerVoet)
                by = "";
                if s.Grouped
                    by = ", by SampleID";
                end
                voet = "van der Voet (" + level + by + "): " + name + " = " + shortNumber(s.VanDerVoet);
            elseif strlength(s.Note) > 0
                voet = s.Note;
            end
            obj.UI.VoetText.Text = voet;
            tip = "Fewest components whose CV errors are not significantly " + ...
                "larger than at the lowest RMSECV (patworks.metrics.randomizationTest, one-sided)";
            if ~isempty(obj.replicateIDs())
                tip = tip + ". The SampleIDs repeat: the replicate scans of one SampleID are " + ...
                    "one unit (Groups=SampleID), their signs flipped together";
            end
            obj.UI.VoetText.Tooltip = tip;
            obj.UI.UseVoet.Enable = matlab.lang.OnOffSwitchState(~isnan(s.VanDerVoet) && ...
                s.VanDerVoet ~= obj.View.Value);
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
            folds = numel(obj.Splits);
            info = folds + " splits";
            if ~isnan(obj.RunSeconds)
                info = info + sprintf(' · last run %.1f s', obj.RunSeconds);
            end
            obj.UI.RunInfo.Text = char(info);
        end

        function drawCurve(obj)
            % The axis, the curve and the aids change only with the model,
            % its settings or the grid; choosing a value moves the mark.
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
                patworks.app.internal.EstimatorCatalogue.gridText(obj.State.Grid) + "|" + ~isempty(curve);
            if key ~= obj.DrawnCurve
                obj.DrawnCurve = key;
                obj.drawCurveAxis(view.Entry, grid);
                if isempty(curve)
                    set([g.RMSECV, g.RMSEC, g.FoldRange, g.Voet, g.Lowest], 'XData', NaN, 'YData', NaN);
                    g.Prompt.String = sprintf('Run cross-validation (R) for the %d values of %s', ...
                        numel(grid), tuning.Name);
                    g.Prompt.Visible = 'on';
                    ax.YLimMode = 'manual';
                    ax.YLim = [0 1];
                else
                    g.Prompt.Visible = 'off';
                    values = curve{:, 1};
                    set(g.RMSECV, 'XData', values, 'YData', curve.RMSECV);
                    set(g.RMSEC, 'XData', values, 'YData', curve.RMSEC);
                    low = min(curve.FoldRMSE, [], 2);
                    high = max(curve.FoldRMSE, [], 2);
                    xs = [values, values, nan(size(values))].';
                    ys = [low, high, nan(size(values))].';
                    set(g.FoldRange, 'XData', xs(:), 'YData', ys(:));
                    set(g.Lowest, 'XData', s.Lowest, 'YData', curve.RMSECV(values == s.Lowest));
                    if isnan(s.VanDerVoet)
                        set(g.Voet, 'XData', NaN, 'YData', NaN);
                    else
                        set(g.Voet, 'XData', s.VanDerVoet, 'YData', curve.RMSECV(values == s.VanDerVoet));
                    end
                    ax.YLimMode = 'manual';
                    ax.YLim = [0, 1.08 * max([high; curve.RMSEC; curve.RMSECV])];
                end
            end
            subtitle = view.Entry.Name + " · " + numel(obj.Splits) + " splits · not cross-validated yet";
            if ~isempty(curve)
                subtitle = view.Entry.Name + " · " + numel(obj.Splits) + " splits · RMSECV " + ...
                    shortNumber(curve.RMSECV(curve{:, 1} == view.Value)) + " at " + ...
                    tuning.Name + " = " + shortNumber(view.Value);
            end
            obj.Headers.Curve.setInfo(subtitle);
        end

        function drawHeatmap(obj)
            % 2-D tuning: the RMSECV of every pair as cells, the chosen pair
            % framed, the lowest marked; a click on a cell chooses it.
            g = obj.Graphics;
            view = obj.View;
            entry = view.Entry;
            C = patworks.app.internal.EstimatorCatalogue;
            grid = view.Grid;
            grid2 = view.Grid2;
            curve = view.Curve;
            s = view.Suggestions;
            key = "2-D|" + string(obj.pointKey(obj.State, NaN)) + "|" + C.gridText(obj.State.Grid) + ...
                "|" + C.gridText(obj.State.Grid2) + "|" + ~isempty(curve);
            if key ~= obj.DrawnCurve
                obj.DrawnCurve = key;
                set([g.RMSECV, g.RMSEC, g.FoldRange, g.Voet, g.Lowest], 'XData', NaN, 'YData', NaN);
                g.Chosen.Visible = 'off';
                scores = nan(numel(grid2), numel(grid));
                if isempty(curve)
                    g.Prompt.String = sprintf('Run cross-validation (R) for the %d pairs of %s and %s', ...
                        numel(scores), entry.Tuning.Name, entry.Tuning2.Name);
                    g.Prompt.Visible = 'on';
                else
                    g.Prompt.Visible = 'off';
                    scores = reshape(curve.RMSECV, numel(grid), numel(grid2)).';
                end
                obj.Heatmap.show(grid, grid2, scores, struct('X', entry.Tuning.Label, ...
                    'Y', entry.Tuning2.Label, 'Score', "RMSECV" + unitsText(obj.ResponseUnits)));
                obj.setCurveLegend([obj.Heatmap.ChosenKey, obj.Heatmap.Best], {'Chosen', 'Lowest RMSECV'});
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
                subtitle = entry.Name + " · " + numel(obj.Splits) + " splits · RMSECV " + ...
                    shortNumber(curve.RMSECV(at)) + " at " + pair + edgeNote(entry, grid, grid2, s);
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

        function drawCurveAxis(obj, entry, grid)
            % Scale, ticks, limits, label and legend of the CV curve for a model and grid.
            g = obj.Graphics;
            ax = obj.Axes.Curve;
            tuning = entry.Tuning;
            if tuning.Scale == "log"
                ax.XScale = 'log';
                ax.XMinorGrid = 'off';
                ax.XMinorTick = 'off';
                ax.XLim = [grid(1) / 10^0.25, grid(end) * 10^0.25];
                patworks.app.internal.placeLogTicks(ax);
            else
                ax.XScale = 'linear';
                ax.XTickLabelMode = 'auto';
                ax.XLim = [grid(1) - 0.5, grid(end) + 0.5];
                ax.XTick = grid(unique(round(linspace(1, numel(grid), min(numel(grid), 15)))));
            end
            ax.XLabel.String = tuning.Label;
            ax.YLabel.String = "RMSE" + unitsText(obj.ResponseUnits);
            % The legend names only the aids this model has.
            handles = [g.RMSECV, g.RMSEC, g.FoldRange, g.Chosen, g.Lowest];
            labels = {'RMSECV', 'RMSEC', sprintf('Fold RMSE range (%d)', numel(obj.Splits)), ...
                'Chosen', 'Lowest RMSECV'};
            if any(entry.Suggest == "vanDerVoet")
                handles(end+1) = g.Voet;
                labels{end+1} = 'van der Voet';
            end
            obj.setCurveLegend(handles, labels);
        end

        function drawPredictions(obj)
            view = obj.View;
            ref = view.Reference;
            pred = view.Predicted;
            across = ref;
            if obj.ResidualAxis == "sample"
                across = (1:numel(ref)).';
            end
            names = obj.SampleIDs;
            for target = [obj.Views.Predicted, obj.Views.Residuals]
                target.holdLegend(true);
                target.setCohortLabel("Calibration", "Calibration (" + view.CalSource + ")");
            end
            obj.Views.Predicted.setPoints(ref, pred, obj.Cohort, names);
            obj.Views.Residuals.setPoints(across, pred - ref, obj.Cohort, names);
            chosen = obj.TuningName + " = " + shortNumber(view.Value);
            if ~isnan(view.Value2)
                % Values only (first × second, as in the sidebar): the
                % names would run into the residual plot's title at 1024 px.
                chosen = shortNumber(view.Value) + " × " + shortNumber(view.Value2);
            end
            obj.Views.Predicted.setTitle("Predicted vs reference · " + chosen);
            obj.Views.Predicted.setInfo(obj.cohortNote());
            obj.Axes.Residuals.XLabel.String = obj.residualLabel();
            rows = zeros(1, 0);
            if obj.Highlighted > 0
                rows = obj.Highlighted;
            end
            for target = [obj.Views.Predicted, obj.Views.Residuals]
                target.highlight(rows);
                target.holdLegend(false);
            end
        end

        function onPointsClicked(obj, data)
            % A click on a point names it in both plots; a click on empty
            % space clears the mark. Shift+click acts as a click.
            if isempty(data.Indices)
                if obj.Highlighted > 0
                    obj.highlightSample(0);
                end
            else
                obj.highlightSample(data.Indices(1));
            end
        end

        function onCurvePress(obj, ax)
            % Double-click on the CV curve shows every value again.
            fig = ancestor(ax, 'figure');
            if string(fig.SelectionType) == "open"
                obj.guarded(@() obj.resetView());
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
            % "S017 · row 17 · reference 12.3 · predicted 12.9 (CV)"
            view = obj.View;
            source = "";
            if obj.IsCal(index)
                source = " (" + view.CalSource + ")";
            end
            text = obj.rowLabel(index) + " · reference " + ...
                shortNumber(view.Reference(index)) + " · predicted " + ...
                shortNumber(view.Predicted(index)) + source;
        end

        function text = statisticsText(obj)
            stats = obj.View.Statistics;
            point = obj.View.Point;
            % Two lines per error: "RMSECV  1.45   RPDCV 2.9 (CV, 40)" and
            % "  R² 0.637 · bias 0.0815"; the last line names the RPD
            % denominator (reference SD / RMSE of the same rows).
            rpdc = patworks.metrics.rpd(obj.YCal, point.CalPredicted);
            lines = "RMSEC   " + column9(shortNumber(point.RMSEC)) + "RPDC " + shortNumber(rpdc) + ...
                " (fit, " + nnz(obj.IsCal) + ")";
            for k = 1:height(stats)
                name = string(stats.Cohort(k));
                if startsWith(name, "Calibration (CV)")
                    [metric, note] = deal("RMSECV  ", "CV");
                elseif startsWith(name, "Calibration")
                    continue   % the fit: RMSEC above
                else
                    [metric, note] = deal("RMSEP   ", lower(name));
                end
                ratioLabel = strtrim(replace(metric, "RMSE", "RPD"));
                lines(end+1) = metric + column9(shortNumber(stats.RMSE(k))) + ...
                    ratioLabel + " " + shortNumber(stats.RPD(k)) + " (" + note + ", " + ...
                    stats.N(k) + ")"; %#ok<AGROW>
                lines(end+1) = "  R² " + shortNumber(stats.R2(k)) + " · bias " + ...
                    shortNumber(stats.Bias(k)); %#ok<AGROW>
            end
            if isempty(point.CV)
                lines(end+1) = "RMSECV  run cross-validation";
            elseif obj.View.CalSource == "fit"
                % No cross-validated prediction of every row (the splits are
                % no partition): the pooled error of the held-out
                % predictions, as the curve shows.
                lines(end+1) = "RMSECV  " + column9(shortNumber(point.CV.Score)) + "(pooled, " + ...
                    numel(point.CV.PooledSampleIndices) + ")";
            end
            lines(end+1) = "RPD = SD/RMSE (reference SD of the same rows)";
            text = strjoin(lines, newline);
        end

        function text = cohortNote(obj)
            % Two lines of half a window (ScatterView's info line).
            text = "Calibration: CV predictions";
            if obj.View.CalSource == "fit"
                text = "Calibration: fitted, not CV";
            end
            if ~isempty(obj.OtherInput)
                text = text + " · " + strjoin(unique(obj.Cohort(~obj.IsCal), 'stable').', "/") + ...
                    ": calibration model";
            end
        end

        function text = residualLabel(obj)
            if obj.ResidualAxis == "sample"
                text = "Sample (row of the data)";
            else
                text = "Reference " + obj.ResponseLabel;
            end
        end

        function text = dataSummary(obj)
            calibration = nnz(obj.IsCal);
            text = calibration + " calibration";
            if any(~obj.IsCal)
                text = text + " + " + nnz(~obj.IsCal) + " " + ...
                    strjoin(lower(unique(obj.Cohort(~obj.IsCal), 'stable')).', "/");
            end
            text = text + " · " + obj.DataContext.NumVariables + " variables";
            if strlength(obj.DataName) > 0
                text = obj.DataName + "  ·  " + text;
            end
        end

        function text = inputSummary(obj)
            recipe = "Recipe: none (the model centres)";
            if ~isempty(obj.Recipe)
                names = cellfun(@(s) string(regexprep(class(s), '^.*\.', '')), obj.Recipe.Steps);
                recipe = "Recipe: " + strjoin(names, " → ") + " (refitted in every fold)";
            end
            splits = numel(obj.Splits) + " splits (given)";
            if ~obj.SplitsGiven
                splits = obj.DefaultDesign.Label + " (default)";
            end
            text = "y: " + obj.ResponseLabel + newline + recipe + newline + "CV: " + splits;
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

function [label, button] = suggestionRow(parent, tag, callback)
    T = patworks.app.internal.AppTheme;
    row = uigridlayout(parent, [1 2], 'ColumnWidth', {'1x', 48}, 'Padding', [0 0 0 0], ...
        'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar, 'Tag', "Suggestion" + tag);
    label = uilabel(row, 'Text', '', 'FontColor', T.Text, 'Tag', "SuggestionText" + tag);
    button = uibutton(row, 'Text', 'Use', 'Tag', "Use" + tag, 'Enable', 'off', ...
        'Tooltip', 'Choose this value (a change you can undo)', ...
        'ButtonPushedFcn', @(~, ~) callback());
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
            if ~isnumeric(value) || ~isscalar(value) || ~isreal(value) || ~isfinite(value)
                error('patworks:app:OptionValue', '%s must be one finite real number.', spec.Name);
            end
            value = double(value);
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

function text = column9(text)
    % Left-aligned in a column of 9 characters.
    text = text + string(repmat(' ', 1, max(1, 9 - strlength(text))));
end

function text = unitsText(units)
    text = "";
    if strlength(units) > 0
        text = " (" + units + ")";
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
