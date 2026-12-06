classdef ParallelPathSearchTest < matlab.unittest.TestCase
    %ParallelPathSearchTest - Preserve fold-local component reuse under parfor
    properties (TestParameter)
        kind={"regression","classification"}
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            % These tests compare serial and parfor scheduling of the exact
            % per-fold fits; the batched PLS1 engine (always serial) is
            % compared with the exact path in FastPLS1IntegrationTest.
            scope = patworks.internal.fastPLS1("off");
            testCase.addTeardown(@() delete(scope));
        end
    end
    methods (Test)
        function automaticSmallPathChecksForParallelResources(testCase)
            [X,y,splits]=data("regression");
            result=runPath("regression",@prefix,struct('Autoscale',false), ...
                [1 2],X,y,Splits=splits);
            testCase.verifyTrue(result.Execution.AvailabilityChecked);
            testCase.verifyEqual(result.Work.PLSFitCalls,4);
        end
        function explicitSerialAndEmptyJobsKeepStableResults(testCase,kind)
            [X,y,splits]=data(kind);
            settings=struct('Autoscale',{false,true});
            first=runPath(kind,@prefix,settings,[1 2 3],X,y,Splits=splits,NJobs=1);
            second=runPath(kind,@prefix,settings,[1 2 3],X,y,Splits=splits,NJobs=[]);
            testCase.verifyEqual(first.Results.MeanScore,second.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(first.BestCV.OutOfFoldPredictions,second.BestCV.OutOfFoldPredictions);
            testCase.verifyEqual(first.Execution.Backend,"for");
            testCase.verifyEqual(second.Execution.Method,"serial");
        end
        function infeasibleHugeComponentDoesNotInvalidateWorkEstimate(testCase,kind)
            [X,y,splits]=data(kind);
            result=runPath(kind,@prefix,struct('Autoscale',false),[1 realmax 2], ...
                X,y,Splits=splits,NJobs=1);
            testCase.verifyEqual(result.Results.Status,["passed";"failed";"passed"]);
            testCase.verifyEqual(result.Results.ErrorIdentifier(2), ...
                "patworks:regression:TooManyComponents");
            testCase.verifyTrue(isfinite(result.Execution.WorkEstimate));
            testCase.verifyEqual(result.Work.PLSFitCalls,4);
        end
        function completePathRestoresCallerStreamAfterFactoryAndRefit(testCase,kind)
            original=RandStream.getGlobalStream(); originalState=original.State;
            cleanup=onCleanup(@() restoreStream(original,originalState)); %#ok<NASGU>
            caller=RandStream('mt19937ar','Seed',7130);
            RandStream.setGlobalStream(caller); state=caller.State;
            [X,y,splits]=data(kind);
            result=runPath(kind,@rngTouchingPrefix,struct(),[1 2], ...
                X,y,Splits=splits,NJobs=1);
            testCase.verifyTrue(result.BestEstimator.IsFitted);
            testCase.verifySameHandle(RandStream.getGlobalStream(),caller);
            testCase.verifyEqual(caller.State,state);
        end
    end
    methods (Test,TestTags={'Parallel','PCT'})
        function defaultAutoSchedulesQualifyingIntervalsOnWarmPool(testCase)
            requirePool(testCase);
            stream=RandStream('mt19937ar','Seed',6065);
            X=randn(stream,180,500); y=2*X(:,12)-X(:,430);
            splits=patworks.modelSelection.makeSplits(180,NumFolds=3,Seed=6066);
            result=patworks.modelSelection.intervalPLSSearch(X,y, ...
                Width=50,Components=1:3,Splits=splits);
            testCase.verifyEqual(result.Execution.NJobsRequested,"auto");
            testCase.verifyEqual(result.Execution.Method,"parallel");
            testCase.verifyEqual(result.Execution.Backend,"parfor");
            testCase.verifyEqual(result.Execution.Reason,"automatic-parallel");
            testCase.verifyEqual(result.Work.PLSFitCalls,31);
        end
        function parallelSettingsPreserveScoresRanksFitCountsAndRefit(testCase,kind)
            pool=requirePool(testCase);
            [X,y,splits]=data(kind); settings=struct('Autoscale',{false,true});
            serial=runPath(kind,@prefix,settings,[1 2 3],X,y,Splits=splits,NJobs=1);
            actual=runPath(kind,@prefix,settings,[1 2 3],X,y,Splits=splits,NJobs=6);
            testCase.verifyEqual(actual.Results.MeanScore,serial.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(actual.Results.Rank,serial.Results.Rank);
            testCase.verifyEqual(actual.BestIndex,serial.BestIndex);
            testCase.verifyEqual(actual.BestCV.OutOfFoldPredictions,serial.BestCV.OutOfFoldPredictions);
            testCase.verifyEqual(actual.BestEstimator.predict(X),serial.BestEstimator.predict(X));
            testCase.verifyEqual(actual.Work,serial.Work);
            testCase.verifyEqual(actual.Work.PLSFitCalls,7);
            testCase.verifyEqual(actual.Work.PreprocessingFitCalls,7);
            testCase.verifyEqual(actual.Execution.Method,"parallel");
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyEqual(gcp('nocreate'),pool);
        end
        function onePrefixExposesIndependentFoldTasks(testCase,kind)
            requirePool(testCase);
            [X,y,splits]=data(kind);
            actual=runPath(kind,@prefix,struct('Autoscale',false),[1 2 3],X,y,Splits=splits,NJobs=6);
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyEqual(actual.Execution.TaskCount,numel(splits));
            testCase.verifyEqual(actual.Work.PLSFitCalls,4);
            testCase.verifyEqual(actual.Work.PreprocessingFitCalls,4);
        end
        function weightedMetadataAndTensorRowsRemainLocalToEveryFold(testCase)
            requirePool(testCase);
            [X,y,splits,metadata,sample]=data("regression");
            weights=(1:size(X,1)).'; scoring=@(truth,prediction,w) sum(w.*abs(truth-prediction))/sum(w);
            serial=runPath("regression",@(~) parallelpath.MetadataProbe(),struct(),[1 2],X,y, ...
                Splits=splits,Metadata=metadata,SampleMetadata=sample,SampleWeights=weights, ...
                Scoring=scoring,Direction="minimize",NJobs=1);
            actual=runPath("regression",@(~) parallelpath.MetadataProbe(),struct(),[1 2],X,y, ...
                Splits=splits,Metadata=metadata,SampleMetadata=sample,SampleWeights=weights, ...
                Scoring=scoring,Direction="minimize",NJobs=6);
            testCase.verifyEqual(actual.Results.MeanScore,serial.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(actual.BestCV.OutOfFoldPredictions,serial.BestCV.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(actual.BestEstimator.Steps{1}.FitMetadata.SampleIDs,sample.SampleIDs);
            testCase.verifySize(actual.BestEstimator.Steps{1}.FitMetadata.Tensor,[42 2 2]);
            testCase.verifyFalse(actual.BestEstimator.Steps{1}.FitOnWorker);
        end
        function infeasibleComponentsKeepLowerPathsAndErrorIds(testCase,kind)
            requirePool(testCase);
            [X,y,splits]=data(kind);
            serial=runPath(kind,@prefix,struct('Autoscale',false),[1 99 2],X,y,Splits=splits,NJobs=1);
            actual=runPath(kind,@prefix,struct('Autoscale',false),[1 99 2],X,y,Splits=splits,NJobs=6);
            testCase.verifyEqual(actual.Results.Status,["passed";"failed";"passed"]);
            testCase.verifyEqual(actual.Results.ErrorIdentifier,serial.Results.ErrorIdentifier);
            testCase.verifyEqual(actual.Results.MeanScore([1 3]),serial.Results.MeanScore([1 3]),AbsTol=0);
            testCase.verifyEqual(actual.Work.PLSFitCalls,4);
            testCase.verifyError(@() runPath(kind,@prefix,struct('Autoscale',false),[1 99 2], ...
                X,y,Splits=splits,NJobs=6,ErrorAction="error"), ...
                'patworks:regression:TooManyComponents');
        end
        function failingSettingsRetainInputErrorOrderAndStableSurvivors(testCase)
            requirePool(testCase);
            [X,y,splits]=data("regression"); settings=struct('Failure',{1,0,2});
            actual=runPath("regression",@failingPrefix,settings,[1 2],X,y,Splits=splits,NJobs=6);
            testCase.verifyEqual(actual.Results.Status,["failed";"failed";"passed";"passed";"failed";"failed"]);
            testCase.verifyEqual(actual.Results.ErrorIdentifier([1 2]),repmat("parallelpath:First",2,1));
            testCase.verifyEqual(actual.Results.ErrorIdentifier([5 6]),repmat("parallelpath:Last",2,1));
            testCase.verifyError(@() runPath("regression",@failingPrefix,settings,[1 2], ...
                X,y,Splits=splits,NJobs=6,ErrorAction="error"),'parallelpath:First');
        end
        function seededAugmentationPreservesParityAndCallerRandomness(testCase,kind)
            requirePool(testCase);
            [X,y,splits]=data(kind); stream=RandStream.getGlobalStream(); state=stream.State;
            factory=@(~) patworks.augmentation.AddNoise(Scale=.001,Seed=41);
            serial=runPath(kind,factory,struct(),[1 2],X,y,Splits=splits,NJobs=1);
            actual=runPath(kind,factory,struct(),[1 2],X,y,Splits=splits,NJobs=6);
            testCase.verifyEqual(actual.Results.MeanScore,serial.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(actual.BestCV.OutOfFoldPredictions,serial.BestCV.OutOfFoldPredictions);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function intervalSelectionRetainsOriginalAxisAndSharedWork(testCase)
            requirePool(testCase);
            [X,y,splits,metadata]=data("regression");
            serial=patworks.modelSelection.intervalPLSSearch(X,y,Width=4,Components=1:3, ...
                Splits=splits,Metadata=metadata,NJobs=1);
            actual=patworks.modelSelection.intervalPLSSearch(X,y,Width=4,Components=1:3, ...
                Splits=splits,Metadata=metadata,NJobs=6);
            testCase.verifyEqual(actual.SelectedIndices,serial.SelectedIndices);
            testCase.verifyEqual(actual.BestCV.OutOfFoldPredictions,serial.BestCV.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(actual.Work,serial.Work);
            transformed=actual.BestEstimator.Steps{1}.transformMetadata(metadata);
            testCase.verifyEqual(transformed.XAxis,metadata.XAxis(actual.SelectedIndices));
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
        end
        function multiIntervalBatchesPreserveSelectionAndExposeExecution(testCase)
            requirePool(testCase);
            [X,y,splits]=data("regression");
            serial=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=4,Components=1:2, ...
                Splits=splits,Strategy="exhaustive",MaxIntervals=2,NJobs=1);
            actual=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=4,Components=1:2, ...
                Splits=splits,Strategy="exhaustive",MaxIntervals=2,NJobs=6);
            testCase.verifyEqual(actual.SelectedIndices,serial.SelectedIndices);
            testCase.verifyEqual(actual.Results.MeanScore,serial.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(actual.Work,serial.Work);
            testCase.verifyEqual(actual.Execution.Backend,"parfor");
            testCase.verifyNotEmpty(actual.PathExecutions);
        end
        function repeatedPartialFoldsKeepPredictionCoverage(testCase)
            requirePool(testCase);
            [X,y]=data("regression");
            splits=struct('TrainIndices',{(1:24).',(1:30).'},'TestIndices',{(25:36).',(31:42).'});
            serial=runPath("regression",@prefix,struct('Autoscale',false),[1 2],X,y, ...
                Splits=splits,NJobs=1,Refit=false);
            actual=runPath("regression",@prefix,struct('Autoscale',false),[1 2],X,y, ...
                Splits=splits,NJobs=6,Refit=false);
            testCase.verifyEmpty(actual.BestEstimator);
            testCase.verifyEmpty(actual.BestCV.OutOfFoldPredictions);
            testCase.verifyEqual(actual.BestCV.TestCounts,serial.BestCV.TestCounts);
            testCase.verifyEqual(actual.BestCV.SplitPredictions,serial.BestCV.SplitPredictions);
        end
    end
end
function result=runPath(kind,varargin)
    if kind=="classification"
        result=patworks.modelSelection.plsdaPathSearch(varargin{:});
    else
        result=patworks.modelSelection.plsPathSearch(varargin{:});
    end
end
function result=prefix(settings)
    result=patworks.preprocessing.StandardScaler(WithStd=settings.Autoscale);
end
function result=failingPrefix(settings)
    if settings.Failure==1, error('parallelpath:First','First settings failed.'); end
    if settings.Failure==2, error('parallelpath:Last','Last settings failed.'); end
    result=[];
end
function result=rngTouchingPrefix(~)
    rand();
    RandStream.setGlobalStream(RandStream('mt19937ar','Seed',7131));
    result=patworks.preprocessing.StandardScaler(WithStd=false);
end
function restoreStream(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end
function pool=requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'), ...
        'Parallel path execution requires Parallel Computing Toolbox.');
    pool=gcp('nocreate');
    if isempty(pool), pool=parpool('Threads',patworks.internal.parallelWorkerLimit()); testCase.addTeardown(@() delete(pool)); end
end
function [X,y,splits,metadata,sample]=data(kind)
    t=(1:42).'; X=cos(pi*(t-.5)*(1:12)/42); X(:,1)=t;
    y=2*X(:,3)-X(:,10)+.01*sin(t);
    if kind=="classification", y="region"+string(mod(t-1,3)+1); end
    if kind=="classification"
        splits=patworks.modelSelection.makeSplits(42,Method="stratified",Labels=y,NumFolds=3,Seed=91);
    else
        splits=patworks.modelSelection.makeSplits(42,NumFolds=3,Seed=91);
    end
    metadata=struct('XAxis',linspace(2300,1100,12),'XExternal',reshape(1:132,11,12));
    tensor=zeros(42,2,2); tensor(:,1,1)=t;
    sample=struct('SampleIDs',t,'Offsets',t/1000,'Tensor',tensor);
end
