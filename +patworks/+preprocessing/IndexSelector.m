classdef IndexSelector < patworks.featureSelection.internal.Selector
    %IndexSelector - Keep chosen variables by index, mask or axis value
    %   OBJ = patworks.preprocessing.IndexSelector(Features=I) keeps the
    %   variables I and drops the rest. Use it inside a Pipeline to keep known
    %   bands or drop noisy ones; use RangeSelector for one contiguous range
    %   and SpectralData.window outside a pipeline.
    %
    %   Options:
    %       Features - 1-based indices (negative values count from the end,
    %                  -1 = last), a logical mask, or "all" (default); with
    %                  XAxis, axis values, each keeping its nearest variable
    %       XAxis    - axis values, one per variable (default none); not taken
    %                  from SpectralData, pass XAxis=D.Axis
    %
    %   Kept variables stay in their original order; repeats count once.
    %   getSupport(FITTED) returns the kept mask (Indices=true: the indices)
    %   and inverseTransform(FITTED,Z) puts the columns back with zeros elsewhere.
    %   A SpectralData input gives a SpectralData on the kept axis values.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.IndexSelector(Features=cal.Axis < 1300), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also RangeSelector, patworks.SpectralData, patworks.Pipeline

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
                    error('patworks:preprocessing:InvalidFeatures','The only selection keyword is "all".');
                end
                f = "all";
            elseif ~(isnumeric(f) || islogical(f)) || (~isempty(f) && ~isvector(f))
                error('patworks:preprocessing:InvalidFeatures','Features must be a numeric vector or logical mask.');
            else
                mustBeReal(f);
                mustBeFinite(f);
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:preprocessing:InvalidAxis','XAxis must be a vector.');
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
                    error('patworks:preprocessing:InvalidAxis','XAxis must match the original width.');
                end
                for value = reshape(double(obj.Features),1,[])
                    [~,index] = min(abs(obj.XAxis-value));
                    mask(index) = true;
                end
            elseif islogical(obj.Features)
                if numel(obj.Features)~=count
                    error('patworks:preprocessing:InvalidFeatures','The logical mask must match the feature width.');
                end
                mask = reshape(obj.Features,1,[]);
            else
                indices = double(obj.Features(:).');
                mustBeInteger(indices);
                indices(indices<0) = count+indices(indices<0)+1;
                if any(indices<1 | indices>count)
                    error('patworks:preprocessing:InvalidFeatures','Feature indices must be within the spectrum.');
                end
                mask(indices) = true;
            end
            obj = obj.setMask(mask);
        end
    end
end
