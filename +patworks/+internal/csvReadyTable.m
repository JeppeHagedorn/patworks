function t = csvReadyTable(t)
    %csvReadyTable - Carry the RPD denominator into a CSV header
    %   T = patworks.internal.csvReadyTable(T) renames a variable RPD whose
    %   VariableDescriptions entry states its denominator to "RPD (SD/RMSE)"
    %   (or "RPD (SD/SEP)"). writetable does not write VariableDescriptions,
    %   so without it a CSV would show a bare RPD. Other variables and the
    %   values are unchanged. Call it on a table just before writetable.
    %
    %   See also patworks.metrics.regressionStatistics, patworks.metrics.rpd
    if ~istable(t)
        return
    end
    names = string(t.Properties.VariableNames);
    descriptions = string(t.Properties.VariableDescriptions);
    if numel(descriptions) ~= numel(names)
        return
    end
    for label = ["SD/RMSE", "SD/SEP"]
        rename = names == "RPD" & contains(descriptions, "(" + label + ")");
        if any(rename) && ~any(names == "RPD (" + label + ")")
            t.Properties.VariableNames(rename) = {char("RPD (" + label + ")")};
        end
    end
end
