classdef OneClassSVM
    %OneClassSVM - Flag samples outside the support of the calibration data
    %   OBJ = patworks.outliers.OneClassSVM(Nu=0.05) creates an unfitted
    %   novelty detector; FITTED = fit(OBJ,XCAL) learns a boundary around the
    %   calibration spectra (one-class SVM, Schölkopf et al. 2001) and
    %   predict(FITTED,X) returns 1 (inside) or -1 (outside) for each sample
    %   of X. Use it when normal samples do not form one elliptical cloud
    %   (several products, process states or nonlinear structure), so a
    %   single T² limit is too wide or too narrow; use HotellingT2 and
    %   QResiduals of a PCA model when you also want the limits and
    %   contributions in model terms.
    %
    %   Options:
    %       Nu            - expected fraction of calibration outliers, in
    %                       (0,1] (0.05); also a lower bound on the fraction
    %                       of support vectors
    %       Kernel        - "rbf" (default; exp(-|x-z|²/(2*s²))), "linear",
    %                       "polynomial" ((x'z/s² + Coef0)^Degree) or
    %                       "sigmoid" (tanh(x'z/s² + Coef0))
    %       KernelScale   - s: "auto" (default; median heuristic as in SVMDA)
    %                       or a positive number; smaller s follows the data
    %                       more closely
    %       Degree        - polynomial degree (3)
    %       Coef0         - constant of the polynomial and sigmoid kernels (1)
    %       Scale         - autoscale variables before training (true)
    %       Tolerance     - SMO convergence tolerance (1e-3)
    %       MaxIterations - SMO iteration limit (100000)
    %       CacheSizeMB   - kernel cache memory (128)
    %
    %   Properties (after fit):
    %       CriticalValue - limit of the anomaly score, 0 (Limit is the same)
    %       SupportVectors, Coefficients, Rho - the decision function
    %                       f(x) = K(x,SupportVectors)*Coefficients - Rho
    %                       on standardized X
    %       SupportIndices, Convergence, Converged, FittedKernelScale,
    %       XMean, XScale, NumSamples
    %
    %   Methods: predict (1 / -1), decisionFunction (f(x): positive inside),
    %   predictResiduals and scoreSamples (anomaly score -f(x)/Rho: above 0
    %   is outside), fitPredict, fitPredictResiduals. All take SpectralData
    %   or a matrix; Metadata=M is accepted and ignored.
    %
    %   Notes:
    %       About a fraction Nu of the calibration samples falls outside
    %       (the nu-property: outside <= Nu <= support vectors). Choose Nu
    %       as the share of calibration samples you are willing to flag.
    %       With the Gaussian kernel the one-class SVM is equivalent to
    %       support vector data description (SVDD, Tax & Duin 2004, Machine
    %       Learning 54:45): the smallest sphere in feature space with
    %       C = 1/(Nu*n); no separate SVDD class is provided.
    %       Put preprocessing and PCA in front of it with a Pipeline-fitted
    %       transform; the detector itself only standardizes (Scale).
    %       Solver: SMO with second-order working set selection (Fan, Chen
    %       & Lin 2005, JMLR 6:1889; Chang & Lin 2011, ACM TIST 2:27).
    %       Reference: Schölkopf, Platt, Shawe-Taylor, Smola & Williamson
    %       (2001) Neural Computation 13:1443. Guide: docs/MODELS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       scorer = fit(patworks.decomposition.PCA(NumComponents=4), cal);
    %       detector = fit(patworks.outliers.OneClassSVM(Nu=0.1), transform(scorer, cal));
    %       flags = predict(detector, transform(scorer, d.role("test")));
    %       fprintf("%d of %d test samples outside\n", sum(flags == -1), numel(flags));
    %
    %   See also patworks.outliers.HotellingT2, patworks.outliers.QResiduals,
    %   patworks.classification.SVMDA, patworks.plot.outlierMap

    properties (SetAccess = private)
        Nu = 0.05
        Kernel = "rbf"
        KernelScale = "auto"
        Degree = 3
        Coef0 = 1
        Scale = true
        Tolerance = 1e-3
        MaxIterations = 100000
        CacheSizeMB = 128
        IsFitted = false
        NumFeaturesIn = 0
        NumSamples = 0
        XMean = []
        XScale = []
        FittedKernelScale = []
        SupportVectors = []
        Coefficients = []
        SupportIndices = []
        Rho = NaN
        CriticalValue = 0
        Convergence = struct()
        Converged = false
    end

    properties (Dependent)
        Limit
    end

    methods
        function obj = OneClassSVM(options)
            arguments
                options.Nu (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive, mustBeLessThanOrEqual(options.Nu, 1)} = 0.05
                options.Kernel {mustBeTextScalar, mustBeMember(options.Kernel, ["linear", "rbf", "polynomial", "sigmoid"])} = "rbf"
                options.KernelScale {mustBeKernelScale(options.KernelScale)} = "auto"
                options.Degree (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 3
                options.Coef0 (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = 1
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = true
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-3
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100000
                options.CacheSizeMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 128
            end
            obj.Nu = double(options.Nu);
            obj.Kernel = string(options.Kernel);
            if isnumeric(options.KernelScale)
                obj.KernelScale = double(options.KernelScale);
            else
                obj.KernelScale = "auto";
            end
            obj.Degree = double(options.Degree);
            obj.Coef0 = double(options.Coef0);
            obj.Scale = options.Scale;
            obj.Tolerance = double(options.Tolerance);
            obj.MaxIterations = double(options.MaxIterations);
            obj.CacheSizeMB = double(options.CacheSizeMB);
        end

        function value = get.Limit(obj)
            value = obj.CriticalValue;
        end

        function obj = fit(obj, X, y, options)
            %FIT - Learn the one-class boundary of the calibration rows
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            mustBeFinite(X);
            X = double(patworks.internal.matrix(X));
            [n, p] = size(X);
            if n < 2
                error('patworks:outliers:TooFewSamples', 'At least two calibration rows are required.');
            end
            obj.IsFitted = false;
            obj.NumFeaturesIn = p;
            obj.NumSamples = n;
            obj.XMean = zeros(1, p);
            obj.XScale = ones(1, p);
            if obj.Scale
                obj.XMean = mean(X, 1);
                obj.XScale = std(X, 0, 1);
                obj.XScale(obj.XScale == 0) = 1;
            end
            standardized = (X - obj.XMean) ./ obj.XScale;
            obj.FittedKernelScale = [];
            if obj.Kernel ~= "linear"
                if isnumeric(obj.KernelScale)
                    obj.FittedKernelScale = obj.KernelScale;
                else
                    obj.FittedKernelScale = patworks.internal.kernel.medianScale(standardized);
                end
            end

            % Feasible start of LIBSVM: alpha in [0,1], sum(alpha) = Nu*n.
            total = obj.Nu * n;
            whole = floor(total);
            start = zeros(n, 1);
            start(1:whole) = 1;
            if whole < n
                start(whole + 1) = total - whole;
            end
            settings = struct('Kernel', obj.Kernel, 'KernelScale', obj.FittedKernelScale, ...
                'Degree', obj.Degree, 'Coef0', obj.Coef0, 'Tolerance', obj.Tolerance, ...
                'MaxIterations', obj.MaxIterations, 'CacheSizeMB', obj.CacheSizeMB, ...
                'Formulation', "standard");
            solution = patworks.internal.kernel.smoSolve(standardized, (1:n).', ones(n, 1), ...
                zeros(n, 1), ones(n, 1), start, settings);
            if any(~isfinite([solution.Alpha; solution.Rho]))
                error('patworks:outliers:NumericalRange', ...
                    'One-class SVM arithmetic exceeded numeric range; rescale predictors.');
            end
            support = find(solution.Alpha > 0);
            obj.SupportIndices = support;
            obj.SupportVectors = standardized(support, :);
            obj.Coefficients = solution.Alpha(support);
            obj.Rho = solution.Rho;
            obj.Converged = solution.Converged;
            obj.Convergence = struct('Converged', solution.Converged, ...
                'KKTResidual', solution.MaximalViolation, 'Iterations', solution.Iterations, ...
                'StopReason', solution.StopReason, 'DualObjective', -solution.Objective, ...
                'SupportVectorCount', numel(support), ...
                'BoundedSupportVectorCount', nnz(solution.Alpha >= 1), ...
                'KernelCacheBytes', solution.KernelCacheBytes, 'Solver', solution.Solver);
            obj.IsFitted = true;
        end

        function values = decisionFunction(obj, X, options)
            %decisionFunction - Return f(x): positive inside, negative outside
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Fit the detector and retain the returned value first.');
            end
            X = double(patworks.internal.matrix(X));
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Expected %d variables, received %d.', obj.NumFeaturesIn, size(X, 2));
            end
            standardized = (X - obj.XMean) ./ obj.XScale;
            n = size(standardized, 1);
            values = -obj.Rho * ones(n, 1);
            batch = max(1, floor(obj.CacheSizeMB * 1024^2 / (8 * max(1, numel(obj.Coefficients)))));
            for first = 1:batch:n
                rows = first:min(n, first + batch - 1);
                K = patworks.internal.kernel.kernelMatrix(standardized(rows, :), obj.SupportVectors, ...
                    obj.Kernel, obj.FittedKernelScale, obj.Degree, obj.Coef0);
                values(rows) = K * obj.Coefficients - obj.Rho;
            end
            if any(~isfinite(values))
                error('patworks:outliers:NumericalRange', ...
                    'One-class SVM arithmetic exceeded numeric range; rescale predictors.');
            end
        end

        function labels = predict(obj, X, y, options)
            %PREDICT - Return 1 inside the boundary and -1 outside
            arguments
                obj
                X
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            values = obj.predictResiduals(X);
            labels = ones(size(values));
            labels(values > obj.CriticalValue) = -1;
        end

        function values = predictResiduals(obj, X, y, options)
            %predictResiduals - Return the anomaly score -f(x)/Rho (above 0: outside)
            arguments
                obj
                X
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            values = -obj.decisionFunction(X) / max(abs(obj.Rho), realmin);
        end

        function values = scoreSamples(obj, X, options)
            %scoreSamples - Return the anomaly scores (as predictResiduals)
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            values = obj.predictResiduals(X);
        end

        function [values, obj] = fitPredictResiduals(obj, X, y, options)
            %fitPredictResiduals - Fit and return the calibration anomaly scores
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            values = obj.predictResiduals(X);
        end

        function [labels, obj] = fitPredict(obj, X, y, options)
            %fitPredict - Fit and return the calibration labels (1 / -1)
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            labels = obj.predict(X);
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
        error('patworks:outliers:KernelScale', ...
            'KernelScale must be "auto" or a positive finite number.');
    end
end
