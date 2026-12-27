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
    %       Trace  - folder for a trace of every open (default "": no
    %                trace, and nothing below is done). Each open writes
    %                a new subfolder <state>-open<kkk> (an existing one is
    %                an error, patworks:tools:TraceExists) holding every
    %                settle frame (<phase>-<nn>.png for opened, detour and
    %                resized), attempts.csv (each export attempt,
    %                exportAppRetrying's AttemptLog), settle.csv (frames,
    %                consecutive matches, seconds and whether each phase
    %                settled) and layout.mat (the layouts compared). An
    %                open that differs by more than 2 % is captured again
    %                about 1, 3 and 8 s later (late-01.png, -03, -08; late.csv:
    %                delay, seconds, changed share against the opened
    %                capture); these observations never change Changed.
    %                Tracing writes more files and, for a differing open,
    %                waits longer, so pick a folder outside the
    %                repository (for example under tempdir).
    %       Show   - make the window visible before the first settle
    %                (default false: hidden, as renderAppGallery)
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
        options.Trace (1,1) string = ""
        options.Show (1,1) logical = false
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
            patworks.app.internal.tracePoint("build"); app = state.Build(data, [80 60 options.Size]); patworks.app.internal.tracePoint("built");
        end
        closeApp = onCleanup(@() delete(app));
        fig = app.Figure;
        if options.Show
            fig.Visible = 'on';
        end
        traceFolder = "";
        if options.Trace ~= ""
            traceFolder = fullfile(options.Trace, sprintf("%s-open%03d", stateName, k));
            if isfolder(traceFolder)
                error('patworks:tools:TraceExists', 'Choose a new trace folder: %s already exists.', traceFolder);
            end
            mkdir(traceFolder);
        end
        first = settle(fig, file, traceFolder, "opened");
        if options.Stages
            fprintf("  settled: %s\n", stageText(fig));
        end
        before = layoutOf(fig);
        detailBefore = detailOf(fig);
        figBefore = round([fig.Position; fig.InnerPosition; fig.OuterPosition]);
        opened = imread(first);
        patworks.app.internal.tracePoint("resize"); fig.Position = [80 60 options.Detour];
        middle = settle(fig, file, traceFolder, "detour");
        detour = imread(middle);
        patworks.app.internal.tracePoint("resize"); fig.Position = [80 60 options.Size];
        last = settle(fig, file, traceFolder, "resized");
        after = layoutOf(fig);
        detailAfter = detailOf(fig);
        figAfter = round([fig.Position; fig.InnerPosition; fig.OuterPosition]);
        resized = imread(last);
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
        if traceFolder ~= ""
            save(fullfile(traceFolder, "layout.mat"), "before", "after", "detailBefore", "detailAfter", ...
                "figBefore", "figAfter", "changed", "moves");
            if changed > 0.02
                % Extra observations are never substituted for the verdict.
                start = tic;
                for delay = [1 3 8]
                    pause(max(0, delay - toc(start)));
                    drawnow;
                    late = capture(fig, file, traceFolder, "late", delay);
                    share = changedShare(opened, imread(late));
                    appendRow(fullfile(traceFolder, "late.csv"), "Delay,Seconds,Changed", ...
                        "%g,%.6f,%.6g", delay, toc(start), share);
                end
            end
        end
        patworks.app.internal.tracePoint("delete"); clear closeApp; patworks.app.internal.tracePoint("deleted")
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

function result = settle(fig, file, traceFolder, phase)
    % As renderAppGallery: drawnow, a short pause, then captures until
    % three in a row match and 1.5 s have passed; gives up after 4 s and
    % six comparisons, or 20 s. The gallery waits longer for quiet
    % (layoutVerdict); AppLayoutStabilityTest calls this 250 times.
    % exportAppRetrying retries a failed export only (Windows runner),
    % never the comparison.
    drawnow;
    pause(0.3);
    drawnow;
    started = tic;
    frame = 1;
    result = capture(fig, file, traceFolder, phase, frame);
    previous = imread(result);
    changes = zeros(1, 0);
    seconds = zeros(1, 0);
    verdict = "waiting";
    while verdict == "waiting"
        drawnow;
        pause(0.2);
        frame = frame + 1;
        result = capture(fig, file, traceFolder, phase, frame);
        image = imread(result);
        changes(end+1) = changedShare(previous, image); %#ok<AGROW>
        seconds(end+1) = toc(started); %#ok<AGROW>
        previous = image;
        [verdict, matches] = layoutVerdict(changes, seconds, Matches=2, Quiet=0, MinSeconds=1.5, ...
            GiveUp=[4 6], MaxSeconds=20);
    end
    if traceFolder ~= ""
        appendRow(fullfile(traceFolder, "settle.csv"), "Phase,Frames,ConsecutiveMatches,Seconds,Settled", ...
            "%s,%d,%d,%.6f,%d", phase, frame, matches, toc(started), verdict == "stable");
    end
end

function result = capture(fig, file, traceFolder, phase, frame)
    result = file;
    if traceFolder == ""
        patworks.app.internal.tracePoint("export"); exportAppRetrying(fig, file); patworks.app.internal.tracePoint("exported");
    else
        result = fullfile(traceFolder, sprintf("%s-%02d.png", phase, frame));
        patworks.app.internal.tracePoint("export"); exportAppRetrying(fig, result, AttemptLog=fullfile(traceFolder, "attempts.csv")); patworks.app.internal.tracePoint("exported");
    end
end

function appendRow(file, header, format, varargin)
    % One CSV row; the header is written with the first row of a new file.
    fresh = ~isfile(file);
    descriptor = fopen(file, 'a');
    if descriptor < 0
        error('patworks:tools:TraceWrite', 'Cannot append to %s.', file);
    end
    closeFile = onCleanup(@() fclose(descriptor));
    if fresh
        fprintf(descriptor, '%s\n', header);
    end
    fprintf(descriptor, format + "\n", varargin{:});
    clear closeFile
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
