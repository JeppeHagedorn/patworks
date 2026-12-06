classdef TreeModelsTest < matlab.unittest.TestCase
    %TreeModelsTest - Native CART core, random forests and gradient boosting
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function singleTreeFitsStepFunctionExactly(testCase)
            x = linspace(0, 1, 40).';
            % The second column carries no signal (alternating 0/1), so the
            % best split is always on x. (A column like cos(7x) can isolate
            % the middle step and greedy CART then rightly uses it first.)
            X = [x, mod((1:40).', 2)];
            y = 1 * (x < 0.3) + 5 * (x >= 0.3 & x < 0.7) - 2 * (x >= 0.7);
            model = fit(patworks.regression.RandomForest(NumTrees=1, Bootstrap=false, ...
                NumPredictorsToSample="all", MinLeafSize=1, NJobs=1), X, y);
            testCase.verifyEqual(model.predict(X), y);
            tree = model.Trees{1};
            testCase.verifyEqual(nnz(tree.Variable), 2);           % two splits
            testCase.verifyEqual(unique(tree.Variable(tree.Variable > 0)), 1);
            testCase.verifyEqual(model.predict([0.1 0; 0.5 0; 0.9 0]), [1; 5; -2]);
            exact = fit(patworks.regression.RandomForest(NumTrees=1, Bootstrap=false, ...
                NumPredictorsToSample="all", MinLeafSize=1, NumBins=Inf, NJobs=1), X, y);
            testCase.verifyEqual(exact.predict(X), y);
        end

        function gradientBoostingStumpIsBestSingleSplit(testCase)
            [X, y] = treeData();
            model = fit(patworks.regression.GradientBoosting(NumTrees=1, LearningRate=1, ...
                MaxDepth=1, MinLeafSize=1), X, y);
            [expected, variable, threshold] = bruteForceStump(X, y);
            testCase.verifyEqual(model.predict(X), expected, AbsTol=1e-12);
            tree = model.Trees{1};
            testCase.verifyEqual(tree.Variable(1), variable);
            testCase.verifyEqual(tree.Threshold(1), threshold, AbsTol=1e-12);
            testCase.verifyEqual(model.InitialPrediction, mean(y), AbsTol=1e-12);
        end

        function gradientBoostingReducesLossAndStopsEarly(testCase)
            [X, y] = treeData();
            model = fit(patworks.regression.GradientBoosting(NumTrees=60, LearningRate=0.2, ...
                MaxDepth=2, Subsample=0.8, Seed=4), X, y);
            testCase.verifyEqual(model.NumTreesFitted, 60);
            testCase.verifyLessThan(model.TrainLoss(end), model.TrainLoss(1));
            stages = model.predictStages(X);
            testCase.verifyEqual(stages(:, end), model.predict(X), AbsTol=1e-12);
            again = fit(patworks.regression.GradientBoosting(NumTrees=60, LearningRate=0.2, ...
                MaxDepth=2, Subsample=0.8, Seed=4), X, y);
            testCase.verifyEqual(again.predict(X), model.predict(X));
            stopped = fit(patworks.regression.GradientBoosting(NumTrees=500, LearningRate=0.5, ...
                MaxDepth=3, ValidationFraction=0.25, NumIterationsNoChange=5), X, y);
            testCase.verifyLessThan(stopped.NumTreesFitted, 500);
            [~, best] = min(stopped.ValidationLoss);
            testCase.verifyEqual(stopped.NumTreesFitted, best);
            testCase.verifyEqual(nnz(stopped.ValidationRows), round(0.25 * size(X, 1)));
        end

        function forestOutOfBagUsesOnlyTreesThatLeftTheRowOut(testCase)
            [X, y] = treeData();
            model = fit(patworks.regression.RandomForest(NumTrees=25, NJobs=1, Seed=11), X, y);
            testCase.verifySize(model.InBag, [size(X, 1) 25]);
            testCase.verifyEqual(sum(double(model.InBag), 1), size(X, 1) * ones(1, 25));
            treeValues = zeros(size(X, 1), 25);
            for t = 1:25
                treeValues(:, t) = patworks.internal.trees.predictTree(model.Trees{t}, X);
            end
            outOfBag = model.InBag == 0;
            expected = sum(treeValues .* outOfBag, 2) ./ sum(outOfBag, 2);
            expected(sum(outOfBag, 2) == 0) = NaN;
            testCase.verifyEqual(model.OOBPredictions, expected, AbsTol=1e-12);
            valid = ~isnan(expected);
            testCase.verifyEqual(model.OOBError, sqrt(mean((y(valid) - expected(valid)).^2)), AbsTol=1e-12);
            % A tree fitted on its in-bag rows reproduces rows it used, so
            % OOB predictions must differ from the in-bag ones.
            testCase.verifyGreaterThan(model.OOBError, sqrt(mean((y - model.predict(X)).^2)));
        end

        function forestDependsOnSeedOnly(testCase)
            [X, y] = treeData();
            first = fit(patworks.regression.RandomForest(NumTrees=10, NJobs=1, Seed=5), X, y);
            second = fit(patworks.regression.RandomForest(NumTrees=10, NJobs=1, Seed=5), X, y);
            other = fit(patworks.regression.RandomForest(NumTrees=10, NJobs=1, Seed=6), X, y);
            testCase.verifyEqual(second.predict(X), first.predict(X));
            testCase.verifyEqual(second.InBag, first.InBag);
            testCase.verifyNotEqual(other.InBag, first.InBag);
            % The global stream is neither used nor changed.
            state = rng;
            fit(patworks.regression.RandomForest(NumTrees=3, NJobs=1), X, y);
            after = rng;
            testCase.verifyEqual(after.State, state.State);
        end

        function forestImportanceFindsInformativeVariable(testCase)
            [X, y] = treeData();
            model = fit(patworks.regression.RandomForest(NumTrees=40, NJobs=1, ...
                PermutationImportance=true), X, y);
            [~, impurityTop] = max(model.ImpurityImportance);
            [~, permutationTop] = max(model.OOBPermutationImportance);
            testCase.verifyEqual(impurityTop, 2);
            testCase.verifyEqual(permutationTop, 2);
            testCase.verifySize(model.OOBPermutationImportance, [1 size(X, 2)]);
        end

        function binnedThresholdsAreBinEdges(testCase)
            [X, y] = treeData();
            model = fit(patworks.regression.RandomForest(NumTrees=5, NumBins=4, NJobs=1), X, y);
            testCase.verifySize(model.BinEdges, [3 size(X, 2)]);
            for t = 1:5
                tree = model.Trees{t};
                splits = find(tree.Variable > 0);
                for s = splits.'
                    testCase.verifyTrue(any(model.BinEdges(:, tree.Variable(s)) == tree.Threshold(s)));
                end
            end
        end

        function classificationForestProbabilitiesAndOOB(testCase)
            [X, labels] = classData();
            model = fit(patworks.classification.RandomForest(NumTrees=30, NJobs=1), X, labels);
            testCase.verifyEqual(model.Classes, ["a"; "b"; "c"]);
            P = model.predictProba(X);
            testCase.verifyEqual(sum(P, 2), ones(size(X, 1), 1), AbsTol=1e-12);
            testCase.verifyEqual(model.predict(X), labels);
            treeValues = zeros(size(X, 1), 3);
            counts = zeros(size(X, 1), 1);
            for t = 1:30
                out = model.InBag(:, t) == 0;
                values = patworks.internal.trees.predictTree(model.Trees{t}, X);
                treeValues(out, :) = treeValues(out, :) + values(out, :);
                counts = counts + out;
            end
            valid = counts > 0;
            testCase.verifyEqual(model.OOBProbabilities(valid, :), treeValues(valid, :) ./ counts(valid), AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(model.OOBError, 0);
            testCase.verifyLessThan(model.OOBError, 0.2);
            entropy = fit(patworks.classification.RandomForest(NumTrees=10, ...
                SplitCriterion="entropy", NJobs=1), X, labels);
            testCase.verifyEqual(entropy.predict(X), labels);
        end

        function valueSemanticsSpectralDataAndErrors(testCase)
            [X, y] = treeData();
            d = patworks.SpectralData(X, Y=y);
            templates = {patworks.regression.RandomForest(NumTrees=5, NJobs=1), ...
                patworks.regression.GradientBoosting(NumTrees=5)};
            for k = 1:numel(templates)
                fromData = templates{k}.fit(d);
                fromMatrix = templates{k}.fit(X, y);
                testCase.verifyFalse(templates{k}.IsFitted);
                testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(X));
                testCase.verifyEqual(fromData.score(d), fromMatrix.score(X, y), AbsTol=1e-12);
                testCase.verifyError(@() templates{k}.fit(X, [y y]), 'patworks:regression:MultipleResponses');
            end
            [Xc, labels] = classData();
            dc = patworks.SpectralData(Xc, Samples=table(labels, 'VariableNames', {'Class'}));
            forest = patworks.classification.RandomForest(NumTrees=5, NJobs=1);
            fromData = forest.fit(dc);
            fromMatrix = forest.fit(Xc, labels);
            testCase.verifyEqual(fromData.predictProba(dc), fromMatrix.predictProba(Xc));
            testCase.verifyEqual(fromData.score(dc), fromMatrix.score(Xc, labels));
            testCase.verifyError(@() patworks.regression.RandomForest(NumPredictorsToSample="half"), ...
                'patworks:regression:NumPredictorsToSample');
            testCase.verifyError(@() forest.predict(Xc), 'patworks:estimator:NotFitted');
        end
    end

    methods (Test, TestTags = {'Parallel'})
        function forestDoesNotDependOnNJobs(testCase)
            pool = parallelFixture(testCase);
            [X, y] = treeData();
            serial = fit(patworks.regression.RandomForest(NumTrees=12, NJobs=1, ...
                PermutationImportance=true), X, y);
            parallel = fit(patworks.regression.RandomForest(NumTrees=12, NJobs=pool.NumWorkers, ...
                PermutationImportance=true), X, y);
            testCase.verifyEqual(parallel.Execution.Method, "parallel");
            testCase.verifyEqual(parallel.InBag, serial.InBag);
            testCase.verifyEqual(parallel.predict(X), serial.predict(X));
            testCase.verifyEqual(parallel.OOBPermutationImportance, serial.OOBPermutationImportance);
        end
    end
end

function [X, y] = treeData()
    stream = RandStream("mt19937ar", "Seed", 7);
    X = rand(stream, 80, 5);
    y = 3 * (X(:, 2) > 0.5) + X(:, 4) + 0.05 * randn(stream, 80, 1);
end

function [X, labels] = classData()
    stream = RandStream("mt19937ar", "Seed", 8);
    centres = [0 0 0; 3 0 1; 0 3 -1];
    X = [centres(1, :) + 0.4 * randn(stream, 20, 3); centres(2, :) + 0.4 * randn(stream, 20, 3); ...
        centres(3, :) + 0.4 * randn(stream, 20, 3)];
    labels = [repmat("a", 20, 1); repmat("b", 20, 1); repmat("c", 20, 1)];
end

function [prediction, variable, threshold] = bruteForceStump(X, y)
    % Best single split by exhaustive search over midpoints (first wins ties).
    best = Inf;
    variable = 0;
    threshold = NaN;
    for j = 1:size(X, 2)
        values = unique(X(:, j));
        for k = 1:numel(values) - 1
            cut = (values(k) + values(k + 1)) / 2;
            left = X(:, j) <= cut;
            sse = sum((y(left) - mean(y(left))).^2) + sum((y(~left) - mean(y(~left))).^2);
            if sse < best - 1e-12
                best = sse;
                variable = j;
                threshold = cut;
            end
        end
    end
    left = X(:, variable) <= threshold;
    prediction = zeros(size(y));
    prediction(left) = mean(y(left));
    prediction(~left) = mean(y(~left));
end

function pool = parallelFixture(testCase)
    testCase.assumeTrue(exist('gcp', 'file') == 2 && license('test', 'Distrib_Computing_Toolbox'));
    pool = gcp('nocreate');
    if isempty(pool)
        pool = parpool('Threads', patworks.internal.parallelWorkerLimit());
        testCase.addTeardown(@() delete(pool));
    end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers, 2);
end
