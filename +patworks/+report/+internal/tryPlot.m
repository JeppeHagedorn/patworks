function [h, message, identifier, expected] = tryPlot(draw)
    %tryPlot - Draw a plot, or return why it is missing
    %   [H,MESSAGE,ID,EXPECTED] = tryPlot(DRAW) calls DRAW() and returns its
    %   Plot. When DRAW fails, H is empty and MESSAGE says why, so that the
    %   report can show "Not shown (...): reason" instead of failing as a
    %   whole. EXPECTED is true when the plot does not apply to the model or
    %   data (an identifier listed by notApplicable, e.g. VIP of an MLR
    %   model): MESSAGE is then the error message. For any other error
    %   EXPECTED is false and MESSAGE names the error identifier ID; the
    %   report records it (Report.NotShown) and the report functions warn
    %   (patworks:report:BlockFailed), so a defect in a plot is not hidden.
    h = [];
    message = "";
    identifier = "";
    expected = true;
    try
        h = draw();
    catch problem
        h = [];
        [message, expected, identifier] = patworks.report.internal.failureReason(problem);
    end
end
