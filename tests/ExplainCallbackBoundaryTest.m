classdef ExplainCallbackBoundaryTest < matlab.unittest.TestCase
    %ExplainCallbackBoundaryTest - Preserve metric callback state and weights
    properties (TestParameter)
        invalidWeights={ones(3,1),[-1;1;1;1],zeros(4,1)}
    end
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (TestMethodSetup)
        function restoreCallerAfterFailure(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            testCase.addTeardown(@() restoreStream(stream,state));
        end
    end
    methods (Test)
        function randomMetricDoesNotConsumeTheCallerStream(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            patworks.explain.permutationImportance(@(X) X,(1:4).',(1:4).', ...
                Scoring=@randomMetric,Direction="minimize",NumRepeats=2);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function metricErrorsAlsoRestoreTheExactCallerStream(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                @(X) X,(1:4).',(1:4).',Scoring=@failingMetric,Direction="minimize"), ...
                'explaintest:MetricFailure');
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function callbackWeightsUseTheSharedValidationContract(testCase,invalidWeights)
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                @(X) X,(1:4).',(1:4).',Scoring=@(~,~,~) 0, ...
                Direction="minimize",SampleWeights=invalidWeights), ...
                'patworks:metrics:InvalidWeights');
        end
        function callbackWeightsAreValidatedColumnVectors(testCase)
            X=(1:4).'; weights=[1;2;3;4];
            result=patworks.explain.permutationImportance(@(X) X,X,zeros(4,1), ...
                Scoring=@weightedMetric,Direction="minimize",SampleWeights=weights.',NumRepeats=2);
            expected=sum(weights.*reshape(X(result.RowPermutations),4,2).^2,1)/sum(weights);
            testCase.verifyEqual(result.BaselineScore,sum(weights.*X.^2)/sum(weights),AbsTol=1e-12);
            testCase.verifyEqual(result.PermutedScores,expected,AbsTol=1e-12);
        end
    end
end
function value=randomMetric(y,prediction)
    rand; value=mean((y-prediction).^2);
end
function value=failingMetric(~,~) %#ok<STOUT>
    rand; error('explaintest:MetricFailure','Deliberate metric failure.');
end
function value=weightedMetric(y,prediction,weights)
    value=sum(weights.*(y-prediction).^2)/sum(weights);
end
function restoreStream(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end
