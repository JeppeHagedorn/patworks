function result = demoASCADesign(options)
    %demoASCADesign - Locate factor effects in a balanced spectral experiment
    %   R = demoASCADesign generates spectra from a replicated experiment
    %   with two materials and two temperatures. It reports how much each
    %   term explains and plots where the effects occur along the spectrum.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoExperimentalDesign, patworks.doe.asca, patworks.plot.spectra
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Locate factor effects in a balanced spectral experiment", ...
        "Each line is the mean of five replicate spectra in one material-temperature cell. Can you distinguish a main effect from an interaction by eye?");
    % @demo 1
    wavelength = 1200:2:1600;
    [material,temperature,replicate] = ndgrid([-1 1],[-1 1],1:5);
    material = material(:);
    temperature = temperature(:);
    design = table(categorical(material,[-1 1],{'A','B'}), ...
        categorical(temperature,[-1 1],{'cool','warm'}), ...
        'VariableNames',{'Material','Temperature'});
    % @end
    peak = @(center,width)exp(-.5*((wavelength-center)/width).^2);
    stream = RandStream('mt19937ar','Seed',814);
    % @demo 1
    X = .7 + .22*material*peak(1320,20) + .14*temperature*peak(1450,18) ...
        + .12*(material.*temperature)*peak(1525,14) ...
        + .015*randn(stream,numel(replicate),numel(wavelength));
    samples = design;
    samples.Cell = "Material " + string(design.Material) + ", " + string(design.Temperature);
    experiment = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Samples=samples);
    inputPlot = patworks.plot.spectra(experiment,ColorBy="Cell",Summary="mean",YLabel="Intensity (a.u.)", ...
        Title="Spectra per design cell",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal main effects and interaction", ...
        "Compare each effect spectrum with the residual variation and read its share of the total sum of squares.");
    % @demo 2
    model = patworks.doe.asca(X,design);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,model.Summary);
    % The warm material B cell has a positive contrast for each planted effect.
    % @demo 2
    row = find(material==1 & temperature==1,1);
    effectSpectra = zeros(3,numel(wavelength));
    for term = 1:3
        effectSpectra(term,:) = model.Effects(term).Matrix(row,:);
    end
    effects = patworks.SpectralData(effectSpectra,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm", ...
        SampleID=[model.Effects(1:3).Name]');
    effectPlot = patworks.plot.spectra(effects,ColorBy="SampleID",YLabel="Effect (absorbance)", ...
        Title="Effect spectra for warm material B",Subtitle="ASCA · one contrast per term",Visible=options.Visible);
    % @end
    recovered = model.GrandMean + sum(cat(3,model.Effects.Matrix),3).*model.Scale;
    metrics = struct('ReplicatesPerCell',model.ReplicatesPerCell, ...
        'FractionOfVariation',model.Summary.FractionOfTotal', ...
        'MaxReconstructionError',max(abs(X-recovered),[],'all'));
    result = demoSupport.result(mfilename,[effectPlot.Figure inputPlot.Figure],metrics, ...
        'Three planted bands separate the material, temperature and interaction effects.');
    result.Design = design;
    result.Model = model;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
