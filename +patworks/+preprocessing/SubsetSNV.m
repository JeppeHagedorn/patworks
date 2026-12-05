classdef SubsetSNV < patworks.Transformer
    %SubsetSNV - Normalize using selected-variable moments
    %   OBJ = SubsetSNV(Variables=I, ZeroScale=Z) centers each spectrum by
    %   the mean over Variables I (default all) and divides by its sample
    %   standard deviation over I. ZeroScale is "error" or "zero".
    %
    %   See also SNV, VSN

    properties (SetAccess = private)
        Variables = []
        ZeroScale = "error"
        Indices = []
    end

    methods
        function obj = SubsetSNV(options)
            arguments
                options.Variables = []
                options.ZeroScale {mustBeTextScalar, mustBeMember(options.ZeroScale, ["error", "zero"])} = "error"
            end
            obj.Variables = options.Variables;
            obj.ZeroScale = string(options.ZeroScale);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            obj.Indices = patworks.preprocessing.internal.normalizationVariables( ...
                obj.Variables, size(X, 2));
            if numel(obj.Indices) < 2
                error('patworks:scatter:NormalizationVariables', ...
                    'Sample deviation requires at least two selected variables.');
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            [spread, location] = std(X(:, obj.Indices), 0, 2);
            flat = spread == 0;
            if nargout < 2 && any(flat) && obj.ZeroScale == "error"
                error('patworks:scatter:ZeroNormalizationScale', ...
                    'Selected spectral variables have zero spread.');
            end
            divisor = spread;
            divisor(flat) = 1;
            Y = (X - location) ./ divisor;
            Y(flat, :) = 0;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(spread, divisor, obj.Indices);
                [Y, d] = patworks.preprocessing.internal.flatNormalization(Y, d, flat, obj.ZeroScale);
            end
        end
    end
end
