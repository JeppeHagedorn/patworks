classdef AppModelTest < matlab.unittest.TestCase
    %AppModelTest - The model window cross-validates any catalogue regressor and hands back what a script gives
    %   The window is driven through its methods, its controls' callbacks
    %   and its key handler with a hidden window. Every number is compared
    %   with the public API called directly (crossValidate, fit, rmse,
    %   randomizationTest), and result() with eval(generateCode()) (isequal).

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensTheBundledBeerData(testCase)
            app = patworks.app.Model(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");

            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Model");
            testCase.verifyEqual(app.ModelName, "PLS");
            testCase.verifyEqual(app.TuningName, "NumComponents");
            testCase.verifyEqual(app.Grid, 1:10);
            testCase.verifyEqual(app.Value, 2);
            testCase.verifyEmpty(app.Curve);
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use model");
            testCase.verifyEqual(string(control(app, 'CurvePrompt').Visible), "on");

            r = app.result();
            expected = patworks.Pipeline({patworks.regression.PLS(NumComponents=2, Scale=false)});
            testCase.verifyEqual(r.Model, expected);
            testCase.verifyTrue(isequal(r.Fitted, fit(expected, cal, cal.Y(:, 1))));
            testCase.verifyEmpty(r.CV);
            testCase.verifyEmpty(r.Curve);
            testCase.verifyEqual(r.TestPredicted, predict(r.Fitted, d.role("test")));
            code = app.generateCode();
            testCase.verifySubstring(code, "splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method=""venetian"", NumFolds=5);");
            testCase.verifySubstring(code, "test = data.role(""test"");");
            testCase.verifyEqual(app.Timings.Action(1), "opened");

            % Test rows: an orange cohort of squares, predicted by the calibration fit.
            points = cohortPoints(app.Axes.Predicted, "Test");
            testCase.assertNumElements(points, 1);
            testCase.verifyEqual(string(points.Marker), "square");
            testCase.verifyEqual(points.YData(:), r.TestPredicted, AbsTol=1e-12);
            legendText = string(app.Axes.Predicted.Legend.String);
            testCase.verifyTrue(any(legendText == "Test · 20"), strjoin(legendText, " | "));
            testCase.verifyTrue(any(legendText == "Calibration (fit) · 40"), strjoin(legendText, " | "));
            testCase.verifyTrue(any(legendText == "1:1"), strjoin(legendText, " | "));
            % One range for both axes: the 1:1 line is the diagonal.
            testCase.verifyEqual(app.Axes.Predicted.XLim, app.Axes.Predicted.YLim);
            testCase.verifySubstring(string(control(app, 'Statistics').Text), "RMSECV  run cross-validation");
        end

        function plotsUseMatlabsOwnNavigation(testCase)
            % iPad check 2026-12-13: every plot has MATLAB's own axes
            % toolbar and default interactions; there are no PATworks zoom
            % keys, and the window keeps no pointer-tracking callback.
            [X, ~, y] = exampleData();
            app = testCase.launch(X, y);
            testCase.verifyEmpty(app.Figure.WindowButtonMotionFcn);
            % The navigation is put on the plots at the first idle moment
            % after the first frame, not while the window opens.
            waited = tic;
            while app.NavigationPending && toc(waited) < 20
                drawnow;
                pause(0.02);
            end
            testCase.verifyFalse(app.NavigationPending, 'Navigation applied after the first frame.');
            testCase.verifyFalse(isappdata(app.Figure, 'PATworksNavigationDeferred'));
            plots = [app.Axes.Curve, app.Views.Predicted.Axes, app.Views.Residuals.Axes];
            for ax = plots
                testCase.verifyEqual(string(ax.Toolbar.Visible), "on", string(ax.Tag));
                testCase.verifyEmpty(findobj(ax.Toolbar.Children, '-regexp', 'Tag', '^PATworksNav'), string(ax.Tag));
                testCase.verifyFalse(isappdata(ax, 'PATworksInteractionsOff'), string(ax.Tag));
            end
            before = get(plots, {'XLim', 'YLim'});
            highlighted = app.Highlighted;
            for name = ["equal" "hyphen" "0"]
                key(app, char(name));
            end
            testCase.verifyEqual(get(plots, {'XLim', 'YLim'}), before);
            testCase.verifyEqual(app.Highlighted, highlighted);
        end

        function restoreViewReturnsToTheLimitsOfTheDataDrawnNow(testCase)
            % Review of 7ebe215: MATLAB stores the view from before the
            % first zoom; a redraw with new limits (the 1:1 range of new
            % predictions) must replace it, or Restore View and
            % double-click bring back the limits of the old predictions.
            [X, ~, y] = exampleData();
            app = testCase.launch(X, y);
            app.setGrid(1, 3);
            app.runCrossValidation();
            app.setValue(1);
            ax = app.Views.Predicted.Axes;
            first = ax.XLim;
            try
                zoom(ax, 'reset');   % what MATLAB stores at the user's first zoom
            catch problem
                testCase.assumeFail("zoom reset is not available here: " + string(problem.message));
            end
            ax.XLim = first(1) + [0.4 0.6] * diff(first);   % the user zooms
            app.setValue(3);
            drawn = ax.XLim;
            testCase.assumeFalse(isequal(drawn, first), 'The 1:1 range did not change with the LVs.');
            zoom(ax, 'out');   % Restore View
            testCase.verifyEqual(ax.XLim, drawn, RelTol=1e-9);
            testCase.verifyEqual(ax.YLim, drawn, RelTol=1e-9);
        end

        function replicateScansStayInOneDefaultSplit(testCase)
            % The shared default design: venetian blinds, the two scans of
            % each specimen (one SampleID) in the same split.
            [X, axisValues, y] = exampleData();
            ids = "S" + ceil((1:20).' / 2);
            cal = patworks.SpectralData(X, Axis=axisValues, Y=y, SampleIDs=ids);
            app = testCase.launch(cal);
            code = app.generateCode();
            testCase.verifySubstring(code, ...
                "splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method=""venetian"", NumFolds=5, Groups=cal.SampleID);");
            app.setGrid(1, 3);
            app.runCrossValidation();
            r = app.result();
            expected = patworks.modelSelection.makeSplits(20, Method="venetian", NumFolds=5, Groups=ids);
            testCase.verifyTrue(isequal(r.CV, patworks.modelSelection.crossValidate(r.Model, cal, y, ...
                Splits=expected, Scoring="rmse", NJobs=1)));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), [], cal=cal));
            % van der Voet treats the two scans of a specimen as one unit
            % (Groups=SampleID), as the folds do.
            s = app.Suggestions;
            testCase.verifyTrue(s.Grouped);
            curve = app.Curve;
            [~, best] = min(curve.RMSECV);
            oof = @(k) patworks.modelSelection.crossValidate(patworks.Pipeline({patworks.regression.PLS( ...
                NumComponents=k, Scale=false)}), cal, y, Splits=expected, Scoring="rmse", ...
                NJobs=1).OutOfFoldPredictions;
            voet = best;
            for k = 1:best - 1
                t = patworks.metrics.randomizationTest(y, oof(k), oof(best), Groups=ids, Tail="left");
                if t.PValue >= 0.05
                    voet = k;
                    break
                end
            end
            testCase.verifyEqual(s.VanDerVoet, voet);
            testCase.verifySubstring(string(control(app, 'SuggestionTextVanDerVoet').Text), "by SampleID");
        end

        function closingKeepsTheResultAndRefusesChanges(testCase)
            [X, ~, y] = exampleData();
            app = testCase.launch(X, y);
            app.setGrid(1, 3);
            app.runCrossValidation();
            app.setValue(3);
            expected = app.result();
            code = app.generateCode();
            close(app);
            testCase.assertTrue(isvalid(app));
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(decisions(app.result()), decisions(expected));
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyError(@() app.setValue(2), 'patworks:app:Closed');
            testCase.verifyError(@() app.runCrossValidation(), 'patworks:app:Closed');
            testCase.verifyError(@() app.setModel("PCR"), 'patworks:app:Closed');
            testCase.verifyEqual(decisions(app.result()), decisions(expected));

            % Closed during a run: the run stops after the current value, quietly.
            running = testCase.launch(X, y);
            running.setGrid(1, 4);
            running.ProgressFcn = @(w, ~, ~) close(w);
            running.runCrossValidation();
            testCase.verifyTrue(running.IsClosed);
            testCase.verifyFalse(running.IsRunning);
            testCase.verifyEmpty(running.Curve, 'One value of four was computed: no curve.');
        end

        function crossValidationMatchesThePublicApi(testCase)
            [data, cal] = beer();
            app = testCase.launch(data);
            progress = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(progress);
            app.runCrossValidation();
            testCase.verifyEqual(counted(progress), 10);
            testCase.verifyFalse(app.IsRunning);
            testCase.verifyGreaterThan(app.RunSeconds, 0);
            testCase.verifyTrue(startsWith(app.Status, "Cross-validated 10 values of NumComponents"));

            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            y = cal.Y(:, 1);
            curve = app.Curve;
            testCase.verifyEqual(curve.Properties.VariableNames, {'NumComponents', 'RMSECV', 'RMSEC', 'FoldRMSE'});
            for k = [1 4 10]
                model = patworks.Pipeline({patworks.regression.PLS(NumComponents=k, Scale=false)});
                cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
                testCase.verifyEqual(curve.RMSECV(k), cv.Score);
                testCase.verifyEqual(curve.FoldRMSE(k, :), cv.FoldScores.');
                testCase.verifyEqual(curve.RMSEC(k), patworks.metrics.rmse(y, predict(fit(model, cal, y), cal)));
            end

            % After the run the chosen value is a lookup: no CV runs again.
            app.setValue(4);
            r = app.result();
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=4, Scale=false)});
            testCase.verifyTrue(isequal(r.CV, patworks.modelSelection.crossValidate(model, cal, y, ...
                Splits=splits, Scoring="rmse", NJobs=1)));
            calPoints = cohortPoints(app.Axes.Predicted, "Calibration");
            testCase.verifyEqual(calPoints.YData(:), r.CV.OutOfFoldPredictions);
            testCase.verifyTrue(any(string(app.Axes.Predicted.Legend.String) == "Calibration (CV) · 40"));
            testCase.verifySubstring(string(control(app, 'Statistics').Text), "RMSECV  ");
            % RPD of each cohort, with its denominator named.
            statsText = string(control(app, 'Statistics').Text);
            testCase.verifySubstring(statsText, "RPDCV ");
            testCase.verifySubstring(statsText, "RPDC ");
            testCase.verifySubstring(statsText, "SD/RMSE");
            % The curve: RMSECV, RMSEC, the fold range, the chosen value.
            testCase.verifyEqual(control(app, 'RMSECV').YData(:), curve.RMSECV);
            testCase.verifyEqual(control(app, 'Chosen').Value, 4);
            testCase.verifyEqual(string(control(app, 'CurvePrompt').Visible), "off");
            range = control(app, 'FoldRange');
            testCase.verifyEqual(range.YData(1:2), [min(curve.FoldRMSE(1, :)), max(curve.FoldRMSE(1, :))]);

            % A second run has nothing left to do.
            app.runCrossValidation();
            testCase.verifyEqual(counted(progress), 10);
            testCase.verifyTrue(startsWith(app.Status, "Already cross-validated"));
        end

        function suggestionsComeFromThePublicApi(testCase)
            [data, cal] = beer();
            app = testCase.launch(data);
            testCase.verifyError(@() app.useSuggestion("lowest"), 'patworks:app:NoSuggestion');
            app.runCrossValidation();
            s = app.Suggestions;
            curve = app.Curve;
            [~, best] = min(curve.RMSECV);
            testCase.verifyEqual(s.Lowest, best);

            % van der Voet: the fewest components not significantly worse (p >= 0.05).
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            y = cal.Y(:, 1);
            oof = @(k) patworks.modelSelection.crossValidate(patworks.Pipeline({patworks.regression.PLS( ...
                NumComponents=k, Scale=false)}), cal, y, Splits=splits, Scoring="rmse", NJobs=1).OutOfFoldPredictions;
            expected = best;
            for k = 1:best - 1
                t = patworks.metrics.randomizationTest(y, oof(k), oof(best), Tail="left");
                if t.PValue >= 0.05
                    expected = k;
                    break
                end
            end
            testCase.verifyEqual(s.VanDerVoet, expected);
            testCase.verifyEqual(control(app, 'VanDerVoet').XData, expected);

            % Nothing is applied until the user says so.
            testCase.verifyEqual(app.Value, 2);
            press(control(app, 'UseLowest'));
            testCase.verifyEqual(app.Value, best);
            app.useSuggestion("vanDerVoet");
            testCase.verifyEqual(app.Value, expected);
            app.undo();
            testCase.verifyEqual(app.Value, best);

            % KNN has no component count: no van der Voet row.
            app.setModel("KNN");
            app.setGrid(1, 4);
            app.runCrossValidation();
            testCase.verifyTrue(isnan(app.Suggestions.VanDerVoet));
            testCase.verifyFalse(isnan(app.Suggestions.Lowest));
            testCase.verifyEqual(string(control(app, 'SuggestionVanDerVoet').Visible), "off");
            testCase.verifyEqual(string(app.Axes.Curve.Legend.String), ...
                ["RMSECV" "RMSEC" "Fold RMSE range (5)" "Chosen" "Lowest RMSECV"]);
            testCase.verifyError(@() app.useSuggestion("vanDerVoet"), 'patworks:app:NoSuggestion');
        end

        function everyCatalogueModelRoundTrips(testCase)
            % Every descriptor builds, cross-validates, and result() is
            % identical to eval(generateCode()).
            [data, ~] = beer();
            catalogue = patworks.app.Model.catalogue();
            testCase.verifyGreaterThanOrEqual(height(catalogue), 4);
            testCase.verifyTrue(all(ismember(["PLS" "PCR" "LSSVM" "KNN"], catalogue.Name)));
            app = testCase.launch(data);
            for name = catalogue.Name.'
                app.setModel(name);
                if patworks.app.internal.EstimatorCatalogue.lookup(name, "regression").Tuning.Scale == "log"
                    app.setGrid(-1, 2, 4);
                else
                    app.setGrid(1, 3);
                end
                app.runCrossValidation();
                testCase.verifyNotEmpty(app.Curve, name);
                testCase.verifyEqual(app.Curve.Properties.VariableNames{1}, char(app.TuningName), name);
                r = app.result();
                testCase.verifyInstanceOf(r.Model.Steps{end}, catalogue.Class(catalogue.Name == name));
                testCase.verifyEqual(decisions(r), runScript(app.generateCode(), data), name);
            end
        end

        function resultIsIdenticalToTheGeneratedCode(testCase)
            [X, axisValues, y] = exampleData();

            % A matrix with its y, an axis and test rows; a recipe with an axis-unit step.
            recipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.RangeSelector(Start=1200, End=2200)});
            Xcal = X(1:16, :);
            ycal = y(1:16);
            app = patworks.app.Model(Xcal, ycal, Axis=axisValues, Test=X(17:20, :), TestY=y(17:20), ...
                Recipe=recipe, Visible="off");
            testCase.addTeardown(@() closeApp(app));
            app.setGrid(1, 4);
            app.runCrossValidation();
            app.setValue(3);
            code = app.generateCode();
            testCase.verifySubstring(code, "y = ycal(:);");
            testCase.verifySubstring(code, "Metadata=context");
            testCase.verifySubstring(code, "recipe.Steps");
            testCase.verifySubstring(code, "testPredicted = predict(fitted, Xtest, Metadata=context);");
            r = app.result();
            testCase.verifyEqual(decisions(r), runScript(code, [], Xcal=Xcal, ycal=ycal, axisValues=axisValues, ...
                Xtest=X(17:20, :), recipe=recipe));
            testCase.verifyEqual(r.Model.Steps(1:2), recipe.Steps);
            testCase.verifyEqual(size(r.TestPredicted), [4 1]);

            % A SpectralData of calibration rows only, given splits, named VariableName.
            cal = patworks.SpectralData(X, Axis=axisValues, Y=[y, 2 * y], ResponseNames=["a" "b"]);
            splits = patworks.modelSelection.makeSplits(20, Method="venetian", NumFolds=4);
            named = testCase.launch(cal, Response="b", Splits=splits, VariableName="spectra");
            named.setGrid(1, 3);
            named.runCrossValidation();
            code = named.generateCode();
            testCase.verifySubstring(code, "y = spectra.Y(:, 2);");
            testCase.verifyFalse(contains(code, "makeSplits"));
            r = named.result();
            testCase.verifyEqual(decisions(r), runScript(code, [], spectra=cal, splits=splits));
            testCase.verifyEmpty(r.TestPredicted);

            % Before a run: no curve and no CV in the code or the result.
            fresh = testCase.launch(X, y);
            code = fresh.generateCode();
            testCase.verifyFalse(contains(code, "crossValidate"));
            testCase.verifySubstring(code, "splits = patworks.modelSelection.makeSplits(size(Xcal, 1), Method=""venetian"", NumFolds=5);");
            testCase.verifyEqual(decisions(fresh.result()), runScript(code, [], Xcal=X, ycal=y));

            % Roles test and validation, the data named cal: the split lines in order.
            roles = repmat("calibration", 20, 1);
            roles([3 9]) = "test";
            roles(15) = "validation";
            byRole = patworks.SpectralData(X, Axis=axisValues, Y=y, Samples=table(roles, 'VariableNames', {'Role'}));
            mixed = testCase.launch(byRole, VariableName="cal");
            code = mixed.generateCode();
            testCase.verifySubstring(code, "test = cal.role([""test"" ""validation""]);");
            testCase.verifyEqual(decisions(mixed.result()), runScript(code, [], cal=byRole));
            testCase.verifyEqual(string(cohortPoints(mixed.Axes.Predicted, "Validation").Marker), "^");
        end

        function undoAndRedoStepThroughDecisions(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            testCase.verifyFalse(app.IsDirty);
            app.setValue(5);
            app.setSetting("Scale", true);
            app.setGrid(2, 8);
            app.setModel("PCR");
            testCase.verifyEqual(app.ModelName, "PCR");
            testCase.verifyTrue(app.IsDirty);
            testCase.verifyEqual(app.Timings.Action(end), "Model → PCR");
            app.undo();
            testCase.verifyEqual(app.ModelName, "PLS");
            testCase.verifyEqual(app.Grid, 2:8);
            testCase.verifyEqual(app.Value, 5);
            testCase.verifyTrue(app.Settings.Scale);
            app.undo();
            app.undo();
            app.undo();
            testCase.verifyEqual(app.Value, 2);
            testCase.verifyFalse(app.IsDirty);
            app.redo();
            testCase.verifyEqual(app.Value, 5);
            % Unchanged choices are no change.
            app.setModel("PLS");
            app.stepValue(100);
            testCase.verifyEqual(app.Value, 10);
            app.stepValue(1);
            testCase.verifyEqual(app.Value, 10);
            % A grid that leaves out the value moves it to the nearest one.
            app.setGrid(1, 3);
            testCase.verifyEqual(app.Value, 3);
        end

        function escapeStopsARun(testCase)
            % Esc during a run cancels it after the value being computed,
            % as the Cancel button does; the values done are kept.
            [data, ~] = beer();
            app = testCase.launch(data);
            app.ProgressFcn = @(w, k, ~) pressEscapeAt(w, k, 2);
            app.runCrossValidation();
            testCase.verifyFalse(app.IsRunning);
            testCase.verifyTrue(startsWith(app.Status, "Cancelled: 2 of 10 values"), app.Status);
            testCase.verifyEmpty(app.Curve);
        end

        function cancellingKeepsWhatWasComputed(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            refused = newCounter();
            app.ProgressFcn = @(w, k, ~) cancelAfterTwo(w, k, refused);
            app.runCrossValidation();
            testCase.verifyTrue(startsWith(app.Status, "Cancelled: 2 of 10 values"), app.Status);
            testCase.verifyEmpty(app.Curve);
            testCase.verifyEqual(counted(refused), 1, 'Changes are refused while a run is in progress.');
            testCase.verifyEqual(app.Value, 2);
            testCase.verifyEqual(string(control(app, 'Run').Text), "Run cross-validation");
            counter = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(counter);
            app.runCrossValidation();
            testCase.verifyEqual(counted(counter), 8);
            testCase.verifyNotEmpty(app.Curve);
            app.cancelRun();   % nothing running: nothing happens
        end

        function curveLegendIsOneObjectAcrossSharedPathRuns(testCase)
            % The curve legend is made once and its entries swapped in
            % place, across a cancelled shared-path PLS run (the values
            % left pending are used by the next run), the completed run,
            % and a switch to a 2-D grid and back; the curve is the
            % crossValidate of each value.
            [data, cal] = beer();
            app = testCase.launch(data);
            legendShown = app.Axes.Curve.Legend;
            testCase.verifyNotEmpty(legendShown);
            app.ProgressFcn = @(w, k, ~) pressEscapeAt(w, k, 2);
            app.runCrossValidation();
            testCase.verifyTrue(startsWith(app.Status, "Cancelled: 2 of 10 values"), app.Status);
            testCase.verifySameHandle(app.Axes.Curve.Legend, legendShown);
            counter = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(counter);
            app.runCrossValidation();
            testCase.verifyEqual(counted(counter), 8, 'The values done are not run again.');
            testCase.verifySameHandle(app.Axes.Curve.Legend, legendShown);
            testCase.verifyEqual(string(legendShown.String(1)), "RMSECV");
            testCase.verifyEqual(string(legendShown.Location), "northoutside");
            testCase.verifyTrue(all(isvalid(legendShown.PlotChildren)));
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            y = cal.Y(:, 1);
            for k = [1 3 10]
                model = patworks.Pipeline({patworks.regression.PLS(NumComponents=k, Scale=false)});
                cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
                testCase.verifyEqual(app.Curve.RMSECV(k), cv.Score);
            end
            testCase.verifyEqual(control(app, 'RMSECV').YData(:), app.Curve.RMSECV);

            app.setModel("LSSVM");
            app.setTuning2D(true);
            app.setGrid(-1, 1, 2);
            app.setGrid2(0.5, 1.5, 2);
            app.runCrossValidation();
            testCase.verifySameHandle(app.Axes.Curve.Legend, legendShown);
            testCase.verifyEqual(string(legendShown.String), ["Chosen" "Lowest RMSECV"]);
            lowest = control(app, 'SuggestionTextLowest');
            testCase.verifySubstring(string(lowest.Text), " × ");
            testCase.verifySubstring(string(lowest.Tooltip), app.TuningName2 + " = ");
            app.setTuning2D(false);
            testCase.verifySameHandle(app.Axes.Curve.Legend, legendShown);
            testCase.verifyEqual(string(legendShown.String(1)), "RMSECV");
        end

        function clickingAPointNamesTheSample(testCase)
            % The sample plots are ScatterViews: a click (press and release
            % without moving) names the nearest point in both plots.
            [data, ~] = beer();
            app = testCase.launch(data);
            ids = string(data.Samples.SampleID);
            view = app.Axes.Predicted;
            predicted = app.Views.Predicted;
            points = cohortPoints(view, "Test");
            row = 45;   % the fifth test row
            index = predicted.clickAt(points.XData(5), points.YData(5));
            testCase.verifyEqual(index, row);
            testCase.verifyEqual(app.Highlighted, row);
            testCase.verifyTrue(startsWith(app.Status, ids(row) + " · row 45 · Test · reference"), app.Status);
            testCase.verifyEqual(ring(view).XData(1), points.XData(5));
            testCase.verifyFalse(app.CanUndo, 'Marking a sample is not a change.');
            % Residuals against the sample row: the ring follows.
            app.residualsAgainst("sample");
            testCase.verifyEqual(ring(app.Axes.Residuals).XData(1), row);
            testCase.verifyEqual(string(app.Axes.Residuals.XLabel.String), "Sample (row of the data)");
            residuals = cohortPoints(app.Axes.Residuals, "Calibration");
            testCase.verifyEqual(app.Views.Residuals.clickAt(3, residuals.YData(3)), 3);
            testCase.verifySubstring(app.Status, "(fit)");
            key(app, 'escape');
            testCase.verifyEqual(app.Highlighted, 0);
            testCase.verifyTrue(all(isnan(ring(view).XData)));
            testCase.verifyError(@() app.highlightSample(61), 'patworks:app:SampleIndex');
            % The gestures: a pan (moved more than 3 pixels) never marks a
            % sample; a click on empty space clears the mark.
            predicted.simulateGesture("normal", [points.XData(5) points.YData(5)], Moved=true);
            testCase.verifyEqual(app.Highlighted, 0, 'A drag pans; it does not select.');
            predicted.simulateGesture("normal", [points.XData(5) points.YData(5)]);
            testCase.verifyEqual(app.Highlighted, row);
            predicted.simulateGesture("normal", [view.XLim(1) view.YLim(2)]);
            testCase.verifyEqual(app.Highlighted, 0, 'A click on empty space clears the mark.');
            % Double-click resets the view to one range around every point.
            view.XLim = view.XLim / 2;
            predicted.simulateGesture("open", [points.XData(5) points.YData(5)]);
            testCase.verifyEqual(view.XLim, view.YLim);
            app.resetView();
        end

        function aNarrowLogGridHasReadableTicks(testCase)
            % A grid within one decade had one labelled tick; now 1, 2 and
            % 5 times the powers, also after a zoom; a component grid has
            % its own numbers again.
            [X, ~, y] = exampleData();
            app = testCase.launch(X, y);
            app.setModel("LSSVM");
            app.setGrid(0.3, 1.2, 4);
            ax = app.Axes.Curve;
            testCase.verifyEqual(string(ax.XScale), "log");
            testCase.verifyEqual(ax.XTick, [2 5 10 20], RelTol=1e-12);
            testCase.verifyEqual(reshape(string(ax.XTickLabel), 1, []), ["2" "5" "10" "20"]);
            ax.XLim = [3 9];
            drawnow;
            testCase.verifyEqual(ax.XTick, [4 6 8], RelTol=1e-12);
            app.setModel("PLS");
            app.setGrid(1, 4);
            testCase.verifyEqual(ax.XTick, 1:4);
            testCase.verifyEqual(string(ax.XTickLabelMode), "auto");
        end

        function controlsAndKeysCallTheMethods(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            testCase.change(app, 'Value', 4);
            testCase.verifyEqual(app.Value, 4);
            press(control(app, 'NextValue'));
            testCase.verifyEqual(app.Value, 5);
            press(control(app, 'PreviousValue'));
            testCase.verifyEqual(app.Value, 4);
            key(app, 'rightarrow');
            testCase.verifyEqual(app.Value, 5);
            key(app, 'leftarrow');
            key(app, 'uparrow');
            testCase.verifyEqual(app.Value, 5);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Value, 4);

            testCase.change(app, 'GridTo', 6);
            testCase.verifyEqual(app.Grid, 1:6);
            testCase.change(app, 'GridFrom', 7);   % from above to: refused, controls redrawn
            testCase.verifyTrue(startsWith(app.Status, "Not applied: The grid of NumComponents"));
            testCase.verifyEqual(control(app, 'GridFrom').Value, 1);

            testCase.change(app, 'option:Scale', true);
            testCase.verifyTrue(app.Settings.Scale);
            testCase.change(app, 'Model', 'LSSVM');
            testCase.verifyEqual(app.ModelName, "LSSVM");
            testCase.verifyEqual(string(control(app, 'GridCount').Visible), "on");
            testCase.verifyEqual(app.Grid, logspace(-2, 4, 13));
            testCase.verifyEqual(app.Value, 10, RelTol=1e-12);
            testCase.change(app, 'GridCount', 4);
            testCase.verifyEqual(app.Grid, logspace(-2, 4, 4));
            testCase.change(app, 'option:Kernel', 'linear');
            testCase.verifyEqual(app.Settings.Kernel, "linear");

            key(app, 'r');
            testCase.verifyNotEmpty(app.Curve);
            testCase.verifyEqual(string(app.Axes.Curve.XScale), "log");
            testCase.verifyEqual(app.Axes.Curve.XTick, 10 .^ (-2:4), RelTol=1e-12);
            press(control(app, 'Run'));   % again: nothing left
            testCase.verifyTrue(startsWith(app.Status, "Already cross-validated"));
            testCase.change(app, 'ResidualAxis', 'sample');
            testCase.verifyEqual(app.ResidualAxis, "sample");
            press(control(app, 'ResetView'));

            key(app, 'f1');
            testCase.verifyTrue(app.HelpShown);
            texts = string(get(findall(control(app, 'HelpPanel'), 'Type', 'uilabel'), 'Text'));
            testCase.verifyTrue(any(texts == "Run cross-validation"));
            key(app, 'escape');
            testCase.verifyFalse(app.HelpShown);
            key(app, 'q');   % no shortcut
        end

        function invalidRequestsHaveIdentifiers(testCase)
            [X, axisValues, y] = exampleData();
            [data, ~] = beer();
            open = @(varargin) patworks.app.Model(varargin{:}, Visible="off");
            testCase.verifyError(@() open(data, data.Y), 'patworks:app:YWithData');
            testCase.verifyError(@() open(data, Axis=1:576), 'patworks:app:OptionWithData');
            testCase.verifyError(@() open(data, Response="nope"), 'patworks:app:Response');
            testCase.verifyError(@() open(data, Response=3), 'patworks:app:Response');
            testCase.verifyError(@() open(X), 'patworks:app:TargetSize');
            testCase.verifyError(@() open(X, y, Response=2), 'patworks:app:OptionWithData');
            testCase.verifyError(@() open({X}, y), 'patworks:app:DataType');
            testCase.verifyError(@() open(X, y, TestY=1), 'patworks:app:TestSize');
            testCase.verifyError(@() open(X, y, Test=X(:, 1:3)), 'patworks:app:TestSize');
            testCase.verifyError(@() open(X, y, Test=X(1:2, :), TestY=1), 'patworks:app:TestSize');
            testCase.verifyError(@() open(X, y, Axis=1:3), 'patworks:app:AxisSize');
            testCase.verifyError(@() open(X, [y(1:end-1); NaN]), 'patworks:app:ResponseValues');
            testCase.verifyError(@() open(X(1:2, :), y(1:2)), 'patworks:app:TooFewSamples');
            testCase.verifyError(@() open(X, y, Recipe=patworks.preprocessing.SNV()), 'patworks:app:RecipeType');
            snv = patworks.Pipeline({patworks.preprocessing.SNV()});
            testCase.verifyError(@() open(X, y, Recipe=fit(snv, X)), 'patworks:app:FittedRecipe');
            withModel = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS()});
            testCase.verifyError(@() open(X, y, Recipe=withModel), 'patworks:app:RecipeHasModel');
            testCase.verifyError(@() open(X, y, Splits=struct('a', 1)), 'patworks:app:Splits');
            testCase.verifyError(@() open(X, y, Splits=struct('TrainIndices', 1:30, 'TestIndices', 31)), ...
                'patworks:app:Splits');
            testCase.verifyError(@() open(X, y, Estimator="Ridge"), 'patworks:app:UnknownModel');
            roles = repmat("calibration", 20, 1);
            roles(2) = "";
            testCase.verifyError(@() open(patworks.SpectralData(X, Y=y, ...
                Samples=table(roles, 'VariableNames', {'Role'}))), 'patworks:app:MissingRole');
            roles(:) = "test";
            testCase.verifyError(@() open(patworks.SpectralData(X, Y=y, ...
                Samples=table(roles, 'VariableNames', {'Role'}))), 'patworks:app:NoCalibration');
            testCase.verifyError(@() open(patworks.SpectralData(X)), 'patworks:app:NoResponse');

            app = testCase.launch(X, y, Axis=axisValues);
            testCase.verifyError(@() app.setSetting("Kernel", "rbf"), 'patworks:app:UnknownOption');
            testCase.verifyError(@() app.setSetting("Scale", "yes"), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setModel("Ridge"), 'patworks:app:UnknownModel');
            testCase.verifyError(@() app.setValue(2.5), 'patworks:app:NotInGrid');
            testCase.verifyError(@() app.setGrid(1.5, 4), 'patworks:app:Grid');
            testCase.verifyError(@() app.setGrid(4, 1), 'patworks:app:Grid');
            testCase.verifyError(@() app.setGrid(1, 80), 'patworks:app:Grid');
            app.setModel("LSSVM");
            testCase.verifyError(@() app.setGrid(-1, 2, 1), 'patworks:app:Grid');
            testCase.verifyError(@() app.setSetting("Kernel", "cubic"), 'patworks:app:OptionValue');
            app.setModel("KNN");
            testCase.verifyError(@() app.setSetting("Scale", [true false]), 'patworks:app:OptionValue');
            testCase.verifyEqual(app.ModelName, "KNN");
        end

        function holdoutSplitsHaveNoCrossValidatedPredictions(testCase)
            [X, ~, y] = exampleData();
            splits = patworks.modelSelection.makeSplits(20, Method="holdout", TestFraction=0.25);
            app = testCase.launch(X, y, Splits=splits);
            app.setGrid(1, 3);
            app.runCrossValidation();
            testCase.verifyNotEmpty(app.Curve);
            testCase.verifyTrue(isnan(app.Suggestions.VanDerVoet));
            testCase.verifySubstring(app.Suggestions.Note, "partition");
            testCase.verifySubstring(string(control(app, 'SuggestionTextVanDerVoet').Text), "partition");
            testCase.verifySubstring(app.Views.Predicted.InfoString, "Calibration: fitted, not CV");
            testCase.verifyFalse(app.Views.Predicted.Header.Shortened);

            % The statistics give the pooled error of the held-out
            % predictions, as the curve, and no longer ask for a run.
            label = control(app, 'Statistics');
            lines = splitlines(string(label.Text));
            testCase.verifyFalse(any(contains(lines, "run cross-validation")), string(label.Text));
            cv = app.result().CV;
            pooled = sqrt(mean((cv.PooledPredictions - cv.PooledTruth) .^ 2));
            isPooled = startsWith(lines, "RMSECV");
            testCase.assertEqual(nnz(isPooled), 1, string(label.Text));
            testCase.verifySubstring(lines(isPooled), " " + sprintf('%.4g', pooled) + " ");
            testCase.verifyTrue(endsWith(lines(isPooled), "(pooled, 5)"), lines(isPooled));
            % No wider than the lines already there: the label does not wrap.
            testCase.verifyLessThanOrEqual(strlength(lines(isPooled)), max(strlength(lines(~isPooled))));
            testCase.verifySubstring(string(label.Tooltip), "held-out predictions");
        end

        function testPredictionsAreKeptWithThePoint(testCase)
            % predict(Fitted, TEST) is computed when a value is first shown
            % and kept with its fit, also in the Restore.
            [data, ~] = beer();
            test = data.role("test");
            app = testCase.launch(data);   % shows value 2
            app.setValue(4);
            app.setGrid(1, 3);             % shows value 3
            app.runCrossValidation();      % value 1 is computed, not shown
            r = app.result();
            testCase.verifyEqual(r.TestPredicted, predict(r.Fitted, test));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), data));
            names = string(r.Restore.Fields.PointKeys);
            points = r.Restore.Fields.Points;
            testCase.assertNumElements(points, 4);
            for k = 1:numel(points)
                if endsWith(names(k), "|1")
                    testCase.verifyEmpty(points{k}.TestPredicted, 'Not shown: not predicted.');
                else
                    testCase.verifyEqual(points{k}.TestPredicted, predict(points{k}.Fitted, test), names(k));
                end
            end

            % A Restore from before the predictions were kept.
            older = r.Restore;
            older.Fields.Points = cellfun(@(p) rmfield(p, 'TestPredicted'), points, 'UniformOutput', false);
            again = testCase.launch(data, Restore=older);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(decisions(again.result()), decisions(r));

            % What is kept is what is shown: a planted value comes back.
            planted = r.Restore;
            at = find(endsWith(names, "|3"));
            testCase.assertNumElements(at, 1);
            planted.Fields.Points{at}.TestPredicted(:) = 99;
            marked = testCase.launch(data, Restore=planted);
            testCase.verifyEqual(marked.result().TestPredicted, repmat(99, test.NumSamples, 1));
        end

        function theMarkStaysOnItsOwnRows(testCase)
            % The marked row is a view of the rows it was made on: taken
            % back on the same inputs, dropped on others (row 5 is then
            % another sample).
            [data, ~] = beer();
            app = testCase.launch(data);
            app.highlightSample(5);
            restore = app.result().Restore;
            same = testCase.launch(data, Restore=restore);
            testCase.verifyEqual(same.Restored, "state+cache");
            testCase.verifyEqual(same.Highlighted, 5);
            other = testCase.launch(data.rows([1, 3:data.NumSamples]), Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.Highlighted, 0);
        end

        function useModelFiresCommittedAndPickWaits(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            app.setValue(3);
            testCase.verifyTrue(app.IsDirty);
            received = newCounter();
            listener = event.listener(app, 'Committed', @(~, e) bump(received, e.Result));
            testCase.addTeardown(@() delete(listener));
            press(control(app, 'Primary'));
            testCase.verifyEqual(counted(received), 1);
            testCase.verifyTrue(isequaln(received('last'), app.result()));
            testCase.verifyFalse(app.IsDirty);
            testCase.verifyEqual(app.Status, ...
                "Handed back the PLS model with NumComponents = 3. result(app) returns it.");

            previous = patworks.app.internal.AppWindow.pickHook(@(w) chooseAndCommit(w));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.Model.pick(data, Visible="off");
            testCase.verifyEqual(r.Model.Steps{end}.NumComponents, 4);
            patworks.app.internal.AppWindow.pickHook(@(w) close(w));
            testCase.verifyEqual(patworks.app.Model.pick(data, Visible="off"), []);
        end

        function pickAndScriptNamesStayTheCallers(testCase)
            % pick passes the name of Y on (YName); a data variable named
            % like a variable the script assigns is copied first.
            [X, ~, y] = exampleData();
            yRef = y;
            store = containers.Map();
            previous = patworks.app.internal.AppWindow.pickHook(@(w) storeCodeAndClose(w, store));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            patworks.app.Model.pick(X, yRef, Visible="off");
            testCase.verifySubstring(store('code'), "y = yRef(:);");
            app = testCase.launch(X, yRef, YName="reference");
            testCase.verifySubstring(app.generateCode(), "y = reference(:);");

            model = X;
            app = patworks.app.Model(model, yRef, Visible="off");   % not launch: inputname reads the names
            testCase.addTeardown(@() closeApp(app));
            app.setGrid(1, 2);
            app.runCrossValidation();
            code = app.generateCode();
            testCase.verifySubstring(code, "modelData = model;");
            testCase.verifyTrue(isequal(decisions(app.result()), runNamedModelScript(code, model, yRef)));
        end

        function theDefaultGridFollowsTheWidthAfterTheRecipe(testCase)
            % A selection recipe that keeps 4 variables caps the components
            % at 4, not at the 10 the raw width allows.
            d = patworks.datasets.load("beer");
            keep = false(1, d.NumVariables);
            keep(200:203) = true;
            recipe = patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=keep)});
            app = testCase.launch(d, Recipe=recipe);
            testCase.verifyEqual(app.Grid, 1:4);
            plain = testCase.launch(d);
            testCase.verifyEqual(plain.Grid, 1:10);
            % The catalogue reads the width after the recipe when it is given.
            context = struct('NumTrain', 30, 'NumVariables', 100, 'ModelVariables', 3);
            grid = patworks.app.internal.EstimatorCatalogue.lookup("PLS", "regression").Tuning.Grid(context);
            testCase.verifyEqual(grid.To, 3);
        end

        function twoParametersAreTunedOverEveryPair(testCase)
            % LS-SVM (rbf): Gamma × KernelScale. Every cell is crossValidate
            % of the Pipeline, refitted in every fold; the heatmap shows
            % the RMSECV, a click on a cell chooses the pair, and result()
            % is identical to the generated code.
            [data, cal] = beer();
            y = cal.Y(:, 1);
            app = testCase.launch(data, Estimator="LSSVM");
            % The default stays one parameter (KernelScale "auto").
            testCase.verifyFalse(app.Tuning2D);
            testCase.verifyEmpty(app.Grid2);
            testCase.verifyTrue(isnan(app.Value2));
            testCase.verifyEqual(app.TuningName2, "KernelScale");
            testCase.verifyFalse(contains(app.generateCode(), "KernelScale"));
            testCase.verifyEqual(string(control(app, 'Tuning2D').Visible), "on");
            testCase.verifyEqual(string(control(app, 'Grid2From').Parent.Visible), "off");

            app.setTuning2D(true);
            testCase.verifyTrue(app.Tuning2D);
            % One decade either side of sqrt(p), in quarter decades, 9 values.
            centre = round(log10(cal.NumVariables)) / 2;
            testCase.verifyEqual(app.Grid2, logspace(centre - 1, centre + 1, 9));
            testCase.verifyEqual(app.Value2, app.Grid2(5));
            testCase.verifyEqual(app.Timings.Action(end), "2-D tuning: Gamma × KernelScale");
            testCase.verifyEqual(string(control(app, 'TuningCells').Visible), "on");
            testCase.verifyEqual(string(control(app, 'CurvePrompt').Visible), "on");
            testCase.verifySubstring(string(control(app, 'CurvePrompt').String), "117 pairs of Gamma and KernelScale");

            app.setGrid(-1, 1, 3);
            app.setGrid2(0.5, 1.5, 2);
            testCase.verifyEqual(app.Grid2, logspace(0.5, 1.5, 2));
            progress = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(progress);
            app.runCrossValidation();
            testCase.verifyEqual(counted(progress), 6);
            testCase.verifyTrue(startsWith(app.Status, "Cross-validated 6 pairs of Gamma and KernelScale"));

            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            curve = app.Curve;
            testCase.verifyEqual(curve.Properties.VariableNames, ...
                {'Gamma', 'KernelScale', 'RMSECV', 'RMSEC', 'FoldRMSE'});
            gammas = logspace(-1, 1, 3);
            scales = logspace(0.5, 1.5, 2);
            testCase.verifyEqual(curve.Gamma, repmat(gammas(:), 2, 1));
            testCase.verifyEqual(curve.KernelScale, repelem(scales(:), 3));
            for k = [1 5]
                model = patworks.Pipeline({patworks.regression.LSSVM(Gamma=curve.Gamma(k), ...
                    KernelScale=curve.KernelScale(k), Kernel="rbf", Scale=true)});
                cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
                testCase.verifyEqual(curve.RMSECV(k), cv.Score);
                testCase.verifyEqual(curve.FoldRMSE(k, :), cv.FoldScores.');
                testCase.verifyEqual(curve.RMSEC(k), patworks.metrics.rmse(y, predict(fit(model, cal, y), cal)));
            end

            % The heatmap: the second value up, the first across; the
            % chosen pair framed, the lowest marked, a colour bar.
            cells = control(app, 'TuningCells');
            testCase.verifyEqual(cells.CData, reshape(curve.RMSECV, 3, 2).');
            testCase.verifyEqual(string(control(app, 'CurvePrompt').Visible), "off");
            testCase.verifyNotEmpty(control(app, 'TuningColorbar'));
            testCase.verifyNumElements(control(app, 'TuningCellText'), 6);
            testCase.verifyEqual(string(app.Axes.Curve.Legend.String), ["Chosen" "Lowest RMSECV"]);
            % A click on the legend entry hides the frame it stands for.
            app.Heatmap.ChosenKey.Visible = 'off';
            testCase.verifyEqual(string({app.Heatmap.Chosen.Visible, app.Heatmap.ChosenHalo.Visible}), ["off" "off"]);
            app.Heatmap.ChosenKey.Visible = 'on';
            testCase.verifyEqual(string(app.Axes.Curve.Legend.PlotChildren(1).Marker), "square");   % a frame, not a dash
            testCase.verifyEqual(string(app.Axes.Curve.Legend.Location), "northoutside");
            testCase.verifyEqual(string(app.Axes.Curve.YLabel.String), "Kernel scale s");
            [~, best] = min(curve.RMSECV);
            s = app.Suggestions;
            testCase.verifyEqual([s.Lowest, s.Lowest2], [curve.Gamma(best), curve.KernelScale(best)]);
            testCase.verifyTrue(isnan(s.VanDerVoet));
            lowest = control(app, 'LowestCell');
            % In the upper left corner of its cell: the cells show their values.
            testCase.verifyEqual([lowest.XData, lowest.YData], ...
                [mod(best - 1, 3) + 1 - 0.35, ceil(best / 3) + 0.3], AbsTol=1e-12);

            % A click on a cell chooses it; a drag (a pan) does not.
            app.Heatmap.simulateClick([3.2 0.9]);
            testCase.verifyEqual([app.Value, app.Value2], [gammas(3), scales(1)]);
            chosen = control(app, 'ChosenCell');
            testCase.verifyEqual(mean(chosen.XData(1:4)), 3);
            testCase.verifyEqual(mean(chosen.YData(1:4)), 1);
            app.Heatmap.simulateClick([1 2], Moved=true);
            testCase.verifyEqual([app.Value, app.Value2], [gammas(3), scales(1)]);
            key(app, 'uparrow');   % the second value
            testCase.verifyEqual([app.Value, app.Value2], [gammas(3), scales(2)]);
            key(app, 'leftarrow');   % the first value
            testCase.verifyEqual([app.Value, app.Value2], [gammas(2), scales(2)]);
            testCase.verifySubstring(app.Headers.Curve.Info, "at 1 × 31.62");
            % Two KernelScale values: the lowest pair is on an edge of that
            % grid, and the info line says so (the best may lie beyond it).
            ends = ["KernelScale low", "KernelScale high"];
            edge = ends(ceil(best / 3));
            if mod(best - 1, 3) == 0
                edge = "Gamma low, " + edge;
            elseif mod(best - 1, 3) == 2
                edge = "Gamma high, " + edge;
            end
            testCase.verifySubstring(app.Headers.Curve.Info, " · lowest on the edge: " + edge);
            testCase.verifyEqual(app.Views.Predicted.TitleString, "Predicted vs reference · 1 × 31.62");

            % result() is a lookup and identical to the generated code.
            r = app.result();
            model = patworks.Pipeline({patworks.regression.LSSVM(Gamma=gammas(2), KernelScale=scales(2), ...
                Kernel="rbf", Scale=true)});
            testCase.verifyEqual(r.Model, model);
            testCase.verifyTrue(isequal(r.CV, patworks.modelSelection.crossValidate(model, cal, y, ...
                Splits=splits, Scoring="rmse", NJobs=1)));
            code = app.generateCode();
            testCase.verifySubstring(code, "makeModel = @(value, value2)");
            testCase.verifySubstring(code, "grid2 = logspace(0.5, 1.5, 2);   % KernelScale");
            testCase.verifySubstring(code, "model = makeModel(grid(2), grid2(2));");
            testCase.verifyEqual(decisions(r), runScript(code, data));
            app.useSuggestion("lowest");
            testCase.verifyEqual([app.Value, app.Value2], [curve.Gamma(best), curve.KernelScale(best)]);

            % A double-click only shows every cell again. Its first click
            % arrives as a click and picks; the second press ("open")
            % withdraws that pick: the pair, the undo history and the
            % unsaved mark are as before.
            app.commit();
            other = [mod(best, 3) + 1, 1];   % a cell other than the chosen one
            before = {app.Value, app.Value2, app.IsDirty, app.CanUndo, app.CanRedo, ...
                string(control(app, 'Undo').Tooltip), string(control(app, 'Redo').Tooltip)};
            testCase.verifyFalse(app.IsDirty);
            app.Axes.Curve.XLim = [1 2];   % zoomed in
            app.Heatmap.simulateClick(other);
            testCase.verifyEqual(app.Value, gammas(other(1)), 'The first click alone picks.');
            app.Heatmap.simulateClick(other, Kind="open");
            after = {app.Value, app.Value2, app.IsDirty, app.CanUndo, app.CanRedo, ...
                string(control(app, 'Undo').Tooltip), string(control(app, 'Redo').Tooltip)};
            testCase.verifyEqual(after, before);
            testCase.verifyEqual(app.result().Model, patworks.Pipeline({patworks.regression.LSSVM( ...
                Gamma=curve.Gamma(best), KernelScale=curve.KernelScale(best), Kernel="rbf", Scale=true)}));
            testCase.verifyEqual(app.Axes.Curve.XLim, [0.5 3.5]);
            testCase.verifyEqual(app.Axes.Curve.YLim, [0.5 2.5]);
            % A double-click whose first click was a pan withdraws nothing.
            app.Heatmap.simulateClick(other);
            app.Heatmap.simulateClick([1 1], Moved=true);
            app.Heatmap.simulateClick([1 1], Kind="open");
            testCase.verifyEqual(app.Value, gammas(other(1)));
            testCase.verifyTrue(app.IsDirty);
            app.undo();

            % Restore reopens the pair and its runs without computing again.
            again = testCase.launch(data, Restore=app.result().Restore);
            testCase.verifyTrue(again.Tuning2D);
            testCase.verifyEqual(again.Curve, curve);
            testCase.verifyEqual([again.Value, again.Value2], [app.Value, app.Value2]);

            % A linear kernel has no kernel scale: 2-D tuning goes off, undo brings it back.
            app.setSetting("Kernel", "linear");
            testCase.verifyFalse(app.Tuning2D);
            testCase.verifyEqual(app.Timings.Action(end), "LSSVM Kernel → linear (2-D tuning off)");
            testCase.verifyEqual(string(control(app, 'Tuning2D').Enable), "off");
            testCase.verifyEmpty(control(app, 'TuningCells'));
            testCase.verifyEmpty(control(app, 'TuningColorbar'));
            testCase.verifyEqual(string(app.Axes.Curve.Legend.String(1)), "RMSECV");
            testCase.verifyError(@() app.setTuning2D(true), 'patworks:app:NoTuning2D');
            app.undo();
            testCase.verifyTrue(app.Tuning2D);
            testCase.verifyEqual(app.Curve, curve);

            % The checkbox and the second grid's controls call the methods.
            testCase.change(app, 'Grid2Count', 3);
            testCase.verifyEqual(app.Grid2, logspace(0.5, 1.5, 3));
            testCase.change(app, 'Tuning2D', false);
            testCase.verifyFalse(app.Tuning2D);
            testCase.verifyEqual(app.Value, curve.Gamma(best));   % the first value stays
            testCase.verifyError(@() app.setValue(1, 10), 'patworks:app:NoTuning2D');
            testCase.verifyError(@() app.setGrid2(0, 1), 'patworks:app:NoTuning2D');
            testCase.change(app, 'Tuning2D', true);
            testCase.verifyError(@() app.setValue(1, 1e5), 'patworks:app:NotInGrid');
            testCase.verifyError(@() app.setGrid2(1, 0), 'patworks:app:Grid');
            testCase.verifyError(@() app.setGrid2(0, 1, 1), 'patworks:app:Grid');
            app.setModel("PLS");
            testCase.verifyFalse(app.Tuning2D);
            testCase.verifyEqual(string(control(app, 'Tuning2D').Visible), "off");
            testCase.verifyError(@() app.setTuning2D(true), 'patworks:app:NoTuning2D');
        end

        function theHiddenHeatmapTakesNoPartInTheCurveLimits(testCase)
            % Reset view fits the CV curve to its own lines: on PLS (2-D
            % never on) and on LS-SVM after 2-D tuning was on and off,
            % there are no heatmap cells in the axes, and the heatmap's
            % marks (NaN) leave the limits as they are without them.
            [data, ~] = beer();
            app = testCase.launch(data);
            app.runCrossValidation();
            testCase.verifyEmpty(findall(app.Axes.Curve, 'Type', 'image'));
            [shown, alone] = curveLimits(app);
            testCase.verifyEqual(shown, alone, RelTol=1e-12);

            lssvm = testCase.launch(data, Estimator="LSSVM");
            lssvm.setGrid(-1, 1, 3);
            lssvm.setTuning2D(true);
            lssvm.setGrid2(0.5, 1.5, 2);
            lssvm.runCrossValidation();
            testCase.verifyNumElements(findall(lssvm.Axes.Curve, 'Type', 'image'), 1);
            lssvm.setTuning2D(false);
            testCase.verifyEmpty(findall(lssvm.Axes.Curve, 'Type', 'image'));
            testCase.verifyEmpty(control(lssvm, 'TuningColorbar'));
            lssvm.runCrossValidation();
            [shown, alone] = curveLimits(lssvm);
            testCase.verifyEqual(shown, alone, RelTol=1e-12);
        end

        function catalogueDescriptorsAreComplete(testCase)
            C = patworks.app.internal.EstimatorCatalogue;
            context = struct('NumTrain', 30, 'NumVariables', 100);
            for entry = C.entries("regression")
                grid = entry.Tuning.Grid(context);
                values = C.gridValues(grid);
                testCase.verifyGreaterThan(numel(values), 1, entry.Name);
                testCase.verifyEqual(eval(C.gridText(grid)), values, entry.Name);
                settings = C.defaults(entry);
                model = C.build(entry, values(1), settings);
                testCase.verifyClass(model, entry.Class);
                code = C.constructorText(entry, C.literal(values(1)), settings);
                testCase.verifyEqual(eval(code), model, entry.Name);
                testCase.verifyEqual(entry.Task, "regression", entry.Name);
                testCase.verifyEqual(entry.Kind, "values", entry.Name);
                testCase.verifyTrue(ismember("residuals", entry.Diagnostics), entry.Name);
                testCase.verifyTrue(all(ismember(entry.Diagnostics, ["residuals" "misclassified" ...
                    "leverage" "qresiduals" "cooks" "contributions" "lvPath" "innerRelations" ...
                    "scores" "loadings" "coefficients" "alphas" "neighbors" "importance" "shapley"])), entry.Name);
            end
            % A second tuning parameter only where it acts (LS-SVM rbf).
            lssvm = C.lookup("LSSVM", "regression");
            testCase.verifyEqual(lssvm.Tuning2.Name, "KernelScale");
            testCase.verifyTrue(C.hasTuning2(lssvm, C.defaults(lssvm)));
            testCase.verifyFalse(C.hasTuning2(lssvm, struct('Kernel', "linear", 'Scale', true)));
            testCase.verifyFalse(C.hasTuning2(C.lookup("PLS", "regression"), struct('Scale', false)));
            testCase.verifyEqual(eval(C.constructorText(lssvm, "10", C.defaults(lssvm), "3")), ...
                C.build(lssvm, 10, C.defaults(lssvm), 3));
            testCase.verifyEqual(C.build(lssvm, 10, C.defaults(lssvm), NaN), C.build(lssvm, 10, C.defaults(lssvm)));
            grid2 = lssvm.Tuning2.Grid(struct('NumTrain', 30, 'NumVariables', 100));
            testCase.verifyEqual(C.gridValues(grid2), logspace(0, 2, 9));
            % One catalogue for both windows: the same descriptor fields,
            % and a name may exist in both tasks (KNN).
            testCase.verifyEqual(fieldnames(C.entries("regression")), fieldnames(C.entries("classification")));
            testCase.verifyEqual(C.lookup("KNN", "regression").Class, "patworks.regression.KNN");
            testCase.verifyEqual(C.lookup("KNN", "classification").Class, "patworks.classification.KNN");
            testCase.verifyTrue(ismember("contributions", C.lookup("PLS", "regression").Diagnostics));
            testCase.verifyFalse(ismember("leverage", C.lookup("LSSVM", "regression").Diagnostics));
            testCase.verifyError(@() C.lookup("nope", "regression"), 'patworks:app:UnknownModel');
            testCase.verifyEqual(C.literal(0.1), "0.1");
            testCase.verifyEqual(C.literal(1/3), "0.33333333333333331");
            testCase.verifyEqual(C.literal(true), "true");
            testCase.verifyEqual(C.literal('a'), """a""");
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Model(varargin{:}, Visible="off");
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

function [data, cal] = beer()
    data = patworks.datasets.load("beer");
    cal = data.role("calibration");
end

function [X, axisValues, y] = exampleData()
    % Twenty smooth spectra whose band heights follow y; no random numbers.
    axisValues = linspace(1100, 2300, 61);
    sample = (1:20).';
    y = 1 + 0.25 * sample + 0.1 * sin(sample);
    X = y .* exp(-((axisValues - 1500) / 120) .^ 2) + ...
        (0.5 + 0.3 * cos(sample)) .* exp(-((axisValues - 1900) / 80) .^ 2) + ...
        0.02 * sample + 1e-3 * sin(3 * sample) .* (axisValues - 1100) / 1200;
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

function out = runScript(code, data, inputs)
    % Run generated code on the named inputs; return what it makes in the shape of result().
    arguments
        code
        data = []
        inputs.cal = []
        inputs.spectra = []
        inputs.Xcal = []
        inputs.ycal = []
        inputs.axisValues = []
        inputs.Xtest = []
        inputs.recipe = []
        inputs.splits = []
    end
    cal = inputs.cal; %#ok<NASGU>
    spectra = inputs.spectra; %#ok<NASGU>
    Xcal = inputs.Xcal; %#ok<NASGU>
    ycal = inputs.ycal; %#ok<NASGU>
    axisValues = inputs.axisValues; %#ok<NASGU>
    Xtest = inputs.Xtest; %#ok<NASGU>
    recipe = inputs.recipe; %#ok<NASGU>
    splits = inputs.splits;
    response = [];
    cvOptions = [];
    model = [];
    fitted = [];
    cv = [];
    curve = [];
    testPredicted = [];
    eval(code);
    out = struct('Model', model, 'Fitted', fitted, 'CV', cv, 'Curve', curve, 'TestPredicted', testPredicted, ...
        'Response', response, 'Splits', {splits}, 'CVOptions', cvOptions);
end

function storeCodeAndClose(app, store)
    store('code') = app.generateCode();
    close(app);
end

function out = runNamedModelScript(code, model, yRef) %#ok<INUSD> both are read by the code
    [splits, response, cvOptions] = deal([]);
    fitted = [];
    cv = [];
    curve = [];
    testPredicted = [];
    eval(code);
    out = struct('Model', model, 'Fitted', fitted, 'CV', cv, 'Curve', curve, 'TestPredicted', testPredicted, ...
        'Response', response, 'Splits', {splits}, 'CVOptions', cvOptions);
end

function [shown, alone] = curveLimits(app)
    % SHOWN: the y limits Reset view gives the CV curve; ALONE: those it
    % gives once every heatmap object is gone from the axes, the curve's
    % own lines alone in the same axes (the padding of automatic limits
    % depends on the axes' size, so other axes would not do). Deletes the
    % heatmap's objects: call last.
    app.resetView();
    shown = app.Axes.Curve.YLim;
    delete(findall(app.Axes.Curve, 'Tag', 'TuningCells', '-or', 'Tag', 'ChosenCell', ...
        '-or', 'Tag', 'ChosenCellHalo', '-or', 'Tag', 'LowestCell'));
    app.resetView();
    alone = app.Axes.Curve.YLim;
end

function value = decisions(r)
    % A window's result without Restore (how to reopen the window): the
    % fields the generated code reproduces.
    value = rmfield(r, 'Restore');
end
