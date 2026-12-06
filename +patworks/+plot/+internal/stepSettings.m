function [label, values, names, options] = stepSettings(step)
    %stepSettings - Non-default constructor options of a step, as short text
    %   [TEXT,VALUES,NAMES] = stepSettings(STEP) finds the constructor
    %   options of STEP's class (the "options.<Name>" lines of the
    %   arguments blocks in its class file and its PATworks superclasses)
    %   that are public properties, and keeps those whose value differs
    %   from a default-constructed instance (all of them when the class
    %   cannot be constructed without arguments). NAMES are the property
    %   names, VALUES their short display texts and TEXT is
    %   "Name value · Name value". OPTIONS lists every constructor option
    %   that is a public property, whatever its value. Pipelines and
    %   non-objects give "".
    label = "";
    values = strings(1, 0);
    names = strings(1, 0);
    options = strings(1, 0);
    if ~isobject(step) || ~isscalar(step) || isa(step, 'patworks.Pipeline')
        return
    end
    cls = class(step);
    candidates = optionNames(cls);
    if isempty(candidates)
        return
    end
    public = publicProperties(step);
    candidates = candidates(ismember(candidates, public));
    options = candidates;
    defaultStep = [];
    try
        defaultStep = feval(cls);
    catch
        % Positional constructor arguments: show every option.
    end
    for name = candidates
        try
            value = step.(name);
        catch
            continue
        end
        if ~isempty(defaultStep)
            try
                if isequaln(value, defaultStep.(name))
                    continue
                end
            catch
                % Values that cannot be compared are shown.
            end
        end
        shown = valueText(value);
        if strlength(shown) == 0
            continue
        end
        names(end+1) = name; %#ok<AGROW>
        values(end+1) = shown; %#ok<AGROW>
    end
    if ~isempty(names)
        label = strjoin(names + " " + values, " · ");
    end
end

function names = optionNames(cls)
    % Constructor option names of CLS and its PATworks superclasses, cached.
    persistent cache
    if isempty(cache)
        cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
    end
    if isKey(cache, cls)
        names = cache(cls);
        return
    end
    names = strings(1, 0);
    classes = [{cls}; superclasses(cls)];
    for k = 1:numel(classes)
        if ~startsWith(classes{k}, 'patworks.')
            continue
        end
        file = which(classes{k});
        if isempty(file) || ~isfile(file)
            continue
        end
        try
            source = fileread(file);
        catch
            continue
        end
        % Deprecated aliases (declared with a "% deprecated" comment) are not settings.
        tokens = regexp(source, '(?m)^\s*options\.(\w+)(?![^\n]*%\s*deprecated)', 'tokens');
        found = string(cellfun(@(t) t{1}, tokens, 'UniformOutput', false));
        names = [names, reshape(found, 1, [])]; %#ok<AGROW>
    end
    names = unique(names, 'stable');
    names = names(~ismember(names, ["Metadata", "SampleWeights", "Indices"]));
    cache(cls) = names;
end

function names = publicProperties(step)
    % Public, stored, visible properties (not the fit-state bookkeeping).
    info = metaclass(step);
    list = info.PropertyList;
    keep = false(numel(list), 1);
    for k = 1:numel(list)
        p = list(k);
        keep(k) = isequal(p.GetAccess, 'public') && ~p.Hidden && ~p.Constant && ~p.Dependent;
    end
    names = string({list(keep).Name});
    names = names(~ismember(names, ["IsFitted", "NumFeaturesIn", "NumFeaturesOut"]));
end

function label = valueText(value)
    % Short display label; "" for values too large to be a setting.
    if isstring(value) || ischar(value)
        value = string(value);
        if isscalar(value)
            label = value;
        elseif isempty(value)
            label = """""";
        else
            label = "[" + numel(value) + " texts]";
        end
    elseif islogical(value) && isscalar(value)
        label = string(value);
    elseif isnumeric(value) || islogical(value)
        if isempty(value)
            label = "[]";
        elseif isscalar(value)
            label = patworks.plot.internal.formatValue(double(value));
        elseif numel(value) <= 4
            label = string(mat2str(double(value), 4));
        else
            label = "[" + numel(value) + " values]";
        end
    elseif isa(value, 'function_handle')
        label = string(func2str(value));
        if strlength(label) > 30
            label = extractBefore(label, 28) + "…";
        end
    elseif iscategorical(value)
        label = strjoin(string(value(:)).', ", ");
    elseif isobject(value) && isscalar(value)
        label = patworks.plot.internal.stepName(value, Detail=true);
    elseif iscell(value)
        label = "{" + numel(value) + "}";
    else
        label = "";
    end
end
