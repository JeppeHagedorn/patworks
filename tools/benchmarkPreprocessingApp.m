function [report, data] = benchmarkPreprocessingApp(options)
    %benchmarkPreprocessingApp - Time startup and redraw of the preprocessing app
    %   REPORT = benchmarkPreprocessingApp() opens
    %   patworks.inspector.PreprocessingApp on 500 generated NIR-like spectra
    %   with 2000 variables, once per renderer, and replays typical edits.
    %   REPORT has one row per renderer and scenario with the median compute
    %   time (fit and transform), draw time (window update) and total, and
    %   the slowest total, in milliseconds. It is printed and written to
    %   artifacts/benchmarkPreprocessingApp.csv.
    %
    %   [REPORT, DATA] = benchmarkPreprocessingApp(...) also returns the
    %   generated SpectralData, to open the app on it by hand:
    %   patworks.inspector.PreprocessingApp(DATA).
    %
    %   Scenarios:
    %       startup          - call until the window is drawn (the first
    %                          window of a MATLAB session takes longer)
    %       edit last step   - SavGol window, the scatter correction is reused
    %       edit first step  - MSC method, every step is refitted
    %       add and remove   - a MeanCenter step at the end
    %       select and preview - redraw only, nothing is refitted
    %
    %   Options:
    %       NumSpectra   - number of spectra (default 500)
    %       NumVariables - number of variables (default 2000)
    %       Renderer     - renderers to time (default ["batched" "lines"])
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
    %   See also patworks.inspector.PreprocessingApp, benchmarkPort
    arguments
        options.NumSpectra (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.NumSpectra, 4)} = 500
        options.NumVariables (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.NumVariables, 50)} = 2000
        options.Renderer {mustBeText, mustBeMember(options.Renderer, ["batched", "lines"])} = ["batched", "lines"]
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
    renderers = reshape(string(options.Renderer), 1, []);
    rows = cell(0, 7);
    for renderer = renderers
        app = patworks.inspector.PreprocessingApp(data, Steps=["MSC", "SavGol"], ...
            Renderer=renderer, MaxSpectra=options.NumSpectra, Visible=options.Visible);
        closeApp = onCleanup(@() delete(app));
        rows(end+1, :) = {renderer, "startup", 1, 0, 1000 * app.StartupSeconds, ...
            1000 * app.StartupSeconds, 1000 * app.StartupSeconds}; %#ok<AGROW>

        first = height(app.Timings) + 1;
        for k = 1:options.Repeats
            setOption(app, 2, "Window", 15 + 2 * mod(k, 2));
        end
        rows(end+1, :) = scenario(renderer, "edit last step", app.Timings(first:end, :)); %#ok<AGROW>

        first = height(app.Timings) + 1;
        choices = ["mean", "median"];
        for k = 1:options.Repeats
            setOption(app, 1, "Method", choices(1 + mod(k, 2)));
        end
        rows(end+1, :) = scenario(renderer, "edit first step", app.Timings(first:end, :)); %#ok<AGROW>

        first = height(app.Timings) + 1;
        for k = 1:options.Repeats
            addStep(app, "MeanCenter");
            removeStep(app, 3);
        end
        rows(end+1, :) = scenario(renderer, "add and remove", app.Timings(first:end, :)); %#ok<AGROW>

        previewSelected(app, true);
        first = height(app.Timings) + 1;
        for k = 1:options.Repeats
            selectStep(app, 1 + mod(k, 2));
        end
        rows(end+1, :) = scenario(renderer, "select and preview", app.Timings(first:end, :)); %#ok<AGROW>
        previewSelected(app, false);

        if options.Screenshot && renderer == renderers(1)
            file = fullfile(folder, "preprocessing-app.png");
            try
                exportapp(app.Figure, file);
                fprintf('Screenshot: %s\n', file);
            catch problem
                fprintf('No screenshot (%s)\n', problem.message);
            end
        end
        clear closeApp
    end
    report = cell2table(rows, 'VariableNames', ...
        {'Renderer', 'Scenario', 'Edits', 'ComputeMs', 'DrawMs', 'TotalMs', 'WorstMs'});
    report.Renderer = string(report.Renderer);
    report.Scenario = string(report.Scenario);
    writetable(report, fullfile(folder, "benchmarkPreprocessingApp.csv"));
    fprintf('Preprocessing app, %d spectra x %d variables, window %s (ms):\n', ...
        options.NumSpectra, options.NumVariables, options.Visible);
    disp(report);
end

function row = scenario(renderer, name, timings)
    row = {renderer, name, height(timings), median(timings.ComputeMs), ...
        median(timings.DrawMs), median(timings.TotalMs), max(timings.TotalMs)};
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
