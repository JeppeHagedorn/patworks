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
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare fixed regions and training-only PLS selection", ...
        "Which part of the full spectrum would a contiguous wavelength range retain? Compare that expectation with the later VIP and selectivity-ratio supports.");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    %% Fit fixed regions and one PLS model on calibration rows only
    f = demoSupport.newFigure('Variable selection',Visible=options.Visible);
    f.Position(4) = 7;
    layout = tiledlayout(f,2,2,'TileSpacing','compact');
    % @demo 1
    ax = nexttile(layout); plot(ax,d.Axis,d.Test.Noisy(1,:));
    % @end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,'Full spectrum before selecting channels');
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the supports and importance scores", ...
        "Inspect the retained wavelengths along the input grid and interpret the selection threshold for each method.");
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
    metadata = range.transformMetadata(struct('XAxis',d.Axis));
    %% A support mask preserves original feature order and coordinates
    hold(ax,'on'); scatter(ax,d.Axis(index.getSupport()), ...
        d.Test.Noisy(1,index.getSupport()),35,'filled');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,'Three fixed indices');
    ax = nexttile(layout); plot(ax,metadata.XAxis,fixedTest(1:3,:).');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,'Physical range: end excluded');
    ax = nexttile(layout); plot(ax,d.Axis,vip.FeatureScores); yline(ax,vip.Threshold,'--');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'VIP'); title(ax,'Training-only VIP');
    ax = nexttile(layout); plot(ax,d.Axis,sr.FeatureScores); yline(ax,sr.Threshold,'--');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'SR'); title(ax,'Training-only selectivity ratio');
    metrics = struct('IndexVariables',index.NumFeaturesOut, ...
        'RangeVariables',size(fixedTest,2),'VIPVariables',size(vipTest,2), ...
        'SRVariables',size(srTest,2));
    result = demoSupport.result(mfilename,f,metrics, ...
        'VIP/SR retain a fitted PLS model; construct and fit them inside each training fold. Thresholds here are illustrative, not optimized on test data.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
