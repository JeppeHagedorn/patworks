function result = demoLocalSpectralPreprocessing(options)
    %demoLocalSpectralPreprocessing - Inspect spikes, anchor shifts and band features
    %   R = demoLocalSpectralPreprocessing generates a held-out spectrum
    %   with a single spike and two peaks that drift in opposite directions.
    %   The figures and R.Features show each stage on the physical axis.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.adaptation.PiecewiseSpectralRegistration
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Inspect spikes, anchor shifts and band features", ...
        "Locate the isolated spike at 1040 nm and the two broad peaks around 1030 and 1070 nm. Which features need despiking and which need alignment?");
    x = 1000:.25:1100;
    m = struct('XAxis',x,'XAxisUnits',"nm",'FeatureUnits',"AU");
    % @demo 1
    peak = @(center,width)exp(-((x-center)/width).^2);
    reference = .1+.0003*(x-1000)+peak(1030,2.7)+.7*peak(1070,3.1);
    calibration = [.99*reference;reference;1.01*reference];
    sample = .1+.0003*(x-1000)+peak(1031.2,2.7)+.7*peak(1068.9,3.1);
    sample(x==1040) = sample(x==1040)+.6;
    measuredPlot = patworks.plot.spectra(wavelengthData(x,sample), YLabel="Intensity (AU)", ...
        Title="Measured spectrum before despiking", Subtitle="One held-out spectrum", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(mode,measuredPlot.Figure);

    demoSupport.reviewStep(mode,2,"Find and replace the isolated spike", ...
        "Will the Hampel filter also move either of the two bands? Inspect the marked channel before registering the spectrum.");
    % @demo 2
    spikes = fit(patworks.preprocessing.HampelFilter(Window=7,MinDeviation=.08),calibration);
    [clean,sd] = spikes.despike(sample);
    despikePlot = patworks.plot.spectra(wavelengthData(x,[sample; clean]), ColorBy=["Measured" "Corrected"], ...
        YLabel="Intensity (AU)", Title="Spike decisions on the held-out spectrum", ...
        Subtitle=sprintf("Hampel filter, window 7  ·  %d channel(s) replaced",nnz(sd.Replaced)), ...
        Visible=options.Visible);
    % @end
    % Replaced channels are flagged decisions, so they take the alarm colour.
    coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    plot(despikePlot.Axes,x(sd.Replaced),sample(sd.Replaced),'o','Color',coral, ...
        'LineWidth',1.5,'DisplayName','Replaced channel');
    demoSupport.observe(mode,despikePlot.Figure);

    demoSupport.reviewStep(mode,3,"Register both anchors and extract the bands", ...
        "The two peaks drifted in opposite directions. Compare their displacements and the aligned band positions.");
    % @demo 3
    registration = fit(patworks.adaptation.PiecewiseSpectralRegistration( ...
        AnchorWindows=[1023 1037;1063 1077],AnchorNames=["A","B"], ...
        MaxShift=2,MinProminence=.15),spikes.transform(calibration),Metadata=m);
    [aligned,rd] = registration.register(clean,Metadata=m);
    metadata = registration.transformMetadata(m);
    bands = fit(patworks.preprocessing.SpectralBandFeatures(Bands=[1023 1037;1063 1077], ...
        BandNames=["A","B"]),registration.transform(calibration,Metadata=m),Metadata=metadata);
    values = bands.transform(aligned,Metadata=metadata);
    % @end

    % Band baselines and peak positions are annotations no plot function draws.
    alignedPlot = patworks.plot.spectra(wavelengthData(metadata.XAxis,aligned), YLabel="Intensity (AU)", ...
        Title="Aligned spectrum with band baselines and peak positions", ...
        Subtitle=sprintf("Anchor shifts %s nm",mat2str(rd.Displacements,3)), Visible=options.Visible);
    ax = alignedPlot.Axes;
    palette = patworks.plotting.internal.colorMap('tab10');
    for k = 1:size(bands.Bands,1)
        color = palette(k+1,:);
        limits = bands.Bands(k,:);
        baseline = interp1(metadata.XAxis,aligned,limits);
        plot(ax,limits,baseline,'--','Color',color,'LineWidth',1.5,'HandleVisibility','off');
        position = values(bands.OutputNames==bands.BandNames(k)+"_position");
        y = interp1(metadata.XAxis,aligned,position);
        plot(ax,position,y,'o','Color',color,'LineWidth',1.5,'HandleVisibility','off');
        text(ax,position,y,"  "+bands.BandNames(k),'VerticalAlignment','top');
    end
    figRegistration = patworks.plotting.plotSpectralRegistration(registration,clean, ...
        Metadata=m,Visible=options.Visible);
    metrics = struct('ReplacedChannels',nnz(sd.Replaced),'AnchorShifts',rd.Displacements,'BandValues',values);
    result = demoSupport.result(mfilename, ...
        [measuredPlot.Figure despikePlot.Figure alignedPlot.Figure figRegistration],metrics, ...
        'An isolated spike and opposite peak shifts are inspected before extracting band areas.');
    result.Features = array2table(values,'VariableNames',bands.OutputNames);
    result.Features.Properties.VariableUnits = cellstr(bands.OutputUnits);
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
