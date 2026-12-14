function report = probeAppLayout(stateName, options)
    %probeAppLayout - Open a gallery state many times and compare its layout with a resized one
    %   REPORT = probeAppLayout(STATE) opens the app gallery state STATE
    %   (appGalleryStates) hidden at 1024x768, as renderAppGallery does,
    %   lets it settle and captures it; then resizes it to 1280x800 and
    %   back to 1024x768 and captures it again. A window whose layout
    %   depends on how it was opened differs between the two captures.
    %   REPORT has one row per open: Changed (share of the plot pixels
    %   that differ) and the layout of every axes with a title (pixel
    %   positions of the axes, its title, subtitle and legend) before and
    %   after the resize, so a failure says what moved.
    %
    %   Options:
    %       Count  - number of opens (default 10)
    %       Size   - [width height] of the open (default [1024 768])
    %       Detour - [width height] of the resize detour (default [1280 800])
    %       Stages - for model-pls-cv and class-plsda-cv, build the state
    %                step by step and print the top TightInset and inner
    %                height of every titled axes after each step
    %       Save   - folder: an open that differs by more than 2 % writes
    %                its captures there (<state>-open<k>-opened.png,
    %                -detour.png, -resized.png) (default "": none)
    %
    %   The axes toolbars are hidden for the captures (see hideToolbars).
    %
    %   An open that differs by more than 2 % also lists, under Moves,
    %   where the pixels differ (bounding box) and every property of the
    %   window's graphics that differs between the two captures: axes
    %   limits and ticks, text strings, positions and extents, legend
    %   entries, components' text and positions, grid row heights and
    %   scroll positions, table column widths and first rows.
    %
    %   Example:
    %       r = probeAppLayout("model-pls-cv", Count=3);
    %       r(:, ["Open" "Changed"])
    %
    %   See also renderAppGallery, appGalleryStates
    arguments
        stateName (1,1) string
        options.Count (1,1) double {mustBePositive, mustBeInteger} = 10
        options.Size (1,2) double = [1024 768]
        options.Detour (1,2) double = [1280 800]
        options.Stages (1,1) logical = false
        options.Save (1,1) string = ""
    end
    states = appGalleryStates();
    state = states([states.Name] == stateName);
    if ~isscalar(state)
        error('patworks:tools:ProbeState', 'No gallery state named "%s".', stateName);
    end
    folder = tempname;
    mkdir(folder);
    cleanup = onCleanup(@() rmdir(folder, 's'));
    file = fullfile(folder, "capture.png");
    rows = cell(options.Count, 5);
    data = state.Data();
    for k = 1:options.Count
        if options.Stages
            app = stagedBuild(stateName, data, [80 60 options.Size]);
        else
            app = state.Build(data, [80 60 options.Size]);
        end
        fig = app.Figure;
        hideToolbars(fig);
        settle(fig, file);
        if options.Stages
            fprintf("  settled: %s\n", stageText(fig));
        end
        before = layoutOf(fig);
        detailBefore = detailOf(fig);
        figBefore = round([fig.Position; fig.InnerPosition; fig.OuterPosition]);
        opened = imread(file);
        fig.Position = [80 60 options.Detour];
        settle(fig, file);
        detour = imread(file);
        fig.Position = [80 60 options.Size];
        settle(fig, file);
        after = layoutOf(fig);
        detailAfter = detailOf(fig);
        figAfter = round([fig.Position; fig.InnerPosition; fig.OuterPosition]);
        resized = imread(file);
        changed = changedShare(opened, resized);
        moves = describeMoves(before, after);
        if ~isequal(figBefore, figAfter)
            moves = newline + sprintf("    figure Position/Inner/Outer: %s -> %s", mat2str(figBefore), ...
                mat2str(figAfter)) + moves;
        end
        if changed > 0.02
            moves = moves + newline + "    pixels differ in " + changedBox(opened, resized) + ...
                describeDetails(detailBefore, detailAfter);
            if strlength(options.Save) > 0
                if ~isfolder(options.Save)
                    mkdir(options.Save);
                end
                stem = fullfile(options.Save, sprintf("%s-open%d", stateName, k));
                imwrite(opened, stem + "-opened.png");
                imwrite(detour, stem + "-detour.png");
                imwrite(resized, stem + "-resized.png");
            end
        end
        rows(k, :) = {k, changed, before, after, moves};
        fprintf("%s open %d: %.2f %% changed%s\n", stateName, k, 100 * changed, rows{k, 5});
        delete(app);
    end
    report = cell2table(rows, 'VariableNames', {'Open', 'Changed', 'Before', 'After', 'Moves'});
