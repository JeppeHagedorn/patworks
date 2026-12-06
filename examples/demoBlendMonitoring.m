function result = demoBlendMonitoring(options)
    %demoBlendMonitoring - Find a blend end point by NIR and read the variogram of the content
    %   RESULT = demoBlendMonitoring simulates 240 revolutions of a bin
    %   blender watched through an NIR probe, one scan per revolution. The
    %   API content in front of the window starts low, approaches the
    %   10 % w/w target and fluctuates less and less; every scan also
    %   carries powder-packing (scatter) variation, detector noise and the
    %   heterogeneity of the small volume the probe sees. Step 1 shows the
    %   scans, step 2 the moving-block standard deviation of the
    %   preprocessed spectra and its end point, step 3 the content
    %   predicted by a PLS calibration with its moving-block RSD, and step
    %   4 the variogram of the predicted content over the whole run and
    %   after the end point.
    %
    %   RESULT = demoBlendMonitoring(Visible="off") hides figures.
    %
    %   RESULT holds Figures, Metrics, MovingBlock (the movingBlockSD result
    %   of the spectra) and Variogram (the variogram after the end point).
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.monitoring.movingBlockSD, patworks.monitoring.variogram,
    %       patworks.plot.trajectory, demoResidualMonitoring
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Watch the blender through the NIR probe", ...
        "One scan per revolution, coloured from the first (dark) to the last (yellow). The scans differ most in overall level, which is the packing of the powder in front of the window; the changes in the API bands near 1140 and 1670 nm are small next to it. At which revolution would you stop the blender?");
    % @demo 1
    d = simulateBlend(2317);
    blend = d.Blend;
    spectraPlot = patworks.plot.spectra(blend, ColorBy="Revolution", ...
        Title="NIR scans of one blending run", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,spectraPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Moving-block standard deviation and the end point", ...
        "SNV and a first derivative remove the packing effect scan by scan. The moving-block SD is the standard deviation of every variable across 10 consecutive scans, averaged over the variables. The limit here is the mean plus three SDs of the block values of 100 scans of a blend known to be uniform, treated in the same way. The end point is the first scan at which five blocks in a row are below the limit.");
    % @demo 2
    snv = patworks.preprocessing.SNV();
    firstDerivative = patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1);
    pre = fit(patworks.Pipeline({snv, firstDerivative}), blend);
    uniform = patworks.monitoring.movingBlockSD(transform(pre, d.Uniform), BlockSize=10);
    threshold = mean(uniform.Value) + 3*std(uniform.Value);
    mbsd = patworks.monitoring.movingBlockSD(transform(pre, blend), BlockSize=10, ...
        Threshold=threshold, Consecutive=5, Time=blend.Samples.Revolution);
    mbsdPlot = patworks.plot.trajectory(mbsd.Value, blend.rows(mbsd.Index), TimeColumn="Revolution", ...
        YLabel="Moving-block SD (SNV, first derivative)", Title="Moving-block standard deviation of the spectra", ...
        Subtitle=sprintf("Blocks of %d scans, drawn at their last scan", mbsd.BlockSize), Visible=options.Visible);
    set(mbsdPlot.Axes, 'YScale', 'log');
    markLimit(mbsdPlot.Axes, mbsd.Threshold, "limit from the uniform blend");
    markEndPoint(mbsdPlot.Axes, mbsd.EndPointTime);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, table(mbsd.Threshold, mbsd.EndPoint, mbsd.EndPointBlock, ...
        'VariableNames', ["Limit", "EndPointScan", "EndPointBlock"]));
    demoSupport.observe(options.PauseBetweenSteps,mbsdPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Is the blend on target? Predicted content and its block RSD", ...
        "A low moving-block SD shows that the scans stopped changing, not that the composition is right. A PLS calibration on 25 blends of known content predicts the API content of every scan. The moving-block RSD of the predictions is the scan-to-scan variation in percent of the content. Is the block that ends the blend at the 10 % w/w target?");
    % @demo 3
    model = fit(patworks.Pipeline({snv, firstDerivative, patworks.regression.PLS(NumComponents=2)}), d.Calibration);
    predicted = predict(model, blend);
    rsd = patworks.monitoring.movingBlockSD(predicted, BlockSize=10, Relative=true);
    lastBlock = mbsd.Block(mbsd.EndPointBlock, 1):mbsd.EndPoint;
    atEndPoint = table(mbsd.EndPoint, mean(predicted(lastBlock)), rsd.Value(mbsd.EndPointBlock), ...
        'VariableNames', ["EndPointScan", "BlockMeanContent", "BlockRSDPercent"]);
    contentPlot = patworks.plot.trajectory(model, blend, TimeColumn="Revolution", ...
        YLabel="Predicted API (% w/w)", Title="Predicted API content in front of the probe", ...
        Subtitle="SNV, first derivative, PLS with 2 LVs  ·  dotted: target and end point", Visible=options.Visible);
    yline(contentPlot.Axes, d.Target, ':', 'Color', [0.3 0.3 0.3], 'LineWidth', 1.2, 'HandleVisibility', 'off');
    markEndPoint(contentPlot.Axes, mbsd.EndPointTime);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,atEndPoint);
    demoSupport.observe(options.PauseBetweenSteps,contentPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Variogram: blend variation or single-scan error?", ...
        "The variogram V(j) is half the mean squared difference between predictions j revolutions apart, here relative to the mean, so 100*sqrt(V) reads as % RSD. Extrapolated to lag zero it gives the nugget: the variance of a single scan that no sampling scheme removes (measurement error and the heterogeneity of the small volume the probe sees, simulated here as 0.15 % w/w, 1.5 % of the target). The sill is the overall variance. How far does the variogram of the whole run climb above its nugget? After the end point, is it flat at the nugget?");
    % @demo 4
    wholeRun = patworks.monitoring.variogram(predicted, MaxLag=30);
    afterEndPoint = patworks.monitoring.variogram(predicted(mbsd.EndPoint + 1:end), MaxLag=30);
    variogramTable = table(["whole run"; "after the end point"], ...
        100*sqrt([wholeRun.Nugget; afterEndPoint.Nugget]), 100*sqrt([wholeRun.Sill; afterEndPoint.Sill]), ...
        [wholeRun.Nugget/wholeRun.Sill; afterEndPoint.Nugget/afterEndPoint.Sill], ...
        'VariableNames', ["Series", "NuggetRSDPercent", "SillRSDPercent", "NuggetToSill"]);
    variogramFigure = demoSupport.newFigure("Variograms of the predicted content", Visible=options.Visible);
    layout = tiledlayout(variogramFigure, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
    drawVariogram(nexttile(layout), wholeRun, "Whole run");
    drawVariogram(nexttile(layout), afterEndPoint, "After the end point");
    % @end
    demoSupport.observe(options.PauseBetweenSteps,variogramTable);
    demoSupport.observe(options.PauseBetweenSteps,variogramFigure);

    metrics = struct('Scans', blend.NumSamples, 'BlockSize', mbsd.BlockSize, 'Limit', mbsd.Threshold, ...
        'EndPoint', mbsd.EndPoint, 'BlockMeanContentAtEndPoint', atEndPoint.BlockMeanContent, ...
        'BlockRSDAtEndPoint', atEndPoint.BlockRSDPercent, ...
        'WholeRunNuggetToSill', variogramTable.NuggetToSill(1), ...
        'NuggetRSDAfterEndPoint', variogramTable.NuggetRSDPercent(2), ...
        'SillRSDAfterEndPoint', variogramTable.SillRSDPercent(2), ...
        'NuggetToSillAfterEndPoint', variogramTable.NuggetToSill(2));
    figures = [spectraPlot.Figure mbsdPlot.Figure contentPlot.Figure variogramFigure];
    result = demoSupport.result(mfilename, figures, metrics, ...
        ['Simulated blending run. The moving-block SD says when the scans stopped changing, the calibration ' ...
        'whether the content is on target; a variogram that is flat at its nugget after the end point means ' ...
        'that what remains is single-scan error, not blend variation. The limit (mean + 3 SD of a uniform ' ...
        'blend) and five consecutive blocks are illustrative choices, not acceptance criteria.']);
    result.MovingBlock = mbsd;
    result.Variogram = afterEndPoint;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function d = simulateBlend(seed)
    %simulateBlend - Seeded NIR scans of a blending run, a uniform blend and calibration blends
    %   The API has bands at 1140 and 1670 nm, the excipient at 1210, 1480
    %   and 1730 nm. The content in front of the probe (% w/w) is a mean
    %   that approaches the target, fluctuations that last a few
    %   revolutions and die out as the blend mixes, and the heterogeneity
    %   of the small sampled volume (SD 0.15 % w/w), which stays. All
    %   draws use one local stream.
    stream = RandStream("mt19937ar", "Seed", seed);
    wavelength = 1100:4:1900;
    api = 0.9*gaussianBand(wavelength, 1140, 18) + gaussianBand(wavelength, 1670, 22);
    excipient = 0.8*gaussianBand(wavelength, 1210, 35) + 1.2*gaussianBand(wavelength, 1480, 55) + ...
        0.6*gaussianBand(wavelength, 1730, 30);
    pure = [api; excipient];
    target = 10;
    revolution = (1:240).';
    lumps = filter(1, [1 -0.5], randn(stream, numel(revolution), 1));
    content = target - 5*exp(-revolution/10) + 1.5*exp(-revolution/25).*lumps + ...
        0.15*randn(stream, numel(revolution), 1);
    calibrationContent = linspace(4, 16, 25).';

    d = struct('Target', target);
    d.Blend = scanPowder(stream, content, pure, wavelength, "blending run");
    d.Uniform = scanPowder(stream, target + 0.15*randn(stream, 100, 1), pure, wavelength, "uniform blend");
    calibration = scanPowder(stream, calibrationContent, pure, wavelength, "calibration blends");
    d.Calibration = patworks.SpectralData(calibration.X, Axis=wavelength, AxisName="Wavelength", ...
        AxisUnits="nm", Y=calibrationContent, ResponseNames="API", ResponseUnits="% w/w", ...
        Name="calibration blends");
end

function data = scanPowder(stream, content, pure, wavelength, name)
    %scanPowder - One scan per value of CONTENT (% w/w API), with packing variation and noise
    numScans = numel(content);
    fraction = content/100;
    packing = 1 + 0.05*randn(stream, numScans, 1);
    level = 0.03*randn(stream, numScans, 1);
    X = packing.*([fraction, 1 - fraction]*pure) + level + 2e-4*randn(stream, numScans, numel(wavelength));
    samples = table((1:numScans).', 'VariableNames', {'Revolution'});
    data = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Samples=samples, Name=name);
end

function absorbance = gaussianBand(wavelength, peak, spread)
    %gaussianBand - Gaussian absorption band at PEAK (nm) on the wavelength axis
    absorbance = exp(-((wavelength - peak)/spread).^2);
end

function markLimit(ax, threshold, label)
    %markLimit - Coral dashed line at an end-point limit
    coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    yline(ax, threshold, '--', label, 'Color', coral, 'LineWidth', 1.2, 'HandleVisibility', 'off');
end

function markEndPoint(ax, endPoint)
    %markEndPoint - Grey dotted line at the end point (none when it was not reached)
    if ~isnan(endPoint)
        xline(ax, endPoint, ':', "end point", 'Color', [0.3 0.3 0.3], 'LineWidth', 1.2, ...
            'HandleVisibility', 'off');
    end
end

function drawVariogram(ax, v, heading)
    %drawVariogram - Variogram from the nugget at lag zero, with the sill dashed
    hold(ax, 'on');
    plot(ax, [0; v.Distance], [v.Nugget; v.V], 'o-', 'LineWidth', 1.5, 'MarkerSize', 4);
    yline(ax, v.Sill, '--', "sill", 'Color', [0.3 0.3 0.3], 'LineWidth', 1.2);
    patworks.plotting.internal.styleAxes(ax, Mode="scatter");
    ylim(ax, [0 Inf]);
    patworks.plot.internal.finish(ax, heading, sprintf("nugget/sill = %.2f", v.Nugget/v.Sill), ...
        "Lag (revolutions)", "V (relative variance)");
end
