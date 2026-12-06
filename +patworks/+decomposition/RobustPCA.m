classdef RobustPCA < patworks.Transformer
    %RobustPCA - PCA that is not pulled by outlying samples (ROBPCA)
    %   OBJ = patworks.decomposition.RobustPCA(NumComponents=A) creates an
    %   unfitted model; FITTED = fit(OBJ,X) (or fit(OBJ,D)) estimates centre
    %   and components from the most consistent Alpha share of the samples
    %   (ROBPCA, Hubert, Rousseeuw and Vanden Branden 2005), and flags samples
    %   far from them in score or orthogonal distance. Use it to find
    %   outliers that would distort a classical PCA, or as a robust
    %   subspace; use PCA when the data are clean (it is faster and exact).
    %
    %   Options:
    %       NumComponents - number of components (2)
    %       Alpha         - share of samples assumed clean, 0.5..1 (0.75);
    %                       1 gives classical PCA
    %       Confidence    - chi-square level of the distance limits (0.975)
    %       NumTrials     - random directions and FAST-MCD starts (250)
    %       Seed          - seed of the private random stream (0); global
    %                       rng is untouched
    %       UseMCD        - use FAST-MCD directly when the data rank is at
    %                       most 20 and below n/5 (true); false always uses
    %                       projection pursuit
    %
    %   Properties (after fit):
    %       XScores, XLoadings - n-by-A scores and p-by-A loadings
    %                            (Components is A-by-p)
    %       Mean               - robust centre
    %       ExplainedVariance  - robust variance per component
    %       InlierMask         - n-by-1 true for calibration samples within
    %                            both limits
    %       ScoreCutoff, OrthogonalCutoff - the distance limits
    %       Rank, RobustSubsetSize, HSubsets, Metadata, Execution
    %
    %   Methods: transform (scores), inverseTransform, reconstruct(X,
    %   Metadata=M) (rebuild spectra), diagnostics(X) (ScoreDistance,
    %   OrthogonalDistance and InlierMask of new samples).
    %
    %   Notes:
    %       Centring is robust and internal; there is no scaling.
    %       Guide: docs/MODELS.md (robust models).
    %       RandomState= (option and property) is a deprecated alias of Seed.
    %       Cutoff (option and property) is a deprecated alias of Confidence (the chi-square level of the limits, default 0.975).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.RobustPCA(NumComponents=3), cal);
    %       check = diagnostics(model, cal);
    %       fprintf("%d of %d samples outside the robust limits\n", nnz(~check.InlierMask), cal.NumSamples);
    %
    %   See also patworks.decomposition.PCA, patworks.regression.RobustPLS,
    %   patworks.plot.outlierMap

    properties (SetAccess = private)
        NumComponents = 2
        Alpha = 0.75
        Confidence = 0.975
        NumTrials = 250
        Seed = 0
        UseMCD = true
        NumComponentsFitted = 0
        NumSamples = 0
        Rank = 0
        Mean = []
        XLoadings = []
        XScores = []
        ExplainedVariance = []
        InlierMask = []
        ScoreCutoff = []
        OrthogonalCutoff = []
        RobustSubsetSize = 0
        HSubsets = struct()
        Metadata = struct()
        Execution = struct()
    end

    properties (Dependent, SetAccess = private)
        Components
    end

    methods
        function obj = RobustPCA(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.Alpha (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThanOrEqual(options.Alpha, 0.5), mustBeLessThanOrEqual(options.Alpha, 1)} = 0.75
                options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThan(options.Confidence, 0.5), mustBeLessThan(options.Confidence, 1)} = 0.975
                options.Cutoff (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThan(options.Cutoff, 0.5), mustBeLessThan(options.Cutoff, 1)}   % deprecated alias of Confidence
                options.NumTrials (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 250
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 0
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)}   % deprecated alias of Seed
                options.UseMCD (1,1) {mustBeA(options.UseMCD, 'logical')} = true
            end
            options = patworks.internal.deprecatedOption(options, "Cutoff", "Confidence", "patworks.decomposition.RobustPCA", 0.975);
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.decomposition.RobustPCA", 0);
            obj.NumComponents = double(options.NumComponents);
            obj.Alpha = double(options.Alpha);
            obj.Confidence = double(options.Confidence);
            obj.NumTrials = double(options.NumTrials);
            obj.Seed = double(options.Seed);
            obj.UseMCD = options.UseMCD;
        end

        function value = get.Components(obj)
            value = obj.XLoadings';
        end

        function X = inverseTransform(obj, T)
            %inverseTransform - Reconstruct predictors from robust scores
            requireFitted(obj);
            T = patworks.internal.matrix(T);
            if size(T, 2) > obj.NumComponentsFitted
                error('patworks:decomposition:ScoreSize', 'Too many score columns.');
            end
            X = T * obj.XLoadings(:, 1:size(T, 2))' + obj.Mean;
        end

        function Xhat = reconstruct(obj, X, options)
            %RECONSTRUCT - Reconstruct new rows using the fitted subspace
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            Xhat = obj.inverseTransform(obj.transform(X, Metadata=options.Metadata));
        end

        function data = diagnostics(obj, X)
            %DIAGNOSTICS - Evaluate calibration score and orthogonal distances
            X = patworks.internal.unwrapData(X);
            X = obj.validateTransformInput(X);
            centered = X - obj.Mean;
            T = centered * obj.XLoadings;
            reconstruction = T * obj.XLoadings' + obj.Mean;
            residual = centered - T * obj.XLoadings';
            od = sqrt(sum(residual.^2, 2));
            sd = sqrt(sum(T.^2 ./ obj.ExplainedVariance', 2));
            tolerance = 64 * eps(max(abs(centered), [], 2)) * sqrt(size(X, 2));
            inliers = sd <= obj.ScoreCutoff & od <= obj.OrthogonalCutoff + tolerance;
            data = struct('Scores', T, 'Reconstruction', reconstruction, ...
                'Residuals', residual, 'ScoreDistance', sd, 'OrthogonalDistance', od, ...
                'ScoreCutoff', obj.ScoreCutoff, 'OrthogonalCutoff', obj.OrthogonalCutoff, ...
                'InlierMask', inliers, 'Execution', obj.Execution);
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return robust principal component names
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = patworks.decomposition.internal.componentNames("robpca", obj.NumComponentsFitted);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace predictor axes with score names
            arguments
                obj
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            requireFitted(obj);
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            stream = RandStream("mt19937ar", "Seed", obj.Seed);
            state = patworks.internal.robust.robpca(X, obj.NumComponents, obj.Alpha, ...
                obj.Confidence, obj.NumTrials, obj.UseMCD, stream);
            count = size(state.Loadings, 2);
            obj.NumComponentsFitted = count;
            obj.NumFeaturesOut = count;
            obj.NumSamples = size(X, 1);
            obj.Rank = state.Rank;
            obj.Mean = state.Mean;
            obj.XLoadings = state.Loadings;
            obj.XScores = state.Scores;
            obj.ExplainedVariance = state.Eigenvalues;
            obj.InlierMask = state.InlierMask;
            obj.ScoreCutoff = state.ScoreCutoff;
            obj.OrthogonalCutoff = state.OrthogonalCutoff;
            obj.RobustSubsetSize = state.SubsetSize;
            obj.HSubsets = struct('Initial', state.InitialSubset, ...
                'Refined', find(state.RefinedSubset), 'Reweighted', find(state.MCDWeights));
            obj.Metadata = struct('Algorithm', "ROBPCA", ...
                'Source', "Hubert, Rousseeuw & Vanden Branden (2005); native PATworks implementation", ...
                'Route', state.Route, 'Alpha', obj.Alpha, 'SubsetSize', state.SubsetSize, ...
                'Rank', state.Rank, 'NumDirections', state.NumDirections, ...
                'Cutoff', obj.Confidence, 'Confidence', obj.Confidence, 'NumTrials', obj.NumTrials, 'RandomState', obj.Seed, 'Seed', obj.Seed, ...
                'UseMCD', obj.UseMCD);
            obj.Execution = struct('Method', "serial", 'Backend', "native-robpca", ...
                'Concurrency', 1, 'Reason', "ordered projection-pursuit and concentration stages", ...
                'RandomStream', "mt19937ar");
        end

        function T = transformCore(obj, X)
            T = (X - obj.Mean) * obj.XLoadings;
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
        Cutoff % deprecated: use Confidence
    end

    methods
        function value = get.Cutoff(obj)
            value = obj.Confidence;
        end

        function obj = set.Cutoff(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Confidence = value;
        end
    end
end

function requireFitted(obj)
    if ~obj.IsFitted
        error('patworks:estimator:NotFitted', 'Fit the robust PCA model first.');
    end
end
