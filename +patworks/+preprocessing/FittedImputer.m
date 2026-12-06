classdef FittedImputer < patworks.Transformer
    %FittedImputer - Fill missing values with calibration means, medians or a constant
    %   OBJ = patworks.preprocessing.FittedImputer(Strategy=S) learns one fill
    %   value per variable from the calibration data, ignoring NaN, and
    %   replaces the NaN entries of new data with it. Use it as the first
    %   Pipeline step when some variables have gaps, so the fill values are
    %   learned inside each training fold.
    %
    %   Options:
    %       Strategy   - "mean" (default), "median" or "constant" (FillValue)
    %       FillValue  - the constant fill value (default 0)
    %       AllMissing - a variable with no calibration values: "error" (default)
    %                    or "constant" (fill it with FillValue)
    %
    %   Properties:
    %       Statistics     - fill value of each variable
    %       MissingCounts  - NaN count of each variable in the calibration data
    %       AllMissingMask - variables with no calibration values
    %   fit and transform accept Metadata=M like other steps and ignore it.
    %
    %   Example:
    %       X = magic(5);
    %       X(2, 3) = NaN;
    %       fitted = fit(patworks.preprocessing.FittedImputer(Strategy="median"), X);
    %       disp(transform(fitted, X))
    %
    %   See also patworks.modelSelection.imputedCrossValidate, patworks.Pipeline

    properties (SetAccess = private)
        Strategy = "mean"
        AllMissing = "error"
        FillValue = 0
        Statistics = []
        MissingCounts = []
        AllMissingMask = []
    end

    methods
        function obj = FittedImputer(options)
            arguments
                options.Strategy {mustBeTextScalar, mustBeMember(options.Strategy, ["mean", "median", "constant"])} = "mean"
                options.AllMissing {mustBeTextScalar, mustBeMember(options.AllMissing, ["error", "constant"])} = "error"
                options.FillValue (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = 0
            end
            obj.Strategy = string(options.Strategy);
            obj.AllMissing = string(options.AllMissing);
            obj.FillValue = double(options.FillValue);
        end

        function obj = fit(obj, X, y, options)
            %fit - Learn one replacement value per calibration variable
            arguments
                obj
                X
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = patworks.preprocessing.internal.missingMatrix(X);
            nFeatures = size(X, 2);
            obj.IsFitted = false;
            obj.NumFeaturesIn = nFeatures;
            obj.NumFeaturesOut = nFeatures;
            obj.MissingCounts = sum(isnan(X), 1);
            obj.AllMissingMask = (obj.MissingCounts == size(X, 1));

            if obj.Strategy == "constant"
                obj.Statistics = repmat(obj.FillValue, 1, nFeatures);
            else
                if any(obj.AllMissingMask) && obj.AllMissing == "error"
                    error('patworks:preprocessing:AllMissingColumn', ...
                        'An entirely missing calibration variable needs an explicit constant fallback.');
                end
                if obj.Strategy == "mean"
                    obj.Statistics = mean(X, 1, 'omitnan');
                else
                    obj.Statistics = median(X, 1, 'omitnan');
                end
                obj.Statistics(obj.AllMissingMask) = obj.FillValue;
            end
            obj.IsFitted = true;
        end

        function Y = transform(obj, X, options)
            %transform - Fill missing entries without relearning statistics
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, ~, metadata, source] = patworks.internal.unwrapData(X, [], options.Metadata);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the imputer first.');
            end
            X = patworks.preprocessing.internal.missingMatrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Input width must match the calibrated imputer.');
            end
            Y = obj.transformCore(X);
            Y = patworks.internal.wrapOutput(Y, source, metadata);
        end

        function [Y, obj] = fitTransform(obj, X, y, options)
            %fitTransform - Learn replacements and return the completed data
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            Y = obj.transform(X, Metadata=options.Metadata);
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            Y = X;
            [rows, columns] = find(isnan(Y));
            Y(sub2ind(size(Y), rows, columns)) = obj.Statistics(columns);
        end
    end
end
