classdef ParallelAutoSearchTest < matlab.unittest.TestCase
    %ParallelAutoSearchTest - Specify automatic and real parfor grid search
    methods (TestClassSetup)
        function rootOnPath(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        function defaultSmallWorkKeepsScoresAndRanking(testCase)
            [X,y,folds]=smallData();
            result=patworks.modelSelection.gridSearch(@probe, ...
                struct('Bias',{0,0,.25}),X,y,FoldIDs=folds);
            testCase.verifyEqual(result.Execution.NJobsRequested,"auto");
            testCase.verifyTrue(result.Execution.AvailabilityChecked);
            testCase.verifyEqual(result.Execution.TaskCount,3);
            testCase.verifyNotEmpty(result.Execution.Reason);
            testCase.verifyGreaterThan(result.Execution.WorkEstimate,0);
            testCase.verifyEqual(result.BestIndex,1);
            testCase.verifyEqual(result.Results.Rank,[1;2;3]);
        end
        function explicitAutoAndEmptySerialKeepIdenticalCandidates(testCase)
            [X,y,folds]=smallData(); candidates=struct('Bias',{.5,0,.25});
            automatic=patworks.modelSelection.gridSearch(@probe,candidates, ...
                X,y,FoldIDs=folds,NJobs="auto",Refit=false);
            serial=patworks.modelSelection.gridSearch(@probe,candidates, ...
                X,y,FoldIDs=folds,NJobs=[],Refit=false);
            testCase.verifyEqual(automatic.Results.MeanScore,serial.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(automatic.Results.Rank,serial.Results.Rank);
            testCase.verifyEqual(serial.Execution.Backend,"for");
            testCase.verifyEqual(serial.BestCV.Execution.NJobsRequested,1);
            testCase.verifyEmpty(automatic.BestEstimator);
            testCase.verifyEqual(automatic.RefitSeconds,0);
        end
        function randomAutoPreservesSeededOriginalCandidateIdentities(testCase)
            [X,y,folds]=smallData(); candidates=struct('Bias',{.5,0,.25,0,.1});
            stream=RandStream.getGlobalStream(); before=stream.State;
            automatic=patworks.modelSelection.randomSearch(@probe,candidates,X,y, ...
                FoldIDs=folds,NumCandidates=4,Seed=2201,NJobs="auto");
            serial=patworks.modelSelection.randomSearch(@probe,candidates,X,y, ...
                FoldIDs=folds,NumCandidates=4,Seed=2201,NJobs=1);
            testCase.verifyEqual(automatic.CandidateIndices,serial.CandidateIndices);
            testCase.verifyEqual(automatic.BestOriginalIndex,serial.BestOriginalIndex);
            testCase.verifyEqual(automatic.Results.MeanScore,serial.Results.MeanScore,AbsTol=0);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,before);
        end
    end
    methods (Test,TestTags={'Parallel','PCT'})
        function defaultSmallSearchUsesActualParforAndSerialInnerCV(testCase)
            pool=requirePool(testCase);
            [X,y,folds]=smallData();
            candidates=struct('Bias',{0,0,.25,.5});
            result=patworks.modelSelection.gridSearch(@probe,candidates,X,y,FoldIDs=folds);
            testCase.verifyEqual(result.Execution.Method,"parallel");
            testCase.verifyEqual(result.Execution.Backend,"parfor");
            testCase.verifyGreaterThanOrEqual(result.Execution.Concurrency,2);
            testCase.verifyLessThan(result.Execution.WorkEstimate,2e6);
            testCase.verifyEqual(result.BestCV.Execution.Method,"serial");
            testCase.verifyEqual(result.BestCV.Execution.Backend,"for");
            testCase.verifyEqual(result.BestCV.Execution.NJobsRequested,1);
            testCase.verifyEqual(result.BestIndex,1);
            testCase.verifyEqual(result.Results.Rank,[1;2;3;4]);
            testCase.verifyEqual(gcp('nocreate'),pool);
            testCase.verifyEqual(result.BestEstimator.NumSamples,size(X,1));
            testCase.verifyTrue(result.BestEstimator.FitWasClient);
            testCase.verifyEqual(result.BestEstimator.predict(X),y,AbsTol=1e-11);
        end
        function forcedParforKeepsStableTiesAndOrderedFailures(testCase)
            requirePool(testCase); [X,y,folds]=smallData();
            candidates=struct('Bias',{0,0,0,0},'Failure',{"first","","second",""});
            result=patworks.modelSelection.gridSearch(@orderedFactory, ...
                candidates,X,y,FoldIDs=folds,NJobs=6);
            testCase.verifyEqual(result.Execution.Backend,"parfor");
            testCase.verifyEqual(result.Results.Status,["failed";"passed";"failed";"passed"]);
            testCase.verifyEqual(result.Results.ErrorIdentifier([1 3]), ...
                ["parallelsearchtest:FirstFailure";"parallelsearchtest:SecondFailure"]);
            testCase.verifyEqual(result.Results.Rank([2 4]),[1;2]);
            testCase.verifyEqual(result.BestIndex,2);
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                @orderedFactory,candidates,X,y,FoldIDs=folds,NJobs=6,ErrorAction="error"), ...
                'parallelsearchtest:FirstFailure');
        end
        function explicitSerialOverridesAReusableParallelPool(testCase)
            pool=requirePool(testCase); [X,y,folds]=smallData();
            result=patworks.modelSelection.gridSearch(@probe, ...
                struct('Bias',{0,.2}),X,y,FoldIDs=folds,NJobs=1);
            testCase.verifyEqual(result.Execution.Method,"serial");
            testCase.verifyEqual(result.Execution.Backend,"for");
            testCase.verifyEqual(result.Execution.Concurrency,1);
            testCase.verifyEqual(gcp('nocreate'),pool);
            testCase.verifyEqual(result.BestCV.Execution.NJobsRequested,1);
        end
        function explicitInnerParallelismStillFailsWithAnActionableID(testCase)
            requirePool(testCase); [X,y,folds]=smallData();
            factory=@(~) parallelsearchtest.LinearProbe(NJobs=6);
            testCase.verifyError(@() patworks.modelSelection.gridSearch(factory, ...
                struct('Bias',{0,.2}),X,y,FoldIDs=folds,NJobs=6,ErrorAction="error"), ...
                'patworks:modelSelection:NestedParallelSearch');
        end
    end
end

function model=probe(settings)
    model=parallelsearchtest.LinearProbe(Bias=settings.Bias);
end

function model=orderedFactory(settings)
    if settings.Failure=="first"
        pause(.04);
        error('parallelsearchtest:FirstFailure','First candidate in input order.');
    elseif settings.Failure=="second"
        error('parallelsearchtest:SecondFailure','Later candidate may finish first.');
    end
    model=probe(settings);
end

function [X,y,folds]=smallData()
    rows=(1:36).'; X=[sin(rows/5),cos(rows/7),sin(rows/11)];
    y=3+2*X(:,1); folds=mod(rows-1,3)+1;
end

function pool=requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && ...
        license('test','Distrib_Computing_Toolbox'),'PCT is required.');
    pool=gcp('nocreate');
    if isempty(pool)
        pool=parpool('Threads',patworks.internal.parallelWorkerLimit());
        testCase.addTeardown(@() delete(pool));
    end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2);
end
