function inputs = methodInputs(object, methodName)
    %methodInputs - The inputs a method of an object declares
    %   S = methodInputs(OBJ,NAME) reads the call signature of the method
    %   NAME of OBJ, own or inherited, without calling it. S has the fields
    %
    %       NumPositional - number of positional inputs, OBJ included
    %       Options       - 1-by-k names of the name-value options (string)
    %       IsOpen        - true when the declaration does not say which
    %                       inputs are accepted: varargin, repeating
    %                       arguments, or no signature to read
    %
    %   Reading a signature takes longer than a call: do it once, outside
    %   loops over folds or samples.
    %
    %   See also patworks.internal.callWithMetadata
    inputs = struct('NumPositional', 0, 'Options', strings(1, 0), 'IsOpen', true);
    if ~isobject(object)
        return
    end
    info = metaclass(object);
    list = info.MethodList;
    index = find(string({list.Name}) == string(methodName), 1);
    if isempty(index)
        return
    end
    declared = list(index).Signature.Inputs;
    if isempty(declared)
        return
    end
    inputs.IsOpen = false;
    for k = 1:numel(declared)
        name = string(declared(k).Identifier.Name);
        if declared(k).NameValue
            inputs.Options(end + 1) = name;
        elseif declared(k).Repeating || name == "varargin"
            inputs.IsOpen = true;
        else
            inputs.NumPositional = inputs.NumPositional + 1;
        end
    end
end
