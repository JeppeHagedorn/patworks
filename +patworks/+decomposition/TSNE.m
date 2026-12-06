classdef TSNE < patworks.Transformer
    %TSNE - Two-dimensional map of the samples that keeps neighbours together (t-SNE)
    %   OBJ = patworks.decomposition.TSNE(Perplexity=P) creates an unfitted
    %   map; [Y,FITTED] = fitTransform(OBJ,X) (or fit, then FITTED.Embedding)
    %   places each sample in two dimensions so that samples with similar
    %   spectra end up close together (exact t-SNE, van der Maaten and
    %   Hinton 2008). Use it to look for groups in a data set you have; use
    %   UMAP when new samples must be placed on the same map, and PCA when
    %   distances and directions should mean something.
    %
    %   Options:
    %       Perplexity      - effective number of neighbours, < n (30)
    %       NumComponents   - map dimensions (2)
    %       Standardize     - autoscale variables first (false: centre only)
    %       Initialization  - "pca" (default) or "random" start
    %       Seed            - seed (0); the same seed gives the same map
    %       MaxIterations   - gradient steps (1000)
    %       LearningRate    - step size (200)
    %       EarlyExaggeration, ExaggerationIterations - attraction boost in
    %                         the first steps (12, 250)
    %       MinGradientNorm - stop when the gradient is smaller (1e-7)
    %       NJobs           - parallel workers for the similarities ("auto")
    %       BlockSize       - rows per block when computing distances (128)
    %       MaxMemoryMB     - memory budget for the n-by-n matrices (512)
    %
    %   Properties (after fit):
    %       Embedding       - n-by-2 map coordinates
    %       KLDivergence    - final Kullback-Leibler divergence (lower = the
    %                         map keeps neighbourhoods better)
    %       CostHistory, NumIterations, TerminationReason, Bandwidths,
    %       Diagnostics, Execution
    %
    %   Methods: transform(FITTED,X) returns Embedding for the training
    %   matrix only; objective(FITTED,Y) evaluates the cost of coordinates Y.
    %
    %   Notes:
    %       t-SNE cannot place new samples: transform errors for anything but
    %       the training rows, so do not use it inside a predictive Pipeline.
    %       Cluster sizes and distances between clusters have no meaning.
    %       Time and memory grow with n²; for thousands of samples use UMAP.
    %       Guide: docs/MODELS.md (explore).
    %       RandomState= (option and property) is a deprecated alias of Seed.
    %       Iterations (property) is a deprecated alias of NumIterations.
    %       ConvergenceStatus (property) is a deprecated alias of TerminationReason.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.decomposition.TSNE(Perplexity=20), d);
    %       patworks.plot.embedding(model, d, ColorBy="Class");
    %
    %   See also patworks.decomposition.UMAP, patworks.decomposition.PCA,
    %   patworks.plot.embedding

    properties (SetAccess = private)
        NumComponents = 2
        Perplexity = 30
        MaxIterations = 1000
        LearningRate = 200
        EarlyExaggeration = 12
        ExaggerationIterations = 250
        MinGradientNorm = 1e-7
        Seed = 0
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
        NumIterations = 0
        TerminationReason = "unfitted"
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
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 0
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)}   % deprecated alias of Seed
                options.Initialization {mustBeTextScalar, mustBeMember(options.Initialization, ["pca", "random"])} = "pca"
                options.Standardize (1,1) {mustBeA(options.Standardize, 'logical')} = false
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
                options.BlockSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 128
                options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 512
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.decomposition.TSNE", 0);
            obj.NumComponents = double(options.NumComponents);
            obj.Perplexity = double(options.Perplexity);
            obj.MaxIterations = double(options.MaxIterations);
            obj.LearningRate = double(options.LearningRate);
            obj.EarlyExaggeration = double(options.EarlyExaggeration);
            obj.ExaggerationIterations = double(options.ExaggerationIterations);
            obj.MinGradientNorm = double(options.MinGradientNorm);
            obj.Seed = double(options.Seed);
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
                error('patworks:estimator:NotFitted', 'Fit t-SNE first.');
            end
            if ~ismatrix(Y) || ~isequal(size(Y), size(obj.Embedding))
                error('patworks:decomposition:EmbeddingSize', ...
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
                error('patworks:decomposition:TooFewSamples', ...
                    't-SNE needs at least four rows and fewer coordinates than rows.');
            end
            if obj.Perplexity >= n
                error('patworks:decomposition:InvalidPerplexity', ...
                    'Perplexity must be smaller than the number of calibration rows.');
            end
            estimatedBytes = 8 * (12 * double(n)^2 + 4 * numel(X) + ...
                8 * n * dimension + double(obj.MaxIterations));
            if estimatedBytes > obj.MaxMemoryMB * 2^20
                error('patworks:decomposition:EmbeddingMemoryLimit', ...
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
            stream = RandStream('mt19937ar', 'Seed', double(obj.Seed));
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
                    error('patworks:decomposition:EmbeddingDiverged', ...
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
            obj.NumIterations = iteration;
            obj.TerminationReason = status;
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
                error('patworks:decomposition:TransductiveEmbedding', ...
                    'Exact t-SNE is transductive: transform accepts only the unchanged training matrix. Use UMAP for new rows.');
            end
            Y = obj.Embedding;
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

    properties (Dependent, Hidden, SetAccess = private)
        Iterations % deprecated: use NumIterations
    end

    methods
        function value = get.Iterations(obj)
            value = obj.NumIterations;
        end

        function obj = set.Iterations(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumIterations = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        ConvergenceStatus % deprecated: use TerminationReason
    end

    methods
        function value = get.ConvergenceStatus(obj)
            value = obj.TerminationReason;
        end

        function obj = set.ConvergenceStatus(obj, value)
            % Lets objects saved before the rename load their value.
            obj.TerminationReason = value;
        end
    end
end
