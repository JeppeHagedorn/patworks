function result = demoFermentationPLS(options)
    %demoFermentationPLS - Fit aligned bundled spectra and glucose responses
    %   RESULT = demoFermentationPLS fits the first 14 calibration rows and
    %   evaluates the remaining seven rows of the aligned 21-row dataset.
    %   This is an illustrative ordered holdout, not a tuning study.
    %
    %   RESULT = demoFermentationPLS(Visible='off') hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.datasets.loadFermentationTrain
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Fit aligned bundled spectra and glucose responses", ...
        "Inspect four calibration spectra with row-aligned glucose assays. The final rows are held aside. What prediction error would you want to inspect there?");
    % @demo 1
    [X,y,info] = patworks.datasets.loadFermentationTrain(Output='matrix');
    assert(info.ResponseAligned,'patworks:demos:Alignment','Responses must align with spectra.');
    cal = 1:14;
    test = 15:size(X,1);
    % @end
    fig = demoSupport.newFigure('Fermentation: aligned calibration and held-out rows',Visible=options.Visible);
    tiledlayout(fig,1,2);
    % @demo 1
    ax = nexttile; plot(ax,info.Axis,X(cal(1:4),:).');
    % @end
    xlabel(ax,'Bundled spectral coordinate'); ylabel(ax,'Intensity'); title(ax,'Four calibration spectra');
    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the held-out glucose predictions", ...
        "Compare the untuned model with the identity line and inspect the error on the supplied rows.");
    % @demo 2
    template = patworks.Pipeline({ ...
        patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
        patworks.preprocessing.StandardScaler(WithStd=false), ...
        patworks.regression.PLS(NumComponents=2)});
    fitted = template.fit(X(cal,:),y(cal,:));
    predicted = fitted.predict(X(test,:));
    rmse = sqrt(mean((predicted-y(test,:)).^2,'all'));
    % @end
    ax = nexttile;
    plotObject = patworks.plotting.PredictedVsActualPlot(y(test,:),predicted,Label='Rows 15-21');
    plotObject.render(ax,Title=sprintf('Untuned holdout: RMSE %.2f',rmse));
    % The separate online file is not paired row-by-row with its HPLC table.
    [~,~,online] = patworks.datasets.loadFermentationTest(Output='matrix');
    metrics = struct('CalibrationRows',numel(cal),'TestRows',numel(test), ...
        'HeldOutRMSE',rmse, ...
        'OnlineSpectraRows',online.SpectraRowCount, ...
        'OnlineHPLCRows',online.ResponseRowCount);
    result = demoSupport.result(mfilename,fig,metrics, ...
        'This tiny, untuned holdout illustrates the API rather than optimized prediction. The separate 1629 online spectra and 34 HPLC rows require time alignment before scoring.');
    result.Fitted = fitted;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
