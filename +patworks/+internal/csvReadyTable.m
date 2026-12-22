function t = csvReadyTable(t)
    %csvReadyTable - Carry the RPD denominator into a CSV header
    %   T = patworks.internal.csvReadyTable(T) renames a variable RPD, RPDC,
    %   RPDCV or RPDP whose VariableDescriptions entry states its
    %   denominator to, e.g., "RPD (SD/RMSE)" (or "RPD (SD/SEP)").
    %   writetable does not write VariableDescriptions,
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
    for ratio = ["RPD", "RPDC", "RPDCV", "RPDP"]
        for label = ["SD/RMSE", "SD/SEP"]
            header = ratio + " (" + label + ")";
            rename = names == ratio & contains(descriptions, "(" + label + ")");
            if any(rename) && ~any(names == header)
                t.Properties.VariableNames(rename) = {char(header)};
            end
        end
    end
end
