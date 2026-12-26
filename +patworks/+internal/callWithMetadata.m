function output = callWithMetadata(model, methodName, inputs, metadata)
    %callWithMetadata - Call a model method, with Metadata when it takes it
    %   OUT = callWithMetadata(MODEL,NAME,INPUTS,M) returns
    %   MODEL.NAME(INPUTS{:},Metadata=M). Without fields in M, or for a
    %   method that has no Metadata option (predict(MODEL,X) of a class
    %   written elsewhere), it returns MODEL.NAME(INPUTS{:}).
    %
    %   The call is repeated without Metadata only when the option was the
    %   reason it failed. An error raised inside a method that declares the
    %   option reaches the caller unchanged, whatever its identifier:
    %   repeating that call would hide it and drop the metadata.
    %
    %   See also patworks.internal.methodInputs, patworks.Pipeline
    if isempty(fieldnames(metadata))
        output = model.(methodName)(inputs{:});
        return
    end
    try
        output = model.(methodName)(inputs{:}, 'Metadata', metadata);
    catch problem
        if ~rejectsMetadata(problem, model, methodName)
            rethrow(problem);
        end
        output = model.(methodName)(inputs{:});
    end
end

function tf = rejectsMetadata(problem, model, methodName)
    identifier = string(problem.identifier);
    unknownInput = any(identifier == ["MATLAB:TooManyInputs", "MATLAB:maxrhs"]) || ...
        contains(identifier, ["NameValue", "nameValue", "UnrecognizedParameter", ...
        "InvalidParameter"]);
    tf = false;
    if ~unknownInput
        return
    end
    declared = patworks.internal.methodInputs(model, methodName);
    % With varargin only the identifier can tell; otherwise the
    % declaration does, because MATLAB itself refuses an undeclared option.
    tf = declared.IsOpen || ~any(declared.Options == "Metadata");
end
