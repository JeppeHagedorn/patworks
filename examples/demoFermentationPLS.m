function result = demoFermentationPLS(options)
    %demoFermentationPLS - Fit aligned bundled spectra and glucose responses
    %   RESULT = demoFermentationPLS fits the first 14 calibration rows and
    %   evaluates the remaining seven rows of the aligned 21-row dataset.
    %   This is an illustrative ordered holdout, not a tuning study.
    %
    %   RESULT = demoFermentationPLS(Visible='off') hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.datasets.loadFermentationTrain,
    %       patworks.plot.predicted
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Fit aligned bundled spectra and glucose responses", ...
        "Inspect the calibration spectra coloured by their row-aligned glucose assays. The final rows are held aside. What prediction error would you want to inspect there?");
    % @demo 1
    fermentation = fermentationSpectra();
    cal = fermentation.role("calibration");
    test = fermentation.role("test");
    overview = patworks.plot.spectra(cal, ColorBy="glucose", YLabel="Intensity", ...
        Title="Fermentation calibration spectra", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,overview.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the held-out glucose predictions", ...
        "Compare the untuned model with the identity line and inspect the error on the supplied rows.");
    % @demo 2
    template = patworks.Pipeline({ ...
        patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
        patworks.preprocessing.MeanCenter(), ...
        patworks.regression.PLS(NumComponents=2)});
    fitted = template.fit(cal);
    predicted = fitted.predict(test);
    rmse = sqrt(mean((predicted-test.Y).^2,'all'));
    comparison = patworks.plot.predicted(fitted, cal, test, Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,comparison.Figure);
    % The separate online file is not paired row-by-row with its HPLC table.
    [~,~,online] = patworks.datasets.loadFermentationTest(Output='matrix');
    metrics = struct('CalibrationRows',cal.NumSamples,'TestRows',test.NumSamples, ...
        'HeldOutRMSE',rmse, ...
        'OnlineSpectraRows',online.SpectraRowCount, ...
        'OnlineHPLCRows',online.ResponseRowCount);
    result = demoSupport.result(mfilename,[overview.Figure comparison.Figure],metrics, ...
        'This tiny, untuned holdout illustrates the API rather than optimized prediction. The separate 1629 online spectra and 34 HPLC rows require time alignment before scoring.');
    result.Fitted = fitted;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function data = fermentationSpectra()
    % Bundled fermentation calibration file: rows 1-14 calibrate, rows 15-21 are held out.
    [X,y,info] = patworks.datasets.loadFermentationTrain(Output='matrix');
    assert(info.ResponseAligned,'patworks:demos:Alignment','Responses must align with spectra.');
    role = repmat("calibration",size(X,1),1);
    role(15:end) = "test";
    data = patworks.SpectralData(X, Axis=info.Axis, AxisName="Spectral coordinate", ...
        Y=y, ResponseNames=info.ResponseNames, ...
        Samples=table(role,'VariableNames',{'Role'}), Name="fermentation");
end
