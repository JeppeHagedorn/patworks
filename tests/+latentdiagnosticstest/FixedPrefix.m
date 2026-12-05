classdef FixedPrefix < patworks.Transformer
    %FixedPrefix - Supply deterministic fitted test-only preprocessing
    properties (SetAccess=private)
        DropLast=false
    end
    methods
        function obj=FixedPrefix(width,dropLast)
            obj.IsFitted=true;obj.NumFeaturesIn=width;obj.NumFeaturesOut=width;obj.DropLast=dropLast;
        end
    end
    methods (Access=protected)
        function obj=fitCore(obj,~) %#ok<STOUT>
            error('patworks:test:UnexpectedFit','Diagnostic inspection must never fit a prefix.');
        end
        function Y=transformCore(obj,X)
            Y=X;if obj.DropLast,Y=Y(1:end-1,:);end
        end
    end
end
