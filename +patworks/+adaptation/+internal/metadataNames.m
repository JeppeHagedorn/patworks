function names = metadataNames(value)
    %metadataNames - Normalize and validate declared raw metadata field names
    if isempty(value)
        names = strings(1, 0);
    elseif ischar(value) && isrow(value)
        names = string(value);
    elseif isstring(value) || iscellstr(value)
        names = string(value);
    else
        error('patworks:adaptation:MetadataNames', ...
            'Metadata must be a string vector or cell vector of character names.');
    end
    if ~isempty(names) && ~isvector(names)
        error('patworks:adaptation:MetadataNames', ...
            'Metadata names must form a vector.');
    end
    names = reshape(names, 1, []);
    if any(ismissing(names)) || any(strlength(names) == 0) || ...
            any(~cellfun(@isvarname, cellstr(names)))
        error('patworks:adaptation:MetadataNames', ...
            'Metadata names must be valid nonempty MATLAB structure field names.');
    end
    if numel(unique(names)) ~= numel(names)
        error('patworks:adaptation:MetadataNames', ...
            'Metadata names must be unique.');
    end
    if any(ismember(names, ["X", "y"]))
        error('patworks:adaptation:MetadataNames', ...
            'X and y are reserved and cannot be requested as metadata.');
    end
end
