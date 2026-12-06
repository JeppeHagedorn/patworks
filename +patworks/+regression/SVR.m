classdef SVR
    %SVR - Predict responses with support vector regression (epsilon or nu)
    %   OBJ = patworks.regression.SVR(Kernel="rbf") creates an unfitted
    %   support vector regression; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D) for
    %   SpectralData D) fits one model per response column, ignoring errors
    %   smaller than a tube half-width epsilon and penalising larger ones
    %   linearly, and predict(FITTED,XNEW) returns predicted responses. Use it
    %   when the relation between spectra and response is nonlinear or a few
    %   reference values are wrong (the loss is linear, not squared); use PLS
    %   for linear calibrations, GaussianProcess when you also want a
    %   predictive standard deviation, and LSSVM for a faster squared-loss
    %   kernel model. For full spectra put PCA or PLS scores in front
    %   (Pipeline), as in the Example.
    %
    %   Options:
    %       Type          - "epsilon" (default; tube half-width Epsilon) or
    %                       "nu" (Nu sets the fraction of support vectors and
    %                       the fit chooses epsilon)
    %       BoxConstraint - penalty C on errors outside the tube (1)
    %       Epsilon       - tube half-width for Type="epsilon", in units of
    %                       the response standard deviation (0.1)
    %       Nu            - nu in (0,1] for Type="nu" (0.5)
    %       Kernel        - "rbf" (default; exp(-|x-z|²/(2*s²))), "linear",
    %                       "polynomial" ((x'z/s² + Coef0)^Degree) or
    %                       "sigmoid" (tanh(x'z/s² + Coef0))
    %       KernelScale   - s: "auto" (default; median heuristic as in SVMDA)
    %                       or a positive number
    %       Degree        - polynomial degree (3)
    %       Coef0         - constant of the polynomial and sigmoid kernels (1)
    %       Scale         - autoscale variables before training (true)
    %       Tolerance     - SMO convergence tolerance (1e-3)
    %       MaxIterations - SMO iteration limit per response (100000)
    %       CacheSizeMB   - kernel cache memory (128)
    %       NJobs         - parallel workers over responses ("auto")
    %
    %   Properties (after fit):
    %       Models            - one struct per response: SupportVectors,
    %                           Coefficients (alpha - alpha*), Bias, Epsilon,
    %                           SupportIndices, Convergence (standardized units)
    %       FittedEpsilon     - 1-by-q tube half-width in response units
    %       Coef, Intercept   - linear kernel only: q-by-p coefficients and
    %                           1-by-q intercept in original units
    %       FittedKernelScale - kernel scale used ([] for linear)
    %       Converged, Convergence, XMean, XScale, YMean, YScale,
    %       NumSamples, NumResponses
    %
    %   Methods: predict(FITTED,X); diagnostics(FITTED,X,Y) (predictions,
    %   residuals, metrics, support vector counts, dual coefficients, bias,
    %   convergence); score(FITTED,X,Y,SampleWeights=W) (R², as PLS).
    %   Methods take SpectralData or a matrix; fit and predict accept
    %   Metadata=M and ignore it.
    %
    %   Notes:
    %       Each response is centred and divided by its standard deviation
    %       before fitting, so Epsilon and BoxConstraint do not depend on
    %       the response units; FittedEpsilon is in response units.
    %       Tune BoxConstraint, KernelScale and Epsilon (or Nu) by
    %       cross-validation, e.g. gridSearch with parameterGrid(struct(
    %       'BoxConstraint', 10.^(-1:3), 'KernelScale', s*2.^(-2:2))).
    %       nu-SVR: at most a fraction Nu of the calibration samples lie
    %       outside the tube and at least a fraction Nu are support vectors.
    %       Solver: SMO with second-order working set selection (Fan, Chen
    %       & Lin 2005, JMLR 6:1889), as in LIBSVM (Chang & Lin 2011, ACM
    %       TIST 2:27); written natively from the papers.
    %       References: Vapnik (1995) The Nature of Statistical Learning
    %       Theory; Schölkopf et al. (2000) Neural Computation 12:1207; Smola
    %       & Schölkopf (2004) Statistics and Computing 14:199. Guide:
    %       docs/MODELS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=6), ...
    %           patworks.regression.SVR(BoxConstraint=10, Epsilon=0.05, NJobs=1)}), cal);
    %       patworks.plot.predicted(model, cal, d.role("test"));
    %
    %   See also patworks.regression.LSSVM, patworks.regression.GaussianProcess,
    %   patworks.regression.PLS, patworks.classification.SVMDA

    properties (SetAccess = private)
        Type = "epsilon"
        BoxConstraint = 1
        Epsilon = 0.1
        Nu = 0.5
        Kernel = "rbf"
        KernelScale = "auto"
        Degree = 3
        Coef0 = 1
        Scale = true
        Tolerance = 1e-3
        MaxIterations = 100000
        CacheSizeMB = 128
        NJobs = "auto"
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumSamples = 0
        NumResponses = 0
        XMean = []
        XScale = []
        YMean = []
        YScale = []
        FittedKernelScale = []
        FittedEpsilon = []
        Models = {}
        Coef = []
        Intercept = []
        Convergence = {}
        Converged = false
        Execution = struct()
    end

    methods
        function obj = SVR(options)
            arguments
                options.Type {mustBeTextScalar, mustBeMember(options.Type, ["epsilon", "nu"])} = "epsilon"
                options.BoxConstraint (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1
                options.Epsilon (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 0.1
                options.Nu (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive, mustBeLessThanOrEqual(options.Nu, 1)} = 0.5
                options.Kernel {mustBeTextScalar, mustBeMember(options.Kernel, ["linear", "rbf", "polynomial", "sigmoid"])} = "rbf"
                options.KernelScale {mustBeKernelScale(options.KernelScale)} = "auto"
                options.Degree (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 3
                options.Coef0 (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = 1
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = true
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-3
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100000
                options.CacheSizeMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 128
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.Type = string(options.Type);
            obj.BoxConstraint = double(options.BoxConstraint);
            obj.Epsilon = double(options.Epsilon);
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
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Fit one support vector regression per response column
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
            obj.YMean = mean(Y, 1);
            obj.YScale = std(Y, 0, 1);
            obj.YScale(~(obj.YScale > 0)) = 1;
            Z = (Y - obj.YMean) ./ obj.YScale;

            obj.FittedKernelScale = [];
            if obj.Kernel ~= "linear"
                if isnumeric(obj.KernelScale)
                    obj.FittedKernelScale = obj.KernelScale;
                else
                    obj.FittedKernelScale = patworks.internal.kernel.medianScale(standardized);
                end
            end

            execution = patworks.internal.parallelPlan(q, NJobs=obj.NJobs, ...
                WorkEstimate=q * numel(X) * n, TaskName="SVR responses");
            settings = struct('Type', obj.Type, 'Kernel', obj.Kernel, ...
                'KernelScale', obj.FittedKernelScale, 'Degree', obj.Degree, 'Coef0', obj.Coef0, ...
                'BoxConstraint', obj.BoxConstraint, 'Epsilon', obj.Epsilon, 'Nu', obj.Nu, ...
                'Tolerance', obj.Tolerance, 'MaxIterations', obj.MaxIterations, ...
                'CacheSizeMB', obj.CacheSizeMB / (3 * execution.Concurrency));
            models = patworks.internal.executeTasks( ...
                @(column) patworks.regression.internal.svrDualFit(standardized, Z(:, column), settings), ...
                execution);
            obj.Models = models;
            obj.Execution = execution;
            obj.Convergence = cellfun(@(model) model.Convergence, models, UniformOutput=false);
            obj.Converged = all(cellfun(@(report) report.Converged, obj.Convergence));
            obj.FittedEpsilon = cellfun(@(model) model.Epsilon, models).' .* obj.YScale;
            obj.Coef = [];
            obj.Intercept = [];
            if obj.Kernel == "linear"
                obj.Coef = zeros(q, p);
                obj.Intercept = zeros(1, q);
                for column = 1:q
                    weight = models{column}.WeightVector ./ obj.XScale.' * obj.YScale(column);
                    obj.Coef(column, :) = weight.';
                    obj.Intercept(column) = obj.YMean(column) + ...
                        obj.YScale(column) * models{column}.Bias - obj.XMean * weight;
                end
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
            standardized = obj.prepareQuery(X);
            n = size(standardized, 1);
            Y = zeros(n, obj.NumResponses);
            spec = obj.kernelSpec();
            for column = 1:obj.NumResponses
                model = obj.Models{column};
                Y(:, column) = patworks.regression.internal.kernelPredict(standardized, ...
                    model.SupportVectors, model.Coefficients, model.Bias, spec, obj.CacheSizeMB);
            end
            Y = obj.YMean + Y .* obj.YScale;
        end

        function data = diagnostics(obj, X, Y, options)
            %DIAGNOSTICS - Return predictions, residuals, metrics and the dual solution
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
            data.SupportVectorCounts = cellfun(@(model) numel(model.SupportIndices), obj.Models).';
            data.SupportIndices = cellfun(@(model) model.SupportIndices, obj.Models, UniformOutput=false).';
            data.DualCoefficients = cellfun(@(model) model.Coefficients, obj.Models, UniformOutput=false).';
            data.Bias = cellfun(@(model) model.Bias, obj.Models).';
            data.Epsilon = obj.FittedEpsilon;
            data.Converged = obj.Converged;
            data.Convergence = obj.Convergence;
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

    methods (Access = private)
        function standardized = prepareQuery(obj, X)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit SVR before prediction.');
            end
            X = double(patworks.internal.matrix(X));
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Predictor width differs from fitted SVR.');
            end
            standardized = (X - obj.XMean) ./ obj.XScale;
        end

        function spec = kernelSpec(obj)
            spec = struct('Kernel', obj.Kernel, 'KernelScale', obj.FittedKernelScale, ...
                'Degree', obj.Degree, 'Coef0', obj.Coef0);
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
