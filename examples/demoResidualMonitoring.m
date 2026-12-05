function result = demoResidualMonitoring(options)
    %demoResidualMonitoring - Track persistent bias in a check material
    %   R = demoResidualMonitoring fits a chart to independent baseline
    %   residuals and follows fresh chronological checks. A generated
    %   shift starts at observation 31. R.Series holds the chart outputs.
    %   The figure stacks an individuals (Shewhart) chart, the EWMA and the
    %   CUSUM alarms of the 100 baseline and 60 fresh residuals.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.monitoring.ResidualControlChart, patworks.plot.trajectory,
    %       demoFutureBatchMonitoring
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Track persistent bias in a check material", ...
        "Look at the future residuals in acquisition order. How precisely can you locate a persistent change by eye before plotting EWMA and CUSUM?");
    % @demo 1
    stream=RandStream('mt19937ar','Seed',312);
    reference=.21*randn(stream,100,1);
    fresh=.21*randn(stream,60,1);
    fresh(31:end)=fresh(31:end)+.25;
    inputFigure = demoSupport.plotInput(1:numel(fresh),fresh.', ...
        "Future check-material residuals in acquisition order","Check number","Prediction minus assay",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the control-chart signals", ...
        "Compare how single points, EWMA and CUSUM respond after the deliberately introduced bias.");
    % @demo 2
    chart=patworks.monitoring.ResidualControlChart().fit(reference,Target=0);
    series=chart.update(fresh);
    % The plots fit the same chart on the 100 baseline rows and run it on all 160.
    residuals=[reference;fresh];
    baseline=1:numel(reference);
    note="Rows 1-100 baseline · rows 101-160 fresh checks · shift from row 131";
    fig=demoSupport.newFigure('Residual control charts',Visible=options.Visible);
    fig.Position(4)=8;
    layout=tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
    patworks.plot.trajectory(residuals,Chart="shewhart",ChartReference=baseline,Target=0, ...
        YLabel="Prediction minus assay",Subtitle=note,Title="Individuals chart",Parent=nexttile(layout));
    patworks.plot.trajectory(residuals,Chart="ewma",ChartReference=baseline,Target=0, ...
        YLabel="Prediction minus assay",Subtitle=note,Title="EWMA",Parent=nexttile(layout));
    patworks.plot.trajectory(residuals,Chart="cusum",ChartReference=baseline,Target=0, ...
        YLabel="Prediction minus assay",Subtitle=note,Title="CUSUM alarms",Parent=nexttile(layout));
    % @end
    metrics=struct('MonitoringRows',numel(fresh),'PlantedShiftStart',31, ...
        'EWMAAlarmRows',find(series.EWMAAlarm)','CUSUMAlarmRows',find(series.CUSUMAlarm)');
    result=demoSupport.result(mfilename,fig,metrics, ...
        'The generated check results acquire a persistent positive bias at observation 31.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Series=series;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
