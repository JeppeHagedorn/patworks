classdef PeakNormalizer < patworks.Transformer
    %PeakNormalizer - Divide each spectrum by its value at one point
    %   OBJ = patworks.preprocessing.PeakNormalizer(Point=P) divides each
    %   spectrum by its own value at P, for example the top of an
    %   internal-standard peak. Use it when one peak's intensity should be
    %   constant; BandNormalizer averages over a band and is less noisy.
    %
    %   Options:
    %       Point - the point (default: the first variable); an axis value
    %               maps to the nearest variable and must lie on the axis
    %               (within half a step of its ends)
    %       PositionUnits - how Point is read: "auto" (default) an axis value when an
    %               axis is available, else a 1-based variable index; "index"
    %               a variable index; "axis" an axis value (error when there
    %               is no axis)
    %       Axis  - axis values, one per variable (default none: the axis of
    %               the data at fit, from SpectralData or a Pipeline's metadata)
    %
    %   Properties:
    %       PointIndex - the variable used
    %       FittedAxis - axis used at fit: Axis, else the data's axis when
    %                    Point was an axis value; empty otherwise
    %
    %   Notes:
    %       On SpectralData, Point is an axis value; pass PositionUnits="index" to
    %       give a variable index. An axis value outside the axis raises
    %       patworks:preprocessing:OutsideAxis (index-style code such as
    %       Point=300 on a 400-2250 nm axis is caught, not clamped).
    %       A value at Point that is zero up to round-off relative to the
    %       spectrum (|x_P| <= p*eps(max|x|)) leaves that spectrum unscaled,
    %       with warning patworks:preprocessing:ZeroPeakFactor, instead of Inf/NaN.
    %       XAxis (option and property) is a deprecated alias of Axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.PeakNormalizer(Point=1450), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also BandNormalizer, VectorNormalizer, normalizationReport

    properties (SetAccess = private)
        Point = []
        PositionUnits (1,1) string = "auto"
        Axis = []
        PointIndex = []
        FittedAxis = []
    end

    methods
        function obj = PeakNormalizer(options)
            arguments
                options.Point {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto","index","axis"])} = "auto"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite}   % deprecated alias of Axis
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.preprocessing.PeakNormalizer", []);
            if ~isempty(options.Point) && ~isscalar(options.Point)
                error('patworks:preprocessing:PointOutOfRange', 'Point must be scalar.');
            end
            if ~isempty(options.Axis) && ~isvector(options.Axis)
                error('patworks:preprocessing:AxisSize', ...
                    'Axis must be a vector or empty.');
            end
            obj.Point = double(options.Point);
            obj.PositionUnits = string(options.PositionUnits);
            obj.Axis = double(options.Axis(:).');
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                obj.PositionUnits, obj.Axis, metadata, nFeatures, "patworks:preprocessing:AxisSize", obj.Point);
            obj.FittedAxis = coordinates;
            if isempty(obj.Point)
                obj.PointIndex = 1;
            elseif useAxis
                obj.PointIndex = patworks.preprocessing.internal.axisPoint( ...
                    coordinates, obj.Point, "Point");
            else
                if obj.Point < 1 || fix(obj.Point) ~= obj.Point || obj.Point > nFeatures
                    error('patworks:preprocessing:PointOutOfRange', ...
                        'Point must be a one-based index within the spectral width.');
                end
                obj.PointIndex = obj.Point;
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            raw = X(:, obj.PointIndex);
            factor = raw;
            zero = patworks.preprocessing.internal.nearZeroFactor(factor, X);
            if any(zero) && nargout < 2
                warning('patworks:preprocessing:ZeroPeakFactor', ...
                    'The value at Point is zero for %d spectra; no scaling.', nnz(zero));
            end
            factor(zero) = 1;
            Y = X ./ factor;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(raw, factor, obj.PointIndex);
                d.Action(zero) = "use unit divisor";
                d.Reason(zero) = "zero or near-zero peak value";
            end
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        XAxis % deprecated: use Axis
    end

    methods
        function value = get.XAxis(obj)
            value = obj.Axis;
        end

        function obj = set.XAxis(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Axis = value;
        end
    end
end
