classdef VastScaler < patworks.preprocessing.internal.ColumnAffine
    %VastScaler - Fit column location and scale from calibration spectra
    %   OBJ = VastScaler(Center=C, Scaling=S, DecayConstant=D) centers
    %   columns by "median" (default), "mean", or "none" and divides by
    %   "none" (default), "sample-std", "mad", "iqr", "range", "maxabs",
    %   "rms", "level", "vast", or "log-decay".
    %
    %   See also PoissonScaler, StandardScaler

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
                error('patworks:scale:InsufficientRows', ...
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
                        error('patworks:scale:NumericalRange', ...
                            'DecayConstant is too small for this feature axis.');
                    end
                otherwise
                    scale = ones(1, p);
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
