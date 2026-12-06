classdef MetadataFunctionTransformer < patworks.Transformer
    %MetadataFunctionTransformer - Apply your own function to spectra, with values passed per call
    %   OBJ = patworks.adaptation.MetadataFunctionTransformer(Func=F,MetadataFields=NAMES)
    %   wraps a function as a pipeline step. transform(FITTED,X,Metadata=M)
    %   calls F(X,S), where S holds only the fields NAMES of M, and returns its
    %   result. Use it for corrections that need values known only for the
    %   spectra at hand (a reference or blank spectrum, a dilution factor, a
    %   path length); use a patworks.preprocessing step when the correction is
    %   learned from calibration data.
    %
    %   Options:
    %       Func     - function handle @(X,S) (or @(X) when NAMES is empty), or one
    %                  of the helper names "subtractReference" or
    %                  "divideByReference" (NAMES = "reference"), "scaleByFactor"
    %                  ("factor") or "addOffset" ("offset")
    %       MetadataFields - names of the fields of the call's Metadata to pass to F
    %                  (default none; case-sensitive; X and y are reserved)
    %       Validate - check the input matrix and its width against fit (default
    %                  true); false passes X to F unchanged and skips the checks
    %
    %   Properties:
    %       Func, MetadataFields, Validate - the settings
    %
    %   Notes:
    %       Nothing is learned: fit only checks the function's input signature,
    %       without calling it. F is responsible for its output size and values;
    %       test it once with checkMetadataFunction. A requested field missing
    %       from a call is left out of S; the helper names raise
    %       patworks:adaptation:MissingMetadata instead. Per-sample values (one
    %       row per spectrum) must match the rows of that call.
    %       Metadata= (constructor option and property) is a deprecated alias of MetadataFields; it clashed with the Metadata=struct() that fit and transform take.
    %
    %   Example:
    %       X = [1 2 3; 4 5 6];
    %       step = patworks.adaptation.MetadataFunctionTransformer(Func="subtractReference", MetadataFields="reference");
    %       fitted = fit(step, X);
    %       Y = transform(fitted, X, Metadata=struct('reference', [1; 4]))
    %       dilute = patworks.adaptation.MetadataFunctionTransformer(Func=@(X, s) X .* s.dilution, MetadataFields="dilution");
    %       Y2 = transform(fit(dilute, X), X, Metadata=struct('dilution', [2; 10]))
    %
    %   See also checkMetadataFunction, subtractReference, divideByReference,
    %   patworks.Pipeline

    properties (SetAccess = private)
        Func = [] % MATLAB callable or predefined helper name
        MetadataFields = strings(1, 0) % Raw metadata names to forward
        Validate = true % Whether to validate input matrices and width
    end

    properties (Access = private)
        Configuration = []
    end

    methods
        function obj = MetadataFunctionTransformer(options)
            arguments
                options.Func = []
                options.MetadataFields = strings(1, 0)
                options.Metadata   % deprecated alias of MetadataFields
                options.Validate (1,1) {mustBeA(options.Validate, 'logical')} = true
            end
            options = patworks.internal.deprecatedOption(options, "Metadata", "MetadataFields", "patworks.adaptation.MetadataFunctionTransformer", strings(1, 0));
            obj.Func = options.Func;
            obj.MetadataFields = options.MetadataFields;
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
                    error('patworks:estimator:NotFitted', ...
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
                obj.Configuration, obj.MetadataFields, X, metadata);
        end
    end

    methods (Access = private)
        function obj = prepareFunction(obj)
            %prepareFunction - Validate names and bind the native call convention
            obj.MetadataFields = patworks.adaptation.internal.metadataNames(obj.MetadataFields);
            obj.Configuration = patworks.adaptation.internal.resolveFunction( ...
                obj.Func, obj.MetadataFields);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Metadata % deprecated: use MetadataFields
    end

    methods
        function value = get.Metadata(obj)
            value = obj.MetadataFields;
        end

        function obj = set.Metadata(obj, value)
            % Lets objects saved before the rename load their value.
            obj.MetadataFields = value;
        end
    end
end
