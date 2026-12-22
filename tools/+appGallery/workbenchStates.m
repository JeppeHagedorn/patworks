function states = workbenchStates()
    %workbenchStates - Gallery states of the Workbench app window
    %   STATES = appGallery.workbenchStates() returns the gallery states of
    %   this window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file. The
    %   workflows are made by plain API calls and the stage windows'
    %   public methods (the workbench fits nothing).
    %
    %   Example:
    %       states = appGallery.workbenchStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("workbench-regression", ...
            "Workbench on beer with the stages up to the model done: 1 scan excluded and 1 range cut, venetian splits, SNV + Savitzky-Golay recipe, no variable selection, PLS 3 LV with its RMSECV and RPDCV (SD/RMSE); Explore skipped; Diagnostics and Validation not started (they open on the fitted model); the Summary tab in the main area with the CV predictions against the reference (no CV curve: the model was set by code).", ...
            "app", @appGallery.beerData, @(data, position) workbenchState(data, position, false))
        appGallery.entry("workbench-stale", ...
            "The same workflow after the recipe was changed to MSC: Variable selection and Model in coral (stale, reopen them) in the sidebar and in the Summary, whose plots are titled stale.", ...
            "app", @appGallery.beerData, @(data, position) workbenchState(data, position, true))
        appGallery.entry("workbench-summary", ...
            "A completed workflow on beer: the model chosen in the Model window (PLS, grid 1-8, 3 LV), one scan flagged in Diagnostics and the Validation statistics; the Summary shows the data, splits, recipe, the model with RMSEC, RMSECV and RMSEP and their RPDC, RPDCV and RPDP (SD/RMSE), the CV curve with the chosen value, predicted against reference (CV and test), the statistics table and under it the reference SD and RPD per cohort.", ...
            "app", @appGallery.beerData, @completedState)
        appGallery.entry("workbench-empty", ...
            "patworks.app.Workbench() with no data: every stage not available yet, the Summary says to press Import… to read spectra from a file.", ...
            "app", @appGallery.beerData, @(~, position) patworks.app.Workbench(Position=position, Visible="off"))
        ];
end

function app = workbenchState(data, position, stale)
    ws = modelledWorkflow(data);
    if stale
        ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.MSC()}));
    end
    app = patworks.app.Workbench(Workflow=ws, Position=position, Visible="off");
end

function ws = modelledWorkflow(data)
    ws = curatedWorkflow(data);
    recipe = ws.Recipe;
    model = patworks.Pipeline([recipe.Steps, {patworks.regression.PLS(NumComponents=3)}]);
    cal = ws.Calibration;
    y = responses(ws);
    cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
    ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
end

function ws = curatedWorkflow(data)
    ws = patworks.app.WorkflowState(data, DataName="beer");
    ws = setCuration(ws, patworks.Curation().excludeSamples(data.SampleID(2), Reason="air spectrum") ...
        .excludeRange(1880, 2250));
    ws = useDefaultSplits(ws);
    recipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1)});
    ws = setRecipe(ws, recipe);
    ws = setSelection(ws, "none", []);
end

function app = completedState(data, position)
    % The stage windows are driven by their public methods, hidden, and
    % their results accepted as the workbench accepts them.
    ws = curatedWorkflow(data);
    model = patworks.app.Model(ws.Data, Recipe=ws.modelRecipe(), Splits=ws.Splits, Curation=ws.Curation, ...
        Visible="off");
    closer = onCleanup(@() close(model));
    setGrid(model, 1, 8);
    runCrossValidation(model);
    setValue(model, 3);
    ws = accept(ws, "Model", result(model));
    clear closer
    recipe = patworks.Pipeline(ws.Model.Steps(1:end-1));
    diagnostics = patworks.app.Diagnostics(ws.Fitted, ws.Original, Recipe=recipe, Splits=ws.Splits, ...
        Model=ws.Model, Curation=ws.Curation, Visible="off");
    closer = onCleanup(@() close(diagnostics));
    flag(diagnostics, 3, "check the cuvette");
    ws = accept(ws, "Diagnostics", result(diagnostics));
    clear closer
    validation = patworks.app.Validation(ws.Fitted, ws.Data, CV=ws.CV, Curation=ws.Curation, Visible="off");
    closer = onCleanup(@() close(validation));
    ws = accept(ws, "Validation", result(validation));
    clear closer
    app = patworks.app.Workbench(Workflow=ws, Position=position, Visible="off");
end
