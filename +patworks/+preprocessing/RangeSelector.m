classdef RangeSelector < patworks.featureSelection.internal.Selector
    %RangeSelector - Keep a contiguous range with an exclusive end boundary
    %   OBJ = RangeSelector(Start=A, End=B, XAxis=AXIS) keeps one-based columns
    %   A:B-1 (negative B counts from the end; default Start=1, End=-1).
    %   When XAxis is supplied, Start (default 0) and End map to nearest
    %   spectral coordinates while keeping End exclusive.
    %
    %   See also IndexSelector, patworks.Pipeline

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
