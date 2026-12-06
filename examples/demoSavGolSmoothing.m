function result = demoSavGolSmoothing(options)
    %demoSavGolSmoothing - Compare smoothing windows and peak preservation
    %   RESULT = demoSavGolSmoothing compares two windows with clean truth.
    %
    %   RESULT = demoSavGolSmoothing(Visible='off') hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSavGolDerivative, demoWhittaker
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Compare smoothing windows and peak preservation", ...
        "Zoom in on the narrow band near 1530 nm. Compare the noisy apex and shoulders with the clean trace before choosing a smoothing window.");
    % @demo 1
    d = demoSupport.makeSpectra();
    band = [1470 1590];
    scan = wavelengthData(d.Axis,[d.Test.Noisy(1,:); d.Test.Clean(1,:)]);
    inputPlot = patworks.plot.spectra(scan.window(band(1),band(2)), ColorBy=["Observed" "Clean truth"], ...
        Title="Narrow band before smoothing", Subtitle="Held-out scan 1 and its simulated clean spectrum", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    demoSupport.reviewStep(mode,2,"Smooth the narrow band with seven channels", ...
        "At 1530 nm, compare the smoothed apex and shoulders with the clean reference. Look for residual high-frequency noise.");
    windows = [7 21];
    errors = zeros(1,2);
    figures = gobjects(1,2);
    for index = 1:2
        if index==2
            demoSupport.observe(mode,figures(1));
            demoSupport.reviewStep(mode,3,"Widen the window to 21 channels", ...
                "Compare the same peak with the seven-channel result. What happened to the noise, height and width?");
        end
        % @demo 2 3
        step = patworks.preprocessing.SavGol( ...
            Window=windows(index),PolyOrder=2,Dimension=2,PaddingMode='interp');
        [~,fitted] = step.fitTransform(d.Cal.Noisy);
        corrected = fitted.transform(d.Test.Noisy);
        errors(index) = sqrt(mean((corrected-d.Test.Clean).^2,'all'));
        % @end
        % Same scan, same zoom: observed, clean truth and the smoothed curve.
        comparison = wavelengthData(d.Axis,[d.Test.Noisy(1,:); d.Test.Clean(1,:); corrected(1,:)]);
        smoothedPlot = patworks.plot.spectra(comparison.window(band(1),band(2)), ...
            ColorBy=["Observed" "Clean truth" "Smoothed"], ...
            Title=sprintf("Savitzky-Golay window %d, degree 2",windows(index)), ...
            Subtitle=sprintf("Held-out scan 1  ·  RMSE to clean truth over all test scans %.3g",errors(index)), ...
            Visible=options.Visible);
        figures(index) = smoothedPlot.Figure;
    end
    metrics = struct('WindowLengths',windows,'HeldOutRMSE',errors, ...
        'UnsmoothedRMSE',sqrt(mean((d.Test.Noisy-d.Test.Clean).^2,'all')));
    result = demoSupport.result(mfilename,[inputPlot.Figure figures],metrics, ...
        'A larger window reduces noise but can distort narrow peaks; settings depend on the spectral grid.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
