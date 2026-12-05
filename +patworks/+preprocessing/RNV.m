classdef RNV < patworks.Transformer
    %RNV - Normalize using a percentile and lower-tail spread
    %   OBJ = RNV(Percentile=P, Epsilon=E, NJobs=J) centers each spectrum
    %   by its Pth percentile (default P=25) and divides by lower-tail
    %   population standard deviation plus E (default E=1e-10).
    %
    %   See also SNV, VectorNormalizer

    properties (SetAccess = private)
        Percentile = 25
        Epsilon = 1e-10
        NJobs = "auto"
    end

    methods
        function obj = RNV(options)
            arguments
                options.Percentile (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThanOrEqual(options.Percentile, 0), mustBeLessThanOrEqual(options.Percentile, 100)} = 25
                options.Epsilon (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e-10
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.Percentile = double(options.Percentile);
            obj.Epsilon = double(options.Epsilon);
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            [Y, zeroSpread] = patworks.internal.parallelRows( ...
                size(X, 1), obj.NJobs, @(first, last) obj.normalizeBlock(X(first:last, :)));
            if any(zeroSpread)
                warning('patworks:scatter:ZeroRobustSpread', ...
                    'The lower-tail spread is zero in RNV; epsilon is added.');
            end
        end
    end

    methods (Access = private)
        function [Y, zeroSpread, d] = normalizeBlock(obj, X)
            ordered = sort(X, 2);
            position = 1 + (size(X, 2) - 1) * obj.Percentile / 100;
            left = floor(position);
            right = ceil(position);
            fraction = position - left;
            difference = ordered(:, right) - ordered(:, left);
            if fraction < 0.5
                cutoff = ordered(:, left) + fraction * difference;
            else
                cutoff = ordered(:, right) - (1 - fraction) * difference;
            end
            selected = X <= cutoff;
            count = sum(selected, 2);
            center = sum(X .* selected, 2) ./ count;
            residual = (X - center) .* selected;
            spread = sqrt(sum(residual.^2, 2) ./ count);
            zeroSpread = any(spread == 0);
            divisor = spread + obj.Epsilon;
            Y = (X - cutoff) ./ divisor;
            if nargout > 2
                d = patworks.preprocessing.internal.normalizationDetails(spread, divisor, selected);
                d.Reason(spread == 0) = "zero lower-tail spread";
            end
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            [Y, ~, d] = obj.normalizeBlock(X);
        end
    end
end
