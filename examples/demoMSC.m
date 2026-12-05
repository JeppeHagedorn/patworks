function result = demoMSC(options)
    %demoMSC - Compare fitted mean and median scatter references
    %   RESULT = demoMSC learns two calibration references and applies each
    %   to the same unseen spectra without refitting.
    %
    %   RESULT = demoMSC(Visible='off') hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSNV, demoEMSC
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Compare fitted mean and median scatter references", ...
        "Compare baseline height and peak amplitude in the held-out scans. What reference spectrum would you use to put them on a common scale?");
    % @demo 1
    d = demoSupport.makeSpectra();
    test = wavelengthData(d.Axis,d.Test.Scatter);
    rawPlot = patworks.plot.spectra(test.rows(1:4), Title="Held-out scans before MSC", ...
        Subtitle="First four test scans", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,rawPlot.Figure);

    demoSupport.reviewStep(mode,2,"Learn mean and median reference spectra", ...
        "Both references use calibration scans. Inspect the bands where the choice of reference changes the curve.");
    % @demo 2
    referenceMethods = ["mean" "median"];
    models = cell(1,2);
    for index = 1:2
        step = patworks.preprocessing.MSC(Method=referenceMethods(index));
        models{index} = step.fit(d.Cal.Scatter);
    end
    % @end
    references = [reshape(models{1}.ReferenceSpectrum,1,[]); reshape(models{2}.ReferenceSpectrum,1,[])];
    referencePlot = patworks.plot.spectra(wavelengthData(d.Axis,references), ColorBy=referenceMethods, ...
        YLabel="Reference absorbance", Title="Training references", ...
        Subtitle="Mean and median of the calibration scans", Visible=options.Visible);
    demoSupport.observe(mode,referencePlot.Figure);

    demoSupport.reviewStep(mode,3,"Correct one held-out scan with each reference", ...
        "Compare both corrected curves with the same original scan. The correction retains the scale of its fitted reference.");
    firstScan = zeros(3,numel(d.Axis));
    firstScan(1,:) = d.Test.Scatter(1,:);
    % @demo 3
    for index = 1:2
        corrected = models{index}.transform(d.Test.Scatter);
        firstScan(index+1,:) = corrected(1,:);
    end
    % @end
    correctedPlot = patworks.plot.spectra(wavelengthData(d.Axis,firstScan), ...
        ColorBy=["Raw" "MSC, mean reference" "MSC, median reference"], ...
        Title="One held-out scan before and after MSC", Subtitle="Held-out scan 1", Visible=options.Visible);
    norms = cellfun(@(model)norm(model.ReferenceSpectrum),models);
    result = demoSupport.result(mfilename,[rawPlot.Figure referencePlot.Figure correctedPlot.Figure], ...
        struct('ReferenceNorms',norms), ...
        'MSC retains a calibration reference; prediction data must not be used to relearn it.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
