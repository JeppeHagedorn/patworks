classdef AppDiagnosticsTest < matlab.unittest.TestCase
    %AppDiagnosticsTest - The diagnostics window shows what each model can show and hands back what a script gives
    %   One model per tier, for regression and classification: PLS (the
    %   sampleDiagnostics triage), PCR and PLS-DA (latent views read from
    %   the fitted object, the triage disabled with its reason), LS-SVM,
    %   SVM-DA, SIMCA and a random forest (parameter views), every model's
    %   permutation importance and Shapley values. result() is compared
    %   with eval(generateCode()) (isequal) and with the public API called
    %   directly; the flag proposal is a Curation that is never applied;
    %   Restore reopens the window without computing again.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensTheBundledBeerModel(testCase)
            app = patworks.app.Diagnostics(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            fitted = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=4, Scale=false)}), ...
                cal, cal.Y(:, 1));

            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Diagnostics");
            testCase.verifyEqual(app.ModelLabel, "PLS · 4 LV");
            testCase.verifyEqual(app.Task, "regression");
            testCase.verifyEqual(app.MapKind, "williams");
            testCase.verifyEqual(app.Timings.Action(1), "opened");
            [T, limits] = patworks.diagnostics.sampleDiagnostics(fitted, d, NJobs=1);
            r = app.result();
            testCase.verifyTrue(isequaln(r.Table, T));
            testCase.verifyTrue(isequal(r.Limits, limits));
            testCase.verifyEmpty(r.CV);
            testCase.verifyEmpty(r.Importance);
            testCase.verifyEqual(height(r.Flags), 0);
            testCase.verifyEqual(r.Curation, patworks.Curation());
            testCase.verifyEqual(decisions(r), runScript(app.generateCode()));
            % The T² axis names this model, never Explore's PCA.
            app.showMap("t2q");
            testCase.verifyEqual(string(app.Axes.Map.XLabel.String), "PLS · 4 LV T²");
            % Nothing explained before Compute: the lower plot says how.
            app.showDrill("shapley");
            testCase.verifySubstring(string(control(app, 'DrillPrompt').String), "Press Shapley");
        end

        function plsResultIsIdenticalToTheGeneratedCode(testCase)
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.setExplain("Intervals", 6);
            app.setExplain("Permutations", 4);
            app.setExplain("Repeats", 2);
            app.setExplain("Background", 8);
            row = testRow(d, 5);
            app.selectSample(row);
            app.computeShapley();
            app.computeImportance();
            app.flag(row);                      % a test row: its statistics, "seen in test"
            app.flag(3, "Cuvette ""smudged""");
            r = app.result();
            testCase.verifyEqual(r.ShapleyRows, row);
            testCase.verifyNumElements(r.Shapley, 1);
            testCase.verifyEqual(r.Flags.Row, [3; row]);
            testCase.verifySubstring(r.Flags.Reason(2), "Q/Qlim");
            testCase.verifySubstring(r.Flags.Reason(2), "seen in test");
            testCase.verifyEqual(r.Flags.Reason(1), "Cuvette ""smudged""");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));

            % The Shapley call of the public API, with the groups and background of the code.
            [groups, names] = intervals(d, 6);
            calRows = find(r.Table.Training);
            pick = randperm(RandStream("mt19937ar", "Seed", 2300), numel(calRows), 8);
            expected = patworks.explain.permutationShapley(fitted, d.X(row, :), d.X(calRows(sort(pick)), :), ...
                VariableGroups=groups, VariableGroupNames=names, NumPermutations=4, Seed=2300, ...
                Metadata=struct("XAxis", d.Axis), MaxEvaluations=200000);
            testCase.verifyTrue(isequal(r.Shapley{1}, expected));
            testCase.verifyEqual(r.Shapley{1}.BaseValue + sum(r.Shapley{1}.Values), r.Table.Predicted(row), ...
                AbsTol=1e-8);
            testCase.verifyEqual(r.Shapley{1}.GroupNames(1), names(1));
        end

        function flagsAreAProposalNeverApplied(testCase)
            [d, fitted] = beerPLS();
            % The data was curated before (one scan out): rows are rows of the curated data.
            curation = patworks.Curation().excludeRows(d, 50, Reason="air");
            curated = apply(curation, d);
            cal = curated.role("calibration");
            fitted = fit(patworks.regression.PLS(NumComponents=3), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d, Curation=curation);
            testCase.verifyEqual(height(app.Table), d.NumSamples - 1);
            app.flag([2 52], "odd");
            r = app.result();
            % The proposal adds to the given curation; the window's data is unchanged.
            testCase.verifyEqual(height(r.Table), d.NumSamples - 1);
            roles = lower(string(d.Samples.Role([2 53])));
            reasons = ["odd"; "odd"];
            reasons(roles ~= "calibration") = reasons(roles ~= "calibration") + "; seen in " + ...
                roles(roles ~= "calibration");
            testCase.verifyEqual(r.Flags.Reason, reasons);
            expected = curation.excludeRows(d, [2 53], Reason=reasons);
            testCase.verifyEqual(r.Curation, expected);
            testCase.verifyEqual(apply(r.Curation, d).NumSamples, d.NumSamples - 3);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d, ...
                curation=curation));
            % Unflag, undo, redo.
            app.unflag(2);
            testCase.verifyEqual(app.Flags.Row, 52);
            app.undo();
            testCase.verifyEqual(app.Flags.Row, [2; 52]);
            testCase.verifyTrue(app.IsDirty);
            app.commit();
            testCase.verifyFalse(app.IsDirty);
        end

        function aFlagNamesItsScanInTheOriginalData(testCase)
            % Two scans per SampleID; the curation removed the first scan of
            % S1, so row 1 of the diagnosed data is scan 2 of S1 in the
            % original, and the proposal must name that scan.
            [d, ~] = beerPLS();
            samples = d.Samples;
            samples.SampleID = "S" + ceil((1:d.NumSamples).' / 2);
            d = patworks.SpectralData(d.X, Axis=d.Axis, AxisUnits=d.AxisUnits, Y=d.Y, Samples=samples);
            curation = patworks.Curation().excludeRows(d, 1, Reason="failed scan");
            curated = apply(curation, d);
            cal = curated.role("calibration");
            fitted = fit(patworks.regression.PLS(NumComponents=3), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d, Curation=curation);
            app.flag(1, "odd");
            r = app.result();
            testCase.verifyEqual(r.Flags.SampleID, "S1");
            testCase.verifyEqual(r.Flags.Row, 1);
            testCase.verifyEqual(r.Flags.Occurrence, 2, 'The scan is counted over the original data.');
            app.selectSample(1);
            testCase.verifySubstring(string(control(app, 'SampleText').Text), "S1 · row 1 · scan 2");
            testCase.verifyEqual(r.Curation, curation.excludeRows(d, 2, Reason=r.Flags.Reason));
            testCase.verifyEqual(r.Curation.ExcludedSamples.Occurrence, [1; 2]);
            testCase.verifyEqual(apply(r.Curation, d).NumSamples, d.NumSamples - 2);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d, ...
                curation=curation));
        end

        function latentModelsWithoutTheTriageSayWhy(testCase)
            % Tier 2 for PCR: scores and loadings of the fitted object; the
            % triage maps are empty and give the reason.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PCR(NumComponents=3)}), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d, Recipe=recipe);
            testCase.verifyEqual(app.MapKind, "scores");
            testCase.verifySubstring(app.Available.williams, "sampleDiagnostics");
            testCase.verifyEqual(app.Available.loadings, "");
            testCase.verifyEqual(app.Available.coefficients, "");
            app.showMap("williams");
            prompt = control(app, 'MapPlotPrompt');
            testCase.verifyEqual(string(prompt.Visible), "on");
            testCase.verifySubstring(string(prompt.String), "PLS regression only");
            app.showMap("scores");
            scores = transform(fitted.Steps{2}, transform(fitted.Steps{1}, d.X, Metadata=struct('XAxis', d.Axis)));
            testCase.verifyEqual(app.Views.Map.X, scores(:, 1), AbsTol=1e-10);
            app.showDrill("coefficients");
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData, fitted.Steps{2}.Coef(1, :), AbsTol=1e-12);
            % Cross-validation refits Recipe + PCR with the fitted settings.
            app.runCrossValidation();
            r = app.result();
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            model = patworks.Pipeline([recipe.Steps, {patworks.regression.PCR(NumComponents=3, Scale=false)}]);
            testCase.verifyTrue(isequal(r.CV, patworks.modelSelection.crossValidate(model, cal, ...
                cal.Y(:, 1), Splits=splits, Scoring="rmse", NJobs=1)));
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d, recipe=recipe));
        end

        function rangesOfTheRecipeAreShapleyGroups(testCase)
            % A RangeSelector (as VariableSelection hands it back): its ranges
            % and the gaps between them are the groups, in axis units.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            ranges = [1100 1400; 1600 1900];
            fitted = fit(patworks.Pipeline({patworks.preprocessing.RangeSelector(Ranges=ranges), ...
                patworks.regression.PLS(NumComponents=3)}), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d);
            app.setExplain("GroupBy", "ranges");
            app.setExplain("Repeats", 2);
            app.computeImportance();
            r = app.result();
            groups = r.Importance.VariableGroups;
            testCase.verifyEqual(sort([groups{:}]), 1:d.NumVariables, 'Every column in one group.');
            inRange = @(g) all(d.Axis(g) >= 1100 & d.Axis(g) <= 1400);
            testCase.verifyEqual(nnz(cellfun(inRange, groups)), 1);
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
        end

        function kernelAndTreeModelsShowTheirParameters(testCase)
            % Tier 1 and 3 for models without latent variables.
            [d, ~] = beerPLS();
            cal = d.role("calibration");
            lssvm = fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1));
            app = testCase.launch(lssvm, d);
            testCase.verifyEqual(app.MapKind, "alphas");
            testCase.verifyEqual(app.Views.Map.Y, lssvm.Alpha(:, 1), AbsTol=1e-12);
            testCase.verifySubstring(string(control(app, 'ModelText').Text), "Gamma 10");
            testCase.verifyNotEmpty(app.Available.scores);
            app.setExplain("Intervals", 4);
            app.setExplain("Repeats", 2);
            app.computeImportance();
            r = app.result();
            T = r.Table;
            testCase.verifyEqual(T.Predicted, predict(lssvm, d), AbsTol=1e-12);
            testCase.verifyEqual(T.Residual, T.Reference - T.Predicted);
            testCase.verifyEqual(T.Properties.VariableNames, ...
                {'Row', 'SampleID', 'Occurrence', 'Cohort', 'Training', 'Reference', 'Predicted', 'Residual'});
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=lssvm, data=d));
            % The importance is on the test rows, the held-out ones.
            testCase.verifyEqual(size(r.Importance.Importance), [4 2]);

            forest = fit(patworks.regression.RandomForest(NumTrees=10, NJobs=1), cal, cal.Y(:, 1));
            trees = testCase.launch(forest, d);
            testCase.verifyEqual(trees.DrillKind, "treeimportance");
            main = findall(trees.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData, reshape(forest.ImpurityImportance, 1, []));
            testCase.verifySubstring(string(control(trees, 'ModelText').Text), "OOBError");
            testCase.verifySubstring(trees.Available.alphas, "dual coefficients");
            testCase.verifySubstring(trees.Available.williams, "sampleDiagnostics");
            testCase.verifyEqual(decisions(trees.result()), runScript(trees.generateCode(), fitted=forest, data=d));
        end

        function classifiersExplainOneClassScore(testCase)
            d = irisWithTest();
            cal = d.role("calibration");
            y = string(cal.classLabels());
            fitted = fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)}), cal, y);
            app = testCase.launch(fitted, d);
            testCase.verifyEqual(app.Task, "classification");
            testCase.verifyEqual(app.MapKind, "scores");
            testCase.verifySubstring(app.Available.williams, "PLSDA");
            testCase.verifyEqual(app.Available.shapley, "");
            testCase.verifyEqual(app.PredictionKind, "score");
            app.setClass("virginica");
            testCase.verifyEqual(app.ClassLabel, "virginica");
            gateway = patworks.explain.PredictionGateway(fitted, ClassLabel="virginica", ...
                Metadata=struct("XAxis", d.Axis));
            testCase.verifyEqual(app.Views.Predictions.Y, predict(gateway, d.X), AbsTol=1e-12);
            app.selectSample(5);
            app.computeShapley();
            app.computeImportance();
            r = app.result();
            testCase.verifyEqual(r.Table.Predicted, string(predict(fitted, d)));
            testCase.verifyEqual(r.Table.Correct, r.Table.Reference == r.Table.Predicted);
            testCase.verifyEqual(r.Shapley{1}.Provenance.ClassLabel, "virginica");
            testCase.verifySubstring(lower(string(r.Importance.Scoring)), "accuracy");
            testCase.verifyEqual(decisions(r), runScript(app.generateCode(), fitted=fitted, data=d));
            % Cross-validation: stratified default splits, accuracy.
            app.runCrossValidation();
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=fitted, data=d));
        end

        function classifierParametersAreReadFromTheFittedObject(testCase)
            d = irisWithTest();
            cal = d.role("calibration");
            y = string(cal.classLabels());
            simca = fit(patworks.classification.SIMCA(NumComponents=2), cal, y);
            app = testCase.launch(simca, d);
            testCase.verifyEqual(app.MapKind, "simca");
            info = simca.diagnostics(d.X);
            testCase.verifyEqual(app.Views.Map.X, info.ReducedT2(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(app.Views.Map.Y, info.ReducedQ(:, 1), AbsTol=1e-12);
            % SIMCA has no continuous class score: no Shapley, and it says why.
            testCase.verifySubstring(app.Available.shapley, "no continuous class score");
            testCase.verifyError(@() app.computeShapley(), 'patworks:app:NotAvailable');
            testCase.verifyEqual(decisions(app.result()), runScript(app.generateCode(), fitted=simca, data=d));

            svm = fit(patworks.classification.SVMDA(Kernel="rbf", NJobs=1), cal, y);
            machines = testCase.launch(svm, d);
            testCase.verifyEqual(machines.MapKind, "alphas");
            counts = machines.Views.Map.Y;
            testCase.verifyEqual(numel(counts), cal.NumSamples);
            testCase.verifyTrue(all(counts >= 0 & counts <= numel(svm.BinaryModels)));
            used = sum(cellfun(@(m) numel(m.SupportIndices), svm.BinaryModels));
            testCase.verifyEqual(sum(counts), used);
            testCase.verifySubstring(string(control(machines, 'ModelText').Text), "binary machines");
        end

        function reopensAsItWasWithoutComputingAgain(testCase)
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            app.setExplain("Intervals", 4);
            app.setExplain("Repeats", 2);
            app.computeImportance();
            app.flag(7, "noisy");
            app.showMap("cooks");
            app.showDrill("spectrum");
            app.selectSample(7);
            r = app.result();
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "restore.mat");
            restore = r.Restore;
            save(file, "restore");
            loaded = load(file, "restore");
            again = testCase.launch(fitted, d, Restore=loaded.restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.MapKind, "cooks");
            testCase.verifyEqual(again.DrillKind, "spectrum");
            testCase.verifyEqual(again.Selected, 7);
            testCase.verifyTrue(isequaln(decisions(again.result()), decisions(r)));
            % Other inputs: the decisions, never a computation on opening.
            cal = d.role("calibration");
            other = fit(patworks.regression.PLS(NumComponents=2), cal, cal.Y(:, 1));
            changed = testCase.launch(other, d, Restore=loaded.restore);
            testCase.verifyEqual(changed.Restored, "state");
            testCase.verifyEqual(changed.Flags.Row, 7);
            testCase.verifyEmpty(changed.result().Importance);
        end

        function keysAndClicksSelectAndFlag(testCase)
            [d, fitted] = beerPLS();
            app = testCase.launch(fitted, d);
            key(app, 'downarrow');
            first = app.Selected;
            testCase.verifyEqual(first, app.Order(1), 'The most atypical sample first.');
            key(app, 'downarrow');
            testCase.verifyEqual(app.Selected, app.Order(2));
            key(app, 'f');
            testCase.verifyEqual(app.Flags.Row, app.Order(2));
            key(app, 'u');
            testCase.verifyEqual(height(app.Flags), 0);
            key(app, 'escape');
            testCase.verifyEqual(app.Selected, 0);
            % A click (press and release without moving) on a point of the map.
            view = app.Views.Map;
            view.simulateGesture("normal", [view.X(12), view.Y(12)]);
            testCase.verifyEqual(app.Selected, 12);
            testCase.verifyEqual(view.Highlighted, 12);
            testCase.verifyEqual(app.Views.Predictions.Highlighted, 12);
            % The lower plot shows the contributions of the selected sample.
            app.showDrill("qcontrib");
            C = patworks.diagnostics.modelContributions(fitted, d.X, Metadata=struct('XAxis', d.Axis));
            main = findall(app.Axes.Drill, 'Tag', 'DrillMain');
            testCase.verifyEqual(main.YData, C.QAmplitude(12, :), AbsTol=1e-12);
            key(app, 'rightarrow');
            testCase.verifyEqual(app.DrillKind, "t2contrib");
            close(app);
            testCase.verifyError(@() app.flag(1), 'patworks:app:Closed');
            testCase.verifyError(@() app.selectSample(1), 'patworks:app:Closed');
        end

        function invalidRequestsHaveIdentifiers(testCase)
            [d, fitted] = beerPLS();
            testCase.verifyError(@() patworks.app.Diagnostics([], d, Visible="off"), 'patworks:app:NoModel');
            unfitted = patworks.regression.PLS(NumComponents=2);
            testCase.verifyError(@() patworks.app.Diagnostics(unfitted, d, Visible="off"), 'patworks:app:NotFitted');
            testCase.verifyError(@() patworks.app.Diagnostics(fitted, d, Estimator="PCR", Visible="off"), ...
                'patworks:app:EstimatorMismatch');
            app = testCase.launch(fitted, d);
            testCase.verifyError(@() app.showMap("nope"), 'patworks:app:UnknownView');
            testCase.verifyError(@() app.selectSample(999), 'patworks:app:SampleIndex');
            testCase.verifyError(@() app.setExplain("Intervals", 99), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setClass("a"), 'patworks:app:NotClassifier');
            % A bare PLS has no preprocessing, so it cross-validates without Recipe=.
            app.runCrossValidation();
            testCase.verifyNotEmpty(app.result().CV);
            % A Pipeline with steps needs its recipe.
            cal = d.role("calibration");
            piped = fit(patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=2)}), ...
                cal, cal.Y(:, 1));
            noRecipe = testCase.launch(piped, d);
            testCase.verifyError(@() noRecipe.runCrossValidation(), 'patworks:app:NoCV');
        end

        function opensDenseDataWithinItsBudget(testCase)
            % 500 x 2000 with a hidden window: the open time of the PLS
            % triage, printed for the CI log (the gallery records the
            % visible one). Nothing is explained on opening.
            d = denseSpectra(500, 2000);
            cal = d.role("calibration");
            fitted = fit(patworks.regression.PLS(NumComponents=6), cal, cal.Y(:, 1));
            app = testCase.launch(fitted, d);
            parts = app.OpenSeconds;
            phases = app.Phases;
            opened = phases(phases.Action == "opened", :);
            fprintf(['Diagnostics opened 500 x 2000 (PLS, 6 LV) in %.2f s: inputs %.2f s, table %.2f s, ' ...
                'controls %.2f s, first draw %.2f s (%s)\n'], app.StartupSeconds, parts.Inputs, parts.Table, ...
                parts.Controls, app.Timings.TotalMs(1) / 1000, ...
                strjoin(opened.Phase + " " + round(opened.Ms) + " ms", ", "));
            testCase.log(1, sprintf('Diagnostics 500 x 2000 open: %.2f s', app.StartupSeconds));
            % The budget (GUI_SPEC section 5, 3 s) is set on the owner's
            % MATLAB Online. The hosted Windows runner is about twice as
            % slow as the Ubuntu one for the same window, so there it is
            % held to the worst case (WorstFactor x budget), as the status
            % bar colours it; everywhere else to the budget itself.
            budget = app.OpenBudgetMs / 1000;
            if ispc
                budget = budget * app.WorstFactor;
            end
            testCase.verifyLessThan(app.StartupSeconds, budget, ...
                sprintf('Opened in %.2f s: over %.1f s (GUI_SPEC section 5).', app.StartupSeconds, budget));
            r = app.result();
            testCase.verifyEmpty(r.Importance);
            testCase.verifyEmpty(r.Shapley);
            % Selecting: the first selection computes the contributions of
            % every row once; the next ones only index them.
            for row = [450 12 300]
                app.selectSample(row);
                phases = app.Phases;
                last = phases(phases.Action == app.Timings.Action(end), :);
                fprintf('Diagnostics select row %d (500 x 2000): %.0f ms (%s)\n', row, ...
                    app.Timings.TotalMs(end), strjoin(last.Phase + " " + round(last.Ms) + " ms", ", "));
            end
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Diagnostics(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end
    end
end

function [d, fitted] = beerPLS()
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=4), cal, cal.Y(:, 1));
end

