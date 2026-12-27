function probeLimits
    % Temporary: what MATLAB's automatic limits do with constant lines.
    say('version %s', version);
    methods = ["tight" "padded" "tickaligned"];
    for kind = ["axes" "uiaxes"]
        for m = methods
            [fig, ax] = fresh(kind, m);
            plot(ax, [5 6], [5 6]);
            before = [ax.XLim ax.YLim];
            hx = xline(ax, 10); hy = yline(ax, 0);
            after = [ax.XLim ax.YLim];
            drawnow; settled = [ax.XLim ax.YLim];
            set([hx hy], 'Visible', 'off'); hidden = [ax.XLim ax.YLim];
            drawnow; hidden2 = [ax.XLim ax.YLim];
            say('%s %s: data %s | lines %s | drawnow %s | invisible %s | drawnow %s', kind, m, ...
                mat2str(before, 5), mat2str(after, 5), mat2str(settled, 5), mat2str(hidden, 5), mat2str(hidden2, 5));
            delete(fig);
        end
    end
    % Properties that could take a constant line out of the limits.
    [fig, ax] = fresh("axes", "padded");
    plot(ax, [5 6], [5 6]);
    hy = yline(ax, 0);
    say('isprop XLimInclude %d YLimInclude %d AffectAutoLimits %d', isprop(hy, 'XLimInclude'), isprop(hy, 'YLimInclude'), isprop(hy, 'AffectAutoLimits'));
    names = properties(hy);
    say('properties: %s', strjoin(names, ' '));
    for name = ["YLimInclude" "XLimInclude" "AffectAutoLimits"]
        try
            before = ax.YLim;
            set(hy, name, 'off');
            say('%s off: %s -> %s', name, mat2str(before, 5), mat2str(ax.YLim, 5));
            drawnow; say('   after drawnow %s', mat2str(ax.YLim, 5));
            set(hy, name, 'on');
        catch err
            say('%s: %s', name, err.message);
        end
    end
    hy.Value = NaN; say('Value NaN: %s', mat2str(ax.YLim, 5));
    hy.Value = 0; say('Value 0 again: %s', mat2str(ax.YLim, 5));
    hy.Parent = []; say('no parent: %s', mat2str(ax.YLim, 5));
    hy.Parent = ax; say('parent again: %s', mat2str(ax.YLim, 5));
    delete(fig);

    % A second object drawn while the limits are manual.
    makers = {@(ax, x, y) plot(ax, x, y, 'o'), @(ax, x, y) scatter(ax, x, y, 30, 'filled'), ...
        @(ax, x, y) patworks.plotting.internal.scatterData(ax, x, y, struct), @(ax, x, y) line(ax, x, y), ...
        @(ax, x, y) bar(ax, x, y), @(ax, x, y) patch(ax, [x fliplr(x)], [y y], 'r'), @(ax, x, y) area(ax, x, y)};
    labels = ["plot" "scatter" "scatterData" "line" "bar" "patch" "area"];
    tricks = ["none" "drawnow" "drawnow-first" "xlim-auto" "axis-auto" "method" "nocallbacks" "twice" "childdirty"];
    for k = 1:numel(makers)
        for withLine = [false true]
            for trick = tricks
                try
                    [fig, ax] = fresh("axes", "padded");
                    makers{k}(ax, [0.1 0.2 0.3], [1 1.5 2]);
                    if withLine, yline(ax, 5); end
                    first = ax.YLim;
                    ax.YLim = first + [-0.1 0.1];
                    if trick == "drawnow-first", drawnow; end
                    makers{k}(ax, [0.5 0.6 4], [2 3 9]);
                    switch trick
                        case "xlim-auto", ylim(ax, 'auto');
                        case "axis-auto", axis(ax, 'auto y');
                        otherwise, ax.YLimMode = 'auto';
                    end
                    switch trick
                        case "drawnow", drawnow;
                        case "nocallbacks", drawnow nocallbacks;
                        case "method", ax.YLimitMethod = 'tight'; ax.YLimitMethod = 'padded';
                        case "twice", ax.YLimMode = 'manual'; ax.YLimMode = 'auto';
                        case "childdirty"
                            for c = reshape(ax.Children, 1, [])
                                if isprop(c, 'YData'), c.YData = c.YData; end
                            end
                    end
                    got = ax.YLim;
                    drawnow; later = ax.YLim;
                    flag = ""; if got(2) < 9, flag = "  <-- MISSED"; end
                    say('second %s line=%d %s: first %s got %s after drawnow %s%s', labels(k), withLine, trick, ...
                        mat2str(first, 5), mat2str(got, 5), mat2str(later, 5), flag);
                    delete(fig);
                catch err
                    say('second %s %s: ERROR %s', labels(k), trick, err.message);
                end
            end
        end
    end

    % The failing case step by step.
    [fig, ax] = fresh("axes", "padded");
    first = patworks.plotting.DistancesPlot([1 2 1.5], X=[0.1 0.3 0.2], ConfidenceLines=[1 5]);
    first.render(ax); show(ax, 'cohort 1');
    second = patworks.plotting.DistancesPlot([9 2 3], X=[4 0.5 0.6], ConfidenceLines=[1 5]);
    second.render(ax); show(ax, 'cohort 2');
    s = getappdata(ax, 'PATworksIncludedLimits'); say('state X %s Y %s lines %d', mat2str(s.XLim, 5), mat2str(s.YLim, 5), numel(s.Lines));
    ax.XLimMode = 'auto'; ax.YLimMode = 'auto'; show(ax, 'auto');
    drawnow; show(ax, 'auto drawnow'); delete(fig);
    [fig, ax] = fresh("axes", "padded");
    first.render(ax); drawnow; second.render(ax); show(ax, 'cohort 2 with drawnow between'); delete(fig);
    [fig, ax] = fresh("axes", "padded");
    first.render(ax); second.render(ax); drawnow; show(ax, 'cohort 2 with drawnow after'); delete(fig);

    % Hidden lines at zero of the app view, points far from zero.
    view = []; %#ok<NASGU>
    try
        fig = uifigure(Visible="off"); g = uigridlayout(fig, [1 1]); t = tiledlayout(uipanel(g), 1, 1);
        view = patworks.app.internal.ScatterView(nexttile(t));
        view.setPoints([50; 51; 52], [70; 71; 72], repmat("Calibration", 3, 1)); show(view.Axes, 'app view, no limits');
        view.setLimitLines(60, 60, "limits"); show(view.Axes, 'app view, limits 60 60');
        view.setZeroLines(true); show(view.Axes, 'app view, zero lines');
        delete(fig);
    catch err
        say('app view: %s', err.message);
    end
    % A constant line that is not positive, on a log axis.
    for v = [-1 0]
        lastwarn('');
        [fig, ax] = fresh("axes", "padded"); plot(ax, [1 100], [1 100]); ax.YScale = 'log'; before = ax.YLim;
        yline(ax, v); drawnow; now = ax.YLim; %#ok<TNOW1>
        say('log axis line %g: %s -> %s warning "%s"', v, mat2str(before, 5), mat2str(now, 5), lastwarn);
        delete(fig);
    end
end

function show(ax, name)
    say('%s: X %s %s Y %s %s', name, mat2str(ax.XLim, 6), ax.XLimMode, mat2str(ax.YLim, 6), ax.YLimMode);
end

function [fig, ax] = fresh(kind, method)
    if kind == "axes"
        fig = figure('Visible', 'off'); ax = axes(fig);
    else
        fig = uifigure('Visible', 'off'); ax = uiaxes(fig);
    end
    hold(ax, 'on');
    ax.XLimitMethod = method; ax.YLimitMethod = method;
end

function say(varargin)
    fprintf('PROBE %s\n', sprintf(varargin{:}));
end
