function [report, data, drawing] = benchmarkPreprocessingApp(options)
    %benchmarkPreprocessingApp - Time startup and redraw of the preprocessing app
    %   REPORT = benchmarkPreprocessingApp() opens patworks.app.Preprocessing
    %   on 500 generated NIR-like spectra with 2000 variables, once per
    %   view, and replays typical edits. REPORT has one row per view and
    %   scenario with the median compute time (fit and transform), draw time
    %   (window update) and total, and the slowest total, in milliseconds.
    %   It is printed and written to artifacts/benchmarkPreprocessingApp.csv.
    %
    %   [REPORT, DATA] = benchmarkPreprocessingApp(...) also returns the
    %   generated SpectralData, to open the app on it by hand:
    %   patworks.app.Preprocessing(DATA).
    %
    %   [REPORT, DATA, DRAWING] = benchmarkPreprocessingApp(...) also returns
    %   what drawing the preprocessed spectra costs on its own, measured on
    %   the lower plot of the first view's window: the median time of one
    %   change and the drawnow after it (table with Change, Vertices,
    %   UpdateMs - the change alone, before drawnow: the density image is
    %   computed here - and DrawMs, written to
    %   benchmarkPreprocessingAppDrawing.csv).
    %
    %   Views (density vs lines):
    %       density - the app as it opens: above LineBudget values an edit
    %                 shows a density image of every spectrum and the 20
    %                 most atypical spectra as lines (the idle settle that
    %                 draws every line again is off here, IdleDelay=Inf,
    %                 and timed on its own as "density to lines")
    %       lines   - every spectrum drawn as a line on every edit
    %                 (LineBudget=Inf)
    %
    %   Scenarios:
    %       startup          - call until the window is drawn (the first
    %                          window of a MATLAB session takes longer)
    %       edit last step   - SavGol window, the scatter correction is reused
    %       edit first step  - MSC method, every step is refitted
    %       add and remove   - a MeanCenter step at the end
    %       select and preview - the spectra after another step are drawn,
    %                          nothing is refitted
    %       select step      - only the controls change, no spectra are sent
    %       undo and redo    - the last edit undone and redone
    %
    %   Drawing changes:
    %       nothing            - drawnow with nothing to do
    %       title label        - the plot title (the axes title) changes
    %       lines              - new values for every spectrum, all as lines
    %       density            - new values, drawn as the density image and
    %                            the atypical spectra
    %       density to lines   - the switch from the density image to every
    %                            line (what happens when you stop editing)
    %       lines, 1 point in 4 - every spectrum as a line, a quarter of the
    %                            points
    %
    %   Options:
    %       NumSpectra   - number of spectra (default 500)
    %       NumVariables - number of variables (default 2000)
    %       Views        - views to time (default ["density" "lines"])
    %       LineBudget   - line budget of the density view (default 2e5,
    %                      the app's default)
    %       Repeats      - edits per scenario (default 10)
    %       Visible      - "on" (default) or "off". Draw times only mean
    %                      something with a visible window on a real display
    %       Folder       - where the CSV and the screenshot go (default
    %                      the repository's artifacts folder)
    %       Screenshot   - true to also save preprocessing-app.png with
    %                      exportapp (default false); a failure is reported,
    %                      not thrown
    %
    %   Example:
    %       report = benchmarkPreprocessingApp(NumSpectra=60, NumVariables=300, Repeats=2, Visible="off");
    %
    %   See also patworks.app.Preprocessing, benchmarkPort
    arguments
        options.NumSpectra (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.NumSpectra, 4)} = 500
        options.NumVariables (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.NumVariables, 50)} = 2000
        options.Views {mustBeText, mustBeMember(options.Views, ["density", "lines"])} = ["density", "lines"]
        options.LineBudget (1,1) double {mustBePositive} = 2e5
        options.Repeats (1,1) double {mustBeInteger, mustBePositive} = 10
        options.Visible {mustBeTextScalar, mustBeMember(options.Visible, ["on", "off"])} = "on"
        options.Folder {mustBeTextScalar} = ""
        options.Screenshot (1,1) logical = false
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    folder = string(options.Folder);
    if strlength(folder) == 0
        folder = fullfile(root, "artifacts");
    end
    if ~isfolder(folder)
        mkdir(folder);
    end
    data = syntheticSpectra(options.NumSpectra, options.NumVariables);
    views = reshape(string(options.Views), 1, []);
    rows = cell(0, 7);
    drawing = table();
    for viewName = views
        budget = options.LineBudget;
        if viewName == "lines"
            budget = Inf;   % every spectrum as a line, also while editing
        end
        % No idle settle: it would land at an arbitrary drawnow, in a
        % scenario's timings or the drawing measurements; its cost is
        % measured on its own ("density to lines").
        app = patworks.app.Preprocessing(data, Steps=["MSC", "SavGol"], ...
            LineBudget=budget, IdleDelay=Inf, Visible=options.Visible);
        closeApp = onCleanup(@() delete(app));
        rows(end+1, :) = {viewName, "startup", 1, 0, 1000 * app.StartupSeconds, ...
            1000 * app.StartupSeconds, 1000 * app.StartupSeconds}; %#ok<AGROW>

        first = app.NumLogged;
        for k = 1:options.Repeats
            setOption(app, 2, "Window", 15 + 2 * mod(k, 2));
        end
        rows(end+1, :) = scenario(viewName, "edit last step", loggedSince(app, first)); %#ok<AGROW>

        first = app.NumLogged;
        choices = ["mean", "median"];
        for k = 1:options.Repeats
            setOption(app, 1, "Method", choices(1 + mod(k, 2)));
        end
        rows(end+1, :) = scenario(viewName, "edit first step", loggedSince(app, first)); %#ok<AGROW>

        first = app.NumLogged;
        for k = 1:options.Repeats
            addStep(app, "MeanCenter");
            removeStep(app, 3);
        end
        rows(end+1, :) = scenario(viewName, "add and remove", loggedSince(app, first)); %#ok<AGROW>

        previewSelected(app, true);
        first = app.NumLogged;
        for k = 1:options.Repeats
            selectStep(app, 1 + mod(k, 2));
        end
        rows(end+1, :) = scenario(viewName, "select and preview", loggedSince(app, first)); %#ok<AGROW>
        previewSelected(app, false);

        first = app.NumLogged;
        for k = 1:options.Repeats
            selectStep(app, 1 + mod(k, 2));
        end
        rows(end+1, :) = scenario(viewName, "select step", loggedSince(app, first)); %#ok<AGROW>

        first = app.NumLogged;
        for k = 1:options.Repeats
            undo(app);
            redo(app);
        end
        rows(end+1, :) = scenario(viewName, "undo and redo", loggedSince(app, first)); %#ok<AGROW>

        if options.Screenshot && viewName == views(1)
            file = fullfile(folder, "preprocessing-app.png");
            try
                exportapp(app.Figure, file);
                fprintf('Screenshot: %s\n', file);
            catch problem
                fprintf('No screenshot (%s)\n', problem.message);
            end
        end
        if viewName == views(1)
            drawing = drawingCost(app, data.Axis, options.Repeats);
        end
        clear closeApp
    end
    report = cell2table(rows, 'VariableNames', ...
        {'View', 'Scenario', 'Edits', 'ComputeMs', 'DrawMs', 'TotalMs', 'WorstMs'});
    report.View = string(report.View);
    report.Scenario = string(report.Scenario);
    writetable(report, fullfile(folder, "benchmarkPreprocessingApp.csv"));
    fprintf('Preprocessing app, %d spectra x %d variables, window %s (ms):\n', ...
        options.NumSpectra, options.NumVariables, options.Visible);
    disp(report);
    writetable(drawing, fullfile(folder, "benchmarkPreprocessingAppDrawing.csv"));
    fprintf('Drawing the preprocessed spectra, view "%s" (ms):\n', views(1));
    disp(drawing);
