function fig = plotMethodPerformance(assessment,options)
    %plotMethodPerformance - Display error by level and precision by scope
    %   F = plotMethodPerformance(A) plots the first acquisition condition
    %   of a completed assessment. Use Condition to select another.
    %   N/E marks a scope with insufficient evidence.
    %
    %   See also patworks.validation.assessMethodPerformance
    arguments
        assessment (1,1) struct
        options.Condition (1,1) string = ""
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = "on"
    end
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
