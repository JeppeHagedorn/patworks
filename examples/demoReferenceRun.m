function result = demoReferenceRun(options)
    %demoReferenceRun - Trace an online prediction back to released assays
    %   R = demoReferenceRun shows how a delayed result changes the first
    %   eligible prediction. R.Trace includes the raw scans and calibration
    %   versions in that prediction's trailing window.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.monitoring.replayReferenceRun
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Trace an online prediction back to released assays", ...
        "Compare SampleTime and AvailableTime for each assay. Which labels could the online model actually have used at each scan?");
    time = (0:0.5:12).';
    scans = table("scan-"+string((1:numel(time)).'),time,VariableNames=["ScanID","ScanTime"]);
    axis = 1000:5:1050;
    library = [exp(-((axis-1015)/9).^2);exp(-((axis-1035)/8).^2)];
    scores = [.02*time+.005*sin(time),.03*sin(.3*time)];
    reference = 1.7+.2*cos((axis-1000)/25);
    intensity = reference.*10.^(-scores*library);
    initial = table("A",1,12,1,VariableNames=["Analyte","Component","Slope","Intercept"]);
    % @demo 1
    samples = [2;5;10];
    ids = ["lab-1";"lab-2";"lab-3"];
    values = 1+20*scores(1+2*samples,1);
    assays = table(ids,repmat("A",3,1),samples,[3;7;11],values, ...
        ["calibration";"calibration";"evaluation"], ...
        VariableNames=["AssayID","Analyte","SampleTime","AvailableTime","Value","Role"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,assays(:,["AssayID","SampleTime","AvailableTime","Role"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Replay assay eligibility in time order", ...
        "A collected sample can change a prediction only once its result has been released.");
    % @demo 2
    r = patworks.monitoring.replayReferenceRun(intensity,scans,library,initial,assays, ...
        ScanAxis=axis,LibraryAxis=axis,MinAssays=2,PredictionWindow=5);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,r.Calibrations);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal the calibration update and trace", ...
        "Inspect the first prediction affected by the released assay and identify its contributing calibrations.");
    % @demo 3
    first = r.Calibrations.FirstScanRow(end);
    q = patworks.monitoring.traceRunPrediction(r,scans.ScanID(first),"A");
    % @end
    fig = demoSupport.newFigure("Reference scan and assay timing",Visible=options.Visible);
    layout = tiledlayout(fig,2,1,'TileSpacing','compact');
    ax = nexttile(layout);
    plot(ax,time,r.Predictions.RawPrediction,'DisplayName','Raw prediction'); hold(ax,'on');
    plot(ax,time,r.Predictions.Prediction,'LineWidth',1.6,'DisplayName','Trailing prediction');
    plot(ax,samples(1:2),values(1:2),'s','DisplayName','Calibration assays');
    plot(ax,samples(3),values(3),'o','DisplayName','Evaluation assay');
    xline(ax,time(first),'--','First updated prediction','HandleVisibility','off');
    ylabel(ax,'Concentration'); xlim(ax,[0 time(end)]); grid(ax,'on'); legend(ax,'Location','best');
    ax = nexttile(layout); hold(ax,'on');
    for k = 1:height(assays)
        plot(ax,[samples(k) assays.AvailableTime(k)],[k k],'-','Color',[.45 .45 .45]);
    end
    a = plot(ax,samples,1:3,'o');
    b = plot(ax,assays.AvailableTime,1:3,'s','MarkerFaceColor',[.85 .5 .12]);
    xline(ax,time(first),'--'); yticks(ax,1:3); yticklabels(ax,ids);
    ylim(ax,[.5 3.5]); xlim(ax,[0 time(end)]); xlabel(ax,'Run time (h)'); grid(ax,'on');
    legend(ax,[a b],{'Sample drawn','Result available'},'Location','best');
    metrics = struct('FirstUpdatedScan',first,'FirstUpdatedTime',time(first),'AssaysUsed',height(q.Assays));
    result = demoSupport.result(mfilename,fig,metrics, ...
        'Two released assays update the calibration at 7.5 h. The third assay is reserved for evaluation.');
    result.Replay = r; result.Trace = q;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
