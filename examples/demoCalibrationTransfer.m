function result = demoCalibrationTransfer(options)
    %demoCalibrationTransfer - Learn instrument transfer from paired standards
    %   RESULT = demoCalibrationTransfer maps secondary spectra toward primary
    %   spectra using DS, local PDS and a shared latent spectral space.
    %
    %   RESULT = demoCalibrationTransfer(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoResamplingMetadata,
    %       patworks.adaptation.DirectStandardization
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Learn instrument transfer from paired standards", ...
        "The curves show how the same held-out specimens differ between two simulated instruments. Is the mismatch constant across wavelengths?");
    % @demo 1
    d = demoSupport.makeSpectra();
    primary = wavelengthData(d.Axis,d.Test.Primary);
    secondary = wavelengthData(d.Axis,d.Test.Secondary);
    names = ["primary" "secondary"];
    mismatchPlot = patworks.plot.transfer(primary, secondary, Names=names, ...
        Title="Instrument difference before transfer", ...
        Subtitle=sprintf("%d held-out pairs, never used for fitting",primary.NumSamples), ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(mode,mismatchPlot.Figure);

    % Pair only calibration standards; reserve new pairs for assessment.
    metadata = struct('XSource',d.Cal.Primary);
    transfers = {patworks.adaptation.DirectStandardization(), ...
        patworks.adaptation.PiecewiseDirectStandardization( ...
            WindowLength=3,NumComponents=2,Storage='band'), ...
        patworks.adaptation.SpectralSpaceTransform(NumComponents=2)};
    transferNames = ["DS","PDS: half-window 3","Spectral space transform"];
    errors = zeros(1,3);
    figures = gobjects(1,3);
    demoSupport.reviewStep(mode,2,"Transfer new secondary-instrument spectra", ...
        "Compare DS, PDS and a spectral-space transform against the measured primary on the same pairs.");
    for k = 1:numel(transfers)
        % @demo 2
        [~,fitted] = transfers{k}.fitTransform(d.Cal.Secondary,Metadata=metadata);
        transferred = fitted.transform(d.Test.Secondary);
        errors(k) = sqrt(mean((transferred-d.Test.Primary).^2,'all'));
        % @end
        % The difference to primary before (orange) and after (blue) transfer.
        transferPlot = patworks.plot.transfer(primary, secondary, secondary.withX(transferred), ...
            Names=names, Title=transferNames(k), ...
            Subtitle=sprintf("%d held-out pairs  ·  fitted on %d calibration pairs", ...
            primary.NumSamples, size(d.Cal.Primary,1)), Visible=options.Visible);
        figures(k) = transferPlot.Figure;
    end
    metrics = struct('UncorrectedRMSE',sqrt(mean( ...
        (d.Test.Secondary-d.Test.Primary).^2,'all')));
    metrics.Methods = transferNames; metrics.TransferredRMSE = errors;
    result = demoSupport.result(mfilename,[mismatchPlot.Figure figures],metrics, ...
        'PDS WindowLength is a half-width; boundary windows shorten and the full output width is preserved. Performance depends on representative paired standards.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
