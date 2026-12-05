function result = demoPLSValidation(options)
    %demoPLSValidation - Choose PLS components using grouped folds
    %   RESULT = demoPLSValidation ranks two and four components on
    %   calibration folds, then evaluates new specimen groups once.
    %   Figures show the cross-validation curve, predicted against
    %   reference for calibration and test, and the test residuals.
    %
    %   The demo pauses interactively and narrates in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   CreateFigures=false returns results without opening graphics.
    %
    %   See also demoCoffeePLSDA, patworks.modelSelection.plsPathSearch,
    %       patworks.plot.cvCurve, patworks.plot.predicted
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.CreateFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    interactive = demoSupport.showSteps(options.PauseBetweenSteps);
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Inspect the partition", ...
        "Two scans can share a specimen. Keep each specimen in one group.");
    % @demo 1
    d = demoSupport.makeSpectra();
    spectra = syntheticSpectra(d);
    cal = spectra.role("calibration");
    test = spectra.role("test");
    % @end
    if interactive
        fprintf("%d calibration specimens and %d untouched test specimens.\n", ...
            numel(unique(d.Cal.Groups)),numel(unique(d.Test.Groups)));
    end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(d.Cal.Groups(1:8),d.Cal.FoldIDs(1:8),VariableNames=["Specimen","Fold"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Choose components on calibration groups", ...
        "Each fold refits the smoother and centering on its training scans, then scores PLS with two and four components.");
    % @demo 2
    recipe = @(~) patworks.Pipeline({ ...
        patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
        patworks.preprocessing.MeanCenter()});
    search = patworks.modelSelection.plsPathSearch(recipe,struct('Name',"SG11 + MC"),[2 4], ...
        cal.X,cal.Y,FoldIDs=d.Cal.FoldIDs,Groups=d.Cal.Groups, ...
        Scoring="rmse",Aggregation="pooled");
    fitted = search.BestEstimator;
    % @end
    counts = reshape(search.Results.NumComponents,1,[]);
    errors = reshape(search.Results.SelectionScore,1,[]);
    candidates = table(counts.',errors.',VariableNames=["Components","CalibrationCVRMSE"]);
    demoSupport.observe(options.PauseBetweenSteps,candidates);
    figures = gobjects(1,0);
    if options.CreateFigures
        % @demo 2
        curve = patworks.plot.cvCurve(search, cal, Visible=options.Visible);
        % @end
        figures = curve.Figure;
        demoSupport.observe(options.PauseBetweenSteps,curve.Figure);
    end

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal the untouched test groups", ...
        "Compare the fit, the pooled out-of-fold predictions used for tuning, and the predictions on new specimens.");
    % @demo 3
    calPrediction = fitted.predict(cal);
    testPrediction = fitted.predict(test);
    % @end
    calGroups = numel(unique(d.Cal.Groups));
    testGroups = numel(unique(d.Test.Groups));
    % @demo 3
    statistics = demoSupport.calibrationPerformance( ...
        cal.Y,calPrediction,search.BestCV.OutOfFoldPredictions,test.Y,testPrediction, ...
        SpecimenCounts=[calGroups calGroups testGroups],CreateFigure=false);
    % @end
    if options.CreateFigures
        % @demo 3
        comparison = patworks.plot.predicted(fitted, cal, test, Visible=options.Visible);
        errorsByLevel = patworks.plot.residuals(fitted, test, Versus="reference", Visible=options.Visible);
        % @end
        figures = [figures comparison.Figure errorsByLevel.Figure];
        demoSupport.observe(options.PauseBetweenSteps,comparison.Figure);
    end
    scores = statistics.Summary;
    metrics = struct('ChosenComponents',search.BestNumComponents, ...
        'CalibrationRMSE',scores.RMSE(1),'SelectedCVRMSE',scores.RMSE(2), ...
        'TestRMSE',scores.RMSE(3),'TestBias',scores.Bias(3),'TestR2',scores.R2(3));
    metrics.CandidateComponents = counts;
    metrics.CalibrationCVRMSE = errors;
    testTable = table(d.Test.Groups,test.Y,testPrediction, ...
        testPrediction-test.Y,VariableNames=["Specimen","Reference","Prediction","Error"]);
    if interactive
        disp(testTable);
        disp(scores);
    end
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Candidate choice uses grouped calibration folds. New specimen groups are scored after refitting.');
    result.Candidates = candidates;
    result.TestPredictions = testTable;
    result.Model = fitted;
    result.RegressionStatistics = statistics;
end

function data = syntheticSpectra(d)
    % Calibration and test scans of makeSpectra in one SpectralData with Role and Specimen.
    nCal = size(d.Cal.Noisy,1);
    nTest = size(d.Test.Noisy,1);
    roles = [repmat("calibration",nCal,1); repmat("test",nTest,1)];
    samples = table(roles,[d.Cal.Groups; d.Test.Groups],'VariableNames',{'Role','Specimen'});
    data = patworks.SpectralData([d.Cal.Noisy; d.Test.Noisy], Axis=d.Axis, ...
        AxisName="Wavelength", AxisUnits="nm", Y=[d.Cal.y; d.Test.y], ...
        ResponseNames="Analyte", ResponseUnits="a.u.", Samples=samples, Name="synthetic");
end
