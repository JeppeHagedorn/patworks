classdef RangeSelector < patworks.featureSelection.internal.Selector
    %RangeSelector - Keep one or several axis ranges of variables
    %   OBJ = patworks.preprocessing.RangeSelector(Start=A, End=B) keeps the
    %   variables between A and B and drops the rest. RangeSelector() keeps
    %   the full spectrum. OBJ = RangeSelector(Ranges=[A1 B1; A2 B2]) keeps
    %   the variables whose axis value lies in any of the ranges. Use it
    %   inside a Pipeline to cut the spectrum to the useful regions; use
    %   IndexSelector for variables by index and SpectralData.window outside
    %   a pipeline.
    %
    %   Options:
    %       Start - first variable kept (default: the first variable)
    %       End   - end of the range (default: keep through the last
    %               variable). Axis values: End is kept (inclusive interval).
    %               Indices: End is the first variable not kept; a negative
    %               End counts from the end (End=-1 stops before the last
    %               variable) and End = p+1 keeps the last one
    %       PositionUnits - how Start and End are read: "auto" (default) axis values
    %               when an axis is available, else variable indices; "index"
    %               1-based variable indices; "axis" axis values (error when
    %               there is no axis)
    %       Ranges - K-by-2 axis values [low high] (default none): keep every
    %               variable whose axis value lies in any row's closed
    %               interval [min, max]. Always axis units; not with Start,
    %               End or PositionUnits="index"
    %       Axis  - axis values, one per variable (default none: the axis of
    %               the data at fit, from SpectralData or a Pipeline's metadata)
    %
    %   Properties:
    %       FittedAxis - axis used at fit: Axis, else the data's axis when the
    %                    positions were axis values; empty otherwise
    %   getSupport(FITTED) returns the kept mask (Indices=true: the indices).
    %   A SpectralData input gives a SpectralData on the kept axis values.
    %
    %   Notes:
    %       Axis values select every variable whose axis value lies in
    %       [min(A,B), max(A,B)], as SpectralData.window does; ascending and
    %       descending (wavenumber) axes give the same variables. A value
    %       more than half a step outside the axis raises
    %       patworks:preprocessing:OutsideAxis.
    %       Ranges: rows may overlap and come in any order; the kept
    %       variables keep their axis order. A range may reach past the
    %       axis, but every range must hold at least one variable
    %       (patworks:preprocessing:EmptyRange). Without an axis (a matrix
    %       with no Axis= and no XAxis metadata) Ranges raise
    %       patworks:preprocessing:NoAxis.
    %       Indices keep the exclusive End of Python slicing. Code written
    %       for the old default (End=-1, dropping the last variable) now
    %       keeps it. On SpectralData, positions are axis values; pass
    %       PositionUnits="index" to give variable indices.
    %       XAxis (option and property) is a deprecated alias of Axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.RangeSelector(Start=1100, End=1700), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %       bands = fit(patworks.preprocessing.RangeSelector(Ranges=[1100 1300; 1500 1700]), cal);
    %       disp(nnz(getSupport(bands)))
    %
    %   See also IndexSelector, patworks.SpectralData, patworks.Pipeline

    properties (SetAccess = private)
        Start = []
        End = []
        PositionUnits (1,1) string = "auto"
        Ranges = zeros(0, 2)
        Axis = []
        FittedAxis = []
    end
    methods
        function obj = RangeSelector(options)
            arguments
                options.Start {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.End {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto","index","axis"])} = "auto"
                options.Ranges {mustBeNumeric,mustBeReal,mustBeFinite} = zeros(0, 2)
                options.Axis {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.XAxis {mustBeNumeric,mustBeReal,mustBeFinite}   % deprecated alias of Axis
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.preprocessing.RangeSelector", []);
            if ~isempty(options.Start) && ~isscalar(options.Start)
                error('patworks:preprocessing:InvalidRange','Start must be scalar.');
            end
            if ~isempty(options.End) && ~isscalar(options.End)
                error('patworks:preprocessing:InvalidRange','End must be scalar.');
            end
            if ~isempty(options.Axis) && ~isvector(options.Axis)
                error('patworks:preprocessing:InvalidAxis','Axis must be a vector.');
            end
            ranges = double(options.Ranges);
            if ~isempty(ranges)
                if ~ismatrix(ranges) || size(ranges, 2) ~= 2
                    error('patworks:preprocessing:InvalidRange', ...
                        'Ranges must be a K-by-2 matrix of axis values [low high].');
                end
                if ~isempty(options.Start) || ~isempty(options.End)
                    error('patworks:preprocessing:InvalidRange', ...
                        'Give either Ranges or Start and End, not both.');
                end
                if string(options.PositionUnits) == "index"
                    error('patworks:preprocessing:InvalidRange', ...
                        'Ranges are axis values; PositionUnits="index" does not apply.');
                end
            else
                ranges = zeros(0, 2);
            end
            obj.Ranges = ranges;
            obj.Start = double(options.Start);
            obj.End = double(options.End);
            obj.PositionUnits = string(options.PositionUnits);
            obj.Axis = reshape(double(options.Axis),1,[]);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Keep the axis values of the kept variables
            arguments
                obj (1,1) patworks.preprocessing.RangeSelector
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            if ~isfield(metadata, 'XAxis') && ~isempty(obj.FittedAxis)
                metadata.XAxis = obj.FittedAxis;
            end
            metadata = transformMetadata@patworks.featureSelection.internal.Selector(obj, metadata);
        end
    end
    methods (Access=protected)
        function obj = fitWithContextCore(obj,X,~,metadata)
            count = size(X,2);
            if ~isempty(obj.Ranges)
                obj = obj.fitRanges(count, metadata);
                return
            end
            [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                obj.PositionUnits, obj.Axis, metadata, count, "patworks:preprocessing:InvalidAxis", ...
                [obj.Start(:); obj.End(:)]);
            obj.FittedAxis = coordinates;
            if useAxis
                kept = patworks.preprocessing.internal.axisInterval( ...
                    coordinates, obj.Start, obj.End, "patworks:preprocessing:InvalidRange");
                mask = false(1,count);
                mask(kept) = true;
                obj = obj.setMask(mask);
                return
            end
            if isempty(obj.Start)
                first = 1;
            else
                if obj.Start < 1 || fix(obj.Start) ~= obj.Start
                    error('patworks:preprocessing:InvalidRange', ...
                        'Start must be a positive integer index.');
                end
                first = obj.Start;
            end
            if isempty(obj.End)
                last = count+1;
            else
                if fix(obj.End) ~= obj.End
                    error('patworks:preprocessing:InvalidRange', ...
                        'End must be an integer index.');
                end
                last = obj.End;
                if last<0
                    last = count+last+1;
                end
            end
            mask = false(1,count);
            mask(min(max(first,1),count+1):min(max(last-1,0),count)) = true;
            obj = obj.setMask(mask);
        end

        function obj = fitRanges(obj, count, metadata)
            % Ranges are always axis values: the axis given, else the
            % data's (SpectralData or Metadata.XAxis), else NoAxis.
            coordinates = patworks.preprocessing.internal.resolvePositionAxis( ...
                "axis", obj.Axis, metadata, count, "patworks:preprocessing:InvalidAxis");
            obj.FittedAxis = coordinates;
            mask = false(1, count);
            for k = 1:size(obj.Ranges, 1)
                bottom = min(obj.Ranges(k, :));
                top = max(obj.Ranges(k, :));
                % Allow the round-off of a limit typed from a printed axis value.
                slack = 4*eps(max(abs([bottom top])));
                inside = coordinates >= bottom - slack & coordinates <= top + slack;
                if ~any(inside)
                    error('patworks:preprocessing:EmptyRange', ...
                        'Range %d [%g %g] holds no axis value (the axis runs from %g to %g).', ...
                        k, bottom, top, min(coordinates), max(coordinates));
                end
                mask = mask | inside;
            end
            obj = obj.setMask(mask);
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
