classdef GaussianProcessTest < matlab.unittest.TestCase
    %GaussianProcessTest - Native Gaussian process regression
    %   Interpolation with tiny noise, predictive SD behaviour, the log
    %   marginal likelihood and its analytic gradient against independent
    %   computations, optimiser reproducibility, intervals and the estimator
    %   contract (SpectralData, value semantics, errors).

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function interpolatesNoiseFreeDataWithTinyNoise(testCase)
            x = linspace(0, 1, 8).';
            y = sin(2 * pi * x);
            for kernel = ["squaredexponential", "matern32", "matern52"]
                model = patworks.regression.GaussianProcess(Kernel=kernel, Optimize=false, ...
                    Scale=false, LengthScale=0.3, SignalSD=1, NoiseSD=1e-5).fit(x, y);
                [yp, sd] = model.predict(x);
                testCase.verifyEqual(yp, y, AbsTol=1e-3, kernel);
                testCase.verifyLessThan(sd, 1e-2 * std(y), kernel);
                % SD grows between the samples and returns to the prior far away.
                [~, sdMid] = model.predict((x(1:end-1) + x(2:end)) / 2);
                testCase.verifyGreaterThan(sdMid, max(sd), kernel);
                [ypFar, sdFar] = model.predict(50);
                testCase.verifyEqual(sdFar, std(y) * sqrt(1 + 1e-10), RelTol=1e-6, kernel);
                testCase.verifyEqual(ypFar, mean(y), AbsTol=1e-6, kernel);
                [~, sdLatent] = model.predict(x, IncludeNoise=false);
                testCase.verifyLessThanOrEqual(sdLatent, sd + 1e-15);
            end
        end

        function logMarginalLikelihoodMatchesTheGaussianDensity(testCase)
            [x, y] = smoothData(15);
            ell = 0.4; sf = 1.3; sn = 0.2;
            model = patworks.regression.GaussianProcess(Optimize=false, Scale=false, ...
                LengthScale=ell, SignalSD=sf, NoiseSD=sn).fit(x, y);
            % Independent: the response is N(mean(y), s^2*(K + sn^2 I)) on the
            % standardized scale s = std(y).
            s = std(y);
            distance = (x(:, 1) - x(:, 1).').^2 + (x(:, 2) - x(:, 2).').^2;
            covariance = s^2 * (sf^2 * exp(-distance / (2 * ell^2)) + sn^2 * eye(numel(y)));
            r = y - mean(y);
            expected = -0.5 * (r.' * (covariance \ r)) - 0.5 * log(det(covariance)) - ...
                numel(y) / 2 * log(2 * pi);
            testCase.verifyEqual(model.LogMarginalLikelihood, expected, RelTol=1e-10);
            testCase.verifyEqual(model.SignalSD, sf * s, RelTol=1e-14);
            testCase.verifyEqual(model.NoiseSD, sn * s, RelTol=1e-14);
            % Prediction mean: k*' (K + sn^2 I)^-1 r + mean(y).
            query = [0.1 -0.3; 0.7 0.2];
            kq = sf^2 * exp(-((query(:, 1) - x(:, 1).').^2 + (query(:, 2) - x(:, 2).').^2) / (2 * ell^2));
            mu = mean(y) + s^2 * kq * (covariance \ r);
            testCase.verifyEqual(model.predict(query), mu, AbsTol=1e-10);
        end

        function gradientMatchesFiniteDifferences(testCase)
            [x, y] = smoothData(12);
            z = (y - mean(y)) / std(y);
            for kernel = ["squaredexponential", "matern32", "matern52"]
                for isARD = [false true]
                    if isARD
                        theta = log([0.7; 1.4; 1.1; 0.3]);
                    else
                        theta = log([0.8; 1.1; 0.3]);
                    end
                    [~, analytic] = patworks.regression.internal.gpLogLikelihood(theta, x, z, kernel, isARD);
                    numeric = zeros(size(theta));
                    h = 1e-6;
                    for k = 1:numel(theta)
                        step = zeros(size(theta));
                        step(k) = h;
                        numeric(k) = (patworks.regression.internal.gpLogLikelihood(theta + step, x, z, kernel, isARD) - ...
                            patworks.regression.internal.gpLogLikelihood(theta - step, x, z, kernel, isARD)) / (2 * h);
                    end
                    testCase.verifyEqual(analytic, numeric, AbsTol=1e-6 * max(1, norm(numeric, Inf)), ...
                        sprintf('%s ARD=%d', kernel, isARD));
                end
            end
        end

        function optimisationImprovesTheLikelihoodAndIsSeeded(testCase)
            [x, y] = smoothData(25);
            stream = RandStream.getGlobalStream();
            state = stream.State;
            fixed = patworks.regression.GaussianProcess(Optimize=false).fit(x, y);
            tuned = patworks.regression.GaussianProcess().fit(x, y);
            testCase.verifyEqual(stream.State, state);
            testCase.verifyGreaterThanOrEqual(tuned.LogMarginalLikelihood, fixed.LogMarginalLikelihood);
            again = patworks.regression.GaussianProcess().fit(x, y);
            testCase.verifyEqual(again.LengthScale, tuned.LengthScale);
            testCase.verifyEqual(again.predict(x), tuned.predict(x));
            ard = patworks.regression.GaussianProcess(ARD=true, Kernel="matern52").fit(x, y);
            testCase.verifySize(ard.LengthScale, [1 2]);
            testCase.verifyGreaterThan(ard.score(x, y), 0.9);
            testCase.verifyNumElements(tuned.Models{1}.Optimization, 3);
            testCase.verifyGreaterThanOrEqual(tuned.NoiseSD, 1e-4 * std(y) * (1 - 1e-12));
        end

        function predictIntervalUsesTheNormalQuantile(testCase)
            [x, y] = smoothData(20);
            model = patworks.regression.GaussianProcess().fit(x, y);
            [lo, hi, yp, info] = model.predictInterval(x(1:5, :) + 0.05, Coverage=0.9);
            [expected, sd] = model.predict(x(1:5, :) + 0.05);
            testCase.verifyEqual(yp, expected);
            testCase.verifyEqual(info.SD, sd);
            testCase.verifyEqual(info.Quantile, 1.6448536269514722, RelTol=1e-12);
            testCase.verifyEqual(hi - lo, 2 * 1.6448536269514722 * sd, RelTol=1e-12);
            testCase.verifyTrue(all(lo <= yp & yp <= hi));
        end

        function multipleResponsesGetTheirOwnHyperparameters(testCase)
            [x, y] = smoothData(20);
            Y = [y, 10 * x(:, 1) - 3];
            both = patworks.regression.GaussianProcess(NumRestarts=0).fit(x, Y);
            second = patworks.regression.GaussianProcess(NumRestarts=0).fit(x, Y(:, 2));
            testCase.verifySize(both.predict(x), size(Y));
            testCase.verifyEqual(both.predict(x(1:3, :)) * [0; 1], second.predict(x(1:3, :)), AbsTol=1e-10);
            data = both.diagnostics(x, Y);
            testCase.verifySize(data.StandardizedResiduals, size(Y));
            testCase.verifySize(data.PredictionSD, size(Y));
        end

        function spectralDataPipelineAndValueSemantics(testCase)
            d = spectra();
            template = patworks.regression.GaussianProcess(NumRestarts=0);
            fromData = template.fit(d);
            fromMatrix = template.fit(d.X, d.Y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(d.X), AbsTol=1e-12);
            testCase.verifyEqual(fromData.score(d), fromMatrix.score(d.X, d.Y), AbsTol=1e-12);
            pipe = patworks.Pipeline({patworks.decomposition.PCA(NumComponents=3), ...
                patworks.regression.GaussianProcess(ARD=true, NumRestarts=0)}).fit(d);
            testCase.verifyTrue(isfinite(pipe.score(d)));
            cv = patworks.modelSelection.crossValidate(patworks.Pipeline({ ...
                patworks.decomposition.PCA(NumComponents=3), ...
                patworks.regression.GaussianProcess(NumRestarts=0)}), d, ...
                FoldIDs=repmat((1:4).', 5, 1), Scoring="rmse", NJobs=1);
            testCase.verifyTrue(isfinite(cv.PooledScore));
        end

        function errorsHaveIdentifiers(testCase)
            d = spectra();
            template = patworks.regression.GaussianProcess();
            testCase.verifyError(@() template.predict(d.X), 'patworks:estimator:NotFitted');
            fitted = patworks.regression.GaussianProcess(NumRestarts=0).fit(d);
            testCase.verifyError(@() fitted.predict(d.X(:, 1:2)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() patworks.regression.GaussianProcess(NoiseSD=-1), ...
                'patworks:regression:InvalidHyperparameter');
            testCase.verifyError(@() patworks.regression.GaussianProcess(LengthScale=[1 2]), ...
                'patworks:regression:InvalidHyperparameter');
            testCase.verifyError(@() patworks.regression.GaussianProcess(ARD=true, LengthScale=[1 2]).fit(d), ...
                'patworks:regression:InvalidHyperparameter');
            testCase.verifyError(@() template.fit(d.X), 'patworks:estimator:MissingResponses');
        end
    end
end

function [x, y] = smoothData(n)
    stream = RandStream('mrg32k3a', 'Seed', 21);
    x = 2 * rand(stream, n, 2) - 1;
    y = sin(2 * x(:, 1)) + 0.5 * x(:, 2).^2 + 0.05 * randn(stream, n, 1);
end

function d = spectra()
    n = 20; p = 8;
    t = (1:n).'; v = 1:p;
    X = sin(0.37 * t * v / p + 0.2 * v) + 0.3 * cos(0.9 * t + 0.5 * v) + 0.05 * t / n;
    y = X * linspace(1, -0.5, p).' + 0.02 * sin(2.3 * t);
    d = patworks.SpectralData(X, Axis=1100 + 25 * (0:p-1), AxisName="Wavelength", ...
        AxisUnits="nm", Y=y, ResponseNames="API");
end
