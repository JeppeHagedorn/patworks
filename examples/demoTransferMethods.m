function result = demoTransferMethods(options)
    %demoTransferMethods - Compare every calibration-transfer method on one synthetic instrument pair
    %   RESULT = demoTransferMethods simulates the same samples on two
    %   instruments (the second shifts and broadens every band and adds a
    %   gain, an offset and a sloped baseline), fits DS, PDS, double-window
    %   PDS, SST and CCA maps on paired standards, scores them on held-out
    %   pairs, and compares the primary model's prediction error after each
    %   map and after the projection methods TOP and DOP. Step 4 treats
    %   temperature as a continuous instrument: loading space
    %   standardization (LSS) converts spectra measured at 20 to 50 degrees
    %   to the 30 degrees of the calibration.
    %
    %   RESULT = demoTransferMethods(Visible="off") hides the figures.
    %
    %   RESULT holds Figures, Metrics (RMSEP per method) and Table (the
    %   RMSEP table of step 3); the RMSEP values of step 4 are in Metrics.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCalibrationTransfer, demoCornDomainTransfer,
    %       patworks.adaptation.PiecewiseDirectStandardization,
    %       patworks.adaptation.LoadingSpaceStandardization, patworks.plot.transfer
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;

    demoSupport.reviewStep(mode,1,"See how the second instrument differs", ...
        "The same 30 held-out samples are measured on both simulated instruments. Is the difference a constant offset, or does it change shape where the bands are?");
    % @demo 1
    d = twoInstruments(2312);
    names = ["primary" "secondary"];
    differencePlot = patworks.plot.transfer(d.TestPrimary, d.TestSecondary, Names=names, ...
        Title="Held-out pairs before transfer", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,differencePlot.Figure);

    demoSupport.reviewStep(mode,2,"Map the secondary instrument onto the primary", ...
        "Each map is fitted on 15 paired standards only and judged on the 30 held-out pairs. Which one removes most of the spectral difference?");
    % @demo 2
    paired = struct('XSource', d.StandardsPrimary.X);
    maps = {patworks.adaptation.DirectStandardization(), ...
        patworks.adaptation.PiecewiseDirectStandardization(WindowLength=5, NumComponents=3, Scale=false), ...
        patworks.adaptation.PiecewiseDirectStandardization(WindowLength=5, NumComponents=3, Scale=false, PoolingWindow=3), ...
        patworks.adaptation.SpectralSpaceTransform(NumComponents=4), ...
        patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=5)};
    mapNames = ["DS", "PDS", "DW-PDS", "SST", "CCA"];
    spectralRMS = zeros(numel(maps), 1);
    for k = 1:numel(maps)
        maps{k} = fit(maps{k}, d.StandardsSecondary, Metadata=paired);
        mapped = transform(maps{k}, d.TestSecondary);
        spectralRMS(k) = sqrt(mean((mapped.X - d.TestPrimary.X).^2, 'all'));
    end
    [~, best] = min(spectralRMS);
    mapPlot = patworks.plot.transfer(d.TestPrimary, d.TestSecondary, transform(maps{best}, d.TestSecondary), ...
        Names=names, Title="Held-out pairs after " + mapNames(best), Visible=options.Visible);
    % @end
    demoSupport.observe(mode,table(mapNames(:), spectralRMS, 'VariableNames', ["Method", "RMSDifference"]));
    demoSupport.observe(mode,mapPlot.Figure);

    demoSupport.reviewStep(mode,3,"Score the primary model after each correction", ...
        "Maps keep the primary model unchanged. TOP (paired standards) and DOP (secondary spectra with reference values, no pairs) remove instrument directions from every spectrum, so their models are refitted on projected calibration spectra.");
    % @demo 3
    template = patworks.regression.PLS(NumComponents=4, Scale=false);
    model = fit(template, d.Calibration);
    mapPredictions = zeros(d.TestSecondary.NumSamples, numel(maps));
    for k = 1:numel(maps)
        mapPredictions(:, k) = predict(model, transform(maps{k}, d.TestSecondary));
    end

    top = fit(patworks.adaptation.TransferOrthogonalProjection(Basis="differences", NumComponents=3), ...
        d.StandardsSecondary, Metadata=paired);
    topModel = fit(template, transform(top, d.Calibration));
    dop = fit(patworks.adaptation.DynamicOrthogonalProjection(NumComponents=3, KernelScale=0.05), ...
        d.NewSecondary, Metadata=struct('XSource', d.Calibration.X, 'YSource', d.Calibration.Y));
    dopModel = fit(template, transform(dop, d.Calibration));

    scenarios = ["Primary instrument", "No correction", mapNames, "TOP", "DOP"];
    predictions = [predict(model, d.TestPrimary), predict(model, d.TestSecondary), mapPredictions, ...
        predict(topModel, transform(top, d.TestSecondary)), predict(dopModel, transform(dop, d.TestSecondary))];
    rmsep = sqrt(mean((predictions - d.TestSecondary.Y).^2, 1)).';
    performance = table(scenarios(:), rmsep, 'VariableNames', ["Method", "RMSEP"]);
    [~, bestCorrection] = min(rmsep(3:end));
    agreementPlot = patworks.plot.predicted(model, d.TestSecondary, d.TestSecondary, ...
        Predictions={predictions(:, 2), predictions(:, 2 + bestCorrection)}, ...
        Names=["no correction", scenarios(2 + bestCorrection)], ...
        Title="Secondary instrument, held-out samples", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,performance);
    demoSupport.observe(mode,agreementPlot.Figure);

    demoSupport.reviewStep(mode,4,"Standardise to a reference temperature (LSS)", ...
        "Temperature acts like a continuous instrument: here every band shifts and changes height with it. The PLS model was built at 30 degrees; 30 test samples arrive at recorded temperatures between 20 and 50 degrees. Loading space standardization learns from six samples measured at 20, 30, 40 and 50 degrees how the loadings move with temperature (no reference values needed) and converts each test spectrum to 30 degrees. How close does it bring the RMSEP to that of the same samples measured at 30 degrees?");
    % @demo 4
    t = temperatureStudy(2313);
    designed = struct('SampleIDs', t.DesignIDs, 'Temperature', t.DesignTemperature);
    lss = fit(patworks.adaptation.LoadingSpaceStandardization(NumComponents=3, ReferenceTemperature=30), ...
        t.Design, Metadata=designed);
    standardized = transform(lss, t.Test, Metadata=struct('Temperature', t.TestTemperature));
    modelAt30 = fit(patworks.regression.PLS(NumComponents=3, Scale=false), t.Calibration);
    temperatureRMSEP = [patworks.metrics.rmse(t.Test.Y, predict(modelAt30, t.TestAt30)); ...
        patworks.metrics.rmse(t.Test.Y, predict(modelAt30, t.Test)); ...
        patworks.metrics.rmse(t.Test.Y, predict(modelAt30, standardized))];
    temperatureTable = table(["Measured at 30 degrees"; "Measured at 20 to 50 degrees"; "After LSS"], ...
        temperatureRMSEP, 'VariableNames', ["TestSpectra", "RMSEP"]);
    temperaturePlot = patworks.plot.transfer(t.TestAt30, t.Test, standardized, ...
        Names=["30 degrees" "process temperature"], Title="Held-out spectra before and after LSS", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(mode,temperatureTable);
    demoSupport.observe(mode,temperaturePlot.Figure);

    metrics = struct('PrimaryRMSEP', rmsep(1), 'UncorrectedRMSEP', rmsep(2), ...
        'DSRMSEP', rmsep(3), 'PDSRMSEP', rmsep(4), 'DWPDSRMSEP', rmsep(5), ...
        'SSTRMSEP', rmsep(6), 'CCARMSEP', rmsep(7), 'TOPRMSEP', rmsep(8), 'DOPRMSEP', rmsep(9), ...
        'BestSpectralMap', mapNames(best), 'SpectralRMSBefore', mapPlot.Info.RMSBefore, ...
        'SpectralRMSAfter', mapPlot.Info.RMSAfter);
    metrics.ReferenceTemperatureRMSEP = temperatureRMSEP(1);
    metrics.TemperatureUncorrectedRMSEP = temperatureRMSEP(2);
    metrics.LSSRMSEP = temperatureRMSEP(3);
    result = demoSupport.result(mfilename, ...
        [differencePlot.Figure, mapPlot.Figure, agreementPlot.Figure, temperaturePlot.Figure], ...
        metrics, ['Maps and projections are fitted on standards or reference samples only and scored on held-out pairs. ' ...
        'The simulated difference is smooth and the standards span the calibration range, which favours every method.']);
    result.Table = performance;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function d = twoInstruments(seed)
    %twoInstruments - Seeded spectra of the same samples on two instruments
    %   Three Gaussian bands on 1100-1696 nm; the response is the amount of
    %   the first component. The secondary instrument shifts every band by
    %   3 nm, broadens it by 15 %, multiplies by 1.05 and adds 0.02 plus a
    %   0.03 baseline slope across the range. All draws use one local stream.
    stream = RandStream("mt19937ar", "Seed", seed);
    wavelength = 1100:4:1696;
    centers = [1250; 1380; 1500];
    widths = [30; 45; 25];
    primaryBands = exp(-(wavelength - centers).^2 ./ (2*widths.^2));
    secondaryBands = exp(-(wavelength - centers - 3).^2 ./ (2*(1.15*widths).^2));

    d = struct();
    d.Calibration = drawSamples(stream, 40, "C", primaryBands, secondaryBands, wavelength);
    [d.StandardsPrimary, d.StandardsSecondary] = drawSamples(stream, 15, "S", ...
        primaryBands, secondaryBands, wavelength);
    [d.TestPrimary, d.TestSecondary] = drawSamples(stream, 30, "T", primaryBands, secondaryBands, wavelength);
    [~, d.NewSecondary] = drawSamples(stream, 15, "N", primaryBands, secondaryBands, wavelength);
end

function [primary, secondary] = drawSamples(stream, count, prefix, primaryBands, secondaryBands, wavelength)
    %drawSamples - Draw COUNT samples and measure them on both instruments
    ramp = (wavelength - wavelength(1)) / (wavelength(end) - wavelength(1));
    amounts = rand(stream, count, 3);
    baseline = 0.1*rand(stream, count, 1) + 0.1*rand(stream, count, 1).*ramp;
    noise = 5e-4;
    Xp = amounts*primaryBands + baseline + noise*randn(stream, count, numel(wavelength));
    Xs = 1.05*(amounts*secondaryBands + baseline) + 0.02 + 0.03*ramp + ...
        noise*randn(stream, count, numel(wavelength));
    ids = prefix + string(1:count).';
    primary = spectra(Xp, wavelength, amounts(:, 1), ids);
    secondary = spectra(Xs, wavelength, amounts(:, 1), ids);
end

function t = temperatureStudy(seed)
    %temperatureStudy - Seeded spectra whose bands move with temperature
    %   The three bands of twoInstruments shift by 0.15, -0.05 and 0.10 nm
    %   and change height by 0.3, 0.1 and -0.2 % per degree away from 30
    %   degrees. Calibration: 40 samples at 30 degrees. Design: six samples,
    %   each at 20, 30, 40 and 50 degrees. Test: 30 samples at recorded
    %   temperatures between 20 and 50 degrees, and the same samples at 30
    %   degrees. All draws use one local stream.
    stream = RandStream("mt19937ar", "Seed", seed);
    wavelength = 1100:4:1696;
    amounts = rand(stream, 40, 3);
    t = struct();
    t.Calibration = spectra(heated(stream, amounts, repmat(30, 40, 1), wavelength), wavelength, ...
        amounts(:, 1), "C" + string(1:40).');
    designAmounts = rand(stream, 6, 3);
    t.DesignIDs = repelem((1:6).', 4);
    t.DesignTemperature = repmat([20; 30; 40; 50], 6, 1);
    t.Design = heated(stream, designAmounts(t.DesignIDs, :), t.DesignTemperature, wavelength);
    testAmounts = rand(stream, 30, 3);
    t.TestTemperature = 20 + 30*rand(stream, 30, 1);
    ids = "T" + string(1:30).';
    t.Test = spectra(heated(stream, testAmounts, t.TestTemperature, wavelength), wavelength, ...
        testAmounts(:, 1), ids);
    t.TestAt30 = spectra(heated(stream, testAmounts, repmat(30, 30, 1), wavelength), wavelength, ...
        testAmounts(:, 1), ids);
end

function X = heated(stream, amounts, temperature, wavelength)
    %heated - Mixture spectra of AMOUNTS (rows) measured at one TEMPERATURE per row
    centers = [1250; 1380; 1500];
    widths = [30; 45; 25];
    X = zeros(size(amounts, 1), numel(wavelength));
    for k = 1:size(amounts, 1)
        away = temperature(k) - 30;
        bands = (1 + [0.003; 0.001; -0.002]*away) .* ...
            exp(-(wavelength - centers - [0.15; -0.05; 0.10]*away).^2 ./ (2*widths.^2));
        X(k, :) = amounts(k, :)*bands;
    end
    X = X + 5e-4*randn(stream, size(X, 1), numel(wavelength));
end

function data = spectra(X, wavelength, y, ids)
    %spectra - Wrap synthetic spectra with their axis, response and IDs
    data = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Y=y, ResponseNames="analyte", SampleID=ids, Name="synthetic");
end
