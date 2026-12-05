classdef MinMaxScaler < patworks.Transformer
    %MinMaxScaler - Scale columns using calibration minima and maxima
    %   OBJ = MinMaxScaler(FeatureRange=R, Clip=TF) maps calibration
    %   columns into R = [low, high] (default [0, 1]), optionally clipping
    %   out-of-range test samples when Clip=true.
    %
    %   See also RangeNormalizer, StandardScaler, patworks.Pipeline

    properties (SetAccess = private)
        FeatureRange = [0, 1]
        Clip = false
        DataMin = []
        DataMax = []
        DataRange = []
        Scale = []
        Offset = []
        NumSamples = 0
    end

    methods
        function obj = MinMaxScaler(options)
            arguments
                options.FeatureRange {mustBeNumeric, mustBeReal, mustBeFinite} = [0, 1]
                options.Clip (1,1) {mustBeA(options.Clip, 'logical')} = false
            end
            limits = options.FeatureRange;
            if ~isvector(limits) || numel(limits) ~= 2 || limits(1) >= limits(2)
                error('patworks:scale:InvalidRange', ...
                    'FeatureRange must contain two strictly increasing limits.');
            end
            obj.FeatureRange = double(limits(:).');
            obj.Clip = options.Clip;
        end

        function X = inverseTransform(obj, Y)
            %inverseTransform - Undo column scaling using calibration limits
            arguments
                obj (1,1) patworks.preprocessing.MinMaxScaler
                Y {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
            end
            Y = obj.validateTransformInput(Y);
            X = (Y - obj.Offset) ./ obj.Scale;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            obj.DataMin = min(X, [], 1);
            obj.DataMax = max(X, [], 1);
            obj.DataRange = obj.DataMax - obj.DataMin;
            divisors = obj.DataRange;
            divisors(divisors < 10 * eps) = 1;
            obj.Scale = diff(obj.FeatureRange) ./ divisors;
            obj.Offset = obj.FeatureRange(1) - obj.DataMin .* obj.Scale;
            obj.NumSamples = size(X, 1);
        end

        function Y = transformCore(obj, X)
            Y = X .* obj.Scale + obj.Offset;
            if obj.Clip
                Y = min(max(Y, obj.FeatureRange(1)), obj.FeatureRange(2));
            end
        end
    end
end
