classdef Diagnostics < patworks.app.internal.AppWindow
    %Diagnostics - Look inside one fitted model: residuals, influence, its parameters, explanations
    %   APP = patworks.app.Diagnostics(FITTED, D) opens a window on a fitted
    %   model (a Pipeline or an estimator, e.g. result(...).Fitted of
    %   patworks.app.Model or patworks.app.Classification) and the
    %   patworks.SpectralData D it was fitted on (its calibration rows; rows
    %   with another Role are projected). It shows everything the model can
    %   show, in three tiers, and says why a view is not available for this
    %   model instead of hiding it:
    %
    %     1. Any model: predicted against reference and residuals (or, for a
    %        classifier, the score of one class), fitted and, with Splits=,
    %        cross-validated; permutation importance and Shapley values of
    %        contiguous axis intervals, partial dependence and accumulated
    %        local effects of one picked interval (patworks.explain), on
    %        Compute only.
    %     2. Latent-variable models: for PLS, PCR, PLS-DA, RobustPLS and
    %        KernelPLS the sample triage of
    %        patworks.diagnostics.sampleDiagnostics with the views each model
    %        defines (patworks.diagnostics.sampleDiagnosticsSupport: Williams
    %        plot, T² vs Q, Cook's distance), the Q and T² contributions of a
    %        sample (PLS, PLS-DA, and per class model for SIMCA), its Q and
    %        T² against the number of components (PLS, PCR, RobustPLS) and
    %        the inner relations (PLS); for every latent model the scores
    %        and loadings of the fitted object.
    %     3. Parameters of the fitted object: coefficients over the axis,
    %        kernel models' dual coefficients and support vectors, k-NN
    %        neighbours, tree importance and boosting loss, Gaussian-process
    %        length scales, SIMCA class distances and limits, and the fitted
    %        hyperparameters (the sidebar lists them).
    %
    %   Experimental: names and layout may change until the apps are
    %   released (docs/APPS.md).
    %
    %   Nothing is computed that you did not ask for beyond the table: the
    %   cross-validation, the importance, the Shapley values and the effects
    %   run only on Run cross-validation (R), Compute importance (I),
    %   Compute Shapley (S) and Compute effects (E); Esc stops Shapley
    %   between samples, importance between groups and a refit Cook's
    %   distance between deleted rows (each result is the same as one call
    %   of the function the code writes). Nothing is flagged for you:
    %   the limits are aids. flag(APP, ROWS, REASON) records samples with a
    %   reason, and result(APP).Curation is a patworks.Curation that would
    %   exclude them; it is a proposal, never applied here (the Data window
    %   decides). Everything learned from data (the model, the limits, the
    %   Shapley background) comes from the calibration rows only.
    %
    %   APP = patworks.app.Diagnostics() opens the bundled beer data with a
    %   PLS model of 4 components fitted on its calibration rows.
    %
    %   APP = patworks.app.Diagnostics(FITTED, X, Y, Name=Value) takes spectra
    %   X (samples in rows, every row a calibration row) and their reference
    %   values (numbers) or class labels Y.
    %
    %   R = patworks.app.Diagnostics.pick(FITTED, D, ...) opens the window and
    %   waits: R is result(APP) when you press "Use", [] when you close it.
    %
    %   Options:
    %       Response     - SpectralData only: the response of a regression
    %                      model, by number or name (default 1)
    %       Confidence   - confidence of the T² and Q limits (0.95)
    %       Curation     - patworks.Curation of D (from patworks.app.Data):
    %                      applied first; the proposal adds to it
    %       Estimator    - catalogue name of the model ("PLS", "SIMCA", ...;
    %                      default: found from the fitted class). It sets
    %                      the views the catalogue lists for the model and
    %                      the model the cross-validation refits
    %       Recipe       - the unfitted preprocessing Pipeline of FITTED
    %                      (needed to cross-validate a Pipeline with steps)
    %       Splits       - makeSplits struct over the calibration rows
    %                      (default: the shared default design)
    %       Model        - the unfitted model to cross-validate (default:
    %                      Recipe + the catalogue estimator with the fitted
    %                      settings)
    %       Axis         - with a matrix X only: one coordinate per variable
    %       VariableName, FittedName, YName - names in the generated code
    %                      (default: the names of the variables you passed,
    %                      else data, fitted and y)
    %       Restore      - result(APP).Restore of an earlier window: reopen
    %                      as it was (its computations reused when the
    %                      inputs are the same)
    %       Title, Position, Visible - as for every app window
    %
    %   Methods:
    %       selectSample(APP, ROW)       - name and ring a row everywhere
    %                                      (0 = none; a click, ↑ ↓)
    %       showMap(APP, KIND)           - sample map: "williams", "t2q",
    %                                      "cooks", "scores", "simca",
    %                                      "alphas", "weights", "neighbors"
    %       showPredictions(APP, KIND)   - "predicted" or "residuals"
    %                                      (classifiers: "score")
    %       residualsAgainst(APP, WHAT)  - "reference", "row" or a numeric
    %                                      Samples column
    %       useCrossValidated(APP, TF)   - CV predictions in the plot
    %       showDrill(APP, KIND)         - lower plot: "qcontrib",
    %                                      "t2contrib", "lvpath", "inner",
    %                                      "spectrum", "loadings",
    %                                      "coefficients", "lengthscales",
    %                                      "treeimportance", "loss",
    %                                      "importance", "shapley", "pdp",
    %                                      "ale"
    %       setComponent(APP, K)         - the component of the inner
    %                                      relation, loadings and scores
    %       setClass(APP, LABEL)         - the class whose score is shown
    %                                      and explained (classifiers; for
    %                                      PLS-DA also the class of the
    %                                      triage, for SIMCA of the
    %                                      contributions)
    %       setMethod(APP, M)            - Cook's distance "conditional"
    %                                      (default) or "refit" (slow; Esc
    %                                      stops it, pressing again resumes)
    %       setExplain(APP, NAME, VALUE) - a setting of the explanations
    %                                      (see the Explain property)
    %       runCrossValidation(APP)      - cross-validate the model (R)
    %       computeImportance(APP)       - permutation importance (I)
    %       computeShapley(APP)          - Shapley values of the selected
    %                                      sample, or of the first 8 rows
    %                                      of the table when none is (S)
    %       computeEffects(APP)          - partial dependence and ALE of
    %                                      the interval Interval (E)
    %       cancelRun(APP)               - stop a run after this step (Esc)
    %       flag(APP, ROWS, REASON)      - flag rows (REASON default: the
    %                                      statistics of the row) (F)
    %       unflag(APP, ROWS)            - take flags back (U, Delete)
    %       resetView(APP), result(APP), generateCode(APP), commit, undo,
    %       redo, close
    %
    %   Properties:
    %       Task, ModelLabel, Table, Limits, Flags, Proposal, Selected,
    %       Available (why each view is or is not available), MapKind,
    %       PredictionKind, ResidualAxis, DrillKind, Component, ClassLabel,
    %       Method, Explain, IsRunning, Status, IsDirty, Timings
    %
    %   Notes:
    %       Shapley values (patworks.explain.permutationShapley) are grouped
    %       by contiguous intervals of the axis (Intervals, default 24; or
    %       the ranges of a RangeSelector in the recipe, GroupBy="ranges"),
    %       named in axis units ("1100–1150 nm"), against a background of at
    %       most 64 calibration rows drawn with Seed. Partial dependence and
    %       ALE (patworks.explain.partialDependence and
    %       accumulatedLocalEffects) vary one column, the middle column of
    %       group Interval, over the calibration rows only (GridPoints,
    %       Bins). Classifiers explain the score of one class (ClassLabel=;
    %       SIMCA: the negative reduced distance, k-NN: the vote share, see
    %       patworks.explain.PredictionGateway). Copy as code gives the
    %       script that reproduces result(APP) exactly. Guide: docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       app = patworks.app.Diagnostics(fitted, d, Visible="off");
    %       flag(app, 12, "Q above its limit; check the cuvette");
    %       r = result(app);   % Table, Limits, CV, Importance, Shapley, Flags, Curation
    %       disp(r.Flags)
    %       close(app)
    %
    %   See also patworks.diagnostics.sampleDiagnostics,
    %       patworks.explain.permutationShapley, patworks.app.Model,
    %       patworks.Curation

    properties (Dependent, SetAccess = private)
        Task          % "regression" or "classification"
        ModelLabel    % "PLS · 4 LV", "SVMDA", ...
        Table         % One row per sample (the Table of result)
        Limits        % Limits of sampleDiagnostics ([] for other models)
        Flags         % Row, SampleID, Occurrence, Cohort, Reason of the flagged rows
        Proposal      % patworks.Curation that would exclude the flagged rows
        Selected      % The selected row (0 = none)
        Method        % Cook's distance: "conditional" or "refit"
        Explain       % Settings of the explanations (struct)
        ClassLabel    % Class whose score is shown and explained ("" for regression)
    end

    properties (SetAccess = private)
        Available = struct()                 % View name -> "" (available) or why not
        MapKind (1,1) string = "williams"    % Sample map shown
        PredictionKind (1,1) string = "predicted"   % "predicted", "residuals" or "score"
        ResidualAxis (1,1) string = "reference"     % x of the residuals and scores
        UseCV (1,1) logical = false          % Cross-validated predictions shown
        DrillKind (1,1) string = "spectrum"  % Lower plot shown
        Component (1,1) double = 1           % Component of the inner relation and loadings
        IsRunning (1,1) logical = false      % A Shapley, importance or refit run is in progress
    end

    properties (SetAccess = private, Hidden)
        Views = struct('Map', [], 'Predictions', [])   % ScatterViews
        Axes = struct('Map', [], 'Predictions', [], 'Drill', [])
        Graphics = struct()
        Order = zeros(0, 1)                   % Table order: most atypical first
    end

    properties (Hidden)
        ProgressFcn = []                      % FCN(APP, K, COUNT) after each step of a run (tests)
    end

    properties (SetAccess = private, Hidden)
        % Seconds of the opening spent reading the inputs and the model,
        % computing the sample table, and building the controls (the first
        % draw is the "opened" row of Timings). Diagnostic only.
        OpenSeconds = struct('Inputs', NaN, 'Table', NaN, 'Controls', NaN)
    end

    properties (Access = private)
        Fitted                                % The fitted model
        Final                                 % Its last step
        EntryName (1,1) string = ""           % Catalogue name ("" if none)
        Entry = []                            % Catalogue descriptor, or []
        TaskName (1,1) string = "regression"
        Original                              % The data given (SpectralData)
        Data                                  % The data diagnosed (after the Curation)
        CurationIn = []                       % patworks.Curation given, or []
        InputKind (1,1) string = "data"       % "data", "matrix" or "bundled"
        HasAxis (1,1) logical = false         % matrix input with Axis=
        VariableName (1,1) string = ""
        FittedName (1,1) string = ""
        YName (1,1) string = ""
        ResponseIndex (1,1) double = 1
        OutputColumn (1,1) double = 1         % Column of predict that is the response
        ModelColumns = []                     % Columns of D.Y the model was fitted on (regression)
        NumOutputs (1,1) double = 1
        Confidence (1,1) double = 0.95
        Recipe = []
        SplitsIn = []
        Splits = []
        DefaultDesign = []
        Template = []                         % Unfitted model of the CV, or []
        TemplateText (1,1) string = ""        % Its code ("" when given as Model=)
        TemplateGiven (1,1) logical = false
        TemplateReason (1,1) string = ""      % Why there is no CV ("" when there is)
        IsCal (:,1) logical = false(0, 1)
        CohortKey (:,1) string = strings(0, 1)   % lower-case role of each row
        Cohort (:,1) string = strings(0, 1)      % "Calibration", "Test", ...
        Keys = patworks.app.internal.SampleSelection()
        Classes = strings(1, 0)               % Fitted classes (as text)
        ClassesRaw = []                       % Fitted classes, original type
        Truth = []                            % Class labels of the rows (string), classifiers
        Meta = struct()                       % struct("XAxis", D.Axis)
        Triage = []                           % containers.Map: method|response -> struct(Table, Limits)
        Support = []                          % sampleDiagnosticsSupport of the model
        Generic = []                          % Table of a model without sampleDiagnostics
        TriageReason (1,1) string = ""
        Cache = struct()                      % Lazily computed views (model input, contributions, ...)
        CVResult = []
        ExplainCache                          % containers.Map: key -> importance or Shapley struct
        RangeGroups = []                      % Ranges of a RangeSelector (n-by-2), or []
        StampCache (1,1) string = ""
        CancelRequested (1,1) logical = false
        View = struct()
        UI = struct()
        Form = []
        Drawn = struct('Map', "", 'Predictions', "", 'Drill', "", 'Table', "")
        Bundled (1,1) logical = false
    end

    properties (Constant, Hidden)
        MapKinds = ["williams", "t2q", "cooks", "scores", "simca", "alphas", "weights", "neighbors"]
        MapLabels = ["Leverage vs studentized residual", "T² vs Q", "Cook's distance", ...
            "Scores (fitted model)", "SIMCA class distances", "Dual coefficients", ...
            "Robust weights", "k-NN neighbours"]
        DrillKinds = ["qcontrib", "t2contrib", "lvpath", "inner", "spectrum", "loadings", ...
            "coefficients", "lengthscales", "treeimportance", "loss", "importance", "shapley", ...
            "pdp", "ale"]
        DrillLabels = ["Q contributions", "T² contributions", "Q and T² by components", ...
            "Inner relation", "Model-input spectrum", "Loadings", "Coefficients", ...
            "ARD length scales", "Tree importance", "Boosting loss", ...
            "Permutation importance", "Shapley values", "Partial dependence (PDP, ICE)", ...
            "Accumulated local effects (ALE)"]
    end

    methods
        function obj = Diagnostics(fitted, data, y, options)
            arguments
                fitted = []
                data = []
                y = []
                options.Response {mustBeScalarOrEmpty} = 1
                options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence, 0), ...
                    mustBeLessThan(options.Confidence, 1)} = 0.95
                options.Curation (1,1) {mustBeA(options.Curation, 'patworks.Curation')} = patworks.Curation()
                options.Estimator {mustBeTextScalar} = ""
                options.Recipe {mustBeScalarOrEmpty} = []
                options.Splits {mustBeA(options.Splits, ["struct", "double"])} = []
                options.Model {mustBeScalarOrEmpty} = []
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.VariableName {mustBeTextScalar} = ""
                options.FittedName {mustBeTextScalar} = ""
                options.YName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Diagnostics"
                options.Restore {patworks.app.internal.AppWindow.mustBeRestore} = []
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            obj.FittedName = string(options.FittedName);
            obj.VariableName = string(options.VariableName);
            obj.YName = string(options.YName);
            names = ["FittedName", "VariableName", "YName"];
            for k = 1:min(nargin, 3)
                if strlength(obj.(names(k))) == 0
                    try
                        obj.(names(k)) = string(inputname(k));
                    catch
                        % An expression: the default name is used.
                    end
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.Confidence = options.Confidence;
            obj.Triage = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.ExplainCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.readInputs(fitted, data, y, options);
            obj.readModel(options.Estimator);
            obj.readCV(options.Recipe, options.Splits, options.Model);
            obj.OpenSeconds.Inputs = toc(started);
            candidate = obj.startState();
            if ~obj.useRestore(options.Restore)
                obj.apply(candidate);
                obj.State = candidate;
            end
            obj.chooseDefaultViews();
            obj.OpenSeconds.Table = toc(started) - obj.OpenSeconds.Inputs;

            obj.buildWindow(string(options.Title), PrimaryText="Use", HelpTopic="APPS", ...
                Position=options.Position);
            try
                obj.buildControls();
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.OpenSeconds.Controls = toc(started) - obj.OpenSeconds.Inputs - obj.OpenSeconds.Table;
            obj.showWindow(visible, started);
            if obj.RefitDropped
                obj.setStatus("Reopened with Cook's distance ""conditional"": the refit is not computed " + ...
                    "on opening; choose Refit (slow, Esc stops) to compute it.");
            end
        end

        % ---- properties ----------------------------------------------------

        function value = get.Task(obj)
            value = obj.TaskName;
        end

        function value = get.ModelLabel(obj)
            value = obj.modelLabel();
        end

        function value = get.Table(obj)
            value = obj.View.Table;
        end

        function value = get.Limits(obj)
            value = obj.View.Limits;
        end

        function value = get.Flags(obj)
            value = obj.flagTable(obj.State);
        end

        function value = get.Proposal(obj)
            value = obj.proposalFor(obj.State);
        end

        function value = get.Selected(obj)
            value = obj.State.Selected;
        end

        function value = get.Method(obj)
            value = obj.State.Method;
        end

        function value = get.Explain(obj)
            value = obj.State.Explain;
        end

        function value = get.ClassLabel(obj)
            value = "";
            if obj.TaskName == "classification"
                value = obj.Classes(obj.State.ClassIndex);
            end
        end

        % ---- selection and view -------------------------------------------

        function selectSample(obj, row)
            %selectSample - Select one row of the data in every view (0 = none)
            %   selectSample(APP, ROW) rings the row in the maps, shows it in
            %   the lower plot and names it with its statistics in the
            %   sidebar, where the reason box is filled with them. Not a
            %   change: undo skips it.
            arguments
                obj (1,1) patworks.app.Diagnostics
                row (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            obj.requireWindow();
            if row > numel(obj.IsCal)
                error('patworks:app:SampleIndex', 'Samples are rows 1 to %d.', numel(obj.IsCal));
            end
            candidate = obj.State;
            candidate.Selected = row;
            action = "Selection cleared";
            if row > 0
                action = obj.rowLabel(row);
            end
            obj.transact(action, candidate, Record=false);
        end

        function showMap(obj, kind)
            %showMap - Choose the sample map (upper left)
            %   A map the model does not have stays empty and says why
            %   (the Available property).
            arguments
                obj (1,1) patworks.app.Diagnostics
                kind {mustBeTextScalar}
            end
            obj.requireWindow();
            kind = obj.member(kind, obj.MapKinds, "map");
            obj.MapKind = kind;
            obj.refreshView("Map: " + obj.MapLabels(obj.MapKinds == kind), 0, obj.SelectBudgetMs);
        end

        function showPredictions(obj, kind)
            %showPredictions - "predicted" (against reference) or "residuals"; "score" for a classifier
            arguments
                obj (1,1) patworks.app.Diagnostics
                kind {mustBeTextScalar}
            end
            obj.requireWindow();
            allowed = ["predicted", "residuals"];
            if obj.TaskName == "classification"
                allowed = "score";
            end
            obj.PredictionKind = obj.member(kind, allowed, "prediction view");
            obj.refreshView("Predictions: " + obj.PredictionKind, 0, obj.SelectBudgetMs);
        end

        function residualsAgainst(obj, what)
            %residualsAgainst - x of the residual and score plot: "reference", "row" or a Samples column
            arguments
                obj (1,1) patworks.app.Diagnostics
                what {mustBeTextScalar}
            end
            obj.requireWindow();
            obj.ResidualAxis = obj.member(what, obj.residualAxes(), "residual axis");
            obj.refreshView("Against " + obj.ResidualAxis, 0, obj.SelectBudgetMs);
        end

        function useCrossValidated(obj, tf)
            %useCrossValidated - Show the cross-validated predictions of the calibration rows
            %   Regression only: a classifier's cross-validation holds
            %   out-of-fold labels, not class scores, so its score plot
            %   always shows the fitted model (result(APP).CV has the
            %   cross-validated accuracy).
            arguments
                obj (1,1) patworks.app.Diagnostics
                tf (1,1) logical
            end
            obj.requireWindow();
            if tf && obj.TaskName == "classification"
                error('patworks:app:NotAvailable', '%s', obj.cvToggleReason());
            end
            if tf && isempty(obj.CVResult)
                error('patworks:app:NoCV', 'Run cross-validation first (R).');
            end
            obj.UseCV = tf;
            action = "Calibration predictions: fitted";
            if tf
                action = "Calibration predictions: cross-validated";
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function showDrill(obj, kind)
            %showDrill - Choose the lower plot (see the class help for the kinds)
            arguments
                obj (1,1) patworks.app.Diagnostics
                kind {mustBeTextScalar}
            end
            obj.requireWindow();
            kind = obj.member(kind, obj.DrillKinds, "lower plot");
            obj.DrillKind = kind;
            obj.refreshView("Lower plot: " + obj.DrillLabels(obj.DrillKinds == kind), 0, obj.SelectBudgetMs);
        end

        function setComponent(obj, k)
            %setComponent - Component of the inner relation, the loadings and the scores (x)
            arguments
                obj (1,1) patworks.app.Diagnostics
                k (1,1) double {mustBeInteger, mustBePositive}
            end
            obj.requireWindow();
            count = obj.numComponents();
            if k > max(1, count)
                error('patworks:app:Component', 'The model has %d component(s).', count);
            end
            obj.Component = k;
            obj.refreshView("Component " + k, 0, obj.SelectBudgetMs);
        end

        function setClass(obj, label)
            %setClass - The class whose score is shown and explained (classifiers)
            arguments
                obj (1,1) patworks.app.Diagnostics
                label {mustBeTextScalar}
            end
            obj.requireWindow();
            if obj.TaskName ~= "classification"
                error('patworks:app:NotClassifier', 'setClass is for classifiers.');
            end
            index = find(obj.Classes == string(label), 1);
            if isempty(index)
                error('patworks:app:UnknownClass', 'Unknown class "%s" (the model has %s).', ...
                    string(label), strjoin(obj.Classes, ", "));
            end
            candidate = obj.State;
            candidate.ClassIndex = index;
            % Shapley values and effects of another class come back only if
            % they were computed for this one.
            candidate = obj.keepComputed(candidate);
            obj.transact("Class → " + obj.Classes(index), candidate);
        end

        function setMethod(obj, method)
            %setMethod - Cook's distance: "conditional" (fast, default) or "refit" (slow)
            arguments
                obj (1,1) patworks.app.Diagnostics
                method {mustBeTextScalar, mustBeMember(method, ["conditional", "refit"])}
            end
            obj.requireWindow();
            if obj.Available.cooks ~= ""
                error('patworks:app:NotAvailable', '%s', obj.Available.cooks);
            end
            if obj.IsRunning
                return
            end
            candidate = obj.State;
            candidate.Method = string(method);
            action = "Cook's distance: " + method;
            if candidate.Method == "refit" && ~isKey(obj.Triage, obj.triageKey(candidate))
                % One deleted refit per calibration row, row by row: Esc
                % stops between rows and a second press resumes.
                [done, seconds] = obj.computeRefit(candidate);
                if ~done
                    return
                end
                action = sprintf('Cook''s distance: refit (%.1f s)', seconds);
            end
            obj.transact(string(action), candidate);
        end

        function setExplain(obj, name, value)
            %setExplain - One setting of the explanations
            %   Settings (the Explain property): GroupBy ("intervals" or
            %   "ranges"), Intervals (2-32), Background (calibration rows,
            %   2-64), Permutations (Shapley), Repeats (importance), Seed,
            %   MaxEvaluations (every explanation; 200000), Interval (the
            %   group whose middle column partial dependence and ALE vary),
            %   GridPoints (PDP, 2-128) and Bins (ALE, 1-128). Results
            %   computed with other settings are kept for when you go back
            %   to them, and stay shown when a change does not concern them.
            arguments
                obj (1,1) patworks.app.Diagnostics
                name {mustBeTextScalar}
                value
            end
            obj.requireWindow();
            name = string(name);
            specs = obj.explainSpecs();
            spec = specs([specs.Name] == name);
            if isempty(spec)
                error('patworks:app:UnknownOption', 'The explanations have no setting %s.', name);
            end
            if spec.Kind == "choice"
                if ~ismember(string(value), spec.Choices)
                    error('patworks:app:OptionValue', '%s must be one of: %s.', name, strjoin(spec.Choices, ", "));
                end
                value = string(value);
            else
                if ~(isnumeric(value) && isscalar(value) && isreal(value) && value == fix(value) && ...
                        value >= spec.Limits(1) && value <= spec.Limits(2))
                    error('patworks:app:OptionValue', '%s must be a whole number from %g to %g.', ...
                        name, spec.Limits(1), spec.Limits(2));
                end
                value = double(value);
            end
            candidate = obj.State;
            candidate.Explain.(name) = value;
            if ismember(name, ["GroupBy", "Intervals"])
                % The picked interval stays a group of the new grouping.
                candidate.Explain.Interval = min(candidate.Explain.Interval, ...
                    obj.groupCount(candidate.Explain));
            end
            candidate = obj.keepComputed(candidate);
            obj.transact("Explain " + name + " → " + string(value), candidate);
        end

        % ---- computations (explicit) --------------------------------------

        function runCrossValidation(obj)
            %runCrossValidation - Cross-validate the model on the splits (R)
            %   Calls patworks.modelSelection.crossValidate of the unfitted
            %   model (Model=, or Recipe + the catalogue estimator with the
            %   fitted settings) on the calibration rows, refitting it in
            %   every training fold. Its predictions can then be shown
            %   (useCrossValidated) and result(APP).CV holds it.
            arguments
                obj (1,1) patworks.app.Diagnostics
            end
            obj.requireWindow();
            if obj.TemplateReason ~= ""
                error('patworks:app:NoCV', '%s', obj.TemplateReason);
            end
            if obj.IsRunning
                return   % R or CV during a refit or importance run: ignored
            end
            stopwatch = tic;
            if isempty(obj.CVResult)
                obj.setStatus("Cross-validating …");
                drawnow limitrate;
                obj.CVResult = obj.crossValidated();
            end
            compute = toc(stopwatch);
            candidate = obj.State;
            candidate.CV = true;
            previous = obj.UseCV;
            obj.UseCV = obj.TaskName == "regression";   % a classifier's plot shows class scores
            try
                obj.transact(sprintf('Cross-validated (%d splits, %.1f s)', numel(obj.Splits), compute), candidate);
            catch problem
                obj.UseCV = previous;   % the view follows the state, which did not change
                rethrow(problem);
            end
        end

        function computeImportance(obj)
            %computeImportance - Permutation importance of the axis intervals (I)
            %   patworks.explain.permutationImportance on the rows that are
            %   not calibration rows (with a reference), or on the
            %   calibration rows when there are none (then optimistic), with
            %   the interval groups, repeats and seed of the settings. A
            %   classifier is scored by accuracy on its labels.
            arguments
                obj (1,1) patworks.app.Diagnostics
            end
            obj.requireWindow();
            reason = obj.Available.importance;
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s', reason);
            end
            if obj.IsRunning
                return
            end
            stopwatch = tic;
            key = obj.importanceKey(obj.State);
            if ~isKey(obj.ExplainCache, key)
                % One call per group (Esc stops between groups); together
                % they are the single call of the code.
                value = obj.importanceFor(obj.State);
                if isempty(value)
                    return
                end
                obj.ExplainCache(key) = value;
            end
            compute = toc(stopwatch);
            candidate = obj.State;
            candidate.Importance = true;
            obj.DrillKind = "importance";
            obj.transact(sprintf('Permutation importance (%.1f s)', compute), candidate);
        end

        function computeShapley(obj)
            %computeShapley - Shapley values of the selected sample (S)
            %   patworks.explain.permutationShapley of the selected row (or,
            %   with none selected, of the first 8 rows of the table that
            %   are not explained yet), one row at a time, so Esc (cancelRun)
            %   stops after the current one and keeps what was computed. At
            %   most 32 rows are explained.
            arguments
                obj (1,1) patworks.app.Diagnostics
            end
            obj.requireWindow();
            reason = obj.Available.shapley;
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s', reason);
            end
            if obj.IsRunning
                return
            end
            state = obj.State;
            if state.Selected > 0
                rows = state.Selected;
            else
                rows = obj.Order(:);
                rows = rows(~ismember(rows, state.ShapleyRows));
                rows = rows(1:min(8, end));
            end
            rows = reshape(rows(~ismember(rows, state.ShapleyRows)), [], 1);
            room = 32 - numel(state.ShapleyRows);
            if room <= 0
                error('patworks:app:ShapleyLimit', 'At most 32 rows are explained; undo to explain others.');
            end
            rows = rows(1:min(room, end));
            if isempty(rows)
                obj.DrillKind = "shapley";
                obj.refreshView("Already explained", 0, obj.SelectBudgetMs);
                return
            end
            obj.IsRunning = true;
            obj.CancelRequested = false;
            running = onCleanup(@() obj.endRun());
            stopwatch = tic;
            done = zeros(0, 1);
            for k = 1:numel(rows)
                if obj.CancelRequested || obj.IsClosed
                    break
                end
                obj.setStatus(sprintf('Shapley values of %s (%d of %d) …', obj.rowLabel(rows(k)), k, numel(rows)));
                drawnow limitrate;
                key = obj.shapleyKey(state, rows(k));
                if ~isKey(obj.ExplainCache, key)
                    obj.ExplainCache(key) = obj.shapleyFor(state, rows(k));
                end
                done(end+1, 1) = rows(k); %#ok<AGROW>
                if ~isempty(obj.ProgressFcn)
                    obj.ProgressFcn(obj, k, numel(rows));
                end
            end
            compute = toc(stopwatch);
            obj.IsRunning = false;
            clear running
            if obj.IsClosed || isempty(done)
                return
            end
            candidate = obj.State;
            candidate.ShapleyRows = [candidate.ShapleyRows; done];
            obj.DrillKind = "shapley";
            action = sprintf('Shapley values of %d sample(s) (%.1f s)', numel(done), compute);
            if numel(done) < numel(rows)
                action = sprintf('Stopped: Shapley values of %d of %d samples (%.1f s)', ...
                    numel(done), numel(rows), compute);
            end
            obj.transact(string(action), candidate);
        end

        function computeEffects(obj)
            %computeEffects - Partial dependence and accumulated local effects of one interval (E)
            %   patworks.explain.partialDependence (with the ICE curves) and
            %   patworks.explain.accumulatedLocalEffects of one column, the
            %   middle column of group Interval of the settings, over the
            %   calibration rows only, with GridPoints, Bins and
            %   MaxEvaluations. A classifier explains the score of the
            %   selected class. result(APP) holds them as PartialDependence
            %   and ALE.
            arguments
                obj (1,1) patworks.app.Diagnostics
            end
            obj.requireWindow();
            reason = obj.Available.pdp;
            if reason ~= ""
                error('patworks:app:NotAvailable', '%s', reason);
            end
            if obj.IsRunning
                return
            end
            stopwatch = tic;
            key = obj.effectsKey(obj.State);
            if ~isKey(obj.ExplainCache, key)
                obj.setStatus("Computing partial dependence and ALE …");
                drawnow limitrate;
                obj.ExplainCache(key) = obj.effectsFor(obj.State);
            end
            compute = toc(stopwatch);
            candidate = obj.State;
            candidate.Effects = true;
            if ~ismember(obj.DrillKind, ["pdp", "ale"])
                obj.DrillKind = "pdp";
            end
            obj.transact(sprintf('Partial dependence and ALE of %s (%.1f s)', ...
                obj.effectsName(candidate.Explain), compute), candidate);
        end

        function cancelRun(obj)
            %cancelRun - Stop a run after its current step (Esc)
            %   Shapley values stop after the current sample, permutation
            %   importance after the current group, a refit Cook's distance
            %   after the current deleted row. What was computed is kept:
            %   Shapley values are shown, the other two resume from there.
            arguments
                obj (1,1) patworks.app.Diagnostics
            end
            if obj.IsRunning
                obj.CancelRequested = true;
                obj.setStatus("Stopping after the current step …");
            end
        end

        % ---- flags ---------------------------------------------------------

        function flag(obj, rows, reason)
            %flag - Flag rows with a reason (a proposal to exclude them)
            %   flag(APP, ROWS) flags ROWS with their statistics as the
            %   reason ("Q/Qlim 2.31; T2/T2lim 0.84; Cook's 0.41"); flag(APP,
            %   ROWS, REASON) with your reason. A row that is not a
            %   calibration row gets "seen in test" (its cohort) added.
            %   Flagging excludes nothing: result(APP).Curation is the
            %   proposal for the Data window.
            arguments
                obj (1,1) patworks.app.Diagnostics
                rows {mustBeNumeric, mustBeInteger, mustBePositive}
                reason {mustBeText} = ""
            end
            obj.requireWindow();
            rows = reshape(double(rows), [], 1);
            if any(rows > numel(obj.IsCal))
                error('patworks:app:SampleIndex', 'Samples are rows 1 to %d.', numel(obj.IsCal));
            end
            if isempty(obj.View.Table)
                error('patworks:app:NotAvailable', 'This model has no sample table to flag from.');
            end
            reason = string(reason);
            if isscalar(reason)
                reason = repmat(reason, numel(rows), 1);
            elseif numel(reason) ~= numel(rows)
                error('patworks:app:Reason', 'Give one reason, or one per row.');
            end
            reason = reshape(reason, [], 1);
            candidate = obj.State;
            for k = 1:numel(rows)
                text = strtrim(reason(k));
                if text == ""
                    text = obj.statisticsText(rows(k));
                end
                if ~obj.IsCal(rows(k)) && ~contains(text, "seen in " + obj.CohortKey(rows(k)))
                    text = text + "; seen in " + obj.CohortKey(rows(k));
                end
                at = find(candidate.FlagRows == rows(k), 1);
                if isempty(at)
                    candidate.FlagRows(end+1, 1) = rows(k);
                    candidate.FlagReasons(end+1, 1) = text;
                else
                    candidate.FlagReasons(at) = text;
                end
            end
            [candidate.FlagRows, order] = sort(candidate.FlagRows);
            candidate.FlagReasons = candidate.FlagReasons(order);
            obj.transact("Flagged " + obj.Keys.describe(rows), candidate);
        end

        function unflag(obj, rows)
            %unflag - Take the flags of ROWS back
            arguments
                obj (1,1) patworks.app.Diagnostics
                rows {mustBeNumeric, mustBeInteger, mustBePositive}
            end
            obj.requireWindow();
            candidate = obj.State;
            keep = ~ismember(candidate.FlagRows, rows);
            if all(keep)
                return
            end
            candidate.FlagRows = candidate.FlagRows(keep);
            candidate.FlagReasons = candidate.FlagReasons(keep);
            obj.transact("Unflagged " + obj.Keys.describe(reshape(rows, [], 1)), candidate);
        end

        function resetView(obj)
            %resetView - Every point visible again after zooming
            arguments
                obj (1,1) patworks.app.Diagnostics
            end
            obj.requireWindow();
            if obj.hasWindow()
                obj.Views.Map.resetView();
                obj.Views.Predictions.resetView();
                set(obj.Axes.Drill, 'XLimMode', 'auto', 'YLimMode', 'auto');
            end
        end

        % ---- result -------------------------------------------------------

        function value = result(obj)
            %RESULT - The diagnostics, the explanations, the flags and the proposal
            %   R = RESULT(APP) returns a struct with
            %       Table       - one row per sample (sampleDiagnostics for
            %                     PLS; Row, SampleID, Occurrence, Cohort,
            %                     Training, Reference, Predicted and
            %                     Residual, or Correct for a classifier)
            %       Limits      - sampleDiagnostics limits ([] otherwise)
            %       CV          - crossValidate result ([] before a run)
            %       Importance  - permutationImportance result ([] before)
            %       ImportanceOn - the rows it is computed on: "20 held-out
            %                     rows", or "40 calibration rows (training
            %                     data: optimistic)" when there are none
            %       Shapley     - cell of permutationShapley results, one per
            %                     row of ShapleyRows ([] before)
            %       ShapleyRows - the rows explained ([] before)
            %       PartialDependence, ALE - partialDependence and
            %                     accumulatedLocalEffects results ([] before)
            %       Flags       - Row, SampleID, Occurrence, Cohort, Reason
            %       Curation    - the proposal: the Curation given (or an
            %                     empty one) with the flagged scans excluded;
            %                     not applied
            %       Restore     - how to reopen the window as it is
            %   Everything but Restore is identical (isequaln: NaN where a
            %   statistic is not defined) to what generateCode(APP) makes.
            arguments
                obj (1,1) patworks.app.Diagnostics
            end
            state = obj.State;
            value = struct('Table', obj.View.Table, 'Limits', obj.View.Limits, 'CV', [], ...
                'Importance', [], 'ImportanceOn', [], 'Shapley', [], 'ShapleyRows', [], ...
                'PartialDependence', [], 'ALE', [], 'Flags', obj.flagTable(state), ...
                'Curation', obj.proposalFor(state));
            if state.CV
                value.CV = obj.CVResult;
            end
            if state.Importance
                value.Importance = obj.ExplainCache(obj.importanceKey(state));
                value.ImportanceOn = obj.importanceOn();
            end
            if ~isempty(state.ShapleyRows)
                value.ShapleyRows = state.ShapleyRows;
                value.Shapley = arrayfun(@(row) obj.ExplainCache(obj.shapleyKey(state, row)), ...
                    state.ShapleyRows, 'UniformOutput', false);
            end
            if state.Effects
                effects = obj.ExplainCache(obj.effectsKey(state));
                value.PartialDependence = effects.PartialDependence;
                value.ALE = effects.ALE;
            end
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The diagnostics, explanations, flags and proposal as a script
            %   CODE = generateCode(APP) uses only public API. It reads the
            %   data you passed (see VariableName), the fitted model (see
            %   FittedName) and, when given, curation, recipe, splits and
            %   model, and defines diagnostics, limits, cv, importance,
            %   shapley, shapleyRows, pdp, ale, flags and proposal,
            %   identical to result(APP).
            arguments
                obj (1,1) patworks.app.Diagnostics
            end
            state = obj.State;
            [lines, D, fittedName] = obj.codeInputs();
            lines = [lines, obj.tableLines(state, D, fittedName)];
            if state.CV
                lines = [lines, "", obj.cvLines(D)];
            end
            if state.Importance || ~isempty(state.ShapleyRows) || state.Effects
                lines = [lines, "", obj.explainLines(state, D, fittedName)];
            end
            lines = [lines, "", obj.flagLines(state, D)];
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return what you hand back
            %   R = patworks.app.Diagnostics.pick(FITTED, D, ...) opens the
            %   window like patworks.app.Diagnostics(FITTED, D, ...) and
            %   waits. R is result(APP) when you press "Use" and [] when you
            %   close the window.
            %
            %   See also result, commit
            names = strings(1, 2);
            for k = 1:2
                try
                    names(k) = string(inputname(k));
                catch
                    % An expression, or fewer inputs.
                end
            end
            args = varargin;
            isText = @(a) isStringScalar(a) || (ischar(a) && isrow(a));
            named = @(key) any(cellfun(@(a) isText(a) && strcmpi(a, key), args));
            if numel(args) >= 1 && strlength(names(1)) > 0 && ~named("FittedName")
                args = [args, {'FittedName', names(1)}];
            end
            if numel(args) >= 2 && ~isText(varargin{2}) && strlength(names(2)) > 0 && ~named("VariableName")
                args = [args, {'VariableName', names(2)}];
            end
            app = patworks.app.Diagnostics(args{:});
            value = app.waitForResult();
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % The sample table of the candidate (sampleDiagnostics per Cook's method).
            if obj.IsRunning
                error('patworks:app:Running', 'Wait for the run to finish, or press Esc.');
            end
            if candidate.Selected > numel(obj.IsCal)
                error('patworks:app:SampleIndex', 'Samples are rows 1 to %d.', numel(obj.IsCal));
            end
            if any(candidate.FlagRows > numel(obj.IsCal))
                error('patworks:app:SampleIndex', 'A flagged row is not a row of the data.');
            end
            if candidate.CV && isempty(obj.CVResult)
                error('patworks:app:NoCV', 'The cross-validation is not computed.');
            end
            if candidate.Importance && ~isKey(obj.ExplainCache, obj.importanceKey(candidate))
                error('patworks:app:NotComputed', 'The importance of these settings is not computed.');
            end
            if candidate.Effects && ~isKey(obj.ExplainCache, obj.effectsKey(candidate))
                error('patworks:app:NotComputed', 'The effects of these settings are not computed.');
            end
            for row = reshape(candidate.ShapleyRows, 1, [])
                if ~isKey(obj.ExplainCache, obj.shapleyKey(candidate, row))
                    error('patworks:app:NotComputed', 'The Shapley values of row %d are not computed.', row);
                end
            end
            if obj.TaskName == "classification" && ...
                    ~(candidate.ClassIndex >= 1 && candidate.ClassIndex <= numel(obj.Classes))
                error('patworks:app:UnknownClass', 'No such class.');
            end
            view = struct('Table', [], 'Limits', []);
            if obj.TriageReason == ""
                triage = obj.triageTable(candidate);
                view.Table = triage.Table;
                view.Limits = triage.Limits;
            else
                view.Table = obj.genericTable();
            end
            % The order changes with the table only (a selection keeps it).
            if ~(isfield(obj.View, 'Table') && isequaln(obj.View.Table, view.Table) && ...
                    numel(obj.Order) == height(view.Table))
                obj.Order = obj.tableOrder(view.Table, view.Limits);
            end
            obj.View = view;
        end

        function fields = restoreFields(obj)
            % The view settings, and what was computed (reused on the same inputs).
            fields = struct('MapKind', obj.MapKind, 'PredictionKind', obj.PredictionKind, ...
                'ResidualAxis', obj.ResidualAxis, 'UseCV', obj.UseCV, 'DrillKind', obj.DrillKind, ...
                'Component', obj.Component, 'TriageKeys', {keys(obj.Triage)}, ...
                'TriageValues', {values(obj.Triage)}, 'CVResult', {obj.CVResult}, ...
                'ExplainKeys', {keys(obj.ExplainCache)}, 'ExplainValues', {values(obj.ExplainCache)});
        end

        function state = restoreState(obj, restore, sameInput)
            % The view settings; the computations only for the same inputs
            % (otherwise the decisions that need them are dropped: nothing
            % is computed on opening).
            fields = restore.Fields;
            textFields = ["MapKind", "PredictionKind", "ResidualAxis", "DrillKind"];
            for name = textFields
                if isfield(fields, name)
                    obj.(name) = string(fields.(name));
                end
            end
            if isfield(fields, 'Component') && isnumeric(fields.Component) && isscalar(fields.Component)
                obj.Component = fields.Component;
            end
            if sameInput
                refill(obj.Triage, fields, 'TriageKeys', 'TriageValues');
                % Keys of an older Restore ("refit", without the response)
                % are not this window's: dropped, so nothing reads them.
                old = keys(obj.Triage);
                old = old(~contains(old, '|'));
                if ~isempty(old)
                    remove(obj.Triage, old);
                end
                refill(obj.ExplainCache, fields, 'ExplainKeys', 'ExplainValues');
                if isfield(fields, 'CVResult')
                    obj.CVResult = fields.CVResult;
                end
                if isfield(fields, 'UseCV')
                    obj.UseCV = logical(fields.UseCV) && ~isempty(obj.CVResult) && obj.TaskName == "regression";
                end
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            if isstruct(state) && ~isfield(state, 'Effects')
                state.Effects = false;   % a Restore from before the effects
            end
            if isstruct(state) && isfield(state, 'Explain')
                defaults = obj.startState().Explain;
                for name = string(fieldnames(defaults)).'
                    if ~isfield(state.Explain, name)
                        state.Explain.(name) = defaults.(name);
                    end
                end
            end
            % A refit Cook's distance is computed on Refit only (Esc stops
            % it), never on opening: without its table the method goes
            % back to "conditional" and the status bar says so.
            if isstruct(state) && isfield(state, 'Method') && state.Method == "refit" && ...
                    obj.TriageReason == "" && ~isKey(obj.Triage, obj.triageKey(state))
                state.Method = "conditional";
                obj.RefitDropped = true;
            end
            if ~sameInput && isstruct(state)
                state.CV = false;
                state.Importance = false;
                state.ShapleyRows = zeros(0, 1);
                state.Effects = false;
            end
            obj.restoredViews = true;
        end

        function stamp = inputStamp(obj)
            % Model, data, curation and the CV inputs: what every computation depends on.
            if obj.StampCache == ""
                obj.StampCache = patworks.app.internal.AppWindow.fingerprint(obj.Fitted, ...
                    obj.Original, obj.CurationIn, obj.Recipe, obj.SplitsIn, obj.Template, ...
                    obj.ResponseIndex, obj.Confidence, obj.EntryName);
            end
            stamp = obj.StampCache;
        end

        function tf = sameResult(~, a, b)
            % The selection is a view, not a result.
            a.Selected = 0;
            b.Selected = 0;
            tf = isequal(a, b);
        end

        function draw(obj)
            obj.updateAvailability();
            obj.syncControls();
            obj.phase("controls");
            obj.drawMap();
            obj.phase("sample map");
            obj.drawPredictions();
            obj.phase("predictions");
            obj.drawDrill();
            obj.phase("lower plot");
            obj.drawTable();
            obj.phase("table");
        end

        function text = describeResult(obj, value)
            text = "the diagnostics of " + obj.modelLabel() + " with " + height(value.Flags) + ...
                " flagged sample(s) (a proposal, not applied)";
        end

        function navigate(obj, offset)
            % ↑ ↓ move the selection through the table (most atypical first).
            order = obj.Order;
            if isempty(order)
                return
            end
            at = find(order == obj.State.Selected, 1);
            if isempty(at)
                target = order(1 + (offset < 0) * (numel(order) - 1));
            else
                target = order(min(numel(order), max(1, at + offset)));
            end
            obj.selectSample(target);
        end

        function removeSelection(obj)
            % Delete: take the flag of the selected sample back.
            row = obj.State.Selected;
            if row > 0 && any(obj.State.FlagRows == row)
                obj.unflag(row);
            end
        end

        function handled = onKey(obj, event)
            % Esc stops a run, else clears the selection; F, U, R, I, S, E; ← → the lower plot.
            handled = false;
            plain = isempty(event.Modifier);
            switch lower(string(event.Key))
                case "escape"
                    if obj.IsRunning
                        handled = true;
                        obj.cancelRun();
                    elseif obj.State.Selected > 0
                        handled = true;
                        obj.selectSample(0);
                    end
                case "f"
                    handled = plain && obj.State.Selected > 0;
                    if handled
                        obj.flag(obj.State.Selected, obj.reasonText());
                    end
                case "u"
                    handled = plain && obj.State.Selected > 0;
                    if handled
                        obj.unflag(obj.State.Selected);
                    end
                case "r"
                    handled = plain;
                    if handled
                        obj.runCrossValidation();
                    end
                case "i"
                    handled = plain;
                    if handled
                        obj.computeImportance();
                    end
                case "s"
                    handled = plain;
                    if handled
                        obj.computeShapley();
                    end
                case "e"
                    handled = plain;
                    if handled
                        obj.computeEffects();
                    end
                case {"leftarrow", "rightarrow"}
                    handled = true;
                    step = 1 - 2 * (lower(string(event.Key)) == "leftarrow");
                    kinds = obj.DrillKinds;
                    at = find(kinds == obj.DrillKind, 1);
                    obj.showDrill(kinds(mod(at - 1 + step, numel(kinds)) + 1));
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓", "Select the previous or next sample of the table"; ...
                "← →", "Previous or next lower plot"; ...
                "F", "Flag the selected sample with the reason in the box"; ...
                "U, Delete", "Take its flag back"; ...
                "R", "Run cross-validation"; ...
                "I", "Compute permutation importance"; ...
                "S", "Compute Shapley values"; ...
                "E", "Compute partial dependence and ALE of the interval"; ...
                "Ctrl+C", "Copy as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Stop a run (Shapley, importance, refit Cook's); hide this help, clear the selection"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click", "A point: select the sample in every view (empty space: none)"; ...
                "Click a row", "In the table: select that sample"; ...
                "Drag", "Pan"; ...
                "Scroll", "Zoom"; ...
                "Double-click", "Show every point again (or Reset view)"];
        end
    end

    properties (Access = private)
        restoredViews (1,1) logical = false
        RefitDropped (1,1) logical = false   % a Restore asked for refit Cook's, not computed on opening
    end

    methods (Access = private)
        % ---- inputs -------------------------------------------------------

        function readInputs(obj, fitted, data, y, options)
            if isempty(fitted) && isempty(data)
                obj.Bundled = true;
                obj.InputKind = "bundled";
                data = patworks.datasets.load("beer");
                cal = data.role("calibration");
                fitted = fit(obj.bundledTemplate(), cal, cal.Y(:, 1));
            elseif isempty(fitted)
                error('patworks:app:NoModel', 'Pass the fitted model first: patworks.app.Diagnostics(fitted, data).');
            end
            if ~(isobject(fitted) && isscalar(fitted) && ismethod(fitted, 'predict'))
                error('patworks:app:ModelType', 'FITTED must be one fitted model or Pipeline (with predict).');
            end
            if isprop(fitted, 'IsFitted') && ~isequal(fitted.IsFitted, true)
                error('patworks:app:NotFitted', ...
                    'The model is not fitted: pass result(...).Fitted, or fit it on the calibration rows.');
            end
            obj.Fitted = fitted;
            final = fitted;
            while isa(final, 'patworks.Pipeline') && ~isempty(final.Steps)
                final = final.Steps{end};
            end
            obj.Final = final;
            if isprop(final, 'Classes') && ~isempty(final.Classes)
                obj.TaskName = "classification";
                obj.ClassesRaw = final.Classes;
                obj.Classes = reshape(string(final.Classes), 1, []);
            end
            if isa(data, 'patworks.SpectralData')
                if ~isscalar(data)
                    error('patworks:app:DataType', 'Give one SpectralData.');
                end
                if ~isempty(y) || ~isempty(options.Axis)
                    error('patworks:app:OptionWithData', ...
                        'A SpectralData carries its responses, labels and axis; pass Y and Axis only with a matrix.');
                end
            elseif isnumeric(data) && ismatrix(data) && ~isempty(data)
                if ~(isreal(data) && (isvector(y) || isempty(y)) && numel(y) == size(data, 1))
                    error('patworks:app:TargetSize', 'Y must hold one value or label per row of X (%d).', size(data, 1));
                end
                obj.InputKind = "matrix";
                args = {};
                if obj.TaskName == "classification"
                    % ClassColumn: numeric labels are labels too (SpectralData
                    % finds a Class column by itself only for text labels).
                    args = {'Samples', table(reshape(y, [], 1), 'VariableNames', {'Class'}), ...
                        'ClassColumn', "Class"};
                else
                    if ~isnumeric(y)
                        error('patworks:app:TargetSize', 'A regression model needs numeric reference values Y.');
                    end
                    args = {'Y', double(y(:))};
                end
                if ~isempty(options.Axis)
                    if ~isvector(options.Axis) || numel(options.Axis) ~= size(data, 2)
                        error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                    end
                    obj.HasAxis = true;
                    args = [args, {'Axis', reshape(double(options.Axis), 1, [])}];
                end
                data = patworks.SpectralData(data, args{:});
            elseif ~obj.Bundled
                error('patworks:app:DataType', 'Pass a patworks.SpectralData or a numeric matrix X with Y.');
            end
            obj.Original = data;
            curation = options.Curation;
            if ~isequal(curation, patworks.Curation())   % an empty record changes nothing
                obj.CurationIn = curation;
                data = apply(curation, data);
            end
            obj.Data = data;
            % The rule every window shares (blank roles, missing calibration).
            [obj.IsCal, roles] = patworks.app.internal.calibrationRows(data, ...
                Purpose="the model was fitted on those rows");
            obj.CohortKey = lower(roles);
            obj.Cohort = upper(extractBefore(obj.CohortKey, 2)) + extractAfter(obj.CohortKey, 1);
            % Labels and scans counted over the original rows, as Curation counts them.
            if isempty(obj.CurationIn)
                obj.Keys = patworks.app.internal.SampleSelection(string(data.SampleID));
            else
                obj.Keys = patworks.app.internal.SampleSelection(string(obj.Original.SampleID), ...
                    Kept=find(obj.CurationIn.keepRows(obj.Original)));
            end
            obj.Meta = struct('XAxis', data.Axis);
            if obj.TaskName == "classification"
                if ~data.hasClassLabels()
                    error('patworks:app:NoClassLabels', ...
                        'The model is a classifier: the data needs a class column (Samples.Class).');
                end
                obj.Truth = string(data.classLabels());
                return
            end
            if data.NumResponses == 0
                error('patworks:app:NoResponse', 'The data has no response (Y) to compare the predictions with.');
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
        end

        function readModel(obj, estimator)
            % The catalogue entry of the model, its output column and what it can show.
            C = patworks.app.internal.EstimatorCatalogue;
            found = [C.entries("regression"), C.entries("classification")];
            match = found([found.Class] == string(class(obj.Final)) & [found.Task] == obj.TaskName);
            estimator = string(estimator);
            if estimator ~= ""
                entry = C.lookup(estimator, obj.TaskName);
                if entry.Class ~= string(class(obj.Final))
                    error('patworks:app:EstimatorMismatch', 'Estimator %s is a %s, but the fitted model is a %s.', ...
                        estimator, entry.Class, class(obj.Final));
                end
                match = entry;
            end
            if ~isempty(match)
                obj.Entry = match(1);
                obj.EntryName = match(1).Name;
            end
            % sampleDiagnostics: the models its support query accepts (PLS,
            % PCR, PLS-DA, RobustPLS, KernelPLS), with the columns each defines.
            obj.Support = patworks.diagnostics.sampleDiagnosticsSupport(obj.Fitted);
            obj.TriageReason = "";
            if ~obj.Support.Supported
                obj.TriageReason = "The sample triage (leverage, T², Q, Cook's distance) comes from " + ...
                    "patworks.diagnostics.sampleDiagnostics, which does not take " + obj.className() + ...
                    ": " + obj.Support.Reason;
            end
            % The prediction of every row, once, for the table of a model
            % without the triage (sampleDiagnostics predicts for the others).
            final = obj.Final;
            if obj.TriageReason == "" && obj.TaskName == "regression"
                if isprop(final, 'NumResponses') && final.NumResponses > 0
                    obj.NumOutputs = final.NumResponses;
                elseif isprop(final, 'YMean') && ~isempty(final.YMean)
                    obj.NumOutputs = numel(final.YMean);
                else
                    obj.NumOutputs = size(predict(obj.Fitted, obj.Data.X(1, :), Metadata=obj.Meta), 2);
                end
                obj.OutputColumn = min(obj.ResponseIndex, obj.NumOutputs);
            elseif obj.TriageReason == ""
                % PLS-DA: the table holds the class and its prediction.
            elseif obj.TaskName == "regression"
                predicted = predict(obj.Fitted, obj.Data);
                obj.NumOutputs = size(predicted, 2);
                obj.OutputColumn = min(obj.ResponseIndex, obj.NumOutputs);
                obj.Cache.Predicted = predicted;
            else
                obj.Cache.Predicted = predict(obj.Fitted, obj.Data);
            end
            % The responses the model was fitted on: the selected one for a
            % single-output model, every one when it predicts as many as
            % the data has. The triage and the cross-validation use exactly
            % those (a PLS1 on several Y columns, a PLS2 on all of them).
            if obj.TaskName == "regression"
                count = obj.Data.NumResponses;
                if obj.NumOutputs == 1
                    obj.ModelColumns = obj.ResponseIndex;
                elseif obj.NumOutputs == count
                    obj.ModelColumns = 1:count;
                else
                    % Which data response is which output is not known (a
                    % model keeps no response names): never pair them by
                    % position, refuse.
                    error('patworks:app:ResponseMismatch', ['The model predicts %d responses and ' ...
                        'the data has %d: pass the data with the model''s responses only, in the ' ...
                        'order it was fitted on (D.response(...)).'], obj.NumOutputs, count);
                end
            end
        end

        function readCV(obj, recipe, splits, model)
            % The unfitted model the cross-validation refits, and its splits.
            if ~isempty(recipe)
                patworks.app.internal.checkRecipe(recipe);
                obj.Recipe = recipe;
            end
            obj.RangeGroups = obj.recipeRanges();
            calCount = nnz(obj.IsCal);
            if isempty(splits)
                ids = obj.Data.SampleID;
                if all(obj.IsCal)
                    calIDs = ids;
                else
                    calIDs = ids(obj.IsCal);
                end
                args = {'SampleIDs', calIDs};
                if obj.TaskName == "classification"
                    args = [args, {'Classes', obj.Truth(obj.IsCal)}];
                end
                try
                    obj.DefaultDesign = patworks.app.internal.defaultSplits(calCount, args{:});
                    obj.Splits = obj.DefaultDesign.Splits;
                catch problem
                    obj.TemplateReason = "No default splits: " + string(problem.message);
                end
            else
                if ~isstruct(splits) || ~all(isfield(splits, {'TrainIndices', 'TestIndices'}))
                    error('patworks:app:Splits', ...
                        'Splits must be a struct array with TrainIndices and TestIndices (makeSplits).');
                end
                for k = 1:numel(splits)
                    rows = [splits(k).TrainIndices(:); splits(k).TestIndices(:)];
                    if any(rows ~= fix(rows) | rows < 1 | rows > calCount)
                        error('patworks:app:Splits', 'Split %d must index the %d calibration rows.', k, calCount);
                    end
                end
                obj.SplitsIn = splits;
                obj.Splits = splits;
            end
            if ~isempty(model)
                if ~(isobject(model) && ismethod(model, 'fit')) || ...
                        (isprop(model, 'IsFitted') && isequal(model.IsFitted, true))
                    error('patworks:app:ModelTemplate', 'Model must be the unfitted model (result(...).Model).');
                end
                obj.Template = model;
                obj.TemplateGiven = true;
                return
            end
            if obj.TemplateReason ~= ""
                return
            end
            if isempty(obj.Entry)
                obj.TemplateReason = obj.className() + " is not in the app catalogue: pass the unfitted " + ...
                    "model as Model= to cross-validate it.";
                return
            end
            prefix = 0;
            if isa(obj.Fitted, 'patworks.Pipeline')
                prefix = numel(obj.Fitted.Steps) - 1;
            end
            if prefix > 0 && isempty(obj.Recipe)
                obj.TemplateReason = "The fitted Pipeline has preprocessing steps: pass its unfitted " + ...
                    "recipe as Recipe= (or the unfitted model as Model=) to cross-validate it.";
                return
            end
            if ~isempty(obj.Recipe)
                steps = obj.Recipe.Steps;
                fittedSteps = obj.Fitted.Steps(1:prefix);
                if numel(steps) ~= prefix || ~isequal(cellfun(@class, steps, 'UniformOutput', false), ...
                        cellfun(@class, fittedSteps, 'UniformOutput', false))
                    error('patworks:app:RecipeMismatch', ...
                        'Recipe must hold the unfitted steps of the fitted Pipeline (%d steps).', prefix);
                end
            end
            C = patworks.app.internal.EstimatorCatalogue;
            entry = obj.Entry;
            settings = C.defaults(entry);
            for spec = reshape(entry.Settings, 1, [])
                if isprop(obj.Final, spec.Name)
                    value = obj.Final.(spec.Name);
                    if spec.Kind == "choice"
                        value = string(value);
                    end
                    settings.(spec.Name) = value;
                end
            end
            tuning = obj.Final.(entry.Tuning.Name);
            if ~(isnumeric(tuning) && isscalar(tuning))
                obj.TemplateReason = "The fitted " + entry.Tuning.Name + " is not one number: pass the " + ...
                    "unfitted model as Model=.";
                return
            end
            estimator = C.build(entry, tuning, settings);
            text = C.constructorText(entry, C.literal(tuning), settings);
            if isempty(obj.Recipe)
                if isa(obj.Fitted, 'patworks.Pipeline')
                    obj.Template = patworks.Pipeline({estimator});
                    text = "patworks.Pipeline({" + text + "})";
                else
                    obj.Template = estimator;
                end
            else
                obj.Template = patworks.Pipeline([obj.Recipe.Steps, {estimator}]);
                text = "patworks.Pipeline([recipe.Steps, {" + text + "}])";
            end
            obj.TemplateText = text;
        end

        function state = startState(obj)
            % Every decision the window holds.
            explain = struct('GroupBy', "intervals", 'Intervals', min(24, obj.Data.NumVariables), ...
                'Background', min(32, max(2, nnz(obj.IsCal))), 'Permutations', 16, 'Repeats', 5, ...
                'Seed', 2300, 'MaxEvaluations', 200000, 'Interval', 1, 'GridPoints', 15, 'Bins', 10);
            classIndex = 0;
            if obj.TaskName == "classification"
                classIndex = 1;
            end
            state = struct('Method', "conditional", 'Selected', 0, 'FlagRows', zeros(0, 1), ...
                'FlagReasons', strings(0, 1), 'ClassIndex', classIndex, 'Explain', explain, ...
                'CV', false, 'Importance', false, 'ShapleyRows', zeros(0, 1), 'Effects', false);
        end

        function chooseDefaultViews(obj)
            % The first map and lower plot this model has (kept from a Restore).
            obj.updateAvailability();
            if obj.TaskName == "classification"
                obj.PredictionKind = "score";
                if ~ismember(obj.ResidualAxis, obj.residualAxes())
                    obj.ResidualAxis = "row";
                end
            end
            if obj.restoredViews && isfield(obj.Available, obj.MapKind) && ...
                    ismember(obj.DrillKind, obj.DrillKinds)
                return
            end
            for kind = ["williams", "t2q", "simca", "scores", "alphas", "weights", "neighbors"]
                if obj.Available.(kind) == ""
                    obj.MapKind = kind;
                    break
                end
            end
            for kind = ["qcontrib", "coefficients", "treeimportance", "lengthscales", "loadings", "spectrum"]
                if obj.Available.(kind) == ""
                    obj.DrillKind = kind;
                    break
                end
            end
        end

        % ---- what the model can show --------------------------------------

        function updateAvailability(obj)
            % "" for every view this model has, else one line why not.
            final = obj.Final;
            listed = @(name) isempty(obj.Entry) || any(obj.Entry.Diagnostics == name);
            notListed = @(name) obj.className() + " has no " + name + " in the app catalogue.";
            a = struct();
            triage = obj.TriageReason;
            for kind = ["williams", "t2q", "cooks", "qcontrib", "t2contrib", "lvpath", "inner"]
                a.(kind) = triage;
            end
            kind = obj.triageKind();
            if triage == ""
                % The views of the columns this model defines; the reason of
                % sampleDiagnosticsSupport for the others.
                a.williams = obj.columnReason(["Leverage", "StudentizedResidual"]);
                if kind == "robustpls"
                    % Its own outlier map: score distance against standardized residual.
                    a.williams = "";
                end
                a.t2q = obj.columnReason(["T2", "Q"]);
                a.cooks = obj.columnReason("CooksDistance");
                if ~ismember(kind, ["pls", "plsda"])
                    a.qcontrib = obj.className() + ": the Q and T² contributions " + ...
                        "(patworks.diagnostics.modelContributions) are defined for PCA, PLS, PLS-DA " + ...
                        "and SIMCA class models, not for this latent space.";
                    a.t2contrib = a.qcontrib;
                else
                    a.qcontrib = "";
                    a.t2contrib = "";
                end
                a.lvpath = "";
                if ~ismember(kind, ["pls", "pcr", "robustpls"])
                    a.lvpath = obj.className() + ": Q and T² by number of components " + ...
                        "(patworks.diagnostics.latentDiagnostics) are defined for PLS, PCR and RobustPLS.";
                end
                a.inner = "";
                if kind ~= "pls"
                    a.inner = obj.className() + ": the inner relations " + ...
                        "(patworks.diagnostics.plsInnerRelations) are those of PLS regression.";
                end
            elseif obj.isSimca()
                % One PCA per class: the contributions of the selected class model.
                a.qcontrib = "";
                a.t2contrib = "";
            end
            a.scores = "";
            if ~(ismethod(final, 'transform') && isprop(final, 'XScores'))
                a.scores = obj.className() + " has no latent scores (not a latent-variable model).";
            elseif ~listed("scores") && ~isa(final, 'patworks.classification.PLSDA')
                a.scores = notListed("scores");
            end
            a.loadings = "";
            if ~(isprop(final, 'XLoadings') && ~isempty(final.XLoadings) && ismatrix(final.XLoadings))
                a.loadings = obj.className() + " has no X loadings.";
            end
            a.simca = obj.className() + " is not SIMCA: no class models with T² and Q limits.";
            if isprop(final, 'ClassModels') && ~isempty(final.ClassModels)
                a.simca = "";
            end
            a.alphas = obj.className() + " has no dual coefficients (not a kernel model).";
            if (isprop(final, 'Alpha') && isnumeric(final.Alpha) && size(final.Alpha, 1) == nnz(obj.IsCal)) || ...
                    (isprop(final, 'Models') && iscell(final.Models) && ~isempty(final.Models) && ...
                    isstruct(final.Models{1}) && isfield(final.Models{1}, 'SupportIndices')) || ...
                    (isprop(final, 'BinaryModels') && ~isempty(final.BinaryModels))
                a.alphas = "";
            end
            a.weights = obj.className() + " has no robust sample weights.";
            if isprop(final, 'TrainingWeights') && numel(final.TrainingWeights) == nnz(obj.IsCal)
                a.weights = "";
            end
            a.neighbors = obj.className() + " has no neighbours (not k-NN).";
            if ismethod(final, 'findNeighbors')
                a.neighbors = "";
            end
            a.spectrum = "";
            width = obj.inputWidth();
            a.coefficients = obj.className() + " has no coefficients over the axis.";
            if isprop(final, 'Coef') && isnumeric(final.Coef) && ~isempty(final.Coef) && ...
                    size(final.Coef, 2) == width
                a.coefficients = "";
            end
            a.lengthscales = obj.className() + " has no length scale per variable (ARD).";
            if isprop(final, 'LengthScale') && numel(final.LengthScale) == width && width > 1
                a.lengthscales = "";
            end
            a.treeimportance = obj.className() + " has no built-in importance (not a tree ensemble).";
            if isprop(final, 'ImpurityImportance') && numel(final.ImpurityImportance) == width
                a.treeimportance = "";
            end
            a.loss = obj.className() + " has no loss per boosting stage.";
            if isprop(final, 'TrainLoss') && ~isempty(final.TrainLoss)
                a.loss = "";
            end
            a.importance = "";
            a.shapley = "";
            if obj.TaskName == "classification"
                a.shapley = obj.scoreReason();
            end
            if ~(isprop(obj.Fitted, 'IsFitted') || isa(obj.Fitted, 'patworks.Pipeline'))
                a.importance = obj.className() + " has no IsFitted property, which patworks.explain needs.";
                a.shapley = a.importance;
            end
            % Partial dependence and ALE need a continuous output, as Shapley values do.
            a.pdp = a.shapley;
            a.ale = a.shapley;
            if obj.TaskName == "regression" && obj.NumOutputs > 1
                % Explained per response: Response= is passed.
            end
            obj.Available = a;
        end

        function reason = columnReason(obj, columns)
            % "" when sampleDiagnostics fills COLUMNS for this model, else the first reason.
            reason = "";
            unavailable = obj.Support.Unavailable;
            for column = reshape(string(columns), 1, [])
                at = find(unavailable.Column == column, 1);
                if ~isempty(at)
                    reason = obj.className() + ": " + unavailable.Reason(at);
                    return
                end
            end
        end

        function kind = triageKind(obj)
            % "pls", "pcr", "plsda", "robustpls", "kernelpls", or "" without the triage.
            kind = "";
            if ~isempty(obj.Support) && obj.Support.Supported
                kind = obj.Support.ModelKind;
            end
        end

        function tf = isSimca(obj)
            tf = isa(obj.Final, 'patworks.classification.SIMCA');
        end

        function key = triageKey(obj, state)
            % The sample table depends on Cook's method and, for PLS-DA, the class.
            key = sprintf('%s|%d', state.Method, obj.triageResponse(state));
        end

        function response = triageResponse(obj, state)
            % Response= of sampleDiagnostics: the class index for PLS-DA;
            % else the selected response among the model's own columns.
            response = obj.ResponseIndex;
            if obj.triageKind() == "plsda"
                response = state.ClassIndex;
            elseif obj.reducesResponses()
                response = find(obj.ModelColumns == obj.ResponseIndex, 1);
            end
        end

        function text = cvToggleReason(~)
            text = "A classifier's cross-validation gives out-of-fold labels, not class scores: " + ...
                "the score plot shows the fitted model; result(app).CV holds the cross-validated accuracy.";
        end

        function tf = reducesResponses(obj)
            % The data has responses the model was not fitted on (a PLS1
            % on several Y columns): the triage gets the model's only.
            tf = obj.TaskName == "regression" && ~isempty(obj.ModelColumns) && ...
                numel(obj.ModelColumns) < obj.Data.NumResponses;
        end

        function D = triageData(obj)
            % The data sampleDiagnostics diagnoses (as the code writes it).
            D = obj.Data;
            if obj.reducesResponses()
                D = D.response(obj.ModelColumns);
            end
        end

        function reason = scoreReason(obj)
            % Why the class score of a classifier cannot be read ("" when it can).
            if isfield(obj.Cache, 'ScoreReason')
                reason = obj.Cache.ScoreReason;
                return
            end
            reason = "";
            try
                gateway = patworks.explain.PredictionGateway(obj.Fitted, Metadata=obj.Meta, ...
                    ClassLabel=obj.classLiteralValue(1));
                predict(gateway, obj.Data.X(1, :));
            catch problem
                reason = obj.className() + " gives no continuous class score to explain (" + ...
                    string(problem.message) + ").";
            end
            obj.Cache.ScoreReason = reason;
        end

        % ---- tables -------------------------------------------------------

        function T = genericTable(obj)
            % The sample table of a model without sampleDiagnostics, as the code builds it.
            if isfield(obj.Cache, 'Generic')
                T = obj.Cache.Generic;
                return
            end
            D = obj.Data;
            predicted = obj.Cache.Predicted;
            ids = string(D.SampleID);
            scan = arrayfun(@(k) nnz(ids(1:k) == ids(k)), (1:numel(ids)).');
            cohort = obj.cohortColumn(D);
            if obj.TaskName == "classification"
                truth = string(D.classLabels());
                T = table(ids, scan, cohort, cohort == "calibration", truth, string(predicted), ...
                    truth == string(predicted), 'VariableNames', ...
                    {'SampleID', 'Occurrence', 'Cohort', 'Training', 'Reference', 'Predicted', 'Correct'});
            else
                r = obj.ResponseIndex;
                k = obj.OutputColumn;
                T = table(ids, scan, cohort, cohort == "calibration", D.Y(:, r), predicted(:, k), ...
                    D.Y(:, r) - predicted(:, k), 'VariableNames', ...
                    {'SampleID', 'Occurrence', 'Cohort', 'Training', 'Reference', 'Predicted', 'Residual'});
            end
            T.Properties.DimensionNames{1} = 'Sample';
            T = addvars(T, (1:numel(ids)).', 'Before', 1, 'NewVariableNames', 'Row');
            obj.Cache.Generic = T;
        end

        function order = tableOrder(obj, T, limits)
            % Most atypical first: the largest scaled statistic, the largest
            % |residual|, or the misclassified rows.
            if nargin < 3
                limits = [];
            end
            n = numel(obj.IsCal);
            order = (1:n).';
            if isempty(T)
                return
            end
            if obj.TriageReason == ""
                % The largest of T² and Q over their limits and Cook's over
                % 4/N. A row without Cook's distance (a new row, or a model
                % without it: KernelPLS) counts its |studentized| residual
                % over 2 instead (the prediction form for new rows, as the
                % triage archetype does), RobustPLS its |standardized|
                % residual over its cutoff. NaN (not defined) is skipped.
                influence = T.NormalizedCooksD;
                none = isnan(influence);
                influence(none) = T.AbsStudentizedY(none) / 2;
                parts = [T.ReducedT2, T.ReducedQ, influence];
                if ismember('StandardizedResidual', T.Properties.VariableNames) && ...
                        isstruct(limits) && isfield(limits, 'StandardizedResidualCutoff')
                    parts(:, end+1) = abs(T.StandardizedResidual) / limits.StandardizedResidualCutoff;
                end
                key = max(parts, [], 2);
                key(isnan(key)) = -Inf;
            elseif obj.TaskName == "classification"
                key = double(~T.Correct);
                % A row without a label is not misclassified: it comes last.
                key(ismissing(T.Reference) | strlength(T.Reference) == 0) = -1;
            else
                key = abs(T.Residual);
                key(~isfinite(key)) = -Inf;
            end
            [~, order] = sort(key, 'descend');
        end

        function cohort = cohortColumn(~, D)
            % Lower-case role of every row ("calibration" without a Role column).
            if ismember('Role', D.Samples.Properties.VariableNames)
                cohort = lower(string(D.Samples.Role));
                cohort(ismissing(cohort) | strlength(cohort) == 0) = "calibration";
            else
                cohort = repmat("calibration", D.NumSamples, 1);
            end
        end

        function value = flagTable(obj, state)
            % Row, SampleID, Occurrence, Cohort and Reason of the flagged rows.
            T = obj.View.Table;
            if isempty(T)
                value = table(zeros(0, 1), strings(0, 1), zeros(0, 1), strings(0, 1), strings(0, 1), ...
                    'DimensionNames', {'Sample', 'Variables'}, ...
                    'VariableNames', {'Row', 'SampleID', 'Occurrence', 'Cohort', 'Reason'});
                return
            end
            value = T(state.FlagRows, ["Row", "SampleID", "Occurrence", "Cohort"]);
            if ~isempty(obj.CurationIn)
                % Row is a row of the data diagnosed; the scan (Occurrence)
                % is counted over the original data, as patworks.Curation
                % names it, even when the curation removed an earlier scan.
                kept = find(obj.CurationIn.keepRows(obj.Original));
                originalIDs = string(obj.Original.SampleID);
                originalScan = arrayfun(@(k) nnz(originalIDs(1:k) == originalIDs(k)), (1:numel(originalIDs)).');
                value.Occurrence = originalScan(kept(value.Row));
            end
            value.Reason = state.FlagReasons;
        end

        function value = proposalFor(obj, state)
            % The Curation given (or an empty one) with the flagged scans excluded.
            if isempty(obj.CurationIn)
                value = patworks.Curation();
            else
                value = obj.CurationIn;
            end
            if isempty(state.FlagRows)
                return
            end
            flags = obj.flagTable(state);
            if isempty(obj.CurationIn)
                value = value.excludeRows(obj.Original, flags.Row, Reason=flags.Reason);
            else
                kept = find(obj.CurationIn.keepRows(obj.Original));
                value = value.excludeRows(obj.Original, kept(flags.Row), Reason=flags.Reason);
            end
        end

        % ---- computations ---------------------------------------------------

        function cv = crossValidated(obj)
            [cal, y] = obj.calibration();
            scoring = "rmse";
            if obj.TaskName == "classification"
                scoring = "accuracy";
            end
            cv = patworks.modelSelection.crossValidate(obj.Template, cal, y, Splits=obj.Splits, ...
                Scoring=scoring, NJobs=1);
        end

        function [cal, y] = calibration(obj)
            % The calibration rows and their y, as the code takes them.
            cal = obj.Data;
            if ~all(obj.IsCal)
                cal = obj.Data.role("calibration");
            end
            if obj.TaskName == "classification"
                y = string(cal.classLabels());
            else
                y = cal.Y(:, obj.ModelColumns);   % every response the model was fitted on
            end
        end

        function [groups, names] = explainGroups(obj, explain)
            % Contiguous column groups over the raw axis and their axis-unit names.
            axisValues = obj.Data.Axis;
            p = numel(axisValues);
            if explain.GroupBy == "ranges" && ~isempty(obj.RangeGroups)
                label = zeros(1, p);
                ranges = obj.RangeGroups;
                for k = 1:size(ranges, 1)
                    inside = axisValues >= min(ranges(k, :)) & axisValues <= max(ranges(k, :));
                    label(inside & label == 0) = k;
                end
                % Runs of equal label are the groups (the ranges and the gaps between them).
                starts = [1, find(diff(label) ~= 0) + 1];
                stops = [starts(2:end) - 1, p];
            else
                count = min(explain.Intervals, p);
                edges = round(linspace(1, p + 1, count + 1));
                starts = edges(1:end-1);
                stops = edges(2:end) - 1;
            end
            if numel(starts) > 32
                error('patworks:app:Groups', 'The ranges give %d groups; Shapley takes at most 32.', numel(starts));
            end
            groups = arrayfun(@(k) starts(k):stops(k), 1:numel(starts), 'UniformOutput', false);
            units = obj.Data.AxisUnits;
            suffix = "";
            if strlength(units) > 0
                suffix = " " + units;
            end
            names = reshape(compose("%.5g–%.5g", reshape(axisValues(starts), [], 1), ...
                reshape(axisValues(stops), [], 1)) + suffix, 1, []);
        end

        function [rows, optimistic] = importanceRows(obj)
            % Held-out rows with a reference (a class label); the
            % calibration rows when there are fewer than two (OPTIMISTIC:
            % the model was fitted on them).
            T = obj.View.Table;
            if obj.TaskName == "classification"
                labels = T.(obj.labelColumn());
                rows = find(~T.Training & ~ismissing(labels) & strlength(labels) > 0);
            else
                rows = find(~T.Training & isfinite(T.Reference));
            end
            optimistic = numel(rows) < 2;
            if optimistic
                rows = find(T.Training);
            end
        end

        function name = predictedLabelClass(obj)
            % The class of the labels predict returns (once).
            name = obj.cached('PredictedLabelClass', @() ...
                string(class(predict(obj.Fitted, obj.Data.X(1, :), Metadata=obj.Meta))));
        end

        function text = labelConversion(obj)
            % The expression that turns LABELS into the type predict returns.
            switch obj.predictedLabelClass()
                case "logical"
                    text = "string(LABELS) == ""true""";
                case "categorical"
                    text = "categorical(string(LABELS))";
                case "cell"
                    text = "cellstr(string(LABELS))";
                case "string"
                    text = "string(LABELS)";
                otherwise   % numeric
                    text = "double(string(LABELS))";
            end
        end

        function truth = labelsAsPredicted(obj)
            % The class labels of the data in the type predict returns.
            labels = obj.Data.classLabels();
            switch obj.predictedLabelClass()
                case "logical"
                    truth = string(labels) == "true";
                case "categorical"
                    truth = categorical(string(labels));
                case "cell"
                    truth = cellstr(string(labels));
                case "string"
                    truth = string(labels);
                otherwise
                    truth = double(string(labels));
            end
        end

        function text = importanceOn(obj)
            % Which rows the importance is computed on, said plainly.
            [rows, optimistic] = obj.importanceRows();
            if optimistic
                text = numel(rows) + " calibration rows (training data: optimistic)";
            else
                text = numel(rows) + " held-out rows";
            end
        end

        function name = labelColumn(obj)
            % The table column of the class labels: Class in the PLS-DA triage.
            name = "Reference";
            if obj.TaskName == "classification" && obj.TriageReason == ""
                name = "Class";
            end
        end

        function args = targetArgs(obj, state)
            % Response= (several outputs) or ClassLabel= (a classifier) for patworks.explain.
            args = {};
            if obj.TaskName == "classification"
                args = {'ClassLabel', obj.classLiteralValue(state.ClassIndex)};
            elseif obj.NumOutputs > 1
                args = {'Response', obj.OutputColumn};
            end
        end

        function value = importanceFor(obj, state)
            % permutationImportance one group at a time, so that Esc stops
            % between groups ([] when stopped; the groups done are kept and
            % a second press resumes). The shuffles of every repeat come
            % from the seed alone, before any group, and each group's
            % scores depend on that group only, so the groups together are
            % exactly the single call the code writes (Work as it counts).
            explain = state.Explain;
            [groups, names] = obj.explainGroups(explain);
            rows = obj.importanceRows();
            X = obj.Data.X(rows, :);
            if obj.TaskName == "classification"
                % The true labels in the type the model predicts (numeric,
                % categorical or text), so that accuracy compares like with like.
                truth = obj.labelsAsPredicted();
                reference = truth(rows);
            else
                reference = obj.View.Table.Reference(rows);
            end
            if obj.TaskName == "classification"
                target = {'PredictionType', "labels"};
            else
                target = obj.targetArgs(state);
            end
            count = numel(groups);
            n = size(X, 1);
            required = n * (1 + count * explain.Repeats);
            % The budget of the whole call, checked before any group as the call checks it.
            patworks.explain.internal.Evaluator([], explain.MaxEvaluations, required);
            key = obj.importanceKey(state);
            parts = cell(count, 1);
            if isfield(obj.Cache, 'ImportanceParts') && strcmp(obj.Cache.ImportanceParts.Key, key)
                parts = obj.Cache.ImportanceParts.Parts;
            end
            obj.IsRunning = true;
            obj.CancelRequested = false;
            running = onCleanup(@() obj.endRun());
            for g = 1:count
                if ~isempty(parts{g})
                    continue
                end
                if obj.CancelRequested || obj.IsClosed
                    break
                end
                obj.setStatus(sprintf('Permutation importance: group %d of %d (%s) …', g, count, names(g)));
                drawnow limitrate;
                parts{g} = patworks.explain.permutationImportance(obj.Fitted, X, reference, ...
                    'VariableGroups', groups(g), 'VariableGroupNames', names(g), ...
                    'NumRepeats', explain.Repeats, 'Seed', explain.Seed, 'Metadata', obj.Meta, ...
                    'MaxEvaluations', explain.MaxEvaluations, target{:});
                obj.Cache.ImportanceParts = struct('Key', key, 'Parts', {parts});
                if ~isempty(obj.ProgressFcn)
                    obj.ProgressFcn(obj, g, count);
                end
            end
            clear running
            if any(cellfun(@isempty, parts))
                value = [];
                if ~obj.IsClosed
                    done = nnz(~cellfun(@isempty, parts));
                    obj.setStatus(sprintf('Stopped: importance of %d of %d groups (press I to resume)', done, count));
                    if obj.hasWindow()
                        obj.syncControls();
                    end
                end
                return
            end
            if isfield(obj.Cache, 'ImportanceParts')
                obj.Cache = rmfield(obj.Cache, 'ImportanceParts');
            end
            value = combineImportance(parts, groups, names, size(X, 2), required, explain.MaxEvaluations);
        end

        function value = effectsFor(obj, state)
            % partialDependence and accumulatedLocalEffects of the middle
            % column of the picked interval, on the calibration rows.
            explain = state.Explain;
            column = obj.effectsColumn(explain);
            X = obj.Data.X(obj.View.Table.Training, :);
            target = obj.targetArgs(state);
            common = {'Feature', column, 'Metadata', obj.Meta, 'MaxEvaluations', explain.MaxEvaluations, target{:}};
            value = struct('PartialDependence', patworks.explain.partialDependence(obj.Fitted, X, ...
                'NumGridPoints', explain.GridPoints, common{:}), ...
                'ALE', patworks.explain.accumulatedLocalEffects(obj.Fitted, X, ...
                'NumBins', explain.Bins, common{:}));
        end

        function column = effectsColumn(obj, explain)
            % The middle column of group Interval.
            groups = obj.explainGroups(explain);
            columns = groups{min(explain.Interval, numel(groups))};
            column = columns(ceil(numel(columns) / 2));
        end

        function text = effectsName(obj, explain)
            % "1100–1150 nm (column 12 at 1124 nm)"
            [groups, names] = obj.explainGroups(explain);
            k = min(explain.Interval, numel(groups));
            column = obj.effectsColumn(explain);
            units = obj.Data.AxisUnits;
            text = names(k) + " (column " + column + " at " + sprintf('%.5g', obj.Data.Axis(column));
            if strlength(units) > 0
                text = text + " " + units;
            end
            text = text + ")";
        end

        function count = groupCount(obj, explain)
            try
                count = numel(obj.explainGroups(explain));
            catch
                count = 1;
            end
        end

        function [done, seconds] = computeRefit(obj, candidate)
            % Cook's distance "refit" one deleted calibration row at a time
            % (patworks.diagnostics.regressionInfluence with RefitRows=,
            % the call sampleDiagnostics makes for every row at once), then
            % the table of sampleDiagnostics(..., Method="refit") from the
            % conditional one: only CooksDistance, NormalizedCooksD and the
            % Archetype of the training rows differ. Esc stops between rows
            % (done false); the rows done are kept and a second press resumes.
            stopwatch = tic;
            conditional = candidate;
            conditional.Method = "conditional";
            base = obj.triageTable(conditional);
            T = base.Table;
            L = base.Limits;
            calRows = find(T.Training);
            D = obj.Data;
            X = D.X(calRows, :);
            Y = obj.triageData().Y(calRows, :);
            % The metadata sampleDiagnostics passes: the axis fields of D.
            meta = struct();
            dataMeta = D.metadata();
            for name = setdiff(fieldnames(dataMeta), {'SampleIDs'}).'
                meta.(name{1}) = dataMeta.(name{1});
            end
            response = obj.triageResponse(candidate);
            key = obj.triageKey(candidate);
            count = numel(calRows);
            cook = NaN(count, 1);
            finished = false(count, 1);
            if isfield(obj.Cache, 'Refit') && strcmp(obj.Cache.Refit.Key, key)
                cook = obj.Cache.Refit.Cook;
                finished = obj.Cache.Refit.Finished;
            end
            obj.IsRunning = true;
            obj.CancelRequested = false;
            running = onCleanup(@() obj.endRun());
            for k = 1:count
                if finished(k)
                    continue
                end
                if obj.CancelRequested || obj.IsClosed
                    break
                end
                obj.setStatus(sprintf('Cook''s distance (refit): deleted row %d of %d …', k, count));
                drawnow limitrate;
                influence = patworks.diagnostics.regressionInfluence(obj.Fitted, X, Y, Metadata=meta, ...
                    Method="refit", NJobs=1, RefitRows=k);
                cook(k) = influence.CooksDistance(k, response, end);
                finished(k) = true;
                obj.Cache.Refit = struct('Key', key, 'Cook', cook, 'Finished', finished);
                if ~isempty(obj.ProgressFcn)
                    obj.ProgressFcn(obj, k, count);
                end
            end
            clear running
            seconds = toc(stopwatch);
            done = all(finished);
            if ~done
                if ~obj.IsClosed
                    obj.setStatus(sprintf('Stopped: refit Cook''s distance of %d of %d rows (choose Refit to resume)', ...
                        nnz(finished), count));
                    if obj.hasWindow()
                        obj.syncControls();
                    end
                end
                return
            end
            if isfield(obj.Cache, 'Refit')
                obj.Cache = rmfield(obj.Cache, 'Refit');
            end
            T.CooksDistance(calRows) = cook;
            T.NormalizedCooksD(calRows) = cook / L.CooksDCutoff;
            T.Archetype = patworks.diagnostics.internal.triageArchetypes(T.ReducedT2, T.ReducedQ, ...
                T.NormalizedCooksD, T.AbsStudentizedY, T.Training);
            L.Method = "refit";
            obj.Triage(key) = struct('Table', T, 'Limits', L);
        end

        function triage = triageTable(obj, state)
            % The sampleDiagnostics table and limits of STATE (computed once).
            key = obj.triageKey(state);
            if ~isKey(obj.Triage, key)
                [T, limits] = patworks.diagnostics.sampleDiagnostics(obj.Fitted, obj.triageData(), ...
                    Response=obj.triageResponse(state), Confidence=obj.Confidence, ...
                    Method=state.Method, NJobs=1);
                obj.Triage(key) = struct('Table', T, 'Limits', limits);
            end
            triage = obj.Triage(key);
        end


        function background = shapleyBackground(obj, explain)
            % At most 64 calibration rows, drawn with the seed.
            calRows = find(obj.View.Table.Training);
            stream = RandStream('mt19937ar', 'Seed', explain.Seed);
            pick = randperm(stream, numel(calRows), min(explain.Background, numel(calRows)));
            background = obj.Data.X(calRows(sort(pick)), :);
        end

        function value = shapleyFor(obj, state, row)
            explain = state.Explain;
            [groups, names] = obj.explainGroups(explain);
            target = obj.targetArgs(state);
            value = patworks.explain.permutationShapley(obj.Fitted, obj.Data.X(row, :), ...
                obj.shapleyBackground(explain), 'VariableGroups', groups, 'VariableGroupNames', names, ...
                'NumPermutations', explain.Permutations, 'Seed', explain.Seed, 'Metadata', obj.Meta, ...
                'MaxEvaluations', explain.MaxEvaluations, target{:});
        end

        function key = importanceKey(obj, state)
            key = ['importance|', obj.explainText(state.Explain, ...
                ["GroupBy", "Intervals", "Repeats", "Seed", "MaxEvaluations"])];
        end

        function key = shapleyKey(obj, state, row)
            key = sprintf('shapley|%s|class %d|row %d', obj.explainText(state.Explain, ...
                ["GroupBy", "Intervals", "Background", "Permutations", "Seed", "MaxEvaluations"]), ...
                state.ClassIndex, row);
        end

        function key = effectsKey(obj, state)
            key = sprintf('effects|%s|class %d', obj.explainText(state.Explain, ...
                ["GroupBy", "Intervals", "Interval", "GridPoints", "Bins", "MaxEvaluations"]), ...
                state.ClassIndex);
        end

        function text = explainText(~, explain, names)
            % The settings NAMES of one explanation (its cache key).
            parts = strings(1, numel(names));
            for k = 1:numel(names)
                parts(k) = names(k) + "=" + string(explain.(names(k)));
            end
            text = char(strjoin(parts, ";"));
        end

        function candidate = keepComputed(obj, candidate)
            % After a settings or class change: each result shown stays
            % shown when it is computed for the new settings, else it goes.
            candidate.Importance = obj.State.Importance && ...
                isKey(obj.ExplainCache, obj.importanceKey(candidate));
            rows = obj.State.ShapleyRows;
            kept = arrayfun(@(row) isKey(obj.ExplainCache, obj.shapleyKey(candidate, row)), rows);
            candidate.ShapleyRows = rows(kept);
            candidate.Effects = obj.State.Effects && isKey(obj.ExplainCache, obj.effectsKey(candidate));
        end

        function input = modelInput(obj)
            % The spectra as the last step sees them, and their axis (lazy, once).
            if isfield(obj.Cache, 'Input')
                input = obj.Cache.Input;
                return
            end
            X = obj.Data.X;
            axisValues = obj.Data.Axis;
            if isa(obj.Fitted, 'patworks.Pipeline') && numel(obj.Fitted.Steps) > 1
                [X, meta] = transformThrough(obj.Fitted, X, numel(obj.Fitted.Steps) - 1, Metadata=obj.Meta);
                if isfield(meta, 'XAxis') && numel(meta.XAxis) == size(X, 2)
                    axisValues = reshape(meta.XAxis, 1, []);
                else
                    axisValues = 1:size(X, 2);
                end
            end
            input = struct('X', X, 'Axis', axisValues);
            obj.Cache.Input = input;
        end

        function width = inputWidth(obj)
            width = obj.Data.NumVariables;
            if isa(obj.Fitted, 'patworks.Pipeline') && numel(obj.Fitted.Steps) > 1
                if isprop(obj.Final, 'NumFeaturesIn') && obj.Final.NumFeaturesIn > 0
                    width = obj.Final.NumFeaturesIn;
                elseif isprop(obj.Final, 'XMean') && ~isempty(obj.Final.XMean)
                    width = numel(obj.Final.XMean);
                else
                    width = size(obj.modelInput().X, 2);
                end
            end
        end

        function value = cached(obj, name, make)
            % A lazily computed view, kept.
            if ~isfield(obj.Cache, name)
                obj.Cache.(name) = make();
            end
            value = obj.Cache.(name);
        end

        function count = numComponents(obj)
            count = 1;
            final = obj.Final;
            if isprop(final, 'XLoadings') && ~isempty(final.XLoadings)
                count = size(final.XLoadings, 2);
            elseif isprop(final, 'NumComponents') && isnumeric(final.NumComponents)
                count = max(final.NumComponents);
            end
        end

        function ranges = recipeRanges(obj)
            % The ranges of a RangeSelector in the fitted Pipeline or the recipe.
            ranges = [];
            % The fitted Pipeline's steps, then the recipe's (a VariableSelection
            % result's Recipe ends in a RangeSelector of its ranges).
            steps = {};
            if isa(obj.Fitted, 'patworks.Pipeline')
                steps = obj.Fitted.Steps;
            end
            if ~isempty(obj.Recipe)
                steps = [steps, obj.Recipe.Steps];
            end
            for k = 1:numel(steps)
                step = steps{k};
                if isa(step, 'patworks.preprocessing.RangeSelector')
                    if isprop(step, 'Ranges') && ~isempty(step.Ranges)
                        ranges = double(step.Ranges);
                    elseif isprop(step, 'Start') && isprop(step, 'End')
                        ranges = double([step.Start, step.End]);
                    end
                end
            end
            if ~isempty(ranges) && any(~isfinite(ranges), 'all')
                ranges = [];
            end
        end

        % ---- code ---------------------------------------------------------

        function [lines, D, fittedName] = codeInputs(obj)
            % The data and model lines; D is the name of the data diagnosed.
            lines = "% Diagnostics of one fitted model (patworks.app.Diagnostics)";
            W = patworks.app.internal.WindowInput;
            assigned = ["diagnostics", "limits", "predicted", "ids", "scan", "cohort", "truth", ...
                "cal", "y", "splits", "cv", "meta", "groups", "groupNames", "background", "calRows", ...
                "pick", "importanceRows", "importance", "importanceOn", "trueLabels", "shapleyRows", "shapley", "k", "flags", "pdp", "ale", ...
                "kept", "proposal", "calibration", "originalIDs", "originalScan"];
            if obj.TemplateText ~= ""
                assigned(end+1) = "model";
            end
            fittedName = W.codeName(obj.FittedName, "fitted");
            name = W.codeName(obj.VariableName, "data");
            if obj.Bundled
                name = "data";
                fittedName = "fitted";
                lines = [lines, W.loadLine(name, "beer"), ...
                    "calibration = data.role(""calibration"");", ...
                    "fitted = fit(" + obj.bundledText() + ", calibration, calibration.Y(:, 1));"];
            elseif obj.InputKind == "matrix"
                source = W.codeName(obj.VariableName, "X");
                name = "data";
                yName = W.codeName(obj.YName, "y");
                call = "patworks.SpectralData(" + source;
                if obj.TaskName == "classification"
                    call = call + ", Samples=table(reshape(" + yName + ", [], 1), VariableNames=""Class""), ClassColumn=""Class""";
                else
                    call = call + ", Y=double(" + yName + "(:))";
                end
                if obj.HasAxis
                    call = call + ", Axis=reshape(double(axisValues), 1, [])";
                end
                [fittedName, lines] = patworks.app.internal.scriptName(fittedName, lines, [assigned, "data"]);
                lines(end+1) = name + " = " + call + ");";
            else
                [name, lines] = patworks.app.internal.scriptName(name, lines, assigned);
                [fittedName, lines] = patworks.app.internal.scriptName(fittedName, lines, assigned);
            end
            D = name;
            if ~isempty(obj.CurationIn)
                D = name + "Curated";
                lines(end+1) = D + " = apply(curation, " + name + ");   % the curation of patworks.app.Data";
            end
            obj.Cache.CodeData = name;
        end

        function lines = tableLines(obj, state, D, fittedName)
            if obj.TriageReason == ""
                source = D;
                if obj.reducesResponses()
                    % The model's own responses only (the others are not its Y).
                    source = D + ".response(" + columnsText(obj.ModelColumns) + ")";
                end
                lines = "[diagnostics, limits] = patworks.diagnostics.sampleDiagnostics(" + fittedName + ...
                    ", " + source + ", Response=" + obj.triageResponse(state) + ", Confidence=" + ...
                    lit(obj.Confidence) + ", Method=""" + state.Method + """, NJobs=1);";
                if obj.triageKind() == "plsda"
                    lines = lines + "   % Response: the class " + obj.Classes(state.ClassIndex);
                end
                return
            end
            lines = ["% " + obj.className() + ": no sampleDiagnostics for this model; " + ...
                "predictions and residuals", ...
                "predicted = predict(" + fittedName + ", " + D + ");", ...
                "ids = string(" + D + ".SampleID);", ...
                "scan = arrayfun(@(k) nnz(ids(1:k) == ids(k)), (1:numel(ids)).');   % which scan of its SampleID"];
            if ismember('Role', obj.Data.Samples.Properties.VariableNames)
                lines = [lines, "cohort = lower(string(" + D + ".Samples.Role));", ...
                    "cohort(ismissing(cohort) | strlength(cohort) == 0) = ""calibration"";"];
            else
                lines(end+1) = "cohort = repmat(""calibration"", " + D + ".NumSamples, 1);";
            end
            if obj.TaskName == "classification"
                lines = [lines, "truth = string(" + D + ".classLabels());", ...
                    "diagnostics = table(ids, scan, cohort, cohort == ""calibration"", truth, string(predicted), ...", ...
                    "    truth == string(predicted), VariableNames=[""SampleID"" ""Occurrence"" ""Cohort"" ""Training"" ""Reference"" ""Predicted"" ""Correct""]);"];
            else
                r = string(obj.ResponseIndex);
                k = string(obj.OutputColumn);
                lines = [lines, ...
                    "diagnostics = table(ids, scan, cohort, cohort == ""calibration"", " + D + ".Y(:, " + r + ...
                        "), predicted(:, " + k + "), ...", ...
                    "    " + D + ".Y(:, " + r + ") - predicted(:, " + k + ...
                        "), VariableNames=[""SampleID"" ""Occurrence"" ""Cohort"" ""Training"" ""Reference"" ""Predicted"" ""Residual""]);"];
            end
            lines = [lines, "diagnostics.Properties.DimensionNames{1} = 'Sample';   % so that Row can be a variable", ...
                "diagnostics = addvars(diagnostics, (1:numel(ids)).', Before=1, NewVariableNames=""Row"");", ...
                "limits = [];"];
        end

        function lines = cvLines(obj, D)
            lines = "% Cross-validation: the unfitted model refitted in every training fold";
            calName = D;
            if ~all(obj.IsCal)
                calName = "cal";
                lines(end+1) = "cal = " + D + ".role(""calibration"");";
            end
            scoring = "rmse";
            if obj.TaskName == "classification"
                scoring = "accuracy";
                lines(end+1) = "y = string(" + calName + ".classLabels());";
            else
                lines(end+1) = "y = " + calName + ".Y(:, " + columnsText(obj.ModelColumns) + ");" + ...
                    "   % the responses the model was fitted on";
            end
            if isempty(obj.SplitsIn)
                lines(end+1) = "splits = " + obj.DefaultDesign.Call(calName + ".NumSamples", ...
                    calName + ".SampleID", "y") + ";";
            end
            if obj.TemplateText ~= ""
                lines(end+1) = "model = " + obj.TemplateText + ";";
            end
            lines(end+1) = "cv = patworks.modelSelection.crossValidate(model, " + calName + ...
                ", y, Splits=splits, Scoring=""" + scoring + """, NJobs=1);";
        end

        function lines = explainLines(obj, state, D, fittedName)
            explain = state.Explain;
            [groups, names] = obj.explainGroups(explain);
            parts = strings(1, numel(groups));
            for k = 1:numel(groups)
                parts(k) = lit(groups{k}(1)) + ":" + lit(groups{k}(end));
            end
            lines = ["% Explanations (patworks.explain) over " + numel(groups) + ...
                " contiguous axis groups", ...
                "meta = struct(""XAxis"", " + D + ".Axis);", ...
                "groups = {" + strjoin(parts, ", ") + "};", ...
                "groupNames = [""" + strjoin(names, """ """) + """];"];
            target = "";
            if obj.TaskName == "classification"
                target = ", ClassLabel=" + obj.classLiteral(state.ClassIndex);
            elseif obj.NumOutputs > 1
                target = ", Response=" + obj.OutputColumn;
            end
            if state.Importance
                referenceText = "diagnostics.Reference(importanceRows)";
                if obj.TaskName == "classification"
                    % The true labels in the type the model predicts.
                    lines(end+1) = "trueLabels = " + replace(obj.labelConversion(), "LABELS", ...
                        D + ".classLabels()") + ";   % as " + obj.predictedLabelClass() + ", the type predict returns";
                    referenceText = "trueLabels(importanceRows)";
                end
                [~, optimistic] = obj.importanceRows();
                if optimistic
                    % No held-out rows: the rows the model was fitted on, so
                    % the importance is optimistic; the result says so.
                    lines(end+1) = "importanceRows = find(diagnostics.Training);   % no held-out rows: training data, optimistic";
                elseif obj.TaskName == "classification"
                    labels = "diagnostics." + obj.labelColumn();
                    lines(end+1) = "importanceRows = find(~diagnostics.Training & ~ismissing(" + labels + ...
                        ") & strlength(" + labels + ") > 0);   % held-out rows with a label";
                else
                    lines(end+1) = "importanceRows = find(~diagnostics.Training & isfinite(diagnostics.Reference));   % held-out rows";
                end
                common = "VariableGroups=groups, VariableGroupNames=groupNames, NumRepeats=" + ...
                    explain.Repeats + ", Seed=" + explain.Seed + ", Metadata=meta, MaxEvaluations=" + ...
                    explain.MaxEvaluations;
                if obj.TaskName == "classification"
                    common = common + ", PredictionType=""labels""";   % accuracy of the labels
                else
                    common = common + target;
                end
                lines = [lines, "importance = patworks.explain.permutationImportance(" + fittedName + ...
                    ", " + D + ".X(importanceRows, :), " + referenceText + ", ...", ...
                    "    " + common + ");", ...
                    "importanceOn = " + quoted(obj.importanceOn()) + ";   % the rows it is computed on"];
            end
            if ~isempty(state.ShapleyRows)
                lines = [lines, ...
                    "calRows = find(diagnostics.Training);   % the background: calibration rows only", ...
                    "pick = randperm(RandStream(""mt19937ar"", ""Seed"", " + explain.Seed + "), numel(calRows), min(" + ...
                        explain.Background + ", numel(calRows)));", ...
                    "background = " + D + ".X(calRows(sort(pick)), :);", ...
                    "shapleyRows = [" + strjoin(string(state.ShapleyRows.'), "; ") + "];", ...
                    "shapley = cell(numel(shapleyRows), 1);", ...
                    "for k = 1:numel(shapleyRows)", ...
                    "    shapley{k} = patworks.explain.permutationShapley(" + fittedName + ", " + D + ...
                        ".X(shapleyRows(k), :), background, ...", ...
                    "        VariableGroups=groups, VariableGroupNames=groupNames, NumPermutations=" + ...
                        explain.Permutations + ", Seed=" + explain.Seed + ", ...", ...
                    "        Metadata=meta, MaxEvaluations=" + explain.MaxEvaluations + target + ");", ...
                    "end"];
            end
            if state.Effects
                column = obj.effectsColumn(explain);
                common = "Feature=" + column + ", Metadata=meta, MaxEvaluations=" + explain.MaxEvaluations + target;
                lines = [lines, ...
                    "% Partial dependence and ALE of column " + column + ", the middle of " + ...
                        obj.effectsIntervalName(explain) + ", over the calibration rows only", ...
                    "calRows = find(diagnostics.Training);", ...
                    "pdp = patworks.explain.partialDependence(" + fittedName + ", " + D + ...
                        ".X(calRows, :), NumGridPoints=" + explain.GridPoints + ", " + common + ");", ...
                    "ale = patworks.explain.accumulatedLocalEffects(" + fittedName + ", " + D + ...
                        ".X(calRows, :), NumBins=" + explain.Bins + ", " + common + ");"];
            end
        end

        function name = effectsIntervalName(obj, explain)
            [groups, names] = obj.explainGroups(explain);
            name = "interval " + min(explain.Interval, numel(groups)) + " (" + ...
                names(min(explain.Interval, numel(groups))) + ")";
        end

        function lines = flagLines(obj, state, ~)
            lines = "% Flagged samples: a proposal for patworks.app.Data, not applied";
            if isempty(obj.View.Table)
                lines(end+1) = "flags = table(zeros(0, 1), strings(0, 1), zeros(0, 1), strings(0, 1), strings(0, 1), " + ...
                    "DimensionNames=[""Sample"" ""Variables""], VariableNames=[""Row"" ""SampleID"" ""Occurrence"" ""Cohort"" ""Reason""]);";
            else
                rows = "[" + strjoin(string(state.FlagRows.'), "; ") + "]";
                if isempty(state.FlagRows)
                    rows = "zeros(0, 1)";
                end
                lines(end+1) = "flags = diagnostics(" + rows + ", [""Row"" ""SampleID"" ""Occurrence"" ""Cohort""]);";
                if ~isempty(obj.CurationIn)
                    name = obj.Cache.CodeData;
                    lines = [lines, ...
                        "% Row: row of the curated data; Occurrence: the scan of its SampleID in " + name + ...
                            " (as patworks.Curation counts it)", ...
                        "kept = find(curation.keepRows(" + name + "));   % the rows of " + name + " that were kept", ...
                        "originalIDs = string(" + name + ".SampleID);", ...
                        "originalScan = arrayfun(@(k) nnz(originalIDs(1:k) == originalIDs(k)), (1:numel(originalIDs)).');", ...
                        "flags.Occurrence = originalScan(kept(flags.Row));"];
                end
                if isempty(state.FlagReasons)
                    lines(end+1) = "flags.Reason = strings(0, 1);";
                else
                    lines(end+1) = "flags.Reason = [" + strjoin(quoted(state.FlagReasons.'), "; ") + "];";
                end
            end
            name = obj.Cache.CodeData;
            if isempty(obj.CurationIn)
                lines(end+1) = "proposal = patworks.Curation();";
            else
                lines(end+1) = "proposal = curation;";
            end
            if ~isempty(state.FlagRows)
                if isempty(obj.CurationIn)
                    lines(end+1) = "proposal = proposal.excludeRows(" + name + ", flags.Row, Reason=flags.Reason);";
                else
                    lines(end+1) = "proposal = proposal.excludeRows(" + name + ", kept(flags.Row), Reason=flags.Reason);";
                end
            end
        end

        function text = classLiteral(obj, index)
            value = obj.classLiteralValue(index);
            if isnumeric(value) || islogical(value)
                text = lit(double(value));
            else
                text = quoted(string(value));
            end
        end

        function value = classLiteralValue(obj, index)
            % The class label in the type the code writes it (a number or a string).
            raw = obj.ClassesRaw;
            if isnumeric(raw) || islogical(raw)
                value = double(raw(index));
            else
                value = obj.Classes(index);
            end
        end

        function model = bundledTemplate(~)
            C = patworks.app.internal.EstimatorCatalogue;
            entry = C.lookup("PLS", "regression");
            model = patworks.Pipeline({C.build(entry, 4, C.defaults(entry))});
        end

        function text = bundledText(~)
            C = patworks.app.internal.EstimatorCatalogue;
            entry = C.lookup("PLS", "regression");
            text = "patworks.Pipeline({" + C.constructorText(entry, "4", C.defaults(entry)) + "})";
        end

        % ---- text ---------------------------------------------------------

        function name = className(obj)
            name = string(regexprep(class(obj.Final), '^.*\.', ''));
        end

        function text = modelLabel(obj)
            name = obj.className();
            if obj.EntryName ~= ""
                name = obj.EntryName;
            end
            text = name;
            final = obj.Final;
            % The latent space named by its model: "PLS · 4 LV", "PCR · 5 PC".
            unit = "LV";
            if isa(final, 'patworks.regression.PCR')
                unit = "PC";
            end
            if isprop(final, 'XLoadings') && ~isempty(final.XLoadings) && ismatrix(final.XLoadings)
                text = text + " · " + size(final.XLoadings, 2) + " " + unit;
            elseif obj.triageKind() ~= "" && isprop(final, 'NumComponentsFitted') && final.NumComponentsFitted > 0
                text = text + " · " + final.NumComponentsFitted + " " + unit;
            end
        end

        function text = rowLabel(obj, row)
            text = obj.Keys.label(row);
            if ~obj.IsCal(row)
                text = text + " · " + obj.Cohort(row);
            end
        end

        function text = statisticsText(obj, row)
            % The reason box: the statistics of the row at this moment.
            T = obj.View.Table;
            if isempty(T)
                text = "flagged";
                return
            end
            if obj.TriageReason == ""
                % The statistics this model defines (sampleDiagnosticsSupport).
                parts = strings(1, 0);
                has = @(column) obj.columnReason(column) == "";
                if obj.triageKind() == "plsda"
                    parts(end+1) = sprintf('class %s, predicted %s', T.Class(row), T.PredictedClass(row));
                end
                if obj.triageKind() == "robustpls"
                    % The robust names (Hubert & Vanden Branden 2003): T2 and Q
                    % are the squared score and orthogonal distances.
                    L = obj.View.Limits;
                    parts(end+1) = sprintf('score distance %.3g (cutoff %.3g); orthogonal distance %.3g (cutoff %.3g)', ...
                        T.ScoreDistance(row), L.ScoreCutoff, T.OrthogonalDistance(row), L.OrthogonalCutoff);
                elseif has("Q") && has("T2")
                    parts(end+1) = sprintf('Q/Qlim %.3g; T2/T2lim %.3g', T.ReducedQ(row), T.ReducedT2(row));
                end
                if has("CooksDistance") && isfinite(T.CooksDistance(row))
                    parts(end+1) = sprintf('Cook''s %.3g (4/N %.3g)', T.CooksDistance(row), ...
                        obj.View.Limits.CooksDCutoff);
                elseif has("CooksDistance") && ~T.Training(row)
                    parts(end+1) = "Cook's not defined for new rows";
                elseif has("CooksDistance")
                    parts(end+1) = "Cook's undefined";
                end
                if has("StudentizedResidual")
                    parts(end+1) = sprintf('studentized %.3g', T.StudentizedResidual(row));
                end
                if ismember('StandardizedResidual', T.Properties.VariableNames)
                    parts(end+1) = sprintf('standardized %.3g', T.StandardizedResidual(row));
                end
                if obj.triageKind() == "kernelpls"
                    parts(end+1) = sprintf('leverage %.3g', T.Leverage(row));
                end
                text = strjoin(parts, "; ");
            elseif obj.TaskName == "classification"
                text = sprintf('class %s, predicted %s', T.Reference(row), T.Predicted(row));
            else
                text = sprintf('residual %.4g (reference %.4g, predicted %.4g)', T.Residual(row), ...
                    T.Reference(row), T.Predicted(row));
            end
            text = string(text);
        end

        function text = reasonText(obj)
            text = "";
            if obj.hasWindow() && isfield(obj.UI, 'Reason')
                text = string(obj.UI.Reason.Value);
            end
        end

        function text = parameterText(obj)
            % The fitted hyperparameters that exist as single values (nothing invented).
            final = obj.Final;
            names = ["NumComponents", "NumComponentsFitted", "Scale", "Kernel", "BoxConstraint", ...
                "Epsilon", "FittedEpsilon", "Gamma", "FittedKernelScale", "NumNeighbors", ...
                "Distance", "DistanceWeight", "NumTrees", "NumTreesFitted", "LearningRate", ...
                "MaxDepth", "MinLeafSize", "OOBError", "OOBR2", "SignalSD", "NoiseSD", "RMSELOO", ...
                "Alpha", "Confidence", "Rule", "LogMarginalLikelihood"];
            parts = strings(1, 0);
            for name = names
                if ~isprop(final, name)
                    continue
                end
                value = final.(name);
                if (isnumeric(value) || islogical(value)) && isscalar(value)
                    parts(end+1) = name + " " + string(sprintf('%.4g', double(value))); %#ok<AGROW>
                elseif isstring(value) && isscalar(value)
                    parts(end+1) = name + " " + value; %#ok<AGROW>
                end
            end
            if isprop(final, 'Models') && iscell(final.Models) && ~isempty(final.Models) && ...
                    isstruct(final.Models{1}) && isfield(final.Models{1}, 'SupportIndices')
                parts(end+1) = numel(final.Models{1}.SupportIndices) + " support vectors";
            end
            if isprop(final, 'BinaryModels') && ~isempty(final.BinaryModels)
                parts(end+1) = numel(final.BinaryModels) + " binary machines";
            end
            text = strjoin(parts, " · ");
            if text == ""
                text = "No single-valued hyperparameters on the fitted object.";
            end
        end

        function axes = residualAxes(obj)
            % "reference" (regression), "row", and every numeric Samples column.
            axes = "row";
            if obj.TaskName == "regression"
                axes = ["reference", "row"];
            end
            samples = obj.Data.Samples;
            for name = string(samples.Properties.VariableNames)
                if isnumeric(samples.(name)) && iscolumn(samples.(name))
                    axes(end+1) = name; %#ok<AGROW>
                end
            end
        end

        function value = member(~, value, allowed, what)
            value = string(value);
            if ~ismember(value, allowed)
                error('patworks:app:UnknownView', 'Unknown %s "%s". Choose one of: %s.', what, value, ...
                    strjoin(allowed, ", "));
            end
        end

        function endRun(obj)
            if isvalid(obj)
                obj.IsRunning = false;
                obj.CancelRequested = false;
            end
        end

        % ---- window -------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            side.RowHeight = {row, 'fit', heading, row, row, row, row, row, heading, 'fit', row, ...
                heading, 2 * T.RowHeight, row, '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};

            summary = obj.dataSummary();
            uilabel(side, 'Text', summary, 'Tooltip', summary, 'FontColor', T.MutedText, 'Tag', 'Summary');
            obj.UI.Model = uilabel(side, 'Text', '', 'WordWrap', 'on', 'FontColor', T.Text, ...
                'Tag', 'ModelText', 'VerticalAlignment', 'top');

            T.heading(side, 'Views');
            obj.UI.Map = uidropdown(labelled(side, 'Sample map'), 'Tag', 'MapKind', ...
                'Items', cellstr(obj.MapLabels), 'ItemsData', cellstr(obj.MapKinds), ...
                'Tooltip', 'Upper left: a map of the samples (a map this model lacks says why)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showMap(source.Value)));
            predictionRow = uigridlayout(side, [1 3], 'ColumnWidth', {120, '1x', 'fit'}, plain{:});
            uilabel(predictionRow, 'Text', 'Predictions', 'FontColor', T.Text);
            obj.UI.Predictions = uidropdown(predictionRow, 'Tag', 'PredictionKind', ...
                'Items', {'Predicted vs reference', 'Residuals'}, 'ItemsData', {'predicted', 'residuals'}, ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showPredictions(source.Value)));
            obj.UI.UseCV = uicheckbox(predictionRow, 'Text', 'CV', 'Tag', 'UseCV', ...
                'Tooltip', 'Cross-validated predictions of the calibration rows (Run cross-validation first)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.useCrossValidated(source.Value)));
            axes = obj.residualAxes();
            obj.UI.ResidualAxis = uidropdown(labelled(side, 'Against'), 'Tag', 'ResidualAxis', ...
                'Items', cellstr(axes), 'ItemsData', cellstr(axes), ...
                'Tooltip', 'x of the residuals (and class scores): reference, row or a sample column', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.residualsAgainst(source.Value)));
            drillRow = uigridlayout(side, [1 3], 'ColumnWidth', {120, '1x', 52}, plain{:});
            uilabel(drillRow, 'Text', 'Lower plot', 'FontColor', T.Text);
            obj.UI.Drill = uidropdown(drillRow, 'Tag', 'DrillKind', ...
                'Items', cellstr(obj.DrillLabels), 'ItemsData', cellstr(obj.DrillKinds), ...
                'Tooltip', 'Lower plot over the axis (← →)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showDrill(source.Value)));
            obj.UI.Component = uispinner(drillRow, 'Tag', 'Component', 'Limits', [1 max(2, obj.numComponents())], ...
                'Step', 1, 'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d', 'Value', 1, ...
                'Tooltip', 'Component of the inner relation, loadings and scores', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setComponent(source.Value)));
            if obj.TaskName == "classification"
                obj.UI.Class = uidropdown(labelled(side, 'Class'), 'Tag', 'ClassLabel', ...
                    'Items', cellstr(obj.Classes), 'ItemsData', cellstr(obj.Classes), ...
                    'Tooltip', 'The class whose score is shown and explained (ClassLabel=)', ...
                    'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setClass(source.Value)));
            else
                obj.UI.Method = uidropdown(labelled(side, 'Cook''s distance'), 'Tag', 'Method', ...
                    'Items', {'Conditional (fast)', 'Refit (slow)'}, 'ItemsData', {'conditional', 'refit'}, ...
                    'Tooltip', 'Cook''s distance of sampleDiagnostics', ...
                    'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setMethod(source.Value)));
            end

            T.heading(side, 'Explain (on Compute only)');
            obj.Form = patworks.app.internal.SettingsForm(side, ...
                Callback=@(name, value) obj.guarded(@() obj.onExplainEdited(name, value)), EmptyText="");
            obj.own(obj.Form);
            computeRow = uigridlayout(side, [1 5], 'ColumnWidth', {'1x', '1x', '1x', '1x', '1x'}, plain{:});
            obj.UI.CV = uibutton(computeRow, 'Text', 'CV', 'Tag', 'RunCV', ...
                'Tooltip', 'Run cross-validation (R)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.runCrossValidation()));
            obj.UI.Importance = uibutton(computeRow, 'Text', 'Importance', 'Tag', 'ComputeImportance', ...
                'Tooltip', 'Permutation importance of the groups (I)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.computeImportance()));
            obj.UI.Shapley = uibutton(computeRow, 'Text', 'Shapley', 'Tag', 'ComputeShapley', ...
                'Tooltip', 'Shapley values of the selected sample (S); Esc stops', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onShapleyPressed()));
            obj.UI.Pdp = uibutton(computeRow, 'Text', 'Effects', 'Tag', 'ComputeEffects', ...
                'Tooltip', 'Partial dependence and ALE of the interval Interval, calibration rows (E)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.computeEffects()));
            uibutton(computeRow, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Every point visible again (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));

            T.heading(side, 'Sample (flag: a proposal, never applied)');
            obj.UI.SampleText = uilabel(side, 'Text', 'No sample selected', 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'SampleText', 'VerticalAlignment', 'top');
            flagRow = uigridlayout(side, [1 3], 'ColumnWidth', {'1x', 48, 60}, plain{:});
            obj.UI.Reason = uieditfield(flagRow, 'text', 'Tag', 'Reason', 'Value', '', ...
                'Tooltip', 'Why the selected sample is flagged (filled with its statistics; edit it)');
            obj.UI.Flag = uibutton(flagRow, 'Text', 'Flag', 'Tag', 'Flag', ...
                'Tooltip', 'Flag the selected sample with this reason (F)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.flag(obj.State.Selected, obj.reasonText())));
            obj.UI.Unflag = uibutton(flagRow, 'Text', 'Unflag', 'Tag', 'Unflag', ...
                'Tooltip', 'Take the flag of the selected sample back (U, Delete)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.unflag(obj.State.Selected)));
            obj.UI.FlagList = uilistbox(side, 'Tag', 'FlagList', 'Items', {}, ...
                'Tooltip', 'The flagged samples and their reasons (result(app).Flags)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onFlagListPicked(source.Value)));

            obj.buildPlots();
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            area = obj.Layout.Plots;
            area.RowHeight = {'1x', 150};
            area.ColumnWidth = {'1x'};
            holder = uipanel(area, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'PlotArea');
            layout = tiledlayout(holder, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Layout.Stack = layout;
            obj.Views.Map = patworks.app.internal.ScatterView(nexttile(layout, 1), Title="Sample map", ...
                Tag="MapPlot", MaxLabels=1, FixedHeader=true);
            obj.Views.Predictions = patworks.app.internal.ScatterView(nexttile(layout, 2), ...
                Title="Predictions", Tag="PredictionPlot", MaxLabels=1, FixedHeader=true);
            obj.Axes.Map = obj.Views.Map.Axes;
            obj.Axes.Predictions = obj.Views.Predictions.Axes;
            for view = [obj.Views.Map, obj.Views.Predictions]
                obj.own(view);
                view.ResetFcn = @() obj.guarded(@() obj.resetView());
            end
            obj.own(listener(obj.Views.Map, 'PointsClicked', ...
                @(~, data) obj.guarded(@() obj.onPointsClicked(data, "Map"))));
            obj.own(listener(obj.Views.Predictions, 'PointsClicked', ...
                @(~, data) obj.guarded(@() obj.onPointsClicked(data, "Predictions"))));
            obj.Graphics = buildDrill(nexttile(layout, 3, [1 2]), @() obj.guarded(@() obj.resetView()));
            obj.Axes.Drill = obj.Graphics.Axes;
            holder.Layout.Row = 1;
            obj.UI.Table = uitable(area, 'Tag', 'SampleTable', 'RowName', {}, 'SelectionType', 'row', ...
                'Multiselect', 'off', 'FontSize', T.StatusFontSize, ...
                'CellSelectionCallback', @(~, event) obj.guarded(@() obj.onTablePicked(event)));
            obj.UI.Table.Layout.Row = 2;
        end

        function syncControls(obj)
            modelText = char(obj.modelLabel() + newline + obj.parameterText());
            if ~strcmp(obj.UI.Model.Text, modelText)
                obj.UI.Model.Text = modelText;
            end
            setValue(obj.UI.Map, obj.MapKind);
            if obj.TaskName == "classification"
                set(obj.UI.Predictions, 'Items', {'Class score'}, 'ItemsData', {'score'}, 'Value', 'score');
                setValue(obj.UI.Class, obj.Classes(obj.State.ClassIndex));
            else
                setValue(obj.UI.Predictions, obj.PredictionKind);
                setValue(obj.UI.Method, obj.State.Method);
                obj.UI.Method.Enable = matlab.lang.OnOffSwitchState(obj.Available.cooks == "" && ~obj.IsRunning);
            end
            obj.UI.UseCV.Value = obj.UseCV;
            obj.UI.UseCV.Enable = matlab.lang.OnOffSwitchState(~isempty(obj.CVResult) && ...
                obj.TaskName == "regression");
            if obj.TaskName == "classification"
                obj.UI.UseCV.Tooltip = char(obj.cvToggleReason());
            end
            setValue(obj.UI.ResidualAxis, obj.ResidualAxis);
            setValue(obj.UI.Drill, obj.DrillKind);
            if obj.UI.Component.Value ~= obj.Component
                obj.UI.Component.Value = obj.Component;
            end
            obj.Form.show("explain", obj.explainSpecs(), obj.State.Explain);
            cvTip = "Run cross-validation (R)";
            if obj.TemplateReason ~= ""
                cvTip = obj.TemplateReason;
            end
            set(obj.UI.CV, 'Enable', matlab.lang.OnOffSwitchState(obj.TemplateReason == "" && ~obj.IsRunning), ...
                'Tooltip', char(cvTip));
            for name = ["importance", "shapley", "pdp"]
                button = obj.UI.(upper(extractBefore(name, 2)) + extractAfter(name, 1));
                button.Enable = matlab.lang.OnOffSwitchState(obj.Available.(name) == "");
                if obj.Available.(name) ~= ""
                    button.Tooltip = char(obj.Available.(name));
                end
            end
            if obj.IsRunning
                obj.UI.Shapley.Text = 'Stop';
            else
                obj.UI.Shapley.Text = 'Shapley';
            end
            row = obj.State.Selected;
            if row > 0
                text = obj.rowLabel(row) + newline + obj.statisticsText(row);
                at = find(obj.State.FlagRows == row, 1);
                if ~isempty(at)
                    text = text + newline + "Flagged: " + obj.State.FlagReasons(at);
                    reason = obj.State.FlagReasons(at);
                else
                    reason = obj.statisticsText(row);
                end
                if ~isfield(obj.Drawn, 'ReasonRow') || obj.Drawn.ReasonRow ~= row
                    obj.UI.Reason.Value = char(reason);
                    obj.Drawn.ReasonRow = row;
                end
            else
                text = "No sample selected: click a point or a table row (↑ ↓)";
                obj.Drawn.ReasonRow = 0;
            end
            obj.UI.SampleText.Text = char(text);
            obj.UI.SampleText.Tooltip = char(text);
            canFlag = row > 0 && ~isempty(obj.View.Table);
            obj.UI.Flag.Enable = matlab.lang.OnOffSwitchState(canFlag);
            obj.UI.Unflag.Enable = matlab.lang.OnOffSwitchState(row > 0 && any(obj.State.FlagRows == row));
            flags = obj.State.FlagRows;
            items = cellstr(obj.Keys.label(flags) + " — " + obj.State.FlagReasons);
            if isempty(flags)
                items = {};
            end
            items = reshape(items, 1, []);
            if ~isequal(reshape(obj.UI.FlagList.Items, 1, []), items)
                set(obj.UI.FlagList, 'Items', items, 'ItemsData', num2cell(flags.'));
            end
        end

        function specs = explainSpecs(obj)
            groupChoices = "intervals";
            if ~isempty(obj.RangeGroups)
                groupChoices = ["intervals", "ranges"];
            end
            p = obj.Data.NumVariables;
            cal = nnz(obj.IsCal);
            specs = [ ...
                spec("GroupBy", "choice", [0 0], groupChoices), ...
                spec("Intervals", "integer", [min(2, p) min(32, p)]), ...
                spec("Background", "integer", [min(2, cal) min(64, cal)]), ...
                spec("Permutations", "integer", [1 512]), ...
                spec("Repeats", "integer", [1 100]), ...
                spec("Seed", "integer", [0 4294967295]), ...
                spec("MaxEvaluations", "integer", [1000 1e8]), ...
                spec("Interval", "integer", [1 max(1, obj.groupCount(obj.State.Explain))]), ...
                spec("GridPoints", "integer", [2 128]), ...
                spec("Bins", "integer", [1 128])];
        end

        % ---- drawing ------------------------------------------------------

        function drawMap(obj)
            view = obj.Views.Map;
            kind = obj.MapKind;
            reason = obj.Available.(kind);
            key = kind + "|" + obj.State.Method + "|" + obj.Component + "|" + obj.State.ClassIndex;
            if kind == "neighbors"
                key = key + "|" + obj.State.Selected + "|" + obj.predictionKey();
            end
            mapTitle = obj.MapLabels(obj.MapKinds == kind);
            if kind == "williams" && obj.triageKind() == "robustpls"
                mapTitle = "Robust outlier map";
            end
            view.setTitle(mapTitle);
            if reason ~= ""
                view.setPrompt(reason);
                view.setInfo(" ");
                obj.Drawn.Map = "";
                view.highlight(zeros(1, 0));
                return
            end
            view.setPrompt("");
            if key ~= obj.Drawn.Map
                try
                    [x, y, rows, labels, limits] = obj.mapData(kind);
                catch problem
                    view.setPrompt("Not available: " + string(problem.message));
                    obj.Drawn.Map = "";
                    return
                end
                view.holdLegend(true);
                cleanup = onCleanup(@() releaseLegend(view));
                obj.Drawn.MapRows = rows;
                view.setPoints(x, y, obj.Cohort(rows), obj.Keys.label(rows));
                view.setColors(limits.Colors);
                view.setKeys(limits.KeyNames, limits.KeyColors);
                view.setLimitLines(limits.X, limits.Y, limits.Name);
                curveName = limits.CurveName;
                if curveName == ""
                    curveName = limits.Name;   % one legend entry names the limits
                end
                view.setLimitCurve(limits.CurveX, limits.CurveY, curveName);
                view.setZeroLines(limits.Zero, "y");
                obj.Axes.Map.XLabel.String = labels(1);
                obj.Axes.Map.YLabel.String = labels(2);
                view.setInfo(labels(3));
                view.resetView();
                obj.Drawn.Map = key;
                clear cleanup
            end
            obj.highlightIn(view, obj.Drawn.MapRows);
        end

        function [x, y, rows, labels, aids] = mapData(obj, kind)
            % Points, axis labels and limit aids of a sample map.
            n = numel(obj.IsCal);
            rows = (1:n).';
            aids = struct('X', NaN, 'Y', NaN, 'Name', "", 'CurveX', [], 'CurveY', [], 'CurveName', "", ...
                'Zero', false, 'Colors', [], 'KeyNames', strings(0, 1), 'KeyColors', zeros(0, 3));
            T = obj.View.Table;
            L = obj.View.Limits;
            label = obj.modelLabel();
            calRows = find(obj.IsCal);
            switch kind
                case "williams"
                    if obj.triageKind() == "robustpls"
                        [x, y, labels, aids] = obj.robustOutlierMap(T, L, aids);
                        x = double(x(:));
                        y = double(y(:));
                        return
                    end
                    x = T.Leverage;
                    y = T.StudentizedResidual;
                    top = max([x; 0]) * 1.05;
                    aids.CurveX = [0 top NaN 0 top];
                    aids.CurveY = [2 2 NaN -2 -2];
                    aids.CurveName = "|studentized| = 2";
                    aids.Zero = true;
                    labels = [label + " leverage", "Studentized residual", ...
                        "Williams plot · limits are aids, nothing is flagged for you"];
                case "t2q"
                    x = T.T2;
                    y = T.Q;
                    % Each cohort against its own T² limit (as ReducedT2): the
                    % exact calibration limit for the training rows and the
                    % prediction limit for new rows (Tracy, Young & Mason
                    % 1992). Both are drawn (the second as the curve) and named.
                    calLimit = L.T2CalibrationLimit;
                    newLimit = NaN;
                    if any(~T.Training)
                        newLimit = L.T2PredictionLimit;
                    end
                    aids.X = calLimit;
                    aids.Y = L.QCritical;
                    aids.Name = sprintf('%g %% limits (T² of the calibration rows, Q)', 100 * L.Confidence);
                    if isfinite(newLimit) && abs(newLimit - calLimit) > 1e-9 * max(abs(calLimit), realmin)
                        top = max([y; L.QCritical; 0]) * 1.05;
                        aids.CurveX = [newLimit newLimit];
                        aids.CurveY = [0 top];
                        aids.CurveName = sprintf(['%g %% limits: T² %.3g for calibration rows, %.3g ' ...
                            '(prediction) for new rows; Q %.3g'], 100 * L.Confidence, calLimit, newLimit, ...
                            L.QCritical);
                    end
                    labels = [label + " T²", label + " Q", "Hotelling T² against Q of this model"];
                    if obj.triageKind() == "robustpls"
                        labels = [label + " T² (squared robust score distance)", ...
                            label + " Q (squared orthogonal distance)", ...
                            "Robust distances of RSIMPLS (Hubert & Vanden Branden 2003) and their cutoffs"];
                    elseif obj.triageKind() == "plsda"
                        labels(3) = "Hotelling T² against Q of the PLS-DA latent space";
                    end
                case "cooks"
                    % Cook's distance is a deletion statistic of the
                    % calibration rows only; a row outside the fit has none
                    % (NaN; it is triaged on the prediction-form
                    % |studentized| > 2 instead). Such rows stay on the map,
                    % on the axis in grey and keyed "not applicable", so no
                    % sample is dropped and none reads as a Cook's value.
                    x = T.Row;
                    y = T.CooksDistance;
                    missing = ~isfinite(y);
                    y(missing) = 0;
                    aids.Y = L.CooksDCutoff;
                    aids.Name = "4/N";
                    info = "Cook's distance: calibration rows only";
                    newRows = nnz(missing & ~T.Training);
                    undefined = nnz(missing & T.Training);
                    if newRows > 0
                        info = info + " · " + newRows + " new rows not applicable (grey; triaged on " + ...
                            "prediction-form |studentized| > 2)";
                    end
                    if undefined > 0
                        info = info + " · undefined for " + undefined + " calibration row(s) (grey)";
                    end
                    if any(missing)
                        accent = patworks.app.internal.AppTheme.Accent;
                        grey = [0.75 0.77 0.8];
                        aids.Colors = repmat(accent, n, 1);
                        aids.Colors(missing, :) = repmat(grey, nnz(missing), 1);
                        aids.KeyNames = ["Cook's distance"; "Not applicable (no Cook's distance)"];
                        aids.KeyColors = [accent; grey];
                    end
                    labels = ["Row of the data", "Cook's distance (" + L.Method + ")", info];
                case "scores"
                    scores = obj.cached('Scores', @() obj.Final.transform(obj.modelInput().X));
                    a = min(obj.Component, size(scores, 2));
                    if size(scores, 2) >= 2
                        b = a + 1;
                        if b > size(scores, 2)
                            b = a - 1;
                        end
                        x = scores(:, a);
                        y = scores(:, b);
                        labels = [label + " scores " + a, label + " scores " + b, ...
                            "Latent scores of the fitted object (transform); test rows projected"];
                    else
                        x = rows;
                        y = scores(:, 1);
                        labels = ["Row of the data", label + " scores 1", "Latent scores of the fitted object"];
                    end
                    aids.Zero = true;
                case "simca"
                    info = obj.cached('Simca', @() obj.Final.diagnostics(obj.modelInput().X));
                    c = obj.State.ClassIndex;
                    x = info.ReducedT2(:, c);
                    y = info.ReducedQ(:, c);
                    aids.X = 1;
                    aids.Y = 1;
                    aids.Name = "Class limits (" + obj.Final.Rule + " rule)";
                    labels = ["T² / T²lim of " + obj.Classes(c), "Q / Qlim of " + obj.Classes(c), ...
                        sprintf('SIMCA class model %s: %d components · T²lim %.3g · Qlim %.3g', ...
                        obj.Classes(c), obj.Final.ClassModels{c}.NumComponents, info.T2Limits(c), info.QLimits(c))];
                    [aids.Colors, aids.KeyNames, aids.KeyColors] = obj.classColors(c);
                case "alphas"
                    [values, support, text] = obj.dualCoefficients();
                    rows = calRows;
                    x = rows;
                    y = values;
                    labels = ["Row of the data (calibration)", text, ...
                        nnz(support) + " of " + numel(support) + " calibration rows are support vectors"];
                    grey = [0.75 0.77 0.8];
                    accent = patworks.app.internal.AppTheme.Accent;
                    aids.Colors = repmat(grey, numel(rows), 1);
                    aids.Colors(support, :) = repmat(accent, nnz(support), 1);
                    aids.KeyNames = ["Support vector"; "Not a support vector"];
                    aids.KeyColors = [accent; grey];
                    aids.Zero = true;
                case "weights"
                    rows = calRows;
                    x = rows;
                    y = reshape(obj.Final.TrainingWeights, [], 1);
                    labels = ["Row of the data (calibration)", "Robust weight", ...
                        "Weights of the robust fit: low weights were down-weighted"];
                otherwise   % neighbors
                    [x, y, xLabel, yLabel] = obj.predictionData();
                    labels = [xLabel, yLabel, "Select a sample to see its " + obj.Final.NumNeighbors + ...
                        " calibration neighbours"];
                    grey = [0.75 0.77 0.8];
                    accent = patworks.app.internal.AppTheme.Accent;
                    aids.Colors = repmat(grey, n, 1);
                    row = obj.State.Selected;
                    if row > 0
                        index = obj.Final.findNeighbors(obj.modelInput().X(row, :));
                        neighbours = calRows(index(:));
                        aids.Colors(neighbours, :) = repmat(accent, numel(neighbours), 1);
                        labels(3) = "The " + numel(neighbours) + " calibration neighbours of " + obj.Keys.label(row);
                    end
                    aids.KeyNames = ["Neighbour"; "Other"];
                    aids.KeyColors = [accent; grey];
            end
            x = double(x(:));
            y = double(y(:));
        end

        function [x, y, labels, aids] = robustOutlierMap(obj, T, L, aids)
            % The outlier map of Hubert & Vanden Branden (2003): robust
            % score distance against standardized residual with their
            % cutoffs; the points coloured by the archetype of each row
            % (regular, vertical outlier, good and bad leverage point, as
            % sampleDiagnostics names them).
            x = T.ScoreDistance;
            y = T.StandardizedResidual;
            cut = L.StandardizedResidualCutoff;
            top = max([x; L.ScoreCutoff; 0]) * 1.05;
            aids.X = L.ScoreCutoff;
            aids.Y = cut;
            aids.CurveX = [0 top];
            aids.CurveY = [-cut -cut];
            aids.CurveName = sprintf('%g %% cutoffs: score distance %.3g, |standardized residual| %.3g', ...
                100 * L.Confidence, L.ScoreCutoff, cut);
            aids.Zero = true;
            [names, ~, code] = unique(string(T.Archetype), 'stable');
            palette = [0.6 0.63 0.68; 0.3059 0.4745 0.6549; 0.9490 0.5569 0.1686; ...
                0.8824 0.3412 0.3490; 0.3490 0.6314 0.3098; 0.6902 0.4784 0.6314];
            colors = palette(mod((1:numel(names)) - 1, size(palette, 1)) + 1, :);
            aids.Colors = colors(code, :);
            % The region names of the outlier maps (the orthogonal outlier is
            % the "spectral-residual" archetype of sampleDiagnostics).
            known = ["inlier", "vertical-outlier", "good-leverage", "bad-leverage", "spectral-residual"];
            shown = ["Regular", "Vertical outlier", "Good leverage point", "Bad leverage point", ...
                "Orthogonal outlier"];
            aids.KeyNames = upper(extractBefore(replace(names, "-", " "), 2)) + ...
                extractAfter(replace(names, "-", " "), 1);
            [isKnown, at] = ismember(names, known);
            aids.KeyNames(isKnown) = shown(at(isKnown));
            aids.KeyColors = colors;
            labels = [obj.modelLabel() + " robust score distance", "Standardized residual", ...
                "Robust outlier map (Hubert & Vanden Branden 2003): regular · vertical outliers " + ...
                "(|residual| above, score distance below) · good leverage (score distance above, " + ...
                "residual and orthogonal distance below) · bad leverage (both above) · orthogonal " + ...
                "outliers (orthogonal distance above, residual below)"];
        end

        function [values, support, text] = dualCoefficients(obj)
            % Per calibration row: the dual coefficient (or, for SVM-DA, in
            % how many binary machines it is a support vector).
            final = obj.Final;
            count = nnz(obj.IsCal);
            if isprop(final, 'Alpha') && size(final.Alpha, 1) == count
                values = final.Alpha(:, min(obj.OutputColumn, size(final.Alpha, 2)));
                support = values ~= 0;
                text = "Dual coefficient α (LS-SVM: every row)";
            elseif isprop(final, 'Models')
                model = final.Models{min(obj.OutputColumn, numel(final.Models))};
                values = zeros(count, 1);
                values(model.SupportIndices) = model.Coefficients;
                support = values ~= 0;
                text = "Dual coefficient α − α*";
            else
                [~, codes] = ismember(obj.Truth(obj.IsCal), obj.Classes);
                values = zeros(count, 1);
                for pair = 1:numel(final.BinaryModels)
                    members = find(codes == final.ClassPairs(pair, 1) | codes == final.ClassPairs(pair, 2));
                    used = final.BinaryModels{pair}.SupportIndices;
                    values(members(used)) = values(members(used)) + 1;
                end
                support = values > 0;
                text = "Machines in which the row is a support vector";
            end
            values = reshape(double(values), [], 1);
            support = reshape(support, [], 1);
        end

        function key = predictionKey(obj)
            key = obj.PredictionKind + "|" + obj.ResidualAxis + "|" + obj.UseCV + "|" + obj.State.ClassIndex;
        end

        function [x, y, xLabel, yLabel, info] = predictionData(obj)
            % The predictions plot: predicted vs reference, residuals, or a class score.
            T = obj.View.Table;
            n = numel(obj.IsCal);
            info = "Calibration: fitted";
            if obj.TaskName == "classification"
                [y, yLabel, info] = obj.classScores();
            else
                predicted = T.Predicted;
                if obj.UseCV && ~isempty(obj.CVResult) && ~isempty(obj.CVResult.OutOfFoldPredictions)
                    predicted(obj.IsCal) = obj.CVResult.OutOfFoldPredictions(:, min(end, obj.OutputColumn));
                    info = "Calibration: cross-validated";
                end
                if obj.PredictionKind == "predicted"
                    x = T.Reference;
                    y = predicted;
                    xLabel = "Reference";
                    yLabel = "Predicted";
                    return
                end
                y = T.Reference - predicted;
                yLabel = "Reference − predicted";
            end
            switch obj.ResidualAxis
                case "reference"
                    x = T.Reference;
                    xLabel = "Reference";
                case "row"
                    x = (1:n).';
                    xLabel = "Row of the data";
                otherwise
                    x = double(obj.Data.Samples.(obj.ResidualAxis));
                    xLabel = obj.ResidualAxis;
            end
        end

        function [scores, label, info] = classScores(obj)
            % The score of the chosen class for every row (the explained number).
            c = obj.State.ClassIndex;
            name = sprintf('ClassScore%d', c);
            info = "";
            if obj.Available.shapley == ""
                gateway = patworks.explain.PredictionGateway(obj.Fitted, Metadata=obj.Meta, ...
                    ClassLabel=obj.classLiteralValue(c));
                scores = obj.cached(name, @() predict(gateway, obj.Data.X));
                label = "Score of " + obj.Classes(c);
                info = gateway.ScoreDefinition;
            else
                scores = nan(numel(obj.IsCal), 1);
                label = "Score of " + obj.Classes(c);
                info = obj.Available.shapley;
            end
            scores = double(scores(:));
        end

        function drawPredictions(obj)
            view = obj.Views.Predictions;
            key = obj.predictionKey();
            if key ~= obj.Drawn.Predictions
                view.holdLegend(true);
                cleanup = onCleanup(@() releaseLegend(view));
                [x, y, xLabel, yLabel, info] = obj.predictionData();
                view.setPoints(x, y, obj.Cohort, obj.Keys.label((1:numel(x)).'));
                if obj.TaskName == "classification"
                    [colors, names, keyColors] = obj.classColors(obj.State.ClassIndex);
                    view.setColors(colors);
                    view.setKeys(names, keyColors);
                    view.setTitle("Class score · " + obj.Classes(obj.State.ClassIndex));
                    view.setDiagonal(false);
                    view.setZeroLines(true, "y");
                elseif obj.PredictionKind == "predicted"
                    view.setTitle("Predicted vs reference");
                    view.setDiagonal(true);
                    view.setZeroLines(false);
                else
                    view.setTitle("Residuals");
                    view.setDiagonal(false);
                    view.setZeroLines(true, "y");
                end
                obj.Axes.Predictions.XLabel.String = xLabel;
                obj.Axes.Predictions.YLabel.String = yLabel;
                if strlength(info) == 0
                    info = " ";
                end
                view.setInfo(info);
                view.resetView();
                obj.Drawn.Predictions = key;
                clear cleanup
            end
            obj.highlightIn(view, (1:numel(obj.IsCal)).');
        end

        function [colors, names, keyColors] = classColors(obj, c)
            % Members of class C in blue, the other rows grey.
            accent = patworks.app.internal.AppTheme.Accent;
            grey = [0.75 0.77 0.8];
            member = obj.Truth == obj.Classes(c);
            colors = repmat(grey, numel(member), 1);
            colors(member, :) = repmat(accent, nnz(member), 1);
            names = ["Class " + obj.Classes(c); "Other classes"];
            keyColors = [accent; grey];
        end

        function highlightIn(obj, view, rows)
            row = obj.State.Selected;
            at = zeros(1, 0);
            if row > 0
                at = reshape(find(rows == row, 1), 1, []);
            end
            if ~isequal(view.Highlighted, at)
                view.highlight(at);
            end
        end

        function drawDrill(obj)
            g = obj.Graphics;
            kind = obj.DrillKind;
            row = obj.State.Selected;
            reason = obj.Available.(kind);
            key = kind + "|" + row + "|" + obj.Component + "|" + obj.State.ClassIndex + "|" + ...
                string(obj.importanceKey(obj.State)) + "|" + obj.State.Importance + "|" + ...
                string(obj.effectsKey(obj.State)) + "|" + obj.State.Effects + "|" + ...
                strjoin(string(obj.State.ShapleyRows.'), ",");
            if key == obj.Drawn.Drill
                return
            end
            obj.Drawn.Drill = key;
            clearDrill(g);
            ax = g.Axes;
            g.Header.setTitle(obj.DrillLabels(obj.DrillKinds == kind));
            g.Header.setInfo(" ");
            if reason == ""
                try
                    reason = obj.fillDrill(kind, row);
                catch problem
                    reason = "Not available: " + string(problem.message);
                end
            end
            if reason ~= ""
                clearDrill(g);
                g.Prompt.String = reason;
                g.Prompt.Visible = 'on';
                g.Header.setInfo(' ');
            end
            visible = [g.Band, g.Mean, g.Main, g.Second, g.Points, g.Ring, g.Limit];
            shown = visible(arrayfun(@(h) ~all(isnan(h.YData)), visible) & ...
                arrayfun(@(h) strlength(string(h.DisplayName)) > 0, visible));
            if isempty(shown)
                g.Legend.Visible = 'off';
            else
                lgd = legend(ax, shown, arrayfun(@(h) char(h.DisplayName), shown, 'UniformOutput', false), ...
                    'Location', 'northeast', 'Box', 'off', 'AutoUpdate', 'off');
                lgd.Visible = 'on';
                obj.Graphics.Legend = lgd;
            end
            set(ax, 'XLimMode', 'auto', 'YLimMode', 'auto');
        end

        function reason = fillDrill(obj, kind, row)
            % Draw one lower plot; return why it cannot be drawn ("" when drawn).
            g = obj.Graphics;
            ax = g.Axes;
            reason = "";
            needRow = ["qcontrib", "t2contrib", "lvpath"];
            if ismember(kind, needRow) && row == 0
                reason = "Select a sample (click a point, a table row, or ↑ ↓) to see its " + ...
                    lower(obj.DrillLabels(obj.DrillKinds == kind)) + ".";
                return
            end
            label = obj.modelLabel();
            switch kind
                case {"qcontrib", "t2contrib"}
                    reference = obj.IsCal;
                    bandName = 'Calibration range (|max|)';
                    if obj.isSimca()
                        % The PCA of the selected class (Class=), against its calibration members.
                        c = obj.State.ClassIndex;
                        contributions = obj.cached(sprintf('Contributions%d', c), @() ...
                            patworks.diagnostics.modelContributions(obj.Fitted, obj.Data.X, ...
                            Metadata=obj.Meta, Class=obj.classLiteralValue(c)));
                        reference = obj.IsCal & obj.Truth == obj.Classes(c);
                        bandName = char("Calibration rows of " + obj.Classes(c) + " (|max|)");
                        label = "SIMCA class model " + obj.Classes(c);
                    else
                        contributions = obj.cached('Contributions', @() ...
                            patworks.diagnostics.modelContributions(obj.Fitted, obj.Data.X, Metadata=obj.Meta));
                    end
                    if kind == "qcontrib"
                        values = contributions.QAmplitude;
                        name = "Q";
                    else
                        values = contributions.T2Amplitude;
                        name = "T²";
                        if ~obj.isSimca()
                            % modelContributions splits the T² of N-divisor
                            % score variances; the table and the T² map use
                            % N-1 variances (one T² definition): scaled so
                            % the squares sum to the T² shown.
                            n = size(obj.Final.XScores, 1);
                            values = values * sqrt((n - 1) / n);
                        end
                    end
                    calibration = values(reference, :);
                    band = max(abs(calibration), [], 1);
                    set(g.Band, 'XData', [contributions.Axis, NaN, contributions.Axis], ...
                        'YData', [band, NaN, -band], 'DisplayName', bandName);
                    set(g.Main, 'XData', contributions.Axis, 'YData', values(row, :), ...
                        'DisplayName', char(obj.Keys.label(row)));
                    g.Zero.Visible = 'on';
                    ax.XLabel.String = obj.axisLabel(true);
                    ax.YLabel.String = name + " amplitude (squared and summed: the " + name + " of the table)";
                    g.Header.setInfo(label + " · " + name + " contributions of " + obj.rowLabel(row) + ...
                        " (patworks.diagnostics.modelContributions)");
                case "lvpath"
                    path = obj.cached('LVPath', @() obj.latentPath());
                    [q, t2] = pathOf(path, obj.IsCal, row);
                    set(g.Main, 'XData', path.Components, 'YData', q ./ path.QLimit, 'Marker', 'o', ...
                        'DisplayName', 'Q / Q limit');
                    set(g.Second, 'XData', path.Components, 'YData', t2 ./ path.T2Limit, 'Marker', 's', ...
                        'DisplayName', 'T² / T² limit');
                    set(g.Limit, 'XData', [path.Components(1) path.Components(end)], 'YData', [1 1], ...
                        'DisplayName', sprintf('%g %% calibration percentile', 100 * obj.Confidence));
                    ax.XLabel.String = "Number of components";
                    ax.YLabel.String = "Value / limit";
                    g.Header.setInfo(obj.rowLabel(row) + " with 1 to " + path.Components(end) + ...
                        " components (patworks.diagnostics.latentDiagnostics)");
                case "inner"
                    inner = obj.cached('Inner', @() obj.innerRelations());
                    a = min(obj.Component, size(inner.XScores, 2));
                    t = inner.XScores(:, a);
                    u = inner.YScores(:, a);
                    set(g.Points, 'XData', t, 'YData', u, 'DisplayName', 'Calibration rows');
                    calRows = find(obj.IsCal);
                    at = find(calRows == row, 1);
                    if ~isempty(at)
                        set(g.Ring, 'XData', t(at), 'YData', u(at), 'DisplayName', char(obj.Keys.label(row)));
                    end
                    ax.XLabel.String = "t" + a + " (X score)";
                    ax.YLabel.String = "u" + a + " (y score)";
                    g.Header.setInfo("Inner relation of component " + a + ...
                        " (patworks.diagnostics.plsInnerRelations); calibration rows only");
                case "spectrum"
                    input = obj.modelInput();
                    X = input.X;
                    calX = X(obj.IsCal, :);
                    [xs, ys] = stack(input.Axis, calX);
                    set(g.Band, 'XData', xs, 'YData', ys, 'DisplayName', ...
                        sprintf('Calibration rows (%d, every one)', size(calX, 1)));
                    set(g.Mean, 'XData', input.Axis, 'YData', mean(calX, 1), 'DisplayName', 'Calibration mean');
                    if row > 0
                        set(g.Main, 'XData', input.Axis, 'YData', X(row, :), ...
                            'DisplayName', char(obj.Keys.label(row)));
                    end
                    ax.XLabel.String = obj.axisLabel(true);
                    ax.YLabel.String = "Model input";
                    g.Header.setInfo("The spectra as the model sees them (after its preprocessing)");
                case "loadings"
                    loadings = obj.Final.XLoadings;
                    a = min(obj.Component, size(loadings, 2));
                    axisValues = obj.modelAxis(size(loadings, 1));
                    set(g.Main, 'XData', axisValues, 'YData', loadings(:, a).', ...
                        'DisplayName', char("Loading " + a));
                    g.Zero.Visible = 'on';
                    ax.XLabel.String = obj.axisLabel(true);
                    ax.YLabel.String = "X loading";
                    g.Header.setInfo(label + " · X loadings of component " + a + " (fitted object)");
                case "coefficients"
                    coefficients = obj.Final.Coef;
                    k = 1;
                    name = "Coefficient";
                    if obj.TaskName == "classification" && size(coefficients, 1) == numel(obj.Classes)
                        k = obj.State.ClassIndex;
                        name = "Coefficient of " + obj.Classes(k);
                    elseif obj.TaskName == "regression"
                        k = min(obj.OutputColumn, size(coefficients, 1));
                    end
                    axisValues = obj.modelAxis(size(coefficients, 2));
                    set(g.Main, 'XData', axisValues, 'YData', coefficients(k, :), 'DisplayName', char(name));
                    g.Zero.Visible = 'on';
                    ax.XLabel.String = obj.axisLabel(true);
                    ax.YLabel.String = "Regression coefficient";
                    g.Header.setInfo(label + " · coefficients over the model input (Coef)");
                case "lengthscales"
                    scales = reshape(obj.Final.LengthScale, 1, []);
                    set(g.Main, 'XData', obj.modelAxis(numel(scales)), 'YData', scales, ...
                        'DisplayName', 'ARD length scale');
                    ax.YScale = 'log';
                    ax.XLabel.String = obj.axisLabel(true);
                    ax.YLabel.String = "Length scale (short: the variable matters)";
                    g.Header.setInfo("Gaussian process: fitted ARD length scales");
                case "treeimportance"
                    values = reshape(obj.Final.ImpurityImportance, 1, []);
                    axisValues = obj.modelAxis(numel(values));
                    set(g.Main, 'XData', axisValues, 'YData', values, 'DisplayName', 'Impurity importance');
                    if isprop(obj.Final, 'OOBPermutationImportance') && ...
                            numel(obj.Final.OOBPermutationImportance) == numel(values)
                        set(g.Second, 'XData', axisValues, 'YData', ...
                            reshape(obj.Final.OOBPermutationImportance, 1, []), ...
                            'DisplayName', 'OOB permutation importance');
                    end
                    ax.XLabel.String = obj.axisLabel(true);
                    ax.YLabel.String = "Importance";
                    g.Header.setInfo("Built-in importance of the fitted trees");
                case "loss"
                    train = reshape(obj.Final.TrainLoss, 1, []);
                    set(g.Main, 'XData', 1:numel(train), 'YData', train, 'DisplayName', 'Training loss');
                    if isprop(obj.Final, 'ValidationLoss') && ~isempty(obj.Final.ValidationLoss)
                        valid = reshape(obj.Final.ValidationLoss, 1, []);
                        set(g.Second, 'XData', 1:numel(valid), 'YData', valid, 'DisplayName', 'Validation loss');
                    end
                    ax.XLabel.String = "Boosting stage";
                    ax.YLabel.String = "Loss";
                    g.Header.setInfo("Loss per stage of the fitted boosting model");
                case "importance"
                    if ~obj.State.Importance
                        reason = "Press Importance (I): permutation importance of the axis groups " + ...
                            "(patworks.explain.permutationImportance), with the settings in the sidebar.";
                        return
                    end
                    result = obj.ExplainCache(obj.importanceKey(obj.State));
                    [xs, ys] = obj.groupSteps(result.VariableGroups, result.MeanImportance);
                    [~, high] = obj.groupSteps(result.VariableGroups, result.MeanImportance + result.StandardDeviation);
                    set(g.Main, 'XData', xs, 'YData', ys, 'LineWidth', 3, 'DisplayName', 'Mean importance');
                    set(g.Second, 'XData', xs, 'YData', high, 'LineStyle', ':', 'DisplayName', '+ 1 SD over repeats');
                    g.Zero.Visible = 'on';
                    ax.XLabel.String = obj.axisLabel(false);
                    ax.YLabel.String = "Score change (" + result.Scoring + ", positive = worse)";
                    g.Header.setInfo(sprintf('Permutation importance of %d groups, %d repeats, seed %d, on %s', ...
                        numel(result.VariableGroups), obj.State.Explain.Repeats, obj.State.Explain.Seed, ...
                        obj.importanceOn()));
                case {"pdp", "ale"}
                    if ~obj.State.Effects
                        reason = "Press Effects (E): partial dependence and ALE of the middle column " + ...
                            "of interval " + obj.State.Explain.Interval + " (Interval in the sidebar), " + ...
                            "over the calibration rows.";
                        return
                    end
                    effects = obj.ExplainCache(obj.effectsKey(obj.State));
                    column = effects.PartialDependence.Feature;
                    target = "Prediction";
                    if obj.TaskName == "classification"
                        target = "Score of " + obj.Classes(obj.State.ClassIndex);
                    end
                    where = obj.effectsName(obj.State.Explain);
                    ax.XLabel.String = "Value of column " + column + " (model input before preprocessing)";
                    if kind == "pdp"
                        pd = effects.PartialDependence;
                        [xs, ys] = stack(reshape(pd.Grid, 1, []), pd.ICE);
                        set(g.Band, 'XData', xs, 'YData', ys, 'DisplayName', ...
                            sprintf('ICE: %d calibration rows', pd.ReferenceCount));
                        set(g.Main, 'XData', pd.Grid, 'YData', pd.PartialDependence, 'Marker', 'o', ...
                            'DisplayName', 'Partial dependence (mean)');
                        ax.YLabel.String = target;
                        g.Header.setInfo("Partial dependence of " + where + ...
                            " (patworks.explain.partialDependence)");
                    else
                        al = effects.ALE;
                        set(g.Main, 'XData', al.BinCenters, 'YData', al.Effects, 'Marker', 'o', ...
                            'DisplayName', 'Accumulated local effect');
                        g.Zero.Visible = 'on';
                        ax.YLabel.String = target + " (centred effect)";
                        g.Header.setInfo("ALE of " + where + ", " + numel(al.BinCounts) + ...
                            " bins (patworks.explain.accumulatedLocalEffects)");
                    end
                otherwise   % shapley
                    rows = obj.State.ShapleyRows;
                    if isempty(rows)
                        reason = "Press Shapley (S): Shapley values of the selected sample " + ...
                            "(patworks.explain.permutationShapley), with the settings in the sidebar.";
                        return
                    end
                    results = arrayfun(@(r) obj.ExplainCache(obj.shapleyKey(obj.State, r)), rows, ...
                        'UniformOutput', false);
                    groups = results{1}.VariableGroups;
                    values = cell2mat(cellfun(@(r) r.Values, results, 'UniformOutput', false));
                    [xs, ys] = obj.groupSteps(groups, mean(abs(values), 1));
                    set(g.Mean, 'XData', xs, 'YData', ys, 'LineWidth', 2, 'DisplayName', ...
                        sprintf('Mean |SHAP| of the %d explained rows', numel(rows)));
                    at = find(rows == row, 1);
                    target = "the prediction";
                    if obj.TaskName == "classification"
                        target = "the score of " + obj.Classes(obj.State.ClassIndex);
                    end
                    if isempty(at)
                        g.Header.setInfo("Mean |SHAP| over the explained rows; select one of them " + ...
                            "(or press Shapley on a sample) for its values");
                    else
                        r = results{at};
                        [xs, ys] = obj.groupSteps(groups, r.Values);
                        set(g.Main, 'XData', xs, 'YData', ys, 'LineWidth', 3, 'DisplayName', char(obj.Keys.label(row)));
                        g.Header.setInfo(sprintf('%s: base %.4g + sum %.4g = %s %.4g', obj.Keys.label(row), ...
                            r.BaseValue, sum(r.Values), target, r.Prediction));
                    end
                    g.Zero.Visible = 'on';
                    ax.XLabel.String = obj.axisLabel(false);
                    ax.YLabel.String = "Shapley value";
            end
        end

        function path = latentPath(obj)
            X = obj.Data.X;
            args = {};
            if any(~obj.IsCal)
                args = {'XTest', X(~obj.IsCal, :)};
            end
            path = patworks.diagnostics.latentDiagnostics(obj.Fitted, X(obj.IsCal, :), args{:}, ...
                'Metadata', obj.Meta, 'Confidence', obj.Confidence);
        end

        function inner = innerRelations(obj)
            Y = obj.Data.Y(obj.IsCal, :);
            if isprop(obj.Final, 'NumResponses') && obj.Final.NumResponses == 1
                Y = Y(:, obj.ResponseIndex);
            end
            inner = patworks.diagnostics.plsInnerRelations(obj.Fitted, obj.Data.X(obj.IsCal, :), Y, ...
                Metadata=obj.Meta);
        end

        function [xs, ys] = groupSteps(obj, groups, values)
            % A flat step over the axis span of each group, the groups apart (NaN).
            axisValues = obj.Data.Axis;
            count = numel(groups);
            xs = nan(1, 3 * count);
            ys = nan(1, 3 * count);
            for k = 1:count
                columns = groups{k};
                xs(3 * k - 2:3 * k - 1) = axisValues([columns(1) columns(end)]);
                ys(3 * k - 2:3 * k - 1) = values(k);
            end
        end

        function axisValues = modelAxis(obj, width)
            input = obj.modelInput();
            axisValues = input.Axis;
            if numel(axisValues) ~= width
                axisValues = 1:width;
            end
        end

        function text = axisLabel(obj, modelInput)
            D = obj.Data;
            text = D.AxisName;
            if strlength(D.AxisUnits) > 0
                text = text + " (" + D.AxisUnits + ")";
            end
            if modelInput
                text = text + " · model input";
            else
                text = text + " · groups of the raw axis";
            end
        end

        function drawTable(obj)
            T = obj.View.Table;
            key = string(size(T, 1)) + "|" + obj.State.Method + "|" + obj.State.ClassIndex + "|" + ...
                strjoin(string(obj.State.FlagRows.'), ",") + "|" + strjoin(obj.State.FlagReasons.', "|");
            if key ~= obj.Drawn.Table
                obj.Drawn.Table = key;
                if isempty(T)
                    obj.UI.Table.Data = table();
                else
                    obj.UI.Table.Data = obj.tableView(T);
                end
            end
            row = obj.State.Selected;
            at = find(obj.Order == row, 1);
            try
                if isempty(at)
                    obj.UI.Table.Selection = [];
                elseif ~isequal(obj.UI.Table.Selection, at)
                    obj.UI.Table.Selection = at;
                    scroll(obj.UI.Table, 'row', at);
                end
            catch
                % An older release without a settable Selection.
            end
        end

        function V = tableView(obj, T)
            % The columns shown, in table order (most atypical first).
            T = T(obj.Order, :);
            flags = strings(height(T), 1);
            [isFlagged, at] = ismember(T.Row, obj.State.FlagRows);
            flags(isFlagged) = obj.State.FlagReasons(at(isFlagged));
            if obj.TriageReason == ""
                % Every column; NaN where this model defines none (Available says why).
                V = table(T.Row, T.SampleID, T.Cohort, round(T.Residual, 4, 'significant'), ...
                    round(T.Leverage, 3, 'significant'), round(T.StudentizedResidual, 3, 'significant'), ...
                    round(T.ReducedT2, 3, 'significant'), round(T.ReducedQ, 3, 'significant'), ...
                    round(T.NormalizedCooksD, 3, 'significant'), flags, 'DimensionNames', {'Sample', 'Variables'}, 'VariableNames', ...
                    {'Row', 'SampleID', 'Cohort', 'Residual', 'Leverage', 'Studentized', 'T2/lim', ...
                    'Q/lim', 'Cooks/lim', 'Flag'});
                if obj.triageKind() == "plsda"
                    V = addvars(V, T.Class, T.PredictedClass, 'After', 'Cohort', ...
                        'NewVariableNames', {'Class', 'Predicted'});
                elseif obj.triageKind() == "robustpls"
                    % Robust names: score and orthogonal distance over their
                    % cutoffs, the standardized residual (no leverage or Cook's).
                    L = obj.View.Limits;
                    V = table(T.Row, T.SampleID, T.Cohort, round(T.Residual, 4, 'significant'), ...
                        round(T.StandardizedResidual, 3, 'significant'), ...
                        round(T.ScoreDistance / L.ScoreCutoff, 3, 'significant'), ...
                        round(sqrt(T.ReducedQ), 3, 'significant'), flags, ... % OD/cutoff; 0 at a zero cutoff
                        'DimensionNames', {'Sample', 'Variables'}, 'VariableNames', ...
                        {'Row', 'SampleID', 'Cohort', 'Residual', 'Standardized', 'SD/cutoff', ...
                        'OD/cutoff', 'Flag'});
                end
            elseif obj.TaskName == "classification"
                V = table(T.Row, T.SampleID, T.Cohort, T.Reference, T.Predicted, T.Correct, flags, ...
                    'DimensionNames', {'Sample', 'Variables'}, 'VariableNames', {'Row', 'SampleID', 'Cohort', 'Class', 'Predicted', 'Correct', 'Flag'});
            else
                V = table(T.Row, T.SampleID, T.Cohort, T.Reference, round(T.Predicted, 4, 'significant'), ...
                    round(T.Residual, 4, 'significant'), flags, 'DimensionNames', {'Sample', 'Variables'}, 'VariableNames', ...
                    {'Row', 'SampleID', 'Cohort', 'Reference', 'Predicted', 'Residual', 'Flag'});
            end
        end

        % ---- callbacks ------------------------------------------------------

        function onPointsClicked(obj, data, which)
            if isempty(data.Indices)
                if obj.State.Selected > 0
                    obj.selectSample(0);
                end
                return
            end
            index = data.Indices(1);
            if which == "Map"
                rows = obj.Drawn.MapRows;
                obj.selectSample(rows(index));
            else
                obj.selectSample(index);
            end
        end

        function onTablePicked(obj, event)
            if isempty(event.Indices)
                return
            end
            at = event.Indices(1, 1);
            if at >= 1 && at <= numel(obj.Order) && obj.Order(at) ~= obj.State.Selected
                obj.selectSample(obj.Order(at));
            end
        end

        function onFlagListPicked(obj, row)
            if ~isempty(row) && row ~= obj.State.Selected
                obj.selectSample(row);
            end
        end

        function onShapleyPressed(obj)
            if obj.IsRunning
                obj.cancelRun();
            else
                obj.computeShapley();
            end
        end

        function onExplainEdited(obj, name, value)
            obj.Form.clearError();
            try
                obj.setExplain(name, value);
            catch problem
                obj.Form.showError(string(problem.message));
                rethrow(problem);
            end
        end

        function text = dataSummary(obj)
            D = obj.Data;
            calibration = nnz(obj.IsCal);
            text = calibration + " calibration";
            if any(~obj.IsCal)
                text = text + " + " + nnz(~obj.IsCal) + " " + ...
                    strjoin(unique(obj.CohortKey(~obj.IsCal), 'stable').', "/");
            end
            text = text + " · " + D.NumVariables + " variables";
            if ~isempty(obj.CurationIn)
                text = text + " · curated";
            end
            if strlength(D.Name) > 0
                text = D.Name + "  ·  " + text;
            end
        end
    end
end

% ---- local functions -----------------------------------------------------

function row = labelled(parent, text)
    % A sidebar row: a label, then the control the caller adds.
    T = patworks.app.internal.AppTheme;
    row = uigridlayout(parent, [1 2], 'ColumnWidth', {120, '1x'}, 'Padding', [0 0 0 0], ...
        'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
    uilabel(row, 'Text', text, 'FontColor', T.Text);
end

function setValue(control, value)
    value = char(value);
    if ~strcmp(control.Value, value) && any(strcmp(control.ItemsData, value))
        control.Value = value;
    end
end

function value = spec(name, kind, limits, choices)
    if nargin < 4
        choices = strings(1, 0);
    end
    value = struct('Name', string(name), 'Kind', string(kind), 'Limits', limits, 'Step', 1, ...
        'Choices', string(choices));
end

function g = buildDrill(ax, resetFcn)
    % The lower plot: lines reused by every kind, a prompt, a legend.
    T = patworks.app.internal.AppTheme;
    S = patworks.plotting.Style;
    hold(ax, 'on');
    patworks.plotting.internal.styleAxes(ax, Mode="spectral", Compact=true);
    ax.Tag = 'DrillPlot';
    % Title and info line as text the tiled layout does not measure
    % (TileHeader), so changing them never changes the layout.
    g.Header = patworks.app.internal.TileHeader(ax, Title="Lower plot", Tag="DrillPlot");
    try
        ax.Toolbar.Visible = 'off';
    catch
    end
    ax.Interactions = [panInteraction, zoomInteraction];
    ax.ButtonDownFcn = @(source, ~) onDrillPress(source, resetFcn);
    quiet = {'HitTest', 'off', 'PickableParts', 'none'};
    blue = validatecolor(S.DatasetColors.train);
    coral = validatecolor(S.ThresholdColor);
    g.Axes = ax;
    g.Band = line(ax, NaN, NaN, 'Color', [0.6 0.63 0.68 0.35], 'LineWidth', 0.75, 'Tag', 'DrillBand', quiet{:});
    g.Mean = line(ax, NaN, NaN, 'Color', [0.3 0.3 0.3], 'LineStyle', '--', 'LineWidth', 1, 'Tag', 'DrillMean', quiet{:});
    g.Main = line(ax, NaN, NaN, 'Color', blue, 'LineWidth', S.LineWidth, 'Tag', 'DrillMain', quiet{:});
    g.Second = line(ax, NaN, NaN, 'Color', validatecolor(S.DatasetColors.test), 'LineWidth', 1.2, ...
        'Tag', 'DrillSecond', quiet{:});
    g.Points = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', 5, ...
        'MarkerFaceColor', blue, 'Color', blue, 'Tag', 'DrillPoints', quiet{:});
    g.Ring = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', 'MarkerSize', 11, 'LineWidth', 1.6, ...
        'Color', T.Selection, 'Tag', 'DrillRing', quiet{:});
    g.Limit = line(ax, NaN, NaN, 'Color', coral, 'LineStyle', '--', 'LineWidth', 1.2, 'Tag', 'DrillLimit', quiet{:});
    g.Zero = yline(ax, 0, ':', 'Color', validatecolor(S.ZeroLineColor), 'HandleVisibility', 'off', ...
        'Visible', 'off', 'Tag', 'DrillZero', quiet{:});
    g.Prompt = text(ax, 0.5, 0.5, '', 'Units', 'normalized', 'HorizontalAlignment', 'center', ...
        'FontName', T.FontName, 'FontSize', T.FontSize, 'Color', T.MutedText, 'Tag', 'DrillPrompt', ...
        'HandleVisibility', 'off', 'Visible', 'off', quiet{:});
    g.Legend = legend(ax, g.Main, {' '}, 'Location', 'northeast', 'Box', 'off', 'AutoUpdate', 'off');
    patworks.plotting.internal.enableInteractiveLegend(g.Legend);
end

function onDrillPress(ax, resetFcn)
    fig = ancestor(ax, 'figure');
    if string(fig.SelectionType) == "open"
        resetFcn();
    end
end

function clearDrill(g)
    set([g.Band, g.Mean, g.Main, g.Second, g.Points, g.Ring, g.Limit], 'XData', NaN, 'YData', NaN, ...
        'DisplayName', '');
    set([g.Main, g.Second], 'Marker', 'none', 'LineStyle', '-');
    set(g.Main, 'LineWidth', patworks.plotting.Style.LineWidth);
    set(g.Mean, 'LineWidth', 1);
    g.Zero.Visible = 'off';
    g.Prompt.Visible = 'off';
    g.Axes.YScale = 'linear';
end

function [xs, ys] = stack(axisValues, X)
    % Every row of X as one line object (NaN between rows): no spectrum left out.
    count = size(X, 1);
    xs = repmat([reshape(axisValues, 1, []), NaN], 1, count);
    ys = [X, nan(count, 1)].';
    ys = reshape(ys, 1, []);
end

function [q, t2] = pathOf(path, isCal, row)
    % Q and T² of ROW over the components (calibration or test cohort).
    if isCal(row)
        index = nnz(isCal(1:row));
        q = path.Calibration.Q(index, :);
        t2 = path.Calibration.T2(index, :);
    else
        index = nnz(~isCal(1:row));
        q = path.Test.Q(index, :);
        t2 = path.Test.T2(index, :);
    end
end

function value = combineImportance(parts, groups, names, width, required, maximum)
    % The result of one permutationImportance call over every group from
    % the calls of one group each: the same shuffles (drawn from the seed
    % before any group), the same baseline, each group's scores; the mean
    % and SD per group and the work counted as the single call does.
    value = parts{1};
    [groups, names] = patworks.explain.internal.groups(groups, width, names, false);
    value.Groups = groups;
    value.GroupNames = names;
    value.VariableGroups = groups;
    value.VariableGroupNames = names;
    value.PermutedScores = cell2mat(cellfun(@(part) part.PermutedScores, parts, 'UniformOutput', false));
    value.Importance = cell2mat(cellfun(@(part) part.Importance, parts, 'UniformOutput', false));
    value.MeanImportance = mean(value.Importance, 2);
    value.StandardDeviation = std(value.Importance, 0, 2);
    repeats = size(value.Importance, 2);
    value.Work = struct('PredictionRows', required, 'PredictionCalls', 1 + numel(groups) * repeats, ...
        'MaxEvaluations', double(maximum), 'Fits', 0);
end

function releaseLegend(view)
    if isvalid(view)
        view.holdLegend(false);
    end
end

function text = columnsText(columns)
    % "2" or "[1 2 3]": response columns as the code writes them.
    if isscalar(columns)
        text = string(columns);
    else
        text = "[" + strjoin(string(columns), " ") + "]";
    end
end

function text = lit(value)
    text = patworks.app.internal.EstimatorCatalogue.literal(value);
end

function text = quoted(values)
    text = """" + replace(string(values), """", """""") + """";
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
