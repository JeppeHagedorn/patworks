function result = demoRNV(options)
    %demoRNV - Compare full-spectrum and lower-tail normalization
    %   RESULT = demoRNV compares SNV with two robust percentile settings
    %   on held-out spectra containing scatter and measurement noise.
    %
    %   RESULT = demoRNV(Visible="off") creates hidden figures for export.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSNV, demoMSC, patworks.preprocessing.RNV
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Compare full-spectrum and lower-tail normalization", ...
        "Inspect the low-intensity parts of the raw scans. Predict how estimating scale from the lowest quarter versus the lowest half will affect the band heights.");
    % @demo 1
    d = demoSupport.makeSpectra();
    Xcal = d.Cal.Scatter;
    test = wavelengthData(d.Axis,d.Test.Scatter);
    rawPlot = patworks.plot.spectra(test.rows(1:4), Title="Held-out scatter and noise", ...
        Subtitle="First four test scans", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,rawPlot.Figure);

    demoSupport.reviewStep(mode,2,"Reveal both normalized spectra", ...
        "Inspect spread and peak structure on the same test spectra under the selected percentiles.");
    % @demo 2
    templates = {patworks.preprocessing.SNV(), ...
        patworks.preprocessing.RNV(Percentile=25), ...
        patworks.preprocessing.RNV(Percentile=50)};
    % @end
    labels = ["SNV","RNV: percentile 25","RNV: percentile 50"];
    outputs = cell(1,3);
    fitted = cell(1,3);
    spread = zeros(1,3);
    % @demo 2
    for k = 1:3
        [~,fitted{k}] = templates{k}.fitTransform(Xcal);
        outputs{k} = fitted{k}.transform(test);
        spread(k) = median(std(outputs{k}.X,1,2));
    end
    % @end

    % Each method has its own units, so each gets its own figure.
    figures = gobjects(1,3);
    for k = 1:3
        normalizedPlot = patworks.plot.spectra(outputs{k}.rows(1:4), YLabel="Normalized units", ...
            Title=labels(k), Subtitle=sprintf("First four test scans  ·  median row SD %.3g",spread(k)), ...
            Visible=options.Visible);
        figures(k) = normalizedPlot.Figure;
    end
    metrics = struct('Methods',labels,'MedianPopulationRowSpread',spread, ...
        'RawMedianPopulationRowSpread',median(std(test.X,1,2)));
    note = "RNV estimates scale from its lower tail. Its output spread " + ...
        "need not equal one, and low-tail noise can dominate that estimate.";
    fprintf('Median held-out row spreads: SNV %.3g; RNV25 %.3g; RNV50 %.3g\n',spread);
    result = demoSupport.result(mfilename,[rawPlot.Figure figures],metrics,note);
    result.Fitted = fitted;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
