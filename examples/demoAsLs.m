function result = demoAsLs(options)
    %demoAsLs - Show the asymmetry control in baseline correction
    %   RESULT = demoAsLs compares two asymmetric least-squares penalties
    %   with fixed regularization on a known synthetic baseline.
    %
    %   RESULT = demoAsLs(Visible="off") creates hidden figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoAirPls, demoArPls, patworks.preprocessing.AsLS
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Show the asymmetry control in baseline correction", ...
        "Follow the baseline on each side of the central band. What would happen if the fitter gave points above the baseline more weight?");
    % @demo 1
    d = demoSupport.makeSpectra();
    scan = wavelengthData(d.Axis,[d.Test.Baseline(1,:); d.Test.Clean(1,:)]);
    inputPlot = patworks.plot.spectra(scan, ColorBy=["Observed" "Clean truth"], ...
        Title="Held-out spectrum with a curved baseline", ...
        Subtitle="Held-out scan 1 and its simulated clean spectrum", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    demoSupport.reviewStep(mode,2,"Change the positive-residual weight", ...
        "Inspect how the asymmetry setting changes both the estimated background and peak retention.");
    % @demo 2
    penalties = [0.001 0.05];
    % @end
    labels = ["Asymmetry 0.001" "Asymmetry 0.05"];
    outputs = cell(1,2);
    fitted = cell(1,2);
    errors = zeros(1,2);
    % @demo 2
    for k = 1:2
        template = patworks.preprocessing.AsLS(Lambda=1e4, ...
            Asymmetry=penalties(k),MaxIterations=40,MaxIterationsAfterWarmStart=20);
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
        Subtitle="Held-out scan 1  ·  AsLS fitted on calibration scans", Visible=options.Visible);
    demoSupport.observe(mode,baselinePlot.Figure);

    demoSupport.reviewStep(mode,3,"Subtract the fitted background", ...
        "Inspect the narrow peak and its shoulders. Which setting best preserves the known peak shape?");
    % @demo 3
    corrected = [d.Test.Clean(1,:); outputs{1}(1,:); outputs{2}(1,:)];
    correctedPlot = patworks.plot.spectra(wavelengthData(d.Axis,corrected), ...
        ColorBy=["Clean truth" labels], Title="Peak retention", ...
        Subtitle=sprintf("Held-out scan 1  ·  RMSE to clean truth over all test scans %.3g and %.3g",errors), ...
        Visible=options.Visible);
    % @end
    metrics = struct('Asymmetry',penalties,'Lambda',1e4,'HeldOutRMSE',errors);
    note = "Asymmetry changes the relative influence of positive and " + ...
        "negative residuals. A flatter result can remove true broad peaks.";
    fprintf('AsLs held-out RMSE: %.4g and %.4g absorbance units\n',errors);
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
