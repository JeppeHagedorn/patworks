function result = demoNonlinearModels(options)
    %demoNonlinearModels - PLS against LW-PLS, random forest and boosting on beer spectra
    %   RESULT = demoNonlinearModels fits four models to the 40 beer
    %   calibration spectra and predicts the 20 test beers: global PLS,
    %   locally weighted PLS, a random forest and gradient boosting. Step 1
    %   compares PLS with LW-PLS, step 2 the two tree ensembles (with the
    %   forest's out-of-bag error), step 3 tabulates the test errors and the
    %   wavelengths the forest relies on.
    %
    %   RESULT = demoNonlinearModels(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.LocallyWeightedPLS,
    %       patworks.regression.RandomForest, patworks.regression.GradientBoosting,
    %       patworks.plot.predicted
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    test = d.role("test");

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"One global PLS model or a local model per beer?", ...
        "PLS fits one linear model to all 40 calibration beers. Locally weighted PLS fits, for every test beer, a PLS model in which the calibration beers closest to it in the global score space weigh most. Does the local model predict the test beers better?");
    % @demo 1
    pls = fit(patworks.regression.PLS(NumComponents=4), cal);
    local = fit(patworks.regression.LocallyWeightedPLS(NumComponents=4, NumNeighbors=25, NJobs=1), cal);
    localPlot = patworks.plot.predicted(pls, test, test, Predictions={[], predict(local, test)}, ...
        Names=["PLS", "LW-PLS"], Title="Original extract of the test beers", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,localPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Tree ensembles on full spectra", ...
        "A random forest averages 200 deep trees grown on bootstrap samples; gradient boosting adds 300 shallow trees, each fitted to the remaining residuals. Trees split on single wavelengths, so they cannot use the linear combination of bands that PLS finds. The forest also predicts each calibration beer from the trees that did not see it (out-of-bag).");
    % @demo 2
    forest = fit(patworks.regression.RandomForest(NumTrees=200, NJobs=1, PermutationImportance=true), cal);
    boosting = fit(patworks.regression.GradientBoosting(NumTrees=300, LearningRate=0.05, MaxDepth=2), cal);
    treePlot = patworks.plot.predicted(forest, test, test, Predictions={[], predict(boosting, test)}, ...
        Names=["random forest", "gradient boosting"], Title="Tree ensembles on the test beers", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,treePlot.Figure);
    demoSupport.observe(options.PauseBetweenSteps, table(forest.OOBError, forest.OOBR2, ...
        'VariableNames', ["ForestOOBRMSE", "ForestOOBR2"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Test errors and the wavelengths the forest uses", ...
        "The same 20 test beers judge all four models. The forest's permutation importance shows which wavelengths its trees rely on.");
    % @demo 3
    names = ["PLS"; "LW-PLS"; "random forest"; "gradient boosting"];
    models = {pls; local; forest; boosting};
    rmsep = zeros(4, 1);
    for k = 1:4
        rmsep(k) = patworks.metrics.rmse(test.Y, predict(models{k}, test));
    end
    errors = table(names, rmsep, 'VariableNames', ["Model", "RMSEP"]);
    importanceFigure = demoSupport.newFigure("Random forest importance", Visible=options.Visible);
    importanceAxes = axes(importanceFigure);
    plot(importanceAxes, cal.Axis, forest.OOBPermutationImportance);
    xlabel(importanceAxes, cal.axisLabel());
    ylabel(importanceAxes, "Increase of OOB MSE");
    title(importanceAxes, "Random forest permutation importance");
    % @end
    demoSupport.observe(options.PauseBetweenSteps, errors);
    demoSupport.observe(options.PauseBetweenSteps, importanceFigure);

    metrics = struct('CalibrationBeers', cal.NumSamples, 'TestBeers', test.NumSamples, ...
        'PLSRMSEP', rmsep(1), 'LocalRMSEP', rmsep(2), 'ForestRMSEP', rmsep(3), ...
        'BoostingRMSEP', rmsep(4), 'ForestOOBRMSE', forest.OOBError);
    figures = [localPlot.Figure treePlot.Figure importanceFigure];
    result = demoSupport.result(mfilename, figures, metrics, ...
        'Beer extract (% Plato); RMSEP on the 20 test beers. Settings are illustrative, not tuned.');
end
