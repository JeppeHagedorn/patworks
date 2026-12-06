classdef MultiIntervalSearchTest < matlab.unittest.TestCase
    %MultiIntervalSearchTest - Evaluate bounded combinations of intervals
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function exhaustiveMatchesIndependentAllSubsetCrossValidation(testCase)
            [X,y,folds]=fixture();
            actual=patworks.modelSelection.multiIntervalPLSSearch(X,y, ...
                Width=4,Components=1:3,FoldIDs=folds,Strategy='exhaustive',MaxIntervals=2);
            expected=independentMinimum(X,y,folds);
            testCase.verifyEqual(actual.BestScore,expected,AbsTol=1e-10);
            testCase.verifyEqual(actual.SelectedIntervalIndices,[1 3]);
            testCase.verifyEqual(actual.SelectedIndices,[1:4 9:12].');
            testCase.verifySize(actual.BestEstimator.predict(X(1:5,:)),[5 1]);
            testCase.verifyEqual(actual.EvaluatedCandidates,6);
        end
        function forwardAndBackwardRetainDisjointSignalRegions(testCase)
            [X,y,folds]=fixture();
            forward=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=4, ...
                Components=1:3,FoldIDs=folds,Strategy='forward',MaxIntervals=2,StopOnNoImprovement=false);
            backward=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=4, ...
                Components=1:3,FoldIDs=folds,Strategy='backward',MaxIntervals=2);
            testCase.verifyEqual(forward.SelectedIntervalIndices,[1 3]);
            testCase.verifyEqual(backward.SelectedIntervalIndices,[1 3]);
            testCase.verifyEqual(forward.SelectedIndices,backward.SelectedIndices);
        end
        function forwardInitializesAtMinimumAndSkipsInfeasibleSingletons(testCase)
            [X,~,folds]=fixture(); X=X(:,1:3); y=X(:,1)+X(:,3);
            declared=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=1, ...
                Components=2,FoldIDs=folds,MinIntervals=2,MaxIntervals=2);
            adaptive=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=1, ...
                Components=2,FoldIDs=folds,MaxIntervals=2);
            testCase.verifyEqual(declared.SelectedIntervalIndices,[1 3]);
            testCase.verifyEqual(adaptive.SelectedIntervalIndices,[1 3]);
            testCase.verifyLessThan(declared.BestScore,1e-10);
        end
        function minimumInitializationBudgetIsCheckedBeforeCallbacks(testCase)
            [X,y,folds]=fixture(); [factory,getCount]=countingFactory();
            testCase.verifyError(@() patworks.modelSelection.multiIntervalPLSSearch( ...
                X,y,Width=3,Components=1,FoldIDs=folds,MinIntervals=2,MaxIntervals=2, ...
                MaxCandidates=4,PreprocessingFactory=factory), ...
                'patworks:modelSelection:IntervalBudget');
            testCase.verifyEqual(getCount(),0);
        end
        function mandatoryExcludedAndPhysicalAxisArePreserved(testCase)
            [X,y,folds]=fixture(); metadata=struct('XAxis',linspace(100,700,12));
            result=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=4, ...
                Components=1:2,FoldIDs=folds,MaxIntervals=2, ...
                MandatoryFeatures=2,ExcludedFeatures=[3 12],Metadata=metadata, ...
                PreprocessingFactory=@(~) patworks.preprocessing.StandardScaler());
            prefix=result.BestEstimator.Steps{1};
            transformed=prefix.transformMetadata(metadata);
            testCase.verifyTrue(ismember(2,result.SelectedIndices));
            testCase.verifyEmpty(intersect([3 12],result.SelectedIndices));
            testCase.verifyEqual(prefix.Steps{1}.Mean,mean(X,1),AbsTol=1e-12);
            testCase.verifyEqual(transformed.XAxis,metadata.XAxis(result.SelectedIndices));
        end
        function exhaustiveBudgetFailsBeforeAnyPreprocessorCallback(testCase)
            [X,y,folds]=fixture(); [factory,getCount]=countingFactory();
            testCase.verifyError(@() patworks.modelSelection.multiIntervalPLSSearch( ...
                X,y,Width=4,Components=1:2,FoldIDs=folds,Strategy='exhaustive', ...
                MaxIntervals=2,MaxCandidates=5,PreprocessingFactory=factory), ...
                'patworks:modelSelection:IntervalBudget');
            testCase.verifyEqual(getCount(),0);
        end
        function geneticSearchIsBoundedAndReproducible(testCase)
            [X,y,folds]=fixture(); stream=RandStream.getGlobalStream(); state=stream.State;
            first=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=4, ...
                Components=1:2,FoldIDs=folds,Strategy='genetic',MaxIntervals=2, ...
                MaxCandidates=6,PopulationSize=4,NumGenerations=3,Seed=91);
            second=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=4, ...
                Components=1:2,FoldIDs=folds,Strategy='genetic',MaxIntervals=2, ...
                MaxCandidates=6,PopulationSize=4,NumGenerations=3,Seed=91);
            testCase.verifyEqual(first.SelectedIndices,second.SelectedIndices);
            testCase.verifyEqual(first.BestScore,second.BestScore);
            testCase.verifyLessThanOrEqual(first.EvaluatedCandidates,6);
            testCase.verifyLessThanOrEqual(numel(first.SelectedIntervalIndices),2);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function refitFalseAndPartialWindowsHaveExplicitResults(testCase)
            [X,y,folds]=fixture(); X=X(:,1:9);
            result=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=4, ...
                Components=1:3,FoldIDs=folds,MaxIntervals=2,Refit=false);
            testCase.verifyEmpty(result.BestEstimator);
            testCase.verifyEqual(result.Intervals{3},9);
            testCase.verifyTrue(all(result.SelectedIndices<=9));
            testCase.verifyTrue(any(result.Results.Status=="failed"));
        end
        function overlappingWindowsProduceUniqueOriginalColumns(testCase)
            [X,y,folds]=fixture();
            result=patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=6,Step=3, ...
                Components=1:2,FoldIDs=folds,MaxIntervals=2);
            testCase.verifyEqual(result.SelectedIndices,unique(result.SelectedIndices));
            testCase.verifyEqual(nnz(result.SupportMask),numel(result.SelectedIndices));
        end
        function widthChangingPreprocessingCannotMasqueradeAsWavelengths(testCase)
            [X,y,folds]=fixture();
            testCase.verifyError(@() patworks.modelSelection.multiIntervalPLSSearch(X,y, ...
                Width=4,Components=1,FoldIDs=folds,ErrorAction='error', ...
                PreprocessingFactory=@(~) patworks.decomposition.PCA(NumComponents=2)), ...
                'patworks:modelSelection:IntervalPreprocessingWidth');
        end
    end
end

function [X,y,folds]=fixture()
    rows=(1:42).'; X=cos(pi*(rows-.5)*(1:12)/42);
    y=4*X(:,1)-3*X(:,9)+.002*sin(rows);
    folds=mod((1:42).',3)+1;
end
function minimum=independentMinimum(X,y,folds)
    subsets={1:4,5:8,9:12,1:8,[1:4 9:12],5:12};
    scores=zeros(6,3);
    for subset=1:6
        for count=1:3
            model=patworks.regression.PLS(NumComponents=count,Scale=false);
            result=patworks.modelSelection.crossValidate(model, ...
                X(:,subsets{subset}),y,FoldIDs=folds,Scoring='rmse');
            scores(subset,count)=result.Score;
        end
    end
    minimum=min(scores,[],'all');
end
function [factory,getCount]=countingFactory()
    calls=0; factory=@create; getCount=@readCount;
    function prefix=create(~)
        calls=calls+1; prefix=[];
    end
    function value=readCount()
        value=calls;
    end
end
