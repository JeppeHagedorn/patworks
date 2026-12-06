function ok = guarded(report, item, action)
    %guarded - Run one optional report block; on failure say why it is missing
    %   OK = guarded(REPORT,ITEM,ACTION) calls ACTION() (a function handle
    %   that adds a table, a list or a text to REPORT). When it fails, the
    %   report gets "Not shown (ITEM): reason" through Report/addNotShown
    %   and OK is false, so a failing statistic never stops the report.
    ok = true;
    try
        action();
    catch failure
        ok = false;
        [reason, expected, identifier] = patworks.report.internal.failureReason(failure);
        report.addNotShown(item, reason, Identifier=identifier, Expected=expected);
    end
end
