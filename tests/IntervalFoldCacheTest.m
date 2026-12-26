classdef IntervalFoldCacheTest < matlab.unittest.TestCase
    %IntervalFoldCacheTest - Fold set-up shared by the interval searches
    %   precomputeIntervalFolds copies the rows of a fold only for a cache
    %   that is read; the searches must score the chosen columns as
    %   crossValidate does, with and without the fold Gram matrices, and
    %   accept every form of fold label.

    properties (TestParameter)
        design = struct('fiveFolds', 5, 'leaveOneOut', 40)
        recipe = struct('none', "none", 'smooth', "smooth")
        strategy = struct('oneStage', "exhaustive", 'twoStages', "forward")
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function noRowsAreKeptWhenTheCacheIsNotRead(testCase)
            [X, y, folds] = study(5);
            [cache, work, pathOpts] = buildCache(X, y, folds, "none");
            testCase.verifySize(cache, [1 5]);
            testCase.verifyTrue(all(arrayfun(@(c) isempty(c.TrainX) && isempty(c.TestX), cache)));
            testCase.verifyFalse(any([cache.HasStages]));
            testCase.verifyTrue(all(arrayfun(@(c) isempty(c.Error), cache)));
            testCase.verifyEqual(work.PreprocessingFitCalls, 0);
            testCase.verifyTrue(pathOpts.FeatureSliceOnly);
            testCase.verifyFalse(isfield(pathOpts, 'PrecomputedFolds'));
        end

        function rowsAreKeptWhenTheCacheIsRead(testCase)
            [X, y, folds] = study(5);
            returned = buildCache(X, y, folds, ["none", "none"]);
            verifyRawRows(testCase, returned(1, :), X, folds);
            verifyRawRows(testCase, returned(2, :), X, folds);

            % A recipe with a fitted stage: the whole cache travels to the search
            [~, work, pathOpts] = buildCache(X, y, folds, ["none", "smooth"]);
            testCase.verifyFalse(isfield(pathOpts, 'FeatureSliceOnly'));
            testCase.verifyEqual(work.PreprocessingFitCalls, 5);
            testCase.verifySize(pathOpts.PrecomputedFolds, [2 5]);
            verifyRawRows(testCase, pathOpts.PrecomputedFolds(1, :), X, folds);
            for f = 1:5
                [train, fitted] = fitTransform(recipeStep(struct('Kind', "smooth")), X(folds ~= f, :));
                testCase.verifyEqual(pathOpts.PrecomputedFolds(2, f).TrainX, train, AbsTol=1e-13);
                testCase.verifyEqual(pathOpts.PrecomputedFolds(2, f).TestX, ...
                    transform(fitted, X(folds == f, :)), AbsTol=1e-13);
            end
        end

        function aFailedRecipeKeepsTheRowsOfTheOthers(testCase)
            [X, y, folds] = study(5);
            [~, ~, pathOpts] = buildCache(X, y, folds, ["none", "broken"]);
            verifyRawRows(testCase, pathOpts.PrecomputedFolds(1, :), X, folds);
            for f = 1:5
                failed = pathOpts.PrecomputedFolds(2, f);
                testCase.verifyEqual(string(failed.Error.identifier), "IntervalFoldCacheTest:BrokenRecipe");
                testCase.verifyEmpty(failed.TrainX);
            end
            found = patworks.modelSelection.intervalPLSSearch(X, y, Width=4, Components=1:3, ...
                FoldIDs=folds, PreprocessingFactory=@recipeStep, ...
                PreprocessingCandidates=struct('Kind', {"none", "broken"}), NJobs=1);
            testCase.verifyEqual(found.BestPreprocessingIndex, 1);
            testCase.verifyEqual(nnz(found.Results.Status == "passed"), 6 * 3);
            testCase.verifyEqual(nnz(found.Results.Status == "failed"), 6 * 3);
            testCase.verifyEqual(found.BestScore, directScore(X, y, folds, found), AbsTol=1e-10);
        end

        function searchesEqualCrossValidationOfTheChosenColumns(testCase, design)
            [X, y, folds] = study(design);
            single = patworks.modelSelection.intervalPLSSearch(X, y, Width=4, Components=1:3, ...
                FoldIDs=folds, NJobs=1);
            testCase.verifyEqual(single.BestIntervalIndex, 2);
            testCase.verifyEqual(single.SelectedIndices, (5:8).');
            testCase.verifyEqual(single.BestScore, directScore(X, y, folds, single), AbsTol=1e-10);

            several = patworks.modelSelection.multiIntervalPLSSearch(X, y, Width=4, Components=1:3, ...
                FoldIDs=folds, MaxIntervals=2, NJobs=1);
            testCase.verifyEqual(several.SelectedIntervalIndices, [2 5]);
            testCase.verifyEqual(several.SelectedIndices, [5:8, 17:20].');
            testCase.verifyEqual(several.BestScore, directScore(X, y, folds, several), AbsTol=1e-10);
        end

        function gramRouteAndPerFoldRouteAgreeOnTheFirstStage(testCase, recipe, strategy)
            % The first stage reuses the fold Gram matrices built for the
            % search. Results cannot show the sharing itself; they must be
            % those of the per-fold fits.
            [X, y, folds] = study(5);
            minimum = 1 + (strategy == "exhaustive");     % all pairs at once, or windows and then pairs
            search = @() patworks.modelSelection.multiIntervalPLSSearch(X, y, Width=4, ...
                Components=1:3, FoldIDs=folds, Strategy=strategy, MinIntervals=minimum, ...
                MaxIntervals=2, PreprocessingFactory=@recipeStep, ...
                PreprocessingCandidates=struct('Kind', recipe), Refit=false, NJobs=1);
            forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0);
            viaGram = search();
            clear forced
            never = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", Inf);
            viaRows = search();
            clear never
            testCase.verifyNumElements(viaGram.PathExecutions, 3 - minimum);
            testCase.verifyEqual(viaGram.PathExecutions{1}.Reason, "batched-pls1");
            testCase.verifyNotEqual(viaRows.PathExecutions{1}.Reason, "batched-pls1");
            testCase.verifyEqual(viaGram.SelectedIntervalIndices, [2 5]);
            testCase.verifyEqual(viaGram.SelectedIndices, viaRows.SelectedIndices);
            testCase.verifyEqual(viaGram.BestNumComponents, viaRows.BestNumComponents);
            testCase.verifyEqual(viaGram.Results.SelectionScore, viaRows.Results.SelectionScore, ...
                RelTol=1e-10);
        end

        function textFoldLabelsGiveTheSearchOfTheNumberedFolds(testCase)
            % A cell array of fold labels used to expand the options of the
            % path search to one element per row.
            [X, y, folds] = study(5);
            labels = "fold-" + string(folds);
            [~, ~, pathOpts] = buildCache(X, y, cellstr(labels), "none");
            testCase.verifySize(pathOpts, [1 1]);
            testCase.verifyEqual(pathOpts.FoldIDs, cellstr(labels));

            one = @(ids) patworks.modelSelection.intervalPLSSearch(X, y, Width=4, ...
                Components=1:3, FoldIDs=ids, NJobs=1);
            several = @(ids) patworks.modelSelection.multiIntervalPLSSearch(X, y, Width=4, ...
                Components=1:3, FoldIDs=ids, MaxIntervals=2, NJobs=1);
            for search = {one, several}
                expected = search{1}(folds);
                for ids = {labels, cellstr(labels), cellstr(labels).'}
                    actual = search{1}(ids{1});
                    testCase.verifySize(actual, [1 1]);
                    testCase.verifyEqual(actual.SelectedIndices, expected.SelectedIndices);
                    testCase.verifyEqual(actual.BestNumComponents, expected.BestNumComponents);
                    testCase.verifyEqual(actual.Results.SelectionScore, expected.Results.SelectionScore);
                    testCase.verifyEqual(actual.BestCV.FoldIDs, labels);
                end
            end
        end
    end
end

function [X, y, folds] = study(numFolds)
    % Two bands (variables 5:8 and 17:20, windows 2 and 5 of width 4) that
    % follow two concentrations, both needed for y; closed-form ripple as
    % noise, no random numbers.
    rows = (1:40).';
    concentrations = [sin(0.9 * rows), cos(2.3 * rows)];
    variables = 1:24;
    bands = [exp(-0.5 * (variables - 6.5).^2); exp(-0.5 * (variables - 18.5).^2)];
    X = concentrations * bands + 0.05 * sin(1.3 * rows * variables + 0.7 * rows.^2);
    y = concentrations * [2; -1.5] + 0.05 * sin(3.1 * rows.^2);
    folds = mod(rows - 1, numFolds) + 1;
end

function varargout = buildCache(X, y, folds, kinds)
    % precomputeIntervalFolds as the searches call it, with as many outputs
    % as the caller asks for.
    [splits, ~, ~, ~] = patworks.modelSelection.internal.resolveSplits([], folds, size(X, 1));
    options = struct('Splits', [], 'FoldIDs', {folds}, 'Groups', [], 'ModelOptions', struct(), ...
        'Scoring', "rmse", 'Direction', "auto", 'ErrorAction', "record", 'Refit', false, ...
        'Metadata', struct(), 'SampleMetadata', struct(), 'SampleWeights', [], ...
        'Aggregation', "pooled", 'Seed', 2300, 'NJobs', 1);
    candidates = struct('Kind', num2cell(kinds));
    varargout = cell(1, max(nargout, 1));
    [varargout{:}] = patworks.modelSelection.internal.precomputeIntervalFolds( ...
        X, y, splits, candidates, @recipeStep, size(X, 2), [], options);
end

function step = recipeStep(settings)
    switch settings.Kind
        case "smooth"
            step = patworks.preprocessing.SavGol(Window=5, PolyOrder=2);
        case "broken"
            error('IntervalFoldCacheTest:BrokenRecipe', 'This recipe cannot be built.');
        otherwise
            step = [];
    end
end

function verifyRawRows(testCase, cache, X, folds)
    for f = 1:numel(cache)
        testCase.verifyEqual(cache(f).TrainX, X(folds ~= f, :));
        testCase.verifyEqual(cache(f).TestX, X(folds == f, :));
    end
end

function score = directScore(X, y, folds, found)
    % RMSECV of the chosen columns by crossValidate, which has no fold cache.
    model = patworks.regression.PLS(NumComponents=found.BestNumComponents, Scale=false);
    cv = patworks.modelSelection.crossValidate(model, X(:, found.SelectedIndices), y, ...
        FoldIDs=folds, Scoring="rmse", NJobs=1);
    score = cv.Score;
end
