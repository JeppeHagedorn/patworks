function result = demoPairedModelComparison(options)
    %demoPairedModelComparison - Compare two fixed pipelines on the beer study
    %   R = demoPairedModelComparison returns paired validation and external
    %   results for full-spectrum and selectivity-ratio PLS. The component
    %   count is fixed at three in both recipes. No search is run.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoWavelengthSelection, patworks.metrics.pairedModelComparison
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare two fixed pipelines on the beer study", ...
        "Both beer models use identical folds, smoothing and component count. One also selects 12 channels.");
    % @demo 1
    beer=patworks.datasets.loadStudy("beer");
    smooth=patworks.preprocessing.SavGol(Window=9,PolyOrder=2);
    pls=patworks.regression.PLS(NumComponents=3,Scale=false);
    sr=patworks.featureSelection.FoldPLSSelector(Method="sr",TopK=12);
    a=patworks.Pipeline({smooth,pls});
    b=patworks.Pipeline({smooth,sr,pls});
    % @end
    n=size(beer.X,1);
    % @demo 1
    splits=patworks.modelSelection.makeSplits(n,Method="random",NumFolds=5,Seed=37);
    opts={'Splits',splits,'Scoring',"rmse",'Aggregation',"pooled",'NJobs',1};
    cvA=patworks.modelSelection.crossValidate(a,beer.X,beer.y,opts{:});
    cvB=patworks.modelSelection.crossValidate(b,beer.X,beer.y,opts{:});
    % @end
    names=["Full spectrum","SR (12 channels)"];
    response="Original extract (degrees Plato)";
    samples=table("cal-"+(1:n)','VariableNames',{'SampleID'});
    comparison=patworks.metrics.pairedModelComparison(cvA,cvB,SampleInfo=samples, ...
        ModelNames=names,ResponseNames=response);
    demoSupport.observe(options.PauseBetweenSteps,comparison.Summary);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Refit both pipelines on the full calibration set", ...
        "Fit on all calibration beers and keep the external labels out of both fits.");
    % @demo 2
    a=a.fit(beer.X,beer.y);
    b=b.fit(beer.X,beer.y);
    ids="test-"+(1:size(beer.XTest,1))';
    testA=table(ids,ids,beer.yTest,a.predict(beer.XTest), ...
        'VariableNames',{'SampleID','SpecimenID','Observed','Predicted'});
    testB=testA;
    testB.Predicted=b.predict(beer.XTest);
    % @end
    % Pair by specimen identity even if the exported files arrive in a different order.
    demoSupport.observe(options.PauseBetweenSteps,testA(1:4,["SampleID","Observed","Predicted"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Pair the external errors by specimen", ...
        "Inspect whether the same beers improve and verify identity after deliberately reversing the candidate table.");
    % @demo 3
    external=patworks.metrics.pairedModelComparison(testA,flipud(testB),ModelNames=names, ...
        ResponseNames=response,BootstrapUnit="specimen",NumBootstraps=500,Seed=71);
    fig=patworks.plotting.plotPairedModelComparison(external,Visible=options.Visible);
    % @end
    metrics=struct('CalibrationPairs',comparison.Summary.Pairs,'ExternalPairs',external.Summary.Pairs, ...
        'ExternalRMSE_A',external.Summary.RMSE_A,'ExternalRMSE_B',external.Summary.RMSE_B, ...
        'ExternalDeltaRMSE',external.Summary.DeltaRMSE);
    result=demoSupport.result(mfilename,fig,metrics, ...
        'Two fixed pipelines are evaluated on the same calibration folds and the original beer test samples.');
    result.CV=comparison; result.External=external; result.Citation=beer.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
