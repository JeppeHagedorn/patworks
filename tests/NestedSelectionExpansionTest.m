classdef NestedSelectionExpansionTest < matlab.unittest.TestCase
    %NestedSelectionExpansionTest - Check honest outer search evaluation
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function outerPredictionsComeFromTheirOwnSelectedFoldModels(testCase)
            [X,y,outer] = data();
            actual = patworks.modelSelection.nestedValidate(@search,X,y, ...
                OuterSplits=outer,NumInnerFolds=3);
            expected = actual.Searches{1}.BestEstimator.predict(X(outer(1).TestIndices,:));
            testCase.verifyEqual(actual.SplitPredictions{1},expected,AbsTol=1e-12);
            testCase.verifyEqual(actual.TestCounts,ones(size(X,1),1));
            testCase.verifyTrue(actual.IsPartition);
            testCase.verifyEqual(actual.PooledScore,patworks.metrics.rmse( ...
                y,actual.OutOfFoldPredictions),AbsTol=1e-12);
        end
        function perturbingOnlyOuterTestResponsesCannotChangeInnerChoice(testCase)
            [X,y,outer] = data();
            holdout = outer(1);
            altered = y;
            altered(holdout.TestIndices) = 1e7+altered(holdout.TestIndices);
            first = patworks.modelSelection.nestedValidate(@search,X,y,OuterSplits=holdout);
            second = patworks.modelSelection.nestedValidate(@search,X,altered,OuterSplits=holdout);
            testCase.verifyEqual(second.Searches{1}.BestParameters,first.Searches{1}.BestParameters);
            testCase.verifyEqual(second.SplitPredictions{1},first.SplitPredictions{1},AbsTol=1e-12);
            testCase.verifyNotEqual(second.PooledScore,first.PooledScore);
        end
        function mapsInnerRowsBackToOriginalSamples(testCase)
            [X,y,outer] = data();
            actual = patworks.modelSelection.nestedValidate(@search,X,y,OuterSplits=outer(1));
            inner = actual.InnerSplitsOriginal{1};
            testCase.verifyEmpty(intersect(inner(1).TrainIndices,outer(1).TestIndices));
            testCase.verifyEmpty(intersect(inner(1).TestIndices,outer(1).TestIndices));
            testCase.verifyEqual(sort([inner(1).TrainIndices;inner(1).TestIndices]), ...
                sort(outer(1).TrainIndices));
        end
        function repeatedOuterCoverageIsExplicitRatherThanAveraged(testCase)
            [X,y,outer] = data();
            actual = patworks.modelSelection.nestedValidate(@search,X,y, ...
                OuterSplits=[outer(1) outer(1)]);
            testCase.verifyFalse(actual.IsPartition);
            testCase.verifyEmpty(actual.OutOfFoldPredictions);
            testCase.verifyEqual(actual.PooledSampleIndices, ...
                [outer(1).TestIndices;outer(1).TestIndices]);
        end
        function groupedOuterLeakageIsRejected(testCase)
            [X,y,outer] = data();
            groups = repelem((1:12).',3);
            testCase.verifyError(@() patworks.modelSelection.nestedValidate( ...
                @search,X,y,OuterSplits=outer,Groups=groups), ...
                'patworks:modelSelection:NestedGroupLeakage');
        end
        function defaultInnerFoldsRespectGroups(testCase)
            [X,y] = data();
            groups = repelem((1:12).',3);
            outer = patworks.modelSelection.makeSplits(36,Method="group",Groups=groups,NumFolds=3);
            actual = patworks.modelSelection.nestedValidate(@search,X,y, ...
                OuterSplits=outer,Groups=groups);
            inner = actual.InnerSplitsOriginal{1};
            testCase.verifyEmpty(intersect(groups(inner(1).TrainIndices),groups(inner(1).TestIndices)));
        end
        function requiresRefittedSearchResults(testCase)
            [X,y,outer] = data();
            testCase.verifyError(@() patworks.modelSelection.nestedValidate( ...
                @unrefittedSearch,X,y,OuterSplits=outer(1)), ...
                'patworks:modelSelection:NestedSearchResult');
        end
        function contextContainsOnlyOuterTrainingMetadata(testCase)
            [X,y,outer] = data();
            actual = patworks.modelSelection.nestedValidate(@metadataSearch,X,y, ...
                OuterSplits=outer(1),SampleMetadata=struct('ID',(101:136).'));
            testCase.verifyEqual(actual.Searches{1}.SeenIDs,(100+outer(1).TrainIndices));
        end
    end
end

function result = search(X,y,splits,~)
    factory = @(settings) patworks.Pipeline({ ...
        patworks.preprocessing.StandardScaler(WithStd=false), ...
        patworks.regression.PLS(NumComponents=settings.K,Scale=false)});
    result = patworks.modelSelection.gridSearch(factory,struct('K',{1,2,3}),X,y, ...
        Splits=splits,Scoring="rmse");
end

function result = unrefittedSearch(~,~,~,~)
    result = struct('BestEstimator',[]);
end

function result = metadataSearch(X,y,splits,context)
    result = search(X,y,splits,context);
    result.SeenIDs = context.SampleMetadata.ID;
end

function [X,y,outer] = data()
    t = (1:36).';
    X = cos(pi*(t-.5)*(1:6)/36);
    y = 1.5*X(:,1)-.3*X(:,2)+.01*X(:,6);
    fold = mod(t-1,3)+1;
    outer = repmat(struct('TrainIndices',[],'TestIndices',[]),1,3);
    for index=1:3
        outer(index).TrainIndices = find(fold~=index);
        outer(index).TestIndices = find(fold==index);
    end
end
