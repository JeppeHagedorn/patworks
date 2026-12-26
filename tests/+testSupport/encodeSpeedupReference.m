function text = encodeSpeedupReference(value)
    %encodeSpeedupReference - JSON text of a struct of arrays, exact to the last bit
    %   TEXT = testSupport.encodeSpeedupReference(VALUE) writes a scalar
    %   struct whose fields are scalar structs, string scalars or real
    %   double, int32 or logical matrices. An array becomes an object with
    %   its Class, its Size and its Values column by column, so that a row, a
    %   column and an empty array come back with their own shape and class.
    %   Doubles have 17 significant digits, which identify them; an infinity
    %   or NaN is an error (patworks:benchmark:NonfiniteValue), because JSON
    %   has none.
    %
    %   testSupport.speedupReference reads the text back.
    %
    %   See also testSupport.speedupReference
    arguments
        value (1,1) struct
    end
    text = encodeValue(value, "", "");
end

function text = encodeValue(value, indent, name)
    if isstruct(value) && isscalar(value)
        fields = string(fieldnames(value)).';
        lines = strings(1, numel(fields));
        for k = 1:numel(fields)
            lines(k) = indent + "  """ + fields(k) + """: " + ...
                encodeValue(value.(fields(k)), indent + "  ", name + "." + fields(k));
        end
        text = "{" + newline + strjoin(lines, "," + newline) + newline + indent + "}";
    elseif isstring(value) && isscalar(value)
        text = string(jsonencode(value));
    elseif ismatrix(value) && isreal(value) && ...
            (isa(value, 'double') || isa(value, 'int32') || islogical(value))
        numbers = double(value(:));
        if any(~isfinite(numbers))
            error('patworks:benchmark:NonfiniteValue', ...
                'Field %s holds an infinity or NaN, which JSON cannot store.', extractAfter(name, 1));
        end
        list = sprintf('%.17g, ', numbers);
        text = "{""Class"": """ + class(value) + """, ""Size"": [" + size(value, 1) + ", " + ...
            size(value, 2) + "], ""Values"": [" + string(list(1:max(numel(list) - 2, 0))) + "]}";
    else
        error('patworks:benchmark:UnsupportedValue', ...
            'Field %s is a %s, which this format does not store.', extractAfter(name, 1), class(value));
    end
end
