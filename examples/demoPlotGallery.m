function result = demoPlotGallery(options)
    %demoPlotGallery - Compose the ten native PATworks plot classes
    %   RESULT = demoPlotGallery renders spectral, latent and regression
    %   views using retained native model states and held-out data.
    %
    %   RESULT = demoPlotGallery(Visible='off') hides both gallery figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPCAInspection, demoPLSValidation
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compose the ten native PATworks plot classes", ...
        "Fit one PCA and one PLS model so the plot examples share identifiable inputs.");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,d.Cal.Noisy(1:4,:), ...
        "Calibration spectra underlying the diagnostic views","Wavelength (nm)","Intensity (a.u.)",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Read the spectral, model, and residual views", ...
        "Separate the measured spectra and selected features from the diagnostics calculated by the fitted models.");
    % @demo 2
    pca = fit(patworks.decomposition.PCA(NumComponents=2),d.Cal.Noisy);
    pls = fit(patworks.regression.PLS(NumComponents=2),d.Cal.Noisy,d.Cal.y);
    predicted = pls.predict(d.Test.Noisy);
    residuals = d.Test.y-predicted;
    scores = pca.transform(d.Test.Noisy);
    q = sum((d.Test.Noisy-pca.inverseTransform(scores)).^2,2);
    selected = d.Axis<1200 | d.Axis>1300;
    % @end
    plots = { ...
        patworks.plotting.SpectraPlot(d.Axis,d.Cal.Noisy,ColorBy=d.Cal.y), ...
        patworks.plotting.FeatureSelectionPlot(d.Axis,d.Test.Noisy(1:3,:),selected), ...
        patworks.plotting.ScoresPlot(pca.XScores,ColorBy=d.Cal.y,ConfidenceEllipse=true), ...
        patworks.plotting.LoadingsPlot(pca.XLoadings,FeatureNames=d.Axis,Components=[1 2]), ...
        patworks.plotting.ExplainedVariancePlot(pca.ExplainedVarianceRatio), ...
        patworks.plotting.PredictedVsActualPlot(d.Test.y,predicted,Label='Held-out'), ...
        patworks.plotting.YResidualsPlot(residuals,AddConfidenceBand=true), ...
        patworks.plotting.QQPlot(residuals,AddConfidenceBand=true), ...
        patworks.plotting.ResidualDistributionPlot(residuals), ...
        patworks.plotting.DistancesPlot(q,Label='Held-out SSE')};
    names = ["Spectra","Feature selection","Scores","Loadings","Explained variance", ...
        "Predicted versus actual","Y residuals","Normal quantiles","Residual distribution","Distances"];
    figures = gobjects(1,2);
    for page=1:2
        figures(page) = demoSupport.newFigure(sprintf('Native plot gallery %d',page),Visible=options.Visible);
        figures(page).Position(3:4) = [13 8];
        layout = tiledlayout(figures(page),2,3,'TileSpacing','compact');
        for panel=1:5
            index = 5*(page-1)+panel;
            ax = nexttile(layout);
            plots{index}.render(ax,Title=names(index));
            if index==5
                xlim(ax,[.5 2.5]);
                ax.Legend.Location = 'southoutside';
            elseif index==9
                ax.Legend.Location = 'southoutside';
            end
        end
    end
    metrics = struct('PlotClasses',numel(plots), ...
        'AllDisplayable',all(cellfun(@patworks.plotting.isDisplayable,plots)));
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Plots share supplied MATLAB axes; the small-residual QQ panel releases equal aspect for readability. Native model/diagnostic conventions remain distinct from vendor structures.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
