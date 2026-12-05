classdef MetadataFunctionTransformer < patworks.Transformer
    %MetadataFunctionTransformer - Apply a function with selected metadata
    %   OBJ = MetadataFunctionTransformer(Func=F) wraps a MATLAB function
    %   handle F. Custom functions accept F(X,metadataStruct); a one-argument
    %   F(X) is also accepted when no metadata fields are requested.
    %
    %   OBJ = MetadataFunctionTransformer(...,Metadata=NAMES) forwards only
    %   the named fields supplied in each call's Metadata structure. Names
    %   are raw and case-sensitive. X and y are reserved. The function's
    %   input signature is checked during FIT without executing it.
    %
    %   OBJ = MetadataFunctionTransformer(Func=NAME,Metadata=KEY) also wraps
    %   "subtractReference" or "divideByReference" with KEY="reference",
    %   "scaleByFactor" with KEY="factor", or "addOffset" with
    %   KEY="offset". These helpers accept scalar and array metadata.
    %
    %   OBJ = MetadataFunctionTransformer(...,Validate=false) bypasses input
    %   matrix and feature-count checks and passes raw X to F unchanged.
    %   FIT remains required. With either validation mode, the function is
    %   responsible for its output type, dimensions, and finite values.
    %   MATLAB metadata structures replace Python keyword-argument routing.
    %
    %   MetadataFunctionTransformer functions:
    %       fit          - Validate the callable signature without execution
    %       transform    - Invoke the callable with selected metadata
    %       fitTransform - Fit and invoke the callable once
    %
    %   MetadataFunctionTransformer properties:
    %       Func           - MATLAB callable or predefined helper name
    %       Metadata       - Raw metadata names to forward
    %       Validate       - Whether to validate input matrices and width
    %       IsFitted       - Whether calibration has completed
    %       NumFeaturesIn  - Input width, or zero with validation disabled
    %       NumFeaturesOut - Expected width, or zero with validation disabled
    %
    %   See also XAxisInterpolator, patworks.adaptation.addOffset

    properties (SetAccess = private)
        Func = [] % MATLAB callable or predefined helper name
        Metadata = strings(1, 0) % Raw metadata names to forward
        Validate = true % Whether to validate input matrices and width
    end

    properties (Access = private)
        Configuration = []
    end

    methods
        function obj = MetadataFunctionTransformer(options)
            arguments
                options.Func = []
                options.Metadata = strings(1, 0)
                options.Validate (1,1) {mustBeA(options.Validate, 'logical')} = true
            end
            obj.Func = options.Func;
            obj.Metadata = options.Metadata;
            obj.Validate = options.Validate;
        end

        function obj = fit(obj, X, y, options)
            %FIT - Record fitted state and validate the callable signature
            %   FITTED = FIT(OBJ,X) checks the input when Validate=true.
            %
            %   FITTED = FIT(OBJ,X,Y,Metadata=M) accepts ignored responses
            %   and metadata for pipeline compatibility. F is not executed.
            arguments
                obj (1,1) patworks.adaptation.MetadataFunctionTransformer
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            if obj.Validate
                obj = fit@patworks.Transformer(obj, X, y, Metadata=options.Metadata);
            else
                obj.IsFitted = false;
                obj.NumFeaturesIn = 0;
                obj.NumFeaturesOut = 0;
                obj = obj.prepareFunction();
                obj.IsFitted = true;
            end
        end

        function Y = transform(obj, X, options)
            %TRANSFORM - Invoke the function with selected metadata fields
            %   Y = TRANSFORM(OBJ,X,Metadata=M) forwards requested fields
            %   from M. With Validate=false, X is passed through unchanged.
            arguments
                obj (1,1) patworks.adaptation.MetadataFunctionTransformer
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            if obj.Validate
                Y = transform@patworks.Transformer(obj, X, Metadata=options.Metadata);
            else
                if ~obj.IsFitted
                    error('patworks:NotFitted', ...
                        'Fit the metadata function transformer before using it.');
                end
                [X, ~, metadata, source] = patworks.internal.unwrapData(X, [], options.Metadata);
                Y = obj.transformWithContextCore(X, metadata);
                if ~isempty(source)
                    try
                        metadataOut = obj.transformMetadata(metadata);
                    catch
                        metadataOut = struct();
                    end
                    Y = patworks.internal.wrapOutput(Y, source, metadataOut);
                end
            end
        end

        function [Y, obj] = fitTransform(obj, X, y, options)
            %fitTransform - Fit and invoke the metadata callable once
            %   Y = fitTransform(OBJ,X,Metadata=M) fits a copy and invokes F.
            %
            %   [Y,FITTED] = fitTransform(...) also returns the fitted copy.
            arguments
                obj (1,1) patworks.adaptation.MetadataFunctionTransformer
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            Y = obj.transform(X, Metadata=options.Metadata);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, ~, ~, ~)
            obj = obj.prepareFunction();
        end

        function Y = transformCore(obj, X)
            Y = obj.transformWithContextCore(X, struct());
        end

        function Y = transformWithContextCore(obj, X, metadata)
            Y = patworks.adaptation.internal.applyFunction( ...
                obj.Configuration, obj.Metadata, X, metadata);
        end
    end

    methods (Access = private)
        function obj = prepareFunction(obj)
            %prepareFunction - Validate names and bind the native call convention
            obj.Metadata = patworks.adaptation.internal.metadataNames(obj.Metadata);
            obj.Configuration = patworks.adaptation.internal.resolveFunction( ...
                obj.Func, obj.Metadata);
        end
    end
end
