function fig = newFigure(name,options)
    %newFigure - Create a named, exportable demonstration figure
    %   FIG = newFigure(NAME) creates a white 11-by-5-inch figure.
    %
    %   FIG = newFigure(NAME,Visible=V) overrides desktop/batch visibility.
    %
    %   See also tiledlayout, exportgraphics
    arguments
        name {mustBeTextScalar}
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
    end
    fig = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
        'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
        'Name',char(name),'NumberTitle','off','Color','white', ...
        'Visible',options.Visible,'WindowStyle','normal','Units','inches','Position',[1 1 11 5]);
    patworks.plotting.internal.lightFigure(fig);
end
