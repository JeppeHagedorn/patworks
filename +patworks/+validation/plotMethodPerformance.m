function fig = plotMethodPerformance(assessment,options)
    %plotMethodPerformance - Plot error by level and precision by scope of a method assessment
    %   F = patworks.validation.plotMethodPerformance(A) draws a completed
    %   assessMethodPerformance result in one figure: the error at each
    %   reference level with its intervals and limits on the left, the
    %   precision SD of each scope on the right (Repeat., Interm. and
    %   Reprod.: repeatability, intermediate precision, reproducibility); the
    %   title gives the conclusion. "N/E" marks a scope without enough
    %   evidence. Use it to review an assessment; writeMethodPerformanceReport
    %   exports the same plot with the tables.
    %
    %   Options:
    %       Condition - acquisition condition to draw (default: the first one)
    %       Visible   - "on" (default) or "off"
    %
    %   Example:
    %       reference = repelem((10:5:30)', 4);
    %       result = reference + repmat([-0.06; -0.02; 0.02; 0.06], 5, 1);
    %       study = table(reference, result, (1:20)', VariableNames=["Reference" "Result" "ReportID"]);
    %       a = patworks.validation.assessMethodPerformance(study, Units="mg/mL", IndependentUnit="ReportID");
    %       patworks.validation.plotMethodPerformance(a);
    %
    %   See also assessMethodPerformance, writeMethodPerformanceReport,
    %       methodPerformanceApp
    arguments
        assessment (1,1) struct
        options.Condition (1,1) string = ""
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    condition = options.Condition;
    if condition=="", condition = assessment.Agreement.Condition(1); end
    if ~ismember(condition,assessment.Agreement.Condition)
        error('patworks:validation:Condition','Unknown assessment condition %s.',condition);
    end
    S = patworks.plotting.Style;
    palette = patworks.plotting.internal.colorMap('tab10');
    fig = figure('Visible',options.Visible,'Name','Analytical method performance', ...
        'NumberTitle','off','Position',[120 120 1060 500],'Color','white', ...
        'DefaultAxesColorOrder',palette,'Colormap',patworks.plotting.internal.colorMap('viridis'));
    patworks.plotting.internal.lightFigure(fig);
    try
        layout = tiledlayout(fig,1,2,'Padding','compact','TileSpacing','compact');
        title(layout,condition+" | "+assessment.Conclusion, ...
            'FontName',S.FontName,'FontSize',S.TitleFontSize,'FontWeight','bold','Interpreter','none');
        patworks.validation.internal.drawPerformance(assessment,condition,nexttile(layout),nexttile(layout));
    catch exception
        delete(fig); rethrow(exception);
    end
end
