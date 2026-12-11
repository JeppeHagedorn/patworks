function states = workbenchStates()
    %workbenchStates - Gallery states of the Workbench app window
    %   STATES = appGallery.workbenchStates() returns the gallery states of
    %   this window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file. The
    %   workflows are made by plain API calls (the workbench fits nothing).
    %
    %   Example:
    %       states = appGallery.workbenchStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("workbench-regression", ...
            "Workbench on beer with the stages up to the model done: 1 scan excluded and 1 range cut, venetian splits, SNV + Savitzky-Golay recipe, no variable selection, PLS 3 LV with its RMSECV; Explore skipped; Diagnostics and Validation not started (they open on the fitted model); the assembled script in the main area.", ...
            "app", @appGallery.beerData, @(data, position) workbenchState(data, position, false))
        appGallery.entry("workbench-stale", ...
            "The same workflow after the recipe was changed to MSC: Variable selection and Model in coral (stale, reopen them) and written as comments in the script.", ...
            "app", @appGallery.beerData, @(data, position) workbenchState(data, position, true))
        ];
end

function app = workbenchState(data, position, stale)
    ws = patworks.app.WorkflowState(data, DataName="beer");
    ws = setCuration(ws, patworks.Curation().excludeSamples(data.SampleID(2), Reason="air spectrum") ...
        .excludeRange(1880, 2250));
    ws = useDefaultSplits(ws);
    recipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1)});
    ws = setRecipe(ws, recipe);
    ws = setSelection(ws, "none", []);
    model = patworks.Pipeline([recipe.Steps, {patworks.regression.PLS(NumComponents=3)}]);
    cal = ws.Calibration;
    y = responses(ws);
    cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
    ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
    if stale
        ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.MSC()}));
    end
    app = patworks.app.Workbench(Workflow=ws, Position=position, Visible="off");
end
