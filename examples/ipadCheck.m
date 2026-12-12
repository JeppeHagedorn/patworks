function report = ipadCheck(options)
    %ipadCheck - Open every app window, time it and list the manual checks
    %   REPORT = ipadCheck opens each PATworks app window in turn (Data,
    %   Preprocessing, CVScheme, VariableSelection, Model, Explore,
    %   Classification, Diagnostics, Validation, Workbench) on a bundled
    %   data set, times the call to the first drawn window with tic/toc
    %   against the open budget (3 s for every window), and prints a short
    %   checklist of trackpad and keyboard actions for that window (the
    %   keys of docs/APPS.md, "Keyboard and mouse"). It is the check the
    %   owner runs in MATLAB Online on an iPad with a trackpad and keyboard.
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
    %   WithinBudget and Note. Every window is closed again.
    %
    %   REPORT = ipadCheck(Windows=["Data" "Model"]) checks only those
    %   windows. Visible="off" opens them hidden (for the test suite).
    %
    %   Example:
    %       patworks.setup
    %       addpath('examples')
    %       report = ipadCheck;            % MATLAB Online, iPad + trackpad
    %
    %   See also patworks.app.Workbench, demoSupport.defaultStepMode
    arguments
        options.Windows (1,:) string {mustBeMember(options.Windows, ...
            ["Data" "Preprocessing" "CVScheme" "VariableSelection" "Model" ...
            "Explore" "Classification" "Diagnostics" "Validation" "Workbench"])} = ...
            ["Data" "Preprocessing" "CVScheme" "VariableSelection" "Model" ...
            "Explore" "Classification" "Diagnostics" "Validation" "Workbench"]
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
        [openWindow, label] = opener(name, beer, iris, cal, fitted, baseline, recipe, cv, visible);
        fprintf('\n== %d/%d %s (%s)\n', k, n, name, label);
        tic;
        app = openWindow();
        drawnow;
        seconds = toc;
        cleanup = onCleanup(@() closeWindow(app));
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
        otherwise   % Workbench
            openWindow = @() patworks.app.Workbench(beer, Visible=visible);
            label = "beer";
    end
end

function steps = checklist(name)
    % Manual trackpad and keyboard actions for window NAME (docs/APPS.md).
    common = ["F1 shows the shortcuts overlay; Esc hides it" ...
        "Ctrl+C (Cmd+C) copies the code; paste it in the Command Window"];
    switch name
        case "Data"
            steps = ["Click a spectrum: it is selected and named" ...
                "Shift+click and Shift+drag add spectra to the selection" ...
                "Type a reason, press Delete: the selection is excluded (dashed)" ...
                "Ctrl+Z undoes it, Ctrl+Shift+Z redoes it" ...
                "Two-finger scroll zooms along the axis; drag pans; double-click resets" ...
                "Brush to cut on, drag a range: it is cut; Esc ends brushing" ...
                "Up/Down arrows step through the sample list"];
        case "Preprocessing"
            steps = ["Up/Down arrows select a step; B shows before/after the step" ...
                "Edit SavGol Window in the form; status bar shows the time" ...
                "Ctrl+Z / Ctrl+Shift+Z undo and redo the edit" ...
                "Click a spectrum: marked in both plots; Esc clears it" ...
                "Delete removes the selected step"];
        case "CVScheme"
            steps = ["Change Method and NumFolds; the map redraws" ...
                "Click a map cell: sample and role in the status bar" ...
                "Click a bar in the held-out strip: the counts" ...
                "Ctrl+Z / Ctrl+Shift+Z recall the previous scheme"];
        case "VariableSelection"
            steps = ["R runs the selector in the CV folds; Esc cancels a run" ...
                "Click a strip to show that run" ...
                "Accept as step / Accept as ranges by trackpad tap" ...
                "Ctrl+Z undoes the accept"];
        case "Model"
            steps = ["R runs cross-validation; Esc cancels while it runs" ...
                "Left/Right arrows step through the tuning grid" ...
                "Tap a point: ringed in both plots; tap empty space clears" ...
                "Drag pans and does not select; scroll zooms; double-click resets" ...
                "Use beside an aid sets it; Ctrl+Z undoes"];
        case "Explore"
            steps = ["Tap a sample: selected in every view" ...
                "Shift+tap adds or removes; Shift+drag adds a box" ...
                "Up/Down arrows step through the samples; Esc clears" ...
                "Switch the map to UMAP, press R to compute it" ...
                "Drag pans and does not select (3 px rule)"];
        case "Classification"
            steps = ["R runs cross-validation; Esc cancels while it runs" ...
                "Left/Right arrows step through the tuning grid" ...
                "Tap a point to name the sample; Esc clears" ...
                "Switch to SIMCA; Ctrl+Z switches back"];
        case "Diagnostics"
            steps = ["Tap a sample or table row; Up/Down arrows move the selection" ...
                "F flags it with the reason shown; U unflags" ...
                "Shift+click and Shift+drag add samples (ringed in every plot); A adds the next; F flags them all" ...
                "Map Scores: X and Y (Shift: back) step the components; both T² ellipses in the legend" ...
                "Left/Right arrows switch the lower plot (Q-Q plot, explained variance)" ...
                "R runs CV, I importance, S Shapley; Esc stops Shapley" ...
                "Esc clears the selection"];
        case "Validation"
            steps = ["1, 2, 3 switch Prediction, Compare, Method performance" ...
                "A assesses method performance" ...
                "Tap a point to ring it; Up/Down arrows move the mark; Esc clears"];
        otherwise   % Workbench
            steps = ["Up/Down arrows or 1-8 choose a stage" ...
                "Enter opens the stage window beside the sidebar" ...
                "In that window press its primary button: the stage is set" ...
                "Ctrl+Z in the workbench takes the hand-off back" ...
                "Delete clears the stage"];
    end
    steps = [steps common];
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

function closeWindow(app)
    if isvalid(app)
        close(app);
    end
end
