classdef Validation < patworks.app.internal.AppWindow
    %Validation - Statistics per cohort, comparison and method performance of a fitted model
    %   APP = patworks.app.Validation(FITTED, D) opens a window on a fitted
    %   regression model or classifier FITTED (a fitted patworks.Pipeline,
    %   e.g. result(...).Fitted of patworks.app.Model or
    %   patworks.app.Classification, or a fitted estimator) and the
    %   patworks.SpectralData D it belongs to. Nothing is fitted here:
    %   every number comes from predict(FITTED, ...) and patworks.metrics or
    %   patworks.validation. Three views:
    %
    %     Prediction          - predicted against reference per cohort (1:1
    %                           line), the residuals, and the statistics
    %                           table of patworks.metrics.regressionStatistics:
    %                           one row each for the calibration fit, the
    %                           cross-validation (CV=), the test and the
    %                           validation rows; N, RMSE (RMSEC, RMSECV,
    %                           RMSEP), bias, SEP, R², slope, intercept, Syx,
    %                           reference SD and RPD (SD/RMSE).
    %     Compare             - patworks.metrics.pairedModelComparison of
    %                           this model against the baseline on the rows
    %                           of the cohort, sample by sample: Baseline=,
    %                           or a model held with holdModel (H).
    %     Method performance  - patworks.validation.assessMethodPerformance
    %                           of the cohort's predictions as a study
    %                           (Result = predicted, Reference, ReportID =
    %                           SampleID, plus the Samples columns of
    %                           StudyColumns=); its criteria are edited in
    %                           the window. For study tables from any
    %                           other method, use
    %                           patworks.validation.methodPerformanceApp.
    %                           Point estimates (NumSimulations=0) are
    %                           assessed with each edit; the simulated
    %                           intervals when you press Assess (A). Esc,
    %                           Ctrl+. or Stop interrupt them; nothing of a
    %                           stopped assessment is kept.
    %
    %   A classifier (PLS-DA, SIMCA, SVM-DA, k-NN, ...) gets the same views
    %   for classes: Prediction shows the class-score plot of the
    %   Classification window (LV scores, the Coomans plot for SIMCA,
    %   votes), the confusion matrix and the per-class report
    %   (patworks.metrics.classificationReport: sensitivity, specificity,
    %   precision, F1, MCC) of the cohort chosen, and Statistics has one row
    %   per cohort (calibration fit, CV from its pooled held-out
    %   predictions, test, validation) with N, accuracy, balanced accuracy,
    %   macro F1, MCC and the rows given no class. SIMCA is judged per class
    %   model (its membership). Compare shows the two models' confusion
    %   matrices on the same rows and McNemar's paired test of them
    %   (patworks.metrics.pairedClassifierComparison: b and c, exact p and
    %   mid-p, and the accuracy, balanced accuracy and MCC of both), and
    %   with BaselineCV= the same test on the two cross-validations (also
    %   when the data has no test or validation rows). Method
    %   performance is for continuous results only; the CV report is the one
    %   report for classifiers.
    %
    %   The rows with Role "calibration" are the rows the model was fitted
    %   on; every other role (test, validation, ...) is a cohort of its own.
    %   Cohort= picks the cohort the comparison and the method performance
    %   use. No choice is made here: the window has no tuning control and
    %   cannot exclude a row.
    %
    %   Hold and compare. holdModel(APP) (H, "Hold this model") makes the
    %   model the window validates the baseline: a change you can undo,
    %   kept in State and so in result(APP).Restore. Open the window on
    %   another model of the same data with that Restore,
    %       app2 = patworks.app.Validation(other, D, Restore=result(app).Restore)
    %   and Compare pairs the held model with the new one on the same
    %   cohort rows (and, for classifiers, the held model's CV with CV= on
    %   the same splits: McNemar's test). The held model must come from a
    %   window on the same data, response and cohorts, otherwise the
    %   window refuses it (patworks:app:HeldData, patworks:app:HeldModel).
    %   A held CV on other splits than CV= does not stop the window: the
    %   cohort rows are compared, and the test of the two CVs is refused
    %   with its reason (result(APP).Comparison.CVMessage). The code reads
    %   the held model as an input, under the name it had where it was
    %   held (HeldName=; heldModel when that name is taken), as it reads
    %   the fitted model: nothing is refitted.
    %
    %   APP = patworks.app.Validation(FITTED, X, Y, Name=Value) takes the
    %   calibration spectra X and reference values (or classes) Y as
    %   matrices; Test= and TestY= add test rows (the code reads them as
    %   Xtest and ytest).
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
    %       BaselineCV   - classifier: crossValidate result of the baseline
    %                      on the same splits as CV=; Compare then also
    %                      tests the two cross-validations with McNemar's
    %                      test (default none; needs CV= and Baseline=)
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
    %       TestSeen     - the cohorts whose rows were looked at before
    %                      this model was chosen: their names ("Test",
    %                      ["Test" "Validation"]), or true for the default
    %                      cohort (the test rows) and false for none
    %                      (default). Their rows in the statistics table
    %                      and a note in the window and the generated code
    %                      say that their statistics are not an
    %                      independent estimate, whichever cohort is
    %                      selected; other cohorts are not marked
    %       Curation     - SpectralData only: the patworks.Curation that
    %                      made D from its original (D = apply(C,
    %                      original)), e.g. from patworks.app.Data. It only
    %                      names the scans: "scan 2" counts over the
    %                      original data, as patworks.Curation does. D is
    %                      still the data validated (default: none)
    %       Axis, Test, TestY - with a matrix X only: one coordinate per
    %                      variable, test spectra and their reference values
    %       VariableName - name of the data in the generated code (default:
    %                      the variable you passed, else data or Xcal)
    %       FittedName   - name of the fitted model (default: the variable
    %                      you passed, else fitted)
    %       CVName, BaselineName, BaselineCVName - names of CV, Baseline
    %                      and BaselineCV (cv, baseline, baselineCV)
    %       HeldName, HeldCVName - names of the held model and its CV in the
    %                      code (default: their names where they were held;
    %                      heldModel and heldCV when those are taken)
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
    %                                         (CV), "model" (PLS with one
    %                                         response only),
    %                                         "comparison" or
    %                                         "methodPerformance" into the
    %                                         new or empty FOLDER
    %       assess(APP)                     - assess the method performance
    %                                         with the settings shown (A)
    %       cancelRun(APP)                  - stop a running assessment after
    %                                         its current simulation (Esc,
    %                                         Ctrl+., Stop); nothing is kept
    %       holdModel(APP)                  - hold this model as the baseline
    %                                         of Compare (H; undo releases it)
    %       releaseModel(APP)               - drop the held model (back to
    %                                         Baseline=, or none)
    %       setClassPair(APP, A, B)         - classifier: the two classes of
    %                                         the class-score plot
    %       showReport(APP, NAME)           - classifier: the Statistics
    %                                         cohort whose confusion is shown
    %       highlightSample(APP, K)         - mark row K in the plots (0 = none)
    %       residualsAgainst(APP, WHAT)     - "reference" or "sample"
    %       resetView(APP)                  - every point visible again
    %       result(APP), generateCode(APP), commit(APP), undo, redo, close
    %
    %   Properties:
    %       Task ("regression" or "classification"), Cohort, Cohorts, Study,
    %       ViewName, Statistics, Highlighted, ResidualAxis, Condition,
    %       Evidence, ClassPair, ReportCohort, IsAssessing, Reports,
    %       TestSeen, Held (the model held as the baseline, or []), Status,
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
    %       patworks.metrics.classificationReport,
    %       patworks.metrics.pairedModelComparison,
    %       patworks.metrics.pairedClassifierComparison,
    %       patworks.validation.assessMethodPerformance, patworks.app.Model

    properties (Dependent, SetAccess = private)
        Cohort       % The cohort compared and assessed ("Test"; "" = none)
        Study        % Struct: the settings and criteria of assessMethodPerformance
        Statistics   % One row per cohort: regressionStatistics, or for a classifier the classificationReport summary
        Evidence     % Name of the assessment table shown
        Held         % The model held as the baseline of Compare ([] = none)
    end

    properties (SetAccess = private)
        Cohorts = strings(1, 0)                  % The cohorts other than calibration
        ViewName (1,1) string = "prediction"     % "prediction", "compare" or "methodPerformance"
        Highlighted (1,1) double = 0             % Marked row (0 = none)
        ResidualAxis (1,1) string = "reference"  % Residuals against "reference" or "sample"
        Condition (1,1) string = ""              % Condition drawn in the method performance ("" = first)
        % Reports written: Kind, Folder, and what each was written from:
        % Cohort and Settings (the assessMethodPerformance options of a
        % method performance report)
        Reports = table(strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), ...
            'VariableNames', {'Kind', 'Folder', 'Cohort', 'Settings'})
        TestSeen = strings(1, 0)                 % Cohorts whose rows were seen before the model was chosen
        Task (1,1) string = "regression"         % "regression" or "classification" (from the fitted model)
        ClassPair = strings(1, 0)                % Classifier: the two classes of the class-score plot
        ReportCohort (1,1) string = ""           % Classifier: the Statistics cohort whose confusion is shown
        IsAssessing (1,1) logical = false        % An assessment is running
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
        Axes = struct('Predicted', [], 'Residuals', [], 'Compare', [], 'Error', [], 'Precision', [], ...
            'ModelView', [], 'Confusion', [], 'CompareBaseline', [], 'CompareCandidate', [])
        % TileHeader (title and info line) of the confusion plots
        Headers = struct('Confusion', [], 'CompareBaseline', [], 'CompareCandidate', [])
        Views = struct('Predicted', [], 'Residuals', [], 'Compare', [], 'ModelView', [])
        % What was computed beyond the statistics (tests: nothing at open)
        Computed = struct('Comparisons', 0, 'Assessments', 0, 'BaselinePredictions', 0, 'ModelScores', 0)
    end

    properties (Hidden)
        ReportFolderFcn = []   % FCN(KIND) returning the folder of a report pressed in the window (tests); [] = a folder dialog
        ProgressFcn = []       % FCN(APP, DONE, TOTAL) at every check of a running assessment (tests)
    end

    properties (Access = private)
        Fitted                    % The fitted model
        Baseline = []             % The fitted model compared with, or []
        CV = []                   % The crossValidate result, or []
        BaselineCV = []           % Classifier: crossValidate result of the baseline, or []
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
        BaselineCache             % containers.Map: baseline key -> struct(Predicted, Column, Problem)
        PredColumn (1,1) double = 1
        CVColumn (1,1) double = 1
        ResponseIndex (1,1) double = 1
        ResponseLabel (1,1) string = "y"
        Units (1,1) string = ""
        DataName (1,1) string = ""
        StudyColumns = struct()
        IsPLS (1,1) logical = false
        Names = struct('Data', "", 'Fitted', "", 'CV', "", 'Baseline', "", 'BaselineCV', "", 'Y', "", ...
            'Held', "", 'HeldCV', "")
        StatisticsTable = table()
        StampCache (1,1) string = ""
        AssessmentCache           % containers.Map: settings key -> struct(Value, Message)
        ComparisonCache           % containers.Map: cohort -> struct(Value, Message)
        EvidenceName (1,1) string = "TestedLevels"
        UI = struct()
        Form = []
        Side = struct('Handle', {}, 'Height', {}, 'Shown', {})   % Sidebar rows in order (layoutSidebar)
        Drawn = struct('Prediction', "", 'Compare', "", 'Performance', "", 'ModelView', "", 'Confusion', "")
        Truth (:,1) string = strings(0, 1)        % Classifier: the true class of every row (missing: unknown)
        Known (:,1) logical = false(0, 1)         % Classifier: the row's class is known
        Membership = []                           % SIMCA: diagnostics(...).Membership of every row
        ClassesRaw = []                           % The classifier's Classes as it holds them
        Classes (:,1) string = strings(0, 1)
        IsMembership (1,1) logical = false        % SIMCA: one model per class accepts or rejects
        ViewSpec = struct('Kind', "", 'Method', "", 'Label', "")   % Class-score plot (catalogue View)
        EstimatorName (1,1) string = ""
        FullData = []                             % Every row as a SpectralData (Coomans plot)
        ClassReportTable = []                     % Classifier: Cohort, Report (classificationReport)
        ModelScores = []                          % Class-score plot values of every row
        ReportStates = {}                         % The state each report was written from
        CancelRequested (1,1) logical = false     % Stop pressed (Esc, Ctrl+.) during an assessment
        PollClock = []                            % tic of the last event poll of a running assessment
        DataStampCache (1,1) string = ""          % fingerprint of the rows, references and cohorts
        FittedStampCache (1,1) string = ""        % fingerprint of the fitted model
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
                options.BaselineCV = []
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
                options.TestSeen {patworks.app.Validation.mustBeSeen} = false
                options.Curation (1,1) {mustBeA(options.Curation, 'patworks.Curation')} = patworks.Curation()
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Test {mustBeNumeric, mustBeReal} = []
                options.TestY = []
                options.VariableName {mustBeTextScalar} = ""
                options.FittedName {mustBeTextScalar} = ""
                options.CVName {mustBeTextScalar} = "cv"
                options.BaselineName {mustBeTextScalar} = "baseline"
                options.BaselineCVName {mustBeTextScalar} = "baselineCV"
                options.HeldName {mustBeTextScalar} = ""
                options.HeldCVName {mustBeTextScalar} = ""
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
            names.BaselineCV = string(options.BaselineCVName);
            names.Held = string(options.HeldName);
            names.HeldCV = string(options.HeldCVName);
            obj.Names = names;
            visible = patworks.internal.onOff(options.Visible);
            obj.AssessmentCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.ComparisonCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.BaselineCache = containers.Map('KeyType', 'char', 'ValueType', 'any');

            obj.readFitted(fitted);
            obj.readData(data, y, options);
            obj.readCV(options.CV);
            obj.readBaseline(options.Baseline);
            obj.readBaselineCV(options.BaselineCV);
            obj.readStudyColumns(options.StudyColumns);
            obj.Units = string(options.Units);
            if strlength(obj.Units) == 0 && obj.InputKind == "data" && obj.Task == "regression"
                obj.Units = obj.Data.ResponseUnits(obj.ResponseIndex);
            end
            if obj.Task == "classification"
                [obj.StatisticsTable, obj.ClassReportTable] = obj.computeClassStatistics();
                % The confusion shown first: the first other cohort, else the CV, else the fit.
                names = string(obj.StatisticsTable.Cohort);
                others = names(~startsWith(names, "Calibration"));
                if ~isempty(others)
                    obj.ReportCohort = others(1);
                else
                    obj.ReportCohort = names(end);
                end
            else
                obj.StatisticsTable = obj.computeStatistics();
            end

            obj.TestSeen = obj.seenCohorts(options.TestSeen);
            candidate = struct('Cohort', obj.startCohort(string(options.Cohort)), ...
                'Study', obj.startStudy(options), 'Held', []);
            % A held model that cannot be paired with this one is refused
            % here, with its reason, not dropped with the Restore.
            obj.checkRestoredHeld(options.Restore);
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

        function value = get.Held(obj)
            value = [];
            if isstruct(obj.State) && isfield(obj.State, 'Held') && ~isempty(obj.State.Held)
                value = obj.State.Held.Model;
            end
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

        function holdModel(obj)
            %holdModel - Hold the model validated here as the baseline of Compare (H)
            %   holdModel(APP) keeps the fitted model this window validates
            %   (with its CV= for a classifier) as the baseline: Compare then
            %   pairs it with the model validated, in place of Baseline=. A
            %   change you can undo; nothing is computed until Compare is
            %   shown. The held model travels in result(APP).Restore: open
            %   the window on another model of the same data with that
            %   Restore to compare the two on the same cohort rows and
            %   splits. The generated code reads the held model as an input
            %   (see HeldName=).
            arguments
                obj (1,1) patworks.app.Validation
            end
            obj.requireWindow();
            held = obj.heldFromThis();
            if ~isempty(obj.State.Held) && obj.isHeldHere(obj.State.Held)
                obj.setStatus("This model is already held as the baseline.");
                return
            end
            candidate = obj.State;
            candidate.Held = held;
            obj.transact("Held this model (" + held.Label + ") as the baseline", candidate);
        end

        function releaseModel(obj)
            %releaseModel - Drop the held model: Compare uses Baseline= again (or none)
            %   A change you can undo.
            arguments
                obj (1,1) patworks.app.Validation
            end
            obj.requireWindow();
            if isempty(obj.State.Held)
                obj.setStatus("No model is held.");
                return
            end
            candidate = obj.State;
            candidate.Held = [];
            obj.transact("Released the held model", candidate);
        end

        function cancelRun(obj)
            %cancelRun - Stop a running assessment after its current simulation (Esc)
            %   The Stop button of the status bar, Esc and Ctrl+. call it
            %   while Assess runs. The assessment stops at its next check
            %   (between bootstrap draws), nothing of it is kept, and the
            %   status bar says it was stopped. Press Assess (A) to run it
            %   again.
            arguments
                obj (1,1) patworks.app.Validation
            end
            if obj.IsAssessing
                obj.CancelRequested = true;
                obj.setStatus("Stopping the assessment …");
            end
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
            if obj.ViewName == "compare"
                obj.comparisonFor(obj.State);   % computed when first shown, then kept
            elseif obj.assessesOnEdit(obj.State)
                obj.assessmentFor(obj.State);   % point estimates: quick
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
            entry = obj.assessmentFor(obj.State, false);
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

        function assess(obj)
            %assess - Assess the method performance with the current settings (A)
            %   assess(APP) runs patworks.validation.assessMethodPerformance
            %   of the cohort with the settings and criteria shown, and
            %   shows it. With NumSimulations 0 (point estimates) an edit
            %   assesses at once; the simulated precision intervals
            %   (NumSimulations 200 by default) run only when you ask, with
            %   the window busy meanwhile. Each assessment is kept: going
            %   back to settings that were assessed is instant.
            arguments
                obj (1,1) patworks.app.Validation
            end
            obj.requireWindow();
            if obj.Task == "classification"
                error('patworks:app:NotForClassifier', ...
                    'Method performance assesses continuous results; a classifier has none.');
            end
            if obj.IsAssessing
                return
            end
            if isKey(obj.AssessmentCache, obj.assessmentKey(obj.State))
                obj.ViewName = "methodPerformance";
                obj.refreshView("Already assessed with these settings", 0, obj.SelectBudgetMs);
                return
            end
            obj.IsAssessing = true;
            obj.CancelRequested = false;
            busy = onCleanup(@() obj.endAssessing());
            pointer = '';
            if obj.hasWindow()
                pointer = obj.Figure.Pointer;
                obj.Figure.Pointer = 'watch';
                obj.syncAssessButton();
                obj.showRunning(true);
            end
            state = obj.State;
            obj.setStatus(sprintf('Assessing the %s rows (%d simulations) … Esc or Stop stops it', ...
                lower(state.Cohort), state.Study.NumSimulations));
            drawnow limitrate;
            obj.PollClock = tic;
            stopwatch = tic;
            [entry, stopped] = obj.assessmentFor(state, true, @(done, total) obj.pollStop(done, total));
            seconds = toc(stopwatch);
            if ~isvalid(obj)
                return
            end
            if obj.hasWindow() && ~isempty(pointer)
                obj.Figure.Pointer = pointer;
            end
            obj.IsAssessing = false;
            clear busy
            if obj.IsClosed
                return
            end
            obj.ViewName = "methodPerformance";
            action = sprintf('Assessed in %.1f s', seconds);
            if stopped
                action = sprintf(['Stopped: the assessment of the %s rows after %.1f s; nothing was kept ' ...
                    '(press Assess (A) to run it again)'], lower(state.Cohort), seconds);
            elseif isempty(entry.Value)
                action = char(entry.Message);
            end
            obj.refreshView(string(action), seconds, Inf);
        end

        function setClassPair(obj, a, b)
            %setClassPair - The two classes of the class-score plot (Coomans, votes)
            arguments
                obj (1,1) patworks.app.Validation
                a {mustBeTextScalar}
                b {mustBeTextScalar}
            end
            obj.requireWindow();
            pair = [string(a), string(b)];
            if obj.Task ~= "classification" || ~all(ismember(pair, obj.Classes)) || pair(1) == pair(2)
                error('patworks:app:ClassPair', 'Name two different classes of the classifier (%s).', ...
                    strjoin(obj.Classes, ", "));
            end
            obj.ClassPair = pair;
            obj.refreshView("Classes → " + pair(1) + " vs " + pair(2), 0, obj.SelectBudgetMs);
        end

        function showReport(obj, cohort)
            %showReport - The cohort whose confusion matrix and per-class report are shown
            %   showReport(APP, NAME) shows a row of Statistics: "Calibration
            %   (fit)", "Calibration (CV)", "Test", ... (a classifier).
            arguments
                obj (1,1) patworks.app.Validation
                cohort {mustBeTextScalar}
            end
            obj.requireWindow();
            names = string(obj.StatisticsTable.Cohort);
            match = find(lower(names) == lower(string(cohort)), 1);
            if obj.Task ~= "classification" || isempty(match)
                error('patworks:app:Cohort', 'No report for "%s" (the reports are %s).', string(cohort), ...
                    strjoin(names, ", "));
            end
            obj.ReportCohort = names(match);
            obj.refreshView("Confusion of " + obj.ReportCohort, 0, obj.SelectBudgetMs);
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
                for name = ["Predicted", "Residuals", "Compare", "ModelView"]
                    if ~isempty(obj.Views.(name))
                        obj.Views.(name).resetView();
                    end
                end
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
            %                             cohort as its test set (a PLS with
            %                             one response only)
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
            state = obj.State;
            obj.runReport(kind, folder, state);
            [cohort, settings] = obj.reportInputs(kind, state);
            obj.Reports(end+1, :) = {kind, folder, cohort, settings};
            obj.ReportStates{end+1} = state;
            obj.refreshView("Wrote the " + kind + " report to " + folder, toc(stopwatch), Inf);
        end

        % ---- result -------------------------------------------------------

        function value = result(obj)
            %RESULT - The statistics, predictions, comparison, assessment and reports
            %   R = RESULT(APP) returns a struct with
            %       Statistics    - regressionStatistics(...).Summary: Cohort,
            %                       N, RMSE, Bias, SEP, R2, Slope, Intercept,
            %                       Syx, ReferenceSD, RPD (SD/RMSE); one row
            %                       for the calibration fit,
            %                       the CV (with CV=) and each other cohort.
            %                       A classifier: Cohort, N, Accuracy,
            %                       BalancedAccuracy, MacroF1, NotAssigned
            %                       (each row's MCC is in its ClassReports
            %                       report)
            %       ClassReports  - a classifier: table Cohort, Report (the
            %                       classificationReport of each row of
            %                       Statistics); [] for a regression model
            %       Predictions   - table: Row, SampleID, Cohort, Reference,
            %                       Predicted, Residual (a classifier:
            %                       Correct) for every row
            %       TestPredicted - predict(FITTED, ...) of the rows that are
            %                       not calibration ([] when there are none)
            %       Comparison    - pairedModelComparison with Baseline on
            %                       the cohort; a classifier: struct of the
            %                       two classificationReports (Baseline,
            %                       Candidate), Test ("McNemar", or "none"
            %                       when the test was refused), Paired (the
            %                       pairedClassifierComparison of the cohort
            %                       rows, or []), Message (why it was
            %                       refused, or ""), CVPaired and CVMessage
            %                       (the same for CV= and BaselineCV=).
            %                       With BaselineCV= and no cohort row to
            %                       compare (e.g. calibration-only data),
            %                       Baseline and Candidate are [] and
            %                       Message says why; the CVs are tested.
            %                       [] until the Compare view has shown it
            %       Assessment    - assessMethodPerformance of the cohort
            %                       ([] until assessed, when there is no
            %                       cohort, or for a classifier)
            %       Reports       - table Kind, Folder, Cohort, Settings of the
            %                       reports written (what each was written from)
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
            compared = obj.comparisonFor(state, false);
            assessed = obj.assessmentFor(state, false);
            value = struct('Statistics', obj.StatisticsTable, 'ClassReports', [], ...
                'Predictions', obj.predictionTable(), ...
                'TestPredicted', {testPredicted}, 'Comparison', [], 'Assessment', [], ...
                'Reports', obj.Reports);   % wrapped: a classifier fitted on a cellstr predicts a cell array
            value.ClassReports = obj.ClassReportTable;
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
            lines = "% Validation of a fitted " + replace(obj.Task, "classification", "classifier") + ...
                " in patworks.app.Validation";
            lines = replace(lines, "fitted regression", "fitted regression model");
            seen = obj.seenText();
            if seen ~= ""
                lines(end+1) = "% Note: " + seen;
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
            if obj.Task == "classification"
                lines = [lines, obj.classStatisticsLines(n, meta)];
            else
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
                    "statistics = summary.Summary(:, [""Cohort"" ""N"" ""RMSE"" ""Bias"" ""SEP"" ""R2"" ""Slope"" ""Intercept"" ""Syx"" ""ReferenceSD"" ""RPD""]);", ...
                    "predictions = table((1:numel(y)).', ids, cohort, y, predicted(:, " + c + "), predicted(:, " + c + ...
                        ") - y, DimensionNames=[""Sample"" ""Variables""], ...", ...
                    "    VariableNames=[""Row"" ""SampleID"" ""Cohort"" ""Reference"" ""Predicted"" ""Residual""]);"];
                % Comparison with the baseline.
                cohortText = textLiteral(state.Cohort);
                compared = obj.comparisonFor(state, false);
                if ~isempty(compared.Value)
                    lines = [lines, "", "% Paired comparison with the " + obj.baselineOf(state).Word + " on the " + ...
                        lower(state.Cohort) + " rows"];
                    lines(end+1) = obj.baselineLine(n, meta, state);
                    lines = [lines, "pairRows = find(cohort == " + cohortText + " & isfinite(y));", ...
                        "evidence = table(""row "" + pairRows, ids(pairRows), y(pairRows), " + ...
                            "VariableNames=[""SampleID"" ""SpecimenID"" ""Observed""]);", ...
                        "baselineRows = evidence;", ...
                        "baselineRows.Predicted = baselinePredicted(pairRows, " + obj.baselineColumn(state) + ");", ...
                        "candidateRows = evidence;", ...
                        "candidateRows.Predicted = predicted(pairRows, " + c + ");", ...
                        "comparison = patworks.metrics.pairedModelComparison(baselineRows, candidateRows, " + ...
                            "ModelNames=[""Baseline"" ""This model""]);"];
                end
                % Method performance.
                assessed = obj.assessmentFor(state, false);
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
            end
            % Reports.
            % Reports: each from the cohort and settings it was written with,
            % under names of its own (report1Rows, report2Assessment, ...).
            lines = [lines, "", "reports = table(strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), ...", ...
                "    VariableNames=[""Kind"" ""Folder"" ""Cohort"" ""Settings""]);"];
            for k = 1:height(obj.Reports)
                kind = obj.Reports.Kind(k);
                if strlength(relative(k)) > 0
                    lines(end+1) = "folder = fullfile(outputRoot, " + textLiteral(relative(k)) + ");"; %#ok<AGROW>
                else
                    lines(end+1) = "folder = " + textLiteral(obj.Reports.Folder(k)) + ";"; %#ok<AGROW>
                end
                lines = [lines, obj.reportLines(k, n, meta), ...
                    "reports(end+1, :) = {" + textLiteral(kind) + ", folder, " + ...
                    textLiteral(obj.Reports.Cohort(k)) + ", " + textLiteral(obj.Reports.Settings(k)) + "};"]; %#ok<AGROW>
            end
            code = strjoin(lines, newline);
        end
    end

    methods (Static, Hidden)
        function mustBeSeen(value)
            %mustBeSeen - TestSeen: true or false, or cohort names
            if (islogical(value) || isnumeric(value)) && isscalar(value) && ~isnan(double(value))
                return
            end
            if (isstring(value) && ~any(ismissing(value))) || (ischar(value) && (isrow(value) || isempty(value))) || ...
                    iscellstr(value)
                return
            end
            error('patworks:app:TestSeen', ...
                'TestSeen must be true, false or the names of the cohorts whose rows were seen.');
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
            if obj.IsAssessing
                error('patworks:app:Busy', ...
                    'An assessment is running: wait for it, or stop it (Esc, Ctrl+. or Stop).');
            end
            if candidate.Cohort ~= "" && ~ismember(candidate.Cohort, obj.Cohorts)
                error('patworks:app:Cohort', 'The data has no %s rows.', lower(candidate.Cohort));
            end
            checkStudy(candidate.Study, obj.unitChoices());
            if ~isempty(candidate.Held)
                obj.checkHeld(candidate.Held);
            end
            if obj.ViewName == "compare"
                obj.comparisonFor(candidate);
            elseif obj.assessesOnEdit(candidate)
                obj.assessmentFor(candidate);
            end
        end

        function fields = restoreFields(obj)
            % The view settings and the comparisons and assessments made so far.
            fields = struct('ViewName', obj.ViewName, 'ResidualAxis', obj.ResidualAxis, ...
                'Highlighted', obj.Highlighted, 'Condition', obj.Condition, ...
                'Evidence', obj.EvidenceName, 'ClassPair', obj.ClassPair, 'ReportCohort', obj.ReportCohort, ...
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
            % The marked row is a row number: it names the same sample only on the same inputs.
            if sameInput && isfield(fields, 'Highlighted') && isnumeric(fields.Highlighted) && ...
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
            if isfield(fields, 'ClassPair') && numel(string(fields.ClassPair)) == 2 && ...
                    all(ismember(string(fields.ClassPair), obj.Classes))
                obj.ClassPair = reshape(string(fields.ClassPair), 1, []);
            end
            if isfield(fields, 'ReportCohort') && ~isempty(obj.StatisticsTable) && ...
                    ismember(string(fields.ReportCohort), string(obj.StatisticsTable.Cohort))
                obj.ReportCohort = string(fields.ReportCohort);
            end
            if sameInput
                refill(obj.AssessmentCache, fields, 'AssessmentKeys', 'Assessments');
                refill(obj.ComparisonCache, fields, 'ComparisonKeys', 'Comparisons');
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            if isstruct(state) && isscalar(state) && ~isfield(state, 'Held')
                state.Held = [];   % a Restore made before models could be held
            end
        end

        function stamp = inputStamp(obj)
            % Model, data, references, CV, baseline and study columns: what every result depends on.
            if obj.StampCache == ""
                parts = {obj.Fitted, obj.Data, obj.TestInput, obj.YRef, obj.Truth, obj.CV, obj.Baseline, ...
                    obj.MetaArgs, obj.ResponseIndex, obj.StudyColumns, obj.Units};
                if ~isempty(obj.BaselineCV)
                    parts{end+1} = obj.BaselineCV;   % only when given: earlier stamps stay valid
                end
                obj.StampCache = patworks.app.internal.AppWindow.fingerprint(parts{:});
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
                case "a"
                    handled = obj.Task == "regression";
                    if handled
                        obj.assess();
                    end
                case "h"
                    handled = true;
                    obj.holdModel();
                case "escape"
                    if obj.IsAssessing
                        handled = true;
                        obj.cancelRun();
                    elseif obj.Highlighted > 0
                        handled = true;
                        obj.highlightSample(0);
                    end
            end
        end

        function tf = hasRuns(obj)
            % Assess runs the simulations: the status bar has Stop (regression).
            tf = obj.Task == "regression";
        end

        function stopRun(obj)
            obj.cancelRun();
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "1 2 3", "Prediction, Compare, Method performance"; ...
                "A", "Assess the method performance with these settings"; ...
                "H", "Hold this model as the baseline of Compare"; ...
                "↑ ↓", "Mark the previous or next row"; ...
                "Ctrl+C", "Copy the results as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help; stop an assessment; clear the marked sample"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click", "A point: name the sample, ring it in every plot (Esc or a click on empty space clears)"; ...
                "Drag", "Pan a plot"; ...
                "Scroll, pinch", "Zoom"; ...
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
            obj.Fitted = fitted;
            final = fitted;
            while isa(final, 'patworks.Pipeline') && ~isempty(final.Steps)
                final = final.Steps{end};
            end
            obj.IsPLS = isa(final, 'patworks.regression.PLS');
            if ~patworks.internal.isClassifier(fitted)
                return
            end
            % A classifier: its classes, its kind (labels, or one model per
            % class for SIMCA) and the class-score plot of its catalogue entry.
            obj.Task = "classification";
            obj.IsPLS = false;   % PLS-DA is a PLS, but writeModelReport is for regression
            if ~(isobject(final) && isprop(final, 'Classes'))
                error('patworks:app:Task', ...
                    'The classifier must end in a model with Classes (PLSDA, SIMCA, SVMDA, KNN, ...).');
            end
            obj.ClassesRaw = final.Classes;
            obj.Classes = reshape(string(final.Classes), [], 1);
            obj.IsMembership = isa(final, 'patworks.classification.SIMCA');
            obj.EstimatorName = string(regexprep(class(final), '^.*\.', ''));
            list = patworks.app.internal.EstimatorCatalogue.entries("classification");
            match = find([list.Class] == string(class(final)), 1);
            if ~isempty(match)
                obj.ViewSpec = list(match).View;
                obj.EstimatorName = list(match).Name;
            end
            obj.ClassPair = reshape(obj.Classes(1:min(2, end)), 1, []);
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
            if isa(data, 'patworks.SpectralData') && ~isequal(options.Curation, patworks.Curation())
                % Scans named as patworks.Curation names them: counted
                % over the original data the curation was applied to.
                obj.Keys = patworks.app.internal.SampleSelection.fromCuration(obj.SampleIDs, options.Curation);
            end
            if nnz(obj.IsCal) < 2
                error('patworks:app:TooFewSamples', 'The window needs at least two calibration rows.');
            end
            obj.Cohorts = reshape(unique(obj.CohortLabel(~obj.IsCal), 'stable'), 1, []);
            if obj.Task == "classification"
                obj.Known = ~ismissing(obj.Truth) & strlength(obj.Truth) > 0;
                if ~all(obj.Known(obj.IsCal))
                    error('patworks:app:ClassLabels', 'Every calibration row needs a class.');
                end
                return
            end
            calY = obj.YRef(obj.IsCal);
            if any(~isfinite(calY))
                error('patworks:app:ResponseValues', 'Every calibration row needs a finite reference value.');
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
        end

        function readSpectralData(obj, data, y, options)
            if ~isempty(y)
                error('patworks:app:YWithData', ...
                    'A SpectralData carries its responses and classes; choose a response with Response=.');
            end
            if ~isempty(options.Axis) || ~isempty(options.Test) || ~isempty(options.TestY)
                error('patworks:app:OptionWithData', ...
                    'A SpectralData carries its axis and test rows (Role); pass Axis, Test and TestY only with a matrix.');
            end
            if obj.Task == "classification"
                if ~data.hasClassLabels()
                    error('patworks:app:NoClassLabels', ...
                        'The data has no class column: add a Samples column named "Class", or set ClassColumn.');
                end
                obj.Truth = reshape(string(data.classLabels()), [], 1);
                obj.ResponseLabel = "class";
            else
                obj.readResponse(data, options.Response);
            end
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
            obj.FullData = data;
            obj.Predicted = predict(obj.Fitted, data);
            if obj.Task == "classification"
                obj.YRef = nan(data.NumSamples, 1);
                if obj.IsMembership
                    details = diagnostics(obj.Fitted, data);
                    obj.Membership = details.Membership;
                end
            end
        end

        function readResponse(obj, data, response)
            if data.NumResponses == 0
                error('patworks:app:NoResponse', 'The data has no response (Y) to validate against.');
            end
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
            obj.YRef = data.Y(:, obj.ResponseIndex);
        end

        function readMatrix(obj, X, y, options)
            if ~(ismatrix(X) && isreal(X))
                error('patworks:app:DataType', 'Pass a patworks.SpectralData or a numeric matrix X.');
            end
            [count, width] = size(X);
            classifier = obj.Task == "classification";
            if classifier
                if isempty(y) || ~isvector(y) || numel(y) ~= count || ...
                        ~(isnumeric(y) || islogical(y) || isstring(y) || iscellstr(y) || iscategorical(y))
                    error('patworks:app:LabelSize', 'Y must hold one class per row of X (%d).', count);
                end
            elseif isempty(y) || ~(isnumeric(y) && isreal(y) && isvector(y) && numel(y) == count)
                error('patworks:app:TargetSize', 'Y must hold one reference value per row of X (%d).', count);
            end
            if ~(isnumeric(options.Response) && isequal(options.Response, 1))
                error('patworks:app:OptionWithData', 'Response= is for a SpectralData; pass Y with a matrix.');
            end
            if ~isempty(fieldnames(options.StudyColumns))
                error('patworks:app:OptionWithData', 'StudyColumns= names Samples columns of a SpectralData.');
            end
            obj.InputKind = "matrix";
            axisValues = 1:width;
            if ~isempty(options.Axis)
                if ~isvector(options.Axis) || numel(options.Axis) ~= width
                    error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                end
                obj.InputKind = "matrix+axis";
                axisValues = reshape(double(options.Axis), 1, []);
                obj.MetaArgs = {'Metadata', struct('XAxis', axisValues)};
            end
            if ~isempty(options.TestY) && isempty(options.Test)
                error('patworks:app:TestSize', 'TestY needs Test, the test spectra it belongs to.');
            end
            obj.Data = X;
            obj.IsCal = true(count, 1);
            obj.CohortLabel = repmat("Calibration", count, 1);
            obj.SampleIDs = "Sample " + string((1:count).');
            if classifier
                obj.ResponseLabel = "class";
                obj.Truth = string(y(:));
            else
                obj.YRef = y(:);
            end
            allX = X;
            if isempty(options.Test)
                obj.Predicted = obj.predictWith(obj.Fitted, X);
                if obj.IsMembership
                    calDetails = obj.callRows('diagnostics', obj.Fitted, X);
                    obj.Membership = calDetails.Membership;
                end
            else
                test = options.Test;
                if ~(isnumeric(test) && isreal(test) && ismatrix(test)) || size(test, 2) ~= width
                    error('patworks:app:TestSize', 'Test must have one column per variable of X (%d).', width);
                end
                tests = size(test, 1);
                testY = options.TestY;
                if ~isempty(testY)
                    if ~isvector(testY) || numel(testY) ~= tests || ...
                            (~classifier && ~(isnumeric(testY) && isreal(testY))) || (classifier && ...
                            ~(isnumeric(testY) || islogical(testY) || isstring(testY) || iscellstr(testY) || iscategorical(testY)))
                        error('patworks:app:TestSize', 'TestY must hold one value (class) per test spectrum.');
                    end
                    obj.TestYGiven = true;
                end
                if classifier
                    if obj.TestYGiven
                        obj.Truth = [string(y(:)); string(testY(:))];
                    else
                        obj.Truth = [string(y(:)); repmat(string(missing), tests, 1)];
                    end
                elseif obj.TestYGiven
                    obj.YRef = [y(:); testY(:)];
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
                if obj.IsMembership
                    calDetails = obj.callRows('diagnostics', obj.Fitted, X);
                    testDetails = obj.callRows('diagnostics', obj.Fitted, test);
                    obj.Membership = [calDetails.Membership; testDetails.Membership];
                end
                allX = [X; test];
            end
            if classifier
                obj.YRef = nan(numel(obj.IsCal), 1);
                obj.FullData = patworks.SpectralData(allX, Axis=axisValues, SampleIDs=obj.SampleIDs);
            end
        end

        function readCV(obj, cv)
            if isempty(cv)
                return
            end
            if ~(isstruct(cv) && isscalar(cv) && all(isfield(cv, {'PooledTruth', 'PooledPredictions'})))
                error('patworks:app:CV', ...
                    'CV must be a crossValidate result (with PooledTruth and PooledPredictions), e.g. result(...).CV of patworks.app.Model.');
            end
            if isempty(cv.PooledTruth) || size(cv.PooledTruth, 1) ~= size(cv.PooledPredictions, 1)
                error('patworks:app:CV', 'CV holds no held-out predictions.');
            end
            if obj.Task == "regression"
                columns = size(cv.PooledTruth, 2);
                if columns == 1
                    obj.CVColumn = 1;
                elseif obj.ResponseIndex <= columns
                    obj.CVColumn = obj.ResponseIndex;
                else
                    error('patworks:app:CV', 'CV has %d responses; Response %d is not one of them.', ...
                        columns, obj.ResponseIndex);
                end
                if ~isequal(size(cv.PooledTruth), size(cv.PooledPredictions))
                    error('patworks:app:CV', 'CV holds no held-out predictions.');
                end
            end
            obj.CV = cv;
        end

        function readBaseline(obj, baseline)
            % Checked now; predicted only when a comparison needs it.
            if isempty(baseline)
                return
            end
            if ~(isobject(baseline) && isscalar(baseline) && ismethod(baseline, 'predict'))
                error('patworks:app:FittedModel', 'Baseline must be another fitted model with predict.');
            end
            if isprop(baseline, 'IsFitted') && ~baseline.IsFitted
                error('patworks:app:NotFitted', 'The baseline model is not fitted.');
            end
            if patworks.internal.isClassifier(baseline) ~= (obj.Task == "classification")
                error('patworks:app:FittedModel', 'Baseline must be a %s model, as the model validated.', obj.Task);
            end
            obj.Baseline = baseline;
        end

        function readBaselineCV(obj, cv)
            % A classifier's baseline cross-validation, tested against CV= with McNemar's test.
            if isempty(cv)
                return
            end
            if obj.Task ~= "classification"
                error('patworks:app:CV', ['BaselineCV is for classifiers (McNemar''s test of the two ' ...
                    'cross-validations); compare regression models on a cohort with Baseline=.']);
            end
            if isempty(obj.CV) || isempty(obj.Baseline)
                error('patworks:app:CV', ...
                    'BaselineCV needs CV= (this model''s cross-validation) and Baseline= (the baseline model).');
            end
            if ~(isstruct(cv) && isscalar(cv) && all(isfield(cv, {'PooledTruth', 'PooledPredictions'})))
                error('patworks:app:CV', ...
                    'BaselineCV must be a crossValidate result of the baseline (with PooledTruth and PooledPredictions).');
            end
            obj.BaselineCV = cv;
        end

        function base = baselineOf(obj, state)
            % The model Compare pairs with this one: the held model, else
            % Baseline= (Model [] when there is none). Key names its
            % predictions and comparisons in the caches ("" = Baseline=, so
            % the caches of a Restore made before holding stay valid); with
            % the held CV a comparison tests, so that this model held with
            % another CV is another baseline.
            if isfield(state, 'Held') && ~isempty(state.Held)
                cv = [];
                key = "held:" + state.Held.Stamp;
                if obj.Task == "classification" && ~isempty(obj.CV)
                    cv = state.Held.CV;
                    if ~isempty(cv) && isfield(state.Held, 'CVStamp')
                        key = key + "|" + state.Held.CVStamp;
                    end
                end
                base = struct('Model', state.Held.Model, 'CV', cv, 'Key', key, ...
                    'IsHeld', true, 'Word', "held model");
            else
                base = struct('Model', obj.Baseline, 'CV', obj.BaselineCV, 'Key', "", ...
                    'IsHeld', false, 'Word', "baseline");
            end
        end

        function entry = baselineFor(obj, base)
            % The baseline's predictions of every row, made once per
            % baseline, as the code makes them: Predicted, Column (the
            % response column) and Problem ("" when it predicts them).
            key = char("|" + base.Key);
            if isKey(obj.BaselineCache, key)
                entry = obj.BaselineCache(key);
                return
            end
            entry = struct('Predicted', [], 'Column', 1, 'Problem', "");
            try
                model = base.Model;
                if obj.InputKind == "data"
                    predicted = predict(model, obj.Data);
                elseif isempty(obj.TestInput)
                    predicted = obj.predictWith(model, obj.Data);
                else
                    predicted = [obj.predictWith(model, obj.Data); obj.predictWith(model, obj.TestInput)];
                end
            catch problem
                entry.Problem = "The " + base.Word + " does not predict these rows: " + string(problem.message);
                obj.BaselineCache(key) = entry;
                return
            end
            obj.Computed.BaselinePredictions = obj.Computed.BaselinePredictions + 1;
            columns = size(predicted, 2);
            if obj.Task == "regression" && columns > 1
                if obj.ResponseIndex > columns
                    entry.Problem = string(sprintf('The %s predicts %d responses; Response %d is not one of them.', ...
                        base.Word, columns, obj.ResponseIndex));
                    obj.BaselineCache(key) = entry;
                    return
                end
                entry.Column = obj.ResponseIndex;
            end
            entry.Predicted = predicted;
            obj.BaselineCache(key) = entry;
        end

        % ---- hold and compare ----------------------------------------------

        function held = heldFromThis(obj)
            % This window's model as a held baseline: the model, its CV (a
            % classifier's, for McNemar's test of the CVs), the names the
            % code knows them by, and what it was validated on.
            W = patworks.app.internal.WindowInput;
            cv = [];
            cvName = "";
            cvStamp = "";
            if obj.Task == "classification" && ~isempty(obj.CV)
                cv = obj.CV;
                cvStamp = patworks.app.internal.AppWindow.fingerprint(cv);
                cvName = W.codeName(obj.Names.CV, "cv");
            end
            held = struct('Model', obj.Fitted, 'Name', W.codeName(obj.Names.Fitted, "fitted"), ...
                'CV', cv, 'CVName', cvName, 'Label', obj.modelLabel(), 'Task', obj.Task, ...
                'Data', obj.dataStamp(), ...
                'Stamp', obj.fittedStamp(), 'CVStamp', cvStamp);
        end

        function checkRestoredHeld(obj, restore)
            % A Restore= whose state holds a model: refuse it when the held
            % model cannot be paired with this one (checkHeld says why).
            if isempty(restore) || ~isstruct(restore) || ~isscalar(restore) || ...
                    ~isfield(restore, 'State') || ~isstruct(restore.State) || ...
                    ~isfield(restore.State, 'Held') || isempty(restore.State.Held)
                return
            end
            obj.checkHeld(restore.State.Held);
        end

        function checkHeld(obj, held)
            % The held model must be of this kind and validated on these
            % rows, references and cohorts, so that the comparison pairs
            % the same rows. A classifier's held CV on other splits than
            % CV= is not refused here: the cohort rows are still compared,
            % and McNemar's test of the two CVs is refused with its reason
            % (pairedClassifierComparison, CVMessage).
            required = ["Model", "Name", "CV", "CVName", "Label", "Task", "Data", "Stamp"];
            if ~isstruct(held) || ~isscalar(held) || ~all(isfield(held, cellstr(required)))
                error('patworks:app:HeldModel', ...
                    'The held model must come from holdModel of a Validation window (State.Held of its Restore).');
            end
            if string(held.Task) ~= obj.Task
                error('patworks:app:HeldModel', ...
                    'The held model is a %s model; this window validates a %s model.', ...
                    string(held.Task), obj.Task);
            end
            if string(held.Data) ~= obj.dataStamp()
                error('patworks:app:HeldData', ['The held model (%s) was validated on other data: other ' ...
                    'rows, references, response or cohorts than this window has. A paired comparison ' ...
                    'needs the same cohort rows (and McNemar''s test the same samples): open this ' ...
                    'window on the data the model was held with.'], held.Label);
            end
        end

        function stamp = dataStamp(obj)
            % What a paired comparison needs to be the same: rows, references, cohorts, response.
            if obj.DataStampCache == ""
                obj.DataStampCache = patworks.app.internal.AppWindow.fingerprint(obj.Data, obj.TestInput, ...
                    obj.YRef, obj.Truth, obj.MetaArgs, obj.ResponseIndex, obj.IsCal, obj.CohortLabel, obj.SampleIDs);
            end
            stamp = obj.DataStampCache;
        end

        function text = modelLabel(obj)
            text = stepNames(obj.Fitted);
        end

        function out = callRows(obj, method, model, rows)
            % transform, diagnostics, ... as the code calls them (Metadata=context with an axis).
            if isempty(obj.MetaArgs)
                out = feval(method, model, rows);
            else
                out = feval(method, model, rows, Metadata=obj.MetaArgs{2});
            end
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

        function seen = seenCohorts(obj, given)
            % TestSeen= as cohort labels: true = the default cohort (the test rows).
            seen = strings(1, 0);
            if islogical(given) || isnumeric(given)
                if given && ~isempty(obj.Cohorts)
                    seen = obj.startCohort("");
                end
                return
            end
            for name = reshape(string(given), 1, [])
                seen(end+1) = obj.matchCohort(name); %#ok<AGROW>
            end
            seen = unique(seen, 'stable');
        end

        function text = seenText(obj)
            % "the test rows were seen before ...", for every cohort seen.
            text = "";
            if isempty(obj.TestSeen)
                return
            end
            names = lower(obj.TestSeen);
            if numel(names) > 1
                names = strjoin(names(1:end - 1), ", ") + " and " + names(end);
            end
            text = "the " + names + " rows were seen before this model was chosen: " + ...
                "their statistics are not an independent estimate.";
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

        function [statistics, reports] = computeClassStatistics(obj)
            % classificationReport per cohort, as the generated code computes it:
            % the calibration fit, the CV (its pooled held-out predictions)
            % and every other cohort's rows with a known class.
            statistics = table(strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), ...
                'VariableNames', {'Cohort', 'N', 'Accuracy', 'BalancedAccuracy', 'MacroF1', 'NotAssigned'});
            reports = table(strings(0, 1), cell(0, 1), 'VariableNames', {'Cohort', 'Report'});
            report = obj.classReport(obj.IsCal);
            [statistics, reports] = addClassReport(statistics, reports, "Calibration (fit)", report);
            if ~isempty(obj.CV)
                report = patworks.metrics.classificationReport(obj.CV.PooledTruth, obj.CV.PooledPredictions);
                [statistics, reports] = addClassReport(statistics, reports, "Calibration (CV)", report);
            end
            for name = obj.knownCohorts()
                report = obj.classReport(obj.CohortLabel == name & obj.Known);
                [statistics, reports] = addClassReport(statistics, reports, name, report);
            end
        end

        function report = classReport(obj, rows)
            % Labels; SIMCA: each class model's acceptance (Membership).
            if obj.IsMembership
                report = patworks.metrics.classificationReport(obj.Truth(rows), obj.Membership(rows, :), ...
                    Classes=obj.ClassesRaw);
            else
                report = patworks.metrics.classificationReport(obj.Truth(rows), obj.Predicted(rows));
            end
        end

        function names = knownCohorts(obj)
            % The other cohorts with at least one row of known class.
            names = strings(1, 0);
            for name = obj.Cohorts
                if any(obj.CohortLabel == name & obj.Known)
                    names(end+1) = name; %#ok<AGROW>
                end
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
            statistics = summary.Summary(:, ["Cohort" "N" "RMSE" "Bias" "SEP" "R2" "Slope" "Intercept" "Syx" "ReferenceSD" "RPD"]);
        end

        function value = predictionTable(obj)
            if obj.Task == "classification"
                truth = obj.Truth;
                assigned = string(obj.Predicted);
                value = table((1:numel(truth)).', obj.SampleIDs, obj.CohortLabel, truth, assigned, ...
                    assigned == truth & obj.Known, 'DimensionNames', {'Sample', 'Variables'}, ...
                    'VariableNames', {'Row', 'SampleID', 'Cohort', 'Reference', 'Predicted', 'Correct'});
                return
            end
            y = obj.YRef;
            c = obj.PredColumn;
            value = table((1:numel(y)).', obj.SampleIDs, obj.CohortLabel, y, obj.Predicted(:, c), ...
                obj.Predicted(:, c) - y, 'DimensionNames', {'Sample', 'Variables'}, ...
                'VariableNames', {'Row', 'SampleID', 'Cohort', 'Reference', 'Predicted', 'Residual'});
        end

        function rows = pairRows(obj, cohort)
            % The COHORT rows with a reference value (a known class).
            if obj.Task == "classification"
                rows = find(obj.CohortLabel == cohort & obj.Known);
            else
                rows = find(obj.CohortLabel == cohort & isfinite(obj.YRef));
            end
        end

        function entry = comparisonFor(obj, state, compute)
            % The comparison of the baseline (the held model, else
            % Baseline=) with this model on the rows of the state's cohort,
            % computed once per cohort and baseline (COMPUTE false: only
            % when it was computed).
            arguments
                obj
                state (1,1) struct
                compute (1,1) logical = true
            end
            cohort = state.Cohort;
            base = obj.baselineOf(state);
            entry = struct('Value', [], 'Message', "");
            if isempty(base.Model)
                entry.Message = "Pass Baseline= (another fitted model) to compare it with this one on the same rows, " + ...
                    "or hold this model (H) and open the window on another with its Restore.";
                return
            end
            % A classifier with a baseline CV always gets McNemar's test of
            % the two cross-validations, even when no cohort row can be
            % compared (calibration-only data, or no known class): its
            % Value then has no cohort reports and says why in Message.
            cvOnly = obj.Task == "classification" && ~isempty(base.CV);
            noRows = "The data has no test or validation rows to compare the models on.";
            if cohort == "" && ~cvOnly
                entry.Message = noRows;
                return
            end
            key = char(cohort);
            if cohort == ""
                key = '|no cohort';
            end
            if base.IsHeld
                key = char(key + "|" + base.Key);
            end
            if isKey(obj.ComparisonCache, key)
                entry = obj.ComparisonCache(key);
                return
            end
            if ~compute
                entry.Message = "Not compared yet: show the Compare view.";
                return
            end
            pairRows = zeros(0, 1);
            if cohort ~= ""
                pairRows = obj.pairRows(cohort);
            end
            if obj.Task == "classification" && isempty(pairRows) && cvOnly
                obj.Computed.Comparisons = obj.Computed.Comparisons + 1;
                why = noRows;
                if cohort ~= ""
                    why = "The " + lower(cohort) + " rows need a known class to compare the models.";
                end
                value = struct('Baseline', [], 'Candidate', [], 'Test', "none", 'Paired', [], ...
                    'Message', why, 'CVPaired', [], 'CVMessage', "");
                entry.Value = obj.pairedCVs(value, base);
                obj.ComparisonCache(key) = entry;
                return
            end
            predictions = obj.baselineFor(base);
            if predictions.Problem ~= ""
                entry.Message = predictions.Problem;
                obj.ComparisonCache(key) = entry;
                return
            end
            baselinePredicted = predictions.Predicted;
            obj.Computed.Comparisons = obj.Computed.Comparisons + 1;
            if obj.Task == "classification"
                if isempty(pairRows)
                    entry.Message = "The " + lower(cohort) + " rows need a known class to compare the models.";
                else
                    truth = obj.Truth;
                    try
                        value = struct('Baseline', patworks.metrics.classificationReport(truth(pairRows), ...
                            baselinePredicted(pairRows)), 'Candidate', ...
                            patworks.metrics.classificationReport(truth(pairRows), obj.Predicted(pairRows)), ...
                            'Test', "none", 'Paired', [], 'Message', "", 'CVPaired', [], 'CVMessage', "");
                        entry.Value = obj.pairedClasses(value, pairRows, base, baselinePredicted);
                    catch problem
                        entry.Message = "Not compared: " + string(problem.message);
                    end
                end
            elseif numel(pairRows) < 2
                entry.Message = "The " + lower(cohort) + " rows need at least two reference values to compare the models.";
            else
                y = obj.YRef;
                ids = obj.SampleIDs;
                evidence = table("row " + pairRows, ids(pairRows), y(pairRows), ...
                    'VariableNames', {'SampleID', 'SpecimenID', 'Observed'});
                baselineRows = evidence;
                baselineRows.Predicted = baselinePredicted(pairRows, predictions.Column);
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

        function value = pairedClasses(obj, value, pairRows, base, baselinePredicted)
            % McNemar's test (pairedClassifierComparison) of the baseline and
            % this model on PAIRROWS, and of the two cross-validations when
            % the baseline has one, as the code runs it. A refusal is kept
            % as its message (e.g. RepeatedAppearances for repeated CV).
            ids = obj.SampleIDs;
            evidence = table("row " + pairRows, obj.Truth(pairRows), 'VariableNames', {'SampleID', 'Observed'});
            if hasReplicates(ids(pairRows))
                evidence.SpecimenID = ids(pairRows);   % replicate scans: the specimen is the unit
            end
            baselineRows = evidence;
            baselineRows.Predicted = baselinePredicted(pairRows);
            candidateRows = evidence;
            candidateRows.Predicted = obj.Predicted(pairRows);
            try
                value.Paired = patworks.metrics.pairedClassifierComparison(baselineRows, candidateRows, ...
                    'ModelNames', ["Baseline" "This model"]);
                value.Test = "McNemar";
            catch problem
                value.Message = string(problem.message);
            end
            value = obj.pairedCVs(value, base);
        end

        function value = pairedCVs(obj, value, base)
            % McNemar's test of the two cross-validations (the baseline's
            % CV and CV=) into VALUE.CVPaired, or why it was refused in
            % CVMessage.
            if isempty(base.CV) || isempty(obj.CV)
                return
            end
            ids = obj.SampleIDs;
            calRows = find(obj.IsCal);
            try
                if hasReplicates(ids(calRows))
                    cvInfo = table("row " + calRows, ids(calRows), 'VariableNames', {'SampleID', 'SpecimenID'});
                    value.CVPaired = patworks.metrics.pairedClassifierComparison(base.CV, obj.CV, ...
                        'SampleInfo', cvInfo, 'ModelNames', ["Baseline" "This model"]);
                else
                    value.CVPaired = patworks.metrics.pairedClassifierComparison(base.CV, obj.CV, ...
                        'ModelNames', ["Baseline" "This model"]);
                end
            catch problem
                value.CVMessage = string(problem.message);
            end
        end

        function [entry, stopped] = assessmentFor(obj, state, compute, interrupt)
            % assessMethodPerformance of the cohort with the state's
            % settings, computed once (COMPUTE false: only when it was).
            % INTERRUPT: its InterruptFcn (Assess); STOPPED is true when it
            % stopped the call, and then nothing is kept.
            arguments
                obj
                state
                compute (1,1) logical = true
                interrupt = []
            end
            entry = struct('Value', [], 'Message', "");
            stopped = false;
            if obj.Task == "classification"
                entry.Message = "Method performance assesses continuous results (assessMethodPerformance); " + ...
                    "a classifier has none. Its statistics are in the Prediction view.";
                return
            end
            if state.Cohort == ""
                entry.Message = "The data has no test or validation rows to assess.";
                return
            end
            key = obj.assessmentKey(state);
            if isKey(obj.AssessmentCache, key)
                entry = obj.AssessmentCache(key);
                return
            end
            if ~compute
                entry.Message = sprintf("Not assessed yet for these settings: press Assess (A) " + ...
                    "(%d simulations for the precision intervals).", state.Study.NumSimulations);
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
            if ~isempty(interrupt)
                % Not a setting: the results are the same without it, and
                % the code (which never stops) does not pass it.
                args = [args, {'InterruptFcn', interrupt}];
            end
            try
                entry.Value = patworks.validation.assessMethodPerformance(study, args{:});
            catch problem
                if problem.identifier == "patworks:validation:Interrupted"
                    stopped = true;
                    entry.Message = "Stopped before the end: nothing was kept. Press Assess (A) to run it again.";
                    return
                end
                entry.Message = "Not assessed: " + string(problem.message);
            end
            obj.Computed.Assessments = obj.Computed.Assessments + 1;
            obj.AssessmentCache(key) = entry;
        end

        function key = assessmentKey(~, state)
            key = char(patworks.app.internal.AppWindow.fingerprint(state.Cohort, state.Study));
        end

        function tf = assessesOnEdit(obj, state)
            % Point estimates (NumSimulations 0) are quick: computed with the
            % edit. Simulated intervals run when you press Assess.
            tf = obj.Task == "regression" && obj.ViewName == "methodPerformance" && ...
                state.Study.NumSimulations == 0;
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

        function [available, why] = reportAvailable(obj, kind, compute)
            % COMPUTE false: a comparison or assessment not made yet counts as possible.
            if nargin < 3
                compute = true;
            end
            available = true;
            why = "";
            classifier = obj.Task == "classification";
            switch kind
                case "validation"
                    if isempty(obj.CV)
                        [available, why] = deal(false, "pass CV= (a crossValidate result) for the CV report.");
                    end
                case "model"
                    if ~obj.IsPLS
                        [available, why] = deal(false, ...
                            "writeModelReport documents a PLS regression model (or a Pipeline ending in PLS) only.");
                    elseif size(obj.Predicted, 2) > 1
                        [available, why] = deal(false, sprintf(['the model predicts %d responses and the window ' ...
                            'validates one (Response=%d); writeModelReport documents all of them: call ' ...
                            'patworks.validation.writeModelReport(fitted, X, Y, ...) with every response.'], ...
                            size(obj.Predicted, 2), obj.ResponseIndex));
                    end
                case "comparison"
                    if classifier
                        [available, why] = deal(false, "writePairedModelReport compares regression " + ...
                            "models; for classifiers the Compare view shows both confusion matrices and McNemar's test.");
                        return
                    end
                    entry = obj.comparisonFor(obj.State, compute);
                    if isempty(entry.Value) && (compute || isempty(obj.baselineOf(obj.State).Model) || ...
                            obj.State.Cohort == "")
                        [available, why] = deal(false, lowerFirst(entry.Message));
                    end
                otherwise
                    entry = obj.assessmentFor(obj.State, false);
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

        function runReport(obj, kind, folder, state)
            % The writer call of the generated code, with the window's values for STATE.
            switch kind
                case "validation"
                    patworks.validation.writeValidationReport(obj.CV, OutputFolder=folder);
                case "model"
                    y = obj.YRef;
                    if obj.InputKind == "data"
                        % The axis and its units: a leading FeatureSchema asks for both.
                        args = {'Metadata', rmfield(obj.Data.metadata(), 'SampleIDs')};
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
                    compared = obj.comparisonFor(state);
                    patworks.validation.writePairedModelReport(compared.Value, OutputFolder=folder);
                otherwise
                    assessed = obj.assessmentFor(state);
                    patworks.validation.writeMethodPerformanceReport(assessed.Value, folder);
            end
        end

        function [cohort, settings] = reportInputs(obj, kind, state)
            % What a report was written from, as result().Reports lists it.
            cohort = "";
            settings = "";
            if kind ~= "validation"
                cohort = state.Cohort;
            end
            if kind == "methodPerformance"
                args = obj.assessArguments(state.Study);
                parts = strings(1, numel(args) / 2);
                for k = 1:2:numel(args)
                    parts((k + 1) / 2) = string(args{k}) + "=" + valueLiteral(args{k + 1});
                end
                settings = strjoin(parts, ", ");
            end
        end

        function lines = reportLines(obj, k, n, meta)
            % Report K (folder is defined before it), computed from the
            % cohort and settings it was written with, under its own names.
            kind = obj.Reports.Kind(k);
            state = obj.ReportStates{k};
            cohort = textLiteral(state.Cohort);
            name = "report" + k;
            c = obj.PredColumn;
            switch kind
                case "validation"
                    lines = "patworks.validation.writeValidationReport(" + n.CV + ", OutputFolder=folder);";
                case "model"
                    if obj.InputKind == "data"
                        test = "";
                        if any(obj.CohortLabel == state.Cohort & isfinite(obj.YRef))
                            lines = name + "Rows = find(cohort == " + cohort + " & isfinite(y));";
                            test = "XTest=" + n.Data + ".X(" + name + "Rows, :), YTest=y(" + name + "Rows), ";
                        else
                            lines = strings(1, 0);
                        end
                        lines(end+1) = "patworks.validation.writeModelReport(" + n.Fitted + ", " + n.Data + ...
                            ".X(isCal, :), y(isCal), " + test + "Metadata=rmfield(" + n.Data + ...
                            ".metadata(), ""SampleIDs""), OutputFolder=folder);";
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
                    lines = [obj.baselineLine(n, meta, state), ...
                        name + "Rows = find(cohort == " + cohort + " & isfinite(y));", ...
                        name + "Evidence = table(""row "" + " + name + "Rows, ids(" + name + "Rows), y(" + name + ...
                            "Rows), VariableNames=[""SampleID"" ""SpecimenID"" ""Observed""]);", ...
                        name + "Baseline = " + name + "Evidence;", ...
                        name + "Baseline.Predicted = baselinePredicted(" + name + "Rows, " + ...
                            obj.baselineColumn(state) + ");", ...
                        name + "Candidate = " + name + "Evidence;", ...
                        name + "Candidate.Predicted = predicted(" + name + "Rows, " + c + ");", ...
                        name + "Comparison = patworks.metrics.pairedModelComparison(" + name + "Baseline, " + ...
                            name + "Candidate, ModelNames=[""Baseline"" ""This model""]);", ...
                        "patworks.validation.writePairedModelReport(" + name + "Comparison, OutputFolder=folder);"];
                otherwise
                    lines = [name + "Rows = find(cohort == " + cohort + ");", ...
                        name + "Study = table(y(" + name + "Rows), predicted(" + name + "Rows, " + c + "), ids(" + ...
                            name + "Rows), VariableNames=[""Reference"" ""Result"" ""ReportID""]);"];
                    for field = string(fieldnames(obj.StudyColumns)).'
                        lines(end+1) = name + "Study." + field + " = " + n.Data + ".Samples." + ...
                            columnText(obj.StudyColumns.(field)) + "(" + name + "Rows);"; %#ok<AGROW>
                    end
                    args = obj.assessArguments(state.Study);
                    text = name + "Assessment = patworks.validation.assessMethodPerformance(" + name + "Study";
                    for a = 1:2:numel(args)
                        text = text + ", " + args{a} + "=" + valueLiteral(args{a + 1});
                    end
                    lines = [lines, text + ");", ...
                        "patworks.validation.writeMethodPerformanceReport(" + name + "Assessment, folder);"];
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
                "assessment", "outputRoot", "reports", "folder", "reportRows", "context", "Xtest", "ytest", ...
                "truth", "known", "details", "calDetails", "testDetails", "membership", "classes", ...
                "classReports", "report", "inCohort", "assigned", "calRows", "cvInfo"];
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
            n.BaselineCV = "";
            if ~isempty(obj.BaselineCV)
                [n.BaselineCV, lines] = patworks.app.internal.scriptName(W.codeName(obj.Names.BaselineCV, ...
                    "baselineCV"), lines, assigned);
            end
            n.Y = "";
            if obj.InputKind ~= "data"
                [n.Y, lines] = patworks.app.internal.scriptName(W.codeName(obj.Names.Y, "ycal"), lines, assigned);
            end
            % A model held in another window (Restore=): an input like the
            % fitted model, under the name it had there (HeldName=), or
            % heldModel when this script already reads that name.
            n.Held = "";
            n.HeldCV = "";
            held = obj.otherHeld();
            if ~isempty(held)
                taken = [n.Data, n.Fitted, n.CV, n.Baseline, n.BaselineCV, n.Y];
                given = obj.Names.Held;
                if strlength(given) == 0
                    given = held.Name;
                end
                n.Held = freeName(W.codeName(given, "heldModel"), "heldModel", taken);
                [n.Held, lines] = patworks.app.internal.scriptName(n.Held, lines, assigned);
                lines(end+1) = "% " + n.Held + ": the model held as the baseline (" + held.Label + ...
                    "), as it was where it was held; result(...).Restore.State.Held.Model has it";
            end
            % The held model's CV, when the code cannot use CV= in its place
            % (held in another window, or this model held with another CV).
            held = obj.State.Held;
            if ~isempty(held) && obj.ownsHeldCV(held)
                taken = [n.Data, n.Fitted, n.CV, n.Baseline, n.BaselineCV, n.Y, n.Held];
                given = obj.Names.HeldCV;
                if strlength(given) == 0
                    given = held.CVName;
                end
                n.HeldCV = freeName(W.codeName(given, "heldCV"), "heldCV", taken);
                [n.HeldCV, lines] = patworks.app.internal.scriptName(n.HeldCV, lines, assigned);
                lines(end+1) = "% " + n.HeldCV + ": the held model's crossValidate result " + ...
                    "(result(...).Restore.State.Held.CV has it)";
            end
        end

        function tf = ownsHeldCV(obj, held)
            % A classifier's held CV that Compare tests and that is not CV= itself.
            tf = obj.Task == "classification" && ~isempty(obj.CV) && ~isempty(held.CV) && ...
                ~(obj.isThisModel(held) && isequal(held.CV, obj.CV));
        end

        function tf = isHeldHere(obj, held)
            % HELD is what holdModel would hold now: this model and, for a classifier, this CV=.
            tf = obj.isThisModel(held);
            if tf && obj.Task == "classification"
                tf = isequal(held.CV, obj.CV);
            end
        end

        function held = otherHeld(obj)
            % The held model the code reads as an input: one held in
            % another window (this state's, or a comparison report's).
            held = [];
            states = [{obj.State}, obj.ReportStates];
            for k = 1:numel(states)
                if k > 1 && obj.Reports.Kind(k - 1) ~= "comparison"
                    continue
                end
                candidate = states{k}.Held;
                if ~isempty(candidate) && ~obj.isThisModel(candidate)
                    held = candidate;
                    return
                end
            end
        end

        function lines = dataLines(obj, n, meta)
            % Rows, cohorts, references (classes) and predictions of the script.
            D = n.Data;
            classifier = obj.Task == "classification";
            if obj.InputKind == "data"
                if obj.HasRoles
                    lines = ["role = string(" + D + ".Samples.Role);", ...
                        "isCal = lower(role) == ""calibration"";", ...
                        "cohort = upper(extractBefore(role, 2)) + extractAfter(role, 1);"];
                else
                    lines = ["isCal = true(" + D + ".NumSamples, 1);", ...
                        "cohort = repmat(""Calibration"", " + D + ".NumSamples, 1);"];
                end
                if classifier
                    lines(end+1) = "truth = reshape(string(" + D + ".classLabels()), [], 1);";
                else
                    lines(end+1) = "y = " + D + ".Y(:, " + obj.ResponseIndex + ");   % " + obj.ResponseLabel;
                end
                lines = [lines, "ids = string(" + D + ".SampleID);", ...
                    "predicted = predict(" + n.Fitted + ", " + D + ");"];
                if obj.IsMembership
                    lines = [lines, "details = diagnostics(" + n.Fitted + ", " + D + ");", ...
                        "membership = details.Membership;"];
                end
                if obj.HasRoles
                    lines(end+1) = "testPredicted = predicted(~isCal, :);";
                end
                lines = [lines, obj.classLines(n)];
                return
            end
            lines = strings(1, 0);
            if meta ~= ""
                lines(end+1) = "context = struct(""XAxis"", axisValues(:).');";
            end
            rows = "size(" + D + ", 1)";
            if isempty(obj.TestInput)
                if classifier
                    lines(end+1) = "truth = string(" + n.Y + "(:));";
                else
                    lines(end+1) = "y = " + n.Y + "(:);";
                end
                lines = [lines, "isCal = true(" + rows + ", 1);", ...
                    "cohort = repmat(""Calibration"", " + rows + ", 1);", ...
                    "ids = ""Sample "" + (1:" + rows + ").';", ...
                    "predicted = predict(" + n.Fitted + ", " + D + meta + ");"];
                if obj.IsMembership
                    lines = [lines, "calDetails = diagnostics(" + n.Fitted + ", " + D + meta + ");", ...
                        "membership = calDetails.Membership;"];
                end
                lines = [lines, obj.classLines(n)];
                return
            end
            if classifier
                testY = "repmat(string(missing), size(Xtest, 1), 1)";
                if obj.TestYGiven
                    testY = "string(ytest(:))";
                end
                reference = "truth = [string(" + n.Y + "(:)); " + testY + "];";
            else
                testY = "nan(size(Xtest, 1), 1)";
                if obj.TestYGiven
                    testY = "ytest(:)";
                end
                reference = "y = [" + n.Y + "(:); " + testY + "];";
            end
            lines = [lines, "testPredicted = predict(" + n.Fitted + ", Xtest" + meta + ");", ...
                "predicted = [predict(" + n.Fitted + ", " + D + meta + "); testPredicted];", ...
                reference, ...
                "isCal = [true(" + rows + ", 1); false(size(Xtest, 1), 1)];", ...
                "cohort = [repmat(""Calibration"", " + rows + ", 1); repmat(""Test"", size(Xtest, 1), 1)];", ...
                "ids = [""Sample "" + (1:" + rows + ").'; ""Test "" + (1:size(Xtest, 1)).'];"];
            if obj.IsMembership
                lines = [lines, "calDetails = diagnostics(" + n.Fitted + ", " + D + meta + ");", ...
                    "testDetails = diagnostics(" + n.Fitted + ", Xtest" + meta + ");", ...
                    "membership = [calDetails.Membership; testDetails.Membership];"];
            end
            lines = [lines, obj.classLines(n)];
        end

        function lines = classLines(obj, n)
            % A classifier: the class order of its membership and which rows have a known class.
            lines = strings(1, 0);
            if obj.Task ~= "classification"
                return
            end
            if obj.IsMembership
                final = obj.Fitted;
                access = "";   % one ".Steps{end}" per nested Pipeline
                while isa(final, 'patworks.Pipeline')
                    access = access + ".Steps{end}";
                    final = final.Steps{end};
                end
                lines(end+1) = "classes = " + n.Fitted + access + ".Classes;";
            end
            lines(end+1) = "known = ~ismissing(truth) & strlength(truth) > 0;";
        end

        function lines = classStatisticsLines(obj, n, meta)
            % The classifier's statistics, predictions and comparison as code.
            add = @(name) ["statistics(end+1, :) = {" + textLiteral(name) + ", report.NumSamples, " + ...
                "report.Accuracy, report.BalancedAccuracy, report.MacroF1, report.NumNotAssigned};", ...
                "classReports(end+1, :) = {" + textLiteral(name) + ", {report}};"];
            lines = ["", "% Statistics: classificationReport of the calibration fit, the CV and the other rows", ...
                "statistics = table(strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), ...", ...
                "    VariableNames=[""Cohort"" ""N"" ""Accuracy"" ""BalancedAccuracy"" ""MacroF1"" ""NotAssigned""]);", ...
                "classReports = table(strings(0, 1), cell(0, 1), VariableNames=[""Cohort"" ""Report""]);", ...
                "report = " + obj.reportCall("isCal") + ";", add("Calibration (fit)")];
            if ~isempty(obj.CV)
                lines = [lines, "report = patworks.metrics.classificationReport(" + n.CV + ".PooledTruth, " + ...
                    n.CV + ".PooledPredictions);", add("Calibration (CV)")];
            end
            for name = obj.knownCohorts()
                lines = [lines, "inCohort = cohort == " + textLiteral(name) + " & known;", ...
                    "report = " + obj.reportCall("inCohort") + ";", add(name)]; %#ok<AGROW>
            end
            lines = [lines, "assigned = string(predicted);", ...
                "predictions = table((1:numel(truth)).', ids, cohort, truth, assigned, assigned == truth & known, " + ...
                    "DimensionNames=[""Sample"" ""Variables""], ...", ...
                "    VariableNames=[""Row"" ""SampleID"" ""Cohort"" ""Reference"" ""Predicted"" ""Correct""]);"];
            state = obj.State;
            compared = obj.comparisonFor(state, false);
            if isempty(compared.Value)
                return
            end
            c = compared.Value;
            names = "ModelNames=[""Baseline"" ""This model""]";
            if isempty(c.Baseline)
                % No cohort row to compare: only the cross-validations.
                lines = [lines, "", "% No row to compare the models on: " + oneLine(c.Message), ...
                    "comparison = struct(""Baseline"", [], ""Candidate"", [], ""Test"", ""none"", ""Paired"", [], ...", ...
                    "    ""Message"", " + messageLiteral(c.Message) + ", ""CVPaired"", [], ""CVMessage"", """");"];
                lines = [lines, obj.cvPairedLines(c, n, names, state)];
                return
            end
            lines = [lines, "", "% The " + obj.baselineOf(state).Word + "'s and this model's confusion on the " + ...
                lower(state.Cohort) + " rows and McNemar's paired test", obj.baselineLine(n, meta, state), ...
                "pairRows = find(cohort == " + textLiteral(state.Cohort) + " & known);", ...
                "comparison = struct(""Baseline"", patworks.metrics.classificationReport(truth(pairRows), " + ...
                    "baselinePredicted(pairRows)), ...", ...
                "    ""Candidate"", patworks.metrics.classificationReport(truth(pairRows), predicted(pairRows)), ...", ...
                "    ""Test"", ""none"", ""Paired"", [], ""Message"", """", ""CVPaired"", [], ""CVMessage"", """");"];
            if isempty(c.Paired)
                lines = [lines, "% McNemar's test was refused: " + oneLine(c.Message), ...
                    "comparison.Message = " + messageLiteral(c.Message) + ";"];
            else
                lines = [lines, "evidence = table(""row "" + pairRows, truth(pairRows), " + ...
                    "VariableNames=[""SampleID"" ""Observed""]);"];
                if c.Paired.Unit == "specimen"
                    lines(end+1) = "evidence.SpecimenID = ids(pairRows);   % replicate scans: the specimen is the unit";
                end
                lines = [lines, "baselineRows = evidence;", ...
                    "baselineRows.Predicted = baselinePredicted(pairRows);", ...
                    "candidateRows = evidence;", ...
                    "candidateRows.Predicted = predicted(pairRows);", ...
                    "comparison.Paired = patworks.metrics.pairedClassifierComparison(baselineRows, " + ...
                        "candidateRows, " + names + ");", ...
                    "comparison.Test = ""McNemar"";"];
            end
            lines = [lines, obj.cvPairedLines(c, n, names, state)];
        end

        function lines = cvPairedLines(obj, c, n, names, state)
            % The code of McNemar's test of the two cross-validations.
            lines = strings(1, 0);
            if isempty(obj.baselineOf(state).CV)
                return
            end
            cvName = obj.baselineCVName(n, state);
            lines = [lines, "% McNemar's test of the two cross-validations (the same splits)"];
            if isempty(c.CVPaired)
                lines = [lines, "% Refused: " + oneLine(c.CVMessage), ...
                    "comparison.CVMessage = " + messageLiteral(c.CVMessage) + ";"];
            elseif c.CVPaired.Unit == "specimen"
                lines = [lines, "calRows = find(isCal);", ...
                    "cvInfo = table(""row "" + calRows, ids(calRows), VariableNames=[""SampleID"" ""SpecimenID""]);", ...
                    "comparison.CVPaired = patworks.metrics.pairedClassifierComparison(" + cvName + ", " + ...
                        n.CV + ", SampleInfo=cvInfo, " + names + ");"];
            else
                lines(end+1) = "comparison.CVPaired = patworks.metrics.pairedClassifierComparison(" + ...
                    cvName + ", " + n.CV + ", " + names + ");";
            end
        end

        function text = reportCall(obj, rows)
            if obj.IsMembership
                text = "patworks.metrics.classificationReport(truth(" + rows + "), membership(" + rows + ...
                    ", :), Classes=classes)";
            else
                text = "patworks.metrics.classificationReport(truth(" + rows + "), predicted(" + rows + "))";
            end
        end

        function line = baselineLine(obj, n, meta, state)
            % The baseline's predictions of every row: the held model, else Baseline=.
            name = obj.baselineName(n, state);
            if obj.InputKind == "data"
                line = "baselinePredicted = predict(" + name + ", " + n.Data + ");";
            elseif isempty(obj.TestInput)
                line = "baselinePredicted = predict(" + name + ", " + n.Data + meta + ");";
            else
                line = "baselinePredicted = [predict(" + name + ", " + n.Data + meta + ...
                    "); predict(" + name + ", Xtest" + meta + ")];";
            end
        end

        function column = baselineColumn(obj, state)
            % The response column of the baseline's predictions (computed with the comparison).
            column = obj.baselineFor(obj.baselineOf(state)).Column;
        end

        function name = baselineName(obj, n, state)
            % The name the code reads the baseline of STATE by: Baseline=,
            % the fitted model itself (held in this window), or the held model.
            if isempty(state.Held)
                name = n.Baseline;
            elseif obj.isThisModel(state.Held)
                name = n.Fitted;
            else
                name = n.Held;
            end
        end

        function name = baselineCVName(obj, n, state)
            % Likewise for the baseline's cross-validation.
            if isempty(state.Held)
                name = n.BaselineCV;
            elseif obj.ownsHeldCV(state.Held)
                name = n.HeldCV;
            else
                name = n.CV;
            end
        end

        function tf = isThisModel(obj, held)
            % The held model is the model this window validates (held here).
            tf = string(held.Stamp) == obj.fittedStamp();
        end

        function stamp = fittedStamp(obj)
            if obj.FittedStampCache == ""
                obj.FittedStampCache = patworks.app.internal.AppWindow.fingerprint(obj.Fitted);
            end
            stamp = obj.FittedStampCache;
        end

        % ---- window -------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            % Only the settings of the view shown are in the sidebar: the
            % plot settings with Prediction (Reset view also with
            % Compare), the method performance settings with Method
            % performance (built when first shown). layoutSidebar moves
            % hidden rows to the end, at height 0, so no gaps are left.
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            side.Scrollable = 'on';
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};
            classifier = obj.Task == "classification";
            obj.Side = struct('Handle', {}, 'Height', {}, 'Shown', {});

            summary = obj.dataSummary();
            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', summary, ...
                'FontColor', T.MutedText, 'Tag', 'Summary');
            obj.addSide(obj.UI.Summary, row);
            inputs = obj.inputSummary();
            obj.UI.Inputs = uilabel(side, 'Text', inputs, 'Tooltip', inputs, 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'Inputs', 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.Inputs, 'fit');
            obj.UI.Seen = uilabel(side, 'Text', '', 'WordWrap', 'on', 'FontColor', T.Error, ...
                'Tag', 'SeenNote', 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.Seen, 'fit');

            obj.addSide(T.heading(side, 'View'), heading);
            viewRow = uigridlayout(side, [1 3], 'ColumnWidth', {'1x', '1x', '1.6x'}, plain{:});
            obj.addSide(viewRow, row);
            labels = ["Prediction", "Compare", "Method performance"];
            tags = ["ViewPrediction", "ViewCompare", "ViewMethodPerformance"];
            for k = 1:3
                name = obj.ViewNames(k);
                obj.UI.(tags(k)) = uibutton(viewRow, 'Text', labels(k), 'Tag', tags(k), ...
                    'Tooltip', sprintf('%s view (%d)', labels(k), k), ...
                    'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.showView(name)));
            end
            if classifier
                set(obj.UI.ViewMethodPerformance, 'Enable', 'off', 'Tooltip', ...
                    'Off: method performance assesses continuous results; a classifier has none');
            end

            obj.addSide(T.heading(side, 'Cohort (compared and assessed)'), heading);
            items = cellstr(obj.Cohorts);
            data = cellstr(obj.Cohorts);
            if isempty(items)
                items = {'none'};
                data = {''};
            end
            cohortTip = 'The rows the comparison and the method performance use (by role)';
            if isempty(obj.Cohorts)
                cohortTip = 'Off: the data has no test or validation rows (Role) to compare or assess';
            end
            obj.UI.Cohort = uidropdown(side, 'Tag', 'Cohort', 'Items', items, 'ItemsData', data, ...
                'Enable', matlab.lang.OnOffSwitchState(~isempty(obj.Cohorts)), 'Tooltip', cohortTip, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setCohort(source.Value)));
            obj.addSide(obj.UI.Cohort, row);

            % Hold this model as the baseline; reopen the window on
            % another model with result(app).Restore to compare the two.
            obj.addSide(T.heading(side, 'Baseline (compared with)'), heading);
            holdRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1.4x', '1x'}, plain{:});
            obj.addSide(holdRow, row);
            obj.UI.Hold = uibutton(holdRow, 'Text', 'Hold this model', 'Tag', 'HoldModel', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.holdModel()));
            obj.UI.Release = uibutton(holdRow, 'Text', 'Release', 'Tag', 'ReleaseModel', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.releaseModel()));

            obj.UI.PlotHeading = T.heading(side, 'Prediction plots');
            obj.addSide(obj.UI.PlotHeading, heading, "plots");
            if classifier
                plotRow = uigridlayout(side, [1 4], 'ColumnWidth', {'1x', 'fit', '1x', 'fit'}, plain{:});
                classes = cellstr(obj.Classes);
                shown = obj.Classes;
                if numel(shown) < 2
                    shown = [shown; shown];
                end
                obj.UI.ClassA = uidropdown(plotRow, 'Tag', 'ClassA', 'Items', classes, 'Value', char(shown(1)), ...
                    'Tooltip', 'First class of the class-score plot', ...
                    'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setClassPair(source.Value, obj.ClassPair(2))));
                versus = uilabel(plotRow, 'Text', 'vs', 'FontColor', T.Text);
                obj.UI.ClassB = uidropdown(plotRow, 'Tag', 'ClassB', 'Items', classes, 'Value', char(shown(2)), ...
                    'Tooltip', 'Second class of the class-score plot', ...
                    'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setClassPair(obj.ClassPair(1), source.Value)));
                set([obj.UI.ClassA, obj.UI.ClassB], 'Enable', ...
                    matlab.lang.OnOffSwitchState(any(obj.ViewSpec.Kind == ["coomans", "classScores"])));
                if ~any(obj.ViewSpec.Kind == ["coomans", "classScores"])
                    set([obj.UI.ClassA, obj.UI.ClassB], 'Tooltip', ...
                        'Off: the class-score plot of this model shows every class at once');
                end
                obj.UI.PlotSettings = [obj.UI.ClassA, versus, obj.UI.ClassB];
            else
                plotRow = uigridlayout(side, [1 3], 'ColumnWidth', {'fit', '1x', 'fit'}, plain{:});
                versus = uilabel(plotRow, 'Text', 'Residuals vs', 'FontColor', T.Text);
                obj.UI.ResidualAxis = uidropdown(plotRow, 'Tag', 'ResidualAxis', ...
                    'Items', {'Reference value', 'Sample (row)'}, 'ItemsData', {'reference', 'sample'}, ...
                    'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.residualsAgainst(source.Value)));
                obj.UI.PlotSettings = [versus, obj.UI.ResidualAxis];
            end
            obj.addSide(plotRow, row, "plots");
            uibutton(plotRow, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show every point again (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));

            if ~classifier
                % A classifier has no method performance (its view button
                % is off and says why).
                obj.addSide(T.heading(side, 'Method performance (assessMethodPerformance)'), heading, "study");
                obj.Form = patworks.app.internal.SettingsForm(side, ...
                    Callback=@(name, value) obj.guarded(@() obj.onStudyEdited(name, value)), EmptyText="");
                obj.own(obj.Form);
                obj.addSide(obj.Form.Panel, 'fit', "study");
            end

            obj.addSide(T.heading(side, 'Reports'), heading);
            reportGrid = uigridlayout(side, [2 2], 'RowHeight', {row, row}, 'RowSpacing', T.Spacing / 2, plain{:});
            obj.addSide(reportGrid, 2 * row + T.Spacing / 2);
            texts = ["CV report", "Model report", "Comparison report", "Method report"];
            tags = ["ReportValidation", "ReportModel", "ReportComparison", "ReportMethodPerformance"];
            for k = 1:4
                kind = obj.ReportKinds(k);
                obj.UI.(tags(k)) = uibutton(reportGrid, 'Text', texts(k) + "…", 'Tag', tags(k), ...
                    'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.writeReport(kind)));
            end
            % What turns the reports that are off on (their tooltips say it in full).
            obj.UI.ReportHint = uilabel(side, 'Text', '', 'WordWrap', 'on', 'FontColor', T.MutedText, ...
                'FontSize', T.StatusFontSize, 'Tag', 'ReportHint', 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.ReportHint, 'fit', "hint");
            obj.UI.ReportList = uilabel(side, 'Text', '', 'WordWrap', 'on', 'FontColor', T.MutedText, ...
                'Tag', 'ReportList', 'VerticalAlignment', 'top');
            obj.addSide(obj.UI.ReportList, 'fit');
            obj.layoutSidebar();

            obj.buildPlots();
        end

        function addSide(obj, handle, height, name)
            % A sidebar row: shown always (NAME "") or while NAME is shown.
            if nargin < 4
                name = "";
            end
            obj.Side(end+1) = struct('Handle', handle, 'Height', {height}, 'Shown', string(name));
        end

        function shown = sidebarShown(obj)
            % Which named rows of the sidebar belong to the view shown.
            hint = false;
            if isfield(obj.UI, 'ReportHint')
                hint = strlength(string(obj.UI.ReportHint.Text)) > 0;
            end
            shown = struct( ...
                'plots', obj.ViewName ~= "methodPerformance", ...
                'study', obj.ViewName == "methodPerformance", ...
                'hint', hint);
        end

        function layoutSidebar(obj)
            % The rows shown first, in order, each at its height, then the
            % row that takes the rest of the height; the hidden rows after
            % it, at height 0 and not visible (a hidden row between two
            % shown ones would leave two row spacings of gap).
            shown = obj.sidebarShown();
            side = obj.Layout.Sidebar;
            count = numel(obj.Side);
            on = true(1, count);
            for k = 1:count
                if obj.Side(k).Shown ~= ""
                    on(k) = shown.(obj.Side(k).Shown);
                end
            end
            order = [find(on), find(~on)];
            visibleCount = nnz(on);
            heights = [{obj.Side(on).Height}, {'1x'}, repmat({0}, 1, count - visibleCount)];
            if ~isequal(side.RowHeight, heights)
                side.RowHeight = heights;
            end
            for r = 1:count
                place = r + (r > visibleCount);
                handle = obj.Side(order(r)).Handle;
                if handle.Layout.Row ~= place
                    handle.Layout.Row = place;
                end
                visible = matlab.lang.OnOffSwitchState(on(order(r)));
                if handle.Visible ~= visible
                    handle.Visible = visible;
                end
            end
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            area = obj.Layout.Plots;
            common = {'Padding', [0 0 0 0], 'RowSpacing', T.Spacing / 2, 'ColumnSpacing', T.Spacing, ...
                'BackgroundColor', T.Background};
            if obj.Task == "classification"
                obj.buildClassPanels(area, common);
            else
                obj.buildRegressionPanels(area, common);
            end

            % Method performance: conclusion, error and precision plots, criteria and evidence.
            panel = uigridlayout(area, [3 1], 'RowHeight', {'fit', '1x', 170}, common{:}, ...
                'Tag', 'PerformanceView', 'Visible', 'off');
            panel.Layout.Row = 1;
            panel.Layout.Column = 1;
            obj.UI.PerformancePanel = panel;
            top = uigridlayout(panel, [1 3], 'ColumnWidth', {'1x', 110, 220}, common{:});
            obj.UI.Conclusion = uilabel(top, 'Text', '', 'Tag', 'Conclusion', 'WordWrap', 'on', ...
                'FontName', T.FontName, 'FontSize', T.FontSize, 'FontWeight', 'bold', 'FontColor', T.Text);
            obj.UI.Assess = uibutton(top, 'Text', 'Assess', 'Tag', 'Assess', ...
                'Tooltip', 'Assess with these settings (A); the simulations run only now', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.assess()));
            obj.UI.Condition = uidropdown(top, 'Tag', 'Condition', 'Items', {'all'}, ...
                'Tooltip', 'Acquisition condition drawn', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showCondition(source.Value)));
            holder = uipanel(panel, 'BorderType', 'none', 'BackgroundColor', T.Background);
            layout = tiledlayout(holder, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Axes.Error = nexttile(layout, 1);
            obj.Axes.Precision = nexttile(layout, 2);
            set(obj.Axes.Error, 'Tag', 'ErrorPlot');
            set(obj.Axes.Precision, 'Tag', 'PrecisionPlot');
            T.plotInPixels([obj.Axes.Error, obj.Axes.Precision]);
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

            for name = ["Predicted", "Residuals", "Compare", "ModelView"]
                view = obj.Views.(name);
                if isempty(view)
                    continue
                end
                obj.Axes.(name) = view.Axes;
                obj.own(view);
                view.ResetFcn = @() obj.guarded(@() obj.resetView());
                obj.own(listener(view, 'PointsClicked', @(source, data) ...
                    obj.guarded(@() obj.onPointsClicked(source, data))));
            end
            obj.showStatistics();
        end

        function buildRegressionPanels(obj, area, common)
            T = patworks.app.internal.AppTheme;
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
                YLabel="Predicted " + obj.ResponseLabel, Tag="PredictedPlot", MaxLabels=1, FixedHeader=true, ...
                LegendLocation="northwest");
            % Both legends inside and both headers fixed, as in Model: an outside
            % legend is measured by the tiled layout and its entries change after
            % the first frame (the selected sample), so a window opened at its
            % size sometimes kept a two-row legend band that a resize removed.
            obj.Views.Residuals = patworks.app.internal.ScatterView(nexttile(layout, 2), ...
                Title="Residuals", YLabel="Predicted − reference" + unitsText(obj.Units), ...
                Tag="ResidualPlot", MaxLabels=1, FixedHeader=true, ...
                LegendLocation="corner", LegendRow=0.03);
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
                YLabel="|This model − reference|" + unitsText(obj.Units), Tag="ComparePlot", MaxLabels=1, ...
                FixedHeader=true, InfoLines=1, InfoWidth=patworks.app.internal.TileHeader.FullWidth);
                % FixedHeader: the title names the baseline or the held model
            obj.Views.Compare.setDiagonal(true, "Equal error");
            obj.UI.Comparison = uitable(panel, 'Tag', 'ComparisonTable', 'RowName', {}, ...
                'FontSize', T.HeaderFontSize, 'ColumnSortable', false);
        end

        function buildClassPanels(obj, area, common)
            % A classifier: the class-score plot and the confusion matrix, the
            % statistics per cohort and the per-class report; Compare: the two
            % models' confusion matrices side by side.
            T = patworks.app.internal.AppTheme;
            panel = uigridlayout(area, [3 1], 'RowHeight', {'1x', T.RowHeight, 150}, common{:}, ...
                'Tag', 'PredictionView');
            panel.Layout.Row = 1;
            panel.Layout.Column = 1;
            obj.UI.PredictionPanel = panel;
            holder = uipanel(panel, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'PlotArea');
            layout = tiledlayout(holder, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Layout.Stack = layout;
            % Inside legend and fixed header: the highlighted sample adds a
            % legend entry after the first frame (see buildRegressionPanels).
            obj.Views.ModelView = patworks.app.internal.ScatterView(nexttile(layout, 1), ...
                Title="Class scores", Tag="ModelPlot", MaxLabels=1, FixedHeader=true, ...
                LegendLocation="corner", LegendRow=0.03);
            obj.Axes.Confusion = confusionAxes(nexttile(layout, 2), "ConfusionPlot");
            obj.Headers.Confusion = patworks.app.internal.TileHeader(obj.Axes.Confusion, Tag="ConfusionPlot", ...
                InfoLines=2, InfoWidth=patworks.app.internal.TileHeader.HalfWidth);
            obj.own(obj.Headers.Confusion);
            middle = uigridlayout(panel, [1 3], 'ColumnWidth', {'1x', 'fit', 200}, common{:});
            obj.UI.StatisticsTitle = uilabel(middle, 'Text', ...
                'Statistics per cohort (patworks.metrics.classificationReport)', 'Tag', 'StatisticsTitle', ...
                'FontName', T.FontName, 'FontSize', T.FontSize, 'FontWeight', 'bold', 'FontColor', T.Text, ...
                'Tooltip', char(mccTooltip()));
            uilabel(middle, 'Text', 'Confusion of', 'FontColor', T.Text);
            names = cellstr(string(obj.StatisticsTable.Cohort));
            obj.UI.ReportCohort = uidropdown(middle, 'Tag', 'ReportCohort', 'Items', names, ...
                'Tooltip', 'The cohort whose confusion matrix and per-class report are shown', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showReport(source.Value)));
            bottom = uigridlayout(panel, [1 2], 'ColumnWidth', {'1x', '1.3x'}, common{:});
            obj.UI.Statistics = uitable(bottom, 'Tag', 'Statistics', 'RowName', {}, ...
                'FontSize', T.HeaderFontSize, 'ColumnSortable', false);
            obj.UI.ClassReport = uitable(bottom, 'Tag', 'ClassReport', 'RowName', {}, ...
                'FontSize', T.HeaderFontSize, 'ColumnSortable', false);

            panel = uigridlayout(area, [3 1], 'RowHeight', {'1x', 'fit', 78}, common{:}, 'Tag', 'CompareView', ...
                'Visible', 'off');
            panel.Layout.Row = 1;
            panel.Layout.Column = 1;
            obj.UI.ComparePanel = panel;
            holder = uipanel(panel, 'BorderType', 'none', 'BackgroundColor', T.Background);
            layout = tiledlayout(holder, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Axes.CompareBaseline = confusionAxes(nexttile(layout, 1), "CompareBaseline");
            obj.Axes.CompareCandidate = confusionAxes(nexttile(layout, 2), "CompareCandidate");
            for name = ["CompareBaseline", "CompareCandidate"]
                obj.Headers.(name) = patworks.app.internal.TileHeader(obj.Axes.(name), Tag=name, ...
                    InfoLines=2, InfoWidth=patworks.app.internal.TileHeader.HalfWidth);
                obj.own(obj.Headers.(name));
            end
            % McNemar's test under the plots: a label, never the tiles' titles.
            obj.UI.CompareNote = uilabel(panel, 'Text', '', 'Tag', 'CompareNote', 'WordWrap', 'on', ...
                'FontName', T.FontName, 'FontColor', T.Text, 'Tooltip', char(mcnemarTooltip()));
            obj.UI.Comparison = uitable(panel, 'Tag', 'ComparisonTable', 'RowName', {}, ...
                'FontSize', T.HeaderFontSize, 'ColumnSortable', false);
        end

        function showStatistics(obj)
            % The statistics never change: one table, filled once. The rows
            % of cohorts seen before the model was chosen are marked.
            stats = obj.StatisticsTable;
            names = string(stats.Cohort);
            seenRows = find(ismember(names, obj.TestSeen));
            shown = names;
            shown(seenRows) = shown(seenRows) + " · seen";
            if ~isempty(seenRows)
                T = patworks.app.internal.AppTheme;
                addStyle(obj.UI.Statistics, uistyle('FontColor', T.Error), 'row', seenRows);
            end
            if obj.Task == "classification"
                % MCC from each row's report; NaN (undefined, or SIMCA's
                % membership, where one label per row is not given) is "–".
                mcc = cellfun(@(report) report.MCC, obj.ClassReportTable.Report);
                cells = [cellstr(shown), num2cell(stats.N), ...
                    cellstr(replace(compose("%.3f", [stats.Accuracy, stats.BalancedAccuracy, stats.MacroF1, ...
                    mcc(:)]), "NaN", "–")), num2cell(stats.NotAssigned)];
                set(obj.UI.Statistics, 'Data', cells, 'ColumnName', ...
                    {'Cohort', 'N', 'Accuracy', 'Balanced', 'Macro F1', 'MCC', 'No class'});
                return
            end
            measure = repmat("RMSEP", numel(names), 1);
            measure(names == "Calibration (fit)") = "RMSEC";
            measure(names == "Calibration (CV)") = "RMSECV";
            ratioLabel = replace(measure, "RMSE", "RPD");
            bias = patworks.app.internal.shownBias(stats.Bias, obj.YRef);
            cells = [cellstr(shown), cellstr(measure), num2cell(stats.N), ...
                cellstr(compose("%.4g", [stats.RMSE, bias, stats.SEP, stats.R2, stats.Slope, ...
                stats.Intercept, stats.Syx, stats.ReferenceSD])), ...
                cellstr(ratioLabel + " " + compose("%.4g", stats.RPD))];
            set(obj.UI.Statistics, 'Data', cells, 'ColumnName', ...
                {'Cohort', 'Error', 'N', 'RMSE', 'Bias', 'SEP', 'R²', 'Slope', 'Intercept', 'Syx', ...
                'Ref SD', 'RPD (SD/RMSE)'});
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
            if obj.Task == "classification"
                if numel(obj.ClassPair) == 2
                    obj.UI.ClassA.Value = char(obj.ClassPair(1));
                    obj.UI.ClassB.Value = char(obj.ClassPair(2));
                end
                if ~strcmp(obj.UI.ReportCohort.Value, obj.ReportCohort)
                    obj.UI.ReportCohort.Value = char(obj.ReportCohort);
                end
            else
                if ~strcmp(obj.UI.ResidualAxis.Value, obj.ResidualAxis)
                    obj.UI.ResidualAxis.Value = char(obj.ResidualAxis);
                end
                if obj.ViewName == "methodPerformance"
                    % Built when first shown; values set from code
                    % (setStudyOption) show when it is.
                    shown = state.Study;
                    if shown.IndependentUnit == ""
                        shown.IndependentUnit = "none";
                    end
                    obj.Form.show("Study", obj.studySpecs(), shown);
                end
            end
            % The plot settings with the Prediction view; Reset view also
            % with Compare.
            plotHeading = 'Prediction plots';
            if obj.ViewName ~= "prediction"
                plotHeading = 'Plots';
            end
            if ~strcmp(obj.UI.PlotHeading.Text, plotHeading)
                obj.UI.PlotHeading.Text = plotHeading;
            end
            set(obj.UI.PlotSettings, 'Visible', matlab.lang.OnOffSwitchState(obj.ViewName == "prediction"));
            obj.syncAssessButton();
            held = ~isempty(state.Held);
            heldHere = held && obj.isHeldHere(state.Held);
            releaseTip = 'Drop the held model (Compare uses Baseline= again)';
            if ~held
                releaseTip = 'Off: no model is held (Hold this model first)';
            end
            holdTip = ['Hold this model as the baseline of Compare (H); open the window on ' ...
                'another model with result(app).Restore to compare the two'];
            if heldHere
                holdTip = ['Off: this model is the held model; open the window on another model ' ...
                    'with result(app).Restore to compare the two (Release drops it)'];
            end
            set(obj.UI.Release, 'Enable', matlab.lang.OnOffSwitchState(held), 'Tooltip', releaseTip);
            set(obj.UI.Hold, 'Enable', matlab.lang.OnOffSwitchState(~heldHere), 'Tooltip', holdTip);
            inputs = obj.inputSummary();
            if ~strcmp(obj.UI.Inputs.Text, inputs)
                set(obj.UI.Inputs, 'Text', char(inputs), 'Tooltip', char(inputs));
            end
            seen = obj.seenText();
            if seen ~= ""
                seen = upper(extractBefore(seen, 2)) + extractAfter(seen, 1);
            end
            if ~strcmp(obj.UI.Seen.Text, seen)
                obj.UI.Seen.Text = char(seen);
            end
            hints = strings(1, 0);
            for k = 1:4
                tag = ["ReportValidation", "ReportModel", "ReportComparison", "ReportMethodPerformance"];
                kind = obj.ReportKinds(k);
                [available, why] = obj.reportAvailableShown(kind);
                tip = "Write the " + kind + " report into a new folder";
                if ~available
                    tip = "Not available: " + why;
                    hints(end+1) = obj.reportHint(kind, why); %#ok<AGROW>
                end
                set(obj.UI.(tag(k)), 'Enable', matlab.lang.OnOffSwitchState(available), 'Tooltip', char(tip));
            end
            hint = "";
            if ~isempty(hints)
                hint = "Reports off · " + strjoin(hints, " · ");
            end
            if ~strcmp(obj.UI.ReportHint.Text, hint)
                set(obj.UI.ReportHint, 'Text', char(hint), 'Tooltip', char(hint));
            end
            obj.layoutSidebar();
            list = "No report written";
            if height(obj.Reports) > 0
                list = strjoin(obj.Reports.Kind + ": " + obj.Reports.Folder, newline);
            end
            if ~strcmp(obj.UI.ReportList.Text, list)
                obj.UI.ReportList.Text = char(list);
                obj.UI.ReportList.Tooltip = char(list);
            end
        end

        function text = reportHint(obj, kind, why)
            % What turns an unavailable report on, in a few words (the
            % tooltip of its button has WHY in full).
            classifier = obj.Task == "classification";
            switch kind
                case "validation"
                    text = "CV: open with CV=";
                case "model"
                    text = "Model: PLS regression only";
                    if obj.IsPLS
                        text = "Model: one response only";
                    end
                case "comparison"
                    if classifier
                        text = "Comparison: regression only";
                    elseif isempty(obj.baselineOf(obj.State).Model)
                        text = "Comparison: Baseline= or Hold (H)";
                    elseif startsWith(why, "not compared yet")
                        text = "Comparison: show Compare (2)";
                    else
                        text = "Comparison: see its tooltip";
                    end
                otherwise
                    if classifier
                        text = "Method: regression only";
                    elseif startsWith(why, "not assessed yet")
                        text = "Method: Assess (A) in Method performance";
                    else
                        text = "Method: see its tooltip";
                    end
            end
        end

        function syncAssessButton(obj)
            if ~obj.hasWindow() || ~isfield(obj.UI, 'Assess')
                return
            end
            if obj.IsAssessing
                set(obj.UI.Assess, 'Text', 'Assessing…', 'Enable', 'off');
                return
            end
            done = obj.Task == "regression" && obj.State.Cohort ~= "" && ...
                isKey(obj.AssessmentCache, obj.assessmentKey(obj.State));
            set(obj.UI.Assess, 'Text', 'Assess', 'Enable', matlab.lang.OnOffSwitchState( ...
                obj.Task == "regression" && obj.State.Cohort ~= "" && ~done));
        end

        function endAssessing(obj)
            if isvalid(obj)
                obj.IsAssessing = false;
                obj.CancelRequested = false;
                obj.PollClock = [];
                if obj.hasWindow()
                    obj.showRunning(false);
                    obj.syncAssessButton();
                end
            end
        end

        function stop = pollStop(obj, done, total)
            % InterruptFcn of a running assessment: called before each
            % condition and after every bootstrap draw. About ten times a
            % second it shows the progress and lets MATLAB run the pending
            % callbacks (Esc, Ctrl+., Stop), which set CancelRequested.
            if ~isvalid(obj)
                stop = true;
                return
            end
            if ~isempty(obj.ProgressFcn)
                obj.ProgressFcn(obj, done, total);
            end
            if isempty(obj.PollClock) || toc(obj.PollClock) > 0.1
                obj.PollClock = tic;
                if total > 0 && ~obj.CancelRequested
                    obj.setStatus(sprintf('Assessing the %s rows: simulation %d of %d … Esc or Stop stops it', ...
                        lower(obj.State.Cohort), done, total));
                end
                drawnow limitrate;
            end
            stop = ~isvalid(obj) || obj.CancelRequested || obj.IsClosed;
        end

        function [available, why] = reportAvailableShown(obj, kind)
            % Like reportAvailable, without computing anything the window has not shown.
            [available, why] = obj.reportAvailable(kind, false);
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

        function drawClassPrediction(obj)
            % The class-score plot (what Classification draws for this kind
            % of model), the confusion matrix and the per-class report.
            target = obj.Views.ModelView;
            key = strjoin(obj.ClassPair, "|");
            if key ~= obj.Drawn.ModelView
                obj.Drawn.ModelView = key;
                target.holdLegend(true);
                target.setLimitLines(NaN, NaN, "");
                target.setDiagonal(false);
                target.setAxisScale("linear");
                target.setAxisLimits([], []);
                switch obj.ViewSpec.Kind
                    case "coomans"
                        target.setPrompt("");
                        obj.drawCoomans(target);
                    case "latent"
                        target.setPrompt("");
                        obj.drawLatent(target);
                    case "classScores"
                        target.setPrompt("");
                        obj.drawVotes(target);
                    otherwise
                        target.setPrompt("No class-score plot for " + obj.EstimatorName + ...
                            ": the confusion matrix and the reports show its results.");
                end
                target.holdLegend(false);
            end
            rows = zeros(1, 0);
            if obj.Highlighted > 0
                rows = obj.Highlighted;
            end
            target.highlight(rows);
            match = find(string(obj.ClassReportTable.Cohort) == obj.ReportCohort, 1);
            report = obj.ClassReportTable.Report{match};
            if obj.ReportCohort ~= obj.Drawn.Confusion
                obj.Drawn.Confusion = obj.ReportCohort;
                subtitle = "Cross-validated predictions";
                if obj.ReportCohort == "Calibration (fit)"
                    subtitle = "Fitted calibration rows (not cross-validated)";
                elseif ~startsWith(obj.ReportCohort, "Calibration")
                    subtitle = "Predicted by the fitted model";
                end
                drawConfusion(obj.Axes.Confusion, obj.Headers.Confusion, report, "Confusion · " + obj.ReportCohort, ...
                    subtitle);
                obj.UI.ClassReport.Data = reportCells(report);
                obj.UI.ClassReport.ColumnName = reportColumns(report);
            end
        end

        function scores = modelScores(obj)
            % The values of the class-score plot for every row, computed once.
            if ~isempty(obj.ModelScores)
                scores = obj.ModelScores;
                return
            end
            method = char(obj.ViewSpec.Method);
            if obj.InputKind == "data"
                scores = asMatrix(feval(method, obj.Fitted, obj.Data));
            elseif isempty(obj.TestInput)
                scores = asMatrix(obj.callRows(method, obj.Fitted, obj.Data));
            else
                scores = [asMatrix(obj.callRows(method, obj.Fitted, obj.Data)); ...
                    asMatrix(obj.callRows(method, obj.Fitted, obj.TestInput))];
            end
            obj.ModelScores = scores;
            obj.Computed.ModelScores = obj.Computed.ModelScores + 1;
        end

        function drawCoomans(obj, target)
            % The distances of patworks.plot.classScores of the fitted model on every row.
            c = patworks.plot.internal.coomansData(obj.Fitted, obj.FullData, obj.ClassPair, obj.Truth);
            target.setAxisScale(c.Scale);
            target.setAxisLimits(c.AxisLimits, c.AxisLimits);
            if c.Kind == "SIMCA"
                target.setLimitLines(1, 1, "Class limits");
            else
                target.setDiagonal(true, "Class boundary");
            end
            obj.scatterByClass(target, c.Plotted, c.AxisText);
            target.setTitle("Coomans plot · " + obj.ClassPair(1) + " vs " + obj.ClassPair(2));
            target.setInfo(obj.modelViewNote());
        end

        function drawLatent(obj, target)
            % Scores of the first two components, coloured by true class.
            scores = obj.modelScores();
            label = obj.ViewSpec.Label;
            if size(scores, 2) >= 2
                xy = scores(:, 1:2);
                labels = label + [" 1", " 2"];
            else
                xy = [(1:size(scores, 1)).', scores(:, 1)];
                labels = ["Sample (row of the data)", label + " 1"];
            end
            obj.scatterByClass(target, xy, labels);
            target.setTitle("Scores by true class · " + obj.EstimatorName);
            target.setInfo(obj.modelViewNote());
        end

        function drawVotes(obj, target)
            % Two columns of the classifier's class scores (votes, vote shares).
            scores = obj.modelScores();
            label = obj.ViewSpec.Label;
            [~, pair] = ismember(obj.ClassPair, obj.Classes);
            if size(scores, 2) == numel(obj.Classes) && all(pair > 0)
                xy = scores(:, pair);
                labels = label + " · " + obj.ClassPair;
            else
                xy = [(1:size(scores, 1)).', scores(:, 1)];
                labels = ["Sample (row of the data)", label];
            end
            obj.scatterByClass(target, xy, labels);
            target.setTitle(obj.EstimatorName + " " + lower(label) + " · " + obj.ClassPair(1) + ...
                " vs " + obj.ClassPair(2));
            target.setInfo(obj.modelViewNote());
        end

        function scatterByClass(obj, target, xy, labels)
            % Every row: its cohort's marker, its true class's colour (grey
            % when unknown), one legend key per class.
            S = patworks.plotting.Style;
            truth = obj.Truth;
            classes = unique([obj.Classes; truth(obj.Known)], 'stable');
            colors = zeros(numel(truth), 3);
            names = strings(0, 1);
            keys = zeros(0, 3);
            for k = 1:numel(classes)
                rows = truth == classes(k) & obj.Known;
                if ~any(rows)
                    continue
                end
                color = patworks.plot.internal.roleStyle(classes(k), k, classes);
                colors(rows, :) = repmat(color, nnz(rows), 1);
                names(end+1, 1) = classes(k); %#ok<AGROW>
                keys(end+1, :) = color; %#ok<AGROW>
            end
            unknown = ~obj.Known;
            if any(unknown)
                grey = validatecolor(S.ReferenceColor);
                colors(unknown, :) = repmat(grey, nnz(unknown), 1);
                names(end+1, 1) = "Class unknown";
                keys(end+1, :) = grey;
            end
            target.setPoints(double(xy(:, 1)), double(xy(:, 2)), obj.CohortLabel, obj.SampleIDs);
            target.setColors(colors);
            target.setKeys(names, keys);
            target.Axes.XLabel.String = labels(1);
            target.Axes.YLabel.String = labels(2);
        end

        function text = modelViewNote(obj)
            text = "Fitted model, every row · calibration rows not cross-validated";
            if any(~obj.IsCal)
                text = "Fitted model, every row · " + strjoin(lower(obj.Cohorts), "/") + " by marker";
            end
        end

        function drawClassComparison(obj)
            state = obj.State;
            entry = obj.comparisonFor(state, false);
            base = obj.baselineOf(state);
            key = state.Cohort + "|" + ~isempty(entry.Value) + "|" + base.Key;
            if key == obj.Drawn.Compare
                return
            end
            obj.Drawn.Compare = key;
            if isempty(entry.Value) || isempty(entry.Value.Baseline)
                for name = ["CompareBaseline", "CompareCandidate"]
                    cla(obj.Axes.(name));
                    obj.Headers.(name).setTitle("");
                    obj.Headers.(name).setInfo("");
                end
                set(obj.UI.Comparison, 'Data', {}, 'ColumnName', {});
                if isempty(entry.Value)
                    obj.UI.CompareNote.Text = char(entry.Message);
                else
                    % No cohort row to compare (Message says why); the
                    % cross-validations are still tested (BaselineCV=).
                    c = entry.Value;
                    lines = [string(c.Message), ...
                        pairedLines(c.CVPaired, c.CVMessage, "McNemar's test of the cross-validations")];
                    obj.UI.CompareNote.Text = char(strjoin(lines, newline));
                end
                return
            end
            c = entry.Value;
            rows = numel(obj.pairRows(state.Cohort));
            drawConfusion(obj.Axes.CompareBaseline, obj.Headers.CompareBaseline, c.Baseline, ...
                upperFirst(base.Word) + " · " + state.Cohort, rows + " rows with a known class");
            drawConfusion(obj.Axes.CompareCandidate, obj.Headers.CompareCandidate, c.Candidate, ...
                "This model · " + state.Cohort, rows + " rows with a known class");
            obj.UI.CompareNote.Text = char(strjoin(mcnemarLines(c, lower(state.Cohort) + " rows"), newline));
            ratio = @(v) cellstr(replace(compose("%.3f", v), "NaN", "–"));
            reports = [c.Baseline; c.Candidate];
            cells = [{char(upperFirst(base.Word)); 'This model'}, ratio([reports.Accuracy].'), ratio([reports.BalancedAccuracy].'), ...
                ratio([reports.MacroF1].'), ratio([reports.MCC].'), num2cell([reports.NumNotAssigned].')];
            set(obj.UI.Comparison, 'Data', cells, 'ColumnName', ...
                {'Model', 'Accuracy', 'Balanced', 'Macro F1', 'MCC', 'No class'});
        end

        function drawPrediction(obj)
            if obj.Task == "classification"
                obj.drawClassPrediction();
                return
            end
            y = obj.YRef;
            predicted = obj.Predicted(:, obj.PredColumn);
            calLabel = "Calibration (fit)";
            oof = obj.cvPredictions();
            if ~isempty(oof)
                predicted(obj.IsCal) = oof;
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
            if obj.Task == "classification"
                obj.drawClassComparison();
                return
            end
            state = obj.State;
            entry = obj.comparisonFor(state, false);
            base = obj.baselineOf(state);
            view = obj.Views.Compare;
            key = state.Cohort + "|" + ~isempty(entry.Value) + "|" + base.Key;
            if key ~= obj.Drawn.Compare
                obj.Drawn.Compare = key;
                view.setTitle("Absolute error: " + base.Word + " vs this model");
                view.Axes.XLabel.String = "|" + upperFirst(base.Word) + " − reference|" + unitsText(obj.Units);
                if isempty(entry.Value)
                    view.setPrompt(entry.Message);
                    set(obj.UI.Comparison, 'Data', {}, 'ColumnName', {});
                else
                    view.setPrompt("");
                    rows = obj.pairRows(state.Cohort);
                    y = obj.YRef(rows);
                    predictions = obj.baselineFor(base);
                    view.setPoints(double(abs(predictions.Predicted(rows, predictions.Column) - y)), ...
                        double(abs(obj.Predicted(rows, obj.PredColumn) - y)), obj.CohortLabel(rows), ...
                        obj.SampleIDs(rows));
                    s = entry.Value.Summary;
                    view.setInfo(sprintf('%s rows · %d pairs · below the line: this model is closer', ...
                        state.Cohort, s.Pairs(1)));
                    names = {'Pairs', 'RMSE_A', 'RMSE_B', 'DeltaRMSE', 'MAE_A', 'MAE_B', 'DeltaMAE', ...
                        'Bias_A', 'Bias_B', 'DeltaBias'};
                    values = s{1, names};
                    values(8:10) = patworks.app.internal.shownBias(values(8:10), y);
                    cells = [num2cell(s.Pairs(1)), cellstr(compose("%.4g", values(2:end)))];
                    word = char(extractBefore(base.Word + " ", " "));   % "baseline" or "held"
                    set(obj.UI.Comparison, 'Data', cells, 'ColumnName', ...
                        {'Pairs', ['RMSE ' word], 'RMSE this', 'Δ RMSE', ['MAE ' word], 'MAE this', ...
                        'Δ MAE', ['Bias ' word], 'Bias this', 'Δ bias'});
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
            entry = obj.assessmentFor(state, false);
            obj.syncCriteria(state.Study);
            if isempty(entry.Value)
                obj.UI.Conclusion.Text = char(entry.Message);
                obj.UI.Condition.Enable = 'off';
                if obj.Drawn.Performance ~= ""
                    cla(obj.Axes.Error, 'reset');
                    cla(obj.Axes.Precision, 'reset');
                    patworks.app.internal.AppTheme.plotInPixels([obj.Axes.Error, obj.Axes.Precision]);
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
                % cla reset inside resets the axes; the text sizes in pixels
                % and MATLAB's toolbar and default interactions are set
                % again after it.
                patworks.validation.internal.drawPerformance(a, condition, obj.Axes.Error, obj.Axes.Precision);
                patworks.app.internal.AppTheme.plotInPixels([obj.Axes.Error, obj.Axes.Precision]);
                patworks.app.internal.nativeNavigation([obj.Axes.Error, obj.Axes.Precision]);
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

        function onPointsClicked(obj, source, data)
            % A click on a point names it in every plot; on empty space clears the mark.
            if isempty(data.Indices)
                if obj.Highlighted > 0
                    obj.highlightSample(0);
                end
                return
            end
            index = data.Indices(1);
            if ~isempty(obj.Views.Compare) && source == obj.Views.Compare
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
                obj.Form.showError(string(problem.message), name, value);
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
            if obj.Task == "classification"
                truth = obj.Truth(index);
                if ~obj.Known(index)
                    truth = "unknown";
                end
                assigned = string(obj.Predicted(index));
                if ismissing(assigned) || assigned == ""
                    assigned = "no class";
                end
                text = obj.Keys.label(index) + " · " + obj.CohortLabel(index) + " · class " + truth + ...
                    " · predicted " + assigned;
                if obj.IsMembership
                    accepted = reshape(obj.Classes(obj.Membership(index, :)), 1, []);
                    if isempty(accepted)
                        accepted = "none";
                    end
                    text = text + " · accepted by " + strjoin(accepted, ", ");
                end
                return
            end
            % A calibration row shows the prediction the plot draws: its
            % cross-validated one when CV= has one per calibration row.
            value = obj.Predicted(index, obj.PredColumn);
            source = "";
            oof = obj.cvPredictions();
            if obj.IsCal(index) && ~isempty(oof)
                value = oof(nnz(obj.IsCal(1:index)));
                source = " (CV)";
            elseif obj.IsCal(index)
                source = " (fit)";
            end
            text = obj.Keys.label(index) + " · " + obj.CohortLabel(index) + " · reference " + ...
                shortNumber(obj.YRef(index)) + " · predicted " + shortNumber(value) + source;
        end

        function oof = cvPredictions(obj)
            % CV= predictions of every calibration row, in row order ([] when it has none).
            oof = [];
            if ~isempty(obj.CV) && ~isempty(fieldOr(obj.CV, 'OutOfFoldPredictions')) && ...
                    size(obj.CV.OutOfFoldPredictions, 1) == nnz(obj.IsCal)
                oof = obj.CV.OutOfFoldPredictions(:, obj.CVColumn);
            end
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
            cv = "CV: none (no RMSECV row)";
            if ~isempty(obj.CV)
                cv = "CV: " + size(obj.CV.PooledTruth, 1) + " held-out predictions";
            end
            baseline = "Baseline: none";
            if isstruct(obj.State) && isfield(obj.State, 'Held') && ~isempty(obj.State.Held)
                baseline = "Baseline: held " + obj.State.Held.Label;
                if obj.isThisModel(obj.State.Held)
                    baseline = baseline + " (this model; reopen on another with Restore=)";
                end
            elseif ~isempty(obj.Baseline)
                baseline = "Baseline: " + stepNames(obj.Baseline);
            end
            target = "y: " + obj.ResponseLabel;
            if obj.Task == "classification"
                target = "Classes: " + strjoin(obj.Classes, ", ");
                if ~isempty(obj.CV)
                    cv = "CV: " + size(obj.CV.PooledTruth, 1) + " held-out predictions";
                else
                    cv = "CV: none (no CV row)";
                end
            end
            text = "Model (fitted, not refitted): " + stepNames(obj.Fitted) + newline + target + ...
                newline + cv + newline + baseline;
        end
    end
end

% ---- local functions -----------------------------------------------------

function text = stepNames(model)
    % "SNV → PLS (4 components)" for a pipeline, else the class without its
    % package. Two models of one kind often differ in the count only.
    steps = patworks.diagnostics.internal.modelSteps(model);
    names = cellfun(@(s) string(regexprep(class(s), '^.*\.', '')), steps);
    text = strjoin(names, " → ");
    if isprop(steps{end}, 'NumComponents')
        count = steps{end}.NumComponents;
        if isnumeric(count) && isscalar(count) && isfinite(count)
            text = text + " (" + count + " component" + repmat('s', 1, count ~= 1) + ")";
        end
    end
end

function [statistics, reports] = addClassReport(statistics, reports, name, report)
    % One row of the classifier's statistics and its report, as the code adds them.
    statistics(end+1, :) = {name, report.NumSamples, report.Accuracy, report.BalancedAccuracy, ...
        report.MacroF1, report.NumNotAssigned};
    reports(end+1, :) = {name, {report}};
end

function name = freeName(name, fallback, taken)
    % NAME, or FALLBACK (FALLBACK1, ...) when the script already reads NAME.
    if ~ismember(name, taken)
        return
    end
    name = fallback;
    while ismember(name, taken)
        name = name + "1";
    end
end

function tf = hasReplicates(ids)
    % Some SampleID given to several rows (replicate scans of one specimen).
    tf = numel(unique(ids)) < numel(ids);
end

function ax = confusionAxes(ax, tag)
    T = patworks.app.internal.AppTheme;
    T.styleAxes(ax, "scatter");
    set(ax, 'Tag', char(tag), 'YDir', 'reverse', 'XGrid', 'off', 'YGrid', 'off', 'Box', 'on', ...
        'NextPlot', 'add');
    ax.TitleHorizontalAlignment = 'left';
    set(ax.Title, 'String', '', 'FontSize', T.points(T.FontSize), 'FontWeight', 'bold', 'Color', T.Text);
    set(ax.Subtitle, 'String', ' ', 'FontSize', T.points(T.HeaderFontSize - 1), 'Color', T.MutedText);
    patworks.app.internal.nativeNavigation(ax);   % MATLAB's toolbar and default zoom and pan
end

function drawConfusion(ax, header, report, heading, subtitle)
    % Cells coloured by row share (viridis), with the count and the share,
    % as the Classification window draws them; the heading in the tile's
    % TileHeader.
    T = patworks.app.internal.AppTheme;
    delete(findobj(ax, 'Tag', 'ConfusionCells'));
    delete(findobj(ax, 'Tag', 'ConfusionText'));
    counts = report.Counts;
    support = sum(counts, 2);
    if report.Mode == "membership" && numel(report.PerClass.Support) == size(counts, 1)
        support = report.PerClass.Support;   % a row may count in several columns
    end
    columns = string(report.ColumnClasses);
    keep = true(1, numel(columns));
    if ~any(counts(:, end)) && report.Mode ~= "membership"
        keep(end) = false;   % no "Not assigned" column for a model that always assigns
    end
    counts = counts(:, keep);
    columns = columns(keep);
    share = counts ./ max(support(:), 1);
    map = patworks.plotting.internal.colorMap('viridis');
    index = 1 + round(min(max(share, 0), 1) * (size(map, 1) - 1));
    rgb = reshape(map(index, :), [size(share), 3]);
    image(ax, 'XData', [1 size(counts, 2)], 'YData', [1 size(counts, 1)], 'CData', rgb, ...
        'Tag', 'ConfusionCells', 'HitTest', 'off', 'PickableParts', 'none');
    for i = 1:size(counts, 1)
        for j = 1:size(counts, 2)
            color = [1 1 1];
            if share(i, j) > 0.6
                color = T.Text;
            end
            text(ax, j, i, sprintf('%d\n%s', counts(i, j), shareText(share(i, j))), ...
                'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                'FontName', T.FontName, 'FontSize', T.points(T.HeaderFontSize), 'Color', color, ...
                'HitTest', 'off', 'PickableParts', 'none', 'Tag', 'ConfusionText');
        end
    end
    set(ax, 'XLim', [0.5, size(counts, 2) + 0.5], 'YLim', [0.5, size(counts, 1) + 0.5], ...
        'XTick', 1:size(counts, 2), 'YTick', 1:size(counts, 1), ...
        'XTickLabel', cellstr(replace(columns, "Not assigned", "None")), ...
        'YTickLabel', cellstr(string(report.RowClasses)), 'TickLabelInterpreter', 'none', ...
        'XTickLabelRotation', 0);
    ax.XLabel.String = "Assigned class";
    if report.Mode == "membership"
        ax.XLabel.String = "Accepted by class model (a row may count in several)";
    end
    ax.YLabel.String = "True class";
    header.setTitle(heading);
    header.setInfo(subtitle);
end

function text = shareText(share)
    % "97 %"; a share that is not exactly 0 or 1 never reads 0 % or 100 %.
    percent = 100 * share;
    whole = round(percent);   % halves away from zero; '%.0f' leaves a tie to the C library
    if percent > 0 && whole == 0
        text = "<1 %";
    elseif percent < 100 && whole == 100
        text = ">99 %";
    else
        text = string(sprintf('%d %%', whole));
    end
end

function text = mccTooltip()
    text = "MCC: Matthews correlation coefficient: 1 perfect, 0 chance; – = undefined " + ...
        "(a class never assigned or never present, or all assignments or all samples " + ...
        "in one class). Per class: the class against all others. " + ...
        "SIMCA's overall MCC is – (a row may be accepted by several class models or none).";
end

function text = mcnemarTooltip()
    text = "McNemar's test (McNemar 1947), patworks.metrics.pairedClassifierComparison: " + ...
        "b = units only the baseline classifies correctly, c = units only this model does. " + ...
        "Exact p: two-sided binomial test of the b + c discordant units; mid-p: its less " + ...
        "conservative variant (Fagerland, Lydersen and Laake 2013); the continuity-corrected " + ...
        "chi-square is in result(app).Comparison for reference. The unit is the specimen when " + ...
        "replicate scans share a SampleID (majority vote per specimen). A row with no class " + ...
        "counts as wrong.";
end

function lines = mcnemarLines(c, where)
    % The test of the cohort rows (and of the CVs) as lines of text.
    lines = pairedLines(c.Paired, c.Message, "McNemar's test on the " + where);
    if ~isempty(c.CVPaired) || strlength(c.CVMessage) > 0
        lines = [lines, pairedLines(c.CVPaired, c.CVMessage, "McNemar's test of the cross-validations")];
    end
end

function lines = pairedLines(paired, message, heading)
    if isempty(paired)
        lines = heading + " was not run: " + message;
        return
    end
    t = paired.Summary;
    unit = "";
    if paired.Unit == "specimen"
        unit = " (unit: specimen)";
    end
    lines = [heading + unit + ": b = " + t.OnlyACorrect + " (only the baseline right), c = " + ...
        t.OnlyBCorrect + " (only this model right); exact p = " + pText(t.PValueExact) + ...
        ", mid-p" + char(160) + "=" + char(160) + pText(t.PValueMidP), ...   % the value on the line of its name
        "Accuracy " + deltaText(t.Accuracy_A, t.Accuracy_B, t.DeltaAccuracy) + ...
        " · balanced accuracy " + deltaText(t.BalancedAccuracy_A, t.BalancedAccuracy_B, t.DeltaBalancedAccuracy) + ...
        " · MCC " + deltaText(t.MCC_A, t.MCC_B, t.DeltaMCC)];
end

function text = deltaText(a, b, delta)
    % "0.900 → 0.967 (+0.067)"; NaN as "–".
    text = replace(replace(sprintf("%.3f → %.3f (%+.3f)", a, b, delta), "+NaN", "–"), "NaN", "–");
end

function text = pText(p)
    if p < 0.001
        text = "< 0.001";
    else
        text = sprintf("%.3f", p);
    end
end

function cells = reportCells(report)
    perClass = report.PerClass;
    ratio = @(v) cellstr(replace(compose("%.3f", v), "NaN", "–"));
    cells = [cellstr(string(perClass.Class)), num2cell(perClass.Support), ratio(perClass.Sensitivity), ...
        ratio(perClass.Specificity), ratio(perClass.Precision), ratio(perClass.F1), ratio(perClass.MCC), ...
        num2cell(perClass.NotAssigned)];
    if report.Mode == "membership"
        cells = [cells, num2cell(perClass.Multiple)];
    end
end

function names = reportColumns(report)
    names = {'Class', 'N', 'Sensitivity', 'Specificity', 'Precision', 'F1', 'MCC', 'No class'};
    if report.Mode == "membership"
        names{end+1} = 'Several';
    end
end

function values = asMatrix(values)
    % Scores as a numeric matrix (transform of a SpectralData gives one).
    if isa(values, 'patworks.SpectralData')
        values = values.X;
    end
    values = double(values);
end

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

function text = messageLiteral(value)
    % A string literal of a message that may span lines.
    text = strjoin(reshape(textLiteral(splitlines(string(value))), 1, []), " + newline + ");
end

function text = oneLine(value)
    % Text on one comment line.
    text = strjoin(reshape(splitlines(strtrim(string(value))), 1, []), " ");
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

function text = upperFirst(text)
    text = string(text);
    if strlength(text) > 0
        text = upper(extractBefore(text, 2)) + extractAfter(text, 1);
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
