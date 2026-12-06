classdef LSSVM
    %LSSVM - Predict responses with a least-squares support vector machine
    %   OBJ = patworks.regression.LSSVM(Gamma=10) creates an unfitted LS-SVM
    %   regression; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D) for SpectralData D)
    %   solves one linear system for the kernel weights and bias of all
    %   responses, and predict(FITTED,XNEW) returns predicted responses. It
    %   also returns the exact leave-one-out residuals at no extra cost. Use
    %   it as a fast nonlinear (kernel ridge) calibration, tuning Gamma and
    %   KernelScale on the LOO error; use SVR when a few reference values are
    %   wrong (LS-SVM uses a squared loss, so every sample is a support
    %   vector), GaussianProcess when you need predictive uncertainty, and
    %   PLS for linear calibrations.
    %
    %   Options:
    %       Gamma       - regularisation (10): weight of the squared errors
    %                     against the smoothness term; larger fits the
    %                     calibration set more tightly (ridge 1/Gamma)
    %       Kernel      - "rbf" (default; exp(-|x-z|²/(2*s²))), "linear",
    %                     "polynomial" ((x'z/s² + Coef0)^Degree) or
    %                     "sigmoid" (tanh(x'z/s² + Coef0))
    %       KernelScale - s: "auto" (default; median heuristic as in SVMDA) or
    %                     a positive number
    %       Degree      - polynomial degree (3)
    %       Coef0       - constant of the polynomial and sigmoid kernels (1)
    %       Scale       - autoscale variables before training (true)
    %       CacheSizeMB - memory for one prediction kernel block (128)
    %
    %   Properties (after fit):
    %       Alpha, Bias       - n-by-q kernel weights and 1-by-q bias:
    %                           f(x) = K(x, TrainingX)*Alpha + Bias
    %       LOOResiduals      - n-by-q exact leave-one-out residuals
    %                           y_i - f_(-i)(x_i)
    %       LOOPredictions    - n-by-q leave-one-out predictions
    %       PRESS, RMSELOO    - 1-by-q sum of squared and root mean squared
    %                           LOO residuals
    %       Coef, Intercept   - linear kernel only: q-by-p coefficients and
    %                           1-by-q intercept in original units
    %       Solver            - "cholesky" or "lu" (indefinite kernels)
    %       TrainingX, FittedKernelScale, XMean, XScale, NumSamples,
    %       NumResponses
    %
    %   Methods: predict(FITTED,X); diagnostics(FITTED,X,Y) (predictions,
    %   residuals, metrics, LOO residuals); score(FITTED,X,Y,SampleWeights=W)
    %   (R², as PLS). Methods take SpectralData or a matrix; fit and predict
    %   accept Metadata=M and ignore it.
    %
    %   Notes:
    %       The model solves [0 1'; 1 K+I/Gamma] [b; alpha] = [0; y]
    %       (Suykens & Vandewalle 1999), i.e. kernel ridge regression with an
    %       unpenalised bias. The LOO residual of sample i is
    %       alpha_i / [inv(H)]_ii for that system H (Cawley & Talbot 2004,
    %       Neural Networks 17:1467); it is exact for the given Gamma and
    %       kernel, with the X scaling of the full calibration set.
    %       The kernel matrix is n-by-n; memory grows with n^2.
    %       References: Suykens & Vandewalle (1999) Neural Processing Letters
    %       9:293; Suykens et al. (2002) Least Squares Support Vector
    %       Machines, World Scientific. Guide: docs/MODELS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.LSSVM(Gamma=100, Kernel="linear"), cal);
    %       fprintf("RMSE (LOO) %.3f\n", model.RMSELOO);
    %       patworks.plot.predicted(model, cal, d.role("test"));
    %
    %   See also patworks.regression.SVR, patworks.regression.GaussianProcess,
    %   patworks.regression.PLS, patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        Gamma = 10
        Kernel = "rbf"
        KernelScale = "auto"
        Degree = 3
        Coef0 = 1
        Scale = true
        CacheSizeMB = 128
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumSamples = 0
        NumResponses = 0
        XMean = []
        XScale = []
        TrainingX = []
        FittedKernelScale = []
        Alpha = []
        Bias = []
        LOOResiduals = []
        LOOPredictions = []
        PRESS = []
        RMSELOO = []
        Coef = []
        Intercept = []
        Solver = ""
    end

    methods
        function obj = LSSVM(options)
            arguments
                options.Gamma (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 10
                options.Kernel {mustBeTextScalar, mustBeMember(options.Kernel, ["linear", "rbf", "polynomial", "sigmoid"])} = "rbf"
                options.KernelScale {mustBeKernelScale(options.KernelScale)} = "auto"
                options.Degree (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 3
                options.Coef0 (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = 1
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = true
                options.CacheSizeMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 128
            end
            obj.Gamma = double(options.Gamma);
            obj.Kernel = string(options.Kernel);
            if isnumeric(options.KernelScale)
                obj.KernelScale = double(options.KernelScale);
            else
                obj.KernelScale = "auto";
            end
            obj.Degree = double(options.Degree);
            obj.Coef0 = double(options.Coef0);
            obj.Scale = options.Scale;
            obj.CacheSizeMB = double(options.CacheSizeMB);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Solve the LS-SVM system and the leave-one-out residuals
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
            obj.TrainingX = standardized;
            obj.FittedKernelScale = [];
            if obj.Kernel ~= "linear"
                if isnumeric(obj.KernelScale)
                    obj.FittedKernelScale = obj.KernelScale;
                else
                    obj.FittedKernelScale = patworks.internal.kernel.medianScale(standardized);
                end
            end

            K = patworks.internal.kernel.kernelMatrix(standardized, standardized, obj.Kernel, ...
                obj.FittedKernelScale, obj.Degree, obj.Coef0);
            if any(~isfinite(K), 'all')
                error('patworks:regression:KernelRange', ...
                    'Kernel arithmetic exceeded numeric range; rescale predictors.');
            end
            A = (K + K.') / 2 + eye(n) / obj.Gamma;
            [R, flag] = chol(A);
            if flag == 0
                % H = [0 1'; 1 A]: Schur complement on the bias (Suykens et al. 2002, 3.2).
                unit = ones(n, 1);
                eta = R \ (R.' \ unit);
                nu = R \ (R.' \ Y);
                total = unit.' * eta;
                bias = (unit.' * nu) / total;
                alpha = nu - eta * bias;
                Rinv = R \ eye(n);
                diagonal = sum(Rinv.^2, 2) - eta.^2 / total;
                obj.Solver = "cholesky";
            else
                H = [0, ones(1, n); ones(n, 1), A];
                if rcond(H) > 1e-12
                    Hinv = H \ eye(n + 1);
                else
                    Hinv = pinv(H);
                end
                solution = Hinv * [zeros(1, q); Y];
                bias = solution(1, :);
                alpha = solution(2:end, :);
                diagonal = diag(Hinv);
                diagonal = diagonal(2:end);
                obj.Solver = "lu";
            end
            obj.Alpha = alpha;
            obj.Bias = bias;
            obj.LOOResiduals = alpha ./ diagonal;
            obj.LOOPredictions = Y - obj.LOOResiduals;
            obj.PRESS = sum(obj.LOOResiduals.^2, 1);
            obj.RMSELOO = sqrt(obj.PRESS / n);
            if any(~isfinite([alpha(:); bias(:); obj.LOOResiduals(:)]))
                error('patworks:regression:NumericalRange', ...
                    'LS-SVM system is singular; use a smaller Gamma (more regularisation).');
            end
            obj.Coef = [];
            obj.Intercept = [];
            if obj.Kernel == "linear"
                weight = (standardized.' * alpha) ./ obj.XScale.';
                obj.Coef = weight.';
                obj.Intercept = bias - obj.XMean * weight;
            end
            obj.IsFitted = true;
        end

        function Y = predict(obj, X, options)
            %PREDICT - Predict responses in original units
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit LSSVM before prediction.');
            end
            X = double(patworks.internal.matrix(X));
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Predictor width differs from fitted LSSVM.');
            end
            standardized = (X - obj.XMean) ./ obj.XScale;
            spec = struct('Kernel', obj.Kernel, 'KernelScale', obj.FittedKernelScale, ...
                'Degree', obj.Degree, 'Coef0', obj.Coef0);
            Y = patworks.regression.internal.kernelPredict(standardized, obj.TrainingX, ...
                obj.Alpha, obj.Bias, spec, obj.CacheSizeMB);
        end

        function data = diagnostics(obj, X, Y, options)
            %DIAGNOSTICS - Return predictions, residuals, metrics and LOO residuals
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
            prediction = obj.predict(X);
            data = struct('Predictions', prediction, 'Residuals', [], ...
                'SquaredResiduals', [], 'Metrics', []);
            if ~isempty(Y)
                Y = patworks.regression.internal.responseMatrix(Y, size(prediction, 1), obj.NumResponses);
                data.Residuals = Y - prediction;
                data.SquaredResiduals = sum(data.Residuals.^2, 2);
                data.Metrics = patworks.regression.internal.predictionMetrics(Y, prediction);
            end
            data.LOOResiduals = obj.LOOResiduals;
            data.LOOPredictions = obj.LOOPredictions;
            data.PRESS = obj.PRESS;
            data.RMSELOO = obj.RMSELOO;
            data.Alpha = obj.Alpha;
            data.Bias = obj.Bias;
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

function mustBeKernelScale(value)
    %mustBeKernelScale - Accept "auto" or one positive finite number
    isAuto = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        strcmpi(string(value), "auto");
    isWidth = isnumeric(value) && isscalar(value) && isreal(value) && ...
        isfinite(value) && value > 0;
    if ~(isAuto || isWidth)
        error('patworks:regression:KernelScale', ...
            'KernelScale must be "auto" or a positive finite number.');
    end
end
