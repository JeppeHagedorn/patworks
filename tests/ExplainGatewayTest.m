classdef ExplainGatewayTest < matlab.unittest.TestCase
    %ExplainGatewayTest - Select response and class-score outputs for raw spectra
    properties (TestParameter)
        invalid={"complex","infinite","wrongRows","text"}
    end
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function explicitFunctionReturnsOneNumericTarget(testCase)
            gateway=patworks.explain.PredictionGateway(@(X) 2*X(:,1)-X(:,2));
            testCase.verifyEqual(gateway.predict([1 3;4 2]),[-1;6]);
        end
        function multiresponseRequiresExplicitTarget(testCase)
            gateway=patworks.explain.PredictionGateway(@(X) [X(:,1),2*X(:,2)]);
            testCase.verifyError(@() gateway.predict([1 3;4 2]), ...
                'patworks:explain:TargetRequired');
            chosen=patworks.explain.PredictionGateway(@(X) [X(:,1),2*X(:,2)],TargetIndex=2);
            testCase.verifyEqual(chosen.predict([1 3;4 2]),[6;4]);
        end
        function rejectsUnfittedTemplatesWithoutCallingFit(testCase)
            testCase.verifyError(@() patworks.explain.PredictionGateway( ...
                explaintest.PredictionModel([1;2],IsFitted=false)), ...
                'patworks:explain:UnfittedModel');
        end
        function fullPipelineRetainsRawFeatureSpaceAndMetadata(testCase)
            X=reshape(sin(1:120),20,6); y=X(:,1)-X(:,5);
            metadata=struct('FeatureNames',"v"+string(1:6),'XAxis',1200:100:1700);
            template=patworks.Pipeline({ ...
                patworks.io.FeatureSchema(Alignment="reorder"), ...
                patworks.preprocessing.IndexSelector(Features=[1 3 5]), ...
                patworks.regression.PLS(NumComponents=2,Scale=false)});
            fitted=template.fit(X,y,Metadata=metadata);
            order=6:-1:1; incoming=metadata;
            incoming.FeatureNames=metadata.FeatureNames(order); incoming.XAxis=metadata.XAxis(order);
            gateway=patworks.explain.PredictionGateway(fitted,Metadata=incoming);
            testCase.verifyEqual(gateway.predict(X(:,order)),fitted.predict(X,Metadata=metadata),AbsTol=1e-12);
        end
        function actualClassOrderSelectsTheRequestedScore(testCase)
            X=[1 2;3 5;4 1];
            model=explaintest.PredictionModel([1 4;2 -3],Classes=["zeta";"alpha"]);
            gateway=patworks.explain.PredictionGateway(model,ClassLabel="alpha");
            testCase.verifyEqual(gateway.predict(X),4*X(:,1)-3*X(:,2));
            testCase.verifyEqual(gateway.Provenance.OutputKind,"class-score");
        end
        function classScoresNeedLabelAndExactClassWidth(testCase)
            model=explaintest.PredictionModel(eye(2),Classes=["zeta";"alpha"]);
            testCase.verifyError(@() patworks.explain.PredictionGateway(model), ...
                'patworks:explain:ClassRequired');
            testCase.verifyError(@() patworks.explain.PredictionGateway(model,ClassLabel="missing"), ...
                'patworks:explain:ClassLabel');
            bad=explaintest.PredictionModel(eye(2),Classes=["zeta";"alpha"],Invalid="wrongScores");
            gateway=patworks.explain.PredictionGateway(bad,ClassLabel="alpha");
            testCase.verifyError(@() gateway.predict(ones(3,2)), ...
                'patworks:explain:Prediction');
        end
        function invalidPredictionsFailBeforeExplanation(testCase,invalid)
            gateway=patworks.explain.PredictionGateway( ...
                explaintest.PredictionModel([1;2],Invalid=invalid));
            testCase.verifyError(@() gateway.predict(ones(3,2)), ...
                'patworks:explain:Prediction');
        end
        function oneQueryRowKeepsItsMultipleResponseColumns(testCase)
            gateway=patworks.explain.PredictionGateway(@(X) [X(:,1),X(:,2)],TargetIndex=2);
            testCase.verifyEqual(gateway.predict([3 7]),7);
        end
    end
end
