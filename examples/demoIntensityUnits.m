function result = demoIntensityUnits(options)
    %demoIntensityUnits - Convert intensity pairs and check round trips
    %   RESULT = demoIntensityUnits shows the three supported pairs in both
    %   directions using positive fractional transmittance/reflectance data.
    %
    %   RESULT = demoIntensityUnits(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.preprocessing.IntensityConverter
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Convert intensity pairs and check round trips", ...
        "Locate a trough in the fractional reflectance spectrum. Predict where it will appear after conversion to pseudoabsorbance or Kubelka-Munk units.");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputs = {d.Cal.Clean+.1,.2+.6*exp(-d.Cal.Clean),.2+.6*exp(-d.Cal.Clean)};
    tests = {d.Test.Clean+.1,.2+.6*exp(-d.Test.Clean),.2+.6*exp(-d.Test.Clean)};
    inputFigure = demoSupport.plotInput(d.Axis,tests{2}(1,:), ...
        "Fractional reflectance before conversion","Wavelength (nm)","Reflectance (fraction)",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    original = ["absorbance","reflectance","reflectance"];
    converted = ["transmittance","kubelka_munk","pseudoabsorbance"];
    inputLabels = ["Absorbance","Reflectance","Reflectance"];
    outputLabels = ["Transmittance","Kubelka-Munk","Pseudoabsorbance"];
    errors = zeros(1,3);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare conversions and their inverse pairs", ...
        "Read the representation, units, and round-trip errors while keeping nonphysical inputs visible.");
    f = demoSupport.newFigure('Intensity units and inverse pairs',Visible=options.Visible);
    layout = tiledlayout(f,2,3,'TileSpacing','compact');
    for k=1:3
        % @demo 2
        step = patworks.preprocessing.IntensityConverter(InputUnit=original(k),OutputUnit=converted(k));
        [trainOutput,fitted] = step.fitTransform(inputs{k});
        output = fitted.transform(tests{k});
        inverse = fit(patworks.preprocessing.IntensityConverter( ...
            InputUnit=converted(k),OutputUnit=original(k)),trainOutput);
        restored = inverse.transform(output);
        errors(k) = max(abs(restored-tests{k}),[],'all');
        % @end
        ax = nexttile(layout,k); plot(ax,d.Axis,output(1,:));
        title(ax,inputLabels(k)+" to "+outputLabels(k),'Interpreter','none');
        xlabel(ax,'Wavelength (nm)'); ylabel(ax,outputLabels(k),'Interpreter','none');
        ax = nexttile(layout,k+3); plot(ax,d.Axis,tests{k}(1,:),'k', ...
            d.Axis,restored(1,:),'--');
        title(ax,'Round trip'); xlabel(ax,'Wavelength (nm)'); ylabel(ax,inputLabels(k));
        legend(ax,{'Original','Restored'},'Location','best');
    end
    metrics = struct; metrics.OutputUnits = converted; metrics.MaxRoundTripErrors = errors;
    result = demoSupport.result(mfilename,f,metrics, ...
        'Ratios are fractions, not percentages. Nonphysical inputs are warned about and may give NaN/Inf; the transformer does not silently clip them.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
