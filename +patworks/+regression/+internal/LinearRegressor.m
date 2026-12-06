classdef (Abstract) LinearRegressor
    %LinearRegressor - Shared calibration, prediction, and scoring for linear models

    properties (SetAccess = private)
        FitIntercept = true
        Scale = false
        NJobs = "auto"
    end

    properties (SetAccess = protected)
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumSamples = 0
        NumResponses = 0
        Rank = 0
        Coef = []
        Intercept = []
        XMean = []
        XScale = []
        XStd = []
        YMean = []
        Execution = struct()
    end

    methods
        function obj = LinearRegressor(fitIntercept, scale, nJobs)
            if nargin > 0
                obj.FitIntercept = fitIntercept;
                obj.Scale = scale;
                obj.NJobs = nJobs;
            end
        end

        function [Y, details] = predict(obj, X, options)
            %PREDICT - Apply fitted original-unit regression coefficients
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = obj.validatePredictors(X);
            [Y, execution] = patworks.regression.internal.linearPredict( ...
                X - obj.XMean, obj.Coef.', obj.YMean, obj.NJobs);
            details = struct('Execution', execution);
        end

        function data = diagnostics(obj, X, Y)
            %DIAGNOSTICS - Return predictions, response residuals, and regression metrics
            arguments
                obj
                X
                Y = []
            end
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
            [prediction, data] = obj.predict(X);
            data.Predictions = prediction;
            data.Residuals = [];
            data.SquaredResiduals = [];
            data.Metrics = [];
            if ~isempty(Y)
                Y = patworks.regression.internal.responseMatrix(Y, size(prediction, 1), obj.NumResponses);
                data.Residuals = Y - prediction;
                data.SquaredResiduals = sum(data.Residuals.^2, 2);
                data.Metrics = patworks.regression.internal.predictionMetrics(Y, prediction);
            end
        end

        function value = score(obj, X, Y, options)
            %SCORE - Calculate averaged predictive response R-squared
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
    end

    methods (Access = protected)
        function [obj, Z, Yc] = prepareCalibration(obj, X, Y)
            X = patworks.internal.matrix(X);
            Y = patworks.regression.internal.responseMatrix(Y, size(X, 1), []);
            if size(X, 1) < 2
                error('patworks:regression:TooFewSamples', 'At least two calibration rows are required.');
            end
            [n, p] = size(X);
            q = size(Y, 2);
            obj.IsFitted = false;
            obj.NumFeaturesIn = p;
            obj.NumSamples = n;
            obj.NumResponses = q;
            obj.XMean = zeros(1, p);
            obj.YMean = zeros(1, q);
            if obj.FitIntercept
                obj.XMean = mean(X, 1);
                obj.YMean = mean(Y, 1);
            end
            obj.XScale = ones(1, p);
            if obj.Scale
                obj.XScale = std(X, 0, 1);
                obj.XScale(obj.XScale == 0) = 1;
            end
            obj.XStd = obj.XScale;
            Z = (X - obj.XMean) ./ obj.XScale;
            Yc = Y - obj.YMean;
        end

        function obj = finalizeCalibration(obj, B, numFeaturesOut)
            B = B ./ obj.XScale.';
            obj.Coef = B.';
            obj.Intercept = obj.YMean - obj.XMean * B;
            obj.NumFeaturesOut = numFeaturesOut;
            obj.IsFitted = true;
            obj.Execution = struct('Method', "serial", 'Backend', "svd-blas", ...
                'Concurrency', 1, 'Reason', "one shared matrix factorization", ...
                'NJobsRequested', obj.NJobs);
        end

        function X = validatePredictors(obj, X)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the regression model first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Predictor width must match calibration.');
            end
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
end
