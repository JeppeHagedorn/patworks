classdef ParallelCrossValidationTest < matlab.unittest.TestCase
    %ParallelCrossValidationTest - Verify deterministic fold scheduling

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function serialAndEmptyJobsRetainExecutionEvidence(testCase)
            [X,y,folds] = data();
            a = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds,NJobs=1);
            b = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds,NJobs=[]);

            testCase.verifyEqual(a.OutOfFoldPredictions,b.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(a.Execution.Method,"serial");
            testCase.verifyEqual(a.Execution.Backend,"for");
            testCase.verifyEqual(a.Execution.TaskCount,3);
            testCase.verifyEqual(a.Execution.WorkEstimate,3*numel(X));
            testCase.verifyEqual(a.Execution.Concurrency,1);
            testCase.verifyEqual(b.Execution.Method,"serial");
        end

        function automaticSmallWorkChecksForParallelResources(testCase)
            [X,y,folds] = data();
            actual = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds);

            testCase.verifyEqual(actual.Execution.NJobsRequested,"auto");
            testCase.verifyTrue(actual.Execution.AvailabilityChecked);
        end

        function invalidJobsAreRejected(testCase)
            [X,y,folds] = data();
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds,NJobs=0), ...
                'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds,NJobs="threads"), ...
                'patworks:parallel:InvalidNJobs');
        end

        function foldSeedsPreserveExactGlobalStream(testCase)
            [X,y,folds] = data();
            stream = RandStream.getGlobalStream;
            state = stream.State;
            actual = patworks.modelSelection.crossValidate( ...
                @() support.ParallelFoldEstimator(Randomize=true),X,y, ...
                FoldIDs=folds,NJobs=1,Seed=71,ReturnModels=true);

            testCase.verifyEqual(RandStream.getGlobalStream,stream);
            testCase.verifyEqual(stream.State,state);
            testCase.verifyEqual(cellfun(@(m)m.RandomDraw,actual.FittedModels), ...
                independentDraws(71,3),AbsTol=0);
        end

        function failingFoldRestoresGlobalStream(testCase)
            [X,y,folds] = data();
            stream = RandStream.getGlobalStream;
            state = stream.State;
            factory = @() failingFactory();
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                factory,X,y,FoldIDs=folds,NJobs=1,Seed=12), ...
                'support:RandomFactoryFailure');
            testCase.verifyEqual(RandStream.getGlobalStream,stream);
            testCase.verifyEqual(stream.State,state);
        end
    end

    methods (Test,TestTags={'Parallel','PCT'})
        function parallelFoldsAreIndependentAndRetainPool(testCase)
            pool = requirePool(testCase);
            [X,y,folds] = data();
            expected = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds,NJobs=1);
            actual = patworks.modelSelection.crossValidate( ...
                @() support.ParallelFoldEstimator(ProbeNested=true),X,y, ...
                FoldIDs=folds,NJobs=6,ReturnModels=true,ReturnIndices=true);

            testCase.verifyEqual(actual.OutOfFoldPredictions,expected.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(actual.FoldScores,expected.FoldScores,AbsTol=0);
            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyEqual(actual.Execution.Concurrency,min([6,pool.NumWorkers,actual.Execution.TaskCount]));
            testCase.verifyEqual(cellfun(@(m)m.FitCount,actual.FittedModels),ones(3,1));
            testCase.verifyEqual(string(cellfun(@(m)m.InnerExecution.Method, ...
                actual.FittedModels,UniformOutput=false)),repmat("serial",3,1));
            testCase.verifyEqual(actual.FittedModels{2}.TrainingRows,find(folds~=2));
            testCase.verifyEqual(actual.TrainIndices{3},find(folds~=3));
            testCase.verifyEqual(gcp('nocreate'),pool);
        end

        function metadataAndWeightedRepeatedCoverageStayAligned(testCase)
            requirePool(testCase);
            [X,y] = data();
            [metadata,samples] = metadataFor(X);
            splits = repeatedSplits();
            weights = (1:size(X,1)).';
            scorer = @(truth,pred,w)sum(w.*abs(truth-pred),'all')/sum(w);
            expected = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,y,Splits=splits,NJobs=1, ...
                Metadata=metadata,SampleMetadata=samples,SampleWeights=weights, ...
                Scoring=scorer,ReturnModels=true);
            actual = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,y,Splits=splits,NJobs=6, ...
                Metadata=metadata,SampleMetadata=samples,SampleWeights=weights, ...
                Scoring=scorer,ReturnModels=true);

            testCase.verifyEqual(actual.SplitPredictions,expected.SplitPredictions);
            testCase.verifyEqual(actual.FoldScores,expected.FoldScores,AbsTol=0);
            testCase.verifyEqual(actual.TestCounts,expected.TestCounts);
            testCase.verifyFalse(actual.IsPartition);
            testCase.verifyEmpty(actual.OutOfFoldPredictions);
            testCase.verifyEqual(actual.TestIndices{3},[2;5;8]);
            testCase.verifyEqual(actual.FittedModels{2}.FitMetadata.Tensor, ...
                samples.Tensor(splits(2).TrainIndices,:,:));
            testCase.verifyEqual(actual.FittedModels{2}.FitMetadata.ReferenceRows,X);
        end

        function categoricalLabelsRetainOriginalOrderAndType(testCase)
            requirePool(testCase);
            [X,~,folds] = data();
            labels = categorical(repmat(["cat";"dog"],12,1));
            expected = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,labels,FoldIDs=folds, ...
                Scoring="accuracy",NJobs=1);
            actual = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,labels,FoldIDs=folds, ...
                Scoring="accuracy",NJobs=6);

            testCase.verifyEqual(actual.OutOfFoldPredictions,expected.OutOfFoldPredictions);
            testCase.verifyClass(actual.OutOfFoldPredictions,'categorical');
            testCase.verifyEqual(actual.FoldScores,expected.FoldScores,AbsTol=0);
        end

        function randomFactoriesMatchSerialSeeds(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            factory = @() support.ParallelFoldEstimator(Offset=rand(),Randomize=true);
            before = rng;
            expected = patworks.modelSelection.crossValidate(factory,X,y, ...
                FoldIDs=folds,NJobs=1,Seed=89);
            actual = patworks.modelSelection.crossValidate(factory,X,y, ...
                FoldIDs=folds,NJobs=-2,Seed=89);

            testCase.verifyEqual(actual.OutOfFoldPredictions,expected.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(actual.FoldScores,expected.FoldScores,AbsTol=0);
            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(rng,before);
        end

        function errorsFollowSplitOrderInsteadOfCompletionOrder(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(FailByHeldOutRow=true),X,y, ...
                FoldIDs=folds,NJobs=6),'support:ParallelFirstFold');
        end

        function sufficientlyLargeAutomaticWorkUsesParfor(testCase)
            requirePool(testCase);
            rows = (1:400).';
            X = repmat(rows,1,1700);
            folds = repmat((1:4).',100,1);
            actual = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(),X,rows,FoldIDs=folds);

            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyGreaterThan(actual.Execution.WorkEstimate,2e6);
            testCase.verifyLessThanOrEqual(actual.Execution.Concurrency,6);
        end
    end
end

function [X,y,folds] = data()
    rows = (1:24).';
    X = [rows,sin(rows/3),cos(rows/4)];
    y = 2*X(:,2)-X(:,3);
    folds = repmat((1:3).',8,1);
end

function [metadata,samples] = metadataFor(X)
    metadata = struct('ReferenceRows',X,'OriginalCount',size(X,1));
    tensor = repmat(X(:,1),1,2,2);
    samples = struct('IDs',uint64(9007199254740992)+uint64(X(:,1)), ...
        'Tensor',tensor);
end

function splits = repeatedSplits()
    splits = struct('TrainIndices',{(9:24).',(13:24).',[1;3;4;6;7;(9:24).']}, ...
        'TestIndices',{(1:8).',(5:12).',[2;5;8]});
end

function pool = requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && ...
        license('test','Distrib_Computing_Toolbox'),'PCT is required.');
    pool = gcp('nocreate');
    if isempty(pool)
        pool = parpool('Threads',patworks.internal.parallelWorkerLimit());
        testCase.addTeardown(@()delete(pool));
    end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2, ...
        'This test reuses existing pools and requires two workers.');
end

function values = independentDraws(seed,count)
    values = zeros(count,1);
    for index=1:count
        stream = RandStream('mt19937ar','Seed',mod(seed+index-1,4294967296));
        values(index) = rand(stream);
    end
end

function estimator = failingFactory()
    rand();
    error('support:RandomFactoryFailure','Deliberate random factory failure.');
    estimator = []; %#ok<UNRCH>
end
