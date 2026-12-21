classdef ComponentPathDispatchTest < matlab.unittest.TestCase
    %ComponentPathDispatchTest - Shared PLS component paths reproduce the independent fits
    %   gridSearch and the Model window cross-validate PLS candidates that
    %   differ only in NumComponents on one fit per fold (the largest
    %   count). The reference is the same call with the shared route turned
    %   off (componentPathDispatch("enable", false)): one fit per candidate
    %   and fold, as crossValidate does. Every score, fold score,
    %   out-of-fold prediction, rank, status, error and the chosen
    %   candidate must agree, on ordinary, nearly collinear, wide,
    %   weighted (zero weights, a zero-weight fold), tiny- and huge-unit
    %   data, with more components than the rank or than a fold allows,
    %   and with tied scores. Timings are logged, never asserted.

    properties (TestParameter)
        Scenario = {"ordinary", "collinear", "wide", "weighted", "zeroWeightFold", ...
            "tinyUnits", "hugeUnits", "rankExhausted", "tooManyComponents"}
        Scoring = {"rmse", "r2", "mae", "meanFold", "callback"}
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end

        function quietComponentWarnings(testCase)
            % Rank exhaustion warns by design; the fits are compared here.
            old = warning('off', 'patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(old));
        end
    end

    methods (TestMethodTeardown)
        function enableSharedPaths(~)
            patworks.modelSelection.internal.componentPathDispatch("enable", true);
        end
    end

    methods (Test)
        function gridSearchSharedPathsMatchIndependentFits(testCase, Scenario)
            [X, y, splits, weights, components, scale] = scenarioData(Scenario);
            candidates = recipeGrid(components);
            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @recipeModel, candidates, X, y, Splits=splits, SampleWeights=weights, ...
                Refit=false, NJobs=1));
            testCase.verifyGreaterThan(saved, 0, "The shared route must be taken.");
            verifySameSearch(testCase, shared, independent, scale, Scenario);
            if Scenario == "tooManyComponents"
                failed = shared.Results.Status == "failed";
                testCase.verifyTrue(any(failed));
                testCase.verifyTrue(all(shared.Results.ErrorIdentifier(failed) == ...
                    "patworks:regression:TooManyComponents"));
            end
        end

        function scoringAndAggregationVariantsMatch(testCase, Scoring)
            [X, y, splits, ~, components, scale] = scenarioData("ordinary");
            switch Scoring
                case "meanFold"
                    args = {'Scoring', "rmse", 'Aggregation', "mean-fold"};
                case "callback"
                    args = {'Scoring', @(t, p) mean(abs(t - p) .^ 1.5), 'Direction', 'minimize'};
                otherwise
                    args = {'Scoring', Scoring};
            end
            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @recipeModel, recipeGrid(components), X, y, args{:}, Splits=splits, ...
                Refit=false, NJobs=1));
            testCase.verifyGreaterThan(saved, 0);
            verifySameSearch(testCase, shared, independent, scale, Scoring);
        end

        function tiedScoresKeepTheFirstCandidate(testCase)
            % Duplicate candidates and counts beyond the rank (whose fits
            % repeat the last stable one) tie exactly in both routes.
            stream = RandStream('mt19937ar', 'Seed', 41);
            X = randn(stream, 30, 2) * randn(stream, 2, 9);
            y = X(:, 1) + 0.1 * randn(stream, 30, 1);
            splits = patworks.modelSelection.makeSplits(30, Method="venetian", NumFolds=5);
            candidates = struct('Recipe', "none", 'Components', {2, 2, 4, 3, 5, 1});
            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @recipeModel, candidates, X, y, Splits=splits, Refit=false, NJobs=1));
            testCase.verifyGreaterThan(saved, 0);
            verifySameSearch(testCase, shared, independent, 1, "ties");
            scores = shared.Results.SelectionScore;
            testCase.verifyEqual(scores(1), scores(2), AbsTol=0);
            testCase.verifyEqual(shared.BestIndex, independent.BestIndex);
            testCase.verifyEqual(shared.Results.Rank, independent.Results.Rank);
        end

        function factoriesThatDrawRandomNumbersKeepTheirOwnFits(testCase)
            [X, y, splits, ~, components, scale] = scenarioData("ordinary");
            factory = @(p) noisyFactory(p);
            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                factory, recipeGrid(components), X, y, Splits=splits, Refit=false, NJobs=1));
            testCase.verifyEqual(saved, 0, "A factory that draws from the fold stream is never shared.");
            verifySameSearch(testCase, shared, independent, scale, "random factory");
        end

        function candidateErrorsAreTheSame(testCase)
            [X, y, splits] = scenarioData("ordinary");
            candidates = struct('Recipe', {"none", "fail", "none", "msc"}, 'Components', {1, 2, 3, 2});
            [shared, independent] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @recipeModel, candidates, X, y, Splits=splits, Refit=false, NJobs=1));
            verifySameSearch(testCase, shared, independent, 1, "errors");
            testCase.verifyEqual(shared.Results.ErrorIdentifier(2), "patworks:test:Deliberate");
            % ErrorAction="error" raises the first failing candidate's error.
            testCase.verifyError(@() patworks.modelSelection.gridSearch(@recipeModel, ...
                candidates, X, y, Splits=splits, ErrorAction="error", NJobs=1), ...
                'patworks:test:Deliberate');
        end

        function sharedCandidatesEqualCrossValidate(testCase, Scenario)
            % The internal entry point against crossValidate itself.
            [X, y, splits, weights, components, scale] = scenarioData(Scenario);
            models = arrayfun(@(a) patworks.Pipeline({patworks.preprocessing.MSC(), ...
                patworks.regression.PLS(NumComponents=a)}), components, UniformOutput=false);
            patworks.modelSelection.internal.componentPathDispatch("reset");
            outcomes = patworks.modelSelection.internal.crossValidateCandidates(models, X, y, ...
                Splits=splits, SampleWeights=weights, Scoring="rmse", NJobs=1);
            testCase.assertNotEmpty(outcomes);
            testCase.verifyGreaterThan(patworks.modelSelection.internal.componentPathDispatch("saved"), 0);
            for k = 1:numel(models)
                try
                    expected = patworks.modelSelection.crossValidate(models{k}, X, y, ...
                        Splits=splits, SampleWeights=weights, Scoring="rmse", NJobs=1);
                catch problem
                    testCase.verifyEmpty(outcomes{k}.CV);
                    testCase.verifyEqual(string(outcomes{k}.Problem.identifier), string(problem.identifier));
                    continue
                end
                testCase.verifyEmpty(outcomes{k}.Problem);
                verifySame(testCase, outcomes{k}.CV, expected, scale, Scenario + " " + k);
            end
        end

        function ineligibleDesignsReturnEmpty(testCase)
            [X, y, splits] = scenarioData("ordinary");
            models = {patworks.regression.PLS(NumComponents=1), patworks.regression.PLS(NumComponents=2)};
            run = @(varargin) patworks.modelSelection.internal.crossValidateCandidates( ...
                models, varargin{:}, Splits=splits, NJobs=1);
            testCase.verifyNotEmpty(run(X, y));
            testCase.verifyEmpty(run(X, y, 'Scoring', "model", 'Aggregation', "mean-fold"));
            testCase.verifyEmpty(run(X, y, 'ReturnModels', true));
            gapped = X;
            gapped(2, 3) = NaN;
            testCase.verifyEmpty(run(gapped, y));
            missing = y;
            missing(4) = NaN;
            testCase.verifyEmpty(run(X, missing));
            patworks.modelSelection.internal.componentPathDispatch("enable", false);
            testCase.verifyEmpty(run(X, y));
            % SIMPLS, single precision and EM imputation keep their own fits.
            for other = {patworks.regression.PLS(Algorithm="simpls"), ...
                    patworks.regression.PLS(DType="single"), patworks.regression.PLS(MissingX="em")}
                testCase.verifyEmpty(patworks.modelSelection.internal.componentPathTemplate(other{1}));
            end
            testCase.verifyNotEmpty(patworks.modelSelection.internal.componentPathTemplate( ...
                patworks.regression.PLS(Algorithm=2, Scale=true)));
        end

        function factoryCallsAreCountedExplicitly(testCase)
            % Shared, unshared and failing candidates call a pure factory as
            % often as with separate fits (the probe is the fold-1 call),
            % except a probe that throws: it is discarded and the real
            % fold-1 call runs, one extra call.
            [X, y, splits] = scenarioData("ordinary");
            candidates = struct('Recipe', {"none", "msc", "none", "fail", "scaled", "none"}, ...
                'Components', {1, 2, 3, 2, 2, 4});
            calls = zeros(1, 2);
            saved = zeros(1, 2);
            flags = [true false];
            for k = 1:2
                patworks.modelSelection.internal.componentPathDispatch("enable", flags(k));
                patworks.modelSelection.internal.componentPathDispatch("reset");
                callLog("reset");
                patworks.modelSelection.gridSearch(@loggedRecipeModel, candidates, X, y, ...
                    Splits=splits, NJobs=1);
                calls(k) = callLog("read");
                saved(k) = patworks.modelSelection.internal.componentPathDispatch("saved");
            end
            testCase.verifyGreaterThan(saved(1), 0);
            % 5 passing candidates x 5 folds, 1 failing call, 1 refit ...
            testCase.verifyEqual(calls(2), 5 * 5 + 1 + 1);
            % ... and the failing candidate's discarded probe
            testCase.verifyEqual(calls(1), calls(2) + 1);
        end

        function statefulFactoriesAreNeverShared(testCase)
            % A factory whose models depend on how often it was called
            % (counter-based settings through a handle or a persistent
            % variable) gives the results of separate fits: it is routed off
            % the shared path.
            [X, y, splits, ~, components, scale] = scenarioData("ordinary");
            % a fresh nested counter for each route
            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                countingFactory(true), recipeGrid(components), X, y, Splits=splits, ...
                Refit=false, NJobs=1));
            testCase.verifyEqual(saved, 0, "nested counter");
            verifySameSearch(testCase, shared, independent, scale, "nested counter");

            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @persistentCounterModel, recipeGrid(components), X, y, Splits=splits, ...
                Refit=false, NJobs=1), @() persistentCounterModel("reset"));
            testCase.verifyEqual(saved, 0, "persistent counter");
            verifySameSearch(testCase, shared, independent, scale, "persistent counter");
        end

        function factoriesWithTheirOwnStreamMatchSeparateFits(testCase)
            % A factory that installs a random stream of its own: its probe
            % is discarded (one extra call per candidate) and the results
            % are those of separate fits; a persistent stream is never
            % shared.
            [X, y, splits, ~, components, scale] = scenarioData("ordinary");
            callLog("reset");
            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @ownStreamModel, recipeGrid(components), X, y, Splits=splits, Refit=false, NJobs=1));
            testCase.verifyEqual(saved, 0);
            verifySameSearch(testCase, shared, independent, scale, "own stream");

            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @persistentStreamModel, recipeGrid(components), X, y, Splits=splits, ...
                Refit=false, NJobs=1), @() persistentStreamModel("reset"));
            testCase.verifyEqual(saved, 0);
            verifySameSearch(testCase, shared, independent, scale, "persistent stream");
        end

        function errorActionErrorStopsAtTheFirstFailure(testCase)
            % ErrorAction="error" keeps the search's order: no factory of a
            % later candidate runs after the first failure.
            [X, y, splits] = scenarioData("ordinary");
            candidates = struct('Recipe', {"none", "none", "fail", "none", "none"}, ...
                'Components', {1, 2, 2, 3, 4});
            calls = zeros(1, 2);
            flags = [true false];
            for k = 1:2
                patworks.modelSelection.internal.componentPathDispatch("enable", flags(k));
                [factory, counter] = countingFactory();
                testCase.verifyError(@() patworks.modelSelection.gridSearch(factory, candidates, ...
                    X, y, Splits=splits, ErrorAction="error", NJobs=1), 'patworks:test:Deliberate');
                calls(k) = counter();
            end
            testCase.verifyEqual(calls, [11 11]);   % two candidates x 5 folds, then the failing call
        end

        function gappedGridWithEmCandidatesRunsEachOnItsOwn(testCase)
            % gridSearch accepts NaN in X and checks each candidate on its
            % own (crossValidate): the shared route then declines entirely
            % (no probes, no shared fit), so a grid mixing shared-path PLS
            % candidates with MissingX="em" and imputer candidates gives the
            % independent results, factory call counts and errors.
            [X, y, splits, ~, ~, scale] = scenarioData("ordinary");
            gapped = X;
            gapped([3 11 20 34], [2 5 7 9]) = NaN;
            % The "fail" factory throws: had it been probed, it would be
            % called a second time (a probe that threw is evaluated on its
            % own calls), so the call log tells whether anything was probed.
            candidates = struct('Recipe', {"none", "fail", "none", "em", "mean", "mean", "msc", "em"}, ...
                'Components', {1, 1, 2, 2, 1, 3, 2, 3});
            quiet = warning('off', 'patworks:missing:NotConverged');
            testCase.addTeardown(@() warning(quiet));
            calls = zeros(1, 2);
            saved = zeros(1, 2);
            order = cell(1, 2);
            results = cell(1, 2);
            flags = [true false];
            for k = 1:2
                patworks.modelSelection.internal.componentPathDispatch("enable", flags(k));
                patworks.modelSelection.internal.componentPathDispatch("reset");
                callLog("reset");
                results{k} = patworks.modelSelection.gridSearch(@loggedRecipeModel, candidates, ...
                    gapped, y, Splits=splits, Refit=false, NJobs=1);
                calls(k) = callLog("read");
                order{k} = callLog("sequence");
                saved(k) = patworks.modelSelection.internal.componentPathDispatch("saved");
            end
            testCase.verifyEqual(saved, [0 0], "Gapped X never takes the shared route.");
            testCase.verifyEqual(calls(1), calls(2), "No probe calls with gapped X.");
            testCase.verifyEqual(order{1}, order{2}, ...
                "Gapped X calls the factories in the same order on both routes.");
            testCase.verifyEqual(nnz(order{1} == "fail/1"), 1, ...
                "The throwing factory is called once (it was not probed).");
            verifySameSearch(testCase, results{1}, results{2}, scale, "gapped mixed grid");
            status = results{1}.Results.Status;
            plain = ismember([candidates.Recipe], ["none", "msc"]).';
            testCase.verifyTrue(all(status(plain) == "failed"));
            throwing = [candidates.Recipe].' == "fail";
            testCase.verifyEqual(status(throwing), "failed");
            testCase.verifyEqual(results{1}.Results.ErrorIdentifier(throwing), ...
                "patworks:test:Deliberate");
            testCase.verifyTrue(all(status([candidates.Recipe].' == "mean") == "passed"));
            emRows = [candidates.Recipe].' == "em";
            testCase.verifyTrue(all(ismember(results{1}.Results.ErrorIdentifier(emRows), ...
                ["", "patworks:modelSelection:EMNotConverged"])));
            testCase.verifyTrue(all(results{1}.Results.Seconds > 0));
            for k = find(status == "passed").'
                expected = patworks.modelSelection.crossValidate(recipeModel(candidates(k)), ...
                    gapped, y, Splits=splits, NJobs=1);
                verifySame(testCase, results{1}.Results.SelectionScore(k), expected.Score, ...
                    scale, "candidate " + k);
            end
            % ErrorAction="error" never takes the shared route (it needs
            % ErrorAction="record"), so this only pins which error is
            % raised first: the first failing candidate in order.
            patworks.modelSelection.internal.componentPathDispatch("enable", true);
            testCase.verifyError(@() patworks.modelSelection.gridSearch(@recipeModel, ...
                candidates, gapped, y, Splits=splits, ErrorAction="error", NJobs=1), ...
                'MATLAB:validators:mustBeFinite');
        end

        function completeGridWithEmCandidatesSharesOnlyThePlainPaths(testCase)
            % On complete X the same mixed grid shares the MissingX="error"
            % PLS paths; EM candidates (nothing to impute) keep their own
            % fits. Results, BestCV (with EMConverged and EMConvergence)
            % and factory call counts equal the independent route.
            [X, y, splits, ~, ~, scale] = scenarioData("ordinary");
            candidates = struct('Recipe', {"none", "none", "em", "mean", "mean", "msc", "em"}, ...
                'Components', {1, 2, 2, 1, 3, 2, 3});
            calls = zeros(1, 2);
            results = cell(1, 2);
            flags = [true false];
            for k = 1:2
                patworks.modelSelection.internal.componentPathDispatch("enable", flags(k));
                patworks.modelSelection.internal.componentPathDispatch("reset");
                callLog("reset");
                results{k} = patworks.modelSelection.gridSearch(@loggedRecipeModel, candidates, ...
                    X, y, Splits=splits, Refit=false, NJobs=1);
                calls(k) = callLog("read");
            end
            patworks.modelSelection.internal.componentPathDispatch("enable", true);
            patworks.modelSelection.internal.componentPathDispatch("reset");
            callLog("reset");
            patworks.modelSelection.gridSearch(@loggedRecipeModel, candidates, X, y, ...
                Splits=splits, Refit=false, NJobs=1);
            testCase.verifyGreaterThan(patworks.modelSelection.internal.componentPathDispatch("saved"), 0);
            testCase.verifyEqual(calls(1), calls(2));
            testCase.verifyEqual(calls(2), numel(candidates) * numel(splits));
            verifySameSearch(testCase, results{1}, results{2}, scale, "complete mixed grid");
            testCase.verifyTrue(all(results{1}.Results.Status == "passed"));
            % The internal entry point: every candidate's CV has the fields
            % and EM convergence of crossValidate's (the EM ones have rows).
            models = arrayfun(@recipeModel, candidates, UniformOutput=false);
            outcomes = patworks.modelSelection.internal.crossValidateCandidates(models, X, y, ...
                Splits=splits, Scoring="rmse", NJobs=1);
            testCase.assertNotEmpty(outcomes);
            for k = 1:numel(models)
                expected = patworks.modelSelection.crossValidate(models{k}, X, y, ...
                    Splits=splits, Scoring="rmse", NJobs=1);
                testCase.verifyEmpty(outcomes{k}.Problem);
                verifySame(testCase, outcomes{k}.CV, expected, scale, "candidate " + k);
                testCase.verifyEqual(outcomes{k}.CV.EMConverged, true(numel(splits), 1));
                testCase.verifyEqual(numel(outcomes{k}.CV.EMConvergence), ...
                    numel(splits) * double(candidates(k).Recipe == "em"));
            end
        end

        function gridsWithoutPartnersRunAsBefore(testCase)
            % No two candidates share a key (different Scale): nothing is shared.
            [X, y, splits, ~, ~, scale] = scenarioData("ordinary");
            candidates = struct('Recipe', {"none", "scaled", "msc"}, 'Components', {2, 3, 4});
            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @recipeModel, candidates, X, y, Splits=splits, Refit=false, NJobs=1));
            testCase.verifyEqual(saved, 0);
            verifySameSearch(testCase, shared, independent, scale, "no partners");
            testCase.verifyGreaterThan(shared.Results.Seconds, zeros(3, 1));
        end

        function unstableWarningsFollowEachCount(testCase)
            % With UnstableComponents as an error, exactly the counts above
            % the rank fail, in both routes.
            [X, y, splits, ~, components] = scenarioData("rankExhausted");
            old = warning('error', 'patworks:regression:UnstableComponents');
            restore = onCleanup(@() warning(old));
            [shared, independent, saved] = bothRoutes(@() patworks.modelSelection.gridSearch( ...
                @recipeModel, recipeGrid(components), X, y, Splits=splits, Refit=false, NJobs=1));
            clear restore
            testCase.verifyGreaterThan(saved, 0);
            verifySameSearch(testCase, shared, independent, 1, "unstable as error");
            failed = shared.Results.Status == "failed";
            testCase.verifyTrue(any(failed) && ~all(failed));
            testCase.verifyTrue(all(shared.Results.ErrorIdentifier(failed) == ...
                "patworks:regression:UnstableComponents"));
        end

        function sharedSecondsArePerCandidate(testCase)
            [X, y, splits, ~, components] = scenarioData("ordinary");
            patworks.modelSelection.internal.componentPathDispatch("enable", true);
            result = patworks.modelSelection.gridSearch(@recipeModel, recipeGrid(components), ...
                X, y, Splits=splits, Refit=false, NJobs=1);
            seconds = result.Results.Seconds;
            testCase.verifyTrue(all(seconds > 0));
            testCase.verifyGreaterThan(numel(unique(seconds)), 1, ...
                "Each candidate's own time, not one share for all.");
        end

        function keysMatchNaNSettingsAndRefuseHandles(testCase)
            key = @(a, step) patworks.modelSelection.internal.componentPathTemplate( ...
                patworks.Pipeline({step, patworks.regression.PLS(NumComponents=a)}));
            vsn = patworks.preprocessing.VSN();
            testCase.verifyNotEmpty(key(2, vsn));
            testCase.verifyTrue(isequaln(key(2, vsn), key(5, vsn)));
            handled = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@(X, ~) X, MetadataFields="factor");
            testCase.verifyEmpty(key(2, handled));
            testCase.verifyError(@plsdaComponentCounts, ...
                'patworks:regression:ComponentCountsUnsupported');
        end

        function foldCallbackStopsAndKeepsNothing(testCase)
            [X, y, splits] = scenarioData("ordinary");
            models = {patworks.regression.PLS(NumComponents=1), patworks.regression.PLS(NumComponents=3)};
            seen = containers.Map('KeyType', 'char', 'ValueType', 'any');
            seen('folds') = zeros(0, 2);
            stopped = patworks.modelSelection.internal.crossValidateCandidates(models, X, y, ...
                Splits=splits, NJobs=1, FoldFcn=@(fold, folds) recordFold(seen, fold, folds));
            testCase.verifyEmpty(stopped);
            testCase.verifyEqual(seen('folds'), [1 5; 2 5]);
            kept = patworks.modelSelection.internal.crossValidateCandidates(models, X, y, ...
                Splits=splits, NJobs=1, FoldFcn=@(~, ~) false);
            testCase.verifyNumElements(kept, 2);
        end

        function largerSyntheticTimingIsLogged(testCase)
            % 600 x 800, 1 to 15 LVs, 5 folds: equality is the criterion,
            % the timing is logged.
            stream = RandStream('mt19937ar', 'Seed', 600);
            scores = randn(stream, 600, 6);
            X = scores * randn(stream, 6, 800) + 0.05 * randn(stream, 600, 800);
            y = scores * [1; -0.5; 0.3; 0.2; -0.1; 0.05] + 0.05 * randn(stream, 600, 1);
            splits = patworks.modelSelection.makeSplits(600, Method="venetian", NumFolds=5);
            candidates = struct('Recipe', "none", 'Components', num2cell(1:15));
            search = @() patworks.modelSelection.gridSearch(@recipeModel, candidates, X, y, ...
                Splits=splits, Refit=false, NJobs=1);
            [shared, independent, saved, elapsed] = bothRoutes(search);
            testCase.verifyEqual(saved, 14 * 5);
            verifySameSearch(testCase, shared, independent, max(abs(y)), "600x800");
            testCase.log(matlab.unittest.Verbosity.Terse, sprintf( ...
                '600x800 gridSearch 1:15 LVs, 5 folds: shared %.3f s, independent %.3f s (%.1fx)', ...
                elapsed(1), elapsed(2), elapsed(2) / max(elapsed(1), eps)));
        end

        function beerTimingIsLogged(testCase)
            % The audit's case: five folds, 1 to 10 LVs on beer. Only the
            % equality is a pass criterion; the timing is logged.
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
            candidates = struct('Recipe', "none", 'Components', num2cell(1:10));
            search = @() patworks.modelSelection.gridSearch(@recipeModel, candidates, cal.X, cal.Y, ...
                Splits=splits, Refit=false, NJobs=1);
            search();   % warm up
            [shared, independent, ~, elapsed] = bothRoutes(search);
            verifySameSearch(testCase, shared, independent, 1, "beer");
            testCase.log(matlab.unittest.Verbosity.Terse, sprintf( ...
                'beer gridSearch 1:10 LVs, 5 folds: shared %.4f s, independent %.4f s (%.1fx)', ...
                elapsed(1), elapsed(2), elapsed(2) / max(elapsed(1), eps)));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function modelWindowCurveAndSuggestionsMatch(testCase)
            [X, y] = scenarioData("ordinary");
            recipe = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.StandardScaler()});
            [onApp, offApp] = deal([]);
            for enabled = [true false]
                patworks.modelSelection.internal.componentPathDispatch("enable", enabled);
                patworks.modelSelection.internal.componentPathDispatch("reset");
                app = patworks.app.Model(X, y, Recipe=recipe, Visible="off");
                testCase.addTeardown(@() closeApp(app));
                app.setGrid(1, 8);
                app.runCrossValidation();
                saved = patworks.modelSelection.internal.componentPathDispatch("saved");
                if enabled
                    onApp = app;
                    testCase.verifyGreaterThan(saved, 0);
                else
                    offApp = app;
                    testCase.verifyEqual(saved, 0);
                end
            end
            verifySame(testCase, onApp.Curve, offApp.Curve, 1, "curve");
            testCase.verifyEqual(onApp.Suggestions, offApp.Suggestions);
            onApp.setValue(onApp.Suggestions.Lowest);
            offApp.setValue(offApp.Suggestions.Lowest);
            verifySame(testCase, onApp.result().CV, offApp.result().CV, 1, "chosen CV");
        end

        function cancelledWindowRunKeepsSharedResults(testCase)
            % Cancel after the second value: two values are kept, and the
            % next run uses the shared CVs already computed (no new shared
            % fit) and gives the independent curve.
            [X, y] = scenarioData("ordinary");
            patworks.modelSelection.internal.componentPathDispatch("enable", true);
            patworks.modelSelection.internal.componentPathDispatch("reset");
            app = patworks.app.Model(X, y, Visible="off");
            testCase.addTeardown(@() closeApp(app));
            app.setGrid(1, 8);
            app.ProgressFcn = @(w, k, ~) cancelAt(w, k, 2);
            app.runCrossValidation();
            testCase.verifyTrue(startsWith(app.Status, "Cancelled: 2 of 8 values"), app.Status);
            testCase.verifyEmpty(app.Curve);
            saved = patworks.modelSelection.internal.componentPathDispatch("saved");
            testCase.verifyGreaterThan(saved, 0);
            app.ProgressFcn = @(~, ~, ~) false;
            app.runCrossValidation();
            testCase.verifyEqual(patworks.modelSelection.internal.componentPathDispatch("saved"), saved);

            patworks.modelSelection.internal.componentPathDispatch("enable", false);
            reference = patworks.app.Model(X, y, Visible="off");
            testCase.addTeardown(@() closeApp(reference));
            reference.setGrid(1, 8);
            reference.runCrossValidation();
            verifySame(testCase, app.Curve, reference.Curve, 1, "curve after cancel");
            testCase.verifyEqual(app.Suggestions, reference.Suggestions);
        end

        function modelWindowRankExhaustionMatches(testCase)
            [X, y] = scenarioData("rankExhausted");
            curves = cell(1, 2);
            suggestions = cell(1, 2);
            flags = [true false];
            for k = 1:2
                patworks.modelSelection.internal.componentPathDispatch("enable", flags(k));
                app = patworks.app.Model(X, y, Visible="off");
                testCase.addTeardown(@() closeApp(app));
                app.setGrid(1, 8);
                app.runCrossValidation();
                curves{k} = app.Curve;
                suggestions{k} = app.Suggestions;
            end
            verifySame(testCase, curves{1}, curves{2}, 1, "rank-exhausted curve");
            testCase.verifyEqual(suggestions{1}, suggestions{2});
        end
    end
