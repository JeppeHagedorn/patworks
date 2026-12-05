function fig = plotInput(x,curves,heading,xLabel,yLabel,visible,labels)
    %plotInput - Draw input curves in rows on their physical coordinate
    arguments
        x {mustBeVector}
        curves {mustBeNumeric}
        heading (1,1) string
        xLabel (1,1) string
        yLabel (1,1) string
        visible {mustBeTextScalar}
        labels string = strings(0)
    end
    fig = demoSupport.newFigure(heading,Visible=visible);
    fig.Tag = 'PATworksDemoInput';
    ax = axes(fig);
    lines = plot(ax,x(:),curves.');
    patworks.plotting.internal.styleAxes(ax,Mode="spectral");
    title(ax,heading); xlabel(ax,xLabel); ylabel(ax,yLabel);
    if ~isempty(labels)
        lgd = legend(ax,lines,labels,'Location','best');
        patworks.plotting.internal.enableInteractiveLegend(lgd);
    end
end
