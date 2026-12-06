function ok = addFigures(report, keep, caption, widthPercent, h)
    %addFigures - Add drawn figures to a report, or say why they could not be captured
    %   OK = addFigures(REPORT,KEEP,CAPTION,WIDTH,H) adds every element of H
    %   (patworks.plot.Plot objects or figure handles) with CAPTION at WIDTH
    %   percent and closes it unless KEEP. Several Plots with a StepName
    %   (plot.preprocessing) get it appended to the caption. When capturing
    %   fails, the report gets "Not shown (CAPTION): reason" and OK is false.
    ok = true;
    try
        for k = 1:numel(h)
            captionText = caption;
            if numel(h) > 1 && isa(h, 'patworks.plot.Plot') && isfield(h(k).Info, 'StepName')
                captionText = caption + ": " + string(h(k).Info.StepName);
            end
            report.addFigure(h(k), Caption=captionText, Width=widthPercent, Close=~keep);
        end
    catch failure
        ok = false;
        [reason, ~, identifier] = patworks.report.internal.failureReason(failure);
        report.addNotShown(caption, reason, Identifier=identifier, Expected=false);
    end
end
