function value = option(options,name,fallback)
    %option - Resolve an optional field without changing its value
    if isfield(options,name)
        value = options.(name);
    else
        value = fallback;
    end
end
