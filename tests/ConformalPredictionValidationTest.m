classdef ConformalPredictionValidationTest < matlab.unittest.TestCase
    %ConformalPredictionValidationTest - Reject broken point-model outputs
    properties (TestParameter)
        invalidMode = struct('complex',"complex",'text',"text", ...
            'logical',"logical",'wrongRows',"rows",'wrongTargets',"targets", ...
            'extraDimension',"pages",'nan',"nan",'inf',"inf")
        validNumericMode = struct('integer',"uint8",'single',"single")
    end
    methods (TestClassSetup)
        function addPaths(testCase)
            testFolder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(testFolder)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testFolder));
        end
    end
    methods (Test)
        function calibrationRejectsInvalidPointPredictions(testCase,invalidMode)
            estimator = conformaltest.BadPredictor(Mode=invalidMode);
            wrapper = patworks.regression.SplitConformalRegressor(estimator);
            testCase.verifyError(@() wrapper.fitCalibration( ...
                zeros(4,2),zeros(4,1),ones(5,2),ones(5,1)), ...
                'patworks:regression:ConformalPrediction');
        end
        function publicPredictionRejectsInvalidPointPredictions(testCase,invalidMode)
            estimator = conformaltest.BadPredictor(Mode=invalidMode,FailureThreshold=50);
            wrapper = patworks.regression.SplitConformalRegressor(estimator);
            fitted = wrapper.fitCalibration(zeros(4,2),zeros(4,1),ones(5,2),ones(5,1));
            testCase.verifyError(@() fitted.predict(ones(3,2)*100), ...
                'patworks:regression:ConformalPrediction');
        end
        function finiteInputOverflowCannotProduceNanIntervalEndpoints(testCase)
            estimator = conformaltest.BadPredictor(Mode="overflow",FailureThreshold=50);
            wrapper = patworks.regression.SplitConformalRegressor(estimator,Coverage=.99);
            fitted = wrapper.fitCalibration(zeros(4,2),zeros(4,1),ones(5,2),ones(5,1));
            testCase.verifyError(@() fitted.predictInterval(realmax*ones(2,2)), ...
                'patworks:regression:ConformalPrediction');
        end
        function validNumericPredictionsUseDoubleResidualArithmetic(testCase,validNumericMode)
            estimator = conformaltest.BadPredictor(Mode=validNumericMode);
            wrapper = patworks.regression.SplitConformalRegressor(estimator,Coverage=.8);
            responses = 1+[.1;.2;.4;.8;1.6];
            fitted = wrapper.fitCalibration(zeros(4,2),zeros(4,1),ones(5,2),responses);
            [lower,upper,prediction] = fitted.predictInterval(ones(3,2));
            testCase.verifyClass(prediction,'double');
            testCase.verifyEqual(lower,prediction-1.6,AbsTol=1e-13);
            testCase.verifyEqual(upper,prediction+1.6,AbsTol=1e-13);
        end
    end
end
