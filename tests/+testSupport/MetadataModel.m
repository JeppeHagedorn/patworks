classdef MetadataModel
    %MetadataModel - Fitted test model whose methods declare a Metadata option
    %   OBJ = testSupport.MetadataModel(F,P) for P variables: predict and
    %   diagnostics hand the metadata M they receive to F(X,M), so a test
    %   sees which metadata arrived and can raise an error from inside.

    properties (SetAccess = private)
        Fcn
        IsFitted = true
        NumFeaturesIn
    end

    methods
        function obj = MetadataModel(fcn, numFeatures)
            arguments
                fcn (1,1) function_handle
                numFeatures (1,1) double
            end
            obj.Fcn = fcn;
            obj.NumFeaturesIn = numFeatures;
        end

        function obj = fit(obj, ~, ~, options)
            arguments
                obj
                ~
                ~
                options.Metadata (1,1) struct = struct() %#ok<INUSA>
            end
        end

        function prediction = predict(obj, X, options)
            arguments
                obj
                X
                options.Metadata (1,1) struct = struct()
            end
            prediction = obj.Fcn(X, options.Metadata);
        end

        function data = diagnostics(obj, X, y, options)
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) struct = struct()
            end
            data = struct('Value', obj.Fcn(X, options.Metadata), 'Responses', y);
        end
    end
end
