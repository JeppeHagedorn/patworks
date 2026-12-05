classdef PredictionModel
    %PredictionModel - Supply known predictions and reject every attempted fit
    properties (SetAccess=private)
        IsFitted=true
        NumFeaturesIn
        Coef
        Offset
        Classes=[]
        Invalid=""
    end
    methods
        function obj=PredictionModel(coef,options)
            arguments
                coef
                options.Offset=0
                options.Classes=[]
                options.Invalid=""
                options.IsFitted=true
            end
            obj.Coef=coef; obj.NumFeaturesIn=size(coef,1);
            obj.Offset=options.Offset; obj.Classes=options.Classes;
            obj.Invalid=options.Invalid; obj.IsFitted=options.IsFitted;
        end
        function obj=fit(obj,varargin) %#ok<INUSD>
            error('explaintest:FitForbidden','An explanation must never fit.');
        end
        function [prediction,scores]=predict(obj,X,options)
            arguments
                obj
                X
                options.Metadata=struct()
            end
            scores=X*obj.Coef+obj.Offset;
            prediction=scores;
            if ~isempty(obj.Classes)
                [~,index]=max(scores,[],2); prediction=obj.Classes(index);
            end
            switch obj.Invalid
                case "complex", prediction=prediction+1i;
                case "infinite", prediction(:)=inf;
                case "wrongRows", prediction=prediction(1,:);
                case "text", prediction=repmat("bad",size(X,1),1);
                case "wrongScores", scores=scores(:,1);
            end
        end
    end
end
