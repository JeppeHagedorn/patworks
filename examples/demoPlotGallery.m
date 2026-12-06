function result = demoPlotGallery(options)
    %demoPlotGallery - Tour the patworks.plot functions on the public beer study
    %   RESULT = demoPlotGallery draws one figure per patworks.plot function
    %   on the bundled beer study (40 calibration and 20 test beers, original
    %   extract in % Plato) and, for the classification plots, on iris. Each
    %   call reads axis, units and roles from the SpectralData, so most
    %   plots need nothing but the model and the data.
    %
    %   RESULT = demoPlotGallery(Visible='off') hides the figures.
    %   RESULT.Plots holds the returned patworks.plot.Plot objects, whose
    %   Data and Info properties hold the plotted numbers.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.plot.Plot, tabletsChemometricWalkthrough
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    show = options.Visible;

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Look at the data", ...
        "Spectra, their correlation with the response, and the cross-validation folds. The plots label themselves from the SpectralData.");
    % @demo 1
    beer = patworks.datasets.load("beer");
    cal = beer.role("calibration");
    test = beer.role("test");
    response = cal.ResponseNames(1);
    splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    plots = {patworks.plot.spectra(cal, ColorBy=response, Visible=show)};
    plots{end+1} = patworks.plot.correlation(cal, Visible=show);
    plots{end+1} = patworks.plot.splits(splits, cal, Visible=show);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,plots{1}.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Explore with PCA", ...
        "Explained variance, scores of calibration and test beers, and the loadings of the first two components.");
    % @demo 2
    pcaModel = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.decomposition.PCA(NumComponents=4)}), cal);
    plots{end+1} = patworks.plot.scree(pcaModel, Visible=show);
    plots{end+1} = patworks.plot.scores(pcaModel, beer, ColorBy="role", Visible=show);
    plots{end+1} = patworks.plot.loadings(pcaModel, cal, Components=1:2, Visible=show);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,plots{end-1}.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Choose the number of latent variables", ...
        "RMSEC and RMSECV against the number of PLS components, the effect of the first preprocessing step, how the model was built and how the search chose it.");
    % @demo 3
    recipe = @(~) patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
    search = patworks.modelSelection.plsPathSearch(recipe, struct('Name', "SNV + MC"), 1:8, ...
        cal.X, cal.Y, Splits=splits, Aggregation="pooled", ModelOptions=struct('Scale', false));
    plots{end+1} = patworks.plot.cvCurve(search, cal, Visible=show);
    prep = recipe([]);
    model = fit(patworks.Pipeline([prep.Steps, ...
        {patworks.regression.PLS(NumComponents=search.BestNumComponents, Scale=false)}]), cal);
    plots{end+1} = patworks.plot.preprocessing(model, cal, Steps=1, ColorBy=response, Visible=show);
    plots{end+1} = patworks.plot.pipeline(model, cal, ColorBy=response, Visible=show);
    plots{end+1} = patworks.plot.searchPath(search, Units=cal.ResponseUnits(1), Visible=show);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,plots{end-3}.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Read the regression model", ...
        "Predictions against reference, residuals, agreement with the reference method, the regression vector, VIP and the inner relation of LV1.");
    % @demo 4
    plots{end+1} = patworks.plot.predicted(model, cal, test, Visible=show);
    plots{end+1} = patworks.plot.residuals(model, test, Versus="reference", Limits=true, Visible=show);
    plots{end+1} = patworks.plot.blandAltman(model, test, Visible=show);
    plots{end+1} = patworks.plot.coefficients(model, cal, Visible=show);
    plots{end+1} = patworks.plot.importance(model, cal, Visible=show);
    plots{end+1} = patworks.plot.innerRelation(model, cal, Component=1, Visible=show);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,plots{end-5}.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,5,"Find unusual samples", ...
        "T² against Q with limits set on the calibration beers, Cook's distance, and the Q contributions of the beer furthest from the model.");
    % @demo 5
    outliers = patworks.plot.outlierMap(model, beer, ColorBy="role", Visible=show);
    plots{end+1} = outliers;
    plots{end+1} = patworks.plot.distances(model, cal, Statistic="cooks", Visible=show);
    [~, worst] = max(outliers.Data.Q);
    plots{end+1} = patworks.plot.contributions(model, beer, outliers.Data.SampleID(worst), Visible=show);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,outliers.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,6,"Select wavelength regions", ...
        "Interval PLS on 40-channel windows, cross-validated on the same folds, shown on the mean spectrum.");
    % @demo 6
    intervals = patworks.modelSelection.intervalPLSSearch(cal.X, cal.Y, Width=40, Components=1:6, ...
        Splits=splits, Aggregation="pooled", Metadata=cal.metadata());
    plots{end+1} = patworks.plot.regions(intervals, cal, Visible=show);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,plots{end}.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,7,"Classification plots", ...
        "PLS-DA on the four iris measurements: train on odd rows, show the confusion matrix and class distances for the even rows.");
    % @demo 7
    iris = patworks.datasets.load("iris");
    irisTrain = iris.rows(1:2:iris.NumSamples);
    irisTest = iris.rows(2:2:iris.NumSamples);
    classifier = fit(patworks.classification.PLSDA(NumComponents=3), irisTrain.X, ...
        string(irisTrain.Samples.Class));
    plots{end+1} = patworks.plot.confusion(classifier, irisTest, Visible=show);
    plots{end+1} = patworks.plot.classScores(classifier, irisTest, ...
        Classes=["versicolor" "virginica"], Visible=show);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,plots{end-1}.Figure);

    figures = gobjects(1,numel(plots));
    for k = 1:numel(plots)
        figures(k) = plots{k}.Figure;
    end
    metrics = struct('PlotClasses',numel(plots), ...
        'AllDisplayable',all(isgraphics(figures,'figure')), ...
        'ChosenComponents',search.BestNumComponents, ...
        'TestRMSEP',patworks.metrics.rmse(test.Y,predict(model,test)), ...
        'IrisTestAccuracy',plots{end-1}.Info.Accuracy);
    result = demoSupport.result(mfilename,figures,metrics, ...
        'One figure per patworks.plot function. Every plot returns a patworks.plot.Plot whose Data table holds the drawn numbers and whose Info struct holds limits and metrics.');
    result.Plots = plots;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
