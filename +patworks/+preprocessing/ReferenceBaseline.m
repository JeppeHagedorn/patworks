classdef ReferenceBaseline < patworks.Transformer
    %ReferenceBaseline - Subtract a reference spectrum, optionally scaled per spectrum
    %   OBJ = patworks.preprocessing.ReferenceBaseline(Reference=R) subtracts
    %   the spectrum R (a background, solvent or blank) from every spectrum.
    %   With ScaleReference=true it subtracts c*R instead, c fitted by least
    %   squares for each spectrum over a region where R dominates. Use it when
    %   a measured background must be removed; ConstantBaseline and
    %   PolynomialBaseline need no reference.
    %
    %   Options:
    %       Reference      - 1-by-p reference spectrum (default none: no change)
    %       ScaleReference - fit a factor per spectrum (default false)
    %       Start, End     - region for the factor (defaults: the first
    %                        variable through the last variable). Axis values:
    %                        every variable in [min(A,B), max(A,B)], End
    %                        included. Indices: End is exclusive, End=-1 means
    %                        through the last variable
    %       PositionUnits          - how Start and End are read: "auto" (default) axis
    %                        values when an axis is available, else 1-based
    %                        variable indices; "index" indices; "axis" axis
    %                        values (error when there is no axis)
    %       Axis           - axis values, one per variable (default none: the
    %                        axis of the data at fit, from SpectralData or a
    %                        Pipeline's metadata)
    %
    %   Properties:
    %       ScalingIndices - variables used to fit the factor
    %       ScalingAxis    - their axis values (empty without an axis)
    %       FittedAxis     - axis used at fit: Axis, else the data's axis when
    %                        the limits were axis values; empty otherwise
    %
    %   Notes:
    %       On SpectralData, Start and End are axis values; pass PositionUnits="index"
    %       to give variable indices. The axis is read only with
    %       ScaleReference=true. An axis value more than half a step outside
    %       the axis raises patworks:preprocessing:OutsideAxis (End=-1 is an
    %       axis value there, not "the last variable"). A reference that is
    %       zero up to round-off over the region raises
    %       patworks:preprocessing:ZeroReferenceNorm.
    %       XAxis (option and property) is a deprecated alias of Axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       background = cal.X(1, :);             % stand-in for a measured background
    %       step = patworks.preprocessing.ReferenceBaseline(Reference=background, ScaleReference=true, Start=1400, End=1500);
    %       patworks.plot.spectra(transform(fit(step, cal), cal));
    %
    %   See also ConstantBaseline, NonNegativeClip, PolynomialBaseline

    properties (SetAccess = private)
        Reference = []
        ScaleReference = false
        Start = []
        End = []
        PositionUnits (1,1) string = "auto"
        Axis = []
        StartIndex = []
        EndIndex = []
        ScalingIndices = []
        ScalingAxis = []
        FittedAxis = []
    end

    methods
        function obj = ReferenceBaseline(options)
            arguments
                options.Reference {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.ScaleReference (1,1) {mustBeA(options.ScaleReference, 'logical')} = false
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite}   % deprecated alias of Axis
                options.Start {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.End {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto","index","axis"])} = "auto"
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.preprocessing.ReferenceBaseline", []);
            if ~isempty(options.Reference) && ~isvector(options.Reference)
                error('patworks:preprocessing:InvalidReference', ...
                    'Reference must be a vector or empty.');
            end
            if ~isempty(options.Axis) && ~isvector(options.Axis)
                error('patworks:preprocessing:InvalidAxis', ...
                    'Axis must be a vector or empty.');
            end
            if (~isempty(options.Start) && ~isscalar(options.Start)) || ...
                    (~isempty(options.End) && ~isscalar(options.End))
                error('patworks:preprocessing:InvalidInterval', ...
                    'Start and End must be scalar indices or coordinates.');
            end
            obj.Reference = double(options.Reference(:).');
            obj.ScaleReference = options.ScaleReference;
            obj.Axis = double(options.Axis(:).');
            obj.Start = double(options.Start);
            obj.End = double(options.End);
            obj.PositionUnits = string(options.PositionUnits);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            if ~isempty(obj.Reference) && numel(obj.Reference) ~= nFeatures
                error('patworks:preprocessing:ReferenceSize', ...
                    'Reference must contain one value per spectral variable.');
            end
            obj.StartIndex = [];
            obj.EndIndex = [];
            obj.ScalingIndices = [];
            obj.ScalingAxis = [];
            obj.FittedAxis = [];

            if obj.ScaleReference
                [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                    obj.PositionUnits, obj.Axis, metadata, nFeatures, "patworks:preprocessing:InvalidAxis", ...
                    [obj.Start(:); obj.End(:)]);
                obj.FittedAxis = coordinates;
                if useAxis
                    % Inclusive value interval, either order, either axis direction.
                    obj.ScalingIndices = patworks.preprocessing.internal.axisInterval( ...
                        coordinates, obj.Start, obj.End, "patworks:preprocessing:InvalidInterval");
                    obj.StartIndex = obj.ScalingIndices(1);
                    obj.EndIndex = obj.ScalingIndices(end) + 1;
                else
                    [first, last] = resolveScalingInterval(obj.Start, obj.End, nFeatures);
                    obj.StartIndex = first;
                    obj.EndIndex = last;
                    obj.ScalingIndices = first:min(last - 1, nFeatures);
                end
                if ~isempty(coordinates)
                    obj.ScalingAxis = coordinates(obj.ScalingIndices);
                end
            end
        end

        function Y = transformCore(obj, X)
            if isempty(obj.Reference)
                Y = X;
                return
            end
            if ~obj.ScaleReference
                Y = X - obj.Reference;
                return
            end
            referenceCut = obj.Reference(obj.ScalingIndices);
            denominator = referenceCut * referenceCut.';
            % Zero up to round-off relative to the reference's own scale.
            if sqrt(denominator) <= numel(referenceCut) * eps(max(abs(obj.Reference)))
                error('patworks:preprocessing:ZeroReferenceNorm', ...
                    'Reference has zero or near-zero norm in the scaling interval.');
            end
            factors = (X(:, obj.ScalingIndices) * referenceCut.') / denominator;
            Y = X - factors * obj.Reference;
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

function [first, last] = resolveScalingInterval(startVal, endVal, nFeatures)
    % Index units. Omitted limits mean the first variable and (exclusive)
    % one past the last variable; End=-1 also means through the last.
    if isempty(startVal)
        first = 1;
    else
        if startVal < 1 || fix(startVal) ~= startVal
            error('patworks:preprocessing:InvalidInterval', ...
                'Start must be a positive integer index.');
        end
        first = startVal;
    end
    if isempty(endVal) || endVal == -1
        last = nFeatures + 1;
    else
        if fix(endVal) ~= endVal
            error('patworks:preprocessing:InvalidInterval', ...
                'End must be an integer index.');
        end
        last = endVal;
    end
    if first >= last
        error('patworks:preprocessing:InvalidInterval', ...
            'The scaling start must precede the exclusive end.');
    end
end
