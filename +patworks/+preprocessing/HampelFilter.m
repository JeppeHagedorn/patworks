classdef HampelFilter < patworks.Transformer
    %HampelFilter - Replace isolated spikes with the local median
    %   OBJ = patworks.preprocessing.HampelFilter(Window=W, Threshold=T) moves
    %   a window of W variables along each spectrum and replaces a value by the
    %   window median when it is more than T robust standard deviations
    %   (1.4826 times the median absolute deviation in the window) away from
    %   it. Use it to remove cosmic-ray spikes or single-point detector errors
    %   while leaving broad bands alone; MedianFilter smooths every point.
    %
    %   Options:
    %       Window       - odd window width in variables (default 7)
    %       Threshold    - spike limit in robust standard deviations (default 3)
    %       MinDeviation - smallest absolute deviation ever replaced (default 0);
    %                      raise it so flat, noise-free regions are not touched
    %
    %   [Z, DETAILS] = despike(FITTED, X) also returns DETAILS.Replaced (mask of
    %   replaced values), DETAILS.LocalMedian and DETAILS.RobustSigma.
    %
    %   References:
    %       Hampel, F.R. (1974). The influence curve and its role in robust
    %         estimation. J. Am. Stat. Assoc. 69, 383-393.
    %       Pearson, R.K. (2002). Outliers in process modeling and
    %         identification. IEEE Trans. Control Syst. Technol. 10, 55-63.
    %       MinDeviation is a PATworks addition, not part of the Hampel
    %       identifier.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       X = d.X;
    %       X(3, 300) = X(3, 300) + 1;            % add a spike
    %       fitted = fit(patworks.preprocessing.HampelFilter(MinDeviation=0.05), X);
    %       [Z, details] = despike(fitted, X);
    %       disp(nnz(details.Replaced))
    %
    %   See also MedianFilter, SavGol, WhittakerFilter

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
                error('patworks:preprocessing:HampelWindow', 'Window must be odd.');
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
                error('patworks:preprocessing:HampelWindow', ...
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
