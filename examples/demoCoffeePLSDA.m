function result = demoCoffeePLSDA(options)
    %demoCoffeePLSDA - Classify bundled coffee spectra with class-aware folds
    %   RESULT = demoCoffeePLSDA retains an untouched class-aware test split
    %   and learns preprocessing separately inside each calibration fold.
    %   Step 3 classifies the same test coffees with gradient boosting on
    %   PCA scores, which returns a probability for every origin.
    %
    %   RESULT = demoCoffeePLSDA(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.datasets.loadCoffee,
    %       patworks.plot.confusion, patworks.plot.classScores,
    %       patworks.classification.GradientBoosting
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Classify bundled coffee spectra with class-aware folds", ...
        "Inspect the mean calibration spectrum of each origin in channel order. Which intensity differences might SNV reduce before class discrimination?");
    % @demo 1
    coffee = coffeeSpectra();
    classes = unique(coffee.Samples.Class,'sorted');
    cal = coffee.role("calibration");
    test = coffee.role("test");
    ycal = cal.Samples.Class;
    ytest = test.Samples.Class;
    % @end
    % Three folds per class: every training fold keeps all origins.
    folds = zeros(size(ycal));
    for k=1:numel(classes)
        rows = find(ycal==classes(k)); folds(rows) = mod((0:numel(rows)-1).',3)+1;
    end
    for fold=1:3
        assert(numel(unique(ycal(folds~=fold)))==numel(classes), ...
            'demo:MissingTrainingClass','Every training fold must contain all classes.');
    end
    % @demo 1
    overview = patworks.plot.spectra(cal, ColorBy="Class", Summary="mean", ...
        YLabel="Spectral intensity", Title="Coffee calibration spectra by origin", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,overview.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the unseen coffees", ...
        "Read the confusion counts and the class-distance display. A distance to a class centroid describes the fitted decision, not a probability.");
    % @demo 2
    template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.MeanCenter(), ...
        patworks.classification.PLSDA(NumComponents=2)});
    cv = patworks.modelSelection.crossValidate(template,cal.X,ycal,FoldIDs=folds);
    fitted = template.fit(cal.X,ycal);
    predicted = fitted.predict(test);
    confusionPlot = patworks.plot.confusion(fitted, test, Visible=options.Visible);
    distancePlot = patworks.plot.classScores(fitted, test, Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,confusionPlot.Figure);
    [~,actualIndex] = ismember(ytest,classes); [~,predictedIndex] = ismember(predicted,classes);
    confusion = accumarray([actualIndex predictedIndex],1,[numel(classes) numel(classes)]);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Boosted trees on PCA scores, with class probabilities", ...
        "Gradient boosting adds shallow trees, each fitted to the gradient of the multinomial deviance. Trees split on single variables, so they are given four PCA scores of the SNV spectra instead of 1841 channels. It returns a probability for every origin; these move towards 0 and 1 as stages are added, so read them as a ranking until they are checked on unseen coffees. Does it place the test coffees as PLS-DA does, and how sure is its least certain call?");
    % @demo 3
    boosted = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.decomposition.PCA(NumComponents=4), ...
        patworks.classification.GradientBoosting(NumTrees=40, MaxDepth=2)}), cal.X, ycal);
    boostedLabels = predict(boosted, test);
    probabilities = predictProba(boosted, test);
    boosting = table(mean(boostedLabels==ytest), mean(predicted==ytest), min(max(probabilities,[],2)), ...
        'VariableNames', ["BoostingTestAccuracy","PLSDATestAccuracy","LowestTopProbability"]);
    boostedPlot = patworks.plot.confusion(boosted, test, Title="Gradient boosting on four PCA scores", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,boosting);
    demoSupport.observe(options.PauseBetweenSteps,boostedPlot.Figure);
    metrics = struct('CalibrationRows',cal.NumSamples,'TestRows',test.NumSamples, ...
        'CalibrationCVAccuracy',mean(cv.OutOfFoldPredictions==ycal), ...
        'TestAccuracy',mean(predicted==ytest));
    metrics.ConfusionCounts = confusion; metrics.Classes = classes;
    metrics.BoostingTestAccuracy = boosting.BoostingTestAccuracy;
    figures = [overview.Figure confusionPlot.Figure distancePlot.Figure boostedPlot.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'This fixed split illustrates the API, not an optimized classification study. Class-aware folds are explicit; PLSDA assigns the nearest score-space centroid, which is not a calibrated posterior probability.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function data = coffeeSpectra()
    % Bundled coffee spectra with Class and a fixed within-class Role (every 4th scan is test).
    [X,origin,info] = patworks.datasets.loadCoffee(Output='matrix');
    origin = reshape(string(origin),[],1);
    role = repmat("calibration",numel(origin),1);
    for name = unique(origin,'sorted').'
        rows = find(origin==name);
        role(rows(4:4:end)) = "test";
    end
    samples = table(role,origin,'VariableNames',{'Role','Class'});
    data = patworks.SpectralData(X, Axis=1:size(X,2), AxisName="Channel", ...
        Samples=samples, Name="coffee", Info=struct('Source',info.SourceRepository));
end
