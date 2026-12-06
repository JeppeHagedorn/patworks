classdef SmoothingExtensionsTest < matlab.unittest.TestCase
    %SmoothingExtensionsTest - Automatic Whittaker lambda, P-splines, wavelets, LOWESS, Gaussian
    %   Closed forms and independent dense computations on small problems.

    properties (TestParameter)
        waveletName = {"haar", "db2", "db3", "db4", "db5", "db6", "db7", "db8", ...
            "sym4", "sym5", "sym6", "sym7", "sym8"}
        extension = {"periodic", "symmetric"}
    end

    methods (Test)
        % ---------------------------------------------------------------
        % Whittaker
        function numericLambdaMatchesClosedForm(testCase)
            X = noisySignals(0.05, 2, 60);
            fitted = fit(patworks.preprocessing.WhittakerFilter(Lambda=100), X);
            D = diff(eye(60), 2);
            expected = ((eye(60) + 100 * (D.' * D)) \ X.').';
            testCase.verifyEqual(transform(fitted, X), expected, AbsTol=1e-10);
            testCase.verifyEqual(fitted.FittedLambda, 100);
            [lambdas, criteria] = selectLambda(fitted, X);
            testCase.verifyEqual(lambdas, [100; 100]);
            testCase.verifyEmpty(criteria);
        end

        function selectedInverseMatchesDenseInverse(testCase)
            n = 40;
            D = diff(eye(n), 2);
            w = linspace(0.2, 1.5, n);
            A = sparse(diag(w) + 10 * (D.' * D));
            L = chol(A, 'lower');
            band = patworks.preprocessing.internal.bandedSelectedInverse(L, 2);
            Z = inv(full(A));
            for d = 0:2
                testCase.verifyEqual(band(1:n-d, d+1), diag(Z, -d), AbsTol=1e-12);
            end
        end

        function gcvChoosesLargerLambdaForNoisierData(testCase)
            quiet = noisySignals(0.01, 1, 300);
            noisy = noisySignals(0.1, 1, 300);
            for criterion = ["gcv", "cv"]
                fitted = fit(patworks.preprocessing.WhittakerFilter(Lambda=criterion), quiet);
                lambdas = selectLambda(fitted, [quiet; noisy]);
                testCase.verifyGreaterThan(lambdas(2), lambdas(1));
                % GCV against a dense computation of the criterion on the gridValues.
                [~, criteria] = selectLambda(fitted, noisy);
                testCase.verifySize(criteria, [1 numel(fitted.LambdaGrid)]);
            end
            fitted = fit(patworks.preprocessing.WhittakerFilter(Lambda="gcv", LambdaGrid=[1 1e2 1e4]), noisy);
            [~, criteria] = selectLambda(fitted, noisy);
            D = diff(eye(300), 2);
            gridValues = [1 1e2 1e4];
            expected = zeros(1, 3);
            for k = 1:3
                H = inv(eye(300) + gridValues(k) * (D.' * D));
                r = noisy - (H * noisy.').';
                expected(k) = mean(r.^2) / (1 - trace(H) / 300)^2;
            end
            testCase.verifyEqual(criteria, expected, RelTol=1e-8);
        end

        function autoLambdaOutputsUseChosenLambda(testCase)
            X = [noisySignals(0.01, 1, 200); noisySignals(0.1, 1, 200)];
            perSpectrum = fit(patworks.preprocessing.WhittakerFilter(Lambda="gcv"), X);
            testCase.verifyTrue(isnan(perSpectrum.FittedLambda));
            lambdas = selectLambda(perSpectrum, X);
            Y = transform(perSpectrum, X);
            for row = 1:2
                fixed = fit(patworks.preprocessing.WhittakerFilter(Lambda=lambdas(row)), X);
                testCase.verifyEqual(Y(row, :), transform(fixed, X(row, :)), AbsTol=1e-10);
            end
            shared = fit(patworks.preprocessing.WhittakerFilter(Lambda="cv", LambdaScope="calibration"), X);
            testCase.verifyTrue(ismember(shared.FittedLambda, shared.LambdaGrid));
            fixed = fit(patworks.preprocessing.WhittakerFilter(Lambda=shared.FittedLambda), X);
            testCase.verifyEqual(transform(shared, X), transform(fixed, X));
        end

        function whittakerRejectsBadLambda(testCase)
            testCase.verifyError(@() patworks.preprocessing.WhittakerFilter(Lambda="aic"), ...
                'patworks:preprocessing:InvalidLambda');
            testCase.verifyError(@() patworks.preprocessing.WhittakerFilter(Lambda=0), ...
                'patworks:preprocessing:InvalidLambda');
        end

        % ---------------------------------------------------------------
        % P-splines
        function psplineInterpolatesCubicWithoutPenalty(testCase)
            x = linspace(0, 2, 200);
            cubic = 1 + 2 * x - 3 * x.^2 + 0.5 * x.^3;
            fitted = fit(patworks.preprocessing.PSplineSmoother(NumKnots=21, Lambda=0, Axis=x), cubic);
            testCase.verifyEqual(transform(fitted, cubic), cubic, AbsTol=1e-9);
            testCase.verifyEqual(fitted.NumBasis, 23);
        end

        function psplineLargeLambdaGivesLeastSquaresLine(testCase)
            x = linspace(0, 1, 150);
            y = sin(3 * x) + x.^2;
            fitted = fit(patworks.preprocessing.PSplineSmoother(NumKnots=30, Lambda=1e9, Axis=x), y);
            straight = [ones(150, 1), x(:)] * ([ones(150, 1), x(:)] \ y(:));
            testCase.verifyEqual(transform(fitted, y), straight.', AbsTol=1e-3);
        end

        function psplineBasisPartitionsUnity(testCase)
            x = sort([0, 1, rand(RandStream("mt19937ar", "Seed", 4), 1, 50)]);
            [values, first, B] = patworks.preprocessing.internal.uniformBSplineBasis(x, 0, 1, 7, 3);
            testCase.verifyEqual(full(sum(B, 2)), ones(52, 1), AbsTol=1e-14);
            testCase.verifyEqual(sum(values, 2), ones(52, 1), AbsTol=1e-14);
            testCase.verifyLessThanOrEqual(max(first) + 3, 10);
        end

        function psplineGcvAndUnevenAxis(testCase)
            stream = RandStream("mt19937ar", "Seed", 8);
            x = sort(rand(stream, 1, 250));
            clean = sin(2 * pi * x);
            X = [clean + 0.01 * randn(stream, 1, 250); clean + 0.1 * randn(stream, 1, 250)];
            d = patworks.SpectralData(X, Axis=x);
            fitted = fit(patworks.preprocessing.PSplineSmoother(NumKnots=40, Lambda="gcv"), d);
            testCase.verifyEqual(fitted.FittedAxis, x);
            lambdas = selectLambda(fitted, X);
            testCase.verifyGreaterThan(lambdas(2), lambdas(1));
            out = transform(fitted, d);
            testCase.verifyLessThan(sqrt(mean((out.X(2, :) - clean).^2)), ...
                sqrt(mean((X(2, :) - clean).^2)));
        end

        % ---------------------------------------------------------------
        % Wavelets
        function waveletPerfectReconstruction(testCase, waveletName, extension)
            h = patworks.preprocessing.internal.waveletFilter(waveletName);
            testCase.verifyEqual(sum(h), sqrt(2), AbsTol=1e-14);
            testCase.verifyEqual(sum(h.^2), 1, AbsTol=1e-14);
            stream = RandStream("mt19937ar", "Seed", 1);
            for n = [128 101]
                X = randn(stream, 3, n);
                levels = floor(log2(n));
                c = patworks.preprocessing.internal.waveletDecompose(X, h, levels, extension);
                Xr = patworks.preprocessing.internal.waveletReconstruct(c);
                testCase.verifyEqual(Xr, X, AbsTol=1e-12);
            end
        end

        function waveletZeroThresholdIsIdentityAndDenoises(testCase)
            x = linspace(0, 1, 512);
            clean = exp(-((x - 0.3) / 0.01).^2) + 0.5 * exp(-((x - 0.7) / 0.08).^2);
            noise = 0.05 * randn(RandStream("mt19937ar", "Seed", 2), 1, 512);
            noisy = clean + noise;
            before = sqrt(mean(noise.^2));
            for threshold = ["visu", "sure"]
                for wavelet = ["sym8", "db4"]
                    step = patworks.preprocessing.WaveletDenoiser(Wavelet=wavelet, Threshold=threshold);
                    fitted = fit(step, noisy);
                    after = sqrt(mean((transform(fitted, noisy) - clean).^2));
                    testCase.verifyLessThan(after, 0.8 * before);
                end
            end
            fitted = fit(patworks.preprocessing.WaveletDenoiser(ThresholdRule="hard", NoiseEstimate="level"), noisy);
            [Z, details] = denoise(fitted, noisy);
            testCase.verifySize(details.Thresholds, [1 fitted.FittedLevel]);
            testCase.verifyEqual(details.Sigma, 0.05, RelTol=0.3);
            testCase.verifyEqual(Z, transform(fitted, noisy));
            % Noise-free piecewise-constant data: Haar details vanish, nothing changes.
            steps = repelem([1 3 2 5], 64);
            haar = fit(patworks.preprocessing.WaveletDenoiser(Wavelet="haar", Extension="periodic"), steps);
            testCase.verifyEqual(transform(haar, steps), steps, AbsTol=1e-12);
            testCase.verifyError(@() patworks.preprocessing.WaveletDenoiser(Wavelet="coif3"), ...
                'patworks:preprocessing:UnknownWavelet');
        end

        % ---------------------------------------------------------------
        % LOWESS and Gaussian
        function lowessReproducesLinesAndResistsSpikes(testCase)
            stream = RandStream("mt19937ar", "Seed", 6);
            x = sort(rand(stream, 1, 120)) * 10;
            straight = 3 - 0.4 * x;
            fitted = fit(patworks.preprocessing.LOWESSSmoother(Span=0.1, Axis=x), straight);
            testCase.verifyEqual(transform(fitted, straight), straight, AbsTol=1e-10);
            % Small noise keeps the robustness scale (6 * median |residual|) positive.
            spiky = straight + 0.01 * randn(stream, 1, 120);
            spiky(60) = spiky(60) + 5;
            plain = transform(fitted, spiky);
            robust = transform(fit(patworks.preprocessing.LOWESSSmoother(Span=0.1, ...
                RobustIterations=3, Axis=x), spiky), spiky);
            testCase.verifyGreaterThan(abs(plain(60) - straight(60)), 0.1);
            testCase.verifyLessThan(abs(robust(60) - straight(60)), 0.05);
            testCase.verifyError(@() fit(patworks.preprocessing.LOWESSSmoother(Axis=[1 3 2 4]), 1:4), ...
                'patworks:preprocessing:AxisNotMonotonic');
        end

        function gaussianMatchesDirectKernelAndAxisUnits(testCase)
            X = noisySignals(0.1, 2, 50);
            fitted = fit(patworks.preprocessing.GaussianSmoother(Sigma=1.5, Truncate=3), X);
            [ii, jj] = ndgrid(1:50, 1:50);
            K = exp(-0.5 * ((ii - jj) / 1.5).^2) .* (abs(ii - jj) <= 4.5);
            K = K ./ sum(K, 2);
            testCase.verifyEqual(transform(fitted, X), X * K.', AbsTol=1e-12);
            testCase.verifyEqual(transform(fitted, 7 * ones(1, 50)), 7 * ones(1, 50), AbsTol=1e-12);
            d = patworks.SpectralData(X, Axis=1000 + 0.5 * (1:50));
            inAxisUnits = transform(fit(patworks.preprocessing.GaussianSmoother(Sigma=0.75, Truncate=3), d), d);
            testCase.verifyEqual(inAxisUnits.X, transform(fitted, X), AbsTol=1e-12);
        end

        % ---------------------------------------------------------------
        % Shared contract
        function valueSemanticsAndSpectralData(testCase)
            X = noisySignals(0.05, 3, 128);
            d = patworks.SpectralData(X);
            steps = {patworks.preprocessing.WhittakerFilter(Lambda="gcv"), ...
                patworks.preprocessing.PSplineSmoother(NumKnots=20), ...
                patworks.preprocessing.WaveletDenoiser(), ...
                patworks.preprocessing.LOWESSSmoother(Span=0.2), ...
                patworks.preprocessing.GaussianSmoother(), ...
                patworks.preprocessing.SNIPBaseline(), ...
                patworks.preprocessing.TopHatBaseline(), ...
                patworks.preprocessing.IModPolyBaseline(Order=2), ...
                patworks.preprocessing.BEADS()};
            for k = 1:numel(steps)
                template = steps{k};
                fitted = fit(template, X);
                testCase.verifyFalse(template.IsFitted, class(template));
                testCase.verifyTrue(fitted.IsFitted, class(template));
                out = transform(fit(template, d), d);
                testCase.verifyClass(out, 'patworks.SpectralData');
                testCase.verifyEqual(out.X, transform(fitted, X), AbsTol=1e-12);
                testCase.verifyEqual(transform(fitted, X([3 1], :)), ...
                    [transform(fitted, X(3, :)); transform(fitted, X(1, :))], AbsTol=1e-10);
            end
        end
    end
end

function X = noisySignals(sigma, nRows, nFeatures)
    t = linspace(0, 1, nFeatures);
    clean = sin(2 * pi * t) + exp(-((t - 0.5) / 0.05).^2);
    stream = RandStream("mt19937ar", "Seed", 20261206);
    X = clean + sigma * randn(stream, nRows, nFeatures);
end
