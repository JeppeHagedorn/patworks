function report = renderAppGallery(options)
    %renderAppGallery - Capture every registered app state to PNG, with timings
    %   REPORT = renderAppGallery() opens each state of appGalleryStates with
    %   a hidden window, captures it and writes to artifacts/app-gallery:
    %
    %       <state>_<W>x<H>.png        - an "app" state, exportapp of the
    %                                    whole window at each gallery size;
    %                                    W x H is the size of the image
    %       <state>_<W>x<H>_plots.png  - the plot area (the panel tagged
    %                                    PlotArea) cut from that window
    %                                    capture, first size only
    %       <state>_<NN>-<figure>_<W>x<H>.png - each figure of a "figures"
    %                                    state, at its own size, exported
    %                                    until it stops changing
    %                                    (exportSettled)
    %       timings.csv                - one row per capture (one row for a
    %                                    state that failed before capturing)
    %       window-timings.csv         - the Timings table of each window
    %                                    that has one, with a State column
    %       window-phases.csv          - where the draw time of each update
    %                                    went (the window's Phases: State,
    %                                    Action, Phase, Ms)
    %       manifest.json              - states, files, descriptions,
    %                                    timings, errors, MATLAB version,
    %                                    rendererinfo, OS and screen size
    %       index.html                 - contact sheet of all of it
    %
    %   An "app" state is built once per gallery size, in a new window
    %   opened at that size (Build gets the position), so no window is
    %   resized before its capture. It is drawn, given 0.3 s to finish its
    %   layout and drawn again before the capture. Files are named by the
    %   size of the image they hold; the manifest records the size asked
    %   for (RequestedWidth/Height), the window's size (Width/Height) and
    %   the image's (ImageWidth/Height), with a note when they differ.
    %   Build timings are those of the first size.
    %
    %   Layout check: the window is captured (exportapp), then drawn and
    %   captured again every 0.3 s until four comparisons in a row match in
    %   the plot area (at most 0.5 % of its pixels differ) and 3 s have
    %   passed since the last change; the last one is saved. A hidden
    %   window lays out asynchronously, so a first change is normal, and an
    %   intermediate layout (legends with a placeholder size) can hold for
    %   a second or two. The manifest lists every comparison of a capture
    %   (ChangedPercent, CheckedMs). No exportgraphics touches an app
    %   window: it lays a panel out again off-screen at its own size.
    %   A layout not confirmed after 20 s and six comparisons (40 s at most)
    %   keeps its last two captures (<state>_<W>x<H>_unstable-a/-b.png)
    %   and gets a note; it does not fail the state, because hidden CI
    %   windows can keep relaying out where a real display holds still
    %   (tools/ownerCheckApps checks the layout on a real display).
    %
    %   Resize check: for one state per window class (ResizeStates, and
    %   the first state of any other window class) a window is opened at
    %   the first gallery size, settled and captured, resized to the second
    %   size, settled and captured again (<state>_resized_<W>x<H>.png), and
    %   compared with the capture of the window opened at the second size,
    %   above the status bar (which shows times). The manifest records the
    %   changed share of the pixels (Resize.ChangedShare); above
    %   ResizeThreshold (2 %) with every capture settled, the state fails.
    %   With a capture that never settled, the check is reported
    %   ("unsettled"), not failed.
    %
    %   REPORT is a table with one row per state: Name, Kind, Status ("ok"
    %   or "failed"), Files, BuildMs, StartupMs, FirstFrameMs, Message.
    %
    %   A state that fails is recorded (status, error, stack) and the next
    %   state runs. When every state has run and the files are written, an
    %   error patworks:tools:AppGalleryFailed is thrown if any state failed
    %   (ThrowOnFailure=false returns the report instead). CI runs this in
    %   the app-gallery job on every push, and on Windows for a push with
    %   [gallery] in its commit message; see docs/CI.md.
    %
    %   Timings (milliseconds):
    %       BuildMs      - Build: construct the window and drive it to the
    %                      state (data loading is outside, in Data)
    %       StartupMs    - the window's own StartupSeconds (call to first
    %                      drawn window), when it has one
    %       FirstFrameMs - BuildMs plus the first drawnow after it
    %       ResizeDrawMs - the drawnow just before the capture
    %       SettleMs     - time from the first capture until the plot area
    %                      (or the classic figure) stopped changing, without
    %                      the wait that confirms it; NaN when it did not
    %                      settle, and for the _plots images
    %       ExportMs     - exportapp or exportgraphics
    %   The windows are hidden and CI renders in software: compare these
    %   numbers between runs, not with the speed budget. A visible window on
    %   a real display is judged with benchmarkPreprocessingApp.
    %
    %   Options:
    %       OutputFolder   - default artifacts/app-gallery under the
    %                        repository root; existing PNGs there are removed
    %       States         - names of the states to render (default all)
    %       Sizes          - window sizes [W H], one per row, for "app"
    %                        states (default [1280 800; 1024 768])
    %       Registry       - struct array of states (default
    %                        appGalleryStates()); see appGalleryStates
    %       Resolution     - dpi of the classic-figure captures (exportgraphics,
    %                        default 96); app windows are captured with
    %                        exportapp at their own size
    %       Plots          - also save the plot area of "app" states
    %                        (default true)
    %       Warmup         - open and close a throw-away window first, so
    %                        the first state does not pay MATLAB's one-off
    %                        graphics start-up (default true)
    %       ThrowOnFailure - error at the end if a state failed (default true)
    %       ResizeCheck    - run the resize check (default true; needs two
    %                        Sizes)
    %       ResizeStates   - states to resize (default preprocessing-recipe,
    %                        data-curated and predict-chart-time, whose
    %                        table is not scrolled to a selected row); every
    %                        other window class gets its first state
    %       ResizeThreshold - largest changed share of the pixels that
    %                        passes (default 0.02)
    %
    %   Example:
    %       addpath tools
    %       report = renderAppGallery(States="preprocessing-recipe", Sizes=[1024 768]);
    %
    %   See also appGalleryStates, layoutVerdict, exportSettled, exportapp,
    %       benchmarkPreprocessingApp, renderPlotGallery
    arguments
        options.OutputFolder {mustBeTextScalar} = ""
        options.States {mustBeText} = strings(1, 0)
        options.Sizes (:,2) double {mustBeInteger, mustBePositive} = [1280 800; 1024 768]
        options.Registry struct = struct([])
        options.Resolution (1,1) double {mustBePositive} = 96
        options.Plots (1,1) logical = true
        options.Warmup (1,1) logical = true
        options.ThrowOnFailure (1,1) logical = true
        options.ResizeCheck (1,1) logical = true
        options.ResizeStates {mustBeText} = ["preprocessing-recipe", "data-curated", "predict-chart-time"]
        options.ResizeThreshold (1,1) double {mustBeInRange(options.ResizeThreshold, 0, 1)} = 0.02
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    restorePath = onCleanup(@() path(oldPath)); %#ok<NASGU>
    addpath(root);
    addpath(fullfile(root, 'tools'));

    folder = string(options.OutputFolder);
    if strlength(folder) == 0
        folder = fullfile(root, "artifacts", "app-gallery");
    end
    if ~isfolder(folder)
        mkdir(folder);
    end
    states = options.Registry;
    if isempty(states)
        states = appGalleryStates();
    end
    states = reshape(states, 1, []);
    names = [states.Name];
    if numel(unique(names)) ~= numel(names) || ~all(matches(names, regexpPattern("[a-z0-9]+(-[a-z0-9]+)*")))
        error('patworks:tools:AppGalleryRegistry', ...
            'State names must be unique, lower case, digits and hyphens.');
    end
    wanted = reshape(string(options.States), 1, []);
    if ~isempty(wanted)
        unknown = setdiff(wanted, names);
        if ~isempty(unknown)
            error('patworks:tools:UnknownAppGalleryState', ...
                'Unknown state(s): %s. Registered: %s.', strjoin(unknown, ", "), strjoin(names, ", "));
        end
        states = states(ismember(names, wanted));
    end

    % Remove only the images this run will write again (<state>_*.png), so
    % an OutputFolder that holds other files is never cleared.
    for name = [states.Name]
        stale = dir(fullfile(folder, name + "_*.png"));
        for k = 1:numel(stale)
            delete(fullfile(stale(k).folder, stale(k).name));
        end
    end

    oldVisible = get(groot, 'DefaultFigureVisible');
    restoreVisible = onCleanup(@() set(groot, 'DefaultFigureVisible', oldVisible)); %#ok<NASGU>
    set(groot, 'DefaultFigureVisible', 'off');

    environment = describeEnvironment();
    if options.Warmup
        environment.WarmupMs = warmup();
    else
        environment.WarmupMs = NaN;
    end

    results = cell(1, numel(states));
    windowTimings = cell(1, numel(states));
    phaseFile = fullfile(folder, "window-phases.csv");
    if isfile(phaseFile)
        delete(phaseFile);
    end
    for k = 1:numel(states)
        [results{k}, windowTimings{k}] = renderState(states(k), folder, options);
        fprintf("%-30s %-7s build %7.0f ms  first frame %7.0f ms  %d file(s) %s\n", ...
            results{k}.Name, results{k}.Status, results{k}.BuildMs, results{k}.FirstFrameMs, ...
            numel(results{k}.Captures), results{k}.Message);
    end
    if options.ResizeCheck && size(options.Sizes, 1) >= 2
        results = resizeChecks(states, results, folder, options);
    end
    if environment.Renderer.Source == "probe" && any(cellfun(@(r) isstruct(r.Renderer), results))
        first = find(cellfun(@(r) isstruct(r.Renderer), results), 1);
        environment.Renderer = results{first}.Renderer;
    end

    for k = 1:numel(results)
        results{k}.Notes = cellstr(results{k}.Notes);
    end
    failed = cellfun(@(r) r.Status ~= "ok", results);
    writeTimings(folder, results);
    writeWindowTimings(folder, windowTimings);
    manifest = struct('Generated', string(datetime('now', TimeZone='UTC', ...
        Format='yyyy-MM-dd''T''HH:mm:ss''Z''')), ...
        'Environment', environment, 'Sizes', options.Sizes, ...
        'NumStates', numel(results), 'NumFailed', nnz(failed), 'States', {results});
    writeText(fullfile(folder, "manifest.json"), jsonencode(manifest, PrettyPrint=true));
    writeText(fullfile(folder, "index.html"), contactSheet(manifest));

    report = table(column(results, 'Name'), column(results, 'Kind'), column(results, 'Status'), ...
        cellfun(@(r) numel(r.Captures), results).', ...
        column(results, 'BuildMs'), column(results, 'StartupMs'), ...
        column(results, 'FirstFrameMs'), column(results, 'Message'), ...
        'VariableNames', {'Name', 'Kind', 'Status', 'Files', 'BuildMs', 'StartupMs', 'FirstFrameMs', 'Message'});
    fprintf("App gallery: %d state(s), %d failed, written to %s\n", numel(results), nnz(failed), folder);
    if options.ThrowOnFailure && any(failed)
        error('patworks:tools:AppGalleryFailed', '%d of %d app gallery state(s) failed: %s.', ...
            nnz(failed), numel(results), strjoin(report.Name(failed), ", "));
    end
