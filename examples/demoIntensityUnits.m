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
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Convert intensity pairs and check round trips", ...
        "Locate a trough in the fractional reflectance spectrum. Predict where it will appear after conversion to pseudoabsorbance or Kubelka-Munk units.");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputs = {d.Cal.Clean+.1,.2+.6*exp(-d.Cal.Clean),.2+.6*exp(-d.Cal.Clean)};
    tests = {d.Test.Clean+.1,.2+.6*exp(-d.Test.Clean),.2+.6*exp(-d.Test.Clean)};
    inputPlot = patworks.plot.spectra(wavelengthData(d.Axis,tests{2}(1,:)), ...
        YLabel="Reflectance (fraction)", Title="Fractional reflectance before conversion", ...
        Subtitle="Held-out scan 1", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    original = ["absorbance","reflectance","reflectance"];
    converted = ["transmittance","kubelka_munk","pseudoabsorbance"];
    inputLabels = ["Absorbance","Reflectance","Reflectance"];
    outputLabels = ["Transmittance","Kubelka-Munk","Pseudoabsorbance"];
    errors = zeros(1,3);
    figures = gobjects(1,3);
    demoSupport.reviewStep(mode,2,"Compare conversions and their inverse pairs", ...
        "Read the representation, units, and round-trip errors while keeping nonphysical inputs visible.");
    for k = 1:3
        % @demo 2
        step = patworks.preprocessing.IntensityConverter(InputUnit=original(k),OutputUnit=converted(k));
        [trainOutput,fitted] = step.fitTransform(inputs{k});
        output = fitted.transform(tests{k});
        inverse = fit(patworks.preprocessing.IntensityConverter( ...
            InputUnit=converted(k),OutputUnit=original(k)),trainOutput);
        restored = inverse.transform(output);
        errors(k) = max(abs(restored-tests{k}),[],'all');
        % @end
        % The round trip is checked numerically; the figure shows the converted scan.
        conversionPlot = patworks.plot.spectra(wavelengthData(d.Axis,output(1,:)), YLabel=outputLabels(k), ...
            Title=inputLabels(k)+" to "+outputLabels(k), ...
            Subtitle=sprintf("Held-out scan 1  ·  largest round-trip error over all test scans %.2g",errors(k)), ...
            Visible=options.Visible);
        figures(k) = conversionPlot.Figure;
    end
    metrics = struct; metrics.OutputUnits = converted; metrics.MaxRoundTripErrors = errors;
    result = demoSupport.result(mfilename,[inputPlot.Figure figures],metrics, ...
        'Ratios are fractions, not percentages. Nonphysical inputs are warned about and may give NaN/Inf; the transformer does not silently clip them.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
