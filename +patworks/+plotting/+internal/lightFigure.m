function lightFigure(fig)
    %lightFigure - Apply the local PATworks R2026b light graphics theme
    %   lightFigure(FIG) styles a newly created PATworks figure or uifigure
    %   with a crisp light theme, Helvetica typography, tab10 color order,
    %   and Viridis colormap without mutating graphics root defaults.
    %
    %   See also patworks.plotting.setupFigure, theme
    arguments
        fig (1,1) {mustBeGraphics(fig)}
    end
    S = patworks.plotting.Style;
    tab10Map = patworks.plotting.internal.colorMap('tab10');
    viridisMap = patworks.plotting.internal.colorMap('viridis');
    factoryOrder = get(groot,'FactoryAxesColorOrder');
    factoryMap = get(groot,'FactoryFigureColormap');
    if isprop(fig,'WindowStyle') && string(fig.WindowStyle)~="modal"
        fig.WindowStyle = 'normal';
    end
    if isprop(fig,'Theme')
        fig.Theme = 'light';
    end
    if isprop(fig,'Color')
        fig.Color = 'white';
    end
    if isprop(fig,'InvertHardcopy')
        fig.InvertHardcopy = 'off';
    end
    if isprop(fig,'PaperPositionMode')
        fig.PaperPositionMode = 'auto';
    end
    if isprop(fig,'Colormap') && (isequal(fig.Colormap,factoryMap) || ...
            (isprop(fig,'ColormapMode') && string(fig.ColormapMode)=="auto"))
        fig.Colormap = viridisMap;
    end
    try %#ok<TRYNC>
        currentOrder = get(fig,'DefaultAxesColorOrder');
        if isequal(currentOrder,factoryOrder) || isequal(currentOrder,get(groot,'DefaultAxesColorOrder'))
            set(fig,'DefaultAxesColorOrder',tab10Map);
        end
        set(fig, ...
            'DefaultAxesFontName',S.FontName, ...
            'DefaultTextFontName',S.FontName, ...
            'DefaultAxesFontSize',S.AxesFontSize, ...
            'DefaultLineLineWidth',S.LineWidth, ...
            'DefaultAxesLineWidth',S.AxesLineWidth, ...
            'DefaultAxesBox','on', ...
            'DefaultAxesXGrid','on', ...
            'DefaultAxesYGrid','on', ...
            'DefaultAxesGridAlpha',S.GridAlpha, ...
            'DefaultLegendInterpreter','none', ...
            'DefaultLegendLocation','northwest');
    end
end

function mustBeGraphics(h)
    if ~all(isgraphics(h),'all')
        error('patworks:plotting:InvalidFigure','Supply a valid graphics figure handle.');
    end
end
