classdef SparsePCA < patworks.Transformer
    %SparsePCA - Fit L1-bounded sparse latent factors without vendor engines
    %   FITTED = FIT(SparsePCA(NumComponents=K, L1Bound=C), X) fits unit-L2
    %   loading columns with L1 norm at most C (scalar or K-vector in
    %   [1, sqrt(P)]; default max(1, sqrt(P)/2)). Algorithm="deflation" or
    %   "als" supports Nonnegative, OrthogonalScores, Center, Scale, and
    %   InitialLoadings. Public scores always use the unique least-squares
    %   projection onto the fitted sparse dictionary, with full-covariance
    %   Mahalanobis T2 retained in ScoreCovariance and ScoreWhitening.
    %
    %   See also PCA, RotatedPCA, patworks.inspector.PCAInspector

    properties (SetAccess = private)
        NumComponents = 2
        L1Bound = []
        Algorithm = "deflation"
        Nonnegative = false
        OrthogonalScores = false
        Center = true
        Scale = false
        InitialLoadings = []
        Tolerance = 1e-8
        MaxIterations = 1000
        NJobs = "auto"
        NumComponentsFitted = 0
        Mean = []
        XScale = []
        XLoadings = []
        Projection = []
        XScores = []
        AlgorithmScores = []
        NumSamples = 0
        ScoreMean = []
        ScoreCovariance = []
        ScoreWhitening = []
        ExplainedVariance = []
        ExplainedVarianceRatio = []
        Iterations = []
        Converged = false
        ConvergenceStatus = "unfitted"
        ObjectiveHistory = []
        NonzeroLoadings = []
        L1BoundFitted = []
        Execution = struct()
    end

    methods
        function obj = SparsePCA(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.L1Bound {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Algorithm {mustBeTextScalar, mustBeMember(options.Algorithm, ["deflation", "als", "defl", "asls"])} = "deflation"
                options.Nonnegative (1,1) {mustBeA(options.Nonnegative, 'logical')} = false
                options.OrthogonalScores (1,1) {mustBeA(options.OrthogonalScores, 'logical')} = false
                options.Center (1,1) {mustBeA(options.Center, 'logical')} = true
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = false
                options.InitialLoadings {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-8
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1000
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            algorithm = string(options.Algorithm);
            if algorithm == "defl"
                algorithm = "deflation";
            elseif algorithm == "asls"
                algorithm = "als";
            end
            obj.NumComponents = options.NumComponents;
            obj.L1Bound = options.L1Bound;
            obj.Algorithm = algorithm;
            obj.Nonnegative = options.Nonnegative;
            obj.OrthogonalScores = options.OrthogonalScores;
            obj.Center = options.Center;
            obj.Scale = options.Scale;
            obj.InitialLoadings = options.InitialLoadings;
            obj.Tolerance = options.Tolerance;
            obj.MaxIterations = options.MaxIterations;
            obj.NJobs = options.NJobs;
        end

        function scores = transformLatent(obj, X)
            %transformLatent - Project onto the fitted sparse dictionary
            X = obj.validateTransformInput(X);
            scores = obj.transformCore(X);
        end

        function X = inverseTransform(obj, scores)
            %inverseTransform - Decode dictionary scores to feature units
            obj.requireFitted();
            scores = patworks.internal.matrix(scores);
            if size(scores, 2) ~= obj.NumComponentsFitted
                error('patworks:projection:ScoreSize', 'Scores have the wrong width.');
            end
            X = (scores * obj.XLoadings.') .* obj.XScale + obj.Mean;
        end

        function data = diagnostics(obj, X)
            %DIAGNOSTICS - Return reconstruction residuals and full-metric T2
            X = patworks.internal.unwrapData(X);
            data = patworks.decomposition.internal.latentDiagnostics(obj, X);
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Name sparse latent coordinates
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = patworks.decomposition.internal.componentNames("sparsepc", obj.NumFeaturesOut);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace feature axes with sparse score names
            obj.requireFitted();
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [n, p] = size(X);
            k = obj.NumComponents;
            if n <= k || p < k
                error('patworks:projection:SparseComponents', ...
                    'Need more samples than components and at least K variables.');
            end

            bounds = obj.L1Bound;
            if isempty(bounds)
                bounds = max(1, sqrt(p) / 2);
            end
            if isscalar(bounds)
                bounds = repmat(bounds, 1, k);
            end
            upperLimit = sqrt(p) + 8 * eps(sqrt(p));
            if ~isvector(bounds) || numel(bounds) ~= k || any(bounds < 1 | bounds > upperLimit)
                error('patworks:projection:SparseL1Bound', ...
                    'L1Bound must give K values between 1 and sqrt(features).');
            end

            obj.Mean = zeros(1, p);
            if obj.Center
                obj.Mean = mean(X, 1);
            end
            obj.XScale = ones(1, p);
            if obj.Scale
                obj.XScale = std(X, 0, 1);
                obj.XScale(obj.XScale == 0) = 1;
            end

            Z = (X - obj.Mean) ./ obj.XScale;
            amplitude = max(abs(Z), [], 'all');
            if amplitude == 0
                error('patworks:projection:SparseRank', ...
                    'Data have no variation in the requested fitted coordinates.');
            end
            working = Z / amplitude;
            [U, S, V] = svd(working, 'econ');
            singular = diag(S);
            rankValue = nnz(singular > max(size(Z)) * eps(max(singular)));
            if k > rankValue
                error('patworks:projection:SparseRank', ...
                    'Components exceed the numerical rank of the fitting data.');
            end

            initial = V(:, 1:k);
            if ~isempty(obj.InitialLoadings)
                if ~isequal(size(obj.InitialLoadings), [p, k])
                    error('patworks:projection:SparseInitialLoadings', ...
                        'InitialLoadings must be P-by-K.');
                end
                initial = obj.InitialLoadings;
            end

            if all(bounds >= sqrt(p)) && ~obj.Nonnegative
                result = struct('Loadings', V(:, 1:k), ...
                    'AlgorithmScores', U(:, 1:k) * S(1:k, 1:k), 'Iterations', 0, ...
                    'Converged', true, 'ConvergenceStatus', "unconstrained-SVD-optimum", ...
                    'ObjectiveHistory', sum(singular(k + 1:end).^2));
            else
                result = patworks.decomposition.internal.sparsePCACore( ...
                    working, initial, bounds, obj.Algorithm, obj.OrthogonalScores, ...
                    obj.Nonnegative, obj.Tolerance, obj.MaxIterations);
            end

            loadings = result.Loadings;
            if ~obj.Nonnegative
                signs = sign(sum(loadings.^3, 1));
                signs(signs == 0) = 1;
                loadings = loadings .* signs;
                result.AlgorithmScores = result.AlgorithmScores .* signs;
            end

            [left, diagonal, right] = svd(loadings, 'econ');
            values = diag(diagonal);
            if any(values <= max(size(loadings)) * eps(max(values)))
                error('patworks:projection:SparseLoadingRank', ...
                    'The fitted loading columns are not independent; relax sparsity or initialization.');
            end

            obj.XLoadings = loadings;
            obj.Projection = (left ./ values.') * right.';
            obj.XScores = Z * obj.Projection;
            obj.AlgorithmScores = result.AlgorithmScores * amplitude;
            [obj.ScoreMean, obj.ScoreCovariance, obj.ScoreWhitening] = ...
                patworks.decomposition.internal.latentScoreMetric(obj.XScores);

            cumulative = zeros(1, k);
            total = sum(working.^2, 'all');
            for count = 1:k
                prefix = loadings(:, 1:count);
                residual = working - working * pinv(prefix).' * prefix.';
                cumulative(count) = 1 - sum(residual.^2, 'all') / total;
            end
            obj.ExplainedVarianceRatio = [cumulative(1), diff(cumulative)].';
            obj.ExplainedVariance = diag(obj.ScoreCovariance);
            obj.NumSamples = n;
            obj.NumComponentsFitted = k;
            obj.NumFeaturesOut = k;
            obj.Iterations = result.Iterations;
            obj.Converged = result.Converged;
            obj.ConvergenceStatus = result.ConvergenceStatus;
            obj.ObjectiveHistory = result.ObjectiveHistory * amplitude^2;
            obj.NonzeroLoadings = sum(loadings ~= 0, 1);
            obj.L1BoundFitted = bounds;
            obj.Execution = struct('Method', "serial", ...
                'Backend', "ordered-alternating-updates", ...
                'Reason', "dependent-factor-updates", 'NJobsRequested', obj.NJobs);
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:NotFitted', 'Fit the latent model first.');
            end
        end

        function scores = transformCore(obj, X)
            scores = patworks.regression.internal.linearPredict( ...
                (X - obj.Mean) ./ obj.XScale, obj.Projection, ...
                zeros(1, obj.NumComponentsFitted), obj.NJobs);
        end
    end
end
