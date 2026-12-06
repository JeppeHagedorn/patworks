classdef FastPLS1IntegrationTest < matlab.unittest.TestCase
    %FastPLS1IntegrationTest - Batched PLS1 call sites agree with the exact path
    %   Every call site wired to the batched PLS1 engines is run twice on the
    %   bundled studies (rows and columns subset to keep the class short):
    %   with the engines on (default) and with patworks.internal.fastPLS1
    %   switched off, which restores the per-resample fits. Predictions and
    %   RMSECV must agree to 1e-8 relative, coefficients to 1e-6, selected
    %   variables and component counts exactly. See
    %   docs/design/FAST_PLS1_RESAMPLING.md, section 6.

    properties (TestParameter)
        scale = struct('centred', false, 'autoscaled', true)
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            before = patworks.internal.fastPLS1();
            testCase.addTeardown(@() restoreSwitch(before));
            patworks.internal.fastPLS1("on");
        end
    end

    methods (Test)
        function mcuveMatchesTheExactPath(testCase, scale)
            [X, y] = study("tablets");
            selector = patworks.featureSelection.MCUVESelector(TopK=40, NumComponents=6, ...
                NumResamples=40, Scale=scale, ReturnSamples=true);
            [fast, exact] = bothPaths(@() fit(selector, X, y));
            testCase.verifyEqual(fast.SampleRows, exact.SampleRows);
            verifyRelative(testCase, fast.CoefficientMean, exact.CoefficientMean, 1e-6);
            verifyRelative(testCase, fast.CoefficientSD, exact.CoefficientSD, 1e-6);
            testCase.verifyEqual(fast.SupportMask, exact.SupportMask);
        end

        function mcuveWideDataAndConstantColumns(testCase)
            [X, y] = study("beer");
            X(:, 5) = 1;                            % constant: never kept, score 0
            X(1:20, 9) = 0;                         % constant in some draws
            selector = patworks.featureSelection.MCUVESelector(TopK=30, NumComponents=4, NumResamples=30);
            [fast, exact] = bothPaths(@() fit(selector, X, y));
            verifyRelative(testCase, fast.CoefficientMean, exact.CoefficientMean, 1e-6);
            testCase.verifyEqual(fast.FeatureScores(5), 0);
            testCase.verifyEqual(fast.SupportMask, exact.SupportMask);
        end

        function mcuveRankDeficientDrawsRaiseAsBefore(testCase)
            stream = RandStream('mt19937ar', 'Seed', 4);
            X = repelem(randn(stream, 6, 30), 5, 1);   % 6 distinct rows
            y = repelem(randn(stream, 6, 1), 5, 1);
            selector = patworks.featureSelection.MCUVESelector(TopK=5, NumComponents=6, ...
                NumResamples=10, SampleFraction=0.5);
            testCase.verifyError(@() fit(selector, X, y), 'patworks:featureSelection:MonteCarloRank');
            scope = patworks.internal.fastPLS1("off"); %#ok<NASGU>
            testCase.verifyError(@() fit(selector, X, y), 'patworks:featureSelection:MonteCarloRank');
        end

        function mccvMatchesTheExactPath(testCase, scale)
            [X, y] = study("corn");
            template = patworks.regression.PLS(NumComponents=8, Scale=scale);
            [fast, exact] = bothPaths(@() patworks.outliers.mccvOutlierMap(template, X, y, ...
                NumResamples=40, NJobs=1));
            verifyRelative(testCase, fast.MeanAbsError, exact.MeanAbsError, 1e-8);
            verifyRelative(testCase, fast.ErrorSD, exact.ErrorSD, 1e-8);
            testCase.verifyEqual(fast.TestCount, exact.TestCount);
            testCase.verifyEqual(fast.FlaggedIndices, exact.FlaggedIndices);
            testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
        end

        function mccvGroupsAndStatelessPrefix(testCase)
            [X, y] = study("glucose");
            groups = ceil((1:size(X, 1)).' / 3);
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=10)});
            [fast, exact] = bothPaths(@() patworks.outliers.mccvOutlierMap(template, X, y, ...
                NumResamples=30, Groups=groups, NJobs=1));
            verifyRelative(testCase, fast.MeanAbsError, exact.MeanAbsError, 1e-8);
            testCase.verifyEqual(fast.FlaggedIndices, exact.FlaggedIndices);
            testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
        end

        function bootstrapMatchesTheExactPath(testCase, scale)
            [X, y] = study("beer");
            query = X(1:5, :) + 0.01;
            template = patworks.regression.PLS(NumComponents=4, Scale=scale);
            runCall = @() patworks.modelSelection.bootstrapPLS(template, X, y, NumBootstraps=50, ...
                KeepBootstraps=true, QueryX=query, Seed=7, NJobs=1);
            [fast, exact] = bothPaths(runCall);
            testCase.verifyEqual(fast.ResampleIndices, exact.ResampleIndices);
            testCase.verifyEqual(fast.NumValid, exact.NumValid);
            verifyRelative(testCase, fast.RegressionCoefficients.Bootstraps, ...
                exact.RegressionCoefficients.Bootstraps, 1e-6);
            verifyRelative(testCase, fast.RegressionCoefficients.Lower, ...
                exact.RegressionCoefficients.Lower, 1e-6);
            verifyRelative(testCase, fast.VIP.Bootstraps, exact.VIP.Bootstraps, 1e-6);
            verifyRelative(testCase, fast.Loadings.Bootstraps, exact.Loadings.Bootstraps, 1e-6);
            verifyRelative(testCase, fast.Weights.Upper, exact.Weights.Upper, 1e-6);
            verifyRelative(testCase, fast.Loadings.JackknifeEstimates, ...
                exact.Loadings.JackknifeEstimates, 1e-6);
            verifyRelative(testCase, fast.OOBPrediction.Mean, exact.OOBPrediction.Mean, 1e-8);
            verifyRelative(testCase, fast.QueryPrediction.Lower, exact.QueryPrediction.Lower, 1e-8);
            verifyRelative(testCase, fast.Diagnostics.CorrelationsBefore, ...
                exact.Diagnostics.CorrelationsBefore, 1e-8);
            testCase.verifyEqual(fast.Execution.Bootstrap.Reason, "batched-pls1");
        end

        function bootstrapGroupsWildAndPrefix(testCase)
            [X, y] = study("corn");
            groups = ceil((1:size(X, 1)).' / 2);
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=5)});
            grouped = @() patworks.modelSelection.bootstrapPLS(template, X, y, NumBootstraps=50, ...
                Resample="groups", Groups=groups, Quantities=["reg" "vip"], KeepBootstraps=true, ...
                Seed=3, NJobs=1);
            [fast, exact] = bothPaths(grouped);
            verifyRelative(testCase, fast.RegressionCoefficients.Bootstraps, ...
                exact.RegressionCoefficients.Bootstraps, 1e-6);
            verifyRelative(testCase, fast.VIP.Lower, exact.VIP.Lower, 1e-6);
            wild = @() patworks.modelSelection.bootstrapPLS(5, X, y, NumBootstraps=50, ...
                Resample="wild-rademacher", Quantities="reg", KeepBootstraps=true, Seed=3, NJobs=1);
            [fast, exact] = bothPaths(wild);
            verifyRelative(testCase, fast.RegressionCoefficients.Bootstraps, ...
                exact.RegressionCoefficients.Bootstraps, 1e-6);
        end

        function bootstrapScoresKeepTheExactPath(testCase)
            [X, y] = study("beer");
            runCall = @() patworks.modelSelection.bootstrapPLS(3, X, y, NumBootstraps=50, ...
                Quantities=["reg" "scores"], Seed=2, NJobs=1);
            [fast, exact] = bothPaths(runCall);
            testCase.verifyEqual(fast.RegressionCoefficients.Lower, exact.RegressionCoefficients.Lower);
            testCase.verifyNotEqual(fast.Execution.Bootstrap.Reason, "batched-pls1");
        end

        function pathSearchLeaveOneOutAndRepeatedFolds(testCase, scale)
            [X, y] = study("tablets");
            X = X(1:120, :);
            y = y(1:120);
            loo = patworks.modelSelection.makeSplits(numel(y), Method="loo");
            repeated = patworks.modelSelection.makeSplits(numel(y), NumFolds=5, NumRepeats=4, Seed=9);
            for splits = {loo, repeated}
                runCall = @() patworks.modelSelection.plsPathSearch(@(~) [], struct(), 1:18, X, y, ...
                    Splits=splits{1}, ModelOptions=struct('Scale', scale), NJobs=1);
                [fast, exact] = bothPaths(runCall);
                verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
                testCase.verifyEqual(fast.BestNumComponents, exact.BestNumComponents);
                verifyRelative(testCase, vertcat(fast.BestCV.SplitPredictions{:}), ...
                    vertcat(exact.BestCV.SplitPredictions{:}), 1e-8);
                testCase.verifyEqual(fast.Work.PLSFitCalls, exact.Work.PLSFitCalls);
                testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
            end
        end

        function pathSearchPrefixesAndDeepComponents(testCase)
            [X, y] = study("corn");
            folds = mod((0:size(X, 1) - 1).', 8) + 1;
            recipes = struct('Name', {"none", "snv", "msc"});
            runCall = @() patworks.modelSelection.plsPathSearch(@recipe, recipes, 1:25, X, y, ...
                FoldIDs=folds, NJobs=1);
            [fast, exact] = bothPaths(runCall);
            verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
            testCase.verifyEqual(fast.BestIndex, exact.BestIndex);
            testCase.verifyEqual(fast.Results.Status, exact.Results.Status);
        end

        function pathSearchRankDeficientData(testCase)
            stream = RandStream('mt19937ar', 'Seed', 8);
            X = randn(stream, 40, 3) * randn(stream, 3, 60);      % rank 3
            y = X(:, 1) + 0.01 * randn(stream, 40, 1);
            folds = mod((0:39).', 4) + 1;
            previous = warning('off', 'patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(previous));
            runCall = @() patworks.modelSelection.plsPathSearch(@(~) [], struct(), 1:6, X, y, ...
                FoldIDs=folds, NJobs=1);
            [fast, exact] = bothPaths(runCall);
            verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
            testCase.verifyEqual(fast.BestNumComponents, exact.BestNumComponents);
        end

        function intervalSearchesMatchTheExactPath(testCase, scale)
            [X, y] = study("glucose");
            folds = mod((0:size(X, 1) - 1).', 5) + 1;
            runCall = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=40, Components=1:8, ...
                FoldIDs=folds, ModelOptions=struct('Scale', scale), NJobs=1);
            [fast, exact] = bothPaths(runCall);
            verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
            testCase.verifyEqual(fast.SelectedIndices, exact.SelectedIndices);
            testCase.verifyEqual(fast.BestNumComponents, exact.BestNumComponents);
            prepared = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=60, Components=1:6, ...
                FoldIDs=folds, PreprocessingFactory=@(~) patworks.preprocessing.SNV(), NJobs=1);
            [fast, exact] = bothPaths(prepared);
            verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
            testCase.verifyEqual(fast.SelectedIndices, exact.SelectedIndices);
        end

        function multiIntervalSearchMatchesTheExactPath(testCase)
            [X, y] = study("beer");
            folds = mod((0:size(X, 1) - 1).', 5) + 1;
            runCall = @() patworks.modelSelection.multiIntervalPLSSearch(X, y, Width=93, ...
                Components=1:5, FoldIDs=folds, Strategy="forward", MaxIntervals=3, NJobs=1);
            [fast, exact] = bothPaths(runCall);
            testCase.verifyEqual(fast.SelectedIndices, exact.SelectedIndices);
            verifyRelative(testCase, fast.BestScore, exact.BestScore, 1e-8);
        end

        function carsMatchesTheExactPath(testCase)
            [X, y] = study("tablets");
            selector = patworks.featureSelection.CARSSelector(NumIterations=20, NumComponents=8);
            [fast, exact] = bothPaths(@() fit(selector, X, y));
            verifyRelative(testCase, fast.Path.RMSECV, exact.Path.RMSECV, 1e-8);
            testCase.verifyEqual(fast.BestIteration, exact.BestIteration);
            testCase.verifyEqual(fast.SupportMask, exact.SupportMask);
        end

        function permutationWorkflowGivesTheSamePValues(testCase, scale)
            [X, y] = study("corn");
            n = numel(y);
            folds = mod((0:n - 1).', 5) + 1;
            workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=6, FoldIDs=folds, Scale=scale);
            groups = ceil((1:n).' / 2);
            blocks = ceil((1:n).' / 20);
            runCall = @() patworks.modelSelection.permutationTest(workflow, X, y, NumPermutations=39, ...
                Groups=groups, ExchangeabilityBlocks=blocks, ReturnPermutations=true, NJobs=1);
            [fast, exact] = bothPaths(runCall);
            testCase.verifyEqual(fast.Permutations, exact.Permutations);
            verifyRelative(testCase, fast.ObservedStatistic, exact.ObservedStatistic, 1e-8);
            verifyRelative(testCase, fast.NullStatistics, exact.NullStatistics, 1e-8);
            testCase.verifyEqual(fast.PValue, exact.PValue);
            testCase.verifyEqual(fast.Scoring, exact.Scoring);
            testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
            direct = workflow(X, y);
            verifyRelative(testCase, fast.ObservedStatistic, direct.Score, 1e-8);
        end

        function permutationSuppliedOrdersAndScorings(testCase)
            [X, y] = study("beer");
            n = numel(y);
            stream = RandStream('mt19937ar', 'Seed', 12);
            orders = zeros(n, 20);
            for k = 1:20
                orders(:, k) = randperm(stream, n).';
            end
            orders(:, 3) = (1:n).';                          % identity: ties the observed value
            splits = patworks.modelSelection.makeSplits(n, NumFolds=4, NumRepeats=2, Seed=1);
            for scoring = ["rmse", "r2"]
                workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=4, Splits=splits, ...
                    Scoring=scoring, Aggregation="mean-fold");
                runCall = @() patworks.modelSelection.permutationTest(workflow, X, y, ...
                    Permutations=orders, NJobs=1);
                [fast, exact] = bothPaths(runCall);
                verifyRelative(testCase, fast.NullStatistics, exact.NullStatistics, 1e-8);
                testCase.verifyEqual(fast.NullStatistics(3), fast.ObservedStatistic);
                testCase.verifyEqual(fast.ExtremeCount, exact.ExtremeCount);
                testCase.verifyEqual(fast.PValue, exact.PValue);
            end
        end

        function wrappedWorkflowIsAnOrdinaryCallable(testCase)
            [X, y] = study("beer");
            folds = mod((0:numel(y) - 1).', 4) + 1;
            workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=3, FoldIDs=folds);
            wrapped = @(X, y) workflow(X, y);
            result = patworks.modelSelection.permutationTest(wrapped, X, y, NumPermutations=5, NJobs=1);
            testCase.verifyNotEqual(result.Execution.Reason, "batched-pls1");
            direct = patworks.modelSelection.permutationTest(workflow, X, y, NumPermutations=5, NJobs=1);
            verifyRelative(testCase, direct.NullStatistics, result.NullStatistics, 1e-8);
            testCase.verifyError(@() patworks.modelSelection.plsCVWorkflow(NumComponents=3), ...
                'patworks:modelSelection:WorkflowSplits');
        end
    end
end

function [fast, exact] = bothPaths(runCall)
    % RUNCALL with the batched engines on, then with the exact path only.
    fast = runCall();
    scope = patworks.internal.fastPLS1("off"); %#ok<NASGU>
    exact = runCall();
end

function verifyRelative(testCase, actual, expected, tolerance)
    scale = max(abs(expected(:)), [], 'omitnan');
    if isempty(scale) || scale == 0
        scale = 1;
    end
    testCase.verifyEqual(actual, expected, AbsTol=tolerance * scale);
end

function [X, y] = study(name)
    % Bundled studies, subset so that the exact path stays quick.
    d = patworks.datasets.load(name);
    switch name
        case "tablets"
            cal = d.role("calibration");
            X = cal.X(:, 1:2:end);
            y = cal.Y(:, 1);
        case "beer"
            cal = d.role("calibration");
            X = cal.X;
            y = cal.Y(:, 1);
        case "corn"
            part = d.where("Instrument", "m5");
            X = part.X;
            y = part.Y(:, 1);
        case "glucose"
            X = d.X(1:4:end, 1:6:end);
            y = d.Y(1:4:end, 1);
    end
end

function prefix = recipe(settings)
    switch settings.Name
        case "snv"
            prefix = patworks.preprocessing.SNV();
        case "msc"
            prefix = patworks.preprocessing.MSC();
        otherwise
            prefix = [];
    end
end

function restoreSwitch(state)
    % Restore the batched-engine switch (called as a statement: no scope).
    patworks.internal.fastPLS1(state);
end
