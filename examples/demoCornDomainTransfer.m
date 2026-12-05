function result = demoCornDomainTransfer(options)
    %demoCornDomainTransfer - Predict held-out corn moisture on a second NIR instrument
    %   RESULT = demoCornDomainTransfer fits four-component models using
    %   labeled M5 specimens 1-40 and unlabeled MP5 specimens 41-60.
    %   It compares direct prediction, target centering and DIPALS on
    %   MP5 specimens 61-80. All three models predict the same test rows.
    %
    %   RESULT = demoCornDomainTransfer(Visible="off") hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCalibrationTransfer, patworks.regression.DomainInvariantPLS,
    %       patworks.plot.transfer, patworks.plot.comparison
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Predict held-out corn moisture on a second NIR instrument", ...
        "Compare the same corn specimens on M5 and MP5. Is the discrepancy mainly an offset, or does it change across the wavelength range?");
    % @demo 1
    corn = patworks.datasets.load("corn");
    m5 = corn.where("Instrument","m5");
    mp5 = corn.where("Instrument","mp5");
    source = m5.rows(1:40);
    adaptation = mp5.rows(41:60);
    test = mp5.rows(61:80);
    moisture = source.Y(:,1);
    inputPlot = patworks.plot.transfer(m5.rows(41:60),adaptation,Names=["M5","MP5"], ...
        Title="MP5 minus M5 for the 20 adaptation specimens",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit source and adaptation recipes", ...
        "The MP5 adaptation spectra carry no reference responses into fitting.");
    % @demo 2
    raw = patworks.regression.PLS(NumComponents=4,Scale=false).fit(source,moisture);
    centered = patworks.regression.DomainInvariantPLS(NumComponents=4,Regularization=0).fit(source,moisture,adaptation);
    dipals = patworks.regression.DomainInvariantPLS(NumComponents=4,Regularization=1).fit(source,moisture,adaptation);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(mean(source.X,"all"),mean(adaptation.X,"all"), ...
            VariableNames=["SourceCalibrationMean","UnlabelledAdaptationMean"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare three fitted transfer recipes", ...
        "Read source-only, target-centered, and domain-invariant errors on the same held-out MP5 specimens. Points below the 1:1 line are specimens the second model predicts better.");
    % @demo 3
    truth = test.Y(:,1);
    prediction = [raw.predict(test),centered.predict(test),dipals.predict(test)];
    labels = ["Source PLS","Target centering","DIPALS"];
    rmsep = sqrt(mean((prediction-truth).^2,1));
    centeringGain = patworks.metrics.pairedModelComparison(heldOut(test,prediction(:,1)), ...
        heldOut(test,prediction(:,2)),ModelNames=labels([1 2]),ResponseNames="moisture");
    penaltyGain = patworks.metrics.pairedModelComparison(heldOut(test,prediction(:,2)), ...
        heldOut(test,prediction(:,3)),ModelNames=labels([2 3]),ResponseNames="moisture");
    centeringPlot = patworks.plot.comparison(centeringGain,Title="Gain from updating the target centre", ...
        Visible=options.Visible);
    penaltyPlot = patworks.plot.comparison(penaltyGain,Title="Increment from the covariance penalty", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,table(labels(:),rmsep(:),VariableNames=["Model","RMSEP"]));

    metrics = struct('SourceSamples',source.NumSamples,'AdaptationSamples',adaptation.NumSamples, ...
        'TestSamples',test.NumSamples,'SourcePLSRMSEP',rmsep(1), ...
        'TargetCenteringRMSEP',rmsep(2),'DIPALSRMSEP',rmsep(3));
    figures = [centeringPlot.Figure penaltyPlot.Figure inputPlot.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Source calibration, target adaptation and evaluation use distinct corn specimens. Most of the error reduction on this split comes from updating the target center.');
    result.HeldOut = table(test.SampleID,truth,prediction(:,1),prediction(:,2),prediction(:,3), ...
        'VariableNames',{'SpecimenID','Reference','SourcePLS','TargetCentering','DIPALS'});
    result.SourceIDs = source.SampleID;
    result.AdaptationIDs = adaptation.SampleID;
    result.Model = dipals;
    result.Citation = corn.Provenance.Citation;
    result.SourceURL = corn.Provenance.SourceURL;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function predictions = heldOut(data,predicted)
    % One row per held-out specimen, as pairedModelComparison expects.
    predictions = table(string(data.SampleID),data.Y(:,1),predicted, ...
        'VariableNames',{'SampleID','Observed','Predicted'});
end
