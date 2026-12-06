function [h, message] = tryPlot(draw)
    %tryPlot - Draw a plot, or return why it could not be drawn
    %   [H,MESSAGE] = tryPlot(DRAW) calls DRAW() and returns its Plot. When
    %   the plot does not apply to the model (for example VIP of an MLR
    %   model, or T² of a model without scores), H is empty and MESSAGE
    %   holds the error text, so the report can say what is missing instead
    %   of failing as a whole.
    h = [];
    message = "";
    try
        h = draw();
    catch problem
        message = string(problem.message);
    end
end
