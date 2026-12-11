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
    %       Variants - what is done right after the state is built, in
    %                turn over the opens (default "none"): "nudge" (the
    %                figure one pixel wider and back), "touch" (every
    %                tiled layout's TileSpacing set again), "legends" (every
    %                legend's Location set again)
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
        options.Variants (1,:) string = "none"
        options.Stages (1,1) logical = false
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
    rows = cell(options.Count, 6);
    data = state.Data();
    for k = 1:options.Count
        variant = options.Variants(1 + mod(k - 1, numel(options.Variants)));
        if options.Stages
            app = stagedBuild(stateName, data, [80 60 options.Size]);
        else
            app = state.Build(data, [80 60 options.Size]);
        end
        fig = app.Figure;
        intervene(fig, variant);
        settle(fig, file);
        if options.Stages
            fprintf("  settled: %s\n", stageText(fig));
        end
        before = layoutOf(fig);
        opened = imread(file);
        fig.Position = [80 60 options.Detour];
        settle(fig, file);
        fig.Position = [80 60 options.Size];
        settle(fig, file);
        after = layoutOf(fig);
        resized = imread(file);
        changed = changedShare(opened, resized);
        rows(k, :) = {k, variant, changed, before, after, describeMoves(before, after)};
        fprintf("%s open %d (%s): %.2f %% changed%s\n", stateName, k, variant, 100 * changed, rows{k, 6});
        delete(app);
    end
    report = cell2table(rows, 'VariableNames', {'Open', 'Variant', 'Changed', 'Before', 'After', 'Moves'});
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

function intervene(fig, variant)
    drawnow;
    switch variant
        case "nudge"
            box = fig.Position;
            fig.Position = box + [0 0 1 0];
            drawnow;
            fig.Position = box;
        case "touch"
            for layout = reshape(findall(fig, 'Type', 'tiledlayout'), 1, [])
                spacing = layout.TileSpacing;
                layout.TileSpacing = 'tight';
                drawnow;
                layout.TileSpacing = spacing;
            end
        case "legends"
            for lgd = reshape(findall(fig, 'Type', 'legend'), 1, [])
                lgd.Location = lgd.Location;
            end
        case "query"
            % Read every axes' layout: MATLAB brings it up to date first.
            for ax = reshape(findall(fig, 'Type', 'axes'), 1, [])
                [~] = ax.TightInset;
                [~] = ax.InnerPosition;
            end
        case "units"
            for ax = reshape(findall(fig, 'Type', 'axes'), 1, [])
                units = ax.Units;
                ax.Units = 'pixels';
                [~] = ax.TightInset;
                ax.Units = units;
            end
    end
    drawnow;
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
