function drawPerformance(a,condition,errorAxes,precisionAxes)
    % Shared drawing code for the interactive study and exported report.
    S = patworks.plotting.Style;
    palette = patworks.plotting.internal.colorMap('tab10');
    blue = palette(1,:); orange = palette(2,:); red = palette(4,:);
    p = a.Precision(a.Precision.Condition==condition,:);
    l = a.Levels(a.Levels.Condition==condition,:);
    r = a.Reports(a.Reports.Condition==condition & a.Reports.Role=="validation",:);
    unit = a.Options.Units;
    cla(errorAxes,'reset');
    patworks.plotting.internal.styleAxes(errorAxes,Mode="scatter",Compact=true);
    hold(errorAxes,'on');
    yline(errorAxes,0,'-','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
        'LineWidth',1.0,'HandleVisibility','off');
    if ~isempty(l)
        observed = isfinite(l.FutureLower) & isfinite(l.FutureUpper);
        if any(observed)
            errorbar(errorAxes,l.Reference(observed),l.Bias(observed), ...
                l.Bias(observed)-l.FutureLower(observed),l.FutureUpper(observed)-l.Bias(observed), ...
                'LineStyle','none','Color',blue,'LineWidth',1.3,'CapSize',5, ...
                'DisplayName','Individual prediction interval');
        end
        hBias = plot(errorAxes,l.Reference,l.Bias,'o-','Color',blue,'MarkerFaceColor',blue, ...
            'MarkerEdgeColor','white','LineWidth',S.LineWidth,'MarkerSize',9,'DisplayName','Mean bias');
        patworks.plotting.internal.attachDataTips(hBias,{},XLabel="Reference ("+unit+")",YLabel="Mean bias ("+unit+")");
        if any(isfinite(l.ProjectedUpper))
            plot(errorAxes,l.Reference,l.ProjectedUpper,'--','Color',orange, ...
                'LineWidth',1.4,'DisplayName','Projected error limits');
            plot(errorAxes,l.Reference,l.ProjectedLower,'--','Color',orange, ...
                'LineWidth',1.4,'HandleVisibility','off');
        end
    end
    % Over the means and less than half as wide: a level with one result has
    % its mean on it, and a blue ring of the mean stays visible.
    hRep = scatter(errorAxes,r.Reference,r.Error,12,[.86 .88 .90],'filled', ...
        'MarkerEdgeColor',[.35 .38 .42],'DisplayName','Reported results');
    patworks.plotting.internal.attachDataTips(hRep,{},XLabel="Reference ("+unit+")",YLabel="Error ("+unit+")");
    limits = [a.Options.ErrorLimit,a.Options.ProjectedErrorLimit];
    limitLines = gobjects(0,1);
    for limit = unique(limits(isfinite(limits)))
        limitLines(end+1,1) = yline(errorAxes,limit,':','Color',red,'LineWidth',1.4, ...
            'DisplayName',"Allowable error ±"+limit); %#ok<AGROW>
        limitLines(end+1,1) = yline(errorAxes,-limit,':','Color',red,'LineWidth',1.4, ...
            'HandleVisibility','off'); %#ok<AGROW>
    end
    patworks.plotting.internal.includeInLimits(errorAxes,limitLines);
    xlabel(errorAxes,"Reference ("+unit+")",'FontName',S.FontName,'Interpreter','none');
    ylabel(errorAxes,"Result minus reference ("+unit+")",'FontName',S.FontName,'Interpreter','none');
    title(errorAxes,"Error Across Measured Range",'FontName',S.FontName,'FontWeight','bold');
    % 'best' keeps clear of points only: the legend could cover the bias line
    % between two levels. chooseCorner counts the line too.
    corner = patworks.plotting.internal.chooseCorner(errorAxes,BoxSize=[0.48 0.34]);
    patworks.plotting.internal.enableInteractiveLegend(errorAxes,'Location',char(corner));

    cla(precisionAxes,'reset');
    patworks.plotting.internal.styleAxes(precisionAxes,Mode="bar",Compact=true);
    hold(precisionAxes,'on');
    tick = (1:height(p))';
    scopeLabels = ["Scan","Repeatability","Intermediate","Reproducibility"];
    for k = find(isfinite(p.SD))'
        if all(isfinite([p.Lower(k),p.Upper(k)]))
            plot(precisionAxes,[k k],[p.Lower(k) p.Upper(k)],'-','Color',blue,'LineWidth',1.6);
        end
        hSd = plot(precisionAxes,k,p.SD(k),'o','Color','white','MarkerFaceColor',blue,'MarkerSize',8,'LineWidth',0.8);
        patworks.plotting.internal.attachDataTips(hSd,{'Scope',scopeLabels(min(k,numel(scopeLabels)))}, ...
            XLabel='Scope index',YLabel="SD ("+unit+")");
    end
    if ~any(isfinite(p.SD))
        % An empty frame with a 0 to 1 scale would look like a result.
        text(precisionAxes,.5,.5,{'Not estimable (N/E):', ...
            'needs repeated results','with Preparation labels'}, ...
            'Units','normalized','FontName',S.FontName,'FontSize',S.AnnotationFontSize, ...
            'HorizontalAlignment','center','VerticalAlignment','middle', ...
            'BackgroundColor','white','Margin',3);
        if ~isfinite(a.Options.PrecisionLimit), yticks(precisionAxes,[]); end
    else
        % Placed by the frame, above the axis line and its ticks.
        for k = find(~isfinite(p.SD))'
            text(precisionAxes,(k-.5)/4,.04,'N/E','Units','normalized', ...
                'FontName',S.FontName,'FontSize',S.AnnotationFontSize, ...
                'HorizontalAlignment','center','VerticalAlignment','bottom', ...
                'BackgroundColor','white','Margin',1);
        end
    end
    xlim(precisionAxes,[.5 4.5]); xticks(precisionAxes,tick);
    % Full names do not fit side by side in the app window: MATLAB would turn
    % them and the panel edge would cut them. The data tips of the plotted SDs
    % and the help of plotMethodPerformance give them in full.
    xticklabels(precisionAxes,["Scan","Repeat.","Interm.","Reprod."]);
    precisionAxes.XTickLabelRotation = 0;
    xlabel(precisionAxes,"Precision scope",'FontName',S.FontName,'Interpreter','none');
    if isfinite(a.Options.PrecisionLimit)
        yline(precisionAxes,a.Options.PrecisionLimit,':','SD criterion','Color',red,'LineWidth',1.4);
    end
    patworks.validation.internal.startAtZero(precisionAxes,a.Options.PrecisionLimit);
    ylabel(precisionAxes,"SD ("+unit+")",'FontName',S.FontName,'Interpreter','none');
    title(precisionAxes,"Precision ("+a.Options.ScansPerResult+" scan(s) / prep)", ...
        'FontName',S.FontName,'FontWeight','bold');
end
