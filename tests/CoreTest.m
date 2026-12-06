classdef CoreTest < matlab.unittest.TestCase
    methods (Test)
        function requiresFitting(testCase)
            step = patworks.preprocessing.RangeNormalizer();
            testCase.verifyError(@() step.transform([1 2 3]), 'patworks:estimator:NotFitted');
        end

        function preservesTemplateByValue(testCase)
            template = patworks.preprocessing.StandardScaler();
            fitted = template.fit([1 2;3 6]);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
        end

        function rejectsChangedFeatureCount(testCase)
            fitted = fit(patworks.preprocessing.StandardScaler(), [1 2;3 6]);
            testCase.verifyError(@() fitted.transform([1 2 3]), 'patworks:estimator:FeatureMismatch');
        end

        function rejectsTensor(testCase)
            testCase.verifyError(@() fit(patworks.preprocessing.StandardScaler(), ...
                ones(2,2,2)), 'patworks:arguments:InvalidMatrix');
        end

        function acceptsSinglePrecisionWithoutReshaping(testCase)
            [Y, fitted] = fitTransform(patworks.preprocessing.StandardScaler(), single([1;3]));
            testCase.verifySize(Y, [2 1]);
            testCase.verifyClass(Y, 'double');
            testCase.verifyEqual(fitted.NumFeaturesIn, 1, AbsTol=eps);
        end

        function usesPopulationDeviation(testCase)
            [Y, step] = fitTransform(patworks.preprocessing.StandardScaler(), [1 5;3 5]);
            testCase.verifyEqual(Y, [-1 0;1 0], AbsTol=1e-14);
            testCase.verifyEqual(step.inverseTransform(Y), [1 5;3 5], AbsTol=1e-14);
        end

        function transformsWithTrainingStatistics(testCase)
            fitted = fit(patworks.preprocessing.StandardScaler(), [1 2;3 6]);
            testCase.verifyEqual(fitted.transform([6 12]), [4 4], AbsTol=1e-14);
        end

        function refittingReplacesStatistics(testCase)
            step = fit(patworks.preprocessing.StandardScaler(), [1 2;3 6]);
            step = step.fit([10 20;14 28]);
            testCase.verifyEqual(step.transform([12 24]), [0 0], AbsTol=1e-14);
        end

        function pipelineFitsSequentially(testCase)
            pipeline = patworks.Pipeline({patworks.preprocessing.RangeNormalizer(), ...
                patworks.preprocessing.StandardScaler(WithStd=false)});
            [Y, pipeline] = pipeline.fitTransform([1 2 3;2 6 10]);
            testCase.verifyEqual(Y, zeros(2,3), AbsTol=1e-14);
            testCase.verifyEqual(pipeline.transform([2 4 6]), zeros(1,3), AbsTol=1e-14);
        end

        function pipelineRefitsSuppliedFittedStep(testCase)
            step = fit(patworks.preprocessing.StandardScaler(WithStd=false), [1 2;3 4]);
            pipeline = fit(patworks.Pipeline({step}), [10 20;14 28]);
            testCase.verifyEqual(pipeline.transform([12 24]), [0 0], AbsTol=1e-14);
        end

        function rejectsInvalidPipelineEntry(testCase)
            testCase.verifyError(@() patworks.Pipeline({42}), 'patworks:pipeline:InvalidStep');
        end

        function minMaxActsOnEachSpectrum(testCase)
            step = patworks.preprocessing.RangeNormalizer();
            testCase.verifyEqual(step.fitTransform([1 2 3;10 20 30]), ...
                [0 .5 1;0 .5 1], AbsTol=1e-14);
        end
    end
end
