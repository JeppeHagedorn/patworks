function [units, unitCount] = resolveGroupUnits(n, metadata, groupField, errorId)
    %resolveGroupUnits - Validate GroupField and map rows to sampling units
    if ismissing(groupField) || (groupField ~= "" && ~isvarname(groupField))
        error(errorId, 'GroupField must be empty or one metadata field name.');
    end
    if n == 0
        units = zeros(0, 1);
        unitCount = 0;
        return
    end
    units = (1:n)';
    if groupField ~= ""
        if ~isfield(metadata, groupField) || isempty(metadata.(groupField))
            error(errorId, 'Supply row-aligned training Metadata.%s.', groupField);
        end
        units = patworks.modelSelection.internal.splitLabelCodes( ...
            metadata.(groupField), n, groupField, errorId);
    end
    unitCount = max(units);
end
