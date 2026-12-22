classdef BackgroundRemovalTest < matlab.unittest.TestCase
    %BackgroundRemovalTest - Background, baseline and matrix-effect corrections
    %   Analytical cases for BackgroundFit, SNIPBaseline, TopHatBaseline,
    %   IModPolyBaseline, BEADS, EMSC interferent components, OPLEC and EISC.

    methods (Test)
        % ---------------------------------------------------------------
        % BackgroundFit
        function backgroundFitRecoversGlassAmountNoiseFree(testCase)
            [x, glass, peaks, baseline] = glassScene();
            amounts = [0.8; 1.7];
            X = peaks + amounts * glass + baseline;
            step = patworks.preprocessing.BackgroundFit(Background=glass.', Order=2, Asymmetry=0);
            [Z, details] = decompose(fit(step, X), X);
            testCase.verifyEqual(details.Scale, amounts, AbsTol=1e-6);
            testCase.verifyEqual(Z, repmat(peaks, 2, 1), AbsTol=1e-6);
            testCase.verifyEqual(details.Baseline, repmat(baseline, 2, 1), AbsTol=1e-6);
            testCase.verifyEqual(details.Background, amounts * glass, AbsTol=1e-6);
            testCase.verifySize(x, [1 400]);
        end

        function backgroundFitTwoBackgrounds(testCase)
            [x, glass, peaks, baseline] = glassScene();
            solvent = exp(-((x + 0.75) / 0.1).^2);
            X = peaks + 0.6 * glass + 0.25 * solvent + baseline;
            step = patworks.preprocessing.BackgroundFit(Background=[glass; solvent], Order=2, Asymmetry=0);
            fitted = fit(step, X);
            [~, details] = decompose(fitted, X);
            testCase.verifySize(fitted.BackgroundSpectra, [400 2]);
            testCase.verifyEqual(details.Scale, [0.6 0.25], AbsTol=1e-6);
        end

        function backgroundFitBoundsTheAmount(testCase)
            [~, glass, peaks, baseline] = glassScene();
            X = peaks - 0.5 * glass + baseline;          % "negative" background
            bounded = patworks.preprocessing.BackgroundFit(Background=glass, Order=2, Asymmetry=0);
            free = patworks.preprocessing.BackgroundFit(Background=glass, Order=2, Asymmetry=0, NonNegativeScale=false);
            [~, boundedDetails] = decompose(fit(bounded, X), X);
            [~, freeDetails] = decompose(fit(free, X), X);
            testCase.verifyEqual(boundedDetails.Scale, 0);
            testCase.verifyEqual(freeDetails.Scale, -0.5, AbsTol=1e-6);
        end

        function backgroundFitWhittakerBaseline(testCase)
            x = linspace(-1, 1, 400);
            glass = exp(-((x + 0.5) / 0.08).^2) + 0.6 * exp(-((x - 0.6) / 0.1).^2);
            peaks = exp(-((x - 0.1) / 0.02).^2) + 0.5 * exp(-((x - 0.3) / 0.015).^2);
            X = peaks + 1.3 * glass + 0.1 + 0.05 * x - 0.08 * x.^2;
            step = patworks.preprocessing.BackgroundFit(Background=glass, ...
                Baseline="whittaker", Lambda=1e5, Asymmetry=0.001);
            [~, details] = decompose(fit(step, X), X);
            testCase.verifyEqual(details.Scale, 1.3, RelTol=0.02);
        end

        function backgroundFitLearnsNothing(testCase)
            [~, glass, peaks, baseline] = glassScene();
            X = peaks + [0.8; 1.7] * glass + baseline;
            step = patworks.preprocessing.BackgroundFit(Background=glass);
            fromFirst = fit(step, X(1, :));
            fromOther = fit(step, 5 * X(2, :) + 1);
            testCase.verifyEqual(transform(fromFirst, X), transform(fromOther, X));
            testCase.verifyFalse(step.IsFitted);
            testCase.verifyTrue(fromFirst.IsFitted);
        end

        function backgroundFitSpectralDataMatchesMatrix(testCase)
            [x, glass, peaks, baseline] = glassScene();
            X = peaks + [0.8; 1.7] * glass + baseline;
            d = patworks.SpectralData(X, Axis=1000 + 2 * (1:400), AxisUnits="nm");
            step = patworks.preprocessing.BackgroundFit(Background=glass);
            out = transform(fit(step, d), d);
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.X, transform(fit(step, X), X));
            testCase.verifyEqual(out.Axis, 1000 + 2 * (1:400));
            testCase.verifySize(x, [1 400]);
        end

        function backgroundFitValidatesBackground(testCase)
            testCase.verifyError(@() fit(patworks.preprocessing.BackgroundFit(), ones(2, 5)), ...
                'patworks:preprocessing:MissingBackground');
            step = patworks.preprocessing.BackgroundFit(Background=ones(1, 5));
            testCase.verifyError(@() fit(step, ones(2, 6)), ...
                'patworks:preprocessing:BackgroundSize');
        end

        % ---------------------------------------------------------------
        % SNIP and top-hat
        function snipKeepsPeaksOnFlatBaseline(testCase)
            peaks = peakSpectrum();
            fitted = fit(patworks.preprocessing.SNIPBaseline(MaxHalfWidth=30), peaks);
            testCase.verifyEqual(transform(fitted, peaks), peaks, AbsTol=1e-4);
            testCase.verifyEqual(fitted.FittedHalfWidth, 30);
        end

        function snipRemovesLinearAndConvexBaselines(testCase)
            peaks = peakSpectrum();
            x = 1:600;
            linear = 0.5 + 0.001 * x;
            convex = 0.5 + 0.3 * ((x - 300) / 300).^2;
            step = patworks.preprocessing.SNIPBaseline(MaxHalfWidth=30);
            [~, baseline] = decompose(fit(step, peaks), [peaks + linear; peaks + convex]);
            testCase.verifyEqual(baseline(1, :), linear, AbsTol=1e-4);
            testCase.verifyEqual(baseline(2, :), convex, AbsTol=0.01);
            testCase.verifyLessThanOrEqual(baseline, [peaks + linear; peaks + convex] + 1e-12);
        end

        function snipOptionsAndAxisUnits(testCase)
            peaks = peakSpectrum();
            X = peaks + 0.5 + 0.001 * (1:600);
            d = patworks.SpectralData(X, Axis=0.5 * (1:600));        % 0.5 axis units per variable
            fitted = fit(patworks.preprocessing.SNIPBaseline(MaxHalfWidth=15), d);
            testCase.verifyEqual(fitted.FittedHalfWidth, 30);
            out = transform(fitted, d);
            testCase.verifyEqual(out.X, ...
                transform(fit(patworks.preprocessing.SNIPBaseline(MaxHalfWidth=30), X), X));
            decreasing = fit(patworks.preprocessing.SNIPBaseline(MaxHalfWidth=30, Decreasing=true), X);
            testCase.verifyEqual(transform(decreasing, X), peaks, AbsTol=1e-3);
            lls = fit(patworks.preprocessing.SNIPBaseline(MaxHalfWidth=30, Transform="lls"), 100 * X);
            testCase.verifyEqual(transform(lls, 100 * X), 100 * peaks, AbsTol=1.5);
            testCase.verifyError(@() transform(lls, -2 * X), 'patworks:preprocessing:LLSDomain');
        end

        function topHatKeepsPeaksAndRemovesLinearBaseline(testCase)
            peaks = peakSpectrum();
            x = 1:600;
            linear = 0.5 + 0.001 * x;
            step = patworks.preprocessing.TopHatBaseline(HalfWidth=40);
            fitted = fit(step, peaks);
            testCase.verifyEqual(transform(fitted, peaks), peaks, AbsTol=1e-8);
            % A linear baseline alone is removed exactly away from the ends.
            [~, baseline] = decompose(fitted, linear);
            testCase.verifyEqual(baseline(41:560), linear(41:560), AbsTol=1e-12);
            % Under peaks the opening is off by at most slope * window.
            [~, baseline] = decompose(fitted, peaks + linear);
            testCase.verifyEqual(baseline(41:560), linear(41:560), AbsTol=0.001 * 81);
            testCase.verifyLessThanOrEqual(baseline, peaks + linear + 1e-12);
        end

        function topHatSmoothingAndSpectralData(testCase)
            peaks = peakSpectrum();
            X = [peaks; 2 * peaks] + 0.3;
            d = patworks.SpectralData(X, Axis=2 * (1:600));
            step = patworks.preprocessing.TopHatBaseline(HalfWidth=80, SmoothBaseline=true);
            fitted = fit(step, d);
            testCase.verifyEqual(fitted.FittedHalfWidth, 40);
            out = transform(fitted, d);
            testCase.verifyEqual(out.X, transform(fit(patworks.preprocessing.TopHatBaseline( ...
                HalfWidth=40, SmoothBaseline=true), X), X));
            testCase.verifyEqual(out.X(:, 300), [0; 0], AbsTol=1e-8);
        end

        % ---------------------------------------------------------------
        % I-ModPoly
        function imodpolyRecoversPolynomialBaseline(testCase)
            x = linspace(-1, 1, 500);
            peaks = exp(-((x - 0.1) / 0.02).^2) + 0.4 * exp(-((x + 0.5) / 0.03).^2);
            baseline = 2 + x - 0.8 * x.^2 + 0.3 * x.^3;
            step = patworks.preprocessing.IModPolyBaseline(Order=3);
            [Z, fittedBaseline] = decompose(fit(step, peaks + baseline), peaks + baseline);
            testCase.verifyEqual(fittedBaseline, baseline, AbsTol=1e-8);
            testCase.verifyEqual(Z, peaks, AbsTol=1e-8);
            testCase.verifyError(@() fit(patworks.preprocessing.IModPolyBaseline(Order=5), 1:5), ...
                'patworks:preprocessing:TooFewFeatures');
        end

        % ---------------------------------------------------------------
        % BEADS
        function beadsSeparatesBaselinePeaksAndNoise(testCase)
            stream = RandStream("mt19937ar", "Seed", 11);
            x = 1:800;
            peaks = exp(-((x - 250) / 5).^2) + 0.7 * exp(-((x - 520) / 8).^2);
            baseline = 0.6 + 0.5 * sin(pi * x / 800);
            noise = 0.01 * randn(stream, 1, 800);
            X = peaks + baseline + noise;
            step = patworks.preprocessing.BEADS(Lambdas=[0.04 0.4 0.32]);
            fitted = fit(step, X);
            [Z, details] = decompose(fitted, X);
            testCase.verifyEqual(Z, transform(fitted, X), AbsTol=1e-12);
            testCase.verifyEqual(Z, X - details.Baseline, AbsTol=1e-12);
            testCase.verifyLessThan(sqrt(mean((details.Baseline - baseline).^2)), 0.05);
            testCase.verifyLessThan(sqrt(mean((details.Signal - peaks).^2)), 0.06);
            denoised = transform(fit(patworks.preprocessing.BEADS(Lambdas=[0.04 0.4 0.32], ...
                Output="denoised"), X), X);
            testCase.verifyEqual(denoised, details.Signal, AbsTol=1e-12);
        end

        function beadsDefaultKeepsTheOriginalSolver(testCase)
            % The optional PCG solver changes nothing for existing fits:
            % the default is "original" and gives exactly the result of
            % Solver="original" (RawSpectrumExportTest checks the "pcg"
            % iteration against an independent dense solve).
            stream = RandStream("mt19937ar", "Seed", 11);
            x = 1:300;
            X = exp(-((x - 120) / 5).^2) + 0.6 + 0.5 * sin(pi * x / 300) + 0.01 * randn(stream, 2, 300);
            settings = {'Lambdas', [0.04 0.4 0.32], 'MaxIterations', 5};
            implicit = fit(patworks.preprocessing.BEADS(settings{:}), X);
            explicit = fit(patworks.preprocessing.BEADS(settings{:}, 'Solver', "original"), X);
            testCase.verifyEqual(patworks.preprocessing.BEADS().Solver, "original");
            testCase.verifyEqual(implicit.Solver, "original");
            testCase.verifyEqual(transform(implicit, X), transform(explicit, X));
            [~, details] = decompose(implicit, X);
            [~, same] = decompose(explicit, X);
            testCase.verifyEqual(details.Baseline, same.Baseline);
            testCase.verifyEqual(patworks.preprocessing.BEADS(Solver="pcg").Solver, "pcg");
        end

        % ---------------------------------------------------------------
        % EMSC interferent subspace
        function emscWithoutInterferentsIsUnchanged(testCase)
            reference = [1 3 2 5 4 6 3 2];
            position = linspace(-1, 1, 8);
            X = [2 * reference + 0.5 + 0.2 * position; 0.7 * reference - 0.1 * position];
            plain = fit(patworks.preprocessing.EMSC(Reference=reference, Order=1), X);
            empty = fit(patworks.preprocessing.EMSC(Reference=reference, Order=1, InterferentSamples=[]), X);
            testCase.verifyEqual(transform(empty, X), transform(plain, X));
            testCase.verifyEqual(transform(plain, X), repmat(reference, 2, 1), AbsTol=1e-12);
            testCase.verifyEmpty(plain.InterferentLoadings);
        end

        function emscRemovesInterferentLearnedFromBadSpectra(testCase)
            x = linspace(-1, 1, 120);
            reference = exp(-((x - 0.2) / 0.1).^2) + 0.5 * exp(-((x + 0.4) / 0.2).^2) + 0.2;
            water = exp(-((x - 0.6) / 0.15).^2);
            X = [1.5 * reference + 0.3 + 0.8 * water; 0.8 * reference - 0.1 * x + 0.2 * water];
            bad = [water; 2.5 * water];                            % e.g. blanks
            step = patworks.preprocessing.EMSC(Reference=reference, Order=1, InterferentSamples=bad);
            fitted = fit(step, X);
            testCase.verifySize(fitted.InterferentLoadings, [120 1]);
            testCase.verifyEqual(transform(fitted, X), repmat(reference, 2, 1), AbsTol=1e-10);
            % Asking for more components than the bad spectra hold keeps their rank.
            wide = fit(patworks.preprocessing.EMSC(Reference=reference, InterferentSamples=bad, ...
                NumInterferentComponents=3), X);
            testCase.verifySize(wide.InterferentLoadings, [120 1]);
            testCase.verifyError(@() fit(patworks.preprocessing.EMSC(InterferentSamples=ones(2, 5)), X), ...
                'patworks:preprocessing:InterferenceSize');
        end

        % ---------------------------------------------------------------
        % OPLEC
        function oplecRecoversPathLengthsAndLinearizes(testCase)
            stream = RandStream("mt19937ar", "Seed", 5);
            S = exp(-(((1:200) - [50; 100; 150]) / 15).^2) + 0.1;
            C = rand(stream, 30, 3);
            C = C ./ sum(C, 2);
            b = 0.6 + rand(stream, 30, 1);
            X = b .* (C * S);
            fitted = fit(patworks.preprocessing.OPLEC(NumComponents=3), X, C(:, 1));
            ratio = fitted.PathLengths ./ b;
            testCase.verifyEqual(ratio, repmat(mean(ratio), 30, 1), RelTol=1e-8);
            testCase.verifyEqual(pathLengths(fitted, X), fitted.PathLengths, AbsTol=1e-10);
            % Corrected spectra are proportional to C*S, so y is linear in them.
            corrected = transform(fitted, X);
            testCase.verifyEqual(corrected, (C * S) / mean(ratio), RelTol=1e-7);
            pipe = fit(patworks.Pipeline({patworks.preprocessing.OPLEC(NumComponents=3), ...
                patworks.regression.PLS(NumComponents=3)}), X, C(:, 1));
            testCase.verifyEqual(predict(pipe, X), C(:, 1), AbsTol=1e-7);
        end

        function oplecNeedsOneResponse(testCase)
            X = rand(RandStream("mt19937ar", "Seed", 2), 10, 20) + 1;
            step = patworks.preprocessing.OPLEC(NumComponents=2);
            testCase.verifyError(@() fit(step, X), 'patworks:preprocessing:MissingResponse');
            testCase.verifyError(@() fit(step, X, [(1:10).', (10:-1:1).']), 'patworks:preprocessing:ResponseSize');
        end

        % ---------------------------------------------------------------
        % EISC
        function eiscRecoversSpectraFromKnownConstituent(testCase)
            x = linspace(-1, 1, 150);
            reference = exp(-((x + 0.3) / 0.2).^2) + 0.5;
            constituent = exp(-((x - 0.4) / 0.1).^2);
            h = [0.2; -0.1; 0.35];
            b = [0.7; 1.4; 1.1];
            poly = [0.1 0.05 -0.02; -0.2 0.1 0.03; 0 -0.05 0.04];  % per-row polynomial coefficients
            P = x(:) .^ (0:2);
            truth = reference + h * constituent;
            X = (truth - poly * P.') ./ b;
            step = patworks.preprocessing.EISC(Order=2, Reference=reference, ConstituentSpectra=constituent);
            fitted = fit(step, X);
            [Z, details] = decompose(fitted, X);
            testCase.verifyEqual(Z, truth, AbsTol=1e-10);
            testCase.verifyEqual(details.Multiplicative, b, AbsTol=1e-10);
            testCase.verifyEqual(details.Constituent, h, AbsTol=1e-10);
        end

        function eiscLearnsConstituentFromResponses(testCase)
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            step = patworks.preprocessing.EISC(Order=1);
            testCase.verifyError(@() fit(step, cal.X), 'patworks:preprocessing:MissingResponse');
            fitted = fit(step, cal);
            testCase.verifySize(fitted.FittedConstituents, [cal.NumVariables 1]);
            out = transform(fitted, d.role("test"));
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyTrue(all(isfinite(out.X), 'all'));
        end
    end
end

function [x, glass, peaks, baseline] = glassScene()
    x = linspace(-1, 1, 400);
    glass = exp(-((x + 0.2) / 0.5).^2) + 0.3 * exp(-((x - 0.5) / 0.15).^2);
    peaks = exp(-((x - 0.3) / 0.02).^2) + 0.5 * exp(-((x + 0.6) / 0.015).^2);
    baseline = 0.1 + 0.05 * x - 0.08 * x.^2;
end

function peaks = peakSpectrum()
    x = 1:600;
    peaks = exp(-((x - 200) / 6).^2) + 0.6 * exp(-((x - 420) / 9).^2);
end
