classdef AxisAndBugFixesTest < matlab.unittest.TestCase
    %AxisAndBugFixesTest - Regression tests for the axis and review bug fixes
    %   Axis-unit positions (inclusive value intervals on ascending and
    %   descending axes, OutsideAxis), scale-aware zero guards, datasets,
    %   transfer (TOP, PDS, DS), augmentation, feature selection, outliers,
    %   DOE and plotting fixes.

    methods (Test)
        % ------------------------------------------- axis-unit positions (M5)
        function rangeSelectsTheSameVariablesOnADescendingAxis(testCase)
            ascending = 1000:10:1190;
            descending = fliplr(ascending);
            X = reshape(1:60, 3, 20);
            up = fit(patworks.preprocessing.RangeSelector(Start=1050, End=1120, XAxis=ascending), X);
            down = fit(patworks.preprocessing.RangeSelector(Start=1050, End=1120, XAxis=descending), X);
            swapped = fit(patworks.preprocessing.RangeSelector(Start=1120, End=1050, XAxis=descending), X);
            testCase.verifyEqual(getSupport(up, Indices=true), 6:13);
            % 1120 is variable 8 and 1050 variable 15 on the descending axis.
            testCase.verifyEqual(getSupport(down, Indices=true), 8:15);
            testCase.verifyEqual(getSupport(swapped, Indices=true), 8:15);
            testCase.verifyEqual(sort(descending(getSupport(down, Indices=true))), ...
                ascending(getSupport(up, Indices=true)));
        end

        function bandAreaIsPositiveOnADescendingAxis(testCase)
            axisDown = 1190:-10:1000;
            X = 1 + rand(RandStream("twister", Seed=1), 4, 20);
            step = patworks.preprocessing.BandNormalizer(Start=1040, End=1100, ...
                XAxis=axisDown, Aggregation="area");
            [Y, fitted] = fitTransform(step, X);
            idx = fitted.Indices;
            testCase.verifyEqual(idx, 10:16);
            bandArea = trapz(fliplr(axisDown(idx)), fliplr(X(:, idx)), 2);
            testCase.verifyGreaterThan(bandArea, 0);
            testCase.verifyEqual(Y, X ./ bandArea, AbsTol=1e-12);
        end

        function baselinesAcceptEitherOrderOnADescendingAxis(testCase)
            axisDown = [40 30 20 10];
            constant = fit(patworks.preprocessing.ConstantBaseline(Start=10, End=20, ...
                XAxis=axisDown), [1 2 3 4]);
            testCase.verifyEqual(constant.Indices, [3 4]);
            reference = fit(patworks.preprocessing.ReferenceBaseline(Reference=ones(1, 4), ...
                ScaleReference=true, Start=10, End=30, XAxis=axisDown), [1 2 3 4]);
            testCase.verifyEqual(reference.ScalingIndices, 2:4);
        end

        function emptyAxisIntervalErrors(testCase)
            step = patworks.preprocessing.RangeSelector(Start=1001, End=1009, XAxis=1000:10:1050);
            testCase.verifyError(@() fit(step, ones(2, 6)), 'patworks:selection:InvalidRange');
        end

        % --------------------------------------------- outside the axis (M6)
        function positionsOutsideTheAxisError(testCase)
            ax = 400:2:500;
            X = 1 + rand(RandStream("twister", Seed=2), 3, numel(ax));
            testCase.verifyError(@() fit(patworks.preprocessing.PeakNormalizer(Point=300, XAxis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.RangeSelector(Start=300, End=450, XAxis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.BandNormalizer(Start=450, End=600, XAxis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.ConstantBaseline(Start=390, End=410, XAxis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.ReferenceBaseline(Reference=ones(1, numel(ax)), ...
                ScaleReference=true, Start=410, End=-1, XAxis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            d = patworks.SpectralData(X, Axis=ax);
            testCase.verifyError(@() fit(patworks.preprocessing.PeakNormalizer(Point=30), d), ...
                'patworks:preprocessing:OutsideAxis');
        end

        function positionsWithinHalfAStepOfTheEndsAreAccepted(testCase)
            ax = 400:2:500;
            X = 1 + rand(RandStream("twister", Seed=3), 3, numel(ax));
            peak = fit(patworks.preprocessing.PeakNormalizer(Point=399, XAxis=ax), X);
            testCase.verifyEqual(peak.PointIndex, 1);
            selector = fit(patworks.preprocessing.RangeSelector(Start=480, End=501, XAxis=ax), X);
            testCase.verifyEqual(getSupport(selector, Indices=true), 41:51);
            testCase.verifyError(@() fit(patworks.preprocessing.PeakNormalizer(Point=398.5, XAxis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
        end

        % ------------------------------------------------ zero guards (m2)
        function smallScaleDataIsNormalizedNotSkipped(testCase)
            X = 1e-6 * (1 + rand(RandStream("twister", Seed=4), 3, 10));
            band = patworks.preprocessing.BandNormalizer(Start=2, End=6);
            Y = testCase.verifyWarningFree(@() fitTransform(band, X));
            testCase.verifyEqual(Y, X ./ mean(X(:, 2:5), 2), RelTol=1e-12);
            reference = 1e-6 * (1:10);
            step = patworks.preprocessing.ReferenceBaseline(Reference=reference, ScaleReference=true);
            Z = fitTransform(step, [3*reference; 5*reference]);
            testCase.verifyEqual(Z, zeros(2, 10), AbsTol=1e-18);
        end

        function zeroPeakLeavesTheSpectrumUnscaled(testCase)
            X = [1 0 3; 2 4 6];
            step = patworks.preprocessing.PeakNormalizer(Point=2);
            fitted = fit(step, X);
            Y = testCase.verifyWarning(@() transform(fitted, X), 'patworks:scale:ZeroPeakFactor');
            testCase.verifyEqual(Y, [1 0 3; 0.5 1 1.5], AbsTol=1e-14);
            testCase.verifyTrue(all(isfinite(Y), 'all'));
        end
    end
end
