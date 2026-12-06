classdef LoadingSpaceStandardizationTest < matlab.unittest.TestCase
    %LoadingSpaceStandardizationTest - Verify loading space standardization (LSS)
    %   Synthetic spectra follow the LSS model exactly: three components
    %   whose loadings are quadratic in temperature, optionally with a
    %   temperature-dependent mean spectrum. Expectations are closed forms
    %   (the model's own spectra at the reference temperature, or the
    %   one-component formula) and margins confirmed with an independent
    %   NumPy port of the algorithm
    %   (tools/reference_loading_space_standardization.py prints the quoted
    %   numbers); the algorithm is never compared with itself.

    properties (TestParameter)
        withMean = struct('loadingsOnly', false, 'temperatureDependentMean', true)
    end

    methods (TestClassSetup)
        function project(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function modelSpectraAreMappedToTheReferenceTemperature(testCase, withMean)
            d = designedSet(8, [20 30 40 50 60], withMean, 0);
            template = patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=3 + withMean, ReferenceTemperature=35);
            fitted = fit(template, d.X, Metadata=selfMetadata(d));
            S = modelScores(11, 0.4);
            temperature = [20 23.7 28.1 33.3 40 41.9 47.2 52.5 55.5 59 60].';
            measured = modelSpectra(S, temperature, withMean);
            expected = modelSpectra(S, repmat(35, 11, 1), withMean);

            actual = transform(fitted, measured, Metadata=struct('Temperature', temperature));

            testCase.verifyGreaterThan(max(abs(measured - expected), [], 'all'), 0.1);
            testCase.verifyEqual(actual, expected, AbsTol=1e-10);
        end

        function spectraAtTheReferenceTemperatureAreUnchanged(testCase, withMean)
            d = designedSet(8, [20 30 40 50 60], withMean, 0);
            template = patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=3 + withMean, ReferenceTemperature=35);
            fitted = fit(template, d.X, Metadata=selfMetadata(d));
            atReference = modelSpectra(modelScores(5, 0.9), repmat(35, 5, 1), withMean);

            % One value for all rows; the correction is exactly zero.
            actual = transform(fitted, atReference, Metadata=struct('Temperature', 35));

            testCase.verifyEqual(actual, atReference);
        end

        function fittedPropertiesDescribeTheDesign(testCase)
            d = designedSet(6, [20 30 45 60], false, 1.1);
            fitted = fit(patworks.adaptation.LoadingSpaceStandardization(NumComponents=3), ...
                d.X, Metadata=selfMetadata(d));

            testCase.verifyEqual(fitted.TemperatureLevels, [20 30 45 60]);
            testCase.verifyEqual(fitted.TemperatureRange, [20 60]);
            % Default reference: the median of the designed levels.
            testCase.verifyEqual(fitted.EffectiveReferenceTemperature, 37.5);
            testCase.verifyEmpty(fitted.ReferenceTemperature);
            testCase.verifyEqual(fitted.TemperatureCenter, 40);
            testCase.verifyEqual(fitted.TemperatureScale, 20);
            testCase.verifySize(fitted.Coefficients, [60 3 3]);
            testCase.verifyEqual(fitted.NumDesignSamples, 6);
            testCase.verifyEqual(fitted.DesignSource, "X");
            testCase.verifyEqual(fitted.NumFeaturesOut, 60);
            % The mean spectra of the designed samples have rank three.
            testCase.verifySize(fitted.SingularValues, [6 1]);
            testCase.verifyLessThan(fitted.SingularValues(4), 1e-10*fitted.SingularValues(1));
            z = (37.5 - 40)/20;
            C = fitted.Coefficients;
            testCase.verifyEqual(fitted.ReferenceLoadings, ...
                C(:, :, 1) + C(:, :, 2)*z + C(:, :, 3)*z^2, AbsTol=1e-12);
        end

        function oneComponentMatchesTheClosedForm(testCase)
            % x(t) = s*(a + b*t): the loading is proportional to a + b*t, so an
            % arbitrary spectrum x becomes x + (x*p(t)')/(p(t)*p(t)')*(p(ref) - p(t))
            % and the part of x orthogonal to p(t) is kept.
            w = linspace(0, 1, 30);
            a = exp(-((w - 0.4)/0.2).^2);
            b = 0.01*(w - 0.5);
            scores = [0.5; 1.0; 1.7];
            ids = repelem((1:3).', 4);
            temperature = repmat([10; 20; 30; 40], 3, 1);
            design = scores(ids).*(a + temperature.*b);
            template = patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=1, PolynomialOrder=1);
            fitted = fit(template, design, ...
                Metadata=struct('SampleIDs', ids, 'Temperature', temperature));
            x = 0.3 + cos(5*w);
            atTest = a + 33*b;
            atReference = a + 25*b;
            expected = x + (x*atTest.')/(atTest*atTest.')*(atReference - atTest);

            actual = transform(fitted, x, Metadata=struct('Temperature', 33));

            testCase.verifyEqual(fitted.EffectiveReferenceTemperature, 25);
            testCase.verifyGreaterThan(max(abs(expected - x)), 1e-3);
            testCase.verifyEqual(actual, expected, AbsTol=1e-12);
        end

        function designRowOrderAndLabelTypeDoNotMatter(testCase)
            d = designedSet(8, [20 30 40 50 60], true, 0);
            template = patworks.adaptation.LoadingSpaceStandardization(NumComponents=4);
            reference = fit(template, d.X, Metadata=selfMetadata(d));
            [~, shuffled] = sort(sin(7.3*(0:numel(d.ids) - 1)));
            labels = "sample " + string(9 - d.ids);   % reverses the sample order
            S = modelScores(7, 0.4);
            temperature = [21 26.5 33 40 44.4 52 58].';
            X = modelSpectra(S, temperature, true);
            apply = @(fitted) transform(fitted, X, Metadata=struct('Temperature', temperature));

            permuted = fit(template, d.X(shuffled, :), Metadata=struct( ...
                'SampleIDs', d.ids(shuffled), 'Temperature', d.temperature(shuffled)));
            asStrings = fit(template, d.X, Metadata=struct( ...
                'SampleIDs', labels, 'Temperature', d.temperature));
            asCategorical = fit(template, d.X, Metadata=struct( ...
                'SampleIDs', categorical(labels), 'Temperature', d.temperature));
            asCellstr = fit(template, d.X, Metadata=struct( ...
                'SampleIDs', {cellstr(labels)}, 'Temperature', d.temperature));
            charLabels = fit(template, d.X, Metadata=struct( ...
                'SampleIDs', char(labels), 'Temperature', d.temperature));

            expected = apply(reference);
            testCase.verifyEqual(apply(permuted), expected, AbsTol=1e-10);
            testCase.verifyEqual(apply(asStrings), expected, AbsTol=1e-10);
            testCase.verifyEqual(apply(asCategorical), expected, AbsTol=1e-10);
            testCase.verifyEqual(apply(asCellstr), expected, AbsTol=1e-10);
            testCase.verifyEqual(apply(charLabels), expected, AbsTol=1e-10);
        end

        function externalBlockGivesTheSameModel(testCase)
            d = designedSet(6, [20 30 45 60], false, 1.1);
            calibration = modelSpectra(modelScores(5, 0), [22 31 40 49 58].', false);
            template = patworks.adaptation.LoadingSpaceStandardization(NumComponents=3);
            own = fit(template, d.X, Metadata=selfMetadata(d));

            external = fit(template, calibration, Metadata=externalMetadata(d, "Temperature"));
            renamed = fit(patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=3, TemperatureField="Pressure"), calibration, ...
                Metadata=externalMetadata(d, "Pressure"));

            testCase.verifyEqual(external.DesignSource, "XExternal");
            testCase.verifyEqual(external.Coefficients, own.Coefficients, AbsTol=1e-12);
            testCase.verifyEqual(renamed.Coefficients, own.Coefficients, AbsTol=1e-12);
            testCase.verifyEqual( ...
                transform(renamed, calibration, Metadata=struct('Pressure', [22 31 40 49 58])), ...
                transform(own, calibration, Metadata=struct('Temperature', [22 31 40 49 58].')), ...
                AbsTol=1e-12);
            testCase.verifyError(@() transform(renamed, calibration, ...
                Metadata=struct('Temperature', 40)), 'patworks:adaptation:MissingTemperature');
        end

        function replicatesAreAveragedAndNearbyTemperaturesFormLevels(testCase)
            d = designedSet(6, [20 30 45 60], true, 1.1);
            template = patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=4, ReferenceTemperature=40);
            single = fit(template, d.X, Metadata=selfMetadata(d));
            doubled = fit(template, [d.X; d.X], Metadata=struct( ...
                'SampleIDs', [d.ids; d.ids], 'Temperature', [d.temperature; d.temperature]));
            testCase.verifyEqual(doubled.Coefficients, single.Coefficients, AbsTol=1e-12);
            testCase.verifyEqual(doubled.NumDesignSamples, 6);

            % Measured temperatures scatter by 0.05 around the set points.
            jitter = 0.05*sin(3.1*(0:numel(d.ids) - 1).');
            S = modelScores(6, 1.1);
            measured = modelSpectra(S(d.ids, :), d.temperature + jitter, true);
            metadata = struct('SampleIDs', d.ids, 'Temperature', d.temperature + jitter);
            testCase.verifyError(@() fit(template, measured, Metadata=metadata), ...
                'patworks:adaptation:IncompleteDesign');
            merged = fit(patworks.adaptation.LoadingSpaceStandardization(NumComponents=4, ...
                ReferenceTemperature=40, LevelTolerance=0.2), measured, Metadata=metadata);
            testCase.verifySize(merged.TemperatureLevels, [1 4]);
            testCase.verifyEqual(merged.TemperatureLevels, [20 30 45 60], AbsTol=0.05);
            testCase.verifyEqual(merged.TemperatureRange, ...
                [min(d.temperature + jitter) max(d.temperature + jitter)]);

            newScores = modelScores(12, 0.4);
            newTemperature = 20 + 40*(0.5 + 0.5*cos(1.7*(1:12).'));
            X = modelSpectra(newScores, newTemperature, true);
            expected = modelSpectra(newScores, repmat(40, 12, 1), true);
            corrected = transform(merged, X, Metadata=struct('Temperature', newTemperature));
            % NumPy port: 0.135 before, 1.8e-4 after (levels placed at the means).
            % The remainder is not round-off: the design temperatures are off
            % by up to 0.05 degrees from their level. 2e-3 is a bound with a
            % factor of ten in hand, not a pinned value.
            testCase.verifyGreaterThan(max(abs(X - expected), [], 'all'), 0.1);
            testCase.verifyLessThan(max(abs(corrected - expected), [], 'all'), 2e-3);
        end

        function correctionRemovesTheTemperatureBiasOfAPLSModel(testCase)
            % Calibration at 30 degrees only; the test spectra are measured
            % between 20 and 60 degrees. NumPy port: RMSEP 0.0125 before.
            d = designedSet(6, [20 30 45 60], false, 1.1);
            lss = fit(patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=3, ReferenceTemperature=30), d.X, Metadata=selfMetadata(d));
            calibrationScores = modelScores(15, 0);
            model = fit(patworks.regression.PLS(NumComponents=3), ...
                modelSpectra(calibrationScores, repmat(30, 15, 1), false), calibrationScores(:, 1));
            testScores = modelScores(12, 0.4);
            temperature = 20 + 40*(0.5 + 0.5*cos(1.7*(1:12).'));
            X = modelSpectra(testScores, temperature, false);
            rmsep = @(Z) sqrt(mean((predict(model, Z) - testScores(:, 1)).^2));

            before = rmsep(X);
            after = rmsep(transform(lss, X, Metadata=struct('Temperature', temperature)));

            testCase.verifyGreaterThan(before, 0.005);
            testCase.verifyLessThan(after, 1e-6);
        end

        function pipelineStepIsFittedInsideEveryFold(testCase)
            % 24 calibration spectra at their own temperatures; the designed
            % set (6 samples at 4 levels) also has 24 rows, so its labels and
            % temperatures must reach every fold whole.
            d = designedSet(6, [20 30 45 60], false, 1.1);
            S = modelScores(24, 0);
            temperature = 20 + 40*(0.5 + 0.5*sin(2.1*(1:24).'));
            X = modelSpectra(S, temperature, false);
            y = S(:, 1);
            metadata = externalMetadata(d, "Temperature");
            metadata.Temperature = temperature;
            pipe = patworks.Pipeline({ ...
                patworks.adaptation.LoadingSpaceStandardization(NumComponents=3), ...
                patworks.regression.PLS(NumComponents=3)});
            folds = repmat((1:4).', 6, 1);

            fitted = fit(pipe, X, y, Metadata=metadata);
            newScores = modelScores(12, 0.4);
            newTemperature = 20 + 40*(0.5 + 0.5*cos(1.7*(1:12).'));
            predicted = predict(fitted, modelSpectra(newScores, newTemperature, false), ...
                Metadata=struct('Temperature', newTemperature));
            cv = patworks.modelSelection.crossValidate(pipe, X, y, FoldIDs=folds, ...
                Metadata=metadata, NJobs=1);
            raw = patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=3), X, y, FoldIDs=folds, NJobs=1);

            testCase.verifyFalse(pipe.IsFitted);
            testCase.verifyEqual(predicted, newScores(:, 1), AbsTol=1e-6);
            % NumPy port: RMSECV 0.0134 without the correction.
            testCase.verifyGreaterThan(raw.Score, 0.005);
            testCase.verifyLessThan(cv.Score, 1e-6);
            testCase.verifyError(@() predict(fitted, X), ...
                'patworks:adaptation:MissingTemperature');
        end

        function spectralDataDesignIsCrossValidatedBySample(testCase)
            % The calibration set is itself a designed set: 8 samples at 4
            % levels. Folds hold out whole samples, so every training fold is
            % a complete design; SampleIDs come from the SpectralData.
            d = designedSet(8, [20 30 45 60], false, 0.2);
            S = modelScores(8, 0.2);
            wavelengths = linspace(1100, 2200, 60);
            data = patworks.SpectralData(d.X, Axis=wavelengths, AxisUnits="nm", ...
                Y=S(d.ids, 1), SampleIDs=d.ids);
            metadata = struct('Temperature', d.temperature);
            template = patworks.adaptation.LoadingSpaceStandardization(NumComponents=3);
            pipe = patworks.Pipeline({template, patworks.regression.PLS(NumComponents=3)});

            fitted = fit(template, data, Metadata=metadata);
            out = transform(fitted, data, Metadata=metadata);
            fromMatrix = transform(fit(template, d.X, Metadata=selfMetadata(d)), d.X, ...
                Metadata=metadata);
            cv = patworks.modelSelection.crossValidate(pipe, data, ...
                FoldIDs=mod(d.ids - 1, 4) + 1, Metadata=metadata, NJobs=1);

            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.Axis, wavelengths);
            testCase.verifyEqual(out.AxisUnits, "nm");
            testCase.verifyEqual(out.X, fromMatrix, AbsTol=1e-12);
            % Every designed sample collapses onto its spectrum at 37.5 degrees.
            testCase.verifyEqual(out.X, ...
                modelSpectra(S(d.ids, :), repmat(37.5, 32, 1), false), AbsTol=1e-10);
            testCase.verifyLessThan(cv.Score, 1e-6);
        end

        function fitReturnsANewObject(testCase)
            d = designedSet(6, [20 30 45 60], false, 1.1);
            template = patworks.adaptation.LoadingSpaceStandardization(NumComponents=3);
            before = template;

            fitted = fit(template, d.X, Metadata=selfMetadata(d));
            snapshot = fitted;
            other = designedSet(5, [10 20 30], false, 0.3);
            refitted = fit(fitted, other.X, Metadata=selfMetadata(other));

            testCase.verifyTrue(isequaln(template, before));
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEmpty(template.Coefficients);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyTrue(isequaln(fitted, snapshot));
            testCase.verifyEqual(refitted.TemperatureLevels, [10 20 30]);
        end

        function temperaturesOutsideTheDesignedRangeFollowExtrapolation(testCase)
            d = designedSet(6, [20 30 45 60], false, 1.1);
            metadata = selfMetadata(d);
            S = modelScores(3, 0.9);
            temperature = [15; 45; 70];
            X = modelSpectra(S, temperature, false);
            query = struct('Temperature', temperature);
            build = @(mode) fit(patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=3, ReferenceTemperature=45, Extrapolation=mode), ...
                d.X, Metadata=metadata);
            strict = build("error");
            lenient = build("warn");
            silent = build("allow");

            testCase.verifyError(@() transform(strict, X, Metadata=query), ...
                'patworks:adaptation:TemperatureOutOfRange');
            testCase.verifyWarning(@() transform(lenient, X, Metadata=query), ...
                'patworks:adaptation:TemperatureOutOfRange');
            extrapolated = testCase.verifyWarningFree(@() transform(silent, X, Metadata=query));
            % The model is quadratic in temperature, so extrapolation is exact here.
            testCase.verifyEqual(extrapolated, ...
                modelSpectra(S, repmat(45, 3, 1), false), AbsTol=1e-10);
            % Inside the range the strict object needs no extrapolation.
            inside = testCase.verifyWarningFree(@() transform(strict, X(2, :), ...
                Metadata=struct('Temperature', 45)));
            testCase.verifyEqual(inside, X(2, :));
        end

        function invalidDesignsRaiseAdaptationErrors(testCase)
            d = designedSet(6, [20 30 45 60], false, 1.1);
            metadata = selfMetadata(d);
            template = patworks.adaptation.LoadingSpaceStandardization(NumComponents=3);
            fitWith = @(m) fit(template, d.X, Metadata=m);

            testCase.verifyError(@() fit(template, d.X), ...
                'patworks:adaptation:MissingTemperature');
            testCase.verifyError(@() fitWith(rmfield(metadata, 'Temperature')), ...
                'patworks:adaptation:MissingTemperature');
            testCase.verifyError(@() fitWith(rmfield(metadata, 'SampleIDs')), ...
                'patworks:adaptation:MissingSampleIDs');
            testCase.verifyError(@() fitWith(replaceField(metadata, 'Temperature', ...
                [NaN; d.temperature(2:end)])), 'patworks:adaptation:InvalidTemperature');
            testCase.verifyError(@() fitWith(replaceField(metadata, 'Temperature', ...
                string(d.temperature))), 'patworks:adaptation:InvalidTemperature');
            testCase.verifyError(@() fitWith(replaceField(metadata, 'Temperature', ...
                d.temperature(2:end))), 'patworks:adaptation:TemperatureSize');
            testCase.verifyError(@() fitWith(replaceField(metadata, 'Temperature', 30)), ...
                'patworks:adaptation:TemperatureSize');
            testCase.verifyError(@() fitWith(replaceField(metadata, 'SampleIDs', ...
                num2cell(d.ids))), 'patworks:adaptation:InvalidSampleIDs');
            testCase.verifyError(@() fitWith(replaceField(metadata, 'SampleIDs', ...
                [NaN; d.ids(2:end)])), 'patworks:adaptation:InvalidSampleIDs');
            testCase.verifyError(@() fitWith(replaceField(metadata, 'SampleIDs', ...
                d.ids(2:end))), 'patworks:adaptation:SampleIDsSize');

            % One sample lacks one level.
            keep = 2:numel(d.ids);
            testCase.verifyError(@() fit(template, d.X(keep, :), Metadata=struct( ...
                'SampleIDs', d.ids(keep), 'Temperature', d.temperature(keep))), ...
                'patworks:adaptation:IncompleteDesign');
            % Two levels cannot determine a quadratic.
            two = designedSet(6, [20 60], false, 1.1);
            testCase.verifyError(@() fit(template, two.X, Metadata=selfMetadata(two)), ...
                'patworks:adaptation:TooFewLevels');
            linear = fit(patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=3, PolynomialOrder=1), two.X, Metadata=selfMetadata(two));
            testCase.verifySize(linear.Coefficients, [60 3 2]);
            % More factors than designed samples, and more than their rank (3).
            testCase.verifyError(@() fit(patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=7), d.X, Metadata=metadata), ...
                'patworks:adaptation:TooManyComponents');
            testCase.verifyError(@() fit(patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=4), d.X, Metadata=metadata), ...
                'patworks:adaptation:TooManyComponents');
            testCase.verifyError(@() fit(patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=3, ReferenceTemperature=70), d.X, Metadata=metadata), ...
                'patworks:adaptation:ReferenceOutOfRange');

            external = externalMetadata(d, "Temperature");
            calibration = d.X(1:5, :);
            testCase.verifyError(@() fit(template, calibration(:, 1:50), Metadata=external), ...
                'patworks:adaptation:ExternalWidth');
            testCase.verifyError(@() fit(template, calibration, ...
                Metadata=rmfield(external, 'ExternalTemperature')), ...
                'patworks:adaptation:MissingTemperature');
            testCase.verifyError(@() fit(template, calibration, ...
                Metadata=rmfield(external, 'ExternalSampleIDs')), ...
                'patworks:adaptation:MissingSampleIDs');
        end

        function invalidTransformInputsRaiseErrors(testCase)
            d = designedSet(6, [20 30 45 60], false, 1.1);
            template = patworks.adaptation.LoadingSpaceStandardization(NumComponents=3);
            fitted = fit(template, d.X, Metadata=selfMetadata(d));
            X = d.X(1:3, :);

            testCase.verifyError(@() transform(fitted, X), ...
                'patworks:adaptation:MissingTemperature');
            testCase.verifyError(@() transform(fitted, X, Metadata=struct('Temperature', [])), ...
                'patworks:adaptation:MissingTemperature');
            testCase.verifyError(@() transform(fitted, X, Metadata=struct('Temperature', [30 40])), ...
                'patworks:adaptation:TemperatureSize');
            testCase.verifyError(@() transform(fitted, X, Metadata=struct('Temperature', [30 NaN 40])), ...
                'patworks:adaptation:InvalidTemperature');
            testCase.verifyError(@() transform(fitted, X, Metadata=struct('Temperature', "warm")), ...
                'patworks:adaptation:InvalidTemperature');
            testCase.verifyError(@() transform(fitted, X(:, 1:10), Metadata=struct('Temperature', 30)), ...
                'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() transform(template, X, Metadata=struct('Temperature', 30)), ...
                'patworks:estimator:NotFitted');
        end

        function constructorValidatesOptions(testCase)
            testCase.verifyError(@() patworks.adaptation.LoadingSpaceStandardization( ...
                Extrapolation="clip"), 'MATLAB:validators:mustBeMember');
            testCase.verifyError(@() patworks.adaptation.LoadingSpaceStandardization( ...
                NumComponents=0), 'MATLAB:validators:mustBePositive');
            testCase.verifyError(@() patworks.adaptation.LoadingSpaceStandardization( ...
                PolynomialOrder=0), 'MATLAB:validators:mustBePositive');
            testCase.verifyError(@() patworks.adaptation.LoadingSpaceStandardization( ...
                LevelTolerance=-1), 'MATLAB:validators:mustBeNonnegative');
            testCase.verifyError(@() patworks.adaptation.LoadingSpaceStandardization( ...
                ReferenceTemperature=Inf), 'MATLAB:validators:mustBeFinite');
            testCase.verifyTrue(startsWith(constructionError( ...
                'ReferenceTemperature', [20 30]), "MATLAB:validators:"));
            testCase.verifyTrue(startsWith(constructionError( ...
                'TemperatureField', "not a name"), "MATLAB:validators:"));
            configured = patworks.adaptation.LoadingSpaceStandardization(NumComponents=5, ...
                PolynomialOrder=3, ReferenceTemperature=25, TemperatureField="Pressure", ...
                Extrapolation="warn", LevelTolerance=0.5);
            testCase.verifyEqual(configured.NumComponents, 5);
            testCase.verifyEqual(configured.PolynomialOrder, 3);
            testCase.verifyEqual(configured.ReferenceTemperature, 25);
            testCase.verifyEqual(configured.TemperatureField, "Pressure");
            testCase.verifyEqual(configured.Extrapolation, "warn");
            testCase.verifyEqual(configured.LevelTolerance, 0.5);
        end
    end
end

function X = modelSpectra(S, temperature, withMean)
    % Three components with loadings quadratic in u = (T - 40)/20, plus an
    % optional mean spectrum that is quadratic in u as well.
    w = linspace(0, 1, 60);
    g = @(c, s) exp(-((w - c)./s).^2);
    P0 = [g(0.25, 0.10); g(0.55, 0.14); g(0.80, 0.08)];
    P1 = 0.15*[g(0.30, 0.08) - g(0.20, 0.08); g(0.62, 0.10) - g(0.48, 0.10); ...
        g(0.84, 0.06) - g(0.76, 0.06)];
    P2 = 0.05*[g(0.25, 0.20); -g(0.55, 0.25); g(0.80, 0.15)];
    u = (temperature(:) - 40)/20;
    X = S*P0 + (u.*S)*P1 + (u.^2.*S)*P2;
    if withMean
        X = X + (0.3 + 0.1*w) + u*(0.04*cos(3*w)) + u.^2*(0.01*w.^2);
    end
end

function S = modelScores(count, phase)
    S = 0.6 + 0.35*sin(1.3*(1:count).'.*(1:3) + 0.7*(1:3) + phase);
end

function d = designedSet(sampleCount, levels, withMean, phase)
    % Every sample at every level, sample by sample.
    ids = repelem((1:sampleCount).', numel(levels));
    temperature = repmat(levels(:), sampleCount, 1);
    S = modelScores(sampleCount, phase);
    d = struct('X', modelSpectra(S(ids, :), temperature, withMean), ...
        'ids', ids, 'temperature', temperature);
end

function metadata = selfMetadata(d)
    metadata = struct('SampleIDs', d.ids, 'Temperature', d.temperature);
end

function metadata = externalMetadata(d, field)
    metadata = struct('XExternal', d.X, 'ExternalSampleIDs', d.ids);
    metadata.("External" + field) = d.temperature;
end

function metadata = replaceField(metadata, name, value)
    metadata.(name) = value;
end

function identifier = constructionError(name, value)
    identifier = "";
    try
        patworks.adaptation.LoadingSpaceStandardization(name, value);
    catch problem
        identifier = string(problem.identifier);
    end
end
