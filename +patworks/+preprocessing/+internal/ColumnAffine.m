classdef (Abstract) ColumnAffine < patworks.Transformer
    %ColumnAffine - Apply and undo fixed column offsets and divisors

    properties (SetAccess = protected)
        CenterValues = []
        Scale = []
        UnitScaleMask = []
    end

    methods
        function X = inverseTransform(obj, Y)
            %inverseTransform - Restore the original variable units
            arguments
                obj (1,1) patworks.preprocessing.internal.ColumnAffine
                Y {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
            end
            Y = obj.validateTransformInput(Y);
            X = Y .* obj.Scale + obj.CenterValues;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            Y = (X - obj.CenterValues) ./ obj.Scale;
        end

        function obj = setAffine(obj, center, scale, unitMask)
            if nargin < 4
                unitMask = (scale == 0);
            end
            if any(~isfinite(center)) || any(~isfinite(scale))
                error('patworks:preprocessing:NumericalRange', ...
                    'Fitted column statistics exceed floating-point range. Rescale the input units.');
            end
            obj.CenterValues = center;
            obj.UnitScaleMask = unitMask;
            scale(unitMask) = 1;
            obj.Scale = scale;
        end
    end
end
