classdef VectorNormalizer < patworks.Transformer
    %VectorNormalizer - Divide each spectrum by its vector norm
    %   OBJ = patworks.preprocessing.VectorNormalizer(LNorm=K) divides each
    %   spectrum by its L-K norm: the Euclidean length for K = 2 (default),
    %   the sum of absolute values for K = 1. No centering. Use it when spectra
    %   differ mainly in overall intensity (amount, path length) without
    %   offsets; with offsets use SNV or CenteredVectorNormalizer, and PQN when
    %   a few bands change strongly.
    %
    %   Options:
    %       LNorm - positive integer norm order (default 2)
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.VectorNormalizer(LNorm=1), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also CenteredVectorNormalizer, SNV, PQN, PeakNormalizer

    properties (SetAccess = private)
        LNorm = 2
    end

    methods
        function obj = VectorNormalizer(options)
            arguments
                options.LNorm (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
            end
            obj.LNorm = double(options.LNorm);
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            powerSum = sum(abs(X) .^ obj.LNorm, 2);
            rowNorm = powerSum .^ (1 / obj.LNorm);
            Y = X ./ rowNorm;
            % With a high LNorm the powers of ordinary values overflow or
            % vanish (5000^100, 1e-4^100). Divide those rows by their
            % largest value first; the other rows keep the direct sum.
            retry = ~isfinite(powerSum) | powerSum < realmin;
            if any(retry)
                peak = max(abs(X(retry, :)), [], 2);
                peak(peak == 0) = 1;
                scaled = X(retry, :) ./ peak;
                scaledNorm = sum(abs(scaled) .^ obj.LNorm, 2) .^ (1 / obj.LNorm);
                Y(retry, :) = scaled ./ scaledNorm;
                rowNorm(retry) = peak .* scaledNorm;
            end
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(rowNorm, rowNorm, 1:size(X, 2));
            end
        end
    end
end
