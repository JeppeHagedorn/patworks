function result = demoASCADesign(options)
    %demoASCADesign - Locate factor effects in a balanced spectral experiment
    %   R = demoASCADesign generates spectra from a replicated experiment
    %   with two materials and two temperatures. The figure shows how much
    %   each term explains and where the effects occur along the spectrum.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoExperimentalDesign, patworks.doe.asca
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Locate factor effects in a balanced spectral experiment", ...
        "The first four spectra contain one replicate of each material-temperature combination. Can you distinguish a main effect from an interaction by eye?");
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
    inputFigure = demoSupport.plotInput(wavelength,X(1:4,:), ...
        "First replicate from each of four design cells","Wavelength (nm)","Intensity (a.u.)",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal main effects and interaction", ...
        "Compare each effect spectrum with the residual variation and read its share of the total sum of squares.");
    % @demo 2
    model = patworks.doe.asca(X,design);
    % @end
    fig = demoSupport.newFigure('Factor effects in spectra',Visible=options.Visible);
    layout = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
    bars = nexttile(layout);
    patworks.plotting.internal.styleAxes(bars,Mode="bar");
    bar(bars,100*model.Summary.FractionOfTotal);
    xticks(bars,1:height(model.Summary)); xticklabels(bars,model.Summary.Name);
    ylabel(bars,'Variation (%)');
    spectra = nexttile(layout);
    patworks.plotting.internal.styleAxes(spectra,Mode="spectral");
    hold(spectra,'on');
    % The warm material B cell has a positive contrast for each planted effect.
    % @demo 2
    row = find(material==1 & temperature==1,1);
    for term = 1:3
        plot(spectra,wavelength,model.Effects(term).Matrix(row,:), ...
            'LineWidth',1.5,'DisplayName',model.Effects(term).Name);
    end
    % @end
    xlabel(spectra,'Wavelength (nm)'); ylabel(spectra,'Effect (absorbance)');
    title(spectra,'Effect spectra for warm material B');
    patworks.plotting.internal.enableInteractiveLegend(legend(spectra,'Location','best'));
    recovered = model.GrandMean + sum(cat(3,model.Effects.Matrix),3).*model.Scale;
    metrics = struct('ReplicatesPerCell',model.ReplicatesPerCell, ...
        'FractionOfVariation',model.Summary.FractionOfTotal', ...
        'MaxReconstructionError',max(abs(X-recovered),[],'all'));
    result = demoSupport.result(mfilename,fig,metrics, ...
        'Three planted bands separate the material, temperature and interaction effects.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Design = design;
    result.Model = model;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
