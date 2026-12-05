function mustBeRandomState(value)
    %mustBeRandomState - Validate the supported augmentation seed forms
    if isa(value,'patworks.augmentation.internal.RandomState') && isscalar(value)
        return
    end
    if isnumeric(value) && isempty(value)
        return
    end
    if ~isnumeric(value) || ~isscalar(value) || ~isreal(value) || ...
            ~isfinite(value) || value < 0 || value > 2^32-1 || fix(value) ~= value
        error('patworks:augmentation:InvalidRandomState', ...
            'RandomState must be empty, a uint32-range integer seed, or a native RandomState handle.');
    end
end
