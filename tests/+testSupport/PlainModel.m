classdef PlainModel
    %PlainModel - Fitted test model whose methods take no name-value options
    %   OBJ = testSupport.PlainModel(F,P) for P variables: predict,
    %   predictProba and diagnostics return F(X), and have no arguments
    %   block. decisionFunction takes varargin and refuses every extra
    %   input itself, as a wrapper of other code does.

    properties (SetAccess = private)
        Fcn
        IsFitted = true
        NumFeaturesIn
    end

    methods
        function obj = PlainModel(fcn, numFeatures)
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

        function probabilities = predictProba(obj, X)
            probabilities = obj.Fcn(X);
        end

        function values = decisionFunction(obj, X, varargin)
            if ~isempty(varargin)
                error('MATLAB:TooManyInputs', 'Too many input arguments.');
            end
            values = obj.Fcn(X);
        end

        function data = diagnostics(obj, X)
            data = struct('Value', obj.Fcn(X));
        end
    end
end
