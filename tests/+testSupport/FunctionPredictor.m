classdef FunctionPredictor
    %FunctionPredictor - Fitted test predictor whose prediction is a closed-form function of X
    %   OBJ = testSupport.FunctionPredictor(F) returns a value object whose
    %   predict(OBJ,X) is F(X), for tests that need predictions known in
    %   closed form (a linear predictor X*b + b0, a ratio, a step).

    properties (SetAccess = private)
        Fcn
        IsFitted = true
    end

    methods
        function obj = FunctionPredictor(fcn)
            arguments
                fcn (1,1) function_handle
            end
            obj.Fcn = fcn;
        end

        function prediction = predict(obj, X)
            prediction = obj.Fcn(X);
        end
    end
end
