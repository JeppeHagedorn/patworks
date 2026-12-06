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
    %                  Axis, axis values, each keeping its nearest variable
    %       Axis     - axis values, one per variable (default none); not taken
    %                  from SpectralData, pass Axis=D.Axis
    %
    %   Kept variables stay in their original order; repeats count once.
    %   getSupport(FITTED) returns the kept mask (Indices=true: the indices)
    %   and inverseTransform(FITTED,Z) puts the columns back with zeros elsewhere.
    %   A SpectralData input gives a SpectralData on the kept axis values.
    %
    %   Notes:
    %       XAxis (option and property) is a deprecated alias of Axis.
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
        Axis = []
    end
    methods
        function obj = IndexSelector(options)
            arguments
                options.Features = "all"
                options.Axis {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.XAxis {mustBeNumeric,mustBeReal,mustBeFinite}   % deprecated alias of Axis
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.preprocessing.IndexSelector", []);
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
            if ~isempty(options.Axis) && ~isvector(options.Axis)
                error('patworks:preprocessing:InvalidAxis','Axis must be a vector.');
            end
            obj.Features = f;
            obj.Axis = reshape(double(options.Axis),1,[]);
        end
    end
    methods (Access=protected)
        function obj = fitCore(obj,X)
            count = size(X,2);
            mask = false(1,count);
            if isstring(obj.Features)
                mask(:) = true;
            elseif islogical(obj.Features)
                % A mask is a mask with or without Axis (read as axis values
                % it would mean 0 and 1 and select one end variable).
                if numel(obj.Features)~=count
                    error('patworks:preprocessing:InvalidFeatures','The logical mask must match the feature width.');
                end
                mask = reshape(obj.Features,1,[]);
            elseif ~isempty(obj.Axis)
                if numel(obj.Axis)~=count
                    error('patworks:preprocessing:InvalidAxis','Axis must match the original width.');
                end
                for value = reshape(double(obj.Features),1,[])
                    mask(patworks.preprocessing.internal.axisPoint( ...
                        obj.Axis,value,"Features")) = true;
                end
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
