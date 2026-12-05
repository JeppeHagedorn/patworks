classdef RobustPLS < patworks.Transformer
    %RobustPLS - Fit the RSIMPLS robust partial least squares model
    %   OBJ = RobustPLS(NumComponents=A,Alpha=0.75) creates an unfitted
    %   value model implementing RSIMPLS (Hubert and Vanden Branden, 2003,
    %   DOI 10.1002/cem.822): ROBPCA of [X Y] gives robust covariances,
    %   SIMPLS (de Jong, 1993) builds the directions from them, and a
    %   reweighted MCD regression (Rousseeuw et al., 2004) of Y on the
    %   scores gives the coefficients. Native implementation written from
    %   the published papers.
    %
    %   OBJ = RobustPLS(...,RobustComponents=R,NumTrials=250,RandomState=0,Cutoff=0.975)
    %   configures the ROBPCA subspace dimension, FAST-MCD random starts
    %   (from a private RandStream seeded by RandomState) and diagnostic
    %   outlier cutoffs.
    %
    %   See also patworks.regression.PLS,
    %       patworks.decomposition.RobustPCA, patworks.modelSelection.crossValidate

    properties (SetAccess = private)
        NumComponents = 2
        RobustComponents = []
        Alpha = 0.75
        Cutoff = 0.975
        NumTrials = 250
        RandomState = 0
        NumComponentsFitted = 0
        TerminationReason = "not-fitted"
        RobustComponentsFitted = 0
        NumSamples = 0
        NumTargets = 0
        Rank = 0
        XMean = []
        YMean = []
        XStd = []
        YStd = []
        Coef = []
        Intercept = []
        XRotations = []
        XLoadings = []
        XScores = []
        ScoreCenter = []
        ScoreCovariance = []
        ResidualCovariance = []
        ResponseReferenceScale = 0
        TrainingWeights = []
        InlierMask = []
        RobustSubsetSize = 0
        ScoreCutoff = []
        OrthogonalCutoff = []
        ResponseCutoff = []
        Metadata = struct()
        Execution = struct()
    end

    methods
        function obj = RobustPLS(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.RobustComponents {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = []
                options.Alpha (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThanOrEqual(options.Alpha,.5),mustBeLessThanOrEqual(options.Alpha,1)} = 0.75
                options.Cutoff (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Cutoff,.5),mustBeLessThan(options.Cutoff,1)} = 0.975
                options.NumTrials (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 250
                options.RandomState (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.RandomState,4294967295)} = 0
            end
            if ~isempty(options.RobustComponents) && ~isscalar(options.RobustComponents)
                error('patworks:robust:InvalidComponents', ...
                    'RobustComponents must be empty or a positive integer scalar.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.RobustComponents = options.RobustComponents;
            obj.Alpha = double(options.Alpha);
            obj.Cutoff = double(options.Cutoff);
            obj.NumTrials = double(options.NumTrials);
            obj.RandomState = double(options.RandomState);
        end

        function Y = predict(obj, X, options)
            %PREDICT - Apply fitted robust original-unit coefficients
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = obj.validateTransformInput(X);
            Y = (X - obj.XMean) * obj.Coef' + obj.YMean;
        end

        function value = score(obj, X, Y, options)
            %SCORE - Evaluate predictive response R-squared
            arguments
                obj
                X
                Y = []
                options.SampleWeights = []
            end
            [X, Y] = patworks.internal.unwrapData(X, Y);
            if isempty(Y)
                error('patworks:MissingResponses', 'Supply responses Y (or a SpectralData with responses).');
            end
            value = patworks.metrics.r2(Y, obj.predict(X), ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
        end

        function X = inverseTransform(obj, T)
            %inverseTransform - Reconstruct predictors from robust X-scores
            requireFitted(obj);
            T = patworks.internal.matrix(T);
            if size(T, 2) > obj.NumComponentsFitted
                error('patworks:regression:ScoreSize', 'Too many score columns.');
            end
            X = T * obj.XLoadings(:, 1:size(T, 2))' + obj.XMean;
        end

        function Xhat = reconstruct(obj, X, options)
            %RECONSTRUCT - Reconstruct predictors with fitted robust scores
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            Xhat = obj.inverseTransform(obj.transform(X, Metadata=options.Metadata));
        end

        function data = diagnostics(obj, X, Y)
            %DIAGNOSTICS - Evaluate fitted predictor and response distances
            arguments
                obj
                X
                Y = []
            end
            [X, Y] = patworks.internal.unwrapData(X, Y);
            X = obj.validateTransformInput(X);
            centered = X - obj.XMean;
            T = centered * obj.XRotations;
            residual = centered - T * obj.XLoadings';
            od = sqrt(sum(residual.^2, 2));
            sd = patworks.internal.robust.mahalanobis(T - obj.ScoreCenter, obj.ScoreCovariance);
            odInlier = od <= obj.OrthogonalCutoff + orthogonalTolerance(centered);
            prediction = centered * obj.Coef' + obj.YMean;

            data = struct('Scores', T, 'Predictions', prediction, ...
                'Reconstruction', T * obj.XLoadings' + obj.XMean, 'Residuals', residual, ...
                'ScoreDistance', sd, 'OrthogonalDistance', od, ...
                'ScoreCutoff', obj.ScoreCutoff, 'OrthogonalCutoff', obj.OrthogonalCutoff, ...
                'ResponseCutoff', obj.ResponseCutoff, ...
                'PredictorInlierMask', sd <= obj.ScoreCutoff & odInlier, ...
                'ResponseResiduals', [], 'ResponseDistance', [], 'InlierMask', [], ...
                'Metrics', [], 'Execution', obj.Execution);

            if ~isempty(Y)
                Y = patworks.regression.internal.responseMatrix(Y, size(X, 1), obj.NumTargets);
                data.ResponseResiduals = Y - prediction;
                tolerance = patworks.internal.robust.responseTolerance( ...
                    Y, prediction, obj.ResponseReferenceScale);
                data.ResponseDistance = patworks.internal.robust.mahalanobis( ...
                    data.ResponseResiduals, obj.ResidualCovariance, tolerance);
                data.InlierMask = odInlier & data.ResponseDistance <= obj.ResponseCutoff;
                data.Metrics = patworks.regression.internal.predictionMetrics(Y, prediction);
            end
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Name fitted robust predictor scores
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = "rsimpls" + string(0:obj.NumComponentsFitted-1);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace predictor axes with score names
            arguments
                obj
                metadata (1,1) {mustBeA(metadata,'struct')}
            end
            requireFitted(obj);
            if isfield(metadata, 'XAxis')
                metadata = rmfield(metadata, 'XAxis');
            end
            metadata.FeatureNames = obj.getFeatureNamesOut();
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, Y, ~)
            if isempty(Y)
                error('patworks:regression:MissingResponses', ...
                    'Supply calibration responses to fit robust PLS.');
            end
            Y = patworks.regression.internal.responseMatrix(Y, size(X, 1));
            stream = RandStream("mt19937ar", "Seed", obj.RandomState);
            state = patworks.internal.robust.rsimpls(X, Y, obj.NumComponents, ...
                obj.RobustComponents, obj.Alpha, obj.Cutoff, obj.NumTrials, stream);
            [n, p] = size(X);
            q = size(Y, 2);
            obj.NumComponentsFitted = state.NumComponentsFitted;
            obj.NumFeaturesOut = state.NumComponentsFitted;
            obj.TerminationReason = state.TerminationReason;
            obj.RobustComponentsFitted = state.RobustComponents;
            obj.NumSamples = n;
            obj.NumTargets = q;
            obj.Rank = state.Rank;
            obj.XMean = state.XMean;
            obj.YMean = state.YMean;
            obj.XStd = ones(1, p);
            obj.YStd = ones(1, q);
            obj.Coef = state.Coef;
            obj.Intercept = state.Intercept;
            obj.XRotations = state.XRotations;
            obj.XLoadings = state.XLoadings;
            obj.XScores = state.XScores;
            obj.ScoreCenter = state.ScoreCenter;
            obj.ScoreCovariance = state.ScoreCovariance;
            obj.ResidualCovariance = state.ResidualCovariance;
            obj.ResponseReferenceScale = state.ResponseReferenceScale;
            obj.TrainingWeights = state.TrainingWeights;
            obj.InlierMask = state.InlierMask;
            obj.RobustSubsetSize = state.SubsetSize;
            obj.ScoreCutoff = state.ScoreCutoff;
            obj.OrthogonalCutoff = state.OrthogonalCutoff;
            obj.ResponseCutoff = state.ResponseCutoff;
            obj.Metadata = struct('Algorithm', "RSIMPLS", ...
                'Source', "Hubert & Vanden Branden (2003); native PATworks implementation", ...
                'Route', state.Route, 'Alpha', obj.Alpha, 'SubsetSize', state.SubsetSize, ...
                'JointSubsetSize', state.JointSubsetSize, 'JointRank', state.JointRank, ...
                'RobustComponents', state.RobustComponents, 'Cutoff', obj.Cutoff, ...
                'NumTrials', obj.NumTrials, 'RandomState', obj.RandomState);
            obj.Execution = struct('Method', "serial", 'Backend', "native-rsimpls", ...
                'Concurrency', 1, 'Reason', "ordered robust covariance, deflation and regression stages", ...
                'RandomStream', "mt19937ar");
        end

        function T = transformCore(obj, X)
            T = (X - obj.XMean) * obj.XRotations;
        end
    end
end

function tol = orthogonalTolerance(centered)
    tol = 64 * eps(max(abs(centered), [], 2)) * sqrt(size(centered, 2));
end

function requireFitted(obj)
    if ~obj.IsFitted
        error('patworks:NotFitted', 'Fit the robust PLS model first.');
    end
end
