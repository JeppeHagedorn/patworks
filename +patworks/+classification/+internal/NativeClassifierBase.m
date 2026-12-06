classdef (Abstract) NativeClassifierBase
    %NativeClassifierBase - Shared labels, predict and score for probabilistic classifiers
    %   Base of RandomForest, KNN and DiscriminantAnalysis classification.
    %   Subclasses implement fit (with beginFit) and classProbabilities;
    %   predict returns the class with the largest probability (the first
    %   in sorted class order on ties), predictProba the probabilities and
    %   score the accuracy.

    properties (SetAccess = protected)
        IsFitted = false % True once fit has run
        NumFeaturesIn = 0 % Number of calibration variables
        NumFeaturesOut = 0 % Number of classes
        NumSamples = 0 % Number of calibration rows
        Classes = [] % Sorted class labels in their original type
    end

    methods (Abstract, Access = protected)
        probabilities = classProbabilities(obj, X)
    end

    methods
        function labels = predict(obj, X, options)
            %PREDICT - Return the most probable class of every sample
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [~, index] = max(obj.classProbabilities(obj.predictorMatrix(X)), [], 2);
            labels = obj.Classes(index);
            labels = labels(:);
        end

        function probabilities = predictProba(obj, X, options)
            %predictProba - Return class probabilities, one column per class
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            probabilities = obj.classProbabilities(obj.predictorMatrix(X));
        end

        function value = score(obj, X, y, options)
            %SCORE - Return the (weighted) classification accuracy
            arguments
                obj
                X
                y = []
                options.SampleWeights = []
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y] = patworks.internal.unwrapData(X, y);
            if isempty(y)
                error('patworks:estimator:MissingResponses', 'Supply class labels (or a SpectralData with a class column).');
            end
            value = patworks.metrics.accuracy(y, obj.predict(X), SampleWeights=options.SampleWeights);
        end
    end

    methods (Access = protected)
        function [obj, X, codes] = beginFit(obj, X, y)
            % Labels from SpectralData's class column, validated matrix and class codes.
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y] = patworks.internal.unwrapData(X, y);
            X = patworks.internal.matrix(X);
            n = size(X, 1);
            [classes, codes] = patworks.classification.internal.nativeClassLabels(y, n);
            obj.IsFitted = false;
            obj.Classes = classes;
            obj.NumSamples = n;
            obj.NumFeaturesIn = size(X, 2);
            obj.NumFeaturesOut = numel(classes);
        end

        function X = predictorMatrix(obj, X)
            % Unwrap SpectralData and check the model is fitted and X fits it.
            X = patworks.internal.unwrapData(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the classifier first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Expected %d variables, received %d.', obj.NumFeaturesIn, size(X, 2));
            end
        end
    end
end
