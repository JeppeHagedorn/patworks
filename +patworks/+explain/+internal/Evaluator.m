classdef Evaluator < handle
    %Evaluator - Enforce a shared hard budget of predicted sample rows
    properties (SetAccess=private)
        Gateway
        Maximum
        PredictionRows=0
        PredictionCalls=0
    end
    methods
        function obj=Evaluator(gateway,maximum,required)
            if nargin<3, required=0; end
            if ~isnumeric(maximum) || ~isreal(maximum) || ~isscalar(maximum) || ...
                    ~isfinite(maximum) || maximum<1 || fix(maximum)~=maximum
                error('patworks:explain:Budget','MaxEvaluations is a hard positive predicted-row budget; requested work exceeds it.');
            end
            maximum=double(maximum);
            if required>maximum
                error('patworks:explain:Budget','MaxEvaluations is a hard positive predicted-row budget; requested work exceeds it.');
            end
            obj.Gateway=gateway; obj.Maximum=maximum;
        end
        function y=predict(obj,X)
            if obj.PredictionRows+size(X,1)>obj.Maximum
                error('patworks:explain:Budget','Explanation exhausted MaxEvaluations predicted rows.');
            end
            obj.PredictionRows=obj.PredictionRows+size(X,1);
            obj.PredictionCalls=obj.PredictionCalls+1;
            y=obj.Gateway.predict(X);
        end
        function value=work(obj)
            value=struct('PredictionRows',obj.PredictionRows, ...
                'PredictionCalls',obj.PredictionCalls,'MaxEvaluations',obj.Maximum,'Fits',0);
        end
    end
end
