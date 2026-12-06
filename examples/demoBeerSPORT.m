function result = demoBeerSPORT(options)
    %demoBeerSPORT - Compare complementary preprocessing views on beer spectra
    %   RESULT = demoBeerSPORT fits raw PLS, SNV PLS and SPORT to the
    %   original 40 calibration spectra, then compares predictions on the
    %   original 20 test beers. Each model receives four components.
    %
    %   RESULT = demoBeerSPORT(Visible="off") hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoBeerTuning, patworks.regression.SPORT, patworks.plot.comparison
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare complementary preprocessing views on beer spectra", ...
        "The raw and SNV views come from the same NIR scans. Which differences between beers could disappear when each scan is normalized?");
    % @demo 1
    beer = patworks.datasets.load("beer");
    cal = beer.role("calibration");
    test = beer.role("test");
    snv = patworks.preprocessing.SNV();
    rawPlot = patworks.plot.spectra(cal,ColorBy="original extract",Title="Raw view",Visible=options.Visible);
    snvPlot = patworks.plot.spectra(snv.fitTransform(cal),ColorBy="original extract",YLabel="SNV absorbance", ...
        Title="SNV view",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,rawPlot.Figure);
    demoSupport.observe(options.PauseBetweenSteps,snvPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit raw, SNV and paired-view recipes", ...
        "Use the same calibration responses for all three models.");
    % @demo 2
    model = patworks.regression.PLS(NumComponents=4,Scale=false);
    raw = model.fit(cal);
    normalized = patworks.Pipeline({snv,model}).fit(cal);
    sport = patworks.regression.SPORT({[],snv},NumComponents=[2 2]).fit(cal);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,table(sport.NumComponentsFitted(:),VariableNames="FittedComponents"));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare the fitted views and their combination", ...
        "Inspect held-out extract errors of raw PLS and SPORT on the same beers, and each SPORT view's contribution to the combined prediction.");
    % @demo 3
    [combined,parts] = sport.predict(test);
    prediction = [raw.predict(test),normalized.predict(test),combined];
    rmsep = sqrt(mean((prediction-test.Y).^2,1));
    paired = patworks.metrics.pairedModelComparison(heldOut(test,prediction(:,1)),heldOut(test,combined), ...
        ModelNames=["Raw PLS","SPORT"],ResponseNames=test.ResponseNames(1));
    errorPlot = patworks.plot.comparison(paired,Units=test.ResponseUnits(1),Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(["Raw PLS";"SNV PLS";"SPORT"],rmsep(:),VariableNames=["Model","RMSEP"]));
    contributionFigure = plotContributions(test,parts,options.Visible);

    metrics = struct('CalibrationSamples',cal.NumSamples,'TestSamples',test.NumSamples, ...
        'RawPLSRMSEP',rmsep(1),'SNVPLSRMSEP',rmsep(2),'SPORTRMSEP',rmsep(3), ...
        'NumComponentsFitted',sport.NumComponentsFitted);
    figures = [errorPlot.Figure contributionFigure rawPlot.Figure snvPlot.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Each model uses four prespecified components. The second SPORT view shows the contribution of SNV beyond the first two raw-spectrum scores.');
    result.HeldOut = table(test.Y,prediction(:,1),prediction(:,2),combined,parts(:,1),parts(:,2), ...
        'VariableNames',{'Reference','RawPLS','SNVPLS','SPORT','RawContribution','SNVContribution'});
    result.Model = sport;
    result.Citation = beer.Provenance.Citation;
    result.SourceURL = beer.Provenance.SourceURL;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function predictions = heldOut(data,predicted)
    % One row per held-out beer, as pairedModelComparison expects.
    predictions = table(string(data.SampleID),data.Y(:,1),predicted, ...
        'VariableNames',{'SampleID','Observed','Predicted'});
end

function fig = plotContributions(test,parts,visible)
    % SPORT splits each prediction into one addition per view; no
    % patworks.plot function shows this, so draw it directly.
    reference = test.responseLabel(1);
    units = test.ResponseUnits(1);
    [fig,ax] = patworks.plotting.setupFigure(FigSize=[6.4 6.0],Visible=visible,Mode="scatter", ...
        XLabel="Reference "+reference,YLabel="Addition to training mean ("+units+")");
    hold(ax,'on');
    colors = patworks.plotting.internal.colorMap('tab10');
    raw = scatter(ax,test.Y(:,1),parts(:,1),36,colors(1,:),'o','filled','DisplayName','Raw view');
    snv = scatter(ax,test.Y(:,1),parts(:,2),40,colors(2,:),'s','filled','DisplayName','SNV after raw scores');
    yline(ax,0,':','Color',[0.5 0.5 0.5],'HandleVisibility','off');
    patworks.plotting.internal.enableInteractiveLegend(ax,[raw snv],{'Raw view','SNV after raw scores'}, ...
        'Location','northwest');
    [~,detail] = title(ax,"Contributions to the SPORT prediction", ...
        "SPORT · 2 + 2 LV · "+test.Name+" (test, n = "+test.NumSamples+")");
    detail.Color = [0.38 0.38 0.38];
    detail.FontWeight = 'normal';
    ax.TitleHorizontalAlignment = 'left';
end
