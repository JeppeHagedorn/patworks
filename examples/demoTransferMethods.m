function result = demoTransferMethods(options)
    %demoTransferMethods - Compare every calibration-transfer method on one synthetic instrument pair
    %   RESULT = demoTransferMethods simulates the same samples on two
    %   instruments (the second shifts and broadens every band and adds a
    %   gain, an offset and a sloped baseline), fits DS, PDS, double-window
    %   PDS, SST and CCA maps on paired standards, scores them on held-out
    %   pairs, and compares the primary model's prediction error after each
    %   map and after the projection methods TOP and DOP.
    %
    %   RESULT = demoTransferMethods(Visible="off") hides the figures.
    %
    %   RESULT holds Figures, Metrics (RMSEP per method) and Table (the
    %   RMSEP table of step 3).
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCalibrationTransfer, demoCornDomainTransfer,
    %       patworks.adaptation.PiecewiseDirectStandardization, patworks.plot.transfer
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
        patworks.adaptation.PiecewiseDirectStandardization(WindowLength=5, NumComponents=3, Scale=false, SecondWindowLength=3), ...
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
    dop = fit(patworks.adaptation.DynamicOrthogonalProjection(NumComponents=3, KernelWidth=0.05), ...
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

    metrics = struct('PrimaryRMSEP', rmsep(1), 'UncorrectedRMSEP', rmsep(2), ...
        'DSRMSEP', rmsep(3), 'PDSRMSEP', rmsep(4), 'DWPDSRMSEP', rmsep(5), ...
        'SSTRMSEP', rmsep(6), 'CCARMSEP', rmsep(7), 'TOPRMSEP', rmsep(8), 'DOPRMSEP', rmsep(9), ...
        'BestSpectralMap', mapNames(best), 'SpectralRMSBefore', mapPlot.Info.RMSBefore, ...
        'SpectralRMSAfter', mapPlot.Info.RMSAfter);
    result = demoSupport.result(mfilename, [differencePlot.Figure, mapPlot.Figure, agreementPlot.Figure], ...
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

function data = spectra(X, wavelength, y, ids)
    %spectra - Wrap synthetic spectra with their axis, response and IDs
    data = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Y=y, ResponseNames="analyte", SampleID=ids, Name="synthetic");
end
