classdef NorrisWilliamsDerivative < patworks.Transformer
    %NorrisWilliamsDerivative - Take gap-segment derivatives of spectra (Norris-Williams)
    %   OBJ = patworks.preprocessing.NorrisWilliamsDerivative(Window=W, GapSize=G)
    %   smooths each spectrum with a W-point moving average and takes a
    %   first or second difference across a gap of G variables (Norris and
    %   Williams 1984). Use it as the classic NIR derivative; SavGol gives a
    %   polynomial derivative with comparable smoothing.
    %
    %   Options:
    %       Window      - moving-average width in variables, >= 3 (default 5)
    %       GapSize     - width of the difference kernel in variables (default 3)
    %       Derivative  - 1 (default) or 2. The second derivative needs an
    %                     odd GapSize of at least 3 (a symmetric second
    %                     difference, see Notes).
    %       PaddingMode - how the ends are extended: "nearest" (default),
    %                     "constant" (zeros), "reflect", "mirror" or "wrap"
    %
    %   Properties:
    %       Kernel - the combined smoothing and difference kernel
    %
    %   Notes:
    %       The difference kernel has GapSize taps, so its end taps are
    %       GapSize - 1 variables apart, and it is divided by GapSize (as
    %       chemotools): Derivative=1 gives the difference of the smoothed
    %       values GapSize - 1 variables apart, over GapSize; Derivative=2
    %       gives (x(i-h) - 2*x(i) + x(i+h))/GapSize with h = (GapSize-1)/2.
    %       This is a scaling convention, not a derivative per variable
    %       step: multiply a first derivative by GapSize/(GapSize - 1) for
    %       the slope per variable step. Nothing is scaled by axis units.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.NorrisWilliamsDerivative(Window=11, GapSize=5), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also SavGol, SIMCADerivative, MeanFilter

    properties (SetAccess = private)
        Window = 5
        GapSize = 3
        Derivative = 1
        PaddingMode = "nearest"
        Kernel = []
    end

    methods
        function obj = NorrisWilliamsDerivative(options)
            arguments
                options.Window (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.Window, 3)} = 5
                options.GapSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 3
                options.Derivative (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeMember(options.Derivative, [1 2])} = 1
                options.PaddingMode {mustBeTextScalar, mustBeMember(options.PaddingMode, ["nearest", "constant", "reflect", "mirror", "wrap"])} = "nearest"
            end
            obj.Window = double(options.Window);
            obj.GapSize = double(options.GapSize);
            obj.Derivative = double(options.Derivative);
            if obj.Derivative == 2 && (obj.GapSize < 3 || mod(obj.GapSize, 2) == 0)
                % x(i-g) - 2x(i) + x(i+g) needs a centre: with an even or
                % shorter gap the kernel does not remove offset and slope.
                error('patworks:preprocessing:InvalidGapSize', ...
                    'Derivative=2 needs an odd GapSize of at least 3 (a symmetric second difference).');
            end
            obj.PaddingMode = string(options.PaddingMode);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, ~)
            smoothing = ones(1, obj.Window) / obj.Window;
            difference = zeros(1, obj.GapSize);
            difference(1) = 1 / obj.GapSize;
            if obj.Derivative == 1
                difference(end) = -1 / obj.GapSize;
            else
                difference(end) = 1 / obj.GapSize;
                difference(floor((obj.GapSize - 1) / 2) + 1) = -2 / obj.GapSize;
            end
            obj.Kernel = conv(smoothing, difference, 'full');
        end

        function Y = transformCore(obj, X)
            leftWidth = floor((numel(obj.Kernel) - 1) / 2);
            rightWidth = numel(obj.Kernel) - leftWidth - 1;
            padded = patworks.preprocessing.internal.padRows(X, leftWidth, rightWidth, obj.PaddingMode);
            Y = conv2(padded, obj.Kernel, 'valid');
            [ends, constants] = patworks.preprocessing.internal.derivativeZeros( ...
                obj.Kernel, obj.PaddingMode, size(X, 2));
            Y(:, ends) = 0;
            if constants
                Y(patworks.preprocessing.internal.flatRows(X), :) = 0;
            end
        end
    end
end
