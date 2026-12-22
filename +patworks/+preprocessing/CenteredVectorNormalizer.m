classdef CenteredVectorNormalizer < patworks.Transformer
    %CenteredVectorNormalizer - Center each spectrum and scale it to unit length
    %   OBJ = patworks.preprocessing.CenteredVectorNormalizer() subtracts each
    %   spectrum's mean and divides the result by its Euclidean norm, both over
    %   the selected variables. On all variables this equals SNV divided by
    %   sqrt(p), p = number of variables. Use it when you need centered spectra
    %   of unit length (for example for correlation-like similarity); SNV is
    %   the usual choice for scatter correction.
    %
    %   Options:
    %       Variables - indices or logical mask of the variables used for the
    %                   mean and the norm (default all); every variable is scaled
    %       ZeroScale - flat spectrum (zero norm): "error" (default) or "zero"
    %                   (returns zeros)
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.CenteredVectorNormalizer(Variables=1:400), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also VectorNormalizer, SNV, SubsetSNV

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
            flat = patworks.preprocessing.internal.flatRows(X(:, obj.Indices));
            amplitude(flat) = 0;
            if nargout < 2 && any(flat) && obj.ZeroScale == "error"
                error('patworks:preprocessing:ZeroNormalizationScale', ...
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
