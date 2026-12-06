classdef GaussianSmoother < patworks.Transformer
    %GaussianSmoother - Smooth spectra with a Gaussian kernel
    %   OBJ = patworks.preprocessing.GaussianSmoother(Sigma=S) replaces every
    %   point by the weighted mean of its neighbours, with Gaussian weights of
    %   standard deviation S along the axis (Nadaraya-Watson kernel
    %   smoothing). S is in axis units (e.g. nm) or in variables. Near the ends
    %   the kernel is cut and renormalized, so there is no padding. Use it for
    %   plain low-pass smoothing with an intuitive width, also on an uneven
    %   axis; SavGol keeps peak heights better at the same noise reduction.
    %
    %   Options:
    %       Sigma         - kernel standard deviation (default 2); in axis
    %                       units or variables, see PositionUnits
    %       Truncate      - kernel cut-off in standard deviations (default 4)
    %       PositionUnits - how Sigma is read: "auto" (default) axis units when
    %                       an axis is available, else variables; "index";
    %                       "axis" (error without an axis)
    %       Axis          - axis values, one per variable (default: the axis
    %                       of the data at fit); must be monotonic
    %
    %   Notes:
    %       Learns nothing from the spectra at fit; it builds a sparse kernel
    %       matrix for the calibration axis (about 2*Truncate*Sigma nonzeros
    %       per variable), applied to all spectra in one product. The
    %       smoother preserves constants exactly. The full width at half
    %       maximum is 2.355*Sigma.
    %
    %   Example:
    %       x = linspace(1000, 1100, 501);                % nm, 0.2 nm steps
    %       X = exp(-((x - 1050)/5).^2) + 0.05*randn(1, 501);
    %       step = patworks.preprocessing.GaussianSmoother(Sigma=0.8, Axis=x);
    %       plot(x, X, x, transform(fit(step, X), X))
    %
    %   See also LOWESSSmoother, MeanFilter, SavGol, WhittakerFilter

    properties (SetAccess = private)
        Sigma = 2
        Truncate = 4
        PositionUnits = "auto"
        Axis = []
        FittedAxis = []
    end

    properties (Access = private)
        Kernel_ = []
    end

    methods
        function obj = GaussianSmoother(options)
            arguments
                options.Sigma (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 2
                options.Truncate (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 4
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto", "index", "axis"])} = "auto"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            obj.Sigma = double(options.Sigma);
            obj.Truncate = double(options.Truncate);
            obj.PositionUnits = string(options.PositionUnits);
            obj.Axis = patworks.preprocessing.internal.optionalRowVector(options.Axis, 'Axis');
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            [~, coordinates] = patworks.preprocessing.internal.resolveWidth( ...
                obj.Sigma, obj.PositionUnits, obj.Axis, metadata, nFeatures);
            steps = abs(diff(coordinates));
            if ~(all(diff(coordinates) > 0) || all(diff(coordinates) < 0))
                error('patworks:preprocessing:AxisNotMonotonic', ...
                    'The axis must be strictly increasing or decreasing.');
            end
            obj.FittedAxis = coordinates;
            reach = obj.Truncate * obj.Sigma;
            if isempty(steps)
                halfWidth = 0;
            else
                halfWidth = min(nFeatures - 1, ceil(reach / min(steps)));
            end
            offsets = -halfWidth:halfWidth;
            rows = repmat((1:nFeatures).', 1, numel(offsets));
            cols = rows + offsets;
            inside = cols >= 1 & cols <= nFeatures;
            rows = rows(inside);
            cols = cols(inside);
            distance = coordinates(rows) - coordinates(cols);
            weights = exp(-0.5 * (distance(:) / obj.Sigma).^2);
            weights(abs(distance(:)) > reach) = 0;
            kernel = sparse(rows(:), cols(:), weights, nFeatures, nFeatures);
            obj.Kernel_ = spdiags(1 ./ full(sum(kernel, 2)), 0, nFeatures, nFeatures) * kernel;
        end

        function Y = transformCore(obj, X)
            Y = X * obj.Kernel_.';
        end
    end
end
