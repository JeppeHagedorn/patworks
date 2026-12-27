classdef AppValidationTest < matlab.unittest.TestCase
    %AppValidationTest - The validation window reports what the public API computes and fits nothing
    %   The window is driven through its methods, its controls' callbacks
    %   and its key handler with a hidden window. Every number is compared
    %   with the public API called directly on independently built inputs
    %   (predict, rmse, regressionStatistics, pairedModelComparison,
    %   assessMethodPerformance), and result() with eval(generateCode())
    %   (isequal; the reports are written again into a fresh folder).

    properties
        Folder
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (TestMethodSetup)
        function makeFolder(testCase)
            testCase.Folder = string(testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function statisticsComeFromThePublicApi(testCase)
            [d, cal, test, fitted, cv] = beer();
            app = testCase.launch(fitted, d, CV=cv);
            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Validation");
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use results");
            testCase.verifyEqual(app.Cohort, "Test");
            testCase.verifyEqual(app.Cohorts, "Test");
            testCase.verifyEqual(app.ViewName, "prediction");

            r = app.result();
            y = cal.Y(:, 1);
            yTest = test.Y(:, 1);
            calPredicted = predict(fitted, cal);
            testPredicted = predict(fitted, test);
            testCase.verifyEqual(r.TestPredicted, testPredicted, AbsTol=1e-12);
            stats = r.Statistics;
            testCase.verifyEqual(string(stats.Cohort), ["Calibration (fit)"; "Calibration (CV)"; "Test"]);
            testCase.verifyEqual(stats.Properties.VariableNames, ...
                {'Cohort', 'N', 'RMSE', 'Bias', 'SEP', 'R2', 'Slope', 'Intercept', 'Syx', 'ReferenceSD', 'RPD'});
            testCase.verifyEqual(stats.RPD, stats.ReferenceSD ./ stats.RMSE, RelTol=1e-10);
            testCase.verifyEqual(stats.ReferenceSD(3), std(yTest), RelTol=1e-12);
            testCase.verifyEqual(stats.N, [40; 40; 20]);
            testCase.verifyEqual(stats.RMSE(1), patworks.metrics.rmse(y, calPredicted), RelTol=1e-12);
            testCase.verifyEqual(stats.RMSE(2), cv.Score, RelTol=1e-10);
            testCase.verifyEqual(stats.RMSE(3), patworks.metrics.rmse(yTest, testPredicted), RelTol=1e-12);
            testCase.verifyEqual(stats.Bias(3), mean(testPredicted - yTest), AbsTol=1e-12);
            % The test row is regressionStatistics of the test rows alone.
            summaryAlone = patworks.metrics.regressionStatistics(yTest, testPredicted);
            alone = summaryAlone.Summary;
            for name = ["RMSE" "Bias" "SEP" "R2" "Slope" "Intercept" "Syx" "ReferenceSD" "RPD"]
                testCase.verifyEqual(stats.(name)(3), alone.(name), name, AbsTol=1e-10);
            end

            % Predictions: every row of the data, in data order.
            p = r.Predictions;
            testCase.verifyEqual(height(p), d.NumSamples);
            testCase.verifyEqual(p.Properties.VariableNames, ...
                {'Row', 'SampleID', 'Cohort', 'Reference', 'Predicted', 'Residual'});
            isTest = string(d.Samples.Role) == "test";
            testCase.verifyEqual(p.Predicted(isTest), testPredicted, AbsTol=1e-12);
            testCase.verifyEqual(p.Residual, p.Predicted - p.Reference);
            testCase.verifyEqual(unique(p.Cohort(isTest)), "Test");
            testCase.verifyEmpty(r.Comparison);
            testCase.verifyEmpty(r.Reports);
            % The statistics table in the window: RMSEC, RMSECV, RMSEP.
            shown = control(app, 'Statistics');
            testCase.verifyEqual(string(shown.Data(:, 2)), ["RMSEC"; "RMSECV"; "RMSEP"]);
            % The mean residual of the fit is 0 in theory: 0 in the window,
            % the value as computed in the result; the others are not 0.
            testCase.verifyEqual(string(shown.Data{1, 5}), "0");
            testCase.verifyEqual(string(shown.Data(2:3, 5)), string(compose("%.4g", stats.Bias(2:3))));
            % RPD with its set label, under a header naming the denominator.
            testCase.verifyEqual(string(shown.ColumnName(end)), "RPD (SD/RMSE)");
            testCase.verifyTrue(all(startsWith(string(shown.Data(:, end)), ["RPDC "; "RPDCV "; "RPDP "])));
            % CV predictions in the predicted plot for the calibration rows.
            points = cohortPoints(app.Axes.Predicted, "Calibration");
            testCase.verifyEqual(points.YData(:), cv.OutOfFoldPredictions, AbsTol=1e-12);
            legendText = string(app.Axes.Predicted.Legend.String);
            testCase.verifyTrue(any(legendText == "Calibration (CV) · 40"), strjoin(legendText, " | "));
            testCase.verifyTrue(any(legendText == "Test · 20"), strjoin(legendText, " | "));
            testCase.verifyEqual(app.Axes.Predicted.XLim, app.Axes.Predicted.YLim);
        end

        function resultIsIdenticalToTheGeneratedCode(testCase)
            [data, fitted, baseline, cv] = study();
            app = testCase.launch(fitted, data, CV=cv, Baseline=baseline, ...
                StudyColumns=struct('Day', "Day"), NumSimulations=0, BiasLimit=0.5, Units="g/L");
            app.showView("methodPerformance");
            app.setStudyOption("IndependentUnit", "ReportID");
            first = fullfile(testCase.Folder, "first");
            for kind = ["validation", "model", "comparison", "methodPerformance"]
                written = app.writeReport(kind, fullfile(first, kind));
                testCase.verifyTrue(isfolder(written), kind);
            end
            r = app.result();
            testCase.verifyEqual(r.Reports.Kind, ["validation"; "model"; "comparison"; "methodPerformance"]);
            testCase.verifyTrue(isfile(fullfile(first, "comparison", "comparison.html")));
            testCase.verifyTrue(isfile(fullfile(first, "methodPerformance", "index.html")));
            code = app.generateCode();
            testCase.verifySubstring(code, "outputRoot = """ + first + """;");
            testCase.verifySubstring(code, "study.Day = data.Samples.Day(studyRows);");
            testCase.verifySubstring(code, "IndependentUnit=""ReportID""");
            testCase.verifySubstring(code, "BiasLimit=0.5");
            testCase.verifyFalse(contains(code, "% Note: the"));
            % The script writes the same reports into a fresh folder.
            second = fullfile(testCase.Folder, "second");
            out = runScript(rebase(code, second), data=data, fitted=fitted, cv=cv, baseline=baseline);
            testCase.verifyEqual(rmfield(out, 'Reports'), rmfield(decisions(r), 'Reports'));
            testCase.verifyEqual(out.Reports.Kind, r.Reports.Kind);
            testCase.verifyEqual(out.Reports.Folder, replace(r.Reports.Folder, first, second));
            testCase.verifyTrue(isfile(fullfile(second, "model", "report.html")));

            % A matrix with an axis, test rows and their reference values.
            [X, axisValues, y] = spectra(20);
            Xcal = X(1:14, :);
            ycal = y(1:14);
            Xtest = X(15:20, :);
            ytest = y(15:20);
            model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=2)}), Xcal, ycal, Metadata=struct('XAxis', axisValues));
            matrixApp = patworks.app.Validation(model, Xcal, ycal, Axis=axisValues, Test=Xtest, TestY=ytest, ...
                Visible="off");
            testCase.addTeardown(@() closeApp(matrixApp));
            code = matrixApp.generateCode();
            testCase.verifySubstring(code, "testPredicted = predict(model, Xtest, Metadata=context);");
            testCase.verifySubstring(code, "y = [ycal(:); ytest(:)];");
            r = matrixApp.result();
            testCase.verifyEqual(r.TestPredicted, predict(model, Xtest, Metadata=struct('XAxis', axisValues)));
            out = runScript(code, fitted=[], model=model, Xcal=Xcal, ycal=ycal, Xtest=Xtest, ytest=ytest, ...
                axisValues=axisValues);
            testCase.verifyEqual(out, decisions(r));

            % A SpectralData without roles: the calibration fit only.
            plain = patworks.SpectralData(Xcal, Axis=axisValues, Y=ycal);
            fittedPlain = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=2)}), plain);
            plainApp = testCase.launch(fittedPlain, plain, VariableName="spectra");
            testCase.verifyEqual(plainApp.Cohort, "");
            r = plainApp.result();
            testCase.verifyEmpty(r.TestPredicted);
            testCase.verifyEmpty(r.Assessment);
            testCase.verifyEqual(string(r.Statistics.Cohort), "Calibration (fit)");
            code = plainApp.generateCode();
            testCase.verifySubstring(code, "isCal = true(spectra.NumSamples, 1);");
            testCase.verifyEqual(runScript(code, spectra=plain, fitted=fittedPlain), decisions(r));
        end

        function methodPerformanceIsAssessMethodPerformance(testCase)
            [data, fitted] = study();
            app = testCase.launch(fitted, data, StudyColumns=struct('Day', "Day"), NumSimulations=0);
            % Nothing is assessed until the view is shown (or the result asked for).
            app.showView("methodPerformance");
            testCase.verifyEqual(app.ViewName, "methodPerformance");
            testCase.verifyEqual(string(control(app, 'PerformanceView').Visible), "on");
            testCase.verifyEqual(string(control(app, 'PredictionView').Visible), "off");

            rows = find(string(data.Samples.Role) == "test");
            reference = data.Y(rows, 1);
            everyRow = predict(fitted, data);
            result = everyRow(rows);
            expectedStudy = table(reference, result, string(data.Samples.SampleID(rows)), ...
                data.Samples.Day(rows), 'VariableNames', {'Reference', 'Result', 'ReportID', 'Day'});
            expected = patworks.validation.assessMethodPerformance(expectedStudy, NumSimulations=0);
            a = app.result().Assessment;
            testCase.verifyEqual(a.Conclusion, expected.Conclusion);
            testCase.verifyEqual(a.Levels, expected.Levels);
            testCase.verifyEqual(a.Precision, expected.Precision);
            testCase.verifySubstring(string(control(app, 'Conclusion').Text), expected.Conclusion);

            % A criterion is a change: assessed again, undone, redone.
            app.setStudyOption("BiasLimit", 0.3);
            testCase.verifyEqual(app.Study.BiasLimit, 0.3);
            withLimit = patworks.validation.assessMethodPerformance(expectedStudy, NumSimulations=0, BiasLimit=0.3);
            testCase.verifyEqual(app.result().Assessment.Criteria, withLimit.Criteria);
            testCase.verifyEqual(app.Timings.Action(end), "BiasLimit → 0.3");
            testCase.verifyTrue(app.IsDirty);
            app.undo();
            testCase.verifyTrue(isnan(app.Study.BiasLimit));
            testCase.verifyFalse(app.IsDirty);
            app.redo();
            testCase.verifyEqual(app.Study.BiasLimit, 0.3);
            app.setStudyOption("BiasLimit", []);
            testCase.verifyTrue(isnan(app.Study.BiasLimit));

            % The criteria table and the settings form call the same method.
            criteria = control(app, 'Criteria');
            row = find(string(criteria.Data(:, 1)) == "SlopeLimits");
            criteria.CellEditCallback(criteria, struct('Indices', [row 2], 'NewData', '0.9, 1.1'));
            testCase.verifyEqual(app.Study.SlopeLimits, [0.9 1.1]);
            criteria.CellEditCallback(criteria, struct('Indices', [row 2], 'NewData', 'abc'));
            testCase.verifyEqual(app.Study.SlopeLimits, [0.9 1.1]);
            testCase.verifySubstring(app.Status, "Not applied");
            testCase.change(app, 'option:Scope', 'intermediate');
            testCase.verifyEqual(app.Study.Scope, "intermediate");
            testCase.change(app, 'option:IndependentUnit', 'Day');
            testCase.verifyEqual(app.Study.IndependentUnit, "Day");

            % Rejected values never become the state.
            testCase.verifyError(@() app.setStudyOption("BiasLimit", -1), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setStudyOption("NumSimulations", 1), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setStudyOption("IndependentUnit", "Analyst"), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setStudyOption("SlopeLimits", [1.1 0.9]), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setStudyOption("Nope", 1), 'patworks:app:UnknownOption');
            testCase.verifyEqual(app.Study.Scope, "intermediate");

            % The evidence table follows its drop-down.
            app.showEvidence("Precision");
            testCase.verifyEqual(height(control(app, 'EvidenceTable').Data), height(app.result().Assessment.Precision));
            testCase.verifyError(@() app.showCondition("nope"), 'patworks:app:Condition');
        end

        function compareIsPairedModelComparison(testCase)
            [data, fitted, baseline] = study();
            app = testCase.launch(fitted, data, Baseline=baseline);
            app.showView("compare");
            rows = find(string(data.Samples.Role) == "test");
            y = data.Y(rows, 1);
            ids = string(data.Samples.SampleID(rows));
            baselineAll = predict(baseline, data);
            fittedAll = predict(fitted, data);
            a = table("row " + rows, ids, y, baselineAll(rows), ...
                'VariableNames', {'SampleID', 'SpecimenID', 'Observed', 'Predicted'});
            b = a;
            b.Predicted = fittedAll(rows);
            expected = patworks.metrics.pairedModelComparison(a, b, ModelNames=["Baseline" "This model"]);
            % With the number of components: the one thing that may differ.
            testCase.verifySubstring(string(control(app, 'Inputs').Text), "Baseline: PLS (");
            testCase.verifySubstring(string(control(app, 'Inputs').Text), " component");
            c = app.result().Comparison;
            testCase.verifyEqual(c.Summary, expected.Summary);
            testCase.verifyEqual(c.Summary.RMSE_A, patworks.metrics.rmse(y, a.Predicted), RelTol=1e-12);
            testCase.verifyEqual(c.Summary.RMSE_B, patworks.metrics.rmse(y, b.Predicted), RelTol=1e-12);
            points = cohortPoints(app.Axes.Compare, "Test");
            testCase.verifyEqual(points.XData(:), abs(a.Predicted - y), AbsTol=1e-12);
            testCase.verifyEqual(points.YData(:), abs(b.Predicted - y), AbsTol=1e-12);
            testCase.verifyEqual(control(app, 'ComparisonTable').Data{1, 1}, numel(rows));

            % Without a baseline the view says what to pass.
            alone = testCase.launch(fitted, data);
            alone.showView("compare");
            testCase.verifySubstring(string(control(alone, 'ComparePlotPrompt').String), "Baseline=");
            testCase.verifyEmpty(alone.result().Comparison);
            testCase.verifyError(@() alone.writeReport("comparison", fullfile(testCase.Folder, "c")), ...
                'patworks:app:ReportUnavailable');
        end

        function reportsAreWrittenOnRequestOnly(testCase)
            [d, ~, ~, fitted] = beer();
            pcr = fit(patworks.Pipeline({patworks.regression.PCR(NumComponents=3)}), d.role("calibration"));
            app = testCase.launch(pcr, d);
            % Model report: PLS only; the button says why it is off.
            button = control(app, 'ReportModel');
            testCase.verifyEqual(string(button.Enable), "off");
            testCase.verifySubstring(string(button.Tooltip), "PLS");
            testCase.verifyError(@() app.writeReport("model", fullfile(testCase.Folder, "m")), ...
                'patworks:app:ReportUnavailable');
            testCase.verifyFalse(isfolder(fullfile(testCase.Folder, "m")));
            testCase.verifyEqual(string(control(app, 'ReportValidation').Enable), "off");

            % A button asks for the folder (here ReportFolderFcn instead of a dialog).
            pls = testCase.launch(fitted, d);
            target = fullfile(testCase.Folder, "pressed");
            pls.ReportFolderFcn = @(kind) fullfile(target, kind);
            press(control(pls, 'ReportModel'));
            testCase.verifyTrue(isfile(fullfile(target, "model", "report.html")));
            testCase.verifyEqual(pls.Reports.Folder, string(fullfile(target, "model")));
            testCase.verifySubstring(pls.Status, "Wrote the model report");
            testCase.verifySubstring(string(control(pls, 'ReportList').Text), "model: ");
            % Cancelled: nothing written, nothing listed.
            pls.ReportFolderFcn = @(kind) "";
            press(control(pls, 'ReportModel'));
            testCase.verifyEqual(height(pls.Reports), 1);
            % A folder that is not empty is never overwritten.
            pls.ReportFolderFcn = @(kind) fullfile(target, "model");
            press(control(pls, 'ReportModel'));
            testCase.verifyEqual(height(pls.Reports), 1);
            testCase.verifySubstring(pls.Status, "Not applied");
        end

        function modelReportIsOffForSeveralResponses(testCase)
            % The window validates one response and writeModelReport
            % documents every response of the model: off, with the reason.
            d2 = twoResponses();
            pls2 = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=3)}), d2.role("calibration"));
            app = testCase.launch(pls2, d2, Response=2);
            button = control(app, 'ReportModel');
            testCase.verifyEqual(string(button.Enable), "off");
            testCase.verifySubstring(string(button.Tooltip), "predicts 2 responses");
            testCase.verifySubstring(string(button.Tooltip), "Response=2");
            testCase.verifySubstring(string(control(app, 'ReportHint').Text), "Model: one response only");
            refused = fullfile(testCase.Folder, "refused");
            testCase.verifyError(@() app.writeReport("model", refused), 'patworks:app:ReportUnavailable');
            testCase.verifyFalse(isfolder(refused));
            testCase.verifyEqual(height(app.Reports), 0);

            % A model of one of the two responses, on the same data: written.
            one = d2.response(2);
            pls1 = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=3)}), one.role("calibration"));
            app = testCase.launch(pls1, d2, Response=2);
            testCase.verifyEqual(string(control(app, 'ReportModel').Enable), "on");
            testCase.verifyFalse(contains(string(control(app, 'ReportHint').Text), "Model:"));
            folder = app.writeReport("model", fullfile(testCase.Folder, "one"));
            splits = reportSplits(folder);
            for name = ["train", "test"]
                role = replace(name, "train", "calibration");
                rows = d2.role(role);
                testCase.verifyEqual(splits.(name).RMSE, ...
                    patworks.metrics.rmse(rows.Y(:, 2), predict(pls1, rows)), name, RelTol=1e-10);
            end
        end

        function modelReportOfASchemaFirstPipeline(testCase)
            % A FeatureSchema fitted on data with axis units asks for the
            % units too: the report gets the metadata predict gets. The
            % schema changes no value, so the numbers are those without it.
            [d, cal] = beer();
            steps = {patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)};
            fitted = fit(patworks.Pipeline([{patworks.io.FeatureSchema()}, steps]), cal);
            testCase.assertTrue(isfield(fitted.Steps{1}.Schema, 'XAxisUnits'));
            app = testCase.launch(fitted, d);
            first = fullfile(testCase.Folder, "first");
            written = app.writeReport("model", fullfile(first, "model"));
            testCase.verifyTrue(isfile(fullfile(written, "report.html")));
            plain = testCase.launch(fit(patworks.Pipeline(steps), cal), d);
            expected = reportSplits(plain.writeReport("model", fullfile(testCase.Folder, "plain")));
            splits = reportSplits(written);
            for name = ["train", "test"]
                testCase.verifyEqual(splits.(name).RMSE, expected.(name).RMSE, name, RelTol=1e-12);
            end
            r = app.result();
            code = app.generateCode();
            testCase.verifySubstring(code, "Metadata=rmfield(data.metadata(), ""SampleIDs"")");
            second = fullfile(testCase.Folder, "second");
            out = runScript(rebase(code, second), data=d, fitted=fitted);
            testCase.verifyEqual(rmfield(out, 'Reports'), rmfield(decisions(r), 'Reports'));
            testCase.verifyEqual(reportSplits(fullfile(second, "model")), splits);
        end

        function theSidebarShowsTheSettingsOfTheViewShown(testCase)
            % The method performance settings are in the sidebar only with
            % their view (built when first shown, with values set from
            % code before); the residual axis only with Prediction; the
            % reports that are off say in a line what turns them on.
            [d, ~, ~, fitted] = beer();
            app = testCase.launch(fitted, d, NumSimulations=0);
            testCase.verifyEmpty(findall(app.Figure, 'Tag', 'Settings:Study'));
            testCase.verifyEqual(string(control(app, 'ResidualAxis').Visible), "on");
            hint = string(control(app, 'ReportHint').Text);
            testCase.verifySubstring(hint, "CV: open with CV=");
            testCase.verifySubstring(hint, "Comparison: Baseline= or Hold");
            testCase.verifySubstring(string(control(app, 'ReleaseModel').Tooltip), "no model is held");
            app.setStudyOption("Confidence", 0.9);
            app.showView("methodPerformance");
            form = findall(app.Figure, 'Tag', 'Settings:Study');
            testCase.verifyEqual(string(form.Visible), "on");
            testCase.verifyNotEmpty(findall(form, 'Type', 'uispinner', 'Value', 0.9));
            testCase.verifyEqual(string(control(app, 'ResidualAxis').Visible), "off");
            testCase.verifyEqual(string(control(app, 'ResetView').Parent.Visible), "off");
            app.showView("compare");
            testCase.verifyEqual(string(form.Parent.Parent.Visible), "off");
            testCase.verifyEqual(string(control(app, 'ResetView').Parent.Visible), "on");
            testCase.verifyEqual(string(control(app, 'ResidualAxis').Visible), "off");
            % Hidden rows have no height and come after the shown ones.
            panel = form.Parent.Parent;
            side = panel.Parent;
            testCase.verifyEqual(side.RowHeight{panel.Layout.Row}, 0);
            testCase.verifyGreaterThan(panel.Layout.Row, control(app, 'ReportList').Layout.Row);
        end

        function seenTestRowsAreNamed(testCase)
            [d, ~, ~, fitted] = beer();
            app = testCase.launch(fitted, d, TestSeen=true);
            testCase.verifySubstring(string(control(app, 'SeenNote').Text), "not an independent estimate");
            testCase.verifySubstring(app.generateCode(), "% Note: the test rows were seen before this model was chosen");
            fresh = testCase.launch(fitted, d);
            testCase.verifyEqual(string(control(fresh, 'SeenNote').Text), "");
        end

        function reopensAsItWas(testCase)
            [data, fitted, baseline] = study();
            app = testCase.launch(fitted, data, Baseline=baseline, NumSimulations=0);
            app.showView("methodPerformance");
            app.setStudyOption("ErrorLimit", 0.4);
            app.showEvidence("Levels");
            app.residualsAgainst("sample");
            app.highlightSample(30);
            r = app.result();
            testCase.verifyEqual(r.Restore.Window, "patworks.app.Validation");
            file = fullfile(testCase.Folder, "restore.mat");
            restore = r.Restore;
            save(file, "restore");
            loaded = load(file, "restore");
            again = testCase.launch(fitted, data, Baseline=baseline, NumSimulations=0, Restore=loaded.restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.ViewName, "methodPerformance");
            testCase.verifyEqual(again.Study.ErrorLimit, 0.4);
            testCase.verifyEqual(again.Evidence, "Levels");
            testCase.verifyEqual(again.ResidualAxis, "sample");
            testCase.verifyEqual(again.Highlighted, 30);
            testCase.verifyFalse(again.IsDirty);
            testCase.verifyEqual(decisions(again.result()), decisions(r));
            % Other inputs (no baseline): the decisions, not the results.
            other = testCase.launch(fitted, data, NumSimulations=0, Restore=loaded.restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.Study.ErrorLimit, 0.4);
            testCase.verifyError(@() patworks.app.Model(Restore=loaded.restore, Visible="off"), ...
                'patworks:app:RestoreWindow');
        end

        function theMarkStaysOnItsOwnRows(testCase)
            % The marked row is a row number: on other rows it would ring
            % another sample, so only the same inputs take it back.
            [d, ~, ~, fitted] = beer();
            app = testCase.launch(fitted, d);
            app.residualsAgainst("sample");
            app.highlightSample(5);
            restore = app.result().Restore;
            same = testCase.launch(fitted, d, Restore=restore);
            testCase.verifyEqual(same.Restored, "state+cache");
            testCase.verifyEqual(same.Highlighted, 5);
            other = testCase.launch(fitted, d.rows([1, 3:d.NumSamples]), Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.ResidualAxis, "sample");
            testCase.verifyEqual(other.Highlighted, 0);
        end

        function keysClicksAndClosing(testCase)
            [data, fitted, baseline] = study();
            app = testCase.launch(fitted, data, Baseline=baseline, NumSimulations=0);
            key(app, '3');
            testCase.verifyEqual(app.ViewName, "methodPerformance");
            key(app, '2');
            testCase.verifyEqual(app.ViewName, "compare");
            press(control(app, 'ViewPrediction'));
            testCase.verifyEqual(app.ViewName, "prediction");
            key(app, 'downarrow');
            testCase.verifyEqual(app.Highlighted, 1);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Highlighted, 2);
            key(app, 'escape');
            testCase.verifyEqual(app.Highlighted, 0);

            % Typing a limit into the editable Criteria table is text
            % entry: - and 0 never zoom or reset a plot (review 2026-12-12).
            criteria = findall(app.Figure, 'Tag', 'Criteria');
            try
                app.Figure.CurrentObject = criteria;
            catch
                % CurrentObject cannot be set here: the check is skipped.
            end
            if isequal(app.Figure.CurrentObject, criteria)
                limits = app.Axes.Predicted.XLim;
                key(app, 'hyphen');
                key(app, '0');
                testCase.verifyEqual(app.Axes.Predicted.XLim, limits);
                app.Figure.CurrentObject = app.Axes.Predicted;
            end

            % A click on a test point names it in the status bar and rings it.
            view = app.Views.Predicted;
            row = find(string(data.Samples.Role) == "test", 1);
            view.clickAt(view.X(row), view.Y(row));
            testCase.verifyEqual(app.Highlighted, row);
            testCase.verifySubstring(app.Status, "Test · reference");
            testCase.verifyNotEmpty(findall(app.Axes.Predicted, 'Tag', 'PATworksSelection'));
            % The same row in the comparison plot.
            app.showView("compare");
            compare = app.Views.Compare;
            testCase.verifyEqual(compare.Highlighted, 1);

            % Cohort and residual axis from their controls.
            testCase.change(app, 'ResidualAxis', 'sample');
            testCase.verifyEqual(app.ResidualAxis, "sample");
            testCase.verifyError(@() app.setCohort("validation"), 'patworks:app:Cohort');

            expected = app.result();
            code = app.generateCode();
            close(app);
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(decisions(app.result()), decisions(expected));
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyError(@() app.setStudyOption("BiasLimit", 1), 'patworks:app:Closed');
            testCase.verifyError(@() app.showView("compare"), 'patworks:app:Closed');
            testCase.verifyError(@() app.writeReport("methodPerformance", fullfile(testCase.Folder, "x")), ...
                'patworks:app:Closed');
        end

        function cohortChoosesTheRowsAssessed(testCase)
            [original, fitted] = study();
            roles = string(original.Samples.Role);
            last = find(roles == "test", 4, 'last');
            roles(last) = "validation";
            data = patworks.SpectralData(original.X, Axis=original.Axis, Y=original.Y, ...
                SampleIDs=original.SampleID, Samples=table(roles, original.Samples.Day, ...
                'VariableNames', {'Role', 'Day'}));
            app = testCase.launch(fitted, data, NumSimulations=0, Cohort="validation");
            app.showView("methodPerformance");
            testCase.verifyEqual(app.Cohort, "Validation");
            testCase.verifyEqual(string(app.Statistics.Cohort), ["Calibration (fit)"; "Test"; "Validation"]);
            testCase.verifyEqual(height(app.result().Assessment.Reports), 2);
            app.setCohort("test");
            testCase.verifyEqual(app.Cohort, "Test");
            testCase.verifyEqual(app.Timings.Action(end), "Cohort → Test");
            app.undo();
            testCase.verifyEqual(app.Cohort, "Validation");
            code = app.generateCode();
            testCase.verifySubstring(code, "studyRows = find(cohort == ""Validation"");");
            testCase.verifyEqual(runScript(code, data=data, fitted=fitted), decisions(app.result()));
        end

        function openComputesOnlyTheStatistics(testCase)
            % Opening predicts the rows and computes the statistics; the
            % comparison, the baseline's predictions and the assessment wait
            % for their view. The first frame within the open budget (3 s),
            % scaled for the shared CI machines as the gallery numbers show.
            [data, fitted, baseline, cv] = study();
            app = testCase.launch(fitted, data, CV=cv, Baseline=baseline);
            testCase.verifyEqual(app.Computed, struct('Comparisons', 0, 'Assessments', 0, ...
                'BaselinePredictions', 0, 'ModelScores', 0));
            factor = 2;
            if ~isempty(getenv('PATWORKS_CI_PROFILE')) || ~isempty(getenv('GITHUB_ACTIONS'))
                factor = 4;
            end
            testCase.verifyLessThan(app.StartupSeconds, factor * app.OpenBudgetMs / 1000, ...
                sprintf('Opened in %.2f s', app.StartupSeconds));
            testCase.verifyEqual(app.Timings.Action(1), "opened");
            % The method performance view with simulations waits for Assess.
            app.showView("methodPerformance");
            testCase.verifyEqual(app.Computed.Assessments, 0);
            testCase.verifyEmpty(app.result().Assessment);
            testCase.verifySubstring(string(control(app, 'Conclusion').Text), "press Assess");
            testCase.verifyEqual(string(control(app, 'ReportMethodPerformance').Enable), "off");
            app.showView("compare");
            testCase.verifyEqual(app.Computed.Comparisons, 1);
            testCase.verifyEqual(app.Computed.BaselinePredictions, 1);
        end

        function assessRunsTheSimulationsOnRequest(testCase)
            [data, fitted] = study();
            app = testCase.launch(fitted, data, StudyColumns=struct('Day', "Day"), NumSimulations=20);
            app.showView("methodPerformance");
            testCase.verifyEqual(string(control(app, 'Assess').Enable), "on");
            key(app, 'a');
            testCase.verifyEqual(app.Computed.Assessments, 1);
            testCase.verifyFalse(app.IsAssessing);
            testCase.verifyEqual(string(control(app, 'Assess').Enable), "off");
            testCase.verifySubstring(app.Status, "Assessed in");
            rows = find(string(data.Samples.Role) == "test");
            everyRow = predict(fitted, data);
            expectedStudy = table(data.Y(rows, 1), everyRow(rows), string(data.Samples.SampleID(rows)), ...
                data.Samples.Day(rows), 'VariableNames', {'Reference', 'Result', 'ReportID', 'Day'});
            expected = patworks.validation.assessMethodPerformance(expectedStudy, NumSimulations=20);
            testCase.verifyEqual(app.result().Assessment.Precision, expected.Precision);
            % An edit needs another Assess; going back finds the one made.
            app.setStudyOption("Scope", "intermediate");
            testCase.verifyEmpty(app.result().Assessment);
            app.undo();
            testCase.verifyEqual(app.result().Assessment.Precision, expected.Precision);
            testCase.verifyEqual(app.Computed.Assessments, 1);
            code = app.generateCode();
            testCase.verifySubstring(code, "NumSimulations=20");
            testCase.verifyEqual(runScript(code, data=data, fitted=fitted), decisions(app.result()));
        end

        function classifierStatisticsMatchThePublicApi(testCase)
            d = irisWithTest();
            cal = d.role("calibration");
            test = d.role("test");
            model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)});
            fitted = fit(model, cal);
            baseline = fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=1)}), cal);
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            cv = patworks.modelSelection.crossValidate(model, cal, cal.classLabels(), Splits=splits, ...
                Scoring="balancedAccuracy", NJobs=1);
            app = testCase.launch(fitted, d, CV=cv, Baseline=baseline);
            testCase.verifyEqual(app.Task, "classification");
            testCase.verifyEqual(app.Computed.Comparisons, 0);
            r = app.result();
            testCase.verifyEqual(string(r.Statistics.Cohort), ["Calibration (fit)"; "Calibration (CV)"; "Test"]);
            testCase.verifyEqual(r.Statistics.Properties.VariableNames, ...
                {'Cohort', 'N', 'Accuracy', 'BalancedAccuracy', 'MacroF1', 'NotAssigned'});
            truthTest = string(test.classLabels());
            predictedTest = predict(fitted, test);
            testReport = patworks.metrics.classificationReport(truthTest, predictedTest);
            testCase.verifyEqual(r.Statistics.N(3), test.NumSamples);
            testCase.verifyEqual(r.Statistics.Accuracy(3), patworks.metrics.accuracy(truthTest, predictedTest), ...
                AbsTol=1e-12);
            testCase.verifyEqual(r.Statistics.BalancedAccuracy(3), testReport.BalancedAccuracy, AbsTol=1e-12);
            testCase.verifyEqual(r.ClassReports.Report{3}.PerClass.Sensitivity, testReport.PerClass.Sensitivity, ...
                AbsTol=1e-12);
            testCase.verifyEqual(r.Statistics.BalancedAccuracy(2), cv.Score, AbsTol=1e-12);
            testCase.verifyEqual(string(r.TestPredicted), string(predictedTest));
            testCase.verifyEqual(r.Predictions.Properties.VariableNames, ...
                {'Row', 'SampleID', 'Cohort', 'Reference', 'Predicted', 'Correct'});
            % The confusion and per-class report of the test rows; LV scores by class.
            testCase.verifyEqual(app.ReportCohort, "Test");
            testCase.verifyEqual(numel(findall(app.Axes.Confusion, 'Tag', 'ConfusionText')), ...
                numel(testReport.Counts(:, 1:end - ~any(testReport.Counts(:, end)))));
            testCase.verifyEqual(height(control(app, 'ClassReport').Data), numel(testReport.PerClass.Class));
            testCase.verifySubstring(app.Views.ModelView.TitleString, "Scores by true class");
            app.showReport("Calibration (CV)");
            testCase.verifySubstring(app.Headers.Confusion.Title, "Calibration (CV)");
            % Reports: only the CV report takes a classifier.
            testCase.verifyEqual(string(control(app, 'ReportValidation').Enable), "on");
            testCase.verifySubstring(string(control(app, 'ReportModel').Tooltip), "regression");
            testCase.verifySubstring(string(control(app, 'ReportComparison').Tooltip), "confusion");
            testCase.verifyEqual(string(control(app, 'ViewMethodPerformance').Enable), "off");
            % Compare: both confusion matrices on the test rows and McNemar's test.
            app.showView("compare");
            c = app.result().Comparison;
            testCase.verifyEqual(c.Test, "McNemar");
            testCase.verifyEqual(c.Candidate.Accuracy, testReport.Accuracy, AbsTol=1e-12);
            testCase.verifyEqual(c.Baseline.Accuracy, patworks.metrics.accuracy(truthTest, ...
                predict(baseline, test)), AbsTol=1e-12);
            testCase.verifySubstring(string(control(app, 'CompareNote').Text), "McNemar");
            % result() is the generated code, the CV report written again.
            app.writeReport("validation", fullfile(testCase.Folder, "first", "cv"));
            r = app.result();
            code = app.generateCode();
            testCase.verifySubstring(code, "% Validation of a fitted classifier");
            out = runScript(rebase(code, fullfile(testCase.Folder, "second")), data=d, fitted=fitted, ...
                cv=cv, baseline=baseline);
            testCase.verifyEqual(rmfield(out, 'Reports'), rmfield(decisions(r), 'Reports'));
            testCase.verifyTrue(isfolder(fullfile(testCase.Folder, "second", "cv")));
            % Restore: the class pair, the confusion shown, the comparison.
            app.highlightSample(5);
            restore = app.result().Restore;
            again = testCase.launch(fitted, d, CV=cv, Baseline=baseline, Restore=restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.ReportCohort, "Calibration (CV)");
            testCase.verifyEqual(again.ViewName, "compare");
            testCase.verifyEqual(again.Highlighted, 5);
            testCase.verifyEqual(rmfield(decisions(again.result()), 'Reports'), rmfield(decisions(r), 'Reports'));
            % Seen test rows: named in the window and the code.
            seen = testCase.launch(fitted, d, TestSeen=true);
            testCase.verifySubstring(string(control(seen, 'SeenNote').Text), "not an independent estimate");
            testCase.verifySubstring(seen.generateCode(), "% Note: the test rows were seen");
        end

        function classifierTablesShowMCC(testCase)
            % PLS-DA: the MCC of every Statistics row and of every class,
            % from classificationReport; SIMCA (membership): overall "–".
            d = irisWithTest();
            cal = d.role("calibration");
            test = d.role("test");
            fitted = fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)}), cal);
            app = testCase.launch(fitted, d);
            statistics = control(app, 'Statistics');
            column = find(string(statistics.ColumnName) == "MCC");
            testCase.assertNumElements(column, 1);
            testCase.verifyEqual(column, find(string(statistics.ColumnName) == "Macro F1") + 1);
            truthTest = string(test.classLabels());
            predictedTest = string(predict(fitted, test));
            expected = patworks.metrics.matthewsCorrelation(truthTest, predictedTest);
            testRow = find(string(statistics.Data(:, 1)) == "Test");
            testCase.verifyEqual(string(statistics.Data{testRow, column}), string(sprintf("%.3f", expected)));
            calReport = patworks.metrics.classificationReport(string(cal.classLabels()), string(predict(fitted, cal)));
            testCase.verifyEqual(string(statistics.Data{1, column}), string(sprintf("%.3f", calReport.MCC)));
            report = control(app, 'ClassReport');
            perClass = find(string(report.ColumnName) == "MCC");
            testCase.assertNumElements(perClass, 1);
            testCase.verifyEqual(perClass, find(string(report.ColumnName) == "F1") + 1);
            testReport = patworks.metrics.classificationReport(truthTest, predictedTest);
            shown = replace(compose("%.3f", testReport.PerClass.MCC), "NaN", "–");
            testCase.verifyEqual(string(report.Data(:, perClass)), shown(:));
            testCase.verifySubstring(string(control(app, 'StatisticsTitle').Tooltip), "Matthews correlation");

            simca = fit(patworks.Pipeline({patworks.classification.SIMCA(NumComponents=2, NJobs=1)}), cal);
            other = testCase.launch(simca, d);
            statistics = control(other, 'Statistics');
            column = find(string(statistics.ColumnName) == "MCC");
            testCase.assertNumElements(column, 1);
            testCase.verifyEqual(string(statistics.Data(:, column)), repmat("–", height(other.Statistics), 1));
            report = control(other, 'ClassReport');
            perClass = find(string(report.ColumnName) == "MCC");
            testCase.assertNumElements(perClass, 1);
            details = diagnostics(simca, test);
            expected = patworks.metrics.classificationReport(truthTest, details.Membership, ...
                Classes=simca.Steps{end}.Classes);
            shown = replace(compose("%.3f", expected.PerClass.MCC), "NaN", "–");
            testCase.verifyEqual(string(report.Data(:, perClass)), shown(:));
        end

        function confusionCellsNeverRoundToAllOrNothing(testCase)
            % Two classes far apart, with one sample of A among the B
            % samples: the counts are known, and a share that is not
            % exactly 0 or 1 never reads 0 % or 100 %. 199 and 1 of 200
            % are ties of the rounding (99.5 % and 0.5 %).
            expected = {250, ["249|>99 %", "1|<1 %"; "0|0 %", "250|100 %"]; ...
                200, ["199|>99 %", "1|1 %"; "0|0 %", "200|100 %"]};
            for k = 1:size(expected, 1)
                n = expected{k, 1};
                [X, labels] = oneAmongTheOthers(n);
                fitted = fit(patworks.classification.PLSDA(NumComponents=1), X, labels);
                app = testCase.launch(fitted, X, labels);
                report = app.result().ClassReports.Report{1};
                testCase.assertEqual(report.Counts(:, 1:2), [n - 1, 1; 0, n]);
                testCase.verifyEqual(confusionTexts(app.Axes.Confusion), expected{k, 2}, "n = " + n);
            end
        end

        function classifierCompareRunsMcNemar(testCase)
            % McNemar's test of the test rows equals a direct
            % pairedClassifierComparison call; replicate scans make the
            % specimen the unit; result() is the generated code.
            d = irisWithTest();
            cal = d.role("calibration");
            test = d.role("test");
            fitted = fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)}), cal);
            baseline = fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=1)}), cal);
            app = testCase.launch(fitted, d, Baseline=baseline);
            testCase.verifyEqual(app.Computed.Comparisons, 0);
            app.showView("compare");
            c = app.result().Comparison;
            truthTest = string(test.classLabels());
            ids = string(test.SampleID);
            a = table(ids, truthTest, string(predict(baseline, test)), ...
                'VariableNames', {'SampleID', 'Observed', 'Predicted'});
            b = a;
            b.Predicted = string(predict(fitted, test));
            expected = patworks.metrics.pairedClassifierComparison(a, b);
            testCase.verifyEqual(c.Test, "McNemar");
            testCase.verifyEqual(c.Paired.Unit, "sample");
            names = ["OnlyACorrect" "OnlyBCorrect" "BothCorrect" "BothWrong" "PValueExact" "PValueMidP" ...
                "Accuracy_A" "Accuracy_B" "DeltaAccuracy" "BalancedAccuracy_A" "BalancedAccuracy_B" ...
                "DeltaBalancedAccuracy" "MCC_A" "MCC_B" "DeltaMCC"];
            testCase.verifyEqual(c.Paired.Summary{1, names}, expected.Summary{1, names}, AbsTol=1e-12);
            testCase.verifyEqual(c.Paired.ModelNames, ["Baseline"; "This model"]);
            note = string(control(app, 'CompareNote').Text);
            s = expected.Summary;
            testCase.verifySubstring(note, "b = " + s.OnlyACorrect + " (only the baseline right)");
            testCase.verifySubstring(note, "c = " + s.OnlyBCorrect + " (only this model right)");
            testCase.verifySubstring(note, "exact p = ");
            testCase.verifySubstring(replace(note, [string(char(160)), string(char(8209))], [" ", "-"]), "mid-p = ");
            testCase.verifySubstring(note, "MCC ");
            testCase.verifyFalse(contains(note, "unit: specimen"));
            testCase.verifySubstring(string(control(app, 'CompareNote').Tooltip), "Fagerland");
            comparisonTable = control(app, 'ComparisonTable');
            testCase.verifyEqual(string(comparisonTable.ColumnName(5)), "MCC");
            code = app.generateCode();
            testCase.verifySubstring(code, "patworks.metrics.pairedClassifierComparison(baselineRows, candidateRows");
            testCase.verifyFalse(contains(code, "SpecimenID"));
            testCase.verifyEqual(runScript(code, data=d, fitted=fitted, baseline=baseline), decisions(app.result()));
            % Restore keeps the test.
            again = testCase.launch(fitted, d, Baseline=baseline, Restore=app.result().Restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.result().Comparison, c);
            testCase.verifyEqual(again.Computed.Comparisons, 0);

            % Replicate scans: test rows 10k share the SampleID of rows 10k - 5.
            samples = d.Samples;
            sampleIDs = "S" + (1:d.NumSamples).';
            sampleIDs(10:10:end) = sampleIDs(5:10:end);
            samples.SampleID = sampleIDs;
            replicated = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples, Name="iris");
            specimenApp = testCase.launch(fitted, replicated, Baseline=baseline);
            specimenApp.showView("compare");
            c = specimenApp.result().Comparison;
            testCase.verifyEqual(c.Paired.Unit, "specimen");
            testCase.verifyEqual(c.Paired.Summary.Units, numel(unique(sampleIDs(5:5:end))));
            testCase.verifySubstring(string(control(specimenApp, 'CompareNote').Text), "unit: specimen");
            code = specimenApp.generateCode();
            testCase.verifySubstring(code, "evidence.SpecimenID = ids(pairRows);");
            testCase.verifyEqual(runScript(code, data=replicated, fitted=fitted, baseline=baseline), ...
                decisions(specimenApp.result()));
        end

        function repeatedCVIsRefusedWithItsMessage(testCase)
            % BaselineCV=: McNemar's test of the two cross-validations; a
            % repeated CV (each row held out twice) is refused and the
            % window says why; the code does the same.
            d = irisWithTest();
            cal = d.role("calibration");
            model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)});
            smaller = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=1)});
            fitted = fit(model, cal);
            baseline = fit(smaller, cal);
            labels = cal.classLabels();
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            cv = patworks.modelSelection.crossValidate(model, cal, labels, Splits=splits, NJobs=1);
            baselineCV = patworks.modelSelection.crossValidate(smaller, cal, labels, Splits=splits, NJobs=1);
            app = testCase.launch(fitted, d, CV=cv, Baseline=baseline, BaselineCV=baselineCV);
            app.showView("compare");
            c = app.result().Comparison;
            expected = patworks.metrics.pairedClassifierComparison(baselineCV, cv);
            testCase.verifyEqual(c.CVPaired.Summary{1, ["OnlyACorrect" "OnlyBCorrect" "PValueExact" "PValueMidP"]}, ...
                expected.Summary{1, ["OnlyACorrect" "OnlyBCorrect" "PValueExact" "PValueMidP"]}, AbsTol=1e-12);
            testCase.verifyEqual(c.CVMessage, "");
            testCase.verifySubstring(string(control(app, 'CompareNote').Text), "McNemar's test of the cross-validations");
            code = app.generateCode();
            testCase.verifySubstring(code, "pairedClassifierComparison(baselineCV, cv, ModelNames=");
            testCase.verifyEqual(runScript(code, data=d, fitted=fitted, cv=cv, baseline=baseline, ...
                baselineCV=baselineCV), decisions(app.result()));

            repeated = patworks.modelSelection.makeSplits(cal.NumSamples, Method="kfold", NumFolds=5, ...
                NumRepeats=2, Seed=3);
            cv2 = patworks.modelSelection.crossValidate(model, cal, labels, Splits=repeated, NJobs=1);
            baselineCV2 = patworks.modelSelection.crossValidate(smaller, cal, labels, Splits=repeated, NJobs=1);
            testCase.verifyError(@() patworks.metrics.pairedClassifierComparison(baselineCV2, cv2), ...
                'patworks:metrics:RepeatedAppearances');
            refused = testCase.launch(fitted, d, CV=cv2, Baseline=baseline, BaselineCV=baselineCV2);
            refused.showView("compare");
            c = refused.result().Comparison;
            testCase.verifyEmpty(c.CVPaired);
            testCase.verifySubstring(c.CVMessage, "held out 2 times");
            testCase.verifyEqual(c.Test, "McNemar");   % the test rows are still tested
            note = string(control(refused, 'CompareNote').Text);
            testCase.verifySubstring(note, "McNemar's test of the cross-validations was not run: ");
            testCase.verifySubstring(note, "held out 2 times");
            code = refused.generateCode();
            testCase.verifySubstring(code, "comparison.CVMessage = ");
            testCase.verifyEqual(runScript(code, data=d, fitted=fitted, cv=cv2, baseline=baseline, ...
                baselineCV=baselineCV2), decisions(refused.result()));
            % BaselineCV needs CV= and Baseline=, and a classifier.
            testCase.verifyError(@() patworks.app.Validation(fitted, d, BaselineCV=baselineCV, Visible="off"), ...
                'patworks:app:CV');
        end

        function crossValidationsAreTestedWithoutCohortRows(testCase)
            % BaselineCV= on calibration-only data: there is no test or
            % validation row, yet the two cross-validations are tested
            % (before 1.0 Compare showed only "no test rows" and
            % result(app).Comparison was []). The note says why the
            % cohort was not compared; the code does the same.
            d = irisWithTest();
            cal = d.role("calibration");
            model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)});
            smaller = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=1)});
            fitted = fit(model, cal);
            baseline = fit(smaller, cal);
            labels = cal.classLabels();
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            cv = patworks.modelSelection.crossValidate(model, cal, labels, Splits=splits, NJobs=1);
            baselineCV = patworks.modelSelection.crossValidate(smaller, cal, labels, Splits=splits, NJobs=1);
            app = testCase.launch(fitted, cal, CV=cv, Baseline=baseline, BaselineCV=baselineCV);
            app.showView("compare");
            c = app.result().Comparison;
            testCase.verifyNotEmpty(c);
            testCase.verifyEmpty(c.Baseline);
            testCase.verifyEmpty(c.Paired);
            testCase.verifyEqual(c.Test, "none");
            testCase.verifySubstring(c.Message, "no test or validation rows");
            expected = patworks.metrics.pairedClassifierComparison(baselineCV, cv);
            testCase.verifyEqual(c.CVPaired.Summary{1, ["OnlyACorrect" "OnlyBCorrect" "PValueExact"]}, ...
                expected.Summary{1, ["OnlyACorrect" "OnlyBCorrect" "PValueExact"]}, AbsTol=1e-12);
            note = string(control(app, 'CompareNote').Text);
            testCase.verifySubstring(note, "no test or validation rows");
            testCase.verifySubstring(note, "McNemar's test of the cross-validations");
            % The MCC tooltip names every reason for "–", not only one.
            tip = string(control(app, 'StatisticsTitle').Tooltip);
            testCase.verifySubstring(tip, "never assigned");
            code = app.generateCode();
            testCase.verifySubstring(code, "pairedClassifierComparison(baselineCV, cv, ModelNames=");
            testCase.verifyEqual(runScript(code, data=cal, fitted=fitted, cv=cv, baseline=baseline, ...
                baselineCV=baselineCV), decisions(app.result()));
        end

        function resultKeepsCellPredictionsInOneStruct(testCase)
            % A classifier fitted on a cellstr predicts a cell array:
            % result() is still one struct, with the predictions as
            % predict returns them.
            d = irisWithTest();
            cal = d.role("calibration");
            test = d.role("test");
            labels = cellstr(string(cal.classLabels()));
            testLabels = cellstr(string(test.classLabels()));
            fitted = fit(patworks.classification.PLSDA(NumComponents=2), cal.X, labels);
            expected = predict(fitted, test.X);
            testCase.assertClass(expected, 'cell');
            testCase.assertGreaterThan(numel(expected), 1);
            app = testCase.launch(fitted, cal.X, labels, Test=test.X, TestY=testLabels);
            r = app.result();
            testCase.verifySize(r, [1 1]);
            testCase.verifyEqual(r.TestPredicted, expected);
            testCase.verifyEqual(r.Predictions.Predicted(cal.NumSamples + 1:end), string(expected));
            testCase.verifyEqual(r.Statistics.Accuracy(2), mean(strcmp(expected, testLabels)), AbsTol=1e-12);
            testCase.verifyEqual(runScript(app.generateCode(), fitted=fitted, Xcal=cal.X, ycal=labels, ...
                Xtest=test.X, ytest=testLabels), decisions(r));
        end

        function simcaIsJudgedPerClassModel(testCase)
            d = irisWithTest();
            cal = d.role("calibration");
            test = d.role("test");
            simca = fit(patworks.Pipeline({patworks.classification.SIMCA(NumComponents=2, NJobs=1)}), cal);
            app = testCase.launch(simca, d);
            testCase.verifyEqual(string(app.Statistics.Cohort), ["Calibration (fit)"; "Test"]);
            details = diagnostics(simca, test);
            expected = patworks.metrics.classificationReport(string(test.classLabels()), details.Membership, ...
                Classes=simca.Steps{end}.Classes);
            r = app.result();
            testCase.verifyEqual(r.ClassReports.Report{2}.Mode, "membership");
            testCase.verifyEqual(r.ClassReports.Report{2}.PerClass.Sensitivity, expected.PerClass.Sensitivity, ...
                AbsTol=1e-12);
            testCase.verifyEqual(r.Statistics.Accuracy(2), expected.Accuracy, AbsTol=1e-12);
            % The Coomans plot of the Classification window, its class pair from the drop-downs.
            testCase.verifySubstring(app.Views.ModelView.TitleString, "Coomans plot");
            testCase.verifyFalse(app.Views.ModelView.Header.Shortened);
            classes = string(simca.Steps{end}.Classes);
            testCase.change(app, 'ClassB', char(classes(3)));
            testCase.verifyEqual(app.ClassPair, reshape(classes([1 3]), 1, []));
            testCase.verifySubstring(app.Views.ModelView.TitleString, classes(3));
            app.highlightSample(5);
            testCase.verifySubstring(app.Status, "accepted by");
            code = app.generateCode();
            testCase.verifySubstring(code, "membership = details.Membership;");
            testCase.verifySubstring(code, "Classes=classes");
            testCase.verifyEqual(runScript(code, data=d, fitted=simca), decisions(app.result()));
        end

        function reportsKeepWhatTheyWereWrittenFrom(testCase)
            % Reports written under one cohort and settings, then the
            % cohort and settings changed: the script still writes each
            % report from what it was written with, under names of its own.
            [data, fitted, baseline, cv] = studyWithValidation();
            app = testCase.launch(fitted, data, CV=cv, Baseline=baseline, StudyColumns=struct('Day', "Day"), ...
                NumSimulations=20);
            first = fullfile(testCase.Folder, "first");
            app.showView("methodPerformance");
            app.assess();
            % The plots drawn with cla reset get MATLAB's own toolbar and
            % default interactions back after the redraw.
            for ax = [app.Axes.Error, app.Axes.Precision]
                testCase.verifyEqual(string(ax.Toolbar.Visible), "on");
                testCase.verifyFalse(isappdata(ax, 'PATworksInteractionsOff'));
            end
            app.writeReport("methodPerformance", fullfile(first, "performance"));
            app.setStudyOption("ErrorLimit", 0.5);   % not assessed: no assessment in the script for it
            app.showView("compare");
            app.writeReport("comparison", fullfile(first, "comparison"));
            app.writeReport("model", fullfile(first, "model"));
            app.showView("prediction");
            app.setCohort("validation");   % never compared
            r = app.result();
            testCase.verifyEqual(r.Reports.Properties.VariableNames, {'Kind', 'Folder', 'Cohort', 'Settings'});
            testCase.verifyEqual(r.Reports.Kind, ["methodPerformance"; "comparison"; "model"]);
            testCase.verifyEqual(r.Reports.Cohort, ["Test"; "Test"; "Test"]);
            testCase.verifySubstring(r.Reports.Settings(1), "NumSimulations=20");
            testCase.verifyFalse(contains(r.Reports.Settings(1), "ErrorLimit"));
            testCase.verifyEmpty(r.Assessment);
            testCase.verifyEmpty(r.Comparison);
            code = app.generateCode();
            testCase.verifySubstring(code, "report1Assessment = patworks.validation.assessMethodPerformance(report1Study");
            testCase.verifySubstring(code, "report2Rows = find(cohort == ""Test"" & isfinite(y));");
            second = fullfile(testCase.Folder, "second");
            out = runScript(rebase(code, second), data=data, fitted=fitted, cv=cv, baseline=baseline);
            testCase.verifyEqual(rmfield(out, 'Reports'), rmfield(decisions(r), 'Reports'));
            testCase.verifyEqual(out.Reports(:, ["Kind" "Cohort" "Settings"]), r.Reports(:, ["Kind" "Cohort" "Settings"]));
            testCase.verifyEqual(out.Reports.Folder, replace(r.Reports.Folder, first, second));
            testCase.verifyTrue(isfile(fullfile(second, "performance", "index.html")));
            testCase.verifyTrue(isfile(fullfile(second, "comparison", "comparison.html")));
            testCase.verifyTrue(isfile(fullfile(second, "model", "report.html")));
            % The report's assessment is the one of the settings it was written with.
            saved = load(fullfile(second, "performance", "assessment.mat"));
            testCase.verifyTrue(isnan(saved.a.Options.ErrorLimit));
        end

        function testSeenNamesTheCohortsSeen(testCase)
            [data, fitted] = studyWithValidation();
            app = testCase.launch(fitted, data, TestSeen="test", Cohort="validation");
            testCase.verifyEqual(app.TestSeen, "Test");
            note = string(control(app, 'SeenNote').Text);
            testCase.verifySubstring(note, "The test rows were seen");
            testCase.verifyFalse(contains(note, "validation"));
            cells = string(control(app, 'Statistics').Data(:, 1));
            testCase.verifyEqual(cells, ["Calibration (fit)"; "Test · seen"; "Validation"]);
            testCase.verifySubstring(app.generateCode(), "% Note: the test rows were seen before this model was chosen");
            % The note does not follow the selected cohort.
            app.setCohort("test");
            app.setCohort("validation");
            testCase.verifyEqual(string(control(app, 'SeenNote').Text), note);
            % true: the default cohort (the test rows); several; none.
            byDefault = testCase.launch(fitted, data, TestSeen=true, Cohort="validation");
            testCase.verifyEqual(byDefault.TestSeen, "Test");
            both = testCase.launch(fitted, data, TestSeen=["Test" "Validation"]);
            testCase.verifySubstring(both.generateCode(), "% Note: the test and validation rows were seen");
            none = testCase.launch(fitted, data);
            testCase.verifyEmpty(none.TestSeen);
            testCase.verifyEqual(string(control(none, 'SeenNote').Text), "");
            testCase.verifyFalse(contains(none.generateCode(), "% Note:"));
            testCase.verifyError(@() patworks.app.Validation(fitted, data, TestSeen="nope", Visible="off"), ...
                'patworks:app:Cohort');
            testCase.verifyError(@() patworks.app.Validation(fitted, data, TestSeen=struct('a', 1), Visible="off"), ...
                'patworks:app:TestSeen');
        end

        function aCalibrationPointNamesItsCrossValidatedPrediction(testCase)
            [d, ~, ~, fitted, cv] = beer();
            app = testCase.launch(fitted, d, CV=cv);
            row = find(string(d.Samples.Role) == "calibration", 3);
            app.highlightSample(row(3));
            testCase.verifySubstring(app.Status, "predicted " + sprintf('%.4g', cv.OutOfFoldPredictions(3)) + " (CV)");
            points = cohortPoints(app.Axes.Predicted, "Calibration");
            testCase.verifyEqual(points.YData(3), cv.OutOfFoldPredictions(3), AbsTol=1e-12);
            % Without CV the fit is named as such.
            plain = testCase.launch(fitted, d);
            plain.highlightSample(row(3));
            testCase.verifySubstring(plain.Status, " (fit)");
        end

        function invalidRequestsHaveIdentifiers(testCase)
            [d, cal, ~, fitted] = beer();
            testCase.verifyError(@() patworks.app.Validation(42, d, Visible="off"), 'patworks:app:FittedModel');
            testCase.verifyError(@() patworks.app.Validation(patworks.Pipeline({patworks.regression.PLS()}), d, ...
                Visible="off"), 'patworks:app:NotFitted');
            iris = patworks.datasets.load("iris");
            plsda = fit(patworks.classification.PLSDA(NumComponents=2), iris.X, iris.Samples.Class);
            classifier = testCase.launch(plsda, iris);
            testCase.verifyEqual(classifier.Task, "classification");
            testCase.verifyError(@() classifier.assess(), 'patworks:app:NotForClassifier');
            testCase.verifyError(@() classifier.setClassPair("setosa", "setosa"), 'patworks:app:ClassPair');
            testCase.verifyError(@() classifier.showReport("Test"), 'patworks:app:Cohort');
            testCase.verifyError(@() patworks.app.Validation(plsda, d, Visible="off"), 'patworks:app:NoClassLabels');
            testCase.verifyError(@() patworks.app.Validation(fitted, Visible="off"), 'patworks:app:DataType');
            testCase.verifyError(@() patworks.app.Validation(fitted, d, Cohort="validation", Visible="off"), ...
                'patworks:app:Cohort');
            testCase.verifyError(@() patworks.app.Validation(fitted, d, CV=struct('a', 1), Visible="off"), ...
                'patworks:app:CV');
            testCase.verifyError(@() patworks.app.Validation(fitted, d, StudyColumns=struct('Day', "Nope"), ...
                Visible="off"), 'patworks:app:StudyColumns');
            testCase.verifyError(@() patworks.app.Validation(fitted, d, StudyColumns=struct('Mood', "Role"), ...
                Visible="off"), 'patworks:app:StudyColumns');
            testCase.verifyError(@() patworks.app.Validation(fitted, d, BiasLimit=-2, Visible="off"), ...
                'patworks:app:OptionValue');
            testCase.verifyError(@() patworks.app.Validation(fitted, cal.X, Visible="off"), 'patworks:app:TargetSize');
            app = testCase.launch(fitted, d);
            testCase.verifyError(@() app.highlightSample(1000), 'patworks:app:SampleIndex');
        end

        function useResultsFiresCommittedAndPickWaits(testCase)
            [d, ~, ~, fitted] = beer();
            app = testCase.launch(fitted, d);
            received = containers.Map({'r'}, {[]});
            listener = addlistener(app, 'Committed', @(~, e) store(received, e.Result));
            testCase.addTeardown(@() delete(listener));
            press(control(app, 'Primary'));
            testCase.verifyEqual(decisions(received('r')), decisions(app.result()));

            previous = patworks.app.internal.AppWindow.pickHook(@(w) w.commit());
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.Validation.pick(fitted, d, Visible="off");
            testCase.verifyEqual(r.Statistics, app.result().Statistics);
            testCase.verifyEqual(r.Restore.State, app.result().Restore.State);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function holdThisModelThenCompareItWithAnother(testCase)
            % Post-v1.0 backlog: hold the model validated as the baseline
            % (an undoable change), reopen the window on another model of
            % the same data with its Restore, and compare the two on the
            % same cohort rows. The code reads the held model as an input
            % and reproduces result() (isequal), the reports included.
            [data, fitted, baseline] = study();
            first = testCase.launch(baseline, data, NumSimulations=0);
            testCase.verifyEmpty(first.Held);
            testCase.verifyEqual(string(control(first, 'ReleaseModel').Enable), "off");
            press(control(first, 'HoldModel'));
            testCase.verifyEqual(first.Held, baseline);
            testCase.verifySubstring(first.Timings.Action(end), "Held this model");
            testCase.verifyEqual(first.Computed.Comparisons, 0, 'Holding computes nothing.');
            testCase.verifyEqual(string(control(first, 'HoldModel').Enable), "off");
            testCase.verifyEqual(string(control(first, 'ReleaseModel').Enable), "on");
            testCase.verifySubstring(string(control(first, 'Inputs').Text), "Baseline: held PLS");
            first.undo();
            testCase.verifyEmpty(first.Held);
            first.redo();
            testCase.verifyEqual(first.Held, baseline);
            % Held in its own window: the code names it by the fitted model's name.
            first.showView("compare");
            code = first.generateCode();
            testCase.verifyEqual(runScript(code, data=data, fitted=baseline), decisions(first.result()));
            r1 = first.result();

            % Another model of the same data, opened with that Restore.
            second = testCase.launch(fitted, data, NumSimulations=0, Restore=r1.Restore);
            testCase.verifyEqual(second.Restored, "state");
            testCase.verifyEqual(second.Held, baseline, 'Restore keeps the held baseline.');
            second.showView("compare");
            rows = find(string(data.Samples.Role) == "test");
            y = data.Y(rows, 1);
            baselineAll = predict(baseline, data);
            fittedAll = predict(fitted, data);
            a = table("row " + rows, string(data.Samples.SampleID(rows)), y, baselineAll(rows), ...
                'VariableNames', {'SampleID', 'SpecimenID', 'Observed', 'Predicted'});
            b = a;
            b.Predicted = fittedAll(rows);
            expected = patworks.metrics.pairedModelComparison(a, b, ModelNames=["Baseline" "This model"]);
            c = second.result().Comparison;
            testCase.verifyEqual(c.Summary, expected.Summary);
            testCase.verifySubstring(string(control(second, 'ComparePlotTitle').String{1}), "held model");
            points = cohortPoints(second.Axes.Compare, "Test");
            testCase.verifyEqual(points.XData(:), abs(a.Predicted - y), AbsTol=1e-12);
            written = second.writeReport("comparison", fullfile(testCase.Folder, "first", "comparison"));
            testCase.verifyTrue(isfolder(written));
            code = second.generateCode();
            % "fitted" names this window's model: the held one is heldModel.
            testCase.verifySubstring(code, "baselinePredicted = predict(heldModel, data);");
            testCase.verifySubstring(code, "% heldModel: the model held as the baseline");
            out = runScript(rebase(code, fullfile(testCase.Folder, "second")), data=data, fitted=fitted, ...
                heldModel=baseline);
            r2 = second.result();
            testCase.verifyEqual(rmfield(out, 'Reports'), rmfield(decisions(r2), 'Reports'));
            testCase.verifyTrue(isfile(fullfile(testCase.Folder, "second", "comparison", "comparison.html")));
            % HeldName= names it in the code.
            named = testCase.launch(fitted, data, NumSimulations=0, Restore=r1.Restore, HeldName="pls1");
            named.showView("compare");
            testCase.verifySubstring(named.generateCode(), "predict(pls1, data)");

            % Restore of the second window keeps the held model and its comparison.
            third = testCase.launch(fitted, data, NumSimulations=0, Restore=r2.Restore);
            testCase.verifyEqual(third.Restored, "state+cache");
            testCase.verifyEqual(third.Held, baseline);
            testCase.verifyEqual(third.result().Comparison, c);
            testCase.verifyEqual(third.Computed.Comparisons, 0);

            % Release goes back to Baseline= (none here); undo holds it again.
            second.releaseModel();
            testCase.verifyEmpty(second.Held);
            testCase.verifyEmpty(second.result().Comparison);
            testCase.verifySubstring(string(control(second, 'ComparePlotPrompt').String), "hold this model");
            second.undo();
            testCase.verifyEqual(second.Held, baseline);
            testCase.verifyEqual(second.result().Comparison, c);
            % H holds the model of this window instead (a change of its own).
            key(second, 'h');
            testCase.verifyEqual(second.Held, fitted);
            second.undo();
            testCase.verifyEqual(second.Held, baseline);
        end

        function aHeldModelOnOtherDataIsRefusedOtherSplitsOnlyRefuseTheCVTest(testCase)
            % The held model must come from the same rows, references and
            % cohorts (HeldData) and be of the same kind (HeldModel). A
            % held CV on other splits opens the window: the cohort rows
            % are compared and only McNemar's test of the CVs is refused,
            % with its reason (review 2026-12-14).
            d = irisWithTest();
            cal = d.role("calibration");
            model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)});
            smaller = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=1)});
            fitted = fit(model, cal);
            baseline = fit(smaller, cal);
            labels = cal.classLabels();
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            other = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=4);
            cv = patworks.modelSelection.crossValidate(model, cal, labels, Splits=splits, NJobs=1);
            cvOther = patworks.modelSelection.crossValidate(model, cal, labels, Splits=other, NJobs=1);
            baselineCV = patworks.modelSelection.crossValidate(smaller, cal, labels, Splits=splits, NJobs=1);
            first = testCase.launch(baseline, d, CV=baselineCV);
            first.holdModel();
            restore = first.result().Restore;
            testCase.verifyError(@() patworks.app.Validation(fitted, cal, CV=cv, Restore=restore, ...
                Visible="off"), 'patworks:app:HeldData');
            [data, pls] = study();
            testCase.verifyError(@() patworks.app.Validation(pls, data, Restore=restore, Visible="off"), ...
                'patworks:app:HeldModel');

            % The same rows and splits: McNemar's test of the cohort rows and of the CVs.
            second = testCase.launch(fitted, d, CV=cv, Restore=restore);
            second.showView("compare");
            c = second.result().Comparison;
            test = d.role("test");
            a = table(string(test.SampleID), string(test.classLabels()), string(predict(baseline, test)), ...
                'VariableNames', {'SampleID', 'Observed', 'Predicted'});
            b = a;
            b.Predicted = string(predict(fitted, test));
            expected = patworks.metrics.pairedClassifierComparison(a, b);
            names = ["OnlyACorrect" "OnlyBCorrect" "PValueExact" "PValueMidP"];
            testCase.verifyEqual(c.Test, "McNemar");
            testCase.verifyEqual(c.Paired.Summary{1, names}, expected.Summary{1, names}, AbsTol=1e-12);
            expectedCV = patworks.metrics.pairedClassifierComparison(baselineCV, cv);
            testCase.verifyEqual(c.CVPaired.Summary{1, names}, expectedCV.Summary{1, names}, AbsTol=1e-12);
            testCase.verifyEqual(string(control(second, 'CompareBaselineTitle').String{1}), "Held model · Test");
            code = second.generateCode();
            testCase.verifySubstring(code, "pairedClassifierComparison(heldCV, cv, ModelNames=");
            testCase.verifyEqual(runScript(code, data=d, fitted=fitted, cv=cv, heldModel=baseline, ...
                heldCV=baselineCV), decisions(second.result()));

            % Other splits: the window opens, the cohort rows are tested,
            % the CV test is refused and says why; the code does the same.
            split = testCase.launch(fitted, d, CV=cvOther, Restore=restore);
            split.showView("compare");
            c = split.result().Comparison;
            testCase.verifyEqual(c.Test, "McNemar");
            testCase.verifyEqual(c.Paired.Summary{1, names}, expected.Summary{1, names}, AbsTol=1e-12);
            testCase.verifyEmpty(c.CVPaired);
            testCase.verifySubstring(c.CVMessage, "same splits");
            note = string(control(split, 'CompareNote').Text);
            testCase.verifySubstring(note, "McNemar's test of the cross-validations was not run: ");
            code = split.generateCode();
            testCase.verifySubstring(code, "comparison.CVMessage = ");
            testCase.verifyEqual(runScript(code, data=d, fitted=fitted, cv=cvOther, heldModel=baseline, ...
                heldCV=baselineCV), decisions(split.result()));
        end

        function aRegressionHoldIgnoresTheCVSplits(testCase)
            % A regression comparison uses no CV: a Restore holding a model
            % opens in a window whose CV= is on other splits, and compares.
            [data, fitted, baseline, cv] = study();
            cal = data.role("calibration");
            other = patworks.modelSelection.makeSplits(24, Method="venetian", NumFolds=3);
            cvOther = patworks.modelSelection.crossValidate(patworks.Pipeline({patworks.regression.PLS( ...
                NumComponents=2)}), cal, cal.Y(:, 1), Splits=other, Scoring="rmse", NJobs=1);
            first = testCase.launch(baseline, data, CV=cv, NumSimulations=0);
            first.holdModel();
            second = testCase.launch(fitted, data, CV=cvOther, NumSimulations=0, Restore=first.result().Restore);
            testCase.verifyEqual(second.Held, baseline);
            second.showView("compare");
            rows = find(string(data.Samples.Role) == "test");
            baselineAll = predict(baseline, data);
            fittedAll = predict(fitted, data);
            a = table("row " + rows, string(data.Samples.SampleID(rows)), data.Y(rows, 1), baselineAll(rows), ...
                'VariableNames', {'SampleID', 'SpecimenID', 'Observed', 'Predicted'});
            b = a;
            b.Predicted = fittedAll(rows);
            expected = patworks.metrics.pairedModelComparison(a, b, ModelNames=["Baseline" "This model"]);
            testCase.verifyEqual(second.result().Comparison.Summary, expected.Summary);
            code = second.generateCode();
            testCase.verifyFalse(contains(code, "heldCV"));
            testCase.verifyEqual(runScript(code, data=data, fitted=fitted, cv=cvOther, heldModel=baseline), ...
                decisions(second.result()));
        end

        function thisModelHeldWithAnotherCVIsReadAsHeldCV(testCase)
            % This window's model held with a CV that is not CV= (the same
            % splits, another run): the code reads that CV as heldCV and
            % reproduces result(); Hold stays on (it would hold CV=).
            d = irisWithTest();
            cal = d.role("calibration");
            model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)});
            fitted = fit(model, cal);
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            cv = patworks.modelSelection.crossValidate(model, cal, cal.classLabels(), Splits=splits, NJobs=1);
            rerun = cv;
            rerun.Note = "another run on the same splits";   % not isequal to cv
            first = testCase.launch(fitted, d, CV=cv);
            first.holdModel();
            second = testCase.launch(fitted, d, CV=rerun, Restore=first.result().Restore);
            testCase.verifyEqual(second.Held, fitted);
            testCase.verifyEqual(string(control(second, 'HoldModel').Enable), "on");
            second.showView("compare");
            c = second.result().Comparison;
            testCase.verifyNotEmpty(c.CVPaired);
            code = second.generateCode();
            testCase.verifySubstring(code, "pairedClassifierComparison(heldCV, cv, ModelNames=");
            testCase.verifySubstring(code, "baselinePredicted = predict(fitted, data);");
            testCase.verifyEqual(runScript(code, data=d, fitted=fitted, cv=rerun, heldCV=cv), ...
                decisions(second.result()));
            % In its own window the held CV is CV= itself.
            first.showView("compare");
            code = first.generateCode();
            testCase.verifyFalse(contains(code, "heldCV"));
            testCase.verifyEqual(runScript(code, data=d, fitted=fitted, cv=cv), decisions(first.result()));
        end

        function holdingThisModelAgainComparesItsOwnCV(testCase)
            % This model held with a CV on other splits, then held here
            % with CV=: the held model is the same, its CV is not. Compare
            % tests the CV held now, not the one compared before, and the
            % code reproduces it.
            d = irisWithTest();
            cal = d.role("calibration");
            model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)});
            fitted = fit(model, cal);
            cvs = cell(1, 2);
            for k = 1:2
                splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=3 + k);
                cvs{k} = patworks.modelSelection.crossValidate(model, cal, cal.classLabels(), ...
                    Splits=splits, NJobs=1);
            end
            first = testCase.launch(fitted, d, CV=cvs{1});
            first.holdModel();
            app = testCase.launch(fitted, d, CV=cvs{2}, Restore=first.result().Restore);
            app.showView("compare");
            refusal = "McNemar's test of the cross-validations was not run: ";
            testCase.verifySubstring(app.result().Comparison.CVMessage, "same splits");
            testCase.verifySubstring(string(control(app, 'CompareNote').Text), refusal);

            app.holdModel();
            c = app.result().Comparison;
            expected = patworks.metrics.pairedClassifierComparison(cvs{2}, cvs{2}, ...
                ModelNames=["Baseline" "This model"]);
            testCase.verifyEqual(c.CVMessage, "");
            testCase.assertNotEmpty(c.CVPaired);
            testCase.verifyEqual(c.CVPaired.Summary, expected.Summary);
            testCase.verifyFalse(contains(string(control(app, 'CompareNote').Text), refusal));
            testCase.verifyEqual(runScript(app.generateCode(), data=d, fitted=fitted, cv=cvs{2}), ...
                decisions(app.result()));

            % Undo: the CV held before, and its refusal.
            app.undo();
            testCase.verifySubstring(app.result().Comparison.CVMessage, "same splits");
            testCase.verifySubstring(string(control(app, 'CompareNote').Text), refusal);
        end

        function escStopsAnAssessmentAndKeepsNothing(testCase)
            % Post-v1.0 backlog: Esc, Ctrl+. and Stop interrupt a running
            % assessMethodPerformance between bootstrap draws; nothing of
            % it is kept and the window says it stopped. Run to the end,
            % the assessment is the plain call (no hook) and the code's.
            [data, fitted] = study();
            app = testCase.launch(fitted, data, StudyColumns=struct('Day', "Day"), NumSimulations=40);
            app.showView("methodPerformance");
            stop = control(app, 'StopRun');
            testCase.verifyEqual(string(stop.Visible), "on");
            testCase.verifyEqual(string(stop.Enable), "off");
            app.ProgressFcn = @(a, done, total) escapeAt(a, done, total, 10);
            app.assess();
            testCase.verifyFalse(app.IsAssessing);
            testCase.verifyEmpty(app.result().Assessment, 'Stopped: nothing kept.');
            testCase.verifyEqual(app.Computed.Assessments, 0);
            testCase.verifySubstring(app.Status, "Stopped");
            testCase.verifyEqual(string(stop.Enable), "off");
            testCase.verifyEqual(string(control(app, 'Assess').Enable), "on");
            testCase.verifyEqual(string(control(app, 'ReportMethodPerformance').Enable), "off");
            % The Stop button (on while it runs) and Ctrl+. do the same.
            states = containers.Map('KeyType', 'double', 'ValueType', 'any');
            app.ProgressFcn = @(a, done, total) stopAt(a, done, total, 5, states);
            app.assess();
            testCase.verifyEqual(states(5), "on", 'Stop is on during the run.');
            testCase.verifyEmpty(app.result().Assessment);
            testCase.verifySubstring(app.Status, "Stopped");
            app.ProgressFcn = @(a, done, total) commandPeriodAt(a, done, total, 3);
            app.assess();
            testCase.verifyEmpty(app.result().Assessment);
            testCase.verifySubstring(app.Status, "Stopped");
            % An edit is refused while it runs (and the run goes on).
            refused = containers.Map('KeyType', 'double', 'ValueType', 'any');
            app.ProgressFcn = @(a, done, total) holdAt(a, done, total, 4, refused);
            app.assess();
            testCase.verifySubstring(refused(4), "An assessment is running");
            testCase.verifyEmpty(app.Held);
            app.ProgressFcn = [];
            testCase.verifyEqual(app.Computed.Assessments, 1);
            testCase.verifySubstring(app.Status, "Assessed in");
            rows = find(string(data.Samples.Role) == "test");
            everyRow = predict(fitted, data);
            expectedStudy = table(data.Y(rows, 1), everyRow(rows), string(data.Samples.SampleID(rows)), ...
                data.Samples.Day(rows), 'VariableNames', {'Reference', 'Result', 'ReportID', 'Day'});
            expected = patworks.validation.assessMethodPerformance(expectedStudy, NumSimulations=40);
            assessed = app.result().Assessment;
            for name = ["Precision", "Components", "Levels", "Agreement"]
                testCase.verifyTrue(isequaln(assessed.(name), expected.(name)), name);
            end
            testCase.verifyEqual(runScript(app.generateCode(), data=data, fitted=fitted), decisions(app.result()));
            % Esc with no run in progress still clears the mark.
            app.highlightSample(3);
            key(app, 'escape');
            testCase.verifyEqual(app.Highlighted, 0);
        end

        function nestedClassifierIsJudgedAsTheFlatOne(testCase)
            % The generated code reads the classes through both Pipelines.
            d = irisWithTest();
            cal = d.role("calibration");
            center = patworks.preprocessing.MeanCenter();
            simca = patworks.classification.SIMCA(NumComponents=2, NJobs=1);
            flat = fit(patworks.Pipeline({center, simca}), cal);
            nested = fit(patworks.Pipeline({center, patworks.Pipeline({simca})}), cal);
            reference = testCase.launch(flat, d);
            app = testCase.launch(nested, d);
            r = app.result();
            testCase.verifyTrue(isequaln(decisions(r), decisions(reference.result())));
            testCase.verifyEqual(app.Views.ModelView.TitleString, reference.Views.ModelView.TitleString);
            code = app.generateCode();
            testCase.verifySubstring(code, "classes = fitted.Steps{end}.Steps{end}.Classes;");
            testCase.verifySubstring(reference.generateCode(), "classes = fitted.Steps{end}.Classes;");
            testCase.verifyTrue(isequaln(runScript(code, data=d, fitted=nested), decisions(r)));
        end
    end

    methods (Test)
        function interruptHookChangesNoNumber(testCase)
            % assessMethodPerformance(..., InterruptFcn=FCN): FCN is asked
            % before each condition and after every bootstrap draw; one
            % that never stops gives a result identical to the call
            % without it (and Options does not hold it). One that stops
            % raises patworks:validation:Interrupted.
            study = precisionStudyTable();
            args = {'IndependentUnit', "ReportID", 'NumSimulations', 30, 'VarianceRatio', 1, ...
                'PrecisionByLevel', true, 'BiasLimit', 1, 'PrecisionLimit', 1};
            plain = patworks.validation.assessMethodPerformance(study, args{:});
            calls = containers.Map('KeyType', 'char', 'ValueType', 'double');
            calls('n') = 0;
            calls('last') = 0;
            hooked = patworks.validation.assessMethodPerformance(study, args{:}, ...
                InterruptFcn=@(done, total) countCalls(calls, done, total));
            testCase.verifyTrue(isequaln(hooked, plain), 'The hook changes no number.');
            testCase.verifyFalse(isfield(hooked.Options, 'InterruptFcn'));
            testCase.verifyTrue(all(isfinite(plain.Precision.Upper(plain.Precision.Scope == "repeatability"))), ...
                'The study has simulated intervals.');
            % One condition (1 call) and 1 + 3 precision studies (all levels, then each level) of 30 draws.
            testCase.verifyEqual(calls('n'), 1 + 4 * 30);
            testCase.verifyEqual(calls('last'), 30);
            testCase.verifyError(@() patworks.validation.assessMethodPerformance(study, args{:}, ...
                InterruptFcn=@(done, ~) done >= 7), 'patworks:validation:Interrupted');
            testCase.verifyError(@() patworks.validation.assessMethodPerformance(study, args{:}, ...
                InterruptFcn=42), 'patworks:validation:InterruptFcn');
            testCase.verifyError(@() patworks.validation.assessMethodPerformance(study, args{:}, ...
                InterruptFcn=@(~, ~) "no"), 'patworks:validation:InterruptFcn');
            % Point estimates: asked once per condition only.
            calls('n') = 0;
            patworks.validation.assessMethodPerformance(study, NumSimulations=0, ...
                InterruptFcn=@(done, total) countCalls(calls, done, total));
            testCase.verifyEqual(calls('n'), 1);
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Validation(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end

        function change(testCase, app, tag, value)
            target = control(app, tag);
            testCase.assertNumElements(target, 1, "No control tagged " + tag);
            target.Value = value;
            target.ValueChangedFcn(target, []);
        end
    end
end

function [d, cal, test, fitted, cv] = beer()
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    test = d.role("test");
    model = patworks.Pipeline({patworks.regression.PLS(NumComponents=4)});
    fitted = fit(model, cal);
    splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    cv = patworks.modelSelection.crossValidate(model, cal, cal.Y(:, 1), Splits=splits, Scoring="rmse", NJobs=1);
end

function d2 = twoResponses()
    % Beer with two responses: a smooth function of the extract, and the extract.
    d = patworks.datasets.load("beer");
    y = d.Y(:, 1);
    other = sqrt(abs(y)) + 0.01 * (1:d.NumSamples).';
    d2 = patworks.SpectralData(d.X, Axis=d.Axis, AxisName=d.AxisName, AxisUnits=d.AxisUnits, ...
        Y=[other, y], Samples=d.Samples, Name=d.Name);
end

function splits = reportSplits(folder)
    % The error statistics of a written model report (train and test).
    summary = jsondecode(fileread(fullfile(folder, "report.json")));
    splits = summary.Splits;
end

function [data, fitted, baseline, cv] = studyWithValidation()
    % The study data with its last four test scans as validation rows.
    [original, fitted, baseline, cv] = study();
    roles = string(original.Samples.Role);
    roles(find(roles == "test", 4, 'last')) = "validation";
    data = patworks.SpectralData(original.X, Axis=original.Axis, Y=original.Y, ...
        SampleIDs=original.SampleID, Samples=table(roles, original.Samples.Day, ...
        'VariableNames', {'Role', 'Day'}));
end

function data = irisWithTest()
    % Iris with every fifth sample a test row (as the Classification gallery state).
    data = patworks.datasets.load("iris");
    samples = data.Samples;
    samples.Role = repmat("calibration", data.NumSamples, 1);
    samples.Role(5:5:end) = "test";
    data = patworks.SpectralData(data.X, Axis=data.Axis, Samples=samples, Name="iris");
end

function [X, labels] = oneAmongTheOthers(n)
    % Two clusters of N samples in two variables; sample 1 of A lies in the cluster of B.
    k = (1:n).';
    A = 0.5 * [sin(k), cos(1.7 * k)];
    A(1, :) = [6, 6];
    B = 6 + 0.5 * [sin(2.1 * k), cos(k)];
    X = [A; B];
    labels = [repmat("A", n, 1); repmat("B", n, 1)];
end

function values = confusionTexts(ax)
    % The text of every cell, by row (true class) and column: "count|share".
    texts = findall(ax, 'Tag', 'ConfusionText');
    position = round(vertcat(texts.Position));
    values = strings(max(position(:, 2)), max(position(:, 1)));
    for k = 1:numel(texts)
        lines = strip(splitlines(string(texts(k).String)));
        values(position(k, 2), position(k, 1)) = strjoin(lines, "|");
    end
end

function [X, axisValues, y] = spectra(count)
    % Smooth spectra whose band heights follow y; no random numbers.
    axisValues = linspace(1100, 2300, 61);
    sample = (1:count).';
    y = 1 + 0.2 * sample + 0.1 * sin(sample);
    X = y .* exp(-((axisValues - 1500) / 120) .^ 2) + ...
        (0.5 + 0.3 * cos(sample)) .* exp(-((axisValues - 1900) / 80) .^ 2) + ...
        0.02 * sample + 1e-3 * sin(3 * sample) .* (axisValues - 1100) / 1200;
end

function [data, fitted, baseline, cv] = study()
    % 24 calibration spectra; 16 test scans: 4 levels x 2 specimens x 2 scans, on two days.
    axisValues = linspace(1100, 2300, 61);
    yCal = linspace(1, 5, 24).';
    yTest = repelem([1.5; 2.5; 3.5; 4.5], 4);
    y = [yCal; yTest];
    k = (1:40).';
    X = y .* exp(-((axisValues - 1500) / 120) .^ 2) + 0.3 * exp(-((axisValues - 1900) / 80) .^ 2) + ...
        0.01 * sin(1.7 * k + axisValues / 100) + 0.005 * cos(0.9 * k);
    ids = ["C" + (1:24).'; "T" + repelem((1:8).', 2)];
    roles = [repmat("calibration", 24, 1); repmat("test", 16, 1)];
    day = [repmat("D0", 24, 1); repmat(["D1"; "D1"; "D2"; "D2"], 4, 1)];
    samples = table(roles, day, 'VariableNames', {'Role', 'Day'});
    data = patworks.SpectralData(X, Axis=axisValues, Y=y, SampleIDs=ids, Samples=samples);
    cal = data.role("calibration");
    fitted = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=2)}), cal);
    baseline = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=1)}), cal);
    splits = patworks.modelSelection.makeSplits(24, Method="venetian", NumFolds=4);
    cv = patworks.modelSelection.crossValidate(patworks.Pipeline({patworks.regression.PLS(NumComponents=2)}), ...
        cal, cal.Y(:, 1), Splits=splits, Scoring="rmse", NJobs=1);
