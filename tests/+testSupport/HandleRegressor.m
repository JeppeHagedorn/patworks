classdef HandleRegressor < handle
    %HandleRegressor - Mutable test estimator for factory isolation checks

    properties (SetAccess = private)
        IsFitted = false
        Mean = 0
        NumFeaturesIn = 0
    end

    methods
        function obj = fit(obj,X,y,options)
            arguments
                obj
                X
                y
                options.Metadata = struct()
            end
            obj.Mean = mean(y,1);
            obj.NumFeaturesIn = size(X,2);
            obj.IsFitted = true;
        end

        function prediction = predict(obj,X,options)
            arguments
                obj
                X
                options.Metadata = struct()
            end
            prediction = repmat(obj.Mean,size(X,1),1);
        end

        function value = score(obj,X,y,options)
            arguments
                obj
                X
                y
                options.Metadata = struct()
                options.SampleWeight = []
            end
            prediction = obj.predict(X);
            value = -patworks.metrics.rmse(y,prediction, ...
                SampleWeights=options.SampleWeight,VectorAsSamples=false);
        end
    end
end
