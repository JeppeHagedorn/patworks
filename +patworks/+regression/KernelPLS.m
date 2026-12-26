classdef KernelPLS < patworks.regression.internal.NativeRegressorBase
    %KernelPLS - Nonlinear PLS regression in a kernel feature space
    %   OBJ = patworks.regression.KernelPLS(NumComponents=A, Kernel="rbf")
    %   creates an unfitted kernel PLS model; FITTED = fit(OBJ,X,Y) (or
    %   fit(OBJ,D) for SpectralData D) extracts A latent variables from the
    %   kernel matrix of the calibration spectra (Rosipal & Trejo 2001), and
    %   predict(FITTED,XNEW) returns predicted responses. Use it for smooth
    %   nonlinear relations between spectra and responses; with
    %   Kernel="linear" its predictions are equal to those of PLS (default
    %   Algorithm) for one response, or with Scale=false (see Notes). Use PLS
    %   when the relation is linear, LocallyWeightedPLS when different
    %   regions of the data need different linear models, and RandomForest or
    %   GradientBoosting for threshold-like effects.
    %
    %   Options:
    %       NumComponents - number of LVs (2); choose by cross-validation
    %       Kernel        - "rbf" (default; Gaussian exp(-|x-z|²/(2s²))),
    %                       "polynomial" ((x'z/s² + Offset)^Degree) or
    %                       "linear" (x'z)
    %       KernelScale   - width s: "auto" (default; rbf: median pairwise
    %                       distance/sqrt(2), polynomial: RMS row norm, of
    %                       the centred calibration spectra) or a positive
    %                       number
    %       Degree        - polynomial degree (2)
    %       Offset        - polynomial offset (1)
    %       Scale         - false (default) centres the spectra only; true
    %                       also divides each variable by its SD
    %
    %   Properties (after fit):
    %       DualCoefficients  - n-by-q B with predictions Kc*B + YMean
    %       XScores, YScores  - n-by-A calibration scores T and U
    %       XRotations        - n-by-A map from the centred kernel of new
    %                           samples to their scores (U*inv(T'KU))
    %       TrainingX         - centred (and scaled) calibration spectra
    %       XMean, XScale, YMean - centring and scaling
    %       KernelColumnMean, KernelMean - training kernel means used to
    %                           centre the kernel of new samples
    %       FittedKernelScale - width s used (1 for linear)
    %       NumComponentsFitted - LVs extracted (fewer than NumComponents
    %                           when the kernel runs out of rank)
    %
    %   Methods: predict; transform (scores of new samples); diagnostics
    %   (predictions, residuals, metrics); score(X,Y,SampleWeights=W) (R²).
    %   Methods take SpectralData or a matrix; fit, predict and transform
    %   take Metadata=M from a pipeline and ignore it.
    %
    %   Notes:
    %       The kernel is evaluated on the centred (Scale=true: autoscaled)
    %       spectra and centred in feature space (Scholkopf, Smola & Muller
    %       1998); new samples are centred with the calibration kernel means.
    %       The responses are only centred: PLS(Scale=true) also autoscales
    %       them, so with several responses and Scale=true the linear kernel
    %       does not reproduce PLS. With several responses
    %       PLS(Algorithm="simpls") is a slightly different model.
    %       Algorithm: kernel NIPALS PLS (Rosipal & Trejo 2001, J. Mach.
    %       Learn. Res. 2, 97-123): t = K*u normalised (u = y for one
    %       response, else u = Y*c with c the leading eigenvector of Y'KY,
    %       the limit of the iteration), K and Y deflated by t, and
    %       B = U*inv(T'*K*U)*T'*Y with the undeflated centred K (solved
    %       with an rcond guard, pinv when singular).
    %       Fit stores the n-by-p calibration data and costs O(n^2*p + A*n^2);
    %       predict costs O(m*n*p).
    %       Tune KernelScale and NumComponents together by cross-validation
    %       (gridSearch); the rbf "auto" width is only a starting point.
    %       Guide: docs/MODELS.md (local and kernel models).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       template = patworks.regression.KernelPLS(NumComponents=4, Kernel="rbf");
    %       model = fit(template, d.role("calibration"));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.regression.PLS, patworks.decomposition.KernelPCA,
    %   patworks.regression.LocallyWeightedPLS, patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        NumComponents = 2 % Requested number of latent variables
        Kernel = "rbf" % "rbf", "polynomial" or "linear"
        KernelScale = "auto" % Kernel width s or "auto"
        Degree = 2 % Polynomial degree
        Offset = 1 % Polynomial offset
        Scale = false % Autoscale the spectra before the kernel
        NumComponentsFitted = 0 % Latent variables extracted
        FittedKernelScale = [] % Kernel width used
        TrainingX = [] % Centred (and scaled) calibration spectra
        XMean = [] % Calibration means
        XScale = [] % Calibration SDs or ones
        YMean = [] % Calibration response means
        KernelColumnMean = [] % Column means of the training kernel
        KernelMean = [] % Mean of all training kernel entries
        XScores = [] % Calibration X scores T
        YScores = [] % Calibration Y scores U
        XRotations = [] % Map from centred kernel rows to scores
        DualCoefficients = [] % Map from centred kernel rows to centred responses
    end

    methods
        function obj = KernelPLS(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Kernel {mustBeTextScalar,mustBeMember(options.Kernel,["rbf","polynomial","linear"])} = "rbf"
                options.KernelScale {mustBeKernelScale(options.KernelScale)} = "auto"
                options.Degree (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Offset (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 1
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
            end
            obj.NumComponents = double(options.NumComponents);
            obj.Kernel = string(options.Kernel);
            if isnumeric(options.KernelScale)
                obj.KernelScale = double(options.KernelScale);
            else
                obj.KernelScale = "auto";
            end
            obj.Degree = double(options.Degree);
            obj.Offset = double(options.Offset);
            obj.Scale = options.Scale;
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Extract kernel PLS components from the calibration set
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, Y] = obj.beginFit(X, Y);
            n = size(X, 1);
            if obj.NumComponents > n - 1
                error('patworks:regression:TooManyComponents', ...
                    'NumComponents must not exceed samples-1 = %d.', n - 1);
            end
            obj.XMean = mean(X, 1);
            obj.XScale = ones(1, size(X, 2));
            if obj.Scale
                obj.XScale = patworks.internal.columnSD(X);
            end
            Z = (X - obj.XMean) ./ obj.XScale;
            obj.TrainingX = Z;
            if isnumeric(obj.KernelScale)
                obj.FittedKernelScale = obj.KernelScale;
            else
                obj.FittedKernelScale = patworks.internal.kernelScale(Z, obj.Kernel);
            end
            [K, obj.KernelColumnMean, obj.KernelMean] = ...
                patworks.internal.centerKernel(patworks.internal.kernelMatrix(Z, Z, obj.kernelSpec()));
            obj.YMean = mean(Y, 1);
            Yc = Y - obj.YMean;

            [T, U] = kernelNIPALS(K, Yc, obj.NumComponents);
            count = size(T, 2);
            if count == 0
                error('patworks:regression:ZeroKernel', ...
                    'The centred kernel is zero; the calibration spectra are all equal.');
            end
            inner = T.' * K * U;
            if rcond(inner) > 1e-12
                rotation = U / inner;
            else
                rotation = U * pinv(inner);
            end
            obj.XScores = T;
            obj.YScores = U;
            obj.XRotations = rotation;
            obj.DualCoefficients = rotation * (T.' * Yc);
            obj.NumComponentsFitted = count;
            obj.IsFitted = true;
        end

        function Y = predict(obj, X, options)
            %PREDICT - Predict responses from the centred kernel of new samples
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            Y = obj.testKernel(X) * obj.DualCoefficients + obj.YMean;
        end

        function T = transform(obj, X, options)
            %TRANSFORM - Return kernel PLS scores of new samples
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            T = obj.testKernel(X) * obj.XRotations;
        end
    end

    methods (Access = private)
        function spec = kernelSpec(obj)
            spec = struct('Kind', obj.Kernel, 'Scale', obj.FittedKernelScale, ...
                'Degree', obj.Degree, 'Offset', obj.Offset);
        end

        function K = testKernel(obj, X)
            X = obj.predictorMatrix(X);
            Z = (X - obj.XMean) ./ obj.XScale;
            K = patworks.internal.centerKernel( ...
                patworks.internal.kernelMatrix(Z, obj.TrainingX, obj.kernelSpec()), ...
                obj.KernelColumnMean, obj.KernelMean);
        end
    end
end

function [T, U] = kernelNIPALS(K, Y, count)
    % Kernel NIPALS PLS (Rosipal & Trejo 2001) with kernel and Y deflation.
    n = size(K, 1);
    q = size(Y, 2);
    T = zeros(n, count);
    U = zeros(n, count);
    scale = max(abs(diag(K)));
    extracted = 0;
    for a = 1:count
        if q == 1
            u = Y;
            t = K * u;
        else
            % NIPALS converges to u = Y*c, c the leading eigenvector of
            % Y'KY. Solve for it: the iteration started at one response
            % stays in the wrong mode when that response is orthogonal to
            % the leading one, and is slow when two modes are close.
            [vectors, values] = eig(symmetric(Y.' * (K * Y)), 'vector');
            [~, leading] = max(values);
            u = Y * vectors(:, leading);
            u = u / norm(u);
            t = K * u;
            % sign as NIPALS: t follows the response with the most variance
            [~, column] = max(sum(Y.^2, 1));
            if Y(:, column).' * t < 0
                u = -u;
                t = -t;
            end
        end
        tNorm = norm(t);
        if ~(tNorm > 1e-12 * scale * max(norm(u), realmin)) || ~(norm(u) > 0)
            break
        end
        t = t / tNorm;
        T(:, a) = t;
        U(:, a) = u;
        Kt = K * t;
        K = K - t * Kt.' - Kt * t.' + t * (t.' * Kt) * t.';
        K = symmetric(K);
        Y = Y - t * (t.' * Y);
        extracted = a;
    end
    T = T(:, 1:extracted);
    U = U(:, 1:extracted);
end

function A = symmetric(A)
    A = (A + A.') / 2;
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
