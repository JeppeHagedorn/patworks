classdef ExplainPLSDATest < matlab.unittest.TestCase
    %ExplainPLSDATest - Expose native class margins without probabilities
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function binaryMarginsUseTheActualFirstAndSecondClassSigns(testCase)
            [X,y]=data(2);
            model=fit(patworks.classification.PLSDA(NumComponents=2),X,y);
            first=patworks.explain.PredictionGateway(model,ClassLabel=model.Classes(1));
            second=patworks.explain.PredictionGateway(model,ClassLabel=model.Classes(2));
            expected=model.decisionFunction(X);
            testCase.verifyEqual(first.predict(X),-expected,AbsTol=1e-12);
            testCase.verifyEqual(second.predict(X),expected,AbsTol=1e-12);
            testCase.verifyTrue(contains(first.ScoreDefinition,"margin"));
            testCase.verifyEqual(second.Provenance.OutputKind,"class-score");
        end
        function multiclassScoresPreserveSortedActualLabelColumnMapping(testCase)
            [X,y]=data(3);
            model=fit(patworks.classification.PLSDA(NumComponents=2),X,y);
            gateway=patworks.explain.PredictionGateway(model,ClassLabel=model.Classes(2));
            expected=model.decisionFunction(X);
            testCase.verifyEqual(gateway.predict(X),expected(:,2),AbsTol=1e-12);
            testCase.verifyTrue(contains(gateway.ScoreDefinition,"negative centroid distance"));
        end
        function nativeClassMarginsIncludeTheFittedRawPipelinePrefix(testCase)
            [X,y]=data(2);
            model=fit(patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.classification.PLSDA(NumComponents=2)}),X,y);
            gateway=patworks.explain.PredictionGateway(model,ClassLabel=model.Steps{end}.Classes(2));
            processed=model.Steps{1}.transform(X);
            testCase.verifyEqual(gateway.predict(X),model.Steps{end}.decisionFunction(processed),AbsTol=1e-12);
        end
        function unsupportedContinuousInterfacesHaveAnActionableBoundary(testCase)
            gateway=patworks.explain.PredictionGateway(explaintest.LabelsOnlyModel(),ClassLabel="high");
            testCase.verifyError(@() gateway.predict(ones(3,2)), ...
                'patworks:explain:ClassScoresUnavailable');
        end
    end
end
function [X,y]=data(classes)
    stream=RandStream('mt19937ar','Seed',811);
    X=randn(stream,24,4); category=mod((1:24).'-1,classes)+1;
    labels=["zeta";"alpha";"omega"]; y=labels(category);
    X(:,1)=X(:,1)+2*category;
end
