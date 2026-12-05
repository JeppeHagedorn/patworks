function selected = selectComponents(matrix, components)
    %selectComponents - Select one-based latent-component columns
    if isempty(components)
        selected = matrix;
        return
    end
    if ~isnumeric(components) || ~isreal(components) || ...
            ~isvector(components) || any(~isfinite(components)) || ...
            any(components < 1 | components > size(matrix,2) | ...
            fix(components) ~= components)
        error('patworks:inspector:InvalidComponent', ...
            'Components must be one-based integer indices within the model.');
    end
    selected = matrix(:,components);
end
