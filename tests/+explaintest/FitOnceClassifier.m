classdef FitOnceClassifier
    %FitOnceClassifier - Count calibration and forbid predictive refitting
    properties (SetAccess=private)
        IsFitted=false
        NumFeaturesIn
        FitCount=0
        Classes
        Core
    end
    methods
        function obj=FitOnceClassifier(coef,classes)
            obj.Core=explaintest.PredictionModel(coef,Classes=classes);
            obj.NumFeaturesIn=size(coef,1); obj.Classes=classes;
        end
        function obj=fit(obj,varargin) %#ok<INUSD>
            if obj.IsFitted, error('explaintest:FitForbidden','No fitting during explanation.'); end
            obj.IsFitted=true; obj.FitCount=obj.FitCount+1;
        end
        function [labels,scores]=predict(obj,X,options)
            arguments
                obj
                X
                options.Metadata=struct()
            end
            [labels,scores]=obj.Core.predict(X,Metadata=options.Metadata);
        end
    end
end
