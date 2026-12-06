classdef MixtureCalibrationFreeTest < matlab.unittest.TestCase
    %MixtureCalibrationFreeTest - Calibration-free IOT (CLS "iot") and PACLS
    %   Synthetic 4-component mixtures of overlapping Gaussian bands with a
    %   seeded RandStream. Expected values come from closed forms or an
    %   exhaustive support search, never from the code under test.

    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        % ---- IOT: CLS(Algorithm="iot") ---------------------------------
        function iotRecoversFractionsOnTheSimplex(testCase)
            d = mixtureSystem(40, 1e-3, 11);
            model = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=d.S, NJobs=1), d.S);
            [C, detail] = predict(model, d.X);
            testCase.verifyEqual(C, d.C, AbsTol=0.01);
            testCase.verifyEqual(sum(C, 2), ones(40, 1), AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(min(C, [], 'all'), 0);
            testCase.verifyEqual(detail.Scale, ones(40, 1));
            testCase.verifyEqual(detail.QResiduals, sum((d.X - C*d.S).^2, 2), AbsTol=1e-12);
            testCase.verifyGreaterThan(model.ConditionRatio, model.ConditionTolerance);
        end

        function iotEqualsClosedFormEqualityConstrainedLeastSquares(testCase)
            % Interior fractions: the nonnegativity bounds are inactive, so the
            % result is c = cu + a*(1 - sum(cu))/sum(a), cu = x*pinv(S), a = inv(S*S')*1.
            d = mixtureSystem(30, 1e-3, 12, 0.1);
            model = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=d.S, NJobs=1), d.S);
            cu = d.X * pinv(d.S);
            a = (d.S * d.S.') \ ones(4, 1);
            expected = cu + ((1 - sum(cu, 2)) / sum(a)) * a.';
            testCase.assertGreaterThan(min(expected, [], 'all'), 0);
            testCase.verifyEqual(predict(model, d.X), expected, AbsTol=1e-10);
        end

        function iotWithoutConstraintsActiveEqualsUnconstrainedCLS(testCase)
            % Closed noise-free mixtures: closure and bounds are inactive and
            % IOT, unconstrained CLS and the true fractions coincide.
            d = mixtureSystem(12, 0, 13);
            iot = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=d.S, NJobs=1), d.S);
            ls = fit(patworks.regression.CLS(Algorithm="ls", PureSpectra=d.S, NJobs=1), d.S);
            testCase.verifyEqual(predict(iot, d.X), predict(ls, d.X), AbsTol=1e-11);
            testCase.verifyEqual(predict(iot, d.X), d.C, AbsTol=1e-11);
        end

    end

    methods (Test, TestTags = {'Stochastic'})
        function iotActiveSetMatchesExhaustiveSupportSearch(testCase)
            d = mixtureSystem(14, 0.02, 14);
            C = d.C;
            C(1:5, 1) = 0;
            C(6:8, [2 4]) = 0;
            C = C ./ sum(C, 2);
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(140));
            X = C*d.S + 0.02*randn(stream, size(C, 1), size(d.S, 2));
            X(end+1, :) = -0.3*d.S(1, :) + 0.8*d.S(2, :) + 0.5*d.S(3, :);
            model = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=d.S, NJobs=1), d.S);
            actual = predict(model, X);
            testCase.verifyEqual(actual, exhaustiveSimplex(d.S, X), AbsTol=1e-8);
            testCase.verifyGreaterThanOrEqual(min(actual, [], 'all'), 0);
            testCase.verifyEqual(sum(actual, 2), ones(size(X, 1), 1), AbsTol=1e-12);
        end
    end

    methods (Test)

        function closureDoesNotRemoveAPathlengthFactorButEstimateScaleDoes(testCase)
            d = mixtureSystem(10, 0, 15, 0.2);
            X = 1.25 * (d.C * d.S);
            closed = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=d.S, NJobs=1), d.S);
            biased = predict(closed, X);
            testCase.verifyGreaterThan(max(abs(biased - d.C), [], 'all'), 1e-3);
            testCase.verifyEqual(sum(biased, 2), ones(10, 1), AbsTol=1e-12);

            scaled = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=d.S, ...
                EstimateScale=true, NJobs=1), d.S);
            [C, detail] = predict(scaled, X);
            testCase.verifyEqual(C, d.C, AbsTol=1e-10);
            testCase.verifyEqual(detail.Scale, 1.25 * ones(10, 1), AbsTol=1e-10);
            testCase.verifyEqual(detail.Reconstruction, X, AbsTol=1e-10);
            testCase.verifyEqual(predict(scaled, d.C * d.S), d.C, AbsTol=1e-10);
        end

        function illConditionedLibrariesRaiseTheDocumentedError(testCase)
            d = mixtureSystem(5, 0, 16);
            duplicate = d.S([1 2 3 1], :);
            testCase.verifyError(@() fit(patworks.regression.CLS(Algorithm="iot", ...
                PureSpectra=duplicate), duplicate), 'patworks:regression:IndistinguishableMixtures');
            nearly = d.S;
            nearly(4, :) = d.S(1, :) + 1e-11 * d.band(1450, 40);
            testCase.verifyError(@() fit(patworks.regression.CLS(Algorithm="iot", ...
                PureSpectra=nearly), nearly), 'patworks:regression:IndistinguishableMixtures');
            moderate = d.S;
            moderate(4, :) = d.S(1, :) + 1e-4 * d.band(1450, 40);
            model = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=moderate), moderate);
            testCase.verifyLessThan(model.ConditionRatio, 1e-3);
            testCase.verifyError(@() fit(patworks.regression.CLS(Algorithm="iot", ...
                PureSpectra=moderate, ConditionTolerance=1e-3), moderate), ...
                'patworks:regression:IndistinguishableMixtures');
            % Affinely but not linearly independent: fine closed, not with a free scale.
            S = [0 0; 2 0; 0 -3];
            fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=S), S);
            testCase.verifyError(@() fit(patworks.regression.CLS(Algorithm="iot", ...
                PureSpectra=S, EstimateScale=true), S), 'patworks:regression:IndistinguishableMixtures');
        end

        function iotAcceptsSpectralData(testCase)
            d = mixtureSystem(8, 1e-3, 17);
            library = patworks.SpectralData(d.S, Axis=d.axis, AxisUnits="nm");
            mixtures = patworks.SpectralData(d.X, Axis=d.axis, AxisUnits="nm");
            a = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=d.S, NJobs=1), library);
            b = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=d.S, NJobs=1), d.S);
            testCase.verifyEqual(predict(a, mixtures), predict(b, d.X), AbsTol=1e-14);
        end

        function estimateScaleNeedsIOT(testCase)
            testCase.verifyError(@() patworks.regression.CLS(Algorithm="ls", EstimateScale=true), ...
                'patworks:regression:ScaleNeedsClosure');
        end

        % ---- PACLS -------------------------------------------------------
        function zeroAugmentationEqualsCLS(testCase)
            d = interferentSystem(18);
            pacls = fit(patworks.regression.PACLS(), d.Xcal, d.Ccal);
            cls = fit(patworks.regression.CLS(Algorithm="ls", NJobs=1), d.Xcal, d.Ccal);
            testCase.verifyEqual(predict(pacls, d.Xtest), predict(cls, d.Xtest), AbsTol=1e-12);
            fixed = fit(patworks.regression.PACLS(PureSpectra=d.S));
            fixedCLS = fit(patworks.regression.CLS(Algorithm="ls", PureSpectra=d.S, NJobs=1), d.Xtest);
            testCase.verifyEqual(predict(fixed, d.Xtest), predict(fixedCLS, d.Xtest), AbsTol=1e-12);
            testCase.verifyEqual(fixed.AugmentationSpectra, zeros(0, size(d.S, 2)));
        end

        function augmentationRemovesInterferentBias(testCase)
            d = interferentSystem(19);
            cls = fit(patworks.regression.CLS(Algorithm="ls", NJobs=1), d.Xcal, d.Ccal);
            biasCLS = rms(predict(cls, d.Xtest) - d.Ctest, 'all');
            testCase.verifyGreaterThan(biasCLS, 0.02);

            supplied = fit(patworks.regression.PACLS(Augmentation=d.q), d.Xcal, d.Ccal);
            [C, detail] = predict(supplied, d.Xtest);
            testCase.verifyLessThan(rms(C - d.Ctest, 'all'), 1e-3);
            testCase.verifySize(detail.AugmentationScores, [size(d.Xtest, 1), 1]);
            testCase.verifyEqual(detail.QResiduals, sum(detail.Residuals.^2, 2), AbsTol=1e-14);

            residual = fit(patworks.regression.PACLS(NumResidualComponents=1), d.Xcal, d.Ccal);
            shape = residual.ResidualShapes;
            testCase.verifyGreaterThan(abs(shape * d.q.') / norm(d.q), 0.999);
            testCase.verifyLessThan(rms(predict(residual, d.Xtest) - d.Ctest, 'all'), 1e-3);

            % Fixed pure spectra without C: residual shapes lie outside span(S),
            % so the part of the interferent inside span(S) stays confounded with
            % the analytes and predictions equal plain CLS on the same library.
            library = fit(patworks.regression.PACLS(PureSpectra=d.S, NumResidualComponents=1), d.Xcal);
            testCase.verifyLessThan(norm(library.ResidualShapes * d.S.'), 1e-8 * norm(d.S));
            plain = fit(patworks.regression.PACLS(PureSpectra=d.S));
            testCase.verifyEqual(predict(library, d.Xtest), predict(plain, d.Xtest), AbsTol=1e-9);
            known = fit(patworks.regression.PACLS(PureSpectra=d.S, NumResidualComponents=1), d.Xcal, d.Ccal);
            testCase.verifyLessThan(rms(predict(known, d.Xtest) - d.Ctest, 'all'), 1e-3);
        end

        function predictionTimeAugmentation(testCase)
            d = interferentSystem(20);
            model = fit(patworks.regression.PACLS(PureSpectra=d.S));
            testCase.verifyGreaterThan(rms(predict(model, d.Xtest) - d.Ctest, 'all'), 0.02);
            testCase.verifyLessThan(rms(predict(model, d.Xtest, Augmentation=d.q) - d.Ctest, 'all'), 1e-3);
        end

    end

    methods (Test, TestTags = {'Stochastic'})
        function repeatDriftIsReducedToItsSubspace(testCase)
            d = interferentSystem(21);
            drift = [d.band(1100, 300); linspace(-1, 1, numel(d.axis))];
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(210));
            repeats = rand(stream, 10, 2) * drift;
            X = d.Ctest * d.S + rand(stream, size(d.Ctest, 1), 2) * drift;
            reduced = fit(patworks.regression.PACLS(PureSpectra=d.S, ...
                Augmentation=repeats - mean(repeats, 1), NumAugmentationComponents=2));
            direct = fit(patworks.regression.PACLS(PureSpectra=d.S, Augmentation=drift));
            testCase.verifyEqual(predict(reduced, X), predict(direct, X), AbsTol=1e-9);
            testCase.verifyEqual(predict(direct, X), d.Ctest, AbsTol=1e-9);
        end
    end

    methods (Test)

        function paclsAcceptsSpectralData(testCase)
            d = interferentSystem(22);
            cal = patworks.SpectralData(d.Xcal, Axis=d.axis, Y=d.Ccal);
            test = patworks.SpectralData(d.Xtest, Axis=d.axis);
            a = fit(patworks.regression.PACLS(Augmentation=d.q), cal);
            b = fit(patworks.regression.PACLS(Augmentation=d.q), d.Xcal, d.Ccal);
            testCase.verifyEqual(predict(a, test), predict(b, d.Xtest), AbsTol=1e-14);
            testCase.verifyEqual(score(a, patworks.SpectralData(d.Xtest, Axis=d.axis, Y=d.Ctest)), ...
                score(b, d.Xtest, d.Ctest), AbsTol=1e-14);
        end

        function paclsErrorIdentifiers(testCase)
            d = interferentSystem(23);
            testCase.verifyError(@() fit(patworks.regression.PACLS(PureSpectra=d.S, ...
                Augmentation=d.S(2, :) + d.S(3, :))), 'patworks:regression:IllConditionedSpectra');
            testCase.verifyError(@() fit(patworks.regression.PACLS(Augmentation=ones(1, 7)), ...
                d.Xcal, d.Ccal), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() fit(patworks.regression.PACLS(NumResidualComponents=30), ...
                d.Xcal, d.Ccal), 'patworks:regression:TooManyComponents');
            testCase.verifyError(@() fit(patworks.regression.PACLS(), d.Xcal), ...
                'patworks:regression:MissingCalibration');
            testCase.verifyError(@() fit(patworks.regression.PACLS(PureSpectra=d.S, ...
                NumResidualComponents=1)), 'patworks:regression:MissingCalibration');
            testCase.verifyError(@() predict(patworks.regression.PACLS(), d.Xtest), ...
                'patworks:estimator:NotFitted');
            model = fit(patworks.regression.PACLS(PureSpectra=d.S));
            testCase.verifyError(@() predict(model, d.Xtest(:, 1:10)), 'patworks:estimator:FeatureMismatch');
        end
    end
end

function d = mixtureSystem(n, noise, seed, offset)
    % Four overlapping Gaussian-band components; closed fractions.
    if nargin < 4
        offset = 0;
    end
    stream = RandStream('mt19937ar', 'Seed', seed);
    d.axis = linspace(1000, 2000, 200);
    d.band = @(mu, w) exp(-0.5 * ((d.axis - mu) / w).^2);
    b = d.band;
    d.S = [b(1200, 80) + 0.5*b(1600, 60); b(1350, 90) + 0.3*b(1800, 70); ...
        b(1500, 100); b(1700, 80) + 0.4*b(1250, 50)];
    C = offset + rand(stream, n, 4);
    d.C = C ./ sum(C, 2);
    d.X = d.C * d.S + noise * randn(stream, n, numel(d.axis));
end

function d = interferentSystem(seed)
    % Calibration and test mixtures with an unmodelled interferent q.
    d = mixtureSystem(1, 0, seed);
    stream = RandStream('mt19937ar', 'Seed', 1000 + seed);
    p = numel(d.axis);
    d.q = d.band(1450, 60);
    d.Ccal = rand(stream, 25, 4);
    d.Xcal = d.Ccal * d.S + 0.5 * rand(stream, 25, 1) * d.q + 1e-6 * randn(stream, 25, p);
    d.Ctest = rand(stream, 15, 4);
    d.Xtest = d.Ctest * d.S + (0.2 + 0.6 * rand(stream, 15, 1)) * d.q + 1e-6 * randn(stream, 15, p);
end

function C = exhaustiveSimplex(S, X)
    % Independent oracle: best feasible KKT solution over every support.
    k = size(S, 1);
    C = zeros(size(X, 1), k);
    for i = 1:size(X, 1)
        x = X(i, :).';
        best = Inf;
        for mask = 1:2^k - 1
            P = find(bitget(mask, 1:k));
            Sp = S(P, :);
            m = numel(P);
            M = [2 * (Sp * Sp.'), ones(m, 1); ones(1, m), 0];
            solution = M \ [2 * Sp * x; 1];
            z = zeros(1, k);
            z(P) = solution(1:m);
            if any(z < -1e-12)
                continue
            end
            f = sum((x.' - z * S).^2);
            if f < best
                best = f;
                C(i, :) = max(z, 0);
            end
        end
    end
end
