function configuration = resolveFunction(func, names)
    %resolveFunction - Validate native callable conventions without execution
    builtins = ["subtractReference", "divideByReference", ...
        "scaleByFactor", "addOffset"];
    if isa(func, 'function_handle')
        label = string(func2str(func));
    elseif (isstring(func) && isscalar(func)) || (ischar(func) && isrow(func))
        label = string(func);
    else
        error('patworks:adaptation:InvalidFunction', ...
            'Func must be a function handle or a supported helper name.');
    end
    shortName = erase(label, "patworks.adaptation.");
    if any(shortName == builtins) && (~isa(func, 'function_handle') || ...
            label == shortName || label == "patworks.adaptation." + shortName)
        switch shortName
            case {"subtractReference", "divideByReference"}
                required = "reference";
            case "scaleByFactor"
                required = "factor";
            case "addOffset"
                required = "offset";
        end
        if ~isequal(names, required)
            error('patworks:adaptation:FunctionSignature', ...
                '%s requires exactly the declared metadata name %s.', ...
                shortName, required);
        end
        handle = str2func("patworks.adaptation." + shortName);
        configuration = struct('handle', handle, 'style', "builtin", 'key', required);
        return
    end
    if ~isa(func, 'function_handle')
        error('patworks:adaptation:InvalidFunction', ...
            'Custom Func values must be MATLAB function handles.');
    end
    try
        count = nargin(func);
    catch
        error('patworks:adaptation:FunctionSignature', ...
            'The custom function input signature could not be inspected.');
    end
    if count == 1 && isempty(names)
        style = "one";
    elseif count == 2
        style = "struct";
    elseif count < 0 && -count - 1 <= 2
        if isempty(names) && -count - 1 <= 1
            style = "one";
        else
            style = "struct";
        end
    else
        error('patworks:adaptation:FunctionSignature', ...
            ['Custom Func must accept (X,metadataStruct), or only X when ' ...
            'the declared Metadata list is empty.']);
    end
    configuration = struct('handle', func, 'style', style, 'key', "");
end
