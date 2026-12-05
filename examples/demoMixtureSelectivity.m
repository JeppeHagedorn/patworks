function result = demoMixtureSelectivity(options)
    %demoMixtureSelectivity - Compare mixture fractions and net analyte signal
    %   R = demoMixtureSelectivity compares direct IOT and indirect IOT
    %   on new synthetic blends with overlapping spectra. A second panel
    %   shows the score of each test blend relative to independent blanks.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.CLS, patworks.detection.fitNetAnalyteSignal
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare mixture fractions and net analyte signal", ...
        "The analyte and background spectra overlap. Which regions might carry enough independent analyte signal to identify a small fraction?");
    % @demo 1
    wavelength = 1100:5:1500;
    peak = @(center,width) exp(-0.5*((wavelength-center)/width).^2);
    library = [0.4+peak(1280,45)+0.18*peak(1410,18); 0.4+peak(1300,48)];
    spectrum = @(fraction) [fraction,1-fraction]*library;
    % @end
    stream = RandStream('mt19937ar','Seed',236);
    noisy = @(fraction) spectrum(fraction)+0.012*randn(stream,numel(fraction),numel(wavelength));
    % @demo 1
    trainFraction = repelem([0.05;0.15;0.35;0.60;0.85],3);
    testFraction = repelem([0;0.025;0.10;0.25;0.50;0.75],4);
    Xtrain = noisy(trainFraction);
    Xtest = noisy(testFraction);
    inputFigure = demoSupport.plotInput(wavelength,library, ...
        "Pure component spectra before mixture fitting","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Analyte","Background"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit the mixture and selectivity models", ...
        "Pure spectra support direct CLS. Designed mixtures support an indirect library.");
    % @demo 2
    direct = fit(patworks.regression.CLS(Algorithm="iot",PureSpectra=library),library);
    indirect = fit(patworks.regression.CLS(Algorithm="iot"), ...
        Xtrain,[trainFraction,1-trainFraction]);
    % @end
    % The mean placebo direction is estimated on one set of blanks.
    % A second independently generated set fixes the error scale.
    % @demo 2
    nas = patworks.detection.fitNetAnalyteSignal(library(1,:),noisy(zeros(12,1)), ...
        NumBackgroundComponents=1,EvaluationBlanks=noisy(zeros(20,1)));
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(numel(trainFraction),size(library,1),VariableNames=["CalibrationMixtures","PureComponents"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal fraction recovery and low-level scores", ...
        "Compare direct and indirect CLS on new blends and interpret NAS relative to independent blank error.");
    % @demo 3
    a = predict(direct,Xtest);
    b = predict(indirect,Xtest);
    scores = patworks.detection.applyNetAnalyteSignal(nas,Xtest);
    % @end
    fig = demoSupport.newFigure("Mixture composition and selectivity",Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact');
    ax = nexttile(layout);
    plot(ax,100*testFraction,100*a(:,1),'o','DisplayName','Direct IOT');
    hold(ax,'on');
    plot(ax,100*testFraction,100*b(:,1),'+','DisplayName','Indirect IOT');
    plot(ax,[0 75],[0 75],'--','Color',[.35 .35 .35],'HandleVisibility','off');
    xlabel(ax,'Known analyte (%)'); ylabel(ax,'Estimated analyte (%)');
    title(ax,'Held-out mixtures'); grid(ax,'on'); legend(ax,'Location','best');
    ax = nexttile(layout);
    plot(ax,100*testFraction,scores.SignalToError,'o'); yline(ax,0,':');
    xlabel(ax,'Known analyte (%)'); ylabel(ax,'Signal / held-out blank RMS');
    title(ax,'Net analyte signal per scan'); grid(ax,'on');
    metrics = struct('TestScans',numel(testFraction), ...
        'DirectRMSEPercentagePoints',100*sqrt(mean((a(:,1)-testFraction).^2)), ...
        'IndirectRMSEPercentagePoints',100*sqrt(mean((b(:,1)-testFraction).^2)), ...
        'BlankRMS',nas.BlankRMS);
    result = demoSupport.result(mfilename,fig,metrics, ...
        'The two composition models and NAS score the same generated test blends.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Predictions = table(testFraction,a(:,1),b(:,1),scores.SignalToError, ...
        'VariableNames',{'KnownFraction','DirectIOT','IndirectIOT','SignalToError'});
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
