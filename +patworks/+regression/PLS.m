classdef PLS < patworks.Transformer
    %PLS - Partial least squares regression of responses on spectra
    %   OBJ = patworks.regression.PLS(NumComponents=A) creates an unfitted
    %   PLS model; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D) for SpectralData D)
    %   finds A latent variables (LVs) that best explain the responses, and
    %   predict(FITTED,XNEW) returns predicted responses. Use it as the default
    %   calibration model for spectra (many correlated variables, few samples).
    %   Use PCR when you want components chosen from X alone, MLR for a few
    %   uncorrelated variables, and RobustPLS or HuberPLS when the calibration
    %   set contains outliers.
    %
    %   Options:
    %       NumComponents - number of LVs (2); choose it by cross-validation
    %       Scale         - false (default): mean-centre only; true:
    %                       autoscale, i.e. centre and divide every variable
    %                       and response by its standard deviation
    %       Algorithm     - 1 or "ikpls1" (default), 2 or "ikpls2" (forms
    %                       X'X; faster when samples far outnumber variables),
    %                       "simpls" (de Jong 1993) or "dspls" (Andersson 2009)
    %       DType         - "double" (default) or "single" precision
    %
    %   Properties (after fit):
    %       Coef           - q-by-p regression coefficients in original units
    %       Intercept      - 1-by-q intercept, y = X*Coef.' + Intercept, i.e.
    %                        YMean - XMean*Coef.' (before 0.18 it held YMean)
    %       XScores        - n-by-A calibration scores
    %       XLoadings, XWeights - p-by-A loadings and weights
    %       YLoadings      - q-by-A response loadings
    %       XRotations     - p-by-A map from scaled X to scores
    %       ExplainedXVarianceRatio, ExplainedYVarianceRatio - 1-by-A share of
    %                        X and response variance explained by each LV
    %       XMean, XStd, YMean, YStd - centring and scaling used (Std is ones
    %                        when Scale=false)
    %       MaxStableComponents - LVs that could be extracted before the
    %                        data ran out of rank
    %
    %   Methods:
    %       predict(FITTED,X)    - predicted responses with all A LVs
    %       predictAllComponents - A-by-n-by-q predictions with 1..A LVs
    %       transform(FITTED,X)  - scores of new samples
    %       diagnostics(FITTED,X,Y) - scores, predictions, Q residuals, metrics
    %       score(FITTED,X,Y,SampleWeights=W) - R² averaged over responses
    %   All methods take SpectralData or a matrix; Metadata=M passes pipeline
    %   metadata and is otherwise ignored.
    %
    %   Notes:
    %       Scale defaults to false (mean centring only), the usual choice for
    %       spectra in the same units; autoscaling would give noisy, low-signal
    %       wavelengths the same weight as strong bands. Pass Scale=true when
    %       variables have different units (the default up to 0.18).
    %       Centring is done internally; do not add a centring step before PLS.
    %       Guide: docs/MODELS.md (PLS, PCR and MLR).
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %       Copy= is deprecated (it never had an effect) and warns once per session.
    %       XScale is the same as XStd (the name HuberPLS and SVMDA use).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = patworks.regression.PLS(NumComponents=4);
    %       model = fit(model, d.role("calibration"));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.regression.PCR, patworks.regression.MLR,
    %   patworks.regression.RobustPLS, patworks.classification.PLSDA,
    %   patworks.modelSelection.plsPathSearch

    properties (SetAccess = private)
        NumComponents = 2 % Requested number of latent components
        Scale = false % Whether to scale both centered data blocks
        Algorithm = 1 % Solver: 1, 2, "simpls", or "dspls"
        Copy = true % Stored compatibility option for value semantics
        DType = "double" % Arithmetic precision, double or single
    end

    properties (SetAccess = protected)
        XScores = [] % Calibration predictor scores, samples by components
        XWeights = [] % Predictor weights, features by components
        YWeights = [] % Response weights, equal to response loadings
        XLoadings = [] % Predictor loadings, features by components
        YLoadings = [] % Response loadings, targets by components
        XRotations = [] % Predictor rotations, features by components
        Coef = [] % Original-unit coefficients, targets by features
        Intercept = [] % True intercept: y = X*Coef.' + Intercept (YMean - XMean*Coef.')
        XMean = [] % Training predictor means
        YMean = [] % Training response means
        XStd = [] % Training predictor sample deviations or ones
        YStd = [] % Training response sample deviations or ones
        ComponentCoefficients = [] % Scaled coefficients, A by P by Q
        ExplainedXVarianceRatio = [] % Per-component X variance reductions
        ExplainedYVarianceRatio = [] % Per-component Y variance reductions
        MaxStableComponents = 0 % Leading numerically stable components
        NumResponses = 0 % Number of response variables
    end

    properties (Dependent, SetAccess = private)
        YRotations % Response rotations with the NumPy relative-eps cutoff
    end

    methods
        function obj = PLS(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal, ...
                    mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.Algorithm = 1
                options.Copy (1,1) {mustBeA(options.Copy,'logical')}   % deprecated: no effect
                options.DType {mustBeTextScalar, ...
                    mustBeMember(options.DType,["double","single"])} = "double"
            end
            obj.NumComponents = double(options.NumComponents);
            obj.Scale = options.Scale;
            obj.Algorithm = parsePLSAlgorithm(options.Algorithm);
            if isfield(options, 'Copy')
                patworks.internal.deprecationWarning("patworks.regression.PLS", "Copy", "no option (it has no effect)");
                obj.Copy = options.Copy;
            end
            obj.DType = string(options.DType);
        end

        function rotations = get.YRotations(obj)
            obj.requireFitted();
            rotations = patworks.regression.internal.relativePinv(obj.YLoadings.');
        end

        function [T, U] = transform(obj, X, y, options)
            %TRANSFORM - Project predictors and optional responses to scores
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            if nargout > 1
                [X, y] = patworks.internal.unwrapData(X, y, struct(), obj.NumResponses);
            else
                X = patworks.internal.unwrapData(X); % stored responses only feed U
            end
            mustBeFinite(X);
            X = obj.validateTransformInput(X);
            T = obj.transformCore(X);
            U = [];
            if ~isempty(y)
                y = patworks.regression.internal.responseMatrix(y, size(X, 1), obj.NumResponses);
                U = ((cast(y, obj.DType) - obj.YMean) ./ obj.YStd) * obj.YRotations;
            end
        end

        function [T, obj, U] = fitTransform(obj, X, y, options)
            %fitTransform - Fit and return latent scores and the fitted value
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            mustBeFinite(X);
            obj = obj.fit(X, y, Metadata=metadata);
            [T, U] = obj.transform(X, y, Metadata=metadata);
        end

        function Y = predict(obj, X, options)
            %PREDICT - Predict responses with the fitted component count
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = obj.scaledPredictors(X);
            coefficients = reshape( ...
                obj.ComponentCoefficients(obj.NumComponents, :, :), ...
                obj.NumFeaturesIn, obj.NumResponses);
            Y = (X * coefficients) .* obj.YStd + obj.YMean;
        end

        function Y = predictAllComponents(obj, X, options)
            %predictAllComponents - Predict using every leading component count
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = obj.scaledPredictors(X);
            coefficients = reshape(permute(obj.ComponentCoefficients, [2 3 1]), ...
                obj.NumFeaturesIn, obj.NumResponses * obj.NumComponents);
            Y = permute(reshape(X * coefficients, size(X, 1), ...
                obj.NumResponses, obj.NumComponents), [3 1 2]);
            Y = Y .* reshape(obj.YStd, 1, 1, []) + reshape(obj.YMean, 1, 1, []);
        end

        function [X, Y] = inverseTransform(obj, T, U)
            %inverseTransform - Reconstruct data from latent score matrices
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                T {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                U {mustBeNumeric,mustBeReal,mustBeFinite} = []
            end
            obj.requireFitted();
            T = obj.scoreMatrix(T);
            X = (T * obj.XLoadings(:, 1:size(T, 2)).') .* obj.XStd + obj.XMean;
            Y = [];
            if ~isempty(U)
                U = obj.scoreMatrix(U);
                Y = (U * obj.YLoadings(:, 1:size(U, 2)).') .* obj.YStd + obj.YMean;
            end
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Return scores, predictions, residuals, and regression metrics
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [X, y] = patworks.internal.unwrapData(X, y, struct(), obj.NumResponses);
            mustBeFinite(X);
            obj.requireFitted();
            X = obj.validateTransformInput(X);
            T = obj.transformCore(X);
            prediction = obj.predict(X);
            rebuilt = obj.inverseTransform(T);
            data = struct('Scores', T, 'Predictions', prediction, ...
                'Reconstruction', rebuilt, 'QResiduals', sum((X - rebuilt).^2, 2), ...
                'Residuals', [], 'Metrics', []);
            if ~isempty(y)
                y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), obj.NumResponses);
                data.Residuals = y - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(y, prediction);
            end
        end

        function value = score(obj, X, y, options)
            %SCORE - Calculate uniformly averaged response R squared
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.SampleWeights = []
            end
            [X, y] = patworks.internal.unwrapData(X, y, struct(), obj.NumResponses);
            mustBeFinite(X);
            if isempty(y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            prediction = obj.predict(X);
            y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), obj.NumResponses);
            weights = patworks.regression.internal.sampleWeights(options.SampleWeights, size(y, 1));
            if size(y, 1) < 2
                warning('patworks:regression:UndefinedR2', ...
                    'R squared is undefined with fewer than two samples.');
                value = NaN;
                return
            end
            if nnz(weights) == 1
                value = mean(y(weights > 0, :) == double(prediction(weights > 0, :)));
            else
                value = patworks.metrics.r2(y, prediction, ...
                    SampleWeights=weights, VectorAsSamples=false);
            end
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return names of the latent output features
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = "plsregression" + string(0:obj.NumComponents-1);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace spectral axes with component labels
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.PLS')}
                metadata (1,1) {mustBeA(metadata,'struct')}
            end
            obj.requireFitted();
            if isfield(metadata, 'XAxis')
                metadata = rmfield(metadata, 'XAxis');
            end
            metadata.FeatureNames = obj.getFeatureNamesOut();
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, ~)
            if size(X, 1) < 2
                error('patworks:regression:TooFewSamples', ...
                    'PLS regression requires at least two calibration samples.');
            end
            if isempty(y)
                error('patworks:regression:MissingResponses', ...
                    'PLS regression fitting requires responses.');
            end
            y = patworks.regression.internal.responseMatrix(y, size(X, 1));
            if obj.NumComponents > min(size(X))
                error('patworks:regression:TooManyComponents', ...
                    'NumComponents must not exceed min(samples,features).');
            end
            if isnumeric(obj.Algorithm)
                state = patworks.regression.internal.fitIKPLS( ...
                    X, y, obj.NumComponents, obj.Scale, obj.Algorithm, obj.DType);
            else
                state = patworks.regression.internal.fitSIMPLS( ...
                    X, y, obj.NumComponents, obj.Scale, obj.Algorithm, obj.DType);
            end
            obj.XMean = state.XMean;
            obj.YMean = state.YMean;
            obj.XStd = state.XStd;
            obj.YStd = state.YStd;
            obj.XScores = state.XScores;
            obj.XWeights = state.XWeights;
            obj.YWeights = state.YWeights;
            obj.XLoadings = state.XLoadings;
            obj.YLoadings = state.YLoadings;
            obj.XRotations = state.XRotations;
            obj.ComponentCoefficients = state.ComponentCoefficients;
            obj.Coef = state.Coef;
            obj.Intercept = state.Intercept;
            obj.MaxStableComponents = state.MaxStableComponents;
            obj.NumResponses = state.NumTargets;
            obj.ExplainedXVarianceRatio = state.ExplainedXVarianceRatio;
            obj.ExplainedYVarianceRatio = state.ExplainedYVarianceRatio;
            obj.NumFeaturesOut = obj.NumComponents;
        end

        function T = transformCore(obj, X)
            T = obj.scaledPredictorsCore(X) * obj.XRotations;
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Fit the model and retain its returned value first.');
            end
        end
    end

    methods (Access = private)
        function X = scaledPredictors(obj, X)
            X = obj.scaledPredictorsCore(obj.validateTransformInput(X));
        end

        function X = scaledPredictorsCore(obj, X)
            X = (cast(X, obj.DType) - obj.XMean) ./ obj.XStd;
        end

        function scores = scoreMatrix(obj, scores)
            scores = patworks.internal.matrix(scores);
            if size(scores, 2) > obj.NumComponents
                error('patworks:regression:ScoreSize', ...
                    'A score matrix cannot exceed the fitted component count.');
            end
            scores = cast(scores, obj.DType);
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

    properties (Dependent)
        XScale
    end

    methods
        function value = get.XScale(obj)
            value = obj.XStd;
        end
    end
end

function alg = parsePLSAlgorithm(value)
    if isnumeric(value) && isscalar(value) && isreal(value) && any(value == [1 2])
        alg = double(value);
        return
    end
    if (ischar(value) && isrow(value)) || (isstring(value) && isscalar(value))
        txt = lower(string(value));
        switch txt
            case "ikpls1"
                alg = 1;
                return
            case "ikpls2"
                alg = 2;
                return
            case {"simpls", "dspls"}
                alg = txt;
                return
        end
    end
    error('patworks:regression:InvalidAlgorithm', ...
        'Algorithm must be 1 ("ikpls1"), 2 ("ikpls2"), "simpls", or "dspls".');
end
