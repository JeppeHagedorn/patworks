classdef ModelSelectionTest < matlab.unittest.TestCase
    %ModelSelectionTest - Verify public PLS feature-selection behavior

    properties (TestParameter)
        selection = struct( ...
            'vip',struct('Name','VIPSelector','Scores',[sqrt(1.6) sqrt(.4)]), ...
            'sr',struct('Name','SRSelector','Scores',[1.6/(.4+1e-12) .4/(1.6+1e-12)]))
    end

    methods (Test)
        function selectsAnAnalyticallyKnownSignal(testCase,selection)
            X = [-1 0;0 -1;1 0;0 1];
            model = patworks.regression.PLS( ...
                NumComponents=1,Scale=false).fit(X,2*X(:,1)+X(:,2));
            constructor = str2func("patworks.featureSelection."+selection.Name);
            template = constructor(model);
            [actual,fitted] = template.fitTransform(X);

            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fitted.FeatureScores,selection.Scores, ...
                AbsTol=1e-12,RelTol=2e-15);
            testCase.verifyEqual(fitted.getSupport(),[true false]);
            testCase.verifyEqual(fitted.getSupport(Indices=true),1);
            testCase.verifyEqual(actual,X(:,1));
            testCase.verifyEqual(fitted.transform([3 4;5 6]),[3;5]);
            testCase.verifyEqual(fitted.inverseTransform([3;5]),[3 0;5 0]);
            testCase.verifyEqual(fitted.NumFeaturesIn,2);
            testCase.verifyEqual(fitted.NumFeaturesOut,1);
        end

        function thresholdUsesStrictGreaterThan(testCase,selection)
            X = [-1 0;0 -1;1 0;0 1];
            model = patworks.regression.PLS( ...
                NumComponents=1,Scale=false).fit(X,2*X(:,1));
            constructor = str2func("patworks.featureSelection."+selection.Name);
            first = constructor(model).fit(X);
            tied = constructor(model,Threshold=first.FeatureScores(1)).fit(X);

            testCase.verifyEqual(tied.getSupport(),[false false]);
            testCase.verifyEqual(tied.NumFeaturesOut,0);
            testCase.verifyEqual(tied.inverseTransform(zeros(3,0)),zeros(3,2));
            testCase.verifyWarning(@() tied.transform(X), ...
                'patworks:featureSelection:NoFeaturesSelected');
        end

        function selectsFeatureMetadata(testCase,selection)
            X = [-1 0;0 -1;1 0;0 1];
            model = patworks.regression.PLS( ...
                NumComponents=1,Scale=false).fit(X,2*X(:,1));
            constructor = str2func("patworks.featureSelection."+selection.Name);
            fitted = constructor(model).fit(X);
            metadata = struct('XAxis',[900 1200], ...
                'FeatureNames',["first" "second"],'Batch',"calibration");
            actual = fitted.transformMetadata(metadata);

            testCase.verifyEqual(actual.XAxis,900);
            testCase.verifyEqual(actual.FeatureNames,"first");
            testCase.verifyEqual(actual.Batch,"calibration");
            testCase.verifyEqual(fitted.getFeatureNamesOut(),"x0");
            testCase.verifyEqual(fitted.getFeatureNamesOut(["a" "b"]),"a");
        end

        function retainsIndependentPredictionModel(testCase,selection)
            X = [-1 0;0 -1;1 0;0 1];
            model = patworks.regression.PLS( ...
                NumComponents=1,Scale=false).fit(X,2*X(:,1));
            constructor = str2func("patworks.featureSelection."+selection.Name);
            fitted = constructor(model).fit([2 1;3 2;4 3]);

            testCase.verifyEqual(fitted.Model,model);
            testCase.verifyEqual(fitted.Estimator.Coef,model.Coef);
            testCase.verifyEqual(fitted.Estimator.XScores,model.XScores);
            testCase.verifyEqual(fitted.Estimator.NumFeaturesIn,2);
        end

        function rejectsUnfittedModelsAtConstruction(testCase,selection)
            constructor = str2func("patworks.featureSelection."+selection.Name);
            model = patworks.regression.PLS;

            testCase.verifyError(@() constructor(model),'patworks:estimator:NotFitted');
        end

        function rejectsUnsupportedModelsAtConstruction(testCase,selection)
            constructor = str2func("patworks.featureSelection."+selection.Name);

            testCase.verifyError(@() constructor(struct('Coef',[1 2])), ...
                'patworks:featureSelection:InvalidModel');
        end

        function rejectsPipelinesWithoutPLSFinalStep(testCase,selection)
            constructor = str2func("patworks.featureSelection."+selection.Name);
            model = patworks.Pipeline({patworks.preprocessing.StandardScaler}).fit([1 2;3 4]);

            testCase.verifyError(@() constructor(model), ...
                'patworks:featureSelection:InvalidModel');
        end

        function requiresFinalModelFeatureWidth(testCase,selection)
            X = [-1 0;0 -1;1 0;0 1];
            model = patworks.regression.PLS( ...
                NumComponents=1,Scale=false).fit(X,2*X(:,1));
            constructor = str2func("patworks.featureSelection."+selection.Name);
            template = constructor(model);

            testCase.verifyError(@() template.fit(ones(3,3)), ...
                'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() template.transform(X), ...
                'patworks:estimator:NotFitted');
        end

        function infiniteThresholdSelectsNoFeatures(testCase,selection)
            X = [-1 0;0 -1;1 0;0 1];
            model = patworks.regression.PLS( ...
                NumComponents=1,Scale=false).fit(X,2*X(:,1));
            constructor = str2func("patworks.featureSelection."+selection.Name);
            fitted = constructor(model,Threshold=Inf).fit(X);

            testCase.verifyEqual(fitted.getSupport(),[false false]);
            testCase.verifyEqual(fitted.Threshold,Inf);
        end

        function pipelineUsesFinalStoredModelWithoutRefitting(testCase,selection)
            X = [-1 0;0 -1;1 0;0 1];
            model = patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler, ...
                patworks.regression.PLS(NumComponents=1,Scale=false)});
            model = model.fit(X,2*X(:,1));
            constructor = str2func("patworks.featureSelection."+selection.Name);
            fitted = constructor(model).fit(X);

            testCase.verifyEqual(fitted.Estimator,model.Steps{end});
            testCase.verifyEqual(fitted.Model,model);
            testCase.verifyEqual(fitted.getSupport(),[true false]);
        end
    end
end
