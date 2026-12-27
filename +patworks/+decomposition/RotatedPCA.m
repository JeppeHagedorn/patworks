classdef RotatedPCA < patworks.Transformer
    %RotatedPCA - PCA with components rotated (varimax) to be easier to read
    %   OBJ = patworks.decomposition.RotatedPCA(NumComponents=A) creates an
    %   unfitted model; FITTED = fit(OBJ,X) (or fit(OBJ,D)) fits a centred
    %   PCA and rotates its A loadings with an orthomax criterion (varimax by
    %   default) so that each component loads strongly on fewer variables.
    %   The rotated model spans the same subspace: reconstruction, Q residual
    %   and T² are unchanged. Use it when you want to interpret components
    %   (bands, process variables); use PCA when each component should
    %   explain as much of the remaining variance as possible, and SparsePCA
    %   when loadings should be exactly zero outside a few variables.
    %
    %   Options:
    %       NumComponents - number of components to rotate (2)
    %       Method        - "varimax" (default), "quartimax", "equamax" or
    %                       "parsimax"
    %       Gamma         - orthomax weight; overrides Method ([])
    %       Normalize     - Kaiser normalization of loading rows (false)
    %       Tolerance     - convergence tolerance of the rotation (1e-6)
    %       MaxIterations - rotation sweeps (1000)
    %       NJobs         - parallel workers for projecting many rows ("auto")
    %   RotatedPCA.fromPCA(FITTEDPCA,R,RotationInfo=S,NJobs=J) rotates an
    %   already fitted, unwhitened PCA by the orthogonal matrix R.
    %
    %   Properties (after fit):
    %       XScores, XLoadings     - rotated n-by-A scores, p-by-A loadings
    %       ExplainedVarianceRatio - share of total variance per rotated
    %                                component, largest first
    %       ScoreCovariance        - A-by-A covariance of the rotated scores
    %                                (not diagonal: rotated scores correlate)
    %       RotationMatrix, RotationInfo (Converged, Iterations, StopReason)
    %       Mean, ScoreMean, ScoreWhitening, ExplainedVariance
    %
    %   Methods: transform (scores), inverseTransform, diagnostics(X)
    %   (QResiduals and HotellingT2 using the full score covariance).
    %
    %   Notes:
    %       Centres internally, no scaling. The rotated components are
    %       ordered by the variance they explain, largest first: a rotation
    %       spreads the variance over the components, so rotated component k
    %       need not be PCA component k turned a little. fromPCA keeps the
    %       order of the R you give. The sign is chosen so that the large
    %       loadings are positive.
    %
    %   References:
    %       Kaiser, H.F. (1958). The varimax criterion for analytic rotation in
    %         factor analysis. Psychometrika 23, 187-200.
    %       Clarkson, D.B. and Jennrich, R.I. (1988). Quartic rotation criteria
    %         and algorithms. Psychometrika 53, 251-259.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.RotatedPCA(NumComponents=3), cal);
    %       patworks.plot.loadings(model, cal);
    %
    %   See also patworks.decomposition.orthomax, patworks.decomposition.PCA,
    %   patworks.decomposition.SparsePCA, patworks.decomposition.RotatedPredictor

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
            obj.NumComponents = double(options.NumComponents);
            obj.Method = string(options.Method);
            obj.Gamma = options.Gamma;
            obj.Normalize = options.Normalize;
            obj.Tolerance = double(options.Tolerance);
            obj.MaxIterations = double(options.MaxIterations);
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
                error('patworks:decomposition:ScoreSize', 'Scores have the wrong width.');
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
                error('patworks:decomposition:RotationModel', ...
                    'Supply a fitted native PCA or RotatedPCA.');
            end
            if ~base.IsFitted
                error('patworks:estimator:NotFitted', 'Fit PCA before rotation.');
            end
            if isprop(base, 'Whiten') && base.Whiten
                error('patworks:decomposition:RotationWhitening', ...
                    'Rotate an unwhitened PCA model; whitening changes the score convention.');
            end
            k = base.NumComponentsFitted;
            if ~isequal(size(R), [k, k]) || norm(R.' * R - eye(k), 'fro') > 1e-8
                error('patworks:decomposition:RotationMatrix', ...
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
            jobs = obj.NJobs;

            base = patworks.decomposition.PCA(NumComponents=obj.NumComponents).fit(X);
            obj = patworks.decomposition.orthomax( ...
                base, Method=method, Gamma=gamma, Normalize=normalize, ...
                Tolerance=tolerance, MaxIterations=maxIterations);
            obj.NJobs = jobs;
            obj.Method = method;
            obj.Gamma = gamma;
            obj.Normalize = normalize;
            obj.Tolerance = tolerance;
            obj.MaxIterations = maxIterations;
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the latent model first.');
            end
        end

        function scores = transformCore(obj, X)
            scores = patworks.regression.internal.linearPredict( ...
                (X - obj.Mean) ./ obj.XScale, obj.Projection, ...
                zeros(1, obj.NumComponentsFitted), obj.NJobs);
        end
    end
end