function row = testRow(d, k)
    % Row of the data of the K-th test row.
    rows = find(lower(string(d.Samples.Role)) == "test");
    row = rows(k);
end

function d = irisWithTest()
    % All of iris, every fifth row a test row.
    d = patworks.datasets.load("iris");
    samples = d.Samples;
    samples.Role = repmat("calibration", d.NumSamples, 1);
    samples.Role(5:5:end) = "test";
    d = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples, Name="iris");
end

function [groups, names] = intervals(d, count)
    edges = round(linspace(1, d.NumVariables + 1, count + 1));
    groups = arrayfun(@(k) edges(k):edges(k + 1) - 1, 1:count, UniformOutput=false);
    names = strings(1, count);
    for k = 1:count
        names(k) = string(sprintf('%.5g–%.5g', d.Axis(edges(k)), d.Axis(edges(k + 1) - 1)));
        if strlength(d.AxisUnits) > 0
            names(k) = names(k) + " " + d.AxisUnits;
        end
    end
end

function d = denseSpectra(count, width)
    % Overlapping bands with scatter, offset, slope and noise (seeded); 80 % calibration.
    stream = RandStream('mt19937ar', 'Seed', 2718);
    axisValues = linspace(1000, 2500, width);
    centres = [1150; 1210; 1450; 1690; 1730; 1940; 2100; 2310];
    widths = [30; 45; 60; 25; 35; 50; 70; 40];
    pure = exp(-((axisValues - centres) ./ widths) .^ 2);
    amounts = 0.2 + rand(stream, count, numel(centres));
    scatter = 1 + 0.15 * randn(stream, count, 1);
    X = scatter .* (amounts * pure) + 0.1 * randn(stream, count, 1) + 0.002 * randn(stream, count, width);
    roles = repmat("calibration", count, 1);
    roles(5:5:end) = "test";
    d = patworks.SpectralData(X, Axis=axisValues, AxisUnits="nm", Y=amounts(:, 3), ...
        Samples=table(roles, 'VariableNames', {'Role'}));
end

function out = runScript(code, inputs)
    % Run generated code on the named inputs; return what it makes in the shape of result().
    %   The window was opened through launch (varargin), so the code names
    %   the model fitted and the data data.
    arguments
        code
        inputs.fitted = []
        inputs.data = []
        inputs.curation = []
        inputs.recipe = []
    end
    fitted = inputs.fitted; %#ok<NASGU>
    data = inputs.data; %#ok<NASGU>
    curation = inputs.curation; %#ok<NASGU>
    recipe = inputs.recipe; %#ok<NASGU>
    diagnostics = [];
    limits = [];
    cv = [];
    importance = [];
    shapley = [];
    shapleyRows = [];
    flags = [];
    proposal = [];
    eval(code);
    out = struct('Table', diagnostics, 'Limits', limits, 'CV', cv, 'Importance', importance, ...
        'Shapley', {shapley}, 'ShapleyRows', shapleyRows, 'Flags', flags, 'Curation', proposal);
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

function key(app, name, modifiers)
    if nargin < 3
        modifiers = {};
    end
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end
