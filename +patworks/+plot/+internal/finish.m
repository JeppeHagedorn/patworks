function finish(ax, titleText, subtitleText, xText, yText)
    %finish - Title, subtitle and axis labels in the house style
    %   The title says what is shown; the subtitle says of what (model,
    %   preprocessing, data, n). Empty texts are skipped.
    arguments
        ax
        titleText (1,1) string
        subtitleText (1,1) string = ""
        xText (1,1) string = ""
        yText (1,1) string = ""
    end
    S = patworks.plotting.Style;
    if strlength(xText) > 0
        xlabel(ax, xText, 'FontName', S.FontName, 'Interpreter', 'none');
    end
    if strlength(yText) > 0
        ylabel(ax, yText, 'FontName', S.FontName, 'Interpreter', 'none');
    end
    if strlength(subtitleText) > 0
        [t, s] = title(ax, titleText, subtitleText, 'Interpreter', 'none');
        s.FontWeight = 'normal';
        s.Color = [0.38 0.38 0.38];
        s.FontSize = S.AnnotationFontSize + 1;
        s.Interpreter = 'none';
    else
        t = title(ax, titleText, 'Interpreter', 'none');
    end
    t.FontWeight = 'bold';
    t.FontSize = S.TitleFontSize;
    t.FontName = S.FontName;
    ax.TitleHorizontalAlignment = 'left';
end
