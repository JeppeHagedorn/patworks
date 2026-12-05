function bar = addColorbar(ax,info,label)
    %addColorbar - Add the Viridis/continuous colormap scale with PATworks typography
    S = patworks.plotting.Style;
    colormap(ax,patworks.plotting.internal.colorMap(info.Colormap));
    limits = double([min(info.Values) max(info.Values)]);
    if diff(limits)==0
        limits = limits+[-0.1 0.1];
    end
    clim(ax,limits);
    bar = colorbar(ax);
    bar.FontName = S.FontName;
    bar.FontSize = S.ColorbarFontSize;
    bar.Label.String = label;
    bar.Label.FontName = S.FontName;
    bar.Label.FontSize = S.ColorbarFontSize;
    bar.Label.Interpreter = 'none';
end
