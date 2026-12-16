classdef DetectorNoiseTest < matlab.unittest.TestCase
    %DetectorNoiseTest - patworks.preprocessing.estimateDetectorNoise (darks, photon transfer)
    %   Data and references come from tests/fixtures/
    %   detector_noise_reference.json (make_detector_noise_fixture.py, NumPy
    %   only): a simulated detector exporting counts with Gain 2.5 counts per
    %   electron, 4-count Gaussian read noise, a Poisson dark current of 4
    %   electrons, fixed-pattern offsets and integer rounding, so the
    %   signal-independent variance is 2.5^2*4 + 4^2 + 1/12 = 41.0833
    %   counts^2. Six darks with four cosmic-ray hits; a Raman spectrum at
    %   three laser powers, four acquisitions each, with hits in two of them;
    %   the same with 5 % source flicker per acquisition. The script
    %   implements both estimators independently (the MATLAB results must
    %   match it) and gives the sampling SD of each estimate (the MATLAB
    %   results must lie within four of them of the true values). Design:
    %   docs/design/COSMIC_RAY_REMOVAL.md, section 8.

    properties
        Ref
    end

    methods (TestClassSetup)
        function loadReference(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.Ref = jsondecode(fileread(fullfile(root, 'tests', 'fixtures', ...
                'detector_noise_reference.json')));
        end
    end

    methods (Test)
        function darksRecoverReadVariance(testCase)
            e = testCase.Ref.DarkEstimate;
            truth = testCase.Ref.Truth;
            noise = patworks.preprocessing.estimateDetectorNoise(testCase.Ref.Darks);
            testCase.verifyEqual(noise.Method, "darks");
            testCase.verifyTrue(isnan(noise.Gain));
            % Against the independent NumPy estimator.
            testCase.verifyEqual(noise.ReadVariance, e.ReadVariance, RelTol=1e-10);
            testCase.verifyEqual(noise.ReadVarianceSE, e.ReadVarianceSE, RelTol=1e-8);
            testCase.verifyEqual(noise.Spread.NominalSE, e.NominalSE, RelTol=1e-10);
            testCase.verifyEqual(noise.Spread.MedianReadVariance, e.MedianReadVariance, RelTol=1e-10);
            testCase.verifyEqual(noise.Spread.ConsistencyConstant, e.ConsistencyConstant, RelTol=1e-10);
            testCase.verifyEqual(noise.Spread.Dispersion, e.Dispersion, RelTol=1e-8);
            testCase.verifyEqual(noise.DegreesOfFreedom, e.DegreesOfFreedom);
            testCase.verifyEqual(noise.NumUsed, e.NumUsed);
            testCase.verifyEqual(noise.Flagged, logical(e.Hits));
            testCase.verifyEqual(noise.Channels.Used, logical(e.Used));
            testCase.verifyEqual(noise.Channels.Variance, e.ChannelVariance, RelTol=1e-10);
            testCase.verifyEqual(noise.MeanDark, row(e.MeanDark), RelTol=1e-12);
            % The consistency constant for k = 6: 5 / median(chi-square(5)).
            testCase.verifyEqual(noise.Spread.ConsistencyConstant, 1.1490395822146304, RelTol=1e-12);
            % The injected hits, and only they, are excluded.
            testCase.verifyEqual(find(~noise.Channels.Used), [100; 300; 301; 302; 650; 799]);
            testCase.verifyEqual(noise.Channels.Reason(~noise.Channels.Used), repmat("CosmicRay", 6, 1));
            testCase.verifyEqual(find(noise.Flagged(5, :)), 650);
            % Against the truth: within four sampling SDs.
            testCase.verifyLessThan(abs(noise.ReadVariance - truth.ReadVariance), ...
                4 * truth.DarkEstimateSD);
            testCase.verifyEqual(noise.ReadNoise, sqrt(noise.ReadVariance));
            testCase.verifyEmpty(noise.Warnings);
        end

        function twoDarksHandCalculation(testCase)
            % k = 2: s2 = (d1 - d2)^2 / 2; channel 5 holds a hit in row 1.
            D = [100 102 99 101 400; 98 101 103 100 100];
            noise = patworks.preprocessing.estimateDetectorNoise(D);
            s2 = [2 0.5 8 0.5 45000];
            testCase.verifyEqual(noise.Channels.Variance, s2.', AbsTol=1e-12);
            constant = 1 / 0.45493642311957263;      % 1 / median(chi-square(1))
            testCase.verifyEqual(noise.Spread.ConsistencyConstant, constant, RelTol=1e-12);
            % Start 2.198*median(s2) = 4.396; limit 5*sqrt(2*4.396) = 14.8 < 300.
            testCase.verifyEqual(noise.Flagged, logical([0 0 0 0 1; 0 0 0 0 0]));
            testCase.verifyEqual(noise.ReadVariance, 2.75, AbsTol=1e-12);
            testCase.verifyEqual(noise.ReadVarianceSE, sqrt(38.25 / 3) / 2, RelTol=1e-12);
            testCase.verifyEqual(noise.Spread.NominalSE, 2.75 * sqrt(2 / 4), RelTol=1e-12);
            testCase.verifyEqual(noise.Spread.MedianReadVariance, constant * 1.25, RelTol=1e-12);
            testCase.verifyEqual(noise.DegreesOfFreedom, 4);
            testCase.verifyEqual(noise.MeanDark, [99 101.5 101 100.5 100], AbsTol=1e-12);
        end

        function photonTransferRecoversGainAndReadVariance(testCase)
            ref = testCase.Ref;
            e = ref.Transfer;
            truth = ref.Truth;
            noise = patworks.preprocessing.estimateDetectorNoise(ref.Raw, ...
                Method="photonTransfer", Groups=ref.Groups, Dark=ref.TrueDark);
            testCase.verifyEqual(noise.Method, "photonTransfer");
            testCase.verifyEqual(noise.Gain, e.Gain, RelTol=1e-8);
            testCase.verifyEqual(noise.ReadVariance, e.ReadVariance, RelTol=1e-8);
            testCase.verifyEqual(noise.GainSE, e.GainSE, RelTol=1e-6);
            testCase.verifyEqual(noise.ReadVarianceSE, e.ReadVarianceSE, RelTol=1e-6);
            testCase.verifyEqual(noise.Fit.Dispersion, e.Dispersion, RelTol=1e-6);
            testCase.verifyEqual(noise.Curvature.ZScore, e.CurvatureZ, AbsTol=1e-6);
            testCase.verifyEqual(noise.ScaleCheck.Statistic, e.ScaleStatistic, RelTol=1e-6);
            testCase.verifyEqual(noise.ScaleCheck.DegreesOfFreedom, e.ScaleDegreesOfFreedom);
            testCase.verifyEqual(noise.Channels.Used, logical(e.Used));
            testCase.verifyEqual(noise.Channels.Fitted, e.Fitted, RelTol=1e-8);
            testCase.verifyEqual(noise.NumUsed, e.NumUsed);
            testCase.verifyTrue(noise.Fit.Converged);
            % The three cosmic-ray points (group 1 channel 150, group 2
            % channels 500-501) are excluded as outliers, nothing else.
            testCase.verifyEqual(find(~noise.Channels.Used), [150; 1300; 1301]);
            testCase.verifyEqual(noise.Channels.Reason([150; 1300; 1301]), repmat("Outlier", 3, 1));
            testCase.verifyEqual(noise.Channels.Group([150; 1300; 1301]), ["1"; "2"; "2"]);
            % Against the truth: within four sampling SDs (Fisher information).
            testCase.verifyLessThan(abs(noise.Gain - truth.Gain), 4 * truth.TransferGainSD);
            testCase.verifyLessThan(abs(noise.ReadVariance - truth.ReadVariance), ...
                4 * truth.TransferReadVarianceSD);
            testCase.verifyFalse(noise.Curvature.Significant);
            testCase.verifyGreaterThan(noise.ScaleCheck.PValue, 1e-3);
            testCase.verifyEmpty(noise.Warnings);
            % Subtracting the dark first gives the same result.
            same = patworks.preprocessing.estimateDetectorNoise(ref.Raw - row(ref.TrueDark), ...
                Method="photonTransfer", Groups=ref.Groups);
            testCase.verifyEqual(same.Gain, noise.Gain);
            testCase.verifyEqual(same.ReadVariance, noise.ReadVariance);
        end

        function fixedReadVarianceFitsOnlyGain(testCase)
            ref = testCase.Ref;
            e = ref.TransferFixed;
            noise = patworks.preprocessing.estimateDetectorNoise(ref.Raw, ...
                Method="photonTransfer", Groups=ref.Groups, Dark=ref.TrueDark, ...
                ReadVariance=e.FixedReadVariance);
            testCase.verifyEqual(noise.ReadVariance, e.FixedReadVariance);
            testCase.verifyEqual(noise.ReadVarianceSE, 0);
            testCase.verifyTrue(noise.ReadVarianceFixed);
            testCase.verifyEqual(noise.Fit.CoefficientNames, "Gain");
            testCase.verifyEqual(noise.Gain, e.Gain, RelTol=1e-8);
            testCase.verifyEqual(noise.GainSE, e.GainSE, RelTol=1e-6);
            testCase.verifyEqual(noise.Curvature.ZScore, e.CurvatureZ, AbsTol=1e-6);
            testCase.verifyLessThan(abs(noise.Gain - ref.Truth.Gain), 4 * ref.Truth.FixedGainSD);
            % The darks estimate of the same detector gives the fixed value.
            darks = patworks.preprocessing.estimateDetectorNoise(ref.Darks);
            testCase.verifyEqual(darks.ReadVariance, e.FixedReadVariance, RelTol=1e-10);
        end

        function flickerIsReportedAsAWarning(testCase)
            % 5 % multiplicative noise per acquisition: variance grows with
            % Level^2; the fit still returns, with warnings.
            ref = testCase.Ref;
            e = ref.Flicker;
            noise = patworks.preprocessing.estimateDetectorNoise(ref.FlickerRaw, ...
                Method="photonTransfer", Groups=ref.Groups, Dark=ref.TrueDark);
            testCase.verifyEqual(noise.Curvature.ZScore, e.CurvatureZ, RelTol=1e-6);
            testCase.verifyEqual(noise.ScaleCheck.Statistic, e.ScaleStatistic, RelTol=1e-6);
            testCase.verifyEqual(noise.Gain, e.Gain, RelTol=1e-8);
            testCase.verifyTrue(noise.Curvature.Significant);
            testCase.verifyGreaterThan(noise.Curvature.ZScore, 3);
            testCase.verifyLessThan(noise.ScaleCheck.PValue, 1e-6);
            testCase.verifyTrue(any(startsWith(noise.Warnings, "Curvature:")));
            testCase.verifyTrue(any(startsWith(noise.Warnings, "ScaleVariation:")));
            % The gain absorbs part of the flicker variance: biased high.
            testCase.verifyGreaterThan(noise.Gain, ref.Truth.Gain + 4 * ref.Truth.TransferGainSD);
            % Each row's relative scale follows its simulated flicker (the
            % two brighter groups: standard error about 0.001; at power
            % 0.02 it is about 0.007).
            truthScale = ref.Truth.Flicker;
            for g = 1:2
                rows = find(ref.Groups == g);
                expected = (1 + truthScale(rows)) / mean(1 + truthScale(rows)) - 1;
                testCase.verifyEqual(noise.ScaleCheck.Scales(rows), expected, AbsTol=0.005);
            end
        end

        function noiseModelFeedsCosmicRayRemoval(testCase)
            ref = testCase.Ref;
            noise = patworks.preprocessing.estimateDetectorNoise(ref.Raw, ...
                Method="photonTransfer", Groups=ref.Groups, Dark=ref.TrueDark);
            Y = ref.Raw(1:2, :) - row(ref.TrueDark);
            [~, info] = patworks.preprocessing.removeCosmicRays(Y, [1 1], NoiseModel=noise);
            testCase.verifyEqual(info.Thresholds.Gain, noise.Gain);
            testCase.verifyEqual(info.Thresholds.ReadVariance, noise.ReadVariance);
            testCase.verifyEqual(info.Thresholds.NoiseSource, "NoiseModel (photonTransfer)");
            testCase.verifyTrue(info.Replaced(2, 150));
            testCase.verifyGreaterThan(info.Scans.NoiseRatio, [0.8; 0.8]);
            testCase.verifyLessThan(info.Scans.NoiseRatio, [1.25; 1.25]);
            % With unit gain the model understates the noise by about sqrt(2.5).
            [~, unit] = patworks.preprocessing.removeCosmicRays(Y, [1 1]);
            testCase.verifyGreaterThan(unit.Scans.NoiseRatio, [1.4; 1.4]);
            % A darks estimate sets the read term only; Gain is given.
            darks = patworks.preprocessing.estimateDetectorNoise(ref.Darks);
            [~, mixed] = patworks.preprocessing.removeCosmicRays(Y, [1 1], NoiseModel=darks, Gain=2.5);
            testCase.verifyEqual(mixed.Thresholds.ReadVariance, darks.ReadVariance);
            testCase.verifyEqual(mixed.Thresholds.Gain, 2.5);
        end

        function saturatedChannelsAreExcluded(testCase)
            ref = testCase.Ref;
            level = 20000;
            noise = patworks.preprocessing.estimateDetectorNoise(ref.Raw, ...
                Method="photonTransfer", Groups=ref.Groups, Dark=ref.TrueDark, ...
                SaturationLevel=level);
            p = size(ref.Raw, 2);
            saturated = [any(ref.Raw(1:4, :) >= level, 1), any(ref.Raw(5:8, :) >= level, 1), ...
                any(ref.Raw(9:12, :) >= level, 1)].';
            testCase.assertTrue(any(saturated(1:p)));
            testCase.verifyFalse(any(saturated(p + 1:end)));
            testCase.verifyFalse(any(noise.Channels.Used(saturated)));
            testCase.verifyEqual(noise.Channels.Reason(saturated), repmat("Saturated", nnz(saturated), 1));
            testCase.verifyLessThan(abs(noise.Gain - ref.Truth.Gain), 5 * ref.Truth.TransferGainSD);
        end

        function invalidInputsHaveNamedErrors(testCase)
            f = @patworks.preprocessing.estimateDetectorNoise;
            ref = testCase.Ref;
            testCase.verifyError(@() f(ref.Darks(1, :)), 'patworks:preprocessing:DetectorNoiseRepeats');
            testCase.verifyError(@() f(ref.Raw(1:5, :), 'Method', "photonTransfer", ...
                'Groups', [1 1 1 1 2]), 'patworks:preprocessing:DetectorNoiseRepeats');
            testCase.verifyError(@() f(ref.Raw, 'Method', "photonTransfer", 'Groups', ref.Groups, ...
                'Dark', ref.TrueDark(1:10)), 'patworks:preprocessing:DetectorNoiseWidth');
            testCase.verifyError(@() f(ref.Darks, 'SaturationLevel', 0), ...
                'patworks:preprocessing:DetectorNoiseSaturated');
            testCase.verifyError(@() f(ref.Raw, 'Method', "photonTransfer", 'Groups', ref.Groups, ...
                'SaturationLevel', 0), 'patworks:preprocessing:DetectorNoiseSaturated');
            testCase.verifyError(@() f(ref.Raw, 'Method', "photonTransfer", 'Groups', [1 2 3]), ...
                'patworks:preprocessing:DetectorNoiseGroups');
            testCase.verifyError(@() f(ref.Darks, 'Groups', [1 1 1 2 2 2]), ...
                'patworks:preprocessing:DetectorNoiseOption');
            testCase.verifyError(@() f(ref.Darks, 'ReadVariance', 40), ...
                'patworks:preprocessing:DetectorNoiseOption');
            testCase.verifyError(@() f([100 * ones(1, 20); 102 * ones(1, 20)], 'Method', "photonTransfer"), ...
                'patworks:preprocessing:DetectorNoiseLevels');
            bad = ref.Darks;
            bad(2, 3) = NaN;
            testCase.verifyError(@() f(bad), 'patworks:preprocessing:DetectorNoiseNonFinite');
            testCase.verifyError(@() f("darks"), 'patworks:preprocessing:DetectorNoiseInput');
            testCase.verifyError(@() f(ref.Darks, 'SaturationLevel', NaN), ...
                'patworks:preprocessing:DetectorNoiseInput');
        end
    end
end

function v = row(v)
    v = reshape(v, 1, []);
end
