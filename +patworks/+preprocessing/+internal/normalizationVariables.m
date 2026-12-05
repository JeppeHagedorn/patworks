function indices = normalizationVariables(value, p)
    %normalizationVariables - Resolve a finite normalization support
    if isempty(value)
        indices = 1:p;
        return
    end
    if islogical(value)
        if ~isvector(value) || numel(value) ~= p
            error('patworks:scatter:NormalizationVariables', ...
                'A logical mask must match the input width.');
        end
        indices = find(value);
    elseif isnumeric(value) && isreal(value) && isvector(value) && ...
            all(isfinite(value)) && all(value >= 1 & value <= p & fix(value) == value)
        indices = reshape(double(value), 1, []);
    else
        error('patworks:scatter:NormalizationVariables', ...
            'Use valid indices or a full-width logical mask.');
    end
    if isempty(indices) || numel(unique(indices)) ~= numel(indices)
        error('patworks:scatter:NormalizationVariables', ...
            'Select at least one distinct variable.');
    end
end
