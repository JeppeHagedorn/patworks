classdef FiltersTest < matlab.unittest.TestCase
    %FiltersTest - Verify spectral filtering and baseline correction

    methods (Test)
        function defaultDerivativeUsesNearestEdges(testCase)
            transformer = patworks.preprocessing.SavGol(Derivative=1);
            actual = fitTransform(transformer, [0 1 4 9 16]);
            testCase.verifyEqual(actual, [0.5 2 4 6 3.5], AbsTol=1e-12);
        end

        function mirroredDerivativeHasZeroBoundarySlope(testCase)
            transformer = patworks.preprocessing.SavGol(Derivative=1, PaddingMode="mirror");
            actual = fitTransform(transformer, [0 1 4 9 16]);
            testCase.verifyEqual(actual, [0 2 4 6 0], AbsTol=1e-12);
        end

        function derivativeAtAMirroredEndIsExactlyZero(testCase)
            % An odd derivative vanishes where the padding reflects the
            % spectrum. As rounding noise (1e-17) it would become a
            % predictor of unit variance after autoscaling.
            X = 1 + sin((1:20).' * (1:23) / 7);
            filters = {patworks.preprocessing.SavGol(Window=5, PolyOrder=3, Derivative=1, PaddingMode="mirror"), ...
                patworks.preprocessing.SavGol(Window=9, PolyOrder=4, Derivative=3, PaddingMode="mirror"), ...
                patworks.preprocessing.NorrisWilliamsDerivative(Window=5, GapSize=5, PaddingMode="mirror")};
            for k = 1:numel(filters)
                D = fitTransform(filters{k}, X);
                testCase.verifyEqual(D(:, [1 end]), zeros(20, 2));
                testCase.verifyGreaterThan(min(max(abs(D(:, 2:end-1)))), 1e-6);
                scaler = fit(patworks.preprocessing.StandardScaler(), D);
                testCase.verifyEqual(scaler.Scale([1 end]), [1 1]);
            end
            % Even kernels evaluate half a channel to the right, so "reflect"
            % mirrors about the evaluation point of the last channel only.
            D = fitTransform(patworks.preprocessing.NorrisWilliamsDerivative( ...
                Window=4, GapSize=5, PaddingMode="reflect"), X);
            testCase.verifyEqual(D(:, end), zeros(20, 1));
            testCase.verifyGreaterThan(max(abs(D(:, 1))), 1e-6);
        end

        function derivativeOfAConstantSpectrumIsExactlyZero(testCase)
            % Also when smoothing has left rounding noise on the constant.
            noisy = 0.1 * (1 + eps * mod(0:22, 2));
            X = [repmat([0.1; pi; 1e5], 1, 23); noisy; cos(1:23)];
            constant = 1:4;
            for mode = ["interp" "mirror" "nearest" "wrap"]
                for d = 1:2
                    D = fitTransform(patworks.preprocessing.SavGol( ...
                        Window=9, PolyOrder=3, Derivative=d, PaddingMode=mode), X);
                    testCase.verifyEqual(D(constant, :), zeros(4, 23));
                    testCase.verifyGreaterThan(max(abs(D(5, :))), 0.01);
                end
            end
            D = fitTransform(patworks.preprocessing.NorrisWilliamsDerivative( ...
                Window=5, GapSize=5, Derivative=2), X);
            testCase.verifyEqual(D(constant, :), zeros(4, 23));
            D = fitTransform(patworks.preprocessing.SIMCADerivative(Window=9), X);
            testCase.verifyEqual(D(constant, :), zeros(4, 15));
            % Zero padding puts a step at both ends of a constant.
            D = fitTransform(patworks.preprocessing.SavGol(Window=5, PolyOrder=2, ...
                Derivative=1, PaddingMode="constant"), ones(1, 11));
            testCase.verifyEqual(D([1 6 11]), [0.3 0 -0.3], AbsTol=1e-14);
        end

        function wrappedDerivativeUsesOppositeEdge(testCase)
            transformer = patworks.preprocessing.SavGol(Derivative=1, PaddingMode="wrap");
            actual = fitTransform(transformer, [0 1 4 9 16]);
            testCase.verifyEqual(actual, [-7.5 2 4 6 -4.5], AbsTol=1e-12);
        end

        function constantDerivativeUsesZeroPadding(testCase)
            transformer = patworks.preprocessing.SavGol(Derivative=1, PaddingMode="constant");
            actual = fitTransform(transformer, [0 1 4 9 16]);
            testCase.verifyEqual(actual, [0.5 2 4 6 -4.5], AbsTol=1e-12);
        end

        function interpolatedDerivativePreservesPolynomial(testCase)
            transformer = patworks.preprocessing.SavGol( ...
                Window=5, PolyOrder=2, Derivative=1, PaddingMode="interp");
            actual = fitTransform(transformer, (0:8).^2);
            testCase.verifyEqual(actual, 2*(0:8), AbsTol=1e-11);
        end

        function secondDerivativePreservesPolynomial(testCase)
            transformer = patworks.preprocessing.SavGol( ...
                Window=5, PolyOrder=2, Derivative=2, PaddingMode="interp");
            actual = fitTransform(transformer, (0:8).^2);
            testCase.verifyEqual(actual, 2*ones(1,9), AbsTol=1e-11);
        end

        function derivativeAboveDegreeIsZero(testCase)
            transformer = patworks.preprocessing.SavGol(Derivative=2);
            actual = fitTransform(transformer, [0 1 4 9]);
            testCase.verifyEqual(actual, zeros(1,4), AbsTol=1e-12);
        end

        function evenDerivativeUsesHalfSamplePolynomial(testCase)
            transformer = patworks.preprocessing.SavGol(Window=4, Derivative=1);
            actual = fitTransform(transformer, 0:4);
            testCase.verifyEqual(actual, [0.7 1 1 0.7 0.3], AbsTol=1e-12);
        end

        function interpolatedDerivativeRejectsShortSpectrum(testCase)
            transformer = patworks.preprocessing.SavGol( ...
                Window=5, Derivative=1, PaddingMode="interp");
            fitted = fit(transformer, [1 2 3]);
            testCase.verifyError(@() transform(fitted, [1 2 3]), ...
                'patworks:preprocessing:WindowTooLong');
        end

        function smoothingUsesNearestEdges(testCase)
            transformer = patworks.preprocessing.SavGol();
            actual = fitTransform(transformer, [0 1 4 9 16]);
            testCase.verifyEqual(actual, [1 5 14 29 41]/3, AbsTol=1e-12);
        end

        function interpolatedSmoothingPreservesPolynomial(testCase)
            transformer = patworks.preprocessing.SavGol( ...
                Window=5, PolyOrder=2, PaddingMode="interp");
            actual = fitTransform(transformer, (0:8).^2);
            testCase.verifyEqual(actual, (0:8).^2, AbsTol=1e-11);
        end

        function shortSmoothingFallsBackToNearest(testCase)
            transformer = patworks.preprocessing.SavGol( ...
                Window=5, PolyOrder=1, PaddingMode="interp");
            actual = fitTransform(transformer, [1 2]);
            testCase.verifyEqual(actual, [1.4 1.6], AbsTol=1e-12);
        end

        function smoothingRejectsEvenWindow(testCase)
            testCase.verifyError(@() patworks.preprocessing.SavGol( ...
                Window=4), 'patworks:preprocessing:InvalidWindowLength');
        end

        function sparseWhittakerMatchesClosedForm(testCase)
            transformer = patworks.preprocessing.WhittakerFilter( ...
                Lambda=1, Solver="sparse");
            actual = fitTransform(transformer, [0 1 0]);
            testCase.verifyEqual(actual, [2 3 2]/7, AbsTol=1e-12);
        end

        function bandedWhittakerMatchesClosedFormOnThreePoints(testCase)
            % (I + D'*D) \ x with D = [1 -2 1] (Eilers 2003). Up to 0.20 the
            % banded solver used 5 at (2,2) here (an upstream special case)
            % and returned [0.2 0.3 0.2].
            transformer = patworks.preprocessing.WhittakerFilter(Lambda=1);
            actual = fitTransform(transformer, [0 1 0]);
            testCase.verifyEqual(actual, [2 3 2]/7, AbsTol=1e-12);
        end

        function whittakerPreservesLinearSpectrum(testCase)
            transformer = patworks.preprocessing.WhittakerFilter();
            spectrum = 4+2*(0:19);
            actual = fitTransform(transformer, spectrum);
            testCase.verifyEqual(actual, spectrum, AbsTol=1e-8);
        end

        function whittakerWeightsIgnoreMissingObservation(testCase)
            transformer = patworks.preprocessing.WhittakerFilter( ...
                Lambda=1, Weights=[1 1 0 1 1]);
            actual = fitTransform(transformer, [0 1 999 3 4]);
            testCase.verifyEqual(actual, 0:4, AbsTol=1e-12);
        end

        function whittakerRejectsWrongWeightCount(testCase)
            transformer = patworks.preprocessing.WhittakerFilter(Weights=[1 1]);
            testCase.verifyError(@() fit(transformer, [1 2 3]), ...
                'patworks:preprocessing:InvalidWeights');
        end

        function airPlsZeroSpectrumIsZero(testCase)
            transformer = patworks.preprocessing.AirPLS();
            actual = fitTransform(transformer, zeros(2, 12));
            testCase.verifyEqual(actual, zeros(2, 12), AbsTol=1e-12);
        end

        function airPlsDoesNotLearnFromTheFittedSpectra(testCase)
            % Since 1.0 nothing is learned from the spectra: every one
            % starts from unit weights.
            transformer = patworks.preprocessing.AirPLS(Lambda=1, MaxIterations=1);
            fittedFirst = fit(transformer, [0 1 0]);
            fittedOther = fit(transformer, [12 2 5; 1 1 1]);
            testCase.verifyEmpty(fittedFirst.InitialWeights_);
            testCase.verifyEqual(transform(fittedOther, [0 1 0]), ...
                transform(fittedFirst, [0 1 0]), AbsTol=1e-12);
        end

        function airPlsOneIterationIsTheUnitWeightWhittakerFit(testCase)
            % One iteration from unit weights: baseline (I + D'D) \ x =
            % [2 3 2]/7 for x = [0 1 0]. MaxIterationsAfterWarmStart has no
            % effect since 1.0 (up to 0.20 transform warm-started and
            % returned [0 1 0]).
            transformer = patworks.preprocessing.AirPLS( ...
                Lambda=1, MaxIterations=1, MaxIterationsAfterWarmStart=20);
            actual = transform(fit(transformer, [0 1 0]), [0 1 0]);
            testCase.verifyEqual(actual, [0 1 0] - [2 3 2]/7, AbsTol=1e-12);
        end
    end
end
