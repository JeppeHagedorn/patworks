classdef MinMaxScaler < patworks.Transformer
    %MinMaxScaler - Scale each variable to a fixed range using calibration limits
    %   OBJ = patworks.preprocessing.MinMaxScaler() maps each variable linearly
    %   so that its calibration minimum and maximum become the ends of
    %   FeatureRange. Use it for non-spectral inputs to methods that expect a
    %   bounded range (neural networks, SVM); for one spectrum at a time use
    %   RangeNormalizer.
    %
    %   Options:
    %       FeatureRange - [low high] target range (default [0 1])
    %       Clip         - limit transformed values to FeatureRange (default false)
    %
    %   Properties:
    %       DataMin, DataMax, DataRange - calibration limits of each variable
    %       Scale, Offset               - transform is X .* Scale + Offset
    %       NumSamples                  - number of calibration rows
    %   inverseTransform(FITTED,Z) restores the original units.
    %
    %   Notes:
    %       New values outside the calibration range fall outside FeatureRange
    %       unless Clip=true. A constant variable is only shifted.
    %
    %   Example:
    %       X = [1 10; 2 20; 3 40];
    %       fitted = fit(patworks.preprocessing.MinMaxScaler(), X);
    %       disp(transform(fitted, [2 30; 4 50]))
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
                error('patworks:preprocessing:InvalidRange', ...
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
