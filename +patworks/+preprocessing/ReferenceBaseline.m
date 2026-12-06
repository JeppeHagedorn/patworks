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
    %       Start, End     - region for the factor; End is exclusive. Variable
    %                        indices by default (Start=1, End=-1 = through the
    %                        last variable); axis values with XAxis (default
    %                        Start=0), mapped to the nearest variables
    %       XAxis          - axis values, one per variable (default none); not
    %                        taken from SpectralData, pass XAxis=D.Axis
    %
    %   Properties:
    %       ScalingIndices - variables used to fit the factor
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       background = cal.X(1, :);             % stand-in for a measured background
    %       step = patworks.preprocessing.ReferenceBaseline(Reference=background, ScaleReference=true, Start=1400, End=1500, XAxis=cal.Axis);
    %       patworks.plot.spectra(transform(fit(step, cal), cal));
    %
    %   See also ConstantBaseline, NonNegativeClip, PolynomialBaseline

    properties (SetAccess = private)
        Reference = []
        ScaleReference = false
        Start = 1
        End = -1
        XAxis = []
        StartIndex = []
        EndIndex = []
        ScalingIndices = []
        ScalingAxis = []
    end

    methods
        function obj = ReferenceBaseline(options)
            arguments
                options.Reference {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.ScaleReference (1,1) {mustBeA(options.ScaleReference, 'logical')} = false
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Start {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.End (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = -1
            end
            if ~isempty(options.Reference) && ~isvector(options.Reference)
                error('patworks:baseline:InvalidReference', ...
                    'Reference must be a vector or empty.');
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:baseline:InvalidAxis', ...
                    'XAxis must be a vector or empty.');
            end
            first = options.Start;
            if isempty(first)
                first = double(isempty(options.XAxis));
            elseif ~isscalar(first)
                error('patworks:baseline:InvalidInterval', ...
                    'Start must be a scalar index or coordinate.');
            end
            if isempty(options.XAxis)
                mustBeInteger(first);
                mustBePositive(first);
                mustBeInteger(options.End);
            end
            obj.Reference = double(options.Reference(:).');
            obj.ScaleReference = options.ScaleReference;
            obj.XAxis = double(options.XAxis(:).');
            obj.Start = double(first);
            obj.End = double(options.End);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            if ~isempty(obj.Reference) && numel(obj.Reference) ~= nFeatures
                error('patworks:baseline:ReferenceSize', ...
                    'Reference must contain one value per spectral variable.');
            end
            obj.StartIndex = [];
            obj.EndIndex = [];
            obj.ScalingIndices = [];
            obj.ScalingAxis = [];

            if obj.ScaleReference
                [first, last] = resolveScalingInterval(obj.Start, obj.End, obj.XAxis, nFeatures);
                obj.StartIndex = first;
                obj.EndIndex = last;
                obj.ScalingIndices = first:min(last - 1, nFeatures);
                if ~isempty(obj.XAxis)
                    obj.ScalingAxis = obj.XAxis(obj.ScalingIndices);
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

function [first, last] = resolveScalingInterval(startVal, endVal, axis, nFeatures)
    if isempty(axis)
        first = startVal;
        last = endVal;
    else
        if numel(axis) ~= nFeatures
            error('patworks:baseline:InvalidAxis', ...
                'XAxis must have one coordinate per spectral variable.');
        end
        [~, first] = min(abs(axis - startVal));
        [~, last] = min(abs(axis - endVal));
    end
    if endVal == -1
        last = nFeatures + 1;
    end
    if first >= last
        error('patworks:baseline:InvalidInterval', ...
            'The scaling start must precede the exclusive end.');
    end
end
