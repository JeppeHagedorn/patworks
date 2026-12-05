classdef MedianFilter < patworks.Transformer
    %MedianFilter - Smooth each spectrum by a moving median
    %   OBJ = MedianFilter(Window=N, PaddingMode=M, NJobs=J) applies a
    %   rowwise moving median with odd window N >= 3 (default 3) and
    %   boundary mode "nearest" (default), "constant", "reflect", "mirror",
    %   "wrap", "grid-constant", "grid-mirror", or "grid-wrap".
    %
    %   See also MeanFilter, ModifiedSincFilter

    properties (SetAccess = private)
        Window = 3
        PaddingMode = "nearest"
        NJobs = "auto"
    end

    methods
        function obj = MedianFilter(options)
            arguments
                options.Window (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.Window, 3)} = 3
                options.PaddingMode {mustBeTextScalar, mustBeMember(options.PaddingMode, ["nearest", "constant", "reflect", "mirror", "wrap", "grid-constant", "grid-mirror", "grid-wrap"])} = "nearest"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            if mod(options.Window, 2) == 0
                error('patworks:InvalidWindowLength', ...
                    'Window must be odd for MedianFilter.');
            end
            obj.Window = double(options.Window);
            obj.PaddingMode = string(options.PaddingMode);
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            if isempty(obj.NJobs) || (isnumeric(obj.NJobs) && obj.NJobs == 1)
                Y = obj.filterRows(X);
            else
                Y = patworks.internal.parallelRows(size(X, 1), obj.NJobs, ...
                    @(first, last) obj.filterRows(X(first:last, :)));
            end
        end

        function Y = filterRows(obj, X)
            halfWindow = (obj.Window - 1) / 2;
            padded = patworks.preprocessing.internal.padRows(X, halfWindow, halfWindow, obj.PaddingMode);
            Y = movmedian(padded, [halfWindow, halfWindow], 2, 'Endpoints', 'discard');
        end
    end
end
