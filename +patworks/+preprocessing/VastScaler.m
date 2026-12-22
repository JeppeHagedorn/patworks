classdef VastScaler < patworks.preprocessing.internal.ColumnAffine
    %VastScaler - Center and scale each variable with a choice of location and spread
    %   OBJ = patworks.preprocessing.VastScaler(Center=C, Scaling=S) subtracts
    %   a calibration location from each variable and divides by a calibration
    %   spread. It covers the scalings compared by van den Berg et al. (2006,
    %   BMC Genomics), including range, level and VAST scaling. Use it to try
    %   metabolomics-style scalings or robust ones (median, MAD, IQR); for plain
    %   centering or autoscaling use MeanCenter or StandardScaler.
    %
    %   Options:
    %       Center        - "median" (default), "mean" or "none"
    %       Scaling       - divisor per variable: "none" (default), "sample-std"
    %                       (N - 1), "mad" (median absolute deviation, unscaled),
    %                       "iqr", "range", "maxabs", "rms" (root mean square),
    %                       "level" (mean), "vast" (SD times SD/mean) or
    %                       "log-decay" (exp(-t/DecayConstant), t from 0 at the
    %                       first to 1 at the last variable)
    %       DecayConstant - decay for "log-decay" (default 0.3)
    %
    %   Properties:
    %       CenterValues - subtracted locations
    %       Scale        - divisors (zero divisors become 1)
    %   inverseTransform(FITTED,Z) restores the original units.
    %
    %   Notes:
    %       Spreads come from the uncentred calibration data. "iqr" uses
    %       linear-interpolation quantiles at position 1 + (n-1)*q
    %       (Hyndman and Fan type 7, as numpy's default). "level" divides
    %       by the mean, so a variable with a negative mean changes sign;
    %       "vast" divides by SD^2/mean, likewise signed, and a variable
    %       with mean 0 gets divisor 1. Any divisor of 0 becomes 1,
    %       also the "sample-std", "iqr" or "vast" divisor of a constant
    %       variable, which is computed as about eps.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.VastScaler(Center="mean", Scaling="range"), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also StandardScaler, ParetoScaler, PoissonScaler

    properties (SetAccess = private)
        Center
        Scaling
        DecayConstant
    end

    methods
        function obj = VastScaler(options)
            arguments
                options.Center (1,1) string {mustBeMember(options.Center, ["none", "mean", "median"])} = "median"
                options.Scaling (1,1) string {mustBeMember(options.Scaling, ...
                    ["none", "sample-std", "mad", "iqr", "range", "maxabs", "rms", "level", "vast", "log-decay"])} = "none"
                options.DecayConstant (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 0.3
            end
            obj.Center = options.Center;
            obj.Scaling = options.Scaling;
            obj.DecayConstant = options.DecayConstant;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [n, p] = size(X);
            switch obj.Center
                case "mean"
                    center = mean(X, 1);
                case "median"
                    center = median(X, 1);
                otherwise
                    center = zeros(1, p);
            end
            if ismember(obj.Scaling, ["sample-std", "vast"]) && n < 2
                error('patworks:preprocessing:InsufficientRows', ...
                    'Sample dispersion needs at least two calibration rows.');
            end
            switch obj.Scaling
                case "sample-std"
                    scale = std(X, 0, 1);
                case "mad"
                    scale = median(abs(X - median(X, 1)), 1);
                case "iqr"
                    sorted = sort(X, 1);
                    scale = sampleQuantile(sorted, 0.75) - sampleQuantile(sorted, 0.25);
                case "range"
                    scale = max(X, [], 1) - min(X, [], 1);
                case "maxabs"
                    scale = max(abs(X), [], 1);
                case "rms"
                    peak = max(abs(X), [], 1);
                    safePeak = peak;
                    safePeak(peak == 0) = 1;
                    scale = peak .* sqrt(mean((X ./ safePeak).^2, 1));
                case "level"
                    scale = mean(X, 1);
                case "vast"
                    mu = mean(X, 1);
                    sigma = std(X, 0, 1);
                    scale = zeros(1, p);
                    usable = (mu ~= 0);
                    scale(usable) = sigma(usable) .* (sigma(usable) ./ mu(usable));
                case "log-decay"
                    position = (0:p-1) / max(p - 1, 1);
                    scale = exp(-position / obj.DecayConstant);
                    if any(scale == 0)
                        error('patworks:preprocessing:NumericalRange', ...
                            'DecayConstant is too small for this feature axis.');
                    end
                otherwise
                    scale = ones(1, p);
            end
            if ismember(obj.Scaling, ["sample-std", "iqr", "vast"])
                % Repeated decimals have a computed spread of about eps.
                scale(all(X == X(1, :), 1)) = 0;
            end
            obj = obj.setAffine(center, scale);
        end
    end
end

function q = sampleQuantile(sorted, probability)
    index = 1 + (size(sorted, 1) - 1) * probability;
    weight = index - floor(index);
    q = (1 - weight) * sorted(floor(index), :) + weight * sorted(ceil(index), :);
end
