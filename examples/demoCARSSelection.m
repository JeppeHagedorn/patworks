function result = demoCARSSelection(options)
    %demoCARSSelection - Compare CARS and full-spectrum PLS on beer spectra
    %   R = demoCARSSelection tunes both models on four common calibration
    %   folds and predicts the supplied external holdout. Compare the final
    %   mask and residuals, and inspect R.Search.Results for all settings.
    %
    %   R = demoCARSSelection(Visible="off") runs without showing the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoBeerTuning, patworks.featureSelection.CARSSelector,
    %       patworks.plot.regions, patworks.plot.comparison
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare CARS and full-spectrum PLS on beer spectra", ...
        "Inspect the full NIR range before selecting channels. Which parts of the spectrum would you expect to survive repeated elimination?");
    % @demo 1
    beer = patworks.datasets.load("beer");
    cal = beer.role("calibration");
    test = beer.role("test");
    folds = patworks.modelSelection.makeSplits(cal.NumSamples,Method="kfold",NumFolds=4,Seed=2300);
    components = [1 2 4 6];
    inputPlot = patworks.plot.spectra(cal,ColorBy="original extract", ...
        Title="Full wavelength range available to CARS",Visible=options.Visible);
    % @end
    plain = @(s) patworks.regression.PLS(NumComponents=s.Components,Scale=false);
    demoSupport.observe(options.PauseBetweenSteps,inputPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Tune the baseline and selector", ...
        "CARS learns which variables to retain inside each training fold.");
    % @demo 2
    baseline = patworks.modelSelection.gridSearch(plain, ...
        struct('Components',num2cell(components)),cal.X,cal.Y,Splits=folds);
    [stopGrid,componentGrid] = ndgrid([1 4 8],components);
    settings = struct('Stop',num2cell(stopGrid(:)),'Components',num2cell(componentGrid(:)));
    withCARS = @(s) patworks.Pipeline({patworks.featureSelection.CARSSelector( ...
        NumIterations=20,StopIteration=s.Stop,NumComponents=s.Components,Seed=2300),plain(s)});
    selected = patworks.modelSelection.gridSearch(withCARS,settings,cal.X,cal.Y,Splits=folds);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(baseline.BestScore,selected.BestScore,VariableNames=["FullCVError","CARSCVError"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal the selected wavelengths and test error", ...
        "Compare the size of the selected panel and prediction error on the same held-out beers. Points below the 1:1 line are beers that CARS-PLS predicts better.");
    % @demo 3
    fullPrediction = predict(baseline.BestEstimator,test.X);
    carsPrediction = predict(selected.BestEstimator,test.X);
    selector = selected.BestEstimator.Steps{1};
    names = ["Full-spectrum PLS";"CARS-PLS"];
    comparison = table(names,[cal.NumVariables;selector.NumFeaturesOut], ...
        [baseline.BestParameters.Components;selected.BestParameters.Components], ...
        [NaN;selected.BestParameters.Stop],[baseline.BestScore;selected.BestScore], ...
        [patworks.metrics.rmse(test.Y,fullPrediction);patworks.metrics.rmse(test.Y,carsPrediction)], ...
        'VariableNames',{'Model','Wavelengths','Components','Stop','MeanFoldRMSE','HoldoutRMSE'});
    regionPlot = patworks.plot.regions(selected.BestEstimator,cal,Title="CARS wavelengths", ...
        Visible=options.Visible);
    paired = patworks.metrics.pairedModelComparison(heldOut(test,fullPrediction),heldOut(test,carsPrediction), ...
        ModelNames=names,ResponseNames=test.ResponseNames(1));
    errorPlot = patworks.plot.comparison(paired,Units=test.ResponseUnits(1),Title="Holdout errors", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,comparison);
    mask = selector.getSupport();
    metrics = struct('SelectedWavelengths',nnz(mask),'StopIteration',selected.BestParameters.Stop, ...
        'FullHoldoutRMSE',comparison.HoldoutRMSE(1),'CARSHoldoutRMSE',comparison.HoldoutRMSE(2));
    figures = [regionPlot.Figure errorPlot.Figure inputPlot.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Model complexity and the CARS stop were chosen using only the 40 calibration beers.');
    result.Comparison = comparison;
    result.BaselineSearch = baseline;
    result.Search = selected;
    result.Path = selector.Path;
    result.HoldoutPredictions = table(test.Y,fullPrediction,carsPrediction, ...
        'VariableNames',{'Observed','FullSpectrum','CARS'});
    result.Citation = beer.Provenance.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function predictions = heldOut(data,predicted)
    % One row per held-out beer, as pairedModelComparison expects.
    predictions = table(string(data.SampleID),data.Y(:,1),predicted, ...
        'VariableNames',{'SampleID','Observed','Predicted'});
end
