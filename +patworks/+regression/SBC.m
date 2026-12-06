classdef SBC
    %SBC - Calibrate one analyte from its pure spectrum and noise spectra only
    %   OBJ = patworks.regression.SBC(AnalyteSpectrum=G) sets the 1-by-p
    %   spectral response G of one unit of analyte concentration. FITTED =
    %   fit(OBJ,XNOISE) learns the covariance of spectra in which the analyte
    %   does not vary (interferents, baseline, instrument noise) and builds the
    %   regression vector b = S^+ G' / (G S^+ G'), so that G*b = 1 while
    %   noise is suppressed (science-based calibration, Marbach 2005);
    %   predict(FITTED,X) returns concentrations. Use it when reference values
    %   are scarce or expensive but the analyte spectrum is known; use PLS when
    %   you have a calibration set with reference values, CLS when you know the
    %   pure spectrum of every component.
    %
    %   Options:
    %       AnalyteSpectrum     - 1-by-p response per unit concentration (required)
    %       NumNoiseComponents  - keep only the leading noise directions in S^+
    %                             (0 = all numerically stable directions)
    %       Regularization      - add Regularization*trace(S)/p to the noise covariance (0)
    %       Center              - subtract the mean noise spectrum (true)
    %       Scale               - scale noise and G by the noise standard
    %                             deviation of each variable (false)
    %       ConcentrationOffset - concentration of the noise spectra, added to
    %                             every prediction (0)
    %       NJobs               - parallel workers for many spectra ("auto")
    %
    %   Properties (after fit):
    %       Coef, Intercept        - p-by-1 regression vector and intercept
    %       UnitResponse           - G*Coef, 1 by construction
    %       NoiseStandardDeviation - predicted-concentration noise from the
    %                                noise spectra (NoiseVariance its square)
    %       Sensitivity            - 1/norm(Coef)
    %       NoiseLoadings, NoiseEigenvalues, NoiseRank, NumNoiseComponentsFitted,
    %       ExplainedNoiseVarianceFraction, ConditionNumber, CovarianceMode
    %
    %   Methods: predict (second output: unit response, noise SD, Execution),
    %   diagnostics(X,Y) (predictions, residuals, metrics),
    %   score(X,Y,SampleWeights=W) (R²). fit takes Metadata=M and ignores it.
    %
    %   Notes:
    %       fit takes no responses: noise spectra must not contain analyte
    %       variation, or the regression vector cancels the analyte itself.
    %       Responses stored in a SpectralData passed to fit are ignored.
    %       Guide: docs/MODELS.md (calibration-free and minimal-calibration methods).
    %       Ridge (option and property) is a deprecated alias of Regularization.
    %
    %   Example:
    %       x = linspace(0, 1, 100);
    %       g = exp(-((x - 0.5)/0.05).^2);           % unit analyte response
    %       interferent = exp(-((x - 0.45)/0.1).^2);
    %       noise = randn(30, 1)*interferent + 0.01*randn(30, 100);
    %       model = fit(patworks.regression.SBC(AnalyteSpectrum=g), noise);
    %       c = [0.5; 1; 2];
    %       X = c*g + randn(3, 1)*interferent + 0.01*randn(3, 100);
    %       disp([c, predict(model, X)])
    %
    %   See also patworks.regression.CLS, patworks.regression.PLS,
    %   patworks.regression.MLR

    properties (SetAccess = private)
        AnalyteSpectrum = []
        NumNoiseComponents = 0
        Regularization = 0
        ConcentrationOffset = 0
        Center = true
        Scale = false
        NJobs = "auto"
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 1
        NumSamples = 0
        NoiseMean = []
        XScale = []
        Coef = []
        Intercept = 0
        UnitResponse = NaN
        Sensitivity = NaN
        NoiseVariance = NaN
        NoiseStandardDeviation = NaN
        NoiseLoadings = []
        NoiseEigenvalues = []
        ScaledNoiseEigenvalues = []
        NoiseScale = NaN
        NumNoiseComponentsFitted = 0
        NoiseRank = 0
        ExplainedNoiseVarianceFraction = NaN
        ConditionNumber = NaN
        CovarianceMode = "unfitted"
        Execution = struct()
    end

    methods
        function obj = SBC(options)
            arguments
                options.AnalyteSpectrum {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.NumNoiseComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = 0
                options.Regularization (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.Ridge (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative}   % deprecated alias of Regularization
                options.ConcentrationOffset (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = 0
                options.Center (1,1) {mustBeA(options.Center,'logical')} = true
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            options = patworks.internal.deprecatedOption(options, "Ridge", "Regularization", "patworks.regression.SBC", 0);
            obj.AnalyteSpectrum = options.AnalyteSpectrum;
            obj.NumNoiseComponents = double(options.NumNoiseComponents);
            obj.Regularization = double(options.Regularization);
            obj.ConcentrationOffset = double(options.ConcentrationOffset);
            obj.Center = options.Center;
            obj.Scale = options.Scale;
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, y, options)
            %FIT - Learn noise covariance without reference concentrations
            %   FITTED = FIT(OBJ,XNOISE,[],Metadata=M) accepts metadata.
            %
            %   See also predict, diagnostics
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            if ~isempty(y)
                error('patworks:regression:NoiseCalibrationOnly', ...
                    'Supply noise spectra without analyte-varying concentration targets.');
            end
            % Responses stored in a SpectralData are ignored: SBC calibrates
            % on noise spectra only.
            X = patworks.internal.unwrapData(X);
            X = patworks.internal.matrix(X);
            [n, p] = size(X);
            g = obj.AnalyteSpectrum;
            if n < 2
                error('patworks:regression:NoiseSamples', 'At least two noise spectra are required.');
            end
            if isempty(g) || ~isvector(g) || numel(g) ~= p || ~any(g)
                error('patworks:regression:AnalyteSpectrum', ...
                    'Supply one nonzero finite analyte response per input variable.');
            end

            obj.IsFitted = false;
            obj.NoiseMean = zeros(1, p);
            obj.XScale = ones(1, p);
            if obj.Center
                obj.NoiseMean = mean(X, 1);
            end
            if obj.Scale
                obj.XScale = std(X, 0, 1);
                obj.XScale(obj.XScale == 0) = 1;
            end

            Z = (X - obj.NoiseMean) ./ obj.XScale;
            amplitude = max(abs(Z), [], 'all');
            if ~isfinite(amplitude) || amplitude == 0
                error('patworks:regression:NoiseRank', ...
                    'Noise covariance must contain finite nonzero variation.');
            end

            normalized = Z / amplitude;
            [~, S, V] = svd(normalized, 'econ');
            s = diag(S);
            numericalRank = nnz(s > max(size(Z)) * eps(max(s)));
            if numericalRank == 0
                error('patworks:regression:NoiseRank', 'Noise covariance has no stable directions.');
            end

            eigenvalues = s(1:numericalRank).^2 / (n - 1);
            V = V(:, 1:numericalRank);
            retained = numericalRank;
            if obj.NumNoiseComponents > 0
                retained = min(retained, obj.NumNoiseComponents);
            end

            gScaled = g(:) ./ obj.XScale.';
            gAmplitude = max(abs(gScaled));
            unitSignal = gScaled / gAmplitude;
            ridge = obj.Regularization * sum(eigenvalues) / p;
            basis = V(:, 1:retained);
            projected = basis.' * unitSignal;
            projTol = max(n, p) * eps * norm(unitSignal);

            if obj.NumNoiseComponents == 0 && ridge > 0
                raw = basis * (projected ./ (eigenvalues + ridge));
                if retained < p
                    remainder = unitSignal - basis * projected;
                    if norm(remainder) <= projTol
                        remainder(:) = 0;
                    end
                    raw = raw + remainder / ridge;
                end
                mode = "full-space-ridge";
            else
                if norm(projected) <= projTol
                    error('patworks:regression:UnidentifiableSignal', ...
                        'Analyte response has no stable projection in the retained noise covariance span.');
                end
                raw = basis * (projected ./ (eigenvalues(1:retained) + ridge));
                mode = "retained-span-pseudoinverse";
            end

            denominator = unitSignal.' * raw;
            if ~isfinite(denominator) || denominator <= 0
                error('patworks:regression:UnidentifiableSignal', ...
                    'The retained covariance cannot normalize the analyte response.');
            end

            scaledCoefficient = (raw / denominator) / gAmplitude;
            coefficient = scaledCoefficient ./ obj.XScale.';
            if any(~isfinite(coefficient))
                error('patworks:regression:CalibrationRange', ...
                    'Calibration coefficients exceed numeric range.');
            end

            obj.Coef = coefficient;
            obj.Intercept = obj.ConcentrationOffset - obj.NoiseMean * coefficient;
            obj.UnitResponse = g(:).' * coefficient;
            obj.Sensitivity = 1 / norm(coefficient);
            obj.NoiseStandardDeviation = norm(normalized * scaledCoefficient) / sqrt(n - 1) * amplitude;
            obj.NoiseVariance = obj.NoiseStandardDeviation^2;
            obj.NumFeaturesIn = p;
            obj.NumSamples = n;
            obj.NoiseRank = numericalRank;
            obj.NoiseLoadings = basis;
            obj.NoiseScale = amplitude;
            obj.ScaledNoiseEigenvalues = eigenvalues;
            obj.NoiseEigenvalues = eigenvalues * amplitude^2;
            obj.NumNoiseComponentsFitted = retained;
            obj.ExplainedNoiseVarianceFraction = sum(eigenvalues(1:retained)) / sum(eigenvalues);

            minimum = eigenvalues(retained) + ridge;
            if obj.NumNoiseComponents == 0 && retained < p && ridge > 0
                minimum = ridge;
            end
            obj.ConditionNumber = (eigenvalues(1) + ridge) / minimum;
            obj.CovarianceMode = mode;
            obj.Execution = struct('Method', "serial", 'Backend', "thin-SVD-noise-covariance", ...
                'FeatureCovarianceAllocated', false, 'NJobsRequested', obj.NJobs);
            obj.IsFitted = true;
        end

        function [prediction, information] = predict(obj, X, options)
            %PREDICT - Apply fitted unit-response calibration to new spectra
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit noise calibration before prediction.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Input width differs from the calibrated noise block.');
            end
            [prediction, execution] = patworks.regression.internal.linearPredict( ...
                X - obj.NoiseMean, obj.Coef, obj.ConcentrationOffset, obj.NJobs);
            information = struct('Execution', execution, 'UnitResponse', obj.UnitResponse, ...
                'EstimatedNoiseStandardDeviation', obj.NoiseStandardDeviation, ...
                'Assumption', "Calibration spectra contain no analyte variation");
        end

        function data = diagnostics(obj, X, y)
            %DIAGNOSTICS - Return predictions, physical calibration evidence, and optional metrics
            arguments
                obj
                X
                y = []
            end
            [X, y] = patworks.internal.unwrapData(X, y, struct(), 1);
            [prediction, data] = obj.predict(X);
            data.Prediction = prediction;
            data.Residuals = [];
            data.Metrics = [];
            if ~isempty(y)
                y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), 1);
                data.Residuals = y - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(y, prediction);
            end
        end

        function value = score(obj, X, y, options)
            %SCORE - Evaluate predicted concentrations against references
            arguments
                obj
                X
                y = []
                options.SampleWeights = []
            end
            [X, y] = patworks.internal.unwrapData(X, y, struct(), 1);
            if isempty(y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            value = patworks.metrics.r2(y, obj.predict(X), SampleWeights=options.SampleWeights);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Ridge % deprecated: use Regularization
    end

    methods
        function value = get.Ridge(obj)
            value = obj.Regularization;
        end

        function obj = set.Ridge(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Regularization = value;
        end
    end
end
