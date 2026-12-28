function result = demoExperimentWindows(options)
    %demoExperimentWindows - Plan an experiment and find the best setting in two windows
    %   R = demoExperimentWindows takes one experiment through the two
    %   windows for designed experiments. patworks.app.Experiment plans the
    %   runs for three factors (temperature, pH and time), and takes the
    %   results back. patworks.app.ResponseSurface fits the yield and an
    %   impurity, finds the setting with the highest yield that keeps the
    %   impurity at most 1.3 %, says which run to make next if one wants to
    %   go on, and checks the setting with three new runs. The demo calls the
    %   public methods behind the buttons and keys. The process is simulated;
    %   nothing here is a measurement.
    %
    %   At the end the scripts of both windows run one after the other, and
    %   the demo checks that they make the same plan, models and setting.
    %   R.Plan is the plan, R.Results the results in its standard order,
    %   R.Best the setting found, R.Next the suggested run with the advice,
    %   R.Confirmation the check with new runs and R.Script the two scripts
    %   together.
    %
    %   R = demoExperimentWindows(Visible="on") shows both windows while
    %   they are driven; KeepOpen=true leaves them open at the end (they are
    %   closed by default). The run sheet goes to a temporary file, which is
    %   deleted.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.app.Experiment, patworks.app.ResponseSurface,
    %       demoExperimentalDesign, demoWorkbench
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
        options.KeepOpen (1,1) logical = false
    end
    mode = options.PauseBetweenSteps;
    stream = RandStream('mt19937ar', 'Seed', 26);   % scatter of the simulated process
    demoSupport.reviewStep(mode,1,"Experiment: name the factors and the goal", ...
        "The window suggests a type of plan and a number of runs and says why. The line between its plots tells what the plan can show, the worst first. What would you still want to improve before you go to the laboratory?");
    % @demo 1
    factors = patworks.doe.FactorSchema(["Temperature" "pH" "Time"], ...
        Bounds=[40 80; 5 8; 10 60], Units=["degC" "" "min"]);
    app = patworks.app.Experiment(factors, Goal="optimize", Visible=options.Visible);
    suggestedRuns = app.Suggestion.NumRuns;
    % @end
    cleanupPlan = onCleanup(@() closeUnlessKept(app, options.KeepOpen)); %#ok<NASGU>
    demoSupport.observe(mode,app.Suggestion.Reason);
    demoSupport.observe(mode,app.Check);

    demoSupport.reviewStep(mode,2,"Hold the plan and try one run more", ...
        "Keep the suggested plan to compare with (H), then ask for one run more (right arrow). The chance to find an effect of twice the scatter of one run rises, and the last sentence compares the prediction errors. Is that worth a run to you?");
    % @demo 2
    holdPlan(app);
    setDesign(app, NumRuns=suggestedRuns + 1);
    chances = [app.Held.Power(1:3, ["Term" "Power"]), ...
        table(app.result().Power.Power(1:3), VariableNames="PowerOneRunMore")];
    % @end
    demoSupport.observe(mode,chances);
    demoSupport.observe(mode,app.Check);

    demoSupport.reviewStep(mode,3,"The run sheet goes out and comes back", ...
        "Save run sheet writes the runs in random order with an empty column per result. The simulated laboratory fills it in; one impurity assay is late and is typed in afterwards. Results are matched by run ID, so the order of the rows does not matter.");
    file = string(tempname) + ".csv";
    cleanupFile = onCleanup(@() deleteIfPresent(file)); %#ok<NASGU>
    % @demo 3
    measured = simulatedProcess(app.Plan.PhysicalRuns, stream);
    late = app.Plan.RunIDs(4);
    setResponses(app, ["Yield" "Impurity"], ["%" "%"]);
    saveRunSheet(app, file);
    sheet = readtable(file, TextType="string");
    [~, run] = ismember(sheet.RunID, app.Plan.RunIDs);
    sheet.Yield = measured.Yield(run);
    sheet.Impurity = measured.Impurity(run);
    sheet.Impurity(sheet.RunID == late) = NaN;
    writetable(sheet, file);
    readResults(app, file);
    setResult(app, late, "Impurity", measured.Impurity(4));
    commit(app);
    % @end
    demoSupport.observe(mode,head(app.Results));

    demoSupport.reviewStep(mode,4,"Response surface: the highest yield within the limits", ...
        "Analyze results opens the second window on the plan and its results. With a goal and limits it finds the best setting. The highest yield lies on the limit of the impurity: how often would a run there miss that limit?");
    % @demo 4
    surface = analyse(app);
    setGoal(surface, "Yield", Goal="maximize", Limits=[84 Inf]);
    setGoal(surface, "Impurity", Limits=[-Inf 1.3]);
    onLimit = surface.result().Best;
    % @end
    cleanupSurface = onCleanup(@() closeUnlessKept(surface, options.KeepOpen)); %#ok<NASGU>
    demoSupport.observe(mode,onLimit.Setting);
    demoSupport.observe(mode,bestTable(onLimit));

    demoSupport.reviewStep(mode,5,"Keep the range of a new run inside", ...
        "About every second run on the limit misses it. Keep the range inside asks that the whole 95 % range of a new run meets the limits. How much yield does that cost?");
    % @demo 5
    setRequire(surface, "interval");
    showBest(surface);
    inside = surface.result().Best;
    % @end
    demoSupport.observe(mode,inside.Setting);
    demoSupport.observe(mode,bestTable(inside));

    demoSupport.reviewStep(mode,6,"Next runs: is one more run worth it?", ...
        "The page Next runs asks a smooth model that needs no formula. You say which gain is worth a run to you, here 1 percentage point of yield. It answers with a run to make, what this run may gain, and the chance that nothing better by more than that is left. This takes some seconds. Read what it says about the second-order model: would you make this run, or confirm what you have?");
    % @demo 6
    setWorthRun(surface, 1, "Yield");
    suggestRuns(surface, 1);
    next = surface.result().Next;
    % @end
    demoSupport.observe(mode,next.Settings);
    demoSupport.observe(mode,next.Advice);

    demoSupport.reviewStep(mode,7,"Confirm the setting with three new runs", ...
        "Here we drop the suggested run and confirm. A setting that was chosen for its prediction needs new runs. The window compares their mean with the range the model gives for a mean of three runs. This checks this setting only.");
    % @demo 7
    dropRuns(surface);
    startConfirmation(surface, 3);
    newRuns = simulatedProcess(repmat(inside.Setting, 3, 1), stream);
    setConfirmation(surface, newRuns{:, :});
    commit(surface);
    % @end
    found = surface.result();
    demoSupport.observe(mode,found.Confirmation);

    demoSupport.reviewStep(mode,8,"The two scripts make the same result", ...
        "Copy as code gives a script for each window. They use the same variable names, so they run one after the other. Do they make the plan, the models and the setting that the windows show?");
    % @demo 8
    code = generateCode(app) + newline + newline + generateCode(surface);
    made = runScripts(code);
    same = isequaln(made.Plan, app.Plan) && isequaln(made.Results, app.Results) && ...
        isequaln(made.Models, found.Models) && isequaln(made.Best, found.Best) && ...
        isequaln(made.Confirmation, found.Confirmation);
    map = patworks.plot.designSpace(app.Plan, found.Models{1}, ...
        Fixed=struct('Time', found.Setting.Time), ResponseName="Yield", ResponseUnits="%", ...
        Title="Simulated yield at the time of the best setting", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,code);
    demoSupport.observe(mode,map.Figure);
    if ~same
        error('patworks:demos:ExperimentScript','The scripts of the two windows did not make what the windows show.');
    end

    metrics = struct('SuggestedRuns',suggestedRuns, ...
        'NumRuns',height(app.Plan.PhysicalRuns), ...
        'YieldOnLimit',onLimit.Predicted(1), ...
        'YieldRangeInside',inside.Predicted(1), ...
        'ImpurityUpper',inside.Upper(2), ...
        'ChanceNothingBetter',next.Stop.Chance, ...
        'MeansConfirmed',all(found.Confirmation.Inside), ...
        'ScriptsRebuildResult',same);
    result = demoSupport.result(mfilename,map.Figure,metrics, ...
        'Both windows were driven through their public methods on a simulated process; their scripts make the same plan, models and setting.');
    result.Plan = app.Plan;
    result.Results = app.Results;
    result.Best = inside;
    result.Next = next;
    result.Confirmation = found.Confirmation;
    result.Script = code;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function measured = simulatedProcess(runs, stream)
    % Invented for this demo: two quadratics in the coded factors plus normal
    % scatter with a standard deviation of 0.6 % (yield) and 0.07 % (impurity).
    t = (runs.Temperature - 60)/20;
    p = (runs.pH - 6.5)/1.5;
    m = (runs.Time - 35)/25;
    yield = 88 + 3*t + 1.2*p + 4*m - 1.5*t.*p - 2*t.*m - 5.5*t.^2 - 4*p.^2 - 2.2*m.^2;
    impurity = 1.15 + 0.6*t + 0.2*p + 0.4*m + 0.3*t.*m + 0.2*t.^2 + 0.2*p.^2;
    scatter = sqrt(2)*erfinv(2*rand(stream, height(runs), 2) - 1);
    measured = table(round(yield + 0.6*scatter(:, 1), 1), round(impurity + 0.07*scatter(:, 2), 2), ...
        VariableNames=["Yield" "Impurity"]);
end

function list = bestTable(best)
    % Prediction and range of a new run at the setting of findBestSetting.
    list = table(["Yield"; "Impurity"], best.Predicted(:), best.Lower(:), best.Upper(:), best.RangeInside(:), ...
        VariableNames=["Response" "Predicted" "Lower" "Upper" "RangeInside"]);
end

function made = runScripts(code)
    % Run both scripts in one workspace; return what they make.
    [plan, results, best, confirmation] = deal([]);
    models = {};
    eval(code);
    made = struct('Plan', plan, 'Results', results, 'Models', {models}, ...
        'Best', best, 'Confirmation', confirmation);
end

function deleteIfPresent(file)
    if isfile(file)
        delete(file);
    end
end

function closeUnlessKept(app, keep)
    % close from code never asks
    if keep || ~isvalid(app) || app.IsClosed
        return
    end
    close(app);
end