end

function values = column(results, name)
    % One field of every result, as a column (string or double).
    values = cellfun(@(r) r.(name), results, 'UniformOutput', false);
    values = reshape([values{:}], [], 1);
end

% ---- one state ------------------------------------------------------------

function [result, timings] = renderState(state, folder, options)
    result = struct('Name', state.Name, 'Description', state.Description, 'Kind', state.Kind, ...
        'Status', "ok", 'Message', "", 'Stack', "", 'BuildMs', NaN, 'StartupMs', NaN, ...
        'FirstDrawMs', NaN, 'FirstFrameMs', NaN, 'Renderer', [], 'Notes', strings(1, 0), ...
        'Captures', {cell(1, 0)}, 'WindowClass', "", 'Resize', []);
    timings = table();
    before = findall(groot, 'Type', 'figure');
    window = [];
    try
        data = state.Data();
        if state.Kind == "app"
            % A new window at each size, built at that size: a window is
            % never resized before its capture.
            sizes = options.Sizes;
            unstable = strings(1, 0);
            for s = 1:size(sizes, 1)
                [window, measured] = buildWindow(state, data, [80 60 sizes(s, :)]);
                if s == 1
                    result.WindowClass = string(class(window));
                    result = recordBuild(result, measured);
                    timings = windowTimings(state.Name, window);
                    writePhases(folder, state.Name, window);
                    result.Renderer = rendererOf(appFigure(window));
                end
                [captures, notes, stable] = captureApp(state.Name, appFigure(window), folder, ...
                    sizes(s, :), options, s == 1, result.Captures);
                result.Captures = [result.Captures, captures];
                result.Notes = [result.Notes, notes];
                closeWindow(window);
                window = [];
                if ~stable
                    unstable(end+1) = sprintf("%dx%d", sizes(s, 1), sizes(s, 2)); %#ok<AGROW>
                end
            end
            % A layout that never settled is reported (a note and the
            % _unstable-a/-b images), not failed: hidden windows on the CI
            % runner can keep relaying out where a real display holds still
            % (ownerCheckApps on the owner's display is the layout gate).
            if ~isempty(unstable)
                result.Notes(end+1) = "Layout not settled at " + strjoin(unstable, ", ") + ...
                    " (hidden window; see the _unstable-a/-b images)";
            end
        elseif state.Kind == "figures"
            [window, measured] = buildWindow(state, data, []);
            result = recordBuild(result, measured);
            timings = windowTimings(state.Name, window);
            created = setdiff(findall(groot, 'Type', 'figure'), before);
            if isempty(created)
                error('patworks:tools:AppGalleryState', 'Build opened no figure.');
            end
            [result.Captures, result.Renderer, result.Notes] = ...
                captureFigures(state.Name, created, folder, options);
        else
            error('patworks:tools:AppGalleryState', 'Unknown Kind "%s".', state.Kind);
        end
    catch problem
        result.Status = "failed";
        result.Message = string(problem.identifier) + ": " + string(problem.message);
        stack = problem.stack;
        if ~isempty(stack)
            frames = arrayfun(@(s) sprintf('%s:%d', s.name, s.line), ...
                stack(1:min(end, 8)), 'UniformOutput', false);
            result.Stack = strjoin(string(frames), " < ");
        end
    end
    % Close what the state opened, whatever happened.
    closeWindow(window);
    leftover = setdiff(findall(groot, 'Type', 'figure'), before);
    if ~isempty(leftover)
        delete(leftover);
    end
end

function [window, measured] = buildWindow(state, data, position)
    % Build the state (timed) and draw its first frame (timed).
    started = tic;
    if abs(nargin(state.Build)) >= 2
        window = state.Build(data, position);
    else
        % A Build that takes no position: open, then size the window.
        window = state.Build(data);
        if ~isempty(position)
            fig = appFigure(window);
            fig.Position = position;
        end
    end
    measured.BuildMs = 1000 * toc(started);
    drawn = tic;
    drawnow;
    measured.FirstDrawMs = 1000 * toc(drawn);
    measured.StartupMs = NaN;
    if isobject(window) && isprop(window, 'StartupSeconds')
        measured.StartupMs = 1000 * double(window.StartupSeconds);
    end
end

function result = recordBuild(result, measured)
    result.BuildMs = measured.BuildMs;
    result.FirstDrawMs = measured.FirstDrawMs;
    result.FirstFrameMs = measured.BuildMs + measured.FirstDrawMs;
    result.StartupMs = measured.StartupMs;
end

function timings = windowTimings(name, window)
    timings = table();
    if isobject(window) && isprop(window, 'Timings') && istable(window.Timings)
        timings = window.Timings;
        timings = addvars(timings, repmat(name, height(timings), 1), ...
            'Before', 1, 'NewVariableNames', 'State');
    end
end

function writePhases(folder, name, window)
    % Where the draw time of each update went (AppWindow.Phases), appended
    % to window-phases.csv with a State column.
    if ~(isobject(window) && isprop(window, 'Phases') && istable(window.Phases)) || ...
            isempty(window.Phases)
        return
    end
    phases = window.Phases;
    phases = addvars(phases, repmat(name, height(phases), 1), 'Before', 1, 'NewVariableNames', 'State');
    file = fullfile(folder, "window-phases.csv");
    writetable(phases, file, WriteMode="append", WriteVariableNames=~isfile(file));
end

function closeWindow(window)
    try
        if isobject(window) && isvalid(window)
            delete(window);
        end
    catch
    end
end

function fig = appFigure(window)
    if isa(window, 'matlab.ui.Figure')
        fig = window;
    elseif isobject(window) && isprop(window, 'Figure')
        fig = window.Figure;
    else
        error('patworks:tools:AppGalleryState', ...
            'An "app" state must return a figure or an object with a Figure property.');
    end
    if ~isscalar(fig) || ~isvalid(fig)
        error('patworks:tools:AppGalleryState', 'The app window is not open.');
    end
end

function [captures, notes, stable] = captureApp(name, fig, folder, requested, options, withPlots, earlier)
    % One window built at REQUESTED: wait until its plot area stops
    % changing, save that window capture (named by the size of the image,
    % not the size asked for) and, for the first size, the plot area cut
    % from it. Only exportapp is used on an app window: exportgraphics
    % lays a panel out again off-screen at its own size, so it neither
    % shows what the window shows nor leaves the window alone.
    captures = cell(1, 0);
    notes = strings(1, 0);
    drawn = tic;
    drawnow;
    drawMs = 1000 * toc(drawn);
    pause(0.3);
    drawnow;
    [stable, settleMs, image, exportMs, note, pane, checks] = ...
        waitForStableWindow(name, fig, folder, requested);
    if strlength(note) > 0
        notes(end+1) = note;
    end
    actual = fig.Position(3:4);
    imageSize = [size(image, 2), size(image, 1)];
    file = sprintf("%s_%dx%d.png", name, imageSize(1), imageSize(2));
    taken = cellfun(@(c) c.File, earlier, 'UniformOutput', false);
    suffix = 1;
    while any(strcmp([taken{:}], file))
        suffix = suffix + 1;
        file = sprintf("%s_%dx%d-%d.png", name, imageSize(1), imageSize(2), suffix);
    end
    imwrite(image, fullfile(folder, file));
    captures{1} = captureRecord(file, "window", requested, actual, folder, drawMs, exportMs);
    captures{1}.SettleMs = settleMs;
    captures{1}.Stable = stable;
    captures{1}.ChangedPercent = round(100 * checks.Changes, 2);
    captures{1}.CheckedMs = round(1000 * checks.Seconds);
    if any(abs(imageSize - requested) > 1) || any(abs(actual - requested) > 1)
        notes(end+1) = sprintf("Asked for %dx%d: the window is %dx%d and the image %dx%d.", ...
            requested(1), requested(2), round(actual(1)), round(actual(2)), imageSize(1), imageSize(2));
    end
    if options.Plots && withPlots
        part = [];
        if ~isempty(pane)
            part = cropTo(image, pane);
        end
        if isempty(part)
            notes(end+1) = "No plot area (a panel tagged PlotArea) to cut from the window.";
        else
            plots = sprintf("%s_%dx%d_plots.png", name, imageSize(1), imageSize(2));
            imwrite(part, fullfile(folder, plots));
            captures{end+1} = captureRecord(plots, "plots", requested, [NaN NaN], folder, NaN, 0);
            captures{end}.Stable = stable;   % cut from the window capture
        end
    end
end

function [stable, settleMs, image, exportMs, note, pane, checks] = waitForStableWindow(name, fig, folder, requested)
    % Capture the window (exportapp), then repeat (drawnow, 0.3 s in which
    % the window's timers work, capture) until layoutVerdict, with its defaults, calls the plot area
    % (the panel tagged PlotArea, else the whole window) stable: four
    % matches in a row and 3 s of quiet. A hidden window lays out
    % asynchronously, so a first difference is normal, and an intermediate
    % layout (titles and legends measured before the fonts) can hold for a
    % few captures: with three in a row and 1.5 s, four pictures were saved
    % as stable with the legend box at its placeholder size. It gives up
    % after 20 s and six comparisons, never on time alone: one comparison
    % can take seconds on a loaded runner. IMAGE is the last capture;
    % SETTLEMS the time from the first capture to the last change; PANE the
    % plot area rows and columns ({} without one); CHECKS the changed share
    % (Changes) and the time since the first capture (Seconds) of every
    % comparison. When it does not settle, the last two captures are kept
    % as <state>_<W>x<H>_unstable-a.png and -b.png, with a note.
    %
    % The plot area is located once, before the loop: getpixelposition
    % asks MATLAB for a layout, so calling it between captures would
    % disturb the very layout this measures.
    stable = true;
    settleMs = NaN;
    note = "";
    file = fullfile(folder, name + "_window-check.png");
    cleanup = onCleanup(@() deleteFiles(file));
    [image, exportMs] = captureWindow(fig, file);
    started = tic;
    pane = plotPane(fig, image);
    region = pane;
    if isempty(region)
        region = {1:size(image, 1), 1:size(image, 2)};
    end
    previous = image;
    checks = struct('Changes', zeros(1, 0), 'Seconds', zeros(1, 0));
    while true
        drawnow;
        letTimersRun(fig, 0.3);
        [image, exportMs] = captureWindow(fig, file);
        [~, changed] = sameImage(cropTo(previous, region), cropTo(image, region));
        checks.Changes(end+1) = changed;
        checks.Seconds(end+1) = toc(started);
        [verdict, matches, lastChange] = layoutVerdict(checks.Changes, checks.Seconds);
        if verdict == "stable"
            settleMs = 1000 * lastChange;
            return
        elseif verdict == "stopped"
            break
        end
        previous = image;
    end
    stable = false;
    if matches == 0
        what = "the plot area was still changing";
    else
        what = sprintf("the layout was not confirmed (last %d of %d comparisons match)", ...
            matches, numel(checks.Changes));
    end
    stem = sprintf("%s_%dx%d_unstable", name, requested(1), requested(2));
    imwrite(previous, fullfile(folder, stem + "-a.png"));
    imwrite(image, fullfile(folder, stem + "-b.png"));
    note = sprintf("Layout check at %dx%d: %s after %.1f s (%s-a.png, %s-b.png; changed %% of the plot area per comparison: %s).", ...
        requested(1), requested(2), what, checks.Seconds(end), stem, stem, ...
        strjoin(compose("%.1f", 100 * checks.Changes), " "));
end

function part = cropTo(image, region)
    % IMAGE cut to REGION; empty when the image is smaller than the region.
    part = [];
    if size(image, 1) >= region{1}(end) && size(image, 2) >= region{2}(end)
        part = image(region{:}, :);
    end
end

function [image, exportMs] = captureWindow(fig, file)
    exported = tic;
    exportAppRetrying(fig, file);   % retries a failed export only
    exportMs = 1000 * toc(exported);
    image = imread(file);
end

function region = plotPane(fig, image)
    % Rows and columns of IMAGE (a capture of FIG) that show the panel
    % tagged PlotArea, or {} when there is none. The capture may be scaled
    % against the figure's pixel size; pixel positions count from the
    % bottom left, image rows from the top.
    region = {};
    pane = findall(fig, 'Tag', 'PlotArea');
    if isempty(pane)
        return
    end
    box = getpixelposition(pane(1), true);
    extent = fig.Position(3:4);
    scale = [size(image, 2), size(image, 1)] ./ extent;
    left = max(1, floor(box(1) * scale(1)) + 1);
    right = min(size(image, 2), floor((box(1) + box(3)) * scale(1)));
    top = max(1, size(image, 1) - floor((box(2) + box(4)) * scale(2)) + 1);
    bottom = min(size(image, 1), size(image, 1) - floor(box(2) * scale(2)));
    if right > left && bottom > top
        region = {top:bottom, left:right};
    end
end

function [tf, fraction] = sameImage(a, b)
    % At most 0.5 % of the pixels differ by more than 24 levels; FRACTION
    % is the changed share (1 when the sizes differ or an image is empty).
    fraction = 1;
    if ~isempty(a) && isequal(size(a), size(b))
        changed = any(abs(double(a) - double(b)) > 24, 3);
        fraction = nnz(changed) / numel(changed);
    end
    tf = fraction <= 0.005;
end

function deleteFiles(files)
    for file = files
        if isfile(file)
            delete(file);
        end
    end
end

function [captures, renderer, notes] = captureFigures(name, figures, folder, options)
    % Oldest figure first, as the inspector opened them. Each is exported
    % until it stops changing: the first export of a hidden figure can show
    % a legend box measured before the fonts were known.
    notes = strings(1, 0);
    numbers = arrayfun(@figureNumber, figures);
    [~, order] = sort(numbers);
    figures = figures(order);
    captures = cell(1, numel(figures));
    renderer = rendererOf(figures(1));
    for k = 1:numel(figures)
        fig = figures(k);
        label = lower(regexprep(string(fig.Name), "[^A-Za-z0-9]+", "-"));
        label = regexprep(label, "^-+|-+$", "");
        if strlength(label) == 0
            label = "figure";
        end
        if strlength(label) > 40
            label = extractBetween(label, 1, 40);
        end
        % In pixels, whatever Units the inspector gave the figure.
        pixels = getpixelposition(fig);
        actual = pixels(3:4);
        file = sprintf("%s_%02d-%s_%dx%d.png", name, k, label, round(actual(1)), round(actual(2)));
        drawn = tic;
        drawnow;
        drawMs = 1000 * toc(drawn);
        [settled, settleMs, exportMs] = exportSettled(fig, fullfile(folder, file), options.Resolution);
        captures{k} = captureRecord(file, "figure", [NaN NaN], actual, folder, drawMs, exportMs);
        captures{k}.SettleMs = settleMs;
        captures{k}.Stable = settled;
        if ~settled
            notes(end+1) = file + ": the picture was still changing at the last export."; %#ok<AGROW>
        end
        captures{k}.Figure = string(fig.Name);
    end
end

function number = figureNumber(fig)
    number = Inf;
    if ~isempty(fig.Number)
        number = double(fig.Number);
    end
end

function capture = captureRecord(file, what, requested, actual, folder, drawMs, exportMs)
    imageSize = [NaN NaN];
    try
        info = imfinfo(fullfile(folder, file));
        imageSize = [info.Width, info.Height];
    catch
    end
    capture = struct('File', string(file), 'What', string(what), ...
        'RequestedWidth', requested(1), 'RequestedHeight', requested(2), ...
        'Width', round(actual(1)), 'Height', round(actual(2)), ...
        'ImageWidth', imageSize(1), 'ImageHeight', imageSize(2), ...
        'ResizeDrawMs', drawMs, 'ExportMs', exportMs, 'SettleMs', NaN, 'Figure', "", 'Stable', true, ...
        'ChangedPercent', zeros(1, 0), 'CheckedMs', zeros(1, 0));
end

% ---- resize check ---------------------------------------------------------

function results = resizeChecks(states, results, folder, options)
    % One state per window class: those named in ResizeStates, then the
    % first state of every class none of them covers.
    classes = reshape(column(results, 'WindowClass'), 1, []);
    names = reshape(column(results, 'Name'), 1, []);
    usable = reshape(cellfun(@(r) r.Status == "ok" && r.Kind == "app", results), 1, []) & ...
        strlength(classes) > 0;
    chosen = find(usable & ismember(names, string(options.ResizeStates)));
    for k = find(usable)
        if ~any(classes(chosen) == classes(k))
            chosen(end+1) = k; %#ok<AGROW>
        end
    end
    for k = sort(chosen)
        check = resizeCheck(states(k), results{k}, folder, options);
        results{k}.Resize = check;
        fprintf("%-30s resize %dx%d -> %dx%d: %s, %.2f %% changed%s\n", results{k}.Name, ...
            check.From(1), check.From(2), check.To(1), check.To(2), check.Status, ...
            100 * check.ChangedShare, messageSuffix(check.Message));
        if check.Status == "failed"
            results{k}.Status = "failed";
            results{k}.Message = strtrim(results{k}.Message + " Resize check: " + check.Message);
        elseif check.Status ~= "ok"
            results{k}.Notes(end+1) = "Resize check " + check.Status + ": " + check.Message;
        end
    end
end

function text = messageSuffix(message)
    text = "";
    if strlength(message) > 0
        text = " (" + message + ")";
    end
end

function check = resizeCheck(state, result, folder, options)
    % Open at the first size, settle, resize to the second, settle, and
    % compare with the capture of the window opened at the second size.
    from = options.Sizes(1, :);
    to = options.Sizes(2, :);
    check = struct('From', from, 'To', to, 'File', "", 'Reference', "", ...
        'ChangedShare', NaN, 'Threshold', options.ResizeThreshold, 'Settled', false, ...
        'Status', "skipped", 'Message', "");
    reference = [];
    for c = 1:numel(result.Captures)
        capture = result.Captures{c};
        if capture.What == "window" && capture.RequestedWidth == to(1) && capture.RequestedHeight == to(2)
            reference = capture;
        end
    end
    if isempty(reference)
        check.Message = sprintf("no capture opened at %dx%d to compare with", to(1), to(2));
        return
    end
    check.Reference = reference.File;
    before = findall(groot, 'Type', 'figure');
    window = [];
    try
        data = state.Data();
        window = buildWindow(state, data, [80 60 from]);
        fig = appFigure(window);
        drawnow;
        pause(0.3);
        drawnow;
        openedStable = waitForStableWindow(state.Name + "_resize-from", fig, folder, from);
        fig.Position = [80 60 to];
        drawnow;
        pause(0.3);
        drawnow;
        [resizedStable, ~, image] = waitForStableWindow(state.Name + "_resized", fig, folder, to);
        check.File = sprintf("%s_resized_%dx%d.png", state.Name, size(image, 2), size(image, 1));
        imwrite(image, fullfile(folder, check.File));
        expected = imread(fullfile(folder, reference.File));
        check.Settled = openedStable && resizedStable && reference.Stable;
        if ~isequal(size(image), size(expected))
            check.Message = sprintf("the resized capture is %dx%d, the reference %dx%d", ...
                size(image, 2), size(image, 1), size(expected, 2), size(expected, 1));
        else
            % The status bar shows times, which differ between two windows.
            T = patworks.app.internal.AppTheme;
            rows = size(image, 1) - ceil(T.StatusHeight * size(image, 1) / max(1, fig.Position(4)));
            [~, share] = sameImage(image(1:rows, :, :), expected(1:rows, :, :));
            check.ChangedShare = share;
            if share <= options.ResizeThreshold
                check.Status = "ok";
            elseif check.Settled
                check.Status = "failed";
                check.Message = sprintf("%.1f %% of the window differs from one opened at %dx%d (%s vs %s; threshold %.1f %%)", ...
                    100 * share, to(1), to(2), check.File, reference.File, 100 * options.ResizeThreshold);
            else
                check.Status = "unsettled";
                check.Message = sprintf("%.1f %% differs, but a capture never settled (hidden window)", 100 * share);
            end
        end
    catch problem
        check.Status = "failed";
        check.Message = string(problem.identifier) + ": " + string(problem.message);
    end
    closeWindow(window);
    leftover = setdiff(findall(groot, 'Type', 'figure'), before);
    if ~isempty(leftover)
        delete(leftover);
    end
end

% ---- environment ----------------------------------------------------------

function environment = describeEnvironment()
    os = string(computer);
    if isfile('/etc/os-release')
        text = string(fileread('/etc/os-release'));
        pretty = regexp(text, 'PRETTY_NAME="([^"]*)"', 'tokens', 'once');
        if ~isempty(pretty)
            os = string(pretty{1}) + " (" + os + ")";
        end
    elseif ispc
        [~, osVersion] = system('ver');
        os = strtrim(string(osVersion)) + " (" + os + ")";
    elseif ismac
        [~, osVersion] = system('sw_vers -productVersion');
        os = "macOS " + strtrim(string(osVersion)) + " (" + os + ")";
    end
    screen = get(groot, 'ScreenSize');
    environment = struct('MATLAB', string(version), 'Release', string(version('-release')), ...
        'OS', os, 'ScreenSize', screen(3:4), ...
        'Display', string(getenv('DISPLAY')), ...
        'Commit', string(getenv('GITHUB_SHA')), 'Runner', string(getenv('RUNNER_OS')), ...
        'Renderer', probeRenderer(), 'WarmupMs', NaN);
end

function renderer = probeRenderer()
    % rendererinfo of a throw-away hidden uifigure; replaced by that of the
    % first app window when one opens.
    renderer = struct('Source', "probe", 'GraphicsRenderer', "", 'Vendor', "", ...
        'Version', "", 'RendererDevice', "", 'Details', "");
    fig = [];
    try
        fig = uifigure('Visible', 'off');
        renderer = rendererOf(fig);
        renderer.Source = "probe";
    catch problem
        renderer.Details = "rendererinfo failed: " + string(problem.message);
    end
    if ~isempty(fig) && isvalid(fig)
        delete(fig);
    end
end

function renderer = rendererOf(fig)
    renderer = struct('Source', "window", 'GraphicsRenderer', "", 'Vendor', "", ...
        'Version', "", 'RendererDevice', "", 'Details', "");
    try
        ax = findall(fig, 'Type', 'axes');
        temporary = isempty(ax);
        if temporary
            ax = axes(fig);
        end
        info = rendererinfo(ax(1));
        if temporary
            delete(ax);
        end
        for field = ["GraphicsRenderer", "Vendor", "Version", "RendererDevice"]
            if isfield(info, field)
                renderer.(field) = string(info.(field));
            end
        end
        if isfield(info, 'Details')
            renderer.Details = string(jsonencode(info.Details));
        end
    catch problem
        renderer.Details = "rendererinfo failed: " + string(problem.message);
    end
end

function ms = warmup()
    started = tic;
    try
        fig = uifigure('Visible', 'off', 'Position', [100 100 400 300]);
        ax = axes(uipanel(fig, 'Position', [1 1 400 300]));
        plot(ax, 1:10, (1:10) .^ 2);
        uilabel(fig, 'Text', 'warm-up');
        drawnow;
        delete(fig);
    catch
    end
    ms = 1000 * toc(started);
end

% ---- output files ---------------------------------------------------------

function writeTimings(folder, results)
    rows = cell(0, 16);
    for k = 1:numel(results)
        r = results{k};
        if isempty(r.Captures)
            rows(end+1, :) = {r.Name, r.Kind, r.Status, "", "", NaN, NaN, NaN, NaN, ...
                r.BuildMs, r.StartupMs, r.FirstDrawMs, r.FirstFrameMs, NaN, NaN, NaN}; %#ok<AGROW>
        end
        for c = 1:numel(r.Captures)
            p = r.Captures{c};
            rows(end+1, :) = {r.Name, r.Kind, r.Status, p.File, p.What, ...
                p.RequestedWidth, p.RequestedHeight, p.Width, p.Height, ...
                r.BuildMs, r.StartupMs, r.FirstDrawMs, r.FirstFrameMs, ...
                p.ResizeDrawMs, p.SettleMs, p.ExportMs}; %#ok<AGROW>
        end
    end
    timings = cell2table(rows, 'VariableNames', {'State', 'Kind', 'Status', 'File', 'What', ...
        'RequestedWidth', 'RequestedHeight', 'Width', 'Height', 'BuildMs', 'StartupMs', ...
        'FirstDrawMs', 'FirstFrameMs', 'ResizeDrawMs', 'SettleMs', 'ExportMs'});
    writetable(timings, fullfile(folder, "timings.csv"));
end

function writeWindowTimings(folder, windowTimings)
    present = windowTimings(~cellfun(@isempty, windowTimings));
    file = fullfile(folder, "window-timings.csv");
    if isempty(present)
        writeText(file, "State,Action,Step,ComputeMs,DrawMs,TotalMs" + newline);
        return
    end
    try
        writetable(vertcat(present{:}), file);
    catch
        % Windows with different Timings columns: one block per state.
        writeText(file, "");
        for k = 1:numel(present)
            writetable(present{k}, file, WriteMode="append", WriteVariableNames=true);
        end
    end
end

function writeText(file, text)
    fid = fopen(file, 'w', 'n', 'UTF-8');
    if fid < 0
        error('patworks:tools:AppGalleryWrite', 'Cannot write %s.', file);
    end
    closeFile = onCleanup(@() fclose(fid)); %#ok<NASGU>
    fprintf(fid, "%s", text);
end

function html = contactSheet(manifest)
    env = manifest.Environment;
    parts = strings(0, 1);
    parts(end+1) = "<!DOCTYPE html><html lang=""en""><head><meta charset=""utf-8"">" + ...
        "<title>PATworks app gallery</title><style>" + ...
        "body{font-family:Helvetica,Arial,sans-serif;margin:24px;color:#222;background:#fff}" + ...
        "h1{font-size:22px}h2{font-size:17px;margin:28px 0 4px}" + ...
        "p.meta,p.desc{margin:2px 0;color:#555;font-size:13px}" + ...
        ".failed{color:#E15759;font-weight:bold}" + ...
        ".shots{display:flex;flex-wrap:wrap;gap:12px;margin-top:8px}" + ...
        "figure{margin:0}figcaption{font-size:12px;color:#555}" + ...
        "img{max-width:640px;border:1px solid #ccc}" + ...
        "</style></head><body>";
    parts(end+1) = "<h1>PATworks app gallery</h1>";
    parts(end+1) = "<p class=""meta"">" + escape(sprintf( ...
        "%s | MATLAB %s | %s | renderer %s %s | screen %dx%d | commit %s | %d state(s), %d failed", ...
        manifest.Generated, env.MATLAB, env.OS, env.Renderer.GraphicsRenderer, ...
        env.Renderer.RendererDevice, env.ScreenSize(1), env.ScreenSize(2), env.Commit, ...
        manifest.NumStates, manifest.NumFailed)) + "</p>";
    parts(end+1) = "<p class=""meta"">Hidden windows, CI software rendering: timings are relative only.</p>";
    for k = 1:numel(manifest.States)
        r = manifest.States{k};
        parts(end+1) = "<h2 id=""" + r.Name + """>" + escape(r.Name) + "</h2>"; %#ok<AGROW>
        parts(end+1) = "<p class=""desc"">" + escape(r.Description) + "</p>"; %#ok<AGROW>
        parts(end+1) = "<p class=""meta"">" + escape(sprintf( ...
            "%s | build %.0f ms | first frame %.0f ms | window start-up %.0f ms", ...
            r.Kind, r.BuildMs, r.FirstFrameMs, r.StartupMs)) + "</p>"; %#ok<AGROW>
        if r.Status ~= "ok"
            parts(end+1) = "<p class=""failed"">FAILED: " + escape(r.Message) + "</p>"; %#ok<AGROW>
        end
        for note = reshape(string(r.Notes), 1, [])
            parts(end+1) = "<p class=""meta"">Note: " + escape(note) + "</p>"; %#ok<AGROW>
        end
        if isstruct(r.Resize)
            z = r.Resize;
            parts(end+1) = "<p class=""meta"">" + escape(sprintf( ...
                "Resize check %dx%d → %dx%d: %s, %.2f %% of the window changed against %s (threshold %.0f %%)", ...
                z.From(1), z.From(2), z.To(1), z.To(2), z.Status, 100 * z.ChangedShare, ...
                z.Reference, 100 * z.Threshold)) + "</p>"; %#ok<AGROW>
        end
        parts(end+1) = "<div class=""shots"">"; %#ok<AGROW>
        for c = 1:numel(r.Captures)
            p = r.Captures{c};
            settled = "layout not settled";
            if p.Stable && p.What == "plots"
                settled = "cut from the settled window";
            elseif p.Stable
                settled = sprintf("layout settled in %.0f ms", p.SettleMs);
            end
            caption = sprintf("%s (%dx%d px image, %s, export %.0f ms)", p.File, ...
                p.ImageWidth, p.ImageHeight, settled, p.ExportMs);
            parts(end+1) = "<figure><a href=""" + p.File + """><img src=""" + p.File + ...
                """ alt=""" + escape(p.File) + """></a><figcaption>" + escape(caption) + ...
                "</figcaption></figure>"; %#ok<AGROW>
        end
        parts(end+1) = "</div>"; %#ok<AGROW>
    end
    parts(end+1) = "</body></html>";
    html = strjoin(parts, newline) + newline;
end

function text = escape(text)
    text = replace(string(text), ["&", "<", ">", """"], ["&amp;", "&lt;", "&gt;", "&quot;"]);
end
