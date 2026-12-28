function report = ipadCheck(options)
    %ipadCheck - Open every app window, time it and list the manual checks
    %   REPORT = ipadCheck opens each PATworks app window in turn (Data,
    %   Preprocessing, CVScheme, VariableSelection, Model, Compare, Explore,
    %   Classification, Diagnostics, Validation, Predict, Experiment,
    %   ResponseSurface, Workbench) on a bundled data set (Experiment and
    %   ResponseSurface on the example they open without input), times the
    %   call to the first drawn window with tic/toc against the open budget
    %   (3 s for every window), and prints a short checklist of trackpad and
    %   keyboard actions for that window (the keys of docs/APPS.md,
    %   "Keyboard and mouse"). It is the check the owner runs in MATLAB
    %   Online on an iPad with a trackpad and keyboard.
    %
    %   In an interactive session the window stays open while you work
    %   through its checklist; press Return to go on (type a short note
    %   first, for example "Shift+drag selects nothing", to keep it in the
    %   report). With PATWORKS_DEMO_STEPS=echo, PauseBetweenSteps="echo"
    %   or in a -batch session it prints the checklists without waiting.
    %
    %   At the end it prints REPORT (unless PATWORKS_DEMO_STEPS=off or
    %   PauseBetweenSteps=false), one row per window, as plain text to
    %   paste back: Window, Data, OpenSeconds (tic/toc of the constructor
    %   and drawnow), StartupSeconds and OpenedMs (the window's own record,
    %   app.StartupSeconds and the "opened" row of app.Timings), Budget,
    %   WithinBudget and Note. Every window is closed again, also one that
    %   you opened from it (Analyze results opens a second window).
    %
    %   REPORT = ipadCheck(Windows=["Data" "Model"]) checks only those
    %   windows. Visible="off" opens them hidden (for the test suite).
    %
    %   REPORT = ipadCheck(Windows="Keys") opens a small probe window
    %   instead: click it, press the keys and make the gestures it lists
    %   (Cmd+Z, Ctrl+Z, Ctrl+., a two-finger scroll, a pinch and a drag
    %   over its plot) and its row's Note lists what MATLAB received (key,
    %   modifiers, character; scroll; press and release). It tells which
    %   keys and gestures a keyboard and trackpad deliver. What it
    %   received is kept outside the probe window, so the report is still
    %   made when the window is closed first (in MATLAB Online, Cmd+.
    %   closes the figure).
    %
    %   Example (from any folder, once PATworks is on the path):
    %       patworks.setup
    %       root = fileparts(fileparts(which('patworks.setup'))); addpath(fullfile(root,'examples'))
    %       report = ipadCheck(Windows="Keys");   % what the keyboard sends
    %       report = ipadCheck;            % MATLAB Online, iPad + trackpad
    %
    %   See also patworks.app.Workbench, demoSupport.defaultStepMode
    arguments
        options.Windows (1,:) string {mustBeMember(options.Windows, ...
            ["Keys" "Data" "Preprocessing" "CVScheme" "VariableSelection" "Model" "Compare" ...
            "Explore" "Classification" "Diagnostics" "Validation" "Predict" ...
            "Experiment" "ResponseSurface" "Workbench"])} = ...
            ["Data" "Preprocessing" "CVScheme" "VariableSelection" "Model" "Compare" ...
            "Explore" "Classification" "Diagnostics" "Validation" "Predict" ...
            "Experiment" "ResponseSurface" "Workbench"]
        options.Visible {mustBeMember(options.Visible, ["on" "off"])} = ...
            string(demoSupport.defaultVisibility())
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    stepMode = options.PauseBetweenSteps;
    interactive = isequal(stepMode, true) && options.Visible == "on";
    budget = 3;   % open budget of every window (docs/design/PHASE3_STATUS.md §7.1)

    beer = patworks.datasets.load("beer");
    iris = patworks.datasets.load("iris");
    cal = beer.role("calibration");
    fitted = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=4)}), cal);
    baseline = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=2)}), cal);
    recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
    splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    cv = patworks.modelSelection.crossValidate( ...
        patworks.Pipeline({patworks.regression.PLS(NumComponents=4)}), ...
        cal, cal.Y(:, 1), Splits=splits, Scoring="rmse", NJobs=1);
    visible = char(options.Visible);

    n = numel(options.Windows);
    report = table('Size', [n 8], ...
        'VariableTypes', ["string" "string" "double" "double" "double" "double" "logical" "string"], ...
        'VariableNames', ["Window" "Data" "OpenSeconds" "StartupSeconds" "OpenedMs" ...
            "Budget" "WithinBudget" "Note"]);
    fprintf('PATworks %s iPad check: %d windows, open budget %g s each.\n', ...
        patworks.version(), n, budget);
    for k = 1:n
        name = options.Windows(k);
        if name == "Keys"
            fprintf('\n== %d/%d Key and gesture probe\n', k, n);
            note = keyProbe(visible, interactive);
            report(k, :) = {name, "probe", NaN, NaN, NaN, NaN, true, note};
            fprintf('Received: %s\n', note);
            continue
        end
        [openWindow, label] = opener(name, beer, iris, cal, fitted, baseline, recipe, cv, visible);
        fprintf('\n== %d/%d %s (%s)\n', k, n, name, label);
        before = findall(groot, 'Type', 'figure');
        tic;
        app = openWindow();
        drawnow;
        seconds = toc;
        cleanup = onCleanup(@() closeWindow(app, before));
        opened = NaN;
        timings = app.Timings;
        if ~isempty(timings) && any(timings.Action == "opened")
            opened = timings.TotalMs(find(timings.Action == "opened", 1));
        end
        report(k, :) = {name, label, seconds, app.StartupSeconds, opened, ...
            budget, seconds <= budget, ""};
        fprintf('Opened and drawn in %.2f s (window''s own record %.2f s); budget %g s: %s\n', ...
            seconds, app.StartupSeconds, budget, verdict(seconds, budget));
        fprintf('Check with the trackpad and keyboard:\n');
        steps = checklist(name);
        for s = 1:numel(steps)
            fprintf('  [ ] %s\n', steps(s));
        end
        if interactive
            note = input(sprintf('Note for %s (Return when done): ', name), 's');
            report.Note(k) = string(strtrim(note));
        end
        clear cleanup
    end
    if ~isequal(stepMode, false)
        fprintf('\nPaste this table back:\n\n');
        disp(report)
        fprintf('%d of %d windows opened within %g s.\n', sum(report.WithinBudget), n, budget);
    end
