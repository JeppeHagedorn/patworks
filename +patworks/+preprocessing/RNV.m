classdef RNV < patworks.Transformer
    %RNV - Center and scale each spectrum using its lower percentile values
    %   OBJ = patworks.preprocessing.RNV(Percentile=P) subtracts each
    %   spectrum's Pth percentile and divides by the standard deviation of the
    %   values at or below that percentile (robust normal variate, Guo et al.
    %   1999). Large peaks therefore do not drive the scaling. Use it instead
    %   of SNV when a few strong bands vary between samples and dominate SNV's
    %   standard deviation.
    %
    %   Options:
    %       Percentile - percentile of each spectrum used as its level, 0 to 100
    %                    (default 25)
    %       Epsilon    - added to the spread to avoid division by zero (default 1e-10)
    %       NJobs      - workers over spectra: "auto" (default; a thread pool
    %                    only if Parallel Computing Toolbox is installed), a
    %                    count, or 1 = serial
    %
    %   Notes:
    %       The percentile interpolates linearly between sorted values at
    %       position 1 + (p-1)*Percentile/100 (Hyndman and Fan type 7, as
    %       numpy's default; MATLAB's prctile uses another definition). The
    %       spread is the population standard deviation (divide by the
    %       count) of the values at or below it, about their own mean;
    %       the spectrum itself is centred on the percentile. Epsilon is
    %       always added to the spread; a zero spread also gives a warning.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.RNV(), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also SNV, SubsetSNV, VSN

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
                warning('patworks:preprocessing:ZeroRobustSpread', ...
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
