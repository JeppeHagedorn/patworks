function result = demoCornDomainTransfer(options)
    %demoCornDomainTransfer - Predict held-out corn moisture on a second NIR instrument
    %   RESULT = demoCornDomainTransfer fits four-component models using
    %   labeled M5 specimens 1-40 and unlabeled MP5 specimens 41-60.
    %   It compares direct prediction, target centering and DIPALS on
    %   MP5 specimens 61-80. All three models predict the same test rows.
    %
    %   RESULT = demoCornDomainTransfer(Visible="off") hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCalibrationTransfer, patworks.regression.DomainInvariantPLS
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Predict held-out corn moisture on a second NIR instrument", ...
        "Compare the same corn specimen on M5 and MP5. Is the discrepancy mainly an offset, or does it change across the wavelength range?");
    % @demo 1
    d = patworks.datasets.loadStudy("corn");
    source = 1:40;
    adaptation = 41:60;
    external = 61:80;
    x = d.Blocks.m5(source,:);
    y = d.y(source);
    z = d.Blocks.mp5(adaptation,:);
    test = d.Blocks.mp5(external,:);
    % @end
    truth = d.y(external);
    meta = struct('XAxis',d.XAxis,'XAxisUnits',"nm");

    % @demo 1
    inputFigure = demoSupport.plotInput(d.XAxis,[d.Blocks.m5(adaptation(1),:);d.Blocks.mp5(adaptation(1),:)], ...
        "One adaptation specimen measured on both instruments","Wavelength (nm)","Spectral intensity",options.Visible,["M5","MP5"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit source and adaptation recipes", ...
        "The MP5 adaptation spectra carry no reference responses into fitting.");
    % @demo 2
    raw = patworks.regression.PLS(NumComponents=4,Scale=false).fit(x,y);
    centered = patworks.regression.DomainInvariantPLS(NumComponents=4,Regularization=0).fit(x,y,z,Metadata=meta);
    dipals = patworks.regression.DomainInvariantPLS(NumComponents=4,Regularization=1).fit(x,y,z,Metadata=meta);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(mean(x,"all"),mean(z,"all"), ...
            VariableNames=["SourceCalibrationMean","UnlabelledAdaptationMean"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare three fitted transfer recipes", ...
        "Read source-only, target-centered, and domain-invariant errors on the same held-out MP5 specimens.");
    % @demo 3
    prediction = [raw.predict(test),centered.predict(test,Metadata=meta),dipals.predict(test,Metadata=meta)];
    labels = ["Source PLS","Target centering","DIPALS"];
    residual = prediction-truth;
    rmsep = sqrt(mean(residual.^2,1));
    % @end

    fig = demoSupport.newFigure('Corn moisture on the MP5 instrument',Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    ax = nexttile(layout);
    marks = plot(ax,truth,prediction,'o','LineWidth',1.2);
    marks(2).Marker = 's';
    marks(3).Marker = '+';
    hold(ax,'on');
    bounds = [min([truth;prediction(:)]),max([truth;prediction(:)])];
    plot(ax,bounds,bounds,'k--','HandleVisibility','off');
    xlabel(ax,'Reference moisture (dataset units)'); ylabel(ax,'Predicted moisture (dataset units)');
    title(ax,'Same 20 MP5 specimens'); legend(ax,labels,'Location','best'); grid(ax,'on');
    ax = nexttile(layout);
    plot(ax,external,prediction(:,3)-prediction(:,2),'o-','LineWidth',1);
    yline(ax,0,'k--','HandleVisibility','off');
    xlabel(ax,'Corn specimen ID'); ylabel(ax,'DIPALS minus target-centering prediction');
    title(ax,'Increment from the covariance penalty'); grid(ax,'on');

    metrics = struct('SourceSamples',numel(source),'AdaptationSamples',numel(adaptation), ...
        'TestSamples',numel(external),'SourcePLSRMSEP',rmsep(1), ...
        'TargetCenteringRMSEP',rmsep(2),'DIPALSRMSEP',rmsep(3));
    result = demoSupport.result(mfilename,fig,metrics, ...
        'Source calibration, target adaptation and evaluation use distinct corn specimens. Most of the error reduction on this split comes from updating the target center.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.HeldOut = table(d.SampleIDs(external),truth,prediction(:,1),prediction(:,2),prediction(:,3), ...
        'VariableNames',{'SpecimenID','Reference','SourcePLS','TargetCentering','DIPALS'});
    result.SourceIDs = d.SampleIDs(source);
    result.AdaptationIDs = d.SampleIDs(adaptation);
    result.Model = dipals;
    result.Citation = d.Citation;
    result.SourceURL = d.SourceURL;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
