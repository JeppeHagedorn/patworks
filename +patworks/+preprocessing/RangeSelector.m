classdef RangeSelector < patworks.featureSelection.internal.Selector
    %RangeSelector - Keep one contiguous range of variables
    %   OBJ = patworks.preprocessing.RangeSelector(Start=A, End=B) keeps the
    %   variables from A up to, but not including, B, and drops the rest.
    %   RangeSelector() keeps the full spectrum. Use it inside a Pipeline to
    %   cut the spectrum to the useful region; use IndexSelector for several
    %   separate regions and SpectralData.window outside a pipeline.
    %
    %   Options:
    %       Start - first variable kept (default: the first variable)
    %       End   - first variable not kept (default: keep through the last
    %               variable). In index units a negative End counts from the
    %               end (End=-1 stops before the last variable) and End = p+1
    %               keeps the last one
    %       Units - how Start and End are read: "auto" (default) axis values
    %               when an axis is available, else variable indices; "index"
    %               1-based variable indices; "axis" axis values (error when
    %               there is no axis)
    %       XAxis - axis values, one per variable (default none: the axis of
    %               the data at fit, from SpectralData or a Pipeline's metadata)
    %
    %   Properties:
    %       FittedAxis - axis used at fit: XAxis, else the data's axis when the
    %                    positions were axis values; empty otherwise
    %   getSupport(FITTED) returns the kept mask (Indices=true: the indices).
    %   A SpectralData input gives a SpectralData on the kept axis values.
    %
    %   Notes:
    %       End is exclusive, as in Python slicing. Axis values map to the
    %       nearest variables, so an End beyond the axis still drops the last
    %       variable; leave End out to keep it. Code written for the old
    %       default (End=-1, dropping the last variable) now keeps it.
    %       On SpectralData, positions are axis values; pass Units="index"
    %       to give variable indices.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.RangeSelector(Start=1100, End=1700), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also IndexSelector, patworks.SpectralData, patworks.Pipeline

    properties (SetAccess = private)
        Start = []
        End = []
        Units (1,1) string = "auto"
        XAxis = []
        FittedAxis = []
    end
    methods
        function obj = RangeSelector(options)
            arguments
                options.Start {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.End {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.Units {mustBeTextScalar, mustBeMember(options.Units, ["auto","index","axis"])} = "auto"
                options.XAxis {mustBeNumeric,mustBeReal,mustBeFinite} = []
            end
            if ~isempty(options.Start) && ~isscalar(options.Start)
                error('patworks:selection:InvalidRange','Start must be scalar.');
            end
            if ~isempty(options.End) && ~isscalar(options.End)
                error('patworks:selection:InvalidRange','End must be scalar.');
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:selection:InvalidAxis','XAxis must be a vector.');
            end
            obj.Start = double(options.Start);
            obj.End = double(options.End);
            obj.Units = string(options.Units);
            obj.XAxis = reshape(double(options.XAxis),1,[]);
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
            [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                obj.Units, obj.XAxis, metadata, count, "patworks:selection:InvalidAxis", ...
                [obj.Start(:); obj.End(:)]);
            obj.FittedAxis = coordinates;
            if isempty(obj.Start)
                first = 1;
            elseif useAxis
                [~,first] = min(abs(coordinates-obj.Start));
            else
                if obj.Start < 1 || fix(obj.Start) ~= obj.Start
                    error('patworks:selection:InvalidRange', ...
                        'Start must be a positive integer index.');
                end
                first = obj.Start;
            end
            if isempty(obj.End)
                last = count+1;
            elseif useAxis
                [~,last] = min(abs(coordinates-obj.End));
            else
                if fix(obj.End) ~= obj.End
                    error('patworks:selection:InvalidRange', ...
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
    end
end
