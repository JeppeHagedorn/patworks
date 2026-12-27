classdef AppCompareTest < matlab.unittest.TestCase
    %AppCompareTest - The compare window cross-validates recipes × models on the same splits
    %   The window is driven through its methods, its controls' callbacks
    %   and its key handler with a hidden window. Its numbers are compared
    %   with the public API called directly (crossValidate, fit, rmse),
    %   result() with eval(generateCode()) (isequal), and its selection is
    %   accepted by patworks.app.WorkflowState as a Model result.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensTheBundledBeerDataWithNothingChosen(testCase)
            app = patworks.app.Compare(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Compare");
            testCase.verifyEqual(app.RecipeNames, ["None" "SNV" "MSC" "SG 1st deriv." "SNV + SG 1st deriv."]);
            testCase.verifyEqual(app.Estimators, "PLS");
            testCase.verifyEqual(app.NumCandidates, 5);
            testCase.verifyEmpty(app.Selected);
            board = app.Leaderboard;
            testCase.verifyEqual(height(board), 5);
            testCase.verifyTrue(all(board.Status == "not run"));
            testCase.verifyTrue(all(isnan(board.Rank)));
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use candidate");
            testCase.verifyEqual(string(control(app, 'CurvesPrompt').Visible), "on");
            testCase.verifyEqual(control(app, 'CurvesPrompt').BackgroundColor, [1 1 1]);   % covers the grid lines
            testCase.verifyEqual(size(control(app, 'Leaderboard').Data), [5 10]);
            r = app.result();
            testCase.verifyEmpty(r.Model);
            testCase.verifyEmpty(r.Fitted);
            testCase.verifyEmpty(r.CV);
            testCase.verifyEqual(r.CVOptions, struct('Scoring', "rmse", 'NJobs', 1, 'Seed', 2300));
            testCase.verifyError(@() app.commit(), 'patworks:app:NoCandidate');
            testCase.verifySubstring(app.generateCode(), "data = patworks.datasets.load(""beer"");");
            [recipes, code] = patworks.app.Compare.defaultRecipes();
            for k = 1:numel(recipes)
                testCase.verifyEqual(eval(code(k)), recipes{k});
            end
            testCase.verifyEqual(patworks.app.Compare.catalogue(), patworks.app.Model.catalogue());
        end

        function crossValidationMatchesThePublicApi(testCase)
            [data, cal] = beer();
            app = testCase.launch(data);
            app.setGrid("PLS", 1, 3);
            app.runCrossValidation();
            board = app.Leaderboard;
            testCase.verifyEqual(board.Rank, (1:5).');
            testCase.verifyTrue(issorted(board.RMSECV));
            y = cal.Y(:, 1);
            splits = patworks.modelSelection.makeSplits(40, Method="venetian", NumFolds=5);
            snv = patworks.preprocessing.SNV();
            rmsecv = zeros(1, 3);
            for k = 1:3
                model = patworks.Pipeline({snv, patworks.regression.PLS(NumComponents=k, Scale=false)});
                cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=splits, Scoring="rmse", NJobs=1);
                rmsecv(k) = cv.Score;
            end
            [best, at] = min(rmsecv);
            row = board(board.Recipe == "SNV", :);
            testCase.verifyEqual(row.Value, at);
            testCase.verifyEqual(row.NumComponents, at);
            testCase.verifyEqual(row.RMSECV, best, RelTol=1e-12);
            testCase.verifyEqual(row.Status, "done");
            app.selectCandidate("SNV", "PLS");
            r = app.result();
            testCase.verifyEqual(r.Curve.RMSECV.', rmsecv, RelTol=1e-12);
            model = patworks.Pipeline({snv, patworks.regression.PLS(NumComponents=at, Scale=false)});
            testCase.verifyEqual(r.Model, model);
            testCase.verifyEqual(r.Recipe, patworks.Pipeline({snv}));
            testCase.verifyEqual(r.RecipeName, "SNV");
            p = r.CV.OutOfFoldPredictions;
            testCase.verifyEqual(row.BiasCV, mean(p - y), AbsTol=1e-12);
            testCase.verifyEqual(row.R2CV, 1 - sum((y - p) .^ 2) / sum((y - mean(y)) .^ 2), AbsTol=1e-12);
            testCase.verifyEqual(r.TestPredicted, predict(fit(model, cal, y), data.role("test")), AbsTol=1e-10);
            % RPDCV = SD of the references / RMSECV of the same rows, for
            % every candidate (all scored on the 40 calibration rows).
            testCase.verifyEqual(board.ReferenceSD, repmat(std(y), 5, 1), RelTol=1e-12);
            testCase.verifyEqual(board.RPDCV, std(y) ./ board.RMSECV, RelTol=1e-10);
            shown = control(app, 'Leaderboard');
            testCase.verifyEqual(string(shown.ColumnName{9}), "RPDCV (SD/RMSE)");
            testCase.verifyEqual(string(shown.Data(:, 9)), string(compose("%.4g", board.RPDCV)));
            testCase.verifyEqual(string(shown.Data(:, 4)), board.NumComponents + " LV");
            header = patworks.internal.csvReadyTable(board).Properties.VariableNames;
            testCase.verifyTrue(ismember('RPDCV (SD/RMSE)', header));
            text = string(control(app, 'Statistics').Text);
            yTest = data.role("test").Y(:, 1);
            calError = predict(fit(model, cal, y), cal) - y;
            testCase.verifySubstring(text, "RPDC " + sprintf('%.4g', std(y) / sqrt(mean(calError .^ 2))));
            testCase.verifySubstring(text, "RPDCV " + sprintf('%.4g', row.RPDCV) + " (CV, 40)");
            testCase.verifySubstring(text, "RPDP " + sprintf('%.4g', ...
                std(yTest) / sqrt(mean((r.TestPredicted - yTest) .^ 2))) + " (test, 20)");
            testCase.verifySubstring(text, "RPD = SD/RMSE");
            % The selected candidate is the thick curve; every recipe has one.
            curves = findall(app.Axes.Curves, 'Tag', 'CandidateCurve');
            testCase.verifyNumElements(curves, 5);
            widths = arrayfun(@(h) h.LineWidth, curves);
            testCase.verifyEqual(nnz(widths > 2), 1);
            testCase.verifyEqual(string(curves(widths > 2).UserData), "SNV");
            testCase.verifyEqual(string(control(app, 'CurvesPrompt').Visible), "off");
        end

        function resultIsIdenticalToTheGeneratedCode(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            app.setGrid("PLS", 1, 3);
            app.runCrossValidation();
            app.selectRow(2);
            code = app.generateCode();
            testCase.verifySubstring(code, "recipes = { ...");
            testCase.verifyEqual(decisions(app.result()), runScript(code, data=data));
            app.setRule("vanDerVoet");
            testCase.verifyTrue(all(app.Leaderboard.Rule == "vanDerVoet"));
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), data=data));

            % A matrix with an axis, test rows, given recipes (one with an
            % axis-unit step, one none), two models and given splits.
            [X, axisValues, y] = exampleData();
            recipes = {[], patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.RangeSelector(Start=1200, End=2200)})};
            splits = patworks.modelSelection.makeSplits(16, Method="venetian", NumFolds=4);
            Xcal = X(1:16, :);
            ycal = y(1:16);
            matrix = testCase.launch(Xcal, ycal, Axis=axisValues, Test=X(17:20, :), TestY=y(17:20), ...
                Recipes=recipes, Estimators=["PCR" "PLS"], Splits=splits);
            testCase.verifyEqual(matrix.Estimators, ["PLS" "PCR"]);
            testCase.verifyEqual(matrix.RecipeNames, ["None" "SNV + RangeSelector"]);
            matrix.setGrid("PLS", 1, 3);
            matrix.setGrid("PCR", 1, 2);
            matrix.runCrossValidation();
            matrix.selectCandidate(2, "PCR");
            board = matrix.Leaderboard;
            unit = repmat(" LV", height(board), 1);
            unit(board.Model == "PCR") = " PC";   % the components of a PCA
            testCase.verifyEqual(string(control(matrix, 'Leaderboard').Data(:, 4)), board.NumComponents + unit);
            code = matrix.generateCode();
            testCase.verifySubstring(code, "Metadata=context");
            testCase.verifySubstring(code, "y = ycal(:);");
            testCase.verifyFalse(contains(code, "makeSplits"));
            r = matrix.result();
            testCase.verifyEqual(decisions(r), runScript(code, Xcal=Xcal, ycal=ycal, axisValues=axisValues, ...
                Xtest=X(17:20, :), recipes=recipes, splits=splits));
            testCase.verifyEqual(r.Model.Steps(1:2), recipes{2}.Steps);
            testCase.verifyEqual(height(r.Leaderboard), 4);

            % Before a run: no candidate in the code, nothing selected.
            fresh = testCase.launch(X, y);
            code = fresh.generateCode();
            testCase.verifySubstring(code, "for c = [] ");
            testCase.verifyEqual(decisions(fresh.result()), runScript(code, Xcal=X, ycal=y));
        end

        function aCandidateThatFailsIsMarkedAndLeftOut(testCase)
            % Eleven variables: a derivative window of 15 cannot work.
            [X, ~, y] = exampleData();
            X = X(:, 1:11);
            recipes = {patworks.Pipeline({patworks.preprocessing.SNV()}), ...
                patworks.Pipeline({patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1, ...
                PaddingMode="interp")})};
            app = testCase.launch(X, y, Recipes=recipes);
            app.setGrid("PLS", 1, 2);
            app.runCrossValidation();
            board = app.Leaderboard;
            testCase.verifyEqual(board.Status, ["done"; "failed"]);
            testCase.verifySubstring(app.Status, "1 candidate(s) failed");
            testCase.verifyError(@() app.selectCandidate(2, "PLS"), 'patworks:app:NotRun');
            app.selectRow(1);
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), Xcal=X, ycal=y, ...
                recipes=recipes));
            counter = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(counter);
            app.runCrossValidation();   % the failed candidate is not run again
            testCase.verifyEqual(counted(counter), 0);
        end

        function restoreReusesTheRuns(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            app.setGrid("PLS", 1, 3);
            app.runCrossValidation();
            app.selectRow(1);
            r = app.result();
            again = testCase.launch(data, Restore=r.Restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Leaderboard, r.Leaderboard);
            testCase.verifyEqual(again.Selected, app.Selected);
            counter = newCounter();
            again.ProgressFcn = @(~, ~, ~) bump(counter);
            again.runCrossValidation();
            testCase.verifyEqual(counted(counter), 0, 'Nothing is cross-validated again.');
            testCase.verifyTrue(startsWith(again.Status, "Already cross-validated"));
            testCase.verifyEqual(decisions(again.result()), decisions(r));
            % Other inputs: the decisions only, the runs computed again.
            other = testCase.launch(data, Response=1, Restore=r.Restore, Splits=r.Splits(1:4));
            testCase.verifyEqual(other.Restored, "no");
            testCase.verifyEmpty(other.Selected);
        end

        function leaderboardHeadersFitTheirColumns(testCase)
            % Headers are bold 12 px. In the gallery renders a header with
            % 10.7 px to spare was cut ("RMSE…") and one with 14.9 px was
            % not; "RPDCV (SD/RMSE)" must show its denominator. At 1024 px
            % the table is 650 px wide: Recipe must hold the longest
            % default name (98 px), Status "done (min)" (53 px).
            app = testCase.launch(beer());
            shown = control(app, 'Leaderboard');
            fixed = find(cellfun(@isnumeric, shown.ColumnWidth));
            testCase.verifyNumElements(fixed, 8);
            for k = reshape(fixed, 1, [])
                header = string(shown.ColumnName{k});
                testCase.verifyGreaterThanOrEqual(shown.ColumnWidth{k}, boldWidth(header) + 14.9, header);
            end
            left = 650 - sum([shown.ColumnWidth{fixed}]);
            shares = str2double(erase(string(shown.ColumnWidth([2 10])), "x"));
            testCase.verifyGreaterThanOrEqual(left * shares(1) / sum(shares), 98 + 14.9);
            testCase.verifyGreaterThanOrEqual(left * shares(2) / sum(shares), 53 + 10);
        end

        function rpdOfRepeatedSplitsUsesTheScoredPairs(testCase)
            % These splits score 15 rows twice and 5 once
            % (35 pairs): RPDCV uses the pairs RMSECV uses, as the code does.
            [X, ~, y] = exampleData();
            first = patworks.modelSelection.makeSplits(20, Method="venetian", NumFolds=4);
            second = patworks.modelSelection.makeSplits(20, Method="contiguous", NumFolds=4);
            splits = [reshape(first, 1, []), reshape(second(1:3), 1, [])];
            app = testCase.launch(X, y, Splits=splits, ...
                Recipes={[], patworks.Pipeline({patworks.preprocessing.SNV()})});
            app.setGrid("PLS", 1, 2);
            app.runCrossValidation();
            app.selectRow(1);
            r = app.result();
            testCase.verifyEqual(r.Leaderboard.RPDCV(1), std(r.CV.PooledTruth) / r.Leaderboard.RMSECV(1), ...
                RelTol=1e-10);
            testCase.verifyEqual(r.Leaderboard.ReferenceSD, repmat(std(r.CV.PooledTruth), 2, 1), RelTol=1e-12);
            testCase.verifySubstring(string(control(app, 'Statistics').Text), ...
                "(CV, " + numel(r.CV.PooledTruth) + ")");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), Xcal=X, ycal=y, ...
                recipes={[], patworks.Pipeline({patworks.preprocessing.SNV()})}, splits=splits));
        end

        function aRestoreFromBeforeRPDStillOpens(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            app.setGrid("PLS", 1, 2);
            app.runCrossValidation();
            app.selectRow(1);
            r = app.result();
            old = r.Restore;
            old.Fields.Summaries = cellfun(@(s) rmfield(s, {'ReferenceSD', 'RPDCV', 'NumPairs'}), ...
                old.Fields.Summaries, 'UniformOutput', false);
            again = testCase.launch(data, Restore=old);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(decisions(again.result()), decisions(r));
        end

        function cancellingKeepsWhatWasComputed(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            app.setGrid("PLS", 1, 3);
            refused = newCounter();
            app.ProgressFcn = @(w, k, ~) cancelAfterTwo(w, k, refused);
            app.runCrossValidation();
            testCase.verifyTrue(startsWith(app.Status, "Cancelled: 2 of 15 values"), app.Status);
            testCase.verifyEqual(counted(refused), 1, 'Changes are refused while a run is in progress.');
            testCase.verifyTrue(all(app.Leaderboard.Status == "not run"));
            testCase.verifyEqual(string(control(app, 'Leaderboard').Data{1, 10}), "2 of 3");
            counter = newCounter();
            app.ProgressFcn = @(~, ~, ~) bump(counter);
            app.runCrossValidation();
            testCase.verifyEqual(counted(counter), 13);
            testCase.verifyTrue(all(app.Leaderboard.Status == "done"));
            % Esc during a run cancels it as the Cancel button does.
            app.setGrid("PLS", 1, 4);
            app.ProgressFcn = @(w, k, ~) pressEscapeAt(w, k, 1);
            app.runCrossValidation();
            testCase.verifyTrue(startsWith(app.Status, "Cancelled: 1 of 5 values"), app.Status);
            testCase.verifyFalse(app.IsRunning);
        end

        function curvesLegendIsOneObjectInThePlot(testCase)
            % The CV-curve legend is made once and its entries swapped in
            % place on every redraw, inside the plot at the top right in
            % two columns, with headroom above the curves (1.4 x).
            [data, ~] = beer();
            app = testCase.launch(data);
            legendShown = app.Axes.Curves.Legend;
            testCase.verifyNotEmpty(legendShown);
            testCase.verifyEqual(string(legendShown.Visible), "off", 'Nothing run yet: the prompt shows.');
            app.setGrid("PLS", 1, 3);
            app.runCrossValidation();
            app.selectCandidate("SNV", "PLS");
            testCase.verifySameHandle(app.Axes.Curves.Legend, legendShown);
            testCase.verifyEqual(string(legendShown.Visible), "on");
            testCase.verifyEqual(string(legendShown.Location), "northeast");
            testCase.verifyEqual(legendShown.NumColumns, 2);
            testCase.verifyEqual(string(legendShown.String), ...
                [app.RecipeNames(1:2), "RMSEC", app.RecipeNames(3:end), "Chosen value"]);
            testCase.verifyTrue(all(isvalid(legendShown.PlotChildren)));
            app.selectCandidate("MSC", "PLS");
            testCase.verifySameHandle(app.Axes.Curves.Legend, legendShown);
            testCase.verifyNumElements(findall(app.Axes.Curves, 'Tag', 'CandidateCurve'), 5, ...
                'The curves of the last draw are deleted.');
            testCase.verifyTrue(all(isvalid(legendShown.PlotChildren)));
            drawn = findall(app.Axes.Curves, 'Tag', 'CandidateCurve');
            highest = max(arrayfun(@(h) max(h.YData), drawn));
            testCase.verifyGreaterThanOrEqual(app.Axes.Curves.YLim(2), 1.4 * highest * (1 - 1e-12));
            testCase.verifyLessThan(app.Axes.Curves.YLim(2), 1.75 * highest, 'Less headroom than before.');
        end

        function helpAndNavigationFollowTheSharedWindow(testCase)
            % As every app window: the help overlay is built when first
            % shown, and MATLAB's toolbar and interactions are put on the
            % plots at the first idle moment after the first frame.
            app = testCase.launch(beer());
            testCase.verifyEmpty(findall(app.Figure, 'Tag', 'HelpPanel'), 'Not built before it is shown.');
            waited = tic;
            while app.NavigationPending && toc(waited) < 20
                drawnow;
                pause(0.02);
            end
            testCase.verifyFalse(app.NavigationPending, 'Navigation applied after the first frame.');
            testCase.verifyFalse(isappdata(app.Figure, 'PATworksNavigationDeferred'));
            testCase.verifyEqual(string(app.Axes.Curves.Toolbar.Visible), "on");
            % Nothing run: a prompt stands in for the predicted plot, and
            % no toolbar button floats above it.
            testCase.verifyEqual(string(app.Axes.Predicted.Visible), "off");
            testCase.verifyEqual(string(app.Axes.Predicted.Toolbar.Visible), "off");
            app.showHelp(true);
            testCase.verifyNotEmpty(findall(app.Figure, 'Tag', 'HelpPanel'));
            app.showHelp(false);
        end

        function theWorkflowStateAcceptsTheSelection(testCase)
            % The coordinator's hand-off: the recipe stage, then the model stage.
            [data, cal] = beer();
            app = testCase.launch(data);
            app.setGrid("PLS", 1, 3);
            app.runCrossValidation();
            app.selectCandidate("MSC", "PLS");
            r = app.result();
            ws = patworks.app.WorkflowState(data);
            ws = useDefaultSplits(ws);
            ws = setRecipe(ws, r.Recipe);
            ws = accept(ws, "Model", r);
            testCase.verifyEqual(ws.status("model"), "done");
            testCase.verifyEqual(ws.Model, r.Model);
            testCase.verifyEqual(ws.Recipe, r.Recipe);
            testCase.verifyEqual(ws.Splits, r.Splits);
            testCase.verifyEqual(ws.responses(), cal.Y(:, 1));
            % "None": the recipe stage is empty.
            app.selectCandidate("None", "PLS");
            r = app.result();
            testCase.verifyEmpty(r.Recipe);
            ws = accept(setRecipe(ws, r.Recipe), "Model", r);
            testCase.verifyEqual(ws.status("model"), "done");
        end

        function aLogGridAfterALinearOneHasReadableTicks(testCase)
            % The curve axes keep the values of a component grid as ticks:
            % another model's log grid gets ticks of its own.
            [X, ~, y] = exampleData();
            app = testCase.launch(X, y, Estimators="PLS");
            app.setGrid("PLS", 1, 5);
            ax = app.Axes.Curves;
            testCase.verifyEqual(ax.XTick, 1:5);
            app.setEstimators("LSSVM");
            testCase.verifyEqual(string(ax.XScale), "log");
            [ticks, labels] = patworks.app.internal.logTicks(ax.XLim);
            testCase.verifyEqual(ax.XTick, ticks, RelTol=1e-12);
            testCase.verifyGreaterThanOrEqual(numel(ticks), 2);
            if isempty(labels)
                testCase.verifyEqual(string(ax.XTickLabelMode), "auto");
            end
            % A zoom within one decade: the ticks of the view.
            ax.XLim = [3 9];
            drawnow;
            testCase.verifyEqual(ax.XTick, [4 6 8], RelTol=1e-12);
            testCase.verifyEqual(reshape(string(ax.XTickLabel), 1, []), ["4" "6" "8"]);
            app.setEstimators("PLS");
            testCase.verifyEqual(ax.XTick, 1:5);
            testCase.verifyEqual(string(ax.XTickLabelMode), "auto");
        end

        function controlsAndKeysCallTheMethods(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            testCase.change(app, 'GridTo', 2);
            testCase.verifyEqual(app.Grids.PLS.To, 2);
            testCase.change(app, 'Estimator:PCR', true);
            testCase.verifyEqual(app.Estimators, ["PLS" "PCR"]);
            testCase.change(app, 'GridOf', 'PCR');
            testCase.change(app, 'GridTo', 2);
            testCase.verifyEqual(app.Grids.PCR.To, 2);
            testCase.change(app, 'Estimator:PCR', false);
            testCase.change(app, 'Estimator:PLS', false);   % the last one: refused, controls redrawn
            testCase.verifyTrue(startsWith(app.Status, "Not applied: Compare at least one model"), app.Status);
            testCase.verifyTrue(logical(control(app, 'Estimator:PLS').Value));
            key(app, 'r');
            testCase.verifyTrue(all(app.Leaderboard.Status == "done"));
            pickRow(app, 3);
            testCase.verifyEqual(app.Selected.Recipe, app.Leaderboard.RecipeIndex(3));
            testCase.verifyEqual(control(app, 'Leaderboard').Selection, 3);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Selected.Recipe, app.Leaderboard.RecipeIndex(4));
            key(app, 'uparrow');
            key(app, 'uparrow');
            testCase.verifyEqual(app.Selected.Recipe, app.Leaderboard.RecipeIndex(2));
            testCase.change(app, 'Rule', 'vanDerVoet');
            testCase.verifyEqual(app.Rule, "vanDerVoet");
            press(control(app, 'Run'));
            testCase.verifyTrue(startsWith(app.Status, "Already cross-validated"));
            press(control(app, 'ResetView'));
            points = findall(app.Axes.Predicted, 'Tag', 'PATworksPoints');
            testCase.verifyNotEmpty(points);
            index = app.Views.Predicted.clickAt(points(1).XData(1), points(1).YData(1));
            testCase.verifyEqual(app.Highlighted, index);
            key(app, 'escape');
            testCase.verifyEqual(app.Highlighted, 0);
            app.undo();
            testCase.verifyEqual(app.Rule, "lowest");
            app.redo();
            testCase.verifyEqual(app.Rule, "vanDerVoet");
            key(app, 'f1');
            testCase.verifyTrue(app.HelpShown);
            key(app, 'escape');
            testCase.verifyFalse(app.HelpShown);
        end

        function useCandidateFiresCommittedAndPickWaits(testCase)
            [data, ~] = beer();
            app = testCase.launch(data);
            app.setGrid("PLS", 1, 2);
            app.runCrossValidation();
            app.selectRow(1);
            received = newCounter();
            listener = event.listener(app, 'Committed', @(~, e) bump(received, e.Result));
            testCase.addTeardown(@() delete(listener));
            press(control(app, 'Primary'));
            testCase.verifyEqual(counted(received), 1);
            testCase.verifyTrue(isequaln(received('last'), app.result()));
            testCase.verifyTrue(startsWith(app.Status, "Handed back " + app.Leaderboard.Recipe(1) + " · PLS"), ...
                app.Status);

            previous = patworks.app.internal.AppWindow.pickHook(@(w) runAndCommit(w));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.Compare.pick(data, Visible="off");
            testCase.verifyEqual(r.RecipeName, r.Leaderboard.Recipe(1));
            patworks.app.internal.AppWindow.pickHook(@(w) close(w));
            testCase.verifyEqual(patworks.app.Compare.pick(data, Visible="off"), []);
        end

        function invalidRequestsHaveIdentifiers(testCase)
            [X, ~, y] = exampleData();
            open = @(varargin) patworks.app.Compare(varargin{:}, Visible="off");
            snv = patworks.Pipeline({patworks.preprocessing.SNV()});
            testCase.verifyError(@() open(X, y, Recipes={patworks.preprocessing.SNV()}), 'patworks:app:RecipeType');
            testCase.verifyError(@() open(X, y, Recipes={fit(snv, X)}), 'patworks:app:FittedRecipe');
            testCase.verifyError(@() open(X, y, Recipes={patworks.Pipeline({patworks.regression.PLS()})}), ...
                'patworks:app:RecipeHasModel');
            testCase.verifyError(@() open(X, y, Recipes="SNV"), 'patworks:app:Recipes');
            testCase.verifyError(@() open(X, y, Recipes={[], snv}, RecipeNames="a"), 'patworks:app:RecipeNames');
            testCase.verifyError(@() open(X, y, Recipes={[], snv}, RecipeNames=["a" "a"]), 'patworks:app:RecipeNames');
            testCase.verifyError(@() open(X, y, Estimators="Ridge"), 'patworks:app:UnknownModel');
            testCase.verifyError(@() open(X, y, Estimators=strings(1, 0)), 'patworks:app:NoEstimator');
            testCase.verifyError(@() open(X), 'patworks:app:TargetSize');
            testCase.verifyError(@() open(X, y, Splits=struct('a', 1)), 'patworks:app:Splits');

            app = testCase.launch(X, y, Recipes={[], snv});
            testCase.verifyEqual(app.RecipeNames, ["None" "SNV"]);
            testCase.verifyError(@() app.selectCandidate(1, "PLS"), 'patworks:app:NotRun');
            testCase.verifyError(@() app.selectCandidate(3, "PLS"), 'patworks:app:UnknownRecipe');
            testCase.verifyError(@() app.selectCandidate("MSC", "PLS"), 'patworks:app:UnknownRecipe');
            testCase.verifyError(@() app.selectCandidate(1, "PCR"), 'patworks:app:NotCompared');
            testCase.verifyError(@() app.selectRow(3), 'patworks:app:CandidateIndex');
            testCase.verifyError(@() app.setGrid("PLS", 4, 1), 'patworks:app:Grid');
            testCase.verifyError(@() app.setGrid("Ridge", 1, 2), 'patworks:app:UnknownModel');
            testCase.verifyError(@() app.setEstimators(strings(1, 0)), 'patworks:app:NoEstimator');
            testCase.verifyError(@() app.highlightSample(21), 'patworks:app:SampleIndex');
            testCase.verifyError(@() app.commit(), 'patworks:app:NoCandidate');
            close(app);
            testCase.verifyError(@() app.setRule("lowest"), 'patworks:app:Closed');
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
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Compare(varargin{:}, Visible="off");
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

function width = boldWidth(text)
    % Width in pixels of TEXT in 12 px Helvetica Bold (Arial and Liberation
    % Sans have the same metrics), from its published character widths.
    letters = '#MRCESVBPDodelcaui s²()/';
    units = [556 833 722 722 667 667 667 722 667 722 611 611 556 278 556 556 611 278 278 556 333 333 333 278];
    [known, at] = ismember(char(text), letters);
    assert(all(known), "Add the character widths of " + text);
    width = 12 * sum(units(at)) / 1000;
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

function press(button)
    button.ButtonPushedFcn(button, []);
end

function pickRow(app, row)
    % A click on a leaderboard row, as the table reports it.
    table = control(app, 'Leaderboard');
    table.CellSelectionCallback(table, struct('Indices', [row 1]));
end

function key(app, name, modifiers)
    if nargin < 3
        modifiers = {};
    end
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end

function pressEscapeAt(app, k, at)
    if k == at
        key(app, 'escape');
    end
end

function cancelAfterTwo(app, k, refused)
    if k == 2
        try
            app.setRule("vanDerVoet");
        catch problem
            if problem.identifier == "patworks:app:Running"
                bump(refused);
            end
        end
        app.cancelRun();
    end
end

function runAndCommit(app)
    app.setGrid("PLS", 1, 2);
    app.runCrossValidation();
    app.selectRow(1);
    app.commit();
end

function out = runScript(code, inputs)
    % Run generated code on the named inputs; return what it makes in the shape of result().
    arguments
        code
        inputs.data = []
        inputs.Xcal = []
        inputs.ycal = []
        inputs.axisValues = []
        inputs.Xtest = []
        inputs.recipes = []
        inputs.splits = []
    end
    data = inputs.data; %#ok<NASGU>
    Xcal = inputs.Xcal; %#ok<NASGU>
    ycal = inputs.ycal; %#ok<NASGU>
    axisValues = inputs.axisValues; %#ok<NASGU>
    Xtest = inputs.Xtest; %#ok<NASGU>
    recipes = inputs.recipes; %#ok<NASGU>
    splits = inputs.splits;
    [recipe, model, fitted, cv, curve, testPredicted, leaderboard, response, cvOptions] = deal([]);
    recipeName = "";
    eval(code);
    out = struct('Recipe', {recipe}, 'RecipeName', recipeName, 'Model', model, 'Fitted', fitted, 'CV', cv, ...
        'Curve', curve, 'TestPredicted', testPredicted, 'Leaderboard', leaderboard, 'Response', response, ...
        'Splits', {splits}, 'CVOptions', cvOptions);
end

function value = decisions(r)
    value = rmfield(r, 'Restore');
end