end

function [openWindow, label] = opener(name, beer, iris, cal, fitted, baseline, recipe, cv, visible)
    % The call that opens window NAME, and the data it is opened on.
    switch name
        case "Data"
            openWindow = @() patworks.app.Data(beer, Visible=visible);
            label = "beer";
        case "Preprocessing"
            openWindow = @() patworks.app.Preprocessing(beer, Steps=["SNV" "SavGol"], Visible=visible);
            label = "beer, SNV + SavGol";
        case "CVScheme"
            openWindow = @() patworks.app.CVScheme(beer, Visible=visible);
            label = "beer";
        case "VariableSelection"
            openWindow = @() patworks.app.VariableSelection(cal, Visible=visible);
            label = "beer calibration";
        case "Model"
            openWindow = @() patworks.app.Model(beer, Recipe=recipe, Visible=visible);
            label = "beer, SNV recipe";
        case "Compare"
            openWindow = @() patworks.app.Compare(beer, Visible=visible);
            label = "beer, 5 recipes x PLS";
        case "Explore"
            openWindow = @() patworks.app.Explore(beer, NumComponents=3, Visible=visible);
            label = "beer";
        case "Classification"
            openWindow = @() patworks.app.Classification(iris, Visible=visible);
            label = "iris";
        case "Diagnostics"
            openWindow = @() patworks.app.Diagnostics(fitted, beer, Visible=visible);
            label = "beer, PLS 4 LV";
        case "Validation"
            openWindow = @() patworks.app.Validation(fitted, beer, CV=cv, Baseline=baseline, ...
                ErrorLimit=1, NumSimulations=0, Visible=visible);
            label = "beer, PLS 4 LV vs 2 LV";
        case "Predict"
            openWindow = @() patworks.app.Predict(fitted, beer.role("test"), Calibration=cal, ...
                Reference=beer.role("test").Y(:, 1), Visible=visible);
            label = "beer test rows, PLS 4 LV";
        case "Experiment"
            openWindow = @() patworks.app.Experiment(Visible=visible);
            label = "3 example factors";
        case "ResponseSurface"
            openWindow = @() patworks.app.ResponseSurface(Visible=visible);
            label = "simulated example, 17 runs";
        otherwise   % Workbench
            openWindow = @() patworks.app.Workbench(beer, Visible=visible);
            label = "beer";
    end
