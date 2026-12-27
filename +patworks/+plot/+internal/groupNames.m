function names = groupNames(groups, label)
    %groupNames - Legend names of the groups of a colorSpec
    %   NAMES = groupNames(GROUPS,LABEL) returns GROUPS as they are, unless
    %   all of them are numbers: a bare number says nothing in a legend, so
    %   LABEL, the name of the column, is put before it ("Instrument 1").
    %   The group "(missing)" keeps its name.
    arguments
        groups string
        label (1,1) string
    end
    names = groups;
    [~, missingLabel] = patworks.plot.internal.missingColor();
    known = names ~= missingLabel;
    if strlength(label) > 0 && any(known) && ~any(isnan(str2double(names(known))))
        names(known) = label + " " + names(known);
    end
end
