classdef ParallelResamplingTest < matlab.unittest.TestCase
    methods (Test)
        function explicitSerialSelectionReportsItsPlan(testCase)
            result=patworks.modelSelection.selectionStability(@choose, ...
                ones(8,4),(1:8).',NumResamples=3,NJobs=1);
            testCase.verifyEqual(result.Execution.Backend,"for");
        end
        function explicitSerialPermutationReportsItsPlan(testCase)
            result=patworks.modelSelection.permutationTest(@statistic, ...
                (1:6).',(1:6).',NumPermutations=3,NJobs=[],Direction="maximize");
            testCase.verifyEqual(result.Execution.Backend,"for");
        end
    end
    methods (Test,TestTags={'PCT','Parallel'})
        function seededStabilityPreservesWholeGroupsAndRng(testCase)
            pool=requirePool(testCase);
            stream=RandStream.getGlobalStream(); state=stream.State;
            X=reshape(sin(1:96),24,4); y=(1:24).'; groups=repelem((1:8).',3);
            metadata=struct('ID',uint64(2)^53+uint64((1:24).'), ...
                'Tensor',reshape(1:144,24,2,3));
            a=patworks.modelSelection.selectionStability(@choose,X,y, ...
                NumResamples=7,Groups=groups,SampleMetadata=metadata,Seed=42,NJobs=1);
            b=patworks.modelSelection.selectionStability(@choose,X,y, ...
                NumResamples=7,Groups=groups,SampleMetadata=metadata,Seed=42,NJobs=6);
            testCase.verifyEqual(b.Supports,a.Supports);
            testCase.verifyEqual(b.TrainIndices,a.TrainIndices);
            testCase.verifyEqual(b.PairwiseJaccard,a.PairwiseJaccard);
            testCase.verifyEqual(b.Execution.Backend,"parfor");
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
            testCase.verifyEqual(gcp('nocreate'),pool);
        end
        function recordedFailuresDoNotCountAsMissingSelections(testCase)
            requirePool(testCase);
            args={'Resamples',{[1 2],[3 4],[5 6]},'ErrorAction','record'};
            a=patworks.modelSelection.selectionStability(@sometimesFails, ...
                ones(6,3),ones(6,1),args{:},NJobs=1);
            b=patworks.modelSelection.selectionStability(@sometimesFails, ...
                ones(6,3),ones(6,1),args{:},NJobs=6);
            testCase.verifyEqual(b.Supports,a.Supports);
            testCase.verifyEqual(b.ValidResamples,[true;false;true]);
            testCase.verifyEqual(b.SelectionFrequency,a.SelectionFrequency);
            testCase.verifyEqual(b.Failures,a.Failures);
        end
        function groupedPermutationSequenceAndStatisticsMatchSerial(testCase)
            requirePool(testCase);
            stream=RandStream.getGlobalStream(); state=stream.State;
            X=(1:12).'; y=[X 2*X];
            args={'Groups',repelem((1:6).',2),'ExchangeabilityBlocks', ...
                repelem((1:2).',6),'NumPermutations',9,'Seed',53,'ReturnPermutations',true, ...
                'Direction',"maximize"};
            a=patworks.modelSelection.permutationTest(@statistic,X,y,args{:},NJobs=1);
            b=patworks.modelSelection.permutationTest(@statistic,X,y,args{:},NJobs=6);
            testCase.verifyEqual(b.NullStatistics,a.NullStatistics);
            testCase.verifyEqual(b.ObservedStatistic,a.ObservedStatistic);
            testCase.verifyEqual(b.PValue,a.PValue);
            testCase.verifyEqual(b.Permutations,a.Permutations);
            testCase.verifyEqual(b.NumEvaluations,10);
            testCase.verifyEqual(b.Execution.Backend,"parfor");
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function suppliedPermutationsKeepDirectionAndFiniteSamplePValue(testCase)
            requirePool(testCase);
            X=(1:4).'; permutations=[4 2 1;3 1 2;2 4 3;1 3 4];
            a=patworks.modelSelection.permutationTest(@statistic,X,X, ...
                Permutations=permutations,Direction="minimize",NJobs=1);
            b=patworks.modelSelection.permutationTest(@statistic,X,X, ...
                Permutations=permutations,Direction="minimize",NJobs=6);
            testCase.verifyEqual(b.NullStatistics,a.NullStatistics);
            testCase.verifyEqual(b.PValue,(1+b.ExtremeCount)/4);
            testCase.verifyEmpty(b.Permutations);
        end
        function strictFailureRetainsInputOrderAndCallerStream(testCase)
            requirePool(testCase);
            stream=RandStream.getGlobalStream(); state=stream.State;
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @failsInOrder,ones(6,3),ones(6,1),NumResamples=3,NJobs=6), ...
                'patworks:test:FirstResample');
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
    end
end
function selected=choose(~,~,context)
    if isfield(context.SampleMetadata,'ID')
        assert(isa(context.SampleMetadata.ID,'uint64'));
        assert(isequal(context.SampleMetadata.ID, ...
            uint64(2)^53+uint64(context.TrainIndices)));
        assert(isequal(size(context.SampleMetadata.Tensor),[numel(context.TrainIndices),2,3]));
    end
    selected=randperm(4,2);
end
function selected=sometimesFails(~,~,context)
    if context.ResampleIndex==2
        error('patworks:test:ResampleRejected','Rejected test resample.');
    end
    selected=1;
end
function value=statistic(X,y)
    value=X(:,1).'*y(:,1)+.001*rand();
end
function selected=failsInOrder(~,~,context) %#ok<STOUT>
    rand();
    if context.ResampleIndex==1
        pause(.05); error('patworks:test:FirstResample','First.');
    end
    error('patworks:test:LaterResample','Later.');
end
function pool=requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && ...
        license('test','Distrib_Computing_Toolbox'),'Requires PCT.');
    pool=gcp('nocreate');
    if isempty(pool)
        pool=parpool('Threads',patworks.internal.parallelWorkerLimit()); testCase.addTeardown(@() delete(pool));
    end
end
