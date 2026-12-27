classdef AppVariableSelectionTest < matlab.unittest.TestCase
    %AppVariableSelectionTest - The variable selection window runs selectors inside CV and hands back what the code gives
    %   The window is driven through its methods, its controls' callbacks
    %   and its key handler, always hidden. Its numbers are compared with
    %   crossValidate and selectionStability called independently, and
    %   result() with eval(generateCode()) on the same inputs.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensOnTheBundledBeerWithNothingRun(testCase)
            app = patworks.app.VariableSelection(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Variable selection");
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use selection");
            testCase.verifyEqual(height(app.Runs), 0);
            testCase.verifyEqual(app.Selected, 0);
            testCase.verifyEqual(app.Threshold, 0.8);
            testCase.verifyEqual(app.Decision, "none");
            testCase.verifyEqual(height(app.Regions), 0);
            testCase.verifyFalse(app.Running);
            testCase.verifyGreaterThan(app.StartupSeconds, 0);
            code = app.generateCode();
            testCase.verifySubstring(code, "cal = data.role(""calibration"");");
            testCase.verifySubstring(code, "Method=""venetian"", NumFolds=5");
            r = app.result();
            testCase.verifyEqual(withoutRestore(r), runScript(code));
            testCase.verifyEqual(r.Data.NumSamples, 40);
            testCase.verifyEmpty(r.Runs);
            testCase.verifyEmpty(r.Recipe);
            % The mean spectrum is drawn; the frequency plot asks for a run.
            line = control(app, 'MeanSpectrum');
            d = patworks.datasets.load("beer");
            testCase.verifyEqual(line.YData, mean(d.role("calibration").X, 1), AbsTol=1e-12);
            testCase.verifySubstring(string(control(app, 'FrequencyPrompt').String), "Press Run");
            testCase.verifyEqual(string(app.Plots.Frequency.Legend.Visible), "on", ...
                'Laid out from the first frame.');
            testCase.verifyEqual(reshape(string(app.Plots.Frequency.Legend.String), 1, []), ...
                ["Selection frequency", "Frequency limit"]);
            testCase.verifyEqual(string(app.Plots.Spectrum.XLabel.String), "");
            testCase.verifyEqual(string(app.Plots.StripAxes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(control(app, 'CVPrompt').Visible), "on");
            % Only the four common selectors are listed at first.
            testCase.verifyEqual(string(control(app, 'Selector').Items), ["VIP" "iPLS" "CARS" "MC-UVE"]);
        end

        function closingKeepsTheResultAndRefusesChanges(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues);
            app.setNumComponents(2);
            app.run();
            expected = app.result();
            code = app.generateCode();
            close(app);
            testCase.assertTrue(isvalid(app));
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(app.result(), expected);
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyError(@() app.run(), 'patworks:app:Closed');
            testCase.verifyError(@() app.setThreshold(0.5), 'patworks:app:Closed');
            testCase.verifyError(@() app.acceptAsSelector(), 'patworks:app:Closed');
            testCase.verifyEqual(app.result(), expected);
        end

        function vipRunMatchesCrossValidateAndSelectionStability(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues);
            app.setOption("NumComponents", 3);
            app.setNumComponents(2);
            app.run();

            testCase.verifyEqual(height(app.Runs), 1);
            testCase.verifyEqual(app.Runs.Name, "VIP");
            testCase.verifyEqual(app.Runs.NumComponents, 2);
            testCase.verifyEqual(app.Selected, 1);
            testCase.verifySubstring(app.Status, "Ran VIP in");

            % Independently: the same folds, crossValidate and selectionStability.
            cal = patworks.SpectralData(X, Y=y, Axis=axisValues);
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            selector = patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1, ...
                SupportModel=patworks.regression.PLS(NumComponents=3));
            model = patworks.Pipeline({selector, patworks.regression.PLS(NumComponents=2)});
            cv = patworks.modelSelection.crossValidate(model, cal, Splits=splits, ReturnModels=true, NJobs=1);
            masks = cell(numel(splits), 1);
            for k = 1:numel(splits)
                masks{k} = getSupport(cv.FittedModels{k}.Steps{1});
            end
            baseline = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=2), ...
                cal, Splits=splits, NJobs=1);
            r = app.result();
            testCase.verifyEqual(r.Runs(1).CV.FoldScores, cv.FoldScores);
            testCase.verifyEqual(r.Runs(1).CV.Score, cv.Score);
            testCase.verifyEqual(r.Runs(1).Baseline.Score, baseline.Score);
            testCase.verifyEqual(app.Runs.RMSECV, cv.Score);
            testCase.verifyEqual(app.Runs.BaselineRMSECV, baseline.Score);
            testCase.verifyEqual(r.Runs(1).Stability.SelectionFrequency, mean(cell2mat(masks), 1));
            testCase.verifyEqual(r.Runs(1).Stability.XAxis, axisValues);
            testCase.verifyEmpty(r.Runs(1).CV.FittedModels);

            % The plots show it: frequency area, one strip, CV rows.
            area = control(app, 'FrequencyArea');
            testCase.verifyEqual(max(area.YData), max(r.Runs(1).Stability.SelectionFrequency));
            strips = control(app, 'FrequencyStrips');
            testCase.verifyEqual(size(strips.Faces, 1), numel(axisValues));
            dots = control(app, 'FoldDots');
            testCase.verifyEqual(numel(dots.XData), 2 * numel(splits));
            % One height per fold: folds of one value do not hide each other.
            testCase.verifyNumElements(unique(dots.YData), numel(dots.YData));
            testCase.verifyEqual(round(dots.YData), repelem([1 2], numel(splits)));
            % Two folds that follow each other in value are not at
            % neighbouring heights (with two folds there is no other way).
            if numel(splits) > 3
                [~, order] = sort(dots.XData(1:numel(splits)));
                step = 0.44 / (numel(splits) - 1);
                testCase.verifyGreaterThan(min(abs(diff(dots.YData(order)))), 1.5 * step);
            end
            pooled = control(app, 'PooledRMSECV');
            testCase.verifyEqual(pooled.XData, [baseline.Score, cv.Score]);
            pooledLabels = findall(app.Plots.CV, 'Tag', 'PooledLabel');
            testCase.verifyEqual(numel(pooledLabels), 2);
            % Room for the value above the first row (the axis is reversed).
            testCase.verifyLessThan(app.Plots.CV.YLim(1), 0.4);

            % The code reproduces it exactly (isequal): the support model is a value.
            code = app.generateCode();
            testCase.verifySubstring(code, "cal = patworks.SpectralData(X, Y=y, Axis=axisValues);");
            testCase.verifySubstring(code, "SupportModel=patworks.regression.PLS(NumComponents=3)");
            testCase.verifySubstring(code, "ReturnModels=true, NJobs=1");
            testCase.verifyEqual(withoutRestore(r), runScript(code, X, y, axisValues));

            app.acceptAsSelector();
            testCase.verifyEqual(app.Decision, "selector");
            r = app.result();
            testCase.verifyClass(r.Recipe, 'patworks.Pipeline');
            testCase.verifyClass(r.Recipe.Steps{1}, 'patworks.featureSelection.FoldPLSSelector');
            testCase.verifyEqual(withoutRestore(r), runScript(app.generateCode(), X, y, axisValues));
        end

        function rangesOfAMatrixWithoutAnAxisHandOffToModel(testCase)
            % A matrix has no axis: accepted ranges are column numbers and
            % an IndexSelector, so Model(X, y, Recipe=...) fits it as given.
            [X, ~, y] = exampleSpectra();
            app = testCase.launch(X, y, Selector="CovSel");
            app.run();
            app.setThreshold(0.2);
            testCase.assumeGreaterThan(height(app.Regions), 0);
            app.acceptAsRanges();
            r = app.result();
            testCase.verifyEqual(r.Selection.Kind, "ranges");
            testCase.verifyClass(r.Selection.Step, 'patworks.preprocessing.IndexSelector');
            columns = 1:size(X, 2);
            keep = any(columns(:) >= r.Selection.Ranges(:, 1).' & columns(:) <= r.Selection.Ranges(:, 2).', 2).';
            testCase.verifyEqual(r.Selection.Step.Features, keep);
            testCase.verifyEqual(reshape(find(keep), 1, []), reshape(r.Runs(1).Stability.StableIndices, 1, []));
            testCase.verifyEqual(withoutRestore(r), runScript(app.generateCode(), X, y, []));

            model = patworks.app.Model(X, y, Recipe=r.Recipe, Visible="off");
            testCase.addTeardown(@() closeApp(model));
            model.setGrid(1, 2);
            model.runCrossValidation();
            testCase.verifyNotEmpty(model.Curve);
            pipeline = patworks.Pipeline([r.Recipe.Steps, {patworks.regression.PLS(NumComponents=2)}]);
            fitted = fit(pipeline, X, y);
            testCase.verifySize(predict(fitted, X), [size(X, 1), 1]);
        end

        function recipeSelectorAndRangesAreIdenticalToTheCode(testCase)
            [X, axisValues, y] = exampleSpectra();
            cal = patworks.SpectralData(X, Y=y, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm");
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            app = testCase.launch(cal, Recipe=recipe);
            app.setSelector("iPLS");
            app.setOption("Width", 8);
            app.setOption("MaxIntervals", 2);
            app.setOption("MaxComponents", 3);
            app.setOption("Strategy", "forward");
            app.run();
            code = app.generateCode();
            testCase.verifySubstring(code, "% recipe: the unfitted preprocessing Pipeline you passed");
            testCase.verifySubstring(code, "Strategy=""forward"", Width=8, MaxIntervals=2, Components=1:3");
            testCase.verifySubstring(code, "patworks.Pipeline([recipe.Steps, {selector1, ");
            testCase.verifyEqual(withoutRestore(app.result()), runScript(code, [], [], [], cal, recipe));

            app.setThreshold(0.2);
            testCase.verifyGreaterThan(height(app.Regions), 0);
            app.acceptAsRanges();
            testCase.verifyEqual(app.Decision, "ranges");
            r = app.result();
            testCase.verifyEqual(r.Selection.Kind, "ranges");
            testCase.verifyEqual(r.Selection.Ranges, [r.Regions.From, r.Regions.To]);
            % The ranges step is a RangeSelector in axis units, not a column mask.
            range = r.Recipe.Steps{end};
            testCase.verifyClass(range, 'patworks.preprocessing.RangeSelector');
            testCase.verifyEqual(r.Selection.Step, range);
            testCase.verifyEqual(range.Ranges, r.Selection.Ranges);
            kept = getSupport(fit(range, transform(fit(recipe, cal), cal)));
            testCase.verifyEqual(reshape(find(kept), 1, []), ...
                reshape(r.Runs(1).Stability.StableIndices, 1, []));
            code = app.generateCode();
            testCase.verifySubstring(code, "Leakage caveat");
            testCase.verifySubstring(code, "selectionStep = patworks.preprocessing.RangeSelector(Ranges=ranges);")
            testCase.verifyEqual(withoutRestore(r), runScript(code, [], [], [], cal, recipe));
            % The accepted ranges keep their threshold when it changes later.
            app.setThreshold(1);
            testCase.verifyEqual(app.result().Selection.Ranges, r.Selection.Ranges);
            testCase.verifyEqual(withoutRestore(app.result()), runScript(app.generateCode(), [], [], [], cal, recipe));

            app.acceptAsSelector();
            r = app.result();
            testCase.verifyClass(r.Recipe.Steps{1}, 'patworks.preprocessing.SNV');
            testCase.verifyClass(r.Recipe.Steps{2}, 'patworks.featureSelection.IntervalPLSSelector');
            testCase.verifyEqual(r.Selection.Kind, "selector");
            testCase.verifyEqual(r.Selection.Step, r.Runs(1).Selector);
            testCase.verifyEqual(r.Selection.Ranges, zeros(0, 2));
            testCase.verifyFalse(isfield(r, 'Preprocessing'));
            testCase.verifyEqual(withoutRestore(r), runScript(app.generateCode(), [], [], [], cal, recipe));

            app.dismiss();
            testCase.verifyEqual(app.Decision, "dismissed");
            % Nothing accepted: the recipe is handed on as passed.
            testCase.verifyEqual(app.result().Recipe, recipe);
            testCase.verifyEqual(app.result().Selection.Kind, "none");
            testCase.verifyEmpty(app.result().Selection.Step);
            testCase.verifySubstring(app.generateCode(), "dismissed");
            testCase.verifyEqual(withoutRestore(app.result()), runScript(app.generateCode(), [], [], [], cal, recipe));
            testCase.verifyEqual(string(control(app, 'DecisionLabel').Text), ...
                "Dismissed: no selection is handed back.");
        end

        function givenSplitsAndAWidthChangingRecipe(testCase)
            [X, axisValues, y] = exampleSpectra();
            cal = patworks.SpectralData(X, Y=y, Axis=axisValues);
            recipe = patworks.Pipeline({patworks.preprocessing.RangeSelector(Start=1200, End=2200)});
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4, Seed=11);
            app = testCase.launch(cal, Recipe=recipe, Splits=splits, Selector="CovSel");
            app.setOption("TopK", 4);
            app.run();
            code = app.generateCode();
            testCase.verifySubstring(code, "% splits: the CV folds you passed");
            testCase.verifySubstring(code, "processed = transform(fit(recipe, cal), cal);");
            r = app.result();
            processed = transform(fit(recipe, cal), cal);
            testCase.verifyLessThan(processed.NumVariables, cal.NumVariables);
            testCase.verifyEqual(r.Runs(1).Stability.XAxis, processed.Axis);
            testCase.verifyEqual(numel(r.Runs(1).CV.FoldScores), 4);
            testCase.verifyEqual(withoutRestore(r), runScript(code, [], [], [], cal, recipe, splits));
            testCase.verifyTrue(app.ShowAll);
            testCase.verifySubstring(string(control(app, 'Summary').Text), "4 folds (given)");
        end

        function theSpectrumIsShownOnTheSelectedAxisAfterTheRecipe(testCase)
            % The selectors select on the variables after the recipe: the
            % plot shows the calibration mean after the recipe (fitted on
            % the calibration rows), on that axis, and says so.
            [X, axisValues, y] = exampleSpectra();
            cal = patworks.SpectralData(X, Y=y, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm");
            % Same variables (SNV): the values change, the axis does not.
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            app = testCase.launch(cal, Recipe=recipe);
            line = control(app, 'MeanSpectrum');
            processed = transform(fit(recipe, cal), cal);
            testCase.verifyEqual(line.YData, mean(processed.X, 1), AbsTol=1e-12);
            testCase.verifyEqual(line.XData, axisValues, AbsTol=1e-12);
            testCase.verifyEqual(string(app.Plots.Spectrum.Title.String), "Mean calibration spectrum after the recipe");
            testCase.verifySubstring(string(app.Plots.Spectrum.Subtitle.String), "SNV, fitted on the 30 calibration rows");
            testCase.verifySubstring(string(app.Plots.Spectrum.YLabel.String), "After the recipe");
            testCase.verifyEqual(string(line.DisplayName), "Calibration mean after the recipe · 30");

            % A cropping derivative: fewer variables, a shorter axis.
            recipe = patworks.Pipeline({patworks.preprocessing.SIMCADerivative(Window=5)});
            app = testCase.launch(cal, Recipe=recipe);
            processed = transform(fit(recipe, cal), cal);
            testCase.assertEqual(processed.NumVariables, 36);
            line = control(app, 'MeanSpectrum');
            testCase.verifyEqual(line.XData, reshape(double(processed.Axis), 1, []), AbsTol=1e-12);
            testCase.verifyEqual(line.YData, mean(processed.X, 1), AbsTol=1e-12);
            testCase.verifySubstring(string(app.Plots.Spectrum.Subtitle.String), "40 → 36 variables");
            testCase.verifyEqual(app.Plots.FullRange, [min(processed.Axis), max(processed.Axis)], AbsTol=1e-12);

            % XAxisInterpolator onto another grid of the same size: the
            % width stays, the axis does not; masks and plot use the grid.
            grid = linspace(1110, 2290, 40);
            recipe = patworks.Pipeline({patworks.adaptation.XAxisInterpolator(CommonXAxis=grid, ...
                Method="linear", NJobs=1)});
            app = testCase.launch(cal, Recipe=recipe, Selector="CovSel");
            line = control(app, 'MeanSpectrum');
            testCase.verifyEqual(line.XData, grid, AbsTol=1e-9);
            testCase.verifySubstring(string(app.Plots.Spectrum.Subtitle.String), "resampled axis");
            app.setOption("TopK", 4);
            app.run();
            r = app.result();
            testCase.verifyEqual(reshape(double(r.Runs(1).Stability.XAxis), 1, []), grid, AbsTol=1e-9);
            code = app.generateCode();
            testCase.verifySubstring(code, "processed = transform(fit(recipe, cal), cal);");
            testCase.verifyEqual(withoutRestore(r), runScript(code, [], [], [], cal, recipe));

            % No recipe: the raw calibration mean, titled as before.
            app = testCase.launch(cal);
            testCase.verifyEqual(string(app.Plots.Spectrum.Title.String), "Mean calibration spectrum");
            testCase.verifyEqual(control(app, 'MeanSpectrum').YData, mean(X, 1), AbsTol=1e-12);
        end

        function centringStepsAreLeftOutOfTheMeanSpectrum(testCase)
            % After MeanCenter (or StandardScaler) the calibration mean is
            % 0 up to round-off. The plot shows the mean after the other
            % steps, on the same axis, and the labels say MeanCenter was
            % left out.
            [X, axisValues, y] = exampleSpectra();
            cal = patworks.SpectralData(X, Y=y, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm");
            for centring = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()}
                name = string(regexprep(class(centring{1}), '.*\.', ''));
                recipe = patworks.Pipeline({patworks.preprocessing.SNV(), centring{1}});
                app = testCase.launch(cal, Recipe=recipe);
                line = control(app, 'MeanSpectrum');
                snv = transform(fit(patworks.Pipeline({patworks.preprocessing.SNV()}), cal), cal);
                testCase.verifyEqual(line.YData, mean(snv.X, 1), name, AbsTol=1e-12);
                testCase.verifyEqual(line.XData, axisValues, name, AbsTol=1e-12);
                testCase.verifyGreaterThan(max(abs(line.YData)), 1e-3, name);
                testCase.verifySubstring(string(app.Plots.Spectrum.Title.String), "without centring");
                testCase.verifySubstring(string(app.Plots.Spectrum.Subtitle.String), "mean without " + name);
                testCase.verifySubstring(string(line.DisplayName), "without " + name);
            end
            % Only a centring step: the raw calibration mean.
            app = testCase.launch(cal, Recipe=patworks.Pipeline({patworks.preprocessing.MeanCenter()}));
            testCase.verifyEqual(control(app, 'MeanSpectrum').YData, mean(X, 1), AbsTol=1e-12);
            % ParetoScaler without centring changes no mean: not left out.
            recipe = patworks.Pipeline({patworks.preprocessing.ParetoScaler(WithMean=false)});
            app = testCase.launch(cal, Recipe=recipe);
            processed = transform(fit(recipe, cal), cal);
            testCase.verifyEqual(control(app, 'MeanSpectrum').YData, mean(processed.X, 1), AbsTol=1e-12);
            testCase.verifyEqual(string(app.Plots.Spectrum.Title.String), "Mean calibration spectrum after the recipe");
        end

        function undoAndRedoNeverRunAgain(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues, Selector="CovSel");
            app.run();
            first = app.result();
            testCase.verifyTrue(app.IsDirty);
            app.undo();
            testCase.verifyEqual(height(app.Runs), 0);
            testCase.verifyFalse(app.IsDirty);
            % Any new fold would be cancelled: redo must come from the cache.
            app.CancelAtFold = 1;
            app.redo();
            testCase.verifyEqual(height(app.Runs), 1);
            testCase.verifyEqual(withoutRestore(app.result()), withoutRestore(first));
            % Running the same settings again only shows that run.
            app.run();
            testCase.verifyEqual(height(app.Runs), 1);
            testCase.verifySubstring(app.Status, "already has these settings");
            app.CancelAtFold = Inf;

            app.setOption("TopK", 6);
            app.run();
            testCase.verifyEqual(height(app.Runs), 2);
            testCase.verifyEqual(app.Selected, 2);
            app.acceptAsSelector();
            app.removeRun(1);
            testCase.verifyEqual(app.Selected, 1);
            testCase.verifyEqual(app.Decision, "selector");
            testCase.verifyEqual(app.result().Recipe.Steps{1}.TopK, 6);
            app.removeRun(1);
            testCase.verifyEqual(app.Decision, "none");
            testCase.verifyEqual(app.Selected, 0);
            app.undo();
            testCase.verifyEqual(app.Decision, "selector");

            committed = app.commit();
            testCase.verifyFalse(app.IsDirty);
            testCase.verifyEqual(committed.Decision, "selector");
            % Choosing the next selector does not change the result.
            app.setSelector("SPA");
            testCase.verifyFalse(app.IsDirty);
        end

        function removingAnEarlierRunKeepsTheShownRun(testCase)
            % Three runs, the last shown: removing run 1 keeps it shown.
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues, Selector="CovSel");
            for k = [4 5 6]
                app.setOption("TopK", k);
                app.run();
            end
            testCase.verifyEqual(app.Selected, 3);
            shown = app.result().Runs(3);
            app.removeRun(1);
            testCase.verifyEqual(app.Selected, 2);
            testCase.verifyEqual(app.result().Runs(2), shown);
            % Again after a fourth run (runs 5, 6 and 7 left, 7 shown).
            app.setOption("TopK", 7);
            app.run();
            shown = app.result().Runs(3);
            app.removeRun(1);
            testCase.verifyEqual(app.Selected, 2);
            testCase.verifyEqual(app.result().Runs(2), shown);
        end

        function undoIsRefusedDuringARun(testCase)
            % Undo or redo pressed during a run would be reverted silently
            % by the run's commit: refused (Busy) and disabled while it runs.
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues, Selector="CovSel");
            app.setThreshold(0.6);
            seen = containers.Map({'busy', 'undoEnabled', 'tried'}, {0, "?", false});
            app.FoldFcn = @(w, k) undoDuring(w, k, seen);
            app.run();
            testCase.verifyEqual(seen('busy'), 2, 'The undo key and undo() are both refused.');
            testCase.verifyEqual(seen('undoEnabled'), "off");
            testCase.verifyEqual(app.Threshold, 0.6);
            testCase.verifyEqual(height(app.Runs), 1);
            testCase.verifyEqual(string(control(app, 'Undo').Enable), "on");
            app.FoldFcn = [];
            app.undo();
            testCase.verifyEqual(height(app.Runs), 0, 'After the run, undo removes it.');
            testCase.verifyEqual(app.Threshold, 0.6);
        end

        function cancelStopsARunAndChangesNothing(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues, Selector="CovSel");
            app.CancelAtFold = 2;
            app.run();
            testCase.verifyEqual(height(app.Runs), 0);
            testCase.verifyFalse(app.Running);
            testCase.verifySubstring(app.Status, "cancelled");
            testCase.verifyFalse(app.CanUndo);
            testCase.verifyEqual(string(control(app, 'Run').Enable), "on");
            testCase.verifyEqual(string(control(app, 'Cancel').Enable), "off");
            % cancel without a run does nothing.
            app.cancel();
            app.CancelAtFold = Inf;
            app.run();
            testCase.verifyEqual(height(app.Runs), 1);
        end

        function thresholdProposesRegionsAndNeverApplies(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues, Selector="CovSel");
            testCase.verifyError(@() app.acceptAsSelector(), 'patworks:app:NoRun');
            app.setOption("TopK", 5);
            app.run();
            testCase.verifyEqual(app.Decision, "none");
            r = app.result();
            frequency = r.Runs(1).Stability.SelectionFrequency;
            app.setThreshold(0);
            testCase.verifyEqual(sum(app.Regions.NumVariables), numel(frequency));
            app.setThreshold(1);
            testCase.verifyEqual(sum(app.Regions.NumVariables), nnz(frequency >= 1));
            list = control(app, 'RegionList');
            testCase.verifyEqual(numel(list.Items), max(1, height(app.Regions)));
            app.setThreshold(0.5);
            regions = app.Regions;
            for k = 1:height(regions)
                item = string(list.Items{k});
                testCase.verifyEqual(contains(item, "–"), regions.From(k) ~= regions.To(k), item);
                testCase.verifyTrue(endsWith(item, " " + regions.NumVariables(k) + " variable" + ...
                    repmat('s', 1, regions.NumVariables(k) ~= 1)), item);
            end
            app.setThreshold(1);
            if height(app.Regions) == 0
                testCase.verifyError(@() app.acceptAsRanges(), 'patworks:app:NoRegions');
                testCase.verifySubstring(string(list.Items{1}), "lower the threshold");
            end
            testCase.verifyEqual(app.Decision, "none");
            bands = findall(app.Plots.Frequency, 'Tag', 'RegionBands');
            testCase.verifyNumElements(bands, 1);
            testCase.verifyEqual(size(bands.XData, 2), max(1, height(app.Regions)));
            line = control(app, 'ThresholdLine');
            testCase.verifyEqual(line.YData, [1 1]);
            % No run and no threshold changes a text of the legend: new text
            % in a legend already drawn was drawn over the old entries. The
            % info line has both.
            testCase.verifyEqual(reshape(string(app.Plots.Frequency.Legend.String), 1, []), ...
                ["Selection frequency", "Frequency limit"]);
            testCase.verifySubstring(app.Plots.FrequencyHeader.Info, "≥ 100 %");
            app.selectRun(0);
            testCase.verifyEqual(height(app.Regions), 0);
            testCase.verifySubstring(string(control(app, 'FrequencyPrompt').String), "Click a run");
            testCase.verifyError(@() app.selectRun(2), 'patworks:app:RunIndex');
            testCase.verifyError(@() app.removeRun(3), 'patworks:app:RunIndex');
            % The colour bar keys the heat map only: it sits beside it, in
            % the lower plot. Spectrum and frequency share the upper stack.
            bar = findall(app.Figure, 'Tag', 'FrequencyScale');
            testCase.verifyNumElements(bar, 1);
            testCase.verifyEqual(string(bar.Layout.Tile), "east");
            testCase.verifyEqual(ancestor(bar, 'uipanel'), control(app, 'RunsArea'));
            % Inside, in the headroom above 1, where the tiled layout does
            % not measure it.
            testCase.verifyEqual(string(app.Plots.Frequency.Legend.Location), "north");
            testCase.verifyGreaterThan(app.Plots.Frequency.YLim(2), 1.2);
            testCase.verifyEqual(app.Plots.Spectrum.Parent, app.Plots.Frequency.Parent);
            testCase.verifyEqual(app.Plots.Spectrum.Parent.GridSize, [2 1]);
            testCase.verifyNotEqual(app.Plots.StripAxes.Parent, app.Plots.Frequency.Parent);
        end

        function controlsAndKeysCallTheMethods(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues);
            testCase.change(app, 'ShowAll', true);
            testCase.verifyTrue(app.ShowAll);
            testCase.verifyEqual(numel(control(app, 'Selector').Items), 7);
            testCase.change(app, 'Selector', 'CovSel');
            testCase.change(app, 'option:TopK', 3);
            testCase.verifySubstring(app.generateCode(), "% Variable selection");
            testCase.change(app, 'NumComponents', 2);
            press(control(app, 'Run'));
            testCase.verifyEqual(height(app.Runs), 1);
            testCase.verifyEqual(app.Runs.NumComponents, 2);
            testCase.verifySubstring(app.Runs.Settings, "TopK 3");
            key(app, 'r');   % the same settings: shows run 1
            testCase.verifyEqual(height(app.Runs), 1);
            testCase.change(app, 'option:TopK', 4);
            key(app, 'r');
            testCase.verifyEqual(height(app.Runs), 2);
            key(app, 'uparrow');
            testCase.verifyEqual(app.Selected, 1);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Selected, 2);
            app.simulateStripClick(1);
            testCase.verifyEqual(app.Selected, 1);
            app.simulateStripClick(5);   % no strip there
            testCase.verifyEqual(app.Selected, 1);
            testCase.change(app, 'RunList', 2);
            testCase.verifyEqual(app.Selected, 2);
            testCase.change(app, 'Threshold', 0.4);
            testCase.verifyEqual(app.Threshold, 0.4);
            press(control(app, 'AcceptSelector'));
            testCase.verifyEqual(app.Decision, "selector");
            if height(app.Regions) > 0
                press(control(app, 'AcceptRanges'));
                testCase.verifyEqual(app.Decision, "ranges");
            end
            press(control(app, 'Dismiss'));
            testCase.verifyEqual(app.Decision, "dismissed");
            key(app, 'delete');
            testCase.verifyEqual(height(app.Runs), 1);
            press(control(app, 'RemoveRun'));
            testCase.verifyEqual(height(app.Runs), 0);
            key(app, 'z', {'control'});
            testCase.verifyEqual(height(app.Runs), 1);
            key(app, 'escape');   % nothing to cancel
            % The lower plot: CV error or the heat map of the runs (V, the
            % drop-down); a view setting, not part of the result.
            before = app.result();
            testCase.verifyEqual(app.Comparison, "cv");
            testCase.verifyEqual(string(control(app, 'RunsArea').Visible), "off");
            key(app, 'v');
            testCase.verifyEqual(app.Comparison, "runs");
            testCase.verifyEqual(string(control(app, 'RunsArea').Visible), "on");
            testCase.verifyEqual(string(control(app, 'CVArea').Visible), "off");
            testCase.change(app, 'CompareKind', 'cv');
            testCase.verifyEqual(app.Comparison, "cv");
            testCase.verifyEqual(withoutRestore(app.result()), withoutRestore(before));
            key(app, 'f1');
            testCase.verifyTrue(app.HelpShown);
            key(app, 'escape');
            testCase.verifyFalse(app.HelpShown);

            % A rejected setting shows under the form and changes nothing.
            app.setSelector("Recursive PLS");
            before = app.generateCode();
            target = control(app, 'option:MaxIterations');
            target.Limits = [0 Inf];
            target.Value = 0;
            target.ValueChangedFcn(target, []);
            testCase.verifySubstring(app.Status, "Not applied");
            testCase.verifyEqual(app.generateCode(), before);

            % Pan in one stacked plot moves the others; double-click resets.
            app.Plots.Spectrum.XLim = [1300 1600];
            drawnow;
            testCase.verifyEqual(app.Plots.StripAxes.XLim, [1300 1600]);
            app.resetView();
            testCase.verifyEqual(app.Plots.Frequency.XLim, [min(axisValues), max(axisValues)]);
            app.showAllSelectors(false);
            testCase.verifyFalse(app.ShowAll);
        end

        function inputsAreValidated(testCase)
            [X, axisValues, y] = exampleSpectra();
            cal = patworks.SpectralData(X, Y=y, Axis=axisValues);
            launch = @(varargin) patworks.app.VariableSelection(varargin{:}, Visible="off");
            testCase.verifyError(@() launch(cal, Axis=axisValues), 'patworks:app:AxisWithData');
            testCase.verifyError(@() launch(cal, y), 'patworks:app:YWithData');
            testCase.verifyError(@() launch(X), 'patworks:app:NoResponse');
            testCase.verifyError(@() launch(X, y(1:3)), 'patworks:app:TargetSize');
            testCase.verifyError(@() launch(X, y, Axis=axisValues(1:3)), 'patworks:app:AxisSize');
            testCase.verifyError(@() launch({X}, y), 'patworks:app:DataType');
            testCase.verifyError(@() launch(X(1:3, :), y(1:3)), 'patworks:app:TooFewSamples');
            testCase.verifyError(@() launch(X(:, 1), y), 'patworks:app:TooFewVariables');
            testCase.verifyError(@() launch(patworks.SpectralData(X, Axis=axisValues)), 'patworks:app:NoResponse');
            model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS()});
            testCase.verifyError(@() launch(cal, Recipe=model), 'patworks:app:RecipeHasModel');
            fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV()}), X);
            testCase.verifyError(@() launch(cal, Recipe=fitted), 'patworks:app:FittedRecipe');
            testCase.verifyError(@() launch(cal, Recipe=42), 'patworks:app:RecipeType');
            testCase.verifyError(@() launch(cal, Splits=42), 'patworks:app:Splits');
            bad = struct('TrainIndices', {1:5}, 'TestIndices', {200});
            testCase.verifyError(@() launch(cal, Splits=bad), 'patworks:app:Splits');
            testCase.verifyError(@() launch(cal, Response=3), 'patworks:app:Response');
            testCase.verifyError(@() launch(cal, Response="fat"), 'patworks:app:Response');
            roles = patworks.SpectralData(X, Y=y, Samples=table(repmat("test", size(X, 1), 1), ...
                'VariableNames', {'Role'}));
            testCase.verifyError(@() launch(roles), 'patworks:app:NoCalibration');

            app = testCase.launch(cal);
            testCase.verifyError(@() app.setSelector("Lasso"), 'patworks:app:UnknownSelector');
            testCase.verifyError(@() app.setOption("Width", 3), 'patworks:app:UnknownOption');
            testCase.verifyError(@() app.setOption("Threshold", -1), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("Threshold", "high"), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("NumComponents", 2.5), 'patworks:app:OptionValue');
            app.setSelector("iPLS");
            testCase.verifyError(@() app.setOption("Strategy", "sideways"), 'patworks:app:OptionValue');
            testCase.verifyFalse(app.CanRedo);
            % A fold that keeps fewer variables than the PLS LVs: said plainly.
            app.setSelector("SPA");
            app.setOption("NumVariables", 2);
            testCase.verifyError(@() app.run(), 'patworks:app:TooFewKept');
            testCase.verifyEqual(height(app.Runs), 0);
        end

        function dataWithRolesRepeatsAndSeveralResponses(testCase)
            [X, axisValues, y] = exampleSpectra();
            count = size(X, 1);
            roles = repmat("calibration", count, 1);
            roles(1:5:end) = "test";
            ids = "S" + ceil((1:count).' / 2);    % two scans per specimen
            data = patworks.SpectralData(X, Y=[y, 2 * y], ResponseNames=["a" "b"], Axis=axisValues, ...
                Samples=table(roles, ids, 'VariableNames', {'Role', 'SampleID'}));
            app = testCase.launch(data, Response="b", Selector="CovSel");
            code = app.generateCode();
            testCase.verifySubstring(code, "cal = data.role(""calibration"");");
            testCase.verifySubstring(code, "cal = cal.response(""b"");");
            testCase.verifySubstring(code, "Method=""venetian"", NumFolds=5, Groups=cal.SampleID");
            testCase.verifySubstring(string(control(app, 'Summary').Text), "by SampleID");
            r = app.result();
            testCase.verifyEqual(r.Data.NumSamples, nnz(roles == "calibration"));
            testCase.verifyEqual(r.Data.ResponseNames, "b");
            app.run();
            testCase.verifyEqual(withoutRestore(app.result()), runScript(app.generateCode(), [], [], [], data));
            byNumber = testCase.launch(data, Response=1, Selector="CovSel");
            testCase.verifySubstring(byNumber.generateCode(), "cal = cal.response(""a"");");
        end

        function pickWaitsForTheResult(testCase)
            [X, axisValues, y] = exampleSpectra();
            previous = patworks.app.internal.AppWindow.pickHook(@(app) runAndCommit(app));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.VariableSelection.pick(X, y, Axis=axisValues, Selector="CovSel", Visible="off");
            testCase.verifyEqual(numel(r.Runs), 1);
            testCase.verifyEqual(r.Decision, "selector");
            patworks.app.internal.AppWindow.pickHook(@(app) close(app));
            testCase.verifyEqual(patworks.app.VariableSelection.pick(X, y, Visible="off"), []);
            % pick passes the name of Y on (YName), as the constructor reads it.
            yRef = y;
            store = containers.Map();
            patworks.app.internal.AppWindow.pickHook(@(app) storeCodeAndClose(app, store));
            patworks.app.VariableSelection.pick(X, yRef, Axis=axisValues, Visible="off");
            testCase.verifySubstring(store('code'), "Y=yRef");
            app = testCase.launch(X, yRef, Axis=axisValues, YName="reference");
            testCase.verifySubstring(app.generateCode(), "Y=reference");
        end

        function catalogueListsTheSelectors(testCase)
            T = patworks.app.VariableSelection.catalogue();
            testCase.verifyEqual(T.Name(1:4).', ["VIP" "iPLS" "CARS" "MC-UVE"]);
            testCase.verifyTrue(all(T.Group(1:4) == "Common"));
            testCase.verifyEqual(T.Class(3), "patworks.featureSelection.CARSSelector");
            testCase.verifySubstring(T.Options(1), "NumComponents");
        end

        function everySelectorRunsInsideTheFolds(testCase)
            % Small settings: every catalogue entry builds and runs in CV.
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues);
            settings = { ...
                "CARS", {"NumIterations", 6}; ...
                "MC-UVE", {"NumResamples", 10, "Threshold", 0.5}; ...
                "SPA", {"NumVariables", 4}; ...
                "Recursive PLS", {"MaxIterations", 2}};
            for k = 1:size(settings, 1)
                app.setSelector(settings{k, 1});
                pairs = settings{k, 2};
                for j = 1:2:numel(pairs)
                    app.setOption(pairs{j}, pairs{j + 1});
                end
                app.run();
            end
            testCase.verifyEqual(height(app.Runs), size(settings, 1));
            testCase.verifyEqual(withoutRestore(app.result()), runScript(app.generateCode(), X, y, axisValues));
            strips = control(app, 'FrequencyStrips');
            testCase.verifyEqual(size(strips.Faces, 1), size(settings, 1) * numel(axisValues));
            testCase.verifyEqual(numel(app.Plots.StripAxes.YTick), size(settings, 1));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function theHeatMapKeepsItsRowsReadable(testCase)
            % iPad check 2026-12-12: eight runs piled their labels into a
            % 15 px strip. Now at most MaxStripRows rows are drawn (about
            % 16 px each), the info line names the runs shown, and the
            % shown run is always among them.
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, y, Axis=axisValues);
            app.showComparison("runs");
            thresholds = 0.2:0.2:1.8;
            for t = thresholds
                app.setOption("Threshold", t);
                app.run();
            end
            count = numel(thresholds);
            testCase.assertEqual(height(app.Runs), count);
            limit = app.MaxStripRows;
            strips = control(app, 'FrequencyStrips');
            testCase.verifyEqual(size(strips.Faces, 1), limit * numel(axisValues));
            testCase.verifyEqual(numel(app.Plots.StripAxes.YTick), limit);
            labels = string(app.Plots.StripAxes.YTickLabel);
            testCase.verifyTrue(startsWith(labels(1), string(count - limit + 1) + " "));
            info = string(app.Plots.StripAxes.Subtitle.String);
            testCase.verifySubstring(info, sprintf('Runs %d–%d of %d', count - limit + 1, count, count));
            testCase.verifyLessThanOrEqual(strlength(info), 40, 'Fits the heat map at 1024 px.');
            % The help lists V and the keys every window has.
            app.showHelp(true);
            texts = string(get(findall(control(app, 'HelpPanel'), 'Type', 'uilabel'), 'Text'));
            testCase.verifyTrue(all(ismember(["V", "Click a heat-map row", "Ctrl+.", "Stop", "Toolbar"], texts)));
            % An earlier run shown: the rows start at it; a click on a row
            % shows the run of that row.
            app.selectRun(1);
            labels = string(app.Plots.StripAxes.YTickLabel);
            testCase.verifyTrue(startsWith(labels(1), "\bf1 "));
            testCase.verifyNumElements(labels, limit);
            app.simulateStripClick(3);
            testCase.verifyEqual(app.Selected, 3);
            % The row height: the heat map's panel shares the lower row
            % with nothing else, and the rows fit it at 16 px or more.
            drawnow;
            panel = control(app, 'RunsArea');
            testCase.verifyGreaterThanOrEqual(panel.Position(4) / (limit + 6), 16 - 1e-9);
            % Restore keeps the view setting.
            r = app.result();
            again = testCase.launch(X, y, Axis=axisValues, Restore=r.Restore);
            testCase.verifyEqual(again.Comparison, "runs");
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.VariableSelection(varargin{:}, Visible="off");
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

