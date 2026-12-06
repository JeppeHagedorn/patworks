classdef (Abstract) ModelResiduals
    %ModelResiduals - Base value class for model-based outlier statistics
    %   Subclasses calibrate an upper CriticalValue around an already fitted
    %   PCA, PLS, or Pipeline model without refitting the estimator.
    %
    %   See also patworks.outliers.DModX, patworks.outliers.QResiduals

    properties (SetAccess = private)
        Model
        Confidence = 0.95
    end

    properties (SetAccess = protected)
        IsFitted = false
        Estimator = []
        Preprocessing = {}
        NumFeaturesIn = 0
        NumModelFeatures = 0
        NumComponents = 0
        NumSamples = 0
        CriticalValue = NaN
    end

    methods
        function obj = ModelResiduals(model, confidence)
            arguments
                model (1,1) {mustBeA(model, [ ...
                    "patworks.regression.PLS", ...
                    "patworks.decomposition.PCA", ...
                    "patworks.decomposition.RotatedPCA", ...
                    "patworks.decomposition.SparsePCA", ...
                    "patworks.decomposition.RotatedPredictor", ...
                    "patworks.Pipeline"])}
                confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
                    mustBeGreaterThan(confidence, 0), mustBeLessThan(confidence, 1)}
            end
            obj.Model = model;
            obj.Confidence = double(confidence);
        end

        function obj = fit(obj, X, y, options)
            %FIT - Calibrate an outlier threshold around an existing model
            arguments
                obj (1,1) patworks.outliers.internal.ModelResiduals
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, y, options.Metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            mustBeFinite(X);
            X = patworks.internal.matrix(X);
            obj.IsFitted = false;
            [obj.Estimator, obj.Preprocessing] = ...
                patworks.outliers.internal.extractModel(obj.Model);
            obj.NumFeaturesIn = size(X, 2);
            obj.NumModelFeatures = obj.Estimator.NumFeaturesIn;
            if patworks.outliers.internal.modelKind(obj.Estimator) == "pca"
                obj.NumComponents = obj.Estimator.NumComponentsFitted;
                obj.NumSamples = obj.Estimator.NumSamples;
            else
                obj.NumComponents = obj.Estimator.NumComponents;
                obj.NumSamples = size(obj.Estimator.XScores, 1);
            end
            X = patworks.outliers.internal.applyPrefix( ...
                X, obj.Preprocessing, options.Metadata);
            obj = obj.fitResidualsCore(X, y);
            obj.IsFitted = true;
        end

        function labels = predict(obj, X, y, options)
            %PREDICT - Return -1 above the upper threshold and 1 otherwise
            arguments
                obj (1,1) patworks.outliers.internal.ModelResiduals
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            values = obj.predictResiduals(X, y, Metadata=options.Metadata);
            labels = ones(size(values));
            labels(values > obj.CriticalValue) = -1;
        end

        function values = predictResiduals(obj, X, y, options)
            %predictResiduals - Calculate statistics without changing the fit
            arguments
                obj (1,1) patworks.outliers.internal.ModelResiduals
                X
                y = []
                options.Validate (1,1) {mustBeA(options.Validate, 'logical')} = true
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, y, options.Metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            obj.requireFitted();
            if options.Validate
                X = patworks.internal.matrix(X);
                if size(X, 2) ~= obj.NumFeaturesIn
                    error('patworks:estimator:FeatureMismatch', ...
                        'Expected %d raw variables, received %d.', ...
                        obj.NumFeaturesIn, size(X, 2));
                end
            end
            X = patworks.outliers.internal.applyPrefix( ...
                X, obj.Preprocessing, options.Metadata);
            values = obj.computeResidualsCore(X, y);
        end

        function values = scoreSamples(obj, X, options)
            %scoreSamples - Return residual statistics as anomaly scores
            arguments
                obj (1,1) patworks.outliers.internal.ModelResiduals
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            values = obj.predictResiduals(X, Metadata=options.Metadata);
        end

        function [values, obj] = fitPredictResiduals(obj, X, y, options)
            %fitPredictResiduals - Fit and return statistics and the fitted value
            arguments
                obj (1,1) patworks.outliers.internal.ModelResiduals
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            values = obj.predictResiduals(X, y, Metadata=options.Metadata);
        end

        function [labels, obj] = fitPredict(obj, X, y, options)
            %fitPredict - Fit and return upper-threshold outlier labels
            arguments
                obj (1,1) patworks.outliers.internal.ModelResiduals
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            labels = obj.predict(X, y, Metadata=options.Metadata);
        end
    end

    methods (Access = protected)
        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Fit the detector and retain the returned value first.');
            end
        end
    end

    methods (Abstract, Access = protected)
        obj = fitResidualsCore(obj, X, y)
        values = computeResidualsCore(obj, X, y)
    end

    properties (Dependent)
        Limit
    end

    methods
        function value = get.Limit(obj)
            value = obj.CriticalValue;
        end
    end
end
