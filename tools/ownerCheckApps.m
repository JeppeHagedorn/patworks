function summary = ownerCheckApps(options)
    %ownerCheckApps - Check the app windows on a real display in one call
    %   SUMMARY = ownerCheckApps() runs the checks that the windowless CI
    %   cannot do, or does slowly, and writes everything to
    %   artifacts/owner-check/: summary.txt (paste this back), the PNGs and
    %   the benchmark CSVs. Run it from the repository root:
    %
    %       patworks.setup; addpath tools; ownerCheckApps
    %
    %   It prints its progress. It has three parts, each with an option to
    %   turn it off:
    %       Tests     - the app test classes (AppPreprocessingTest,
    %                   AppDataTest, CurationTest, AppSpectraViewTest,
    %                   AppWindowTest, AppGalleryTest, GuiIndependenceTest),
    %                   with the failure diagnostics
    %       Layout    - opens the recipe, preview, dense-editing, dense-settled
    %                   and test-cohort windows of Preprocessing, the curated and
    %                   dense Data windows and VariableSelection after a run
    %                   visibly at 1024x768 and 1280x800, captures each one
    %                   up to eight times 0.25 s apart (stopping once two
    %                   comparisons in a row are unchanged) and reports the share of
    %                   pixels that changed between captures (a settled
    %                   window shows 0; a capture counts only once its axes
    %                   hold drawn pixels, else "plots not captured"); then opens at 1280x800, resizes to
    %                   1024x768 and compares with the window built at
    %                   1024x768 (resize keeps the layout). Look at the PNGs of
    %                   dense-settled and variable-selection-run too: their
    %                   legends change after the first frame, and each must hold
    %                   its text, with no text over another and no empty band
    %                   between a title and its info line
    %       Benchmark - benchmarkPreprocessingApp on this machine
    %
    %   Windows open and close by themselves; don't click in them while it
    %   runs. It takes a few minutes, most of it the tests.
    %
    %   See also renderAppGallery, benchmarkPreprocessingApp.

    arguments
        options.Tests (1,1) logical = true
        options.Layout (1,1) logical = true
        options.Benchmark (1,1) logical = true
        options.OutputFolder {mustBeTextScalar} = fullfile("artifacts", "owner-check")
    end

    folder = string(options.OutputFolder);
    if ~isfolder(folder)
        mkdir(folder);
    end
    lines = ["ownerCheckApps " + string(datetime("now", Format="yyyy-MM-dd HH:mm"))
        "MATLAB " + string(version) + " on " + string(computer)
        "Commit " + commitId()
        "Renderer " + rendererName()
        ""];

    if options.Tests
        fprintf('ownerCheckApps: running the app tests (the slowest part; Tests=false skips it)\n');
        lines = [lines; runAppTests()];
    end
    if options.Layout
        fprintf('ownerCheckApps: layout check (windows open and close by themselves)\n');
        lines = [lines; checkLayout(folder)];
    end
    if options.Benchmark
        fprintf('ownerCheckApps: running benchmarkPreprocessingApp\n');
        lines = [lines; "== Benchmark (benchmarkPreprocessingApp)"];
        report = benchmarkPreprocessingApp();
        lines = [lines; splitlines(string(formattedDisplayText(report)))];
    end

    summary = strjoin(lines, newline);
    writelines(lines, fullfile(folder, "summary.txt"));
    fprintf('%s\n\nWritten to %s\n', summary, fullfile(folder, "summary.txt"));
end


function lines = runAppTests()
    names = ["AppPreprocessingTest" "AppDataTest" "CurationTest" "AppSpectraViewTest" ...
        "AppWindowTest" "AppGalleryTest" "GuiIndependenceTest"];
    files = fullfile("tests", names + ".m");
    results = runtests(cellstr(files));
    failed = results([results.Failed] | [results.Incomplete]);
    lines = ["== Tests: " + sum([results.Passed]) + " passed, " + numel(failed) + ...
        " failed or incomplete, of " + numel(results)];
    for k = 1:numel(failed)
        lines = [lines; "-- " + string(failed(k).Name)]; %#ok<AGROW>
        for d = 1:numel(failed(k).Details.DiagnosticRecord)
            record = failed(k).Details.DiagnosticRecord(d);
            lines = [lines; splitlines(string(record.Report))]; %#ok<AGROW>
        end
    end
    lines = [lines; ""];
