function result = demoPCAInspection(options)
    %demoPCAInspection - Inspect fitted preprocessing and full-SVD PCA
    %   RESULT = demoPCAInspection retains calibration preprocessing and
    %   projects new spectra without refitting its smoothing or centering.
    %
    %   RESULT = demoPCAInspection(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.inspector.PCAInspector
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Inspect fitted preprocessing and full-SVD PCA", ...
        "Look for spectral regions that change together across the raw scans. Where would you expect the first two loading profiles to have structure?");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,d.Cal.Noisy(1:4,:), ...
        "Raw calibration scans before projection","Wavelength (nm)","Intensity (a.u.)",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the projection and loading profiles", ...
        "Compare held-out scores, retained loadings, explained variance, and transformed spectra.");
    % @demo 2
    template = patworks.Pipeline({ ...
        patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
        patworks.preprocessing.StandardScaler(WithStd=false), ...
        patworks.decomposition.PCA(NumComponents=2)});
    fitted = template.fit(d.Cal.Noisy);
    inspector = patworks.inspector.PCAInspector(fitted,d.Cal.Noisy,d.Cal.y, ...
        XTest=d.Test.Noisy,YTest=d.Test.y,XAxis=d.Axis);
    % @end
    preprocessing = patworks.inspector.PreprocessingInspector( ...
        fitted,d.Cal.Noisy,d.Cal.y,XTest=d.Test.Noisy,YTest=d.Test.y,XAxis=d.Axis);
    % @demo 2
    trainScores = inspector.getScores('train');
    testScores = inspector.getScores('test');
    loadings = inspector.getLoadings([1 2]);
    variance = inspector.getExplainedVarianceRatio();
    steps = preprocessing.getStepData('test');
    % @end
    f = demoSupport.newFigure('PCA and fitted preprocessing',Visible=options.Visible);
    f.Position(4) = 7;
    layout = tiledlayout(f,2,2,'TileSpacing','compact');
    ax = nexttile(layout); scatter(ax,trainScores(:,1),trainScores(:,2),30,'filled');
    hold(ax,'on'); scatter(ax,testScores(:,1),testScores(:,2),45,'s','filled');
    xlabel(ax,'PC1 score'); ylabel(ax,'PC2 score'); title(ax,'Held-out projection');
    legend(ax,{'Calibration','Test'},'Location','best');
    ax = nexttile(layout); plot(ax,d.Axis,loadings);
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Loading'); title(ax,'Retained loadings');
    legend(ax,{'PC1','PC2'},'Location','best');
    ax = nexttile(layout); bar(ax,100*variance); xlabel(ax,'Component');
    ylabel(ax,'Explained variance (%)'); title(ax,'Ratios need not sum to 100%');
    ax = nexttile(layout); hold(ax,'on');
    for k=1:numel(steps)
        plot(ax,steps(k).XAxis,steps(k).X(1,:),'DisplayName',steps(k).Name);
    end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Step-dependent units');
    title(ax,'Cumulative preprocessing: test row');
    legend(ax,'show','Location','best','Interpreter','none');
    metrics = struct('RetainedVariancePercent',100*sum(variance), ...
        'TestRows',size(testScores,1),'PreprocessingStages',numel(steps)-1);
    result = demoSupport.result(mfilename,f,metrics, ...
        'Inspectors retain fitted state and do not recalibrate it. This demo uses the default centered full-SVD PCA; demoEcosystem demonstrates additional whitening and solver options.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
