classdef RangeNormalizer < patworks.Transformer
    %RangeNormalizer - Normalize each spectrum by its own range or maximum
    %   OBJ = RangeNormalizer(UseMin=TF) scales each row to [0, 1] when TF is
    %   true (default), or divides each row by its maximum when TF is false.
    %
    %   See also MinMaxScaler, VectorNormalizer, StandardScaler

    properties (SetAccess = private)
        UseMin (1,1) logical = true
    end

    methods
        function obj = RangeNormalizer(options)
            arguments
                options.UseMin (1,1) {mustBeA(options.UseMin, 'logical')} = true
            end
            obj.UseMin = options.UseMin;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            factor = max(X, [], 2);
            if obj.UseMin
                offset = min(X, [], 2);
                factor = factor - offset;
                X = X - offset;
            end
            Y = X ./ factor;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(factor, factor, 1:size(X, 2));
            end
        end
    end
end
