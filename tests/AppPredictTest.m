classdef AppPredictTest < matlab.unittest.TestCase
    %AppPredictTest - The predict window checks new rows with the public API and fits nothing
    %   The window is driven through its methods, its controls' callbacks
    %   and its key handler with a hidden window. The checks are compared
    %   with the public API called directly (predict, sampleDiagnostics,
    %   ResidualControlChart, regressionStatistics), and result() with
    %   eval(generateCode()) (isequaln).

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function checksComeFromThePublicApi(testCase)
            [cal, newData, fitted, reference] = beerNew();
            app = testCase.launch(fitted, newData, Calibration=cal, Reference=reference);
            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Predict");
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use predictions");
            r = app.result();
            n = newData.NumSamples;
            p = r.Predictions;
            testCase.verifyEqual(p.Properties.VariableNames, {'Row', 'SampleID', 'Order', 'Predicted', ...
                'Reference', 'Residual', 'T2', 'Q', 'Flagged', 'Reason'});
            testCase.verifyEqual(p.Predicted, predict(fitted, newData), AbsTol=1e-12);
            testCase.verifyEqual(p.Order, (1:n).');
            testCase.verifyEqual(p.Residual, p.Predicted - reference, AbsTol=1e-12);

            % T² and Q: sampleDiagnostics with the calibration rows as training rows.
            [T, L] = patworks.diagnostics.sampleDiagnostics(fitted, [cal.X; newData.X], ...
                Y=[cal.Y; nan(n, 1)], TrainingRows=1:cal.NumSamples);
            testCase.verifyEqual(p.T2, T.T2(cal.NumSamples + 1:end), RelTol=1e-10);
            testCase.verifyEqual(p.Q, T.Q(cal.NumSamples + 1:end), RelTol=1e-10);
            testCase.verifyEqual(r.Limits.T2, L.T2PredictionLimit, RelTol=1e-12);
            testCase.verifyEqual(r.Limits.Q, L.QCritical, RelTol=1e-12);
            testCase.verifyEqual(r.Limits.YRange, [min(cal.Y) max(cal.Y)]);
            testCase.verifyEqual(r.Flags.T2, p.T2 > L.T2PredictionLimit);
            testCase.verifyEqual(r.Flags.Q, p.Q > L.QCritical);

            % The perturbed spectrum is flagged by Q; the extrapolated one by the range.
            perturbed = n - 1;
            extrapolated = n;
            testCase.verifyTrue(r.Flags.Q(perturbed));
            testCase.verifySubstring(p.Reason(perturbed), "Q ");
            testCase.verifyTrue(r.Flags.Range(extrapolated));
            testCase.verifyGreaterThan(p.Predicted(extrapolated), max(cal.Y));
            testCase.verifySubstring(p.Reason(extrapolated), "outside the calibration range");
            testCase.verifyEqual(p.Flagged, r.Flags.T2 | r.Flags.Q | r.Flags.Range | r.Flags.Chart);
            testCase.verifyEqual(p.Reason == "", ~p.Flagged);
            testCase.verifyEqual(app.NumFlagged, nnz(p.Flagged));

            % Statistics of the rows with a reference.
            known = isfinite(reference);
            summary = patworks.metrics.regressionStatistics(reference(known), p.Predicted(known));
            testCase.verifyEqual(r.Statistics.N, nnz(known));
            testCase.verifyEqual(r.Statistics.RMSE, summary.Summary.RMSE, RelTol=1e-12);
            testCase.verifyEqual(r.Statistics.Bias, summary.Summary.Bias, AbsTol=1e-12);
            testCase.verifyEqual(r.Statistics.SEP, summary.Summary.SEP, RelTol=1e-12);
            testCase.verifySubstring(string(control(app, 'Statistics').Text), "RMSEP");
            % RPDP = SD of the references / RMSEP of the same rows, its denominator named.
            testCase.verifyEqual(r.Statistics.Properties.VariableNames, {'Cohort', 'N', 'RMSE', 'Bias', 'SEP', ...
                'R2', 'Slope', 'Intercept', 'Syx', 'ReferenceSD', 'RPD'});
            residual = p.Predicted(known) - reference(known);
            rpdp = std(reference(known)) / sqrt(mean(residual .^ 2));
            testCase.verifyEqual(r.Statistics.ReferenceSD, std(reference(known)), RelTol=1e-12);
            testCase.verifyEqual(r.Statistics.RPD, rpdp, RelTol=1e-10);
            testCase.verifySubstring(string(control(app, 'Statistics').Text), ...
                "RPDP (SD/RMSE) " + sprintf('%.4g', rpdp));
            % Three lines, the errors first (a char vector + newline is a sum of codes).
            shown = splitlines(string(control(app, 'Statistics').Text));
            testCase.verifyNumElements(shown, 3);
            testCase.verifyEqual(shown(1), string(sprintf('RMSEP %.4g · bias %.3g · SEP %.4g', ...
                r.Statistics.RMSE, r.Statistics.Bias, r.Statistics.SEP)));
            header = patworks.internal.csvReadyTable(r.Statistics).Properties.VariableNames;
            testCase.verifyEqual(header{end}, 'RPD (SD/RMSE)');

            % The views: every new row over the order; calibration and new rows in T² vs Q.
            testCase.verifyEqual(app.Views.Order.NumPoints, n);
            testCase.verifyEqual(app.Views.Influence.NumPoints, cal.NumSamples + n);
            legendText = string(app.Axes.Order.Legend.String);
            testCase.verifyTrue(any(legendText == "Calibration range"), strjoin(legendText, " | "));
            testCase.verifyTrue(any(startsWith(legendText, "Flagged · " + nnz(p.Flagged))), strjoin(legendText, " | "));
            band = findall(app.Axes.Order, 'Tag', 'CalibrationRange');
            testCase.verifyEqual(band.Value, r.Limits.YRange);
            shown = control(app, 'Predictions');
            testCase.verifyEqual(size(shown.Data, 1), n);
        end

        function resultIsIdenticalToTheGeneratedCode(testCase)
            [cal, newData, fitted, reference] = beerNew();
            model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)});
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            cv = patworks.modelSelection.crossValidate(model, cal, cal.Y(:, 1), Splits=splits, Scoring="rmse", NJobs=1);
            app = testCase.launch(fitted, newData, Calibration=cal, Reference=reference, CV=cv, Chart="ewma");
            code = app.generateCode();
            testCase.verifySubstring(code, "patworks.diagnostics.sampleDiagnostics(fitted");
            testCase.verifySubstring(code, "patworks.monitoring.ResidualControlChart()");
            testCase.verifySubstring(code, "cv.OutOfFoldPredictions(:, 1)");
            out = runScript(code, fitted=fitted, newData=newData, cal=cal, reference=reference, cv=cv);
            testCase.verifyTrue(isequaln(out, decisions(app.result())));
            % The EWMA alarms are ResidualControlChart's, in row order here.
            chart = fit(patworks.monitoring.ResidualControlChart(), cv.OutOfFoldPredictions(:, 1) - cal.Y(:, 1), Target=0);
            expected = update(chart, predict(fitted, newData) - reference);
            testCase.verifyEqual(app.result().Flags.Chart, expected.EWMAAlarm);

            % Changed settings: the code follows.
            app.setConfidence(0.99);
            app.setChart("cusum");
            out = runScript(app.generateCode(), fitted=fitted, newData=newData, cal=cal, reference=reference, cv=cv);
            testCase.verifyTrue(isequaln(out, decisions(app.result())));

            % No calibration, a matrix, no reference: only the predictions.
            bare = testCase.launch(fitted, newData.X, VariableName="Xnew");
            r = bare.result();
            testCase.verifyEqual(r.Limits.YRange, [NaN NaN]);
            testCase.verifyTrue(all(isnan(r.Predictions.T2)));
            testCase.verifyEmpty(r.Statistics);
            testCase.verifyFalse(any(r.Flags.Flagged));
            testCase.verifyEqual(numel(r.Limits.Skipped), 3);
            % Nothing was checked, so no row is called trusted.
            testCase.verifyEqual(string(bare.Axes.Order.Legend.String(1)), "Not checked · " + newData.NumSamples);
            testCase.verifyEqual(string(control(bare, 'NextFlagged').Enable), "off");
            testCase.verifyEqual(string(control(app, 'NextFlagged').Enable), "on");
            out = runScript(bare.generateCode(), fitted=fitted, Xnew=newData.X);
            testCase.verifyTrue(isequaln(out, decisions(r)));

            % A matrix calibration with its responses and a datetime order.
            times = datetime(2026, 12, 1) + hours(newData.NumSamples:-1:1).';
            matrixApp = testCase.launch(fitted, newData.X, Calibration=cal.X, CalibrationY=cal.Y.', ...
                Order=times, Reference=reference, Chart="ewma", VariableName="Xnew", CalibrationName="Xcal", ...
                CalibrationYName="ycal", OrderName="times");
            r = matrixApp.result();
            testCase.verifyEqual(r.Predictions.Order, times);
            testCase.verifyFalse(any(isnan(r.Predictions.T2)));
            code = matrixApp.generateCode();
            testCase.verifySubstring(code, "calResponses = double(ycal(:));");
            out = runScript(code, fitted=fitted, Xnew=newData.X, Xcal=cal.X, ycal=cal.Y.', ...
                reference=reference, times=times);
            testCase.verifyTrue(isequaln(out, decisions(r)));
            % The chart runs in time order: the last row is the first in time.
            chart = fit(patworks.monitoring.ResidualControlChart(), predict(fitted, cal) - cal.Y, Target=0);
            expected = update(chart, flipud(predict(fitted, newData) - reference));
            testCase.verifyEqual(r.Flags.Chart, flipud(expected.EWMAAlarm));
        end

        function aOneResponseModelOnSeveralResponsesOpens(testCase)
            % A model fitted on one response, checked against a calibration
            % that carries another response too: the checks are those of the
            % window on that response alone.
            [cal, newData, ~, reference] = beerNew();
            y = cal.Y(:, 1);
            other = sqrt(abs(y)) + 0.01 * (1:cal.NumSamples).';
            cal2 = withResponses(cal, [other, y]);
            one = cal2.response(2);
            steps = {patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=3)};
            pls = fit(patworks.Pipeline(steps), one);
            robust = fit(patworks.regression.RobustPLS(NumComponents=2), one);
            for model = {pls, robust}
                fitted = model{1};
                app = testCase.launch(fitted, newData, Calibration=cal2, Response=2, Reference=reference);
                alone = testCase.launch(fitted, newData, Calibration=one, Reference=reference);
                r = app.result();
                expected = alone.result();
                testCase.verifyTrue(isequaln(decisions(r), decisions(expected)), class(fitted));
                testCase.verifyEmpty(r.Limits.Skipped);
                testCase.verifyEqual(r.Limits.YRange, [min(y) max(y)]);
                code = app.generateCode();
                testCase.verifySubstring(code, "Response=1, Confidence");
                testCase.verifySubstring(code, "Y=[calY; nan(n, 1)]");
                out = runScript(code, fitted=fitted, newData=newData, cal=cal2, reference=reference);
                testCase.verifyTrue(isequaln(out, decisions(r)), class(fitted));
            end
            n = newData.NumSamples;
            app = testCase.launch(pls, newData, Calibration=cal2, Response=2, Reference=reference);
            r = app.result();
            [T, L] = patworks.diagnostics.sampleDiagnostics(pls, [cal.X; newData.X], ...
                Y=[y; nan(n, 1)], TrainingRows=1:cal.NumSamples, Response=1);
            testCase.verifyEqual(r.Predictions.T2, T.T2(cal.NumSamples + 1:end), RelTol=1e-10);
            testCase.verifyEqual(r.Predictions.Q, T.Q(cal.NumSamples + 1:end), RelTol=1e-10);
            testCase.verifyEqual(r.Limits.T2, L.T2PredictionLimit, RelTol=1e-12);
            testCase.verifyEqual(r.Limits.Q, L.QCritical, RelTol=1e-12);

            % A calibration matrix with a matrix of responses: the same checks.
            matrix = testCase.launch(pls, newData, Calibration=cal2.X, CalibrationY=cal2.Y, Response=2, ...
                Reference=reference);
            testCase.verifyEqual(matrix.result().Predictions.T2, r.Predictions.T2, RelTol=1e-12);
            out = runScript(matrix.generateCode(), fitted=pls, newData=newData, cal=cal2.X, ycal=cal2.Y, ...
                reference=reference);
            testCase.verifyTrue(isequaln(out, decisions(matrix.result())));

            % A missing value of the response the model does not know is no obstacle.
            Y = cal2.Y;
            Y(3, 1) = NaN;
            gap = withResponses(cal, Y);
            app = testCase.launch(pls, newData, Calibration=gap, Response=2, Reference=reference);
            testCase.verifyTrue(isequaln(decisions(app.result()), decisions(r)));

            % A model of both responses is checked with both, and needs both.
            both = fit(patworks.Pipeline(steps), cal2);
            app = testCase.launch(both, newData, Calibration=cal2, Response=2, Reference=reference);
            r = app.result();
            testCase.verifyEmpty(r.Limits.Skipped);
            testCase.verifySubstring(app.generateCode(), "Response=2, Confidence");
            out = runScript(app.generateCode(), fitted=both, newData=newData, cal=cal2, reference=reference);
            testCase.verifyTrue(isequaln(out, decisions(r)));
            app = testCase.launch(both, newData, Calibration=gap, Response=2);
            testCase.verifyTrue(isnan(app.result().Limits.T2));
            testCase.verifySubstring(strjoin(app.result().Limits.Skipped, " "), "no finite reference value");

            % Two outputs and three responses: which is which is not known.
            three = withResponses(cal, [cal2.Y, y .^ 2]);
            app = testCase.launch(both, newData, Calibration=three, Response=2);
            r = app.result();
            testCase.verifyTrue(isnan(r.Limits.T2));
            testCase.verifySubstring(strjoin(r.Limits.Skipped, " "), ...
                "predicts 2 responses and the calibration has 3");
            out = runScript(app.generateCode(), fitted=both, newData=newData, cal=three);
            testCase.verifyTrue(isequaln(out, decisions(r)));
        end

        function inputNamedLikeAScriptVariableIsCopied(testCase)
            [cal, newData, fitted] = beerNew();
            predicted = newData; %#ok<NASGU>
            app = testCase.launch(fitted, newData, Calibration=cal, VariableName="predicted");
            code = app.generateCode();
            testCase.verifySubstring(code, "predictedInput = predicted;");
            out = runScript(code, fitted=fitted, predicted=newData, cal=cal);
            testCase.verifyTrue(isequaln(out, decisions(app.result())));
        end

        function restoreReopensAsItWas(testCase)
            [cal, newData, fitted, reference] = beerNew();
            first = testCase.launch(fitted, newData, Calibration=cal, Reference=reference);
            first.setConfidence(0.99);
            first.setChart("cusum");
            first.highlightSample(3);
            r = first.result();
            testCase.verifyEqual(r.Restore.Window, "patworks.app.Predict");
            again = testCase.launch(fitted, newData, Calibration=cal, Reference=reference, Restore=r.Restore);
            testCase.verifyEqual(again.Confidence, 0.99);
            testCase.verifyEqual(again.Chart, "cusum");
            testCase.verifyEqual(again.Highlighted, 3);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyTrue(isequaln(decisions(again.result()), decisions(r)));
            % Without the reference the chart cannot run: the window opens as usual and says why.
            other = testCase.launch(fitted, newData, Calibration=cal, Restore=r.Restore);
            testCase.verifyEqual(other.Chart, "none");
            testCase.verifySubstring(other.Status, "Not reopened as it was");
            testCase.verifyError(@() patworks.app.Predict(fitted, newData, Calibration=cal, ...
                Restore=struct('Window', "patworks.app.Model", 'FormatVersion', 1, 'InputStamp', "", ...
                'State', struct(), 'Fields', struct()), Visible="off"), 'patworks:app:RestoreWindow');
        end

        function theMarkStaysOnItsOwnRows(testCase)
            % The marked row is a row number: on other new rows it would
            % ring another sample, so only the same inputs take it back.
            [cal, newData, fitted] = beerNew();
            first = testCase.launch(fitted, newData, Calibration=cal);
            first.setConfidence(0.99);
            first.highlightSample(5);
            restore = first.result().Restore;
            other = testCase.launch(fitted, newData.rows([1, 3:newData.NumSamples]), Calibration=cal, ...
                Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.Confidence, 0.99);
            testCase.verifyEqual(other.Highlighted, 0);
        end

        function infoLinesStayClearOfTheAxesToolbar(testCase)
            % Each plot's info line is TileHeader text broken at its " · "
            % separators into lines of at most 30 characters (about half a
            % 1024 px window's plot), so it never runs under the toolbar.
            [cal, newData, fitted, reference] = beerNew();
            app = testCase.launch(fitted, newData, Calibration=cal, Reference=reference);
            for name = ["Order" "Influence"]
                header = app.Views.(name).Header;
                testCase.assertNotEmpty(header, name);
                testCase.verifyEqual(header.InfoWidth, 30, name);
                testCase.verifyEqual(header.InfoLines, 2, name);
                lines = splitlines(string(header.InfoText.String));
                testCase.verifyLessThanOrEqual(max(strlength(lines)), 30, name);
                testCase.verifyNotEqual(strtrim(strjoin(lines, "")), "", name);
            end
        end

        function helpAndNavigationFollowTheSharedWindow(testCase)
            % As every app window: the help overlay is built when first
            % shown, and MATLAB's toolbar and interactions are put on the
            % plots at the first idle moment after the first frame.
            [cal, newData, fitted] = beerNew();
            app = testCase.launch(fitted, newData, Calibration=cal);
            testCase.verifyEmpty(findall(app.Figure, 'Tag', 'HelpPanel'), 'Not built before it is shown.');
            waited = tic;
            while app.NavigationPending && toc(waited) < 20
                drawnow;
                pause(0.02);
            end
            testCase.verifyFalse(app.NavigationPending, 'Navigation applied after the first frame.');
            testCase.verifyFalse(isappdata(app.Figure, 'PATworksNavigationDeferred'));
            for ax = [app.Axes.Order, app.Axes.Influence]
                testCase.verifyEqual(string(ax.Toolbar.Visible), "on", string(ax.Tag));
            end
            app.showHelp(true);
            testCase.verifyNotEmpty(findall(app.Figure, 'Tag', 'HelpPanel'));
            app.showHelp(false);
        end

        function axisMismatchIsRefused(testCase)
            [cal, newData, fitted] = beerNew();
            testCase.verifyError(@() patworks.app.Predict(fitted, newData.window(500, 2000), Calibration=cal, ...
                Visible="off"), 'patworks:app:AxisMismatch');
            testCase.verifyError(@() patworks.app.Predict(fitted, newData.X(:, 1:end-1), Calibration=cal, ...
                Visible="off"), 'patworks:app:AxisMismatch');
            shifted = patworks.SpectralData(newData.X, Axis=newData.Axis + 1, AxisUnits=newData.AxisUnits);
            testCase.verifyError(@() patworks.app.Predict(fitted, shifted, Calibration=cal, Visible="off"), ...
                'patworks:app:AxisMismatch');
            % Without a calibration the model's own error is reported.
            testCase.verifyError(@() patworks.app.Predict(fitted, newData.X(:, 1:10), Visible="off"), ...
                'patworks:app:Prediction');
        end

        function inputErrorsHaveIdentifiers(testCase)
            [cal, newData, fitted, reference] = beerNew();
            iris = patworks.datasets.load("iris");
            plsda = fit(patworks.classification.PLSDA(NumComponents=2), iris);
            testCase.verifyError(@() patworks.app.Predict(plsda, iris, Visible="off"), 'patworks:app:Task');
            testCase.verifyError(@() patworks.app.Predict(42, newData, Visible="off"), 'patworks:app:FittedModel');
            testCase.verifyError(@() patworks.app.Predict(fitted, "nope", Visible="off"), 'patworks:app:DataType');
            testCase.verifyError(@() patworks.app.Predict(fitted, newData, Reference=[1 2], Visible="off"), ...
                'patworks:app:ReferenceSize');
            testCase.verifyError(@() patworks.app.Predict(fitted, newData, Order="Batch", Visible="off"), ...
                'patworks:app:OrderColumn');
            testCase.verifyError(@() patworks.app.Predict(fitted, newData, Order=1:3, Visible="off"), ...
                'patworks:app:OrderSize');
            testCase.verifyError(@() patworks.app.Predict(fitted, newData, Calibration=cal.X, Visible="off"), ...
                'patworks:app:CalibrationY');
            testCase.verifyError(@() patworks.app.Predict(fitted, newData, Calibration=cal, Response=2, ...
                Visible="off"), 'patworks:app:Response');
            testCase.verifyError(@() patworks.app.Predict(fitted, newData, Calibration=cal, Chart="ewma", ...
                Visible="off"), 'patworks:app:ChartNeedsReference');
            testCase.verifyError(@() patworks.app.Predict(fitted, newData, Calibration=cal, CV=struct('a', 1), ...
                Reference=reference, Visible="off"), 'patworks:app:CVRows');
            app = testCase.launch(fitted, newData, Calibration=cal);
            testCase.verifyError(@() app.setChart("ewma"), 'patworks:app:ChartNeedsReference');
            testCase.verifyError(@() app.setConfidence(1.5), 'patworks:app:Confidence');
            testCase.verifyError(@() app.highlightSample(999), 'patworks:app:SampleIndex');
            testCase.verifyEqual(app.Confidence, 0.95);
            testCase.verifyFalse(app.CanUndo);
        end

        function controlsKeysAndClicksDriveTheWindow(testCase)
            [cal, newData, fitted, reference] = beerNew();
            app = testCase.launch(fitted, newData, Calibration=cal, Reference=reference);
            n = newData.NumSamples;
            change(testCase, app, 'Confidence', 0.9);
            testCase.verifyEqual(app.Confidence, 0.9);
            testCase.verifyTrue(app.IsDirty);
            key(app, 'z', {'control'});
            testCase.verifyEqual(app.Confidence, 0.95);
            change(testCase, app, 'Chart', 'cusum');
            testCase.verifyEqual(app.Chart, "cusum");

            % F marks the flagged rows in turn; Esc clears the mark.
            flagged = find(app.result().Flags.Flagged);
            key(app, 'f');
            testCase.verifyEqual(app.Highlighted, flagged(1));
            testCase.verifySubstring(string(control(app, 'SampleText').Text), "Flagged: ");
            key(app, 'escape');
            testCase.verifyEqual(app.Highlighted, 0);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Highlighted, 1);

            % A click on a point of the order plot marks that row in every view.
            view = app.Views.Order;
            view.clickAt(view.X(n - 1), view.Y(n - 1));
            testCase.verifyEqual(app.Highlighted, n - 1);
            testCase.verifyEqual(app.Views.Influence.Highlighted, cal.NumSamples + n - 1);
            % A click on a calibration point in T² vs Q names it and marks nothing.
            influence = app.Views.Influence;
            influence.clickAt(influence.X(1), influence.Y(1));
            testCase.verifySubstring(app.Status, "Calibration sample");
            testCase.verifyEqual(app.Highlighted, n - 1);
            % A row of the table.
            table = control(app, 'Predictions');
            table.SelectionChangedFcn(table, struct('Selection', 4));
            testCase.verifyEqual(app.Highlighted, 4);
            testCase.verifyEqual(app.Views.Order.Highlighted, 4);
            press(control(app, 'ResetView'));
        end

        function pickReturnsTheResult(testCase)
            [cal, newData, fitted] = beerNew();
            previous = patworks.app.internal.AppWindow.pickHook(@(w) w.commit());
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.Predict.pick(fitted, newData, Calibration=cal, Visible="off");
            testCase.verifyTrue(isfield(r, 'Predictions'));
            testCase.verifyEqual(height(r.Predictions), newData.NumSamples);
            patworks.app.internal.AppWindow.pickHook(@(w) close(w));
            testCase.verifyEmpty(patworks.app.Predict.pick(fitted, newData, Visible="off"));
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Predict(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end
    end
end

function [cal, newData, fitted, reference] = beerNew()
    % Beer: PLS on the calibration rows; new rows: the test rows, a test
    % spectrum with a band the calibration never had (Q) and one
    % extrapolated past the highest calibration sample (range).
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    test = d.role("test");
    fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=4)}), cal);
    [~, high] = max(cal.Y);
    [~, low] = min(cal.Y);
    bump = 0.3 * exp(-((cal.Axis - 1200) / 15) .^ 2);
    perturbed = test.X(1, :) + bump;
    extrapolated = cal.X(high, :) + 1.5 * (cal.X(high, :) - cal.X(low, :));
    X = [test.X; perturbed; extrapolated];
    ids = [string(test.SampleID); "perturbed"; "extrapolated"];
    newData = patworks.SpectralData(X, Axis=cal.Axis, AxisName=cal.AxisName, AxisUnits=cal.AxisUnits, ...
        SampleIDs=ids, Name="beer new rows");
    reference = [test.Y(:, 1); NaN; NaN];