end

function app = stagedBuild(name, data, position)
    % The gallery state, one step at a time, with the layout after each.
    switch name
        case "model-pls-cv"
            recipe = patworks.Pipeline({patworks.preprocessing.RangeSelector(Start=1100, End=1850), ...
                patworks.preprocessing.SNV()});
            app = patworks.app.Model(data, Recipe=recipe, Position=position, Visible="off");
            fprintf("  opened: %s\n", stageText(app.Figure));
            runCrossValidation(app);
            fprintf("  cv: %s\n", stageText(app.Figure));
            setValue(app, 4);
            fprintf("  value: %s\n", stageText(app.Figure));
        otherwise
            app = patworks.app.Classification(data, Recipe=patworks.Pipeline({patworks.preprocessing.SNV()}), ...
                Position=position, Visible="off");
            fprintf("  opened: %s\n", stageText(app.Figure));
            runCrossValidation(app);
            fprintf("  cv: %s\n", stageText(app.Figure));
            setValue(app, 3);
            fprintf("  value: %s\n", stageText(app.Figure));
    end
end

function text = stageText(fig)
    % "CurvePlot 30/262 ..." : top TightInset / inner height in pixels.
    drawnow;
    text = "";
    pane = findall(fig, 'Tag', 'PlotArea');
    if ~isempty(pane)
        box = pane(1).Position;
        text = sprintf("PlotArea %gx%g  ", round(box(3)), round(box(4)));
        layouts = findall(pane(1), 'Type', 'tiledlayout');
        if ~isempty(layouts)
            units = layouts(1).Units;
            layouts(1).Units = 'pixels';
            outer = layouts(1).OuterPosition;
            layouts(1).Units = units;
            text = text + sprintf("layout %gx%g  ", round(outer(3)), round(outer(4)));
        end
    end
    for ax = reshape(findall(fig, 'Type', 'axes'), 1, [])
        if strlength(string(ax.Tag)) == 0
            continue
        end
        units = ax.Units;
        ax.Units = 'pixels';
        tight = ax.TightInset;
        inner = ax.InnerPosition;
        ax.Units = units;
        text = text + sprintf("%s %g/%g  ", ax.Tag, round(tight(4)), round(inner(4)));
    end
end

function hideToolbars(fig)
    % The axes toolbars ("...", MATLAB's own navigation, which the windows
    % keep for users) are left out of the captures. The browser draws a
    % toolbar over the top right corner of its axes after MATLAB has laid
    % the window out: it takes no room from any tile, title, legend or
    % table (nativeNavigation), MATLAB holds no position for it, and
    % hiding it moves nothing else. Its place in a hidden window follows
    % the browser's own timing (run 49337089377: a toolbar drawn where the
    % axes corner was at the detour size), so it would only add pixels
    % that say nothing about the window's layout. Everything that is laid
    % out (axes, texts, legends, components) is still compared.
    drawnow;
    for ax = reshape(findall(fig, 'Type', 'axes'), 1, [])
        try
            if ~isempty(ax.Toolbar) && isvalid(ax.Toolbar)
                ax.Toolbar.Visible = 'off';
            end
        catch
            % An axes without a toolbar: nothing to hide.
        end
    end
end

