classdef Validation < patworks.app.internal.AppWindow
    %Validation - Statistics, comparison and method performance of a fitted regression model
    %   APP = patworks.app.Validation(FITTED, D) opens a window on a fitted
    %   regression model FITTED (a fitted patworks.Pipeline, e.g.
    %   result(...).Fitted of patworks.app.Model, or a fitted regressor) and
    %   the patworks.SpectralData D it belongs to. Nothing is fitted here:
    %   every number comes from predict(FITTED, ...) and patworks.metrics or
    %   patworks.validation. Three views:
    %
    %     Prediction          - predicted against reference per cohort (1:1
    %                           line), the residuals, and the statistics
    %                           table of patworks.metrics.regressionStatistics:
    %                           one row each for the calibration fit, the
    %                           cross-validation (CV=), the test and the
    %                           validation rows; N, RMSE (RMSEC, RMSECV,
    %                           RMSEP), bias, SEP, R², slope, intercept, Syx.
    %     Compare             - patworks.metrics.pairedModelComparison of
    %                           this model against Baseline= on the rows of
    %                           the cohort, sample by sample.
    %     Method performance  - patworks.validation.assessMethodPerformance
    %                           of the cohort's predictions as a study
    %                           (Result = predicted, Reference, ReportID =
    %                           SampleID, plus the Samples columns of
    %                           StudyColumns=); its criteria are edited in
    %                           the window. It supersedes
    %                           patworks.validation.methodPerformanceApp.
    %
    %   Experimental: names and layout may change until the apps are
    %   released (docs/APPS.md).
    %
    %   The rows with Role "calibration" are the rows the model was fitted
    %   on; every other role (test, validation, ...) is a cohort of its own.
    %   Cohort= picks the cohort the comparison and the method performance
    %   use. No choice is made here: the window has no tuning control and
    %   cannot exclude a row.
    %
    %   APP = patworks.app.Validation(FITTED, X, Y, Name=Value) takes the
    %   calibration spectra X and reference values Y as matrices; Test= and
    %   TestY= add test rows (the code reads them as Xtest and ytest).
    %
    %   R = patworks.app.Validation.pick(FITTED, D, ...) opens the window and
    %   waits: R is result(APP) when you press "Use results", [] when you
    %   close the window.
    %
    %   Options:
    %       Response     - SpectralData only: the response, by number or
    %                      name (default 1)
    %       Cohort       - the cohort compared and assessed, by role:
    %                      "test", "validation", ... (default "test" when
    %                      there are test rows, else the first other role)
    %       CV           - crossValidate result of the model on the
    %                      calibration rows (result(...).CV of Model): adds
    %                      the RMSECV row and the CV report (default none)
    %       Baseline     - another fitted model to compare with (default
    %                      none)
    %       StudyColumns - struct mapping study fields to Samples columns,
    %                      e.g. struct('Day', "Day", 'Analyst', "Operator");
    %                      fields ReportID, Preparation, Day, Analyst,
    %                      Instrument, Lab, Condition, Level
    %       Units        - units of the response in the method performance
    %                      (default: the data's response units)
    %       Scope, ScansPerResult, IndependentUnit, Confidence, Coverage,
    %       NumSimulations, Seed, BiasLimit, ErrorLimit,
    %       ProjectedErrorLimit, PrecisionLimit, LinearityLimit,
    %       CheckLimit, SlopeLimits, InterceptLimits - the settings of
    %                      assessMethodPerformance to open with (its
    %                      defaults otherwise; limits NaN = none)
    %       TestSeen     - true when the cohort's rows were looked at
    %                      before this model was chosen: the window and
    %                      the generated code say that their statistics
    %                      are not an independent estimate (default false)
    %       Axis, Test, TestY - with a matrix X only: one coordinate per
    %                      variable, test spectra and their reference values
    %       VariableName - name of the data in the generated code (default:
    %                      the variable you passed, else data or Xcal)
    %       FittedName   - name of the fitted model (default: the variable
    %                      you passed, else fitted)
    %       CVName, BaselineName - names of CV and Baseline (cv, baseline)
    %       YName        - name of the matrix Y (default: the variable you
    %                      passed, else ycal)
    %       Restore      - result(APP).Restore of an earlier Validation
    %                      window: reopen as it was
    %       Title, Position, Visible - as for every app window
    %
    %   Methods:
    %       showView(APP, NAME)             - "prediction", "compare" or
    %                                         "methodPerformance" (1 2 3)
    %       setCohort(APP, NAME)            - the cohort compared and assessed
    %       setStudyOption(APP, NAME, VALUE) - one setting or criterion of
    %                                         the method performance (NaN or
    %                                         [] removes a criterion)
    %       showCondition(APP, NAME)        - the condition drawn in the
    %                                         method performance plots
    %       showEvidence(APP, NAME)         - the assessment table shown
    %                                         ("TestedLevels", "Criteria", ...)
    %       writeReport(APP, KIND, FOLDER)  - write a report: "validation"
    %                                         (CV), "model" (PLS only),
    %                                         "comparison" or
    %                                         "methodPerformance" into the
    %                                         new or empty FOLDER
    %       highlightSample(APP, K)         - mark row K in the plots (0 = none)
    %       residualsAgainst(APP, WHAT)     - "reference" or "sample"
    %       resetView(APP)                  - every point visible again
    %       result(APP), generateCode(APP), commit(APP), undo, redo, close
    %
    %   Properties:
    %       Cohort, Cohorts, Study, ViewName, Statistics, Highlighted,
    %       ResidualAxis, Condition, Evidence, Reports, TestSeen, Status,
    %       IsDirty, Timings
    %
    %   Notes:
    %       Each report is written when you ask for it and listed in
    %       result(APP).Reports; generateCode writes the same reports under
    %       outputRoot, from the results the script computes. Copy as code
    %       gives a script that reproduces result(APP) exactly. Guide:
    %       docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=4)}), cal);
    %       app = patworks.app.Validation(fitted, d, Visible="off");
    %       r = result(app);       % Statistics, Predictions, TestPredicted, ...
    %       disp(r.Statistics)
    %       close(app)
    %
    %   See also patworks.metrics.regressionStatistics,
    %       patworks.metrics.pairedModelComparison,
    %       patworks.validation.assessMethodPerformance, patworks.app.Model

    properties (Dependent, SetAccess = private)
        Cohort       % The cohort compared and assessed ("Test"; "" = none)
        Study        % Struct: the settings and criteria of assessMethodPerformance
        Statistics   % Table of regressionStatistics: one row per cohort
        Evidence     % Name of the assessment table shown
    end

    properties (SetAccess = private)
        Cohorts = strings(1, 0)                  % The cohorts other than calibration
        ViewName (1,1) string = "prediction"     % "prediction", "compare" or "methodPerformance"
        Highlighted (1,1) double = 0             % Marked row (0 = none)
        ResidualAxis (1,1) string = "reference"  % Residuals against "reference" or "sample"
        Condition (1,1) string = ""              % Condition drawn in the method performance ("" = first)
        Reports = table(strings(0, 1), strings(0, 1), 'VariableNames', {'Kind', 'Folder'})   % Reports written
        TestSeen (1,1) logical = false           % The cohort's rows were seen before the model was chosen
    end

    properties (Constant)
        ViewNames = ["prediction", "compare", "methodPerformance"]
        ReportKinds = ["validation", "model", "comparison", "methodPerformance"]
        StudyFields = ["ReportID", "Preparation", "Day", "Analyst", "Instrument", "Lab", "Condition", "Level"]
        EvidenceTables = ["TestedLevels", "Criteria", "Levels", "Precision", "Agreement", "Components"]
        CriterionNames = ["BiasLimit", "ErrorLimit", "ProjectedErrorLimit", "PrecisionLimit", ...
            "LinearityLimit", "CheckLimit", "SlopeLimits", "InterceptLimits"]
    end

    properties (SetAccess = private, Hidden)
        Axes = struct('Predicted', [], 'Residuals', [], 'Compare', [], 'Error', [], 'Precision', [])
        Views = struct('Predicted', [], 'Residuals', [], 'Compare', [])
    end

    properties (Hidden)
        ReportFolderFcn = []   % FCN(KIND) returning the folder of a report pressed in the window (tests); [] = a folder dialog
    end

    properties (Access = private)
        Fitted                    % The fitted model
        Baseline = []             % The fitted model compared with, or []
        CV = []                   % The crossValidate result, or []
        InputKind (1,1) string = "data"   % "data", "matrix" or "matrix+axis"
        Data                      % SpectralData, or the calibration matrix
        TestInput = []            % Test matrix (matrix input), or []
        TestYGiven (1,1) logical = false
        MetaArgs = {}             % {'Metadata', context} for matrix+axis
        HasRoles (1,1) logical = false
        IsCal (:,1) logical = false(0, 1)
        CohortLabel (:,1) string = strings(0, 1)   % Cohort of every row ("Calibration", "Test", ...)
        SampleIDs (:,1) string = strings(0, 1)
        Keys = patworks.app.internal.SampleSelection()
        YRef                      % Reference value of every row (column)
        Predicted                 % predict(FITTED, ...) of every row
        BaselinePredicted = []
        PredColumn (1,1) double = 1
        BaselineColumn (1,1) double = 1
        CVColumn (1,1) double = 1
        ResponseIndex (1,1) double = 1
        ResponseLabel (1,1) string = "y"
        Units (1,1) string = ""
        DataName (1,1) string = ""
        StudyColumns = struct()
        IsPLS (1,1) logical = false
        Names = struct('Data', "", 'Fitted', "", 'CV', "", 'Baseline', "", 'Y', "")
        StatisticsTable = table()
        StampCache (1,1) string = ""
        AssessmentCache           % containers.Map: settings key -> struct(Value, Message)
        ComparisonCache           % containers.Map: cohort -> struct(Value, Message)
        EvidenceName (1,1) string = "TestedLevels"
        UI = struct()
        Form = []
        Drawn = struct('Prediction', "", 'Compare', "", 'Performance', "")
    end

    methods
        function obj = Validation(fitted, data, y, options)
            arguments
                fitted
                data = []
                y = []
                options.Response {mustBeScalarOrEmpty} = 1
                options.Cohort {mustBeTextScalar} = ""
                options.CV = []
                options.Baseline = []
                options.StudyColumns (1,1) struct = struct()
                options.Units {mustBeTextScalar} = ""
                options.Scope {mustBeTextScalar} = "repeatability"
                options.ScansPerResult (1,1) double = 1
                options.IndependentUnit {mustBeTextScalar} = ""
                options.Confidence (1,1) double = 0.95
                options.Coverage (1,1) double = 0.95
                options.NumSimulations (1,1) double = 200
                options.Seed (1,1) double = 150
                options.BiasLimit (1,1) double = NaN
                options.ErrorLimit (1,1) double = NaN
                options.ProjectedErrorLimit (1,1) double = NaN
                options.PrecisionLimit (1,1) double = NaN
                options.LinearityLimit (1,1) double = NaN
                options.CheckLimit (1,1) double = NaN
                options.SlopeLimits (1,2) double = [NaN NaN]
                options.InterceptLimits (1,2) double = [NaN NaN]
                options.TestSeen (1,1) logical = false
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Test {mustBeNumeric, mustBeReal} = []
                options.TestY {mustBeNumeric, mustBeReal} = []
                options.VariableName {mustBeTextScalar} = ""
                options.FittedName {mustBeTextScalar} = ""
                options.CVName {mustBeTextScalar} = "cv"
                options.BaselineName {mustBeTextScalar} = "baseline"
                options.YName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Validation"
                options.Restore {patworks.app.internal.AppWindow.mustBeRestore} = []
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            names = obj.Names;
            names.Data = string(options.VariableName);
            names.Fitted = string(options.FittedName);
            names.Y = string(options.YName);
            for k = 1:min(nargin, 3)
                field = ["Fitted", "Data", "Y"];
                if strlength(names.(field(k))) == 0
                    try
                        names.(field(k)) = string(inputname(k));
                    catch
                        % An expression: the default name is used.
                    end
                end
            end
            names.CV = string(options.CVName);
            names.Baseline = string(options.BaselineName);
            obj.Names = names;
            obj.TestSeen = options.TestSeen;
            visible = patworks.internal.onOff(options.Visible);
            obj.AssessmentCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.ComparisonCache = containers.Map('KeyType', 'char', 'ValueType', 'any');

            obj.readFitted(fitted);
            obj.readData(data, y, options);
            obj.readCV(options.CV);
            obj.readBaseline(options.Baseline);
            obj.readStudyColumns(options.StudyColumns);
            obj.Units = string(options.Units);
            if strlength(obj.Units) == 0 && obj.InputKind == "data"
                obj.Units = obj.Data.ResponseUnits(obj.ResponseIndex);
            end
            obj.StatisticsTable = obj.computeStatistics();

            candidate = struct('Cohort', obj.startCohort(string(options.Cohort)), ...
                'Study', obj.startStudy(options));
            if ~obj.useRestore(options.Restore)
                obj.apply(candidate);
                obj.State = candidate;
            end

            obj.buildWindow(string(options.Title), PrimaryText="Use results", HelpTopic="APPS", ...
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

        function value = get.Cohort(obj)
            value = obj.State.Cohort;
        end

        function value = get.Study(obj)
            value = obj.State.Study;
        end

        function value = get.Statistics(obj)
            value = obj.StatisticsTable;
        end

        function value = get.Evidence(obj)
            value = obj.EvidenceName;
        end

        % ---- decisions (undo) ---------------------------------------------

        function setCohort(obj, name)
            %setCohort - The cohort the comparison and the method performance use
            %   setCohort(APP, NAME) chooses the rows with role NAME ("test",
            %   "validation", ...; any letter case). A change you can undo.
            arguments
                obj (1,1) patworks.app.Validation
                name {mustBeTextScalar}
            end
            obj.requireWindow();
            cohort = obj.matchCohort(string(name));
            if cohort == obj.State.Cohort
                return
            end
            candidate = obj.State;
            candidate.Cohort = cohort;
            obj.transact("Cohort → " + cohort, candidate);
        end

        function setStudyOption(obj, name, value)
            %setStudyOption - One setting or criterion of the method performance
            %   setStudyOption(APP, NAME, VALUE) sets the assessMethodPerformance
            %   option NAME (Scope, ScansPerResult, IndependentUnit,
            %   Confidence, Coverage, NumSimulations, Seed, BiasLimit,
            %   ErrorLimit, ProjectedErrorLimit, PrecisionLimit,
            %   LinearityLimit, CheckLimit, SlopeLimits, InterceptLimits) to
            %   VALUE. NaN or [] removes a criterion; "none" or "" removes
            %   the IndependentUnit. A value the function would reject is
            %   rejected here (patworks:app:OptionValue).
            arguments
                obj (1,1) patworks.app.Validation
                name {mustBeTextScalar}
                value
            end
            obj.requireWindow();
            name = string(name);
            study = obj.State.Study;
            if ~isfield(study, name)
                error('patworks:app:UnknownOption', ...
                    'The method performance has no setting %s (it has %s).', name, ...
                    strjoin(string(fieldnames(study)).', ", "));
            end
            value = normalizeStudyValue(name, value);
            candidate = obj.State;
            candidate.Study.(name) = value;
            if isequaln(candidate, obj.State)
                return
            end
            obj.transact(name + " → " + valueText(value), candidate);
        end

        % ---- view (not a change) -----------------------------------------

        function showView(obj, name)
            %showView - Show the "prediction", "compare" or "methodPerformance" view (1 2 3)
            arguments
                obj (1,1) patworks.app.Validation
                name {mustBeTextScalar, mustBeMember(name, ["prediction", "compare", "methodPerformance"])}
            end
            obj.requireWindow();
            obj.ViewName = string(name);
            stopwatch = tic;
            if obj.ViewName == "methodPerformance"
                obj.assessmentFor(obj.State);   % computed when first shown, then kept
            end
            obj.refreshView("View → " + viewTitle(obj.ViewName), toc(stopwatch), obj.SelectBudgetMs);
        end

        function showCondition(obj, name)
            %showCondition - The acquisition condition drawn in the method performance plots
            arguments
                obj (1,1) patworks.app.Validation
                name {mustBeTextScalar}
            end
            obj.requireWindow();
            entry = obj.assessmentFor(obj.State);
            if isempty(entry.Value) || ~ismember(string(name), entry.Value.Agreement.Condition)
                error('patworks:app:Condition', 'The assessment has no condition "%s".', string(name));
            end
            obj.Condition = string(name);
            obj.refreshView("Condition → " + obj.Condition, 0, obj.SelectBudgetMs);
        end

        function showEvidence(obj, name)
            %showEvidence - The assessment table shown under the method performance plots
            arguments
                obj (1,1) patworks.app.Validation
                name {mustBeTextScalar, mustBeMember(name, ["TestedLevels", "Criteria", "Levels", ...
                    "Precision", "Agreement", "Components"])}
            end
            obj.requireWindow();
            obj.EvidenceName = string(name);
            obj.refreshView("Evidence → " + obj.EvidenceName, 0, obj.SelectBudgetMs);
        end

        function highlightSample(obj, index)
            %highlightSample - Mark one row in the plots and name it
            %   highlightSample(APP, K) rings row K of the data (for a matrix:
            %   the calibration rows, then the Test rows) and names it in the
            %   status bar; K = 0 clears the mark (Esc). Not a change.
            arguments
                obj (1,1) patworks.app.Validation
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
            %residualsAgainst - Draw the residuals against the reference value or the sample row
            arguments
                obj (1,1) patworks.app.Validation
                what {mustBeTextScalar, mustBeMember(what, ["reference", "sample"])}
            end
            obj.requireWindow();
            obj.ResidualAxis = string(what);
            obj.refreshView("Residuals against " + obj.ResidualAxis, 0, obj.SelectBudgetMs);
        end

        function resetView(obj)
            %resetView - Show every point again after zooming
            arguments
                obj (1,1) patworks.app.Validation
            end
            obj.requireWindow();
            if obj.hasWindow()
                obj.Views.Predicted.resetView();
                obj.Views.Residuals.resetView();
                obj.Views.Compare.resetView();
            end
        end

        % ---- reports ------------------------------------------------------

        function folder = writeReport(obj, kind, folder)
            %writeReport - Write a report of the results into a new or empty folder
            %   F = writeReport(APP, KIND, FOLDER) writes one report and lists
            %   it in result(APP).Reports:
            %       "validation"        - writeValidationReport of CV
            %       "model"             - writeModelReport of the fitted model
            %                             with the calibration rows and the
            %                             cohort as its test set (PLS only)
            %       "comparison"        - writePairedModelReport of the
            %                             comparison with Baseline
            %       "methodPerformance" - writeMethodPerformanceReport of the
            %                             assessment
            %   A report the results cannot make raises
            %   patworks:app:ReportUnavailable and says why. FOLDER must be
            %   new or empty (the writers never overwrite). Without FOLDER
            %   the window asks for a parent folder and writes into a new
            %   folder KIND-yyyyMMdd-HHmmss in it; F is "" when cancelled.
            arguments
                obj (1,1) patworks.app.Validation
                kind {mustBeTextScalar, mustBeMember(kind, ["validation", "model", "comparison", "methodPerformance"])}
                folder {mustBeTextScalar} = ""
            end
            obj.requireWindow();
            kind = string(kind);
            [available, why] = obj.reportAvailable(kind);
            if ~available
                error('patworks:app:ReportUnavailable', 'No %s report: %s', kind, why);
            end
            folder = string(folder);
            if strlength(folder) == 0
                folder = obj.askFolder(kind);
                if strlength(folder) == 0
                    obj.setStatus("No report written (cancelled)");
                    return
                end
            end
            folder = normalizeFolder(folder);
            stopwatch = tic;
            obj.runReport(kind, folder);
            obj.Reports(end+1, :) = {kind, folder};
            obj.refreshView("Wrote the " + kind + " report to " + folder, toc(stopwatch), Inf);
        end

        % ---- result -------------------------------------------------------

        function value = result(obj)
            %RESULT - The statistics, predictions, comparison, assessment and reports
            %   R = RESULT(APP) returns a struct with
            %       Statistics    - regressionStatistics(...).Summary: Cohort,
            %                       N, RMSE, Bias, SEP, R2, Slope, Intercept,
            %                       Syx; one row for the calibration fit,
            %                       the CV (with CV=) and each other cohort
            %       Predictions   - table: Row, SampleID, Cohort, Reference,
            %                       Predicted, Residual (every row)
            %       TestPredicted - predict(FITTED, ...) of the rows that are
            %                       not calibration ([] when there are none)
            %       Comparison    - pairedModelComparison with Baseline on
            %                       the cohort ([] without one)
            %       Assessment    - assessMethodPerformance of the cohort
            %                       ([] when there is no cohort or it cannot
            %                       be assessed)
            %       Reports       - table Kind, Folder of the reports written
            %       Restore       - reopens the window as it is (Restore=)
            %   All but Restore are identical (isequal) to what
            %   generateCode(APP) makes.
            %
            %   See also generateCode, writeReport
            arguments
                obj (1,1) patworks.app.Validation
            end
            state = obj.State;
            testPredicted = [];
            if any(~obj.IsCal)
                if obj.InputKind == "data"
                    testPredicted = obj.Predicted(~obj.IsCal, :);
                else
                    testPredicted = obj.Predicted(numel(obj.YRef) - size(obj.TestInput, 1) + 1:end, :);
                end
            end
            compared = obj.comparisonFor(state.Cohort);
            assessed = obj.assessmentFor(state);
            value = struct('Statistics', obj.StatisticsTable, 'Predictions', obj.predictionTable(), ...
                'TestPredicted', testPredicted, 'Comparison', [], 'Assessment', [], ...
                'Reports', obj.Reports);
            value.Comparison = compared.Value;
            value.Assessment = assessed.Value;
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The predictions, statistics, comparison, assessment and reports as a script
            %   CODE = generateCode(APP) uses only public API. It reads the
            %   fitted model, the data, cv and baseline you passed (see the
            %   *Name options) and defines statistics, predictions,
            %   testPredicted, comparison, assessment and reports, identical
            %   to result(APP). The reports are written under outputRoot,
            %   defined at the top: set it to a new folder to write them
            %   again.
            %
            %   See also result
            arguments
                obj (1,1) patworks.app.Validation
            end
            state = obj.State;
            lines = "% Validation of a fitted model in patworks.app.Validation";
            if obj.TestSeen && state.Cohort ~= ""
                lines(end+1) = "% Note: the " + lower(state.Cohort) + " rows were seen before this " + ...
                    "model was chosen: their statistics are not an independent estimate.";
            end
            [root, relative] = obj.reportRoot();
            if strlength(root) > 0
                lines(end+1) = "outputRoot = " + textLiteral(root) + ";   % the folder the reports are written under";
            end
            [n, lines] = obj.codeNames(lines);
            c = obj.PredColumn;
            meta = "";
            if obj.InputKind == "matrix+axis"
                meta = ", Metadata=context";
            end
            % Data, cohorts and predictions.
            lines = [lines, obj.dataLines(n, meta)];
            % Statistics.
            cvTruth = "";
            if ~isempty(obj.CV)
                k = obj.CVColumn;
                cvTruth = n.CV + ".PooledTruth(:, " + k + ")";
                lines = [lines, "", "% Statistics: calibration fit, cross-validation, then the other rows", ...
                    "reference = [y(isCal); " + cvTruth + "; y(~isCal)];", ...
                    "estimate = [predicted(isCal, " + c + "); " + n.CV + ".PooledPredictions(:, " + k + ...
                        "); predicted(~isCal, " + c + ")];", ...
                    "labels = [repmat(""Calibration (fit)"", nnz(isCal), 1); repmat(""Calibration (CV)"", size(" + ...
                        cvTruth + ", 1), 1); cohort(~isCal)];"];
            else
                lines = [lines, "", "% Statistics: calibration fit, then the other rows", ...
                    "reference = [y(isCal); y(~isCal)];", ...
                    "estimate = [predicted(isCal, " + c + "); predicted(~isCal, " + c + ")];", ...
                    "labels = [repmat(""Calibration (fit)"", nnz(isCal), 1); cohort(~isCal)];"];
            end
            lines = [lines, "known = isfinite(reference);", ...
                "summary = patworks.metrics.regressionStatistics(reference(known), estimate(known), Cohorts=labels(known));", ...
                "statistics = summary.Summary(:, [""Cohort"" ""N"" ""RMSE"" ""Bias"" ""SEP"" ""R2"" ""Slope"" ""Intercept"" ""Syx""]);", ...
                "predictions = table((1:numel(y)).', ids, cohort, y, predicted(:, " + c + "), predicted(:, " + c + ...
                    ") - y, DimensionNames=[""Sample"" ""Variables""], ...", ...
                "    VariableNames=[""Row"" ""SampleID"" ""Cohort"" ""Reference"" ""Predicted"" ""Residual""]);"];
            % Comparison with the baseline.
            cohortText = textLiteral(state.Cohort);
            compared = obj.comparisonFor(state.Cohort);
            if ~isempty(compared.Value)
                lines = [lines, "", "% Paired comparison with the baseline on the " + lower(state.Cohort) + " rows"];
                if obj.InputKind == "data"
                    lines(end+1) = "baselinePredicted = predict(" + n.Baseline + ", " + n.Data + ");";
                else
                    lines(end+1) = "baselinePredicted = [predict(" + n.Baseline + ", " + n.Data + meta + ...
                        "); predict(" + n.Baseline + ", Xtest" + meta + ")];";
                end
                lines = [lines, "pairRows = find(cohort == " + cohortText + " & isfinite(y));", ...
                    "evidence = table(""row "" + pairRows, ids(pairRows), y(pairRows), " + ...
                        "VariableNames=[""SampleID"" ""SpecimenID"" ""Observed""]);", ...
                    "baselineRows = evidence;", ...
                    "baselineRows.Predicted = baselinePredicted(pairRows, " + obj.BaselineColumn + ");", ...
                    "candidateRows = evidence;", ...
                    "candidateRows.Predicted = predicted(pairRows, " + c + ");", ...
                    "comparison = patworks.metrics.pairedModelComparison(baselineRows, candidateRows, " + ...
                        "ModelNames=[""Baseline"" ""This model""]);"];
            end
            % Method performance.
            assessed = obj.assessmentFor(state);
            if ~isempty(assessed.Value)
                lines = [lines, "", "% Method performance of the " + lower(state.Cohort) + " rows", ...
                    "studyRows = find(cohort == " + cohortText + ");", ...
                    "study = table(y(studyRows), predicted(studyRows, " + c + "), ids(studyRows), " + ...
                        "VariableNames=[""Reference"" ""Result"" ""ReportID""]);"];
                for field = string(fieldnames(obj.StudyColumns)).'
                    lines(end+1) = "study." + field + " = " + n.Data + ".Samples." + ...
                        columnText(obj.StudyColumns.(field)) + "(studyRows);"; %#ok<AGROW>
                end
                args = obj.assessArguments(state.Study);
                text = "assessment = patworks.validation.assessMethodPerformance(study";
                for k = 1:2:numel(args)
                    text = text + ", " + args{k} + "=" + valueLiteral(args{k + 1});
                end
                lines(end+1) = text + ");";
            end
            % Reports.
            lines = [lines, "", "reports = table(strings(0, 1), strings(0, 1), VariableNames=[""Kind"" ""Folder""]);"];
            for k = 1:height(obj.Reports)
                kind = obj.Reports.Kind(k);
                if strlength(relative(k)) > 0
                    lines(end+1) = "folder = fullfile(outputRoot, " + textLiteral(relative(k)) + ");"; %#ok<AGROW>
                else
                    lines(end+1) = "folder = " + textLiteral(obj.Reports.Folder(k)) + ";"; %#ok<AGROW>
                end
                lines = [lines, obj.reportLines(kind, n, meta), ...
                    "reports(end+1, :) = {" + textLiteral(kind) + ", folder};"]; %#ok<AGROW>
            end
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the results you hand back
            %   R = patworks.app.Validation.pick(FITTED, D, ...) opens the
            %   window like patworks.app.Validation(FITTED, D, ...) and waits.
            %   R is result(APP) when you press "Use results" and [] when you
            %   close the window.
            %
            %   See also result, commit
            args = varargin;
            given = ["FittedName", "VariableName"];
            for k = 1:min(2, numel(args))
                name = "";
                try
                    name = string(inputname(k));
                catch
                    % An expression, or fewer inputs.
                end
                isText = @(a) isStringScalar(a) || (ischar(a) && isrow(a));
                if strlength(name) > 0 && ~isText(args{k}) && ...
                        ~any(cellfun(@(a) isText(a) && strcmpi(a, given(k)), args))
                    args = [args, {char(given(k)), name}]; %#ok<AGROW>
                end
            end
            app = patworks.app.Validation(args{:});
            value = app.waitForResult();
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Check the candidate; compute what the shown view needs.
            if candidate.Cohort ~= "" && ~ismember(candidate.Cohort, obj.Cohorts)
                error('patworks:app:Cohort', 'The data has no %s rows.', lower(candidate.Cohort));
            end
            checkStudy(candidate.Study, obj.unitChoices());
            obj.comparisonFor(candidate.Cohort);
            if obj.ViewName == "methodPerformance"
                obj.assessmentFor(candidate);
            end
        end

        function fields = restoreFields(obj)
            % The view settings and the comparisons and assessments made so far.
            fields = struct('ViewName', obj.ViewName, 'ResidualAxis', obj.ResidualAxis, ...
                'Highlighted', obj.Highlighted, 'Condition', obj.Condition, ...
                'Evidence', obj.EvidenceName, ...
                'AssessmentKeys', {keys(obj.AssessmentCache)}, ...
                'Assessments', {values(obj.AssessmentCache)}, ...
                'ComparisonKeys', {keys(obj.ComparisonCache)}, ...
                'Comparisons', {values(obj.ComparisonCache)});
        end

        function state = restoreState(obj, restore, sameInput)
            % The view settings of RESTORE; its results only for the same inputs.
            fields = restore.Fields;
            if isfield(fields, 'ViewName') && ismember(string(fields.ViewName), obj.ViewNames)
                obj.ViewName = string(fields.ViewName);
            end
            if isfield(fields, 'ResidualAxis') && ismember(string(fields.ResidualAxis), ["reference", "sample"])
                obj.ResidualAxis = string(fields.ResidualAxis);
            end
            if isfield(fields, 'Highlighted') && isnumeric(fields.Highlighted) && ...
                    isscalar(fields.Highlighted) && fields.Highlighted >= 0 && ...
                    fields.Highlighted <= numel(obj.IsCal) && fields.Highlighted == fix(fields.Highlighted)
                obj.Highlighted = fields.Highlighted;
            end
            if isfield(fields, 'Condition')
                obj.Condition = string(fields.Condition);
            end
            if isfield(fields, 'Evidence') && ismember(string(fields.Evidence), obj.EvidenceTables)
                obj.EvidenceName = string(fields.Evidence);
            end
            if sameInput
                refill(obj.AssessmentCache, fields, 'AssessmentKeys', 'Assessments');
                refill(obj.ComparisonCache, fields, 'ComparisonKeys', 'Comparisons');
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
        end

        function stamp = inputStamp(obj)
            % Model, data, references, CV, baseline and study columns: what every result depends on.
            if obj.StampCache == ""
                obj.StampCache = patworks.app.internal.AppWindow.fingerprint(obj.Fitted, obj.Data, ...
                    obj.TestInput, obj.YRef, obj.CV, obj.Baseline, obj.MetaArgs, obj.ResponseIndex, ...
                    obj.StudyColumns, obj.Units);
            end
            stamp = obj.StampCache;
        end

        function draw(obj)
            obj.syncControls();
            obj.phase("controls");
            names = obj.ViewNames;
            panels = [obj.UI.PredictionPanel, obj.UI.ComparePanel, obj.UI.PerformancePanel];
            for k = 1:numel(names)
                shown = matlab.lang.OnOffSwitchState(names(k) == obj.ViewName);
                if panels(k).Visible ~= shown
                    panels(k).Visible = shown;
                end
            end
            switch obj.ViewName
                case "prediction"
                    obj.drawPrediction();
                    obj.phase("predicted and residuals");
                case "compare"
                    obj.drawComparison();
                    obj.phase("comparison");
                otherwise
                    obj.drawPerformance();
                    obj.phase("method performance");
            end
        end

        function tf = sameResult(~, a, b)
            % The study keeps NaN for a criterion that is not set.
            tf = isequaln(a, b);
        end

        function text = describeResult(obj, ~)
            text = "the validation results";
            if obj.State.Cohort ~= ""
                text = text + " (" + lower(obj.State.Cohort) + " rows)";
            end
        end

        function navigate(obj, offset)
            % ↑ ↓ move the mark to the previous or next row.
            count = numel(obj.IsCal);
            index = obj.Highlighted + offset;
            if obj.Highlighted == 0
                index = 1;
                if offset < 0
                    index = count;
                end
            end
            obj.highlightSample(min(count, max(1, index)));
        end

        function handled = onKey(obj, event)
            % 1 2 3 switch the view; Esc clears the mark.
            handled = false;
            if ~isempty(event.Modifier)
                return
            end
            switch lower(string(event.Key))
                case {"1", "numpad1"}
                    handled = true;
                    obj.showView("prediction");
                case {"2", "numpad2"}
                    handled = true;
                    obj.showView("compare");
                case {"3", "numpad3"}
                    handled = true;
                    obj.showView("methodPerformance");
                case "escape"
                    handled = obj.Highlighted > 0;
                    if handled
                        obj.highlightSample(0);
                    end
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "1 2 3", "Prediction, Compare, Method performance"; ...
                "↑ ↓", "Mark the previous or next row"; ...
                "Ctrl+C", "Copy the results as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help; clear the marked sample"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click", "A point: name the sample, ring it in every plot (Esc or a click on empty space clears)"; ...
                "Drag", "Pan a plot"; ...
                "Scroll", "Zoom"; ...
                "Double-click", "Show every point again (or Reset view)"];
        end
    end

    methods (Access = private)
        % ---- inputs -------------------------------------------------------

        function readFitted(obj, fitted)
            if ~(isobject(fitted) && isscalar(fitted) && ismethod(fitted, 'predict'))
                error('patworks:app:FittedModel', ...
                    'Pass a fitted model with predict (a fitted patworks.Pipeline, e.g. result(...).Fitted of patworks.app.Model).');
            end
            if isprop(fitted, 'IsFitted') && ~fitted.IsFitted
                error('patworks:app:NotFitted', 'The model is not fitted: pass fit(model, cal, y).');
            end
            if patworks.internal.isClassifier(fitted)
                error('patworks:app:Task', ...
                    'The Validation window takes a regression model; classifiers have their reports in patworks.app.Classification.');
            end
            obj.Fitted = fitted;
            final = fitted;
            while isa(final, 'patworks.Pipeline') && ~isempty(final.Steps)
                final = final.Steps{end};
            end
            obj.IsPLS = isa(final, 'patworks.regression.PLS');
        end

        function readData(obj, data, y, options)
            if isa(data, 'patworks.SpectralData')
                obj.readSpectralData(data, y, options);
            elseif isnumeric(data) && ~isempty(data)
                obj.readMatrix(data, y, options);
            else
                error('patworks:app:DataType', ...
                    'Pass the data as a patworks.SpectralData (with roles) or a numeric matrix X with Y.');
            end
            obj.Keys = patworks.app.internal.SampleSelection(obj.SampleIDs);
            calY = obj.YRef(obj.IsCal);
            if any(~isfinite(calY))
                error('patworks:app:ResponseValues', 'Every calibration row needs a finite reference value.');
            end
            if numel(calY) < 2
                error('patworks:app:TooFewSamples', 'The window needs at least two calibration rows.');
            end
            columns = size(obj.Predicted, 2);
            if columns == 1
                obj.PredColumn = 1;
            elseif obj.ResponseIndex <= columns
                obj.PredColumn = obj.ResponseIndex;
            else
                error('patworks:app:Response', 'The model predicts %d responses; Response %d is not one of them.', ...
                    columns, obj.ResponseIndex);
            end
            obj.Cohorts = reshape(unique(obj.CohortLabel(~obj.IsCal), 'stable'), 1, []);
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
                error('patworks:app:NoResponse', 'The data has no response (Y) to validate against.');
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
            obj.DataName = data.Name;
            obj.InputKind = "data";
            W = patworks.app.internal.WindowInput;
            [isCal, ~, cohort] = W.roles(data, "the model was fitted on those rows");
            obj.IsCal = isCal;
            obj.HasRoles = any(~isCal);
            if obj.HasRoles
                obj.CohortLabel = cohort;
            else
                obj.CohortLabel = repmat("Calibration", data.NumSamples, 1);
            end
            obj.SampleIDs = W.sampleIDs(data);
            obj.Data = data;
            obj.YRef = data.Y(:, obj.ResponseIndex);
            obj.Predicted = predict(obj.Fitted, data);
        end

        function readMatrix(obj, X, y, options)
            if ~(ismatrix(X) && isreal(X))
                error('patworks:app:DataType', 'Pass a patworks.SpectralData or a numeric matrix X.');
            end
            [count, width] = size(X);
            if isempty(y) || ~(isnumeric(y) && isreal(y) && isvector(y) && numel(y) == count)
                error('patworks:app:TargetSize', 'Y must hold one reference value per row of X (%d).', count);
            end
            if ~(isnumeric(options.Response) && isequal(options.Response, 1))
                error('patworks:app:OptionWithData', 'Response= is for a SpectralData; pass Y with a matrix.');
            end
            if ~isempty(fieldnames(options.StudyColumns))
                error('patworks:app:OptionWithData', 'StudyColumns= names Samples columns of a SpectralData.');
            end
            obj.InputKind = "matrix";
            if ~isempty(options.Axis)
                if ~isvector(options.Axis) || numel(options.Axis) ~= width
                    error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                end
                obj.InputKind = "matrix+axis";
                obj.MetaArgs = {'Metadata', struct('XAxis', reshape(double(options.Axis), 1, []))};
            end
            if ~isempty(options.TestY) && isempty(options.Test)
                error('patworks:app:TestSize', 'TestY needs Test, the test spectra it belongs to.');
            end
            obj.Data = X;
            obj.IsCal = true(count, 1);
            obj.CohortLabel = repmat("Calibration", count, 1);
            obj.SampleIDs = "Sample " + string((1:count).');
            if isempty(options.Test)
                obj.YRef = y(:);
                obj.Predicted = obj.predictWith(obj.Fitted, X);
                return
            end
            test = options.Test;
            if ~ismatrix(test) || size(test, 2) ~= width
                error('patworks:app:TestSize', 'Test must have one column per variable of X (%d).', width);
            end
            tests = size(test, 1);
            if ~isempty(options.TestY)
                if ~isvector(options.TestY) || numel(options.TestY) ~= tests
                    error('patworks:app:TestSize', 'TestY must hold one value per test spectrum.');
                end
                obj.TestYGiven = true;
                obj.YRef = [y(:); options.TestY(:)];
            else
                obj.YRef = [y(:); nan(tests, 1)];
            end
            obj.TestInput = test;
            obj.HasRoles = true;
            obj.IsCal = [true(count, 1); false(tests, 1)];
            obj.CohortLabel = [repmat("Calibration", count, 1); repmat("Test", tests, 1)];
            obj.SampleIDs = ["Sample " + string((1:count).'); "Test " + string((1:tests).')];
            testPredicted = obj.predictWith(obj.Fitted, test);
            obj.Predicted = [obj.predictWith(obj.Fitted, X); testPredicted];
        end

        function readCV(obj, cv)
            if isempty(cv)
                return
            end
            if ~(isstruct(cv) && isscalar(cv) && all(isfield(cv, {'PooledTruth', 'PooledPredictions'})))
                error('patworks:app:CV', ...
                    'CV must be a crossValidate result (with PooledTruth and PooledPredictions), e.g. result(...).CV of patworks.app.Model.');
            end
            columns = size(cv.PooledTruth, 2);
            if columns == 1
                obj.CVColumn = 1;
            elseif obj.ResponseIndex <= columns
                obj.CVColumn = obj.ResponseIndex;
            else
                error('patworks:app:CV', 'CV has %d responses; Response %d is not one of them.', ...
                    columns, obj.ResponseIndex);
            end
            if isempty(cv.PooledTruth) || ~isequal(size(cv.PooledTruth), size(cv.PooledPredictions))
                error('patworks:app:CV', 'CV holds no held-out predictions.');
            end
            obj.CV = cv;
        end

        function readBaseline(obj, baseline)
            if isempty(baseline)
                return
            end
            if ~(isobject(baseline) && isscalar(baseline) && ismethod(baseline, 'predict'))
                error('patworks:app:FittedModel', 'Baseline must be another fitted model with predict.');
            end
            if isprop(baseline, 'IsFitted') && ~baseline.IsFitted
                error('patworks:app:NotFitted', 'The baseline model is not fitted.');
            end
            obj.Baseline = baseline;
            if obj.InputKind == "data"
                predicted = predict(baseline, obj.Data);
            elseif isempty(obj.TestInput)
                predicted = obj.predictWith(baseline, obj.Data);
            else
                predicted = [obj.predictWith(baseline, obj.Data); obj.predictWith(baseline, obj.TestInput)];
            end
            columns = size(predicted, 2);
            if columns == 1
                obj.BaselineColumn = 1;
            elseif obj.ResponseIndex <= columns
                obj.BaselineColumn = obj.ResponseIndex;
            else
                error('patworks:app:Response', 'The baseline predicts %d responses; Response %d is not one of them.', ...
                    columns, obj.ResponseIndex);
            end
            obj.BaselinePredicted = predicted;
        end

        function readStudyColumns(obj, columns)
            names = string(fieldnames(columns)).';
            unknown = setdiff(names, obj.StudyFields);
            if ~isempty(unknown)
                error('patworks:app:StudyColumns', 'StudyColumns fields are %s; not %s.', ...
                    strjoin(obj.StudyFields, ", "), strjoin(unknown, ", "));
            end
            mapped = struct();
            for name = names
                column = columns.(name);
                if ~((isstring(column) && isscalar(column)) || (ischar(column) && isrow(column))) || ...
                        ~ismember(string(column), string(obj.Data.Samples.Properties.VariableNames))
                    error('patworks:app:StudyColumns', ...
                        'StudyColumns.%s must name a column of the data''s Samples table.', name);
                end
                mapped.(name) = string(column);
            end
            obj.StudyColumns = mapped;
        end

        function cohort = startCohort(obj, given)
            if strlength(given) > 0
                cohort = obj.matchCohort(given);
            elseif isempty(obj.Cohorts)
                cohort = "";
            elseif any(lower(obj.Cohorts) == "test")
                cohort = obj.Cohorts(find(lower(obj.Cohorts) == "test", 1));
            else
                cohort = obj.Cohorts(1);
            end
        end

        function cohort = matchCohort(obj, name)
            match = find(lower(obj.Cohorts) == lower(name), 1);
            if isempty(match)
                available = "none";
                if ~isempty(obj.Cohorts)
                    available = strjoin(lower(obj.Cohorts), ", ");
                end
                error('patworks:app:Cohort', 'No %s rows: the roles other than calibration are %s.', ...
                    lower(name), available);
            end
            cohort = obj.Cohorts(match);
        end

        function study = startStudy(obj, options)
            study = defaultStudy();
            for name = string(fieldnames(study)).'
                study.(name) = normalizeStudyValue(name, options.(name));
            end
            checkStudy(study, obj.unitChoices());
        end

        function units = unitChoices(obj)
            % The study columns that can be the independent unit.
            units = ["ReportID", intersect(["Preparation", "Day", "Analyst", "Instrument", "Lab"], ...
                string(fieldnames(obj.StudyColumns)).', 'stable')];
        end

        % ---- computation (public API only) ------------------------------

        function values = predictWith(obj, model, rows)
            % predict as the code calls it (Metadata=context with an axis).
            if isempty(obj.MetaArgs)
                values = predict(model, rows);
            else
                values = predict(model, rows, Metadata=obj.MetaArgs{2});
            end
        end

        function statistics = computeStatistics(obj)
            % The statistics table, as the generated code computes it.
            y = obj.YRef;
            isCal = obj.IsCal;
            c = obj.PredColumn;
            predicted = obj.Predicted;
            cohort = obj.CohortLabel;
            if ~isempty(obj.CV)
                k = obj.CVColumn;
                reference = [y(isCal); obj.CV.PooledTruth(:, k); y(~isCal)];
                estimate = [predicted(isCal, c); obj.CV.PooledPredictions(:, k); predicted(~isCal, c)];
                labels = [repmat("Calibration (fit)", nnz(isCal), 1); ...
                    repmat("Calibration (CV)", size(obj.CV.PooledTruth(:, k), 1), 1); cohort(~isCal)];
            else
                reference = [y(isCal); y(~isCal)];
                estimate = [predicted(isCal, c); predicted(~isCal, c)];
                labels = [repmat("Calibration (fit)", nnz(isCal), 1); cohort(~isCal)];
            end
            known = isfinite(reference);
            summary = patworks.metrics.regressionStatistics(reference(known), estimate(known), ...
                Cohorts=labels(known));
            statistics = summary.Summary(:, ["Cohort" "N" "RMSE" "Bias" "SEP" "R2" "Slope" "Intercept" "Syx"]);
        end

        function value = predictionTable(obj)
            y = obj.YRef;
            c = obj.PredColumn;
            value = table((1:numel(y)).', obj.SampleIDs, obj.CohortLabel, y, obj.Predicted(:, c), ...
                obj.Predicted(:, c) - y, 'DimensionNames', {'Sample', 'Variables'}, ...
                'VariableNames', {'Row', 'SampleID', 'Cohort', 'Reference', 'Predicted', 'Residual'});
        end

        function entry = comparisonFor(obj, cohort)
            % pairedModelComparison on the COHORT rows, computed once per cohort.
            entry = struct('Value', [], 'Message', "");
            if isempty(obj.Baseline)
                entry.Message = "Pass Baseline= (another fitted model) to compare it with this one on the same rows.";
                return
            end
            if cohort == ""
                entry.Message = "The data has no test or validation rows to compare the models on.";
                return
            end
            key = char(cohort);
            if isKey(obj.ComparisonCache, key)
                entry = obj.ComparisonCache(key);
                return
            end
            y = obj.YRef;
            pairRows = find(obj.CohortLabel == cohort & isfinite(y));
            if numel(pairRows) < 2
                entry.Message = "The " + lower(cohort) + " rows need at least two reference values to compare the models.";
            else
                ids = obj.SampleIDs;
                evidence = table("row " + pairRows, ids(pairRows), y(pairRows), ...
                    'VariableNames', {'SampleID', 'SpecimenID', 'Observed'});
                baselineRows = evidence;
                baselineRows.Predicted = obj.BaselinePredicted(pairRows, obj.BaselineColumn);
                candidateRows = evidence;
                candidateRows.Predicted = obj.Predicted(pairRows, obj.PredColumn);
                try
                    entry.Value = patworks.metrics.pairedModelComparison(baselineRows, candidateRows, ...
                        ModelNames=["Baseline" "This model"]);
                catch problem
                    entry.Message = "Not compared: " + string(problem.message);
                end
            end
            obj.ComparisonCache(key) = entry;
        end

        function entry = assessmentFor(obj, state)
            % assessMethodPerformance of the cohort with the state's settings, computed once.
            entry = struct('Value', [], 'Message', "");
            if state.Cohort == ""
                entry.Message = "The data has no test or validation rows to assess.";
                return
            end
            key = char(patworks.app.internal.AppWindow.fingerprint(state.Cohort, state.Study));
            if isKey(obj.AssessmentCache, key)
                entry = obj.AssessmentCache(key);
                return
            end
            studyRows = find(obj.CohortLabel == state.Cohort);
            study = table(obj.YRef(studyRows), obj.Predicted(studyRows, obj.PredColumn), ...
                obj.SampleIDs(studyRows), 'VariableNames', {'Reference', 'Result', 'ReportID'});
            for field = string(fieldnames(obj.StudyColumns)).'
                column = obj.Data.Samples.(obj.StudyColumns.(field));
                study.(field) = column(studyRows);
            end
            args = obj.assessArguments(state.Study);
            try
                entry.Value = patworks.validation.assessMethodPerformance(study, args{:});
            catch problem
                entry.Message = "Not assessed: " + string(problem.message);
            end
            obj.AssessmentCache(key) = entry;
        end

        function args = assessArguments(obj, study)
            % The name-value options of assessMethodPerformance: Units, then
            % every setting that differs from the function's default.
            args = {};
            if strlength(obj.Units) > 0
                args = {'Units', obj.Units};
            end
            defaults = defaultStudy();
            for name = string(fieldnames(study)).'
                if ~isequaln(study.(name), defaults.(name))
                    args = [args, {char(name), study.(name)}]; %#ok<AGROW>
                end
            end
        end

        % ---- reports ------------------------------------------------------

        function [available, why] = reportAvailable(obj, kind)
            available = true;
            why = "";
            switch kind
                case "validation"
                    if isempty(obj.CV)
                        [available, why] = deal(false, "pass CV= (a crossValidate result) for the CV report.");
                    end
                case "model"
                    if ~obj.IsPLS
                        [available, why] = deal(false, ...
                            "writeModelReport documents a PLS model (or a Pipeline ending in PLS) only.");
                    end
                case "comparison"
                    entry = obj.comparisonFor(obj.State.Cohort);
                    if isempty(entry.Value)
                        [available, why] = deal(false, lowerFirst(entry.Message));
                    end
                otherwise
                    entry = obj.assessmentFor(obj.State);
                    if isempty(entry.Value)
                        [available, why] = deal(false, lowerFirst(entry.Message));
                    end
            end
        end

        function folder = askFolder(obj, kind)
            % A new folder KIND-yyyyMMdd-HHmmss in a parent the user picks.
            if ~isempty(obj.ReportFolderFcn)
                folder = string(obj.ReportFolderFcn(kind));
                return
            end
            parent = uigetdir(pwd, char("Choose the parent folder of the new " + kind + " report"));
            folder = "";
            if ~isequal(parent, 0)
                folder = string(fullfile(parent, kind + "-" + ...
                    string(datetime('now', 'Format', 'yyyyMMdd-HHmmss'))));
            end
        end

        function runReport(obj, kind, folder)
            % The writer call of the generated code, with the window's values.
            state = obj.State;
            switch kind
                case "validation"
                    patworks.validation.writeValidationReport(obj.CV, OutputFolder=folder);
                case "model"
                    y = obj.YRef;
                    if obj.InputKind == "data"
                        args = {'Metadata', struct("XAxis", obj.Data.Axis)};
                        reportRows = find(obj.CohortLabel == state.Cohort & isfinite(y));
                        if ~isempty(reportRows)
                            args = [{'XTest', obj.Data.X(reportRows, :), 'YTest', y(reportRows)}, args];
                        end
                        patworks.validation.writeModelReport(obj.Fitted, obj.Data.X(obj.IsCal, :), ...
                            y(obj.IsCal), args{:}, OutputFolder=folder);
                    else
                        args = {};
                        count = size(obj.Data, 1);
                        if obj.TestYGiven
                            ytest = y(count + 1:end);
                            known = isfinite(ytest(:));
                            args = {'XTest', obj.TestInput(known, :), 'YTest', ytest(known)};
                        end
                        if ~isempty(obj.MetaArgs)
                            args = [args, obj.MetaArgs];
                        end
                        patworks.validation.writeModelReport(obj.Fitted, obj.Data, y(obj.IsCal), args{:}, ...
                            OutputFolder=folder);
                    end
                case "comparison"
                    compared = obj.comparisonFor(state.Cohort);
                    patworks.validation.writePairedModelReport(compared.Value, OutputFolder=folder);
                otherwise
                    assessed = obj.assessmentFor(state);
                    patworks.validation.writeMethodPerformanceReport(assessed.Value, folder);
            end
        end

        function lines = reportLines(obj, kind, n, meta)
            % The writer call of one report (folder is defined before it).
            switch kind
                case "validation"
                    lines = "patworks.validation.writeValidationReport(" + n.CV + ", OutputFolder=folder);";
                case "model"
                    if obj.InputKind == "data"
                        test = "";
                        if any(obj.CohortLabel == obj.State.Cohort & isfinite(obj.YRef))
                            lines = "reportRows = find(cohort == " + textLiteral(obj.State.Cohort) + " & isfinite(y));";
                            test = "XTest=" + n.Data + ".X(reportRows, :), YTest=y(reportRows), ";
                        else
                            lines = strings(1, 0);
                        end
                        lines(end+1) = "patworks.validation.writeModelReport(" + n.Fitted + ", " + n.Data + ...
                            ".X(isCal, :), y(isCal), " + test + "Metadata=struct(""XAxis"", " + n.Data + ...
                            ".Axis), OutputFolder=folder);";
                    else
                        test = "";
                        if obj.TestYGiven
                            test = "XTest=Xtest(isfinite(ytest(:)), :), YTest=ytest(isfinite(ytest(:))), ";
                        end
                        if meta ~= ""
                            test = test + "Metadata=context, ";
                        end
                        lines = "patworks.validation.writeModelReport(" + n.Fitted + ", " + n.Data + ...
                            ", y(isCal), " + test + "OutputFolder=folder);";
                    end
                case "comparison"
                    lines = "patworks.validation.writePairedModelReport(comparison, OutputFolder=folder);";
                otherwise
                    lines = "patworks.validation.writeMethodPerformanceReport(assessment, folder);";
            end
        end

        function [root, relative] = reportRoot(obj)
            % outputRoot: the parent of the first report; the folders under it by name.
            root = "";
            relative = strings(height(obj.Reports), 1);
            if height(obj.Reports) == 0
                return
            end
            [parent, ~, ~] = fileparts(obj.Reports.Folder(1));
            root = string(parent);
            for k = 1:height(obj.Reports)
                [parent, name, extension] = fileparts(obj.Reports.Folder(k));
                if string(parent) == root && isequal(string(fullfile(root, name + extension)), obj.Reports.Folder(k))
                    relative(k) = name + extension;
                end
            end
        end

        % ---- code ---------------------------------------------------------

        function [n, lines] = codeNames(obj, lines)
            % The names the script reads, clear of the names it assigns.
            W = patworks.app.internal.WindowInput;
            assigned = ["role", "isCal", "cohort", "y", "ids", "predicted", "testPredicted", "reference", ...
                "estimate", "labels", "known", "summary", "statistics", "predictions", "baselinePredicted", ...
                "pairRows", "evidence", "baselineRows", "candidateRows", "comparison", "studyRows", "study", ...
                "assessment", "outputRoot", "reports", "folder", "reportRows", "context", "Xtest", "ytest"];
            n = struct();
            fallback = "data";
            if obj.InputKind ~= "data"
                fallback = "Xcal";
            end
            [n.Data, lines] = patworks.app.internal.scriptName(W.codeName(obj.Names.Data, fallback), lines, assigned);
            [n.Fitted, lines] = patworks.app.internal.scriptName(W.codeName(obj.Names.Fitted, "fitted"), lines, assigned);
            n.CV = "";
            if ~isempty(obj.CV)
                [n.CV, lines] = patworks.app.internal.scriptName(W.codeName(obj.Names.CV, "cv"), lines, assigned);
            end
            n.Baseline = "";
            if ~isempty(obj.Baseline)
                [n.Baseline, lines] = patworks.app.internal.scriptName(W.codeName(obj.Names.Baseline, "baseline"), ...
                    lines, assigned);
            end
            n.Y = "";
            if obj.InputKind ~= "data"
                [n.Y, lines] = patworks.app.internal.scriptName(W.codeName(obj.Names.Y, "ycal"), lines, assigned);
            end
        end

        function lines = dataLines(obj, n, meta)
            % Rows, cohorts, references and predictions of the script.
            D = n.Data;
            if obj.InputKind == "data"
                if obj.HasRoles
                    lines = ["role = string(" + D + ".Samples.Role);", ...
                        "isCal = lower(role) == ""calibration"";", ...
                        "cohort = upper(extractBefore(role, 2)) + extractAfter(role, 1);"];
                else
                    lines = ["isCal = true(" + D + ".NumSamples, 1);", ...
                        "cohort = repmat(""Calibration"", " + D + ".NumSamples, 1);"];
                end
                lines = [lines, "y = " + D + ".Y(:, " + obj.ResponseIndex + ");   % " + obj.ResponseLabel, ...
                    "ids = string(" + D + ".SampleID);", ...
                    "predicted = predict(" + n.Fitted + ", " + D + ");"];
                if obj.HasRoles
                    lines(end+1) = "testPredicted = predicted(~isCal, :);";
                end
                return
            end
            lines = strings(1, 0);
            if meta ~= ""
                lines(end+1) = "context = struct(""XAxis"", axisValues(:).');";
            end
            rows = "size(" + D + ", 1)";
            if isempty(obj.TestInput)
                lines = [lines, "y = " + n.Y + "(:);", ...
                    "isCal = true(" + rows + ", 1);", ...
                    "cohort = repmat(""Calibration"", " + rows + ", 1);", ...
                    "ids = ""Sample "" + (1:" + rows + ").';", ...
                    "predicted = predict(" + n.Fitted + ", " + D + meta + ");"];
                return
            end
            testY = "ytest(:)";
            if ~obj.TestYGiven
                testY = "nan(size(Xtest, 1), 1)";
            end
            lines = [lines, "testPredicted = predict(" + n.Fitted + ", Xtest" + meta + ");", ...
                "predicted = [predict(" + n.Fitted + ", " + D + meta + "); testPredicted];", ...
                "y = [" + n.Y + "(:); " + testY + "];", ...
                "isCal = [true(" + rows + ", 1); false(size(Xtest, 1), 1)];", ...
                "cohort = [repmat(""Calibration"", " + rows + ", 1); repmat(""Test"", size(Xtest, 1), 1)];", ...
                "ids = [""Sample "" + (1:" + rows + ").'; ""Test "" + (1:size(Xtest, 1)).'];"];
        end

        % ---- window -------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            side.RowHeight = {row, 'fit', 'fit', heading, row, heading, row, heading, row, ...
                heading, 'fit', heading, 2 * row + T.Spacing / 2, 'fit', '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            side.Scrollable = 'on';
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};

            summary = obj.dataSummary();
            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, ...
                'FontColor', T.MutedText, 'Tag', 'Summary');
            inputs = obj.inputSummary();
            obj.UI.Inputs = uilabel(side, 'Text', inputs, 'Tooltip', inputs, 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'Inputs', 'VerticalAlignment', 'top');
            obj.UI.Seen = uilabel(side, 'Text', '', 'WordWrap', 'on', 'FontColor', T.Error, ...
                'Tag', 'SeenNote', 'VerticalAlignment', 'top');

            T.heading(side, 'View');
            viewRow = uigridlayout(side, [1 3], 'ColumnWidth', {'1x', '1x', '1.6x'}, plain{:});
            labels = ["Prediction", "Compare", "Method performance"];
            tags = ["ViewPrediction", "ViewCompare", "ViewMethodPerformance"];
            for k = 1:3
                name = obj.ViewNames(k);
                obj.UI.(tags(k)) = uibutton(viewRow, 'Text', labels(k), 'Tag', tags(k), ...
                    'Tooltip', sprintf('%s view (%d)', labels(k), k), ...
                    'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.showView(name)));
            end

            T.heading(side, 'Cohort (compared and assessed)');
            items = cellstr(obj.Cohorts);
            data = cellstr(obj.Cohorts);
            if isempty(items)
                items = {'none'};
                data = {''};
            end
            obj.UI.Cohort = uidropdown(side, 'Tag', 'Cohort', 'Items', items, 'ItemsData', data, ...
                'Enable', matlab.lang.OnOffSwitchState(~isempty(obj.Cohorts)), ...
                'Tooltip', 'The rows the comparison and the method performance use (by role)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setCohort(source.Value)));

            T.heading(side, 'Prediction plots');
            plotRow = uigridlayout(side, [1 3], 'ColumnWidth', {'fit', '1x', 'fit'}, plain{:});
            uilabel(plotRow, 'Text', 'Residuals vs', 'FontColor', T.Text);
            obj.UI.ResidualAxis = uidropdown(plotRow, 'Tag', 'ResidualAxis', ...
                'Items', {'Reference value', 'Sample (row)'}, 'ItemsData', {'reference', 'sample'}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.residualsAgainst(source.Value)));
            uibutton(plotRow, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show every point again (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));

            T.heading(side, 'Method performance (assessMethodPerformance)');
            obj.Form = patworks.app.internal.SettingsForm(side, ...
                Callback=@(name, value) obj.guarded(@() obj.onStudyEdited(name, value)), EmptyText="");
            obj.own(obj.Form);

            T.heading(side, 'Reports');
            reportGrid = uigridlayout(side, [2 2], 'RowHeight', {row, row}, 'RowSpacing', T.Spacing / 2, plain{:});
            texts = ["CV report", "Model report", "Comparison report", "Method report"];
            tags = ["ReportValidation", "ReportModel", "ReportComparison", "ReportMethodPerformance"];
            for k = 1:4
                kind = obj.ReportKinds(k);
                obj.UI.(tags(k)) = uibutton(reportGrid, 'Text', texts(k) + "…", 'Tag', tags(k), ...
                    'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.writeReport(kind)));
            end
            obj.UI.ReportList = uilabel(side, 'Text', '', 'WordWrap', 'on', 'FontColor', T.MutedText, ...
                'Tag', 'ReportList', 'VerticalAlignment', 'top');

            obj.buildPlots();
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            area = obj.Layout.Plots;
            common = {'Padding', [0 0 0 0], 'RowSpacing', T.Spacing / 2, 'ColumnSpacing', T.Spacing, ...
                'BackgroundColor', T.Background};

            % Prediction: predicted vs reference, residuals, the statistics table.
            panel = uigridlayout(area, [3 1], 'RowHeight', {'1x', T.RowHeight, 150}, common{:}, ...
                'Tag', 'PredictionView');
            panel.Layout.Row = 1;
            panel.Layout.Column = 1;
            obj.UI.PredictionPanel = panel;
            holder = uipanel(panel, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'PlotArea');
            layout = tiledlayout(holder, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Layout.Stack = layout;
            obj.Views.Predicted = patworks.app.internal.ScatterView(nexttile(layout, 1), ...
                Title="Predicted vs reference", XLabel="Reference " + obj.ResponseLabel, ...
                YLabel="Predicted " + obj.ResponseLabel, Tag="PredictedPlot", MaxLabels=1, ...
                LegendLocation="northwest");
            obj.Views.Residuals = patworks.app.internal.ScatterView(nexttile(layout, 2), ...
                Title="Residuals", YLabel="Predicted − reference" + unitsText(obj.Units), ...
                Tag="ResidualPlot", MaxLabels=1);
            obj.Views.Predicted.setDiagonal(true);
            obj.Views.Residuals.setZeroLines(true, "y");
            obj.UI.StatisticsTitle = uilabel(panel, 'Text', 'Statistics (patworks.metrics.regressionStatistics)', ...
                'Tag', 'StatisticsTitle', 'FontName', T.FontName, 'FontSize', T.FontSize, ...
                'FontWeight', 'bold', 'FontColor', T.Text);
            obj.UI.Statistics = uitable(panel, 'Tag', 'Statistics', 'RowName', {}, ...
                'FontSize', T.HeaderFontSize, 'ColumnSortable', false);

            % Compare: |error| of the baseline against |error| of this model.
            panel = uigridlayout(area, [2 1], 'RowHeight', {'1x', 96}, common{:}, 'Tag', 'CompareView', ...
                'Visible', 'off');
            panel.Layout.Row = 1;
            panel.Layout.Column = 1;
            obj.UI.ComparePanel = panel;
            holder = uipanel(panel, 'BorderType', 'none', 'BackgroundColor', T.Background);
            layout = tiledlayout(holder, 1, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Views.Compare = patworks.app.internal.ScatterView(nexttile(layout, 1), ...
                Title="Absolute error: baseline vs this model", ...
                XLabel="|Baseline − reference|" + unitsText(obj.Units), ...
                YLabel="|This model − reference|" + unitsText(obj.Units), Tag="ComparePlot", MaxLabels=1);
            obj.Views.Compare.setDiagonal(true, "Equal error");
            obj.UI.Comparison = uitable(panel, 'Tag', 'ComparisonTable', 'RowName', {}, ...
                'FontSize', T.HeaderFontSize, 'ColumnSortable', false);

            % Method performance: conclusion, error and precision plots, criteria and evidence.
            panel = uigridlayout(area, [3 1], 'RowHeight', {'fit', '1x', 170}, common{:}, ...
                'Tag', 'PerformanceView', 'Visible', 'off');
            panel.Layout.Row = 1;
            panel.Layout.Column = 1;
            obj.UI.PerformancePanel = panel;
            top = uigridlayout(panel, [1 2], 'ColumnWidth', {'1x', 220}, common{:});
            obj.UI.Conclusion = uilabel(top, 'Text', '', 'Tag', 'Conclusion', 'WordWrap', 'on', ...
                'FontName', T.FontName, 'FontSize', T.FontSize, 'FontWeight', 'bold', 'FontColor', T.Text);
            obj.UI.Condition = uidropdown(top, 'Tag', 'Condition', 'Items', {'all'}, ...
                'Tooltip', 'Acquisition condition drawn', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showCondition(source.Value)));
            holder = uipanel(panel, 'BorderType', 'none', 'BackgroundColor', T.Background);
            layout = tiledlayout(holder, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Axes.Error = nexttile(layout, 1);
            obj.Axes.Precision = nexttile(layout, 2);
            set(obj.Axes.Error, 'Tag', 'ErrorPlot');
            set(obj.Axes.Precision, 'Tag', 'PrecisionPlot');
            bottom = uigridlayout(panel, [2 2], 'RowHeight', {T.RowHeight, '1x'}, ...
                'ColumnWidth', {250, '1x'}, common{:});
            uilabel(bottom, 'Text', 'Criteria (blank = none)', 'FontName', T.FontName, ...
                'FontWeight', 'bold', 'FontColor', T.Text);
            obj.UI.Evidence = uidropdown(bottom, 'Tag', 'Evidence', 'Items', cellstr(obj.EvidenceTables), ...
                'Tooltip', 'Assessment table shown', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showEvidence(source.Value)));
            obj.UI.Criteria = uitable(bottom, 'Tag', 'Criteria', 'RowName', {}, ...
                'ColumnName', {'Criterion', 'Limit'}, 'ColumnEditable', [false true], ...
                'ColumnWidth', {140, 'auto'}, 'FontSize', T.HeaderFontSize, ...
                'CellEditCallback', @(~, event) obj.guarded(@() obj.onCriterionEdited(event)));
            obj.UI.EvidenceTable = uitable(bottom, 'Tag', 'EvidenceTable', 'RowName', {}, ...
                'FontSize', T.HeaderFontSize, 'ColumnSortable', false);

            obj.Axes.Predicted = obj.Views.Predicted.Axes;
            obj.Axes.Residuals = obj.Views.Residuals.Axes;
            obj.Axes.Compare = obj.Views.Compare.Axes;
            for view = [obj.Views.Predicted, obj.Views.Residuals, obj.Views.Compare]
                obj.own(view);
                view.ResetFcn = @() obj.guarded(@() obj.resetView());
                obj.own(listener(view, 'PointsClicked', @(source, data) ...
                    obj.guarded(@() obj.onPointsClicked(source, data))));
            end
            obj.showStatistics();
        end

        function showStatistics(obj)
            % The statistics never change: one table, filled once.
            stats = obj.StatisticsTable;
            names = string(stats.Cohort);
            measure = repmat("RMSEP", numel(names), 1);
            measure(names == "Calibration (fit)") = "RMSEC";
            measure(names == "Calibration (CV)") = "RMSECV";
            cells = [cellstr(names), cellstr(measure), num2cell(stats.N), ...
                cellstr(compose("%.4g", [stats.RMSE, stats.Bias, stats.SEP, stats.R2, stats.Slope, ...
                stats.Intercept, stats.Syx]))];
            set(obj.UI.Statistics, 'Data', cells, 'ColumnName', ...
                {'Cohort', 'Error', 'N', 'RMSE', 'Bias', 'SEP', 'R²', 'Slope', 'Intercept', 'Syx'});
        end

        function syncControls(obj)
            state = obj.State;
            T = patworks.app.internal.AppTheme;
            tags = ["ViewPrediction", "ViewCompare", "ViewMethodPerformance"];
            for k = 1:3
                button = obj.UI.(tags(k));
                if obj.ViewNames(k) == obj.ViewName
                    T.primary(button);
                else
                    set(button, 'BackgroundColor', [0.96 0.96 0.96], 'FontColor', T.Text, 'FontWeight', 'normal');
                end
            end
            if state.Cohort ~= "" && ~strcmp(obj.UI.Cohort.Value, state.Cohort)
                obj.UI.Cohort.Value = char(state.Cohort);
            end
            if ~strcmp(obj.UI.ResidualAxis.Value, obj.ResidualAxis)
                obj.UI.ResidualAxis.Value = char(obj.ResidualAxis);
            end
            shown = state.Study;
            if shown.IndependentUnit == ""
                shown.IndependentUnit = "none";
            end
            obj.Form.show("Study", obj.studySpecs(), shown);
            seen = "";
            if obj.TestSeen && state.Cohort ~= ""
                seen = "The " + lower(state.Cohort) + " rows were seen before this model was chosen: " + ...
                    "their statistics are not an independent estimate.";
            end
            if ~strcmp(obj.UI.Seen.Text, seen)
                obj.UI.Seen.Text = char(seen);
            end
            for k = 1:4
                tag = ["ReportValidation", "ReportModel", "ReportComparison", "ReportMethodPerformance"];
                kind = obj.ReportKinds(k);
                % The comparison and assessment are only checked once they are computed.
                [available, why] = obj.reportAvailableShown(kind);
                tip = "Write the " + kind + " report into a new folder";
                if ~available
                    tip = "Not available: " + why;
                end
                set(obj.UI.(tag(k)), 'Enable', matlab.lang.OnOffSwitchState(available), 'Tooltip', char(tip));
            end
            list = "No report written";
            if height(obj.Reports) > 0
                list = strjoin(obj.Reports.Kind + ": " + obj.Reports.Folder, newline);
            end
            if ~strcmp(obj.UI.ReportList.Text, list)
                obj.UI.ReportList.Text = char(list);
                obj.UI.ReportList.Tooltip = char(list);
            end
        end

        function [available, why] = reportAvailableShown(obj, kind)
            % Like reportAvailable, without computing an assessment the window has not shown.
            if kind == "methodPerformance" && obj.State.Cohort ~= "" && ...
                    ~isKey(obj.AssessmentCache, char(patworks.app.internal.AppWindow.fingerprint( ...
                    obj.State.Cohort, obj.State.Study)))
                available = true;
                why = "";
                return
            end
            [available, why] = obj.reportAvailable(kind);
        end

        function specs = studySpecs(obj)
            spec = @(name, kind, limits, step, choices) struct('Name', name, 'Kind', kind, ...
                'Default', [], 'Limits', limits, 'Step', step, 'Choices', {choices});
            none = strings(1, 0);
            specs = [ ...
                spec("Scope", "choice", [0 1], 1, ["scan", "repeatability", "intermediate", "reproducibility"]), ...
                spec("ScansPerResult", "integer", [1 100], 1, none), ...
                spec("IndependentUnit", "choice", [0 1], 1, ["none", obj.unitChoices()]), ...
                spec("NumSimulations", "integer", [0 10000], 50, none), ...
                spec("Confidence", "number", [0.5 0.999], 0.01, none), ...
                spec("Coverage", "number", [0.5 0.999], 0.01, none)];
        end

        function drawPrediction(obj)
            y = obj.YRef;
            predicted = obj.Predicted(:, obj.PredColumn);
            calLabel = "Calibration (fit)";
            if ~isempty(obj.CV) && ~isempty(fieldOr(obj.CV, 'OutOfFoldPredictions')) && ...
                    size(obj.CV.OutOfFoldPredictions, 1) == nnz(obj.IsCal)
                predicted(obj.IsCal) = obj.CV.OutOfFoldPredictions(:, obj.CVColumn);
                calLabel = "Calibration (CV)";
            end
            key = obj.ResidualAxis;
            if key ~= obj.Drawn.Prediction
                obj.Drawn.Prediction = key;
                across = y;
                if obj.ResidualAxis == "sample"
                    across = (1:numel(y)).';
                end
                for target = [obj.Views.Predicted, obj.Views.Residuals]
                    target.holdLegend(true);
                    target.setCohortLabel("Calibration", calLabel);
                end
                obj.Views.Predicted.setPoints(double(y), double(predicted), obj.CohortLabel, obj.SampleIDs);
                obj.Views.Residuals.setPoints(double(across), double(predicted - y), obj.CohortLabel, obj.SampleIDs);
                info = "Calibration: " + extractBetween(calLabel, "(", ")") + " predictions";
                if obj.HasRoles
                    info = info + " · " + strjoin(obj.Cohorts, "/") + ": the fitted model";
                end
                obj.Views.Predicted.setInfo(info);
                xLabel = "Reference " + obj.ResponseLabel;
                if obj.ResidualAxis == "sample"
                    xLabel = "Sample (row of the data)";
                end
                obj.Axes.Residuals.XLabel.String = xLabel;
                for target = [obj.Views.Predicted, obj.Views.Residuals]
                    target.holdLegend(false);
                end
            end
            rows = zeros(1, 0);
            if obj.Highlighted > 0
                rows = obj.Highlighted;
            end
            obj.Views.Predicted.highlight(rows);
            obj.Views.Residuals.highlight(rows);
        end

        function drawComparison(obj)
            state = obj.State;
            entry = obj.comparisonFor(state.Cohort);
            view = obj.Views.Compare;
            key = state.Cohort + "|" + ~isempty(entry.Value);
            if key ~= obj.Drawn.Compare
                obj.Drawn.Compare = key;
                if isempty(entry.Value)
                    view.setPrompt(entry.Message);
                    set(obj.UI.Comparison, 'Data', {}, 'ColumnName', {});
                else
                    view.setPrompt("");
                    rows = obj.pairRows(state.Cohort);
                    y = obj.YRef(rows);
                    view.setPoints(double(abs(obj.BaselinePredicted(rows, obj.BaselineColumn) - y)), ...
                        double(abs(obj.Predicted(rows, obj.PredColumn) - y)), obj.CohortLabel(rows), ...
                        obj.SampleIDs(rows));
                    s = entry.Value.Summary;
                    view.setInfo(sprintf('%s rows · %d pairs · below the line: this model is closer', ...
                        state.Cohort, s.Pairs(1)));
                    names = {'Pairs', 'RMSE_A', 'RMSE_B', 'DeltaRMSE', 'MAE_A', 'MAE_B', 'DeltaMAE', ...
                        'Bias_A', 'Bias_B', 'DeltaBias'};
                    values = s{1, names};
                    cells = [num2cell(s.Pairs(1)), cellstr(compose("%.4g", values(2:end)))];
                    set(obj.UI.Comparison, 'Data', cells, 'ColumnName', ...
                        {'Pairs', 'RMSE baseline', 'RMSE this', 'Δ RMSE', 'MAE baseline', 'MAE this', ...
                        'Δ MAE', 'Bias baseline', 'Bias this', 'Δ bias'});
                end
            end
            highlighted = zeros(1, 0);
            if obj.Highlighted > 0 && ~isempty(entry.Value)
                highlighted = find(obj.pairRows(state.Cohort) == obj.Highlighted);
                highlighted = reshape(highlighted, 1, []);
            end
            if isempty(entry.Value)
                return
            end
            view.highlight(highlighted);
        end

        function drawPerformance(obj)
            state = obj.State;
            entry = obj.assessmentFor(state);
            obj.syncCriteria(state.Study);
            if isempty(entry.Value)
                obj.UI.Conclusion.Text = char(entry.Message);
                obj.UI.Condition.Enable = 'off';
                if obj.Drawn.Performance ~= ""
                    cla(obj.Axes.Error, 'reset');
                    cla(obj.Axes.Precision, 'reset');
                    obj.Drawn.Performance = "";
                end
                set(obj.UI.EvidenceTable, 'Data', table());
                return
            end
            a = entry.Value;
            conditions = a.Agreement.Condition;
            condition = obj.Condition;
            if ~ismember(condition, conditions)
                condition = conditions(1);
            end
            items = cellstr(conditions);
            if ~isequal(obj.UI.Condition.Items, items)
                obj.UI.Condition.Items = items;
            end
            obj.UI.Condition.Value = char(condition);
            obj.UI.Condition.Enable = matlab.lang.OnOffSwitchState(numel(conditions) > 1);
            obj.UI.Conclusion.Text = char(state.Cohort + " rows · " + a.Conclusion);
            key = string(patworks.app.internal.AppWindow.fingerprint(state.Cohort, state.Study)) + "|" + condition;
            if key ~= obj.Drawn.Performance
                obj.Drawn.Performance = key;
                patworks.validation.internal.drawPerformance(a, condition, obj.Axes.Error, obj.Axes.Precision);
                for ax = [obj.Axes.Error, obj.Axes.Precision]
                    try
                        ax.Toolbar.Visible = 'off';   % it floats over the data
                    catch
                        % An axes without a toolbar.
                    end
                end
            end
            evidence = a.(obj.EvidenceName);
            if ismember('Condition', evidence.Properties.VariableNames)
                evidence = evidence(evidence.Condition == condition, :);
            end
            if ~strcmp(obj.UI.Evidence.Value, obj.EvidenceName)
                obj.UI.Evidence.Value = char(obj.EvidenceName);
            end
            set(obj.UI.EvidenceTable, 'Data', evidence);
        end

        function syncCriteria(obj, study)
            names = obj.CriterionNames;
            cells = cell(numel(names), 2);
            for k = 1:numel(names)
                cells{k, 1} = char(names(k));
                value = study.(names(k));
                if all(isnan(value))
                    cells{k, 2} = '';
                else
                    cells{k, 2} = char(strjoin(compose("%.6g", value), " "));
                end
            end
            if ~isequal(obj.UI.Criteria.Data, cells)
                obj.UI.Criteria.Data = cells;
            end
        end

        function rows = pairRows(obj, cohort)
            rows = find(obj.CohortLabel == cohort & isfinite(obj.YRef));
        end

        function onPointsClicked(obj, source, data)
            % A click on a point names it in every plot; on empty space clears the mark.
            if isempty(data.Indices)
                if obj.Highlighted > 0
                    obj.highlightSample(0);
                end
                return
            end
            index = data.Indices(1);
            if source == obj.Views.Compare
                rows = obj.pairRows(obj.State.Cohort);
                index = rows(index);
            end
            obj.highlightSample(index);
        end

        function onStudyEdited(obj, name, value)
            obj.Form.clearError();
            try
                obj.setStudyOption(name, value);
            catch problem
                obj.Form.showError(string(problem.message));
                rethrow(problem);
            end
        end

        function onCriterionEdited(obj, event)
            name = obj.CriterionNames(event.Indices(1));
            text = strtrim(string(event.NewData));
            if text == ""
                value = NaN;
            else
                tokens = split(replace(text, ",", " "));
                value = str2double(tokens(strlength(tokens) > 0)).';
                if any(isnan(value))
                    error('patworks:app:OptionValue', '%s takes numbers (blank = none).', name);
                end
            end
            obj.setStudyOption(name, value);
        end

        % ---- text ---------------------------------------------------------

        function text = sampleText(obj, index)
            % "S017 · row 17 · Test · reference 12.3 · predicted 12.9"
            text = obj.Keys.label(index) + " · " + obj.CohortLabel(index) + " · reference " + ...
                shortNumber(obj.YRef(index)) + " · predicted " + ...
                shortNumber(obj.Predicted(index, obj.PredColumn));
        end

        function text = dataSummary(obj)
            text = nnz(obj.IsCal) + " calibration";
            if any(~obj.IsCal)
                text = text + " + " + nnz(~obj.IsCal) + " " + strjoin(lower(obj.Cohorts), "/");
            end
            if strlength(obj.DataName) > 0
                text = obj.DataName + "  ·  " + text;
            end
        end

        function text = inputSummary(obj)
            model = class(obj.Fitted);
            if isa(obj.Fitted, 'patworks.Pipeline')
                names = cellfun(@(s) string(regexprep(class(s), '^.*\.', '')), obj.Fitted.Steps);
                model = strjoin(names, " → ");
            end
            cv = "CV: none (no RMSECV row)";
            if ~isempty(obj.CV)
                cv = "CV: " + size(obj.CV.PooledTruth, 1) + " held-out predictions";
            end
            baseline = "Baseline: none";
            if ~isempty(obj.Baseline)
                baseline = "Baseline: " + class(obj.Baseline);
            end
            text = "Model (fitted, not refitted): " + model + newline + "y: " + obj.ResponseLabel + ...
                newline + cv + newline + baseline;
        end
    end
end

% ---- local functions -----------------------------------------------------

function study = defaultStudy()
    % The defaults of patworks.validation.assessMethodPerformance.
    study = struct('Scope', "repeatability", 'ScansPerResult', 1, 'IndependentUnit', "", ...
        'Confidence', 0.95, 'Coverage', 0.95, 'NumSimulations', 200, 'Seed', 150, ...
        'BiasLimit', NaN, 'ErrorLimit', NaN, 'ProjectedErrorLimit', NaN, 'PrecisionLimit', NaN, ...
        'LinearityLimit', NaN, 'CheckLimit', NaN, 'SlopeLimits', [NaN NaN], 'InterceptLimits', [NaN NaN]);
end

function value = normalizeStudyValue(name, value)
    % VALUE in the form the study keeps (string, double; [] and "none" = none).
    textual = ismember(name, ["Scope", "IndependentUnit"]);
    if textual
        if ~((isstring(value) && isscalar(value)) || (ischar(value) && (isrow(value) || isempty(value))))
            error('patworks:app:OptionValue', '%s must be text.', name);
        end
        value = string(value);
        if name == "IndependentUnit" && value == "none"
            value = "";
        end
        return
    end
    pair = ismember(name, ["SlopeLimits", "InterceptLimits"]);
    if isempty(value)
        value = NaN;
    end
    if ~(isnumeric(value) && isreal(value))
        error('patworks:app:OptionValue', '%s must be numeric.', name);
    end
    value = double(reshape(value, 1, []));
    if pair && isscalar(value) && isnan(value)
        value = [NaN NaN];
    end
    if pair && numel(value) ~= 2
        error('patworks:app:OptionValue', '%s takes [low high] (or NaN for none).', name);
    end
    if ~pair && ~isscalar(value)
        error('patworks:app:OptionValue', '%s takes one number.', name);
    end
end

function checkStudy(study, units)
    % The checks assessMethodPerformance makes, so a rejected value never becomes the state.
    bad = @(name, why) error('patworks:app:OptionValue', '%s %s.', name, why);
    if ~ismember(study.Scope, ["scan", "repeatability", "intermediate", "reproducibility"])
        bad("Scope", "must be scan, repeatability, intermediate or reproducibility");
    end
    if ~(isfinite(study.ScansPerResult) && study.ScansPerResult >= 1 && study.ScansPerResult == fix(study.ScansPerResult))
        bad("ScansPerResult", "must be a whole number of at least 1");
    end
    if study.IndependentUnit ~= "" && ~ismember(study.IndependentUnit, units)
        bad("IndependentUnit", "must be none or one of " + strjoin(units, ", "));
    end
    for name = ["Confidence", "Coverage"]
        if ~(study.(name) > 0 && study.(name) < 1)
            bad(name, "must lie between 0 and 1");
        end
    end
    n = study.NumSimulations;
    if ~(isfinite(n) && n >= 0 && n == fix(n)) || n == 1
        bad("NumSimulations", "must be 0 (point estimates) or a whole number of at least 2");
    end
    s = study.Seed;
    if ~(isfinite(s) && s >= 0 && s == fix(s) && s <= 4294967295)
        bad("Seed", "must be a whole number from 0 to 4294967295");
    end
    for name = ["BiasLimit", "ErrorLimit", "ProjectedErrorLimit", "PrecisionLimit", "LinearityLimit", "CheckLimit"]
        v = study.(name);
        if ~isnan(v) && ~(isfinite(v) && v >= 0)
            bad(name, "must be a nonnegative finite number (NaN for none)");
        end
    end
    for name = ["SlopeLimits", "InterceptLimits"]
        v = study.(name);
        if ~all(isnan(v)) && ~(all(isfinite(v)) && v(1) <= v(2))
            bad(name, "must be [low high], finite and ordered (NaN for none)");
        end
    end
end

function folder = normalizeFolder(folder)
    % An absolute folder without a trailing separator, as fullfile(parent, name).
    folder = string(folder);
    absolute = startsWith(folder, ["/", "\"]) || ~isempty(regexp(folder, '^[A-Za-z]:[\\/]', 'once'));
    if ~absolute
        folder = string(fullfile(pwd, folder));
    end
    trimmed = regexprep(folder, '[\\/]+$', '');
    if strlength(trimmed) > 0
        folder = trimmed;
    end
    [parent, name, extension] = fileparts(folder);
    folder = string(fullfile(string(parent), name + extension));
end

function text = textLiteral(value)
    text = """" + replace(string(value), """", """""") + """";
end

function text = numberLiteral(value)
    if isnan(value)
        text = "NaN";
    elseif isinf(value)
        text = string(sprintf('%sInf', repmat('-', 1, value < 0)));
    else
        text = string(sprintf('%.15g', value));
        if str2double(text) ~= value
            text = string(sprintf('%.17g', value));
        end
    end
end

function text = valueLiteral(value)
    % MATLAB source text that reads back as exactly VALUE.
    if isstring(value) || ischar(value)
        text = textLiteral(value);
    elseif islogical(value)
        text = string(value);
    elseif isscalar(value)
        text = numberLiteral(value);
    else
        parts = arrayfun(@numberLiteral, value);
        text = "[" + strjoin(parts, " ") + "]";
    end
end

function text = columnText(name)
    % A Samples column in code: .Name, or .("name with spaces").
    if isvarname(name)
        text = name;
    else
        text = "(" + textLiteral(name) + ")";
    end
end

function text = valueText(value)
    if isstring(value)
        text = value;
        if text == ""
            text = "none";
        end
    elseif all(isnan(value))
        text = "none";
    else
        text = strjoin(compose("%.4g", value), " ");
    end
end

function text = viewTitle(name)
    switch name
        case "prediction"
            text = "Prediction";
        case "compare"
            text = "Compare";
        otherwise
            text = "Method performance";
    end
end

function text = lowerFirst(text)
    text = string(text);
    if strlength(text) > 0
        text = lower(extractBefore(text, 2)) + extractAfter(text, 1);
    end
end

function text = shortNumber(value)
    if isnan(value)
        text = "–";
    else
        text = string(sprintf('%.4g', value));
    end
end

function text = unitsText(units)
    text = "";
    if strlength(units) > 0
        text = " (" + units + ")";
    end
end

function value = fieldOr(s, name)
    value = [];
    if isfield(s, name)
        value = s.(name);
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
