function fig = plotSpectralPrecision(rr,options)
    %plotSpectralPrecision - Plot precision sources by wavelength and SD against scans per result
    %   F = patworks.validation.plotSpectralPrecision(R) draws a result of
    %   assessSpectralPrecision for one condition: the SD spectrum of each
    %   variance source (left), the SD of the planning quantity (the model
    %   prediction, or the root-mean-square SD over channels) against scans per
    %   preparation with its floor and TargetSD (middle), and, when the
    %   study has several conditions, the signed variance difference of each
    %   source against the baseline condition (right). Every value drawn is
    %   in R.Components, R.Planning and R.Contrasts.
    %
    %   Options:
    %       Condition - condition to draw (default: the first one)
    %       Visible   - "on" (default) or "off"
    %
    %   Example:
    %       [scan, prep] = ndgrid(1:4, 1:3);
    %       s = RandStream("mt19937ar", Seed=3);
    %       X = 0.05*randn(s, 3, 1)*ones(1, 40);
    %       X = X(prep(:), :) + 0.02*randn(s, 12, 40);
    %       study = table(ones(12, 1), prep(:), VariableNames=["Material" "Preparation"]);
    %       rr = patworks.validation.assessSpectralPrecision(X, study);
    %       patworks.validation.plotSpectralPrecision(rr, Visible="off");
    %
    %   See also assessSpectralPrecision, plotMethodPerformance
    arguments
        rr (1,1) struct
        options.Condition (1,1) string = ""
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    if ~all(isfield(rr,["Components","Planning","Contrasts","Axis","Units"]))
        error('patworks:validation:PrecisionResult','Supply a result of assessSpectralPrecision.');
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    condition = options.Condition;
    if condition=="", condition = rr.Components.Condition(1); end
    if ~ismember(condition,rr.Components.Condition)
        error('patworks:validation:Condition','Unknown assessment condition %s.',condition);
    end
    contrasts = rr.Contrasts;
    if height(contrasts)>0
        if any(contrasts.Condition==condition)
            contrasts = contrasts(contrasts.Condition==condition,:);
        else
            contrasts = contrasts(contrasts.Condition==contrasts.Condition(1),:);
        end
    end
    tiles = 2+(height(contrasts)>0);
    S = patworks.plotting.Style;
    palette = patworks.plotting.internal.colorMap('tab10');
    fig = figure('Visible',options.Visible,'Name','Spectral precision','NumberTitle','off', ...
        'Position',[120 120 520*tiles 500],'Color','white','DefaultAxesColorOrder',palette);
    patworks.plotting.internal.lightFigure(fig);
    try
        layout = tiledlayout(fig,1,tiles,'Padding','compact','TileSpacing','compact');
        title(layout,"Spectral precision | "+condition, ...
            'FontName',S.FontName,'FontSize',S.TitleFontSize,'FontWeight','bold','Interpreter','none');
        drawSources(nexttile(layout),rr,condition,palette,S);
        drawPlanning(nexttile(layout),rr,condition,palette,S);
        if tiles==3
            drawContrast(nexttile(layout),rr,contrasts,palette,S);
        end
    catch exception
        delete(fig); rethrow(exception);
    end
end

function label = axisText(rr)
    label = rr.AxisName;
    if rr.AxisUnits~="", label = label+" ("+rr.AxisUnits+")"; end
end

function drawSources(ax,rr,condition,palette,S)
    patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
    hold(ax,'on');
    c = rr.Components(rr.Components.Condition==condition & rr.Components.Estimable,:);
    for k = 1:height(c)
        h = plot(ax,rr.Axis,c.SD(k,:),'-','Color',palette(mod(k-1,size(palette,1))+1,:), ...
            'LineWidth',S.LineWidth,'DisplayName',c.Source(k));
        patworks.plotting.internal.attachDataTips(h,{},XLabel=axisText(rr),YLabel="SD ("+rr.Units+")");
    end
    if height(c)==0
        text(ax,.5,.5,'No estimable source','Units','normalized','HorizontalAlignment','center', ...
            'FontName',S.FontName);
    end
    ax.XLimitMethod = 'tight';
    ylim(ax,[0 Inf]);
    xlabel(ax,axisText(rr),'FontName',S.FontName,'Interpreter','none');
    ylabel(ax,"SD of one scan ("+rr.Units+")",'FontName',S.FontName,'Interpreter','none');
    title(ax,"Variation by Source",'FontName',S.FontName,'FontWeight','bold');
    if height(c)>0
        patworks.plotting.internal.enableInteractiveLegend(ax,'Location','best');
    end
