classdef GaussianProcess
    %GaussianProcess - Predict responses and their uncertainty with GP regression
    %   OBJ = patworks.regression.GaussianProcess() creates an unfitted
    %   Gaussian process regression (GPR); FITTED = fit(OBJ,X,Y) (or
    %   fit(OBJ,D) for SpectralData D) chooses the kernel length scale,
    %   signal and noise standard deviations of each response by maximising
    %   the log marginal likelihood, and [YP,SD] = predict(FITTED,XNEW)
    %   returns predictions and their predictive standard deviations. Use it
    %   for smooth nonlinear relations on a few inputs (PCA or PLS scores,
    %   process variables) when you need an uncertainty for every
    %   prediction, which grows away from the calibration samples; use PLS
    %   for linear calibrations on full spectra, and SVR or LSSVM for larger
    %   calibration sets (GPR costs O(n^3) per likelihood evaluation).
    %
    %   Options:
    %       Kernel        - "squaredexponential" (default), "matern32" or
    %                       "matern52" (rougher functions)
    %       ARD           - one length scale per variable (false); use it on
    %                       a few scores, not on full spectra
    %       LengthScale   - "auto" (default: the median distance heuristic of
    %                       SVMDA) or positive start value(s), in standardized
    %                       X units; with ARD one value or one per variable
    %       SignalSD      - "auto" (default: 1) or a positive start value, in
    %                       response standard deviations
    %       NoiseSD       - "auto" (default: 0.1) or a positive start value,
    %                       in response standard deviations
    %       Optimize      - maximise the marginal likelihood (true); false
    %                       uses LengthScale, SignalSD and NoiseSD as given
    %       MinNoiseSD    - lower bound of NoiseSD in the optimisation, in
    %                       response standard deviations (1e-4)
    %       NumRestarts   - extra random starts of the optimiser (2)
    %       Seed          - seed of the random starts (2300)
    %       Scale         - autoscale variables before training (true)
    %       MaxIterations - optimiser iterations per start (200)
    %       Tolerance     - optimiser gradient tolerance (1e-5)
    %
    %   Properties (after fit):
    %       LengthScale           - q-by-1 (or q-by-p with ARD) length scales,
    %                               standardized X units
    %       SignalSD, NoiseSD     - 1-by-q, in response units
    %       LogMarginalLikelihood - 1-by-q, in response units
    %       Models                - one struct per response (Alpha, Cholesky
    %                               factor R, Jitter, Optimization)
    %       Converged, XMean, XScale, YMean, YScale, NumSamples, NumResponses
    %
    %   Methods: [YP,SD] = predict(FITTED,X,IncludeNoise=TF) (SD of a new
    %   measurement, or of the mean function with IncludeNoise=false);
    %   [LO,HI,YP,INFO] = predictInterval(FITTED,X,Coverage=0.95) (normal
    %   intervals; INFO has SD and the quantile); diagnostics(FITTED,X,Y)
    %   (predictions, SD, residuals, standardized residuals, metrics,
    %   hyperparameters); score(FITTED,X,Y,SampleWeights=W) (R², as PLS).
    %   Methods take SpectralData or a matrix; fit, predict and
    %   predictInterval accept Metadata=M and ignore it.
    %
    %   Notes:
    %       In a Pipeline, predict returns the mean only; call predict on
    %       the last step with the transformed data for SD (Example).
    %       Each response is centred and divided by its standard deviation;
    %       the GP has zero mean on that scale, so far from the data the
    %       prediction returns to the calibration mean.
    %       Optimiser: projected L-BFGS with Armijo backtracking on the log
    %       hyperparameters with the analytic gradient (Rasmussen & Williams
    %       2006, eq. 5.9), written natively. It needs far fewer likelihood
    %       evaluations than Nelder-Mead (fminsearch), which scales badly
    %       with ARD length scales; fminunc needs the Optimization Toolbox.
    %       The best of 1 + NumRestarts starts is kept. Cholesky failures
    %       are retried with jitter up to 1e-2 times the signal variance.
    %       Isotropic length scales on full spectra with hundreds of
    %       variables work but treat all variables alike; reduce to PCA or
    %       PLS scores first (inside the pipeline, so CV refits them).
    %       References: Rasmussen & Williams (2006) Gaussian Processes for
    %       Machine Learning, MIT Press, ch. 2, 4 and 5; Liu & Nocedal (1989)
    %       Mathematical Programming 45:503. Guide: docs/MODELS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=4), ...
    %           patworks.regression.GaussianProcess(ARD=true)}), cal);
    %       [yp, sd] = predict(model.Steps{end}, transform(model.Steps{1}, test));
    %       fprintf("RMSEP %.2f, mean predictive SD %.2f\n", sqrt(mean((yp - test.Y).^2)), mean(sd));
    %       patworks.plot.predicted(model, cal, test);
    %
    %   See also patworks.regression.SVR, patworks.regression.LSSVM,
    %   patworks.regression.SplitConformalRegressor, patworks.regression.PLS

    properties (SetAccess = private)
        Kernel = "squaredexponential"
        ARD = false
        InitialLengthScale = "auto"
        InitialSignalSD = "auto"
        InitialNoiseSD = "auto"
        Optimize = true
        MinNoiseSD = 1e-4
        NumRestarts = 2
        Seed = 2300
        Scale = true
        MaxIterations = 200
        Tolerance = 1e-5
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumSamples = 0
        NumResponses = 0
        XMean = []
        XScale = []
        YMean = []
        YScale = []
        TrainingX = []
        LengthScale = []
        SignalSD = []
        NoiseSD = []
        LogMarginalLikelihood = []
        Models = {}
        Converged = false
    end

    methods
        function obj = GaussianProcess(options)
            arguments
                options.Kernel {mustBeTextScalar, mustBeMember(options.Kernel, ["squaredexponential", "matern32", "matern52"])} = "squaredexponential"
                options.ARD (1,1) {mustBeA(options.ARD, 'logical')} = false
                options.LengthScale {mustBeAutoOrPositive(options.LengthScale)} = "auto"
                options.SignalSD {mustBeAutoOrPositive(options.SignalSD)} = "auto"
                options.NoiseSD {mustBeAutoOrPositive(options.NoiseSD)} = "auto"
                options.Optimize (1,1) {mustBeA(options.Optimize, 'logical')} = true
                options.MinNoiseSD (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-4
                options.NumRestarts (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative} = 2
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = true
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 200
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-5
            end
            if ~isAuto(options.SignalSD) && ~isscalar(options.SignalSD)
                error('patworks:regression:InvalidHyperparameter', 'SignalSD must be "auto" or one positive number.');
            end
            if ~isAuto(options.NoiseSD) && ~isscalar(options.NoiseSD)
                error('patworks:regression:InvalidHyperparameter', 'NoiseSD must be "auto" or one positive number.');
            end
            if ~isAuto(options.LengthScale) && ~options.ARD && ~isscalar(options.LengthScale)
                error('patworks:regression:InvalidHyperparameter', ...
                    'Without ARD, LengthScale must be "auto" or one positive number.');
            end
            obj.Kernel = string(options.Kernel);
            obj.ARD = options.ARD;
            obj.InitialLengthScale = autoOrDouble(options.LengthScale);
            obj.InitialSignalSD = autoOrDouble(options.SignalSD);
            obj.InitialNoiseSD = autoOrDouble(options.NoiseSD);
            obj.Optimize = options.Optimize;
            obj.MinNoiseSD = double(options.MinNoiseSD);
            obj.NumRestarts = double(options.NumRestarts);
            obj.Seed = double(options.Seed);
            obj.Scale = options.Scale;
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Choose hyperparameters and condition the GP on the calibration rows
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            [X, Y] = patworks.internal.unwrapData(X, Y);
            if isempty(Y)
                error('patworks:estimator:MissingResponses', ...
                    'Supply responses Y (or a SpectralData with responses).');
            end
            mustBeFinite(X);
            X = double(patworks.internal.matrix(X));
            [n, p] = size(X);
            Y = double(patworks.regression.internal.responseMatrix(Y, n, []));
            if n < 2
                error('patworks:regression:TooFewSamples', 'At least two calibration rows are required.');
            end
            q = size(Y, 2);
            lengthCount = 1;
            if obj.ARD
                lengthCount = p;
            end
            if isnumeric(obj.InitialLengthScale) && ~any(numel(obj.InitialLengthScale) == [1, lengthCount])
                error('patworks:regression:InvalidHyperparameter', ...
                    'With ARD, LengthScale needs one value or one per variable (%d).', p);
            end

            obj.IsFitted = false;
            obj.NumFeaturesIn = p;
            obj.NumFeaturesOut = q;
            obj.NumSamples = n;
            obj.NumResponses = q;
            obj.XMean = zeros(1, p);
            obj.XScale = ones(1, p);
            if obj.Scale
                obj.XMean = mean(X, 1);
                obj.XScale = std(X, 0, 1);
                obj.XScale(obj.XScale == 0) = 1;
            end
            standardized = (X - obj.XMean) ./ obj.XScale;
            obj.YMean = mean(Y, 1);
            obj.YScale = std(Y, 0, 1);
            obj.YScale(~(obj.YScale > 0)) = 1;
            Z = (Y - obj.YMean) ./ obj.YScale;
            obj.TrainingX = standardized;

            reference = patworks.internal.kernel.medianScale(standardized);
            lengthStart = reference * ones(lengthCount, 1);
            if isnumeric(obj.InitialLengthScale)
                lengthStart = double(obj.InitialLengthScale(:)) .* ones(lengthCount, 1);
            end
            signalStart = 1;
            if isnumeric(obj.InitialSignalSD)
                signalStart = obj.InitialSignalSD;
            end
            noiseStart = 0.1;
            if isnumeric(obj.InitialNoiseSD)
                noiseStart = obj.InitialNoiseSD;
            end
            theta0 = log([lengthStart; signalStart; noiseStart]);
            if obj.Optimize
                theta0(end) = max(theta0(end), log(obj.MinNoiseSD));
            end
            lowerBound = min([log(lengthStart) - 7; log(1e-3); log(obj.MinNoiseSD)], theta0);
            upperBound = max([log(lengthStart) + 7; log(1e3); log(10)], theta0);
            spread = [ones(lengthCount, 1); 0.5; 1];

            obj.Models = cell(q, 1);
            obj.LengthScale = zeros(q, lengthCount);
            obj.SignalSD = zeros(1, q);
            obj.NoiseSD = zeros(1, q);
            obj.LogMarginalLikelihood = zeros(1, q);
            converged = true(1, q);
            stream = RandStream('mrg32k3a', 'Seed', obj.Seed);
            lbfgs = struct('MaxIterations', obj.MaxIterations, 'Tolerance', obj.Tolerance, 'Memory', 10);
            for column = 1:q
                z = Z(:, column);
                theta = theta0;
                optimization = struct('Start', {}, 'Theta', {}, 'Value', {}, 'Info', {});
                if obj.Optimize
                    stream.Substream = column;
                    starts = [theta0, theta0 + spread .* randn(stream, numel(theta0), obj.NumRestarts)];
                    starts = min(max(starts, lowerBound), upperBound);
                    objective = @(t) patworks.regression.internal.gpLogLikelihood( ...
                        t, standardized, z, obj.Kernel, obj.ARD);
                    best = Inf;
                    for start = 1:size(starts, 2)
                        [candidate, value, info] = patworks.regression.internal.lbfgsMinimize( ...
                            objective, starts(:, start), lowerBound, upperBound, lbfgs);
                        optimization(end + 1) = struct('Start', starts(:, start), ...
                            'Theta', candidate, 'Value', value, 'Info', info); %#ok<AGROW>
                        if value < best
                            best = value;
                            theta = candidate;
                            converged(column) = info.Converged;
                        end
                    end
                end
                [value, ~, state] = patworks.regression.internal.gpLogLikelihood( ...
                    theta, standardized, z, obj.Kernel, obj.ARD);
                if ~state.Success
                    error('patworks:regression:NotPositiveDefinite', ...
                        ['The GP covariance is not positive definite even with jitter; ' ...
                        'increase NoiseSD or MinNoiseSD.']);
                end
                obj.Models{column} = struct('Theta', theta, 'LengthScale', state.LengthScale, ...
                    'SignalSD', state.SignalSD, 'NoiseSD', state.NoiseSD, 'Alpha', state.Alpha, ...
                    'R', state.R, 'Jitter', state.Jitter, 'NegativeLogLikelihood', value, ...
                    'Optimization', optimization);
                obj.LengthScale(column, :) = state.LengthScale;
                obj.SignalSD(column) = state.SignalSD * obj.YScale(column);
                obj.NoiseSD(column) = state.NoiseSD * obj.YScale(column);
                obj.LogMarginalLikelihood(column) = -value - n * log(obj.YScale(column));
            end
            obj.Converged = all(converged);
            obj.IsFitted = true;
        end

        function [Y, SD] = predict(obj, X, options)
            %PREDICT - Predict responses and their predictive standard deviations
            arguments
                obj
                X
                options.IncludeNoise (1,1) {mustBeA(options.IncludeNoise, 'logical')} = true
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit GaussianProcess before prediction.');
            end
            X = double(patworks.internal.matrix(X));
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Predictor width differs from fitted GaussianProcess.');
            end
            standardized = (X - obj.XMean) ./ obj.XScale;
            n = size(standardized, 1);
            Y = zeros(n, obj.NumResponses);
            SD = zeros(n, obj.NumResponses);
            batch = max(1, floor(64 * 1024^2 / (8 * max(1, obj.NumSamples))));
            for column = 1:obj.NumResponses
                model = obj.Models{column};
                for first = 1:batch:n
                    rows = first:min(n, first + batch - 1);
                    Kq = patworks.regression.internal.gpKernel(standardized(rows, :), ...
                        obj.TrainingX, obj.Kernel, model.LengthScale, model.SignalSD);
                    Y(rows, column) = Kq * model.Alpha;
                    if nargout > 1
                        v = model.R.' \ Kq.';
                        variance = max(model.SignalSD^2 - sum(v.^2, 1).', 0);
                        if options.IncludeNoise
                            variance = variance + model.NoiseSD^2;
                        end
                        SD(rows, column) = sqrt(variance);
                    end
                end
            end
            if any(~isfinite(Y), 'all')
                error('patworks:regression:NumericalRange', ...
                    'GP prediction exceeded numeric range; rescale predictors.');
            end
            Y = obj.YMean + Y .* obj.YScale;
            SD = SD .* obj.YScale;
        end

        function [lo, hi, prediction, info] = predictInterval(obj, X, options)
            %predictInterval - Normal prediction intervals from the predictive SD
            %   [LO,HI,YP,INFO] = predictInterval(FITTED,X,Coverage=C) returns
            %   YP -/+ z*SD with z the (1+C)/2 normal quantile and SD the
            %   predictive SD of a new measurement (IncludeNoise=true).
            arguments
                obj
                X
                options.Coverage (1,1) {mustBeNumeric, mustBeReal, mustBeGreaterThan(options.Coverage, 0), mustBeLessThan(options.Coverage, 1)} = 0.95
                options.IncludeNoise (1,1) {mustBeA(options.IncludeNoise, 'logical')} = true
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            [prediction, sd] = obj.predict(X, IncludeNoise=options.IncludeNoise);
            zValue = -sqrt(2) * erfcinv(1 + options.Coverage);
            lo = prediction - zValue * sd;
            hi = prediction + zValue * sd;
            info = struct('SD', sd, 'Quantile', zValue, 'Coverage', options.Coverage, ...
                'Method', "gaussian-process");
        end

        function data = diagnostics(obj, X, Y, options)
            %DIAGNOSTICS - Return predictions, SD, residuals, metrics and hyperparameters
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
            [prediction, sd] = obj.predict(X);
            data = struct('Predictions', prediction, 'PredictionSD', sd, 'Residuals', [], ...
                'SquaredResiduals', [], 'StandardizedResiduals', [], 'Metrics', []);
            if ~isempty(Y)
                Y = patworks.regression.internal.responseMatrix(Y, size(prediction, 1), obj.NumResponses);
                data.Residuals = Y - prediction;
                data.SquaredResiduals = sum(data.Residuals.^2, 2);
                data.StandardizedResiduals = data.Residuals ./ sd;
                data.Metrics = patworks.regression.internal.predictionMetrics(Y, prediction);
            end
            data.LengthScale = obj.LengthScale;
            data.SignalSD = obj.SignalSD;
            data.NoiseSD = obj.NoiseSD;
            data.LogMarginalLikelihood = obj.LogMarginalLikelihood;
            data.Converged = obj.Converged;
        end

        function value = score(obj, X, Y, options)
            %SCORE - Return the averaged predictive R² over responses
            arguments
                obj
                X
                Y = []
                options.SampleWeights = []
            end
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
            if isempty(Y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            prediction = obj.predict(X);
            if isrow(Y) && ~isscalar(Y) && numel(Y) == size(prediction, 1)
                Y = Y(:);   % a row of n responses, as fit accepts it
            end
            value = patworks.metrics.r2(Y, prediction, ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
        end
    end
end

function tf = isAuto(value)
    tf = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        strcmpi(string(value), "auto");
end

function value = autoOrDouble(value)
    if isAuto(value)
        value = "auto";
    else
        value = double(value(:)).';
    end
end

function mustBeAutoOrPositive(value)
    %mustBeAutoOrPositive - Accept "auto" or positive finite numbers
    isNumber = isnumeric(value) && ~isempty(value) && isvector(value) && isreal(value) && ...
        all(isfinite(value)) && all(value > 0);
    if ~(isAuto(value) || isNumber)
        error('patworks:regression:InvalidHyperparameter', ...
            'Hyperparameter start values must be "auto" or positive finite numbers.');
    end
end