end

function [shared, independent, saved, elapsed] = bothRoutes(run, reset)
    % RESET (optional) is called before each route, e.g. to rewind a
    % factory's persistent state.
    if nargin < 2
        reset = @() [];
    end
    patworks.modelSelection.internal.componentPathDispatch("enable", true);
    patworks.modelSelection.internal.componentPathDispatch("reset");
    reset();
    started = tic;
    shared = run();
    elapsed(1) = toc(started);
    saved = patworks.modelSelection.internal.componentPathDispatch("saved");
    old = patworks.modelSelection.internal.componentPathDispatch("enable", false);
    restore = onCleanup(@() patworks.modelSelection.internal.componentPathDispatch("enable", old));
    reset();
    started = tic;
    independent = run();
    elapsed(2) = toc(started);
    clear restore
end

function verifySameSearch(testCase, shared, independent, scale, label)
    label = string(label);
    testCase.verifyEqual(shared.BestIndex, independent.BestIndex, label + ": BestIndex");
    testCase.verifyEqual(shared.Results.Rank, independent.Results.Rank, label + ": Rank");
    testCase.verifyEqual(shared.Results.Status, independent.Results.Status, label + ": Status");
    testCase.verifyEqual(shared.Results.ErrorIdentifier, independent.Results.ErrorIdentifier, label);
    testCase.verifyEqual(shared.Results.ErrorMessage, independent.Results.ErrorMessage, label);
    for name = ["MeanScore", "PooledScore", "SelectionScore"]
        verifySame(testCase, shared.Results.(name), independent.Results.(name), scale, label + ": " + name);
    end
    testCase.verifyEqual(shared.Results.Parameters, independent.Results.Parameters, label);
    for name = ["BestScore", "BestCV", "BestParameters", "Direction", "Scoring", ...
            "Aggregation", "Seed", "Execution", "BestEstimator"]
        verifySame(testCase, shared.(name), independent.(name), scale, label + ": " + name);
    end
