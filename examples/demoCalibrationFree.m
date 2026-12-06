function result = demoCalibrationFree(options)
    %demoCalibrationFree - Blend fractions from pure spectra: IOT, EstimateScale and PACLS
    %   RESULT = demoCalibrationFree estimates the composition of simulated
    %   four-component blends from pure-component spectra alone. Step 1 shows
    %   that closure (IOT) does not remove a pathlength factor and that
    %   EstimateScale does; step 2 removes an unmodelled water band with
    %   PACLS; step 3 compares indirect IOT with PLS when only a few
    %   calibration blends of known composition are available.
    %
    %   RESULT = demoCalibrationFree(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.CLS, patworks.regression.PACLS,
    %       patworks.plot.predicted, blendCompositionWithoutCalibration
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    blends = simulatedBlends();
    pure = blends.Pure;
    test = blends.Test;
    wet = blends.WetTest;

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Fractions from pure spectra when the pathlength varies", ...
        "IOT fits each blend as a closed, nonnegative mix of the pure spectra. The pathlength varies by up to 8 % between blends: does closure absorb that factor, or does a free scale (EstimateScale) have to?");
    % @demo 1
    closed = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=pure.X, NJobs=1), pure);
    scaled = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=pure.X, EstimateScale=true, NJobs=1), pure);
    [scaledFractions, detail] = predict(scaled, test);
    pathPlot = patworks.plot.predicted(closed, test, test, Predictions={[], scaledFractions}, ...
        Names=["IOT, closure only", "IOT, EstimateScale"], Response=3, ...
        Title="Binder fraction under pathlength variation", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,pathPlot.Figure);
    closedRMSEP = patworks.metrics.rmse(test.Y, predict(closed, test));
    scaledRMSEP = patworks.metrics.rmse(test.Y, scaledFractions);
    scaleError = max(abs(detail.Scale - blends.TestPath));
    demoSupport.observe(options.PauseBetweenSteps, table(closedRMSEP, scaledRMSEP, scaleError, ...
        'VariableNames', ["ClosureOnlyRMSEP", "EstimateScaleRMSEP", "LargestScaleError"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"An unmodelled water band: CLS versus PACLS", ...
        "The same blends now carry varying moisture that is not in the library. CLS must explain the water band with the four materials. PACLS is given the shape of the water band and fits its amount separately. Both are unconstrained, so each row is divided by its sum to remove the pathlength.");
    % @demo 2
    cls = fit(patworks.regression.PACLS(PureSpectra=pure.X));
    pacls = fit(patworks.regression.PACLS(PureSpectra=pure.X, Augmentation=blends.Water));
    clsAmounts = predict(cls, wet);
    paclsAmounts = predict(pacls, wet);
    waterPlot = patworks.plot.predicted(clsAmounts ./ sum(clsAmounts, 2), wet, wet, ...
        Predictions={[], paclsAmounts ./ sum(paclsAmounts, 2)}, Names=["CLS", "PACLS + water spectrum"], ...
        Title="API fraction in blends that picked up water", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,waterPlot.Figure);
    clsRMSEP = patworks.metrics.rmse(wet.Y, clsAmounts ./ sum(clsAmounts, 2));
    paclsRMSEP = patworks.metrics.rmse(wet.Y, paclsAmounts ./ sum(paclsAmounts, 2));
    demoSupport.observe(options.PauseBetweenSteps, table(clsRMSEP, paclsRMSEP, ...
        'VariableNames', ["CLSRMSEP", "PACLSRMSEP"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Six calibration blends: indirect IOT versus PLS", ...
        "Without pure spectra, indirect IOT estimates the component spectra from six blends of known composition. PLS gets the same six blends and four latent variables (three independent fractions and the pathlength). Which uses six blends better?");
    % @demo 3
    six = blends.Pool.rows(1:6);
    indirect = fit(patworks.regression.CLS(Algorithm="iot", EstimateScale=true, NJobs=1), six);
    pls = fit(patworks.regression.PLS(NumComponents=4), six);
    fewPlot = patworks.plot.predicted(indirect, test, test, Predictions={[], predict(pls, test)}, ...
        Names=["indirect IOT, 6 blends", "PLS, 6 blends"], Title="API fraction from six calibration blends", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,fewPlot.Figure);
    indirectRMSEP = patworks.metrics.rmse(test.Y, predict(indirect, test));
    plsRMSEP = patworks.metrics.rmse(test.Y, predict(pls, test));
    demoSupport.observe(options.PauseBetweenSteps, table(scaledRMSEP, indirectRMSEP, plsRMSEP, ...
        'VariableNames', ["DirectIOTRMSEP", "IndirectIOTRMSEP", "PLSRMSEP"]));

    metrics = struct('TestBlends', test.NumSamples, 'CalibrationBlends', six.NumSamples, ...
        'ClosureOnlyRMSEP', closedRMSEP, 'EstimateScaleRMSEP', scaledRMSEP, 'LargestScaleError', scaleError, ...
        'WaterCLSRMSEP', clsRMSEP, 'WaterPACLSRMSEP', paclsRMSEP, ...
        'IndirectIOTRMSEP', indirectRMSEP, 'PLSRMSEP', plsRMSEP);
    figures = [pathPlot.Figure waterPlot.Figure fewPlot.Figure];
    result = demoSupport.result(mfilename, figures, metrics, ...
        'Simulated blends with known fractions. RMSEP is in fraction units, averaged over the four components.');
end

function blends = simulatedBlends()
    % Four overlapping Gaussian-band materials, a water band, 40 test blends
    % and a pool of 12 calibration blends; pathlength 0.92-1.08, noise 0.002.
    stream = RandStream('mt19937ar', 'Seed', 2027);
    nm = 1100:4:2200;
    band = @(centre, width) exp(-0.5*((nm - centre)/width).^2);
    names = ["API", "filler", "binder", "disintegrant"];
    S = [0.9*band(1680, 30) + 0.5*band(2140, 45) + 0.3*band(1200, 40); ...
        0.7*band(1440, 50) + 0.8*band(2100, 60) + 0.3*band(1930, 40); ...
        0.6*band(1490, 60) + 0.9*band(2090, 70) + 0.4*band(1780, 50); ...
        0.5*band(1720, 40) + 0.7*band(1210, 50) + 0.6*band(2250, 80)];
    water = 0.6*band(1450, 35) + band(1935, 45);
    asBlends = @(X, C) patworks.SpectralData(X, Axis=nm, AxisName="Wavelength", AxisUnits="nm", ...
        Y=C, ResponseNames=names, ResponseUnits="w/w", Name="simulated blends");

    C = 0.5 + rand(stream, 52, 4);
    C = C ./ sum(C, 2);
    pathlength = 1 + 0.08*(2*rand(stream, 52, 1) - 1);
    moisture = 0.2*rand(stream, 52, 1);
    E = 0.002*randn(stream, 52, numel(nm));
    test = 1:40;
    pool = 41:52;

    blends.Pure = patworks.SpectralData(S, Axis=nm, AxisName="Wavelength", AxisUnits="nm", SampleID=names);
    blends.Water = water;
    blends.TestPath = pathlength(test);
    blends.Test = asBlends(pathlength(test).*(C(test, :)*S) + E(test, :), C(test, :));
    blends.WetTest = asBlends(pathlength(test).*(C(test, :)*S + moisture(test).*water) + E(test, :), C(test, :));
    blends.Pool = asBlends(pathlength(pool).*(C(pool, :)*S) + E(pool, :), C(pool, :));
end
