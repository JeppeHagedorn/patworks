classdef IntervalWidthGuard < patworks.Transformer
    %IntervalWidthGuard - Enforce original coordinates before interval cutting
    properties (SetAccess=private)
        ExpectedWidth
        ExpectedAxis
        AxisUnits
    end
    methods
        function obj = IntervalWidthGuard(width,axis,units)
            arguments
                width (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}
                axis = []
                units (1,1) string = ""
            end
            obj.ExpectedWidth = width;
            obj.ExpectedAxis = axis;
            obj.AxisUnits = units;
        end
    end
    methods (Access=protected)
        function obj = fitCore(obj,X)
            if size(X,2)~=obj.ExpectedWidth
                error('patworks:modelSelection:IntervalPreprocessingWidth', ...
                    'Interval preprocessing must preserve the original variable count.');
            end
        end
        function Y = transformCore(~,X)
            Y = X;
        end
        function Y = transformWithContextCore(obj,X,metadata)
            if ~isempty(obj.ExpectedAxis) && (~all(isfield(metadata,{'XAxis','XAxisUnits'})) || ...
                    ~isequal(reshape(metadata.XAxis,1,[]),obj.ExpectedAxis) || ...
                    ~isequal(string(metadata.XAxisUnits),obj.AxisUnits))
                error('patworks:modelSelection:IntervalPreprocessingAxis', ...
                    'Physical interval selection requires preprocessing to preserve the fitted axis and units.');
            end
            Y = X;
        end
    end
end
