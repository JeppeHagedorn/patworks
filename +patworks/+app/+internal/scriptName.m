function [name, lines] = scriptName(name, lines, assigned)
    %scriptName - Keep the caller's data name clear of the names a generated script assigns
    %   [NAME, LINES] = patworks.app.internal.scriptName(NAME, LINES,
    %   ASSIGNED) returns NAME unchanged when it is not in ASSIGNED (the
    %   variables the script defines). Otherwise the script first copies the
    %   data to a free name (NAME + "Data", e.g. "modelData = model;"),
    %   appended to LINES, and that name is returned, so a variable the
    %   script assigns later never overwrites the data it still reads.
    %
    %   See also patworks.app.Model/generateCode

    arguments
        name (1,1) string
        lines string
        assigned string
    end
    if ~ismember(name, assigned)
        return
    end
    free = name + "Data";
    while ismember(free, assigned)
        free = free + "1";
    end
    lines(end+1) = free + " = " + name + ";   % " + name + " is a name the script assigns";
    name = free;
end
