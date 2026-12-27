classdef RotatedPredictor
    %RotatedPredictor - Rotate the latent variables of a fitted PLS, PCR or PLS-DA model
    %   OBJ = patworks.decomposition.RotatedPredictor(BASE,R) wraps a fitted
    %   PLS, PLSDA or PCR model and rotates its scores and loadings by the
    %   orthogonal A-by-A matrix R. Predictions, coefficients and class
    %   labels are those of BASE, unchanged; only the latent coordinates
    %   change. Usually created by patworks.decomposition.orthomax(BASE),
    %   which finds a varimax R and puts the rotated components of a PCR in
    %   the order of the variance they explain, largest first. Use it to
    %   read the LVs of a calibration as simpler, more interpretable
    %   directions; use RotatedPCA for an unsupervised PCA.
    %
    %   Options:
    %       RotationInfo - struct stored with the model, e.g. the fourth
    %                      output of orthomax (struct())
    %
    %   Properties:
    %       BaseModel        - the unrotated fitted model
    %       XScores, XLoadings, XWeights, XRotations, YLoadings - rotated
    %       ExplainedXVarianceRatio, ExplainedYVarianceRatio - per rotated LV,
    %                          shared out from the original LVs by R.^2
    %       ScoreCovariance, ScoreWhitening - for T² of correlated scores
    %                          (covariance on an N-1 divisor)
    %       Coef, Intercept, Classes - copied from BaseModel
    %       RotationMatrix, RotationInfo, BaseKind ("pls", "plsda", "pcr")
    %
    %   Methods: predict (BaseModel predictions; Metadata=M passed on),
    %   score(X,Y,SampleWeights=W), transform (rotated scores), inverseTransform,
    %   diagnostics(X) (QResiduals, HotellingT2; Y and Metadata=M are accepted
    %   and ignored). fit errors: refit BASE and rotate again.
    %
    %   References:
    %       Kaiser, H.F. (1958). The varimax criterion for analytic rotation in
    %         factor analysis. Psychometrika 23, 187-200.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       pls = fit(patworks.regression.PLS(NumComponents=4, Scale=false), d.role("calibration"));
    %       rotated = patworks.decomposition.orthomax(pls);   % a RotatedPredictor
    %       test = d.role("test");
    %       disp(max(abs(predict(rotated, test) - predict(pls, test))))   % 0: same predictions
    %
    %   See also patworks.decomposition.orthomax, patworks.decomposition.RotatedPCA,
    %   patworks.regression.PLS

    properties (SetAccess = private)
        BaseModel
        BaseKind = ""
        ModelKind = ""
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumComponents = 0
        NumComponentsFitted = 0
        NumResponses = 0
        NumSamples = 0
        Coef = []
        Intercept = []
        Classes = []
        RotationMatrix = []
        RotationInfo = struct()
        XLoadings = []
        XScores = []
        XWeights = []
        XRotations = []
        YLoadings = []
        ScoreMean = []
        ScoreCovariance = []
        ScoreWhitening = []
        ExplainedVariance = []
        ExplainedVarianceRatio = []
        ExplainedXVarianceRatio = []
        ExplainedYVarianceRatio = []
        VarianceConvention = "squared-rotation allocation; no refitted leading-component paths"
    end

    methods
        function obj = RotatedPredictor(base, R, options)
            arguments
                base
                R {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
                options.RotationInfo (1,1) {mustBeA(options.RotationInfo, 'struct')} = struct()
            end
            if ~isa(base, 'patworks.regression.PLS') && ~isa(base, 'patworks.regression.PCR')
                error('patworks:decomposition:RotationModel', ...
                    'Supply a fitted native PCR, PLS or PLSDA.');
            end
            if ~base.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the base latent model first.');
            end
            k = base.NumComponents;
            if ~isequal(size(R), [k, k]) || norm(R.' * R - eye(k), 'fro') > 1e-8
                error('patworks:decomposition:RotationMatrix', ...
                    'Rotation must match the full retained component count.');
            end

            obj.BaseModel = base;
            obj.RotationMatrix = R;
            obj.RotationInfo = options.RotationInfo;
            obj.BaseKind = "pls";
            obj.ModelKind = "pls";
            if isa(base, 'patworks.classification.PLSDA')
                obj.BaseKind = "plsda";
                obj.Classes = base.Classes;
            elseif isa(base, 'patworks.regression.PCR')
                obj.BaseKind = "pcr";
                obj.ModelKind = "pca";
            end

            obj.NumFeaturesIn = base.NumFeaturesIn;
            obj.NumFeaturesOut = k;
            obj.NumComponents = k;
            obj.NumComponentsFitted = k;
            obj.NumResponses = base.NumResponses;
            obj.NumSamples = size(base.XScores, 1);
            obj.Coef = base.Coef;
            obj.Intercept = base.Intercept;
            obj.XLoadings = double(base.XLoadings) * R;
            obj.XScores = double(base.XScores) * R;
            % Score covariance on an N-1 divisor for every base model, the
            % T² definition of patworks.outliers.HotellingT2.
            [obj.ScoreMean, obj.ScoreCovariance, obj.ScoreWhitening] = ...
                patworks.decomposition.internal.latentScoreMetric(obj.XScores, 1);
            obj.ExplainedVariance = diag(obj.ScoreCovariance);

            squaredR = (R.^2).';
            if obj.BaseKind == "pcr"
                obj.ExplainedVarianceRatio = squaredR * base.ExplainedVarianceRatio(:);
                obj.ExplainedXVarianceRatio = obj.ExplainedVarianceRatio;
            else
                obj.XWeights = double(base.XWeights) * R;
                obj.XRotations = double(base.XRotations) * R;
                obj.YLoadings = double(base.YLoadings) * R;
                obj.ExplainedXVarianceRatio = squaredR * base.ExplainedXVarianceRatio(:);
                obj.ExplainedYVarianceRatio = squaredR * base.ExplainedYVarianceRatio(:);
                obj.ExplainedVarianceRatio = obj.ExplainedXVarianceRatio;
            end
            obj.IsFitted = true;
        end

        function obj = fit(obj, varargin) %#ok<INUSD>
            %FIT - Reject refitting a fitted rotated model
            error('patworks:decomposition:RotatedRefit', ...
                'Refit the original model before computing a new rotation.');
        end

        function value = predict(obj, X, options)
            %PREDICT - Return the original full-model predictions or labels
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, ~, metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            value = obj.BaseModel.predict(X, Metadata=metadata);
        end

        function value = score(obj, X, y, options)
            %SCORE - Score unchanged whole-model predictions
            arguments
                obj
                X
                y = []
                options.SampleWeights = []
            end
            [X, y] = patworks.internal.unwrapData(X, y, struct(), obj.NumResponses);
            if isempty(y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            value = obj.BaseModel.score(X, y, SampleWeights=options.SampleWeights);
        end

        function [T, U] = transform(obj, X, y, options)
            %TRANSFORM - Return rotated raw predictor and optional Y scores
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            if nargout > 1
                [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata, obj.NumResponses);
            else
                [X, ~, metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            end
            U = [];
            if obj.BaseKind == "pls" && ~isempty(y)
                [original, U] = obj.BaseModel.transform(X, y, Metadata=metadata);
                U = double(U) * obj.RotationMatrix;
            else
                original = obj.BaseModel.transform(X, Metadata=metadata);
            end
            T = double(original) * obj.RotationMatrix;
        end

        function T = transformLatent(obj, X)
            %transformLatent - Project raw scores independently of predictions
            T = obj.transform(X);
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Name fitted rotated predictor coordinates
            arguments
                obj
                inputFeatures = []
            end
            if ~isempty(inputFeatures) && numel(string(inputFeatures)) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Supply one label per original input variable.');
            end
            prefix = "rotatedlv";
            if obj.BaseKind == "pcr"
                prefix = "rotatedpc";
            end
            names = patworks.decomposition.internal.componentNames(prefix, obj.NumComponents);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace feature axes with rotated names
            arguments
                obj
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end

        function X = inverseTransform(obj, T)
            %inverseTransform - Reconstruct the unchanged fitted X subspace
            T = patworks.internal.matrix(T);
            if size(T, 2) ~= obj.NumComponents
                error('patworks:decomposition:ScoreSize', ...
                    'Supply the complete rotated score vector.');
            end
            original = T * obj.RotationMatrix.';
            if obj.BaseKind == "pcr"
                X = (original * obj.BaseModel.XLoadings.') .* obj.BaseModel.XScale + obj.BaseModel.XMean;
            else
                X = obj.BaseModel.inverseTransform(original);
            end
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Return unchanged Q and covariance-correct score T2
            %   Responses or labels Y and Metadata=M are accepted (as from a
            %   Pipeline) and ignored: Q and T2 describe the X block only.
            arguments
                obj
                X
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            data = patworks.decomposition.internal.latentDiagnostics(obj, X);
        end
    end
end
