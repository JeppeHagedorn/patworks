classdef ExplainALEBoundaryTest < matlab.unittest.TestCase
    %ExplainALEBoundaryTest - Keep ALE fast paths and accumulation valid
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        function constantFeatureStillRequiresTheFittedRawWidth(testCase)
            model=explaintest.PredictionModel([1;2]);
            testCase.verifyError(@() patworks.explain.accumulatedLocalEffects( ...
                model,ones(4,3),Feature=1), ...
                'patworks:explain:FeatureWidth');
        end
        function finiteBinDifferencesCannotReturnOverflowedEffects(testCase)
            X=[.5 1;1.5 2;2.5 3];
            model=@(Z) 1e308*(Z(:,1)-Z(:,2)+.5);
            endpointRows=[0 1;1 1;1 2;2 2;2 3;3 3];
            testCase.verifyTrue(all(isfinite(model(endpointRows))));
            testCase.verifyError(@() patworks.explain.accumulatedLocalEffects( ...
                model,X,Feature=1,Edges=0:3), ...
                'patworks:explain:Numerics');
        end
    end
end
