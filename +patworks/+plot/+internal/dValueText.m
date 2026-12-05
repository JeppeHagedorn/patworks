function label = dValueText(value)
    %dValueText - Short display text of one tuning-parameter value
    %   Numbers use %g, text stays as is, a struct reads as its Name field
    %   or "field=value" pairs, and objects use their pipeline step name.
    if isstring(value) || ischar(value) || iscategorical(value)
        label = strjoin(reshape(string(value), 1, []), ", ");
    elseif islogical(value) && isscalar(value)
        label = string(value);
    elseif isnumeric(value)
        if isscalar(value)
            label = string(sprintf('%g', value));
        elseif isempty(value)
            label = "[]";
        else
            label = string(mat2str(value, 4));
        end
    elseif isstruct(value) && isscalar(value)
        members = string(fieldnames(value));
        if any(members == "Name")
            label = patworks.plot.internal.dValueText(value.Name);
            return
        end
        pieces = strings(1, numel(members));
        for k = 1:numel(members)
            pieces(k) = members(k) + "=" + patworks.plot.internal.dValueText(value.(members(k)));
        end
        label = strjoin(pieces, ", ");
    elseif isa(value, 'function_handle')
        label = string(func2str(value));
    elseif iscell(value)
        pieces = strings(1, numel(value));
        for k = 1:numel(value)
            pieces(k) = patworks.plot.internal.dValueText(value{k});
        end
        label = "{" + strjoin(pieces, ", ") + "}";
    elseif isobject(value) && isscalar(value)
        label = patworks.plot.internal.stepName(value);
    else
        label = string(class(value));
    end
    if strlength(label) == 0
        label = """""";
    end
end
