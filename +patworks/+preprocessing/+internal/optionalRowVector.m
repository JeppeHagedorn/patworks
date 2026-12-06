function row = optionalRowVector(value, name)
    %optionalRowVector - Validate an optional vector and reshape to a row
    if ~isempty(value) && ~isvector(value)
        error('patworks:preprocessing:ExpectedVector', ...
            '%s must be a vector or empty.', name);
    end
    row = double(value(:).');
end
