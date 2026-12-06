classdef ParallelSearchTest < matlab.unittest.TestCase
    %ParallelSearchTest - Verify ordered opt-in candidate concurrency

    methods (TestClassSetup)
        function rootOnPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            % These tests compare serial and parfor scheduling of the exact
            % per-fold fits; the batched PLS1 engine (always serial) is
            % compared with the exact path in FastPLS1IntegrationTest.
            scope = patworks.internal.fastPLS1("off");
            testCase.addTeardown(@() delete(scope));
        end
    end

    methods (Test)
        function explicitSerialRetainsStableRanksAndRefit(testCase)
            [X,y,folds] = data();
            actual = patworks.modelSelection.gridSearch(@model, ...
                struct('Components',{2,2}),X,y,FoldIDs=folds,NJobs=1);

            testCase.verifyEqual(actual.BestIndex,1);
            testCase.verifyEqual(actual.Results.Rank,[1;2]);
            testCase.verifyEqual(actual.Execution.Method,"serial");
            testCase.verifyEqual(actual.Execution.Concurrency,1);
            testCase.verifyTrue(actual.BestEstimator.IsFitted);
        end

        function invalidJobCountsAreRejected(testCase)
            [X,y,folds] = data();
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                @model,struct('Components',{1,2}),X,y,FoldIDs=folds,NJobs=0), ...
                'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@() patworks.modelSelection.randomSearch( ...
                @model,struct('Components',{1,2}),X,y,FoldIDs=folds,NJobs=1.5), ...
                'patworks:parallel:InvalidNJobs');
        end
    end

    methods (Test,TestTags={'Parallel','PCT'})
        function parallelCandidatesMatchSerialPredictionsAndKeepPool(testCase)
            pool = requirePool(testCase);
            [X,y,folds] = data();
            candidates = struct('Components',{1,2,3,2});
            expected = patworks.modelSelection.gridSearch(@model,candidates,X,y,FoldIDs=folds,NJobs=1);
            actual = patworks.modelSelection.gridSearch(@model,candidates,X,y,FoldIDs=folds,NJobs=6);

            testCase.verifyEqual(actual.Results.MeanScore,expected.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(actual.Results.Rank,expected.Results.Rank);
            testCase.verifyEqual(actual.BestIndex,expected.BestIndex);
            testCase.verifyEqual(actual.BestCV.OutOfFoldPredictions, ...
                expected.BestCV.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(actual.BestEstimator.predict(X),expected.BestEstimator.predict(X),AbsTol=0);
            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(actual.Execution.Concurrency,min([6,pool.NumWorkers,actual.Execution.TaskCount]));
            testCase.verifyEqual(gcp('nocreate'),pool);
        end

        function parallelErrorsAndTiesFollowOriginalCandidateOrder(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            candidates = struct('Components',{-1,2,-2,2});
            actual = patworks.modelSelection.gridSearch(@model,candidates,X,y,FoldIDs=folds,NJobs=6);

            testCase.verifyEqual(actual.Results.Status,["failed";"passed";"failed";"passed"]);
            testCase.verifyEqual(actual.Results.Rank([2 4]),[1;2]);
            testCase.verifyEqual(actual.BestIndex,2);
            testCase.verifyEqual(actual.Results.ErrorIdentifier([1 3]), ...
                ["patworks:test:SearchFailure";"patworks:test:SearchFailure"]);
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                @model,candidates,X,y,FoldIDs=folds,NJobs=6,ErrorAction="error"), ...
                'patworks:test:SearchFailure');
        end

        function randomSearchSeedAndGlobalRngArePreserved(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            candidates = struct('Components',{1,2,3,1,2});
            before = rng;
            expected = patworks.modelSelection.randomSearch(@model,candidates,X,y, ...
                FoldIDs=folds,NumCandidates=4,Seed=23,NJobs=1);
            actual = patworks.modelSelection.randomSearch(@model,candidates,X,y, ...
                FoldIDs=folds,NumCandidates=4,Seed=23,NJobs=6);

            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(actual.CandidateIndices,expected.CandidateIndices);
            testCase.verifyEqual(actual.BestOriginalIndex,expected.BestOriginalIndex);
            testCase.verifyEqual(actual.Results.MeanScore,expected.Results.MeanScore,AbsTol=0);
        end

        function seededAugmentationMatchesIndependentSerialEvaluation(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            candidates = struct('Components',{1,2,3});
            expected = patworks.modelSelection.gridSearch(@noisyModel,candidates,X,y,FoldIDs=folds,NJobs=1);
            actual = patworks.modelSelection.gridSearch(@noisyModel,candidates,X,y,FoldIDs=folds,NJobs=6);

            testCase.verifyEqual(actual.Results.MeanScore,expected.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(actual.BestCV.OutOfFoldPredictions, ...
                expected.BestCV.OutOfFoldPredictions,AbsTol=0);
        end

        function heavyTailCandidatesPreserveExactScoresRanksAndScaleWithOpenPool(testCase)
            pool = requirePool(testCase);
            t = (1:24).';
            grid = linspace(0, 1, 16);
            X = 1.5 + (0.8 + 0.1 * sin(t / 3)) .* exp(-((grid - 0.35) / 0.12).^2) + ...
                (0.5 + 0.1 * cos(t / 4)) .* exp(-((grid - 0.72) / 0.10).^2);
            y = 2 * sin(t / 3) - cos(t / 4);
            folds = repmat((1:3).', 8, 1);
            kinds = ["snv","msc","emsc","snv","msc","emsc","snv","msc","asls","airpls","vsn","asls"];
            candidates = struct('Kind', num2cell(kinds));
            prefFactory = @(s) makeHeavyTailPrefix(s.Kind);
            pipeFactory = @(s) patworks.Pipeline({makeHeavyTailPrefix(s.Kind), ...
                patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=2)});

            serialGrid = patworks.modelSelection.gridSearch(pipeFactory, candidates, X, y, FoldIDs=folds, NJobs=1);
            parallelGrid = patworks.modelSelection.gridSearch(pipeFactory, candidates, X, y, FoldIDs=folds, NJobs=20);
            testCase.verifyEqual(parallelGrid.Execution.Concurrency, min(numel(candidates), pool.NumWorkers));
            testCase.verifyEqual(parallelGrid.Results.MeanScore, serialGrid.Results.MeanScore, AbsTol=1e-13);
            testCase.verifyEqual(parallelGrid.Results.Rank, serialGrid.Results.Rank);
            testCase.verifyEqual(parallelGrid.BestIndex, serialGrid.BestIndex);

            serialPath = patworks.modelSelection.plsPathSearch(prefFactory, candidates, [1 2], X, y, FoldIDs=folds, NJobs=1);
            parallelPath = patworks.modelSelection.plsPathSearch(prefFactory, candidates, [1 2], X, y, FoldIDs=folds, NJobs=20);
            testCase.verifyEqual(parallelPath.Execution.Concurrency, min(numel(candidates), pool.NumWorkers));
            testCase.verifyEqual(parallelPath.Results.MeanScore, serialPath.Results.MeanScore, AbsTol=1e-13);
            testCase.verifyEqual(parallelPath.Results.Rank, serialPath.Results.Rank);
            testCase.verifyEqual(parallelPath.BestIndex, serialPath.BestIndex);
        end

        function unseededAugmentationIsRejectedInParallel(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            factory = @(p) patworks.Pipeline({patworks.augmentation.AddNoise(), ...
                patworks.regression.PLS(NumComponents=p.Components)});

            testCase.verifyError(@() patworks.modelSelection.gridSearch(factory, ...
                struct('Components',{1,2}),X,y,FoldIDs=folds,NJobs=6,ErrorAction="error"), ...
                'patworks:modelSelection:UnseededParallelEstimator');
        end

        function weightedCustomScoringAndNoRefitMatchSerial(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            candidates = struct('Components',{1,2,3});
            weights = (1:size(X,1)).';
            scoring = @(truth,prediction,w) sum(w.*abs(truth-prediction))/sum(w);
            expected = patworks.modelSelection.gridSearch(@model,candidates,X,y, ...
                FoldIDs=folds,Scoring=scoring,Direction="minimize", ...
                SampleWeights=weights,Refit=false,NJobs=1);
            actual = patworks.modelSelection.gridSearch(@model,candidates,X,y, ...
                FoldIDs=folds,Scoring=scoring,Direction="minimize", ...
                SampleWeights=weights,Refit=false,NJobs=6);

            testCase.verifyEmpty(actual.BestEstimator);
            testCase.verifyEqual(actual.RefitSeconds,0);
            testCase.verifyEqual(actual.Results.MeanScore,expected.Results.MeanScore,AbsTol=0);
        end

        function nestedNativeParallelSchedulingIsRejected(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            factory = @(p) patworks.Pipeline({ ...
                patworks.preprocessing.MedianFilter(Window=3,NJobs=6), ...
                patworks.regression.PLS(NumComponents=p.Components)});

            testCase.verifyError(@() patworks.modelSelection.gridSearch(factory, ...
                struct('Components',{1,2}),X,y,FoldIDs=folds,NJobs=6,ErrorAction="error"), ...
                'patworks:modelSelection:NestedParallelSearch');
        end

        function allFailedParallelCandidatesRetainFirstFailure(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            testCase.verifyError(@() patworks.modelSelection.gridSearch(@model, ...
                struct('Components',{-1,-2}),X,y,FoldIDs=folds,NJobs=6), ...
                'patworks:modelSelection:NoSuccessfulCandidates');
        end

        function classificationScoresAndPredictionsMatchSerial(testCase)
            requirePool(testCase);
            [X,~,folds] = data();
            y = repmat(["a";"b";"c"],6,1);
            factory = @(p) patworks.classification.PLSDA(NumComponents=p.Components);
            candidates = struct('Components',{1,2,3});
            expected = patworks.modelSelection.gridSearch(factory,candidates,X,y, ...
                FoldIDs=folds,Scoring="balancedAccuracy",NJobs=1);
            actual = patworks.modelSelection.gridSearch(factory,candidates,X,y, ...
                FoldIDs=folds,Scoring="balancedAccuracy",NJobs=6);

            testCase.verifyEqual(actual.Results.MeanScore,expected.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(actual.BestCV.OutOfFoldPredictions,expected.BestCV.OutOfFoldPredictions);
            testCase.verifyEqual(actual.BestEstimator.predict(X),expected.BestEstimator.predict(X));
        end
    end
end

function pool = requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && ...
        license('test','Distrib_Computing_Toolbox'),'PCT is required for this test.');
    pool = gcp('nocreate');
    if isempty(pool)
        pool = parpool('Threads',patworks.internal.parallelWorkerLimit());
        testCase.addTeardown(@() delete(pool));
    end
end

function [X,y,folds] = data()
    t = (1:18).';
    X = [sin(t/3),cos(t/4),sin(t/5),cos(t/7)];
    y = 2*X(:,1)-X(:,2)+.1*X(:,3);
    folds = repmat((1:3).',6,1);
end

function result = model(settings)
    if settings.Components<0
        error('patworks:test:SearchFailure','Deliberate invalid candidate %d.',settings.Components);
    end
    result = patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
        patworks.regression.PLS(NumComponents=settings.Components)});
end

function result = noisyModel(settings)
    result = patworks.Pipeline({patworks.augmentation.AddNoise(Scale=.01,Seed=41), ...
        patworks.regression.PLS(NumComponents=settings.Components)});
end

function pref = makeHeavyTailPrefix(kind)
    switch string(kind)
        case "snv"
            pref = patworks.preprocessing.SNV();
        case "msc"
            pref = patworks.preprocessing.MSC();
        case "emsc"
            pref = patworks.preprocessing.EMSC(Order=1);
        case "asls"
            pref = patworks.preprocessing.AsLS(Lambda=1e3, MaxIterations=8, NJobs=1);
        case "airpls"
            pref = patworks.preprocessing.AirPLS(Lambda=1e3, MaxIterations=8, NJobs=1);
        case "vsn"
            pref = patworks.preprocessing.VSN(NumIterations=12, Seed=7, NJobs=1);
    end
end
