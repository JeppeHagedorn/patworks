function result = demoWorkbench(options)
    %demoWorkbench - Run a beer calibration through the Workbench, stage by stage
    %   R = demoWorkbench drives patworks.app.Workbench on the bundled beer
    %   data through the public methods that its windows' buttons and keys
    %   call: Data (cut the water band), CV scheme (venetian blinds),
    %   Preprocessing (SNV), Model (PLS, van der Voet's suggestion),
    %   Diagnostics and Validation (statistics per cohort). It then runs
    %   the script the Workbench assembled and checks that it rebuilds the
    %   same fitted model. R.Workflow is the patworks.app.WorkflowState,
    %   R.Script the assembled script and R.Statistics the Validation table.
    %
    %   R = demoWorkbench(Visible="on") shows each window while it is
    %   driven; KeepOpen=true leaves the Workbench and its windows open at
    %   the end (they are closed by default). Without a screen every step
    %   runs the same way with Visible="off".
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.app.Workbench, patworks.app.WorkflowState,
    %       demoClassifierComparison, demoCalibrationReport
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
        options.KeepOpen (1,1) logical = false
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Open the Workbench on the beer data", ...
        "The Workbench lists the eight stages of a calibration, all not started. Every button and key of a window calls a public method, so this demo presses them from code. Which stage would you open first?");
    % @demo 1
    d = patworks.datasets.load("beer");
    wb = patworks.app.Workbench(d, DataName="d", Visible=options.Visible);
    % @end
    cleanup = onCleanup(@() closeUnlessKept(wb, options.KeepOpen)); %#ok<NASGU>
    demoSupport.observe(mode,overview(wb));

    demoSupport.reviewStep(mode,2,"Data: cut the water band and hand the data back", ...
        "Above about 1330 nm water absorbs nearly all light. In the window: type the range, press Cut, then Use data. The cut is recorded in a Curation; the original data is never changed.");
    % @demo 2
    app = open(wb, "data");
    cutRange(app, 1330, 2250);
    commit(app);
    % @end
    demoSupport.observe(mode,wb.Workflow.Curation);

    demoSupport.reviewStep(mode,3,"CV scheme: venetian blinds with 5 splits", ...
        "The CV scheme window opens on the default design of every window. Its checks name any group or replicate scan that sits on both sides of a split. Does any leak here?");
    % @demo 3
    app = open(wb, "splits");
    checks = app.Checks;
    commit(app);
    % @end
    demoSupport.observe(mode,checks);

    demoSupport.reviewStep(mode,4,"Preprocessing: SNV", ...
        "Choose SNV in the Add a step list and press Use recipe. The recipe is unfitted: every later window refits it on the training rows of each split.");
    % @demo 4
    app = open(wb, "recipe");
    addStep(app, "SNV");
    commit(app);
    % @end
    demoSupport.observe(mode,overview(wb));

    demoSupport.reviewStep(mode,5,"Model: choose the number of latent variables", ...
        "Run cross-validation (R) over 1-8 components. The curve marks the lowest RMSECV and van der Voet's suggestion, the fewest components whose CV errors are not significantly larger. Which would you choose, and why?");
    % @demo 5
    app = open(wb, "model");
    setGrid(app, 1, 8);
    runCrossValidation(app);
    curve = app.Curve;
    useSuggestion(app, "vanDerVoet");
    commit(app);
    % @end
    demoSupport.observe(mode,curve);

    demoSupport.reviewStep(mode,6,"Diagnostics and Validation", ...
        "Diagnostics opens on the fitted model (Williams plot: leverage against studentized residual). Validation reports RMSEC, RMSECV and RMSEP per cohort. The test beers were shown in the Model window, so the workflow records that the model was chosen after they were seen.");
    % @demo 6
    app = open(wb, "diagnostics");
    showMap(app, "williams");
    commit(app);
    app = open(wb, "validation");
    statistics = app.Statistics;
    commit(app);
    % @end
    demoSupport.observe(mode,statistics);

    demoSupport.reviewStep(mode,7,"The assembled script rebuilds the model", ...
        "generateCode gives one script with fixed names (curated, cal, splits, recipe, model, fitted, cv). Run it on the original data: is its fitted model the one the Workbench holds?");
    % @demo 7
    ws = wb.result();   % the output variable "result" shadows the method name
    code = generateCode(wb);
    rebuilt = runScript(code, d);
    same = isequaln(rebuilt, ws.Fitted);
    test = ws.Data.role("test");
    predictedPlot = patworks.plot.predicted(ws.Fitted, ws.Calibration, test, ...
        Title="Beer extract: the Workbench model", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,code);
    demoSupport.observe(mode,predictedPlot.Figure);
    if ~same
        error('patworks:demos:WorkbenchScript','The assembled script did not rebuild the fitted model.');
    end

    components = ws.Model.Steps{end}.NumComponents;
    metrics = struct('NumComponents',components, ...
        'RMSECV',ws.CV.Score, ...
        'RMSEP',patworks.metrics.rmse(test.Y, predict(ws.Fitted, test)), ...
        'ScriptRebuildsModel',same, ...
        'StaleStages',numel(staleStages(ws)));
    result = demoSupport.result(mfilename,predictedPlot.Figure,metrics, ...
        'Every Workbench stage was handed back through the windows'' public methods; the assembled script rebuilds the same model.');
    result.Workflow = ws;
    result.Script = code;
    result.Statistics = statistics;
    result.Citation = d.Provenance.Citation;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function fitted = runScript(code, d) %#ok<INUSD>
    % Run the assembled script with the original data in d; return its fitted model.
    fitted = [];
    eval(code);
end

function closeUnlessKept(wb, keep)
    % close from code never asks; it also closes every window the Workbench opened
    if keep || ~isvalid(wb) || wb.IsClosed
        return
    end
    close(wb);
end
