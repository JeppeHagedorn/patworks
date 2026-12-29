function probeOps()
    % Temporary probe: which graphics calls update a plot at once?
    out = fullfile(pwd, 'probe-out'); if ~isfolder(out), mkdir(out); end
    ops = {
        'nothing',                @(s) []
        'get DisplayName',        @(s) s.k(1).DisplayName
        'set DisplayName',        @(s) set(s.k(1), 'DisplayName', 'other')
        'set LineWidth',          @(s) set(s.k(1), 'LineWidth', 3)
        'set line Visible',       @(s) set(s.k(1), 'Visible', 'off')
        'get XLabel string',      @(s) s.ax.XLabel.String
        'get XLim',               @(s) s.ax.XLim
        'get ax Position',        @(s) s.ax.Position
        'pixelposition legend',   @(s) getpixelposition(s.ax.Legend)
        'get legend FontSize',    @(s) s.ax.Legend.FontSize
        'set legend FontSize',    @(s) set(s.ax.Legend, 'FontSize', 11)
        'get legend Visible',     @(s) s.ax.Legend.Visible
        'get legend String',      @(s) s.ax.Legend.String
        'set legend String',      @(s) set(s.ax.Legend, 'String', {'eleven', 'twelve'})
        'set legend NumColumns',  @(s) set(s.ax.Legend, 'NumColumns', 1)
        'set legend TokenSize',   @(s) set(s.ax.Legend, 'ItemTokenSize', [20 10])
        'delete legend',          @(s) delete(s.ax.Legend)
        'legend other keys',      @(s) legend(s.ax, s.k(3:5), 'Location', 'northoutside', 'Box', 'off', 'Orientation', 'horizontal', 'AutoUpdate', 'off')
        'delete, legend',         @(s) deleteAndMake(s)
        'set PlotChildren',       @(s) set(s.ax.Legend, 'PlotChildren', s.k(3:5))
        'set PlotChildrenSpec',   @(s) set(s.ax.Legend, 'PlotChildrenSpecified', s.k(3:5))
        'icon off',               @(s) iconOff(s.k(1))
        'icon off and on',        @(s) iconSwap(s)
        'enableInteractive',      @(s) patworks.plotting.internal.enableInteractiveLegend(s.ax.Legend)
        'styleLegend',            @(s) patworks.app.internal.AppTheme.styleLegend(s.ax.Legend, 9)
        'nativeNavigation',       @(s) patworks.app.internal.nativeNavigation(s.ax)
        'findall',                @(s) findall(s.fig, 'Type', 'axes')
        };
    for state = ["clean" "dirty"]
        for all5 = [false true]
            for k = 1:size(ops, 1)
                s = scene(all5);
                if state == "dirty", s.line.YData = rand(1, 50) * 3; end
                note = "";
                count = containers.Map({'n', 's'}, {0, ''});
                l = event.listener(s.ax, 'MarkedClean', @(~, ~) counted(count));
                try
                    ops{k, 2}(s);
                catch problem
                    note = "ERROR " + problem.message;
                end
                n = count('n'); delete(l);
                drawnow; pause(0.2); drawnow;
                try, names = strjoin(string(s.ax.Legend.String), ","); box = getpixelposition(s.ax.Legend); catch, names = "-"; box = nan(1, 4); end
                fprintf('OP %-6s all5=%d %-22s forced=%d legend=[%s] %.0fx%.0f %s %s\n', state, all5, ops{k, 1}, n, names, box(3), box(4), note, count('s'));
                if all5 && state == "dirty" && ismember(ops{k, 1}, {'icon off and on', 'nothing', 'legend other keys', 'set PlotChildren', 'set legend String'})
                    exportapp(s.fig, fullfile(out, replace(ops{k, 1}, [" " ","], "_") + ".png"));
                end
                delete(s.fig);
            end
        end
    end
end

function s = scene(all5)
    s.fig = uifigure(Visible='off', Position=[100 100 700 400]);
    t = tiledlayout(s.fig, 1, 1);
    s.ax = nexttile(t);
    s.line = plot(s.ax, rand(1, 50)); hold(s.ax, 'on');
    names = {'All 500 spectra (density)', '20 most atypical (lines)', 'Calibration · 40', 'Test · 20', 'Validation · 11'};
    for k = 1:5, s.k(k) = line(s.ax, NaN, NaN, 'DisplayName', names{k}, 'Color', rand(1, 3)); end
    xlabel(s.ax, 'x');
    keys = s.k(1:2);
    if all5
        keys = s.k;
        for k = 3:5, s.k(k).Annotation.LegendInformation.IconDisplayStyle = 'off'; end
    end
    legend(s.ax, keys, 'Location', 'northoutside', 'Box', 'off', 'Orientation', 'horizontal', 'AutoUpdate', 'off');
    drawnow; pause(0.3); drawnow;
end

function deleteAndMake(s)
    delete(s.ax.Legend);
    legend(s.ax, s.k(3:5), 'Location', 'northoutside', 'Box', 'off', 'Orientation', 'horizontal', 'AutoUpdate', 'off');
end

function iconOff(k)
    k.Annotation.LegendInformation.IconDisplayStyle = 'off';
end

function iconSwap(s)
    for k = 1:2, s.k(k).Annotation.LegendInformation.IconDisplayStyle = 'off'; end
    for k = 3:5, s.k(k).Annotation.LegendInformation.IconDisplayStyle = 'on'; end
end

function counted(count)
    count('n') = count('n') + 1;
    calls = dbstack(1);
    count('s') = strjoin({calls(1:min(6, end)).name}, ' < ');
end