function settle(fig, file)
    % As renderAppGallery: drawnow, a short pause, then captures until
    % three in a row match and 1.5 s have passed (at most about 4 s).
    drawnow;
    pause(0.3);
    drawnow;
    started = tic;
    exportapp(fig, file);
    previous = imread(file);
    matches = 0;
    while toc(started) < 4
        drawnow;
        pause(0.2);
        exportapp(fig, file);
        image = imread(file);
        matches = (changedShare(previous, image) <= 0.005) * (matches + 1);
        previous = image;
        if matches >= 2 && toc(started) >= 1.5
            return
        end
    end
end

function share = changedShare(a, b)
    share = 1;
    if isequal(size(a), size(b))
        rows = 1:size(a, 1) - 40;   % not the status bar (times)
        changed = any(abs(double(a(rows, :, :)) - double(b(rows, :, :))) > 24, 3);
        share = nnz(changed) / numel(changed);
    end
end

function layout = layoutOf(fig)
    % Pixel boxes of every titled axes and its decorations.
    layout = struct('Tag', {}, 'Axes', {}, 'Inner', {}, 'Title', {}, 'Subtitle', {}, ...
        'TitleExtent', {}, 'SubtitleExtent', {}, 'Legend', {}, 'Tight', {});
    for ax = reshape(findall(fig, 'Type', 'axes'), 1, [])
        if strlength(string(ax.Title.String)) == 0
            continue
        end
        legendBox = NaN(1, 4);
        if ~isempty(ax.Legend) && isvalid(ax.Legend)
            legendBox = round(getpixelposition(ax.Legend, true));
        end
        units = ax.Units;
        ax.Units = 'pixels';
        inner = round(ax.InnerPosition);
        outer = round(ax.OuterPosition);
        tight = round(ax.TightInset);
        ax.Units = units;
        layout(end+1) = struct('Tag', string(ax.Tag), 'Axes', outer, 'Inner', inner, ... %#ok<AGROW>
            'Title', round(double(ax.Title.Position)), 'Subtitle', round(double(ax.Subtitle.Position)), ...
            'TitleExtent', round(double(ax.Title.Extent), 3), ...
            'SubtitleExtent', round(double(ax.Subtitle.Extent), 3), 'Legend', legendBox, 'Tight', tight);
    end
end

function text = describeMoves(before, after)
    text = "";
    for k = 1:min(numel(before), numel(after))
        for name = ["Axes", "Inner", "Title", "Subtitle", "TitleExtent", "SubtitleExtent", "Legend", "Tight"]
            a = before(k).(name);
            b = after(k).(name);
            if ~isequaln(a, b)
                text = text + newline + sprintf("    %s %s: %s -> %s", before(k).Tag, name, ...
                    mat2str(a), mat2str(b));
            end
        end
    end
end

function text = changedBox(a, b)
    % "rows R1-R2, columns C1-C2 (top left = 1,1)" of the differing pixels.
    text = "sizes " + mat2str(size(a)) + " and " + mat2str(size(b));
    if isequal(size(a), size(b))
        rows = 1:size(a, 1) - 40;
        changed = any(abs(double(a(rows, :, :)) - double(b(rows, :, :))) > 24, 3);
        [r, c] = find(changed);
        if isempty(r)
            text = "no pixels";
        else
            text = sprintf("rows %d-%d, columns %d-%d of %dx%d", min(r), max(r), min(c), max(c), ...
                size(a, 1), size(a, 2));
        end
    end
end

function lines = detailOf(fig)
    % One "path: property = value" line per graphics property that could
    % make a capture differ while the axes boxes stay put.
    lines = strings(0, 1);
    drawnow;
    for ax = reshape(findall(fig, 'Type', 'axes'), 1, [])
        name = "axes " + string(ax.Tag);
        try
            lines = [lines(:); axesDetail(ax, name)]; %#ok<AGROW>
        catch problem
            lines(end+1) = name + ": not read (" + string(problem.message) + ")"; %#ok<AGROW>
        end
    end
    lines = [lines(:); componentDetail(fig)];
end

