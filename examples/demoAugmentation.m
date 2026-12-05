function result = demoAugmentation(options)
    %demoAugmentation - Show perturbations and advancing random streams
    %   RESULT = demoAugmentation applies seven augmenters to held-out clean
    %   spectra after fitting their state on calibration spectra only.
    %
    %   RESULT = demoAugmentation(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSNV, patworks.augmentation.AddNoise
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Show perturbations and advancing random streams", ...
        "Inspect the original second scan. Pick one sharp peak and one flat region so you can follow what noise, broadening and a wavelength shift do to each.");
    % @demo 1
    d = demoSupport.makeSpectra();
    displayRow = 2;
    inputPlot = patworks.plot.spectra(wavelengthData(d.Axis,d.Test.Clean(displayRow,:)), ...
        Title="Original scan before the seven perturbations", Subtitle="Held-out scan 2 (clean)", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    augmenters = {patworks.augmentation.AddNoise(Scale=.015,RandomState=2300), ...
        patworks.augmentation.BaselineShift(Scale=.08,RandomState=2300), ...
        patworks.augmentation.SpectrumScale(Scale=.15,RandomState=2300), ...
        patworks.augmentation.ScatterShift(MultiplicativeScale=.08,AdditiveScale=.04,RandomState=2300), ...
        patworks.augmentation.GaussianBroadening(Sigma=10,RandomState=2300), ...
        patworks.augmentation.IndexShift(Shift=5,PaddingMode='extend',RandomState=2300), ...
        patworks.augmentation.FractionalShift(Shift=3.5,PaddingMode='extend',RandomState=2300)};
    names = ["Gaussian noise","Baseline shift","Spectrum scale","Scatter shift", ...
        "Gaussian broadening","Index shift","Fractional shift"];
    changes = zeros(1,numel(augmenters));
    demoSupport.reviewStep(mode,2,"Apply each transformation to held-out spectra", ...
        "Compare the distortion panels and then check how repeated and independently seeded transformations differ.");
    % Seven small panels of the same scan: side by side is the comparison.
    f = demoSupport.newFigure('Controlled augmentation',Visible=options.Visible);
    f.Position(4) = 8;
    layout = tiledlayout(f,3,3,'TileSpacing','compact','Padding','compact');
    for k = 1:numel(augmenters)
        % @demo 2
        fitted = augmenters{k}.fit(d.Cal.Clean);
        augmented = fitted.transform(d.Test.Clean);
        % @end
        changes(k) = sqrt(mean((augmented-d.Test.Clean).^2,'all'));
        comparison = wavelengthData(d.Axis,[d.Test.Clean(displayRow,:); augmented(displayRow,:)]);
        tile = patworks.plot.spectra(comparison, ColorBy=["Input" "Augmented"], Title=names(k), ...
            Subtitle="", Parent=nexttile(layout));
        if k > 1
            tileLegend = tile.Graphics.Legend;   % one legend serves all panels
            tileLegend.Visible = 'off';
        end
    end
    % Repeated calls advance; independently refitting an integer seed resets.
    demoSupport.observe(mode,f);

    demoSupport.reviewStep(mode,3,"Repeat the random perturbation", ...
        "Predict which two draws will agree after a fresh fit with the same seed.");
    % @demo 3
    fitted = augmenters{1}.fit(d.Cal.Clean);
    first = fitted.transform(d.Test.Clean);
    second = fitted.transform(d.Test.Clean);
    restarted = augmenters{1}.fit(d.Cal.Clean);
    repeated = restarted.transform(d.Test.Clean);
    % @end
    draws = wavelengthData(d.Axis,[first(1,:)-d.Test.Clean(1,:); second(1,:)-d.Test.Clean(1,:)]);
    patworks.plot.spectra(draws, ColorBy=["First draw" "Second draw"], YLabel="Added noise", ...
        Title="Successive noise draws differ", Subtitle="", Parent=nexttile(layout));
    metrics = struct; metrics.Methods = names; metrics.PerturbationRMSE = changes;
    metrics.SeedRestartMaxError = max(abs(first-repeated),[],'all');
    metrics.SuccessiveDrawRMSE = sqrt(mean((first-second).^2,'all'));
    result = demoSupport.result(mfilename,[inputPlot.Figure f],metrics, ...
        'Panels show the second held-out replicate; metrics use all test rows. Broadening Sigma=10 is in feature-index units. Augmentation simulates variation. Copies of a fitted augmenter share a stream, and index/fractional shifts have different sign conventions.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