end

function out = withResponses(cal, Y)
    % The calibration with the response columns Y (the default names y1, y2, ...).
    out = patworks.SpectralData(cal.X, Axis=cal.Axis, AxisName=cal.AxisName, AxisUnits=cal.AxisUnits, ...
        Y=Y, Samples=cal.Samples, Name=cal.Name);
end

function out = runScript(code, inputs)
    % Run generated code on the named inputs; return what it makes in the shape of result().
    arguments
        code
        inputs.fitted = []
        inputs.newData = []
        inputs.Xnew = []
        inputs.predicted = []
        inputs.cal = []
        inputs.Xcal = []
        inputs.ycal = []
        inputs.reference = []
        inputs.cv = []
        inputs.times = []
    end
    fitted = inputs.fitted; %#ok<NASGU>
    newData = inputs.newData; %#ok<NASGU>
    Xnew = inputs.Xnew; %#ok<NASGU>
    predicted = inputs.predicted; %#ok<NASGU>
    cal = inputs.cal; %#ok<NASGU>
    Xcal = inputs.Xcal; %#ok<NASGU>
    ycal = inputs.ycal; %#ok<NASGU>
    reference = inputs.reference; %#ok<NASGU>
    cv = inputs.cv; %#ok<NASGU>
    times = inputs.times; %#ok<NASGU>
    eval(code);
    out = struct('Predictions', predictions, 'Flags', flags, 'Limits', limits, 'Statistics', []);
    out.Statistics = statistics;
end

function value = decisions(r)
    value = rmfield(r, 'Restore');
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end

function target = control(app, tag)
    target = findall(app.Figure, 'Tag', tag);
end

function change(testCase, app, tag, value)
    target = control(app, tag);
    testCase.assertNumElements(target, 1, "No control tagged " + tag);
    target.Value = value;
    target.ValueChangedFcn(target, []);
end

function press(button)
    button.ButtonPushedFcn(button, []);
end

function key(app, name, modifiers)
    if nargin < 3
        modifiers = {};
    end
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end
