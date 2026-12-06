classdef UMAP < patworks.Transformer
    %UMAP - Two-dimensional map of the samples that can also place new samples
    %   OBJ = patworks.decomposition.UMAP(NumNeighbors=K) creates an unfitted
    %   map; FITTED = fit(OBJ,X) (or fit(OBJ,D)) builds a graph of each
    %   sample's K nearest neighbours and lays it out in two dimensions
    %   (uniform manifold approximation and projection, McInnes et al.
    %   2018); transform(FITTED,XNEW) places new samples on the fixed map.
    %   Use it to look for groups and to see where new samples fall
    %   relative to the calibration set; use TSNE for a training-only map,
    %   and PCA when distances and directions should mean something.
    %
    %   Options:
    %       NumNeighbors       - neighbours per sample (15); small values
    %                            show local detail, large ones global shape
    %       MinDist            - how tightly points may pack, <= Spread (0.1)
    %       Spread             - scale of the embedded points (1)
    %       NumComponents      - map dimensions (2)
    %       Standardize        - autoscale variables first (false: centre only)
    %       Initialization     - "spectral" (default) or "random" start
    %       Seed               - seed (0); the same seed gives the same map
    %       MaxIterations      - optimisation epochs for the training map (300)
    %       TransformEpochs    - epochs to place new samples (100)
    %       LearningRate       - step size (1)
    %       NegativeSampleRate - non-neighbours sampled per neighbour (5)
    %       RepulsionStrength  - weight of the repulsion from them (1)
    %       LocalConnectivity  - neighbours assumed fully connected (1)
    %       NJobs              - parallel workers ("auto")
    %       BlockSize          - rows per block when searching neighbours (128)
    %       MaxMemoryMB        - memory budget for distance blocks (512)
    %
    %   Properties (after fit):
    %       Embedding          - n-by-2 training map coordinates
    %       NeighborIndices, NeighborDistances - the K-neighbour graph
    %       Graph              - fuzzy neighbour graph (membership weights)
    %       TerminationReason, Diagnostics, Execution
    %
    %   Notes:
    %       Cluster sizes and distances between clusters have no meaning;
    %       another Seed can move clusters while keeping members
    %       together. Fit inside each training fold if used in a Pipeline.
    %       Guide: docs/MODELS.md (explore).
    %       RandomState= (option and property) is a deprecated alias of Seed.
    %       ConvergenceStatus (property) is a deprecated alias of TerminationReason.
    %       MaxEpochs= (option and property) is a deprecated alias of
    %       MaxIterations, the name every iterative PATworks model uses.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.decomposition.UMAP(NumNeighbors=10), d);
    %       patworks.plot.embedding(model, d, ColorBy="Class");
    %
    %   See also patworks.decomposition.TSNE, patworks.decomposition.PCA,
    %   patworks.plot.embedding

    properties (SetAccess = private)
        NumComponents = 2
        NumNeighbors = 15
        MinDist = 0.1
        Spread = 1
        LocalConnectivity = 1
        MaxIterations = 300
        TransformEpochs = 100
        LearningRate = 1
        NegativeSampleRate = 5
        RepulsionStrength = 1
        Initialization = "spectral"
        Standardize = false
        Seed = 0
        NJobs = "auto"
        BlockSize = 128
        MaxMemoryMB = 512
        Embedding = []
        TrainingData = []
        Mean = []
        Scale = []
        NeighborIndices = []
        NeighborDistances = []
        Graph = []
        Rho = []
        Sigma = []
        MembershipConverged = []
        CurveA = NaN
        CurveB = NaN
        Execution = struct()
        Diagnostics = struct()
        TerminationReason = "unfitted"
    end

    methods
        function obj = UMAP(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.NumNeighbors (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.NumNeighbors, 2)} = 15
                options.MinDist (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 0.1
                options.Spread (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1
                options.LocalConnectivity (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 300
                options.MaxEpochs (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive}   % deprecated alias of MaxIterations
                options.TransformEpochs (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.LearningRate (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1
                options.NegativeSampleRate (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 5
                options.RepulsionStrength (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1
                options.Initialization {mustBeTextScalar, mustBeMember(options.Initialization, ["spectral", "random"])} = "spectral"
                options.Standardize (1,1) {mustBeA(options.Standardize, 'logical')} = false
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 0
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)}   % deprecated alias of Seed
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
                options.BlockSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 128
                options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 512
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.decomposition.UMAP", 0);
            options = patworks.internal.deprecatedOption(options, "MaxEpochs", "MaxIterations", "patworks.decomposition.UMAP", 300);
            if options.MinDist > options.Spread
                error('patworks:decomposition:InvalidMinDist', ...
                    'MinDist must not exceed Spread.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.NumNeighbors = double(options.NumNeighbors);
            obj.MinDist = double(options.MinDist);
            obj.Spread = double(options.Spread);
            obj.LocalConnectivity = double(options.LocalConnectivity);
            obj.MaxIterations = double(options.MaxIterations);
            obj.TransformEpochs = double(options.TransformEpochs);
            obj.LearningRate = double(options.LearningRate);
            obj.NegativeSampleRate = double(options.NegativeSampleRate);
            obj.RepulsionStrength = double(options.RepulsionStrength);
            obj.Initialization = string(options.Initialization);
            obj.Standardize = options.Standardize;
            obj.Seed = double(options.Seed);
            obj.NJobs = options.NJobs;
            obj.BlockSize = options.BlockSize;
            obj.MaxMemoryMB = options.MaxMemoryMB;
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Name UMAP embedding coordinates
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = patworks.decomposition.internal.componentNames("umap", obj.NumFeaturesOut);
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
            % Validate dimensions and persistent memory budget
            [n, p] = size(X);
            k = obj.NumNeighbors;
            dimension = obj.NumComponents;
            if n < 4 || k >= n || dimension >= n - 1
                error('patworks:decomposition:TooFewSamples', ...
                    'UMAP needs at least four rows, NumNeighbors < rows and NumComponents < rows-1.');
            end
            if obj.LocalConnectivity > k
                error('patworks:decomposition:LocalConnectivity', ...
                    'LocalConnectivity must not exceed NumNeighbors.');
            end
            persistentBytes = 8 * (40 * double(n) * k + 4 * double(n) * p + ...
                10 * double(n) * dimension + 4096);
            remaining = obj.MaxMemoryMB - persistentBytes / 2^20;
            if remaining <= 0
                error('patworks:decomposition:EmbeddingMemoryLimit', ...
                    'UMAP training data and graph exceed MaxMemoryMB before distance workspace.');
            end

            % Normalize features and build fuzzy simplicial kNN union graph
            obj.TrainingData = X;
            [normalized, obj.Mean, obj.Scale] = ...
                patworks.decomposition.internal.embeddingNormalize(X, obj.Standardize);
            [neighbors, distances, execution] = patworks.decomposition.internal.embeddingNeighbors( ...
                normalized, normalized, k, true, obj.NJobs, obj.BlockSize, remaining);
            [weights, rho, sigma, converged] = patworks.decomposition.internal.umapMembership( ...
                distances, obj.LocalConnectivity);

            rows = repmat((1:n).', 1, k);
            directed = sparse(rows(:), neighbors(:), weights(:), n, n);
            graph = directed + directed.' - directed .* directed.';
            graph = graph - spdiags(diag(graph), 0, n, n);

            % Initialize coordinates and optimize scheduled negative-sampling layout
            [a, b] = patworks.decomposition.internal.umapCurve(obj.MinDist, obj.Spread);
            stream = RandStream('mt19937ar', 'Seed', double(obj.Seed));
            Y = patworks.decomposition.internal.embeddingInitialize( ...
                normalized, dimension, obj.Initialization, stream, graph);
            if obj.Initialization == "random"
                Y = 10 * Y;
            end

            [head, tail, edgeWeights] = find(graph);
            [Y, layout] = patworks.decomposition.internal.umapOptimize( ...
                Y, Y, head, tail, edgeWeights, a, b, obj.MaxIterations, obj.LearningRate, ...
                obj.NegativeSampleRate, obj.RepulsionStrength, stream, true);
            Y = Y - mean(Y, 1);
            if any(~isfinite(Y), 'all')
                error('patworks:decomposition:EmbeddingDiverged', ...
                    'UMAP coordinates diverged; reduce LearningRate.');
            end

            obj.Embedding = Y;
            obj.NumFeaturesOut = dimension;
            obj.Graph = graph;
            obj.NeighborIndices = neighbors;
            obj.NeighborDistances = distances;
            obj.Rho = rho;
            obj.Sigma = sigma;
            obj.MembershipConverged = converged;
            obj.CurveA = a;
            obj.CurveB = b;
            obj.Execution = execution;
            obj.TerminationReason = "fixed-epochs-completed";
            obj.Diagnostics = struct('Algorithm', "UMAP fuzzy union and negative sampling", ...
                'NeighborSearch', "exact blocked Euclidean", 'NeighborTimeComplexity', "O(N^2 P)", ...
                'GraphMemoryComplexity', "O(N K)", 'EstimatedPersistentMiB', persistentBytes / 2^20, ...
                'MembershipTarget', log2(k), 'UnmatchedMembershipRows', find(~converged), ...
                'Layout', layout, 'OutOfSampleTransform', true, ...
                'TrainingCoordinatesFixedDuringTransform', true);
        end

        function Y = transformCore(obj, X)
            if isequal(X, obj.TrainingData)
                Y = obj.Embedding;
                return
            end
            n = size(X, 1);
            required = 8 * (4 * numel(X) + 2 * numel(obj.TrainingData) + ...
                8 * double(n) * obj.NumNeighbors);
            remaining = obj.MaxMemoryMB - required / 2^20;
            if remaining <= 0
                error('patworks:decomposition:EmbeddingMemoryLimit', ...
                    'UMAP transform inputs and neighbors exceed MaxMemoryMB.');
            end

            normalized = (X - obj.Mean) ./ obj.Scale;
            reference = (obj.TrainingData - obj.Mean) ./ obj.Scale;
            [neighbors, distances] = patworks.decomposition.internal.embeddingNeighbors( ...
                reference, normalized, obj.NumNeighbors, false, ...
                obj.NJobs, obj.BlockSize, remaining);
            [weights, ~, ~, ~] = patworks.decomposition.internal.umapMembership( ...
                distances, max(0, obj.LocalConnectivity - 1));

            workEstimate = double(n) * obj.NumNeighbors * obj.TransformEpochs * ...
                obj.NegativeSampleRate * obj.NumComponents;
            execution = patworks.internal.parallelPlan(n, NJobs=obj.NJobs, ...
                WorkEstimate=workEstimate, TaskName="UMAP out-of-sample transform");
            if required + 8 * 4096 * execution.Concurrency > obj.MaxMemoryMB * 2^20
                error('patworks:decomposition:EmbeddingMemoryLimit', ...
                    'UMAP transform random buffers exceed MaxMemoryMB.');
            end

            parts = patworks.internal.executeTasks(@embedRow, execution);
            Y = vertcat(parts{:});

            function value = embedRow(row)
                exact = find(all(obj.TrainingData == X(row, :), 2));
                if ~isempty(exact)
                    value = mean(obj.Embedding(exact, :), 1);
                    return
                end
                membership = weights(row, :);
                membership = membership / sum(membership);
                value = membership * obj.Embedding(neighbors(row, :), :);
                seed = patworks.decomposition.internal.embeddingSeed(X(row, :), obj.Seed);
                stream = RandStream('mt19937ar', 'Seed', seed);
                value = value + 1e-4 * randn(stream, 1, obj.NumFeaturesOut);
                [value, ~] = patworks.decomposition.internal.umapOptimize( ...
                    value, obj.Embedding, ones(obj.NumNeighbors, 1), ...
                    neighbors(row, :).', weights(row, :).', obj.CurveA, obj.CurveB, ...
                    obj.TransformEpochs, obj.LearningRate / 4, ...
                    obj.NegativeSampleRate, obj.RepulsionStrength, stream, false);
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

    properties (Dependent, Hidden, SetAccess = private)
        MaxEpochs % deprecated: use MaxIterations
    end

    methods
        function value = get.MaxEpochs(obj)
            value = obj.MaxIterations;
        end

        function obj = set.MaxEpochs(obj, value)
            % Lets objects saved before the rename load their value.
            obj.MaxIterations = value;
        end
    end
end
