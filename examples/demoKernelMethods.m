function result = demoKernelMethods(options)
    %demoKernelMethods - Compare native SVR, LS-SVM and Gaussian process models
    %   RESULT = demoKernelMethods fits support vector regression, LS-SVM and
    %   Gaussian process regression on PCA scores of the beer calibration
    %   set and compares them on the test set, checks the GP prediction
    %   intervals, classifies iris with probability outputs from SVM-DA, and
    %   flags unusual beer test spectra with a one-class SVM. Everything is
    %   native MATLAB; PCA is fitted inside each pipeline.
    %
    %   RESULT = demoKernelMethods(Visible="off") hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.SVR, patworks.regression.LSSVM,
    %   patworks.regression.GaussianProcess, patworks.classification.SVMDA,
    %   patworks.outliers.OneClassSVM
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Fit three kernel regressions on PCA scores", ...
        "SVR, LS-SVM and a Gaussian process share the same PCA front end, refitted with the model.");
    % @demo 1
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    test = d.role("test");
    reducer = patworks.decomposition.PCA(NumComponents=5);
    svr = fit(patworks.Pipeline({reducer, patworks.regression.SVR(BoxConstraint=10, Epsilon=0.05, NJobs=1)}), cal);
    lssvm = fit(patworks.Pipeline({reducer, patworks.regression.LSSVM(Gamma=100)}), cal);
    gpr = fit(patworks.Pipeline({reducer, patworks.regression.GaussianProcess(ARD=true)}), cal);
    % @end
    names = ["SVR"; "LS-SVM"; "GPR"];
    models = {svr, lssvm, gpr};
    rmsep = zeros(3, 1);
    for k = 1:3
        rmsep(k) = patworks.metrics.rmse(test.Y, predict(models{k}, test));
    end
    demoSupport.observe(options.PauseBetweenSteps, table(names, rmsep, ...
        VariableNames=["Model","RMSEP"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Read the Gaussian process uncertainty", ...
        "The predictive SD comes with every prediction; check the 95% intervals on the test set.");
    % @demo 2
    gp = gpr.Steps{end};
    scores = transform(gpr.Steps{1}, test);
    [lo, hi, yp, interval] = predictInterval(gp, scores, Coverage=0.95);
    coverage = mean(test.Y >= lo & test.Y <= hi);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, table(coverage, mean(interval.SD), ...
        sqrt(mean((yp - test.Y).^2)), VariableNames=["IntervalCoverage","MeanSD","RMSEP"]));

    regressionFigure = demoSupport.newFigure('Native kernel regressions on the beer test set', ...
        Visible=options.Visible);
    layout = tiledlayout(regressionFigure,1,3,'TileSpacing','compact','Padding','compact');
    for k = 1:3
        patworks.plot.predicted(models{k}, cal, test, Title=names(k), Parent=nexttile(layout));
    end

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Classify with probabilities and flag novel spectra", ...
        "SVM-DA returns Platt probabilities; a one-class SVM on PCA scores flags unusual test spectra.");
    % @demo 3
    iris = patworks.datasets.load("iris");
    svm = fit(patworks.classification.SVMDA(Kernel="rbf", Probability=true, NJobs=1), iris);
    probabilities = predictProba(svm, iris);
    scorer = fit(patworks.decomposition.PCA(NumComponents=4), cal);
    detector = fit(patworks.outliers.OneClassSVM(Nu=0.1), transform(scorer, cal));
    flags = predict(detector, transform(scorer, test));
    % @end
    demoSupport.observe(options.PauseBetweenSteps, table(score(svm, iris), ...
        mean(max(probabilities, [], 2)), sum(flags == -1), ...
        VariableNames=["IrisAccuracy","MeanTopProbability","FlaggedTestSpectra"]));
    confusionPlot = patworks.plot.confusion(svm, iris, Visible=options.Visible);

    metrics = struct('SVRTestRMSE', rmsep(1), 'LSSVMTestRMSE', rmsep(2), ...
        'GPRTestRMSE', rmsep(3), 'GPRIntervalCoverage', coverage, ...
        'GPRMeanPredictiveSD', mean(interval.SD), 'IrisCalibrationAccuracy', score(svm, iris), ...
        'OneClassFlaggedTestSpectra', sum(flags == -1));
    result = demoSupport.result(mfilename, [regressionFigure, confusionPlot.Figure], metrics, ...
        'Kernel models are fitted after PCA inside each pipeline; tune their settings by cross-validation before trusting the comparison.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
