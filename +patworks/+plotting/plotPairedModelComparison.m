function [fig,view] = plotPairedModelComparison(result,options)
    %plotPairedModelComparison - Plot the paired held-out errors of two models
    %   Lower-level drawing function used by the inspectors; for a standard
    %   figure use patworks.plot.comparison. [FIG, VIEW] = patworks.plotting.
    %   plotPairedModelComparison(R) draws, for a pairedModelComparison
    %   result R, the absolute error of model B against model A per held-out
    %   sample (points below the 1:1 line favour B) and the change in RMSE per
    %   batch, specimen or split.
    %
    %   Options:
    %       Response - response name (default the first)
    %       Level    - grouping of the second panel: "auto" (default),
    %                  "batch", "specimen" or "split"
    %       Visible  - "on" (default) or "off"
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       a = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y, FoldIDs=folds);
    %       b = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=5), cal.X, cal.Y, FoldIDs=folds);
    %       r = patworks.metrics.pairedModelComparison(a, b, ModelNames=["3 LV" "5 LV"]);
    %       [fig, view] = patworks.plotting.plotPairedModelComparison(r, Level="split", Visible="off");
    %
    %   See also patworks.plot.comparison, patworks.metrics.pairedModelComparison
    arguments
        result (1,1) struct
        options.Response (1,1) string = ""
        options.Level (1,1) string {mustBeMember(options.Level,["auto","batch","specimen","split"])} = "auto"
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    if ~all(isfield(result,{'Appearances','Summary','ByBatch','BySpecimen','ModelNames'}))
        error('patworks:plotting:PairedComparison','Supply a completed pairedModelComparison result.');
    end
    response=options.Response;
    if response=="", response=result.Summary.Response(1); end
    rows=result.Appearances(result.Appearances.Response==response & result.Appearances.Included,:);
    if isempty(rows)
        error('patworks:plotting:PairedResponse','Choose a response with usable paired predictions.');
    end
    groups=options.Level;
    if groups=="auto"
        if ~isempty(result.ByBatch), groups="batch";
        elseif ~isempty(result.BySpecimen), groups="specimen";
        else, groups="split";
        end
    end
    baseline=abs(rows.PredictionA-rows.Observed);
    candidate=abs(rows.PredictionB-rows.Observed);
    switch groups
        case {"batch","specimen"}
            if groups=="batch"
                allGroups=result.ByBatch; id='Batch';
            else
                allGroups=result.BySpecimen; id='SpecimenID';
            end
            if isempty(allGroups)
                error('patworks:plotting:ComparisonGroups','The result has no %s identifiers.',groups);
            end
            t=allGroups(allGroups.Response==response & allGroups.Pairs>0,:);
            labels=string(t.(id));
            delta=t.DeltaRMSE;
        case "split"
            [splits,~,code]=unique(rows.Split,'stable');
            labels=string(splits);
            total=accumarray(code,rows.Weight);
            a=sqrt(accumarray(code,rows.Weight.*baseline.^2)./total);
            b=sqrt(accumarray(code,rows.Weight.*candidate.^2)./total);
            delta=b-a;
    end
    S=patworks.plotting.Style;
    colors=patworks.plotting.internal.colorMap('tab10');
    fig=figure('Name','Paired model comparison','NumberTitle','off', ...
        'Visible',options.Visible,'Color','white', ...
        'DefaultAxesColorOrder',colors, ...
        'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
        'Units','inches','Position',[0.8 0.8 11.4 5.2]);
    patworks.plotting.internal.lightFigure(fig);
    tiles=tiledlayout(fig,1,2,'Padding','compact','TileSpacing','compact');
    left=nexttile(tiles);
    patworks.plotting.internal.styleAxes(left,Mode="scatter",Compact=true);
    hold(left,'on');
    bound=max([baseline;candidate]);
    if bound==0, bound=1; end
    plot(left,[0 1.05*bound],[0 1.05*bound],'--', ...
        'Color',patworks.plotting.internal.colorRgb(S.ReferenceColor), ...
        'LineWidth',1.3,'HandleVisibility','off');
    dots=scatter(left,baseline,candidate,38,colors(1,:),'filled', ...
        'MarkerFaceAlpha',0.72,'MarkerEdgeColor','white','LineWidth',0.5);
    dots.DataTipTemplate.DataTipRows=[dataTipTextRow('Sample',string(rows.SampleID)), ...
        dataTipTextRow('Split',rows.Split),dataTipTextRow('Reference',rows.Observed), ...
        dataTipTextRow('Absolute error A',baseline),dataTipTextRow('Absolute error B',candidate)];
    dots.DataTipTemplate.Interpreter='none';
    axis(left,'equal'); xlim(left,[0 1.04*bound]); ylim(left,[0 1.04*bound]);
    names=string(result.ModelNames);
    xlabel(left,names(1)+" absolute error",'FontName',S.FontName,'Interpreter','none');
    ylabel(left,names(2)+" absolute error",'FontName',S.FontName,'Interpreter','none');
    title(left,'Paired Predictions','FontName',S.FontName,'FontWeight','bold');
    summaryRow=result.Summary(result.Summary.Response==response,:);
    if ~isempty(summaryRow)
        patworks.plotting.internal.metricsBox(left, ...
            sprintf('n = %d | RMSE %s: %.3g | %s: %.3g | ΔRMSE = %+.3g', ...
            summaryRow.Pairs(1),names(1),summaryRow.RMSE_A(1),names(2), ...
            summaryRow.RMSE_B(1),summaryRow.DeltaRMSE(1)),Location="northwest");
    end
    right=nexttile(tiles);
    patworks.plotting.internal.styleAxes(right,Mode="scatter",Compact=true);
    hold(right,'on');
    [delta,order]=sort(delta);
    labels=labels(order);
    yIdx=(1:numel(delta))';
    xline(right,0,'--','Color',patworks.plotting.internal.colorRgb(S.ReferenceColor), ...
        'LineWidth',1.3,'HandleVisibility','off');
    for positive=[false true]
        % One line per colour, the stems separated by NaN.
        stems=(delta>0)==positive & ~isnan(delta);
        if ~any(stems), continue; end
        stemX=[zeros(1,nnz(stems)); delta(stems).'; NaN(1,nnz(stems))];
        stemY=[yIdx(stems).'; yIdx(stems).'; NaN(1,nnz(stems))];
        plot(right,stemX(:),stemY(:),'-','Color',[colors(1+positive,:) 0.55], ...
            'LineWidth',1.4,'HandleVisibility','off','HitTest','off','PickableParts','none');
    end
    ptColors=repmat(colors(1,:),numel(delta),1);
    ptColors(delta>0,:)=repmat(colors(2,:),nnz(delta>0),1);
    points=scatter(right,delta,yIdx,44,ptColors,'filled', ...
        'MarkerEdgeColor','white','LineWidth',0.55);
    points.DataTipTemplate.DataTipRows(1)=dataTipTextRow('ΔRMSE',delta);
    points.DataTipTemplate.DataTipRows(2)=dataTipTextRow(char(groups),labels);
    points.DataTipTemplate.Interpreter='none';
    ticks=unique(round(linspace(1,numel(labels),min(10,numel(labels)))));
    yticks(right,ticks); yticklabels(right,labels(ticks)); ylim(right,[.5 numel(labels)+.5]);
    right.TickLabelInterpreter='none';
    xlabel(right,"RMSE difference ("+names(2)+" minus "+names(1)+")",'FontName',S.FontName,'Interpreter','none');
    ylabel(right,groups,'FontName',S.FontName);
    title(right,'Change in Prediction Error','FontName',S.FontName,'FontWeight','bold');
    title(tiles,response,'FontName',S.FontName,'FontSize',S.TitleFontSize, ...
        'FontWeight','bold','Interpreter','none');
    view=struct('Response',response,'Level',groups,'Appearances',rows,'Labels',labels, ...
        'DeltaRMSE',delta,'ErrorAxes',left,'DifferenceAxes',right);
end