function lines = axesDetail(ax, name)
    % Limits, ticks, text and legend of one axes.
    lines = [name + ": " + [ ...
        "InnerPosition = " + mat2str(round(getpixelposition(ax, true))); ...
        "Visible = " + string(ax.Visible); ...
        "XLim = " + mat2str(ax.XLim, 6); "YLim = " + mat2str(ax.YLim, 6); ...
        "XTick = " + mat2str(ax.XTick, 6); "YTick = " + mat2str(ax.YTick, 6); ...
        "XTickLabel = " + joinText(ax.XTickLabel); ...
        "YTickLabel = " + joinText(ax.YTickLabel)]];
    if ~isempty(ax.Toolbar) && isvalid(ax.Toolbar)
        lines(end+1) = name + ": Toolbar.Visible = " + string(ax.Toolbar.Visible); %#ok<AGROW>
    end
    texts = findall(ax, 'Type', 'text');
    for k = 1:numel(texts)
        t = texts(k);
        label = name + " text " + string(t.Tag) + "#" + k;
        lines = [lines; label + ": " + [ ...
            "String = " + joinText(t.String); "Visible = " + string(t.Visible); ...
            "Position = " + mat2str(double(t.Position), 4); ...
            "Extent = " + mat2str(round(double(t.Extent), 3))]]; %#ok<AGROW>
    end
    if ~isempty(ax.Legend) && isvalid(ax.Legend)
        lgd = ax.Legend;
        lines = [lines; name + " legend: " + [ ...
            "String = " + joinText(lgd.String); "Visible = " + string(lgd.Visible); ...
            "Location = " + string(lgd.Location); ...
            "Position = " + mat2str(round(getpixelposition(lgd, true)))]]; %#ok<AGROW>
    end
    lines = lines(:);
end

function lines = componentDetail(fig)
    % Position and text of every component, column widths and rows of tables.
    lines = strings(0, 1);
    parts = findall(fig, '-property', 'Layout');
    for k = 1:numel(parts)
        part = parts(k);
        if isa(part, 'matlab.graphics.axis.Axes') || isa(part, 'matlab.graphics.layout.TiledChartLayout')
            continue
        end
        label = string(class(part)) + " " + string(get(part, 'Tag')) + "#" + k;
        try
            lines(end+1) = label + ": Position = " + mat2str(round(getpixelposition(part, true))); %#ok<AGROW>
        catch
            % No pixel position (a grid layout's child of some kinds).
        end
        for property = ["Text", "Value", "Visible", "ColumnWidth", "RowHeight", "ScrollableViewportLocation"]
            if ~isprop(part, property)
                continue
            end
            try
                value = get(part, property);
                if isnumeric(value) || islogical(value)
                    value = mat2str(value, 6);
                elseif iscell(value)
                    value = strjoin(cellfun(@valueText, reshape(value, 1, []), 'UniformOutput', false), ",");
                else
                    value = joinText(value);
                end
                lines(end+1) = label + ": " + property + " = " + value; %#ok<AGROW>
            catch
                % A value without a text form: not compared.
            end
        end
        if isa(part, 'matlab.ui.control.Table')
            lines(end+1) = label + ": Data size = " + mat2str(size(part.Data)); %#ok<AGROW>
            try
                lines(end+1) = label + ": Selection = " + mat2str(part.Selection); %#ok<AGROW>
                data = part.Data;
                if istable(data)
                    data = table2cell(data);
                end
                lines(end+1) = label + ": first rows = " + joinText(string(data(1:min(3, end), :))); %#ok<AGROW>
            catch
                % Cells without a text form: not compared.
            end
        end
    end
    lines = lines(:);
end

function text = valueText(value)
    if isnumeric(value)
        text = mat2str(value, 6);
    else
        text = char(joinText(value));
    end
end

function text = joinText(value)
    text = strjoin(reshape(string(value), 1, []), "|");
end

function text = describeDetails(before, after)
    % The detail lines of one capture that the other lacks.
    text = "";
    gone = setdiff(before, after, 'stable');
    added = setdiff(after, before, 'stable');
    for k = 1:numel(gone)
        text = text + newline + "    opened:  " + gone(k);
    end
    for k = 1:numel(added)
        text = text + newline + "    resized: " + added(k);
    end
end
