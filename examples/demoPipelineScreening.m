function result = demoPipelineScreening(options)
    %demoPipelineScreening - Screen combinatorial preprocessing & variable-selection pipelines
    %   RESULT = demoPipelineScreening evaluates combinations of Savitzky-Golay
    %   parameter sweeps, scatter normalization (+/- SNV / MSC), column scaling
    %   (+/- MeanCenter / StandardScaler), and variable selection (full-spectrum,
    %   iPLS intervals, VIP, and Selectivity Ratio) across PLS latent-variable
    %   paths on the bundled beer study's 40 calibration spectra, keeping the
    %   20 external test spectra strictly outside screening.
    %
    %   The stages are named (Derivative, Scatter, Scaling, Wavelengths), so
    %   each becomes a column of RESULT.Screening.Models. The overfit-ratio
    %   plot (RMSECV/RMSEC vs. RMSECV), the search path and the interactive
    %   ScreeningInspector show the Pareto front, the sweet spot and the
    %   wavelength consensus. The top-ranked model (BestModelID: the sweet-spot
    %   model with the fewest LVs) is rebuilt with reconstructScreenedPipeline,
    %   checked for <= 1e-13 parity and scored once on the untouched test set.
    %
    %   See also patworks.modelSelection.screenPLS,
    %       patworks.modelSelection.screeningPlan,
    %       patworks.modelSelection.stepGrid,
    %       patworks.modelSelection.reconstructScreenedPipeline,
    %       patworks.plot.screening, patworks.plot.searchPath,
    %       patworks.inspector.ScreeningInspector

    arguments
        options.Visible {mustBeTextScalar, mustBeMember(options.Visible, ["on", "off"])} = demoSupport.defaultVisibility()
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end

    demoSupport.reviewStep(options.PauseBetweenSteps, 1, ...
        "Define composable preprocessing & variable-selection stage grids", ...
        "Restrict to the linear < 2.5 AU detector region from calibration only, then name four stages, each a list of options ([] = skip): derivative, scatter, scaling and wavelength selection.");
    % @demo 1
    % Calibration-only < 2.5 AU mask excludes the saturated O-H water band (> 1326 nm)
    beer = patworks.datasets.load("beer");
    cal = beer.role("calibration");
    keepMask = all(cal.X <= 2.5, 1);
    cal = cal.select(':', keepMask);
    test = beer.role("test").select(':', keepMask);
    meta = struct("XAxis", cal.Axis);

    splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    sgSteps = patworks.modelSelection.stepGrid( ...
        @patworks.preprocessing.SavGol, Window=[7, 15, 25], PolyOrder=[2, 3], Derivative=0:2);
    iplsSteps = patworks.modelSelection.intervalSteps( ...
        cal.NumVariables, Width=40, Step=40, Metadata=meta);

    % One field per stage, in the order the steps are applied. Fixed windows
    % (iplsSteps) learn nothing; the VIP/SR selectors are refitted per fold.
    stages = struct();
    stages.Derivative = {[], sgSteps};
    stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
    stages.Scaling = {[], patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};
    stages.Wavelengths = {[], iplsSteps, ...
        patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1.0, ...
            ModelFactory=@() patworks.regression.PLS(NumComponents=4)), ...
        patworks.featureSelection.FoldPLSSelector(Method="sr", TopK=40, ...
            ModelFactory=@() patworks.regression.PLS(NumComponents=4))};
    % @end
    inputPlot = patworks.plot.spectra(cal, ColorBy="original extract", ...
        Title="Calibration beer spectra (< 2.5 AU region)", Visible=options.Visible);
    demoSupport.observe(options.PauseBetweenSteps, inputPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps, 2, ...
        "Screen all valid pipeline x LV combinations via prefix-tree PLS paths", ...
        "Row-stateless prefixes are hoisted once without leakage, fold-dependent references/selectors fit strictly inside training splits, and LVs 2:6 score in one vectorized pass.");
    % @demo 2
    % Sweet spot: RMSECV / RMSEC <= 1.25 and RMSECV within 32 % of the lowest
    % (RMSECVTolerance="1se" derives the limit from the fold spread instead).
    % Rank 1 (BestModelID) is the sweet-spot model with the fewest LVs.
    screening = patworks.modelSelection.screenPLS( ...
        stages, 2:6, cal.X, cal.Y, Splits=splits, ...
        Metadata=meta, MaxRatio=1.25, RMSECVTolerance=0.32, TopK=20, NJobs=options.NJobs);

    chosenModelID = screening.BestModelID;
    topTable = sortrows(screening.Models(screening.Models.Rank <= 5, ...
        ["Rank", "ModelID", "Derivative", "Scatter", "Scaling", "Wavelengths", ...
        "NumComponents", "NumVariables", "RMSEC", "RMSECV", "Ratio"]), "Rank");
    bestPerScatter = groupsummary(screening.Models, "Scatter", "min", "RMSECV");
    % @end
    demoSupport.observe(options.PauseBetweenSteps, topTable);

    demoSupport.reviewStep(options.PauseBetweenSteps, 3, ...
        "Inspect the RMSECV vs. (RMSECV / RMSEC) Pareto frontier, the search path & consensus bands", ...
        "Models in the lower-left sweet spot combine low cross-validated error with a healthy overfit ratio near unity; the search path shows which option of each stage mattered.");
    % @demo 3
    ratioPlot = patworks.plot.screening(screening, ColorBy="selection", Chosen=chosenModelID, ...
        Units=cal.ResponseUnits(1), Visible=options.Visible);
    pathPlot = patworks.plot.searchPath(screening, Units=cal.ResponseUnits(1), Visible=options.Visible);

    inspector = patworks.inspector.ScreeningInspector(screening, cal, XTest=test);
    inspectorFig = inspector.inspect(Visible=options.Visible);
    inspector.selectModel(chosenModelID);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ratioPlot.Figure);
    demoSupport.observe(options.PauseBetweenSteps, pathPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps, 4, ...
        "Verify standalone pipeline parity (<= 1e-13) and score the untouched test set once", ...
        "Rebuild the top-ranked model as an ordinary Pipeline, confirm exact RMSEC/RMSECV agreement against crossValidate, and evaluate external RMSEP once.");
    % @demo 4
    chosenRow = screening.Models(screening.Models.ModelID == chosenModelID, :);
    rebuiltTemplate = patworks.modelSelection.reconstructScreenedPipeline(screening, chosenModelID);
    rebuiltFitted = rebuiltTemplate.fit(cal.X, cal.Y, Metadata=meta);
    rebuiltCV = patworks.modelSelection.crossValidate( ...
        rebuiltTemplate, cal.X, cal.Y, Splits=splits, ...
        Scoring="rmse", Aggregation="pooled", Metadata=meta, NJobs=1);

    exactRMSEC = patworks.metrics.rmse(cal.Y, rebuiltFitted.predict(cal.X, Metadata=meta));
    rmsecParityDelta = abs(exactRMSEC - chosenRow.RMSEC);
    rmsecvParityDelta = abs(rebuiltCV.PooledScore - chosenRow.RMSECV);
    assert(rmsecParityDelta <= 1e-13 && rmsecvParityDelta <= 1e-13, ...
        "demoPipelineScreening:ParityMismatch", ...
        "Standalone reconstructed pipeline must match screenPLS within 1e-13.");

    testPred = rebuiltFitted.predict(test);
    rmsep = patworks.metrics.rmse(test.Y, testPred);
    r2Test = patworks.metrics.r2(test.Y, testPred);
    predictedPlot = patworks.plot.predicted(rebuiltFitted, cal, test, Visible=options.Visible);
    % @end

    metrics = struct( ...
        "CalibrationSamples", cal.NumSamples, ...
        "TestSamples", test.NumSamples, ...
        "RetainedChannels", cal.NumVariables, ...
        "ScreenedModels", screening.NumModels, ...
        "ScreenedPipelines", screening.NumPipelines, ...
        "ParetoCount", nnz(screening.Models.IsPareto), ...
        "SweetSpotCount", nnz(screening.Models.InSweetSpot), ...
        "MinRMSECVModelID", screening.MinRMSECVModelID, ...
        "SelectedModelID", chosenRow.ModelID, ...
        "SelectedLVs", chosenRow.NumComponents, ...
        "SelectedVariables", chosenRow.NumVariables, ...
        "RMSEC", chosenRow.RMSEC, ...
        "RMSECV", chosenRow.RMSECV, ...
        "OverfitRatio", chosenRow.Ratio, ...
        "RMSECParityDelta", rmsecParityDelta, ...
        "RMSECVParityDelta", rmsecvParityDelta, ...
        "ExternalRMSEP", rmsep, ...
        "ExternalR2", r2Test);

    result = demoSupport.result(mfilename, [inputPlot.Figure, ratioPlot.Figure, pathPlot.Figure, inspectorFig, predictedPlot.Figure], metrics, ...
        "Combinatorial screening evaluates arbitrary PATworks preprocessing and variable-selection grids strictly inside calibration splits, proves <= 1e-13 standalone reconstruction parity, and verifies generalization once on the external test set.");
    result.Screening = screening;
    result.ReconstructedPipeline = rebuiltFitted;
    result.Inspector = inspector;
    result.BestPerScatter = bestPerScatter;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(topTable);
        disp(bestPerScatter);
        disp(result.Metrics);
    end
end