end

function drawPlanning(ax,rr,condition,palette,S)
    patworks.plotting.internal.styleAxes(ax,Mode="scatter",Compact=true);
    hold(ax,'on');
    plan = rr.Planning(rr.Planning.Condition==condition,:);
    quantity = plan.Quantity(1);
    plan = plan(plan.Quantity==quantity,:);
    units = rr.Units;
    if quantity~="RMS over channels", units = rr.ResponseUnits; end
    red = palette(4,:);
    preparations = unique(plan.Preparations)';
    limits = rr.Options.TargetSD;   % heights of the horizontal lines
    for k = preparations
        rows = plan(plan.Preparations==k,:);
        color = palette(mod(find(preparations==k)-1,size(palette,1))+1,:);
        bounded = isfinite(rows.Lower) & isfinite(rows.Upper);
        if any(bounded)
            errorbar(ax,rows.Scans(bounded),rows.SD(bounded),rows.SD(bounded)-rows.Lower(bounded), ...
                rows.Upper(bounded)-rows.SD(bounded),'LineStyle','none','Color',color,'LineWidth',1.2, ...
                'CapSize',5,'HandleVisibility','off');
        end
        h = plot(ax,rows.Scans,rows.SD,'o-','Color',color,'MarkerFaceColor',color, ...
            'MarkerEdgeColor','white','LineWidth',S.LineWidth,'MarkerSize',7, ...
            'DisplayName',k+" preparation(s) per result");
        patworks.plotting.internal.attachDataTips(h,{},XLabel="Scans per preparation",YLabel="SD ("+units+")");
        if isfinite(rows.FloorSD(1))
            yline(ax,rows.FloorSD(1),'--','Color',color,'LineWidth',1.2, ...
                'DisplayName',"Floor, "+k+" preparation(s)");
            limits(end+1) = rows.FloorSD(1); %#ok<AGROW>
        end
    end
    target = rr.Options.TargetSD;
    if isfinite(target)
        yline(ax,target,':','Color',red,'LineWidth',1.6,'DisplayName',"Target SD "+target);
    end
    set(ax,'XScale','log');
    scans = unique(plan.Scans);
    xticks(ax,scans);
    xlim(ax,[min(scans)/1.3 max(scans)*1.3]);
    patworks.validation.internal.startAtZero(ax,limits);
    xlabel(ax,"Scans per preparation",'FontName',S.FontName);
    ylabel(ax,"SD of one result ("+units+")",'FontName',S.FontName,'Interpreter','none');
    title(ax,quantity+" | "+plan.Scope(1),'FontName',S.FontName,'FontWeight','bold','Interpreter','none');
    patworks.plotting.internal.enableInteractiveLegend(ax,'Location','best');
end

function drawContrast(ax,rr,contrasts,palette,S)
    patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
    hold(ax,'on');
    yline(ax,0,'-','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor),'LineWidth',1, ...
        'HandleVisibility','off');
    shown = contrasts(contrasts.Estimable,:);
    for k = 1:height(shown)
        plot(ax,rr.Axis,shown.SignedDifference(k,:),'-','Color',palette(mod(k-1,size(palette,1))+1,:), ...
            'LineWidth',S.LineWidth,'DisplayName',shown.Source(k));
    end
    ax.XLimitMethod = 'tight';
    xlabel(ax,axisText(rr),'FontName',S.FontName,'Interpreter','none');
    ylabel(ax,"Variance difference ("+rr.Units+"^2)",'FontName',S.FontName,'Interpreter','none');
    title(ax,contrasts.Condition(1)+" minus "+contrasts.Baseline(1),'FontName',S.FontName, ...
        'FontWeight','bold','Interpreter','none');
    if height(shown)>0
        patworks.plotting.internal.enableInteractiveLegend(ax,'Location','best');
    end
end
