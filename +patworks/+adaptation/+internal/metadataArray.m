function value = metadataArray(value, name)
    %metadataArray - Validate scalar or matrix-valued numeric metadata
    if ~(isnumeric(value) || islogical(value)) || ~isreal(value) || ...
            ~ismatrix(value) || isempty(value)
        error('patworks:adaptation:InvalidMetadataValue', ...
            '%s must be a real numeric scalar or nonempty two-dimensional array.', name);
    end
    if ~isscalar(value) && any(~isfinite(value), 'all')
        error('patworks:adaptation:InvalidMetadataValue', ...
            'Array-valued %s must contain only finite values.', name);
    end
    value = double(value);
end
