function warnIfFailed(report)
    %warnIfFailed - Warn once when report items failed for an unexpected reason
    %   warnIfFailed(REPORT) raises the warning patworks:report:BlockFailed
    %   when REPORT.NotShown holds rows with Expected false: items replaced
    %   by a note because of an error that is not a documented "does not
    %   apply" reason. The report itself is still complete and readable.
    record = report.NotShown;
    failed = record(~record.Expected, :);
    if isempty(failed)
        return
    end
    identifiers = failed.Identifier;
    identifiers(strlength(identifiers) == 0) = "no identifier";
    listed = strjoin(reshape(failed.Item + " (" + identifiers + ")", 1, []), "; ");
    warning('patworks:report:BlockFailed', ['%d item(s) of the report could not be produced because of ' ...
        'an unexpected error and were replaced by a note: %s. See the NotShown property of the report.'], ...
        height(failed), listed);
end
