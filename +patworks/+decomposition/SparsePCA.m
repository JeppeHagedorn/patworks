classdef SparsePCA < patworks.Transformer
    %SparsePCA - PCA whose loadings are zero outside a few variables
    %   OBJ = patworks.decomposition.SparsePCA(NumComponents=A,L1Bound=C)
    %   creates an unfitted model; FITTED = fit(OBJ,X) (or fit(OBJ,D)) finds
    %   A loading vectors of unit length whose sum of absolute values is at
    %   most C, which forces many loadings to exactly zero, while explaining
    %   as much variance as possible. Use it when you want each component to
    %   point at a few wavelengths or process variables; use PCA for the
    %   most variance per component, and RotatedPCA for simpler but not
    %   sparse loadings.
    %
    %   Options:
    %       NumComponents    - number of components (2); fewer than samples
    %       L1Bound          - sparsity bound per component, scalar or 1-by-A,
    %                          between 1 (one variable) and sqrt(p) (no
    %                          sparsity); [] = max(1, sqrt(p)/2)
    %       Algorithm        - "deflation" (default; one component at a
    %                          time, the SPC algorithm of Witten et al.
    %                          2009) or "als" (all components together by
    %                          alternating least squares); "defl" and
    %                          "asls" are accepted aliases of the two
    %       Nonnegative      - force loadings >= 0 (false)
    %       OrthogonalScores - keep the algorithm's scores orthogonal
    %                          (false); a heuristic, not a published
    %                          orthogonal-score sparse PCA
    %       Center           - subtract the column means (true)
    %       Scale            - divide by column standard deviations (false)
    %       InitialLoadings  - p-by-A start ([] = leading PCA loadings)
    %       Tolerance        - convergence tolerance (1e-8)
    %       MaxIterations    - iterations per component (1000)
    %       NJobs            - parallel workers for projecting many rows ("auto")
    %
    %   Properties (after fit):
    %       XLoadings              - p-by-A sparse loadings
    %       NonzeroLoadings        - 1-by-A count of nonzero loadings
    %       XScores                - least-squares scores on the loadings
    %       ExplainedVarianceRatio - A-by-1 extra variance explained by each
    %                                component after the earlier ones
    %       ScoreCovariance, ScoreWhitening - for T² of correlated scores
    %       Converged, TerminationReason, NumIterations, ObjectiveHistory,
    %       L1BoundFitted, Mean, XScale, AlgorithmScores
    %
    %   Methods: transform (scores), inverseTransform, diagnostics(X)
    %   (QResiduals, HotellingT2).
    %
    %   Notes:
    %       Sparse loadings are not orthogonal and the scores correlate; T²
    %       uses their full covariance.
    %
    %   References:
    %       Witten, D.M., Tibshirani, R. and Hastie, T. (2009). A penalized
    %         matrix decomposition, with applications to sparse principal
    %         components and canonical correlation analysis. Biostatistics 10,
    %         515-534.
    %       Algorithm="deflation" is the paper's rank-one SPC (L1 bound on the
    %       loading, unit score) with deflation; Algorithm="als", Nonnegative
    %       and OrthogonalScores are PATworks extensions, and the reported
    %       scores are refitted by least squares.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.SparsePCA(NumComponents=2, L1Bound=3), cal);
    %       disp(model.NonzeroLoadings)
    %       patworks.plot.loadings(model, cal);
    %
    %   Reference:
    %       Witten, D.M., Tibshirani, R., Hastie, T. (2009). A penalized
    %       matrix decomposition, with applications to sparse principal
    %       components and canonical correlation analysis. Biostatistics
    %       10, 515-534.
    %
    %   See also patworks.decomposition.PCA, patworks.decomposition.RotatedPCA,
    %   patworks.featureSelection.VIPSelector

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
        NumIterations = []
        Converged = false
        TerminationReason = "unfitted"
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
            obj.NumComponents = double(options.NumComponents);
            obj.L1Bound = options.L1Bound;
            obj.Algorithm = algorithm;
            obj.Nonnegative = options.Nonnegative;
            obj.OrthogonalScores = options.OrthogonalScores;
            obj.Center = options.Center;
            obj.Scale = options.Scale;
            obj.InitialLoadings = options.InitialLoadings;
            obj.Tolerance = double(options.Tolerance);
            obj.MaxIterations = double(options.MaxIterations);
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
                error('patworks:decomposition:ScoreSize', 'Scores have the wrong width.');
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
                error('patworks:decomposition:SparseComponents', ...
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
                error('patworks:decomposition:SparseL1Bound', ...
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
                error('patworks:decomposition:SparseRank', ...
                    'Data have no variation in the requested fitted coordinates.');
            end
            working = Z / amplitude;
            [U, S, V] = svd(working, 'econ');
            singular = diag(S);
            rankValue = nnz(singular > max(size(Z)) * eps(max(singular)));
            if k > rankValue
                error('patworks:decomposition:SparseRank', ...
                    'Components exceed the numerical rank of the fitting data.');
            end

            initial = V(:, 1:k);
            if ~isempty(obj.InitialLoadings)
                if ~isequal(size(obj.InitialLoadings), [p, k])
                    error('patworks:decomposition:SparseInitialLoadings', ...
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
                error('patworks:decomposition:SparseLoadingRank', ...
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
            obj.NumIterations = result.Iterations;
            obj.Converged = result.Converged;
            obj.TerminationReason = result.ConvergenceStatus;
            obj.ObjectiveHistory = result.ObjectiveHistory * amplitude^2;
            obj.NonzeroLoadings = sum(loadings ~= 0, 1);
            obj.L1BoundFitted = bounds;
            obj.Execution = struct('Method', "serial", ...
                'Backend', "ordered-alternating-updates", ...
                'Reason', "dependent-factor-updates", 'NJobsRequested', obj.NJobs);
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the latent model first.');
            end
        end

        function scores = transformCore(obj, X)
            scores = patworks.regression.internal.linearPredict( ...
                (X - obj.Mean) ./ obj.XScale, obj.Projection, ...
                zeros(1, obj.NumComponentsFitted), obj.NJobs);
        end
    end
end
