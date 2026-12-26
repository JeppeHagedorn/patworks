function startAtZero(ax, limits)
    %startAtZero - Start the y axis at 0 and keep drawn limit lines in view
    %   startAtZero(AX,LIMITS) sets the lower y limit to 0. The upper one
    %   follows the data; when LIMITS holds finite positions of horizontal
    %   lines, it is at least 8 % above the highest of them, because MATLAB
    %   leaves lines drawn with yline out of the automatic limits. Call it
    %   after the last data object. Limits below zero have no place on such
    %   an axis: use patworks.plotting.internal.includeInLimits for them.
    limits = limits(isfinite(limits));
    if isempty(limits)
        ylim(ax, [0 Inf]);
        return
    end
    % The end that Inf stands for: the highest data value.
    method = ax.YLimitMethod;
    ax.YLimitMethod = 'tight';
    top = ax.YLim(2);
    ax.YLimitMethod = method;
    ylim(ax, [0, max(top, 1.08 * max(limits, [], 'all'))]);
end
