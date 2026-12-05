classdef PCA < patworks.Transformer
    %PCA - Fit a centered principal component model
    %   OBJ = PCA(NumComponents=A, Whiten=false, Solver="full") creates an
    %   unfitted centered PCA model. Empty A retains min(samples, features)
    %   components; A in (0, 1) retains an explained-variance fraction with
    %   Solver="full" or "covariance_eigh". Solver="randomized" uses a
    %   local seeded range finder (RandomState, Oversamples, PowerIterations).
    %
    %   XScores and transformLatent always return raw component units;
    %   transform applies whitening when Whiten=true, and inverseTransform
    %   reconstructs predictors in original feature units.
    %
    %   See also patworks.regression.PLS, patworks.Pipeline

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
        RandomState = 0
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
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 0
                options.Oversamples (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 10
                options.PowerIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 2
            end
            count = options.NumComponents;
            if ~isempty(count) && ...
                    (~isscalar(count) || count <= 0 || (count >= 1 && fix(count) ~= count))
                error('patworks:projection:InvalidComponentCount', ...
                    'NumComponents must be empty, a positive integer, or a variance fraction.');
            end
            solver = string(options.Solver);
            mustBeMember(solver, ["full", "randomized", "covariance_eigh"]);
            if solver == "randomized" && (isempty(count) || count < 1)
                error('patworks:projection:InvalidComponentCount', ...
                    'The randomized solver requires an integer component count.');
            end
            if options.RandomState > 2^32 - 1
                error('patworks:projection:InvalidSeed', ...
                    'RandomState must not exceed 2^32-1.');
            end
            obj.NumComponents = double(count);
            obj.Whiten = options.Whiten;
            obj.Solver = solver;
            obj.RandomState = double(options.RandomState);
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
                error('patworks:projection:ScoreSize', ...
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
                error('patworks:projection:TooFewSamples', ...
                    'PCA requires at least two calibration samples.');
            end
            maxRank = min(n, p);
            count = obj.NumComponents;
            if isempty(count)
                count = maxRank;
            elseif count >= 1 && count > maxRank
                error('patworks:projection:TooManyComponents', ...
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
                    error('patworks:projection:ZeroVariance', ...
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
                    obj.Oversamples, obj.PowerIterations, obj.RandomState);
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
                error('patworks:NotFitted', ...
                    'Fit the PCA model and retain its returned value first.');
            end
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
