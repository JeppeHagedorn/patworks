classdef MetricsTest < matlab.unittest.TestCase
    %MetricsTest - Verify weighted regression and classification metrics

    properties (TestParameter)
        invalidWeights = struct('negative',[1;-1;1], ...
            'allZero',[0;0;0],'wrongCount',[1;2], ...
            'nonfinite',[1;Inf;1],'complex',[1;1i;1])
        textLabels = struct('strings',["A";"B";"A"], ...
            'cells',{{'A';'B';'A'}}, ...
            'categories',categorical(["A";"B";"A"]))
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function weightedMultiresponseErrorsUseDocumentedAveraging(testCase)
            truth = [1 2;3 4;5 8];
            prediction = truth+[1 4;2 0;3 -2];
            weights = [1;2;1];
            [rmse,details] = patworks.metrics.rmse( ...
                truth,prediction,SampleWeights=weights);
            testCase.verifyEqual(patworks.metrics.mse( ...
                truth,prediction,SampleWeights=weights),4.75,AbsTol=1e-14);
            testCase.verifyEqual(rmse,mean(sqrt([4.5 5])),AbsTol=1e-14);
            testCase.verifyEqual(details.PerOutput,sqrt([4.5 5]),AbsTol=1e-14);
            testCase.verifyEqual(patworks.metrics.mae( ...
                truth,prediction,SampleWeights=weights),1.75,AbsTol=1e-14);
            testCase.verifyEqual(details.TotalWeight,4,AbsTol=1e-14);
        end

        function vectorsIgnoreOrientationAndCalculateInDouble(testCase)
            value = patworks.metrics.rmse(single([1 3 5]),single([2;4;4]));
            testCase.verifyEqual(value,1,AbsTol=1e-14);
            testCase.verifyClass(value,'double');
        end

        function rmseAvoidsOverflowOfIntermediateSquaredErrors(testCase)
            value = patworks.metrics.rmse([0;0],[1e200;1e200]);
            testCase.verifyEqual(value,1e200,RelTol=5e-15,AbsTol=0);
        end

        function weightedR2UsesWeightedTargetMean(testCase)
            value = patworks.metrics.r2([1;3;5],[2;4;4], ...
                SampleWeights=[1;2;1]);
            testCase.verifyEqual(value,.5,AbsTol=1e-14);
        end

        function constantTargetsHaveFiniteExplicitConvention(testCase)
            [value,details] = patworks.metrics.r2( ...
                [1 5;2 5;3 5],[1 4;2 4;3 4]);
            testCase.verifyEqual(value,.5,AbsTol=1e-14);
            testCase.verifyEqual(details.PerOutput,[1 0],AbsTol=1e-14);
            testCase.verifyEqual(patworks.metrics.r2([5;5],[5;5]), ...
                1,AbsTol=1e-14);
        end

        function singleEffectiveSampleHasUndefinedR2(testCase)
            value = patworks.metrics.r2([1;2],[1;2],SampleWeights=[1;0]);
            testCase.verifyTrue(isnan(value));
        end

        function zeroWeightsExcludeRowsFromNumericErrors(testCase)
            value = patworks.metrics.mae([0;0;0],[0;100;0], ...
                SampleWeights=[1;0;1]);
            testCase.verifyEqual(value,0,AbsTol=1e-14);
        end

        function zeroWeightRowsCannotOverflowAnOtherwiseFiniteMetric(testCase)
            value = patworks.metrics.mse([0;-realmax;0],[0;realmax;0], ...
                SampleWeights=[1;0;1]);
            testCase.verifyEqual(value,0,AbsTol=1e-14);
        end

        function constantDetectionIsIndependentOfWeightedMeanRounding(testCase)
            value = patworks.metrics.r2(repmat(.1,3,1),zeros(3,1), ...
                SampleWeights=[1;2;4]);
            testCase.verifyEqual(value,0,AbsTol=1e-14);
        end

        function matrixOrientationPreservesOneRowMultipleResponses(testCase)
            [value,details] = patworks.metrics.rmse([0 0],[1 3], ...
                VectorAsSamples=false);
            testCase.verifyEqual(value,2,AbsTol=1e-14);
            testCase.verifyEqual(details.PerOutput,[1 3],AbsTol=1e-14);
            testCase.verifyEqual(details.SampleCount,1);
            testCase.verifyTrue(isnan(patworks.metrics.r2([1 2],[1 2], ...
                VectorAsSamples=false)));
        end

        function rejectsInvalidWeights(testCase,invalidWeights)
            testCase.verifyError(@() patworks.metrics.rmse( ...
                [1;2;3],[1;2;3],SampleWeights=invalidWeights), ...
                'patworks:metrics:InvalidWeights');
        end

        function rejectsNonfiniteAndMisalignedRegressionResponses(testCase)
            testCase.verifyError(@() patworks.metrics.rmse([1;NaN],[1;2]), ...
                'patworks:metrics:InvalidResponses');
            testCase.verifyError(@() patworks.metrics.rmse('abc',[1;2;3]), ...
                'patworks:metrics:InvalidResponses');
            testCase.verifyError(@() patworks.metrics.mae(ones(3,2),ones(3,1)), ...
                'patworks:metrics:PredictionSize');
        end

        function caseInsensitiveMetricDefinitionsHaveCorrectDirections(testCase)
            errorMetric = patworks.metrics.definition('RMSE');
            classMetric = patworks.metrics.definition('BALANCEDACCURACY');
            testCase.verifyEqual(errorMetric.Direction,"minimize");
            testCase.verifyEqual(classMetric.Name,"balancedAccuracy");
            testCase.verifyEqual(classMetric.Direction,"maximize");
            testCase.verifyEqual(classMetric.Task,"classification");
            testCase.verifyError(@() patworks.metrics.definition('notAMetric'), ...
                'patworks:metrics:UnknownMetric');
        end

        function acceptsAllSupportedTextLabelFamilies(testCase,textLabels)
            value = patworks.metrics.accuracy(textLabels,["A";"A";"A"]);
            testCase.verifyEqual(value,2/3,AbsTol=1e-14);
        end

        function weightedConfusionRespectsExplicitOrder(testCase)
            truth = ["A";"A";"B";"B"];
            prediction = ["A";"B";"B";"A"];
            [counts,classes] = patworks.metrics.confusionMatrix( ...
                truth,prediction,SampleWeights=[1;3;2;0], ...
                ClassOrder=["B";"A";"C"]);
            testCase.verifyEqual(counts,[2 0 0;3 1 0;0 0 0],AbsTol=1e-14);
            testCase.verifyEqual(classes,["B";"A";"C"]);
        end

        function weightedClassificationScoresDifferWhenClassesImbalanced(testCase)
            truth = ["A";"A";"B";"B"];
            prediction = ["A";"B";"B";"A"];
            weights = [1;3;2;0];
            testCase.verifyEqual(patworks.metrics.accuracy( ...
                truth,prediction,SampleWeights=weights),.5,AbsTol=1e-14);
            [value,details] = patworks.metrics.balancedAccuracy( ...
                truth,prediction,SampleWeights=weights, ...
                ClassOrder=["B";"A";"unused"]);
            testCase.verifyEqual(value,.625,AbsTol=1e-14);
            testCase.verifyEqual(details.ClassRecall(1:2),[1;.25],AbsTol=1e-14);
            testCase.verifyTrue(isnan(details.ClassRecall(3)));
            testCase.verifyEqual(details.PositiveWeightCount,3);
        end

        function predictedOnlyClassesDoNotAddBalancedAccuracyDenominator(testCase)
            [value,details] = patworks.metrics.balancedAccuracy( ...
                ["A";"B"],["A";"C"]);
            testCase.verifyEqual(value,.5,AbsTol=1e-14);
            testCase.verifyEqual(details.ClassOrder,["A";"B";"C"]);
        end

        function numericLogicalLabelsRetainTheirClassInConfusionOutput(testCase)
            [counts,classes] = patworks.metrics.confusionMatrix( ...
                uint64([2;7;7]),uint64([2;2;7]));
            testCase.verifyEqual(counts,[1 0;1 1],AbsTol=1e-14);
            testCase.verifyClass(classes,'uint64');
            testCase.verifyEqual(patworks.metrics.accuracy( ...
                [true;false],[true;true]),.5,AbsTol=1e-14);
        end

        function explicitClassOrderRejectsUnknownOrDuplicateLabels(testCase)
            testCase.verifyError(@() patworks.metrics.confusionMatrix( ...
                ["A";"B"],["A";"C"],ClassOrder=["A";"B"]), ...
                'patworks:metrics:UnknownClass');
            testCase.verifyError(@() patworks.metrics.confusionMatrix( ...
                ["A";"B"],["A";"B"],ClassOrder=["A";"B";"A"]), ...
                'patworks:metrics:ClassOrder');
        end

        function rejectsInvalidLabelsAndRegressionClassOrder(testCase)
            testCase.verifyError(@() patworks.metrics.accuracy( ...
                [1;NaN],[1;2]),'patworks:metrics:InvalidLabels');
            testCase.verifyError(@() patworks.metrics.accuracy( ...
                [1;2],["1";"2"]),'patworks:metrics:InvalidLabels');
            testCase.verifyError(@() patworks.metrics.evaluate( ...
                [1;2],[1;2],ClassOrder=[1;2]),'patworks:metrics:ClassOrder');
        end
    end
end
