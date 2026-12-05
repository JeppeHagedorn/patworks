classdef ContextStep < patworks.Transformer
    properties (SetAccess=private)
        Offset = 0
    end
    methods
        function metadata = transformMetadata(~,metadata)
            metadata.Offset = metadata.Offset+10;
        end
        function Y = predict(obj,X,options)
            arguments
                obj
                X
                options.Metadata = struct()
            end
            Y = obj.transform(X,Metadata=options.Metadata);
        end
    end
    methods (Access=protected)
        function obj = fitWithContextCore(obj,~,y,metadata)
            obj.Offset = mean(y)+metadata.Offset;
        end
        function Y = transformCore(obj,X)
            Y = X+obj.Offset;
        end
    end
end
