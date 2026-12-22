classdef AuditNumericsFixesTest < matlab.unittest.TestCase
    %AuditNumericsFixesTest - Fixes from the outlier, preprocessing and decomposition audit
    %   One test per finding. Expected values are closed forms or computed
    %   independently in the test: residual limits that stay above the mean of
    %   Q and scale with the units of X, preprocessing steps that do not
    %   depend on spectral units or delete unsupported directions, and PCA
    %   diagnostics that ignore numerically null components.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        %% Outliers
        function qLimitStaysAboveTheMeanForNegativeShape(testCase)
            % One dominant residual direction plus a long noise tail gives
            % h0 < 0; the normal deviate then takes the sign of h0 (Jackson
            % & Mudholkar 1979). Before, the limit fell below E[Q] = theta1.
            lambda = [1; 0.01*ones(100, 1)];
            theta1 = 2;
            theta2 = 1.01;
            theta3 = 1.0001;
            h0 = 1 - 2*theta1*theta3/(3*theta2^2);
            deviate = -1.6448536269514722;                 % 95 %, sign of h0
            expected = theta1*(1 + deviate*sqrt(2*theta2*h0^2)/theta1 ...
                + theta2*h0*(h0 - 1)/theta1^2)^(1/h0);

            [limit95, shape] = patworks.outliers.internal.jacksonMudholkar(lambda, 0.95);
            limit99 = patworks.outliers.internal.jacksonMudholkar(lambda, 0.99);

            testCase.verifyEqual(shape, h0, AbsTol=1e-13);
            testCase.verifyEqual(limit95, expected, RelTol=1e-10);
            testCase.verifyEqual(limit95, 5.275852667907609, RelTol=1e-9);
            testCase.verifyEqual(limit99, 10.926814860517602, RelTol=1e-9);
            testCase.verifyGreaterThan(limit95, theta1);
            testCase.verifyGreaterThan(limit99, limit95);
        end

        function qDetectorAcceptsItsOwnCalibrationSamples(testCase)
            % Orthogonal mean-zero columns: after one component every sample
            % has Q = 4 + 39*0.16 = 10.24 exactly. The old limit (4.13) lay
            % below that and flagged all 64 calibration samples.
            H = hadamard(64);
            X = H(:, 2:42) .* [20, 2, 0.4*ones(1, 39)];
            model = fit(patworks.decomposition.PCA(NumComponents=1), X);

            detector = fit(patworks.outliers.QResiduals(model), X);
            q = detector.predictResiduals(X);
            labels = detector.predict(X);

            testCase.verifyEqual(q, 10.24*ones(64, 1), AbsTol=1e-6);
            testCase.verifyEqual(detector.CriticalValue, 24.440671063997865, RelTol=1e-6);
            testCase.verifyEqual(labels, ones(64, 1));
        end

        function qLimitScalesWithTheUnitsOfX(testCase)
            % The residual eigenvalue (4/3 at unit scale) is 1.3e-14 at a
            % scale of 1e-7: an absolute 1e-12 cutoff dropped it and the
            % limit became NaN (nothing was ever flagged).
            X = [-2 -1; -2 1; 2 -1; 2 1];
            scale = 1e-7;
            unitModel = fit(patworks.decomposition.PCA(NumComponents=1), X);
            smallModel = fit(patworks.decomposition.PCA(NumComponents=1), scale*X);
            for method = ["jackson-mudholkar", "chi-square"]
                reference = fit(patworks.outliers.QResiduals(unitModel, ...
                    Method=method, Confidence=0.5), X);
                detector = fit(patworks.outliers.QResiduals(smallModel, ...
                    Method=method, Confidence=0.5), scale*X);
                testCase.verifyEqual(detector.CriticalValue, ...
                    scale^2*reference.CriticalValue, RelTol=1e-9);
            end
            detector = fit(patworks.outliers.QResiduals(smallModel, Confidence=0.5), scale*X);
            testCase.verifyEqual(detector.CriticalValue, scale^2*(4/3)*(7/9)^3, RelTol=1e-9);
        end

        function qLimitsStayDefinedInExtremeUnits(testCase)
            % One residual direction with variance 2/3: a scaled chi-square
            % with one degree of freedom, and Jackson-Mudholkar with
            % h0 = 1/3. Jackson-Mudholkar uses fourth powers of the variance,
            % the scaled chi-square squares; outside the double range they
            % gave NaN limits (Jackson-Mudholkar at both 1e-100 and 1e100).
            X = [3 0; -3 0; 0 1; 0 -1];
            box = (2/3)*2*erfinv(0.95)^2;
            z95 = 1.6448536269514722;
            jackson = (2/3)*(1 - 2/9 + z95*sqrt(2/9))^3;
            for scale = [1 1e-100 1e-50 1e50 1e100]
                model = fit(patworks.decomposition.PCA(NumComponents=1), scale*X);
                a = fit(patworks.outliers.QResiduals(model), scale*X);
                b = fit(patworks.outliers.QResiduals(model, Method="chi-square"), scale*X);
                testCase.verifyEqual(a.CriticalValue/scale^2, jackson, RelTol=1e-12);
                testCase.verifyEqual(b.CriticalValue/scale^2, box, RelTol=1e-12);
                testCase.verifyEqual(predict(a, scale*[0 1; 0 5]), [1; -1]);
            end
        end

        function mccvOutlierMapRejectsTooFewSamplesForTheModel(testCase)
            % 10 components need 12 training samples: 12 rows left no test
            % sample (silent all-NaN result), 11 rows gave an index error.
            X = reshape(sin(1:12*30), 12, 30);
            y = cos((1:12).');
            testCase.verifyError(@() patworks.outliers.mccvOutlierMap(10, X, y, ...
                NumResamples=20, NJobs=1), 'patworks:outliers:TooFewSamples');
            testCase.verifyError(@() patworks.outliers.mccvOutlierMap(10, X(1:11, :), y(1:11), ...
                NumResamples=20, NJobs=1), 'patworks:outliers:TooFewSamples');
        end

        %% Preprocessing
        function epoRemovesOnlyDirectionsTheExternalSpectraSupport(testCase)
            % Two external spectra have centred rank one (e1). The default
            % NumComponents=2 used to remove an arbitrary second direction.
            X = [1 2 3; 3 4 5; 5 6 7];                        % mean [3 4 5]
            metadata = struct('XExternal', [0 0 0; 2 0 0]);
            fitted = fit(patworks.preprocessing.EPO(), X, [], Metadata=metadata);

            testCase.verifySize(fitted.VExternal, [3 1]);
            testCase.verifyEqual(transform(fitted, [10 20 30]), [3 20 30], AbsTol=1e-12);
        end

        function indexSelectorMaskWithAxisKeepsTheMask(testCase)
            % With Axis the mask was read as the axis values 0 and 1.
            wavelengths = 1000:10:1090;
            mask = wavelengths >= 1030 & wavelengths <= 1060;
            X = reshape(1:30, 3, 10);
            fitted = fit(patworks.preprocessing.IndexSelector(Features=mask, Axis=wavelengths), X);

            testCase.verifyEqual(getSupport(fitted), mask);
            testCase.verifyEqual(transform(fitted, X), X(:, 4:7));

            byValue = fit(patworks.preprocessing.IndexSelector( ...
                Features=[1030 1060], Axis=wavelengths), X);
            testCase.verifyEqual(getSupport(byValue, Indices=true), [4 7]);
            % Index-style positions far off the axis are no longer snapped
            % to the nearest end variable.
            testCase.verifyError(@() fit(patworks.preprocessing.IndexSelector( ...
                Features=[300 400], Axis=wavelengths), X), 'patworks:preprocessing:OutsideAxis');
        end

        function lowessRobustFitNeverCollapsesToZero(testCase)
            % A window whose points all carry zero robustness weight used to
            % return exactly 0 at the spike the option is meant to handle.
            X = 1000 + 3*sin(1:100);
            X(49:51) = X(49:51) + [1000 400 900];
            for iterations = [1 3]
                fitted = fit(patworks.preprocessing.LOWESSSmoother( ...
                    Span=0.05, RobustIterations=iterations), X);
                Y = transform(fitted, X);
                testCase.verifyGreaterThan(min(Y), 900);
                testCase.verifyEqual(Y([1:40 60:100]), X([1:40 60:100]), AbsTol=10);
            end
        end

        function norrisWilliamsSecondDerivativeNeedsSymmetricGap(testCase)
            % Gaps 1, 2 and 4 give kernels that do not remove offset and
            % slope (gap 2 returned -0.5 times the smoothed spectrum).
            for gap = [1 2 4]
                testCase.verifyError(@() patworks.preprocessing.NorrisWilliamsDerivative( ...
                    Window=3, GapSize=gap, Derivative=2), 'patworks:preprocessing:InvalidGapSize');
            end
            ramp = 3 + 0.5*(0:20);
            actual = fitTransform(patworks.preprocessing.NorrisWilliamsDerivative( ...
                Window=3, GapSize=5, Derivative=2), ramp);
            testCase.verifyEqual(actual(4:end-3), zeros(1, 15), AbsTol=1e-12);
        end

        function oscDoesNotDependOnSpectralUnits(testCase)
            % Scaling X by 2^-17 (exact in binary; second-derivative
            % magnitudes) raised ZeroNorm through absolute 1e-8 thresholds.
            [X, Y, Xtest] = AuditNumericsFixesTest.calibrationData();
            scale = 2^-17;
            for method = ["wold", "sjoblom", "fearn"]
                template = patworks.preprocessing.OSC(NumComponents=1, Method=method);
                reference = transform(fit(template, X, Y), Xtest);
                actual = transform(fit(template, scale*X, Y), scale*Xtest);
                testCase.verifyEqual(actual, scale*reference, ...
                    RelTol=1e-8, AbsTol=1e-14*scale);
            end
        end

        function selectorCarriesExternalSpectraToEPO(testCase)
            % The selector cut X but not Metadata.XExternal, so EPO raised
            % ExternalWidth behind any variable selection.
            [X, ~, Xtest] = AuditNumericsFixesTest.calibrationData();   % 9-by-7
            external = X(1:4, :) + 0.1*sin((1:4).'*(1:7));
            keep = 2:6;
            pipe = patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=keep), ...
                patworks.preprocessing.EPO(NumComponents=1)});
            fitted = fit(pipe, X, [], Metadata=struct('XExternal', external));
            direct = fit(patworks.preprocessing.EPO(NumComponents=1), X(:, keep), [], ...
                Metadata=struct('XExternal', external(:, keep)));

            testCase.verifyEqual(transform(fitted, Xtest), ...
                transform(direct, Xtest(:, keep)), AbsTol=1e-12);
        end

        function bandNormalizerRejectsAnEmptyIndexBand(testCase)
            % An empty band divided every spectrum by NaN without a message.
            X = reshape(1:30, 3, 10);
            testCase.verifyError(@() fit(patworks.preprocessing.BandNormalizer( ...
                Start=10, End=-1, PositionUnits="index"), X), 'patworks:preprocessing:InvalidBand');
            testCase.verifyError(@() fit(patworks.preprocessing.BandNormalizer( ...
                Start=11, PositionUnits="index"), X), 'patworks:preprocessing:InvalidBand');
        end

        %% Decomposition
        function pcaDiagnosticsIgnoreANumericallyNullComponent(testCase)
            % PCA() keeps min(n, p) = 8 components of 8 rows, but centring
            % leaves rank 7. The eighth has variance near zero: dividing by
            % it gave T2 of 1e27 and beyond for new samples.
            stream = RandStream("mt19937ar", "Seed", 1);
            X = randn(stream, 8, 50);
            fresh = randn(stream, 3, 50);
            model = fit(patworks.decomposition.PCA(), X);
            reference = fit(patworks.decomposition.PCA(NumComponents=7), X);

            calibration = model.diagnostics(X);
            actual = model.diagnostics(fresh);
            expected = reference.diagnostics(fresh);

            % n rows span n-1 centred dimensions: T2 = (n-1)^2/n for each.
            testCase.verifyEqual(calibration.HotellingT2, repmat(49/8, 8, 1), RelTol=1e-8);
            testCase.verifyEqual(actual.HotellingT2, expected.HotellingT2, RelTol=1e-8);

            white = fit(patworks.decomposition.PCA(Whiten=true), X);
            whitened = white.transform(fresh);
            testCase.verifyLessThan(max(abs(whitened), [], 'all'), 1e3);
            testCase.verifyEqual(whitened(:, 8), zeros(3, 1));
        end

        function integerOptionsAreStoredAsDoubles(testCase)
            % int32 options passed validation and then drove integer
            % arithmetic (rounded divisions, class-mixing errors).
            stream = RandStream("mt19937ar", "Seed", 3);
            X = randn(stream, 40, 3) * randn(stream, 3, 6) + 0.05 * randn(stream, 40, 6);
            floating = fit(patworks.decomposition.RobustPCA( ...
                NumComponents=2, NumTrials=50, Seed=4), X);
            integer = fit(patworks.decomposition.RobustPCA(NumComponents=int32(2), ...
                NumTrials=int32(50), Seed=uint32(4)), X);

            testCase.verifyClass(integer.NumComponents, 'double');
            testCase.verifyEqual(integer.XLoadings, floating.XLoadings, AbsTol=1e-12);
            testCase.verifyEqual(integer.ExplainedVariance, floating.ExplainedVariance, RelTol=1e-12);

            map = patworks.decomposition.UMAP(NumNeighbors=uint8(5), ...
                MaxIterations=int32(20), Seed=uint32(1));
            testCase.verifyClass(map.NumNeighbors, 'double');
            testCase.verifyClass(map.MaxIterations, 'double');
            testCase.verifyClass(map.Seed, 'double');
            embedding = patworks.decomposition.TSNE(Seed=uint32(1));
            testCase.verifyClass(embedding.Seed, 'double');
            sparse = patworks.decomposition.SparsePCA(NumComponents=int8(2));
            testCase.verifyClass(sparse.NumComponents, 'double');
            rotated = patworks.decomposition.RotatedPCA(NumComponents=int8(2));
            testCase.verifyClass(rotated.NumComponents, 'double');
        end
    end

    methods (Static, Access = private)
        function [X, Y, Xtest] = calibrationData()
            % Two overlapping bands on a sloping background, 9 + 4 samples.
            grid = linspace(-1, 1, 7);
            sample = (1:13).';
            data = 2 + 0.1*sample + ...
                (0.8 + 0.2*sin(0.3*sample)).*exp(-((grid + 0.3)/0.2).^2) + ...
                (0.6 + 0.15*cos(0.2*sample)).*exp(-((grid - 0.4)/0.3).^2) + ...
                0.03*sample.*grid + 0.08*sin(1.7*sample.*grid) + ...
                0.06*cos(2.3*sample.*(grid + 0.2));
            sample = (1:9).';
            Y = [0.4*sin(0.37*sample) + 0.03*sample + 0.01*cos(0.8*sample), ...
                0.6*cos(0.29*sample) + 0.02*sample.^2];
            X = data(1:9, :);
            Xtest = data(10:13, :);
        end
    end
end
