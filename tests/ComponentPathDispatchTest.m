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

function [shared, independent, saved, elapsed] = bothRoutes(run)
    patworks.modelSelection.internal.componentPathDispatch("enable", true);
    patworks.modelSelection.internal.componentPathDispatch("reset");
    started = tic;
    shared = run();
    elapsed(1) = toc(started);
    saved = patworks.modelSelection.internal.componentPathDispatch("saved");
    old = patworks.modelSelection.internal.componentPathDispatch("enable", false);
    restore = onCleanup(@() patworks.modelSelection.internal.componentPathDispatch("enable", old));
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
        otherwise
            model = pls;
    end
end

function model = noisyFactory(p)
    rand();   % draws from the fold's seeded stream
    model = recipeModel(p);
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end