end

function steps = checklist(name)
    % Manual trackpad and keyboard actions for window NAME (docs/APPS.md).
    common = ["F1 shows the shortcuts overlay; Ctrl+. or its x button hides it" ...
        "Cmd+Z undoes, Cmd+Shift+Z (Cmd+Y) redoes; the status bar's Undo and Redo too" ...
        "Cmd+C copies the code; paste it in the Command Window" ...
        "Hover a plot: MATLAB's own toolbar (top right) zooms in and out, pans, restores the view" ...
        "On a plot: two-finger scroll or pinch zooms, drag pans (MATLAB's own); the tiles keep their size" ...
        "Do not press Cmd+.: MATLAB Online closes the figure; use Ctrl+. or Clear"];
    switch name
        case "Data"
            steps = ["Click a spectrum: it is selected and named" ...
                "Shift+click and Shift+drag add spectra to the selection" ...
                "Type a reason, press Delete: the selection is excluded (dashed)" ...
                "Ctrl+Z undoes it, Ctrl+Shift+Z redoes it" ...
                "Scroll, pinch or the toolbar zoom; drag pans; double-click resets" ...
                "Brush to cut on, drag a range: it is cut (no pan meanwhile); Ctrl+. or Clear ends brushing" ...
                "Up/Down arrows step through the sample list"];
        case "Preprocessing"
            steps = ["Up/Down arrows select a step; B shows before/after the step" ...
                "Edit SavGol Window in the form; status bar shows the time" ...
                "Cmd+Z / Cmd+Shift+Z undo and redo the edit" ...
                "Click a spectrum: marked in both plots; Ctrl+. or Clear clears it" ...
                "Scroll, pinch or the toolbar zoom each plot; drag pans" ...
                "Delete removes the selected step"];
        case "CVScheme"
            steps = ["Change Method and NumFolds; the map redraws" ...
                "Click a map cell: sample and role in the status bar" ...
                "Click a bar in the held-out strip: the counts" ...
                "Cmd+Z / Cmd+Shift+Z recall the previous scheme"];
        case "VariableSelection"
            steps = ["R runs the selector in the CV folds; Cancel, Stop or Ctrl+. stops a run" ...
                "Frequency plot: half the upper stack, ticks 0 / 0.5 / 1 readable, threshold dashed" ...
                "Compare the runs by: Selection per run (or V): one readable row per run; click a row" ...
                "Proposed regions: Dismiss and Accept as ranges fully visible" ...
                "Accept as step / Accept as ranges by trackpad tap" ...
                "Cmd+Z undoes the accept"];
        case "Model"
            steps = ["R runs cross-validation; Cancel, Stop or Ctrl+. stops it" ...
                "Left/Right arrows step through the tuning grid" ...
                "Tap a point: ringed in both plots; tap empty space clears" ...
                "Scroll, pinch or the toolbar zoom each plot; drag pans; a tap still selects" ...
                "Use beside an aid sets it; Cmd+Z undoes"];
        case "Compare"
            steps = ["R runs every candidate; Stop or Ctrl+. stops it" ...
                "Tap a leaderboard row: its curve is thick, its predictions shown" ...
                "Up/Down arrows select the previous or next candidate" ...
                "Legend inside the curves plot, clear of the curves; the table fits its rows" ...
                "Use candidate hands it back; Cmd+Z undoes a selection"];
        case "Explore"
            steps = ["Tap a sample: selected in every view" ...
                "Shift+tap adds or removes; Shift+drag adds a box" ...
                "Up/Down arrows step through the samples; Ctrl+. or Clear clears" ...
                "Switch the map to UMAP, press R to compute it" ...
                "Every tile: scroll, pinch or the toolbar zoom; drag pans; Shift+drag still draws a box"];
        case "Classification"
            steps = ["R runs cross-validation; Cancel, Stop or Ctrl+. stops it" ...
                "Left/Right arrows step through the tuning grid" ...
                "Tap a point to name the sample; Ctrl+. or Clear clears" ...
                "Switch to SIMCA; Cmd+Z switches back"];
        case "Diagnostics"
            steps = ["Tap a sample or table row; Up/Down arrows move the selection" ...
                "F flags it with the reason shown; U unflags" ...
                "Shift+click and Shift+drag add samples (ringed in every plot); A adds the next; F flags them all" ...
                "Map Scores: X and Y (Shift: back) step the components; both T² ellipses in the legend" ...
                "Left/Right arrows switch the lower plot (Q-Q plot, explained variance)" ...
                "R runs CV, I importance, S Shapley; Stop (status bar) or Ctrl+. stops them" ...
                "Upper tiles: each legend inside its own plot; limit values in the info line" ...
                "Explain buttons readable (two rows); sample text wraps" ...
                "Ctrl+. or Clear clears the selection"];
        case "Validation"
            steps = ["1, 2, 3 switch Prediction, Compare, Method performance" ...
                "A assesses method performance" ...
                "Tap a point to ring it; Up/Down arrows move the mark; Ctrl+. or Clear clears" ...
                "Scroll, pinch or the toolbar zoom each plot, the performance plots too"];
        case "Predict"
            steps = ["F marks the next flagged sample; its reason shows in the sidebar" ...
                "Tap a point or a table row: ringed in both plots and selected in the table" ...
                "Up/Down arrows move the mark; Ctrl+. or Clear clears it" ...
                "Set the confidence to 0.99: the limits and flags change; Cmd+Z undoes" ...
                "Monitoring rule EWMA: the alarms count in the checks"];
        case "Experiment"
            steps = ["1, 2, 3 switch Factors, Plan, Results; Up/Down arrows select a factor on Factors" ...
                "Type a new Low and High for a factor: the plan and the three plots follow" ...
                "Type a limit such as Temperature + 10*pH <= 140: no run lies beyond it" ...
                "Plan: H holds this plan; Left/Right arrows make one run fewer or more, the held plan stays in gray" ...
                "Tap a circle: its settings and run numbers; tap a bar: the term and its chance" ...
                "T shows the next two factors; all rows of the page Plan fit without scrolling" ...
                "Results: type values in the last column of the run sheet, or one by one in the sidebar" ...
                "Save run sheet… and Read results… open a file dialog" ...
                "With 10 or more results Analyze results opens the Response surface window (Return closes both)"];
        case "ResponseSurface"
            steps = ["1, 2, 3, 4 switch Goals, Model, Confirm, Next runs; Up/Down arrows or a tap on a goal show another response" ...
                "Drag the slider: the map follows while it moves and its legend stays in place" ...
                "Tap the map: the point is proposed; Use my setting takes it, B or Show best goes back" ...
                "Type At least or At most: the coral limit lines and the full-colour area follow" ...
                "Keep the range inside: a smaller area and another best setting; Cmd+Z undoes" ...
                "Drag pans the map without proposing a point; double-click shows it whole again" ...
                "Tap a run in Measured against predicted: named and marked in every plot" ...
                "Model: switch a term off in the table; the statistics and residuals follow" ...
                "Confirm: Plan these runs, type results in the table; the verdict is readable in full" ...
                "Next runs: R suggests 3 runs; note the seconds that the status bar shows (nothing is computed before)" ...
                "Change the number of runs, press Suggest again, then Stop: the runs of before stay (keys do nothing while the number has the focus)" ...
                "Left/Right arrows (after a tap on a plot) or a tap on a row explain another suggested run" ...
                "Type two results and choose failed for the third run: Add to the data is coloured; then 17 + 3 runs" ...
                "The three curves share one scale; the sentence on top is readable in full"];
        otherwise   % Workbench
            steps = ["Up/Down arrows or 1-8 choose a stage" ...
                "Enter opens the stage window beside the sidebar" ...
                "In that window press its primary button: the stage is set" ...
                "Cmd+Z in the workbench takes the hand-off back" ...
                "Delete clears the stage"];
    end
    steps = [steps common];
