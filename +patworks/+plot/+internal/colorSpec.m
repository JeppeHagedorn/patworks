function spec = colorSpec(d, colorBy)
    %colorSpec - Resolve a ColorBy request against the data
    %   COLORBY may be empty (no colouring), "role", a response name, a
    %   column of d.Samples, or a numeric/categorical vector with one value
    %   per sample. When a response and a text or categorical column share
    %   the name (class codes and class names), the column gives the groups
    %   their names. Returns a struct with fields:
    %       Kind   - "none", "categorical" or "continuous"
    %       Values - n-by-1 values (continuous) or string groups (categorical)
    %       Groups - unique groups in display order (categorical)
    %       Label  - legend or colorbar title (with units where known)
    %       Missing - n-by-1, true where the value is missing (NaN,
    %                <missing>, <undefined> or empty text). Categorical:
    %                those rows get the value and last group "(missing)",
    %                drawn in light grey. Continuous: Values stay NaN and
    %                the samples are drawn grey, never as the lowest value.
    n = d.NumSamples;
    spec = struct('Kind', "none", 'Values', [], 'Groups', strings(0,1), 'Label', "", ...
        'Missing', false(n, 1));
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
        elseif ~isempty(responseIndex) && any(columns == name) && holdsNames(d.Samples.(name))
            values = d.Samples.(name); label = name;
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
    [~, missingLabel] = patworks.plot.internal.missingColor();
    if iscategorical(values) || isstring(values) || iscellstr(values) || ischar(values) || islogical(values) ...
            || (isnumeric(values) && all(values == round(values) | isnan(values)) && numel(unique(values(~isnan(values)))) <= 10)
        spec.Kind = "categorical";
        if iscategorical(values)
            absent = isundefined(values);
            groups = string(categories(values));
            groups = groups(ismember(groups, string(values(~absent))));
        elseif isnumeric(values)
            absent = isnan(values);
            groups = string(unique(values(~absent)));
        elseif islogical(values)
            absent = false(n, 1);
            groups = unique(string(values), 'stable');
        else
            asText = string(values);
            absent = ismissing(asText) | strlength(strip(asText)) == 0;
            groups = unique(asText(~absent), 'stable');
        end
        spec.Values = string(values);
        spec.Values(absent) = missingLabel;
        spec.Groups = orderRoles(groups(~ismissing(groups)));
        if any(absent)
            spec.Groups(end+1, 1) = missingLabel;
        end
        spec.Missing = absent;
    else
        spec.Kind = "continuous";
        spec.Values = double(values);
        spec.Missing = ~isfinite(spec.Values);
        spec.Values(spec.Missing) = NaN;
    end
    spec.Label = label;
end

function tf = holdsNames(values)
    tf = iscategorical(values) || isstring(values) || iscellstr(values);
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
