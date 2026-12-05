classdef MeanCenter < patworks.preprocessing.internal.ColumnAffine
    %MeanCenter - Center each variable by its calibration mean
    %   OBJ = MeanCenter() subtracts the calibration column mean from each
    %   feature without scaling (Scale = ones(1, p)) and supports
    %   inverseTransform to restore original variable offsets.
    %
    %   See also StandardScaler, GroupCenter, ParetoScaler

    properties (SetAccess = private)
        Mean double = []
        NumSamples (1,1) double = 0
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [nSamples, nFeatures] = size(X);
            mu = mean(X, 1);
            scale = ones(1, nFeatures);
            obj.Mean = mu;
            obj.NumSamples = nSamples;
            obj = obj.setAffine(mu, scale, false(1, nFeatures));
        end

        function Y = transformCore(obj, X)
            Y = X - obj.CenterValues;
        end
    end
end
