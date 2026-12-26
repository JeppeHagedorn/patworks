classdef SavGol < patworks.Transformer
    %SavGol - Smooth or differentiate spectra with Savitzky-Golay filters
    %   OBJ = patworks.preprocessing.SavGol(Window=N, PolyOrder=P, Derivative=D)
    %   fits a degree-P polynomial to each window of N variables and returns
    %   its value (D = 0, smoothing) or its D-th derivative at the centre
    %   (Savitzky and Golay 1964). Use it for the usual first or second
    %   derivative of NIR spectra, which removes offsets (D = 1) and linear
    %   baselines (D = 2); ModifiedSincFilter smooths with fewer artefacts and
    %   NorrisWilliamsDerivative is the gap-segment alternative.
    %
    %   Options:
    %       Window      - window width in variables, >= 3 (default 3); odd when
    %                     Derivative = 0
    %       PolyOrder   - polynomial degree, less than Window (default 1);
    %                     see Notes for very high orders
    %       Derivative  - derivative order (default 0 = smoothing); above
    %                     PolyOrder the output is all zeros
    %       PaddingMode - how the ends are handled: "nearest" (default),
    %                     "mirror", "constant" (zeros), "wrap", or "interp"
    %                     (fit the polynomial to the first and last window)
    %       Dimension   - 2 (default) filters along each spectrum; 1 filters
    %                     each variable across samples
    %
    %   Notes:
    %       Derivatives are per variable step, not per axis unit; divide by
    %       the axis step to the power D for axis units. An even window with a
    %       derivative is centred half a step to the right.
    %       With PaddingMode="interp", data shorter than Window are smoothed
    %       (Derivative = 0) with "nearest" padding instead; a derivative
    %       then raises patworks:preprocessing:WindowTooLong.
    %       The polynomial is fitted on offsets scaled to [-1, 1], so long
    %       windows keep full accuracy. A PolyOrder that double precision
    %       cannot fit on the window (some orders above 22) raises
    %       patworks:preprocessing:InvalidPolynomialOrder.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also NorrisWilliamsDerivative, SIMCADerivative, ModifiedSincFilter, WhittakerFilter

    properties (SetAccess = private)
        Window = 3
        PolyOrder = 1
        Derivative = 0
        PaddingMode = "nearest"
        Dimension = 2
    end

    methods
        function obj = SavGol(options)
            arguments
                options.Window (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.Window, 3)} = 3
                options.PolyOrder (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 1
                options.Derivative (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 0
                options.PaddingMode {mustBeTextScalar, mustBeMember(options.PaddingMode, ["nearest", "mirror", "constant", "wrap", "interp"])} = "nearest"
                options.Dimension (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeMember(options.Dimension, [1 2])} = 2
            end
            if options.Derivative == 0 && mod(options.Window, 2) == 0
                error('patworks:preprocessing:InvalidWindowLength', ...
                    'Window must be odd when Derivative is 0.');
            end
            if options.PolyOrder >= options.Window
                error('patworks:preprocessing:InvalidPolynomialOrder', ...
                    'PolyOrder must be less than Window.');
            end
            if options.Derivative <= options.PolyOrder
                % Raises InvalidPolynomialOrder here rather than at the first
                % transform. A higher derivative is zero and needs no fit.
                patworks.preprocessing.internal.savitzkyGolayDesign( ...
                    double(options.Window), double(options.PolyOrder));
            end
            obj.Window = double(options.Window);
            obj.PolyOrder = double(options.PolyOrder);
            obj.Derivative = double(options.Derivative);
            obj.PaddingMode = string(options.PaddingMode);
            obj.Dimension = double(options.Dimension);
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            if obj.Dimension == 1
                X = X.';
            end
            % Smoothing only: a spectrum shorter than Window in "interp"
            % mode falls back to "nearest" padding (derivatives raise
            % WindowTooLong), and the smoothing coefficients, which sum to
            % 1, are renormalised to remove round-off.
            shortInterp = (obj.Derivative == 0);
            Y = patworks.preprocessing.internal.savitzkyGolayCore( ...
                X, obj.Window, obj.PolyOrder, obj.Derivative, obj.PaddingMode, shortInterp);
            if obj.Dimension == 1
                Y = Y.';
            end
        end
    end
end
