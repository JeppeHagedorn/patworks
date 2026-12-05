classdef LabelsOnlyModel
    %LabelsOnlyModel - Expose labels with no continuous explanation interface
    properties (SetAccess=private)
        IsFitted=true
        NumFeaturesIn=2
        Classes=["low";"high"]
    end
    methods
        function labels=predict(obj,X,options)
            arguments
                obj
                X
                options.Metadata=struct()
            end
            labels=repmat(obj.Classes(1),size(X,1),1);
        end
    end
end
