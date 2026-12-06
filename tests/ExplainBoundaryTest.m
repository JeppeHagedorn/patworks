classdef ExplainBoundaryTest < matlab.unittest.TestCase
    %ExplainBoundaryTest - Preserve prediction validity and numerical bounds
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function invalidRandomCallbackStillRestoresTheExactCallerStream(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            gateway=patworks.explain.PredictionGateway(@randomInvalid);
            testCase.verifyError(@() gateway.predict(ones(3,2)), ...
                'patworks:explain:Prediction');
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function integerPredictionsArePromotedBeforeFractionalAveraging(testCase)
            result=patworks.explain.permutationShapley(@(X) int32(X(:,1)), ...
                2,[0;1],NumPermutations=2);
            testCase.verifyEqual(result.BaseValue,.5);
            testCase.verifyEqual(result.Values,1.5);
        end
        function finitePointPredictionsCannotReturnOverflowedShapleyValues(testCase)
            f=@(X) 1e308*sign(sum(X,2)-.5);
            testCase.verifyError(@() patworks.explain.permutationShapley( ...
                f,[1 1],[0 0],NumPermutations=3), ...
                'patworks:explain:Numerics');
        end
        function aMetricCallbackMustReturnOneFiniteRealScalar(testCase)
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                @(X) X,(1:4).',(1:4).',Scoring=@(~,~) NaN,Direction="minimize"), ...
                'patworks:explain:Metric');
        end
    end
end
function output=randomInvalid(X)
    rand(size(X,1),1);
    output=NaN(size(X,1),1);
end
