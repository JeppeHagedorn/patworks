classdef TSNE < patworks.Transformer
    %TSNE - Fit an exact transductive Student-t neighbor embedding
    %   OBJ = TSNE(Perplexity=30) fits Gaussian conditional similarities by
    %   entropy search and minimizes symmetric Student-t KL divergence via
    %   adaptive-gain momentum gradient descent (van der Maaten & Hinton,
    %   2008, JMLR 9:2579-2605).
    %
    %   TSNE is transductive (O(N^2) time and workspace bounded by
    %   MaxMemoryMB): transform accepts only the unchanged training matrix.
    %   Use UMAP for out-of-sample projection.
    %
    %   See also patworks.decomposition.UMAP, patworks.decomposition.PCA

    properties (SetAccess = private)
        NumComponents = 2
        Perplexity = 30
        MaxIterations = 1000
        LearningRate = 200
        EarlyExaggeration = 12
        ExaggerationIterations = 250
        MinGradientNorm = 1e-7
        RandomState = 0
        Initialization = "pca"
        Standardize = false
        NJobs = "auto"
        BlockSize = 128
        MaxMemoryMB = 512
        Embedding = []
        TrainingData = []
        Mean = []
        Scale = []
        ProbabilityMatrix = []
        ConditionalEntropy = []
        EntropyConverged = []
        Bandwidths = []
        InitialKLDivergence = NaN
        KLDivergence = NaN
        CostHistory = []
        Iterations = 0
        ConvergenceStatus = "unfitted"
        Execution = struct()
        Diagnostics = struct()
    end

    methods
        function obj = TSNE(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.Perplexity (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThan(options.Perplexity, 1)} = 30
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1000
                options.LearningRate (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 200
                options.EarlyExaggeration (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThanOrEqual(options.EarlyExaggeration, 1)} = 12
                options.ExaggerationIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 250
                options.MinGradientNorm (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e-7
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)} = 0
                options.Initialization {mustBeTextScalar, mustBeMember(options.Initialization, ["pca", "random"])} = "pca"
                options.Standardize (1,1) {mustBeA(options.Standardize, 'logical')} = false
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
                options.BlockSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 128
                options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 512
            end
            obj.NumComponents = options.NumComponents;
            obj.Perplexity = options.Perplexity;
            obj.MaxIterations = options.MaxIterations;
            obj.LearningRate = options.LearningRate;
            obj.EarlyExaggeration = options.EarlyExaggeration;
            obj.ExaggerationIterations = options.ExaggerationIterations;
            obj.MinGradientNorm = options.MinGradientNorm;
            obj.RandomState = options.RandomState;
            obj.Initialization = string(options.Initialization);
            obj.Standardize = options.Standardize;
            obj.NJobs = options.NJobs;
            obj.BlockSize = options.BlockSize;
            obj.MaxMemoryMB = options.MaxMemoryMB;
        end

        function [cost, gradient] = objective(obj, Y)
            %objective - Evaluate training-affinity KL and its exact gradient
            arguments
                obj (1,1) patworks.decomposition.TSNE
                Y {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
            end
            if ~obj.IsFitted
                error('patworks:NotFitted', 'Fit t-SNE first.');
            end
            if ~ismatrix(Y) || ~isequal(size(Y), size(obj.Embedding))
                error('patworks:projection:EmbeddingSize', ...
                    'Coordinates must match the fitted embedding size.');
            end
            [cost, gradient] = patworks.decomposition.internal.tsneObjective( ...
                obj.ProbabilityMatrix, double(Y));
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Name t-SNE embedding coordinates
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = patworks.decomposition.internal.componentNames("tsne", obj.NumFeaturesOut);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace spectral axes with coordinate names
            arguments
                obj
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            % Validate sample count, perplexity, and dense O(N^2) workspace budget
            n = size(X, 1);
            dimension = obj.NumComponents;
            if n < 4 || dimension >= n
                error('patworks:projection:TooFewSamples', ...
                    't-SNE needs at least four rows and fewer coordinates than rows.');
            end
            if obj.Perplexity >= n
                error('patworks:projection:InvalidPerplexity', ...
                    'Perplexity must be smaller than the number of calibration rows.');
            end
            estimatedBytes = 8 * (12 * double(n)^2 + 4 * numel(X) + ...
                8 * n * dimension + double(obj.MaxIterations));
            if estimatedBytes > obj.MaxMemoryMB * 2^20
                error('patworks:projection:EmbeddingMemoryLimit', ...
                    'Exact t-SNE needs about %.1f MiB of dense workspace; increase MaxMemoryMB or reduce samples.', ...
                    estimatedBytes / 2^20);
            end

            % Normalize predictors and calibrate symmetrized Gaussian affinities
            obj.TrainingData = X;
            [normalized, obj.Mean, obj.Scale] = ...
                patworks.decomposition.internal.embeddingNormalize(X, obj.Standardize);
            [P, H, converged, width, execution] = patworks.decomposition.internal.tsneAffinities( ...
                normalized, obj.Perplexity, obj.NJobs, obj.BlockSize, obj.MaxMemoryMB);

            % Initialize low-variance layout on a private stream
            stream = RandStream('mt19937ar', 'Seed', double(obj.RandomState));
            Y = patworks.decomposition.internal.embeddingInitialize( ...
                normalized, dimension, obj.Initialization, stream, []);
            Y = 1e-4 * Y / max(std(Y(:, 1)), eps);
            Y = Y - mean(Y, 1);

            % Optimize symmetric Student-t KL with scheduled early exaggeration
            exaggerationIterations = min(obj.ExaggerationIterations, max(0, obj.MaxIterations - 1));
            exaggeration = 1;
            if exaggerationIterations > 0
                exaggeration = obj.EarlyExaggeration;
            end
            [initial, gradient] = patworks.decomposition.internal.tsneObjective(P, Y, exaggeration);

            gains = ones(size(Y));
            velocity = zeros(size(Y));
            history = NaN(obj.MaxIterations, 1);
            bestCost = Inf;
            bestY = Y;
            status = "maximum-iterations";

            for iteration = 1:obj.MaxIterations
                changed = sign(gradient) ~= sign(velocity);
                gains(changed) = gains(changed) + 0.2;
                gains(~changed) = 0.8 * gains(~changed);
                gains = max(gains, 0.01);

                momentum = 0.5;
                if iteration > 250
                    momentum = 0.8;
                end
                velocity = momentum * velocity - obj.LearningRate * gains .* gradient;
                Y = Y + velocity;
                Y = Y - mean(Y, 1);
                if any(~isfinite(Y), 'all')
                    error('patworks:projection:EmbeddingDiverged', ...
                        't-SNE coordinates diverged; reduce LearningRate.');
                end

                % Evaluate ordinary KL and next iteration's scheduled gradient together
                nextExaggeration = 1;
                if iteration < exaggerationIterations
                    nextExaggeration = obj.EarlyExaggeration;
                end
                [current, nextGradient] = patworks.decomposition.internal.tsneObjective( ...
                    P, Y, nextExaggeration);
                history(iteration) = current;

                if iteration > exaggerationIterations && current < bestCost
                    bestCost = current;
                    bestY = Y;
                end
                if iteration > exaggerationIterations && norm(gradient, 'fro') < obj.MinGradientNorm
                    status = "gradient-tolerance";
                    break
                end
                gradient = nextGradient;
            end

            obj.Embedding = bestY;
            obj.NumFeaturesOut = dimension;
            obj.ProbabilityMatrix = P;
            obj.ConditionalEntropy = H;
            obj.EntropyConverged = converged;
            obj.Bandwidths = width;
            obj.InitialKLDivergence = initial;
            obj.KLDivergence = bestCost;
            obj.CostHistory = history(1:iteration);
            obj.Iterations = iteration;
            obj.ConvergenceStatus = status;
            obj.Execution = execution;
            obj.Diagnostics = struct('Algorithm', "exact-tSNE", ...
                'TimeComplexity', "O(N^2) per iteration", 'MemoryComplexity', "O(N^2)", ...
                'EstimatedDenseWorkspaceMiB', estimatedBytes / 2^20, ...
                'RequestedPerplexity', obj.Perplexity, 'AchievedPerplexity', exp(H), ...
                'SaturatedEntropyRows', find(~converged), ...
                'Optimizer', "adaptive-gain momentum gradient descent", ...
                'OutputIterate', "lowest ordinary KL after early exaggeration", ...
                'OutOfSampleTransform', false);
        end

        function Y = transformCore(obj, X)
            if ~isequal(X, obj.TrainingData)
                error('patworks:projection:TransductiveEmbedding', ...
                    'Exact t-SNE is transductive: transform accepts only the unchanged training matrix. Use UMAP for new rows.');
            end
            Y = obj.Embedding;
        end
    end
end