end

function note = keyProbe(visible, interactive)
    % A small window that lists every key, scroll and press it receives.
    % The events are kept in a handle outside the window (STORE), so they
    % survive the window being closed (Cmd+. closes it in MATLAB Online).
    fig = uifigure('Name', 'PATworks | Key and gesture probe', 'Visible', visible, ...
        'Position', [120 120 560 420]);
    cleanup = onCleanup(@() deleteIfValid(fig));
    store = containers.Map('KeyType', 'char', 'ValueType', 'any');
    store('events') = strings(0, 1);
    holder = uigridlayout(fig, [3 1], 'RowHeight', {'fit', '1x', 140});
    uilabel(holder, 'WordWrap', 'on', 'Text', ['Click this window, then press Cmd+Z, Ctrl+Z, ' ...
        'Cmd+Shift+Z, Cmd+Y, Ctrl+., Esc (if any); then scroll with two fingers, pinch and ' ...
        'drag over the plot. Not Cmd+.: MATLAB Online closes the window on it. ' ...
        'Return in the Command Window ends it.']);
    ax = uiaxes(holder);
    plot(ax, 1:10, (1:10) .^ 2);
    listing = uitextarea(holder, 'Editable', 'off', 'Value', {''});
    fig.WindowKeyPressFcn = @(~, event) record(store, listing, keyText(event));
    fig.WindowScrollWheelFcn = @(~, event) record(store, listing, ...
        "scroll " + event.VerticalScrollCount);
    fig.WindowButtonDownFcn = @(source, ~) record(store, listing, "press " + string(source.SelectionType));
    fig.WindowButtonUpFcn = @(~, ~) record(store, listing, "release");
    if interactive
        input('Key probe: try the keys and gestures in its window, then press Return here: ', 's');
    else
        % Headless: one key as the figure delivers it, to check the probe.
        fig.WindowKeyPressFcn(fig, struct('Key', 'z', 'Modifier', {{'command'}}, 'Character', 'z'));
    end
    events = store('events');
    if ~isvalid(fig)
        events(end+1, 1) = "window closed";
    end
    if isempty(events)
        note = "nothing received";
    else
        note = strjoin(unique(events, 'stable'), "; ");
    end
    clear cleanup
end

function text = keyText(event)
    modifiers = strjoin(string(event.Modifier), "+");
    if modifiers == ""
        modifiers = "none";
    end
    character = "";
    if isfield(event, 'Character') || isprop(event, 'Character')
        character = string(double(event.Character));
    end
    text = "key " + string(event.Key) + " (modifiers " + modifiers + ", character code " + ...
        strjoin(character, " ") + ")";
end

function record(store, listing, text)
    events = store('events');
    events(end+1, 1) = string(text);
    store('events') = events;
    if isvalid(listing)
        listing.Value = cellstr(flip(events(max(1, end-7):end)));
    end
end

function deleteIfValid(fig)
    if isvalid(fig)
        delete(fig);
    end
end

function text = verdict(seconds, budget)
    if seconds <= budget
        text = "within budget";
    elseif seconds <= 2 * budget
        text = "OVER budget (up to 2x)";
    else
        text = "OVER budget (more than 2x)";
    end
end

function closeWindow(app, before)
    % Close APP and every window opened from it (Analyze results of the
    % Experiment window opens ResponseSurface): all figures not in BEFORE.
    if isvalid(app)
        close(app);
    end
    delete(setdiff(findall(groot, 'Type', 'figure'), before));
end
