classdef ExplainPermutationTest < matlab.unittest.TestCase
    %ExplainPermutationTest - Quantify fitted predictor permutation losses
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function knownLinearAndNullFeatureHaveHandCalculatedLosses(testCase)
            X=[(1:8).',cos((1:8).')]; y=2*X(:,1);
            result=patworks.explain.permutationImportance( ...
                explaintest.PredictionModel([2;0]),X,y,Scoring="mse",NumRepeats=3,Seed=19);
            expected=mean((2*reshape(X(result.RowPermutations,1),8,3)-y).^2,1);
            testCase.verifyEqual(result.Importance(1,:),expected,AbsTol=1e-12);
            testCase.verifyEqual(result.Importance(2,:),zeros(1,3));
            testCase.verifyEqual(result.BaselineScore,0);
            testCase.verifyEqual(result.Work.PredictionRows,8*(1+2*3));
        end
        function duplicatePredictorsMoveJointlyWithinDeclaredGroup(testCase)
            X=repmat((1:8).',1,2); y=sum(X,2);
            separate=patworks.explain.permutationImportance(@(X) sum(X,2),X,y, ...
                Scoring="mse",NumRepeats=3,Seed=7);
            grouped=patworks.explain.permutationImportance(@(X) sum(X,2),X,y, ...
                VariableGroups={[1 2]},Scoring="mse",NumRepeats=3,Seed=7);
            testCase.verifyEqual(grouped.Importance,4*separate.Importance(1,:),AbsTol=1e-12);
        end
        function rowBlocksConstrainExchangesAndPreserveCallerRNG(testCase)
            X=[(1:9).',zeros(9,1)]; blocks=repelem((1:3).',3);
            stream=RandStream.getGlobalStream(); state=stream.State;
            result=patworks.explain.permutationImportance(@(X) X(:,1),X,X(:,1), ...
                RowBlocks=blocks,NumRepeats=4,Seed=91);
            testCase.verifyEqual(reshape(blocks(result.RowPermutations),9,4),repmat(blocks,1,4));
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function largerAndSmallerMetricsHaveTheSameDegradationSign(testCase)
            X=(1:8).'; y=X;
            loss=patworks.explain.permutationImportance(@(X) X,X,y,Scoring="mse",NumRepeats=2,Seed=4);
            score=patworks.explain.permutationImportance(@(X) X,X,y, ...
                Scoring=@(truth,prediction) -mean((truth-prediction).^2), ...
                Direction="maximize",NumRepeats=2,Seed=4);
            testCase.verifyEqual(score.Importance,loss.Importance,AbsTol=1e-12);
            testCase.verifyGreaterThan(score.MeanImportance,0);
        end
        function budgetRejectsBeforeTheFirstPrediction(testCase)
            [f,readCount]=counter();
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                f,ones(5,2),ones(5,1),NumRepeats=3,MaxEvaluations=34), ...
                'patworks:explain:Budget');
            testCase.verifyEqual(readCount(),0);
        end
        function overlappingGroupsAndUnspecifiedCallbackDirectionAreRejected(testCase)
            X=ones(4,3);
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                @(X) X(:,1),X,ones(4,1),VariableGroups={[1 2],[2 3]}), ...
                'patworks:explain:Groups');
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                @(X) X(:,1),X,ones(4,1),Scoring=@(truth,prediction) mean(truth-prediction)), ...
                'patworks:explain:Direction');
        end
        function malformedGroupsNamesAndFeaturesAreRejected(testCase)
            X=ones(4,3); y=ones(4,1); f=@(X) X(:,1);
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                f,X,y,VariableGroups=[1 2]),'patworks:explain:Groups');
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                f,X,y,VariableGroups={1,[2 3]},VariableGroupNames="only one"), ...
                'patworks:explain:Groups');
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                f,X,y,VariableGroups={1,[2 3]},VariableGroupNames=["peak",""]), ...
                'patworks:explain:Groups');
            testCase.verifyError(@() patworks.explain.partialDependence(f,X,Feature=4), ...
                'patworks:explain:Feature');
        end
    end
end
function [f,readCount]=counter()
    calls=0; f=@predict; readCount=@read;
    function y=predict(X), calls=calls+1; y=X(:,1); end
    function value=read(), value=calls; end
end
