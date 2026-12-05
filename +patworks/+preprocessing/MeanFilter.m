classdef MeanFilter < patworks.Transformer
    %MeanFilter - Smooth each spectrum by a moving arithmetic mean
    %   OBJ = MeanFilter(Window=N, PaddingMode=M) applies a rowwise moving
    %   mean with window N (default 3) and boundary mode "nearest"
    %   (default), "constant", "reflect", "mirror", or "wrap".
    %
    %   See also MedianFilter, SavGol

    properties (SetAccess = private)
        Window = 3
        PaddingMode = "nearest"
    end

    methods
        function obj = MeanFilter(options)
            arguments
                options.Window (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 3
                options.PaddingMode {mustBeTextScalar, mustBeMember(options.PaddingMode, ["nearest", "constant", "reflect", "mirror", "wrap"])} = "nearest"
            end
            obj.Window = double(options.Window);
            obj.PaddingMode = string(options.PaddingMode);
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            leftWidth = floor(obj.Window / 2);
            rightWidth = obj.Window - leftWidth - 1;
            padded = patworks.preprocessing.internal.padRows(X, leftWidth, rightWidth, obj.PaddingMode);
            Y = conv2(padded, ones(1, obj.Window) / obj.Window, 'valid');
        end
    end
end
