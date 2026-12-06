classdef IModPolyBaseline < patworks.Transformer
    %IModPolyBaseline - Remove fluorescence baselines by improved modified polyfit
    %   OBJ = patworks.preprocessing.IModPolyBaseline(Order=K) fits a degree-K
    %   polynomial to each spectrum, clips every point that lies more than one
    %   residual standard deviation above it down to the polynomial plus that
    %   deviation, leaves the first pass's peak points out of later fits, and
    %   repeats until the deviation settles (I-ModPoly, Zhao et al. 2007). The
    %   final polynomial is subtracted. Use it for the broad fluorescence
    %   background of Raman spectra; PolynomialBaseline fits once without
    %   clipping and AsLS fits a non-polynomial smooth baseline.
    %
    %   Options:
    %       Order         - polynomial degree (default 5)
    %       Tolerance     - stop when the relative change of the deviation is
    %                       below this (default 0.05, as in the paper)
    %       MaxIterations - iteration limit per spectrum (default 100)
    %
    %   [Z, BASELINE] = decompose(FITTED,X) also returns the baselines.
    %
    %   Notes:
    %       Learns nothing at fit. The polynomial runs over variable position
    %       scaled to [-1, 1]. Zhao J, Lui H, McLean DI, Zeng H (2007), Appl.
    %       Spectrosc. 61:1225-1232.
    %
    %   Example:
    %       x = linspace(-1, 1, 500);
    %       X = exp(-((x - 0.1)/0.02).^2) + 2 + x - 0.8*x.^2 + 0.01*randn(1, 500);
    %       fitted = fit(patworks.preprocessing.IModPolyBaseline(Order=3), X);
    %       plot(x, X, x, transform(fitted, X))
    %
    %   See also PolynomialBaseline, AsLS, SNIPBaseline

    properties (SetAccess = private)
        Order = 5
        Tolerance = 0.05
        MaxIterations = 100
    end

    methods
        function obj = IModPolyBaseline(options)
            arguments
                options.Order (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Order, 15)} = 5
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 0.05
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 100
            end
            obj.Order = double(options.Order);
            obj.Tolerance = double(options.Tolerance);
            obj.MaxIterations = double(options.MaxIterations);
        end

        function [Z, baseline] = decompose(obj, X)
            %decompose - Corrected spectra and the baselines removed
            X = obj.validateTransformInput(X);
            baseline = obj.baselines(X);
            Z = X - baseline;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            if size(X, 2) <= obj.Order + 1
                error('patworks:preprocessing:TooFewFeatures', ...
                    'I-ModPoly of order %d needs more than %d variables.', obj.Order, obj.Order + 1);
            end
        end

        function Y = transformCore(obj, X)
            Y = X - obj.baselines(X);
        end
    end

    methods (Access = private)
        function baseline = baselines(obj, X)
            nFeatures = size(X, 2);
            position = linspace(-1, 1, nFeatures).';
            design = position .^ (0:obj.Order);
            baseline = zeros(size(X));
            for row = 1:size(X, 1)
                baseline(row, :) = imodpoly(X(row, :).', design, obj.Tolerance, obj.MaxIterations).';
            end
        end
    end
end

function baseline = imodpoly(spectrum, design, tolerance, maxIterations)
    % Zhao et al. (2007): fit, DEV = std(residual), remove peaks in the first
    % pass, clip to fit + DEV, repeat until |DEV_i - DEV_i-1| / DEV_i < tol.
    working = spectrum;
    keep = true(size(spectrum));
    nTerms = size(design, 2);
    previous = Inf;
    coefficients = zeros(nTerms, 1);
    for iteration = 1:maxIterations
        coefficients = design(keep, :) \ working(keep);
        fitted = design(keep, :) * coefficients;
        deviation = std(working(keep) - fitted);
        if iteration == 1
            peaks = false(size(spectrum));
            peaks(keep) = working(keep) > fitted + deviation;
            if nnz(keep & ~peaks) > nTerms
                keep = keep & ~peaks;
                fitted = design(keep, :) * coefficients;
            end
        end
        working(keep) = min(working(keep), fitted + deviation);
        if deviation == 0 || abs(deviation - previous) / deviation < tolerance
            break
        end
        previous = deviation;
    end
    baseline = design * coefficients;
end
