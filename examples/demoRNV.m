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
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare full-spectrum and lower-tail normalization", ...
        "Inspect the low-intensity parts of the raw scans. Predict how estimating scale from the lowest quarter versus the lowest half will affect the band heights.");
    % @demo 1
    d = demoSupport.makeSpectra();
    Xcal = d.Cal.Scatter;
    Xtest = d.Test.Scatter;
    % @end
    f = demoSupport.newFigure('SNV and robust lower-tail normalization', ...
        Visible=options.Visible);
    patworks.plotting.internal.lightFigure(f);
    tiles = tiledlayout(f,2,2,'TileSpacing','compact','Padding','compact');
    ax = nexttile(tiles);
    patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
    % @demo 1
    plot(ax,d.Axis,Xtest(1:4,:).');
    % @end
    title(ax,'Held-out scatter and noise');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Absorbance');
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal both normalized spectra", ...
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
        outputs{k} = fitted{k}.transform(Xtest);
        spread(k) = median(std(outputs{k},1,2));
    end
    % @end

    for k = 1:3
        ax = nexttile(tiles);
        patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
        plot(ax,d.Axis,outputs{k}(1:4,:).');
        title(ax,sprintf('%s; median spread %.3g',labels(k),spread(k)));
        xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Normalized units');
    end
    metrics = struct('Methods',labels,'MedianPopulationRowSpread',spread, ...
        'RawMedianPopulationRowSpread',median(std(Xtest,1,2)));
    note = "RNV estimates scale from its lower tail. Its output spread " + ...
        "need not equal one, and low-tail noise can dominate that estimate.";
    fprintf('Median held-out row spreads: SNV %.3g; RNV25 %.3g; RNV50 %.3g\n',spread);
    result = demoSupport.result(mfilename,f,metrics,note);
    result.Fitted = fitted;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
