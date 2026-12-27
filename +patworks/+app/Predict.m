classdef Predict < patworks.app.internal.AppWindow
    %Predict - Apply a fitted model to new data and show which predictions can be trusted
    %   APP = patworks.app.Predict(FITTED, NEWDATA, Calibration=CAL) opens a
    %   window that predicts the new spectra NEWDATA (a patworks.SpectralData
    %   or a numeric matrix, samples in rows) with the fitted regression
    %   model FITTED (a fitted patworks.Pipeline, e.g. result(...).Fitted of
    %   patworks.app.Model, or a fitted estimator) and checks every new
    %   sample against the calibration CAL the model was fitted on. Nothing
    %   is fitted here: every number comes from predict(FITTED, ...),
    %   patworks.diagnostics.sampleDiagnostics,
    %   patworks.monitoring.ResidualControlChart and
    %   patworks.metrics.regressionStatistics.
    %
    %   The checks of each new sample, each with its reason in the table:
    %
    %     Axis      - the new spectra must have the variables (and, for two
    %                 SpectralData, the axis values and units) of the
    %                 calibration: otherwise the window does not open
    %                 (patworks:app:AxisMismatch)
    %     T² and Q  - Hotelling T² against the new-row limit and the Q
    %                 residual against its Jackson-Mudholkar limit, at
    %                 Confidence= (sampleDiagnostics with the calibration
    %                 rows as training rows). For the latent-variable models
    %                 sampleDiagnostics supports (PLS, PCR, RobustPLS);
    %                 for any other model, or without Calibration=, the
    %                 check is skipped and Limits.Skipped says why
    %     Range     - a prediction outside the range of the calibration
    %                 reference values (needs Calibration=)
    %     Alarm     - Chart="ewma" or "cusum" (needs Reference=): an alarm
    %                 of patworks.monitoring.ResidualControlChart on the
    %                 residuals in Order, with target 0 and the spread of
    %                 the calibration residuals (the CV= out-of-fold
    %                 residuals when given, else the fit's, which are
    %                 narrower and alarm sooner)
    %
    %   Views: the predictions over Order with the calibration range as a
    %   band and the flagged samples in coral; T² against Q of the
    %   calibration and the new rows with the limits; and the table of the
    %   new rows (row, SampleID, order, prediction, reference and residual
    %   when given, T², Q, flags and the reason). With Reference= the
    %   sidebar shows RMSEP, bias, SEP, the reference SD and RPDP (SD/RMSE)
    %   of the new rows. Click a point or a table row to name the sample in
    %   every view.
    %
    %   R = patworks.app.Predict.pick(FITTED, NEWDATA, ...) opens the window
    %   and waits: R is result(APP) when you press "Use predictions", []
    %   when you close the window.
    %
    %   Options:
    %       Calibration   - the calibration data the model was fitted on
    %                       (SpectralData, or a matrix with CalibrationY=):
    %                       the T² and Q limits and the range check come
    %                       from it (default none: those checks are
    %                       skipped). It may hold more responses than the
    %                       model was fitted on: a model with one output is
    %                       checked against the response Response= names
    %       CalibrationY  - responses of a matrix Calibration (one row per
    %                       calibration row)
    %       Response      - the response of the calibration the model
    %                       predicts, by number (or, with a SpectralData
    %                       Calibration, by name) (default 1)
    %       Reference     - reference values of the new rows (NaN = none):
    %                       adds Reference and Residual to the table, the
    %                       statistics and the chart (default none)
    %       Order         - the order or time of the new rows: "row", the
    %                       name of a Samples column of NEWDATA, or one
    %                       number or datetime per row (default: the
    %                       Samples column Time when NEWDATA has one, else
    %                       "row"). Datetimes are drawn in hours from the
    %                       first sample
    %       Confidence    - confidence of the T² and Q limits, in (0,1)
    %                       (0.95)
    %       Chart         - "none" (default), "ewma" or "cusum": the
    %                       monitoring rule on the residuals
    %       CV            - crossValidate result of the model on the
    %                       calibration rows: its out-of-fold residuals set
    %                       the spread of the chart (default none)
    %       VariableName  - name of NEWDATA in the generated code (default:
    %                       the variable you passed, else newData)
    %       FittedName    - name of the fitted model (default: the variable
    %                       you passed, else fitted)
    %       CalibrationName, CalibrationYName, ReferenceName, CVName,
    %       OrderName     - names of those inputs in the code (cal, ycal,
    %                       reference, cv, order)
    %       Restore       - result(APP).Restore of an earlier Predict
    %                       window: reopen as it was
    %       Title, Position, Visible - as for every app window
    %
    %   Methods:
    %       setConfidence(APP, C)    - confidence of the T² and Q limits
    %       setChart(APP, NAME)      - "none", "ewma" or "cusum"
    %       highlightSample(APP, K)  - mark new row K in every view (0 = none)
    %       nextFlagged(APP)         - mark the next flagged row (F)
    %       resetView(APP)           - every point visible again
    %       result(APP), generateCode(APP), commit(APP), undo, redo, close
    %
    %   Properties:
    %       Confidence, Chart, Highlighted, NumFlagged, Status, IsDirty,
    %       Timings
    %
    %   Notes:
    %       A classifier is refused (patworks:app:Task): use
    %       patworks.app.Validation for one. The limits are fixed on the
    %       calibration rows and applied unchanged to the new rows, as
    %       docs/MONITORING.md recommends. Copy as code gives a script that
    %       reproduces result(APP) exactly. Guide: docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       newData = d.role("test");
    %       fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)}), cal);
    %       app = patworks.app.Predict(fitted, newData, Calibration=cal, Reference=newData.Y(:, 1), Visible="off");
    %       r = result(app);       % Predictions, Flags, Limits, Statistics
    %       disp(r.Predictions(r.Predictions.Flagged, ["Row" "SampleID" "Predicted" "Reason"]))
    %       close(app)
    %
    %   See also patworks.diagnostics.sampleDiagnostics,
    %       patworks.monitoring.ResidualControlChart,
    %       patworks.metrics.regressionStatistics, patworks.app.Validation,
    %       patworks.app.Diagnostics

    properties (Dependent, SetAccess = private)
        Confidence    % Confidence of the T² and Q limits
        Chart         % Monitoring rule: "none", "ewma" or "cusum"
        NumFlagged    % New rows with at least one flag
    end

    properties (SetAccess = private)
        Highlighted (1,1) double = 0     % Marked new row (0 = none)
    end

    properties (Constant)
        ChartNames = ["none", "ewma", "cusum"]
    end

    properties (SetAccess = private, Hidden)
        Axes = struct('Order', [], 'Influence', [])
        Views = struct('Order', [], 'Influence', [])
    end

    properties (Access = private)
        Fitted
        NewInput                         % NEWDATA as given
        NewX                             % Spectra of the new rows
        IsNewData (1,1) logical = false  % NEWDATA is a SpectralData
        CalInput = []                    % Calibration as given ([] = none)
        CalX = []
        CalY = []                        % Every response of the calibration rows
        IsCalData (1,1) logical = false
        CalYIsVector (1,1) logical = false   % CalibrationY was a vector (the code reads it with (:))
        CalName (1,1) string = ""        % "cal" or the data's name, for the text
        Meta = []                        % Axis metadata for the model ([] = none)
        MetaFrom (1,1) string = ""       % "cal", "new" or "": where the code reads it
        CV = []
        ResponseIndex (1,1) double = 1   % Column of the calibration responses
        PredColumn (1,1) double = 1      % Column of predict(FITTED, ...)
        NumOutputs (1,1) double = 1      % Columns of predict(FITTED, ...)
        ModelColumns (1,:) double = zeros(1, 0)   % Columns of CalY the model was fitted on (empty = not known)
        ResponseLabel (1,1) string = "y"
        Units (1,1) string = ""
        Predicted (:,1) double = zeros(0, 1)
        Observed = []                    % Reference of the new rows, or []
        IDs (:,1) string = strings(0, 1)
        CalIDs (:,1) string = strings(0, 1)
        OrderValues                      % Order of the new rows (double or datetime)
        OrderX (:,1) double = zeros(0, 1)
        OrderKind (1,1) string = "row"   % "row", "column" or "given"
        OrderColumn (1,1) string = ""
        OrderLabel (1,1) string = "Row of the new data"
        YRange (1,2) double = [NaN NaN]
        Support = []                     % sampleDiagnosticsSupport of FITTED
        LatentNote (1,1) string = ""     % Why T² and Q are skipped ("" = assessed)
        ChartNote (1,1) string = ""      % Why the chart cannot run ("" = it can)
        ChartReference = []              % Calibration residuals the chart learns from
        Names = struct('Fitted', "fitted", 'Data', "newData", 'Calibration', "cal", ...
            'CalibrationY', "ycal", 'Reference', "reference", 'CV', "cv", 'Order', "order")
        Cache                            % containers.Map: state key -> computed result
        StampCache (1,1) string = ""
        UI = struct()
        Drawn (1,1) string = ""
    end

    methods
        function obj = Predict(fitted, newData, options)
            arguments
                fitted
                newData
                options.Calibration = []
                options.CalibrationY {mustBeNumeric, mustBeReal} = []
                options.Response {mustBeScalarOrEmpty} = 1
                options.Reference = []
                options.Order = []
                options.Confidence (1,1) double = 0.95
                options.Chart {mustBeTextScalar} = "none"
                options.CV = []
                options.VariableName {mustBeTextScalar} = ""
                options.FittedName {mustBeTextScalar} = ""
                options.CalibrationName {mustBeTextScalar} = "cal"
                options.CalibrationYName {mustBeTextScalar} = "ycal"
                options.ReferenceName {mustBeTextScalar} = "reference"
                options.CVName {mustBeTextScalar} = "cv"
                options.OrderName {mustBeTextScalar} = "order"
                options.Title {mustBeTextScalar} = "Predict"
                options.Restore {patworks.app.internal.AppWindow.mustBeRestore} = []
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            names = obj.Names;
            given = [string(options.FittedName), string(options.VariableName)];
            fields = ["Fitted", "Data"];
            for k = 1:2
                if strlength(given(k)) == 0
                    try
                        given(k) = string(inputname(k));
                    catch
                        % An expression: the default name is used.
                    end
                end
                if strlength(given(k)) > 0
                    names.(fields(k)) = given(k);
                end
            end
            W = patworks.app.internal.WindowInput;
            names.Fitted = W.codeName(names.Fitted, "fitted");
            names.Data = W.codeName(names.Data, "newData");
            names.Calibration = W.codeName(options.CalibrationName, "cal");
            names.CalibrationY = W.codeName(options.CalibrationYName, "ycal");
            names.Reference = W.codeName(options.ReferenceName, "reference");
            names.CV = W.codeName(options.CVName, "cv");
            names.Order = W.codeName(options.OrderName, "order");
            obj.Names = names;
            visible = patworks.internal.onOff(options.Visible);
            obj.Cache = containers.Map('KeyType', 'char', 'ValueType', 'any');

            obj.readFitted(fitted);
            obj.readNewData(newData);
            obj.readCalibration(options.Calibration, options.CalibrationY);
            obj.readResponse(options.Response);
            obj.predictNew();
            obj.readReference(options.Reference);
            obj.readOrder(options.Order);
            obj.readCV(options.CV);
            obj.readLatent();

            candidate = struct('Confidence', double(options.Confidence), 'Chart', lower(string(options.Chart)));
            if ~obj.useRestore(options.Restore)
                obj.apply(candidate);
                obj.State = candidate;
            end

            obj.buildWindow(string(options.Title), PrimaryText="Use predictions", HelpTopic="APPS", ...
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

        function value = get.Confidence(obj)
            value = obj.State.Confidence;
        end

        function value = get.Chart(obj)
            value = obj.State.Chart;
        end

        function value = get.NumFlagged(obj)
            computed = obj.computeFor(obj.State);
            value = nnz(computed.Flags.Flagged);
        end

        % ---- decisions (undo) ---------------------------------------------

        function setConfidence(obj, value)
            %setConfidence - Confidence of the T² and Q limits, in (0,1)
            %   setConfidence(APP, C). A change you can undo.
            arguments
                obj (1,1) patworks.app.Predict
                value (1,1) double
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Confidence = value;
            obj.transact(sprintf('Confidence → %g', value), candidate);
        end

        function setChart(obj, name)
            %setChart - The monitoring rule on the residuals: "none", "ewma" or "cusum"
            %   setChart(APP, NAME) needs Reference= for "ewma" and "cusum"
            %   (patworks:app:ChartNeedsReference). A change you can undo.
            arguments
                obj (1,1) patworks.app.Predict
                name {mustBeTextScalar}
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Chart = lower(string(name));
            obj.transact("Chart → " + candidate.Chart, candidate);
        end

        % ---- view (not a change) ------------------------------------------

        function highlightSample(obj, index)
            %highlightSample - Mark new row K in every view and name it
            %   highlightSample(APP, K) rings new row K in both plots,
            %   selects it in the table and names it with its reason in the
            %   sidebar; K = 0 clears the mark (Esc). Not a change.
            arguments
                obj (1,1) patworks.app.Predict
                index (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            obj.requireWindow();
            if index > numel(obj.Predicted)
                error('patworks:app:SampleIndex', 'The new rows are 1 to %d.', numel(obj.Predicted));
            end
            obj.Highlighted = index;
            action = "Sample mark cleared";
            if index > 0
                action = obj.sampleText(index);
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function nextFlagged(obj)
            %nextFlagged - Mark the next flagged new row after the marked one (F)
            arguments
                obj (1,1) patworks.app.Predict
            end
            obj.requireWindow();
            computed = obj.computeFor(obj.State);
            rows = find(computed.Flags.Flagged);
            if isempty(rows)
                obj.setStatus("No new row is flagged.");
                return
            end
            next = rows(find(rows > obj.Highlighted, 1));
            if isempty(next)
                next = rows(1);
            end
            obj.highlightSample(next);
        end

        function resetView(obj)
            %resetView - Show every point again after zooming
            arguments
                obj (1,1) patworks.app.Predict
            end
            obj.requireWindow();
            if obj.hasWindow()
                obj.Views.Order.resetView();
                obj.Views.Influence.resetView();
                obj.drawRange();
            end
        end

        % ---- result -------------------------------------------------------

        function value = result(obj)
            %RESULT - The predictions of the new rows, their flags, the limits and the statistics
            %   R = RESULT(APP) returns a struct with
            %       Predictions - table, one row per new row: Row, SampleID,
            %                     Order, Predicted, Reference and Residual
            %                     (with Reference=), T2, Q, Flagged, Reason
            %                     (the checks that failed, "" when none)
            %       Flags       - table Row, SampleID and one logical column
            %                     per check (T2, Q, Range, Chart) and
            %                     Flagged (any of them)
            %       Limits      - struct: Confidence, T2 (the new-row T²
            %                     limit), Q, YRange (calibration range),
            %                     Chart and Skipped (why a check did not
            %                     run); NaN where a check did not run
            %       Statistics  - regressionStatistics of the new rows with
            %                     a reference: Cohort, N, RMSE (RMSEP),
            %                     Bias, SEP, R2, Slope, Intercept, Syx,
            %                     ReferenceSD, RPD (RPDP, as SD/RMSE) ([]
            %                     without Reference=)
            %       Restore     - reopens the window as it is (Restore=)
            %   All but Restore are identical (isequaln) to what
            %   generateCode(APP) makes.
            %
            %   See also generateCode
            arguments
                obj (1,1) patworks.app.Predict
            end
            computed = obj.computeFor(obj.State);
            value = struct('Predictions', computed.Predictions, 'Flags', computed.Flags, ...
                'Limits', computed.Limits, 'Statistics', []);
            value.Statistics = computed.Statistics;
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The predictions, checks and statistics as a script
            %   CODE = generateCode(APP) uses only public API. It reads the
            %   fitted model, the new data and the inputs you passed (see
            %   the *Name options) and defines predictions, flags, limits
            %   and statistics, identical (isequaln) to result(APP).
            %
            %   See also result
            arguments
                obj (1,1) patworks.app.Predict
            end
            state = obj.State;
            [n, lines] = obj.codeNames();
            lines = ["% Predictions on new data in patworks.app.Predict, each checked against the calibration", lines];
            newX = n.Data;
            if obj.IsNewData
                newX = n.Data + ".X";
            end
            calX = n.Calibration;
            calY = "calResponses";
            if obj.IsCalData
                calX = n.Calibration + ".X";
                calY = n.Calibration + ".Y";
            elseif ~isempty(obj.CalInput)
                if obj.CalYIsVector
                    lines(end+1) = "calResponses = double(" + n.CalibrationY + "(:));";
                else
                    lines(end+1) = "calResponses = double(" + n.CalibrationY + ");";
                end
            end
            metaArg = "";
            switch obj.MetaFrom
                case "cal"
                    lines(end+1) = "meta = rmfield(metadata(" + n.Calibration + "), ""SampleIDs"");   % the axis the model was fitted on";
                    metaArg = ", Metadata=meta";
                case "new"
                    lines(end+1) = "meta = rmfield(metadata(" + n.Data + "), ""SampleIDs"");";
                    metaArg = ", Metadata=meta";
            end
            predictArg = metaArg;
            if obj.IsNewData
                predictArg = "";
            end
            lines(end+1) = "predicted = predict(" + n.Fitted + ", " + n.Data + predictArg + ");";
            lines(end+1) = "predicted = predicted(:, " + obj.PredColumn + ");   % " + obj.ResponseLabel;
            lines(end+1) = "n = numel(predicted);";
            if obj.IsNewData
                lines(end+1) = "ids = string(" + n.Data + ".SampleID);";
            else
                lines(end+1) = "ids = ""Sample "" + (1:n).';";
            end
            switch obj.OrderKind
                case "column"
                    lines(end+1) = "order = " + n.Data + ".Samples." + columnText(obj.OrderColumn) + ";";
                case "given"
                    lines(end+1) = "order = " + n.Order + "(:);";
                otherwise
                    lines(end+1) = "order = (1:n).';";
            end
            hasReference = ~isempty(obj.Observed);
            if hasReference
                lines = [lines, "observed = double(" + n.Reference + "(:));", "residual = predicted - observed;"];
            end

            % Calibration range.
            lines(end+1) = "";
            if isempty(obj.CalInput)
                lines = [lines, "% No calibration given: no range check", "yRange = [NaN NaN];"];
            else
                lines = [lines, "% The range of the calibration reference values", ...
                    "calY = " + calY + "(:, " + obj.ResponseIndex + ");", ...
                    "yRange = [min(calY) max(calY)];"];
            end
            lines(end+1) = "outside = predicted < yRange(1) | predicted > yRange(2);";

            % T² and Q.
            lines(end+1) = "";
            if obj.LatentNote == ""
                note = "% Hotelling T² and Q of the new rows against the calibration rows (sampleDiagnostics)";
                modelY = "[" + calY + "; nan(n, size(" + calY + ", 2))]";
                response = obj.ResponseIndex;
                if numel(obj.ModelColumns) < size(obj.CalY, 2)
                    % A model of one response of several: calY of the script is that column.
                    note = note + "; the model was fitted on this response only";
                    modelY = "[calY; nan(n, 1)]";
                    response = 1;
                end
                lines = [lines, note, ...
                    "[sampleTable, modelLimits] = patworks.diagnostics.sampleDiagnostics(" + n.Fitted + ", [" + calX + "; " + newX + "], ...", ...
                    "    Y=" + modelY + ", TrainingRows=1:size(" + calX + ", 1), " + ...
                        "Response=" + response + ", Confidence=" + numberText(state.Confidence) + metaArg + ");", ...
                    "newRows = size(" + calX + ", 1) + (1:n);", ...
                    "t2 = sampleTable.T2(newRows);", ...
                    "q = sampleTable.Q(newRows);", ...
                    "limitT2 = modelLimits.T2PredictionLimit;   % the limit of a new row", ...
                    "limitQ = modelLimits.QCritical;"];
            else
                lines = [lines, "% No T² and Q: " + obj.LatentNote, ...
                    "t2 = nan(n, 1);", "q = nan(n, 1);", "limitT2 = NaN;", "limitQ = NaN;"];
            end

            % Monitoring rule.
            lines(end+1) = "";
            if state.Chart ~= "none"
                rule = upper(state.Chart);
                lines(end+1) = "% " + rule + " of the residuals in order (ResidualControlChart, target 0)";
                if ~isempty(obj.CV)
                    lines(end+1) = "calResiduals = " + n.CV + ".OutOfFoldPredictions(:, " + obj.cvColumn() + ...
                        ") - calY;   % the CV residuals of the calibration rows";
                else
                    lines = [lines, "calPredicted = predict(" + n.Fitted + ", " + n.Calibration + obj.calibrationMetaArg() + ");", ...
                        "calResiduals = calPredicted(:, " + obj.PredColumn + ") - calY;   % the fit residuals"];
                end
                lines = [lines, "chart = fit(patworks.monitoring.ResidualControlChart(), calResiduals, Target=0);", ...
                    "[~, sequence] = sort(order);", ...
                    "chartOut = update(chart, residual(sequence));", ...
                    "alarm = false(n, 1);", ...
                    "alarm(sequence) = chartOut." + rule + "Alarm;"];
            else
                lines = [lines, "% No monitoring rule", "alarm = false(n, 1);"];
            end

            % Flags and reasons.
            ruleText = "chart alarm";
            if state.Chart ~= "none"
                ruleText = upper(state.Chart) + " alarm";
            end
            lines = [lines, "", "% Flags and the reason of each", ...
                "t2Flag = t2 > limitT2;", ...
                "qFlag = q > limitQ;", ...
                "flagged = t2Flag | qFlag | outside | alarm;", ...
                "parts = [""T² "" + compose(""%.3g"", t2) + "" > "" + compose(""%.3g"", limitT2), " + ...
                    """Q "" + compose(""%.3g"", q) + "" > "" + compose(""%.3g"", limitQ), ...", ...
                "    ""prediction "" + compose(""%.3g"", predicted) + "" outside the calibration range "" + " + ...
                    "compose(""%.3g"", yRange(1)) + "" to "" + compose(""%.3g"", yRange(2)), " + ...
                    "repmat(" + textLiteral(ruleText) + ", n, 1)];", ...
                "parts(~[t2Flag, qFlag, outside, alarm]) = """";", ...
                "reason = strings(n, 1);", ...
                "for k = 1:n", ...
                "    reason(k) = strjoin(parts(k, parts(k, :) ~= """"), ""; "");", ...
                "end", ...
                "flags = table((1:n).', ids, t2Flag, qFlag, outside, alarm, flagged, DimensionNames=[""Sample"" ""Variables""], ...", ...
                "    VariableNames=[""Row"" ""SampleID"" ""T2"" ""Q"" ""Range"" ""Chart"" ""Flagged""]);"];
            if hasReference
                lines = [lines, "predictions = table((1:n).', ids, order, predicted, observed, residual, t2, q, flagged, reason, " + ...
                    "DimensionNames=[""Sample"" ""Variables""], ...", ...
                    "    VariableNames=[""Row"" ""SampleID"" ""Order"" ""Predicted"" ""Reference"" ""Residual"" ""T2"" ""Q"" ""Flagged"" ""Reason""]);"];
            else
                lines = [lines, "predictions = table((1:n).', ids, order, predicted, t2, q, flagged, reason, " + ...
                    "DimensionNames=[""Sample"" ""Variables""], ...", ...
                    "    VariableNames=[""Row"" ""SampleID"" ""Order"" ""Predicted"" ""T2"" ""Q"" ""Flagged"" ""Reason""]);"];
            end
            computed = obj.computeFor(state);
            lines(end+1) = "limits = struct(""Confidence"", " + numberText(state.Confidence) + ", ""T2"", limitT2, " + ...
                """Q"", limitQ, ""YRange"", yRange, ""Chart"", " + textLiteral(state.Chart) + ", ""Skipped"", " + ...
                stringsLiteral(computed.Limits.Skipped) + ");";

            % Statistics.
            if ~isempty(computed.Statistics)
                lines = [lines, "", "% Accuracy of the new rows with a reference (RMSEP, bias, SEP; RPD is RPDP = SD/RMSE)", ...
                    "known = isfinite(observed);", ...
                    "summary = patworks.metrics.regressionStatistics(observed(known), predicted(known), " + ...
                        "Cohorts=repmat(""New"", nnz(known), 1));", ...
                    "statistics = summary.Summary(:, [""Cohort"" ""N"" ""RMSE"" ""Bias"" ""SEP"" ""R2"" ""Slope"" ""Intercept"" ""Syx"" ""ReferenceSD"" ""RPD""]);"];
            else
                lines = [lines, "statistics = [];"];
            end
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the predictions you hand back
            %   R = patworks.app.Predict.pick(FITTED, NEWDATA, ...) opens the
            %   window like patworks.app.Predict(FITTED, NEWDATA, ...) and
            %   waits. R is result(APP) when you press "Use predictions" and
            %   [] when you close the window.
            %
            %   See also result, commit
            args = varargin;
            given = ["FittedName", "VariableName"];
            isText = @(a) isStringScalar(a) || (ischar(a) && isrow(a));
            for k = 1:min(2, numel(args))
                name = "";
                try
                    name = string(inputname(k));
                catch
                    % An expression, or fewer inputs.
                end
                if strlength(name) > 0 && ~isText(args{k}) && ...
                        ~any(cellfun(@(a) isText(a) && strcmpi(a, given(k)), args))
                    args = [args, {char(given(k)), name}]; %#ok<AGROW>
                end
            end
            app = patworks.app.Predict(args{:});
            value = app.waitForResult();
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Check the candidate; compute its checks (kept per state).
            if ~(isnumeric(candidate.Confidence) && isscalar(candidate.Confidence) && ...
                    isfinite(candidate.Confidence) && candidate.Confidence > 0 && candidate.Confidence < 1)
                error('patworks:app:Confidence', 'Confidence must be a number between 0 and 1 (e.g. 0.95).');
            end
            if ~ismember(candidate.Chart, obj.ChartNames)
                error('patworks:app:Chart', 'Chart must be "none", "ewma" or "cusum".');
            end
            if candidate.Chart ~= "none" && obj.ChartNote ~= ""
                error('patworks:app:ChartNeedsReference', 'No %s chart: it needs %s.', upper(candidate.Chart), obj.ChartNote);
            end
            obj.computeFor(candidate);
        end

        function fields = restoreFields(obj)
            fields = struct('Highlighted', obj.Highlighted);
        end

        function state = restoreState(obj, restore, sameInput)
            fields = restore.Fields;
            % The marked row is a row number: it names the same sample only on the same inputs.
            if sameInput && isfield(fields, 'Highlighted') && isnumeric(fields.Highlighted) && ...
                    isscalar(fields.Highlighted) && ...
                    fields.Highlighted >= 0 && fields.Highlighted <= numel(obj.Predicted) && ...
                    fields.Highlighted == fix(fields.Highlighted)
                obj.Highlighted = fields.Highlighted;
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            if ~(isstruct(state) && isscalar(state) && all(isfield(state, {'Confidence', 'Chart'})))
                error('patworks:app:RestoreFormat', 'This Restore holds no Predict state.');
            end
            state = struct('Confidence', double(state.Confidence), 'Chart', string(state.Chart));
        end

        function stamp = inputStamp(obj)
            if obj.StampCache == ""
                obj.StampCache = patworks.app.internal.AppWindow.fingerprint(obj.Fitted, obj.NewInput, ...
                    obj.CalInput, obj.CalY, obj.Observed, obj.OrderValues, obj.CV, obj.ResponseIndex);
            end
            stamp = obj.StampCache;
        end

        function draw(obj)
            computed = obj.computeFor(obj.State);
            obj.syncControls(computed);
            obj.phase("controls");
            key = obj.stateKey(obj.State);
            if key ~= obj.Drawn
                obj.Drawn = key;
                obj.drawOrder(computed);
                obj.drawInfluence(computed);
                obj.fillTable(computed);
                obj.phase("plots and table");
            end
            rows = zeros(1, 0);
            if obj.Highlighted > 0
                rows = obj.Highlighted;
            end
            obj.Views.Order.highlight(rows);
            influence = zeros(1, 0);
            if obj.Highlighted > 0 && obj.Views.Influence.NumPoints > numel(obj.Predicted)
                influence = size(obj.CalX, 1) + obj.Highlighted;
            elseif obj.Highlighted > 0 && obj.Views.Influence.NumPoints == numel(obj.Predicted)
                influence = obj.Highlighted;
            end
            obj.Views.Influence.highlight(influence);
            selected = zeros(1, 0);
            if obj.Highlighted > 0
                selected = obj.Highlighted;
            end
            if ~isequal(reshape(obj.UI.Table.Selection, 1, []), selected)
                obj.UI.Table.Selection = selected;
                if ~isempty(selected)
                    scroll(obj.UI.Table, 'row', selected);
                end
            end
            obj.phase("selection");
        end

        function tf = sameResult(~, a, b)
            tf = isequaln(a, b);
        end

        function text = describeResult(obj, ~)
            computed = obj.computeFor(obj.State);
            text = sprintf('the predictions of %d new rows (%d flagged)', height(computed.Flags), ...
                nnz(computed.Flags.Flagged));
        end

        function navigate(obj, offset)
            count = numel(obj.Predicted);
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
            % F marks the next flagged row; Esc clears the mark.
            handled = false;
            if ~isempty(event.Modifier)
                return
            end
            switch lower(string(event.Key))
                case "f"
                    handled = true;
                    obj.nextFlagged();
                case "escape"
                    if obj.Highlighted > 0
                        handled = true;
                        obj.highlightSample(0);
                    end
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "F", "Mark the next flagged sample"; ...
                "↑ ↓", "Mark the previous or next new row"; ...
                "Ctrl+C", "Copy the predictions as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help; clear the marked sample"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click", "A point or a table row: name the sample and its reason in every view"; ...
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
            if patworks.internal.isClassifier(fitted)
                error('patworks:app:Task', ...
                    'Predict takes a regression model; for a classifier use patworks.app.Validation.');
            end
            obj.Fitted = fitted;
        end

        function readNewData(obj, data)
            if isa(data, 'patworks.SpectralData')
                obj.IsNewData = true;
                obj.NewX = data.X;
                obj.IDs = reshape(string(data.SampleID), [], 1);
            elseif isnumeric(data) && ismatrix(data) && isreal(data) && ~isempty(data)
                obj.NewX = double(data);
                count = size(data, 1);
                obj.IDs = "Sample " + string((1:count).');
            else
                error('patworks:app:DataType', ...
                    'Pass the new data as a patworks.SpectralData or a numeric samples-by-variables matrix.');
            end
            if isempty(obj.NewX)
                error('patworks:app:DataType', 'The new data has no rows.');
            end
            obj.NewInput = data;
        end

        function readCalibration(obj, cal, calY)
            if isempty(cal) && ~isa(cal, 'patworks.SpectralData')
                if ~isempty(calY)
                    error('patworks:app:CalibrationY', 'CalibrationY= goes with a matrix Calibration=.');
                end
                if obj.IsNewData
                    obj.Meta = rmfield(metadata(obj.NewInput), 'SampleIDs');
                    obj.MetaFrom = "new";
                end
                return
            end
            if isa(cal, 'patworks.SpectralData')
                if ~isempty(calY)
                    error('patworks:app:CalibrationY', ...
                        'A SpectralData calibration carries its responses; CalibrationY= is for a matrix.');
                end
                if cal.NumResponses == 0
                    error('patworks:app:NoResponse', 'The calibration data has no response (Y).');
                end
                obj.IsCalData = true;
                obj.CalX = cal.X;
                obj.CalY = cal.Y;
                obj.CalIDs = reshape(string(cal.SampleID), [], 1);
                obj.Meta = rmfield(metadata(cal), 'SampleIDs');
                obj.MetaFrom = "cal";
                obj.CalName = cal.Name;
            elseif isnumeric(cal) && ismatrix(cal) && isreal(cal)
                calY = double(calY);
                obj.CalYIsVector = isvector(calY);
                if isvector(calY)
                    calY = calY(:);
                end
                if isempty(calY) || size(calY, 1) ~= size(cal, 1)
                    error('patworks:app:CalibrationY', ...
                        'A matrix Calibration= needs CalibrationY= with one row per calibration row (%d).', size(cal, 1));
                end
                obj.CalX = double(cal);
                obj.CalY = calY;
                obj.CalIDs = "Calibration " + string((1:size(cal, 1)).');
                if obj.IsNewData
                    obj.Meta = rmfield(metadata(obj.NewInput), 'SampleIDs');
                    obj.MetaFrom = "new";
                end
            else
                error('patworks:app:Calibration', ...
                    'Calibration= takes the calibration data: a patworks.SpectralData or a numeric matrix with CalibrationY=.');
            end
            if size(obj.CalX, 1) < 2
                error('patworks:app:TooFewSamples', 'The calibration needs at least two rows.');
            end
            obj.CalInput = cal;
            obj.checkAxis(cal);
        end

        function checkAxis(obj, cal)
            % The new spectra must be on the calibration's variables (and axis).
            newWidth = size(obj.NewX, 2);
            calWidth = size(obj.CalX, 2);
            if newWidth ~= calWidth
                error('patworks:app:AxisMismatch', ...
                    'The new data has %d variables; the calibration has %d. Resample the new spectra onto the calibration axis (resample(newData, cal)).', ...
                    newWidth, calWidth);
            end
            if ~(obj.IsNewData && obj.IsCalData)
                return
            end
            a = obj.NewInput.Axis;
            b = cal.Axis;
            scale = max(1, max(abs(b)));
            if any(abs(a - b) > 1e-9 * scale)
                error('patworks:app:AxisMismatch', ...
                    'The new data runs from %g to %g %s; the calibration from %g to %g %s. Resample the new spectra onto the calibration axis (resample(newData, cal)).', ...
                    a(1), a(end), obj.NewInput.AxisUnits, b(1), b(end), cal.AxisUnits);
            end
            units = [obj.NewInput.AxisUnits, cal.AxisUnits];
            if all(strlength(units) > 0) && units(1) ~= units(2)
                error('patworks:app:AxisMismatch', 'The new data''s axis is in %s; the calibration''s in %s.', ...
                    units(1), units(2));
            end
        end

        function readResponse(obj, response)
            if isempty(response)
                response = 1;
            end
            if isstring(response) || ischar(response)
                if ~obj.IsCalData
                    error('patworks:app:Response', 'A response is named only with a SpectralData Calibration=; give its number.');
                end
                index = find(obj.CalInput.ResponseNames == string(response), 1);
                if isempty(index)
                    error('patworks:app:Response', 'No response named "%s" (the calibration has %s).', ...
                        string(response), strjoin(obj.CalInput.ResponseNames, ", "));
                end
                response = index;
            end
            limit = Inf;
            if ~isempty(obj.CalY)
                limit = size(obj.CalY, 2);
            end
            if ~(isnumeric(response) && isscalar(response) && isreal(response) && response == fix(response) && ...
                    response >= 1 && response <= limit)
                error('patworks:app:Response', 'Response must be a response number (1 to %g) or a response name.', limit);
            end
            obj.ResponseIndex = double(response);
            if obj.IsCalData
                obj.ResponseLabel = obj.CalInput.responseLabel(obj.ResponseIndex);
                obj.Units = obj.CalInput.ResponseUnits(min(end, obj.ResponseIndex));
                if ismissing(obj.Units)
                    obj.Units = "";
                end
            elseif obj.ResponseIndex > 1
                obj.ResponseLabel = "y" + obj.ResponseIndex;
            end
        end

        function predictNew(obj)
            try
                if obj.IsNewData
                    predicted = predict(obj.Fitted, obj.NewInput);
                elseif ~isempty(obj.Meta)
                    predicted = predict(obj.Fitted, obj.NewInput, Metadata=obj.Meta);
                else
                    predicted = predict(obj.Fitted, obj.NewInput);
                end
            catch problem
                error('patworks:app:Prediction', 'The model cannot predict the new data: %s', problem.message);
            end
            if ~(isnumeric(predicted) && size(predicted, 1) == size(obj.NewX, 1))
                error('patworks:app:Task', 'Predict takes a regression model with numeric predictions.');
            end
            columns = size(predicted, 2);
            if columns == 1
                obj.PredColumn = 1;
            elseif obj.ResponseIndex <= columns
                obj.PredColumn = obj.ResponseIndex;
            else
                error('patworks:app:Response', 'The model predicts %d responses; Response %d is not one of them.', ...
                    columns, obj.ResponseIndex);
            end
            obj.Predicted = double(predicted(:, obj.PredColumn));
            obj.NumOutputs = columns;
            if ~isempty(obj.CalY)
                % The responses the model was fitted on, by the rule of
                % Diagnostics: the selected one for a single-output model,
                % every one when it predicts as many as the calibration has.
                if columns == 1
                    obj.ModelColumns = obj.ResponseIndex;
                elseif columns == size(obj.CalY, 2)
                    obj.ModelColumns = 1:columns;
                end
                y = obj.CalY(:, obj.ResponseIndex);
                y = y(isfinite(y));
                if ~isempty(y)
                    obj.YRange = [min(y) max(y)];
                end
            end
        end

        function readReference(obj, reference)
            if isempty(reference)
                obj.Observed = [];
                return
            end
            count = numel(obj.Predicted);
            if ~(isnumeric(reference) && isreal(reference) && isvector(reference) && numel(reference) == count)
                error('patworks:app:ReferenceSize', ...
                    'Reference= must hold one reference value per new row (%d; NaN where there is none).', count);
            end
            obj.Observed = double(reference(:));
        end

        function readOrder(obj, order)
            count = numel(obj.Predicted);
            if isempty(order) && ~(isstring(order) || ischar(order))
                order = "auto";
            end
            if (isstring(order) && isscalar(order)) || (ischar(order) && (isrow(order) || isempty(order)))
                name = string(order);
                if lower(name) == "auto"
                    name = "row";
                    if obj.IsNewData && ismember('Time', obj.NewInput.Samples.Properties.VariableNames)
                        time = obj.NewInput.Samples.Time;
                        if isnumeric(time) || isdatetime(time)
                            name = "Time";
                        end
                    end
                end
                if lower(name) == "row"
                    obj.OrderKind = "row";
                    values = (1:count).';
                else
                    if ~obj.IsNewData || ~ismember(char(name), obj.NewInput.Samples.Properties.VariableNames)
                        error('patworks:app:OrderColumn', ...
                            'Order= "%s" names no Samples column of the new data (or give "row", or one value per row).', name);
                    end
                    values = obj.NewInput.Samples.(char(name));
                    obj.OrderKind = "column";
                    obj.OrderColumn = name;
                end
            else
                values = order;
                obj.OrderKind = "given";
            end
            if ~((isnumeric(values) && isreal(values)) || isdatetime(values)) || ~isvector(values) || numel(values) ~= count
                error('patworks:app:OrderSize', ...
                    'The order must hold one number or datetime per new row (%d).', count);
            end
            values = values(:);
            if isdatetime(values)
                if any(isnat(values))
                    error('patworks:app:OrderSize', 'The order has missing times (NaT).');
                end
                obj.OrderX = hours(values - min(values));
                obj.OrderLabel = "Time (h from the first sample)";
            else
                if any(~isfinite(values))
                    error('patworks:app:OrderSize', 'The order must be finite numbers.');
                end
                obj.OrderX = double(values);
                switch obj.OrderKind
                    case "column"
                        obj.OrderLabel = obj.OrderColumn;
                    case "given"
                        obj.OrderLabel = "Order";
                end
            end
            obj.OrderValues = values;
        end

        function readCV(obj, cv)
            obj.CV = [];
            if ~isempty(cv)
                rows = size(obj.CalX, 1);
                if isempty(obj.CalInput) || ~isstruct(cv) || ~isscalar(cv) || ~isfield(cv, 'OutOfFoldPredictions') || ...
                        size(cv.OutOfFoldPredictions, 1) ~= rows
                    error('patworks:app:CVRows', ...
                        'CV= must be the crossValidate result of the model on the calibration rows (one out-of-fold prediction per row of Calibration=).');
                end
                obj.CV = cv;
            end
            if isempty(obj.Observed)
                obj.ChartNote = "the reference values of the new rows (Reference=)";
            elseif isempty(obj.CalInput)
                obj.ChartNote = "the calibration (Calibration=), whose residuals set the chart's spread";
            end
        end

        function readLatent(obj)
            support = patworks.diagnostics.sampleDiagnosticsSupport(obj.Fitted);
            obj.Support = support;
            if isempty(obj.CalInput)
                obj.LatentNote = "no calibration given (Calibration=)";
            elseif ~support.Supported
                obj.LatentNote = string(support.Reason);
            elseif ~all(ismember(["T2", "Q"], string(support.Available)))
                obj.LatentNote = "the model defines no T² and Q (" + string(support.ModelKind) + ")";
            elseif any(~isfinite(obj.NewX), 'all') || any(~isfinite(obj.CalX), 'all')
                obj.LatentNote = "the spectra have NaN or Inf values";
            elseif isempty(obj.ModelColumns)
                obj.LatentNote = sprintf(['the model predicts %d responses and the calibration has %d: give the ' ...
                    'calibration with the model''s responses only (cal.response(...))'], ...
                    obj.NumOutputs, size(obj.CalY, 2));
            elseif any(~isfinite(obj.CalY(:, obj.ModelColumns)), 'all')
                obj.LatentNote = "a calibration row has no finite reference value";
            end
        end

        function text = calibrationMetaArg(obj)
            % The Metadata argument of the calibration prediction (a matrix calibration).
            text = "";
            if ~obj.IsCalData && ~isempty(obj.Meta)
                text = ", Metadata=meta";
            end
        end

        function k = cvColumn(obj)
            k = min(obj.ResponseIndex, size(obj.CV.OutOfFoldPredictions, 2));
        end

        % ---- computation ----------------------------------------------------

        function key = stateKey(~, state)
            key = string(sprintf('%.17g|%s', state.Confidence, state.Chart));
        end

        function computed = computeFor(obj, state)
            % Everything result() holds for STATE, as the generated code computes it.
            key = char(obj.stateKey(state));
            if isKey(obj.Cache, key)
                computed = obj.Cache(key);
                return
            end
            n = numel(obj.Predicted);
            predicted = obj.Predicted;
            yRange = obj.YRange;
            outside = predicted < yRange(1) | predicted > yRange(2);
            skipped = strings(1, 0);
            if isempty(obj.CalInput)
                skipped(end+1) = "Range: no calibration given (Calibration=)";
            end
            calT2 = [];
            calQ = [];
            if obj.LatentNote == ""
                % The responses the model was fitted on, and which of them this is.
                columns = obj.ModelColumns;
                args = {'Y', [obj.CalY(:, columns); nan(n, numel(columns))], 'TrainingRows', 1:size(obj.CalX, 1), ...
                    'Response', find(columns == obj.ResponseIndex, 1), 'Confidence', state.Confidence};
                if ~isempty(obj.Meta)
                    args = [args, {'Metadata', obj.Meta}];
                end
                [sampleTable, modelLimits] = patworks.diagnostics.sampleDiagnostics(obj.Fitted, ...
                    [obj.CalX; obj.NewX], args{:});
                newRows = size(obj.CalX, 1) + (1:n);
                t2 = sampleTable.T2(newRows);
                q = sampleTable.Q(newRows);
                calT2 = sampleTable.T2(1:size(obj.CalX, 1));
                calQ = sampleTable.Q(1:size(obj.CalX, 1));
                limitT2 = modelLimits.T2PredictionLimit;
                limitQ = modelLimits.QCritical;
            else
                t2 = nan(n, 1);
                q = nan(n, 1);
                limitT2 = NaN;
                limitQ = NaN;
                skipped(end+1) = "T² and Q: " + obj.LatentNote;
            end
            alarm = false(n, 1);
            residual = [];
            if ~isempty(obj.Observed)
                residual = predicted - obj.Observed;
            end
            ruleText = "chart alarm";
            if state.Chart ~= "none"
                ruleText = upper(state.Chart) + " alarm";
                chart = fit(patworks.monitoring.ResidualControlChart(), obj.chartReference(), Target=0);
                [~, sequence] = sort(obj.OrderValues);
                chartOut = update(chart, residual(sequence));
                alarm(sequence) = chartOut.(upper(state.Chart) + "Alarm");
            elseif obj.ChartNote ~= ""
                skipped(end+1) = "Chart: needs " + obj.ChartNote;
            end
            t2Flag = t2 > limitT2;
            qFlag = q > limitQ;
            flagged = t2Flag | qFlag | outside | alarm;
            parts = ["T² " + compose("%.3g", t2) + " > " + compose("%.3g", limitT2), ...
                "Q " + compose("%.3g", q) + " > " + compose("%.3g", limitQ), ...
                "prediction " + compose("%.3g", predicted) + " outside the calibration range " + ...
                compose("%.3g", yRange(1)) + " to " + compose("%.3g", yRange(2)), repmat(ruleText, n, 1)];
            parts(~[t2Flag, qFlag, outside, alarm]) = "";
            reason = strings(n, 1);
            for k = 1:n
                reason(k) = strjoin(parts(k, parts(k, :) ~= ""), "; ");
            end
            ids = obj.IDs;
            order = obj.OrderValues;
            flags = table((1:n).', ids, t2Flag, qFlag, outside, alarm, flagged, DimensionNames=["Sample" "Variables"], ...
                VariableNames=["Row" "SampleID" "T2" "Q" "Range" "Chart" "Flagged"]);
            statistics = [];
            if isempty(obj.Observed)
                predictions = table((1:n).', ids, order, predicted, t2, q, flagged, reason, ...
                    DimensionNames=["Sample" "Variables"], ...
                    VariableNames=["Row" "SampleID" "Order" "Predicted" "T2" "Q" "Flagged" "Reason"]);
            else
                observed = obj.Observed;
                predictions = table((1:n).', ids, order, predicted, observed, residual, t2, q, flagged, reason, ...
                    DimensionNames=["Sample" "Variables"], ...
                    VariableNames=["Row" "SampleID" "Order" "Predicted" "Reference" "Residual" "T2" "Q" "Flagged" "Reason"]);
                known = isfinite(observed);
                if nnz(known) >= 2
                    summary = patworks.metrics.regressionStatistics(observed(known), predicted(known), ...
                        Cohorts=repmat("New", nnz(known), 1));
                    statistics = summary.Summary(:, ["Cohort" "N" "RMSE" "Bias" "SEP" "R2" "Slope" "Intercept" "Syx" "ReferenceSD" "RPD"]);
                else
                    skipped(end+1) = "Statistics: fewer than two new rows have a reference";
                end
            end
            limits = struct("Confidence", state.Confidence, "T2", limitT2, "Q", limitQ, "YRange", yRange, ...
                "Chart", state.Chart, "Skipped", skipped);
            computed = struct('Predictions', predictions, 'Flags', flags, 'Limits', limits, ...
                'Statistics', [], 'CalT2', calT2, 'CalQ', calQ);
            computed.Statistics = statistics;
            obj.Cache(key) = computed;
        end

        function residuals = chartReference(obj)
            % The calibration residuals the chart learns its spread from.
            if isempty(obj.ChartReference)
                calY = obj.CalY(:, obj.ResponseIndex);
                if ~isempty(obj.CV)
                    obj.ChartReference = obj.CV.OutOfFoldPredictions(:, obj.cvColumn()) - calY;
                else
                    if obj.IsCalData
                        calPredicted = predict(obj.Fitted, obj.CalInput);
                    elseif ~isempty(obj.Meta)
                        calPredicted = predict(obj.Fitted, obj.CalInput, Metadata=obj.Meta);
                    else
                        calPredicted = predict(obj.Fitted, obj.CalInput);
                    end
                    obj.ChartReference = calPredicted(:, obj.PredColumn) - calY;
                end
            end
            residuals = obj.ChartReference;
        end

        % ---- code ---------------------------------------------------------

        function [n, lines] = codeNames(obj)
            % The input names of the script; an input named like a variable the
            % script assigns is first copied to a free name.
            n = obj.Names;
            lines = strings(1, 0);
            assigned = ["meta", "calResponses", "predicted", "ids", "observed", "residual", "calY", "yRange", "outside", ...
                "sampleTable", "modelLimits", "newRows", "t2", "q", "limitT2", "limitQ", "calResiduals", ...
                "calPredicted", "chart", "sequence", "chartOut", "alarm", "t2Flag", "qFlag", "flagged", "parts", ...
                "reason", "k", "flags", "predictions", "limits", "known", "summary", "statistics"];
            used = ["Fitted", "Data"];
            if ~isempty(obj.CalInput)
                used = [used, "Calibration"];
                if ~obj.IsCalData
                    used = [used, "CalibrationY"];
                end
            end
            if ~isempty(obj.Observed)
                used = [used, "Reference"];
            end
            if ~isempty(obj.CV)
                used = [used, "CV"];
            end
            if obj.OrderKind == "given"
                used = [used, "Order"];
            end
            % "order" and "n" are assigned before any input but these is read.
            assigned = [assigned, "n", "order"];
            taken = assigned;
            for field = used
                taken(end+1) = n.(field); %#ok<AGROW>
            end
            for field = used
                name = n.(field);
                if ismember(name, assigned) && ~(field == "Order" && name == "order")
                    fresh = matlab.lang.makeUniqueStrings(name + "Input", taken);
                    lines(end+1) = fresh + " = " + name + ";"; %#ok<AGROW>
                    taken(end+1) = fresh; %#ok<AGROW>
                    n.(field) = fresh;
                end
            end
        end

        % ---- window -------------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            side.RowHeight = {row, 'fit', heading, row, row, 'fit', heading, 'fit', row, heading, 'fit', '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            side.Scrollable = 'on';
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};

            obj.UI.Summary = uilabel(side, 'Text', '', 'FontColor', T.MutedText, 'Tag', 'Summary');
            inputs = obj.inputSummary();
            obj.UI.Inputs = uilabel(side, 'Text', inputs, 'Tooltip', inputs, 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'Inputs', 'VerticalAlignment', 'top');

            T.heading(side, 'Checks');
            confidenceRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 90}, plain{:});
            uilabel(confidenceRow, 'Text', 'Confidence of the T² and Q limits', 'FontColor', T.Text);
            obj.UI.Confidence = uieditfield(confidenceRow, 'numeric', 'Tag', 'Confidence', ...
                'Limits', [0 1], 'LowerLimitInclusive', 'off', 'UpperLimitInclusive', 'off', ...
                'ValueDisplayFormat', '%.3g', 'Value', obj.State.Confidence, ...
                'Tooltip', 'Confidence of the Hotelling T² and Q limits (sampleDiagnostics)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setConfidence(source.Value)));
            chartRow = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 90}, plain{:});
            uilabel(chartRow, 'Text', 'Monitoring rule on the residuals', 'FontColor', T.Text);
            tip = 'EWMA or CUSUM of the residuals in order (patworks.monitoring.ResidualControlChart, target 0)';
            if obj.ChartNote ~= ""
                tip = char("Needs " + obj.ChartNote);
            end
            obj.UI.Chart = uidropdown(chartRow, 'Tag', 'Chart', 'Items', {'None', 'EWMA', 'CUSUM'}, ...
                'ItemsData', cellstr(obj.ChartNames), 'Tooltip', tip, ...
                'Enable', matlab.lang.OnOffSwitchState(obj.ChartNote == ""), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setChart(source.Value)));
            obj.UI.Checks = uilabel(side, 'Text', '', 'WordWrap', 'on', 'FontColor', T.Text, ...
                'Tag', 'Checks', 'VerticalAlignment', 'top');

            T.heading(side, 'Marked sample');
            obj.UI.Sample = uilabel(side, 'Text', 'Click a point or a table row.', 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'SampleText', 'VerticalAlignment', 'top');
            buttons = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', '1x'}, plain{:});
            obj.UI.NextFlagged = uibutton(buttons, 'Text', 'Next flagged', 'Tag', 'NextFlagged', ...
                'Tooltip', 'Mark the next flagged sample (F)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.nextFlagged()));
            uibutton(buttons, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show every point again (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));

            T.heading(side, 'Accuracy (Reference=)');
            obj.UI.Statistics = uilabel(side, 'Text', '', 'WordWrap', 'on', 'FontColor', T.Text, ...
                'Tag', 'Statistics', 'VerticalAlignment', 'top');

            obj.buildPlots();
        end

        function buildPlots(obj)
            T = patworks.app.internal.AppTheme;
            area = obj.Layout.Plots;
            panel = uigridlayout(area, [2 1], 'RowHeight', {'1x', 200}, 'Padding', [0 0 0 0], ...
                'RowSpacing', T.Spacing / 2, 'BackgroundColor', T.Background, 'Tag', 'PredictView');
            panel.Layout.Row = 1;
            panel.Layout.Column = 1;
            holder = uipanel(panel, 'BorderType', 'none', 'BackgroundColor', T.Background, 'Tag', 'PlotArea');
            layout = tiledlayout(holder, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
            obj.Layout.Stack = layout;
            yLabel = "Predicted " + obj.ResponseLabel;
            % Side by side in a 1024 px window each plot is about 250 px
            % wide: the info line is broken at its " · " separators into
            % lines of at most 30 characters (TileHeader, as in Explore),
            % so it stays clear of the axes toolbar at the top right.
            header = {'FixedHeader', true, 'InfoLines', 2, 'InfoWidth', 30};
            obj.Views.Order = patworks.app.internal.ScatterView(nexttile(layout, 1), header{:}, ...
                Title=obj.orderTitle(), ...
                XLabel=obj.OrderLabel, YLabel=yLabel, Tag="OrderPlot", MaxLabels=1, ...
                LegendLocation="corner", LegendRow=0.03);
            obj.Views.Influence = patworks.app.internal.ScatterView(nexttile(layout, 2), header{:}, ...
                Title="T² vs Q (influence)", XLabel="Hotelling T²", YLabel="Q residual", ...
                Tag="InfluencePlot", MaxLabels=1, LegendLocation="corner", LegendRow=0.03);
            ax = obj.Views.Order.Axes;
            blue = patworks.plot.internal.roleStyle("Calibration");
            obj.UI.Band = yregion(ax, 0, 1, 'FaceColor', blue, 'FaceAlpha', 0.08, 'EdgeColor', 'none', ...
                'HandleVisibility', 'off', 'HitTest', 'off', 'PickableParts', 'none', 'Tag', 'CalibrationRange', ...
                'Visible', 'off');
            obj.UI.Table = uitable(panel, 'Tag', 'Predictions', 'RowName', {}, 'FontSize', T.HeaderFontSize, ...
                'ColumnSortable', false, 'SelectionType', 'row', 'Multiselect', 'off', ...
                'SelectionChangedFcn', @(~, event) obj.guarded(@() obj.onTableSelection(event)));
            for name = ["Order", "Influence"]
                view = obj.Views.(name);
                obj.Axes.(name) = view.Axes;
                obj.own(view);
                view.ResetFcn = @() obj.guarded(@() obj.resetView());
                obj.own(listener(view, 'PointsClicked', @(source, data) ...
                    obj.guarded(@() obj.onPointsClicked(source, data))));
            end
        end

        function syncControls(obj, computed)
            state = obj.State;
            T = patworks.app.internal.AppTheme;
            flags = computed.Flags;
            n = height(flags);
            summary = sprintf('%d new rows · %d flagged', n, nnz(flags.Flagged));
            if obj.IsNewData && strlength(obj.NewInput.Name) > 0
                summary = obj.NewInput.Name + "  ·  " + summary;
            end
            set(obj.UI.Summary, 'Text', summary, 'Tooltip', summary, ...
                'FontColor', ifElse(any(flags.Flagged), T.Error, T.MutedText));
            obj.UI.NextFlagged.Enable = matlab.lang.OnOffSwitchState(any(flags.Flagged));
            if obj.UI.Confidence.Value ~= state.Confidence
                obj.UI.Confidence.Value = state.Confidence;
            end
            if ~strcmp(obj.UI.Chart.Value, state.Chart)
                obj.UI.Chart.Value = char(state.Chart);
            end
            limits = computed.Limits;
            percent = sprintf('%g %%', 100 * state.Confidence);
            lines = strings(0, 1);
            if obj.LatentNote == ""
                lines(end+1) = sprintf('T² above %.3g (%s, new-row limit): %d', limits.T2, percent, nnz(flags.T2));
                lines(end+1) = sprintf('Q above %.3g (%s): %d', limits.Q, percent, nnz(flags.Q));
            else
                lines(end+1) = "T² and Q: not checked, " + obj.LatentNote;
            end
            if isempty(obj.CalInput)
                lines(end+1) = "Range: not checked, no calibration given";
            else
                lines(end+1) = sprintf('Outside the calibration range %.3g to %.3g: %d', limits.YRange, nnz(flags.Range));
            end
            if state.Chart ~= "none"
                lines(end+1) = sprintf('%s alarm: %d', upper(state.Chart), nnz(flags.Chart));
            elseif obj.ChartNote ~= ""
                lines(end+1) = "Chart: off (needs " + obj.ChartNote + ")";
            else
                lines(end+1) = "Chart: none";
            end
            text = strjoin(lines, newline);
            set(obj.UI.Checks, 'Text', text, 'Tooltip', text);
            sample = "Click a point or a table row (F: the next flagged).";
            color = T.MutedText;
            if obj.Highlighted > 0
                sample = obj.sampleText(obj.Highlighted);
                reason = computed.Predictions.Reason(obj.Highlighted);
                if reason ~= ""
                    sample = sample + newline + "Flagged: " + reason;
                    color = T.Error;
                else
                    sample = sample + newline + "No check failed.";
                    if ~obj.isChecked(state)
                        sample = obj.sampleText(obj.Highlighted) + newline + "Not checked.";
                    end
                    color = T.Text;
                end
            end
            set(obj.UI.Sample, 'Text', sample, 'Tooltip', sample, 'FontColor', color);
            stats = computed.Statistics;
            if isempty(stats)
                text = "No reference values: give Reference= for RMSEP, bias, SEP and RPDP.";
                if ~isempty(obj.Observed)
                    text = "Fewer than two new rows have a reference.";
                end
                set(obj.UI.Statistics, 'Text', text, 'FontColor', T.MutedText);
            else
                % A string: adding newline to a char vector adds its code.
                text = string(sprintf('RMSEP %.4g · bias %.3g · SEP %.4g\nR² %.3f · N %d%s', stats.RMSE, stats.Bias, ...
                    stats.SEP, stats.R2, stats.N, unitsText(obj.Units)));
                % As the Model and Validation windows: RPD of a test set is RPDP, as SD/RMSE.
                text = text + newline + "RPDP (SD/RMSE) " + shortNumber(stats.RPD) + ...
                    " · reference SD " + shortNumber(stats.ReferenceSD);
                set(obj.UI.Statistics, 'Text', text, 'FontColor', T.Text, ...
                    'Tooltip', ['patworks.metrics.regressionStatistics of the new rows with a reference; ' ...
                    'RPDP = SD of their references / RMSEP']);
            end
        end

        function drawOrder(obj, computed)
            view = obj.Views.Order;
            view.holdLegend(true);
            count = numel(obj.Predicted);
            view.setPoints(obj.OrderX, obj.Predicted, repmat("New", count, 1), obj.IDs);
            flagged = computed.Flags.Flagged;
            colors = repmat(newColor(), count, 1);
            colors(flagged, :) = repmat(coral(), nnz(flagged), 1);
            view.setColors(colors);
            passed = "Trusted · ";
            if ~obj.isChecked(obj.State)
                passed = "Not checked · ";
            end
            view.setKeys([passed + nnz(~flagged); "Flagged · " + nnz(flagged)], [newColor(); coral()]);
            info = sprintf('%d flagged', nnz(flagged));
            if all(isfinite(obj.YRange))
                info = sprintf('Range %.3g to %.3g · %s', obj.YRange, info);
            else
                info = "No calibration range · " + info;
            end
            view.setInfo(info);
            view.holdLegend(false);
            obj.drawRange();
        end

        function tf = isChecked(obj, state)
            % Did any check run? Without one no row can be called trusted.
            tf = obj.LatentNote == "" || all(isfinite(obj.YRange)) || state.Chart ~= "none";
        end

        function drawRange(obj)
            % The calibration range: a light band and its two edges (one limit curve, in the legend).
            view = obj.Views.Order;
            if ~all(isfinite(obj.YRange))
                view.setLimitCurve([], [], "");
                obj.UI.Band.Visible = 'off';
                return
            end
            x = obj.OrderX;
            span = max(x) - min(x);
            if span == 0
                span = 1;
            end
            edges = [min(x) - span, max(x) + span];
            view.setLimitCurve([edges, NaN, edges], [obj.YRange([1 1]), NaN, obj.YRange([2 2])], "Calibration range");
            set(obj.UI.Band, 'Value', obj.YRange, 'Visible', 'on');
            ax = view.Axes;
            % The edges reach past the data; the view stays on the data and the band.
            pad = 0.04 * span;
            low = min([obj.Predicted; obj.YRange(1)]);
            high = max([obj.Predicted; obj.YRange(2)]);
            yPad = 0.06 * max(high - low, eps(max(abs([low high]))) + 1e-12);
            set(ax, 'XLim', [min(x) - pad, max(x) + pad], 'YLim', [low - yPad, high + yPad]);
        end

        function drawInfluence(obj, computed)
            view = obj.Views.Influence;
            if obj.LatentNote ~= ""
                view.setPoints(zeros(0, 1), zeros(0, 1), strings(0, 1), strings(0, 1));
                view.setPrompt("T² and Q not checked: " + obj.LatentNote);
                return
            end
            view.setPrompt("");
            view.holdLegend(true);
            limits = computed.Limits;
            x = [computed.CalT2; computed.Predictions.T2];
            y = [computed.CalQ; computed.Predictions.Q];
            % One cohort: the colours name calibration, trusted and flagged rows.
            calibration = numel(computed.CalT2);
            view.setPoints(x, y, repmat("Calibration", numel(x), 1), [obj.CalIDs; obj.IDs]);
            flagged = computed.Flags.Flagged;
            colors = [repmat(calColor(), calibration, 1); repmat(newColor(), numel(flagged), 1)];
            colors(calibration + find(flagged), :) = repmat(coral(), nnz(flagged), 1);
            view.setColors(colors);
            view.setKeys(["Calibration · " + calibration; "New · trusted · " + nnz(~flagged); ...
                "New · flagged · " + nnz(flagged)], [calColor(); newColor(); coral()]);
            positive = all([x; y] > 0) && all(isfinite([x; y]));
            if positive
                view.setAxisScale("log", "log");
                view.Axes.XLabel.String = 'Hotelling T² (log)';
                view.Axes.YLabel.String = 'Q residual (log)';
            else
                view.setAxisScale("linear", "linear");
            end
            view.setLimitLines(limits.T2, limits.Q, sprintf('%g %% limits', 100 * limits.Confidence));
            view.setInfo(sprintf('T² limit %.3g (new rows) · Q limit %.3g', limits.T2, limits.Q));
            view.holdLegend(false);
        end

        function fillTable(obj, computed)
            p = computed.Predictions;
            n = height(p);
            if isdatetime(p.Order)
                order = cellstr(string(p.Order));
            else
                order = cellstr(compose("%g", p.Order));
            end
            flagText = strings(n, 1);
            names = ["T2", "Q", "Range", "Chart"];
            shown = ["T²", "Q", "range", "chart"];
            for k = 1:4
                hit = computed.Flags.(names(k));
                flagText(hit) = flagText(hit) + " " + shown(k);
            end
            flagText = strip(flagText);
            cells = [cellstr(string(p.Row)), cellstr(p.SampleID), order, cellstr(compose("%.4g", p.Predicted))];
            columns = {'Row', 'SampleID', 'Order', 'Predicted'};
            if ismember('Reference', p.Properties.VariableNames)
                cells = [cells, cellstr(compose("%.4g", p.Reference)), cellstr(compose("%.3g", p.Residual))];
                columns = [columns, {'Reference', 'Pred − ref'}];   % Diagnostics has the other sign
            end
            cells = [cells, cellstr(compose("%.3g", p.T2)), cellstr(compose("%.3g", p.Q)), cellstr(flagText), ...
                cellstr(p.Reason)];
            columns = [columns, {'T²', 'Q', 'Flags', 'Reason'}];
            cells(strcmp(cells, 'NaN')) = {'–'};
            table = obj.UI.Table;
            removeStyle(table);
            widths = repmat({'auto'}, 1, numel(columns));
            widths{1} = 44;
            widths{end} = 360;
            set(table, 'Data', cells, 'ColumnName', columns, 'ColumnWidth', widths);
            rows = find(p.Flagged);
            if ~isempty(rows)
                T = patworks.app.internal.AppTheme;
                addStyle(table, uistyle('FontColor', T.Error), 'row', rows);
            end
        end


        function onPointsClicked(obj, source, data)
            if isempty(data.Indices)
                if obj.Highlighted > 0
                    obj.highlightSample(0);
                end
                return
            end
            index = data.Indices(1);
            if source == obj.Views.Influence
                calibration = obj.Views.Influence.NumPoints - numel(obj.Predicted);
                if index <= calibration
                    obj.setStatus("Calibration sample " + obj.CalIDs(index) + " (it sets the limits)");
                    return
                end
                index = index - calibration;
            end
            obj.highlightSample(index);
        end

        function onTableSelection(obj, event)
            selection = event.Selection;
            if isempty(selection)
                return
            end
            index = selection(1);
            if index ~= obj.Highlighted
                obj.highlightSample(index);
            end
        end

        % ---- text ---------------------------------------------------------

        function text = sampleText(obj, index)
            % "S017 · row 17 · predicted 12.9 · reference 12.3"
            text = obj.IDs(index) + " · row " + index + " · predicted " + shortNumber(obj.Predicted(index));
            if ~isempty(obj.Observed)
                text = text + " · reference " + shortNumber(obj.Observed(index));
            end
        end

        function text = orderTitle(obj)
            switch obj.OrderKind
                case "row"
                    text = "Predictions by row";
                case "column"
                    text = "Predictions over " + obj.OrderColumn;
                otherwise
                    text = "Predictions in order";
            end
            if isdatetime(obj.OrderValues)
                text = "Predictions over time";
            end
        end

        function text = modelText(obj)
            text = class(obj.Fitted);
            if isa(obj.Fitted, 'patworks.Pipeline')
                names = cellfun(@(s) string(regexprep(class(s), '^.*\.', '')), ...
                    patworks.diagnostics.internal.modelSteps(obj.Fitted));
                text = strjoin(names, " → ");
            end
        end

        function text = inputSummary(obj)
            text = "Model: " + obj.modelText();
            if isempty(obj.CalInput)
                text = text + newline + "Calibration: none (no T², Q or range check)";
            else
                text = text + newline + "Calibration: " + size(obj.CalX, 1) + " rows";
                if strlength(obj.CalName) > 0
                    text = text + " of " + obj.CalName;
                end
            end
            text = text + newline + "Response: " + obj.ResponseLabel;
            if ~isempty(obj.CV)
                text = text + " · chart spread from CV=";
            end
        end
    end
end

function color = calColor()
    color = patworks.plot.internal.roleStyle("Calibration");
end

function color = newColor()
    % New rows: the first colour of a group beside the standard roles (never coral).
    color = patworks.plot.internal.roleStyle("New", 1, ["Calibration"; "New"]);
end

function color = coral()
    color = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
end

function value = ifElse(condition, a, b)
    if condition
        value = a;
    else
        value = b;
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

function text = numberText(value)
    text = string(sprintf('%.15g', value));
    if str2double(text) ~= value
        text = string(sprintf('%.17g', value));
    end
end

function text = textLiteral(value)
    text = """" + replace(string(value), """", """""") + """";
end

function text = stringsLiteral(values)
    if isempty(values)
        text = "strings(1, 0)";
    else
        text = "[" + strjoin(arrayfun(@textLiteral, values), " ") + "]";
    end
end

function text = columnText(name)
    if isvarname(name)
        text = name;
    else
        text = "(" + textLiteral(name) + ")";
    end
end
