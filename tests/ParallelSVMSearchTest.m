classdef ParallelSVMSearchTest < matlab.unittest.TestCase
    %ParallelSVMSearchTest - Compare real MATLAB SVM candidate parfor to for
    methods (TestClassSetup)
        function rootOnPath(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Parallel','PCT','Statistics','Integration'})
        function regressionCandidatesKeepScoresAndRefittedPredictions(testCase)
            pool=requireProducts(testCase); [X,y,~,splits]=data();
            candidates=struct('Scale',{.6,1.2,2.4},'Box',{.5,3,15});
            factory=@(p) svm(p,"regression");
            serial=patworks.modelSelection.gridSearch(factory,candidates,X,y, ...
                Splits=splits,Scoring="rmse",NJobs=1);
            parallel=patworks.modelSelection.gridSearch(factory,candidates,X,y, ...
                Splits=splits,Scoring="rmse",NJobs=6);
            testCase.verifyEqual(parallel.Results.MeanScore,serial.Results.MeanScore,AbsTol=1e-10);
            testCase.verifyEqual(parallel.Results.Rank,serial.Results.Rank);
            testCase.verifyEqual(parallel.BestIndex,serial.BestIndex);
            testCase.verifyEqual(parallel.BestCV.OutOfFoldPredictions, ...
                serial.BestCV.OutOfFoldPredictions,AbsTol=1e-10);
            testCase.verifyEqual(parallel.BestEstimator.predict(X), ...
                serial.BestEstimator.predict(X),AbsTol=1e-10);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifyEqual(parallel.BestCV.Execution.NJobsRequested,1);
            testCase.verifyEqual(parallel.BestEstimator.Steps{1}.Mean,mean(X,1),AbsTol=1e-12);
            testCase.verifyEqual(parallel.BestEstimator.Steps{end}.Backend,"fitrsvm");
            testCase.verifyEqual(parallel.BestEstimator.Steps{end}.NumSamples,size(X,1));
            testCase.verifyEqual(gcp('nocreate'),pool);
        end
        function stratifiedClassificationPreservesOriginalLabelsAndRanks(testCase)
            requireProducts(testCase); [X,~,labels]=data();
            splits=patworks.modelSelection.makeSplits(size(X,1), ...
                Method="stratified",Labels=labels,NumFolds=3,Seed=2211);
            candidates=struct('Scale',{.7,.7,1.8},'Box',{2,2,8});
            factory=@(p) svm(p,"classification");
            serial=patworks.modelSelection.gridSearch(factory,candidates,X,labels, ...
                Splits=splits,Scoring="balancedAccuracy",NJobs=1);
            parallel=patworks.modelSelection.gridSearch(factory,candidates,X,labels, ...
                Splits=splits,Scoring="balancedAccuracy",NJobs=6);
            testCase.verifyTrue(eachFoldHasEveryClass(splits,labels));
            testCase.verifyEqual(parallel.Results.MeanScore,serial.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(parallel.Results.Rank,serial.Results.Rank);
            testCase.verifyLessThan(parallel.Results.Rank(1),parallel.Results.Rank(2));
            testCase.verifyEqual(parallel.BestCV.OutOfFoldPredictions,serial.BestCV.OutOfFoldPredictions);
            testCase.verifyEqual(parallel.BestEstimator.predict(X),serial.BestEstimator.predict(X));
            testCase.verifyClass(parallel.BestCV.OutOfFoldPredictions,'string');
            testCase.verifyEqual(parallel.BestEstimator.Steps{end}.Classes,sort(unique(labels)));
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifyEqual(parallel.BestCV.Execution.Method,"serial");
        end
        function seededRandomSvmSearchKeepsClientRngAndSourceIndices(testCase)
            requireProducts(testCase); [X,y,~,splits]=data();
            candidates=struct('Scale',{.5,.8,1.1,1.6,2.2},'Box',{1,2,4,8,16});
            factory=@(p) svm(p,"regression");
            stream=RandStream.getGlobalStream(); state=stream.State;
            serial=patworks.modelSelection.randomSearch(factory,candidates,X,y, ...
                Splits=splits,Scoring="rmse",NumCandidates=4,Seed=2212,NJobs=1);
            parallel=patworks.modelSelection.randomSearch(factory,candidates,X,y, ...
                Splits=splits,Scoring="rmse",NumCandidates=4,Seed=2212,NJobs=6);
            testCase.verifyEqual(parallel.CandidateIndices,serial.CandidateIndices);
            testCase.verifyEqual(parallel.BestOriginalIndex,serial.BestOriginalIndex);
            testCase.verifyEqual(parallel.Results.MeanScore,serial.Results.MeanScore,AbsTol=1e-10);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
    end
end

function model=svm(parameters,task)
    settings=struct('KernelFunction','gaussian','KernelScale',parameters.Scale, ...
        'BoxConstraint',parameters.Box,'Standardize',false);
    estimator=patworks.compose.MatlabEstimator( ...
        Task=task,Method="svm",ModelOptions=settings,Seed=2213);
    model=patworks.Pipeline({patworks.preprocessing.StandardScaler(),estimator});
end

function [X,y,labels,splits]=data()
    stream=RandStream('mt19937ar','Seed',2210);
    X=randn(stream,90,6); category=mod((1:90).'-1,3)+1;
    X(:,1)=X(:,1)+1.1*(category-2);
    X(:,2)=X(:,2)+.9*(double(category==2)-.5);
    y=sin(X(:,1))+.4*X(:,2).^2-.7*X(:,3)+.03*randn(stream,90,1);
    names=["zeta";"alpha";"omega"]; labels=names(category);
    splits=patworks.modelSelection.makeSplits(90,NumFolds=3,Seed=2214);
end

function result=eachFoldHasEveryClass(splits,labels)
    classes=unique(labels); result=true;
    for fold=1:numel(splits)
        result=result && isequal(unique(labels(splits(fold).TrainIndices)),classes) && ...
            isequal(unique(labels(splits(fold).TestIndices)),classes);
    end
end

function pool=requireProducts(testCase)
    [available,reason]=patworks.compose.MatlabEstimator.isAvailable();
    testCase.assumeTrue(available,reason);
    testCase.assumeTrue(exist('gcp','file')==2 && ...
        license('test','Distrib_Computing_Toolbox'),'PCT is required.');
    pool=gcp('nocreate');
    if isempty(pool)
        pool=parpool('Threads',patworks.internal.parallelWorkerLimit());
        testCase.addTeardown(@() delete(pool));
    end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2);
end
