classdef BadPredictor
    %BadPredictor - Emit controlled invalid regression outputs for tests
    properties (SetAccess=private)
        Mode = "complex"
        FailureThreshold = -inf
        IsFitted = false
        NumFeaturesIn = 0
        NumResponses = 0
    end
    methods
        function obj = BadPredictor(options)
            arguments
                options.Mode {mustBeTextScalar} = "complex"
                options.FailureThreshold (1,1) {mustBeNumeric,mustBeReal} = -inf
            end
            obj.Mode = string(options.Mode);
            obj.FailureThreshold = options.FailureThreshold;
        end
        function obj = fit(obj,X,y,options)
            arguments
                obj
                X
                y
                options.Metadata = struct()
            end
            obj.NumFeaturesIn = size(X,2);
            obj.NumResponses = size(y,2);
            obj.IsFitted = true;
        end
        function prediction = predict(obj,X,options)
            arguments
                obj
                X
                options.Metadata = struct()
            end
            n = size(X,1);
            q = obj.NumResponses;
            prediction = zeros(n,q);
            if ~any(X(:)>obj.FailureThreshold), return; end
            switch obj.Mode
                case "complex"
                    prediction = ones(n,q)+1i;
                case "text"
                    prediction = repmat("invalid",n,q);
                case "logical"
                    prediction = false(n,q);
                case "rows"
                    prediction = zeros(n+1,q);
                case "targets"
                    prediction = zeros(n,q+1);
                case "pages"
                    prediction = zeros(n,q,2);
                case "nan"
                    prediction = nan(n,q);
                case "inf"
                    prediction = inf(n,q);
                case "overflow"
                    prediction = X*ones(size(X,2),q);
                case "uint8"
                    prediction = ones(n,q,'uint8');
                case "single"
                    prediction = ones(n,q,'single');
                otherwise
                    error('conformaltest:UnknownMode','Unknown fixture mode.');
            end
        end
        function value = score(~,~,~)
            value = 0;
        end
    end
end
