function result = demoWhittaker(options)
    %demoWhittaker - Inspect the smoothing penalty and peak distortion
    %   RESULT = demoWhittaker compares three penalties on held-out spectra.
    %
    %   RESULT = demoWhittaker(Visible='off') hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSavGolSmoothing
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Inspect the smoothing penalty and peak distortion", ...
        "Inspect the narrow band near 1530 nm and the noise on either side. How much smoothing can it tolerate before the apex moves or flattens?");
    % @demo 1
    d = demoSupport.makeSpectra();
    scan = wavelengthData(d.Axis,[d.Test.Noisy(1,:); d.Test.Clean(1,:)]);
    inputPlot = patworks.plot.spectra(scan, ColorBy=["Observed" "Clean truth"], ...
        Title="Observed spectrum and clean truth", Subtitle="Held-out scan 1", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    demoSupport.reviewStep(mode,2,"Compare penalties on a held-out spectrum", ...
        "Inspect how stronger smoothing reduces noise and changes the narrow band.");
    lambdas = [1e2 1e4 1e6];
    errors = zeros(size(lambdas));
    curves = zeros(numel(lambdas)+1,numel(d.Axis));
    curves(1,:) = d.Test.Clean(1,:);
    labels = ["Clean truth" "Lambda = "+string(lambdas)];
    for index = 1:3
        % @demo 2
        step = patworks.preprocessing.WhittakerFilter(Lambda=lambdas(index));
        [~,fitted] = step.fitTransform(d.Cal.Noisy);
        corrected = fitted.transform(d.Test.Noisy);
        errors(index) = sqrt(mean((corrected-d.Test.Clean).^2,'all'));
        % @end
        curves(index+1,:) = corrected(1,:);
    end
    smoothedPlot = patworks.plot.spectra(wavelengthData(d.Axis,curves), ColorBy=labels, ...
        YLabel="Smoothed absorbance", Title="Whittaker smoothing on a fixed spectral grid", ...
        Subtitle="Held-out scan 1  ·  RMSE to clean truth over all test scans: "+strjoin(compose("%.3g",errors),", "), ...
        Visible=options.Visible);
    result = demoSupport.result(mfilename,[inputPlot.Figure smoothedPlot.Figure], ...
        struct('Lambda',lambdas,'HeldOutRMSE',errors), ...
        'The best illustrative penalty here is not a universal choice; variable spacing and peak widths matter.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
