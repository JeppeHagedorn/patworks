function [fig,ax] = setupFigure(options)
    %setupFigure - Create a figure and axes in the PATworks style
    %   [FIG, AX] = patworks.plotting.setupFigure(FigSize=[W H]) creates a
    %   figure and one styled axes (Helvetica, light grid, tab10 color order,
    %   viridis colormap) without changing graphics root defaults.
    %   Lower-level helper used by the plotting classes and the inspectors;
    %   for a standard figure use the patworks.plot functions.
    %
    %   Options:
    %       FigSize - [width height] in inches (default Style.DefaultFigSize)
    %       Visible - "on" (default) or "off"
    %       Mode    - axes styling: "default", "spectral", "scatter", "bar"
    %                 or "image"
    %       Title, XLabel, YLabel - text (default none)
    %
    %   Example:
    %       [fig, ax] = patworks.plotting.setupFigure(Visible="off", Mode="spectral", XLabel="Wavelength (nm)");
    %       plot(ax, 1:10, rand(1, 10));
    %       close(fig);
    %
    %   See also Style, BasePlot
    arguments
        options.FigSize (1,2) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = patworks.plotting.Style.DefaultFigSize
        options.Visible {patworks.internal.mustBeOnOff} = "on"
        options.Title {mustBeTextScalar} = ''
        options.XLabel {mustBeTextScalar} = ''
        options.YLabel {mustBeTextScalar} = ''
        options.Mode (1,1) string {mustBeMember(options.Mode, ...
            ["default","spectral","scatter","bar","image"])} = "default"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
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
