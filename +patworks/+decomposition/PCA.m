classdef PCA < patworks.Transformer
    %PCA - Principal component analysis: summarise spectra by a few scores
    %   OBJ = patworks.decomposition.PCA(NumComponents=A) creates an unfitted
    %   model; FITTED = fit(OBJ,X) (or fit(OBJ,D) for SpectralData D) centres
    %   the calibration spectra and finds the A directions of largest
    %   variance; transform(FITTED,XNEW) returns the scores of new samples.
    %   Use it to explore data, spot groups, trends and outliers, and as a
    %   step before a classifier or limit (T², Q). Use RobustPCA when
    %   outliers would pull the components, SparsePCA for loadings with few
    %   nonzero variables, and UMAP/TSNE for nonlinear maps.
    %
    %   Options:
    %       NumComponents   - a count, a fraction in (0,1) (keep the fewest
    %                         components explaining more than that share of
    %                         variance), or [] for all (default)
    %       Whiten          - transform returns scores with unit variance (false)
    %       Solver          - "full" (default; SVD), "covariance_eigh"
    %                         (eigendecomposition of X'X; fast for few
    %                         variables) or "randomized" (approximate, for
    %                         large data; needs an integer count)
    %       Seed            - seed of the randomized solver (0)
    %       Oversamples     - extra random directions, randomized solver (10)
    %       PowerIterations - power iterations, randomized solver (2)
    %
    %   Properties (after fit):
    %       XScores                - n-by-A calibration scores (never whitened)
    %       XLoadings              - p-by-A loadings (Components is A-by-p)
    %       ExplainedVarianceRatio - 1-by-A share of total variance
    %       ExplainedVariance      - 1-by-A score variances (n-1 divisor)
    %       SingularValues, Mean, NoiseVariance (mean discarded variance),
    %       NumComponentsFitted, SolverFitted
    %
    %   Methods: transform (scores; whitened when Whiten=true),
    %   transformLatent (raw scores), inverseTransform (rebuild spectra from
    %   scores), fitTransform. All take SpectralData or a matrix.
    %
    %   Notes:
    %       PCA centres internally but does not scale; put a StandardScaler
    %       first (in a Pipeline) when variables have different units.
    %       Each component's sign is fixed so that its largest loading is
    %       positive.
    %       Guide: docs/MODELS.md (explore).
    %       RandomState= (option and property) is a deprecated alias of Seed.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.PCA(NumComponents=4), cal);
    %       patworks.plot.scores(model, cal, ColorBy="API");
    %
    %   See also patworks.decomposition.RobustPCA, patworks.decomposition.SparsePCA,
    %   patworks.regression.PCR, patworks.plot.scores, patworks.plot.scree

    properties (SetAccess = private)
        NumComponents = []
        NumComponentsFitted = 0
        Components = []
        Mean = []
        ExplainedVariance = []
        ExplainedVarianceRatio = []
        SingularValues = []
        NoiseVariance = []
        XScores = []
        NumSamples = 0
        Whiten = false
        Solver = "full"
        SolverFitted = ""
        Seed = 0
        Oversamples = 10
        PowerIterations = 2
    end

    properties (Dependent, SetAccess = private)
        XLoadings
    end

    methods
        function obj = PCA(options)
            arguments
                options.NumComponents {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Whiten (1,1) {mustBeA(options.Whiten, 'logical')} = false
                options.Solver {mustBeTextScalar} = "full"
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 0
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative}   % deprecated alias of Seed
                options.Oversamples (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 10
                options.PowerIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 2
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.decomposition.PCA", 0);
            count = options.NumComponents;
            if ~isempty(count) && ...
                    (~isscalar(count) || count <= 0 || (count >= 1 && fix(count) ~= count))
                error('patworks:decomposition:InvalidComponentCount', ...
                    'NumComponents must be empty, a positive integer, or a variance fraction.');
            end
            solver = string(options.Solver);
            mustBeMember(solver, ["full", "randomized", "covariance_eigh"]);
            if solver == "randomized" && (isempty(count) || count < 1)
                error('patworks:decomposition:InvalidComponentCount', ...
                    'The randomized solver requires an integer component count.');
            end
            if options.Seed > 2^32 - 1
                error('patworks:decomposition:InvalidSeed', ...
                    'Seed must not exceed 2^32-1.');
            end
            obj.NumComponents = double(count);
            obj.Whiten = options.Whiten;
            obj.Solver = solver;
            obj.Seed = double(options.Seed);
            obj.Oversamples = double(options.Oversamples);
            obj.PowerIterations = double(options.PowerIterations);
        end

        function loadings = get.XLoadings(obj)
            obj.requireFitted();
            loadings = obj.Components.';
        end

        function X = inverseTransform(obj, scores)
            %inverseTransform - Reconstruct predictors from retained scores
            arguments
                obj (1,1) {mustBeA(obj, 'patworks.decomposition.PCA')}
                scores {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
            end
            obj.requireFitted();
            scores = patworks.internal.matrix(scores);
            if size(scores, 2) ~= obj.NumComponentsFitted
                error('patworks:decomposition:ScoreSize', ...
                    'Scores must have one column per retained component.');
            end
            if obj.Whiten
                scores = scores .* sqrt(obj.ExplainedVariance).';
            end
            X = scores * obj.Components + obj.Mean;
        end

        function scores = transformLatent(obj, X)
            %transformLatent - Project raw scores independently of whitening
            arguments
                obj (1,1) patworks.decomposition.PCA
                X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
            end
            X = obj.validateTransformInput(X);
            scores = X * obj.Components.' - obj.Mean * obj.Components.';
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return names of retained principal components
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = patworks.decomposition.internal.componentNames("pca", obj.NumComponentsFitted);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace spectral axes with component names
            arguments
                obj (1,1) {mustBeA(obj, 'patworks.decomposition.PCA')}
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            obj.requireFitted();
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [n, p] = size(X);
            if n < 2
                error('patworks:decomposition:TooFewSamples', ...
                    'PCA requires at least two calibration samples.');
            end
            maxRank = min(n, p);
            count = obj.NumComponents;
            if isempty(count)
                count = maxRank;
            elseif count >= 1 && count > maxRank
                error('patworks:decomposition:TooManyComponents', ...
                    'NumComponents must not exceed min(samples,features).');
            end

            obj.Mean = mean(X, 1);
            centered = X - obj.Mean;
            obj.SolverFitted = obj.Solver;
            [left, values, right, variances, totalVariance] = obj.decompose(X, centered, count);

            [~, positions] = max(abs(right), [], 1);
            signs = sign(right(sub2ind(size(right), positions, 1:size(right, 2))));
            signs(signs == 0) = 1;
            right = right .* signs;
            if ~isempty(left)
                left = left .* signs;
            end

            if count < 1
                if totalVariance <= 0
                    error('patworks:decomposition:ZeroVariance', ...
                        'A variance-fraction component count requires varying data.');
                end
                count = find(cumsum(variances) / totalVariance > count, 1);
                if isempty(count)
                    count = numel(variances);
                end
            end

            obj.NumSamples = n;
            obj.NumComponentsFitted = count;
            obj.NumFeaturesOut = count;
            obj.Components = right(:, 1:count).';
            obj.SingularValues = values(1:count);
            obj.ExplainedVariance = variances(1:count);
            obj.ExplainedVarianceRatio = variances(1:count) / totalVariance;

            obj.NoiseVariance = 0;
            if obj.Solver == "randomized" && count < maxRank
                discarded = max(totalVariance - sum(variances(1:count)), 0);
                obj.NoiseVariance = discarded / (maxRank - count);
            elseif count < numel(variances)
                obj.NoiseVariance = mean(variances(count + 1:end));
            end

            if isempty(left)
                obj.XScores = centered * right(:, 1:count);
            else
                obj.XScores = left(:, 1:count) .* values(1:count).';
            end
        end

        function scores = transformCore(obj, X)
            scores = X * obj.Components.' - obj.Mean * obj.Components.';
            if obj.Whiten
                scales = max(sqrt(obj.ExplainedVariance), eps);
                scores = scores ./ scales.';
            end
        end
    end

    methods (Access = private)
        function [left, values, right, variances, totalVariance] = decompose(obj, X, centered, count)
            [n, p] = size(centered);
            maxRank = min(n, p);
            if obj.Solver == "covariance_eigh"
                covariance = (centered.' * centered) / (n - 1);
                [right, variances] = eig((covariance + covariance.') / 2, 'vector');
                [variances, order] = sort(max(real(variances), 0), 'descend');
                right = real(right(:, order(1:maxRank)));
                variances = variances(1:maxRank);
                values = sqrt(variances * (n - 1));
                left = [];
                totalVariance = sum(variances);
                return
            end
            if obj.Solver == "randomized"
                totalVariance = sum(var(X, 0, 1));
                [left, values, right] = randomizedSVD(centered, count, ...
                    obj.Oversamples, obj.PowerIterations, obj.Seed);
            else
                [left, singular, right] = svd(centered, 'econ');
                values = diag(singular);
            end
            nValues = numel(values);
            right = right(:, 1:nValues);
            left = left(:, 1:nValues);
            variances = values.^2 / (n - 1);
            if obj.Solver ~= "randomized"
                totalVariance = sum(variances);
            end
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Fit the PCA model and retain its returned value first.');
            end
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        RandomState % deprecated: use Seed
    end

    methods
        function value = get.RandomState(obj)
            value = obj.Seed;
        end

        function obj = set.RandomState(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Seed = value;
        end
    end
end

function [left, values, right] = randomizedSVD(X, count, oversamples, iterations, seed)
    transposed = size(X, 1) < size(X, 2);
    if transposed
        X = X.';
    end
    directions = min(count + oversamples, min(size(X)));
    stream = RandStream('mt19937ar', 'Seed', seed);
    [basis, ~] = qr(X * randn(stream, size(X, 2), directions), 0);
    for index = 1:iterations
        [dual, ~] = qr(X.' * basis, 0);
        [basis, ~] = qr(X * dual, 0);
    end
    [smallLeft, singular, right] = svd(basis.' * X, 'econ');
    left = basis * smallLeft;
    values = diag(singular);
    if transposed
        temporary = left;
        left = right;
        right = temporary;
    end
end
