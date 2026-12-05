classdef SavGol < patworks.Transformer
    %SavGol - Smooth or differentiate spectra with Savitzky-Golay polynomials
    %   OBJ = SavGol(Window=N, PolyOrder=P, Derivative=D, PaddingMode=M, Axis=A)
    %   applies local degree-P polynomial smoothing (D=0, default, requiring odd
    %   Window N >= 3) or order-D differentiation (D >= 1, even or odd Window)
    %   along dimension A (default 2) with PaddingMode "nearest" (default),
    %   "mirror", "constant", "wrap", or "interp".
    %
    %   See also WhittakerFilter, NorrisWilliamsDerivative, SIMCADerivative

    properties (SetAccess = private)
        Window = 3
        PolyOrder = 1
        Derivative = 0
        PaddingMode = "nearest"
        Axis = 2
    end

    methods
        function obj = SavGol(options)
            arguments
                options.Window (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.Window, 3)} = 3
                options.PolyOrder (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 1
                options.Derivative (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 0
                options.PaddingMode {mustBeTextScalar, mustBeMember(options.PaddingMode, ["nearest", "mirror", "constant", "wrap", "interp"])} = "nearest"
                options.Axis (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeMember(options.Axis, [1 2])} = 2
            end
            if options.Derivative == 0 && mod(options.Window, 2) == 0
                error('patworks:InvalidWindowLength', ...
                    'Window must be odd when Derivative is 0.');
            end
            if options.PolyOrder >= options.Window
                error('patworks:InvalidPolynomialOrder', ...
                    'PolyOrder must be less than Window.');
            end
            obj.Window = double(options.Window);
            obj.PolyOrder = double(options.PolyOrder);
            obj.Derivative = double(options.Derivative);
            obj.PaddingMode = string(options.PaddingMode);
            obj.Axis = double(options.Axis);
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            if obj.Axis == 1
                X = X.';
            end
            shortInterp = (obj.Derivative == 0);
            Y = patworks.preprocessing.internal.savitzkyGolayCore( ...
                X, obj.Window, obj.PolyOrder, obj.Derivative, obj.PaddingMode, shortInterp);
            if obj.Axis == 1
                Y = Y.';
            end
        end
    end
end