end

function drawing = drawingCost(app, axisValues, repeats)
    % Median time of one change to the lower plot and the drawnow after it.
    panel = app.Views.Processed;
    X = processed(app);
    budget = panel.LineBudget;
    names = strings(0, 1);
    vertices = zeros(0, 1);
    times = zeros(0, 1);
    updates = zeros(0, 1);
    function measure(name, change, prepare)
        if nargin < 3
            prepare = @(k) [];
        end
        drawnow;
        elapsed = zeros(1, repeats);
        updated = zeros(1, repeats);
        for k = 1:repeats
            prepare(k);
            drawnow;
            stopwatch = tic;
            change(k);
            updated(k) = 1000 * toc(stopwatch);
            drawnow;
            elapsed(k) = 1000 * toc(stopwatch);
        end
        names(end+1, 1) = name;
        vertices(end+1, 1) = panel.NumVertices;
        times(end+1, 1) = median(elapsed);
        updates(end+1, 1) = median(updated);
    end
    % New values of the same size: every vertex is sent again.
    nudged = @(k) X * (1 + 1e-6 * (-1) ^ k);

    measure("nothing", @(k) []);
    measure("title label", @(k) panel.setTitle("Drawing cost " + k));

    panel.showAllLines(true);
    measure("lines", @(k) panel.setData(nudged(k), axisValues));

    panel.showAllLines(false);
    panel.LineBudget = 1;
    measure("density", @(k) panel.setData(nudged(k), axisValues));
    measure("density to lines", @(k) panel.settle(), @(k) panel.setData(nudged(k), axisValues));

    panel.showAllLines(true);
    keep = 1:4:size(X, 2);
    quarter = X(:, keep);
    measure("lines, 1 point in 4", @(k) panel.setData(quarter * (1 + 1e-6 * (-1) ^ k), axisValues(keep)));

    panel.LineBudget = budget;
    panel.showAllLines(false);
    panel.setData(X, axisValues);
    drawing = table(names, vertices, updates, times, ...
        'VariableNames', {'Change', 'Vertices', 'UpdateMs', 'DrawMs'});
end

function row = scenario(viewName, name, timings)
    row = {viewName, name, height(timings), median(timings.ComputeMs), ...
        median(timings.DrawMs), median(timings.TotalMs), max(timings.TotalMs)};
end

function timings = loggedSince(app, before)
    % Timings rows logged after NumLogged was BEFORE (Timings keeps only
    % the last MaxLogRows rows, so row numbers are not stable).
    timings = app.Timings;
    timings = timings(max(1, end - (app.NumLogged - before) + 1):end, :);
end

function data = syntheticSpectra(count, width)
    % Overlapping bands with multiplicative scatter, offset, slope and noise.
    stream = RandStream('mt19937ar', 'Seed', 2718);
    axisValues = linspace(1000, 2500, width);
    centres = [1150; 1210; 1450; 1690; 1730; 1940; 2100; 2310];
    widths = [30; 45; 60; 25; 35; 50; 70; 40];
    pure = exp(-((axisValues - centres) ./ widths) .^ 2);
    amounts = 0.2 + rand(stream, count, numel(centres));
    scatter = 1 + 0.15 * randn(stream, count, 1);
    offset = 0.1 * randn(stream, count, 1);
    slope = 0.05 * randn(stream, count, 1) .* linspace(-1, 1, width);
    X = scatter .* (amounts * pure) + offset + slope + 0.002 * randn(stream, count, width);
    data = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
        Y=amounts(:, 3), ResponseNames="analyte", Name="synthetic NIR");
end
