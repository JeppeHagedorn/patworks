classdef RangeSelector < patworks.featureSelection.internal.Selector
    %RangeSelector - Keep one contiguous range of variables
    %   OBJ = patworks.preprocessing.RangeSelector(Start=A, End=B) keeps the
    %   variables from A up to, but not including, B, and drops the rest. Use
    %   it inside a Pipeline to cut the spectrum to the useful region; use
    %   IndexSelector for several separate regions and SpectralData.window
    %   outside a pipeline.
    %
    %   Options:
    %       Start - first variable kept: 1-based index (default 1), or an axis
    %               value when XAxis is given (default 0)
    %       End   - first variable not kept: index (negative counts from the
    %               end; default -1 stops before the last variable), or an axis
    %               value when XAxis is given. To keep the last variable, give
    %               End = p + 1
    %       XAxis - axis values, one per variable (default none); not taken from
    %               SpectralData, pass XAxis=D.Axis. Give both Start and End
    %               with it; values map to the nearest variables
    %
    %   getSupport(FITTED) returns the kept mask (Indices=true: the indices).
    %   A SpectralData input gives a SpectralData on the kept axis values.
    %
    %   Notes:
    %       End is exclusive, as in Python slicing: the default End=-1 drops
    %       the last variable.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.RangeSelector(Start=1100, End=1700, XAxis=cal.Axis), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also IndexSelector, patworks.SpectralData, patworks.Pipeline

    properties (SetAccess = private)
        Start = 1
        End = -1
        XAxis = []
    end
    methods
        function obj = RangeSelector(options)
            arguments
                options.Start {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.End (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = -1
                options.XAxis {mustBeNumeric,mustBeReal,mustBeFinite} = []
            end
            first = options.Start;
            if isempty(first)
                if isempty(options.XAxis)
                    first = 1;
                else
                    first = 0;
                end
            elseif ~isscalar(first)
                error('patworks:selection:InvalidRange','Start must be scalar.');
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:selection:InvalidAxis','XAxis must be a vector.');
            end
            if isempty(options.XAxis)
                mustBeInteger(first);
                mustBePositive(first);
                mustBeInteger(options.End);
            end
            obj.Start = double(first);
            obj.End = double(options.End);
            obj.XAxis = reshape(double(options.XAxis),1,[]);
        end
    end
    methods (Access=protected)
        function obj = fitCore(obj,X)
            count = size(X,2);
            if isempty(obj.XAxis)
                first = obj.Start;
                last = obj.End;
                if last<0
                    last = count+last+1;
                end
            else
                if numel(obj.XAxis)~=count
                    error('patworks:selection:InvalidAxis','XAxis must match the original width.');
                end
                [~,first] = min(abs(obj.XAxis-obj.Start));
                [~,last] = min(abs(obj.XAxis-obj.End));
            end
            mask = false(1,count);
            mask(min(max(first,1),count+1):min(max(last-1,0),count)) = true;
            obj = obj.setMask(mask);
        end
    end
end
