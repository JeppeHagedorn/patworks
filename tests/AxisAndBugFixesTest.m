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
            up = fit(patworks.preprocessing.RangeSelector(Start=1050, End=1120, Axis=ascending), X);
            down = fit(patworks.preprocessing.RangeSelector(Start=1050, End=1120, Axis=descending), X);
            swapped = fit(patworks.preprocessing.RangeSelector(Start=1120, End=1050, Axis=descending), X);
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
                Axis=axisDown, Aggregation="area");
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
                Axis=axisDown), [1 2 3 4]);
            testCase.verifyEqual(constant.Indices, [3 4]);
            reference = fit(patworks.preprocessing.ReferenceBaseline(Reference=ones(1, 4), ...
                ScaleReference=true, Start=10, End=30, Axis=axisDown), [1 2 3 4]);
            testCase.verifyEqual(reference.ScalingIndices, 2:4);
        end

        function emptyAxisIntervalErrors(testCase)
            step = patworks.preprocessing.RangeSelector(Start=1001, End=1009, Axis=1000:10:1050);
            testCase.verifyError(@() fit(step, ones(2, 6)), 'patworks:preprocessing:InvalidRange');
        end

        % --------------------------------------------- outside the axis (M6)
        function positionsOutsideTheAxisError(testCase)
            ax = 400:2:500;
            X = 1 + rand(RandStream("twister", Seed=2), 3, numel(ax));
            testCase.verifyError(@() fit(patworks.preprocessing.PeakNormalizer(Point=300, Axis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.RangeSelector(Start=300, End=450, Axis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.BandNormalizer(Start=450, End=600, Axis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.ConstantBaseline(Start=390, End=410, Axis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.ReferenceBaseline(Reference=ones(1, numel(ax)), ...
                ScaleReference=true, Start=410, End=-1, Axis=ax), X), ...
                'patworks:preprocessing:OutsideAxis');
            d = patworks.SpectralData(X, Axis=ax);
            testCase.verifyError(@() fit(patworks.preprocessing.PeakNormalizer(Point=30), d), ...
                'patworks:preprocessing:OutsideAxis');
        end

        function positionsWithinHalfAStepOfTheEndsAreAccepted(testCase)
            ax = 400:2:500;
            X = 1 + rand(RandStream("twister", Seed=3), 3, numel(ax));
            peak = fit(patworks.preprocessing.PeakNormalizer(Point=399, Axis=ax), X);
            testCase.verifyEqual(peak.PointIndex, 1);
            selector = fit(patworks.preprocessing.RangeSelector(Start=480, End=501, Axis=ax), X);
            testCase.verifyEqual(getSupport(selector, Indices=true), 41:51);
            testCase.verifyError(@() fit(patworks.preprocessing.PeakNormalizer(Point=398.5, Axis=ax), X), ...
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
            Y = testCase.verifyWarning(@() transform(fitted, X), 'patworks:preprocessing:ZeroPeakFactor');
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
            testCase.verifySize(fitted.XLoadings, [30 1]);
            testCase.verifyEqual(abs(fitted.XLoadings.' * direction), 1, AbsTol=1e-12);
            gap = transform(fitted, mean(primary, 1)) - transform(fitted, mean(secondary, 1));
            testCase.verifyLessThan(norm(gap), 1e-12);
            testCase.verifyError(@() fit(patworks.adaptation.TransferOrthogonalProjection( ...
                NumComponents=2), secondary, Metadata=struct('XSource', primary)), ...
                'patworks:adaptation:TooManyComponents');
            % The per-sample-difference version is still available.
            differences = fit(patworks.adaptation.TransferOrthogonalProjection( ...
                Basis="differences"), secondary, Metadata=struct('XSource', primary));
            testCase.verifySize(differences.XLoadings, [30 2]);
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
                Scale=0.3, Seed=8), X);
            testCase.verifyEqual(mean(noisy, 'all'), 0, AbsTol=5*0.3/sqrt(numel(X)));
            testCase.verifyEqual(std(noisy, 0, 'all'), 0.3, RelTol=0.02);
            testCase.verifyGreaterThanOrEqual(min(noisy, [], 'all'), -0.3);
        end
        % ------------------------------------------------- feature selection
        function carsDefaultReturnsTheLowestRMSECVRound(testCase)
            stream = RandStream('mt19937ar', 'Seed', 113);
            X = randn(stream, 60, 12);
            % Both signal wavelengths carry comparable weight (5 and 4): the
            % reweighted sampling then drops the weaker one with probability
            % about (5/9)^12 < 0.001 per round. With weights 5 and 2 it was
            % about 2 % per round, so the old test could lose wavelength 9.
            y = 5*X(:, 4) + 4*X(:, 9) + 0.05*randn(stream, 60, 1);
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
            testCase.verifyLessThan(numel(keep), 12);
            % The adaptive reweighted sampling draws p variables with
            % replacement (Li et al. 2009; libPLS), so a strong variable can
            % be lost in an early round by chance (about 1 % of draws for
            % these data). Judge the signal recovery over ten seeds instead
            % of one draw: both wavelengths must survive in at least eight.
            kept = 0;
            for seed = 1:10
                run = fit(patworks.featureSelection.CARSSelector(NumIterations=10, Seed=seed), X, y);
                kept = kept + all(ismember([4 9], run.getSupport(Indices=true)));
            end
            testCase.verifyGreaterThanOrEqual(kept, 8);
            % StopIteration keeps the old meaning (no internal CV).
            staged = fit(patworks.featureSelection.CARSSelector(NumIterations=10, StopIteration=3), X, y);
            testCase.verifyEqual(staged.BestIteration, 3);
            testCase.verifyTrue(all(isnan(staged.Path.RMSECV)));
        end
        function foldPLSSelectorNeedsACutOffForSRAndCoefficients(testCase)
            testCase.verifyError(@() patworks.featureSelection.FoldPLSSelector(Method="sr"), ...
                'patworks:featureSelection:ThresholdRequired');
            testCase.verifyError(@() patworks.featureSelection.FoldPLSSelector(Method="coefficient"), ...
                'patworks:featureSelection:ThresholdRequired');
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
        % ----------------------------------------------------------- outliers
        function studentizedFitPredictUsesTheResponses(testCase)
            stream = RandStream("twister", Seed=9);
            X = randn(stream, 30, 8);
            y = X(:, 1) + 0.1*randn(stream, 30, 1);
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);
            [labels, fitted] = fitPredict(patworks.outliers.StudentizedResiduals(model), X, y);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyEqual(labels, predict(fitted, X, y, Workset=true));
        end

        function dmodxLimitUsesTheModelInputWidth(testCase)
            stream = RandStream("twister", Seed=10);
            X = randn(stream, 25, 10);
            pipe = fit(patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=1:5), ...
                patworks.decomposition.PCA(NumComponents=2)}), X);
            detector = fit(patworks.outliers.DModX(pipe), X);
            testCase.verifyEqual(detector.NumModelFeatures, 5);
            expected = sqrt(patworks.outliers.internal.fQuantile(0.95, 5 - 2, (25 - 2 - 1)*(5 - 2)));
            testCase.verifyEqual(detector.CriticalValue, expected, RelTol=1e-12);
        end

        function summarizeWorkflowReportsATriageFailure(testCase)
            stream = RandStream("twister", Seed=11);
            X = randn(stream, 30, 8);
            y = X(:, 2) + 0.1*randn(stream, 30, 1);
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);
            % Two sample IDs for 30 rows make the triage fail.
            summary = testCase.verifyWarning(@() patworks.inspector.summarizeWorkflow( ...
                model, X, y, SampleIDs=["a"; "b"]), 'patworks:diagnostics:TriageFailed');
            testCase.verifyFalse(summary.OutlierTriage.Available);
            testCase.verifyNotEmpty(summary.OutlierTriage.Error);
            testCase.verifyTrue(any(string({summary.Warnings.Code}) == "patworks:diagnostics:TriageFailed"));
            testCase.verifyEqual(string(summary.ToolboxVersion), patworks.report.internal.toolboxVersion());
        end
        % ---------------------------------------------------------------- DOE
        function designSpaceClosesUnvariedMixtureFactors(testCase)
            [schema, runs, model] = mixtureModel();
            ds = patworks.doe.designSpaceMC(model, [1 4], PlotFactors=["A", "T"], ...
                GridSize=11, NumSimulations=200, Seed=3);
            settings = ds.GridTable;
            testCase.verifyEqual(settings.A + settings.B + settings.C, ones(height(settings), 1), AbsTol=1e-12);
            % B and C (bounds [0 0.3]) share 1 - A equally: feasible for A >= 0.4.
            a = reshape(ds.Grid1, [], 1);
            feasible = reshape(ds.Feasible, [], 1);
            testCase.verifyEqual(feasible, a >= 0.4 - 1e-9);
            testCase.verifyEqual(settings.B(feasible), (1 - a(feasible))/2, AbsTol=1e-12);
            joint = reshape(ds.JointProbability, [], 1);
            testCase.verifyEqual(joint(~feasible), zeros(nnz(~feasible), 1));
            testCase.verifyFalse(any(reshape(ds.InDesignSpace, [], 1) & ~feasible));
            testCase.verifyEqual(schema.Names, ["A" "B" "C" "T"]);
            testCase.verifyEqual(height(runs), 18);
        end

        function responseSurfaceKeepsItsExactRFactor(testCase)
            [schema, runs, model] = mixtureModel();
            Rinv = inverseRFactor(model);
            X = patworks.doe.modelMatrix(schema, runs, Model=model.Model, Terms=model.Terms);
            testCase.verifyEqual(Rinv*Rinv.', inv(X.'*X), RelTol=1e-9, AbsTol=1e-12);
        end
        % ----------------------------------------------------------- plotting
        function falseConfidenceBandIsHidden(testCase)
            qq = getData(patworks.plotting.QQPlot([-1; 0; 2; 3], AddConfidenceBand=false));
            testCase.verifyEmpty(qq.BandLower);
            testCase.verifyEmpty(qq.ConfidenceLevel);
            residuals = getData(patworks.plotting.YResidualsPlot([-1; 0; 1], AddConfidenceBand=false));
            testCase.verifyEmpty(residuals.BandLower);
            testCase.verifyEmpty(residuals.NStd);
            shown = getData(patworks.plotting.YResidualsPlot([-1; 0; 1], AddConfidenceBand=true));
            testCase.verifyEqual(shown.NStd, 2);
        end
    end
end

function [schema, runs, model] = mixtureModel()
    % Three mixture parts (B and C at most 0.3) and one process factor.
    schema = patworks.doe.FactorSchema(["A", "B", "C", "T"], ...
        Types=["mixture", "mixture", "mixture", "continuous"], ...
        Bounds=[0 1; 0 0.3; 0 0.3; 20 80]);
    blends = [1 0 0; 0.7 0.3 0; 0.7 0 0.3; 0.4 0.3 0.3; 0.7 0.15 0.15; 0.85 0.15 0];
    levels = [20; 50; 80];
    [b, t] = ndgrid(1:size(blends, 1), 1:numel(levels));
    mix = blends(b(:), :);
    runs = table(mix(:, 1), mix(:, 2), mix(:, 3), levels(t(:)), ...
        'VariableNames', {'A', 'B', 'C', 'T'});
    noise = 0.01*sin(1:height(runs)).';
    y = 2*runs.A + 3*runs.B + runs.C + 0.01*runs.T + noise;
    model = patworks.doe.fitResponseSurface(schema, runs, y);
end
