function result = demoBeerSPORT(options)
    %demoBeerSPORT - Compare complementary preprocessing views on beer spectra
    %   RESULT = demoBeerSPORT fits raw PLS, SNV PLS and SPORT to the
    %   original 40 calibration spectra, then compares predictions on the
    %   original 20 test beers. Each model receives four components.
    %
    %   RESULT = demoBeerSPORT(Visible="off") hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoBeerTuning, patworks.regression.SPORT
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare complementary preprocessing views on beer spectra", ...
        "The raw and SNV views come from the same NIR scan. Which differences between beers could disappear when each scan is normalized?");
    % @demo 1
    d = patworks.datasets.loadStudy("beer");
    % @end
    snv = patworks.preprocessing.SNV();
    model = patworks.regression.PLS(NumComponents=4,Scale=false);
    % @demo 1
    inputFigure = demoSupport.plotInput(d.XAxis,d.X(1:4,:), ...
        "Beer spectra supplied to both views","Wavelength (nm)","Absorbance",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit raw, SNV and paired-view recipes", ...
        "Use the same calibration responses for all three models.");
    % @demo 2
    raw = model.fit(d.X,d.y);
    normalized = patworks.Pipeline({snv,model}).fit(d.X,d.y);
    meta = struct('XAxis',d.XAxis,'XAxisUnits',"nm");
    sport = patworks.regression.SPORT({[],snv},Components=[2 2]).fit(d.X,d.y,Metadata=meta);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,table(sport.ComponentsFitted(:),VariableNames="FittedComponents"));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare the fitted views and their combination", ...
        "Inspect held-out extract errors alongside each view's contribution to the combined model.");
    % @demo 3
    [combined,parts] = sport.predict(d.XTest,Metadata=meta);
    prediction = [raw.predict(d.XTest),normalized.predict(d.XTest),combined];
    residual = prediction-d.yTest;
    rmsep = sqrt(mean(residual.^2,1));
    % @end

    fig = demoSupport.newFigure('Beer extract and complementary spectral views',Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    ax = nexttile(layout);
    marks = plot(ax,d.yTest,residual,'o','LineWidth',1.2);
    marks(2).Marker = 's';
    marks(3).Marker = '+';
    yline(ax,0,'k--','HandleVisibility','off');
    xlabel(ax,'Reference extract (% Plato)'); ylabel(ax,'Predicted minus reference (% Plato)');
    title(ax,'Test errors at four components');
    legend(ax,{'Raw PLS','SNV PLS','SPORT'},'Location','best'); grid(ax,'on');
    ax = nexttile(layout);
    marks = plot(ax,d.yTest,parts,'o','LineWidth',1.2);
    marks(2).Marker = 's';
    yline(ax,0,'k--','HandleVisibility','off');
    xlabel(ax,'Reference extract (% Plato)'); ylabel(ax,'Addition to training mean (% Plato)');
    title(ax,'Contributions to the SPORT prediction');
    legend(ax,{'Raw view','SNV after raw scores'},'Location','best'); grid(ax,'on');

    metrics = struct('CalibrationSamples',numel(d.y),'TestSamples',numel(d.yTest), ...
        'RawPLSRMSEP',rmsep(1),'SNVPLSRMSEP',rmsep(2),'SPORTRMSEP',rmsep(3), ...
        'ComponentsFitted',sport.ComponentsFitted);
    result = demoSupport.result(mfilename,fig,metrics, ...
        'Each model uses four prespecified components. Raw PLS has the lowest test RMSEP on these 20 beers. The second SPORT view shows the contribution of SNV beyond the first two raw-spectrum scores.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.HeldOut = table(d.yTest,prediction(:,1),prediction(:,2),combined,parts(:,1),parts(:,2), ...
        'VariableNames',{'Reference','RawPLS','SNVPLS','SPORT','RawContribution','SNVContribution'});
    result.Model = sport;
    result.Citation = d.Citation;
    result.SourceURL = d.SourceURL;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
