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
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Inspect spikes, anchor shifts and band features", ...
        "Locate the isolated spike at 1040 nm and the two broad peaks around 1030 and 1070 nm. Which features need despiking and which need alignment?");
    x = 1000:.25:1100;
    m = struct('XAxis',x,'XAxisUnits',"nm",'FeatureUnits',"AU");
    % @demo 1
    peak = @(center,width)exp(-((x-center)/width).^2);
    reference = .1+.0003*(x-1000)+peak(1030,2.7)+.7*peak(1070,3.1);
    calibration = [.99*reference;reference;1.01*reference];
    sample = .1+.0003*(x-1000)+peak(1031.2,2.7)+.7*peak(1068.9,3.1);
    sample(x==1040) = sample(x==1040)+.6;
    % @end

    fig = demoSupport.newFigure("Spike removal and extracted bands",Visible=options.Visible);
    layout = tiledlayout(fig,2,1,'TileSpacing','compact');
    ax = nexttile(layout);
    % @demo 1
    plot(ax,x,sample,'DisplayName','Measured');
    % @end
    hold(ax,'on');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity (AU)'); title(ax,'Measured spectrum before despiking');
    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Find and replace the isolated spike", ...
        "Will the Hampel filter also move either of the two bands? Inspect the marked channel before registering the spectrum.");
    % @demo 2
    spikes = fit(patworks.preprocessing.HampelFilter(Window=7,MinDeviation=.08),calibration);
    [clean,sd] = spikes.despike(sample);
    plot(ax,x,clean,'DisplayName','Corrected');
    plot(ax,x(sd.Replaced),sample(sd.Replaced),'o','DisplayName','Replaced channel');
    % @end
    ylabel(ax,'Intensity (AU)');
    title(ax,'Spike decisions on the held-out spectrum');
    legend(ax,'show');
    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Register both anchors and extract the bands", ...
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

    ax = nexttile(layout);
    plot(ax,metadata.XAxis,aligned,'Color',[.35 .35 .35]);
    hold(ax,'on');
    for k = 1:size(bands.Bands,1)
        limits = bands.Bands(k,:);
        baseline = interp1(metadata.XAxis,aligned,limits);
        plot(ax,limits,baseline,'--','LineWidth',1.5);
        position = values(bands.OutputNames==bands.BandNames(k)+"_position");
        y = interp1(metadata.XAxis,aligned,position);
        text(ax,position,y,"  "+bands.BandNames(k),'VerticalAlignment','top');
        plot(ax,position,y,'o');
    end
    xlabel(ax,'Wavelength (nm)');
    ylabel(ax,'Intensity (AU)');
    title(ax,'Aligned spectrum with band baselines and peak positions');
    figRegistration = patworks.plotting.plotSpectralRegistration(registration,clean, ...
        Metadata=m,Visible=options.Visible);
    metrics = struct('ReplacedChannels',nnz(sd.Replaced),'AnchorShifts',rd.Displacements,'BandValues',values);
    result = demoSupport.result(mfilename,[fig figRegistration],metrics, ...
        'An isolated spike and opposite peak shifts are inspected before extracting band areas.');
    result.Features = array2table(values,'VariableNames',bands.OutputNames);
    result.Features.Properties.VariableUnits = cellstr(bands.OutputUnits);
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
