function result = demoResamplingMetadata(options)
    %demoResamplingMetadata - Resample axes and route correction metadata
    %   RESULT = demoResamplingMetadata compares interpolation methods and
    %   demonstrates the four supplied metadata functions in a round trip.
    %
    %   RESULT = demoResamplingMetadata(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCalibrationTransfer,
    %       patworks.adaptation.XAxisInterpolator
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Resample axes and route correction metadata", ...
        "The markers show every sixteenth measured channel. Compare the measured and proposed output grid spacings before interpolating.");
    % @demo 1
    d = demoSupport.makeSpectra();
    grid = linspace(d.Axis(1),d.Axis(end),257);
    inputPlot = patworks.plot.spectra(wavelengthData(d.Axis,d.Test.Noisy(1,:)), ...
        Title="Measured grid before resampling", ...
        Subtitle=sprintf("Held-out scan 1  ·  %d channels every %.3g nm; output grid %d channels every %.3g nm", ...
        numel(d.Axis), d.DeltaX, numel(grid), grid(2)-grid(1)), Visible=options.Visible);
    % @end
    % Markers make the measured channel spacing visible.
    channels = 1:16:numel(d.Axis);
    plot(inputPlot.Axes,d.Axis(channels),d.Test.Noisy(1,channels),'ko','MarkerSize',4, ...
        'HandleVisibility','off');
    demoSupport.observe(mode,inputPlot.Figure);

    demoSupport.reviewStep(mode,2,"Inspect the resampled and reconstructed spectra", ...
        "Compare interpolation within support and check that metadata travel with the intended observations.");
    interpolationMethods = ["linear","cubic","pchip"];
    resampledScan = zeros(numel(interpolationMethods),numel(grid));
    for k = 1:numel(interpolationMethods)
        % @demo 2
        step = patworks.adaptation.XAxisInterpolator(CommonXAxis=grid,Method=interpolationMethods(k));
        fitted = step.fit(d.Cal.Noisy);
        resampled = fitted.transform(d.Test.Noisy,Metadata=struct('XAxis',d.Axis));
        % @end
        resampledScan(k,:) = resampled(1,:);
    end
    resampledPlot = patworks.plot.spectra(wavelengthData(grid,resampledScan), ColorBy=interpolationMethods, ...
        Title="Common output grid", Subtitle=sprintf("Held-out scan 1 resampled to %d channels",numel(grid)), ...
        Visible=options.Visible);
    % Each fitted callable receives the metadata for its current batch.
    demoSupport.observe(mode,resampledPlot.Figure);

    demoSupport.reviewStep(mode,3,"Follow the metadata through a round trip", ...
        "Check whether applying and reversing the factor and offset recovers the original intensity at every wavelength.");
    functions = ["scaleByFactor","addOffset","subtractReference","divideByReference"];
    fields = ["factor","offset","reference","reference"];
    values = [1.1 .1 .1 1.1];
    calibration = d.Cal.Clean; restored = d.Test.Clean;
    % @demo 3
    for k = 1:numel(functions)
        metadata = struct(); metadata.(fields(k)) = values(k);
        step = patworks.adaptation.MetadataFunctionTransformer( ...
            Func=functions(k),MetadataFields=fields(k));
        [calibration,fitted] = step.fitTransform(calibration,Metadata=metadata);
        restored = fitted.transform(restored,Metadata=metadata);
    end
    % @end
    roundTripError = max(abs(restored-d.Test.Clean),[],'all');
    roundTripPlot = patworks.plot.spectra(wavelengthData(d.Axis,[d.Test.Clean(1,:); restored(1,:)]), ...
        ColorBy=["Original" "Restored"], Title="Four metadata functions: round trip", ...
        Subtitle=sprintf("Held-out scan 1  ·  largest error over all test scans %.3g",roundTripError), ...
        Visible=options.Visible);
    metrics = struct('InputVariables',numel(d.Axis),'OutputVariables',numel(grid), ...
        'MetadataRoundTripMaxError',roundTripError);
    result = demoSupport.result(mfilename,[inputPlot.Figure resampledPlot.Figure roundTripPlot.Figure],metrics, ...
        'Interpolation defaults to NaN outside the measured domain; this grid stays inside it. Output axes change. Row-aligned metadata must be sliced with rows during validation.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
