function result = demoEMSC(options)
    %demoEMSC - Remove polynomial baseline and a known interference spectrum
    %   RESULT = demoEMSC compares fitted EMSC variants on unseen spectra.
    %
    %   RESULT = demoEMSC(Visible='off') hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoMSC, demoVSN
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Remove polynomial baseline and a known interference spectrum", ...
        "Look for a shoulder around the simulated interference band at 1235 nm. Could a smooth polynomial baseline account for a localized band?");
    % @demo 1
    d = demoSupport.makeSpectra();
    test = wavelengthData(d.Axis,d.Test.Observed);
    observedPlot = patworks.plot.spectra(test.rows(1:4), Title="Held-out observations", ...
        Subtitle="First four test scans: scatter, curved baseline and interferent", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,observedPlot.Figure);

    demoSupport.reviewStep(mode,2,"Apply three fitted EMSC recipes", ...
        "Inspect the corrected version of the same held-out spectrum under linear, quadratic, and interferent-aware correction.");
    % A known clean calibration reference isolates the interference effect.
    % The ordinary estimator default instead learns the observed training mean.
    % @demo 2
    reference = mean(d.Cal.Clean,1);
    variants = {patworks.preprocessing.EMSC(Order=1,Reference=reference), ...
        patworks.preprocessing.EMSC(Order=2,Reference=reference), ...
        patworks.preprocessing.EMSC( ...
            Order=2,Reference=reference,Interferences=d.InterferenceSpectrum)};
    % @end
    labels = ["Linear baseline" "Quadratic baseline" "Quadratic + interferent"];
    firstScan = zeros(3,numel(d.Axis));
    residualProjection = zeros(1,3);
    for index = 1:3
        % @demo 2
        [~,fitted] = variants{index}.fitTransform(d.Cal.Observed);
        corrected = fitted.transform(d.Test.Observed);
        % @end
        firstScan(index,:) = corrected(1,:);
        residualProjection(index) = norm(corrected*d.InterferenceSpectrum.');
    end
    correctedPlot = patworks.plot.spectra(wavelengthData(d.Axis,firstScan), ColorBy=labels, ...
        YLabel="Corrected absorbance", Title="Same held-out spectrum, three EMSC models", ...
        Subtitle="Held-out scan 1  ·  models fitted on calibration scans only", Visible=options.Visible);
    result = demoSupport.result(mfilename,[observedPlot.Figure correctedPlot.Figure], ...
        struct('InterferentProjectionNorm',residualProjection), ...
        'A known clean calibration reference is supplied for this controlled illustration. The default learns the observed training mean, which can contain mean interference. Projections are descriptive, not prediction scores.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
