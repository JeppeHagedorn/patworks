function source = pairedSource(X, metadata)
    %pairedSource - Validate paired transfer standards or warn about identity
    if ~isfield(metadata, 'XSource') || isempty(metadata.XSource)
        warning('patworks:adaptation:MissingSource', ...
            'XSource is absent; the transformer will act as identity.');
        source = [];
        return
    end
    source = patworks.internal.matrix(metadata.XSource);
    if ~isequal(size(source), size(X))
        error('patworks:adaptation:SourceSize', ...
            'X and Metadata.XSource must contain paired matrices of the same size.');
    end
end
