function value = jsonSafe(value, depth)
    %jsonSafe - A value reduced to what jsonencode writes faithfully
    %   V = patworks.app.internal.jsonSafe(VALUE) keeps numbers, logicals
    %   and text (as vectors or scalars, up to 100000 elements) and the
    %   fields of structs; categorical and datetime values become text, a
    %   function handle its text, a cell of text a string array. What
    %   cannot be written faithfully (tables, objects, matrices, complex
    %   numbers, deep or large structs) becomes a short description such
    %   as "<table 40x3>", so a manifest records that it existed.
    %
    %   See also jsonencode, patworks.app.WorkflowState/exportStudy
    arguments
        value
        depth (1,1) double = 0
    end
    limit = 100000;
    if depth > 6
        value = describe(value);
    elseif isa(value, 'function_handle') && isscalar(value)
        value = string(func2str(value));
    elseif iscategorical(value) && isvector(value)
        value = reshape(string(value), 1, []);
    elseif isdatetime(value) && isvector(value)
        value = reshape(string(value, "yyyy-MM-dd'T'HH:mm:ss.SSS"), 1, []);
    elseif isstring(value) && (isvector(value) || isempty(value)) && numel(value) <= limit
        value = reshape(value, 1, []);
        value(ismissing(value)) = "";
    elseif ischar(value) && (isrow(value) || isempty(value))
        value = string(value);
    elseif iscellstr(value) && (isvector(value) || isempty(value)) && numel(value) <= limit
        value = reshape(string(value), 1, []);
    elseif (isnumeric(value) || islogical(value)) && isreal(value) && ~issparse(value) && ...
            (isvector(value) || isempty(value)) && numel(value) <= limit
        if isempty(value)
            value = [];
        else
            value = reshape(value, 1, []);
        end
    elseif isstruct(value) && isscalar(value)
        names = fieldnames(value);
        out = struct();
        for k = 1:numel(names)
            out.(names{k}) = patworks.app.internal.jsonSafe(value.(names{k}), depth + 1);
        end
        value = out;
    else
        value = describe(value);
    end
end

function text = describe(value)
    text = "<" + class(value) + " " + strjoin(string(size(value)), "x") + ">";
end
