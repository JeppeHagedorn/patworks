classdef FastPLS1IntegrationTest < matlab.unittest.TestCase
    %FastPLS1IntegrationTest - Batched PLS1 call sites agree with the exact path
    %   Every call site wired to the batched PLS1 engines is run twice on the
    %   bundled studies (rows and columns subset to keep the class short):
    %   with the engines on (default) and with patworks.internal.fastPLS1
    %   switched off, which restores the per-resample fits. Predictions and
    %   RMSECV must agree to 1e-8 relative, coefficients to 1e-6, selected
    %   variables and component counts exactly. See
    %   docs/design/FAST_PLS1_RESAMPLING.md, section 6.
    %
    %   The interval searches and CARSSelector take the fold Gram matrices
    %   (engine B) only when a cost model predicts a clear win, and refit
    %   folds whose Gram route is estimated to lose digits. Their tests
    %   therefore force the route (FoldGramAdvantage = 0) and also run it
    %   without the accuracy guard (GramTolerance = Inf), so that the Gram
    %   results themselves are compared with the exact path.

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
            names = ["FoldLoopThreshold", "FilterGramPenalty", "FoldGramAdvantage", ...
                "FoldFitOverhead", "GramTolerance"];
            saved = arrayfun(@(name) patworks.regression.internal.fastPLS1Tuning(name), names);
            testCase.addTeardown(@() restoreTuning(names, saved));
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

        function filtersAcrossSamplesAreNotHoisted(testCase)
            % SavGol/ModifiedSincFilter with Dimension=1 smooth each
            % variable across neighbouring samples. Up to 0.20 the batched
            % path applied them once to all rows, so held-out samples were
            % smoothed into the training rows and the CV error differed
            % from the per-fold path.
            [X, y] = study("corn");
            folds = mod((0:size(X, 1) - 1).', 5) + 1;
            recipes = struct('Name', {"savgol-samples", "sinc-samples"});
            runCall = @() patworks.modelSelection.plsPathSearch(@acrossSamplesRecipe, recipes, 1:8, X, y, ...
                FoldIDs=folds, NJobs=1);
            [fast, exact] = bothPaths(runCall);
            verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
            testCase.verifyEqual(fast.BestIndex, exact.BestIndex);
            plan = patworks.regression.internal.fastPLS1Template(patworks.Pipeline( ...
                {acrossSamplesRecipe(recipes(1)), patworks.regression.PLS(NumComponents=2)}), X, y);
            testCase.verifyFalse(plan.Eligible);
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
            forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0); %#ok<NASGU>
            for tolerance = [1e-12 Inf]
                guard = patworks.regression.internal.fastPLS1Tuning("GramTolerance", tolerance); %#ok<NASGU>
                runCall = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=40, Components=1:8, ...
                    FoldIDs=folds, ModelOptions=struct('Scale', scale), NJobs=1);
                [fast, exact] = bothPaths(runCall);
                verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
                testCase.verifyEqual(fast.SelectedIndices, exact.SelectedIndices);
                testCase.verifyEqual(fast.BestNumComponents, exact.BestNumComponents);
                testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
                prepared = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=60, Components=1:6, ...
                    FoldIDs=folds, PreprocessingFactory=@(~) patworks.preprocessing.SNV(), NJobs=1);
                [fast, exact] = bothPaths(prepared);
                verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
                testCase.verifyEqual(fast.SelectedIndices, exact.SelectedIndices);
                clear guard
            end
        end

        function multiIntervalSearchMatchesTheExactPath(testCase)
            [X, y] = study("beer");
            folds = mod((0:size(X, 1) - 1).', 5) + 1;
            forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0); %#ok<NASGU>
            for tolerance = [1e-12 Inf]
                guard = patworks.regression.internal.fastPLS1Tuning("GramTolerance", tolerance); %#ok<NASGU>
                runCall = @() patworks.modelSelection.multiIntervalPLSSearch(X, y, Width=93, ...
                    Components=1:5, FoldIDs=folds, Strategy="forward", MaxIntervals=3, NJobs=1);
                [fast, exact] = bothPaths(runCall);
                testCase.verifyEqual(fast.SelectedIndices, exact.SelectedIndices);
                verifyRelative(testCase, fast.BestScore, exact.BestScore, 1e-8);
                clear guard
            end
        end

        function carsMatchesTheExactPath(testCase)
            [X, y] = study("tablets");
            selector = patworks.featureSelection.CARSSelector(NumIterations=20, NumComponents=8);
            forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0); %#ok<NASGU>
            for tolerance = [1e-12 Inf]
                guard = patworks.regression.internal.fastPLS1Tuning("GramTolerance", tolerance); %#ok<NASGU>
                [fast, exact] = bothPaths(@() fit(selector, X, y));
                verifyRelative(testCase, fast.Path.RMSECV, exact.Path.RMSECV, 1e-8);
                testCase.verifyEqual(fast.BestIteration, exact.BestIteration);
                testCase.verifyEqual(fast.SupportMask, exact.SupportMask);
                clear guard
            end
        end

        function engineBIsGatedByTheCostModel(testCase)
            % Default: ten wide windows of 926 variables on 40 rows do not
            % earn back the fold Gram matrices, and a fold fit is cheaper
            % than its overhead: the exact per-fold fits run, as with the
            % engines off.
            [X, y] = study("beer");
            folds = mod((0:size(X, 1) - 1).', 5) + 1;
            runCall = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=93, Components=1:5, ...
                FoldIDs=folds, NJobs=1);
            [gated, exact] = bothPaths(runCall);
            testCase.verifyNotEqual(gated.Execution.Reason, "batched-pls1");
            testCase.verifyEqual(gated.Results.SelectionScore, exact.Results.SelectionScore);
            testCase.verifyEqual(gated.SelectedIndices, exact.SelectedIndices);
            selector = patworks.featureSelection.CARSSelector(NumIterations=12, NumComponents=4);
            [gated, exactCars] = bothPaths(@() fit(selector, X, y));
            testCase.verifyEqual(gated.Path.RMSECV, exactCars.Path.RMSECV);
            % forced: the Gram route, within the usual tolerance
            forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0);
            viaGram = runCall();
            clear forced
            testCase.verifyEqual(viaGram.Execution.Reason, "batched-pls1");
            verifyRelative(testCase, viaGram.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
            % no Gram matrices, but fold fits costed above their overhead:
            % the folds of each window are batched without a Gram matrix
            cheap = patworks.regression.internal.fastPLS1Tuning("FoldFitOverhead", 0);
            viaRows = runCall();
            clear cheap
            testCase.verifyEqual(viaRows.Execution.Reason, "batched-pls1");
            verifyRelative(testCase, viaRows.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
            testCase.verifyEqual(viaRows.SelectedIndices, exact.SelectedIndices);
        end

        function filterGridIntervalSearchWithAndWithoutTheGramTransform(testCase)
            % A Savitzky-Golay grid: the fold Gram matrices of the linear
            % filter settings come from D'*G*D (forced on) or from the
            % filtered rows (forced off); both must match the exact path.
            [X, y] = study("corn");
            X = X(:, 1:2:end);
            folds = mod((0:size(X, 1) - 1).', 5) + 1;
            grid = struct('Window', {0, 5, 11, 7}, 'Derivative', {0, 0, 0, 1});
            runCall = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=50, Components=1:4, ...
                FoldIDs=folds, PreprocessingFactory=@filterRecipe, PreprocessingCandidates=grid, NJobs=1);
            multiCall = @() patworks.modelSelection.multiIntervalPLSSearch(X, y, Width=70, ...
                Components=1:3, FoldIDs=folds, MaxIntervals=2, PreprocessingFactory=@filterRecipe, ...
                PreprocessingCandidates=grid(1:2), NJobs=1);
            forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0); %#ok<NASGU>
            guard = patworks.regression.internal.fastPLS1Tuning("GramTolerance", Inf); %#ok<NASGU>
            transform = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", 0);
            withTransform = runCall();
            multiWith = multiCall();
            clear transform
            transform = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", Inf);
            withoutTransform = runCall();
            multiWithout = multiCall();
            clear transform
            scope = patworks.internal.fastPLS1("off");
            exact = runCall();
            multiExact = multiCall();
            clear scope
            for result = {withTransform, withoutTransform}
                testCase.verifyEqual(result{1}.Execution.Reason, "batched-pls1");
                testCase.verifyEqual(result{1}.SelectedIndices, exact.SelectedIndices);
                testCase.verifyEqual(result{1}.BestNumComponents, exact.BestNumComponents);
                testCase.verifyEqual(result{1}.BestPreprocessingIndex, exact.BestPreprocessingIndex);
                verifyRelative(testCase, result{1}.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
            end
            for result = {multiWith, multiWithout}
                testCase.verifyEqual(result{1}.SelectedIndices, multiExact.SelectedIndices);
                verifyRelative(testCase, result{1}.BestScore, multiExact.BestScore, 1e-8);
            end
        end

        function physicalIntervalsReuseTheDowndatedMatrices(testCase)
            % Axis-range windows have per-fold schema stages but no filter:
            % their fold Gram matrices are the downdated ones (identity
            % transform, checked against the cached rows).
            [X, y] = study("beer");
            folds = mod((0:size(X, 1) - 1).', 5) + 1;
            axisInfo = struct('XAxis', 1:size(X, 2), 'XAxisUnits', "channel");
            runCall = @() patworks.modelSelection.intervalPLSSearch(X, y, ...
                PhysicalIntervals=[50 250; 300 500; 520 700; 720 900], Components=1:4, ...
                FoldIDs=folds, Metadata=axisInfo, NJobs=1);
            forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0); %#ok<NASGU>
            guard = patworks.regression.internal.fastPLS1Tuning("GramTolerance", Inf); %#ok<NASGU>
            [fast, exact] = bothPaths(runCall);
            testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
            testCase.verifyEqual(fast.SelectedIndices, exact.SelectedIndices);
            testCase.verifyEqual(fast.BestNumComponents, exact.BestNumComponents);
            verifyRelative(testCase, fast.Results.SelectionScore, exact.Results.SelectionScore, 1e-8);
        end

        function selectionStabilityMatchesTheExactPath(testCase, scale)
            [X, y] = study("corn");
            for method = ["vip", "sr", "coefficient"]
                selector = patworks.modelSelection.plsSelectionWorkflow(Method=method, ...
                    NumComponents=4, Scale=scale, TopK=40);
                runCall = @() patworks.modelSelection.selectionStability(selector, X, y, ...
                    NumResamples=20, Seed=5, NJobs=1);
                [fast, exact] = bothPaths(runCall);
                testCase.verifyEqual(fast.TrainIndices, exact.TrainIndices);
                testCase.verifyEqual(fast.Supports, exact.Supports);
                testCase.verifyEqual(fast.SelectionFrequency, exact.SelectionFrequency);
                testCase.verifyEqual(fast.ChanceAdjustedStability, exact.ChanceAdjustedStability);
                testCase.verifyEqual(fast.SelectedCounts, repmat(40, 20, 1));
                testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
                testCase.verifyNotEqual(exact.Execution.Reason, "batched-pls1");
            end
        end

        function selectionStabilityGroupsThresholdAndSuppliedSubsamples(testCase)
            [X, y] = study("glucose");
            groups = ceil((1:size(X, 1)).' / 3);
            selector = patworks.modelSelection.plsSelectionWorkflow(NumComponents=5);   % VIP > 1
            runCall = @() patworks.modelSelection.selectionStability(selector, X, y, ...
                NumResamples=15, SampleFraction=0.6, Groups=groups, NJobs=1);
            [fast, exact] = bothPaths(runCall);
            testCase.verifyEqual(fast.TrainIndices, exact.TrainIndices);
            testCase.verifyEqual(fast.Supports, exact.Supports);
            testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
            % wide data, leave-one-out subsamples supplied by the caller
            [X, y] = study("beer");
            rows = arrayfun(@(k) setdiff((1:40).', k), 1:12, UniformOutput=false);
            for method = ["sr", "coefficient"]
                selector = patworks.modelSelection.plsSelectionWorkflow(Method=method, ...
                    NumComponents=3, TopK=25);
                runCall = @() patworks.modelSelection.selectionStability(selector, X, y, ...
                    Resamples=rows, NJobs=1);
                [fast, exact] = bothPaths(runCall);
                testCase.verifyEqual(fast.Supports, exact.Supports);
                testCase.verifyEqual(fast.StableIndices, exact.StableIndices);
            end
        end

        function selectionStabilityKeepsOtherSelectorsAndFallsBack(testCase)
            [X, y] = study("beer");
            selector = patworks.modelSelection.plsSelectionWorkflow(NumComponents=3, TopK=30);
            direct = patworks.modelSelection.selectionStability(selector, X, y, NumResamples=8, NJobs=1);
            testCase.verifyEqual(direct.Execution.Reason, "batched-pls1");
            % wrapped in another function: an ordinary selector
            wrapped = @(X, y, context) selector(X, y, context);
            ordinary = patworks.modelSelection.selectionStability(wrapped, X, y, NumResamples=8, NJobs=1);
            testCase.verifyNotEqual(ordinary.Execution.Reason, "batched-pls1");
            testCase.verifyEqual(ordinary.Supports, direct.Supports);
            % two responses: outside the batched engine
            both = patworks.modelSelection.selectionStability(selector, X, [y, y.^2], ...
                NumResamples=4, NJobs=1);
            testCase.verifyNotEqual(both.Execution.Reason, "batched-pls1");
            testCase.verifyEqual(both.SuccessfulResamples, 4);
            % a variable without variance: VIP stays batched, the selectivity
            % ratio hands every subsample to the exact selector
            X(:, 5) = 1;
            for method = ["vip", "sr"]
                constant = patworks.modelSelection.plsSelectionWorkflow(Method=method, ...
                    NumComponents=3, TopK=20);
                [fast, exact] = bothPaths(@() patworks.modelSelection.selectionStability( ...
                    constant, X, y, NumResamples=6, NJobs=1));
                testCase.verifyEqual(fast.Supports, exact.Supports);
                testCase.verifyFalse(any(fast.Supports(:, 5)));
                testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
            end
        end

        function selectionStabilityErrorsAsTheExactPath(testCase)
            [X, y] = study("beer");
            X = X(:, 1:30:end);                           % 31 variables
            tooMany = patworks.modelSelection.plsSelectionWorkflow(NumComponents=2, TopK=40);
            for state = ["on", "off"]
                scope = patworks.internal.fastPLS1(state); %#ok<NASGU>
                testCase.verifyError(@() patworks.modelSelection.selectionStability(tooMany, X, y, ...
                    NumResamples=4, NJobs=1), 'patworks:featureSelection:InvalidTopK');
                testCase.verifyError(@() patworks.modelSelection.selectionStability(tooMany, X, y, ...
                    NumResamples=4, ErrorAction="record", NJobs=1), ...
                    'patworks:modelSelection:StabilityNoSuccess');
                clear scope
            end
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

function prefix = acrossSamplesRecipe(settings)
    if settings.Name == "savgol-samples"
        prefix = patworks.preprocessing.SavGol(Window=5, PolyOrder=2, Dimension=1);
    else
        prefix = patworks.preprocessing.ModifiedSincFilter(Window=7, Dimension=1);
    end
end

function restoreSwitch(state)
    % Restore the batched-engine switch (called as a statement: no scope).
    patworks.internal.fastPLS1(state);
end

function restoreTuning(names, saved)
    for index = 1:numel(names)
        patworks.regression.internal.fastPLS1Tuning(names(index), saved(index));
    end
end

function step = filterRecipe(settings)
    % Savitzky-Golay smoothing or derivative; Window 0 means no filter.
    if settings.Window == 0
        step = [];
    else
        step = patworks.preprocessing.SavGol(Window=settings.Window, PolyOrder=2, ...
            Derivative=settings.Derivative);
    end
end
