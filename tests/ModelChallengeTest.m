classdef ModelChallengeTest < matlab.unittest.TestCase
    %ModelChallengeTest - Challenge studies of a fitted procedure (challengeModel, compareChallenges, plotChallenge)
    %   Closed forms with testSupport.FunctionPredictor (a linear predictor,
    %   a ratio, a step), a PLS pipeline whose shift response is pinned to the
    %   independent NumPy port tools/reference_model_challenge.py, and the
    %   boundary, abstention and comparison rules of docs/design/MODEL_CHALLENGE.md.
    %   Broadening is checked against the closed form of a Gaussian band
    %   convolved with a Gaussian line shape (constants from python), noise
    %   and combined disturbances against manual draws from the same local
    %   mrg32k3a substreams and a manual sequential application.

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function nominalPredictionsAreReproducedExactly(testCase)
            [model, ~, Xt] = ModelChallengeTest.shiftConfoundedCase();
            before = model;
            original = predict(model, Xt);
            kinds = ["shift" "gain" "offset" "tilt"];
            for kind = kinds
                r = patworks.validation.challengeModel(model, Xt, kind, [-0.5 0.5], ...
                    Limit=0.1, RequiredChannels=4:28);
                nominal = r.Severity == 0;
                testCase.verifyTrue(r.Design.NominalAdded, kind);
                testCase.verifyEqual(r.Severity, [-0.5 0 0.5], kind);
                % Tolerance 0: severity 0 passes the raw spectra unchanged.
                testCase.verifyEqual(r.ChallengedPrediction(:, nominal), original, kind);
                testCase.verifyEqual(r.OriginalPrediction, original, kind);
                testCase.verifyEqual(r.NominalIdentityError, 0, kind);
                testCase.verifyEqual(r.Summary.MaxAbsChange(nominal), 0, kind);
                testCase.verifyEqual(r.Summary.Status(nominal), "pass", kind);
            end
            testCase.verifyEqual(model, before);
        end

        function gainResponseOfALinearPredictorIsAnalytic(testCase)
            % prediction(s) = (1+s)*X*b + b0, by hand for X*b = [-2; 1; -1].
            X = [1 2 3; 2 0 1; 0 1 1];
            model = testSupport.FunctionPredictor(@(Z) Z * [1; 0; -1] + 5);
            y = [3; 6; 4.5];
            r = patworks.validation.challengeModel(model, X, "gain", [0.25 -0.5], ...
                Limit=0.6, Y=y);
            testCase.verifyEqual(r.Severity, [-0.5 0 0.25]);
            testCase.verifyEqual(r.OriginalPrediction, [3; 6; 4]);
            testCase.verifyEqual(r.ChallengedPrediction, [4 3 2.5; 5.5 6 6.25; 4.5 4 3.75], AbsTol=1e-12);
            testCase.verifyEqual(r.Change, [1 0 -0.5; -0.5 0 0.25; 0.5 0 -0.25], AbsTol=1e-12);
            s = r.Summary;
            testCase.verifyEqual(s.Bias, [1/6; -1/6; -1/3], AbsTol=1e-12);
            testCase.verifyEqual(s.RMSEP, sqrt([1.25; 0.25; 0.875] / 3), AbsTol=1e-12);
            testCase.verifyEqual(s.MaxAbsChange, [1; 0; 0.5], AbsTol=1e-12);
            testCase.verifyEqual(s.WorstSample, [1; 1; 1]);
            testCase.verifyEqual(s.NumWithReference, [3; 3; 3]);
            testCase.verifyEqual(s.Status, ["fail"; "pass"; "pass"]);
            testCase.verifyEqual(s.FailureReason, ["criterion"; ""; ""]);
            testCase.verifyEqual(s.NumFailedSamples, [1; 0; 0]);
            testCase.verifyEqual(s.Detection, ["not assessed"; ""; ""]);
            testCase.verifyTrue(all(isnan(s.NumAlarms)));
            testCase.verifyFalse(r.DiagnosticsAvailable);

            % A fitted PLS pipeline: the intercept is unchanged by the gain.
            [pipe, ~, Xt] = ModelChallengeTest.shiftConfoundedCase();
            pls = pipe.Steps{end};
            r = patworks.validation.challengeModel(pipe, Xt, "gain", [-0.1 0.05], Limit=1);
            signal = Xt(:, 4:28) * pls.Coef.';
            expected = (1 + r.Severity) .* signal + pls.Intercept;
            testCase.verifyEqual(r.ChallengedPrediction, expected, AbsTol=1e-12);
            testCase.verifyEqual(r.Change, r.Severity .* signal, AbsTol=1e-12);
        end

        function offsetAndTiltOfALinearPredictorAreAnalytic(testCase)
            % Offset s changes X*b by s*sum(b) = 5s; tilt s by s*z*b with
            % z = [-1 -0.5 0 0.5 1] on an increasing axis: z*b = 0.5.
            X = [1 0 2 1 0; 0 1 1 2 1];
            b = [1; 2; 0; -1; 3];
            model = testSupport.FunctionPredictor(@(Z) Z * b - 1);
            r = patworks.validation.challengeModel(model, X, "offset", 0.5, Limit=10);
            testCase.verifyEqual(r.Change(:, 2), [2.5; 2.5], AbsTol=1e-12);
            r = patworks.validation.challengeModel(model, X, "tilt", 0.2, Limit=10, ...
                Axis=[10 20 30 40 50]);
            testCase.verifyEqual(r.Change(:, 2), [0.1; 0.1], AbsTol=1e-12);
            % On a decreasing axis the upper axis end is the first channel.
            r = patworks.validation.challengeModel(model, X, "tilt", 0.2, Limit=10, ...
                Axis=[50 40 30 20 10]);
            testCase.verifyEqual(r.Change(:, 2), [-0.1; -0.1], AbsTol=1e-12);
        end

        function shiftInterpolatesOnTheAxisWithoutExtrapolation(testCase)
            % Half a channel on an integer axis is the mean of two
            % neighbours; the channel whose source lies outside the axis is
            % lost (reported) and, not being required, keeps its value.
            P = 8;
            X = [1 4 2 8 5 7 3 6; 2 2 9 1 4 4 0 3];
            w = [0; 1; -2; 0.5; 3; 1; -1; 0];
            model = testSupport.FunctionPredictor(@(Z) Z * w);
            r = patworks.validation.challengeModel(model, X, "shift", [-0.5 0.5], ...
                Limit=100, RequiredChannels=2:P-1);
            up = X;
            up(:, 2:P) = (X(:, 1:P-1) + X(:, 2:P)) / 2;
            down = X;
            down(:, 1:P-1) = (X(:, 1:P-1) + X(:, 2:P)) / 2;
            testCase.verifyEqual(r.ChallengedPrediction(:, 3), up * w, AbsTol=1e-12);
            testCase.verifyEqual(r.ChallengedPrediction(:, 1), down * w, AbsTol=1e-12);
            testCase.verifyEqual(r.LostChannelIndex, {P, zeros(1, 0), 1});
            testCase.verifyEqual(r.Summary.LostChannels, [1; 0; 1]);
            testCase.verifyEqual(r.Summary.LostRequiredChannels, [0; 0; 0]);
            % A decreasing axis: +0.5 axis units is half a channel towards
            % channel 1, so the last channel is the one lost.
            r = patworks.validation.challengeModel(model, X, "shift", 0.5, ...
                Limit=100, RequiredChannels=2:P-1, Axis=P:-1:1);
            testCase.verifyEqual(r.ChallengedPrediction(:, 2), down * w, AbsTol=1e-12);
            testCase.verifyEqual(r.LostChannelIndex{2}, P);
        end

        function deterministicReplayLeavesGlobalStreamAndModel(testCase)
            [model, ~, Xt] = ModelChallengeTest.shiftConfoundedCase();
            before = model;
            globalStream = RandStream.getGlobalStream();
            stateBefore = globalStream.State;
            challenge = @(grid, seed) patworks.validation.challengeModel(model, Xt, "gain", grid, ...
                'Limit', 0.05, 'NoiseSD', 1e-3, 'Seed', seed);
            first = challenge([-0.02 0 0.02], 5);
            again = challenge([0.02 -0.02 0], 5);
            subset = challenge([0 0.02], 5);
            other = challenge([-0.02 0 0.02], 6);
            testCase.verifyEqual(again.ChallengedPrediction, first.ChallengedPrediction);
            testCase.verifyEqual(again.Summary, first.Summary);
            testCase.verifyEqual(subset.ChallengedPrediction, first.ChallengedPrediction(:, 2:3));
            testCase.verifyNotEqual(other.ChallengedPrediction, first.ChallengedPrediction);
            % The noise is one mrg32k3a draw (substream 1) shared by every
            % severity and added after the disturbance.
            stream = RandStream('mrg32k3a', 'Seed', 5);
            stream.Substream = 1;
            noise = 1e-3 * randn(stream, size(Xt));
            testCase.verifyEqual(first.ChallengedPrediction(:, 2), predict(model, Xt + noise), AbsTol=1e-12);
            testCase.verifyEqual(first.ChallengedPrediction(:, 3), predict(model, Xt * (1 + 0.02) + noise), AbsTol=1e-12);
            testCase.verifyGreaterThan(first.NominalIdentityError, 0);
            testCase.verifySameHandle(RandStream.getGlobalStream(), globalStream);
            testCase.verifyEqual(globalStream.State, stateBefore);
            testCase.verifyEqual(model, before);
        end

        function symmetricBandGivesANonmonotoneShiftResponse(testCase)
            % A band centred on the axis and a regression vector of the same
            % shape: any shift, either way, lowers the prediction. Integer
            % shifts move whole channels: prediction(k) = sum_j b_j g_(j-k).
            channels = 1:21;
            g = exp(-(channels - 11).^2 / (2 * 2^2));
            b = zeros(21, 1);
            b(3:19) = g(3:19);
            model = testSupport.FunctionPredictor(@(Z) Z * b);
            r = patworks.validation.challengeModel(model, g, "shift", -2:2, ...
                Limit=1, RequiredChannels=3:19);
            expected = zeros(1, 5);
            for k = -2:2
                expected(k + 3) = sum(b(3:19).' .* g((3:19) - k));
            end
            testCase.verifyEqual(r.ChallengedPrediction, expected, AbsTol=1e-12);
            change = r.Change;
            testCase.verifyEqual(change(1:2), change(5:-1:4), AbsTol=1e-12);
            testCase.verifyLessThan(change([2 4]), 0);
            testCase.verifyLessThan(change([1 5]), change([2 4]));
        end

        function silentShiftFailureMatchesIndependentPort(testCase)
            % Calibration band positions varied (and were confounded with y),
            % so a +-1 channel instrument shift stays inside the model: T²
            % and Q do not alarm while every prediction moves by ~0.19.
            % Pinned numbers: tools/reference_model_challenge.py (NumPy port).
            [model, Xcal, Xt] = ModelChallengeTest.shiftConfoundedCase();
            r = patworks.validation.challengeModel(model, Xt, "shift", [-1 1], ...
                Limit=0.1, RequiredChannels=4:28, CalibrationX=Xcal, AxisUnits="channel");
            Original = [0.903541777705185; 0.99977497769412; 1.09623960519821];
            Change = [-0.183793077182247 0.192697827493022; -0.190175291864477 0.190913972293429; -0.192697827493022 0.184536147608424];
            T2 = [1.41112479169316 1.0178176995436; 0.749949108567236 0.756794379504533; 1.00789994298929 1.40627616870654];
            Q = [5.70180808212155e-05 8.10900618982804e-05; 0.000137656542509633 0.000138603945385097; 8.00433801928103e-05 5.60301584377454e-05];
            NominalT2 = [1.00789994298929; 1.21584590050328; 1.0178176995436];
            NominalQ = [8.00433801928103e-05; 2.3057346482624e-05; 8.10900618982804e-05];
            QLimit = 0.000383456583020702;
            testCase.verifyEqual(r.OriginalPrediction, Original, AbsTol=1e-9);
            testCase.verifyEqual(r.Change(:, [1 3]), Change, AbsTol=1e-9);
            testCase.verifyEqual(r.T2(:, [1 3]), T2, AbsTol=1e-8);
            testCase.verifyEqual(r.Q(:, [1 3]), Q, RelTol=1e-7);
            testCase.verifyEqual(r.T2(:, 2), NominalT2, AbsTol=1e-8);
            testCase.verifyEqual(r.Q(:, 2), NominalQ, RelTol=1e-7);
            testCase.verifyEqual(r.Limits.Q, QLimit, RelTol=1e-7);
            testCase.verifyEqual(r.Limits.T2, 9.08245623367651, RelTol=1e-5);
            s = r.Summary;
            testCase.verifyEqual(s.Status, ["fail"; "pass"; "fail"]);
            testCase.verifyEqual(s.NumFailedSamples, [3; 0; 3]);
            testCase.verifyEqual(s.NumAlarms, [0; 0; 0]);
            testCase.verifyEqual(s.NumSilentFailures, [3; 0; 3]);
            testCase.verifyEqual(s.Detection, ["silent"; ""; "silent"]);
            testCase.verifyEqual(s.LostChannels, [1; 0; 1]);
            testCase.verifyEqual(r.Design.SeverityUnits, "channel");
            testCase.verifyEqual(r.PassingRange, [0 0]);
            testCase.verifyEqual(r.Boundaries.FirstFailingSeverity, [-1; 1]);
            testCase.verifyFalse(r.Qualified);
        end

        function lostRequiredChannelsAreAbstentions(testCase)
            % Shifts of 2 or more channels lose a required channel: every
            % scan abstains, coverage is 0 of 5 and the severity fails.
            X = (1:5).' + (1:21) / 10;
            b = [0; (1:19).' / 19; 0];
            model = testSupport.FunctionPredictor(@(Z) Z * b);
            r = patworks.validation.challengeModel(model, X, "shift", -3:3, ...
                Limit=100, RequiredChannels=2:20);
            s = r.Summary;
            testCase.verifyEqual(s.NumSamples, repmat(5, 7, 1));
            testCase.verifyEqual(s.NumPredicted, [0; 0; 5; 5; 5; 0; 0]);
            testCase.verifyEqual(s.NumAbstained, [5; 5; 0; 0; 0; 5; 5]);
            testCase.verifyEqual(s.Coverage, [0; 0; 1; 1; 1; 0; 0]);
            testCase.verifyEqual(s.LostChannels, [3; 2; 1; 0; 1; 2; 3]);
            testCase.verifyEqual(s.LostRequiredChannels, [2; 1; 0; 0; 0; 1; 2]);
            testCase.verifyEqual(s.Status, ["fail"; "fail"; "pass"; "pass"; "pass"; "fail"; "fail"]);
            testCase.verifyEqual(s.FailureReason([1 2 6 7]), repmat("coverage", 4, 1));
            testCase.verifyTrue(all(isnan(r.ChallengedPrediction(:, [1 2 6 7])), 'all'));
            testCase.verifyTrue(all(r.Abstained(:, [1 2 6 7]), 'all'));
            testCase.verifyEqual(r.ChallengedPrediction(:, 5), X(:, 1:19) * b(2:20), AbsTol=1e-12);
            testCase.verifyEqual(r.PassingRange, [-1 1]);
            testCase.verifyEqual(r.Boundaries.FirstFailingSeverity, [-2; 2]);

            % With MinCoverage=0 nothing to judge is "unevaluated", still not a pass.
            r = patworks.validation.challengeModel(model, X, "shift", -3:3, ...
                Limit=100, RequiredChannels=2:20, MinCoverage=0);
            testCase.verifyEqual(r.Summary.Status([1 2 6 7]), repmat("unevaluated", 4, 1));
            testCase.verifyEqual(r.PassingRange, [-1 1]);

            % A shift beyond the whole axis loses every channel.
            r = patworks.validation.challengeModel(model, X, "shift", [-30 30], ...
                Limit=100, RequiredChannels=2:20);
            testCase.verifyEqual(r.Summary.LostChannels, [21; 0; 21]);
            testCase.verifyEqual(r.Summary.Coverage, [0; 1; 0]);

            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "shift", -3:3, ...
                'Limit', 100, 'RequiredChannels', 2:20, 'EdgePolicy', "error"), ...
                "patworks:validation:UnsupportedAxis");
        end

        function nonFinitePredictionsFailAndAreNotCovered(testCase)
            % The stub returns NaN (0/0) for a row whose first channel is
            % not positive, as a log step would for a negative spectrum.
            % Offsets of -3 and -0.75 move 3 and 1 of the first channels
            % [0.5; 1; 2] to zero or below.
            X = [0.5 1; 1 1; 2 1];
            model = testSupport.FunctionPredictor(@(Z) Z(:, 1) + 0 ./ (Z(:, 1) > 0));
            r = patworks.validation.challengeModel(model, X, "offset", [-3 -0.75 0.25], Limit=1);
            s = r.Summary;
            testCase.verifyEqual(s.NumNonFinite, [3; 1; 0; 0]);
            testCase.verifyEqual(s.NumPredicted, [0; 2; 3; 3]);
            testCase.verifyEqual(s.NumAbstained, [0; 0; 0; 0]);
            testCase.verifyEqual(s.Coverage, [0; 2/3; 1; 1], AbsTol=1e-15);
            testCase.verifyEqual(s.Status, ["fail"; "fail"; "pass"; "pass"]);
            testCase.verifyEqual(s.FailureReason, ["coverage, non-finite prediction"; ...
                "coverage, non-finite prediction"; ""; ""]);
            testCase.verifyEqual(s.NumFailedSamples, [3; 1; 0; 0]);
            testCase.verifyEqual(r.FailedSample(:, 2), [true; false; false]);
            % The criterion uses the finite predictions only.
            testCase.verifyTrue(isnan(s.CriterionValue(1)));
            testCase.verifyEqual(s.MaxAbsChange(2), 0.75, AbsTol=1e-12);
            testCase.verifyEqual(s.WorstSample(2), 2);
            testCase.verifyEqual(r.PassingRange, [0 0.25]);
            testCase.verifyEqual(r.Boundaries.FirstFailingSeverity(1), -0.75);

            % Coverage not required: a non-finite prediction still fails,
            % and a severity with every prediction NaN is a fail, not
            % "unevaluated".
            r = patworks.validation.challengeModel(model, X, "offset", [-3 -0.75 0.25], ...
                Limit=1, MinCoverage=0);
            testCase.verifyEqual(r.Summary.Status, ["fail"; "fail"; "pass"; "pass"]);
            testCase.verifyEqual(r.Summary.FailureReason(1:2), ...
                ["non-finite prediction"; "non-finite prediction"]);
            testCase.verifyEqual(r.Summary.Detection(1:2), ["not assessed"; "not assessed"]);
            testCase.verifyTrue(contains(r.Boundaries.Interpretation(1), "fails at -0.75"));
        end

        function broadeningOfAGaussianBandMatchesTheClosedForm(testCase)
            % A Gaussian band (SD 6, centre 101 on the axis 1..201) convolved
            % with a Gaussian line shape of FWHM 10 (SD 10/(2*sqrt(2*log(2)))
            % = 4.2466) is a Gaussian of variance 36 + 4.2466^2 = 54.0337
            % with the same area 6*sqrt(2*pi). Constants from python (closed
            % form; an independent NumPy convolution agrees within 3e-15).
            a = 1:201;
            band = exp(-(a - 101).^2 / (2 * 6^2));
            probes = [ones(201, 1), ((a - 101).^2).', double(a == 101).', double(a == 90).'];
            model = testSupport.FunctionPredictor(@(Z) Z * probes);
            area = 15.039769647786002;
            variance = 54.03368801111205;
            expected = [area, variance * area, 0.8162420134948184, 0.2664106819788313];
            for response = 1:4
                r = patworks.validation.challengeModel(model, band, "broadening", 10, ...
                    Limit=100, Response=response);
                testCase.verifyEqual(r.ChallengedPrediction(2), expected(response), RelTol=1e-12);
                % Size 0 is the identity.
                testCase.verifyEqual(r.ChallengedPrediction(1), r.OriginalPrediction);
            end
            % More than 0.1 % of the kernel outside the axis within 3.09 SD
            % (13.12 channels) of an end: 14 channels at each end.
            testCase.verifyEqual(r.Summary.EdgeChannels, [0; 28]);
            testCase.verifyEqual(r.EdgeChannelIndex{2}, [1:14 188:201]);
            testCase.verifyEqual(r.Summary.LostChannels, [0; 0]);
            testCase.verifyEqual(r.Design.SeverityUnits, "FWHM in axis units");
        end

        function newDisturbancesReproduceNominalExactly(testCase)
            [model, ~, Xt] = ModelChallengeTest.shiftConfoundedCase();
            original = predict(model, Xt);
            r = patworks.validation.challengeModel(model, Xt, "broadening", [2 4], Limit=1);
            testCase.verifyEqual(r.ChallengedPrediction(:, 1), original);
            testCase.verifyEqual(r.NominalIdentityError, 0);
            testCase.verifyEqual(r.Summary.EdgeChannels(1), 0);
            r = patworks.validation.challengeModel(model, Xt, "noise", 0.01, Limit=1, NumRepeats=3);
            for k = 1:3
                testCase.verifyEqual(r.ChallengedPrediction(:, 1, k), original);
            end
            testCase.verifyEqual(r.NominalIdentityError, 0);
            combination = struct('broadening', 1, 'shift', 0.5, 'gain', 0.01, 'offset', 0.001, ...
                'tilt', 0.001, 'noise', 0.001);
            r = patworks.validation.challengeModel(model, Xt, "combined", [0.5 1], Limit=1, ...
                RequiredChannels=4:28, Combination=combination);
            testCase.verifyEqual(r.ChallengedPrediction(:, 1), original);
            testCase.verifyEqual(r.NominalIdentityError, 0);
            testCase.verifyEqual(r.Summary.LostChannels(1), 0);
        end

        function noiseIsReproducibleAcrossGridOrderAndRepeats(testCase)
            X = [1 2 3 4; 0 1 0 1; 2 2 1 1];
            b = [1; -1; 2; 0.5];
            model = testSupport.FunctionPredictor(@(Z) Z * b);
            first = patworks.validation.challengeModel(model, X, "noise", [0.01 0.02], Limit=1, Seed=11);
            reordered = patworks.validation.challengeModel(model, X, "noise", [0.02 0 0.01], ...
                Limit=1, Seed=11);
            testCase.verifyEqual(reordered.ChallengedPrediction, first.ChallengedPrediction);
            testCase.verifyEqual(reordered.Summary, first.Summary);
            % One standard draw E (substream 2) scaled by every size.
            stream = RandStream('mrg32k3a', 'Seed', 11);
            stream.Substream = 2;
            E = randn(stream, 3, 4);
            testCase.verifyEqual(first.ChallengedPrediction, X * b + (E * b) * [0 0.01 0.02], AbsTol=1e-12);
            testCase.verifyEqual(first.RepeatCriterion, first.Summary.CriterionValue);
            testCase.verifyEqual(first.Summary.CriterionMean, first.Summary.CriterionValue);

            repeated = patworks.validation.challengeModel(model, X, "noise", [0.01 0.02], ...
                Limit=1, Seed=11, NumRepeats=4, RepeatQuantile=0.5);
            testCase.verifyEqual(size(repeated.ChallengedPrediction), [3 3 4]);
            testCase.verifyEqual(repeated.ChallengedPrediction(:, :, 1), first.ChallengedPrediction);
            stream.Substream = 6;   % repeat 3: substream 2*3
            E = randn(stream, 3, 4);
            testCase.verifyEqual(repeated.ChallengedPrediction(:, :, 3), ...
                X * b + (E * b) * [0 0.01 0.02], AbsTol=1e-12);
            criterion = repeated.RepeatCriterion;
            testCase.verifyEqual(criterion(:, 1), first.Summary.CriterionValue);
            s = repeated.Summary;
            testCase.verifyEqual(s.CriterionMean, mean(criterion, 2), AbsTol=1e-15);
            ordered = sort(criterion, 2);
            testCase.verifyEqual(s.CriterionUpper, ordered(:, 2));   % ceil(0.5*4) = 2nd smallest
            testCase.verifyEqual(s.CriterionValue, s.CriterionUpper);
            testCase.verifyEqual(s.NumRepeats, [4; 4; 4]);
            testCase.verifyEqual(s.NumEvaluations, [12; 12; 12]);
            testCase.verifyEqual(s.NumSamples, [3; 3; 3]);
            testCase.verifyEqual(s.Coverage, [1; 1; 1]);

            % Detector noise of repeat r comes from substream 2r-1.
            single = patworks.validation.challengeModel(model, X, "gain", 0.1, Limit=1, ...
                NoiseSD=1e-3, Seed=11);
            twice = patworks.validation.challengeModel(model, X, "gain", 0.1, Limit=1, ...
                NoiseSD=1e-3, Seed=11, NumRepeats=2);
            testCase.verifyEqual(twice.ChallengedPrediction(:, :, 1), single.ChallengedPrediction);
            stream.Substream = 3;
            noise = 1e-3 * randn(stream, 3, 4);
            testCase.verifyEqual(twice.ChallengedPrediction(:, 1, 2), (X + noise) * b, AbsTol=1e-12);

            % Without a random element the repeats are identical.
            fixed = patworks.validation.challengeModel(model, X, "gain", 0.1, Limit=1, NumRepeats=3);
            testCase.verifyEqual(fixed.ChallengedPrediction(:, :, 3), fixed.ChallengedPrediction(:, :, 1));
            testCase.verifyEqual(fixed.Summary.NumFailedSamples, [0; 0]);
        end

        function combinedDisturbanceFollowsThePhysicalOrder(testCase)
            % Gain then offset: change = g*X*b + o*sum(b), with g = 0.5s,
            % o = 0.2s, X*b = [0; 3] and sum(b) = 5. Offset first would add
            % g*o*sum(b) = 0.5*s^2.
            X = [1 0 2 1 0; 0 1 1 2 1];
            b = [1; 2; 0; -1; 3];
            model = testSupport.FunctionPredictor(@(Z) Z * b - 1);
            r = patworks.validation.challengeModel(model, X, "combined", [-1 1], Limit=100, ...
                Combination=struct('offset', 0.2, 'gain', 0.5));
            testCase.verifyEqual(r.Change, [-1 0 1; -2.5 0 2.5], AbsTol=1e-12);
            offsetFirst = [-0.5 0 1.5; -2 0 3];
            testCase.verifyGreaterThan(max(abs(r.Change - offsetFirst), [], 'all'), 0.4);
            swapped = patworks.validation.challengeModel(model, X, "combined", [-1 1], Limit=100, ...
                Combination=struct('gain', 0.5, 'offset', 0.2));
            testCase.verifyEqual(swapped.ChallengedPrediction, r.ChallengedPrediction);
            testCase.verifyEqual(r.Design.Order, "broadening -> shift -> gain -> offset -> tilt -> noise");

            % Every component against a manual sequential application.
            P = 40;
            a = 1:P;
            X = [sin(a / 3) + 2; cos(a / 5) + 1];
            w = [0, linspace(-1, 1, P - 1)].';
            model = testSupport.FunctionPredictor(@(Z) Z * w);
            combination = struct('noise', 0.01, 'offset', 0.05, 'gain', 0.1, 'shift', 1, 'broadening', 2);
            r = patworks.validation.challengeModel(model, X, "combined", 1, Limit=100, ...
                RequiredChannels=2:P, Combination=combination, Seed=3);
            sigma = 2 / (2 * sqrt(2 * log(2)));
            W = zeros(P);
            for j = 1:P
                near = abs(a - j) <= 8 * sigma;
                kernel = exp(-(a(near) - j).^2 / (2 * sigma^2));
                W(j, near) = kernel / sum(kernel);
            end
            manual = X * W.';                            % broadening, FWHM 2
            manual = [NaN(2, 1), manual(:, 1:P - 1)];    % shift +1: channel 1 lost
            manual = manual * 1.1 + 0.05;                % gain, then offset
            stream = RandStream('mrg32k3a', 'Seed', 3);
            stream.Substream = 2;
            manual = manual + 0.01 * randn(stream, 2, P);  % noise
            manual(:, 1) = X(:, 1);                      % lost, not required: undisturbed
            testCase.verifyEqual(r.ChallengedPrediction(:, 2), manual * w, AbsTol=1e-12);
            testCase.verifyEqual(r.LostChannelIndex{2}, 1);
            testCase.verifyEqual(r.EdgeChannelIndex{2}, [1 2 3 38 39 40]);
            testCase.verifyEqual(r.Design.Combination.shift, 1);
            testCase.verifyEqual(r.Design.Combination.tilt, 0);
        end

        function invalidCombinationsAndSeveritiesAreRejected(testCase)
            X = magic(4);
            model = testSupport.FunctionPredictor(@(Z) sum(Z, 2));
            id = "patworks:validation:";
            challenge = @(kind, grid, combination) patworks.validation.challengeModel(model, X, ...
                kind, grid, 'Limit', 1, 'Combination', combination);
            testCase.verifyError(@() challenge("combined", 1, struct()), id + "InvalidCombination");
            testCase.verifyError(@() challenge("gain", 0.1, struct('gain', 1)), id + "InvalidCombination");
            testCase.verifyError(@() challenge("combined", 1, struct('blur', 1)), id + "InvalidCombination");
            testCase.verifyError(@() challenge("combined", 1, struct('gain', [1 2])), id + "InvalidCombination");
            testCase.verifyError(@() challenge("combined", 1, struct('gain', NaN)), id + "InvalidCombination");
            testCase.verifyError(@() challenge("broadening", -1, struct()), id + "InvalidSeverity");
            testCase.verifyError(@() challenge("noise", -0.1, struct()), id + "InvalidSeverity");
            testCase.verifyError(@() challenge("combined", [-1 1], struct('broadening', 1)), ...
                id + "InvalidSeverity");
            testCase.verifyError(@() challenge("combined", 2, struct('gain', -0.5)), id + "InvalidSeverity");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "broadening", 1, ...
                'Limit', 1, 'Axis', [1 3 2 4]), id + "UnsupportedAxis");
        end

        function plotShowsTheResponseCurveAndAlarmRates(testCase)
            % Silent shift failures, no passing range to shade.
            [model, Xcal, Xt] = ModelChallengeTest.shiftConfoundedCase();
            r = patworks.validation.challengeModel(model, Xt, "shift", [-1 1], ...
                Limit=0.1, RequiredChannels=4:28, CalibrationX=Xcal);
            fig = patworks.validation.plotChallenge(r, Visible="off");
            testCase.addTeardown(@close, fig);
            testCase.verifyNumElements(findobj(fig, 'Type', 'axes'), 2);
            response = findobj(fig, 'Tag', 'PATworksChallengeResponse');
            alarms = findobj(fig, 'Tag', 'PATworksChallengeAlarms');
            testCase.verifyEqual(string(response.Legend.String), ...
                ["MaxAbsChange" "Limit 0.1" "Failed, silent or partly silent (no alarm)"]);
            testCase.verifyEqual(string(alarms.Legend.String), ["Failed scans" ...
                "Any alarm (T² or Q)" "T² alarms" "Q alarms" ...
                "Nominal false-alarm rate per statistic (0.05)"]);
            curve = findobj(response, 'Type', 'line', 'DisplayName', 'MaxAbsChange');
            testCase.verifyEqual(curve.YData(:), r.Summary.CriterionValue);
            rate = findobj(alarms, 'Type', 'line', 'DisplayName', 'Failed scans');
            testCase.verifyEqual(rate.YData(:), r.Summary.FailureRate);
            testCase.verifyEqual(r.Summary.FailureRate, [1; 0; 1]);
            testCase.verifyEqual(r.Summary.AlarmRate, [0; 0; 0]);
            testCase.verifyEmpty(findall(response, 'Type', 'constantregion'));

            % A failure without diagnostics and a passing range on one side.
            X = [1 2 3; 2 0 1; 0 1 1];
            linear = testSupport.FunctionPredictor(@(Z) Z * [1; 0; -1] + 5);
            r = patworks.validation.challengeModel(linear, X, "gain", [0.25 -0.5], Limit=0.6);
            fig = patworks.validation.plotChallenge(r, Visible="off");
            testCase.addTeardown(@close, fig);
            response = findobj(fig, 'Tag', 'PATworksChallengeResponse');
            alarms = findobj(fig, 'Tag', 'PATworksChallengeAlarms');
            testCase.verifyEqual(string(response.Legend.String), ["Contiguous passing range" ...
                "MaxAbsChange" "Limit 0.6" "Failed, diagnostics not assessed"]);
            testCase.verifyEqual(string(alarms.Legend.String), "Failed scans");
            region = findall(response, 'Type', 'constantregion');
            testCase.verifyNumElements(region, 1);
            testCase.verifyEqual(region.Value, [0 0.25]);

            % Abstentions on both sides; the range is shaded on each side
            % with one legend entry.
            X = (1:5).' + (1:21) / 10;
            b = [0; (1:19).' / 19; 0];
            model = testSupport.FunctionPredictor(@(Z) Z * b);
            r = patworks.validation.challengeModel(model, X, "shift", -3:3, ...
                Limit=100, RequiredChannels=2:20);
            fig = patworks.validation.plotChallenge(r, Visible="off");
            testCase.addTeardown(@close, fig);
            response = findobj(fig, 'Tag', 'PATworksChallengeResponse');
            testCase.verifyEqual(string(response.Legend.String), ["Contiguous passing range" ...
                "MaxAbsChange" "Limit 100" "Abstention (no prediction; drawn at the limit)"]);
            testCase.verifyNumElements(findall(response, 'Type', 'constantregion'), 2);
            marker = findobj(response, 'Type', 'line', 'Marker', 'diamond');
            testCase.verifyEqual(marker.XData(:), [-3; -2; 2; 3]);

            % Repeats: the judged quantile and the mean.
            X = [1 2 3 4; 0 1 0 1; 2 2 1 1];
            model = testSupport.FunctionPredictor(@(Z) Z * [1; -1; 2; 0.5]);
            r = patworks.validation.challengeModel(model, X, "noise", [0.01 0.02], ...
                Limit=1, NumRepeats=3);
            fig = patworks.validation.plotChallenge(r, Visible="off");
            testCase.addTeardown(@close, fig);
            response = findobj(fig, 'Tag', 'PATworksChallengeResponse');
            testCase.verifyEqual(string(response.Legend.String), ["Contiguous passing range" ...
                "MaxAbsChange, 0.95 quantile of 3 repeats (judged)" ...
                "MaxAbsChange, mean of 3 repeats" "Limit 1"]);

            testCase.verifyError(@() patworks.validation.plotChallenge(struct('Summary', 1), ...
                'Visible', "off"), "patworks:validation:InvalidChallengeResult");
        end

        function unsupportedAxisIsAnError(testCase)
            X = magic(6);
            model = testSupport.FunctionPredictor(@(Z) sum(Z, 2));
            challenge = @(kind, ax) patworks.validation.challengeModel(model, X, kind, 0.5, ...
                'Limit', 1, 'Axis', ax);
            testCase.verifyError(@() challenge("shift", [1 2 3 5 4 6]), "patworks:validation:UnsupportedAxis");
            testCase.verifyError(@() challenge("shift", [1 1 2 3 4 5]), "patworks:validation:UnsupportedAxis");
            testCase.verifyError(@() challenge("tilt", [1 2 3 5 4 6]), "patworks:validation:UnsupportedAxis");
            testCase.verifyError(@() challenge("shift", 1:5), "patworks:validation:AxisMismatch");
            % Gain and offset do not use the axis.
            r = challenge("gain", [1 2 3 5 4 6]);
            testCase.verifyEqual(r.Severity, [0 0.5]);
        end

        function requiredChannelsMustNotInfluence(testCase)
            X = magic(5);
            model = testSupport.FunctionPredictor(@(Z) Z * [1; 1; 0; 0; 0]);
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "shift", 1, ...
                'Limit', 1, 'RequiredChannels', 2:4), "patworks:validation:RequiredChannelsInfluence");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "shift", 1, ...
                'Limit', 1, 'RequiredChannels', 0:2), "patworks:validation:InvalidRequiredChannels");
        end

        function lowerNominalRMSEPDoesNotOutrankAMandatoryFailure(testCase)
            % A: exact at nominal (RMSEP 0), fails only at s = 0.1, inside the
            % mandatory range; passes 6 of 7 severities. B: RMSEP 0.1, fails
            % at |s| >= 0.2, outside it; passes 3 of 7. B is preferred.
            y = [2; 4; 6; 8];
            X = [y, ones(4, 1)];
            a = testSupport.FunctionPredictor(@(Z) Z(:, 1) ./ Z(:, 2) + ...
                10 * (Z(:, 2) - 1 > 0.05 & Z(:, 2) - 1 < 0.15));
            b = testSupport.FunctionPredictor(@(Z) Z(:, 1) ./ Z(:, 2) + 0.1 + ...
                10 * (abs(Z(:, 2) - 1) > 0.15));
            grid = [-0.3 -0.2 -0.1 0 0.1 0.2 0.3];
            challenge = @(model, limit) patworks.validation.challengeModel(model, X, "gain", grid, ...
                'Limit', limit, 'Y', y, 'MandatoryRange', [-0.1 0.1]);
            ra = challenge(a, 0.3);
            rb = challenge(b, 0.3);
            testCase.verifyEqual(nnz(ra.Summary.Status == "pass"), 6);
            testCase.verifyEqual(nnz(rb.Summary.Status == "pass"), 3);
            c = patworks.validation.compareChallenges(ra, rb, Names=["accurate" "robust"]);
            p = c.Procedures;
            testCase.verifyEqual(p.Qualified, [false; true]);
            testCase.verifyEqual(p.NominalRMSEP, [0; 0.1], AbsTol=1e-12);
            testCase.verifyEqual(p.MandatoryTested, [3; 3]);
            testCase.verifyEqual(p.MandatoryPassed, [2; 3]);
            testCase.verifyEqual(p.FirstMandatoryFailure(1), 0.1);
            testCase.verifyTrue(isnan(p.FirstMandatoryFailure(2)));
            testCase.verifyTrue(isnan(p.Rank(1)));
            testCase.verifyEqual(p.Rank(2), 1);
            testCase.verifyEqual(c.Recommended, "robust");
            testCase.verifyTrue(contains(c.Decision, "disqualified"));
            testCase.verifyEqual(c.BySeverity.StatusA(5), "fail");
            testCase.verifyEqual(ra.MandatoryFailures, 0.1);
            testCase.verifyTrue(rb.Qualified);

            rc = challenge(b, 0.2);
            testCase.verifyError(@() patworks.validation.compareChallenges(ra, rc), ...
                "patworks:validation:ChallengeMismatch");
            testCase.verifyError(@() patworks.validation.compareChallenges(ra, struct('Summary', 1)), ...
                "patworks:validation:InvalidChallengeResult");
        end

        function isolatedLaterPassDoesNotBridgeAFailure(testCase)
            % The prediction jumps by 1 at s = -0.03, 0.02 and 0.04 only.
            step = testSupport.FunctionPredictor(@(Z) double(ismember(round(100 * (Z(:, 1) - 1)), [2 4 -3])));
            X = ones(3, 2);
            grid = [-0.04 -0.03 -0.02 -0.01 0 0.01 0.02 0.03 0.04];
            r = patworks.validation.challengeModel(step, X, "gain", grid, Limit=0.5);
            testCase.verifyEqual(r.Summary.Status.', ...
                ["pass" "fail" "pass" "pass" "pass" "pass" "fail" "pass" "fail"]);
            bounds = r.Boundaries;
            testCase.verifyEqual(bounds.Direction, ["lower"; "upper"]);
            testCase.verifyEqual(bounds.LastPassingSeverity, [-0.02; 0.01]);
            testCase.verifyEqual(bounds.FirstFailingSeverity, [-0.03; 0.02]);
            testCase.verifyEqual(bounds.PassesBeyondFailure, [1; 1]);
            testCase.verifyEqual(bounds.Resolved, [true; true]);
            testCase.verifyEqual(bounds.TestedExtreme, [-0.04; 0.04]);
            testCase.verifyEqual(r.PassingRange, [-0.02 0.01]);

            % No failure on the grid: the tested boundary, not a limit.
            r = patworks.validation.challengeModel(step, X, "gain", [-0.01 0.01], Limit=0.5);
            testCase.verifyEqual(r.Boundaries.Resolved, [false; false]);
            testCase.verifyTrue(all(isnan(r.Boundaries.FirstFailingSeverity)));
            testCase.verifyEqual(r.PassingRange, [-0.01 0.01]);
            testCase.verifyTrue(all(contains(r.Boundaries.Interpretation, "unresolved")));

            % One side only.
            r = patworks.validation.challengeModel(step, X, "gain", [0.01 0.02], Limit=0.5);
            testCase.verifyEqual(r.Boundaries.Tested, [false; true]);
            testCase.verifyEqual(r.PassingRange, [0 0.01]);

            % Nominal itself fails: no passing range.
            r = patworks.validation.challengeModel(step, X, "gain", [-0.01 0.01], Limit=0.5, ...
                Criterion="MaxRMSEP", Y=[10; 10; 10]);
            testCase.verifyTrue(all(isnan(r.PassingRange)));
            testCase.verifyEqual(r.Boundaries.FirstFailingSeverity, [0; 0]);
        end

        function invalidInputsRaiseValidationErrors(testCase)
            X = magic(4);
            model = testSupport.FunctionPredictor(@(Z) sum(Z, 2));
            id = "patworks:validation:";
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "gain", 0.1), ...
                id + "InvalidLimit");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "gain", -1, 'Limit', 1), ...
                id + "InvalidSeverity");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "gain", 0.1, ...
                'Limit', 1, 'Criterion', "MaxRMSEP"), id + "MissingReferences");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "gain", 0.1, ...
                'Limit', 1, 'Y', [1 2]), id + "ResponseMismatch");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "gain", 0.1, ...
                'Limit', 1, 'MandatoryRange', [0.1 0.2]), id + "InvalidMandatoryRange");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "gain", 0.1, ...
                'Limit', 1, 'CalibrationX', X), id + "DiagnosticsUnavailable");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "gain", 0.1, ...
                'Limit', 1, 'CalibrationX', ones(4, 3)), id + "CalibrationMismatch");
            testCase.verifyError(@() patworks.validation.challengeModel(model, X, "gain", 0.1, ...
                'Limit', 1, 'Response', 2), id + "InvalidResponse");
            testCase.verifyError(@() patworks.validation.challengeModel(42, X, "gain", 0.1, 'Limit', 1), ...
                id + "UnfittedModel");
            testCase.verifyError(@() patworks.validation.challengeModel( ...
                patworks.regression.PLS(NumComponents=1), X, "gain", 0.1, 'Limit', 1), id + "UnfittedModel");
        end
    end

    methods (Static, Access = private)
        function [model, Xcal, Xtest] = shiftConfoundedCase()
            % The data of tools/reference_model_challenge.py: a Gaussian band
            % (SD 4 channels) whose height c and position d vary during
            % calibration, y = c + 0.2 d, a small deterministic ripple, and a
            % 3-LV PLS on channels 4..28.
            channels = 1:31;
            band = @(c, d) c * exp(-(channels - 16 - d).^2 / (2 * 4^2));
            concentrations = [0.6 0.8 1.0 1.2 1.4];
            positions = -2:0.5:2;
            Xcal = zeros(45, 31);
            y = zeros(45, 1);
            i = 0;
            for c = concentrations
                for d = positions
                    i = i + 1;
                    Xcal(i, :) = band(c, d) + 0.002 * sin(7 * i + 3 * channels);
                    y(i) = c + 0.2 * d;
                end
            end
            Xtest = [band(1, -0.5); band(1, 0); band(1, 0.5)];
            model = fit(patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=4:28), ...
                patworks.regression.PLS(NumComponents=3)}), Xcal, y);
        end
    end
end
