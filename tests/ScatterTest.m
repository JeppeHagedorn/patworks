classdef ScatterTest < matlab.unittest.TestCase
    %ScatterTest - Verify scatter correction conventions and fitted state

    methods (Test)
        function snvUsesPopulationDeviation(testCase)
            X = [1 2 3; 3 5 7];
            model = patworks.preprocessing.SNV();

            Y = model.fitTransform(X);

            expected = repmat([-sqrt(1.5), 0, sqrt(1.5)], 2, 1);
            testCase.verifyEqual(Y, expected, AbsTol=1e-14);
        end

        function snvWarnsForFlatSpectra(testCase)
            model = patworks.preprocessing.SNV();
            model = model.fit([1 2 3]);

            testCase.verifyWarning(@() model.transform([4 4 4]), ...
                'patworks:preprocessing:FlatSpectrum');
        end

        function constantUpToRoundingCountsAsFlat(testCase)
            % Smoothing leaves a constant spectrum with noise in the last
            % digit; dividing by its spread returned values around 1.
            noisy = 0.1 * (1 + eps * mod(0:29, 2));
            shape = 1 + sin((1:30) / 4);
            snv = fit(patworks.preprocessing.SNV(), [shape; 2 * shape]);
            Z = testCase.verifyWarning(@() transform(snv, [noisy; shape]), ...
                'patworks:preprocessing:FlatSpectrum');
            testCase.verifyTrue(all(isnan(Z(1, :))));
            testCase.verifyEqual(Z(2, :), (shape - mean(shape)) / std(shape, 1), AbsTol=1e-13);
            subset = fit(patworks.preprocessing.SubsetSNV(Variables=3:20), shape);
            testCase.verifyError(@() transform(subset, noisy), 'patworks:preprocessing:ZeroNormalizationScale');
            centered = fit(patworks.preprocessing.CenteredVectorNormalizer(ZeroScale="zero"), shape);
            testCase.verifyEqual(transform(centered, noisy), zeros(1, 30));
        end

        function scatterCorrectionOfAFlatSpectrumWarnsAndGivesNaN(testCase)
            % As SNV: one dead spectrum does not stop the batch, and the
            % other rows keep their values.
            shape = 100 * (2 + cos((1:31) / 5));
            X = shape .* (1 + (1:6).' / 10) + (1:6).' .* sin((1:31) / 7);
            weights = ones(1, 31);
            weights([4 9]) = 0;
            masked = 3 * ones(1, 31);
            masked([4 9]) = [7 -2];   % varies only where the weight is zero
            flat = [ones(1, 31); zeros(1, 31); 0.1 * (1 + eps * mod(0:30, 2)); masked];
            for step = {patworks.preprocessing.MSC(Weights=weights), patworks.preprocessing.EMSC(Weights=weights)}
                fitted = fit(step{1}, X);
                Z = testCase.verifyWarning(@() transform(fitted, [X; flat]), ...
                    'patworks:preprocessing:FlatSpectrum');
                testCase.verifyTrue(all(isnan(Z(7:10, :)), 'all'));
                testCase.verifyEqual(Z(1:6, :), testCase.verifyWarningFree(@() transform(fitted, X)), ...
                    RelTol=1e-12);
                report = patworks.preprocessing.normalizationReport(fitted, [X(1, :); flat]);
                testCase.verifyEqual(report.Scans.NeedsReview, [false; true; true; true; true]);
                testCase.verifyEqual(report.Scans.Divisor(2:5), zeros(4, 1));
            end
        end

        function snvRejectsASingleVariable(testCase)
            % One variable has no spread: every output would be NaN.
            testCase.verifyError(@() fit(patworks.preprocessing.SNV(), [1; 2; 3]), ...
                'patworks:preprocessing:TooFewFeatures');
        end

        function rangeNormalizerRejectsASingleVariableAndWarnsWhenFlat(testCase)
            testCase.verifyError(@() fit(patworks.preprocessing.RangeNormalizer(), [1; 2; 3]), ...
                'patworks:preprocessing:TooFewFeatures');
            maximumOnly = fit(patworks.preprocessing.RangeNormalizer(UseMin=false), [1; 2; 3]);
            testCase.verifyEqual(transform(maximumOnly, [2; 4]), [1; 1], AbsTol=1e-15);
            fitted = fit(patworks.preprocessing.RangeNormalizer(), [1 2 3; 2 3 5]);
            testCase.verifyWarning(@() transform(fitted, [4 4 4]), 'patworks:preprocessing:FlatSpectrum');
        end

        function mscReusesTrainingReference(testCase)
            reference = [1 2 4 8];
            X = [reference; 3 * reference + 2];
            model = patworks.preprocessing.MSC();

            model = model.fit(X);
            Y = model.transform(5 * reference - 7);

            testCase.verifyEqual(model.ReferenceSpectrum, ...
                2 * reference + 1, AbsTol=1e-14);
            testCase.verifyEqual(Y, 2 * reference + 1, AbsTol=1e-12);
        end

        function mscUsesMedianWhenRequested(testCase)
            reference = [1 2 4 8];
            X = [reference; 2 * reference + 1; 10 * reference + 5];
            model = patworks.preprocessing.MSC( ...
                Method="median");

            model = model.fit(X);

            testCase.verifyEqual(model.ReferenceSpectrum, ...
                2 * reference + 1, AbsTol=1e-14);
        end

        function mscMatchesSquaredWeightObjective(testCase)
            model = patworks.preprocessing.MSC( ...
                Reference=[-1 0 1], Weights=[1 2 3]);

            Y = model.fitTransform([1 4 2]);

            testCase.verifyEqual(Y, [23/7 -15/7 31/21], AbsTol=1e-12);
        end

        function mscRejectsWrongReferenceWidth(testCase)
            model = patworks.preprocessing.MSC( ...
                Reference=[1 2]);

            testCase.verifyError(@() model.fit([1 2 3]), ...
                'patworks:preprocessing:ReferenceSize');
        end

        function mscRejectsWrongWeightWidth(testCase)
            model = patworks.preprocessing.MSC( ...
                Weights=[1 2]);

            testCase.verifyError(@() model.fit([1 2 3]), ...
                'patworks:preprocessing:WeightsSize');
        end

        function mscRejectsSingularReference(testCase)
            model = patworks.preprocessing.MSC( ...
                Reference=[1 1 1]);

            testCase.verifyError(@() model.fit([1 2 3]), ...
                'patworks:preprocessing:SingularReference');
        end

        function mscResolvesSmallFeaturesOnALargeBackground(testCase)
            features = [0 3 1 5 2 4];
            reference = 1 + 1e-9*features;
            calibration = 2 + features;
            msc = patworks.preprocessing.MSC( ...
                Reference=reference,Weights=[1 2 1 2 1 2]);
            fitted = testCase.verifyWarningFree(@() msc.fit(calibration));
            corrected = fitted.transform(3*calibration-7);
            testCase.verifyEqual((corrected-1)*1e9,features,AbsTol=2e-5);
        end

        function emscRemovesPolynomialAndInterference(testCase)
            axisValues = linspace(-1, 1, 8);
            reference = [1 4 2 3 7 6 4 9];
            interference = [0 1 0 -1 0 1 0 -1];
            X = 2 * reference + 1 + 3 * axisValues + ...
                4 * axisValues.^2 + 5 * interference;
            model = patworks.preprocessing.EMSC( ...
                Reference=reference, Interferences=interference, ...
                Weights=1:8);

            Y = model.fitTransform(X);

            testCase.verifyEqual(Y, reference, AbsTol=1e-11);
        end

        function emscHandlesRankDeficientDesign(testCase)
            model = patworks.preprocessing.EMSC( ...
                Reference=ones(1, 10));

            Y = model.fitTransform(1:10);

            testCase.verifyEqual(Y, ones(1, 10), AbsTol=1e-12);
        end

        function emscOrderZeroAgreesWithMsc(testCase)
            X = [1 3 2 5 8; 2 4 1 6 9; 1 2 5 7 11];
            msc = patworks.preprocessing.MSC( ...
                Method="median", Weights=[1 2 3 4 5]);
            emsc = patworks.preprocessing.EMSC( ...
                Method="median", Order=0, Weights=[1 2 3 4 5]);

            Ymsc = msc.fitTransform(X);
            Yemsc = emsc.fitTransform(X);

            testCase.verifyEqual(Yemsc, Ymsc, AbsTol=1e-11);
        end

        function emscRejectsWrongInterferenceWidth(testCase)
            model = patworks.preprocessing.EMSC( ...
                Interferences=[1 2]);

            testCase.verifyError(@() model.fit([1 2 3]), ...
                'patworks:preprocessing:InterferenceSize');
        end

        function fittedValuesDoNotMutateOriginal(testCase)
            original = patworks.preprocessing.MSC();

            fitted = original.fit([1 2 3]);

            testCase.verifyFalse(original.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyError(@() original.transform([1 2 3]), ...
                'patworks:estimator:NotFitted');
        end
    end
end