end

function verifySame(testCase, actual, expected, scale, label)
    % Equal up to round-off on floating-point leaves, exactly elsewhere.
    label = string(label);
    if isstruct(expected)
        testCase.assertTrue(isstruct(actual), label);
        testCase.verifyEqual(sort(fieldnames(actual)), sort(fieldnames(expected)), label);
        testCase.assertEqual(size(actual), size(expected), label);
        names = fieldnames(expected);
        for element = 1:numel(expected)
            for k = 1:numel(names)
                verifySame(testCase, actual(element).(names{k}), expected(element).(names{k}), ...
                    scale, label + "." + names{k});
            end
        end
    elseif istable(expected)
        testCase.verifyEqual(actual.Properties.VariableNames, expected.Properties.VariableNames, label);
        for name = string(expected.Properties.VariableNames)
            verifySame(testCase, actual.(name), expected.(name), scale, label + "." + name);
        end
    elseif iscell(expected)
        testCase.assertEqual(size(actual), size(expected), label);
        for k = 1:numel(expected)
            verifySame(testCase, actual{k}, expected{k}, scale, label + "{" + k + "}");
        end
    elseif isfloat(expected) && ~isempty(expected)
        testCase.verifyClass(actual, class(expected), label);
        testCase.verifyEqual(actual, expected, label, RelTol=1e-12, AbsTol=1e-12 * scale);
    else
        testCase.verifyEqual(actual, expected, label);
    end
