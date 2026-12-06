classdef MeanFilter < patworks.Transformer
    %MeanFilter - Smooth each spectrum with a moving average
    %   OBJ = patworks.preprocessing.MeanFilter(Window=N) replaces each value
    %   by the mean of the N values around it. Use it for quick noise
    %   reduction; SavGol keeps peak shapes better at the same width and
    %   MedianFilter resists spikes.
    %
    %   Options:
    %       Window      - number of variables averaged (default 3); an even
    %                     window takes one more value on the left
    %       PaddingMode - how the ends are extended: "nearest" (default; repeat
    %                     the end value), "constant" (zeros), "reflect" (edge
    %                     repeated), "mirror" (edge not repeated) or "wrap"
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.MeanFilter(Window=9), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also SavGol, MedianFilter, WhittakerFilter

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
