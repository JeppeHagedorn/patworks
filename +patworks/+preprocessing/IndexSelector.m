classdef IndexSelector < patworks.featureSelection.internal.Selector
    %IndexSelector - Select variables by indices, mask, or coordinates
    %   OBJ = IndexSelector(Features=I, XAxis=A) selects one-based column
    %   indices (negative from end), a logical mask, or "all". When XAxis
    %   is supplied, numeric Features map to nearest spectral coordinates.
    %
    %   See also RangeSelector, patworks.Pipeline

    properties (SetAccess = private)
        Features = "all"
        XAxis = []
    end
    methods
        function obj = IndexSelector(options)
            arguments
                options.Features = "all"
                options.XAxis {mustBeNumeric,mustBeReal,mustBeFinite} = []
            end
            f = options.Features;
            if ischar(f) || isstring(f)
                mustBeTextScalar(f);
                if string(f)~="all"
                    error('patworks:selection:InvalidFeatures','The only selection keyword is "all".');
                end
                f = "all";
            elseif ~(isnumeric(f) || islogical(f)) || (~isempty(f) && ~isvector(f))
                error('patworks:selection:InvalidFeatures','Features must be a numeric vector or logical mask.');
            else
                mustBeReal(f);
                mustBeFinite(f);
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:selection:InvalidAxis','XAxis must be a vector.');
            end
            obj.Features = f;
            obj.XAxis = reshape(double(options.XAxis),1,[]);
        end
    end
    methods (Access=protected)
        function obj = fitCore(obj,X)
            count = size(X,2);
            mask = false(1,count);
            if isstring(obj.Features)
                mask(:) = true;
            elseif ~isempty(obj.XAxis)
                if numel(obj.XAxis)~=count
                    error('patworks:selection:InvalidAxis','XAxis must match the original width.');
                end
                for value = reshape(double(obj.Features),1,[])
                    [~,index] = min(abs(obj.XAxis-value));
                    mask(index) = true;
                end
            elseif islogical(obj.Features)
                if numel(obj.Features)~=count
                    error('patworks:selection:InvalidFeatures','The logical mask must match the feature width.');
                end
                mask = reshape(obj.Features,1,[]);
            else
                indices = double(obj.Features(:).');
                mustBeInteger(indices);
                indices(indices<0) = count+indices(indices<0)+1;
                if any(indices<1 | indices>count)
                    error('patworks:selection:InvalidFeatures','Feature indices must be within the spectrum.');
                end
                mask(indices) = true;
            end
            obj = obj.setMask(mask);
        end
    end
end