end

function [X, y, splits, weights, components, scale] = scenarioData(kind)
    stream = RandStream('mt19937ar', 'Seed', 7331);
    n = 45;
    X = randn(stream, n, 9);
    y = X(:, 1) - 3 * X(:, 3) + 0.2 * randn(stream, n, 1);
    splits = patworks.modelSelection.makeSplits(n, Method="venetian", NumFolds=5);
    weights = [];
    components = 1:6;
    scale = max(abs(y));
    switch kind
        case "collinear"
            X(:, 5:8) = X(:, 1:4) + 1e-10 * randn(stream, n, 4);
        case "wide"
            X = [X, randn(stream, n, 160)];
            components = 1:8;
        case "weighted"
            weights = (1:n).' .^ 2;
            weights(1:4) = 0;
        case "zeroWeightFold"
            weights = ones(n, 1);
            weights(splits(2).TestIndices) = 0;
        case "tinyUnits"
            X = X * 1e-10;
            y = y * 1e-8;
            scale = scale * 1e-8;
        case "hugeUnits"
            X = X * 1e10;
            y = y * 1e6;
            scale = scale * 1e6;
        case "rankExhausted"
            X = randn(stream, n, 3) * randn(stream, 3, 12);
            components = 1:8;
        case "tooManyComponents"
            X = X(:, 1:5);
            components = 1:7;
    end
