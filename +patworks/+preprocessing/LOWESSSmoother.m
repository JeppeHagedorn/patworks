classdef LOWESSSmoother < patworks.Transformer
    %LOWESSSmoother - Smooth spectra by locally weighted linear regression (LOWESS)
    %   OBJ = patworks.preprocessing.LOWESSSmoother(Span=F) replaces every
    %   point of a spectrum by the value at that point of a straight line
    %   fitted by weighted least squares to the nearest fraction F of the
    %   points, with tricube weights that fall to zero at the farthest
    %   neighbour (Cleveland 1979). RobustIterations > 0 then refits with
    %   bisquare weights that discount points far from the curve, so spikes
    %   do not pull it. Use it on an uneven axis, or with robustness iterations
    %   when spikes or outlying points must not distort the smooth;
    %   SavGol is the fixed-window, evenly spaced equivalent.
    %
    %   Options:
    %       Span             - fraction of the points in each local fit,
    %                          0 < F <= 1 (default 0.05; at least 2 points)
    %       RobustIterations - bisquare robustness iterations (default 0;
    %                          Cleveland used 2 or 3)
    %       PositionUnits    - distances along the axis: "auto" (default) the
    %                          axis when one is available, else variable index;
    %                          "index"; "axis" (error without an axis)
    %       Axis             - axis values, one per variable (default: the
    %                          axis of the data at fit); must be monotonic
    %
    %   Notes:
    %       Learns nothing from the spectra at fit; it stores the neighbour
    %       windows and the tricube weights for the calibration axis. Without
    %       robustness the smoother is linear: one sparse product for all
    %       spectra. Cleveland WS (1979), J. Am. Stat. Assoc. 74:829-836.
    %
    %   Example:
    %       x = linspace(0, 10, 300);
    %       X = sin(x) + 0.1*randn(1, 300);
    %       X(100) = 4;                                  % a spike
    %       fitted = fit(patworks.preprocessing.LOWESSSmoother(Span=0.1, RobustIterations=2), X);
    %       plot(x, X, x, transform(fitted, X))
    %
    %   See also GaussianSmoother, SavGol, PSplineSmoother, HampelFilter

    properties (SetAccess = private)
        Span = 0.05
        RobustIterations = 0
        PositionUnits = "auto"
        Axis = []
        FittedAxis = []
        NumNeighbors = []
    end

    properties (Access = private)
        Windows_ = []
        Tricube_ = []
        Smoother_ = []
    end

    methods
        function obj = LOWESSSmoother(options)
            arguments
                options.Span (1,1) {mustBeNumeric, mustBeReal, mustBePositive, mustBeLessThanOrEqual(options.Span, 1)} = 0.05
                options.RobustIterations (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative} = 0
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto", "index", "axis"])} = "auto"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            obj.Span = double(options.Span);
            obj.RobustIterations = double(options.RobustIterations);
            obj.PositionUnits = string(options.PositionUnits);
            obj.Axis = patworks.preprocessing.internal.optionalRowVector(options.Axis, 'Axis');
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            [~, coordinates] = patworks.preprocessing.internal.resolveWidth( ...
                1, obj.PositionUnits, obj.Axis, metadata, nFeatures);
            requireMonotonic(coordinates);
            obj.FittedAxis = coordinates;
            q = min(nFeatures, max(2, round(obj.Span * nFeatures)));
            obj.NumNeighbors = q;
            % Nearest q neighbours of each point form a contiguous window of
            % a monotonic axis; slide its start while that brings it closer.
            starts = zeros(nFeatures, 1);
            first = 1;
            for i = 1:nFeatures
                while first + q <= nFeatures && ...
                        abs(coordinates(i) - coordinates(first)) > abs(coordinates(first + q) - coordinates(i))
                    first = first + 1;
                end
                starts(i) = first;
            end
            windows = starts + (0:q-1);
            distance = abs(coordinates(windows) - coordinates(:));
            radius = max(distance, [], 2);
            scaled = distance ./ radius;
            scaled(radius == 0, :) = 0;
            tricube = max(1 - scaled.^3, 0).^3;
            obj.Windows_ = windows;
            obj.Tricube_ = tricube;
            coefficients = localLinearCoefficients(coordinates, windows, tricube);
            obj.Smoother_ = sparse(repmat((1:nFeatures).', 1, q), windows, coefficients, nFeatures, nFeatures);
        end

        function Y = transformCore(obj, X)
            Y = X * obj.Smoother_.';
            if obj.RobustIterations == 0
                return
            end
            windows = obj.Windows_;
            tricube = obj.Tricube_;
            coordinates = obj.FittedAxis;
            for row = 1:size(X, 1)
                spectrum = X(row, :);
                fittedRow = Y(row, :);
                for iteration = 1:obj.RobustIterations
                    residual = spectrum - fittedRow;
                    scale = 6 * median(abs(residual));
                    if scale == 0
                        break
                    end
                    robustness = max(1 - (residual / scale).^2, 0).^2;
                    weights = tricube .* robustness(windows);
                    % A window whose points all have zero robustness weight
                    % has no usable neighbour: keep the previous fit there
                    % (the local line would otherwise evaluate to exactly 0).
                    dead = sum(weights, 2) == 0;
                    coefficients = localLinearCoefficients(coordinates, windows, weights);
                    updated = sum(coefficients .* spectrum(windows), 2).';
                    updated(dead) = fittedRow(dead);
                    fittedRow = updated;
                end
                Y(row, :) = fittedRow;
            end
        end
    end
end

function coefficients = localLinearCoefficients(coordinates, windows, weights)
    % Weights l_ij such that the weighted local line at x_i is sum_j l_ij*y_j.
    x = coordinates(windows);
    total = sum(weights, 2);
    total(total == 0) = 1;
    center = sum(weights .* x, 2) ./ total;
    deviation = x - center;
    spread = sum(weights .* deviation.^2, 2);
    here = coordinates(:) - center;
    slopeTerm = zeros(size(weights));
    extent = max(abs(deviation), [], 2);
    usable = spread > (1e-10 * extent).^2 .* total;
    slopeTerm(usable, :) = here(usable) .* weights(usable, :) .* deviation(usable, :) ./ spread(usable);
    coefficients = weights ./ total + slopeTerm;
end

function requireMonotonic(coordinates)
    steps = diff(coordinates);
    if ~(all(steps > 0) || all(steps < 0))
        error('patworks:preprocessing:AxisNotMonotonic', ...
            'The axis must be strictly increasing or decreasing.');
    end
end