end


function lines = checkLayout(folder)
    lines = "== Layout on this display (changed share of pixels between captures; 0 = settled)";
    started = tic;
    data = patworks.datasets.load("beer");
    beer = data.role("calibration");
    dense = patworks.SpectralData(denseSpectra(), Axis=linspace(1000, 2500, 2000), ...
        AxisName="Wavelength", AxisUnits="nm", Name="synthetic NIR");
    states = {"recipe", @(p) recipeWindow(beer, p)
        "preview", @(p) previewWindow(beer, p)
        "dense-editing", @(p) denseWindow(dense, p)
        "dense-settled", @(p) denseSettledWindow(dense, p)
        "test-cohort", @(p) testCohortWindow(data, p)
        "data-curated", @(p) dataWindow(data, p)
        "data-dense", @(p) denseDataWindow(dense, p)
        "variable-selection-run", @(p) selectionWindow(beer, p)};
    for extent = [1024 768; 1280 800].'
        position = [40 40 extent.'];
        for s = 1:size(states, 1)
            app = states{s, 2}(position);
            cleanup = onCleanup(@() delete(app));
            [changes, last, drawn] = captureSeries(app.Figure, 8, 0.25);
            stem = sprintf('%s_%dx%d', states{s, 1}, extent);
            imwrite(last, fullfile(folder, stem + ".png"));
            fprintf('  layout %-26s done at %.0f s\n', stem, toc(started));
            if drawn
                lines = [lines; sprintf('%-28s max %.4f   per capture: %s', stem, max(changes), ...
                    strjoin(compose('%.4f', changes), ' '))]; %#ok<AGROW>
            else
                lines = [lines; sprintf('%-28s plots not captured (blank axes; not a layout result)', stem)]; %#ok<AGROW>
            end
            clear cleanup
        end
    end

    % Resize keeps the layout: open at 1280x800, resize to 1024x768,
    % compare with the window opened at 1024x768.
    built = recipeWindow(beer, [40 40 1024 768]);
    [~, target, drawnTarget] = captureSeries(built.Figure, 8, 0.25);
    imwrite(target, fullfile(folder, "recipe_opened-at-1024x768.png"));
    delete(built);
    resized = recipeWindow(beer, [40 40 1280 800]);
    resized.Figure.Position = [40 40 1024 768];
    [~, after, drawnAfter] = captureSeries(resized.Figure, 8, 0.25);
    imwrite(after, fullfile(folder, "recipe_resized-to-1024x768.png"));
    delete(resized);
    if drawnTarget && drawnAfter
        lines = [lines; sprintf('%-28s %.4f of pixels differ from the window opened at 1024x768', ...
            "recipe resized", changedShare(target, after)); ""];
    else
        lines = [lines; sprintf('%-28s plots not captured (opened %d, resized %d; 1 = drawn)', ...
            "recipe resized", drawnTarget, drawnAfter); ""];
    end
end


function [changes, current, drawn] = captureSeries(fig, count, pause_s)
    % Up to COUNT captures PAUSE_S apart; stops early once two comparisons
    % in a row show no change (exportapp is slow on MATLAB Online).
    % A capture only counts once its plots are drawn: exportapp on MATLAB
    % Online can return the controls with blank axes, and two blank
    % captures in a row look settled. DRAWN is false if they never appear.
    drawnow;
    current = capture(fig);
    drawn = plotsDrawn(fig, current);
    changes = zeros(1, 0);
    for k = 1:max(count, 20) - 1   % up to 20 while the plots are still blank
        if k >= count && drawn
            break
        end
        pause(pause_s);
        drawnow;
        previous = current;
        current = capture(fig);
        changes(end+1) = changedShare(previous, current); %#ok<AGROW>
        drawn = plotsDrawn(fig, current);
        if drawn && numel(changes) >= 2 && all(changes(end-1:end) == 0)
            break
        end
    end
end


function tf = plotsDrawn(fig, image)
    % True when every visible axes region of IMAGE holds drawn pixels.
    tf = true;
    axesList = findall(fig, 'Type', 'axes', 'Visible', 'on');
    scale = size(image, 2) / fig.Position(3);
    for ax = reshape(axesList, 1, [])
        try
            box = getpixelposition(ax, true) * scale;
        catch
            continue   % no pixel position: not judged
        end
        rows = max(1, round(size(image, 1) - box(2) - box(4)) + 1):min(size(image, 1), round(size(image, 1) - box(2)));
        cols = max(1, round(box(1)) + 1):min(size(image, 2), round(box(1) + box(3)));
        region = double(image(rows, cols, :));
        if isempty(region)
            continue
        end
        inked = mean(min(region, [], 3) < 200, 'all');
        if inked < 0.002
            tf = false;
            return
        end
    end
end


function image = capture(fig)
    file = [tempname '.png'];
    exportapp(fig, file);
    image = imread(file);
    delete(file);
end


function share = changedShare(a, b)
    if ~isequal(size(a), size(b))
        share = 1;
        return
    end
    share = mean(max(abs(double(a) - double(b)), [], 3) > 24, 'all');
end


function app = recipeWindow(data, position)
    app = patworks.app.Preprocessing(data, Steps=["SNV", "SavGol", "MeanCenter"], ...
        Position=position, Visible="on");
    selectStep(app, 2);
end


function app = previewWindow(data, position)
    app = recipeWindow(data, position);
    previewSelected(app, true);
end


function app = testCohortWindow(data, position)
    % Beer with its test role: fitted on calibration, test drawn transformed.
    app = patworks.app.Preprocessing(data, Steps=["SNV", "SavGol"], ...
        Position=position, Visible="on");
    highlightSpectrum(app, 45);
end


function app = denseWindow(data, position, delay)
    if nargin < 3
        delay = Inf;        % no timer: the density image stays
    end
    app = patworks.app.Preprocessing(data, Steps=["MSC", "SavGol"], IdleDelay=delay, ...
        Position=position, Visible="on");
    settle(app);
    setOption(app, 2, "Window", 17);
end


function app = denseSettledWindow(data, position)
    % The edit drawn as a density image, then every spectrum as a line
    % again (what the idle timer does): the legend and the info line of the
    % lower plot change after they were drawn.
    app = denseWindow(data, position, 0.7);
    drawnow;
    settle(app);
end


function app = selectionWindow(data, position)
    % One VIP run in a window that was drawn before it: the frequency
    % plot, its legend and its info line fill in afterwards.
    app = patworks.app.VariableSelection(data, Position=position, Visible="on");
    setOption(app, "NumComponents", 3);
    drawnow;
    run(app);
end


function app = dataWindow(data, position)
    app = patworks.app.Data(data, Position=position, Visible="on");
    cutRange(app, 1880, 2250);
    selectSpectra(app, 5);
    excludeSelected(app, "air spectrum");
    setGuide(app, 2.5);
end


function app = denseDataWindow(data, position)
    % An exclusion straight after opening: the density view while editing.
    app = patworks.app.Data(data, IdleDelay=Inf, Position=position, Visible="on");
    settle(app);
    selectSpectra(app, 7);
    excludeSelected(app, "check");
end


function X = denseSpectra()
    stream = RandStream('mt19937ar', 'Seed', 2718);
    axisValues = linspace(1000, 2500, 2000);
    centres = [1150; 1210; 1450; 1690; 1730; 1940; 2100; 2310];
    widths = [30; 45; 60; 25; 35; 50; 70; 40];
    pure = exp(-((axisValues - centres) ./ widths) .^ 2);
    amounts = 0.2 + rand(stream, 500, numel(centres));
    X = (1 + 0.15 * randn(stream, 500, 1)) .* (amounts * pure) + 0.1 * randn(stream, 500, 1) ...
        + 0.002 * randn(stream, 500, 2000);
end


function id = commitId()
    [status, out] = system('git rev-parse --short HEAD');
    id = "unknown";
    if status == 0
        id = strtrim(string(out));
    end
end


function name = rendererName()
    name = "unknown";
    try
        fig = uifigure(Visible="off");
        cleanup = onCleanup(@() delete(fig));
        info = rendererinfo(uiaxes(fig));
        name = string(info.GraphicsRenderer) + " / " + string(info.RendererDevice);
    catch
    end
end
