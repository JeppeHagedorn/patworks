classdef CenteredVectorNormalizer < patworks.Transformer
    %CenteredVectorNormalizer - Center spectra and normalize selected energy
    %   OBJ = CenteredVectorNormalizer(Variables=I, ZeroScale=Z) subtracts
    %   each spectrum's mean over Variables I (default all) and divides by
    %   its centered Euclidean norm on I. ZeroScale is "error" or "zero".
    %
    %   See also VectorNormalizer, SubsetSNV

    properties (SetAccess = private)
        Variables = []
        ZeroScale = "error"
        Indices = []
    end

    methods
        function obj = CenteredVectorNormalizer(options)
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
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            centered = X - mean(X(:, obj.Indices), 2);
            amplitude = max(abs(centered(:, obj.Indices)), [], 2);
            flat = (amplitude == 0);
            if nargout < 2 && any(flat) && obj.ZeroScale == "error"
                error('patworks:scatter:ZeroNormalizationScale', ...
                    'Selected spectral variables have zero centered energy.');
            end
            unit = amplitude;
            unit(flat) = 1;
            scaled = centered ./ unit;
            spread = sqrt(sum(scaled(:, obj.Indices).^2, 2));
            spread(flat) = 1;
            Y = scaled ./ spread;
            Y(flat, :) = 0;
            if nargout > 1
                factor = amplitude .* spread;
                d = patworks.preprocessing.internal.normalizationDetails(factor, factor, obj.Indices);
                d.Factor1 = amplitude;
                d.Factor2 = spread;
                [Y, d] = patworks.preprocessing.internal.flatNormalization(Y, d, flat, obj.ZeroScale);
            end
        end
    end
end