end

function candidates = recipeGrid(components)
    recipes = ["none", "msc"];
    candidates = repmat(struct('Recipe', "none", 'Components', 1), 1, 0);
    for recipe = recipes
        for a = components
            candidates(end + 1) = struct('Recipe', recipe, 'Components', a); %#ok<AGROW>
        end
    end
end

function model = recipeModel(p)
    pls = patworks.regression.PLS(NumComponents=p.Components);
    switch p.Recipe
        case "msc"
            model = patworks.Pipeline({patworks.preprocessing.MSC(), pls});
        case "fail"
            error('patworks:test:Deliberate', 'Deliberate candidate failure.');
        case "scaled"
            model = patworks.regression.PLS(NumComponents=p.Components, Scale=true);
        case "em"
            model = patworks.regression.PLS(NumComponents=p.Components, MissingX="em");
        case "mean"
            model = patworks.Pipeline({patworks.preprocessing.FittedImputer(), pls});
        otherwise
            model = pls;
    end
end

function model = noisyFactory(p)
    rand();   % draws from the fold's seeded stream
    model = recipeModel(p);
end

function [factory, counter] = countingFactory(counterSettings)
    % A nested-function factory counting its calls; with COUNTERSETTINGS
    % true, each model's NumComponents comes from the call counter.
    if nargin < 1
        counterSettings = false;
    end
    calls = 0;
    factory = @build;
    counter = @readCount;
    function model = build(p)
        calls = calls + 1;
        if counterSettings
            p.Components = mod(calls, 3) + 1;
        end
        model = recipeModel(p);
    end
    function value = readCount()
        value = calls;
    end
