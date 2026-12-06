function h = addPlot(report, keep, caption, widthPercent, draw)
    %addPlot - Draw with DRAW and add every figure it returns, or say why it is missing
    %   H = addPlot(REPORT,KEEP,CAPTION,WIDTH,DRAW) calls DRAW() (a
    %   patworks.plot function returning one or more Plots, or a figure
    %   handle), adds each figure with CAPTION at WIDTH percent and closes it
    %   unless KEEP. When drawing or capturing fails, the report gets
    %   "Not shown (CAPTION): reason" through Report/addNotShown and H is
    %   empty: one failing figure never stops the report.
    [h, problem, identifier, expected] = patworks.report.internal.tryPlot(draw);
    if isempty(h)
        if strlength(problem) == 0
            problem = "the plot returned no figure.";
            expected = false;
        end
        report.addNotShown(caption, problem, Identifier=identifier, Expected=expected);
        h = [];
        return
    end
    if ~patworks.report.internal.addFigures(report, keep, caption, widthPercent, h)
        h = [];
    end
end
