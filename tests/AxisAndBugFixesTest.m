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
        % --------------------------------------------------------- datasets
        function irisAxisIsOneBased(testCase)
            d = patworks.datasets.load("iris");
            testCase.verifyEqual(d.Axis, 1:4);
            s = patworks.datasets.loadStudy("iris");
            testCase.verifyEqual(s.XAxis, 1:4);
            % Point=1 is the first feature (index semantics on a 1:p axis).
            fitted = fit(patworks.preprocessing.PeakNormalizer(Point=1), d);
            testCase.verifyEqual(fitted.PointIndex, 1);
        end

        function tabletsTransferRowsRepeatCalibrationRows(testCase)
            % Documented in load help and docs/DATA.md: exact duplicates.
            d = patworks.datasets.load("tablets");
            cal = d.role("calibration");
            transfer1 = d.role("transfer").where("Instrument", 1);
            testCase.verifyEqual(transfer1.X, cal.X(156:195, :));
            testCase.verifyEqual(transfer1.Samples.SampleID, cal.Samples.SampleID(156:195));
        end

        % --------------------------------------------------------- transfer
        function topDefaultRemovesTheMeanInstrumentDifference(testCase)
            stream = RandStream("twister", Seed=5);
            primary = rand(stream, 8, 30);
            secondary = 0.9*primary + 0.05 + 0.01*rand(stream, 8, 30);
            fitted = fit(patworks.adaptation.TransferOrthogonalProjection(), secondary, ...
                Metadata=struct('XSource', primary));
            direction = mean(primary, 1) - mean(secondary, 1);
            direction = direction.' / norm(direction);
            testCase.verifySize(fitted.Loadings, [30 1]);
            testCase.verifyEqual(abs(fitted.Loadings.' * direction), 1, AbsTol=1e-12);
            gap = transform(fitted, mean(primary, 1)) - transform(fitted, mean(secondary, 1));
            testCase.verifyLessThan(norm(gap), 1e-12);
            testCase.verifyError(@() fit(patworks.adaptation.TransferOrthogonalProjection( ...
                NumComponents=2), secondary, Metadata=struct('XSource', primary)), ...
                'patworks:adaptation:TooManyComponents');
            % The per-sample-difference version is still available.
            differences = fit(patworks.adaptation.TransferOrthogonalProjection( ...
                Basis="differences"), secondary, Metadata=struct('XSource', primary));
            testCase.verifySize(differences.Loadings, [30 2]);
        end

        function pdsWarnsOncePerFitForUnstableWindows(testCase)
            % Three standards with centring support at most two components,
            % so every window is rank deficient for NumComponents=3. With the
            % warning as an error, the first warning raised is the one seen.
            stream = RandStream("twister", Seed=6);
            primary = rand(stream, 3, 12);
            secondary = primary + 0.01*rand(stream, 3, 12);
            state = warning('error', 'patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(state));
            template = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=3, NumComponents=3);
            message = "";
            try
                fit(template, secondary, Metadata=struct('XSource', primary));
            catch err
                message = string(err.message);
            end
            testCase.verifySubstring(message, "12 of 12 local PDS windows");
        end
        % ------------------------------------------------------ augmentation
        function indexShiftPadsOnlyTheVacatedEnd(testCase)
            row = patworks.augmentation.internal.indexShiftRow([0 1 0 2 0], 2, "constant", 7);
            testCase.verifyEqual(row, [7 7 0 1 0]);
            row = patworks.augmentation.internal.indexShiftRow([0 1 0 2 0], -1, "constant", 7);
            testCase.verifyEqual(row, [1 0 2 0 7]);
            for mode = ["linear", "zeros", "constant", "extend", "mirror", "wrap"]
                testCase.verifyEqual(patworks.augmentation.internal.indexShiftRow( ...
                    [3 1 4 1 5], 0, mode, 9), [3 1 4 1 5]);
            end
        end

        function fractionalShiftMovesLikeIndexShift(testCase)
            spectrum = [1 3 2 5 4 6 2 1 3];
            fractional = patworks.augmentation.internal.fractionalShiftRow(spectrum, 1, "zeros", 0);
            whole = patworks.augmentation.internal.indexShiftRow(spectrum, 1, "zeros", 0);
            testCase.verifyEqual(fractional, whole, AbsTol=1e-12);
            fractional = patworks.augmentation.internal.fractionalShiftRow(spectrum, -2, "extend", 0);
            whole = patworks.augmentation.internal.indexShiftRow(spectrum, -2, "extend", 0);
            testCase.verifyEqual(fractional, whole, AbsTol=1e-12);
            testCase.verifyEqual(patworks.augmentation.internal.fractionalShiftRow( ...
                spectrum, 0, "linear", 0), spectrum, AbsTol=1e-12);
        end

        function exponentialNoiseIsZeroMean(testCase)
            X = zeros(200, 500);
            noisy = fitTransform(patworks.augmentation.AddNoise(Distribution="exponential", ...
                Scale=0.3, RandomState=8), X);
            testCase.verifyEqual(mean(noisy, 'all'), 0, AbsTol=5*0.3/sqrt(numel(X)));
            testCase.verifyEqual(std(noisy, 0, 'all'), 0.3, RelTol=0.02);
            testCase.verifyGreaterThanOrEqual(min(noisy, [], 'all'), -0.3);
        end
        % ------------------------------------------------- feature selection
        function carsDefaultReturnsTheLowestRMSECVRound(testCase)
            stream = RandStream('mt19937ar', 'Seed', 113);
            X = randn(stream, 60, 12);
            y = 5*X(:, 4) + 2*X(:, 9) + 0.05*randn(stream, 60, 1);
            fitted = fit(patworks.featureSelection.CARSSelector(NumIterations=10), X, y);
            testCase.verifyEqual(height(fitted.Path), 10);
            [lowest, best] = min(fitted.Path.RMSECV);
            testCase.verifyEqual(fitted.BestIteration, best);
            testCase.verifyEqual(fitted.getSupport(Indices=true), fitted.Path.SelectedIndices{best});
            % Independent RMSECV of the chosen subset: venetian 5-fold, 1..2 LVs.
            keep = fitted.Path.SelectedIndices{best};
            folds = mod((1:60).' - 1, 5) + 1;
            errors = zeros(1, 2);
            for lv = 1:min(2, numel(keep))
                predicted = zeros(60, 1);
                for fold = 1:5
                    test = folds == fold;
                    model = fit(patworks.regression.PLS(NumComponents=lv), X(~test, keep), y(~test));
                    predicted(test) = predict(model, X(test, keep));
                end
                errors(lv) = sqrt(mean((predicted - y).^2));
            end
            errors(errors == 0) = Inf;
            testCase.verifyEqual(lowest, min(errors), RelTol=1e-10);
            % The signal wavelengths survive and far fewer than 12 are kept.
            testCase.verifyTrue(all(ismember([4 9], keep)));
            % StopIteration keeps the old meaning (no internal CV).
            staged = fit(patworks.featureSelection.CARSSelector(NumIterations=10, StopIteration=3), X, y);
            testCase.verifyEqual(staged.BestIteration, 3);
            testCase.verifyTrue(all(isnan(staged.Path.RMSECV)));
        end
        function foldPLSSelectorNeedsACutOffForSRAndCoefficients(testCase)
            testCase.verifyError(@() patworks.featureSelection.FoldPLSSelector(Method="sr"), ...
                'patworks:selection:ThresholdRequired');
            testCase.verifyError(@() patworks.featureSelection.FoldPLSSelector(Method="coefficient"), ...
                'patworks:selection:ThresholdRequired');
            vip = patworks.featureSelection.FoldPLSSelector();
            testCase.verifyEqual(vip.Threshold, 1);
            sr = patworks.featureSelection.FoldPLSSelector(Method="sr", TopK=3);
            testCase.verifyEqual(sr.TopK, 3);
        end

        % ---------------------------------------------------- axis resampling
        function interpolatorAcceptsDescendingAxes(testCase)
            wavenumbers = 4000:-100:3000;
            X = [sin(wavenumbers/300); cos(wavenumbers/250)];
            target = 3050:100:3950;
            step = patworks.adaptation.XAxisInterpolator(CommonXAxis=target, Method="linear");
            fitted = fit(step, X);
            descending = transform(fitted, X, Metadata=struct('XAxis', wavenumbers));
            ascending = transform(fitted, fliplr(X), Metadata=struct('XAxis', fliplr(wavenumbers)));
            testCase.verifyEqual(descending, ascending, AbsTol=1e-14);
            expected = interp1(fliplr(wavenumbers), fliplr(X).', target).';
            testCase.verifyEqual(descending, expected, AbsTol=1e-12);
            % A descending output grid gives the columns in its own order.
            reversed = fit(patworks.adaptation.XAxisInterpolator( ...
                CommonXAxis=fliplr(target), Method="linear"), X);
            testCase.verifyEqual(transform(reversed, X, Metadata=struct('XAxis', wavenumbers)), ...
                fliplr(expected), AbsTol=1e-12);
        end

        % ------------------------------------------------ direct standardization
        function directStandardizationBackgroundTermCarriesTheOffset(testCase)
            stream = RandStream("twister", Seed=7);
            secondary = rand(stream, 12, 5);
            primary = secondary * (eye(5) + 0.05*rand(stream, 5)) + 0.3;
            plain = fit(patworks.adaptation.DirectStandardization(), secondary, ...
                Metadata=struct('XSource', primary));
            testCase.verifyEqual(plain.Bias, zeros(1, 5));
            corrected = fit(patworks.adaptation.DirectStandardization(BackgroundCorrection=true), ...
                secondary, Metadata=struct('XSource', primary));
            % More standards than variables: the affine map is recovered exactly.
            newSecondary = rand(stream, 4, 5);
            transferMap = (secondary - mean(secondary, 1)) \ (primary - mean(primary, 1));
            truth = (newSecondary - mean(secondary, 1)) * transferMap + mean(primary, 1);
            testCase.verifyEqual(transform(corrected, newSecondary), truth, AbsTol=1e-10);
            testCase.verifyEqual(transform(corrected, mean(secondary, 1)), mean(primary, 1), AbsTol=1e-12);
        end
    end
end
