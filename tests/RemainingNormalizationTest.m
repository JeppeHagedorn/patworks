classdef RemainingNormalizationTest < matlab.unittest.TestCase
    %RemainingNormalizationTest - Verify robust and band normalization

    methods (Test)
        function robustDefaultUsesInterpolatedLowerQuartile(testCase)
            model = patworks.preprocessing.RNV();

            actual = model.fitTransform(1:8);

            expected = ((1:8)-2.75)/(0.5+1e-10);
            testCase.verifyEqual(actual,expected,AbsTol=1e-12);
        end

        function robustPercentileUsesNumpyLinearConvention(testCase)
            model = patworks.preprocessing.RNV( ...
                Percentile=50,Epsilon=0);

            actual = model.fitTransform([0 2 10 12]);

            testCase.verifyEqual(actual,[-6 -4 4 6],AbsTol=1e-12);
        end

        function robustHundredthPercentileUsesAllValues(testCase)
            model = patworks.preprocessing.RNV( ...
                Percentile=100,Epsilon=0);

            actual = model.fitTransform([1 3 5]);

            expected = [-4 -2 0]/sqrt(8/3);
            testCase.verifyEqual(actual,expected,AbsTol=1e-12);
        end

        function robustMinimumPercentileWarnsForZeroSpread(testCase)
            model = patworks.preprocessing.RNV(Percentile=0);

            testCase.verifyWarning(@() model.fitTransform([1 2 3]), ...
                'patworks:preprocessing:ZeroRobustSpread');
        end

        function robustStatisticsComeFromEachTransformedRow(testCase)
            model = patworks.preprocessing.RNV(Epsilon=0);
            fitted = model.fit([1:8; 3:10]);

            actual = fitted.transform([11:18; 2*(1:8)]);

            expected = repmat(((1:8)-2.75)/0.5,2,1);
            testCase.verifyEqual(actual,expected,AbsTol=1e-12);
            testCase.verifyFalse(model.IsFitted);
        end

        function bandDefaultIsTheWholeSpectrum(testCase)
            actual = patworks.preprocessing.BandNormalizer().fitTransform([2 4 6 100]);
            testCase.verifyEqual(actual,[2 4 6 100]/28,AbsTol=1e-12);
            % End=-1 keeps the old band that stops before the last variable.
            old = patworks.preprocessing.BandNormalizer(End=-1).fitTransform([2 4 6 100]);
            testCase.verifyEqual(old,[0.5 1 1.5 25],AbsTol=1e-12);
        end

        function bandPositiveEndIsExclusive(testCase)
            model = patworks.preprocessing.BandNormalizer(Start=2,End=4);

            [actual,fitted] = model.fitTransform([2 4 6 100]);

            testCase.verifyEqual(actual,[2 4 6 100]/5,AbsTol=1e-12);
            testCase.verifyEqual(fitted.Indices,[2 3]);
        end

        function bandEndBeyondWidthIncludesTheLastVariable(testCase)
            model = patworks.preprocessing.BandNormalizer(End=4);

            actual = model.fitTransform([2 4 6]);

            testCase.verifyEqual(actual,[0.5 1 1.5],AbsTol=1e-12);
        end

        function suppliedAxisDefaultStartIsTheFirstVariable(testCase)
            % An omitted Start is the first variable, never the axis value 0.
            model = patworks.preprocessing.BandNormalizer( ...
                End=1,XAxis=[0 0.5 1 2]);

            [actual,fitted] = model.fitTransform([2 4 6 100]);

            testCase.verifyEmpty(fitted.Start);
            testCase.verifyEqual(fitted.StartIndex,1);
            testCase.verifyEqual(actual,[0.5 1 1.5 25],AbsTol=1e-12);
        end

        function areaUsesActualNonuniformCoordinates(testCase)
            model = patworks.preprocessing.BandNormalizer( ...
                Start=100,End=130,XAxis=[100 110 130 160], ...
                Aggregation="area");

            actual = model.fitTransform([2 4 6 100]);

            testCase.verifyEqual(actual,[2 4 6 100]/130,AbsTol=1e-12);
        end

        function baselineCorrectionOnlyChangesTheScalingFactor(testCase)
            % Default band is the whole spectrum: the linear baseline from 1 to 9
            % leaves [0 13/3 -10/3 0], whose mean is 0.25.
            actual = patworks.preprocessing.BandNormalizer(BaselineCorrection=true).fitTransform([1 8 3 9]);
            testCase.verifyEqual(actual,[1 8 3 9]/0.25,AbsTol=1e-12);
            % End=-1 (the old default band, first three variables): mean 2.
            old = patworks.preprocessing.BandNormalizer(BaselineCorrection=true,End=-1).fitTransform([1 8 3 9]);
            testCase.verifyEqual(old,[1 8 3 9]/2,AbsTol=1e-12);
        end

        function baselineInterpolationUsesPhysicalCoordinates(testCase)
            model = patworks.preprocessing.BandNormalizer( ...
                Start=0,End=3,XAxis=[0 1 3 4], ...
                Aggregation="area",BaselineCorrection=true);

            actual = model.fitTransform([2 10 8 100]);

            testCase.verifyEqual(actual,[2 10 8 100]/9,AbsTol=1e-12);
        end

        function bandAxisIntervalKeepsValuesInside(testCase)
            % Axis values select every variable in [105, 145]: 110 and 130.
            model = patworks.preprocessing.BandNormalizer( ...
                Start=105,End=145,XAxis=[100 110 130 160]);

            [actual,fitted] = model.fitTransform([2 4 6 100]);

            testCase.verifyEqual(fitted.Indices,[2 3]);
            testCase.verifyEqual(actual,[2 4 6 100]/5,AbsTol=1e-12);
        end

        function zeroBandFactorsWarnInsteadOfScaling(testCase)
            model = patworks.preprocessing.BandNormalizer(End=-1);

            testCase.verifyWarning(@() model.fitTransform([0 0 10]), ...
                'patworks:preprocessing:ZeroBandFactor');
        end

        function areaRequiresAnAxis(testCase)
            model = patworks.preprocessing.BandNormalizer(Aggregation="area");

            testCase.verifyError(@() model.fit([1 2 3]), ...
                'patworks:preprocessing:AreaRequiresAxis');
        end

        function rejectsAReversedExclusiveInterval(testCase)
            model = patworks.preprocessing.BandNormalizer(Start=3,End=2);

            testCase.verifyError(@() model.fit([1 2 3]), ...
                'patworks:preprocessing:InvalidBand');
        end

        function bandFactorsAreRecalculatedForFutureRows(testCase)
            model = patworks.preprocessing.BandNormalizer(End=-1);
            fitted = model.fit([2 4 6 100]);

            actual = fitted.transform([4 8 12 200]);

            testCase.verifyEqual(actual,[0.5 1 1.5 25],AbsTol=1e-12);
            testCase.verifyFalse(model.IsFitted);
        end
    end
end
