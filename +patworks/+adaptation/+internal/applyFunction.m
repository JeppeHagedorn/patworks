function Y = applyFunction(configuration, names, X, metadata)
    %applyFunction - Forward only declared raw metadata fields to a callable
    selected = struct();
    for index = 1:numel(names)
        name = names(index);
        if isfield(metadata, name)
            selected.(name) = metadata.(name);
        end
    end
    switch configuration.style
        case "builtin"
            if ~isfield(selected, configuration.key)
                error('patworks:adaptation:MissingMetadata', ...
                    'The requested metadata field %s was not supplied.', ...
                    configuration.key);
            end
            Y = configuration.handle(X, selected.(configuration.key));
        case "one"
            Y = configuration.handle(X);
        case "struct"
            Y = configuration.handle(X, selected);
    end
end
