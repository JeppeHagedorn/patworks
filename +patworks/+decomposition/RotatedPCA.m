classdef RotatedPCA < patworks.Transformer
    %RotatedPCA - Rotate a native PCA subspace with full score covariance
    %   FITTED = FIT(RotatedPCA(NumComponents=K), X) fits centered PCA then
    %   an orthomax rotation (Method, Gamma, Normalize, Tolerance,
    %   MaxIterations). Reconstruction Q and Mahalanobis T2 are invariant to
    %   the orthogonal basis change via ScoreCovariance and ScoreWhitening.
    %   RotatedPCA.fromPCA(BASE, R) rotates an unwhitened fitted PCA model
    %   without refitting calibration data.
    %
    %   See also orthomax, SparsePCA, patworks.inspector.PCAInspector

    properties (SetAccess = private)
        NumComponents = 2
        Method = "varimax"
        Gamma = []
        Normalize = false
        Tolerance = 1e-6
        MaxIterations = 1000
        NJobs = "auto"
        NumComponentsFitted = 0
        Mean = []
        XScale = []
        Components = []
        XLoadings = []
        Projection = []
        XScores = []
        NumSamples = 0
        ScoreMean = []
        ScoreCovariance = []
        ScoreWhitening = []
        ExplainedVariance = []
        ExplainedVarianceRatio = []
        RotationMatrix = []
        RotationInfo = struct()
    end

    methods
        function obj = RotatedPCA(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ["varimax", "quartimax", "equamax", "parsimax"])} = "varimax"
                options.Gamma = []
                options.Normalize (1,1) {mustBeA(options.Normalize, 'logical')} = false
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-6
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1000
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.NumComponents = options.NumComponents;
            obj.Method = string(options.Method);
            obj.Gamma = options.Gamma;
            obj.Normalize = options.Normalize;
            obj.Tolerance = options.Tolerance;
            obj.MaxIterations = options.MaxIterations;
            obj.NJobs = options.NJobs;
        end

        function scores = transformLatent(obj, X)
            %transformLatent - Return raw rotated scores using fitted means
            X = obj.validateTransformInput(X);
            scores = obj.transformCore(X);
        end

        function X = inverseTransform(obj, scores)
            %inverseTransform - Decode rotated scores to original variables
            obj.requireFitted();
            scores = patworks.internal.matrix(scores);
            if size(scores, 2) ~= obj.NumComponentsFitted
                error('patworks:projection:ScoreSize', 'Scores have the wrong width.');
            end
            X = (scores * obj.XLoadings.') .* obj.XScale + obj.Mean;
        end

        function data = diagnostics(obj, X)
            %DIAGNOSTICS - Return covariance-correct T2 and reconstruction Q
            X = patworks.internal.unwrapData(X);
            data = patworks.decomposition.internal.latentDiagnostics(obj, X);
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Name the rotated latent coordinates
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = patworks.decomposition.internal.componentNames("rotatedpc", obj.NumComponentsFitted);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace spectral coordinates by latent names
            obj.requireFitted();
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end
    end

    methods (Static)
        function obj = fromPCA(base, R, options)
            %fromPCA - Rotate fitted PCA factors without refitting calibration
            arguments
                base
                R {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
                options.RotationInfo (1,1) {mustBeA(options.RotationInfo, 'struct')} = struct()
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            if ~(isa(base, 'patworks.decomposition.PCA') || isa(base, 'patworks.decomposition.RotatedPCA'))
                error('patworks:projection:RotationModel', ...
                    'Supply a fitted native PCA or RotatedPCA.');
            end
            if ~base.IsFitted
                error('patworks:NotFitted', 'Fit PCA before rotation.');
            end
            if isprop(base, 'Whiten') && base.Whiten
                error('patworks:projection:RotationWhitening', ...
                    'Rotate an unwhitened PCA model; whitening changes the score convention.');
            end
            k = base.NumComponentsFitted;
            if ~isequal(size(R), [k, k]) || norm(R.' * R - eye(k), 'fro') > 1e-8
                error('patworks:projection:RotationMatrix', ...
                    'Rotation must be a matching orthogonal matrix.');
            end

            obj = patworks.decomposition.RotatedPCA(NumComponents=k, NJobs=options.NJobs);
            obj.Mean = base.Mean;
            obj.XScale = ones(size(base.Mean));
            obj.XLoadings = base.XLoadings * R;
            obj.Components = obj.XLoadings.';
            obj.Projection = obj.XLoadings;
            obj.XScores = base.XScores * R;
            obj.NumSamples = base.NumSamples;
            [obj.ScoreMean, obj.ScoreCovariance, obj.ScoreWhitening] = ...
                patworks.decomposition.internal.latentScoreMetric(obj.XScores);
            obj.ExplainedVariance = diag(obj.ScoreCovariance);
            total = sum(base.ExplainedVariance) / sum(base.ExplainedVarianceRatio);
            obj.ExplainedVarianceRatio = obj.ExplainedVariance / total;
            obj.RotationMatrix = R;
            obj.RotationInfo = options.RotationInfo;
            obj.NumFeaturesIn = base.NumFeaturesIn;
            obj.NumFeaturesOut = k;
            obj.NumComponentsFitted = k;
            obj.IsFitted = true;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            method = obj.Method;
            gamma = obj.Gamma;
            normalize = obj.Normalize;
            tolerance = obj.Tolerance;
            maxIterations = obj.MaxIterations;

            base = patworks.decomposition.PCA(NumComponents=obj.NumComponents).fit(X);
            [~, R, ~, info] = patworks.decomposition.orthomax( ...
                base.XLoadings, Method=method, Gamma=gamma, Normalize=normalize, ...
                Tolerance=tolerance, MaxIterations=maxIterations);

            obj = patworks.decomposition.RotatedPCA.fromPCA( ...
                base, R, RotationInfo=info, NJobs=obj.NJobs);
            obj.Method = method;
            obj.Gamma = gamma;
            obj.Normalize = normalize;
            obj.Tolerance = tolerance;
            obj.MaxIterations = maxIterations;
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:NotFitted', 'Fit the latent model first.');
            end
        end

        function scores = transformCore(obj, X)
            scores = patworks.regression.internal.linearPredict( ...
                (X - obj.Mean) ./ obj.XScale, obj.Projection, ...
                zeros(1, obj.NumComponentsFitted), obj.NJobs);
        end
    end
end
