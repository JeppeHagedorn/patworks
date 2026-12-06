classdef ExplainShapleyTest < matlab.unittest.TestCase
    %ExplainShapleyTest - Specify the empirical interventional group game
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function linearModelHasExactAnalyticalGroupValues(testCase)
            background=[0 1 2;2 3 4;4 5 6]; query=[5 4 3;1 2 7]; beta=[2;-3;0];
            result=patworks.explain.permutationShapley( ...
                explaintest.PredictionModel(beta,Offset=7),query,background,NumPermutations=5,Seed=8);
            testCase.verifyEqual(result.BaseValue,7+mean(background,1)*beta,AbsTol=1e-12);
            testCase.verifyEqual(result.Values,(query-mean(background,1)).*beta.',AbsTol=1e-12);
            testCase.verifyEqual(result.BaseValue+sum(result.Values,2),result.Prediction,AbsTol=1e-12);
            testCase.verifyEqual(result.StandardDeviation,zeros(2,3),AbsTol=1e-12);
        end
        function duplicateChannelsCanBeExplainedAsOneCoherentGroup(testCase)
            result=patworks.explain.permutationShapley(@(X) X(:,1).*X(:,2), ...
                [3 3],[0 0;2 2],VariableGroups={[1 2]},NumPermutations=3);
            testCase.verifyEqual(result.BaseValue,2); testCase.verifyEqual(result.Values,7);
            testCase.verifyEqual(result.Prediction,9);
        end
        function nonlinearEfficiencyHoldsForEveryQuery(testCase)
            result=patworks.explain.permutationShapley( ...
                @(X) X(:,1).*X(:,2)+sin(X(:,3)),[1 2 3;3 4 5], ...
                [0 0 0;2 1 3],NumPermutations=7,Seed=5);
            testCase.verifyEqual(result.BaseValue+sum(result.Values,2),result.Prediction,AbsTol=2e-12);
            testCase.verifyEqual(result.Method,"empirical-interventional-group-permutation");
            testCase.verifyFalse(result.Conditional);
        end
        function seededPathsAreRepeatableWithoutGlobalRNGChanges(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            first=patworks.explain.permutationShapley( ...
                @(X) X(:,1).*X(:,2),[3 4],[0 0;1 2],NumPermutations=9,Seed=17);
            second=patworks.explain.permutationShapley( ...
                @(X) X(:,1).*X(:,2),[3 4],[0 0;1 2],NumPermutations=9,Seed=17);
            testCase.verifyEqual(second.Values,first.Values);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function completeFeaturePartitionAndHardBudgetsAreRequired(testCase)
            testCase.verifyError(@() patworks.explain.permutationShapley( ...
                @(X) sum(X,2),ones(2,3),zeros(4,3),VariableGroups={[1 2]}), ...
                'patworks:explain:GroupPartition');
            testCase.verifyError(@() patworks.explain.permutationShapley( ...
                @(X) sum(X,2),ones(2,3),zeros(4,3),NumPermutations=5,MaxEvaluations=85), ...
                'patworks:explain:Budget');
        end
        function queryAndBackgroundLimitsAreExplicitErrors(testCase)
            testCase.verifyError(@() patworks.explain.permutationShapley( ...
                @(X) X,ones(33,1),zeros(2,1)), 'patworks:explain:Limits');
            testCase.verifyError(@() patworks.explain.permutationShapley( ...
                @(X) X,ones(1,1),zeros(65,1)), 'patworks:explain:Limits');
        end
    end
end
