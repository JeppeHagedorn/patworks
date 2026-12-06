function [reason, expected, identifier] = failureReason(problem)
    %failureReason - One line saying why a report item is missing
    %   [REASON,EXPECTED,ID] = failureReason(ERR) turns the error of a plot
    %   or statistic into the text a report shows in its place. EXPECTED is
    %   true when the item does not apply to the model or data (see
    %   notApplicable): REASON is then the error message. Any other error is
    %   unexpected: REASON names its identifier ID and message, so that a
    %   defect stays visible in the report and can be found by a test.
    expected = patworks.report.internal.notApplicable(problem);
    identifier = string(problem.identifier);
    message = strip(regexprep(string(problem.message), '\s+', ' '));
    if expected
        reason = message;
        return
    end
    shown = identifier;
    if strlength(shown) == 0
        shown = "no identifier";
    end
    reason = "it could not be produced because of an unexpected error (" + shown + "): " + message;
end
