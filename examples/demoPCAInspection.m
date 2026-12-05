function result = demoPCAInspection(options)
    %demoPCAInspection - Inspect fitted preprocessing and full-SVD PCA
    %   RESULT = demoPCAInspection retains calibration preprocessing and
    %   projects new spectra without refitting its smoothing or centering.
    %
    %   RESULT = demoPCAInspection(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.inspector.PCAInspector,
    %       patworks.plot.scores
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Inspect fitted preprocessing and full-SVD PCA", ...
        "Look for spectral regions that change together across the raw scans. Where would you expect the first two loading profiles to have structure?");
    % @demo 1
    spectra = syntheticSpectra(demoSupport.makeSpectra());
    cal = spectra.role("calibration");
    test = spectra.role("test");
    raw = patworks.plot.spectra(cal, YLabel="Intensity (a.u.)", ...
        Title="Raw calibration scans before projection", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,raw.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the projection and loading profiles", ...
        "Fit on calibration scans only, then project the test scans through the stored smoothing, centering and loadings.");
    % @demo 2
    template = patworks.Pipeline({ ...
        patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
        patworks.preprocessing.MeanCenter(), ...
        patworks.decomposition.PCA(NumComponents=2)});
    fitted = template.fit(cal);
    scores = patworks.plot.scores(fitted, spectra, ColorBy="role", Visible=options.Visible);
    loadings = patworks.plot.loadings(fitted, cal, Visible=options.Visible);
    scree = patworks.plot.scree(fitted, Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,scores.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Check that the inspectors reuse the fitted state", ...
        "The inspectors read the stored steps; they never refit them on the test scans.");
    % @demo 3
    inspector = patworks.inspector.PCAInspector(fitted,cal.X,cal.Y, ...
        XTest=test.X,YTest=test.Y,XAxis=cal.Axis);
    preprocessing = patworks.inspector.PreprocessingInspector( ...
        fitted,cal.X,cal.Y,XTest=test.X,YTest=test.Y,XAxis=cal.Axis);
    testScores = inspector.getScores('test');
    variance = inspector.getExplainedVarianceRatio();
    steps = preprocessing.getStepData('test');
    stages = patworks.plot.preprocessing(fitted, test, Steps=1:2, Visible=options.Visible);
    % @end
    % The inspector and the scores plot must project the test scans identically.
    plotted = scores.Data(spectra.Samples.Role=="test",2:3);
    projectionAgreement = max(abs(testScores-table2array(plotted)),[],'all');

    metrics = struct('RetainedVariancePercent',100*sum(variance), ...
        'TestRows',size(testScores,1),'PreprocessingStages',numel(steps)-1, ...
        'ProjectionAgreement',projectionAgreement);
    figures = [raw.Figure scores.Figure loadings.Figure scree.Figure stages.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Inspectors retain fitted state and do not recalibrate it. This demo uses the default centered full-SVD PCA; demoEcosystem demonstrates additional whitening and solver options.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function data = syntheticSpectra(d)
    % Calibration and test scans of makeSpectra in one SpectralData with a Role column.
    nCal = size(d.Cal.Noisy,1);
    nTest = size(d.Test.Noisy,1);
    roles = [repmat("calibration",nCal,1); repmat("test",nTest,1)];
    samples = table(roles,'VariableNames',{'Role'});
    data = patworks.SpectralData([d.Cal.Noisy; d.Test.Noisy], Axis=d.Axis, ...
        AxisName="Wavelength", AxisUnits="nm", Y=[d.Cal.y; d.Test.y], ...
        ResponseNames="Analyte", ResponseUnits="a.u.", Samples=samples, Name="synthetic");
end
