function [h, message] = tryPlot(draw)
    %tryPlot - Draw a plot, or return why it does not apply to the model
    %   [H,MESSAGE] = tryPlot(DRAW) calls DRAW() and returns its Plot. When
    %   the plot does not apply (an error whose identifier is listed by
    %   notApplicable, e.g. VIP of an MLR model or T² of a model without
    %   scores), H is empty and MESSAGE says why, so the report can show
    %   "Not shown (...): reason" instead of failing as a whole. Any other
    %   error is rethrown: a bug in a plot must fail the report (and CI),
    %   not turn into a muted note.
    h = [];
    message = "";
    try
        h = draw();
    catch problem
        if ~patworks.report.internal.notApplicable(problem)
            rethrow(problem);
        end
        message = string(problem.message);
    end
end
