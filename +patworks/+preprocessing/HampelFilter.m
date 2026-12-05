classdef HampelFilter < patworks.Transformer
    %HampelFilter - Replace isolated spectral spikes with a local median
    %   OBJ = HampelFilter(Window=W, Threshold=T, MinDeviation=A)
    %   examines an odd window of W channels on each row (defaults W=7, T=3,
    %   A=0) and replaces points exceeding max(A, T * localMADSigma) from
    %   the window median. [Z, D] = despike(FITTED, X) also returns details.
    %
    %   See also MedianFilter, patworks.plotting.SpectraPlot

    properties (SetAccess = private)
        Window = 7
        Threshold = 3
        MinDeviation = 0
    end

    methods
        function obj = HampelFilter(options)
            arguments
                options.Window (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.Window, 3)} = 7
                options.Threshold (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 3
                options.MinDeviation (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative} = 0
            end
            if mod(options.Window, 2) == 0
                error('patworks:smooth:HampelWindow', 'Window must be odd.');
            end
            obj.Window = options.Window;
            obj.Threshold = options.Threshold;
            obj.MinDeviation = options.MinDeviation;
        end

        function [output, details] = despike(obj, X)
            %despike - Return corrected spectra and channel-level decisions
            X = obj.validateTransformInput(X);
            [output, details] = obj.applyFilter(X);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            if size(X, 2) < obj.Window
                error('patworks:smooth:HampelWindow', ...
                    'Window exceeds the number of channels.');
            end
        end

        function output = transformCore(obj, X)
            output = obj.applyFilter(X);
        end
    end

    methods (Access = private)
        function [output, details] = applyFilter(obj, X)
            output = X;
            % Normal-consistency factor: 1 / Phi^{-1}(0.75).
            scaleFactor = 1.482602218505602;
            localMedian = movmedian(X, obj.Window, 2, 'Endpoints', 'shrink');
            localSigma = scaleFactor * movmad(X, obj.Window, 2, 'Endpoints', 'shrink');
            replace = abs(X - localMedian) > max(obj.MinDeviation, obj.Threshold * localSigma);
            output(replace) = localMedian(replace);
            if nargout > 1
                details = struct( ...
                    'Replaced', replace, ...
                    'LocalMedian', localMedian, ...
                    'RobustSigma', localSigma);
            end
        end
    end
end
