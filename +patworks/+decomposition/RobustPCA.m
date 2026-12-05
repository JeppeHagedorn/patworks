classdef RobustPCA < patworks.Transformer
    %RobustPCA - Fit the ROBPCA robust principal component model
    %   OBJ = RobustPCA(NumComponents=A, Alpha=0.75, Cutoff=0.975) estimates
    %   a robust center and orthonormal loadings via projection pursuit,
    %   orthogonal-distance reweighting and FAST-MCD covariance (Hubert,
    %   Rousseeuw and Vanden Branden, 2005, DOI 10.1198/004017004000000563;
    %   Rousseeuw and Van Driessen, 1999). Native implementation written
    %   from the published papers. Alpha=1 gives classical PCA.
    %
    %   UseMCD=true uses direct FAST-MCD when the centered rank is at most
    %   20 and below samples/5; UseMCD=false forces projection pursuit.
    %   NumTrials (pair directions and FAST-MCD starts) and RandomState
    %   configure a private RandStream; the global stream is not touched.
    %
    %   See also patworks.decomposition.PCA, patworks.regression.RobustPLS

    properties (SetAccess = private)
        NumComponents = 2
        Alpha = 0.75
        Cutoff = 0.975
        NumTrials = 250
        RandomState = 0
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
                options.Cutoff (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThan(options.Cutoff, 0.5), mustBeLessThan(options.Cutoff, 1)} = 0.975
                options.NumTrials (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 250
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)} = 0
                options.UseMCD (1,1) {mustBeA(options.UseMCD, 'logical')} = true
            end
            obj.NumComponents = options.NumComponents;
            obj.Alpha = options.Alpha;
            obj.Cutoff = options.Cutoff;
            obj.NumTrials = options.NumTrials;
            obj.RandomState = options.RandomState;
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
                error('patworks:projection:ScoreSize', 'Too many score columns.');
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
            stream = RandStream("mt19937ar", "Seed", obj.RandomState);
            state = patworks.internal.robust.robpca(X, obj.NumComponents, obj.Alpha, ...
                obj.Cutoff, obj.NumTrials, obj.UseMCD, stream);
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
                'Cutoff', obj.Cutoff, 'NumTrials', obj.NumTrials, 'RandomState', obj.RandomState, ...
                'UseMCD', obj.UseMCD);
            obj.Execution = struct('Method', "serial", 'Backend', "native-robpca", ...
                'Concurrency', 1, 'Reason', "ordered projection-pursuit and concentration stages", ...
                'RandomStream', "mt19937ar");
        end

        function T = transformCore(obj, X)
            T = (X - obj.Mean) * obj.XLoadings;
        end
    end
end

function requireFitted(obj)
    if ~obj.IsFitted
        error('patworks:NotFitted', 'Fit the robust PCA model first.');
    end
end
