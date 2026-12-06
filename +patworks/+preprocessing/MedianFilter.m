classdef MedianFilter < patworks.Transformer
    %MedianFilter - Smooth each spectrum with a moving median
    %   OBJ = patworks.preprocessing.MedianFilter(Window=N) replaces each value
    %   by the median of the N values around it. Use it to smooth spectra with
    %   occasional spikes; HampelFilter replaces only the spikes, and SavGol or
    %   MeanFilter smooth Gaussian noise with less distortion.
    %
    %   Options:
    %       Window      - odd number of variables (default 3)
    %       PaddingMode - how the ends are extended: "nearest" (default; repeat
    %                     the end value), "constant" (zeros), "reflect" (edge
    %                     repeated), "mirror" (edge not repeated), "wrap", or
    %                     the aliases "grid-constant", "grid-mirror" (= reflect)
    %                     and "grid-wrap"
    %       NJobs       - workers over spectra: "auto" (default; a thread pool
    %                     only if Parallel Computing Toolbox is installed), a
    %                     count, or 1 = serial
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.MedianFilter(Window=7), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also HampelFilter, MeanFilter, SavGol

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
                error('patworks:preprocessing:InvalidWindowLength', ...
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
