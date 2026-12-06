function fig = plotResidualControlChart(r,options)
    %plotResidualControlChart - Plot EWMA and CUSUM charts of prediction residuals
    %   Lower-level drawing function used by the inspectors; for a standard
    %   figure use patworks.plot.trajectory (Chart="ewma" or "cusum").
    %   FIG = patworks.plotting.plotResidualControlChart(R) draws the
    %   residuals returned by ResidualControlChart.update in time order with
    %   their EWMA and limits, and the two-sided CUSUM; circles mark limit
    %   crossings.
    %
    %   Options:
    %       Response      - response column (default 1)
    %       ResponseLabel - y-axis label (default "Prediction residual")
    %       Visible       - "on" (default) or "off"
    %
    %   Notes:
    %       ResponseIndex= is a deprecated alias of Response= (warns once per session).
    %
    %   Example:
    %       reference = 0.1*sin((1:30)');
    %       chart = fit(patworks.monitoring.ResidualControlChart(), reference);
    %       r = update(chart, 0.1*sin((31:60)') + linspace(0, 0.3, 30)');   % slow drift
    %       fig = patworks.plotting.plotResidualControlChart(r, ResponseLabel="Residual (%)", Visible="off");
    %
    %   See also patworks.plot.trajectory, patworks.monitoring.ResidualControlChart
    arguments
        r (1,1) struct
        options.Response (1,1) double {mustBeInteger,mustBePositive,mustBeFinite} = 1
        options.ResponseIndex (1,1) double {mustBeInteger,mustBePositive,mustBeFinite}   % deprecated alias of Response
        options.ResponseLabel (1,1) string = "Prediction residual"
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    options = patworks.internal.deprecatedOption(options, "ResponseIndex", "Response", "patworks.plotting.plotResidualControlChart", 1);
    j=options.Response;
    if ~all(isfield(r,{'Row','Residual','EWMA','UpperLimit','LowerLimit','Target','CUSUMPositive', ...
            'CUSUMNegative','EWMAAlarm','CUSUMAlarm','DecisionInterval'})) || j>size(r.Residual,2)
        error('patworks:plotting:ResidualChart','Supply a chart update and an available response column.');
    end
    S=patworks.plotting.Style;
    colors=patworks.plotting.internal.colorMap('tab10');
    threshRgb=colors(4,:);
    fig=figure('Name','Residual control chart','NumberTitle','off', ...
        'Visible',options.Visible,'Color','white', ...
        'DefaultAxesColorOrder',colors, ...
        'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
        'Units','inches','Position',[0.8 0.8 10.6 5.8]);
    patworks.plotting.internal.lightFigure(fig);
    tiles=tiledlayout(fig,2,1,'Padding','compact','TileSpacing','compact');
    ax=nexttile(tiles);
    patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
    hold(ax,'on');
    yline(ax,r.Target(j),':','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
        'LineWidth',1.0,'HandleVisibility','off');
    hObs=plot(ax,r.Row,r.Residual(:,j),'.','Color',[.52 .56 .60],'MarkerSize',10,'DisplayName','Observed residual');
    patworks.plotting.internal.attachDataTips(hObs,{'EWMA',r.EWMA(:,j)},XLabel='Observation',YLabel='Residual');
    hEwma=plot(ax,r.Row,r.EWMA(:,j),'-','Color',colors(1,:),'LineWidth',1.7,'DisplayName','EWMA');
    patworks.plotting.internal.attachDataTips(hEwma, ...
        {'Residual',r.Residual(:,j);'Upper limit',r.UpperLimit(:,j);'Lower limit',r.LowerLimit(:,j)}, ...
        XLabel='Observation',YLabel='EWMA');
    plot(ax,r.Row,r.UpperLimit(:,j),'--','Color',threshRgb,'LineWidth',1.3,'DisplayName','Control limits');
    plot(ax,r.Row,r.LowerLimit(:,j),'--','Color',threshRgb,'LineWidth',1.3,'HandleVisibility','off');
    markSignals(ax,r.Row,r.EWMA(:,j),r.EWMAAlarm(:,j),threshRgb);
    ylabel(ax,options.ResponseLabel,'FontName',S.FontName,'Interpreter','none');
    patworks.plotting.internal.enableInteractiveLegend(ax,'Location','best');
    title(ax,'Exponentially Weighted Moving Average (EWMA)','FontName',S.FontName,'FontWeight','bold');

    cs=nexttile(tiles);
    patworks.plotting.internal.styleAxes(cs,Mode="spectral",Compact=true);
    hold(cs,'on');
    hPos=plot(cs,r.Row,r.CUSUMPositive(:,j),'-','Color',colors(1,:),'LineWidth',1.6,'DisplayName','Positive CUSUM');
    hNeg=plot(cs,r.Row,r.CUSUMNegative(:,j),'-.','Color',colors(3,:),'LineWidth',1.6,'DisplayName','Negative CUSUM');
    patworks.plotting.internal.attachDataTips(hPos,{'Residual',r.Residual(:,j)},XLabel='Observation',YLabel='CUSUM+');
    patworks.plotting.internal.attachDataTips(hNeg,{'Residual',r.Residual(:,j)},XLabel='Observation',YLabel='CUSUM-');
    yline(cs,r.DecisionInterval,'--','Color',threshRgb,'LineWidth',1.3,'DisplayName','Decision limits');
    yline(cs,-r.DecisionInterval,'--','Color',threshRgb,'LineWidth',1.3,'HandleVisibility','off');
    markSignals(cs,r.Row,r.CUSUMPositive(:,j),r.CUSUMPositive(:,j)>r.DecisionInterval,threshRgb);
    markSignals(cs,r.Row,r.CUSUMNegative(:,j),r.CUSUMNegative(:,j)<-r.DecisionInterval,threshRgb);
    ylabel(cs,'Standardized CUSUM','FontName',S.FontName);
    xlabel(cs,'Observation in monitoring order','FontName',S.FontName);
    patworks.plotting.internal.enableInteractiveLegend(cs,'Location','best');
    title(cs,'Two-Sided Cumulative Sum (CUSUM)','FontName',S.FontName,'FontWeight','bold');
    linkaxes([ax cs],'x');
end

function markSignals(ax,rows,values,mask,color)
    if ~any(mask), return; end
    h=scatter(ax,rows(mask),values(mask),56,'o', ...
        'MarkerEdgeColor',color,'MarkerFaceColor',color,'MarkerFaceAlpha',0.25, ...
        'LineWidth',1.5,'HandleVisibility','off');
    patworks.plotting.internal.attachDataTips(h,{},XLabel='Alarm observation',YLabel='Statistic');
end
