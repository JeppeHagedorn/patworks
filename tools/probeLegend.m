function probeLegend()
    %probeLegend - Which change makes the legend of the page Next runs right on Linux
    %   Temporary: writes artifacts/legend/*.png and prints sizes. The window
    %   first shows a legend of two entries, then needs four.
    folder = fullfile(pwd, "artifacts", "legend");
    if ~isfolder(folder)
        mkdir(folder);
    end
    states = appGallery.responseSurfaceStates();
    data = states([states.Name] == "surface-next-added").Data();
    names = ["none" "settle"];
    for name = names
        try
            app = patworks.app.ResponseSurface(data.Schema, data.Runs, data.Taste, ResponseNames="Taste", ...
                Goals="maximize", Position=[80 60 1280 800], Visible="off");
            if name == "fresh"
                showPage(app, "goals");
            end
            suggestRuns(app, 3);
            fig = findall(groot, 'Type', 'figure');
            old = progressLegend(fig);
            tell(name, "two entries", old);
            setNextResults(app, [4.2; 3.9; 1.2]);
            addRuns(app);
            lgd = progressLegend(fig);
            fprintf("%s: old legend still there: %d, legends found: %d\n", name, isvalid(old), numel(lgd));
            tell(name, "four entries", lgd);
            change(name, lgd);
            lgd = progressLegend(fig);
            exportapp(fig, fullfile(folder, name + ".png"));
            tell(name, "exported", lgd);
            exportapp(fig, fullfile(folder, name + "-again.png"));
            tell(name, "exported again", lgd);
        catch problem
            fprintf("%s failed: %s\n", name, problem.getReport('extended', 'hyperlinks', 'off'));
        end
        delete(findall(groot, 'Type', 'figure'));
    end
    others = ["surface-next-stop" "surface-next-stale" "surface-goals" "surface-ternary" "surface-confirm" "surface-next-gap"];
    for name = others
        state = states([states.Name] == name);
        app = state.Build(state.Data(), [80 60 1280 800]); %#ok<NASGU>
        fig = findall(groot, 'Type', 'figure');
        exportapp(fig, fullfile(folder, name + ".png"));
        tell(name, "exported", findall(fig, 'Type', 'legend', 'Visible', 'on'));
        delete(findall(groot, 'Type', 'figure'));
    end
    plain(folder);
end

function plain(folder)
    long = {'Run', 'Best so far', 'Range expected before', 'New round'};
    short = {'Run', 'Best so far', 'Range', 'New'};
    for kind = ["once" "same" "sameToggle" "sameRead" "more" "moreToggle" "moreRead" "moreReadDrawn" "fewer" "fewerRead"]
        fig = uifigure('Visible', 'off', 'Position', [50 50 600 450]);
        grid = uigridlayout(fig, [1 1]);
        layout = tiledlayout(uipanel(grid, 'BorderType', 'none'), 1, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
        ax = nexttile(layout, 1);
        hold(ax, 'on');
        lines = gobjects(1, 4);
        for k = 1:4
            lines(k) = plot(ax, 1:3, k + (1:3));
        end
        if kind == "once"
            lgd = newLegend(ax, lines, long);
        elseif startsWith(kind, "same")
            lgd = newLegend(ax, lines, short);
        elseif startsWith(kind, "more")
            lgd = newLegend(ax, lines(1:2), long(1:2));
        else
            lgd = newLegend(ax, lines, long);
        end
        drawnow;
        exportapp(fig, fullfile(folder, "plain-" + kind + "-before.png"));
        if startsWith(kind, "fewer")
            lgd.PlotChildren = lines(1:2);
            lgd.String = short(1:2);
        elseif kind ~= "once"
            lgd.PlotChildren = lines;
            lgd.String = long;
        end
        if contains(kind, "Read")
            lgd.Position;
        end
        if contains(kind, "Toggle") || contains(kind, "Read")
            lgd.NumColumns = 3;
            lgd.NumColumns = 2;
        end
        if endsWith(kind, "Drawn")
            drawnow;
        end
        exportapp(fig, fullfile(folder, "plain-" + kind + ".png"));
        tell("plain " + kind, "exported", lgd);
        delete(fig);
    end
end

function lgd = newLegend(ax, handles, labels)
    T = patworks.app.internal.AppTheme;
    S = patworks.plotting.Style;
    lgd = legend(ax, handles, labels, 'Location', 'southoutside', 'Orientation', 'horizontal', ...
        'NumColumns', 2, 'Box', 'off', 'AutoUpdate', 'off', 'Interpreter', 'none', 'FontName', S.FontName);
    T.styleLegend(lgd, S.LegendFontSize - 1, [14 10]);
    lgd.Layout.Tile = 'south';
end

function change(name, lgd)
    T = patworks.app.internal.AppTheme;
    switch name
        case "settle"
            drawnow; pause(0.5); drawnow;
        case {"remake", "remakeAfterDraw"}
            if name == "remakeAfterDraw"
                drawnow; pause(0.2);
            end
            ax = lgd.Axes;
            handles = lgd.PlotChildren;
            labels = lgd.String;
            delete(lgd);
            if name == "remakeAfterDraw"
                drawnow; pause(0.2);
            end
            newLegend(ax, handles, labels);
        case "columns"
            lgd.NumColumns = 1;
            lgd.NumColumns = 2;
        case "columnsDrawn"
            drawnow; lgd.NumColumns = 1; drawnow; lgd.NumColumns = 2; drawnow;
        case "fontDrawn"
            size1 = lgd.FontSize;
            drawnow; lgd.FontSize = size1 + 1; drawnow; lgd.FontSize = size1; drawnow;
        case "locationDrawn"
            drawnow; lgd.Location = 'northeast'; drawnow; lgd.Layout.Tile = 'south'; drawnow;
        case "tileDrawn"
            drawnow; lgd.Layout.Tile = 'north'; drawnow; lgd.Layout.Tile = 'south'; drawnow;
        case "auto"
            lgd.NumColumnsMode = 'auto';
        case "tokenDrawn"
            drawnow; lgd.ItemTokenSize = [30 18]; drawnow; lgd.ItemTokenSize = T.points([14 10]); drawnow;
        case "vertical"
            lgd.Orientation = 'vertical';
    end
end

function lgd = progressLegend(fig)
    lgd = findall(fig, 'Type', 'legend');
    keep = arrayfun(@(l) string(l.Axes.Tag) == "ProgressPlot", lgd);
    lgd = lgd(keep);
end

function tell(name, when, lgd)
    for k = 1:numel(lgd)
        units = lgd(k).Units;
        lgd(k).Units = 'pixels';
        box = lgd(k).Position;
        lgd(k).Units = units;
        fprintf("%-16s %-15s box %s  columns %d  font %.2f  token %s  %s\n", name, when, mat2str(round(box, 1)), ...
            lgd(k).NumColumns, lgd(k).FontSize, mat2str(round(lgd(k).ItemTokenSize, 1)), strjoin(string(lgd(k).String), " | "));
    end
end
