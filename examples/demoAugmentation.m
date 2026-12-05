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
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Show perturbations and advancing random streams", ...
        "Inspect the original second scan. Pick one sharp peak and one flat region so you can follow what noise, broadening and a wavelength shift do to each.");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,d.Test.Clean(2,:), ...
        "Original scan before the seven perturbations","Wavelength (nm)","Intensity (a.u.)",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    methods = {patworks.augmentation.AddNoise(Scale=.015,RandomState=2300), ...
        patworks.augmentation.BaselineShift(Scale=.08,RandomState=2300), ...
        patworks.augmentation.SpectrumScale(Scale=.15,RandomState=2300), ...
        patworks.augmentation.ScatterShift(MultiplicativeScale=.08,AdditiveScale=.04,RandomState=2300), ...
        patworks.augmentation.GaussianBroadening(Sigma=10,RandomState=2300), ...
        patworks.augmentation.IndexShift(Shift=5,PaddingMode='extend',RandomState=2300), ...
        patworks.augmentation.FractionalShift(Shift=3.5,PaddingMode='extend',RandomState=2300)};
    names = ["Gaussian noise","Baseline shift","Spectrum scale","Scatter shift", ...
        "Gaussian broadening","Index shift","Fractional shift"];
    changes = zeros(1,numel(methods));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Apply each transformation to held-out spectra", ...
        "Compare the distortion panels and then check how repeated and independently seeded transformations differ.");
    f = demoSupport.newFigure('Controlled augmentation',Visible=options.Visible);
    f.Position(4) = 8;
    layout = tiledlayout(f,3,3,'TileSpacing','compact');
    displayRow = 2;
    for k=1:numel(methods)
        % @demo 2
        fitted = methods{k}.fit(d.Cal.Clean);
        augmented = fitted.transform(d.Test.Clean);
        % @end
        changes(k) = sqrt(mean((augmented-d.Test.Clean).^2,'all'));
        ax = nexttile(layout); plot(ax,d.Axis,d.Test.Clean(displayRow,:),'k--'); hold(ax,'on');
        plot(ax,d.Axis,augmented(displayRow,:));
        title(ax,names(k)); xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity');
        if k==1
            legend(ax,{'Input','Augmented'},'Location','best');
        end
    end
    %% Repeated calls advance; independently refitting an integer seed resets
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Repeat the random perturbation", ...
        "Predict which two draws will agree after a fresh fit with the same seed.");
    % @demo 3
    fitted = methods{1}.fit(d.Cal.Clean);
    first = fitted.transform(d.Test.Clean);
    second = fitted.transform(d.Test.Clean);
    restarted = methods{1}.fit(d.Cal.Clean);
    repeated = restarted.transform(d.Test.Clean);
    % @end
    ax = nexttile(layout); plot(ax,d.Axis,first(1,:)-d.Test.Clean(1,:)); hold(ax,'on');
    plot(ax,d.Axis,second(1,:)-d.Test.Clean(1,:));
    title(ax,'Successive noise draws differ'); xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Added noise');
    metrics = struct; metrics.Methods = names; metrics.PerturbationRMSE = changes;
    metrics.SeedRestartMaxError = max(abs(first-repeated),[],'all');
    metrics.SuccessiveDrawRMSE = sqrt(mean((first-second).^2,'all'));
    result = demoSupport.result(mfilename,f,metrics, ...
        'Panels show the second held-out replicate; metrics use all test rows. Broadening Sigma=10 is in feature-index units. Augmentation simulates variation. Copies of a fitted augmenter share a stream, and index/fractional shifts have different sign conventions.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