end

function plsdaComponentCounts()
    model = fit(patworks.classification.PLSDA(NumComponents=2), ...
        reshape(sin(1:80), 20, 4), repelem(["a"; "b"], 10));
    model.predictComponentCounts(reshape(cos(1:12), 3, 4), 1);
end

function stop = recordFold(seen, fold, folds)
    seen('folds') = [seen('folds'); fold, folds];
    stop = fold >= 2;
end

function cancelAt(app, k, at)
    if k == at
        app.cancelRun();
    end
end

function n = callLog(action, p)
    % Calls of loggedRecipeModel and ownStreamModel (a call log kept out of
    % the factories themselves, so they stay pure). "read" returns the call
    % count, "sequence" the candidate settings of the logged calls in call
    % order ("Recipe/Components"; "" for calls logged without settings).
    persistent count order
    if isempty(count) || action == "reset"
        count = 0;
        order = strings(0, 1);
    elseif action == "add"
        count = count + 1;
        if nargin > 1
            order(end+1, 1) = string(p.Recipe) + "/" + string(p.Components);
        else
            order(end+1, 1) = "";
        end
    end
    if action == "sequence"
        n = order;
    else
        n = count;
    end
end

function model = loggedRecipeModel(p)
    callLog("add", p);
    model = recipeModel(p);
end

function model = ownStreamModel(p)
    callLog("add");
    RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', 11));
    model = recipeModel(p);
end

function model = persistentCounterModel(p)
    % Counter-based settings through a persistent variable.
    persistent calls
    if isempty(calls) || (isstring(p) && p == "reset")
        calls = 0;
        model = [];
        if isstring(p)
            return
        end
    end
    calls = calls + 1;
    p.Components = mod(calls, 3) + 1;
    model = recipeModel(p);
end

function model = persistentStreamModel(p)
    % A random stream of its own, kept between calls, drawn from each call.
    persistent stream
    if isempty(stream) || (isstring(p) && p == "reset")
        stream = RandStream('mt19937ar', 'Seed', 23);
        model = [];
        if isstring(p)
            return
        end
    end
    RandStream.setGlobalStream(stream);
    p.Components = randi(3);
    model = recipeModel(p);
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end
