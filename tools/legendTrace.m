function legendTrace(stateName, count, show)
    % Temporary: when does the legend above the spectra get its height, and what corrects it?
    states = appGalleryStates();
    state = states([states.Name] == stateName);
    data = state.Data();
    for k = 1:count
        app = state.Build(data, [80 60 1024 768]);
        fig = app.Figure;
        fig.Visible = show;
        text = "open " + k + ": built " + heights(fig);
        drawnow;
        text = text + " | drawnow " + heights(fig);
        for s = [0.1 0.3 0.6 1 2]
            pause(s); drawnow;
            text = text + " | +" + s + " " + heights(fig);
        end
        file = tempname + ".png";
        exportapp(fig, file); drawnow;
        text = text + " | export " + heights(fig);
        pause(1); drawnow;
        text = text + " | +1 " + heights(fig);
        if any(str2double(split(heights(fig), ",")) > 30)
            names = ["string" "fontsize" "location" "remake" "padding" "refresh" "figure"];
            order = names(mod((0:6) + k, 7) + 1);
            for name = order
                remedy(fig, name); drawnow;
                now_ = heights(fig);
                pause(0.5); drawnow;
                text = text + " | " + name + " " + now_ + " then " + heights(fig);
                if ~any(str2double(split(heights(fig), ",")) > 30), break, end
            end
            text = "STALE " + text;
        end
        fprintf("%s\n", text);
        delete(app);
    end
end

function text = heights(fig)
    list = strings(1, 0);
    for ax = reshape(findall(fig, 'Type', 'axes'), 1, [])
        if ~isempty(ax.Legend) && isvalid(ax.Legend)
            box = getpixelposition(ax.Legend);
            list(end+1) = string(round(box(4))); %#ok<AGROW>
        end
    end
    text = strjoin(list, ",");
end

function remedy(fig, name)
    if name == "figure"
        fig.Position(3) = fig.Position(3) + 1; drawnow; fig.Position(3) = fig.Position(3) - 1;
        return
    end
    for ax = reshape(findall(fig, 'Type', 'axes'), 1, [])
        lgd = ax.Legend;
        if isempty(lgd) || ~isvalid(lgd), continue, end
        switch name
            case "string"
                old = lgd.String; lgd.String = old + " "; drawnow; lgd.String = old;
            case "fontsize"
                old = lgd.FontSize; lgd.FontSize = old + 1; drawnow; lgd.FontSize = old;
            case "location"
                lgd.Location = 'northeast'; drawnow; lgd.Location = 'northoutside';
            case "remake"
                keys = lgd.PlotChildren; delete(lgd);
                legend(ax, keys, 'Location', 'northoutside', 'Box', 'off', 'Orientation', 'horizontal', 'AutoUpdate', 'off');
            case "padding"
                t = ax.Parent; old = t.Padding; t.Padding = 'loose'; drawnow; t.Padding = old;
            case "refresh"
                refresh(fig);
        end
    end
end
