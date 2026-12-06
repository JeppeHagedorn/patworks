function result = demoPairedModelComparison(options)
    %demoPairedModelComparison - Compare two fixed pipelines on the beer study
    %   R = demoPairedModelComparison returns paired validation and external
    %   results for full-spectrum and selectivity-ratio PLS. The component
    %   count is fixed at three in both recipes. No search is run. Step 4
    %   adds the randomisation test for the difference in RMSEP on the test
    %   beers (R.Randomization).
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoWavelengthSelection, patworks.metrics.pairedModelComparison,
    %       patworks.metrics.randomizationTest, patworks.plot.comparison
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare two fixed pipelines on the beer study", ...
        "Both beer models use identical folds, smoothing and component count. One also selects 12 channels. Points below the 1:1 line are beers that the SR model predicts better.");
    % @demo 1
    beer = patworks.datasets.load("beer");
    cal = beer.role("calibration");
    test = beer.role("test");
    smooth = patworks.preprocessing.SavGol(Window=9,PolyOrder=2);
    pls = patworks.regression.PLS(NumComponents=3,Scale=false);
    sr = patworks.featureSelection.FoldPLSSelector(Method="sr",TopK=12);
    a = patworks.Pipeline({smooth,pls});
    b = patworks.Pipeline({smooth,sr,pls});
    % @end
    names = ["Full spectrum","SR (12 channels)"];
    response = cal.ResponseNames(1);
    units = cal.ResponseUnits(1);
    % @demo 1
    splits = patworks.modelSelection.makeSplits(cal.NumSamples,Method="random",NumFolds=5,Seed=37);
    cvA = patworks.modelSelection.crossValidate(a,cal.X,cal.Y,Splits=splits,Scoring="rmse",Aggregation="pooled",NJobs=1);
    cvB = patworks.modelSelection.crossValidate(b,cal.X,cal.Y,Splits=splits,Scoring="rmse",Aggregation="pooled",NJobs=1);
    comparison = patworks.metrics.pairedModelComparison(cvA,cvB,SampleInfo=cal.Samples(:,"SampleID"), ...
        ModelNames=names,ResponseNames=response);
    cvPlot = patworks.plot.comparison(comparison,Units=units,Title="Paired cross-validation errors", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,comparison.Summary);
    demoSupport.observe(options.PauseBetweenSteps,cvPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Refit both pipelines on the full calibration set", ...
        "Fit on all calibration beers and keep the external labels out of both fits.");
    % @demo 2
    a = a.fit(cal);
    b = b.fit(cal);
    ids = string(test.SampleID);
    testA = table(ids,ids,test.Y,a.predict(test), ...
        'VariableNames',{'SampleID','SpecimenID','Observed','Predicted'});
    testB = testA;
    testB.Predicted = b.predict(test);
    % @end
    % Pair by specimen identity even if the exported files arrive in a different order.
    demoSupport.observe(options.PauseBetweenSteps,testA(1:4,["SampleID","Observed","Predicted"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Pair the external errors by specimen", ...
        "Inspect whether the same beers improve and verify identity after deliberately reversing the candidate table.");
    % @demo 3
    external = patworks.metrics.pairedModelComparison(testA,flipud(testB),ModelNames=names, ...
        ResponseNames=response,BootstrapUnit="specimen",NumBootstraps=500,Seed=71);
    externalPlot = patworks.plot.comparison(external,Units=units,Title="Paired test-set errors", ...
        Visible=options.Visible);
    % @end
    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Could the difference on the test beers be chance?", ...
        "pairedModelComparison gives the size of the difference and its interval. The randomisation test gives a p-value for 'both models predict equally well': for every test beer it takes the difference between the squared errors of the two models, flips the signs of these differences at random 1999 times and counts how often the mean difference is at least as large as the observed one. Each of the 20 beers is one unit; with replicate scans, pass the specimen as Groups. No p-value below 0.0005 is possible with 1999 sign patterns. Is the p-value small enough to call the two RMSEP values different?");
    % @demo 4
    randomization = patworks.metrics.randomizationTest(test.Y,testA.Predicted,testB.Predicted,Seed=72);
    significance = table(randomization.ScoreA,randomization.ScoreB,randomization.Difference, ...
        randomization.PValue,randomization.NumUnits, ...
        'VariableNames',{'RMSEP_A','RMSEP_B','MeanSquaredErrorDifference','PValue','Units'});
    % @end
    demoSupport.observe(options.PauseBetweenSteps,significance);
    metrics = struct('CalibrationPairs',comparison.Summary.Pairs,'ExternalPairs',external.Summary.Pairs, ...
        'ExternalRMSE_A',external.Summary.RMSE_A,'ExternalRMSE_B',external.Summary.RMSE_B, ...
        'ExternalDeltaRMSE',external.Summary.DeltaRMSE, ...
        'ExternalRandomizationPValue',randomization.PValue);
    result = demoSupport.result(mfilename,[cvPlot.Figure externalPlot.Figure],metrics, ...
        'Two fixed pipelines are evaluated on the same calibration folds and the original beer test samples.');
    result.CV = comparison;
    result.External = external;
    result.Randomization = randomization;
    result.Citation = beer.Provenance.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
