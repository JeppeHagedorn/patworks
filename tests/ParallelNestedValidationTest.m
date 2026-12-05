classdef ParallelNestedValidationTest < matlab.unittest.TestCase
    %ParallelNestedValidationTest - Verify independent outer-fold searches

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function serialEvidenceAndContextSeedsAreExplicit(testCase)
            [X,y,outer] = data();
            actual = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,y,OuterSplits=outer,NJobs=1,Seed=41);

            testCase.verifyEqual(actual.Execution.Method,"serial");
            testCase.verifyEqual(actual.Execution.Backend,"for");
            testCase.verifyEqual(actual.Execution.TaskCount,3);
            testCase.verifyEqual(actual.Execution.WorkEstimate,numel(X)*3*3);
            testCase.verifyEqual(cellfun(@(s)s.Context.FoldIndex,actual.Searches),(1:3).');
            testCase.verifyEqual(cellfun(@(s)s.Context.Seed,actual.Searches),(41:43).');
            testCase.verifyEqual(actual.Searches{2}.Context.TrainIndices,outer(2).TrainIndices);
        end

        function automaticNestedPredictionsMatchEmptySerialRequest(testCase)
            [X,y,outer] = data();
            automatic = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,y,OuterSplits=outer);
            disabled = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,y,OuterSplits=outer,NJobs=[]);

            testCase.verifyTrue(automatic.Execution.AvailabilityChecked);
            testCase.verifyEqual(automatic.Execution.NJobsRequested,"auto");
            testCase.verifyEqual(disabled.Execution.Method,"serial");
            testCase.verifyEqual(disabled.OutOfFoldPredictions,automatic.OutOfFoldPredictions,AbsTol=0);
        end

        function randomCallbackSeedsPreserveOriginalGlobalStream(testCase)
            [X,y,outer] = data();
            stream = RandStream.getGlobalStream;
            state = stream.State;
            search = @(a,b,c,d)support.parallelNestedSearch(a,b,c,d,UseRandom=true);
            actual = patworks.modelSelection.nestedValidate(search,X,y, ...
                OuterSplits=outer,NJobs=1,Seed=4294967295);

            testCase.verifyEqual(RandStream.getGlobalStream,stream);
            testCase.verifyEqual(stream.State,state);
            testCase.verifyEqual(cellfun(@(s)s.RandomDraw,actual.Searches), ...
                independentDraws(4294967295,3),AbsTol=0);
            testCase.verifyEqual(cellfun(@(s)s.Context.Seed,actual.Searches), ...
                [4294967295;0;1]);
        end

        function failingRandomCallbackRestoresOriginalStream(testCase)
            [X,y,outer] = data();
            stream = RandStream.getGlobalStream;
            state = stream.State;
            testCase.verifyError(@()patworks.modelSelection.nestedValidate( ...
                @failingSearch,X,y,OuterSplits=outer,NJobs=1), ...
                'support:RandomSearchFailure');
            testCase.verifyEqual(RandStream.getGlobalStream,stream);
            testCase.verifyEqual(stream.State,state);
        end

        function invalidJobsFailBeforeCallback(testCase)
            [X,y,outer] = data();
            testCase.verifyError(@()patworks.modelSelection.nestedValidate( ...
                @failingSearch,X,y,OuterSplits=outer,NJobs=0), ...
                'patworks:InvalidNJobs');
            testCase.verifyError(@()patworks.modelSelection.nestedValidate( ...
                @failingSearch,X,y,OuterSplits=outer,NJobs=1.5), ...
                'patworks:InvalidNJobs');
        end
    end

    methods (Test,TestTags={'Parallel','PCT'})
        function stochasticOuterSearchesMatchSerialWithoutNestedPools(testCase)
            pool = requirePool(testCase);
            [X,y,outer] = data();
            plain = @(a,b,c,d)support.parallelNestedSearch(a,b,c,d,UseRandom=true);
            probing = @(a,b,c,d)support.parallelNestedSearch(a,b,c,d, ...
                UseRandom=true,ProbeInner=true);
            before = rng;
            expected = patworks.modelSelection.nestedValidate(plain,X,y, ...
                OuterSplits=outer,NJobs=1,Seed=77);
            actual = patworks.modelSelection.nestedValidate(probing,X,y, ...
                OuterSplits=outer,NJobs=6,Seed=77);

            testCase.verifyEqual(actual.OutOfFoldPredictions,expected.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(actual.FoldScores,expected.FoldScores,AbsTol=0);
            testCase.verifyEqual(actual.InnerSplitsOriginal,expected.InnerSplitsOriginal);
            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyEqual(string(cellfun(@(s)s.Inner.Execution.Method, ...
                actual.Searches,UniformOutput=false)),repmat("serial",3,1));
            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(gcp('nocreate'),pool);
        end

        function groupsMetadataAndWeightsRemainTrainingOnly(testCase)
            requirePool(testCase);
            [X,y] = data();
            groups = repelem((1:8).',3);
            outer = patworks.modelSelection.makeSplits(24,NumFolds=3,Groups=groups,Seed=9);
            [metadata,samples] = metadataFor(X);
            weights = (1:24).';
            actual = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,y,OuterSplits=outer,NJobs=6, ...
                Groups=groups,Metadata=metadata,SampleMetadata=samples,SampleWeights=weights);
            train = outer(2).TrainIndices;

            testCase.verifyEqual(actual.Searches{2}.Context.SampleMetadata.IDs,samples.IDs(train));
            testCase.verifyEqual(actual.Searches{2}.Context.SampleMetadata.Tensor,samples.Tensor(train,:,:));
            testCase.verifyEqual(actual.Searches{2}.Context.SampleWeights,weights(train));
            testCase.verifyEqual(actual.Searches{2}.Context.Metadata.ReferenceRows,X);
            testCase.verifyEqual(actual.InnerSplitsOriginal{2}(1).TestIndices, ...
                train(actual.InnerSplitsLocal{2}(1).TestIndices));
            testCase.verifyTrue(allGroupsSeparated(actual,groups));
        end

        function partialRepeatedCoverageKeepsOriginalInputOrder(testCase)
            requirePool(testCase);
            [X,y] = data();
            outer = struct('TrainIndices',{(9:24).',(13:24).',[1;3;4;6;7;(9:24).']}, ...
                'TestIndices',{(1:8).',(5:12).',[2;5;8]});
            weights = (1:24).';
            expected = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,y,OuterSplits=outer,NJobs=1,SampleWeights=weights);
            actual = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,y,OuterSplits=outer,NJobs=6,SampleWeights=weights);

            testCase.verifyEqual(actual.PooledSampleIndices,[(1:8).';(5:12).';2;5;8]);
            testCase.verifyEqual(actual.PooledPredictions,expected.PooledPredictions,AbsTol=0);
            testCase.verifyEqual(actual.PooledTruth,expected.PooledTruth,AbsTol=0);
            testCase.verifyEqual(actual.PooledScore,expected.PooledScore,AbsTol=0);
            testCase.verifyEqual(actual.TestCounts,expected.TestCounts);
            testCase.verifyEmpty(actual.OutOfFoldPredictions);
            testCase.verifyFalse(actual.IsPartition);
        end

        function stringClassLabelsRemainStrings(testCase)
            requirePool(testCase);
            [X,~,outer] = data();
            labels = repmat(["a";"b"],12,1);
            expected = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,labels,OuterSplits=outer,NJobs=1,Scoring="accuracy");
            actual = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,labels,OuterSplits=outer,NJobs=6,Scoring="accuracy");

            testCase.verifyEqual(actual.OutOfFoldPredictions,expected.OutOfFoldPredictions);
            testCase.verifyClass(actual.PooledPredictions,'string');
            testCase.verifyEqual(actual.FoldScores,expected.FoldScores,AbsTol=0);
        end

        function errorsFollowOuterSplitOrder(testCase)
            requirePool(testCase);
            [X,y,outer] = data();
            search = @(a,b,c,d)support.parallelNestedSearch(a,b,c,d, ...
                FailByHeldOutRow=true);
            testCase.verifyError(@()patworks.modelSelection.nestedValidate( ...
                search,X,y,OuterSplits=outer,NJobs=6),'support:ParallelFirstFold');
        end

        function sufficientlyLargeAutomaticNestedWorkUsesParfor(testCase)
            requirePool(testCase);
            rows = (1:400).';
            X = repmat(rows,1,600);
            outer = patworks.modelSelection.makeSplits(400,NumFolds=3,Seed=4);
            actual = patworks.modelSelection.nestedValidate( ...
                @support.parallelNestedSearch,X,rows,OuterSplits=outer);

            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyGreaterThan(actual.Execution.WorkEstimate,2e6);
            testCase.verifyLessThanOrEqual(actual.Execution.Concurrency,6);
        end
    end
