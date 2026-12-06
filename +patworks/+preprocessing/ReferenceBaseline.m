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
    %       Start, End     - region for the factor; End is exclusive (defaults:
    %                        the first variable through the last variable).
    %                        End=-1 also means through the last variable; axis
    %                        values map to the nearest variables
    %       Units          - how Start and End are read: "auto" (default) axis
    %                        values when an axis is available, else 1-based
    %                        variable indices; "index" indices; "axis" axis
    %                        values (error when there is no axis)
    %       XAxis          - axis values, one per variable (default none: the
    %                        axis of the data at fit, from SpectralData or a
    %                        Pipeline's metadata)
    %
    %   Properties:
    %       ScalingIndices - variables used to fit the factor
    %       ScalingAxis    - their axis values (empty without an axis)
    %       FittedAxis     - axis used at fit: XAxis, else the data's axis when
    %                        the limits were axis values; empty otherwise
    %
    %   Notes:
    %       On SpectralData, Start and End are axis values; pass Units="index"
    %       to give variable indices. The axis is read only with
    %       ScaleReference=true.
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
        Units (1,1) string = "auto"
        XAxis = []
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
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Start {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.End {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Units {mustBeTextScalar, mustBeMember(options.Units, ["auto","index","axis"])} = "auto"
            end
            if ~isempty(options.Reference) && ~isvector(options.Reference)
                error('patworks:baseline:InvalidReference', ...
                    'Reference must be a vector or empty.');
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:baseline:InvalidAxis', ...
                    'XAxis must be a vector or empty.');
            end
            if (~isempty(options.Start) && ~isscalar(options.Start)) || ...
                    (~isempty(options.End) && ~isscalar(options.End))
                error('patworks:baseline:InvalidInterval', ...
                    'Start and End must be scalar indices or coordinates.');
            end
            obj.Reference = double(options.Reference(:).');
            obj.ScaleReference = options.ScaleReference;
            obj.XAxis = double(options.XAxis(:).');
            obj.Start = double(options.Start);
            obj.End = double(options.End);
            obj.Units = string(options.Units);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            if ~isempty(obj.Reference) && numel(obj.Reference) ~= nFeatures
                error('patworks:baseline:ReferenceSize', ...
                    'Reference must contain one value per spectral variable.');
            end
            obj.StartIndex = [];
            obj.EndIndex = [];
            obj.ScalingIndices = [];
            obj.ScalingAxis = [];
            obj.FittedAxis = [];

            if obj.ScaleReference
                [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                    obj.Units, obj.XAxis, metadata, nFeatures, "patworks:baseline:InvalidAxis", ...
                    [obj.Start(:); obj.End(:)]);
                obj.FittedAxis = coordinates;
                [first, last] = resolveScalingInterval(obj.Start, obj.End, ...
                    coordinates, useAxis, nFeatures);
                obj.StartIndex = first;
                obj.EndIndex = last;
                obj.ScalingIndices = first:min(last - 1, nFeatures);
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
            if abs(denominator) <= 1e-8
                error('patworks:baseline:ZeroReferenceNorm', ...
                    'Reference has zero or near-zero norm in the scaling interval.');
            end
            factors = (X(:, obj.ScalingIndices) * referenceCut.') / denominator;
            Y = X - factors * obj.Reference;
        end
    end
end

function [first, last] = resolveScalingInterval(startVal, endVal, coordinates, useAxis, nFeatures)
    % Omitted limits mean the first variable and (exclusive) one past the
    % last variable in any units; End=-1 keeps its "through the last" meaning.
    if isempty(startVal)
        first = 1;
    elseif useAxis
        [~, first] = min(abs(coordinates - startVal));
    else
        if startVal < 1 || fix(startVal) ~= startVal
            error('patworks:baseline:InvalidInterval', ...
                'Start must be a positive integer index.');
        end
        first = startVal;
    end
    if isempty(endVal) || endVal == -1
        last = nFeatures + 1;
    elseif useAxis
        [~, last] = min(abs(coordinates - endVal));
    else
        if fix(endVal) ~= endVal
            error('patworks:baseline:InvalidInterval', ...
                'End must be an integer index.');
        end
        last = endVal;
    end
    if first >= last
        error('patworks:baseline:InvalidInterval', ...
            'The scaling start must precede the exclusive end.');
    end
end