function [X, axisValues, y] = exampleSpectra()
    % Thirty spectra of three overlapping bands; y is the first band's
    % amount. No random numbers.
    axisValues = linspace(1100, 2300, 40);
    sample = (1:30).';
    a = 1 + 0.5 * sin(sample);
    b = 1 + 0.5 * cos(1.7 * sample);
    c = 0.3 * sin(2.3 * sample);
    X = a .* exp(-((axisValues - 1450) / 90) .^ 2) + b .* exp(-((axisValues - 1800) / 120) .^ 2) + ...
        c .* exp(-((axisValues - 2100) / 70) .^ 2) + 0.01 * cos(0.37 * sample * (1:40));
    y = a;
end

function selection = runScript(code, X, y, axisValues, data, recipe, splits) %#ok<INUSD>
    % Run generated code on the names it documents; return selection.
    selection = [];
    eval(code);
end

function value = withoutRestore(r)
    % The result without its Restore (the window's own reopening record).
    value = rmfield(r, 'Restore');
end

function undoDuring(app, fold, seen)
    % Once, at the first fold 2 (the run cross-validates twice: without and
    % with the selector).
    if fold ~= 2 || seen('tried')
        return
    end
    seen('tried') = true;
    seen('undoEnabled') = string(control(app, 'Undo').Enable);
    try
        app.undo();
    catch problem
        if problem.identifier == "patworks:app:Busy"
            seen('busy') = seen('busy') + 1;
        end
    end
    % The Ctrl+Z key goes through the same method; the key handler reports
    % the refusal in the status bar.
    key(app, 'z', {'control'});
    if contains(app.Status, "run is in progress")
        seen('busy') = seen('busy') + 1;
    end
end

function runAndCommit(app)
    app.run();
    app.acceptAsSelector();
    app.commit();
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

function key(app, name, modifiers)
    if nargin < 3
        modifiers = {};
    end
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end

function storeCodeAndClose(app, store)
    store('code') = app.generateCode();
    close(app);
end
