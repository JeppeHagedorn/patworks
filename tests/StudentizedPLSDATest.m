classdef StudentizedPLSDATest < matlab.unittest.TestCase
    %StudentizedPLSDATest - Verify numeric class-label residual compatibility
    methods (Test)
        function numericClassPredictionsProduceSignedBatchResiduals(testCase)
            [X,labels] = exampleData();
            model = patworks.classification.PLSDA(NumComponents=1).fit(X,labels);
            predictions = double(model.predict(X));
            residual = [-0.25;1;0.5;-0.5;1;-0.25;0.5;-0.125];
            observed = predictions+residual;
            scores = model.transform(X);
            % Centred fit: h = 1/n + score leverage, s^2 = SSE/(n-A-1).
            leverage = 1/8 + scores.^2/sum(scores.^2);
            expected = residual./(sqrt(sum(residual.^2)/6)*sqrt(1-leverage));

            detector = patworks.outliers.StudentizedResiduals(model).fit(X,observed);
            actual = detector.predictResiduals(X,observed,Workset=true);

            testCase.verifyEqual(actual,expected,AbsTol=1e-12);
            testCase.verifySize(actual,[8 1]);
            testCase.verifyTrue(any(actual<0));
            testCase.verifyTrue(any(actual>0));
            testCase.verifyEqual(detector.Estimator,model);
        end

        function numericClassPredictionsBroadcastAcrossObservedColumns(testCase)
            [X,labels] = exampleData();
            model = patworks.classification.PLSDA(NumComponents=1).fit(X,labels);
            residual = [-0.25 0.5;1 -1;0.5 0.25;-0.5 0.125; ...
                1 -0.5;-0.25 1;0.5 -0.25;-0.125 0.5];
            observed = double(model.predict(X))+residual;
            scores = model.transform(X);
            leverage = 1/8 + scores.^2/sum(scores.^2);
            expected = residual./(sqrt(sum(residual.^2,1)/6).*sqrt(1-leverage));

            detector = patworks.outliers.StudentizedResiduals(model).fit(X,observed);
            actual = detector.predictResiduals(X,observed,Workset=true);

            testCase.verifyEqual(actual,reshape(expected.',[],1),AbsTol=1e-12);
            testCase.verifySize(actual,[16 1]);
        end

        function rejectsNonnumericPredictedClassesWithNumericObservations(testCase)
            [X,labels] = exampleData();
            names = "class_"+string(labels);
            model = patworks.classification.PLSDA(NumComponents=1).fit(X,names);
            detector = patworks.outliers.StudentizedResiduals(model);

            testCase.verifyError(@() detector.fit(X,labels), ...
                'patworks:outliers:NumericResponsesRequired');
        end
    end
end

function [X,labels] = exampleData()
    X = [-3 -0.2;-2 0.4;-1 -0.3;0.3 0.1;1 0.5;2 -0.4;3 0.2;-1.5 0.6];
    labels = [-4;-4;-4;9;9;9;9;-4];
end
