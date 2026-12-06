classdef HuberPLS < patworks.Transformer
    %HuberPLS - PLS for one response that down-weights samples with large residuals
    %   OBJ = patworks.regression.HuberPLS(NumComponents=A) creates an
    %   unfitted model; FITTED = fit(OBJ,X,y) (or fit(OBJ,D)) fits PLS
    %   repeatedly, each time giving samples with large response residuals a
    %   smaller weight (Huber weights), until the weights settle. Use it when
    %   a few reference values may be wrong but the spectra are fine; use
    %   RobustPLS when whole samples (spectra too) may be outliers, and PLS
    %   when the calibration set is clean.
    %
    %   Options:
    %       NumComponents  - number of LVs (2)
    %       Scale          - divide each variable by its weighted standard
    %                        deviation (false: centring only)
    %       TuningConstant - residuals beyond K robust SDs are down-weighted
    %                        (1.345; Inf gives ordinary, unweighted PLS)
    %       MaxIterations  - reweighting passes (100)
    %       Tolerance      - stop when no weight changes by more (1e-6)
    %
    %   Properties (after fit):
    %       Coef, Intercept   - 1-by-p coefficients and intercept, original units
    %       TrainingWeights   - n-by-1 sample weights of the final fit (1 = full)
    %       ResidualScale     - robust (MAD) standard deviation of the residuals
    %       XRotations        - p-by-A map from centred X to scores
    %       NumIterations, Converged, TerminationReason ("weights-stable" or
    %       "iteration-limit"), WeightChange, NumComponentsFitted, XMean, YMean
    %
    %   Methods: predict, transform (scores), diagnostics(X,y) (predictions,
    %   residuals, metrics), score(X,y,SampleWeights=W) (R²). Metadata=M is
    %   accepted from pipelines and ignored.
    %
    %   Notes:
    %       Scale defaults to false here, unlike PLS (true).
    %       One response only. Centring uses the weighted mean, done internally.
    %       Guide: docs/MODELS.md (robust models).
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %       Iterations (property) is a deprecated alias of NumIterations.
    %       StopReason (property) is a deprecated alias of TerminationReason.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.HuberPLS(NumComponents=4), d.role("calibration"));
    %       fprintf("%d samples down-weighted\n", nnz(model.TrainingWeights < 1));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.regression.RobustPLS, patworks.regression.PLS,
    %   patworks.outliers.StudentizedResiduals

    properties (SetAccess = private)
        NumComponents = 2
        Scale = false
        TuningConstant = 1.345
        MaxIterations = 100
        Tolerance = 1e-6
        NumComponentsFitted = 0
        NumResponses = 0
        XMean = []
        XScale = []
        YMean = []
        Coef = []
        Intercept = []
        XRotations = []
        TrainingWeights = []
        ResidualScale = NaN
        NumIterations = 0
        WeightChange = NaN
        Converged = false
        TerminationReason = "unfitted"
    end

    methods
        function obj = HuberPLS(options)
            arguments
                options.NumComponents (1,1) double {mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Scale (1,1) logical = false
                options.TuningConstant (1,1) double {mustBeReal,mustBePositive} = 1.345
                options.MaxIterations (1,1) double {mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 100
                options.Tolerance (1,1) double {mustBeReal,mustBeFinite,mustBePositive,mustBeLessThan(options.Tolerance,1)} = 1e-6
            end
            obj.NumComponents = options.NumComponents;
            obj.Scale = options.Scale;
            obj.TuningConstant = options.TuningConstant;
            obj.MaxIterations = options.MaxIterations;
            obj.Tolerance = options.Tolerance;
        end

        function y = predict(obj, X, options)
            %predict - Apply the fitted original-unit regression coefficients
            arguments
                obj
                X
                options.Metadata (1,1) struct = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = obj.validateTransformInput(X);
            y = (X - obj.XMean) * obj.Coef.' + obj.YMean;
        end

        function data = diagnostics(obj, X, y, options)
            %diagnostics - Return predictions, response residuals, and regression metrics
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) struct = struct()
            end
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata, obj.NumResponses);
            prediction = obj.predict(X, Metadata=metadata);
            data = struct('Predictions', prediction, 'Residuals', [], 'Metrics', []);
            if ~isempty(y)
                y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), 1);
                data.Residuals = y - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(y, prediction);
            end
        end

        function value = score(obj, X, y, options)
            %score - Evaluate prediction R-squared with optional scan weights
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
            predicted = obj.predict(X);
            y = patworks.regression.internal.responseMatrix(y, size(predicted, 1), 1);
            value = patworks.metrics.r2(y, predicted, ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
        end

        function names = getFeatureNamesOut(obj, inputNames)
            %getFeatureNamesOut - Name the retained predictor scores
            if nargin < 2
                inputNames = [];
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputNames);
            names = "HuberPLS" + (1:obj.NumComponentsFitted);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace spectral identities with score names
            fields = intersect({'XAxis', 'XAxisUnits', 'FeatureUnits'}, fieldnames(metadata));
            metadata = rmfield(metadata, fields);
            metadata.FeatureNames = obj.getFeatureNamesOut();
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, ~)
            [n, p] = size(X);
            y = patworks.regression.internal.responseMatrix(y, n, 1);
            if obj.NumComponents > min(n - 1, p)
                error('patworks:regression:TooManyComponents', ...
                    'NumComponents may not exceed the feature count or the training sample count minus one.');
            end
            constantX = all(X == X(1, :), 1);
            constantY = all(y == y(1));
            weights = ones(n, 1);
            floorScale = max(realmin, 8 * eps(max(abs(y))));
            madFactor = 0.6744897501960817;

            obj.Converged = false;
            obj.TerminationReason = "iteration-limit";
            for iteration = 1:obj.MaxIterations
                obj = weightedFit(obj, X, y, weights, constantX, constantY);
                residuals = y - (X * obj.Coef.' + obj.Intercept);
                residualScale = median(abs(residuals - median(residuals))) / madFactor;
                if residualScale <= floorScale
                    residualScale = median(abs(residuals)) / madFactor;
                end
                obj.ResidualScale = max(residualScale, floorScale);
                obj.TrainingWeights = weights;
                obj.NumIterations = iteration;

                next = ones(n, 1);
                threshold = obj.TuningConstant * obj.ResidualScale;
                large = abs(residuals) > threshold;
                next(large) = threshold ./ abs(residuals(large));
                obj.WeightChange = max(abs(next - weights));
                if obj.WeightChange <= obj.Tolerance
                    obj.Converged = true;
                    obj.TerminationReason = "weights-stable";
                    break
                end
                weights = next;
            end
            obj.NumFeaturesOut = obj.NumComponentsFitted;
            obj.NumResponses = 1;
        end

        function scores = transformCore(obj, X)
            scores = ((X - obj.XMean) ./ obj.XScale) * obj.XRotations;
        end
    end

    methods (Access = private)
        function obj = weightedFit(obj, X, y, weights, constantX, constantY)
            w = weights / sum(weights);
            sqrtW = sqrt(w);
            obj.XMean = w.' * X;
            obj.YMean = w.' * y;
            p = size(X, 2);
            obj.XScale = ones(1, p);
            if obj.Scale
                E = X - obj.XMean;
                weightedColSq = w.' * (E.^2);
                obj.XScale = sqrt(weightedColSq / (1 - sum(w.^2)));
                obj.XScale(obj.XScale == 0 | constantX) = 1;
                Ew = (sqrtW ./ obj.XScale) .* E;
            else
                Ew = sqrtW .* (X - obj.XMean);
            end
            if any(constantX)
                Ew(:, constantX) = 0;
            end
            if constantY
                obj.YMean = y(1);
                fw = zeros(size(y), 'like', y);
            else
                fw = sqrtW .* (y - obj.YMean);
            end

            normX = sqrt(sum(sum(Ew.^2, 1)));
            normY = norm(fw);
            relativeTolerance = max(size(X)) * eps;
            rotations = zeros(p, obj.NumComponents);
            loadings = zeros(p, obj.NumComponents);
            b = zeros(p, 1);
            fitted = 0;

            if normX > 0 && normY > 0
                covariance = Ew.' * fw;
                for a = 1:obj.NumComponents
                    magnitude = norm(covariance);
                    if magnitude <= relativeTolerance * normX * normY
                        break
                    end
                    direction = covariance / magnitude;
                    if a == 1
                        rotation = direction;
                    elseif a == 2
                        rotation = direction - (loadings(:, 1).' * direction) * rotations(:, 1);
                    else
                        previous = 1:a-1;
                        rotation = direction - rotations(:, previous) * (loadings(:, previous).' * direction);
                    end
                    tw = Ew * rotation;
                    scoreVariance = tw.' * tw;
                    if sqrt(scoreVariance) <= relativeTolerance * normX
                        break
                    end
                    loading = (tw.' * Ew).' / scoreVariance;
                    responseLoading = magnitude / scoreVariance;
                    rotations(:, a) = rotation;
                    loadings(:, a) = loading;
                    b = b + rotation * responseLoading;
                    covariance = covariance - loading * magnitude;
                    fitted = a;
                end
            end

            obj.NumComponentsFitted = fitted;
            obj.XRotations = rotations(:, 1:fitted);
            obj.Coef = b.' ./ obj.XScale;
            obj.Intercept = obj.YMean - obj.XMean * obj.Coef.';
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
        StopReason % deprecated: use TerminationReason
    end

    methods
        function value = get.StopReason(obj)
            value = obj.TerminationReason;
        end

        function obj = set.StopReason(obj, value)
            % Lets objects saved before the rename load their value.
            obj.TerminationReason = value;
        end
    end
end
