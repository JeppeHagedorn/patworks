function [report, phases] = benchmarkAppStartup(options)
    %benchmarkAppStartup - Time how long each app window takes to open
    %   REPORT = benchmarkAppStartup() opens every app window on the bundled
    %   data, twice: the first open of a window class in this MATLAB
    %   session ("cold"; the first window of the session also pays for
    %   starting the figure machinery) and a second open ("warm"). REPORT
    %   has one row per window and open with:
    %       OpenS      - the constructor call, until it returns
    %       StartupS   - the window's own StartupSeconds (call to first
    %                    drawn window)
    %       SettledS   - OpenS plus the work the window leaves for after
    %                    the first frame (the plots' toolbars and zoom and
    %                    pan), measured by a drawnow once it has run
    %       FirstDrawS - the "opened" row of Timings (first draw, render
    %                    included)
    %   It is printed and written to artifacts/benchmarkAppStartup.csv.
    %
    %   [REPORT, PHASES] = benchmarkAppStartup(...) also returns the Phases
    %   rows of the first frame of every open (Window, Open, Phase, Ms),
    %   written to artifacts/benchmarkAppStartupPhases.csv.
    %
    %   Options:
    %       Windows - window classes to open (default all fourteen)
    %       Visible - "on" (default) or "off". Only a visible window on a
    %                 real display measures what a user waits for; hidden
    %                 windows skip most of the rendering
    %       Repeats - warm opens per window; the median is reported
    %                 (default 1)
    %       Folder  - where the CSVs go (default the repository's
    %                 artifacts folder)
    %
    %   Example:
    %       report = benchmarkAppStartup(Windows=["Model" "Explore"], Visible="off");
    %
    %   See also benchmarkPreprocessingApp, patworks.app.Model

    arguments
        options.Windows {mustBeText} = ["Data" "Explore" "CVScheme" "Preprocessing" ...
            "VariableSelection" "Model" "Compare" "Classification" "Diagnostics" "Validation" ...
            "Predict" "Experiment" "ResponseSurface" "Workbench"]
        options.Visible {mustBeTextScalar, mustBeMember(options.Visible, ["on", "off"])} = "on"
        options.Repeats (1,1) double {mustBeInteger, mustBePositive} = 1
        options.Folder {mustBeTextScalar} = ""
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    folder = string(options.Folder);
    if strlength(folder) == 0
        folder = fullfile(root, "artifacts");
    end
    if ~isfolder(folder)
        mkdir(folder);
    end
    inputs = windowInputs();
    names = reshape(string(options.Windows), 1, []);
    rows = cell(0, 6);
    phases = cell(0, 4);
    for name = names
        opens = ["cold", repmat("warm", 1, options.Repeats)];
        warm = zeros(0, 4);
        for k = 1:numel(opens)
            [timing, firstPhases] = openOnce(name, inputs, options.Visible);
            phases = [phases; [repmat({name, opens(k)}, size(firstPhases, 1), 1), firstPhases]]; %#ok<AGROW>
            if k == 1
                rows(end+1, :) = [{name, "cold"}, num2cell(timing)]; %#ok<AGROW>
            else
                warm(end+1, :) = timing; %#ok<AGROW>
            end
        end
        rows(end+1, :) = [{name, "warm"}, num2cell(median(warm, 1))]; %#ok<AGROW>
    end
    report = cell2table(rows, 'VariableNames', {'Window', 'Open', 'OpenS', 'StartupS', 'SettledS', 'FirstDrawS'});
    phases = cell2table(phases, 'VariableNames', {'Window', 'Open', 'Phase', 'Ms'});
    writetable(report, fullfile(folder, "benchmarkAppStartup.csv"));
    writetable(phases, fullfile(folder, "benchmarkAppStartupPhases.csv"));
    fprintf('App windows opening, Visible="%s" (seconds):\n', options.Visible);
    disp(report);
end

function [timing, firstPhases] = openOnce(name, inputs, visible)
    drawnow;
    args = inputs.(name);
    stopwatch = tic;
    app = feval("patworks.app." + name, args{:}, Visible=visible);
    opened = toc(stopwatch);
    closeApp = onCleanup(@() delete(app));
    % The work left for after the first frame runs at the next idle moment.
    deadline = tic;
    while isprop(app, 'NavigationPending') && app.NavigationPending && toc(deadline) < 30
        drawnow;
        pause(0.01);
    end
    drawnow;
    settled = toc(stopwatch);
    log = app.Timings;
    first = log(log.Action == "opened", :);
    firstDraw = NaN;
    if ~isempty(first)
        firstDraw = first.TotalMs(1) / 1000;
    end
    timing = [opened, app.StartupSeconds, settled, firstDraw];
    rows = app.Phases;
    rows = rows(rows.Action == "opened", :);
    firstPhases = [cellstr(rows.Phase), num2cell(rows.Ms)];
    clear closeApp
end

function inputs = windowInputs()
    % Every window on the bundled beer data (iris for Classification, its
    % default); Diagnostics, Validation and Predict on a fitted PLS;
    % Experiment and ResponseSurface on the example they open without input.
    data = patworks.datasets.load("beer");
    cal = data.role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=4), cal, cal.Y(:, 1));
    inputs = struct('Data', {{data}}, 'Explore', {{data}}, 'CVScheme', {{}}, ...
        'Preprocessing', {{cal}}, 'VariableSelection', {{cal}}, 'Model', {{data}}, ...
        'Compare', {{data}}, 'Classification', {{}}, 'Diagnostics', {{fitted, data}}, ...
        'Validation', {{fitted, data}}, ...
        'Predict', {{fitted, data.role("test"), 'Calibration', cal}}, ...
        'Experiment', {{}}, 'ResponseSurface', {{}}, 'Workbench', {{data}});
end
