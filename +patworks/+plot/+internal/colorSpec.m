function spec = colorSpec(d, colorBy)
    %colorSpec - Resolve a ColorBy request against the data
    %   COLORBY may be empty (no colouring), "role", a response name, a
    %   column of d.Samples, or a numeric/categorical vector with one value
    %   per sample. Returns a struct with fields:
    %       Kind   - "none", "categorical" or "continuous"
    %       Values - n-by-1 values (continuous) or string groups (categorical)
    %       Groups - unique groups in display order (categorical)
    %       Label  - legend or colorbar title (with units where known)
    n = d.NumSamples;
    spec = struct('Kind', "none", 'Values', [], 'Groups', strings(0,1), 'Label', "");
    if isempty(colorBy)
        return
    end
    label = "";
    if (isstring(colorBy) || ischar(colorBy)) && isscalar(string(colorBy))
        name = string(colorBy);
        columns = string(d.Samples.Properties.VariableNames);
        responseIndex = find(lower(d.ResponseNames) == lower(name), 1);
        if lower(name) == "role" && any(columns == "Role")
            values = d.Samples.Role; label = "Role";
        elseif ~isempty(responseIndex)
            values = d.Y(:, responseIndex); label = d.responseLabel(responseIndex);
        elseif any(columns == name)
            values = d.Samples.(name); label = name;
        elseif lower(name) == "y" && d.NumResponses >= 1
            values = d.Y(:, 1); label = d.responseLabel(1);
        else
            error('patworks:plot:ColorBy', ['ColorBy "%s" is not a response (%s) or a ' ...
                'Samples column (%s).'], name, strjoin(d.ResponseNames, ", "), strjoin(columns, ", "));
        end
    else
        values = colorBy; label = "";
    end
    if numel(values) ~= n
        error('patworks:plot:ColorBy', 'ColorBy needs one value per sample (%d).', n);
    end
    values = reshape(values, [], 1);
    if iscategorical(values) || isstring(values) || iscellstr(values) || ischar(values) || islogical(values) ...
            || (isnumeric(values) && all(values == round(values) | isnan(values)) && numel(unique(values(~isnan(values)))) <= 10)
        spec.Kind = "categorical";
        if iscategorical(values)
            groups = string(categories(values));
            groups = groups(ismember(groups, string(values)));
        else
            if isnumeric(values)
                groups = string(unique(values(~isnan(values))));
            else
                groups = unique(string(values), 'stable');
            end
        end
        spec.Values = string(values);
        spec.Groups = orderRoles(groups(~ismissing(groups)));
    else
        spec.Kind = "continuous";
        spec.Values = double(values);
    end
    spec.Label = label;
end

function groups = orderRoles(groups)
    % Standard roles first, in the conventional order.
    order = ["calibration","train","training","validation","val","test"];
    rank = numel(order) + (1:numel(groups));
    for k = 1:numel(groups)
        hit = find(order == lower(groups(k)), 1);
        if ~isempty(hit)
            rank(k) = hit;
        end
    end
    [~, idx] = sort(rank);
    groups = reshape(groups(idx), [], 1);
end
