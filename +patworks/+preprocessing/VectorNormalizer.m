classdef VectorNormalizer < patworks.Transformer
    %VectorNormalizer - Divide each spectrum by its vector norm
    %   OBJ = VectorNormalizer(LNorm=P) divides each row by its positive
    %   integer Lp vector norm (default LNorm=2).
    %
    %   See also CenteredVectorNormalizer, PeakNormalizer, RangeNormalizer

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
            rowNorm = sum(abs(X) .^ obj.LNorm, 2) .^ (1 / obj.LNorm);
            Y = X ./ rowNorm;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(rowNorm, rowNorm, 1:size(X, 2));
            end
        end
    end
end
