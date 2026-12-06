classdef TopHatBaseline < patworks.Transformer
    %TopHatBaseline - Remove baselines by morphological opening (top-hat filter)
    %   OBJ = patworks.preprocessing.TopHatBaseline(HalfWidth=W) estimates the
    %   baseline of each spectrum as its morphological opening with a flat
    %   window of 2*W+1 variables, a moving minimum (erosion) followed by a
    %   moving maximum (dilation), and subtracts it (white top-hat transform).
    %   Any peak narrower than the window is cut off the baseline; broader
    %   structure stays in it. SmoothBaseline=true adds the moving-average
    %   step of the rolling-ball method (Kneen and Annegarn 1996). Use it for
    %   a fast, parameter-light baseline under narrow peaks; SNIPBaseline
    %   follows curved baselines more closely between peaks.
    %
    %   Options:
    %       HalfWidth      - half-width of the window, larger than the
    %                        half-width of the widest peak (default 25); in
    %                        axis units or variables, see PositionUnits
    %       SmoothBaseline - smooth the opening with a moving mean over the
    %                        same window (default false); the smoothed baseline
    %                        may rise slightly above the spectrum
    %       PositionUnits  - how HalfWidth is read: "auto" (default) axis units
    %                        when an axis is available, else variables;
    %                        "index"; "axis"
    %       Axis           - axis values, one per variable (default: the axis
    %                        of the data at fit)
    %
    %   Properties:
    %       FittedHalfWidth - HalfWidth in variables (rounded, at least 1)
    %   [Z, BASELINE] = decompose(FITTED,X) also returns the baselines.
    %
    %   Notes:
    %       Learns nothing from the spectra at fit; the axis only converts
    %       HalfWidth to variables. Without smoothing the baseline never
    %       exceeds the spectrum, and a baseline that is linear over each
    %       window is removed exactly away from the ends. Uses movmin and
    %       movmax (base MATLAB). Kneen MA, Annegarn HJ (1996), Nucl. Instrum.
    %       Meth. B 109:209-213; Soille P (2003), Morphological Image Analysis.
    %
    %   Example:
    %       x = 1:600;
    %       X = exp(-((x - 200)/6).^2) + 0.6*exp(-((x - 420)/9).^2) + 0.002*x;
    %       fitted = fit(patworks.preprocessing.TopHatBaseline(HalfWidth=40), X);
    %       plot(x, X, x, transform(fitted, X))
    %
    %   See also SNIPBaseline, RubberbandBaseline, AsLS

    properties (SetAccess = private)
        HalfWidth = 25
        SmoothBaseline = false
        PositionUnits = "auto"
        Axis = []
        FittedHalfWidth = []
    end

    methods
        function obj = TopHatBaseline(options)
            arguments
                options.HalfWidth (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 25
                options.SmoothBaseline (1,1) logical = false
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto", "index", "axis"])} = "auto"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            obj.HalfWidth = double(options.HalfWidth);
            obj.SmoothBaseline = options.SmoothBaseline;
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
            points = patworks.preprocessing.internal.resolveWidth( ...
                obj.HalfWidth, obj.PositionUnits, obj.Axis, metadata, size(X, 2));
            obj.FittedHalfWidth = max(1, round(points));
        end

        function Y = transformCore(obj, X)
            Y = X - obj.baselines(X);
        end
    end

    methods (Access = private)
        function baseline = baselines(obj, X)
            span = [obj.FittedHalfWidth obj.FittedHalfWidth];
            eroded = movmin(X, span, 2);
            baseline = movmax(eroded, span, 2);
            if obj.SmoothBaseline
                baseline = movmean(baseline, span, 2);
            end
        end
    end
end