end

function [X,y,outer] = data()
    rows = (1:24).';
    X = [rows,sin(rows/3),cos(rows/4)];
    y = 2*X(:,2)-X(:,3);
    folds = repmat((1:3).',8,1);
    outer = struct('TrainIndices',{find(folds~=1),find(folds~=2),find(folds~=3)}, ...
        'TestIndices',{find(folds==1),find(folds==2),find(folds==3)});
end

function [metadata,samples] = metadataFor(X)
    metadata = struct('ReferenceRows',X,'OriginalCount',size(X,1));
    samples = struct('IDs',uint64(9007199254740992)+uint64(X(:,1)), ...
        'Tensor',repmat(X(:,1),1,2,2));
end

function values = independentDraws(seed,count)
    values = zeros(count,1);
    for index=1:count
        stream = RandStream('mt19937ar','Seed',mod(seed+index-1,4294967296));
        values(index) = rand(stream);
    end
end

function result = allGroupsSeparated(actual,groups)
    result = true;
    for fold=1:numel(actual.InnerSplitsOriginal)
        splits = actual.InnerSplitsOriginal{fold};
        for index=1:numel(splits)
            result = result && isempty(intersect( ...
                groups(splits(index).TrainIndices),groups(splits(index).TestIndices)));
        end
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

function result = failingSearch(~,~,~,~)
    rand();
    error('support:RandomSearchFailure','Deliberate random callback failure.');
    result = []; %#ok<UNRCH>
end
