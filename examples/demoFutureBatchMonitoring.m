function result=demoFutureBatchMonitoring(options)
    %demoFutureBatchMonitoring - Compare future batches with fitted geometry
    %   RESULT = demoFutureBatchMonitoring illustrates reference-only PCA,
    %   per-feature distribution shifts and held-out batch diagnostics.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.monitoring.BatchMonitor
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})}=demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare future batches with fitted geometry", ...
        "Compare the reference and three incoming batch means. Is the offset spread across wavelengths or confined to the region near 1510 nm?");
    stream=RandStream('mt19937ar','Seed',513);
    % @demo 1
    axis=linspace(1000,2400,768);
    peaks=[exp(-((axis-1250)/65).^2);exp(-((axis-1840)/85).^2)];
    reference=randn(stream,64,2)*peaks+.01*randn(stream,64,numel(axis));
    metadata=struct('XAxis',axis,'XAxisUnits',"nm");
    % @end
    batches=cell(3,1); reports=cell(3,1);
    for index=1:3
        batches{index}=randn(stream,24,2)*peaks+.01*randn(stream,24,numel(axis));
    end
    % @demo 1
    batches{2}=batches{2}+.025;
    batches{3}=batches{3}+.13*exp(-((axis-1510)/32).^2);
    inputFigure = demoSupport.plotInput(axis,[mean(reference,1);mean(batches{1},1);mean(batches{2},1);mean(batches{3},1)], ...
        "Reference and future batch means before monitoring","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Reference","Nominal","Offset","New band"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the batch-level evidence", ...
        "Inspect which diagnostic responds to the shift and which features carry the change.");
    % @demo 2
    monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=3,NumBins=8), ...
        reference,Metadata=metadata);
    before=monitor.ReferenceMean;
    for index=1:3, reports{index}=monitor.compare(batches{index},Metadata=metadata); end
    % @end
    colors=patworks.plotting.internal.colorMap('tab10');
    fig=demoSupport.newFigure('Monitoring future batches against calibration',Visible=options.Visible);
    fig.Position(3:4)=[12 8]; layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    names=["Nominal future batch","Offset batch","New localized interference"];
    ax=nexttile(layout); hold(ax,'on');
    scatter(ax,monitor.CalibrationT2,monitor.CalibrationQ,18,colors(8,:),'filled',DisplayName='Calibration');
    for index=1:3
        scatter(ax,reports{index}.T2,reports{index}.Q,26,colors(index,:),'filled',DisplayName=names(index));
    end
    xline(ax,monitor.T2Threshold,'--',HandleVisibility='off');
    yline(ax,monitor.QThreshold,'--',HandleVisibility='off');
    xlabel(ax,'T2 in standardized PCA space'); ylabel(ax,'Q residual distance');
    title(ax,'Calibration thresholds are reused for each batch'); legend(ax,Location='northwest',FontSize=8);
    ax=nexttile(layout); hold(ax,'on');
    for index=1:3, plot(ax,axis,mean(batches{index},1),Color=colors(index,:),DisplayName=names(index)); end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Mean intensity (a.u.)'); title(ax,'Independent batch means');
    ax=nexttile(layout); hold(ax,'on');
    for index=1:3, plot(ax,axis,reports{index}.PSI,Color=colors(index,:)); end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Smoothed PSI'); title(ax,'Fixed reference histogram bins');
    ax=nexttile(layout); hold(ax,'on');
    for index=1:3, plot(ax,axis,reports{index}.StandardizedMeanShift,Color=colors(index,:)); end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Mean difference / calibration SD');
    title(ax,'Descriptive shifts, not significance tests');
    metrics=struct('ReferenceSamples',64,'SamplesPerFutureBatch',24, ...
        'Variables',numel(axis),'BatchNames',names, ...
        'QExceedanceFraction',cellfun(@(r) mean(r.QExceeded),reports), ...
        'MeanPSI',cellfun(@(r) mean(r.PSI),reports), ...
        'MaximumStandardizedMeanShift',cellfun(@(r) max(abs(r.StandardizedMeanShift)),reports), ...
        'ReferenceMeanChanged',max(abs(monitor.ReferenceMean-before)));
    result=demoSupport.result(mfilename,fig,metrics, ...
        ['All spectra are generated independently. PCA geometry, standardization, bins and thresholds ' ...
        'use calibration only and are never updated with future rows. The offset and localized-peak ' ...
        'batches illustrate different shifts. Q/T2 thresholds are empirical calibration quantiles; ' ...
        'PSI and mean-shift flags are descriptive, with no future false-alarm or causal guarantee.']);
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
