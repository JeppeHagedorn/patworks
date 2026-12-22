classdef ScalingTest < matlab.unittest.TestCase
    %ScalingTest - Verify row normalization and learned population scaling

    properties (TestParameter)
        normCase = struct( ...
            'L1', struct('order', 1, 'expected', [-3/7 4/7 0]), ...
            'L2', struct('order', 2, 'expected', [-3/5 4/5 0]), ...
            'L3', struct('order', 3, ...
                'expected', [-3 4 0] / 91^(1/3)));
    end

    methods (Test)
        function paretoUsesPopulationDeviation(testCase)
            X = [1 2; 3 6];
            model = patworks.preprocessing.ParetoScaler();

            [Y, model] = model.fitTransform(X);

            testCase.verifyEqual(model.Mean, [2 4], AbsTol=1e-14);
            testCase.verifyEqual(model.Scale, [1 sqrt(2)], AbsTol=1e-14);
            testCase.verifyEqual(Y, [-1 -sqrt(2); 1 sqrt(2)], AbsTol=1e-14);
        end

        function paretoKeepsTrainingStatisticsForNewData(testCase)
            model = patworks.preprocessing.ParetoScaler(P=1);
            model = model.fit([1 2; 3 6]);

            Y = model.transform([5 10]);

            testCase.verifyEqual(Y, [3 3], AbsTol=1e-14);
        end

        function paretoCanDisableCentering(testCase)
            model = patworks.preprocessing.ParetoScaler(P=1, WithMean=false);

            Y = model.fitTransform([1 2; 3 6]);

            testCase.verifyEqual(Y, [1 1; 3 3], AbsTol=1e-14);
        end

        function paretoPowerZeroMeansCentering(testCase)
            model = patworks.preprocessing.ParetoScaler(P=0);

            Y = model.fitTransform([1 2; 3 6]);

            testCase.verifyEqual(Y, [-1 -2; 1 2], AbsTol=1e-14);
        end

        function paretoInvertsTransformation(testCase)
            X = [1 2; 3 6; 4 8];
            model = patworks.preprocessing.ParetoScaler(P=0.3);

            [Y, model] = model.fitTransform(X);
            restored = model.inverseTransform(Y);

            testCase.verifyEqual(restored, X, AbsTol=1e-13);
        end

        function paretoWarnsForConstantFeatures(testCase)
            model = patworks.preprocessing.ParetoScaler();

            testCase.verifyWarning(@() model.fit([1 2; 1 4]), ...
                'patworks:preprocessing:ConstantFeatures');
        end

        function paretoInverseRequiresFit(testCase)
            model = patworks.preprocessing.ParetoScaler();

            testCase.verifyError(@() model.inverseTransform([1 2]), ...
                'patworks:estimator:NotFitted');
        end

        function paretoInverseChecksWidth(testCase)
            model = patworks.preprocessing.ParetoScaler();
            model = model.fit([1 2; 3 6]);

            testCase.verifyError(@() model.inverseTransform([1 2 3]), ...
                'patworks:estimator:FeatureMismatch');
        end

        function normUsesRequestedOrder(testCase, normCase)
            model = patworks.preprocessing.VectorNormalizer(LNorm=normCase.order);

            Y = model.fitTransform([-3 4 0]);

            testCase.verifyEqual(Y, normCase.expected, AbsTol=1e-14);
        end

        function highNormOrderKeepsOrdinaryIntensities(testCase)
            % 4e4^100 overflows and 4e-5^100 vanishes. The L100 norm of
            % [3 4] is 4*(1 + 0.75^100)^(1/100), i.e. 4 to 14 digits.
            model = patworks.preprocessing.VectorNormalizer(LNorm=100);
            Y = model.fitTransform([3 4] .* [1e4; 1; 1e-5]);
            testCase.verifyEqual(Y, repmat([0.75 1], 3, 1), AbsTol=1e-13);
        end

        function normLeavesZeroRowsUndefined(testCase)
            model = patworks.preprocessing.VectorNormalizer();

            Y = model.fitTransform([0 0 0]);

            testCase.verifyTrue(all(isnan(Y)));
        end

        function pointUsesOneBasedIndex(testCase)
            model = patworks.preprocessing.PeakNormalizer(Point=2);

            Y = model.fitTransform([2 4 8; 3 6 12]);

            testCase.verifyEqual(Y, [0.5 1 2; 0.5 1 2], AbsTol=1e-14);
        end

        function pointDefaultsToFirstColumn(testCase)
            model = patworks.preprocessing.PeakNormalizer();

            Y = model.fitTransform([2 4 8]);

            testCase.verifyEqual(Y, [1 2 4], AbsTol=1e-14);
        end

        function pointUsesNearestAxisCoordinate(testCase)
            model = patworks.preprocessing.PeakNormalizer( ...
                Point=110.5, Axis=[100 110 130]);

            [Y, model] = model.fitTransform([2 4 8]);

            testCase.verifyEqual(model.PointIndex, 2);
            testCase.verifyEqual(Y, [0.5 1 2], AbsTol=1e-14);
        end

        function pointBreaksAxisTiesAtFirstEntry(testCase)
            model = patworks.preprocessing.PeakNormalizer( ...
                Point=105, Axis=[100 110 130]);

            model = model.fit([2 4 8]);

            testCase.verifyEqual(model.PointIndex, 1);
        end

        function pointRejectsIndexBeyondWidth(testCase)
            model = patworks.preprocessing.PeakNormalizer(Point=4);

            testCase.verifyError(@() model.fit([1 2 3]), ...
                'patworks:preprocessing:PointOutOfRange');
        end

        function pointRejectsWrongAxisWidth(testCase)
            model = patworks.preprocessing.PeakNormalizer(Axis=[100 110]);

            testCase.verifyError(@() model.fit([1 2 3]), ...
                'patworks:preprocessing:AxisSize');
        end
    end
end
