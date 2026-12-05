function id = rowIdentifierStrings(value,n,name,errorID)
    %rowIdentifierStrings - Normalize finite numeric or text row identifiers
    if isempty(value)
        error(errorID,'Missing identifiers in %s.',name);
    end
    patworks.modelSelection.internal.splitLabelCodes(value,n,name,errorID);
    if isfloat(value)
        % Preserve distinctions between adjacent floating-point identifiers.
        id = compose("%.17g",double(value(:)));
    else
        id = string(value(:));
    end
end
