classdef (Abstract) NativeRegressorBase
    %NativeRegressorBase - Shared input handling, diagnostics and score for regressors
    %   Base of LocallyWeightedPLS, KernelPLS, RandomForest,
    %   GradientBoosting and KNN regression. Subclasses implement fit (with
    %   beginFit) and predict (with predictorMatrix); diagnostics and score
    %   are shared, as in LinearRegressor.

    properties (SetAccess = protected)
        IsFitted = false % True once fit has run
        NumFeaturesIn = 0 % Number of calibration variables
        NumFeaturesOut = 0 % Number of predicted responses
        NumSamples = 0 % Number of calibration rows
        NumResponses = 0 % Number of response columns
    end

    methods (Abstract)
        Y = predict(obj, X, options)
    end

    methods
        function data = diagnostics(obj, X, Y, options)
            %DIAGNOSTICS - Return predictions, residuals and regression metrics
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
            prediction = obj.predict(X);
            data = struct('Predictions', prediction, 'Residuals', [], ...
                'SquaredResiduals', [], 'Metrics', []);
            if ~isempty(Y)
                Y = patworks.regression.internal.responseMatrix(Y, size(prediction, 1), obj.NumResponses);
                data.Residuals = Y - prediction;
                data.SquaredResiduals = sum(data.Residuals.^2, 2);
                data.Metrics = patworks.regression.internal.predictionMetrics(Y, prediction);
            end
        end

        function value = score(obj, X, Y, options)
            %SCORE - Return the predictive R-squared averaged over responses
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
        function [obj, X, Y] = beginFit(obj, X, Y)
            % Unwrap SpectralData, validate X and Y and reset the fitted state.
            [X, Y] = patworks.internal.unwrapData(X, Y);
            X = patworks.internal.matrix(X);
            if isempty(Y)
                error('patworks:estimator:MissingResponses', ...
                    'Supply responses Y (or a SpectralData with responses).');
            end
            Y = patworks.regression.internal.responseMatrix(Y, size(X, 1), []);
            if size(X, 1) < 2
                error('patworks:regression:TooFewSamples', 'At least two calibration rows are required.');
            end
            obj.IsFitted = false;
            obj.NumSamples = size(X, 1);
            obj.NumFeaturesIn = size(X, 2);
            obj.NumResponses = size(Y, 2);
            obj.NumFeaturesOut = size(Y, 2);
        end

        function X = predictorMatrix(obj, X)
            % Unwrap SpectralData and check the model is fitted and X fits it.
            X = patworks.internal.unwrapData(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the regression model first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Expected %d variables, received %d.', obj.NumFeaturesIn, size(X, 2));
            end
        end
    end
end
