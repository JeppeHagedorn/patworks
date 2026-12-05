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
    batchNames=["Reference","Nominal","Offset","New band"];
    batchOf=repelem(batchNames,[64 24 24 24]).';
    allSpectra=patworks.SpectralData([reference;batches{1};batches{2};batches{3}],Axis=axis, ...
        AxisName="Wavelength",AxisUnits="nm",Samples=table(batchOf,'VariableNames',{'Batch'}),Name="generated");
    meansPlot=patworks.plot.spectra(allSpectra,ColorBy="Batch",Summary="mean",YLabel="Intensity (a.u.)", ...
        Title="Reference and future batch means before monitoring",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,meansPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the batch-level evidence", ...
        "Inspect which diagnostic responds to the shift and which features carry the change.");
    % @demo 2
    monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=3,NumBins=8), ...
        reference,Metadata=metadata);
    before=monitor.ReferenceMean;
    for index=1:3, reports{index}=monitor.compare(batches{index},Metadata=metadata); end
    % @end
    names=["Nominal future batch","Offset batch","New localized interference"];
    mapFigure=monitorMap(monitor,reports,names,options.Visible);
    % Per-wavelength drift statistics, drawn as one curve per batch along the axis.
    psi=[reports{1}.PSI(:).';reports{2}.PSI(:).';reports{3}.PSI(:).'];
    psiPlot=patworks.plot.spectra(allSpectra.rows(1:3).withX(psi),ColorBy=names(:),YLabel="Smoothed PSI", ...
        Title="Population stability against fixed reference bins",Visible=options.Visible);
    shifts=[reports{1}.StandardizedMeanShift(:).';reports{2}.StandardizedMeanShift(:).'; ...
        reports{3}.StandardizedMeanShift(:).'];
    shiftPlot=patworks.plot.spectra(allSpectra.rows(1:3).withX(shifts),ColorBy=names(:), ...
        YLabel="Mean difference / calibration SD", ...
        Title="Descriptive mean shifts, not significance tests",Visible=options.Visible);
    metrics=struct('ReferenceSamples',64,'SamplesPerFutureBatch',24, ...
        'Variables',numel(axis),'BatchNames',names, ...
        'QExceedanceFraction',cellfun(@(r) mean(r.QExceeded),reports), ...
        'MeanPSI',cellfun(@(r) mean(r.PSI),reports), ...
        'MaximumStandardizedMeanShift',cellfun(@(r) max(abs(r.StandardizedMeanShift)),reports), ...
        'ReferenceMeanChanged',max(abs(monitor.ReferenceMean-before)));
    result=demoSupport.result(mfilename,[meansPlot.Figure,mapFigure,psiPlot.Figure,shiftPlot.Figure],metrics, ...
        ['All spectra are generated independently. PCA geometry, standardization, bins and thresholds ' ...
        'use calibration only and are never updated with future rows. The offset and localized-peak ' ...
        'batches illustrate different shifts. Q/T2 thresholds are empirical calibration quantiles; ' ...
        'PSI and mean-shift flags are descriptive, with no future false-alarm or causal guarantee.']);
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function fig=monitorMap(monitor,reports,names,visible)
    % T² against Q of every batch with the calibration thresholds. BatchMonitor
    % is not a PCA/PLS estimator that patworks.plot.outlierMap accepts, so
    % this map is drawn directly in the house style.
    [fig,ax]=patworks.plotting.setupFigure(FigSize=[6.4 6.0],Visible=visible,Mode="scatter");
    hold(ax,'on');
    tab10=patworks.plotting.internal.colorMap('tab10');
    coral=patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    scatter(ax,monitor.CalibrationT2,monitor.CalibrationQ,18,[0.6 0.6 0.6],'filled',DisplayName='Calibration');
    for index=1:3
        scatter(ax,reports{index}.T2,reports{index}.Q,30,tab10(index,:),'filled',DisplayName=names(index));
    end
    xline(ax,monitor.T2Threshold,'--',Color=coral,LineWidth=1.2,HandleVisibility='off');
    yline(ax,monitor.QThreshold,'--',Color=coral,LineWidth=1.2,HandleVisibility='off');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,Location='northwest'));
    patworks.plot.internal.finish(ax,"Calibration thresholds reused for each batch", ...
        "BatchMonitor  ·  3 PC  ·  64 reference spectra","T² (standardized PCA space)","Q residual");
end
