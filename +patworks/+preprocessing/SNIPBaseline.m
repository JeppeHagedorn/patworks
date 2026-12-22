classdef SNIPBaseline < patworks.Transformer
    %SNIPBaseline - Remove baselines by iterative peak clipping (SNIP)
    %   OBJ = patworks.preprocessing.SNIPBaseline(MaxHalfWidth=W) estimates
    %   the baseline of each spectrum by repeatedly replacing every point by
    %   the smaller of itself and the mean of its two neighbours k points away,
    %   for k = 1..W (statistics-sensitive non-linear iterative peak clipping,
    %   Ryan et al. 1988; Morhac et al. 1997), and subtracts it. Peaks narrower
    %   than about 2*W are clipped away from the baseline. Use it for counting
    %   spectra (XRF, gamma, Raman, MS) with many peaks on a slowly varying
    %   background; it needs one parameter, the widest peak. AsLS and ArPLS
    %   fit a smooth baseline instead and TopHatBaseline is the morphological
    %   counterpart.
    %
    %   Options:
    %       MaxHalfWidth  - largest clipping half-width, about the half-width
    %                       of the widest peak (default 20); in axis units or
    %                       variables, see PositionUnits
    %       Decreasing    - clip with k = W down to 1 instead of 1 up to W
    %                       (default false); gives a smoother baseline
    %                       (Morhac 2009)
    %       Transform     - "none" (default) or "lls": clip in
    %                       log(log(sqrt(x+1)+1)+1) space, which flattens large
    %                       peaks of count data; needs x >= -1
    %       PositionUnits - how MaxHalfWidth is read: "auto" (default) axis
    %                       units when an axis is available, else variables;
    %                       "index" variables; "axis" axis units
    %       Axis          - axis values, one per variable (default: the axis
    %                       of the data at fit)
    %
    %   Properties:
    %       FittedHalfWidth - MaxHalfWidth in variables (rounded, at least 1)
    %   [Z, BASELINE] = decompose(FITTED,X) also returns the baselines.
    %
    %   Notes:
    %       Learns nothing from the spectra at fit; the axis only converts
    %       MaxHalfWidth to variables (median axis step). The baseline never
    %       exceeds the spectrum. Ryan CG et al. (1988), Nucl. Instrum. Meth.
    %       B 34:396-402; Morhac M et al. (1997), Nucl. Instrum. Meth. A
    %       401:113-132; Morhac M (2009), Nucl. Instrum. Meth. A 600:478-487.
    %
    %   Example:
    %       x = 1:600;
    %       peaks = exp(-((x - 200)/6).^2) + 0.6*exp(-((x - 420)/9).^2);
    %       X = peaks + 0.5 + 0.4*sin(x/150);
    %       fitted = fit(patworks.preprocessing.SNIPBaseline(MaxHalfWidth=30), X);
    %       plot(x, X, x, transform(fitted, X))
    %
    %   See also TopHatBaseline, AsLS, ArPLS, IModPolyBaseline, BEADS

    properties (SetAccess = private)
        MaxHalfWidth = 20
        Decreasing = false
        Transform = "none"
        PositionUnits = "auto"
        Axis = []
        FittedHalfWidth = []
    end

    methods
        function obj = SNIPBaseline(options)
            arguments
                options.MaxHalfWidth (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 20
                options.Decreasing (1,1) logical = false
                options.Transform {mustBeTextScalar, mustBeMember(options.Transform, ["none", "lls"])} = "none"
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto", "index", "axis"])} = "auto"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            obj.MaxHalfWidth = double(options.MaxHalfWidth);
            obj.Decreasing = options.Decreasing;
            obj.Transform = string(options.Transform);
            obj.PositionUnits = string(options.PositionUnits);
            obj.Axis = patworks.preprocessing.internal.optionalRowVector(options.Axis, 'Axis');
        end

        function [Z, baseline] = decompose(obj, X)
            %decompose - Corrected spectra and the baselines removed
            X = obj.validateTransformInput(X);
            baseline = obj.baselines(X);
            Z = X - baseline;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            points = patworks.preprocessing.internal.resolveWidth( ...
                obj.MaxHalfWidth, obj.PositionUnits, obj.Axis, metadata, nFeatures);
            obj.FittedHalfWidth = min(max(1, round(points)), max(1, floor((nFeatures - 1) / 2)));
        end

        function Y = transformCore(obj, X)
            Y = X - obj.baselines(X);
        end
    end

    methods (Access = private)
        function baseline = baselines(obj, X)
            if obj.Transform == "lls"
                if any(X < -1, 'all')
                    error('patworks:preprocessing:LLSDomain', ...
                        'Transform="lls" needs every value to be at least -1.');
                end
                v = log(log(sqrt(X + 1) + 1) + 1);
                start = v;
            else
                v = X;
            end
            nFeatures = size(X, 2);
            widths = 1:obj.FittedHalfWidth;
            if obj.Decreasing
                widths = fliplr(widths);
            end
            for k = widths
                if 2 * k >= nFeatures
                    continue
                end
                inner = k+1:nFeatures-k;
                v(:, inner) = min(v(:, inner), (v(:, inner - k) + v(:, inner + k)) / 2);
            end
            if obj.Transform == "lls"
                baseline = (exp(exp(v) - 1) - 1).^2 - 1;
                % Round-off of the inverse map must not lift the baseline above the data.
                baseline = min(baseline, X);
                % A value that was never clipped (always the two ends) is
                % its own baseline; the round trip would leave noise there.
                kept = v == start;
                baseline(kept) = X(kept);
            else
                baseline = v;
            end
        end
    end
end
