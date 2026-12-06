classdef ExplainClassificationTest < matlab.unittest.TestCase
    %ExplainClassificationTest - Keep class labels distinct from class scores
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function labelPermutationMeasuresActualStringClassificationAccuracy(testCase)
            X=[[-3;-2;-1;1;2;3],cos((1:6).')];
            model=explaintest.PredictionModel([-1 1;0 0],Classes=["zeta";"alpha"]);
            labels=model.predict(X);
            result=patworks.explain.permutationImportance(model,X,labels, ...
                PredictionType="labels",Scoring="accuracy",NumRepeats=4,Seed=29);
            expected=mean(reshape(labels(result.RowPermutations),6,4)~=labels,1);
            testCase.verifyEqual(result.Importance(1,:),expected,AbsTol=1e-12);
            testCase.verifyEqual(result.Importance(2,:),zeros(1,4));
            testCase.verifyEqual(result.BaselineScore,1);
            testCase.verifyEqual(result.Direction,"maximize");
        end
        function explicitLabelGatewayRetainsNumericLabelsAndDefaultsToAccuracy(testCase)
            model=explaintest.PredictionModel([-1 1],Classes=[10;80]);
            gateway=patworks.explain.PredictionGateway(model,PredictionType="labels");
            testCase.verifyEqual(gateway.predict([-1;2]),[10;80]);
            result=patworks.explain.permutationImportance(gateway,[-1;2],[10;80],NumRepeats=2);
            testCase.verifyEqual(result.Metric,"accuracy");
            testCase.verifyEqual(result.Provenance.OutputKind,"class-label");
        end
        function calibratedClassScoresApplyTheActualFittedPipelinePrefix(testCase)
            X=[-3 2;-2 5;-1 1;1 -1;2 4;3 -2];
            template=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                explaintest.FitOnceClassifier([-1 1;2 -2],["zeta";"alpha"])});
            fitted=template.fit(X,["zeta";"zeta";"zeta";"alpha";"alpha";"alpha"]);
            gateway=patworks.explain.PredictionGateway(fitted,ClassLabel="alpha");
            processed=fitted.Steps{1}.transform(X);
            [~,scores]=fitted.Steps{end}.predict(processed);
            testCase.verifyEqual(gateway.predict(X),scores(:,2),AbsTol=1e-12);
            testCase.verifyEqual(fitted.Steps{end}.FitCount,1);
        end
        function continuousEffectsRejectLabelsBeforeArithmetic(testCase)
            model=explaintest.PredictionModel([-1 1],Classes=["low";"high"]);
            gateway=patworks.explain.PredictionGateway(model,PredictionType="labels");
            testCase.verifyError(@() patworks.explain.permutationShapley(gateway,[2],[-1;1]), ...
                'patworks:explain:ContinuousRequired');
            testCase.verifyError(@() patworks.explain.partialDependence(gateway,[-1;1]), ...
                'patworks:explain:ContinuousRequired');
            testCase.verifyError(@() patworks.explain.accumulatedLocalEffects(gateway,[-1;1]), ...
                'patworks:explain:ContinuousRequired');
        end
        function continuousClassScoresCannotMasqueradeAsAccuracyLabels(testCase)
            model=explaintest.PredictionModel([-1 1],Classes=["low";"high"]);
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                model,[-1;1],[0;1],ClassLabel="high",Scoring="accuracy"), ...
                'patworks:explain:Metric');
        end
        function numericFunctionCallbacksStillRequireNumericPredictions(testCase)
            gateway=patworks.explain.PredictionGateway(@(X) repmat("class",size(X,1),1));
            testCase.verifyError(@() gateway.predict(ones(3,2)), ...
                'patworks:explain:Prediction');
        end
    end
end
