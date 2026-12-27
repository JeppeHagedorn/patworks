classdef AppClassificationTest < matlab.unittest.TestCase
    %AppClassificationTest - The classification window cross-validates any catalogue classifier and hands back what a script gives
    %   The window is driven through its methods, its controls' callbacks
    %   and its key handler with a hidden window. Every number is compared
    %   with the public API called directly (crossValidate, fit,
    %   classificationReport, diagnostics), and result() with
    %   eval(generateCode()) (isequal).

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensTheBundledIrisData(testCase)
            app = patworks.app.Classification(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            d = patworks.datasets.load("iris");
            y = string(d.classLabels());

            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Classification");
            testCase.verifyEqual(app.ModelName, "PLSDA");
            testCase.verifyEqual(app.TuningName, "NumComponents");
            testCase.verifyEqual(app.Grid, 1:4);
            testCase.verifyEqual(app.Value, 2);
            testCase.verifyEqual(app.Classes, ["setosa"; "versicolor"; "virginica"]);
            testCase.verifyEqual(app.ClassPair, ["setosa" "versicolor"]);
            testCase.verifyEmpty(app.Curve);
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use classifier");
            testCase.verifyEqual(string(control(app, 'CurvePrompt').Visible), "on");

            r = app.result();
            expected = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2, Scale=false)});
            testCase.verifyEqual(r.Model, expected);
            testCase.verifyTrue(isequal(r.Fitted, fit(expected, d, y)));
            testCase.verifyEmpty(r.CV);
            testCase.verifyEmpty(r.Report);
            testCase.verifyEmpty(r.TestPredicted);
            testCase.verifyEmpty(r.TestReport);
            code = app.generateCode();
            testCase.verifySubstring(code, "y = string(cal.classLabels());");
            testCase.verifySubstring(code, ...
                "splits = patworks.modelSelection.makeSplits(numel(y), Method=""venetian"", NumFolds=5, Labels=y);");
            testCase.verifyEqual(app.Timings.Action(1), "opened");

            % Before a run the confusion and the report are of the fit, and say so.
            testCase.verifyEqual(app.Headers.Confusion.Title, "Confusion · calibration (fit)");
            report = patworks.metrics.classificationReport(y, predict(r.Fitted, d));
            table = control(app, 'ReportTable');
            testCase.verifyEqual(size(table.Data), [3 8]);
            testCase.verifyEqual(string(table.Data{2, 3}), string(sprintf('%.3f', report.PerClass.Sensitivity(2))));
            texts = control(app, 'ConfusionText');
            testCase.verifyNumElements(texts, 9, 'No "Not assigned" column: PLS-DA always assigns.');
            % PLS-DA: the scores of the first two components by true class.
            ax = app.Axes.ModelView;
            testCase.verifyEqual(string(ax.XLabel.String), "LV 1");
            view = app.Views.ModelView;
            scores = transform(r.Fitted, d);
            if isa(scores, 'patworks.SpectralData')
                scores = scores.X;
            end
            testCase.verifyEqual(view.X(y == "setosa"), scores(y == "setosa", 1), AbsTol=1e-12);
            % Coloured by true class: one legend key per class.
            testCase.verifyEqual(string(ax.Legend.String(1:3)), ["setosa", "versicolor", "virginica"]);
            % One component: its scores against the row.
            app.setValue(1);
            testCase.verifyEqual(string(ax.XLabel.String), "Sample (row of the data)");
            testCase.verifyEqual(string(ax.YLabel.String), "LV 1");
        end

        function theDefaultGridFollowsTheWidthAfterTheRecipe(testCase)
            % Iris has 4 variables; a selection recipe keeping 3 caps PLS-DA
            % at 3 components.
            d = patworks.datasets.load("iris");
            recipe = patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=[true true true false])});
            app = testCase.launch(d, Recipe=recipe);
            testCase.verifyEqual(app.Grid, 1:3);
            plain = testCase.launch(d);
            testCase.verifyEqual(plain.Grid, 1:4);
        end

        function mccTooltipNamesEveryUndefinedCase(testCase)
            % "–" is also a class that is never assigned (the usual case in
            % a weak model), not only all assignments in one class.
            app = patworks.app.Classification(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            tip = string(control(app, 'ReportTitle').Tooltip);
            testCase.verifySubstring(tip, "never assigned");
            testCase.verifySubstring(tip, "all assignments or all samples are in one class");
        end

        function closingKeepsTheResultAndRefusesChanges(testCase)
            d = irisSubset();
            app = testCase.launch(d);
            app.setGrid(1, 3);
            app.runCrossValidation();
            app.setValue(2);
            expected = app.result();
            code = app.generateCode();
            close(app);
            testCase.assertTrue(isvalid(app));
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(decisions(app.result()), decisions(expected));
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyError(@() app.setValue(3), 'patworks:app:Closed');
            testCase.verifyError(@() app.showReport("calibration"), 'patworks:app:Closed');
            testCase.verifyError(@() app.runCrossValidation(), 'patworks:app:Closed');
            testCase.verifyEqual(decisions(app.result()), decisions(expected));

            % Closed during a run: the run stops after the current value, quietly.
            running = testCase.launch(d);
            running.setGrid(1, 4);
            running.ProgressFcn = @(w, ~, ~) close(w);
            running.runCrossValidation();
            testCase.verifyTrue(running.IsClosed);
            testCase.verifyFalse(running.IsRunning);
        end

        function crossValidationMatchesThePublicApi(testCase)
            d = irisSubset();
            y = string(d.classLabels());
            app = testCase.launch(d);
            progress = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(progress);
            app.runCrossValidation();
            testCase.verifyEqual(counted(progress), 4);
            testCase.verifyFalse(app.IsRunning);
            testCase.verifyGreaterThan(app.RunSeconds, 0);
            testCase.verifyTrue(startsWith(app.Status, "Cross-validated 4 values of NumComponents"));

            splits = patworks.modelSelection.makeSplits(numel(y), Method="venetian", NumFolds=5, Labels=y);
            curve = app.Curve;
            testCase.verifyEqual(curve.Properties.VariableNames, {'NumComponents', 'BalancedAccuracyCV', ...
                'AccuracyCV', 'BalancedAccuracyFit', 'AccuracyFit', 'FoldBalancedAccuracy'});
            for k = [1 3]
                model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=k, Scale=false)});
                cv = patworks.modelSelection.crossValidate(model, d, y, Splits=splits, ...
                    Scoring="balancedAccuracy", NJobs=1);
                testCase.verifyEqual(curve.BalancedAccuracyCV(k), cv.Score);
                testCase.verifyEqual(curve.FoldBalancedAccuracy(k, :), cv.FoldScores.');
                testCase.verifyEqual(curve.AccuracyCV(k), patworks.metrics.accuracy(y, cv.OutOfFoldPredictions));
                predicted = predict(fit(model, d, y), d);
                testCase.verifyEqual(curve.BalancedAccuracyFit(k), patworks.metrics.balancedAccuracy(y, predicted));
            end

            % After the run the chosen value is a lookup, the report is of the CV.
            app.setValue(3);
            r = app.result();
            model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=3, Scale=false)});
            cv = patworks.modelSelection.crossValidate(model, d, y, Splits=splits, ...
                Scoring="balancedAccuracy", NJobs=1);
            testCase.verifyTrue(isequal(r.CV, cv));
            testCase.verifyEqual(r.Report, patworks.metrics.classificationReport(cv.PooledTruth, cv.PooledPredictions));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), cal=d));
            testCase.verifyEqual(app.Headers.Confusion.Title, "Confusion · calibration (CV)");
            testCase.verifyEqual(control(app, 'ErrorCV').YData(:), 1 - curve.BalancedAccuracyCV);
            testCase.verifyEqual(control(app, 'Chosen').Value, 3);
            [~, best] = max(curve.BalancedAccuracyCV);
            testCase.verifyEqual(app.Suggestions.Lowest, best);
            testCase.verifyEqual(control(app, 'Lowest').XData, best);
            range = control(app, 'FoldRange');
            testCase.verifyEqual(range.YData(1:2), 1 - [max(curve.FoldBalancedAccuracy(1, :)), ...
                min(curve.FoldBalancedAccuracy(1, :))]);

            % Accuracy instead: the curve and the suggestion follow, nothing else.
            undoTip = string(control(app, 'Undo').Tooltip);
            app.setErrorMetric("accuracy");
            testCase.verifyEqual(control(app, 'ErrorCV').YData(:), 1 - curve.AccuracyCV);
            testCase.verifyTrue(isnan(range.YData(1)));
            [~, best] = max(curve.AccuracyCV);
            testCase.verifyEqual(app.Suggestions.Lowest, best);
            testCase.verifyEqual(string(app.Axes.Curve.YLabel.String), "1 − accuracy");
            testCase.verifyEqual(string(control(app, 'Undo').Tooltip), undoTip, 'The metric is a view option.');

            % Nothing is chosen until the user says so; Use is a change.
            testCase.verifyEqual(app.Value, 3);
            app.useSuggestion("lowest");
            testCase.verifyEqual(app.Value, best);

            % A second run has nothing left to do.
            app.runCrossValidation();
            testCase.verifyEqual(counted(progress), 4);
            testCase.verifyTrue(startsWith(app.Status, "Already cross-validated"));
        end

        function twoParametersAreTunedOverEveryPair(testCase)
            % SVM-DA (rbf): C × KernelScale. Every cell is crossValidate of
            % the Pipeline, refitted in every fold; the heatmap shows the
            % CV error, a click on a cell chooses the pair, and result()
            % is identical to the generated code.
            d = irisSubset();
            y = string(d.classLabels());
            app = testCase.launch(d, Estimator="SVMDA");
            testCase.verifyFalse(app.Tuning2D);
            testCase.verifyFalse(contains(app.generateCode(), "KernelScale"));
            app.setTuning2D(true);
            % Iris: 4 variables, sqrt(4) = 2: logspace(-0.5, 1.5, 9).
            testCase.verifyEqual(app.Grid2, logspace(-0.5, 1.5, 9));
            app.setGrid(-1, 1, 2);
            app.setGrid2(0, 1, 2);
            progress = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(progress);
            app.runCrossValidation();
            testCase.verifyEqual(counted(progress), 4);
            testCase.verifyTrue(startsWith(app.Status, "Cross-validated 4 pairs of BoxConstraint and KernelScale"));
            % The sidebar has room for the two values, the tooltip names them.
            lowest = control(app, 'SuggestionText');
            testCase.verifySubstring(string(lowest.Text), " × ");
            testCase.verifyFalse(contains(string(lowest.Text), "KernelScale"));
            testCase.verifySubstring(string(lowest.Tooltip), "KernelScale = ");

            splits = patworks.modelSelection.makeSplits(numel(y), Method="venetian", NumFolds=5, Labels=y);
            curve = app.Curve;
            testCase.verifyEqual(curve.Properties.VariableNames, {'BoxConstraint', 'KernelScale', ...
                'BalancedAccuracyCV', 'AccuracyCV', 'BalancedAccuracyFit', 'AccuracyFit', 'FoldBalancedAccuracy'});
            boxes = logspace(-1, 1, 2);
            scales = logspace(0, 1, 2);
            testCase.verifyEqual(curve.BoxConstraint, boxes([1 2 1 2]).');
            testCase.verifyEqual(curve.KernelScale, scales([1 1 2 2]).');
            for k = [2 3]
                model = patworks.Pipeline({patworks.classification.SVMDA(BoxConstraint=curve.BoxConstraint(k), ...
                    KernelScale=curve.KernelScale(k), Kernel="rbf", Scale=true, NJobs=1)});
                cv = patworks.modelSelection.crossValidate(model, d, y, Splits=splits, ...
                    Scoring="balancedAccuracy", NJobs=1);
                testCase.verifyEqual(curve.BalancedAccuracyCV(k), cv.Score);
                testCase.verifyEqual(curve.FoldBalancedAccuracy(k, :), cv.FoldScores.');
                testCase.verifyEqual(curve.AccuracyCV(k), patworks.metrics.accuracy(y, cv.OutOfFoldPredictions));
            end

            % The heatmap of the CV error; the metric switch redraws it.
            cells = control(app, 'TuningCells');
            testCase.verifyEqual(cells.CData, reshape(1 - curve.BalancedAccuracyCV, 2, 2).');
            testCase.verifyEqual(string(app.Axes.Curve.Legend.String), ["Chosen" "Lowest CV error"]);
            testCase.verifyEqual(string(control(app, 'TuningColorbar').Label.String), "1 − balanced accuracy (CV)");
            app.setErrorMetric("accuracy");
            testCase.verifyEqual(control(app, 'TuningCells').CData, reshape(1 - curve.AccuracyCV, 2, 2).');
            [~, best] = max(curve.AccuracyCV);
            testCase.verifyEqual([app.Suggestions.Lowest, app.Suggestions.Lowest2], ...
                [curve.BoxConstraint(best), curve.KernelScale(best)]);
            app.setErrorMetric("balanced");

            % A click on a cell chooses the pair; the confusion and the
            % model plot follow it.
            app.Heatmap.simulateClick([2 2]);
            testCase.verifyEqual([app.Value, app.Value2], [boxes(2), scales(2)]);
            testCase.verifySubstring(app.Headers.Curve.Info, "at 10 × 10");
            testCase.verifySubstring(app.Headers.Curve.Info, " · lowest on the edge: ");
            % A double-click (a click, then "open") only resets the view.
            tip = string(control(app, 'Undo').Tooltip);
            app.Heatmap.simulateClick([1 1]);
            testCase.verifyEqual([app.Value, app.Value2], [boxes(1), scales(1)]);
            app.Heatmap.simulateClick([1 1], Kind="open");
            testCase.verifyEqual([app.Value, app.Value2], [boxes(2), scales(2)]);
            testCase.verifyEqual(string(control(app, 'Undo').Tooltip), tip);
            testCase.verifyFalse(app.CanRedo);
            key(app, 'downarrow');
            testCase.verifyEqual([app.Value, app.Value2], [boxes(2), scales(1)]);
            r = app.result();
            model = patworks.Pipeline({patworks.classification.SVMDA(BoxConstraint=boxes(2), KernelScale=scales(1), ...
                Kernel="rbf", Scale=true, NJobs=1)});
            testCase.verifyEqual(r.Model, model);
            cv = patworks.modelSelection.crossValidate(model, d, y, Splits=splits, ...
                Scoring="balancedAccuracy", NJobs=1);
            testCase.verifyTrue(isequal(r.CV, cv));
            testCase.verifyEqual(r.Report, patworks.metrics.classificationReport(cv.PooledTruth, cv.PooledPredictions));
            code = app.generateCode();
            testCase.verifySubstring(code, "[first, second] = ndgrid(grid, grid2);");
            testCase.verifyEqual(decisions(r), runScript(code, cal=d));

            % Undo and redo step through the pairs and the switch.
            app.undo();
            testCase.verifyEqual([app.Value, app.Value2], [boxes(2), scales(2)]);
            app.redo();
            testCase.verifyEqual([app.Value, app.Value2], [boxes(2), scales(1)]);
            app.useSuggestion("lowest");
            [~, best] = max(curve.BalancedAccuracyCV);
            testCase.verifyEqual([app.Value, app.Value2], [curve.BoxConstraint(best), curve.KernelScale(best)]);
            app.setSetting("Kernel", "linear");
            testCase.verifyFalse(app.Tuning2D);
            testCase.verifyEmpty(control(app, 'TuningCells'));
            app.undo();
            testCase.verifyTrue(app.Tuning2D);
            app.redo();
            testCase.verifyFalse(app.Tuning2D);
            testCase.verifyError(@() app.setTuning2D(true), 'patworks:app:NoTuning2D');
            app.setModel("PLSDA");
            testCase.verifyError(@() app.setTuning2D(true), 'patworks:app:NoTuning2D');
            testCase.verifyError(@() app.setValue(1, 1), 'patworks:app:NoTuning2D');
        end

        function replicatesAndClassesShapeTheDefaultSplits(testCase)
            % The shared default: venetian blinds within each class, the two
            % scans of a specimen (one SampleID) in the same split.
            d = irisSubset();
            y = string(d.classLabels());
            ids = strings(numel(y), 1);
            for c = unique(y).'
                rows = find(y == c);
                ids(rows) = c + "-" + ceil((1:numel(rows)).' / 2);
            end
            d = patworks.SpectralData(d.X, Axis=d.Axis, Samples=d.Samples, SampleIDs=ids, Name=d.Name);
            app = testCase.launch(d);
            code = app.generateCode();
            testCase.verifySubstring(code, "splits = patworks.modelSelection.makeSplits(numel(y), " + ...
                "Method=""venetian"", NumFolds=5, Groups=cal.SampleID, Labels=y);");
            app.setGrid(1, 2);
            app.runCrossValidation();
            r = app.result();
            splits = patworks.modelSelection.makeSplits(numel(y), Method="venetian", NumFolds=5, ...
                Groups=ids, Labels=y);
            for k = 1:numel(splits)
                testCase.verifyEmpty(intersect(ids(splits(k).TrainIndices), ids(splits(k).TestIndices)));
            end
            testCase.verifyTrue(isequal(r.CV, patworks.modelSelection.crossValidate(r.Model, d, y, ...
                Splits=splits, Scoring="balancedAccuracy", NJobs=1)));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), cal=d));
        end

        function simcaReportsEveryClassModel(testCase)
            % Roles: the test rows are predicted by the calibration model.
            d = irisSubset();
            roles = repmat("calibration", d.NumSamples, 1);
            roles(5:5:end) = "test";
            d = withRoles(d, roles);
            cal = d.role("calibration");
            test = d.role("test");
            y = string(cal.classLabels());
            testY = string(test.classLabels());
            app = testCase.launch(d, Estimator="SIMCA");
            testCase.verifyEqual(app.Grid, 1:3);
            testCase.verifyEqual(app.Views.ModelView.TitleString, "Coomans plot · setosa vs versicolor");
            testCase.verifyEqual(string(cohortPoints(app.Axes.ModelView, "Test").Marker), "square");
            app.runCrossValidation();
            r = app.result();

            % The report of the folds' memberships, from the public API.
            splits = patworks.modelSelection.makeSplits(numel(y), Method="venetian", NumFolds=5, Labels=y);
            model = patworks.Pipeline({patworks.classification.SIMCA(NumComponents=2, Rule="both", ...
                Confidence=0.95, Scale=false, NJobs=1)});
            testCase.verifyEqual(r.Model, model);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=splits, ...
                Scoring="balancedAccuracy", NJobs=1, ReturnModels=true);
            testCase.verifyTrue(isequal(r.CV, cv));
            classes = r.Fitted.Steps{end}.Classes;
            membership = false(numel(y), numel(classes));
            for f = 1:numel(splits)
                rows = cv.TestIndices{f};
                details = diagnostics(cv.FittedModels{f}, cal.rows(rows));
                membership(rows, :) = details.Membership;
            end
            testCase.verifyEqual(r.Report, patworks.metrics.classificationReport(y, membership, Classes=classes));
            testCase.verifyEqual(r.Report.Mode, "membership");
            details = diagnostics(r.Fitted, test);
            testCase.verifyEqual(r.TestReport, patworks.metrics.classificationReport(testY, ...
                details.Membership, Classes=classes));
            testCase.verifyEqual(r.TestPredicted, predict(r.Fitted, test));
            code = app.generateCode();
            testCase.verifySubstring(code, "ReturnModels=true");
            testCase.verifySubstring(code, "testY = string(test.classLabels());");
            testCase.verifyEqual(decisions(r), runScript(code, data=d));
            table = control(app, 'ReportTable');
            testCase.verifyEqual(table.ColumnName{end}, 'Several');
            testCase.verifyEqual(numel(table.ColumnWidth), numel(table.ColumnName));
            % Every numeric column right-aligned; the table as tall as its three rows.
            styles = table.StyleConfigurations;
            testCase.verifyEqual(height(styles), 1);
            testCase.verifyEqual(string(styles.Style(1).HorizontalAlignment), "right");
            testCase.verifyEqual(table.Parent.RowHeight{2}, 26 + 22 * 3);
            testCase.verifyTrue(logical(control(app, 'Summary').WordWrap));
            testCase.verifySubstring(string(control(app, 'ReportTitle').Text), "Per class model");
            % Membership sensitivity is not the curve's (strict) balanced accuracy.
            testCase.verifySubstring(string(control(app, 'ReportTitle').Text), "mean class-model sensitivity");
            testCase.verifyFalse(contains(string(control(app, 'ReportTitle').Text), "balanced"));

            % A sample is shown with every class that accepts it, or none.
            noClass = find(~any(membership, 2), 1);
            several = find(sum(membership, 2) > 1, 1);
            if ~isempty(noClass)
                app.highlightSample(rowOfCalibration(d, noClass));
                testCase.verifySubstring(app.Status, "no class (CV)");
            end
            if ~isempty(several)
                app.highlightSample(rowOfCalibration(d, several));
                testCase.verifySubstring(app.Status, "accepted by");
            end
            one = find(sum(membership, 2) == 1, 1);
            app.highlightSample(rowOfCalibration(d, one));
            testCase.verifySubstring(app.Status, "· accepted by " + classes(membership(one, :)) + " (CV)");

            % The test rows' confusion and report; the Coomans plot of another pair.
            app.showReport("test");
            testCase.verifyEqual(app.Headers.Confusion.Title, "Confusion · test rows");
            app.setClassPair("versicolor", "virginica");
            h = patworks.plot.classScores(r.Fitted, d, Classes=["versicolor" "virginica"], Visible="off");
            testCase.addTeardown(@() close(h.Figure));
            % Every row is drawn inside the axes: the setosa rows that neither
            % class model accepts too, and the class limits at 1.
            ax = app.Axes.ModelView;
            xy = h.Info.Plotted;
            limits = sprintf('XLim [%g %g], YLim [%g %g], distances up to [%g %g]', ax.XLim, ax.YLim, ...
                max(h.Data.DistanceA), max(h.Data.DistanceB));
            testCase.verifyTrue(all(isfinite(xy), 'all'), limits);
            testCase.verifyTrue(all(xy(:, 1) >= ax.XLim(1) & xy(:, 1) <= ax.XLim(2)), limits);
            testCase.verifyTrue(all(xy(:, 2) >= ax.YLim(1) & xy(:, 2) <= ax.YLim(2)), limits);
            testCase.verifyTrue(ax.XLim(1) < 1 && ax.XLim(2) > 1 && ax.YLim(1) < 1 && ax.YLim(2) > 1, limits);
            testCase.verifySubstring(app.Views.ModelView.InfoString, "neither");
            testCase.verifyFalse(app.Views.ModelView.Header.Shortened, ...
                'The counts and the next header fit two lines of half a window.');
            testCase.verifyFalse(app.Headers.Confusion.Shortened);
            % The class limits at 1, coral, in the scatter view.
            testCase.verifyEqual(findall(ax, 'Tag', 'PATworksLimitX').Value, 1);
            testCase.verifyEqual(findall(ax, 'Tag', 'PATworksLimitY').Value, 1);
            testCase.verifyEqual(string(ax.XScale), h.Info.Scale);
            row = 7;
            index = app.Views.ModelView.clickAt(h.Data.DistanceA(row), h.Data.DistanceB(row));
            testCase.verifyEqual(app.Highlighted, index);
            testCase.verifyEqual([h.Data.DistanceA(index) h.Data.DistanceB(index)], ...
                [h.Data.DistanceA(row) h.Data.DistanceB(row)], 'The point clicked (or one on top of it).');
            testCase.verifyEqual(ring(ax).XData(1), h.Data.DistanceA(row));
            app.showReport("calibration");
        end

        function coomansPlotShowsEveryRowOfTheGalleryState(testCase)
            % The app gallery state: all of iris, every fifth row a test row,
            % SIMCA, versicolor vs virginica. The 50 setosa rows that neither
            % model accepts are drawn inside the axes too.
            d = patworks.datasets.load("iris");
            d = withRoles(d, repmat("calibration", d.NumSamples, 1));
            samples = d.Samples;
            samples.Role(5:5:end) = "test";
            d = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples, Name="iris");
            app = testCase.launch(d, Estimator="SIMCA");
            app.runCrossValidation();
            app.setClassPair("versicolor", "virginica");
            app.showReport("test");
            app.highlightSample(135);
            drawnow;
            ax = app.Axes.ModelView;
            h = patworks.plot.classScores(app.result().Fitted, d, Classes=["versicolor" "virginica"], ...
                Visible="off");
            testCase.addTeardown(@() close(h.Figure));
            xy = h.Info.Plotted;
            setosa = h.Data.Class == "setosa";
            points = findall(ax, 'Type', 'line', '-or', 'Type', 'scatter');
            shown = zeros(0, 2);
            for k = 1:numel(points)
                shown = [shown; reshape(points(k).XData, [], 1), reshape(points(k).YData, [], 1)]; %#ok<AGROW>
            end
            shown = shown(all(isfinite(shown), 2), :);
            info = sprintf(['XLim [%g %g] (%s, %s), YLim [%g %g] (%s); setosa A %g..%g, B %g..%g; ' ...
                'all A %g..%g; %d drawn points; off scale %d; Info.AxisLimits [%g %g]'], ax.XLim, ...
                ax.XLimMode, ax.XScale, ax.YLim, ax.YLimMode, min(h.Data.DistanceA(setosa)), ...
                max(h.Data.DistanceA(setosa)), min(h.Data.DistanceB(setosa)), max(h.Data.DistanceB(setosa)), ...
                min(h.Data.DistanceA), max(h.Data.DistanceA), size(shown, 1), h.Info.NumOffScale, ...
                h.Info.AxisLimits);
            testCase.verifyTrue(all(xy(:, 1) >= ax.XLim(1) & xy(:, 1) <= ax.XLim(2)), info);
            testCase.verifyTrue(all(xy(:, 2) >= ax.YLim(1) & xy(:, 2) <= ax.YLim(2)), info);
            testCase.verifyGreaterThanOrEqual(size(shown, 1), d.NumSamples, info);
            testCase.verifyEqual(ax.XLim, h.Info.AxisLimits, info, RelTol=1e-12);
            % The setosa rows lie in the upper right corner: the legend is
            % outside the axes (a row under both plots: seven entries are
            % wider than one tile), so it hides none of them.
            testCase.verifyEqual(string(ax.Legend.Layout.Tile), "south");
            testCase.verifyEqual(string(h.Axes.Legend.Location), "northeastoutside");
        end

        function everyCatalogueClassifierRoundTrips(testCase)
            % Every descriptor builds, cross-validates, draws its plot, and
            % result() is identical to eval(generateCode()).
            d = irisSubset();
            catalogue = patworks.app.Classification.catalogue();
            testCase.verifyTrue(all(ismember(["PLSDA" "SIMCA" "SVMDA" "KNN"], catalogue.Name)));
            app = testCase.launch(d);
            for name = catalogue.Name.'
                app.setModel(name);
                if patworks.app.internal.EstimatorCatalogue.lookup(name, "classification").Tuning.Scale == "log"
                    app.setGrid(-1, 1, 3);
                else
                    app.setGrid(1, 2);
                end
                app.runCrossValidation();
                testCase.verifyNotEmpty(app.Curve, name);
                r = app.result();
                testCase.verifyInstanceOf(r.Model.Steps{end}, catalogue.Class(catalogue.Name == name));
                testCase.verifyEqual(decisions(r), runScript(app.generateCode(), cal=d), name);
                testCase.verifyNotEmpty(app.Axes.ModelView.Children, name);
                app.setClassPair("virginica", "setosa");
            end
            testCase.verifyEqual(string(app.Axes.ModelView.XLabel.String), "Vote share · virginica");
        end

        function matrixInputsWithAnAxisTestRowsAndARecipe(testCase)
            d = patworks.datasets.load("iris");
            X = d.X;
            labels = string(d.classLabels());
            calRows = setdiff(1:150, 3:10:150);
            testRows = 3:10:150;
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            app = patworks.app.Classification(X(calRows, :), labels(calRows), Axis=[400 500 600 700], ...
                Test=X(testRows, :), TestLabels=categorical(labels(testRows)), Recipe=recipe, ...
                Estimator="KNN", Visible="off");
            testCase.addTeardown(@() closeApp(app));
            app.setGrid(1, 3);
            app.runCrossValidation();
            code = app.generateCode();
            testCase.verifySubstring(code, "y = string(labels(:));");
            testCase.verifySubstring(code, "testY = string(testLabels(:));");
            testCase.verifySubstring(code, "Metadata=context");
            testCase.verifySubstring(code, "recipe.Steps");
            r = app.result();
            testCase.verifyEqual(decisions(r), runScript(code, Xcal=X(calRows, :), labels=labels(calRows), ...
                axisValues=[400 500 600 700], Xtest=X(testRows, :), testLabels=categorical(labels(testRows)), ...
                recipe=recipe));
            testCase.verifyEqual(r.Model.Steps(1), recipe.Steps);
            testCase.verifyEqual(numel(r.TestPredicted), numel(testRows));
            testCase.verifyEqual(r.TestReport.NumSamples, numel(testRows));
            % Test rows: squares in the model plot, in their class colour.
            points = cohortPoints(app.Axes.ModelView, "Test");
            testCase.verifyEqual(string(points.Marker), "square");

            % Given splits, a holdout: no row is predicted once, so SIMCA has
            % no membership of the folds and reports the strict labels.
            splits = patworks.modelSelection.makeSplits(numel(calRows), Method="holdout", TestFraction=0.3, ...
                Labels=labels(calRows));
            simca = patworks.app.Classification(X(calRows, :), labels(calRows), Splits=splits, ...
                Estimator="SIMCA", VariableName="spectra", Visible="off");
            testCase.addTeardown(@() closeApp(simca));
            simca.runCrossValidation();
            r = simca.result();
            testCase.verifyEqual(r.Report.Mode, "labels");
            code = simca.generateCode();
            testCase.verifyFalse(contains(code, "makeSplits"));
            testCase.verifyFalse(contains(code, "ReturnModels"));
            testCase.verifyEqual(decisions(r), runScript(code, spectra=X(calRows, :), labels=labels(calRows), splits=splits));
            testCase.verifyEqual(simca.Headers.Confusion.Title, "Confusion · calibration (CV)");
            simca.highlightSample(1);
            testCase.verifySubstring(simca.Status, "(fit)");

            % Test rows without classes: predicted, no test report.
            unknown = patworks.app.Classification(X(calRows, :), labels(calRows), Test=X(testRows, :), ...
                Visible="off");
            testCase.addTeardown(@() closeApp(unknown));
            r = unknown.result();
            testCase.verifyEmpty(r.TestReport);
            testCase.verifyNotEmpty(r.TestPredicted);
            testCase.verifyError(@() unknown.showReport("test"), 'patworks:app:NoTestClasses');
            testCase.verifyEqual(string(control(unknown, 'ReportCohort').Enable), "off");
            unknown.highlightSample(numel(calRows) + 1);
            testCase.verifySubstring(unknown.Status, "true unknown");
            testCase.verifyEqual(decisions(r), runScript(unknown.generateCode(), Xcal=X(calRows, :), labels=labels(calRows), ...
                Xtest=X(testRows, :)));
        end

        function undoAndRedoStepThroughDecisions(testCase)
            app = testCase.launch(irisSubset());
            testCase.verifyFalse(app.IsDirty);
            app.setValue(3);
            app.setSetting("Scale", true);
            app.setGrid(2, 4);
            app.setModel("SIMCA");
            app.setSetting("Confidence", 0.99);
            app.setSetting("Rule", "combined");
            testCase.verifyEqual(app.Settings.Confidence, 0.99);
            testCase.verifyEqual(app.Timings.Action(end), "SIMCA Rule → combined");
            app.undo();
            app.undo();
            % iPad check 2026-12-12: Cmd+Z (an iPad keyboard) undoes too.
            key(app, 'z', {'command'});
            testCase.verifyEqual(app.ModelName, "PLSDA");
            testCase.verifyEqual(app.Grid, 2:4);
            testCase.verifyEqual(app.Value, 3);
            testCase.verifyTrue(app.Settings.Scale);
            app.undo();
            app.undo();
            app.undo();
            testCase.verifyEqual(app.Value, 2);
            testCase.verifyFalse(app.IsDirty);
            app.redo();
            testCase.verifyEqual(app.Value, 3);
            app.setModel("PLSDA");   % unchanged: no change
            app.stepValue(100);
            testCase.verifyEqual(app.Value, 4);
            app.stepValue(1);
            app.setGrid(1, 2);
            testCase.verifyEqual(app.Value, 2);
        end

        function escapeStopsARun(testCase)
            % Esc during a run cancels it after the value being computed,
            % as the Cancel button does; the values done are kept.
            app = testCase.launch(irisSubset());
            app.ProgressFcn = @(w, k, ~) pressEscapeAt(w, k, 2);
            app.runCrossValidation();
            testCase.verifyFalse(app.IsRunning);
            testCase.verifyTrue(startsWith(app.Status, "Cancelled: 2 of 4 values"), app.Status);
            testCase.verifyEmpty(app.Curve);
        end

        function cancellingKeepsWhatWasComputed(testCase)
            app = testCase.launch(irisSubset());
            refused = newCounter();
            app.ProgressFcn = @(w, k, ~) cancelAfterTwo(w, k, refused);
            app.runCrossValidation();
            testCase.verifyTrue(startsWith(app.Status, "Cancelled: 2 of 4 values"), app.Status);
            testCase.verifyEmpty(app.Curve);
            testCase.verifyEqual(counted(refused), 1, 'Changes are refused while a run is in progress.');
            testCase.verifyEqual(string(control(app, 'Run').Text), "Run cross-validation");
            counter = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(counter);
            app.runCrossValidation();
            testCase.verifyEqual(counted(counter), 2);
            testCase.verifyNotEmpty(app.Curve);
            app.cancelRun();   % nothing running: nothing happens
        end

        function clicksNameSamplesAndCells(testCase)
            d = irisSubset();
            app = testCase.launch(d);
            app.runCrossValidation();
            ids = string(d.Samples.SampleID);
            view = app.Views.ModelView;
            ax = app.Axes.ModelView;
            virginica = find(string(d.classLabels()) == "virginica");
            target = virginica(2);
            index = view.clickAt(view.X(target), view.Y(target));
            testCase.verifyNotEmpty(index);
            testCase.verifyEqual(app.Highlighted, index);
            testCase.verifyTrue(startsWith(app.Status, ids(index) + " · row " + index + ...
                " · true virginica · predicted "), app.Status);
            testCase.verifySubstring(app.Status, "(CV)");
            testCase.verifyEqual(ring(ax).XData(1), view.X(index));
            testCase.verifyFalse(app.CanUndo, 'Marking a sample is not a change.');
            key(app, 'escape');
            testCase.verifyEqual(app.Highlighted, 0);
            testCase.verifyTrue(all(isnan(ring(ax).XData)));
            % A click acts on release without moving: a drag pans, and a
            % click on empty space clears the mark.
            view.simulateGesture("normal", [view.X(target) view.Y(target)], Moved=true);
            testCase.verifyEqual(app.Highlighted, 0, 'A drag pans; it does not select.');
            view.simulateGesture("normal", [view.X(target) view.Y(target)]);
            testCase.verifyEqual(app.Highlighted, index);
            testCase.verifyEmpty(view.clickAt(ax.XLim(2), ax.YLim(2)));
            testCase.verifyEqual(app.Highlighted, 0);
            testCase.verifyError(@() app.highlightSample(51), 'patworks:app:SampleIndex');

            % A confusion cell lists its samples.
            report = app.result().Report;
            listed = app.clickCell(3, 3);
            testCase.verifyNumElements(listed, report.Counts(3, 3));
            testCase.verifyTrue(startsWith(app.Status, "True virginica · assigned virginica: " + ...
                report.Counts(3, 3) + " samples"), app.Status);
            testCase.verifyEmpty(app.clickCell(1, 4));
            testCase.verifyTrue(startsWith(app.Status, "True setosa · not assigned: 0 samples"), app.Status);
            testCase.verifyEmpty(app.clickCell(9, 9));
            % Presses on the plots go through the same paths.
            app.Axes.Confusion.ButtonDownFcn(app.Axes.Confusion, []);
            control(app, 'ConfusionCells').ButtonDownFcn([], []);
            ax.ButtonDownFcn(ax, []);
            app.resetView();
        end

        function aNarrowLogGridHasReadableTicks(testCase)
            % A grid within one decade had one labelled tick; a component
            % grid after it has its own numbers.
            app = testCase.launch(irisSubset());
            app.setModel("SVMDA");
            app.setGrid(0.3, 1.2, 4);
            ax = app.Axes.Curve;
            testCase.verifyEqual(ax.XTick, [2 5 10 20], RelTol=1e-12);
            testCase.verifyEqual(reshape(string(ax.XTickLabel), 1, []), ["2" "5" "10" "20"]);
            app.setModel("PLSDA");
            app.setGrid(1, 3);
            testCase.verifyEqual(ax.XTick, 1:3);
            testCase.verifyEqual(string(ax.XTickLabelMode), "auto");
        end

        function controlsAndKeysCallTheMethods(testCase)
            d = irisSubset();
            roles = repmat("calibration", d.NumSamples, 1);
            roles(1:7:end) = "test";
            d = withRoles(d, roles);
            app = testCase.launch(d);
            testCase.change(app, 'Value', 3);
            testCase.verifyEqual(app.Value, 3);
            press(control(app, 'NextValue'));
            testCase.verifyEqual(app.Value, 4);
            press(control(app, 'PreviousValue'));
            key(app, 'rightarrow');
            key(app, 'leftarrow');
            key(app, 'uparrow');
            testCase.verifyEqual(app.Value, 4);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Value, 3);

            testCase.change(app, 'GridTo', 3);
            testCase.verifyEqual(app.Grid, 1:3);
            testCase.change(app, 'GridFrom', 5);
            testCase.verifyTrue(startsWith(app.Status, "Not applied: The grid of NumComponents"));
            testCase.verifyEqual(control(app, 'GridFrom').Value, 1);
            testCase.change(app, 'option:Scale', true);
            testCase.verifyTrue(app.Settings.Scale);

            testCase.change(app, 'Model', 'SVMDA');
            testCase.verifyEqual(app.ModelName, "SVMDA");
            testCase.verifyEqual(string(control(app, 'GridCount').Visible), "on");
            testCase.verifyEqual(app.Grid, logspace(-2, 3, 11), RelTol=1e-12);
            testCase.change(app, 'GridCount', 3);
            testCase.verifyEqual(app.Grid, logspace(-2, 3, 3));
            testCase.change(app, 'option:Kernel', 'linear');
            testCase.verifyEqual(app.Settings.Kernel, "linear");
            testCase.change(app, 'ClassB', 'virginica');
            testCase.verifyEqual(app.ClassPair, ["setosa" "virginica"]);
            testCase.change(app, 'ClassA', 'virginica');   % the same class twice: refused
            testCase.verifyTrue(startsWith(app.Status, "Not applied: Choose two different classes"));
            testCase.verifyEqual(string(control(app, 'ClassA').Value), "setosa");

            key(app, 'r');
            testCase.verifyNotEmpty(app.Curve);
            testCase.verifyEqual(string(app.Axes.Curve.XScale), "log");
            testCase.verifyEqual(app.Axes.Curve.XTick, 10 .^ (-2:3), RelTol=1e-12);
            press(control(app, 'Run'));
            testCase.verifyTrue(startsWith(app.Status, "Already cross-validated"));
            press(control(app, 'UseLowest'));
            testCase.verifyEqual(app.Value, app.Suggestions.Lowest);
            testCase.change(app, 'ErrorMetric', 'accuracy');
            testCase.verifyEqual(app.ErrorMetric, "accuracy");
            testCase.change(app, 'ReportCohort', 'test');
            testCase.verifyEqual(app.ReportCohort, "test");
            testCase.verifyEqual(app.Headers.Confusion.Info, "Predicted by the calibration model");
            press(control(app, 'ResetView'));

            key(app, 'f1');
            testCase.verifyTrue(app.HelpShown);
            texts = string(get(findall(control(app, 'HelpPanel'), 'Type', 'uilabel'), 'Text'));
            testCase.verifyTrue(any(texts == "Run cross-validation"));
            key(app, 'escape');
            testCase.verifyFalse(app.HelpShown);
            key(app, 'q');   % no shortcut
            key(app, 'r', {'control'});   % not a run
        end

        function invalidRequestsHaveIdentifiers(testCase)
            d = irisSubset();
            X = d.X;
            labels = string(d.classLabels());
            open = @(varargin) patworks.app.Classification(varargin{:}, Visible="off");
            testCase.verifyError(@() open(d, labels), 'patworks:app:LabelsWithData');
            testCase.verifyError(@() open(d, Axis=1:4), 'patworks:app:OptionWithData');
            testCase.verifyError(@() open(patworks.SpectralData(X)), 'patworks:app:NoClassLabels');
            testCase.verifyError(@() open(X), 'patworks:app:LabelSize');
            testCase.verifyError(@() open({X}, labels), 'patworks:app:DataType');
            testCase.verifyError(@() open(X, {1}), 'patworks:app:LabelSize');
            testCase.verifyError(@() open(X, num2cell(1:50)), 'patworks:app:ClassLabels');
            testCase.verifyError(@() open(X, [labels(1:end-1); ""]), 'patworks:app:ClassLabels');
            testCase.verifyError(@() open(X, repmat("A", 50, 1)), 'patworks:app:ClassLabels');
            testCase.verifyError(@() open(X(1:2, :), labels(1:2)), 'patworks:app:TooFewSamples');
            testCase.verifyError(@() open(X, [labels(1:end-1); "rare"]), 'patworks:app:ClassSize');
            testCase.verifyError(@() open(X, labels, TestLabels=labels), 'patworks:app:TestSize');
            testCase.verifyError(@() open(X, labels, Test=X(:, 1:3)), 'patworks:app:TestSize');
            testCase.verifyError(@() open(X, labels, Test=X(1:2, :), TestLabels=labels), 'patworks:app:TestSize');
            testCase.verifyError(@() open(X, labels, Axis=1:3), 'patworks:app:AxisSize');
            testCase.verifyError(@() open(X, labels, Recipe=patworks.preprocessing.SNV()), 'patworks:app:RecipeType');
            snv = patworks.Pipeline({patworks.preprocessing.SNV()});
            testCase.verifyError(@() open(X, labels, Recipe=fit(snv, X)), 'patworks:app:FittedRecipe');
            withModel = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.classification.PLSDA()});
            testCase.verifyError(@() open(X, labels, Recipe=withModel), 'patworks:app:RecipeHasModel');
            testCase.verifyError(@() open(X, labels, Splits=struct('a', 1)), 'patworks:app:Splits');
            testCase.verifyError(@() open(X, labels, Splits=struct('TrainIndices', 1:60, 'TestIndices', 1)), ...
                'patworks:app:Splits');
            testCase.verifyError(@() open(X, labels, Estimator="Ridge"), 'patworks:app:UnknownModel');
            roles = repmat("calibration", 50, 1);
            roles(2) = "";
            testCase.verifyError(@() open(withRoles(d, roles)), 'patworks:app:MissingRole');
            roles(:) = "test";
            testCase.verifyError(@() open(withRoles(d, roles)), 'patworks:app:NoCalibration');

            app = testCase.launch(X, labels);
            testCase.verifyError(@() app.setSetting("Kernel", "rbf"), 'patworks:app:UnknownOption');
            testCase.verifyError(@() app.setSetting("Scale", "yes"), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setModel("Ridge"), 'patworks:app:UnknownModel');
            testCase.verifyError(@() app.setValue(2.5), 'patworks:app:NotInGrid');
            testCase.verifyError(@() app.setGrid(1.5, 4), 'patworks:app:Grid');
            testCase.verifyError(@() app.setGrid(4, 1), 'patworks:app:Grid');
            testCase.verifyError(@() app.setGrid(1, 80), 'patworks:app:Grid');
            testCase.verifyError(@() app.useSuggestion(), 'patworks:app:NoSuggestion');
            testCase.verifyError(@() app.setClassPair("setosa", "nope"), 'patworks:app:ClassPair');
            app.setModel("SVMDA");
            testCase.verifyError(@() app.setGrid(-1, 2, 1), 'patworks:app:Grid');
            testCase.verifyError(@() app.setSetting("Kernel", "cubic"), 'patworks:app:OptionValue');
            app.setModel("SIMCA");
            testCase.verifyError(@() app.setSetting("Confidence", 1.5), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setSetting("Scale", [true false]), 'patworks:app:OptionValue');
            testCase.verifyEqual(app.ModelName, "SIMCA");
        end

        function useClassifierFiresCommittedAndPickWaits(testCase)
            d = irisSubset();
            app = testCase.launch(d);
            app.setValue(3);
            testCase.verifyTrue(app.IsDirty);
            received = newCounter();
            listener = event.listener(app, 'Committed', @(~, e) bump(received, e.Result));
            testCase.addTeardown(@() delete(listener));
            press(control(app, 'Primary'));
            testCase.verifyEqual(counted(received), 1);
            testCase.verifyTrue(isequaln(received('last'), app.result()));   % Restore keeps NaN scores
            testCase.verifyFalse(app.IsDirty);
            testCase.verifyEqual(app.Status, ...
                "Handed back the PLSDA classifier with NumComponents = 3. result(app) returns it.");

            previous = patworks.app.internal.AppWindow.pickHook(@(w) chooseAndCommit(w));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.Classification.pick(d, Visible="off");
            testCase.verifyEqual(r.Model.Steps{end}.NumComponents, 4);
            patworks.app.internal.AppWindow.pickHook(@(w) close(w));
            testCase.verifyEqual(patworks.app.Classification.pick(d, Visible="off"), []);
        end

        function pickAndScriptNamesStayTheCallers(testCase)
            % pick passes the name of the labels on (LabelName); data named
            % like a variable the script assigns is copied first.
            d = irisSubset();
            grid = d.X;
            cls = string(d.classLabels());
            store = containers.Map();
            previous = patworks.app.internal.AppWindow.pickHook(@(w) storeCodeAndClose(w, store));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            patworks.app.Classification.pick(grid, cls, Visible="off");
            code = store('code');
            testCase.verifySubstring(code, "y = string(cls(:));");
            testCase.verifySubstring(code, "gridData = grid;");
            app = testCase.launch(grid, cls, LabelName="origin");
            testCase.verifySubstring(app.generateCode(), "y = string(origin(:));");
            app = patworks.app.Classification(grid, cls, Visible="off");   % inputname reads the names
            testCase.addTeardown(@() closeApp(app));
            app.runCrossValidation();
            testCase.verifyTrue(isequal(decisions(app.result()), runNamedClassScript(app.generateCode(), grid, cls)));
        end

        function catalogueDescriptorsAreComplete(testCase)
            C = patworks.app.internal.EstimatorCatalogue;
            context = struct('NumTrain', 30, 'NumVariables', 100, 'NumClasses', 3, 'MinClassTrain', 10);
            for entry = C.entries("classification")
                grid = entry.Tuning.Grid(context);
                values = C.gridValues(grid);
                testCase.verifyGreaterThan(numel(values), 1, entry.Name);
                testCase.verifyEqual(eval(C.gridText(grid)), values, entry.Name);
                settings = C.defaults(entry);
                model = C.build(entry, values(1), settings);
                testCase.verifyClass(model, entry.Class);
                code = C.constructorText(entry, C.literal(values(1)), settings);
                testCase.verifyEqual(eval(code), model, entry.Name);
                testCase.verifyTrue(ismember(entry.Kind, ["labels" "membership"]), entry.Name);
                testCase.verifyTrue(ismember(entry.View.Kind, ["coomans" "latent" "classScores"]), entry.Name);
                testCase.verifyEqual(entry.Task, "classification", entry.Name);
                testCase.verifyTrue(ismember("misclassified", entry.Diagnostics), entry.Name);
            end
            testCase.verifyError(@() C.lookup("nope", "classification"), 'patworks:app:UnknownModel');
            testCase.verifyEqual(C.literal(0.1), "0.1");
            testCase.verifyEqual(C.literal(1/3), "0.33333333333333331");
            testCase.verifyEqual(C.literal(true), "true");
            testCase.verifyEqual(C.literal('a'), """a""");
            testCase.verifySubstring(C.constructorText(C.lookup("SIMCA", "classification"), "2", C.defaults(C.lookup("SIMCA", "classification"))), ...
                "NJobs=1");
        end

        function aCellListsTheHeldOutPredictionsItCounts(testCase)
            % With splits that do not test every row exactly once the matrix
            % counts pooled held-out predictions: a click lists the samples
            % those predictions belong to, not rows by their fitted label.
            d = patworks.datasets.load("iris");
            roles = repmat("calibration", d.NumSamples, 1);
            roles(1:7:end) = "test";
            d = withRoles(d, roles);
            calRows = find(roles == "calibration");
            labels = string(d.classLabels());
            count = numel(calRows);
            app = testCase.launch(d, Splits=patworks.modelSelection.makeSplits(count, ...
                Method="holdout", TestFraction=0.3, Labels=labels(calRows)));
            app.setGrid(1, 2);
            app.runCrossValidation();
            testCase.verifyListedCells(app, calRows);
            % A holdout tests a row at most once: as many samples as predictions.
            counts = app.result().Report.Counts;
            for i = 1:3
                testCase.verifyNumElements(app.clickCell(i, i), counts(i, i));
            end
            % The test rows have one prediction each, as before.
            app.showReport("test");
            listed = app.clickCell(1, 1);
            testCase.verifyNumElements(listed, app.result().TestReport.Counts(1, 1));
            testCase.verifyTrue(all(roles(listed) == "test"));
            testCase.verifyFalse(contains(app.Status, "held-out"), app.Status);

            % Repeats: a sample may count several times in one cell.
            repeated = testCase.launch(d, Splits=patworks.modelSelection.makeSplits(count, ...
                Method="stratified", NumFolds=5, NumRepeats=3, Labels=labels(calRows)));
            repeated.setGrid(1, 2);
            repeated.runCrossValidation();
            testCase.verifyListedCells(repeated, calRows);
            testCase.verifyEqual(sum(repeated.result().Report.Counts, 'all'), 3 * count);
        end

        function aCellListsTheRowsSIMCADoesNotAssign(testCase)
            % A held-out row far outside every class model is in the "Not
            % assigned" column; a click there lists it.
            d = irisSubset();
            labels = string(d.classLabels());
            X = [d.X; 10 * mean(d.X(labels == "setosa", :), 1)];
            labels(51) = "setosa";
            test = [(1:3:50).'; 51];
            splits = struct('TrainIndices', setdiff((1:51).', test), 'TestIndices', test);
            app = testCase.launch(X, labels, Splits=splits, Estimator="SIMCA");
            app.setGrid(1, 2);
            app.runCrossValidation();
            r = app.result();
            testCase.verifyEqual(r.Report.Mode, "labels");
            none = notAssigned(r.CV.PooledPredictions);
            testCase.assertTrue(none(r.CV.PooledSampleIndices == 51), 'The added row is in no class.');
            testCase.verifyListedCells(app, (1:51).');
            listed = app.clickCell(1, 4);
            testCase.verifyEqual(r.Report.RowClasses(1), "setosa");
            testCase.verifyTrue(ismember(51, listed));
            testCase.verifyTrue(startsWith(app.Status, "True setosa · not assigned: " + ...
                r.Report.Counts(1, 4) + " held-out predictions of " + numel(listed) + " samples ("), app.Status);
        end

        function simcaOnAHoldoutRunsEachCVOnce(testCase)
            % The folds' models are asked for only when the splits test
            % every row once; otherwise they were computed and thrown away.
            d = irisSubset();
            labels = string(d.classLabels());
            splits = patworks.modelSelection.makeSplits(50, Method="holdout", TestFraction=0.3, Labels=labels);
            app = testCase.launch(d.X, labels, Splits=splits, Estimator="SIMCA");
            app.setGrid(1, 2);
            app.runCrossValidation();
            testCase.verifyEqual(app.CVRuns, 2);
            r = app.result();
            expected = patworks.modelSelection.crossValidate(r.Model, d.X, labels, Splits=splits, ...
                Scoring="balancedAccuracy", NJobs=1);
            testCase.verifyTrue(isequaln(r.CV, expected));
            testCase.verifyFalse(contains(app.generateCode(), "ReturnModels"));

            % The default design is a partition: one run with the folds' models.
            partition = testCase.launch(d.X, labels, Estimator="SIMCA");
            partition.setGrid(1, 2);
            partition.runCrossValidation();
            testCase.verifyEqual(partition.CVRuns, 2);
            testCase.verifyEqual(partition.result().Report.Mode, "membership");
        end

        function confusionCellsNeverRoundToAllOrNothing(testCase)
            % One of n samples of A lies in the cluster of B. 249 of 250 is
            % not 100 % and 1 of 250 not 0 %; 1 of 200 is a tie (0.5 %).
            for n = [250 200]
                k = (1:n).';
                A = [sin(k), cos(1.7 * k)];
                B = [10 + sin(2.3 * k), 5 + cos(0.9 * k)];
                A(end, :) = [10 5];
                app = testCase.launch([A; B], [repmat("A", n, 1); repmat("B", n, 1)]);
                counts = shownReportCounts(app);
                testCase.assertEqual(counts, [n - 1, 1; 0, n]);
                few = "<1 %";
                if n == 200
                    few = "1 %";
                end
                testCase.verifyEqual(cellText(app, 1, 1), string(n - 1) + newline + ">99 %");
                testCase.verifyEqual(cellText(app, 1, 2), "1" + newline + few);
                testCase.verifyEqual(cellText(app, 2, 1), "0" + newline + "0 %");
                testCase.verifyEqual(cellText(app, 2, 2), string(n) + newline + "100 %");
            end
        end

        function theMarkStaysOnItsOwnRows(testCase)
            % The marked row is a view of the rows it was made on: taken
            % back on the same inputs, dropped on others (row 5 is then
            % another sample).
            d = irisSubset();
            app = testCase.launch(d);
            app.highlightSample(5);
            restore = app.result().Restore;
            same = testCase.launch(d, Restore=restore);
            testCase.verifyEqual(same.Restored, "state+cache");
            testCase.verifyEqual(same.Highlighted, 5);
            other = testCase.launch(d.rows([1, 3:50]), Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.Highlighted, 0);
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Classification(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end

        function change(testCase, app, tag, value)
            target = control(app, tag);
            testCase.assertNumElements(target, 1, "No control tagged " + tag);
            target.Value = value;
            target.ValueChangedFcn(target, []);
        end

        function verifyListedCells(testCase, app, calRows)
            % Every cell lists the samples of the pooled held-out
            % predictions of result(APP).CV it counts, and says how many.
            r = app.result();
            truth = string(r.CV.PooledTruth);
            labels = string(r.CV.PooledPredictions);
            labels(notAssigned(r.CV.PooledPredictions)) = "Not assigned";
            for i = 1:numel(r.Report.RowClasses)
                for j = 1:numel(r.Report.ColumnClasses)
                    where = "Cell " + i + ", " + j;
                    hit = truth == r.Report.RowClasses(i) & labels == r.Report.ColumnClasses(j);
                    testCase.verifyEqual(nnz(hit), r.Report.Counts(i, j), where);
                    listed = app.clickCell(i, j);
                    testCase.verifyEqual(listed, calRows(unique(r.CV.PooledSampleIndices(hit))), where);
                    said = extractBetween(app.Status, ": ", " held-out predictions of ");
                    testCase.verifyEqual(str2double(said), r.Report.Counts(i, j), app.Status);
                end
            end
        end
    end
end

function tf = notAssigned(labels)
    % Predictions that name no class ("" or missing).
    labels = string(labels);
    tf = ismissing(labels) | strlength(labels) == 0;
end

function counts = shownReportCounts(app)
    % The counts written in a 2-by-2 confusion plot.
    counts = zeros(2, 2);
    for i = 1:2
        for j = 1:2
            counts(i, j) = str2double(extractBefore(cellText(app, i, j), newline));
        end
    end
end

function text = cellText(app, row, column)
    % The text in one cell of the confusion plot, its lines joined by newline.
    texts = control(app, 'ConfusionText');
    at = arrayfun(@(t) isequal(t.Position(1:2), [column row]), texts);
    text = strjoin(reshape(string(cellstr(texts(at).String)), 1, []), newline);
end

function d = irisSubset()
    % 50 iris samples (17, 17 and 16 per class): small enough for quick runs.
    d = patworks.datasets.load("iris");
    d = d.rows(1:3:150);
end

function d = withRoles(d, roles)
    % The same data with a Role column.
    samples = d.Samples;
    samples.Role = roles;
    d = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples, Name=d.Name);
end

function row = rowOfCalibration(d, k)
    % Row of the data of the K-th calibration row.
    rows = find(lower(string(d.Samples.Role)) == "calibration");
    row = rows(k);
end

function counter = newCounter()
    counter = containers.Map({'n', 'last'}, {0, []});
end

function bump(counter, value)
    counter('n') = counter('n') + 1;
    if nargin > 1
        counter('last') = value;
    end
end

function n = counted(counter)
    n = counter('n');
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
    % The scatter object of one cohort in a ScatterView.
    points = findall(ax, 'Tag', 'PATworksPoints');
    points = points(arrayfun(@(p) isequal(string(p.UserData), string(cohort)), points));
end

function marks = ring(ax)
    % The selection rings of a ScatterView.
    marks = findall(ax, 'Tag', 'PATworksSelection');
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

function pressEscapeAt(app, k, at)
    % The Esc key as the figure delivers it, during a run.
    if k == at
        key(app, 'escape');
    end
end

function cancelAfterTwo(app, k, refused)
    if k == 2
        try
            app.setValue(3);
        catch problem
            if problem.identifier == "patworks:app:Running"
                bump(refused);
            end
        end
        app.cancelRun();
    end
end

function chooseAndCommit(app)
    app.setValue(4);
    app.commit();
end

function out = runScript(code, inputs)
    % Run generated code on the named inputs; return what it makes in the shape of result().
    arguments
        code
        inputs.data = []
        inputs.cal = []
        inputs.spectra = []
        inputs.Xcal = []
        inputs.labels = []
        inputs.axisValues = []
        inputs.Xtest = []
        inputs.testLabels = []
        inputs.recipe = []
        inputs.splits = []
    end
    data = inputs.data; %#ok<NASGU>
    cal = inputs.cal; %#ok<NASGU>
    spectra = inputs.spectra; %#ok<NASGU>
    Xcal = inputs.Xcal; %#ok<NASGU>
    labels = inputs.labels; %#ok<NASGU>
    axisValues = inputs.axisValues; %#ok<NASGU>
    Xtest = inputs.Xtest; %#ok<NASGU>
    testLabels = inputs.testLabels; %#ok<NASGU>
    recipe = inputs.recipe; %#ok<NASGU>
    splits = inputs.splits;
    response = [];
    cvOptions = [];
    model = [];
    fitted = [];
    cv = [];
    curve = [];
    report = [];
    testPredicted = [];
    testReport = [];
    eval(code);
    out = struct('Model', model, 'Fitted', fitted, 'CV', cv, 'Curve', curve, 'Report', report, ...
        'TestPredicted', testPredicted, 'TestReport', testReport, ...
        'Response', response, 'Splits', {splits}, 'CVOptions', cvOptions);
end

function storeCodeAndClose(app, store)
    store('code') = app.generateCode();
    close(app);
end

function out = runNamedClassScript(code, grid, cls) %#ok<INUSD> both are read by the code
    [splits, response, cvOptions] = deal([]);
    model = [];
    fitted = [];
    cv = [];
    curve = [];
    report = [];
    testPredicted = [];
    testReport = [];
    eval(code);
    out = struct('Model', model, 'Fitted', fitted, 'CV', cv, 'Curve', curve, 'Report', report, ...
        'TestPredicted', testPredicted, 'TestReport', testReport, ...
        'Response', response, 'Splits', {splits}, 'CVOptions', cvOptions);
end

function value = decisions(r)
    % A window's result without Restore (how to reopen the window): the
    % fields the generated code reproduces.
    value = rmfield(r, 'Restore');
end
