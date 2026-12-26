classdef AppWorkflowStateTest < matlab.unittest.TestCase
    %AppWorkflowStateTest - The graphics-free state of an app workflow
    %   patworks.app.WorkflowState records what the windows hand back, one
    %   stage at a time, derives Data from the untouched original, tracks
    %   stale stages by stamps (also when several windows are open at
    %   once) and writes one script whose eval gives every stored stage
    %   again (isequal). The fitted values it stores are made here by
    %   independent public calls, never by the state.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function startsWithTheOriginalAndEmptyStages(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            testCase.verifyEqual(ws.DataName, "d");
            testCase.verifyEqual(ws.Original, d);
            testCase.verifyEqual(ws.Data, d);
            testCase.verifyEqual(ws.Calibration, d.role("calibration"));
            testCase.verifyEqual(ws.Task, "regression");
            cal = d.role("calibration");
            testCase.verifyEqual(responses(ws), cal.Y(:, 1));
            testCase.verifyEqual(status(ws, "data"), "done");
            for stage = ["explore" "splits" "recipe" "selection" "model"]
                testCase.verifyEqual(status(ws, stage), "empty", stage);
                testCase.verifyFalse(isStale(ws, stage), stage);
            end
            table_ = overview(ws);
            testCase.verifyEqual(table_.Stage, ws.StageNames.');
            testCase.verifyEmpty(staleStages(ws));
            testCase.verifyEmpty(modelRecipe(ws));
            % An expression gets the default name; DataName= overrides.
            unnamed = patworks.app.WorkflowState(d.rows(1:10));
            testCase.verifyEqual(unnamed.DataName, "data");
            named = patworks.app.WorkflowState(d, DataName="beer");
            testCase.verifyEqual(named.DataName, "beer");
        end

        function dataIsTheCurationAppliedToTheOriginal(testCase)
            d = patworks.datasets.load("beer");
            curation = patworks.Curation().excludeSamples(d.SampleID(2), Reason="air") ...
                .excludeRange(1880, 2250);
            ws = patworks.app.WorkflowState(d);
            ws = setCuration(ws, curation);
            testCase.verifyEqual(ws.Curation, curation);
            testCase.verifyEqual(ws.Data, curation.apply(d));
            testCase.verifyEqual(ws.Original, d, 'The original is kept as given.');
            % A Data result for other data is refused, the right one accepted.
            testCase.verifyError(@() accept(ws, "Data", struct('Data', d.rows(1:20), ...
                'Curation', curation)), 'patworks:app:OtherData');
            restore = struct('Window', "Data");
            back = accept(ws, "Data", struct('Data', d, 'Curation', patworks.Curation(), ...
                'SuggestedFirstStep', [], 'Restore', restore));
            testCase.verifyEqual(back.Data, d);
            testCase.verifyEqual(back.Restores.data, restore, 'Restore is kept to reopen the window.');
            cleared = clearStage(ws, "data");
            testCase.verifyEqual(cleared.Curation, patworks.Curation());
        end

        function curationMakesOnlyItsDependentsStale(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            ws = useDefaultSplits(ws);
            ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
            testCase.verifyEqual([status(ws, "splits"), status(ws, "recipe")], ["done" "done"]);

            % Excluding a scan changes the rows: splits stale, recipe not.
            rowsCut = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(3)));
            testCase.verifyTrue(isStale(rowsCut, "splits"));
            testCase.verifyFalse(isStale(rowsCut, "recipe"));
            testCase.verifyEqual(staleStages(rowsCut), "splits");
            % Cutting a range changes the columns: recipe stale, splits not.
            columnsCut = setCuration(ws, patworks.Curation().excludeRange(1880, 2250));
            testCase.verifyFalse(isStale(columnsCut, "splits"));
            testCase.verifyTrue(isStale(columnsCut, "recipe"));
            % A reason alone changes neither.
            excluded = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(3), Reason="a"));
            reworded = setCuration(excluded, excluded.Curation.excludeSamples(d.SampleID(3), Reason="b"));
            testCase.verifyEqual(reworded.Stamps, excluded.Stamps);
            % Nothing is recomputed: the stale splits keep their value until set again.
            testCase.verifyEqual(rowsCut.Splits, ws.Splits);
            fresh = useDefaultSplits(rowsCut);
            testCase.verifyFalse(isStale(fresh, "splits"));
            testCase.verifyEqual(numel(fresh.Splits(1).TrainIndices) + numel(fresh.Splits(1).TestIndices), ...
                fresh.Calibration.NumSamples);
        end

        function staleSpreadsDownstreamAndSettingAgainClearsIt(testCase)
            [ws, parts] = regressionWorkflow();
            testCase.verifyEmpty(staleStages(ws));
            testCase.verifyEqual(modelRecipe(ws), patworks.Pipeline([parts.recipe.Steps, {parts.selector}]));
            % A new recipe: selection and model are stale, splits are not.
            other = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.MSC()}));
            testCase.verifyEqual(staleStages(other), ["selection" "model"]);
            % The same recipe again changes nothing.
            same = setRecipe(ws, parts.recipe);
            testCase.verifyEmpty(staleStages(same));
            testCase.verifyEqual(same.Stamps.recipe, ws.Stamps.recipe);
            % A stale upstream stage makes everything after it stale.
            cut = setCuration(ws, ws.Curation.excludeRange(1880, 2250));
            testCase.verifyEqual(staleStages(cut), ["recipe" "selection" "model"]);
            % Clearing the selection: the model that used it is stale.
            cleared = clearStage(ws, "selection");
            testCase.verifyEqual(status(cleared, "selection"), "empty");
            testCase.verifyTrue(isStale(cleared, "model"));
            % Another response or task makes the model stale.
            testCase.verifyFalse(isStale(setTask(ws, "regression", Response=1), "model"));
            testCase.verifyTrue(isStale(setTask(ws, "classification"), "model"));
        end

        function severalWindowsOpenAtOnceUseInputStamps(testCase)
            % The Workbench takes the input stamps when a window opens and
            % passes them back when its result is accepted.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            ws = useDefaultSplits(ws);
            recipeTicket = inputStamps(ws, "recipe");
            modelTicket = inputStamps(ws, "model");
            testCase.verifyEqual(sort(string(fieldnames(modelTicket))).', ...
                sort(["rows" "columns" "task" "splits" "recipe" "selection"]));

            % While both windows are open, Data cuts a range and is accepted first.
            ws = setCuration(ws, patworks.Curation().excludeRange(1880, 2250));
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            ws = accept(ws, "Preprocessing", struct('Recipe', recipe, 'Fitted', [], ...
                'Processed', [], 'TestProcessed', [], 'Restore', []), InputStamps=recipeTicket);
            testCase.verifyEqual(ws.Recipe, recipe);
            testCase.verifyTrue(isStale(ws, "recipe"), ...
                'The recipe was chosen on the uncut spectra: stale as soon as it is accepted.');

            % The model window was opened before the recipe: its result is
            % stored as it is (other splits are not an error then), and stale.
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=3)});
            ws = setModel(ws, model, InputStamps=modelTicket);
            testCase.verifyEqual(ws.Model, model);
            testCase.verifyTrue(isStale(ws, "model"));
            % The same result accepted with the current stamps is current.
            ws = setRecipe(ws, recipe);
            testCase.verifyFalse(isStale(ws, "recipe"));
            ws = setModel(ws, model, InputStamps=inputStamps(ws, "model"));
            testCase.verifyFalse(isStale(ws, "model"));
            % A ticket for another stage is refused.
            testCase.verifyError(@() setRecipe(ws, recipe, InputStamps=modelTicket), ...
                'patworks:app:InputStamps');
        end

        function windowResultsGoToTheirStages(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            n = ws.Calibration.NumSamples;
            splits = patworks.modelSelection.makeSplits(n, Method="contiguous", NumFolds=4);
            % CVScheme: Splits and the makeSplits options that make them.
            bare = accept(ws, "CVScheme", splits);
            testCase.verifyEqual(bare.Splits, splits);
            testCase.verifyEmpty(bare.SplitsScheme);
            scheme = struct('Method', "contiguous", 'NumFolds', 4);
            wrapped = accept(ws, "CVScheme", struct('Splits', splits, 'Checks', [], ...
                'Scheme', scheme, 'Restore', struct('Window', "CVScheme")));
            testCase.verifyEqual(wrapped.SplitsScheme, scheme);
            testCase.verifyEqual(wrapped.Restores.splits.Window, "CVScheme");
            % The same splits again with another Restore are no change.
            again = accept(wrapped, "CVScheme", struct('Splits', splits, 'Checks', [], ...
                'Scheme', scheme, 'Restore', struct('Window', "CVScheme", 'Other', 1)));
            testCase.verifyEqual(again.Stamps, wrapped.Stamps);

            % VariableSelection: its Selection struct, made on WS.Splits and WS.Recipe.
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            wrapped = setRecipe(wrapped, recipe);
            selector = patworks.featureSelection.FoldPLSSelector(Method="vip", ...
                SupportModel=patworks.regression.PLS(NumComponents=2));
            selection = struct('Kind', "selector", 'Step', selector, 'Ranges', zeros(0, 2));
            vs = struct('Data', [], 'Splits', splits, 'Runs', [], 'Threshold', 0.5, 'Selected', 1, ...
                'Regions', [], 'Decision', "selector", 'Selection', selection, ...
                'Recipe', patworks.Pipeline([recipe.Steps, {selector}]), 'Restore', []);
            chosen = accept(wrapped, "VariableSelection", vs);
            testCase.verifyEqual(chosen.Selection, selection);
            ranges = [500 900; 1100 1300];
            rangeStep = patworks.preprocessing.RangeSelector(Ranges=ranges);
            vs.Decision = "ranges";
            vs.Selection = struct('Kind', "ranges", 'Step', rangeStep, 'Ranges', ranges);
            vs.Recipe = patworks.Pipeline([recipe.Steps, {rangeStep}]);
            ranged = accept(wrapped, "VariableSelection", vs);
            testCase.verifyEqual(ranged.Selection.Ranges, ranges);
            testCase.verifySubstring(generateCode(ranged), ...
                "selector = patworks.preprocessing.RangeSelector(Ranges=[500, 900; 1100, 1300]);");
            vs.Decision = "dismissed";
            vs.Selection = struct('Kind', "none", 'Step', [], 'Ranges', zeros(0, 2));
            vs.Recipe = recipe;
            dismissed = accept(wrapped, "VariableSelection", vs);
            testCase.verifyEqual(dismissed.Selection.Kind, "none");
            testCase.verifyEqual(status(dismissed, "selection"), "done");
            % Nothing decided: no stage is set, the window can be reopened.
            vs.Decision = "none";
            vs.Restore = 11;
            undecided = accept(wrapped, "VariableSelection", vs);
            testCase.verifyEqual(status(undecided, "selection"), "empty");
            testCase.verifyEqual(undecided.Restores.selection, 11);
            kept = accept(chosen, "VariableSelection", vs);
            testCase.verifyEqual(kept.Selection, selection, 'An undecided result keeps the decision made.');
            % A selection made on other folds or another recipe is refused while current.
            vs.Decision = "selector";
            vs.Selection = selection;
            vs.Recipe = patworks.Pipeline({selector});
            testCase.verifyError(@() accept(wrapped, "VariableSelection", vs), 'patworks:app:OtherRecipe');
            vs.Recipe = patworks.Pipeline([recipe.Steps, {selector}]);
            vs.Splits = patworks.modelSelection.makeSplits(n, Method="venetian", NumFolds=3);
            testCase.verifyError(@() accept(wrapped, "VariableSelection", vs), 'patworks:app:CVSplits');
            % With an old ticket it is stored, stale.
            ticket = inputStamps(wrapped, "selection");
            moved = setRecipe(wrapped, patworks.Pipeline({patworks.preprocessing.MSC()}));
            late = accept(moved, "VariableSelection", vs, InputStamps=ticket);
            testCase.verifyTrue(isStale(late, "selection"));

            % Explore is kept without its Restore; nothing depends on it.
            pca = patworks.decomposition.PCA(NumComponents=2);
            samples = struct('Row', 3, 'SampleID', "S3", 'Occurrence', 1);
            explored = accept(ws, "Explore", struct('PCA', pca, 'Fitted', [], 'T2', [], 'Q', [], ...
                'Map', [], 'Samples', samples, 'Restore', 7));
            testCase.verifyEqual(explored.Explore.Samples, samples);
            testCase.verifyFalse(isfield(explored.Explore, 'Restore'));
            testCase.verifyEqual(explored.Restores.explore, 7);
            testCase.verifyEqual(status(explored, "explore"), "done");
            testCase.verifyFalse(isStale(setRecipe(explored, recipe), "explore"));

            % Model and Classification set the task; test results are recorded.
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
            r = struct('Model', model, 'Fitted', [], 'CV', [], 'Curve', [], 'TestPredicted', [1; 2], ...
                'Response', 1, 'Splits', splits, 'CVOptions', struct('Scoring', "rmse", 'NJobs', 1, ...
                'Seed', 2300), 'Restore', []);
            modelled = accept(bare, "Model", r);
            testCase.verifyEqual(modelled.Task, "regression");
            testCase.verifyEqual(modelled.CVOptions, r.CVOptions);
            testCase.verifyGreaterThan(modelled.TestSeenAt, 0);
            testCase.verifySubstring(generateCode(modelled), "after results on the test rows were seen");
            % Transformed test spectra are not test results.
            r.TestPredicted = [];
            r.TestProcessed = [1; 2];
            processedOnly = accept(bare, "Model", r);
            testCase.verifyEqual(processedOnly.TestSeenAt, 0);
            % A model made with another recipe is refused while its inputs are current.
            otherRecipe = r;
            otherRecipe.Model = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.verifyError(@() accept(bare, "Model", otherRecipe), 'patworks:app:OtherRecipe');
            % A model made on other splits is refused while its inputs are current.
            r.Splits = patworks.modelSelection.makeSplits(n, Method="venetian", NumFolds=4);
            testCase.verifyError(@() accept(bare, "Model", r), 'patworks:app:CVSplits');

            testCase.verifyError(@() accept(ws, "Plot", struct()), 'patworks:app:UnknownWindow');
            testCase.verifyError(@() accept(ws, "Model", struct('Model', model)), 'patworks:app:ResultShape');
            testCase.verifyError(@() status(ws, "tuning"), 'patworks:app:UnknownStage');
            testCase.verifyError(@() setRecipe(ws, 3), 'patworks:app:Recipe');
        end

        function splitsAreCheckedAgainstTheCalibrationRows(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            n = ws.Calibration.NumSamples;
            testCase.verifyError(@() setSplits(ws, patworks.modelSelection.makeSplits(n + 5, ...
                Method="venetian", NumFolds=5)), 'patworks:app:SplitsRows');
            splits = patworks.modelSelection.makeSplits(n, Method="kfold", NumFolds=4, Seed=7);
            testCase.verifyError(@() setSplits(ws, splits, Scheme=struct('Method', "kfold", ...
                'NumFolds', 4)), 'patworks:app:SplitsScheme');
            testCase.verifyError(@() setSplits(ws, struct('a', 1)), 'patworks:app:Splits');
            ok = setSplits(ws, splits, Scheme=struct('Method', "kfold", 'NumFolds', 4, 'Seed', 7));
            testCase.verifyEqual(ok.Splits, splits);
            % A CV needs the workflow's splits and must use them.
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
            cal = ws.Calibration;
            cv = patworks.modelSelection.crossValidate(model, cal, responses(ws), Splits=splits, NJobs=1);
            testCase.verifyError(@() setModel(ws, model, CV=cv), 'patworks:app:NoSplits');
            other = useDefaultSplits(ws);
            testCase.verifyError(@() setModel(other, model, CV=cv), 'patworks:app:CVSplits');
            withCV = setModel(ok, model, CV=cv);
            testCase.verifyEqual(withCV.CV, cv);
        end

        function cvOnOtherValidationRowsIsRefused(testCase)
            % Regression: setModel compared the training rows only, so a CV
            % of design B (train 1-24, score 33-40) was stored on design A
            % (train 1-24, score 25-32): stored RMSE 2.29626003557, the
            % script's replay 1.61885730567. Both numbers were recomputed
            % independently (NumPy NIPALS PLS, 2 components, mean centred,
            % on the 40 beer calibration spectra).
            [d, ws, cal, y, model] = beerPLS();
            testCase.assertEqual(cal.NumSamples, 40);
            designA = struct('TrainIndices', (1:24).', 'TestIndices', (25:32).');
            designB = struct('TrainIndices', (1:24).', 'TestIndices', (33:40).');
            cvA = patworks.modelSelection.crossValidate(model, cal, y, Splits=designA, ...
                Scoring="rmse", NJobs=1);
            cvB = patworks.modelSelection.crossValidate(model, cal, y, Splits=designB, ...
                Scoring="rmse", NJobs=1);
            testCase.verifyEqual(cvA.Score, 1.61885730567, "RMSE scored on rows 25-32", AbsTol=1e-9);
            testCase.verifyEqual(cvB.Score, 2.29626003557, "RMSE scored on rows 33-40", AbsTol=1e-9);
            testCase.verifyEqual(cvA.Score, sqrt(mean((cvA.PooledPredictions - y(25:32)).^2)), ...
                "pooled RMSE from the predictions", AbsTol=1e-12);

            ws = setSplits(ws, designA);   % partial coverage: 8 of 40 rows are validated
            fitted = fit(model, cal, y);
            ok = setModel(ws, model, Fitted=fitted, CV=cvA);
            % Another design is refused, with or without Splits=A, also
            % through accept, and the state keeps what it had.
            testCase.verifyError(@() setModel(ok, model, 'Fitted', fitted, 'CV', cvB), 'patworks:app:CVSplits');
            testCase.verifyError(@() setModel(ok, model, 'Fitted', fitted, 'CV', cvB, 'Splits', designA), ...
                'patworks:app:CVSplits');
            r = struct('Model', model, 'Fitted', fitted, 'CV', cvB, 'Splits', designA, 'Response', 1, ...
                'CVOptions', struct('Scoring', "rmse", 'NJobs', 1, 'Seed', 2300), 'Restore', []);
            testCase.verifyError(@() accept(ok, "Model", r), 'patworks:app:CVSplits');
            testCase.verifyError(@() setModel(ws, model, 'CV', cvB), 'patworks:app:CVSplits');
            testCase.verifyEqual(status(ws, "model"), "empty", 'A refused CV sets nothing.');
            testCase.verifyEqual(ok.CV, cvA);
            testCase.verifyEqual(status(ok, "model"), "done");

            % The valid control: the script scores the same rows alike.
            code = generateCode(ok);
            testCase.verifySubstring(code, "Splits=splits");
            got = runScript(code, d);
            testCase.verifyEqual(got.splits, designA);
            testCase.verifyEqual(got.cv.PooledSampleIndices, (25:32).');
            testCase.verifyEqual(got.cv.PooledPredictions, cvA.PooledPredictions, ...
                "every held-out prediction", AbsTol=1e-12);
            testCase.verifyEqual(got.cv.FoldScores, cvA.FoldScores, "fold scores", AbsTol=1e-12);
            testCase.verifyEqual(got.cv.Score, 1.61885730567, "replayed RMSE", AbsTol=1e-9);
            testCase.verifyTrue(isequal(got.cv, ok.CV), 'cv');
            testCase.verifyTrue(isequal(got.fitted, ok.Fitted), 'fitted');

            % Folds in another order: the same rows, another fold identity.
            ws5 = setSplits(ws, patworks.modelSelection.makeSplits(40, Method="venetian", NumFolds=5));
            reversed = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws5.Splits(end:-1:1), ...
                Scoring="rmse", NJobs=1);
            testCase.verifyError(@() setModel(ws5, model, 'CV', reversed), 'patworks:app:CVSplits');

            % Without retained indices the result's Splits still name the
            % rows; with no validation rows kept at all it cannot be checked.
            quiet = patworks.modelSelection.crossValidate(model, cal, y, Splits=designA, ...
                Scoring="rmse", NJobs=1, ReturnIndices=false);
            kept = setModel(ws, model, CV=quiet);
            quietCode = generateCode(kept);
            testCase.verifySubstring(quietCode, "ReturnIndices=false");
            quietRun = runScript(quietCode, d);
            testCase.verifyTrue(isequal(quietRun.cv, quiet), 'cv without indices');
            bare = rmfield(quiet, {'Splits', 'TestIndices', 'PooledSampleIndices'});
            testCase.verifyError(@() setModel(ws, model, 'CV', bare), 'patworks:app:CVUnverified');
            otherB = rmfield(cvB, {'Splits', 'TestIndices', 'TrainIndices'});
            testCase.verifyError(@() setModel(ws, model, 'CV', otherB), 'patworks:app:CVSplits', ...
                'PooledSampleIndices alone names the rows 33-40.');

            % Weights on a partial design: rows never validated get weight
            % 0 in the script, which does not change the score.
            w = (1:40).';
            weighted = patworks.modelSelection.crossValidate(model, cal, y, Splits=designA, ...
                Scoring="rmse", NJobs=1, SampleWeights=w);
            partial = setModel(ws, model, CV=weighted);
            partialCode = generateCode(partial);
            testCase.verifySubstring(partialCode, "never validated are written with weight 0");
            partialRun = runScript(partialCode, d);
            replay = partialRun.cv;
            residual = weighted.PooledPredictions - y(25:32);
            testCase.verifyEqual(replay.Score, sqrt(sum(w(25:32) .* residual.^2) / sum(w(25:32))), ...
                "weighted RMSE on rows 25-32", AbsTol=1e-12);
            testCase.verifyTrue(isequal(replay, weighted), 'weighted cv on a partial design');
        end

        function logicalMaskSplitsAreRowNumbers(testCase)
            % Regression: a legal logical-mask design was scored correctly
            % by crossValidate and then refused by the workflow handoff.
            [d, ws, cal, y, model] = beerPLS();
            rows = (1:40).';
            mask = struct('TrainIndices', rows <= 24, 'TestIndices', rows >= 25 & rows <= 32);
            masked = setSplits(ws, mask);
            testCase.verifyEqual(masked.Splits(1).TrainIndices, (1:24).');
            testCase.verifyEqual(masked.Splits(1).TestIndices, (25:32).');
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=mask, Scoring="rmse", NJobs=1);
            masked = setModel(masked, model, CV=cv);
            testCase.verifyEqual(status(masked, "model"), "done");
            got = runScript(generateCode(masked), d);
            testCase.verifyTrue(isequal(got.cv, cv), 'cv');
            % Numeric indices are kept as given, in their order.
            unordered = struct('TrainIndices', [24; 1; 2], 'TestIndices', [32; 25]);
            kept = setSplits(ws, unordered);
            testCase.verifyEqual(kept.Splits, unordered);
        end

        function invalidSplitsLeaveTheStageAsItWas(testCase)
            % Regression: setSplits marked these done; crossValidate then
            % refused every one. They are now refused before any change.
            d = patworks.datasets.load("beer");
            fresh = patworks.app.WorkflowState(d);
            ws = useDefaultSplits(fresh);
            ticket = inputStamps(ws, "splits");
            ws = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(1)));
            ws = useDefaultSplits(ws);
            overlap = struct('TrainIndices', (1:24).', 'TestIndices', (24:32).');
            repeated = struct('TrainIndices', [1; 2; 2; 3], 'TestIndices', (25:32).');
            zero = struct('TrainIndices', (0:24).', 'TestIndices', (25:32).');
            gap = struct('TrainIndices', (1:24).', 'TestIndices', (25:32).', 'GapIndices', (20:24).');
            shortMask = struct('TrainIndices', true(3, 1), 'TestIndices', [false; false; true]);
            cases = {overlap, repeated, zero, gap, shortMask};
            names = ["overlap" "repeated row" "index 0" "gap overlapping training" "short mask"];
            for k = 1:numel(cases)
                testCase.verifyError(@() setSplits(ws, cases{k}), 'patworks:app:Splits', names(k));
                testCase.verifyError(@() setSplits(fresh, cases{k}), 'patworks:app:Splits', names(k));
                if k < numel(cases)   % made on other rows (an old ticket): checked all the same
                    testCase.verifyError(@() setSplits(ws, cases{k}, 'InputStamps', ticket), ...
                        'patworks:app:Splits', names(k));
                end
            end
            testCase.verifyEqual(status(fresh, "splits"), "empty");
            testCase.verifyEqual(status(ws, "splits"), "done");
            % A gap that overlaps nothing is accepted.
            fine = struct('TrainIndices', (1:20).', 'TestIndices', (25:32).', 'GapIndices', (21:24).');
            testCase.verifyEqual(status(setSplits(fresh, fine), "splits"), "done");
        end

        function weightedCVIsReplayedWithItsWeights(testCase)
            % Regression: with the options read from the CV, the script
            % dropped the sample weights: unweighted RMSE 2.54645981451
            % instead of the weighted 2.30857889437 (beer calibration,
            % five venetian folds, 2-component PLS, weights 1..40 in
            % calibration order; both recomputed independently with
            % NumPy). The expected scores below are computed here from
            % the predictions and the weights.
            [d, ws, cal, y, model] = beerPLS();
            splits = patworks.modelSelection.makeSplits(40, Method="venetian", NumFolds=5);
            ws = setSplits(ws, splits, Scheme=struct('Method', "venetian", 'NumFolds', 5));
            w = (1:40).';
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
                Scoring="rmse", NJobs=1, SampleWeights=w);
            rows = cv.PooledSampleIndices;
            residual = cv.PooledPredictions - y(rows);
            weightedRMSE = @(weights) sqrt(sum(weights(rows) .* residual.^2) / sum(weights(rows)));
            expected = weightedRMSE(w);
            testCase.verifyEqual(expected, 2.30857889437, "weighted RMSECV", AbsTol=1e-9);
            testCase.verifyEqual(sqrt(mean(residual.^2)), 2.54645981451, "unweighted RMSECV", AbsTol=1e-9);
            testCase.verifyEqual(cv.Score, expected, "crossValidate's weighted score", AbsTol=1e-12);

            % Options read from the CV (CVOptions=[]).
            inferred = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
            code = generateCode(inferred);
            testCase.verifySubstring(code, "SampleWeights=");
            got = runScript(code, d);
            testCase.verifyEqual(got.cv.Score, expected, "replayed weighted RMSECV", AbsTol=1e-12);
            testCase.verifyEqual(got.cv.PooledWeights, w(rows));
            testCase.verifyTrue(isequal(got.cv, inferred.CV), 'cv');

            % Explicit options: they must hold the weights the CV used.
            options = struct('Scoring', "rmse", 'NJobs', 1, 'SampleWeights', w);
            explicit = setModel(ws, model, CV=cv, CVOptions=options);
            explicitRun = runScript(generateCode(explicit), d);
            testCase.verifyEqual(explicitRun.cv.Score, expected, "replay with explicit options", AbsTol=1e-12);
            testCase.verifyError(@() setModel(ws, model, 'CV', cv, ...
                'CVOptions', struct('Scoring', "rmse", 'NJobs', 1)), 'patworks:app:CVOptions');
            other = w;
            other(3) = 30;
            testCase.verifyError(@() setModel(ws, model, 'CV', cv, ...
                'CVOptions', struct('Scoring', "rmse", 'NJobs', 1, 'SampleWeights', other)), ...
                'patworks:app:CVOptions');

            % One weight changed, predictions fixed: the replayed score
            % moves by exactly the independently computed amount.
            perturbed = w;
            perturbed(7) = 70;
            cv7 = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
                Scoring="rmse", NJobs=1, SampleWeights=perturbed);
            testCase.verifyEqual(cv7.PooledPredictions, cv.PooledPredictions, ...
                "weights do not change the predictions");
            got7 = runScript(generateCode(setModel(ws, model, CV=cv7)), d);
            testCase.verifyEqual(got7.cv.Score - got.cv.Score, weightedRMSE(perturbed) - expected, ...
                "score change from one weight", AbsTol=1e-12);
            testCase.verifyEqual(got7.cv.Score - got.cv.Score, 3.35854596545 - 2.30857889437, ...
                "score change (NumPy)", AbsTol=1e-9);

            % All weights one: the unweighted score.
            ones40 = ones(40, 1);
            cv1 = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
                Scoring="rmse", NJobs=1, SampleWeights=ones40);
            got1 = runScript(generateCode(setModel(ws, model, CV=cv1)), d);
            testCase.verifyEqual(got1.cv.Score, sqrt(mean(residual.^2)), "all-ones weights", AbsTol=1e-12);
            testCase.verifyEqual(got1.cv.PooledWeights, ones40(rows));
        end

        function fittedModelMustBeTheFitOnTheResponses(testCase)
            % Regression: a pipeline fitted on y + 10 was accepted; its
            % predictions are 10 higher than those of the fit the script
            % makes (fit on y).
            [~, ws, cal, y, model] = beerPLS();
            ws = useDefaultSplits(ws);
            shifted = fit(model, cal, y + 10);
            right = fit(model, cal, y);
            testCase.verifyEqual(mean(predict(shifted, cal) - predict(right, cal)), 10, ...
                "the shifted fit predicts 10 higher", AbsTol=1e-8);
            testCase.verifyError(@() setModel(ws, model, 'Fitted', shifted), 'patworks:app:FittedModel');
            threeLVs = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=3)}), cal, y);
            testCase.verifyError(@() setModel(ws, model, 'Fitted', threeLVs), 'patworks:app:FittedModel');
            testCase.verifyEqual(status(ws, "model"), "empty");
            ok = setModel(ws, model, Fitted=right);
            testCase.verifyEqual(status(ok, "model"), "done");
            % With an old ticket nothing is checked: the stage is stale.
            ticket = inputStamps(ws, "model");
            moved = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
            late = setModel(moved, model, Fitted=shifted, InputStamps=ticket);
            testCase.verifyTrue(isStale(late, "model"));
        end

        function missingResponseIsANamedErrorAtTheModel(testCase)
            % Regression: Response=2 on one-response beer failed with
            % MATLAB:badsubscript when y was read.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d, Response=2);
            % The stages without y work.
            ws = useDefaultSplits(ws);
            ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
            testCase.verifyEqual(status(ws, "splits"), "done");
            code = generateCode(ws);
            testCase.verifyFalse(contains(code, "y = "), 'No responses to read.');
            testCase.verifyError(@() responses(ws), 'patworks:app:Response');
            model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=2)});
            testCase.verifyError(@() setModel(ws, model), 'patworks:app:Response');
            testCase.verifyEqual(status(ws, "model"), "empty");
            % Spectra without Y.
            unlabelled = patworks.SpectralData(d.X, Axis=d.Axis, Samples=d.Samples, Name=d.Name);
            bare = useDefaultSplits(patworks.app.WorkflowState(unlabelled));
            testCase.verifyEqual(status(bare, "splits"), "done");
            testCase.verifyError(@() responses(bare), 'patworks:app:NoResponse');
            testCase.verifyError(@() setModel(bare, model), 'patworks:app:NoResponse');
        end

        function scriptReproducesARegressionWorkflow(testCase)
            [ws, parts] = regressionWorkflow();
            code = generateCode(ws);
            testCase.verifySubstring(code, "recipe = patworks.Pipeline({");
            testCase.verifySubstring(code, "model = patworks.Pipeline([recipe.Steps, {selector}, {");
            testCase.verifySubstring(code, "Seed=2300");
            got = runScript(code, parts.d);
            testCase.verifyEqual(got.curated, ws.Data);
            testCase.verifyEqual(got.cal, ws.Calibration);
            testCase.verifyEqual(got.y, responses(ws));
            testCase.verifyEqual(got.splits, ws.Splits);
            testCase.verifyEqual(got.recipe, ws.Recipe);
            testCase.verifyEqual(got.selector, ws.Selection.Step);
            testCase.verifyEqual(got.model, ws.Model);
            testCase.verifyTrue(isequal(got.fitted, ws.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, ws.CV), 'cv');
            testCase.verifyEqual(got.d, parts.d, 'The script leaves the original as it was.');
        end

        function scriptReadsTheFileOfFromFile(testCase)
            % A workflow started from a file: the script begins with the
            % same reader call and makes every stage from the file again.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "beer part.csv");
            beer = patworks.datasets.load("beer");
            rows = 1:30;
            columns = 1:10:beer.NumVariables;
            T = [table("s" + string(rows.'), beer.Y(rows, 1), [1:15, 1:15].', ...
                VariableNames=["SampleID" "Extract" "Batch"]), ...
                array2table(beer.X(rows, columns), VariableNames=string(beer.Axis(columns)))];
            writetable(T, file);
            ws = patworks.app.WorkflowState.fromFile(file, ResponseColumns="Extract", DataName="d");
            testCase.verifyEqual(ws.Source.Reader, "readTable");
            testCase.verifyEqual(ws.Source.Options, struct('ResponseColumns', "Extract"));
            testCase.verifyEqual(ws.Original, patworks.io.readTable(file, ResponseColumns="Extract"));
            testCase.verifyEqual(ws.Original.Y, beer.Y(rows, 1), 'AbsTol', 1e-12);
            auto = patworks.app.WorkflowState.fromFile(file, ResponseColumns="auto");
            testCase.verifyEqual(auto.Source.Options.ResponseColumns, ["Extract" "Batch"], ...
                '"auto": every numeric column besides the spectra and SampleID.');
            testCase.verifyEqual(auto.DataName, "beerPart");

            ws = useDefaultSplits(ws);
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            ws = setRecipe(ws, recipe);
            model = patworks.Pipeline([recipe.Steps, {patworks.regression.PLS(NumComponents=2)}]);
            cal = ws.Calibration;
            y = responses(ws);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
            ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
            code = generateCode(ws);
            testCase.verifySubstring(code, "d = patworks.io.readTable(""" + ws.Source.File + """, ResponseColumns=""Extract"");");
            got = runScript(code, []);
            testCase.verifyEqual(got.d, ws.Original, 'The script reads the file again.');
            testCase.verifyEqual(got.curated, ws.Data);
            testCase.verifyEqual(got.splits, ws.Splits);
            testCase.verifyEqual(got.model, ws.Model);
            testCase.verifyTrue(isequal(got.fitted, ws.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, ws.CV), 'cv');

            % A study reads its own copy of the data, not the file.
            study = exportStudy(ws, fullfile(folder, "study"));
            testCase.verifyFalse(contains(fileread(fullfile(study, "study.m")), "patworks.io.readTable"));

            % Without table options importSpectra reads it (no responses).
            plain = patworks.app.WorkflowState.fromFile(file);
            testCase.verifyEqual(plain.Source.Reader, "importSpectra");
            testCase.verifySubstring(generateCode(plain), "[~, beerPart] = patworks.io.importSpectra(");
            testCase.verifyEmpty(plain.Original.Y);
            testCase.verifyError(@() patworks.app.WorkflowState.fromFile(fullfile(folder, "none.csv")), ...
                'patworks:app:ImportFile');
        end

        function scriptReproducesAClassificationWorkflow(testCase)
            iris = patworks.datasets.load("iris");
            d = iris.rows(1:3:150);
            ws = patworks.app.WorkflowState(d, Task="classification");
            ws = useDefaultSplits(ws);
            testCase.verifyTrue(isfield(ws.SplitsScheme, 'Labels'), 'Stratified by class.');
            recipe = patworks.Pipeline({patworks.preprocessing.StandardScaler()});
            ws = setRecipe(ws, recipe);
            model = patworks.Pipeline([recipe.Steps, {patworks.classification.PLSDA(NumComponents=2)}]);
            cal = ws.Calibration;
            y = responses(ws);
            fitted = fit(model, cal, y);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
                Scoring="balancedAccuracy", NJobs=1);
            ws = setModel(ws, model, Fitted=fitted, CV=cv);
            code = generateCode(ws);
            testCase.verifySubstring(code, "y = string(cal.classLabels());");
            testCase.verifySubstring(code, "Labels=y");
            got = runScript(code, d);
            testCase.verifyEqual(got.splits, ws.Splits);
            testCase.verifyEqual(got.model, ws.Model);
            testCase.verifyTrue(isequal(got.fitted, ws.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, ws.CV), 'cv');
        end

        function scriptWritesSplitsAsGivenAndRandomSeeds(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            n = ws.Calibration.NumSamples;
            random = patworks.modelSelection.makeSplits(n, Method="kfold", NumFolds=4);
            seeded = setSplits(ws, random, Scheme=struct('Method', "kfold", 'NumFolds', 4));
            code = generateCode(seeded);
            testCase.verifySubstring(code, "Method=""kfold"", NumFolds=4, Seed=2300");
            seededRun = runScript(code, d);
            testCase.verifyEqual(seededRun.splits, random);
            given = setSplits(ws, random);
            givenRun = runScript(generateCode(given), d);
            testCase.verifyEqual(givenRun.splits, random);
            % A data name the script assigns is copied to a free name first.
            asCal = patworks.app.WorkflowState(d, DataName="cal");
            asCal = setSplits(asCal, random);
            code = generateCode(asCal);
            testCase.verifySubstring(code, "calData = cal;");
            testCase.verifyEqual(runScriptOnCal(code, d), random);
        end

        function dataNamedCutIsCopiedBeforeTheCuration(testCase)
            % An interior range is cut with a mask named cut: a data
            % variable of that name is copied first, so the script runs.
            d = patworks.datasets.load("beer");
            curation = patworks.Curation().excludeRange(1400, 1500);
            for exclude = [false true]
                if exclude
                    curation = curation.excludeSamples(d.SampleID(2), Reason="air spectrum");
                end
                ws = setCuration(patworks.app.WorkflowState(d, DataName="cut"), curation);
                code = generateCode(ws);
                testCase.verifySubstring(code, "cutData = cut;");
                testCase.verifySubstring(code, "cut = (cutData", 'The mask of the interior cut.');
                testCase.verifyEqual(runScriptOnCut(code, d), curation.apply(d));
            end
        end

        function staleStagesAreWrittenAsComments(testCase)
            [ws, parts] = regressionWorkflow();
            cut = setCuration(ws, ws.Curation.excludeRange(1880, 2250));
            code = generateCode(cut);
            testCase.verifySubstring(code, "% STALE: the recipe stage");
            testCase.verifySubstring(code, "% STALE: the model stage");
            got = runScript(code, parts.d);
            testCase.verifyEqual(got.curated, cut.Data);
            testCase.verifyEqual(got.splits, cut.Splits, 'The splits are current.');
            testCase.verifyEmpty(got.model, 'A stale stage is not run.');
        end

        function objectsWithoutAConstructorCallAreAnError(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            ws = setSplits(ws, patworks.modelSelection.makeSplits(ws.Calibration.NumSamples, ...
                Method="venetian", NumFolds=5));
            selector = patworks.featureSelection.FoldPLSSelector(Method="vip", ...
                ModelFactory=@() patworks.regression.PLS(NumComponents=2));
            ws = setSelection(ws, "selector", selector);
            testCase.verifyError(@() generateCode(ws), 'patworks:app:NoCode');
        end

        function selectionIsStaleWhenTheResponseChanges(testCase)
            [ws, ~] = regressionWorkflow();
            testCase.verifyFalse(isStale(ws, "selection"));
            other = setTask(ws, "regression", Response=2);
            testCase.verifyTrue(isStale(other, "selection"), 'A selection is chosen for one response.');
            testCase.verifyTrue(isStale(other, "model"));
        end

        function classifierOnAnotherClassColumnIsRefused(testCase)
            iris = patworks.datasets.load("iris");
            d = iris.rows(1:3:150);
            samples = d.Samples;
            samples.Other = repmat(["a"; "b"], ceil(height(samples) / 2), 1);
            samples.Other = samples.Other(1:height(samples));
            d = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples, Name=d.Name);
            ws = patworks.app.WorkflowState(d, Task="classification");
            ws = useDefaultSplits(ws);
            model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)});
            r = struct('Model', model, 'Fitted', [], 'CV', [], 'TestPredicted', [], 'TestReport', [], ...
                'Response', string(d.ClassColumn), 'Splits', ws.Splits, 'CVOptions', [], 'Restore', []);
            ok = accept(ws, "Classification", r);
            testCase.verifyEqual(ok.Model, model);
            r.Response = "Other";
            testCase.verifyError(@() accept(ws, "Classification", r), 'patworks:app:Response');
        end

        function settersForgetTheRestoreOfTheirStage(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            ws = accept(ws, "Preprocessing", struct('Recipe', recipe, 'Restore', 5));
            testCase.verifyEqual(ws.Restores.recipe, 5);
            ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.MSC()}));
            testCase.verifyEmpty(ws.Restores.recipe, 'The window would show the old recipe.');
            ws = accept(ws, "CVScheme", struct('Splits', patworks.modelSelection.makeSplits( ...
                ws.Calibration.NumSamples, Method="venetian", NumFolds=4), 'Scheme', [], 'Restore', 6));
            testCase.verifyEqual(ws.Restores.splits, 6);
            ws = useDefaultSplits(ws);
            testCase.verifyEmpty(ws.Restores.splits);
        end

        function schemeByASamplesColumnIsWrittenAsThatColumn(testCase)
            % CVScheme puts the column values in its Scheme: a categorical
            % or datetime column is read from the data, not written out.
            d = patworks.datasets.load("beer");
            samples = d.Samples;
            count = height(samples);
            samples.Batch = categorical("B" + mod((1:count).', 4));
            samples.Day = datetime(2026, 1, 1) + days(mod((1:count).', 6));
            d = patworks.SpectralData(d.X, Axis=d.Axis, Y=d.Y, Samples=samples, Name=d.Name);
            ws = patworks.app.WorkflowState(d);
            cal = ws.Calibration;
            byBatch = patworks.modelSelection.makeSplits(cal.NumSamples, Method="group", NumFolds=4, ...
                Groups=cal.Samples.Batch);
            grouped = setSplits(ws, byBatch, Scheme=struct('Method', "group", 'NumFolds', 4, ...
                'Groups', cal.Samples.Batch));
            code = generateCode(grouped);
            testCase.verifySubstring(code, "Groups=cal.Samples.Batch");
            got = runScript(code, d);
            testCase.verifyEqual(got.splits, byBatch);
            % makeSplits takes no datetime labels, so a datetime column is in
            % a scheme only when it was accepted with an older ticket (here
            % before a test row was excluded): the script still writes it.
            ticket = inputStamps(ws, "splits");
            testRow = find(d.Samples.Role ~= "calibration", 1);
            moved = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(testRow)));
            dated = setSplits(moved, byBatch, Scheme=struct('Method', "group", 'NumFolds', 4, ...
                'Groups', cal.Samples.Day), ...
                InputStamps=ticket);
            testCase.verifyTrue(isStale(dated, "splits"));
            testCase.verifySubstring(generateCode(dated), "Groups=cal.Samples.Day");
        end

        function stratifiedSplitsNeedNoResponses(testCase)
            % Spectra without Y, splits stratified by a Samples column.
            d = patworks.datasets.load("beer");
            samples = d.Samples;
            samples.Kind = repmat(["x"; "y"; "z"], ceil(height(samples) / 3), 1);
            samples.Kind = samples.Kind(1:height(samples));
            unlabelled = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples, Name=d.Name);
            ws = patworks.app.WorkflowState(unlabelled, DataName="d");
            cal = ws.Calibration;
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=3, ...
                Labels=cal.Samples.Kind);
            ws = setSplits(ws, splits, Scheme=struct('Method', "venetian", 'NumFolds', 3, ...
                'Labels', cal.Samples.Kind));
            code = generateCode(ws);
            testCase.verifyFalse(contains(code, "y = "), 'No responses to read.');
            got = runScript(code, unlabelled);
            testCase.verifyEqual(got.splits, splits);
        end

        function savesAndLoadsAsAMatFile(testCase)
            [ws, ~] = regressionWorkflow();
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            folder = fixture.Folder;
            file = fullfile(folder, "workflow.mat");
            save(ws, file);
            loaded = patworks.app.WorkflowState.load(file);
            testCase.verifyClass(loaded, 'patworks.app.WorkflowState');
            testCase.verifyEqual(loaded.Stamps, ws.Stamps);
            testCase.verifyEqual(loaded.Inputs, ws.Inputs);
            testCase.verifyEqual(loaded.Model, ws.Model);
            testCase.verifyEqual(generateCode(loaded), generateCode(ws));
            other = fullfile(folder, "other.mat");
            x = 1; %#ok<NASGU> saved by name
            save(other, 'x');
            testCase.verifyError(@() patworks.app.WorkflowState.load(other), 'patworks:app:WorkflowFile');
        end

        function stampsAreNeverReusedAfterGoingBack(testCase)
            % The Workbench undoes by using an older state again. A change
            % made after that must get a stamp no window took on the
            % undone branch, or that window's stale result passes as current.
            d = patworks.datasets.load("beer");
            ws0 = useDefaultSplits(patworks.app.WorkflowState(d));
            ws1 = setRecipe(ws0, patworks.Pipeline({patworks.preprocessing.SNV()}));
            ticket = inputStamps(ws1, "model");   % a Model window opened on ws1
            ws2 = setRecipe(ws0, patworks.Pipeline({patworks.preprocessing.MSC()}));   % undo, then MSC
            testCase.verifyNotEqual(ws2.Stamps.recipe, ws1.Stamps.recipe);
            testCase.verifyGreaterThan(ws2.Revision, ws1.Revision, 'Revisions only increase.');
            testCase.verifyNotEqual(inputStamps(ws2, "model"), ticket);
            % The window's result (SNV) handed back to the MSC branch is stale.
            model = patworks.Pipeline([ws1.Recipe.Steps, {patworks.regression.PLS(NumComponents=3)}]);
            ws3 = setModel(ws2, model, Fitted=fit(model, ws1.Calibration, responses(ws1)), InputStamps=ticket);
            testCase.verifyTrue(isStale(ws3, "model"));

            % A loaded state: revisions handed out later stay above its own.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "workflow.mat");
            save(ws3, file);
            loaded = patworks.app.WorkflowState.load(file);
            testCase.verifyEqual(loaded.Stamps, ws3.Stamps);
            fresh = patworks.app.WorkflowState(d);
            testCase.verifyGreaterThan(min([fresh.Stamps.rows, fresh.Stamps.columns, fresh.Stamps.task]), ...
                loaded.Revision);
            again = setRecipe(loaded, patworks.Pipeline({patworks.preprocessing.SNV()}));
            testCase.verifyGreaterThan(again.Stamps.recipe, loaded.Revision);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function modelWindowResultIsReproducedByTheScript(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            ws = useDefaultSplits(ws);
            ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
            ticket = inputStamps(ws, "model");
            app = patworks.app.Model(d, Recipe=modelRecipe(ws), Splits=ws.Splits, Visible="off");
            testCase.addTeardown(@() close(app));
            setGrid(app, 1, 4);
            runCrossValidation(app);
            setValue(app, 3);
            r = result(app);
            ws = accept(ws, "Model", r, InputStamps=ticket);
            testCase.verifyFalse(isStale(ws, "model"));
            testCase.verifyGreaterThan(ws.TestSeenAt, 0, 'Beer has test rows; the window predicted them.');
            testCase.verifyEqual(ws.CVOptions, r.CVOptions);
            testCase.verifyEqual(ws.Restores.model, r.Restore);
            got = runScript(generateCode(ws), d);
            testCase.verifyEqual(got.model, r.Model);
            testCase.verifyTrue(isequal(got.fitted, r.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, r.CV), 'cv');
        end

        function regressionChainOfWindowsIsReproducedByTheScript(testCase)
            % Data -> CVScheme -> Preprocessing -> VariableSelection -> Model,
            % each window opened on the state as the Workbench opens it.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);

            app = patworks.app.Data(ws.Original, Curation=ws.Curation, Visible="off");
            testCase.addTeardown(@() close(app));
            app.cutRange(1880, 2250);
            app.selectSpectra(2);
            app.excludeSelected("air spectrum");
            rData = result(app);
            ws = accept(ws, "Data", rData);

            t = inputStamps(ws, "splits");
            app = patworks.app.CVScheme(ws.Data, Visible="off");
            testCase.addTeardown(@() close(app));
            rCV = result(app);
            ws = accept(ws, "CVScheme", rCV, InputStamps=t);

            t = inputStamps(ws, "recipe");
            app = patworks.app.Preprocessing(ws.Data, Visible="off");
            testCase.addTeardown(@() close(app));
            app.addStep("SNV");
            rPre = result(app);
            ws = accept(ws, "Preprocessing", rPre, InputStamps=t);

            t = inputStamps(ws, "selection");
            app = patworks.app.VariableSelection(ws.Data, Recipe=ws.Recipe, Splits=ws.Splits, Visible="off");
            testCase.addTeardown(@() close(app));
            app.run();
            app.acceptAsSelector();
            rVS = result(app);
            ws = accept(ws, "VariableSelection", rVS, InputStamps=t);
            testCase.verifyEqual(modelRecipe(ws), rVS.Recipe);

            t = inputStamps(ws, "model");
            app = patworks.app.Model(ws.Data, Recipe=modelRecipe(ws), Splits=ws.Splits, Visible="off");
            testCase.addTeardown(@() close(app));
            setGrid(app, 1, 4);
            runCrossValidation(app);
            setValue(app, 3);
            rM = result(app);
            ws = accept(ws, "Model", rM, InputStamps=t);
            testCase.verifyEmpty(staleStages(ws));

            got = runScript(generateCode(ws), d);
            testCase.verifyEqual(got.curated, rData.Data);
            testCase.verifyEqual(got.splits, rCV.Splits);
            testCase.verifyEqual(got.recipe, rPre.Recipe);
            testCase.verifyEqual(got.selector, rVS.Selection.Step);
            testCase.verifyEqual(patworks.Pipeline([got.recipe.Steps, {got.selector}]), rVS.Recipe);
            testCase.verifyEqual(got.model, rM.Model);
            testCase.verifyTrue(isequal(got.fitted, rM.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, rM.CV), 'cv');
            testCase.verifyEqual(got.splits, rM.Splits);
        end

        function classificationChainOfWindowsIsReproducedByTheScript(testCase)
            % Data -> CVScheme -> Preprocessing -> Classification. The
            % VariableSelection window selects for numeric responses only,
            % so the selection stage stays empty here.
            iris = patworks.datasets.load("iris");
            d = iris.rows(1:3:150);
            ws = patworks.app.WorkflowState(d, Task="classification");

            app = patworks.app.Data(ws.Original, Curation=ws.Curation, Visible="off");
            testCase.addTeardown(@() close(app));
            app.selectSpectra(4);
            app.excludeSelected("odd scan");
            rData = result(app);
            ws = accept(ws, "Data", rData);

            app = patworks.app.CVScheme(ws.Data, Visible="off");
            testCase.addTeardown(@() close(app));
            rCV = result(app);
            ws = accept(ws, "CVScheme", rCV);

            app = patworks.app.Preprocessing(ws.Data, Visible="off");
            testCase.addTeardown(@() close(app));
            app.addStep("MeanCenter");
            rPre = result(app);
            ws = accept(ws, "Preprocessing", rPre);

            t = inputStamps(ws, "model");
            app = patworks.app.Classification(ws.Data, Recipe=modelRecipe(ws), Splits=ws.Splits, ...
                Visible="off");
            testCase.addTeardown(@() close(app));
            app.setGrid(1, 3);
            app.runCrossValidation();
            rC = result(app);
            ws = accept(ws, "Classification", rC, InputStamps=t);
            testCase.verifyEqual(ws.Task, "classification");
            testCase.verifyEmpty(staleStages(ws));

            got = runScript(generateCode(ws), d);
            testCase.verifyEqual(got.curated, rData.Data);
            testCase.verifyEqual(got.splits, rCV.Splits);
            testCase.verifyEqual(got.recipe, rPre.Recipe);
            testCase.verifyEqual(got.model, rC.Model);
            testCase.verifyTrue(isequal(got.fitted, rC.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, rC.CV), 'cv');
        end
    end
end

function [ws, parts] = regressionWorkflow()
    % Beer with one scan excluded, default splits, a recipe, a selector
    % and a PLS model, fitted and cross-validated by plain API calls.
    d = patworks.datasets.load("beer");
    ws = patworks.app.WorkflowState(d);
    ws = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(2), Reason="air spectrum"));
    ws = useDefaultSplits(ws);
    recipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1)});
    ws = setRecipe(ws, recipe);
    selector = patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1, ...
        SupportModel=patworks.regression.PLS(NumComponents=3));
    ws = setSelection(ws, "selector", selector);
    model = patworks.Pipeline([recipe.Steps, {selector, patworks.regression.PLS(NumComponents=3)}]);
    cal = ws.Calibration;
    y = responses(ws);
    fitted = fit(model, cal, y);
    cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
        Scoring="rmse", NJobs=1);
    ws = setModel(ws, model, Fitted=fitted, CV=cv);
    parts = struct('d', d, 'recipe', recipe, 'selector', selector, 'model', model);
end

function [d, ws, cal, y, model] = beerPLS()
    % Beer as given (40 calibration rows), a workflow without stages and an
    % unfitted 2-component PLS pipeline.
    d = patworks.datasets.load("beer");
    ws = patworks.app.WorkflowState(d, DataName="d");
    cal = ws.Calibration;
    y = responses(ws);
    model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
end

function out = runScript(code, d)
    % Run a generated script with the original data in d; return what it defines.
    [curated, cal, y, splits, recipe, selector, model, fitted, cv] = deal([]);
    eval(code);
    out = struct();
    out.curated = curated;
    out.cal = cal;
    out.y = y;
    out.splits = splits;
    out.recipe = recipe;
    out.selector = selector;
    out.model = model;
    out.fitted = fitted;
    out.cv = cv;
    out.d = d;
end

function splits = runScriptOnCal(code, cal) %#ok<INUSD> read by the code
    % Run a script whose data is named cal; return its splits.
    splits = [];
    eval(code);
end

function curated = runScriptOnCut(code, cut) %#ok<INUSD> read by the code
    % Run a script whose data is named cut; return its curated data.
    curated = [];
    eval(code);
end
