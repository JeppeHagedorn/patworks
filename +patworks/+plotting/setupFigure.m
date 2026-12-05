function [fig,ax] = setupFigure(options)
    %setupFigure - Create a figure with consistent PATworks R2026b styling
    %   [FIG,AX] = setupFigure(FigSize=[10.4 5.2],Visible="off") creates
    %   wide landscape axes styled with Helvetica typography, a subtle light
    %   grid, Viridis continuous colormap, and tab10 categorical color order
    %   without modifying graphics root defaults.
    %
    %   See also BasePlot, Style
    arguments
        options.FigSize (1,2) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = patworks.plotting.Style.DefaultFigSize
        options.Visible {mustBeTextScalar} = 'on'
        options.Title {mustBeTextScalar} = ''
        options.XLabel {mustBeTextScalar} = ''
        options.YLabel {mustBeTextScalar} = ''
        options.Mode (1,1) string {mustBeMember(options.Mode, ...
            ["default","spectral","scatter","bar","image"])} = "default"
    end
    mustBeMember(string(options.Visible),["on","off"]);
    S = patworks.plotting.Style;
    fig = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
        'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
        'Visible',options.Visible,'WindowStyle','normal','Units','inches', ...
        'Position',[0.8 0.8 double(options.FigSize)],'Color','white');
    patworks.plotting.internal.lightFigure(fig);
    ax = axes(fig);
    patworks.plotting.internal.styleAxes(ax,Mode=options.Mode);
    if strlength(string(options.XLabel))>0
        xlabel(ax,options.XLabel,'FontName',S.FontName,'Interpreter','none');
    end
    if strlength(string(options.YLabel))>0
        ylabel(ax,options.YLabel,'FontName',S.FontName,'Interpreter','none');
    end
    if strlength(string(options.Title))>0
        title(ax,options.Title,'FontName',S.FontName,'FontSize',S.TitleFontSize, ...
            'FontWeight','bold','Interpreter','none');
    end
end
