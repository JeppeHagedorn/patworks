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
    %                    the second variable); axis values map to the nearest
    %                    variables. Give both when they are axis values
    %       Units      - how Start and End are read: "auto" (default) axis
    %                    values when an axis is available, else 1-based
    %                    variable indices; "index" indices; "axis" axis values
    %                    (error when there is no axis)
    %       XAxis      - axis values, one per variable (default none: the axis
    %                    of the data at fit, from SpectralData or a Pipeline's
    %                    metadata)
    %
    %   Properties:
    %       Indices    - variables of the fitted region
    %       FittedAxis - axis used at fit: XAxis, else the data's axis when the
    %                    limits were axis values; empty otherwise
    %
    %   Notes:
    %       On SpectralData, Start and End are axis values; pass Units="index"
    %       to give variable indices.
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
        Units (1,1) string = "auto"
        XAxis double = []
        Indices double = []
        FittedAxis double = []
    end

    methods
        function obj = ConstantBaseline(options)
            arguments
                options.Start {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.End {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Units {mustBeTextScalar, mustBeMember(options.Units, ["auto","index","axis"])} = "auto"
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:baseline:InvalidAxis', 'XAxis must be a vector.');
            end
            if (~isempty(options.Start) && ~isscalar(options.Start)) || ...
                    (~isempty(options.End) && ~isscalar(options.End))
                error('patworks:baseline:InvalidInterval', 'Start and End must be scalars.');
            end
            obj.Start = double(options.Start);
            obj.End = double(options.End);
            obj.Units = string(options.Units);
            obj.XAxis = reshape(double(options.XAxis), 1, []);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                obj.Units, obj.XAxis, metadata, nFeatures, "patworks:baseline:InvalidAxis", ...
                [obj.Start(:); obj.End(:)]);
            obj.FittedAxis = coordinates;
            first = resolveLimit(obj.Start, 1, coordinates, useAxis);
            last = resolveLimit(obj.End, 2, coordinates, useAxis);
            if first > last || last > nFeatures
                error('patworks:baseline:InvalidInterval', ...
                    'The baseline interval must be ordered and within the spectrum.');
            end
            obj.Indices = first:last;
        end

        function Y = transformCore(obj, X)
            Y = X - mean(X(:, obj.Indices), 2);
        end
    end
end

function index = resolveLimit(value, defaultIndex, coordinates, useAxis)
    % An omitted limit is a variable index in any units, never an axis value.
    if isempty(value)
        index = defaultIndex;
    elseif useAxis
        [~, index] = min(abs(coordinates - value));
    else
        if value < 1 || fix(value) ~= value
            error('patworks:baseline:InvalidInterval', ...
                'Start and End must be positive integer indices.');
        end
        index = value;
    end
end
