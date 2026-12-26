classdef IntervalFoldCacheTest < matlab.unittest.TestCase
    %IntervalFoldCacheTest - Fold set-up shared by the interval searches
    %   The searches must accept every form of fold label.

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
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
