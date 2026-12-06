function result = demoAirPls(options)
    %demoAirPls - Remove a known curved baseline with adaptive weights
    %   RESULT = demoAirPls compares two regularization settings after
    %   fitting warm-start weights using calibration spectra only.
    %
    %   RESULT = demoAirPls(Visible="off") creates hidden figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoAsLs, demoArPls, patworks.preprocessing.AirPLS
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Remove a known curved baseline with adaptive weights", ...
        "Compare the valleys between the three bands with the simulated clean spectrum. Where should a smooth background pass underneath the peaks?");
    % @demo 1
    d = demoSupport.makeSpectra();
    scan = wavelengthData(d.Axis,[d.Test.Baseline(1,:); d.Test.Clean(1,:)]);
    inputPlot = patworks.plot.spectra(scan, ColorBy=["Observed" "Clean truth"], ...
        Title="Held-out spectrum with a curved baseline", ...
        Subtitle="Held-out scan 1 and its simulated clean spectrum", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    demoSupport.reviewStep(mode,2,"Compare two baseline penalties", ...
        "Inspect the baseline and the corrected spectrum separately. A flexible baseline can absorb part of a peak.");
    % @demo 2
    lambdas = [1e3 1e5];
    % @end
    labels = ["Lambda 1e3" "Lambda 1e5"];
    outputs = cell(1,2);
    fitted = cell(1,2);
    errors = zeros(1,2);
    % @demo 2
    for k = 1:2
        template = patworks.preprocessing.AirPLS(Lambda=lambdas(k), ...
            MaxIterations=40,MaxIterationsAfterWarmStart=20);
        [~,fitted{k}] = template.fitTransform(d.Cal.Baseline);
        outputs{k} = fitted{k}.transform(d.Test.Baseline);
        errors(k) = sqrt(mean((outputs{k}-d.Test.Clean).^2,'all'));
    end
    % @end

    % The estimated baseline is what the correction subtracted.
    baselines = [d.Test.BaselineTerm(1,:); ...
        d.Test.Baseline(1,:)-outputs{1}(1,:); ...
        d.Test.Baseline(1,:)-outputs{2}(1,:)];
    baselinePlot = patworks.plot.spectra(wavelengthData(d.Axis,baselines), ...
        ColorBy=["Known baseline" labels], YLabel="Baseline absorbance", Title="Baseline estimate", ...
        Subtitle="Held-out scan 1  ·  AirPLS fitted on calibration scans", Visible=options.Visible);
    demoSupport.observe(mode,baselinePlot.Figure);

    demoSupport.reviewStep(mode,3,"Subtract the fitted background", ...
        "Inspect the narrow peak and its shoulders. Which setting best preserves the known peak shape?");
    % @demo 3
    corrected = [d.Test.Clean(1,:); outputs{1}(1,:); outputs{2}(1,:)];
    correctedPlot = patworks.plot.spectra(wavelengthData(d.Axis,corrected), ...
        ColorBy=["Clean truth" labels], Title="Corrected held-out spectrum", ...
        Subtitle=sprintf("Held-out scan 1  ·  RMSE to clean truth over all test scans %.3g and %.3g",errors), ...
        Visible=options.Visible);
    % @end
    metrics = struct('Lambda',lambdas,'HeldOutRMSE',errors, ...
        'RawRMSE',sqrt(mean((d.Test.Baseline-d.Test.Clean).^2,'all')));
    note = "AirPls learns warm-start weights from the first calibration " + ...
        "spectrum. Lambda values illustrate this grid, not universal settings.";
    fprintf('AirPls held-out RMSE: %.4g and %.4g absorbance units\n',errors);
    result = demoSupport.result(mfilename, ...
        [inputPlot.Figure baselinePlot.Figure correctedPlot.Figure],metrics,note);
    result.Fitted = fitted;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
