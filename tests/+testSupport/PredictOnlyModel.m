classdef PredictOnlyModel
    %PredictOnlyModel - Fitted test regressor with predict(OBJ,X) and no more
    %   OBJ = testSupport.PredictOnlyModel(F,P) for P variables predicts
    %   F(X). It takes no name-value options and has no diagnostics.

    properties (SetAccess = private)
        Fcn
        IsFitted = true
        NumFeaturesIn
    end

    methods
        function obj = PredictOnlyModel(fcn, numFeatures)
            arguments
                fcn (1,1) function_handle
                numFeatures (1,1) double
            end
            obj.Fcn = fcn;
            obj.NumFeaturesIn = numFeatures;
        end

        function obj = fit(obj, ~, ~)
        end

        function prediction = predict(obj, X)
            prediction = obj.Fcn(X);
        end
    end
end
