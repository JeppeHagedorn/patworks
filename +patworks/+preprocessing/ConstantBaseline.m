classdef ConstantBaseline < patworks.Transformer
    %ConstantBaseline - Subtract each spectrum's mean over a flat region
    %   OBJ = patworks.preprocessing.ConstantBaseline(Start=A, End=B) subtracts
    %   from each spectrum its mean over the region from A to B (both
    %   included). Use it to remove a pure offset when a region without
    %   absorption exists; use LinearBaseline or PolynomialBaseline for sloping
    %   baselines and SNV or MSC for scatter.
    %
    %   Options:
    %       Start, End - region limits, both included (defaults: the first and
    %                    the second variable). Axis values select every
    %                    variable in [min(A,B), max(A,B)], either axis
    %                    direction; give both when they are axis values
    %       PositionUnits      - how Start and End are read: "auto" (default) axis
    %                    values when an axis is available, else 1-based
    %                    variable indices; "index" indices; "axis" axis values
    %                    (error when there is no axis)
    %       Axis       - axis values, one per variable (default none: the axis
    %                    of the data at fit, from SpectralData or a Pipeline's
    %                    metadata)
    %
    %   Properties:
    %       Indices    - variables of the fitted region
    %       FittedAxis - axis used at fit: Axis, else the data's axis when the
    %                    limits were axis values; empty otherwise
    %
    %   Notes:
    %       On SpectralData, Start and End are axis values; pass PositionUnits="index"
    %       to give variable indices. An axis value more than half a step
    %       outside the axis raises patworks:preprocessing:OutsideAxis.
    %       XAxis (option and property) is a deprecated alias of Axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       step = patworks.preprocessing.ConstantBaseline(Start=400, End=500);
    %       patworks.plot.spectra(transform(fit(step, cal), cal));
    %
    %   See also LinearBaseline, PolynomialBaseline, ReferenceBaseline

    properties (SetAccess = private)
        Start double = []
        End double = []
        PositionUnits (1,1) string = "auto"
        Axis double = []
        Indices double = []
        FittedAxis double = []
    end

    methods
        function obj = ConstantBaseline(options)
            arguments
                options.Start {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.End {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto","index","axis"])} = "auto"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite}   % deprecated alias of Axis
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.preprocessing.ConstantBaseline", []);
            if ~isempty(options.Axis) && ~isvector(options.Axis)
                error('patworks:preprocessing:InvalidAxis', 'Axis must be a vector.');
            end
            if (~isempty(options.Start) && ~isscalar(options.Start)) || ...
                    (~isempty(options.End) && ~isscalar(options.End))
                error('patworks:preprocessing:InvalidInterval', 'Start and End must be scalars.');
            end
            obj.Start = double(options.Start);
            obj.End = double(options.End);
            obj.PositionUnits = string(options.PositionUnits);
            obj.Axis = reshape(double(options.Axis), 1, []);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                obj.PositionUnits, obj.Axis, metadata, nFeatures, "patworks:preprocessing:InvalidAxis", ...
                [obj.Start(:); obj.End(:)]);
            obj.FittedAxis = coordinates;
            if useAxis
                % Inclusive value interval, either order, either axis
                % direction; an omitted limit is the first or second variable.
                startValue = obj.Start;
                if isempty(startValue)
                    startValue = coordinates(1);
                end
                endValue = obj.End;
                if isempty(endValue)
                    endValue = coordinates(min(2, nFeatures));
                end
                obj.Indices = patworks.preprocessing.internal.axisInterval( ...
                    coordinates, startValue, endValue, "patworks:preprocessing:InvalidInterval");
                return
            end
            first = resolveLimit(obj.Start, 1);
            last = resolveLimit(obj.End, 2);
            if first > last || last > nFeatures
                error('patworks:preprocessing:InvalidInterval', ...
                    'The baseline interval must be ordered and within the spectrum.');
            end
            obj.Indices = first:last;
        end

        function Y = transformCore(obj, X)
            Y = X - mean(X(:, obj.Indices), 2);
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

function index = resolveLimit(value, defaultIndex)
    % Index units; an omitted limit is a variable index.
    if isempty(value)
        index = defaultIndex;
    else
        if value < 1 || fix(value) ~= value
            error('patworks:preprocessing:InvalidInterval', ...
                'Start and End must be positive integer indices.');
        end
        index = value;
    end
end
