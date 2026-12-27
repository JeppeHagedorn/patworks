function placeLogTicks(ax)
    %placeLogTicks - Give the log axes of a plot readable ticks for its limits
    %   patworks.app.internal.placeLogTicks(AX) sets the ticks and labels of
    %   each log axis of AX from its current limits (logTicks). A linear
    %   axis keeps its own. The rule of every app plot with a log axis:
    %   called after each draw and, from the axes' LimitsChangedFcn, after
    %   each zoom or pan; the ticks are set only when they change. A plot
    %   that turns an axis back to linear sets its TickLabelMode to 'auto'
    %   (and its ticks or TickMode).
    %
    %   See also patworks.app.internal.logTicks,
    %       patworks.app.internal.placeLegend, patworks.app.internal.ScatterView

    if ~isgraphics(ax)
        return
    end
    names = {'X', 'Y'};
    for k = 1:2
        name = names{k};
        if ~strcmp(ax.([name 'Scale']), 'log')
            continue
        end
        [ticks, labels] = patworks.app.internal.logTicks(double(ax.([name 'Lim'])));
        if isempty(ticks)
            set(ax, [name 'TickMode'], 'auto', [name 'TickLabelMode'], 'auto');
            continue
        end
        if strcmp(ax.([name 'TickMode']), 'auto') || ~isequal(ax.([name 'Tick']), ticks)
            set(ax, [name 'Tick'], ticks);
        end
        isAuto = strcmp(ax.([name 'TickLabelMode']), 'auto');
        if isempty(labels)
            if ~isAuto
                set(ax, [name 'TickLabelMode'], 'auto');
            end
        elseif isAuto || ~isequal(reshape(string(ax.([name 'TickLabel'])), 1, []), labels)
            set(ax, [name 'TickLabel'], labels);
        end
    end
end
