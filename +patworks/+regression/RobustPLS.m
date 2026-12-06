classdef RobustPLS < patworks.Transformer
    %RobustPLS - PLS that resists outlying samples in spectra and responses (RSIMPLS)
    %   OBJ = patworks.regression.RobustPLS(NumComponents=A) creates an
    %   unfitted model; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D)) estimates
    %   centre and covariance of [X Y] from the most consistent part of the
    %   calibration set (ROBPCA), builds PLS directions from them and
    %   regresses Y on the scores robustly (RSIMPLS, Hubert and Vanden
    %   Branden 2003). Use it when some calibration samples may be outliers
    %   in X, in Y or both; use HuberPLS when only reference values are
    %   suspect, and PLS for clean data (RobustPLS is slower and noisier).
    %
    %   Options:
    %       NumComponents    - number of LVs (2)
    %       Alpha            - share of samples assumed clean, 0.5..1 (0.75);
    %                          1 gives a classical, non-robust fit
    %       RobustComponents - dimension of the robust [X Y] subspace ([] =
    %                          max(A, min(rank, max(A+q, 10), n/2)))
    %       Confidence       - chi-square level of the outlier limits (0.975)
    %       NumTrials        - random starts of the FAST-MCD search (250)
    %       Seed             - seed of the private random stream (0); fits are
    %                          reproducible and global rng is untouched
    %
    %   Properties (after fit):
    %       Coef, Intercept  - q-by-p coefficients and 1-by-q intercept
    %       XScores, XLoadings, XRotations - scores and p-by-A loadings, rotations
    %       InlierMask       - n-by-1 true for samples within the orthogonal
    %                          and response distance limits
    %       TrainingWeights  - n-by-1, 1 for samples used in the final robust
    %                          regression, 0 otherwise
    %       ScoreCutoff, OrthogonalCutoff, ResponseCutoff - outlier limits
    %       XMean, YMean     - robust centres; NumComponentsFitted,
    %       RobustComponentsFitted, TerminationReason, Metadata, Execution
    %
    %   Methods: predict, transform (scores), inverseTransform and
    %   reconstruct (rebuild X from scores), diagnostics(X,Y) (score,
    %   orthogonal and response distances against the limits, metrics),
    %   score(X,Y,SampleWeights=W) (R²). Metadata=M is accepted and ignored.
    %
    %   Notes:
    %       Centring is robust and internal; there is no scaling option.
    %       Needs at least four calibration samples.
    %       Guide: docs/MODELS.md (robust models).
    %       RandomState= (option and property) is a deprecated alias of Seed.
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %       Cutoff (option and property) is a deprecated alias of Confidence (the chi-square level of the limits, default 0.975).
    %       XScale is the same as XStd (the name HuberPLS and SVMDA use).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.RobustPLS(NumComponents=4), d.role("calibration"));
    %       fprintf("%d of %d samples flagged\n", nnz(~model.InlierMask), numel(model.InlierMask));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.regression.HuberPLS, patworks.regression.PLS,
    %   patworks.decomposition.RobustPCA

    properties (SetAccess = private)
        NumComponents = 2
        RobustComponents = []
        Alpha = 0.75
        Confidence = 0.975
        NumTrials = 250
        Seed = 0
        NumComponentsFitted = 0
        TerminationReason = "not-fitted"
        RobustComponentsFitted = 0
        NumSamples = 0
        NumResponses = 0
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
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Confidence,.5),mustBeLessThan(options.Confidence,1)} = 0.975
                options.Cutoff (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Cutoff,.5),mustBeLessThan(options.Cutoff,1)}   % deprecated alias of Confidence
                options.NumTrials (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 250
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 0
                options.RandomState (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.RandomState,4294967295)}   % deprecated alias of Seed
            end
            options = patworks.internal.deprecatedOption(options, "Cutoff", "Confidence", "patworks.regression.RobustPLS", 0.975);
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.regression.RobustPLS", 0);
            if ~isempty(options.RobustComponents) && ~isscalar(options.RobustComponents)
                error('patworks:regression:InvalidComponents', ...
                    'RobustComponents must be empty or a positive integer scalar.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.RobustComponents = options.RobustComponents;
            obj.Alpha = double(options.Alpha);
            obj.Confidence = double(options.Confidence);
            obj.NumTrials = double(options.NumTrials);
            obj.Seed = double(options.Seed);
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
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
            if isempty(Y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            prediction = obj.predict(X);
            if isrow(Y) && ~isscalar(Y) && numel(Y) == size(prediction, 1)
                Y = Y(:);   % a row of n responses, as fit accepts it
            end
            value = patworks.metrics.r2(Y, prediction, ...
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
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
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
                Y = patworks.regression.internal.responseMatrix(Y, size(X, 1), obj.NumResponses);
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
            stream = RandStream("mt19937ar", "Seed", obj.Seed);
            state = patworks.internal.robust.rsimpls(X, Y, obj.NumComponents, ...
                obj.RobustComponents, obj.Alpha, obj.Confidence, obj.NumTrials, stream);
            [n, p] = size(X);
            q = size(Y, 2);
            obj.NumComponentsFitted = state.NumComponentsFitted;
            obj.NumFeaturesOut = state.NumComponentsFitted;
            obj.TerminationReason = state.TerminationReason;
            obj.RobustComponentsFitted = state.RobustComponents;
            obj.NumSamples = n;
            obj.NumResponses = q;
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
                'RobustComponents', state.RobustComponents, 'Cutoff', obj.Confidence, 'Confidence', obj.Confidence, ...
                'NumTrials', obj.NumTrials, 'RandomState', obj.Seed, 'Seed', obj.Seed);
            obj.Execution = struct('Method', "serial", 'Backend', "native-rsimpls", ...
                'Concurrency', 1, 'Reason', "ordered robust covariance, deflation and regression stages", ...
                'RandomStream', "mt19937ar");
        end

        function T = transformCore(obj, X)
            T = (X - obj.XMean) * obj.XRotations;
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
        NumTargets % deprecated: use NumResponses
    end

    methods
        function value = get.NumTargets(obj)
            value = obj.NumResponses;
        end

        function obj = set.NumTargets(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumResponses = value;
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

    properties (Dependent)
        XScale
    end

    methods
        function value = get.XScale(obj)
            value = obj.XStd;
        end
    end
end

function tol = orthogonalTolerance(centered)
    tol = 64 * eps(max(abs(centered), [], 2)) * sqrt(size(centered, 2));
end

function requireFitted(obj)
    if ~obj.IsFitted
        error('patworks:estimator:NotFitted', 'Fit the robust PLS model first.');
    end
end