end

function code = rebase(code, folder)
    % The script with outputRoot set to FOLDER.
    lines = splitlines(string(code));
    first = find(startsWith(lines, "outputRoot = "), 1);
    lines(first) = "outputRoot = """ + folder + """;";
    code = strjoin(lines, newline);
end

function out = runScript(code, inputs)
    % Run generated code on the named inputs; return what it makes in the shape of result().
    arguments
        code
        inputs.data = []
        inputs.spectra = []
        inputs.fitted = []
        inputs.model = []
        inputs.cv = []
        inputs.baseline = []
        inputs.baselineCV = []
        inputs.Xcal = []
        inputs.ycal = []
        inputs.Xtest = []
        inputs.ytest = []
        inputs.axisValues = []
        inputs.heldModel = []
        inputs.heldCV = []
    end
    data = inputs.data; %#ok<NASGU>
    spectra = inputs.spectra; %#ok<NASGU>
    fitted = inputs.fitted; %#ok<NASGU>
    model = inputs.model; %#ok<NASGU>
    cv = inputs.cv; %#ok<NASGU>
    baseline = inputs.baseline; %#ok<NASGU>
    baselineCV = inputs.baselineCV; %#ok<NASGU>
    Xcal = inputs.Xcal; %#ok<NASGU>
    ycal = inputs.ycal; %#ok<NASGU>
    Xtest = inputs.Xtest; %#ok<NASGU>
    ytest = inputs.ytest; %#ok<NASGU>
    axisValues = inputs.axisValues; %#ok<NASGU>
    heldModel = inputs.heldModel; %#ok<NASGU>
    heldCV = inputs.heldCV; %#ok<NASGU>
    testPredicted = [];
    comparison = [];
    assessment = [];
    statistics = [];
    predictions = [];
    reports = [];
    classReports = [];
    eval(code);
    out = struct('Statistics', statistics, 'ClassReports', [], 'Predictions', predictions, ...
        'TestPredicted', {testPredicted}, 'Comparison', [], 'Assessment', [], 'Reports', reports);
    out.ClassReports = classReports;
    out.Comparison = comparison;
    out.Assessment = assessment;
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

function points = cohortPoints(ax, cohort)
    points = findall(ax, 'Tag', 'PATworksPoints');
    points = points(arrayfun(@(p) isequal(string(p.UserData), string(cohort)), points));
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

function store(map, value)
    map('r') = value;
end

function stop = countCalls(map, done, total)
    % An InterruptFcn that counts its calls and never stops.
    map('n') = map('n') + 1;
    if done > 0
        map('last') = done;
        assert(total >= done);
    end
    stop = false;
end

function escapeAt(app, done, total, at)
    % Press Esc during an assessment, after simulation AT.
    if done == at && total > 0
        key(app, 'escape');
    end
end

function stopAt(app, done, total, at, states)
    % Press the Stop button after simulation AT; note its Enable.
    if done == at && total > 0
        stop = findall(app.Figure, 'Tag', 'StopRun');
        states(at) = string(stop.Enable);
        stop.ButtonPushedFcn(stop, []);
    end
end

function commandPeriodAt(app, done, total, at)
    % Ctrl+. (Esc on a keyboard without one).
    if done == at && total > 0
        key(app, 'period', {'control'});
    end
end

function holdAt(app, done, total, at, messages)
    % Press H (a change) during an assessment: refused, with the reason in the status bar.
    if done == at && total > 0
        key(app, 'h');
        messages(at) = string(app.Status);
    end
end

function study = precisionStudyTable()
    % Three levels, four preparations each on two days, two scans per
    % preparation: deterministic, with scan and preparation variation.
    reference = repelem([10; 20; 30], 8);
    preparation = "P" + repelem((1:12).', 2);
    day = repmat(repelem(["D1"; "D2"], 4), 3, 1);
    k = (1:24).';
    result = reference + 0.3 * sin(1.3 * k) + 0.4 * cos(2.1 * ceil(k / 2)) + 0.02 * reference;
    study = table(reference, result, "R" + k, preparation, day, ...
        'VariableNames', {'Reference', 'Result', 'ReportID', 'Preparation', 'Day'});
end
