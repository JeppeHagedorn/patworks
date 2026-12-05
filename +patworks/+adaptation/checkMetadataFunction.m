function Y = checkMetadataFunction(func, X, options)
    %checkMetadataFunction - Execute and validate a metadata callable once
    %   Y = checkMetadataFunction(FUNC,X) invokes a native MATLAB callable
    %   on finite matrix X and validates its output type and dimensions.
    %
    %   Y = checkMetadataFunction(...,Metadata=M) forwards the fields of M
    %   using MetadataFunctionTransformer's native callable conventions.
    %
    %   Y = checkMetadataFunction(...,PreserveFeatures=false) permits a change
    %   in spectral width. Sample count must always remain unchanged.
    %   The callable executes once; its exceptions and side effects propagate.
    %
    %   See also patworks.adaptation.MetadataFunctionTransformer,
    %   patworks.adaptation.subtractReference
    arguments
        func
        X
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.PreserveFeatures (1,1) {mustBeA(options.PreserveFeatures, 'logical')} = true
    end
    X = patworks.internal.matrix(X);
    names = string(fieldnames(options.Metadata)).';
    template = patworks.adaptation.MetadataFunctionTransformer( ...
        Func=func, Metadata=names);
    Y = template.fitTransform(X, Metadata=options.Metadata);
    if ~(isnumeric(Y) || islogical(Y)) || ~isreal(Y) || ~ismatrix(Y) || ...
            isempty(Y) || any(~isfinite(Y), 'all')
        error('patworks:adaptation:OutputContract', ...
            'The function must return a finite real numeric two-dimensional array.');
    end
    if size(Y, 1) ~= size(X, 1)
        error('patworks:adaptation:OutputContract', ...
            'The function must preserve the input sample count.');
    end
    if options.PreserveFeatures && size(Y, 2) ~= size(X, 2)
        error('patworks:adaptation:OutputContract', ...
            'The function must preserve the input feature count.');
    end
    Y = double(Y);
end
