function result = demoResamplingMetadata(options)
    %demoResamplingMetadata - Resample axes and route correction metadata
    %   RESULT = demoResamplingMetadata compares interpolation methods and
    %   demonstrates the four supplied metadata functions in a round trip.
    %
    %   RESULT = demoResamplingMetadata(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCalibrationTransfer,
    %       patworks.adaptation.XAxisInterpolator
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Resample axes and route correction metadata", ...
        "The markers show every sixteenth measured channel. Compare the measured and proposed output grid spacings before interpolating.");
    % @demo 1
    d = demoSupport.makeSpectra();
    grid = linspace(d.Axis(1),d.Axis(end),257);
    % @end
    methods = ["linear","cubic","pchip"];
    f = demoSupport.newFigure('Axes and metadata',Visible=options.Visible);
    layout = tiledlayout(f,1,2,'TileSpacing','compact');
    ax = nexttile(layout); hold(ax,'on');
    % @demo 1
    plot(ax,d.Axis(1:16:end),d.Test.Noisy(1,1:16:end),'ko','DisplayName','Input samples');
    % @end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,'Every sixteenth measured channel is marked');
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the resampled and reconstructed spectra", ...
        "Compare interpolation within support and check that metadata travel with the intended observations.");
    for k=1:numel(methods)
        % @demo 2
        step = patworks.adaptation.XAxisInterpolator(CommonXAxis=grid,Method=methods(k));
        fitted = step.fit(d.Cal.Noisy);
        resampled = fitted.transform(d.Test.Noisy,Metadata=struct('XAxis',d.Axis));
        plot(ax,grid,resampled(1,:),'DisplayName',methods(k));
        % @end
    end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,'Common output grid');
    legend(ax,'show','Location','best');
    %% Each fitted callable receives the metadata for its current batch
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Follow the metadata through a round trip", ...
        "Check whether applying and reversing the factor and offset recovers the original intensity at every wavelength.");
    functions = ["scaleByFactor","addOffset","subtractReference","divideByReference"];
    fields = ["factor","offset","reference","reference"];
    values = [1.1 .1 .1 1.1];
    calibration = d.Cal.Clean; restored = d.Test.Clean;
    % @demo 3
    for k=1:numel(functions)
        metadata = struct(); metadata.(fields(k)) = values(k);
        step = patworks.adaptation.MetadataFunctionTransformer( ...
            Func=functions(k),Metadata=fields(k));
        [calibration,fitted] = step.fitTransform(calibration,Metadata=metadata);
        restored = fitted.transform(restored,Metadata=metadata);
    end
    % @end
    ax = nexttile(layout); plot(ax,d.Axis,d.Test.Clean(1,:),'k', ...
        d.Axis,restored(1,:),'--');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,'Four metadata functions: round trip');
    legend(ax,{'Original','Restored'},'Location','best');
    metrics = struct('InputVariables',numel(d.Axis),'OutputVariables',numel(grid), ...
        'MetadataRoundTripMaxError',max(abs(restored-d.Test.Clean),[],'all'));
    result = demoSupport.result(mfilename,f,metrics, ...
        'Interpolation defaults to NaN outside the measured domain; this grid stays inside it. Output axes change. Row-aligned metadata must be sliced with rows during validation.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
