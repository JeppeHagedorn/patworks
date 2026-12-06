classdef ParallelImputedCrossValidationTest < matlab.unittest.TestCase
    %ParallelImputedCrossValidationTest - Keep imputation inside fold tasks

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function serialJobsRetainTrainingOnlyImputers(testCase)
            [X,y,folds] = data();
            actual = patworks.modelSelection.imputedCrossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds, ...
                NJobs=1,ReturnModels=true);
            train = find(folds~=1);

            testCase.verifyEqual(actual.Execution.Method,"serial");
            testCase.verifyEqual(actual.Execution.Backend,"for");
            testCase.verifyEqual(actual.Execution.TaskCount,3);
            testCase.verifyEqual(actual.Execution.WorkEstimate,numel(X)*3);
            testCase.verifyEqual(actual.FittedImputers{1}.Statistics, ...
                mean(X(train,:),1,'omitnan'),AbsTol=0);
            testCase.verifyLessThan(actual.FittedImputers{1}.Statistics(2),1);
            testCase.verifyEqual(actual.FittedModels{1}.TrainingRows,train);
            testCase.verifyTrue(all(isfinite(actual.OutOfFoldPredictions),'all'));
        end

        function automaticPredictionsMatchEmptySerialRequest(testCase)
            [X,y,folds] = data();
            a = patworks.modelSelection.imputedCrossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds);
            b = patworks.modelSelection.imputedCrossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds,NJobs=[]);

            testCase.verifyTrue(a.Execution.AvailabilityChecked);
            testCase.verifyEqual(a.Execution.NJobsRequested,"auto");
            testCase.verifyEqual(b.Execution.Method,"serial");
            testCase.verifyEqual(a.OutOfFoldPredictions,b.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEmpty(a.FittedModels);
            testCase.verifyEmpty(a.FittedImputers);
        end

        function invalidJobsAreRejected(testCase)
            [X,y,folds] = data();
            testCase.verifyError(@()patworks.modelSelection.imputedCrossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds,NJobs=0), ...
                'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@()patworks.modelSelection.imputedCrossValidate( ...
                support.ParallelFoldEstimator(),X,y,FoldIDs=folds,NJobs="processes"), ...
                'patworks:parallel:InvalidNJobs');
        end
    end

    methods (Test,TestTags={'Parallel','PCT'})
        function actualParallelFoldTasksMatchIndependentSerialFits(testCase)
            pool = requirePool(testCase);
            [X,y,folds] = data();
            factory = @()patworks.regression.PLS(NumComponents=2);
            expected = patworks.modelSelection.imputedCrossValidate(factory,X,y, ...
                FoldIDs=folds,NJobs=1,ReturnModels=true);
            actual = patworks.modelSelection.imputedCrossValidate(factory,X,y, ...
                FoldIDs=folds,NJobs=6,ReturnModels=true);

            testCase.verifyEqual(actual.OutOfFoldPredictions,expected.OutOfFoldPredictions,AbsTol=1e-12);
            testCase.verifyEqual(actual.FoldScores,expected.FoldScores,AbsTol=1e-12);
            testCase.verifyEqual(actual.FittedImputers{2}.Statistics, ...
                expected.FittedImputers{2}.Statistics,AbsTol=0);
            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyEqual(gcp('nocreate'),pool);
        end

        function metadataWeightsAndRepeatedCoverageRemainAligned(testCase)
            requirePool(testCase);
            [X,y] = data();
            splits = struct('TrainIndices',{(9:24).',(13:24).'}, ...
                'TestIndices',{(1:8).',(5:12).'});
            metadata = struct('ReferenceRows',X,'OriginalCount',24);
            samples = struct('IDs',uint64(9007199254740992)+uint64(X(:,1)), ...
                'Tensor',repmat(X(:,1),1,2,2));
            weights = (1:24).';
            factory = @()support.ParallelFoldEstimator(ProbeNested=true);
            actual = patworks.modelSelection.imputedCrossValidate(factory,X,y, ...
                Splits=splits,NJobs=6,ReturnModels=true,ReturnIndices=false, ...
                Metadata=metadata,SampleMetadata=samples,SampleWeights=weights);
            expected = patworks.modelSelection.imputedCrossValidate( ...
                support.ParallelFoldEstimator(),X,y,Splits=splits,NJobs=1, ...
                Metadata=metadata,SampleMetadata=samples,SampleWeights=weights);

            testCase.verifyEqual(actual.FoldScores,expected.FoldScores,AbsTol=0);
            testCase.verifyEqual(actual.SplitPredictions,expected.SplitPredictions);
            testCase.verifyEqual(actual.TestIndices{2},(5:12).');
            testCase.verifyEmpty(actual.TrainIndices);
            testCase.verifyEmpty(actual.OutOfFoldPredictions);
            testCase.verifyFalse(actual.IsPartition);
            testCase.verifyEqual(actual.FittedModels{1}.InnerExecution.Method,"serial");
            testCase.verifyEqual(actual.FittedModels{2}.FitMetadata.Tensor,samples.Tensor(13:24,:,:));
        end

        function randomFactoriesUseDistinctStableOuterFoldSeeds(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            factory = @()support.ParallelFoldEstimator(Randomize=true);
            stream = RandStream.getGlobalStream;
            state = stream.State;
            a = patworks.modelSelection.imputedCrossValidate(factory,X,y, ...
                FoldIDs=folds,NJobs=1,Seed=63,ReturnModels=true);
            b = patworks.modelSelection.imputedCrossValidate(factory,X,y, ...
                FoldIDs=folds,NJobs=6,Seed=63,ReturnModels=true);

            testCase.verifyEqual(a.OutOfFoldPredictions,b.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(cellfun(@(m)m.RandomDraw,b.FittedModels), ...
                independentDraws(63,3),AbsTol=0);
            testCase.verifyEqual(RandStream.getGlobalStream,stream);
            testCase.verifyEqual(stream.State,state);
        end

        function automaticLargeMissingInputUsesParfor(testCase)
            requirePool(testCase);
            rows = (1:400).';
            X = repmat(rows,1,1700);
            X(2,2) = NaN;
            folds = repmat((1:4).',100,1);
            actual = patworks.modelSelection.imputedCrossValidate( ...
                support.ParallelFoldEstimator(),X,rows,FoldIDs=folds);

            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyGreaterThan(actual.Execution.WorkEstimate,2e6);
            testCase.verifyTrue(all(isfinite(actual.OutOfFoldPredictions),'all'));
        end
    end
end

function [X,y,folds] = data()
    rows = (1:24).';
    X = [rows,sin(rows/3),cos(rows/4)];
    y = 2*X(:,2)-X(:,3);
    X(1,2) = 1e6;
    X([2,5,11],2) = NaN;
    folds = repmat((1:3).',8,1);
end

function values = independentDraws(seed,count)
    values = zeros(count,1);
    for index=1:count
        stream = RandStream('mt19937ar','Seed',mod(seed+index-1,4294967296));
        values(index) = rand(stream);
    end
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
