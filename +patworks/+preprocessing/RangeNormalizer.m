classdef RangeNormalizer < patworks.Transformer
    %RangeNormalizer - Scale each spectrum to the range 0 to 1, or divide by its maximum
    %   OBJ = patworks.preprocessing.RangeNormalizer() maps each spectrum to
    %   [0, 1] using its own minimum and maximum; with UseMin=false it divides
    %   each spectrum by its maximum only. Use it to compare spectral shapes of
    %   very different intensity; one spike sets the scale, so remove spikes
    %   first (HampelFilter). MinMaxScaler scales variables instead of spectra.
    %
    %   Options:
    %       UseMin - subtract the minimum first (default true)
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.RangeNormalizer(), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also MinMaxScaler, VectorNormalizer, SNV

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
