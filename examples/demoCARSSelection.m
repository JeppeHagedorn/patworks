function result = demoCARSSelection(options)
    %demoCARSSelection - Compare CARS and full-spectrum PLS on beer spectra
    %   R = demoCARSSelection tunes both models on four common calibration
    %   folds and predicts the supplied external holdout. Compare the final
    %   mask and residuals, and inspect R.Search.Results for all settings.
    %
    %   R = demoCARSSelection(Visible="off") runs without showing the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoBeerTuning, patworks.featureSelection.CARSSelector
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare CARS and full-spectrum PLS on beer spectra", ...
        "Inspect the full NIR range before selecting channels. Which parts of the spectrum would you expect to survive repeated elimination?");
    % @demo 1
    beer = patworks.datasets.loadStudy("beer");
    folds = patworks.modelSelection.makeSplits(size(beer.X,1),Method="kfold",NumFolds=4,Seed=2300);
    components = [1 2 4 6];
    % @end
    plain = @(s) patworks.regression.PLS(NumComponents=s.Components,Scale=false);
    % @demo 1
    inputFigure = demoSupport.plotInput(beer.XAxis,beer.X(1:4,:), ...
        "Full wavelength range available to CARS","Wavelength (nm)","Absorbance",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Tune the baseline and selector", ...
        "CARS learns which variables to retain inside each training fold.");
    % @demo 2
    baseline = patworks.modelSelection.gridSearch(plain, ...
        struct('Components',num2cell(components)),beer.X,beer.y,Splits=folds);
    [stopGrid,componentGrid] = ndgrid([1 4 8],components);
    settings = struct('Stop',num2cell(stopGrid(:)),'Components',num2cell(componentGrid(:)));
    withCARS = @(s) patworks.Pipeline({patworks.featureSelection.CARSSelector( ...
        NumIterations=20,StopIteration=s.Stop,NumComponents=s.Components,Seed=2300),plain(s)});
    selected = patworks.modelSelection.gridSearch(withCARS,settings,beer.X,beer.y,Splits=folds);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(baseline.BestScore,selected.BestScore,VariableNames=["FullCVError","CARSCVError"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal the selected wavelengths and test error", ...
        "Compare the size of the selected panel and prediction error on the same held-out beers.");
    % @demo 3
    fullPrediction = predict(baseline.BestEstimator,beer.XTest);
    carsPrediction = predict(selected.BestEstimator,beer.XTest);
    selector = selected.BestEstimator.Steps{1};
    names = ["Full-spectrum PLS";"CARS-PLS"];
    comparison = table(names,[size(beer.X,2);selector.NumFeaturesOut], ...
        [baseline.BestParameters.Components;selected.BestParameters.Components], ...
        [NaN;selected.BestParameters.Stop],[baseline.BestScore;selected.BestScore], ...
        [patworks.metrics.rmse(beer.yTest,fullPrediction);patworks.metrics.rmse(beer.yTest,carsPrediction)], ...
        'VariableNames',{'Model','Wavelengths','Components','Stop','MeanFoldRMSE','HoldoutRMSE'});
    % @end

    fig = demoSupport.newFigure("CARS selection on beer spectra",Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact');
    ax = nexttile(layout);
    average = mean(beer.X,1);
    mask = selector.getSupport();
    plot(ax,beer.XAxis,average,'Color',[.5 .5 .5]);
    hold(ax,'on');
    scatter(ax,beer.XAxis(mask),average(mask),15,'filled');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Mean calibration absorbance');
    title(ax,sprintf('%d of %d channels retained',nnz(mask),numel(mask)));
    legend(ax,{'Mean spectrum','CARS wavelengths'},'Location','best');
    ax = nexttile(layout);
    scatter(ax,beer.yTest,fullPrediction-beer.yTest,25,'o');
    hold(ax,'on');
    scatter(ax,beer.yTest,carsPrediction-beer.yTest,23,'filled','^');
    yline(ax,0,'Color',[.4 .4 .4]);
    xlabel(ax,'Observed original extract (°Plato)'); ylabel(ax,'Predicted minus measured (°Plato)');
    title(ax,sprintf('Holdout RMSE %.3f and %.3f °Plato',comparison.HoldoutRMSE));
    legend(ax,names,'Location','best'); grid(ax,'on');
    metrics = struct('SelectedWavelengths',nnz(mask),'StopIteration',selected.BestParameters.Stop, ...
        'FullHoldoutRMSE',comparison.HoldoutRMSE(1),'CARSHoldoutRMSE',comparison.HoldoutRMSE(2));
    result = demoSupport.result(mfilename,fig,metrics, ...
        'Model complexity and the CARS stop were chosen using only the 40 calibration beers.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Comparison = comparison;
    result.BaselineSearch = baseline;
    result.Search = selected;
    result.Path = selector.Path;
    result.HoldoutPredictions = table(beer.yTest,fullPrediction,carsPrediction, ...
        'VariableNames',{'Observed','FullSpectrum','CARS'});
    result.Citation = beer.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
