function result = demoOutliers(options)
    %demoOutliers - Contrast spectral residuals and leverage diagnostics
    %   RESULT = demoOutliers adds one spectral and one response outlier to
    %   a held-out batch, retaining independently calibrated model limits.
    %   The outlier map (T² against Q) finds the spectral outlier; the
    %   prediction residuals find the response outlier.
    %
    %   RESULT = demoOutliers(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPCAInspection, patworks.outliers.StudentizedResiduals,
    %       patworks.plot.outlierMap, patworks.plot.residuals
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Contrast spectral residuals and leverage diagnostics", ...
        "Find the artificial peak in the first test scan. The second test case has only an assay error. Which diagnostics can distinguish the two?");
    % @demo 1
    d = demoSupport.makeSpectra();
    Xtest = d.Test.Noisy; ytest = d.Test.y;
    extraPeak = .5*exp(-((d.Axis-mean(d.Axis))/8).^2);
    Xtest(1,:) = Xtest(1,:)+extraPeak; ytest(2) = ytest(2)+.5;
    cal = asSpectra(d.Cal.Noisy,d.Cal.y,d.Axis);
    test = asSpectra(Xtest,ytest,d.Axis);
    versions = patworks.SpectralData([d.Test.Noisy(1,:); Xtest(1,:)], Axis=d.Axis, ...
        AxisName="Wavelength", AxisUnits="nm", ...
        Samples=table(["Original"; "Injected peak"],'VariableNames',{'Version'}));
    peak = patworks.plot.spectra(versions, ColorBy="Version", YLabel="Intensity (a.u.)", ...
        Title="Test scan 1 before and after the narrow-band perturbation", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,peak.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare what each diagnostic responds to", ...
        "Separate modelled-space leverage (T²) from unexplained spectral residuals (Q) and from signed prediction residuals.");
    % @demo 2
    pcaModel = fit(patworks.decomposition.PCA(NumComponents=2),cal);
    plsModel = fit(patworks.regression.PLS(NumComponents=2),cal);
    map = patworks.plot.outlierMap(pcaModel, test, Calibration=cal, Visible=options.Visible);
    errors = patworks.plot.residuals(plsModel, test, Versus="order", Limits=true, Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,map.Figure);

    % The same calibrated limits, statistic by statistic, for the record.
    names = ["Q residuals","Hotelling T2","DModX","Leverage","Signed Studentized residual"];
    detectors = {patworks.outliers.QResiduals(pcaModel),patworks.outliers.HotellingT2(pcaModel), ...
        patworks.outliers.DModX(pcaModel),patworks.outliers.Leverage(plsModel), ...
        patworks.outliers.StudentizedResiduals(plsModel)};
    counts = zeros(1,5); limits = zeros(1,5); flagged = strings(1,5);
    for k=1:numel(detectors)
        if k==5
            detector = detectors{k}.fit(cal.X,cal.Y);
            values = detector.predictResiduals(test.X,test.Y);
        else
            detector = detectors{k}.fit(cal.X);
            values = detector.predictResiduals(test.X);
        end
        limits(k) = detector.CriticalValue;
        above = find(values>limits(k));
        counts(k) = numel(above);
        flagged(k) = strjoin(string(above(:).'),", ");
    end
    summary = table(names.',limits.',counts.',flagged.', ...
        VariableNames=["Diagnostic","UpperLimit","TestScansAbove","Scans"]);
    demoSupport.observe(options.PauseBetweenSteps,summary);

    metrics = struct; metrics.Methods = names; metrics.UpperLimits = limits;
    metrics.AboveUpperLimit = counts;
    result = demoSupport.result(mfilename,[peak.Figure map.Figure errors.Figure],metrics, ...
        'Leverage depends on the prediction batch; Studentized residuals use the calibration statistics from fit. Studentized values are signed with an upper cutoff. Definitions follow PATworks and need not equal similarly named vendor diagnostics.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function data = asSpectra(X,y,axis)
    % Synthetic scans with their wavelength axis and response.
    data = patworks.SpectralData(X, Axis=axis, AxisName="Wavelength", AxisUnits="nm", ...
        Y=y, ResponseNames="Analyte", ResponseUnits="a.u.", Name="synthetic");
end
