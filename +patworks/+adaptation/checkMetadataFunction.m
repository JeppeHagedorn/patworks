function Y = checkMetadataFunction(func, X, options)
    %checkMetadataFunction - Run a metadata function once and check its output
    %   Y = patworks.adaptation.checkMetadataFunction(F,X,Metadata=M) calls F the
    %   way MetadataFunctionTransformer would (every field of M is passed) and
    %   checks that the result is a finite real matrix with the rows and
    %   columns of X. Use it to test a function before you put it in a
    %   MetadataFunctionTransformer step.
    %
    %   Inputs:
    %       F - function handle @(X,S) or @(X), or a helper name such as
    %           "subtractReference" (see MetadataFunctionTransformer)
    %       X - spectra, rows = samples
    %
    %   Options:
    %       Metadata         - struct of values passed to F (default struct())
    %       PreserveFeatures - require the same number of columns as X (default
    %                          true); false allows F to change the width
    %
    %   Notes:
    %       F really runs once, so its errors and side effects happen.
    %       A wrong output raises patworks:adaptation:OutputContract.
    %
    %   Example:
    %       X = magic(3);
    %       Y = patworks.adaptation.checkMetadataFunction(@(X, s) X - s.offset, X, Metadata=struct('offset', 0.5))
    %
    %   See also MetadataFunctionTransformer, subtractReference, addOffset
    arguments
        func
        X
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.PreserveFeatures (1,1) {mustBeA(options.PreserveFeatures, 'logical')} = true
    end
    X = patworks.internal.matrix(X);
    names = string(fieldnames(options.Metadata)).';
    template = patworks.adaptation.MetadataFunctionTransformer( ...
        Func=func, MetadataFields=names);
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
