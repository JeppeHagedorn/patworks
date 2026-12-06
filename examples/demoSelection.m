function result = demoSelection(options)
    %demoSelection - Compare fixed regions and training-only PLS selection
    %   RESULT = demoSelection shows index/range selection and VIP/SR masks.
    %   No test responses participate in fitting or threshold choice.
    %
    %   RESULT = demoSelection(Visible="off") supports batch export.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.featureSelection.VIPSelector
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Compare fixed regions and training-only PLS selection", ...
        "Which part of the full spectrum would a contiguous wavelength range retain? Compare that expectation with the later VIP and selectivity-ratio supports.");
    % @demo 1
    d = demoSupport.makeSpectra();
    cal = patworks.SpectralData(d.Cal.Noisy, Axis=d.Axis, AxisName="Wavelength", AxisUnits="nm", ...
        Y=d.Cal.y, ResponseNames="Analyte", Name="synthetic");
    calibrationPlot = patworks.plot.spectra(cal, ColorBy="Analyte", ...
        Title="Full spectrum before selecting channels", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,calibrationPlot.Figure);

    demoSupport.reviewStep(mode,2,"Reveal the supports and importance scores", ...
        "Inspect the retained wavelengths along the input grid and interpret the selection threshold for each method.");
    % Everything is fitted on calibration rows only.
    % @demo 2
    index = fit(patworks.preprocessing.IndexSelector( ...
        Features=[20 60 120]),d.Cal.Noisy);
    range = fit(patworks.preprocessing.RangeSelector( ...
        Start=d.Axis(100),End=d.Axis(350),XAxis=d.Axis),d.Cal.Noisy);
    model = fit(patworks.regression.PLS(NumComponents=2), ...
        d.Cal.Noisy,d.Cal.y);
    vip = fit(patworks.featureSelection.VIPSelector(model,Threshold=1),d.Cal.Noisy);
    sr = fit(patworks.featureSelection.SRSelector(model,Threshold=1),d.Cal.Noisy);
    fixedTest = range.transform(d.Test.Noisy);
    vipTest = vip.transform(d.Test.Noisy);
    srTest = sr.transform(d.Test.Noisy);
    % @end
    % A support mask keeps the original feature order and coordinates.
    indexPlot = patworks.plot.regions(index, cal, Title="Three fixed indices", Visible=options.Visible);
    rangePlot = patworks.plot.regions(range, cal, Title="Physical range: both ends included", ...
        Visible=options.Visible);
    vipPlot = patworks.plot.importance(model, cal, Threshold=vip.Threshold, ...
        Title="Training-only VIP", Visible=options.Visible);
    srPlot = patworks.plot.importance(model, cal, Method="sr", Threshold=sr.Threshold, ...
        Title="Training-only selectivity ratio", Visible=options.Visible);
    metrics = struct('IndexVariables',index.NumFeaturesOut, ...
        'RangeVariables',size(fixedTest,2),'VIPVariables',size(vipTest,2), ...
        'SRVariables',size(srTest,2));
    figures = [calibrationPlot.Figure indexPlot.Figure rangePlot.Figure vipPlot.Figure srPlot.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'VIP/SR retain a fitted PLS model; construct and fit them inside each training fold. Thresholds here are illustrative, not optimized on test data.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end
