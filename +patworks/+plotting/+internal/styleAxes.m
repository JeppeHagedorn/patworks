function styleAxes(ax,options)
    %styleAxes - Apply consistent PATworks typography, palette, and framing
    %   styleAxes(AX,Mode=M) harmonizes standalone and tiled axes using
    %   Helvetica typography, tab10 categorical colors, Viridis continuous
    %   colormaps, subtle gridlines, and mode-appropriate limit padding.
    %   Custom caller ColorOrder and Colormap settings are preserved.
    %
    %   See also patworks.plotting.Style, patworks.plotting.setupFigure
    arguments
        ax {mustBeNonempty}
        options.Mode (1,1) string {mustBeMember(options.Mode, ...
            ["default","spectral","scatter","bar","image"])} = "default"
        options.Compact (1,1) logical = false
    end
    S = patworks.plotting.Style;
    tab10Map = patworks.plotting.internal.colorMap('tab10');
    viridisMap = patworks.plotting.internal.colorMap('viridis');
    factoryOrder = get(groot,'FactoryAxesColorOrder');
    factoryMap = get(groot,'FactoryFigureColormap');

    for idx = 1:numel(ax)
        a = ax(idx);
        if ~isgraphics(a,'axes'), continue; end
        parent = a.Parent;
        inMultiTile = options.Compact;
        if ~inMultiTile && isa(parent,'matlab.graphics.layout.TiledChartLayout')
            gridSz = parent.GridSize;
            inMultiTile = prod(double(gridSz)) >= 4 || max(double(gridSz)) >= 3;
        end
        if isequal(a.ColorOrder,factoryOrder) || ...
                (isprop(a,'ColorOrderMode') && string(a.ColorOrderMode)=="auto" && size(a.ColorOrder,1)==7)
            nextIdx = a.ColorOrderIndex;
            a.ColorOrder = tab10Map;
            a.ColorOrderIndex = nextIdx;
        end
        if isequal(colormap(a),factoryMap) || ...
                (isprop(a,'ColormapMode') && string(a.ColormapMode)=="auto" && ~isequal(colormap(a),viridisMap) && ...
                isequal(colormap(a),get(groot,'DefaultFigureColormap')))
            colormap(a,viridisMap);
        end
        a.FontName = S.FontName;
        if inMultiTile
            a.FontSize = S.TiledAxesFontSize;
        else
            a.FontSize = S.AxesFontSize;
        end
        a.LineWidth = S.AxesLineWidth;
        a.Box = 'on';
        a.Layer = 'top';
        if options.Mode ~= "image"
            grid(a,'on');
            a.GridAlpha = S.GridAlpha;
        end
        switch options.Mode
            case "spectral"
                a.XLimitMethod = 'tight';
                a.YLimitMethod = 'padded';
            case "scatter"
                a.XLimitMethod = 'padded';
                a.YLimitMethod = 'padded';
            case "bar"
                a.XLimitMethod = 'padded';
                a.YLimitMethod = 'padded';
            case "image"
                a.XLimitMethod = 'tight';
                a.YLimitMethod = 'tight';
            otherwise
                a.XLimitMethod = 'tight';
                a.YLimitMethod = 'tight';
        end
    end
end
