function result = demoMixtureSelectivity(options)
    %demoMixtureSelectivity - Compare mixture fractions and net analyte signal
    %   R = demoMixtureSelectivity compares direct IOT and indirect IOT
    %   on new synthetic blends with overlapping spectra. A third figure
    %   shows the score of each test blend relative to independent blanks.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.CLS, patworks.detection.fitNetAnalyteSignal,
    %       patworks.plot.predicted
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
    pure = patworks.SpectralData(library,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm", ...
        SampleID=["Analyte";"Background"]);
    inputPlot = patworks.plot.spectra(pure,ColorBy="SampleID",YLabel="Intensity (a.u.)", ...
        Title="Pure component spectra",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputPlot.Figure);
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
    blends = patworks.SpectralData(Xtest,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm", ...
        Y=[testFraction,1-testFraction],ResponseNames=["Analyte fraction","Background fraction"],Name="new blends");
    directPlot = patworks.plot.predicted(direct,blends,Names="test",Title="Direct IOT on new blends", ...
        Visible=options.Visible);
    indirectPlot = patworks.plot.predicted(indirect,blends,Names="test",Title="Indirect IOT on new blends", ...
        Visible=options.Visible);
    scores = patworks.detection.applyNetAnalyteSignal(nas,Xtest);
    % @end
    a = predict(direct,Xtest);
    b = predict(indirect,Xtest);
    nasFigure = plotSignalToError(testFraction,scores.SignalToError,options.Visible);
    metrics = struct('TestScans',numel(testFraction), ...
        'DirectRMSEPercentagePoints',100*sqrt(mean((a(:,1)-testFraction).^2)), ...
        'IndirectRMSEPercentagePoints',100*sqrt(mean((b(:,1)-testFraction).^2)), ...
        'BlankRMS',nas.BlankRMS);
    figures = [directPlot.Figure indirectPlot.Figure nasFigure inputPlot.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'The two composition models and NAS score the same generated test blends.');
    result.Predictions = table(testFraction,a(:,1),b(:,1),scores.SignalToError, ...
        'VariableNames',{'KnownFraction','DirectIOT','IndirectIOT','SignalToError'});
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function fig = plotSignalToError(fraction,signalToError,visible)
    % Net analyte signal per scan in units of the held-out blank error.
    % No patworks.plot function shows this detection score, so draw it directly.
    [fig,ax] = patworks.plotting.setupFigure(FigSize=[8.6 5.0],Visible=visible,Mode="scatter", ...
        XLabel="Known analyte (%)",YLabel="Signal / held-out blank RMS");
    hold(ax,'on');
    colors = patworks.plotting.internal.colorMap('tab10');
    scatter(ax,100*fraction,signalToError,36,colors(1,:),'o','filled');
    yline(ax,0,':','Color',[0.5 0.5 0.5]);
    [~,detail] = title(ax,"Net analyte signal per scan", ...
        sprintf("NAS · 1 background component · new blends (n = %d)",numel(fraction)));
    detail.Color = [0.38 0.38 0.38];
    detail.FontWeight = 'normal';
    ax.TitleHorizontalAlignment = 'left';
end
