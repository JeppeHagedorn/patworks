classdef NorrisWilliamsDerivative < patworks.Transformer
    %NorrisWilliamsDerivative - Differentiate spectra using a smoothed gap kernel
    %   OBJ = NorrisWilliamsDerivative(Window=W, GapSize=G, Derivative=D, PaddingMode=M)
    %   convolves a W-point uniform smoother with a G-point finite-difference
    %   kernel of order D in {1, 2} (defaults W=5, G=3, D=1, PaddingMode="nearest").
    %
    %   See also SavGol, MeanFilter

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
        end
    end
end
