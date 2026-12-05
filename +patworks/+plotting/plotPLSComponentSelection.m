function [fig,view] = plotPLSComponentSelection(search,options)
    %plotPLSComponentSelection - Plot held-out performance by PLS component count
    %   [FIG,VIEW] = plotPLSComponentSelection(SEARCH) plots one curve per
    %   preprocessing candidate from a completed plsPathSearch or
    %   plsdaPathSearch. Gaps identify failed fits. Markers identify the
    %   numerical optimum and the candidate actually chosen for refitting.
    %   Supply Names for the legend and ScoreLabel for the metric and units.
    %   Use Visible="off" to export without opening a visible window.
    %
    %   See also patworks.modelSelection.plsPathSearch, plotCVSplits
    arguments
        search (1,1) struct
        options.Names string = strings(0,1)
        options.ScoreLabel (1,1) string = ""
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = "on"
    end
    required = {'Results','BestIndex','Scoring','Direction'};
    columns = {'PreprocessingCandidate','NumComponents','MeanScore','Rank','Status'};
    if ~all(isfield(search,required)) || ~istable(search.Results) || ...
            ~all(ismember(columns,search.Results.Properties.VariableNames))
        error('patworks:plotting:ComponentSearch','Supply a completed PLS or PLS-DA component search.');
    end
    t = search.Results;
    scores = t.MeanScore;
    aggregation = "mean-fold";
    if ismember('SelectionScore',t.Properties.VariableNames), scores = t.SelectionScore; end
    if isfield(search,'Aggregation'), aggregation = string(search.Aggregation); end
    scores(t.Status~="passed") = NaN;
    [~,optimal] = min(t.Rank);
    selected = search.BestIndex;
    groups = unique(t.PreprocessingCandidate,'stable');
    names = options.Names(:);
    if isempty(names), names = "Preprocessing "+groups; end
    if numel(names)~=numel(groups) || any(ismissing(names) | strlength(names)==0)
        error('patworks:plotting:ComponentNames','Supply one label per preprocessing candidate.');
    end
    S = patworks.plotting.Style;
    colors = patworks.plotting.internal.colorMap('tab10');
    threshRgb = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    metric = search.Scoring;
    if isa(metric,'function_handle'), metric=func2str(metric); end
    [fig,ax] = patworks.plotting.setupFigure( ...
        FigSize=S.DefaultFigSize,Visible=options.Visible,Mode="scatter");
    fig.Name = 'PLS component selection';
    fig.NumberTitle = 'off';
    hold(ax,'on');
    markers = S.CycleMarkers;
    for g=1:numel(groups)
        rows = find(t.PreprocessingCandidate==groups(g));
        [x,order] = sort(t.NumComponents(rows));
        orderedRows = rows(order);
        c = colors(1+mod(g-1,size(colors,1)),:);
        hLine = plot(ax,x,scores(orderedRows),'-','Marker',markers{1+mod(g-1,numel(markers))}, ...
            'Color',c,'MarkerFaceColor',c,'MarkerEdgeColor','white', ...
            'LineWidth',S.LineWidth,'MarkerSize',6.5,'DisplayName',names(g));
        patworks.plotting.internal.attachDataTips(hLine, ...
            {'Candidate',repmat(names(g),numel(orderedRows),1); ...
             'Rank',t.Rank(orderedRows)}, ...
            XLabel='Number of LVs',YLabel=string(metric));
    end
    limit = [];
    if isfield(search,'ScoreTolerance') && ~isempty(search.ScoreTolerance)
        delta = search.ScoreTolerance;
        if strcmp(search.Direction,'maximize'), delta = -delta; end
        limit = scores(optimal)+delta;
        yline(ax,limit,'--','Color',threshRgb,'LineWidth',1.4,'DisplayName','Tolerance boundary');
    end
    xline(ax,t.NumComponents(selected),':','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
        'LineWidth',1.2,'HandleVisibility','off');
    plot(ax,t.NumComponents(optimal),scores(optimal),'kd','MarkerSize',12, ...
        'LineWidth',1.6,'DisplayName','Best score');
    plot(ax,t.NumComponents(selected),scores(selected),'ko','MarkerSize',7, ...
        'MarkerFaceColor','k','DisplayName','Selected model');
    maxCount = max(t.NumComponents);
    atLimit = t.NumComponents(optimal)==maxCount;
    title(ax,'PLS Component Selection','FontName',S.FontName,'FontSize',S.TitleFontSize,'FontWeight','bold');
    if atLimit
        subtitle(ax,'Best score is at the largest tested component count','FontName',S.FontName);
    end
    xlabel(ax,'Number of Latent Variables (LVs)','FontName',S.FontName);
    label = options.ScoreLabel;
    if label=="", label=aggregation+" "+string(metric); end
    ylabel(ax,label,'FontName',S.FontName,'Interpreter','none');
    ticks = unique(t.NumComponents);
    if numel(ticks)<=20, xticks(ax,ticks); end
    lgdLoc = patworks.plotting.internal.chooseCorner(ax, ...
        Prefer=["northeast","southeast","northwest","southwest"]);
    patworks.plotting.internal.enableInteractiveLegend(ax,'Location',char(lgdLoc));
    selGroupIdx = find(groups == t.PreprocessingCandidate(selected),1);
    selName = names(selGroupIdx);
    specText = sprintf('Selected: %s | #LVs = %d | %s = %.4g', ...
        selName,t.NumComponents(selected),string(metric),scores(selected));
    boxLoc = patworks.plotting.internal.chooseCorner(ax, ...
        Prefer=["northeast","southeast","northwest","southwest","north","south"], ...
        Exclude=lgdLoc, BoxSize=[0.46, 0.16]);
    % If all non-legend corners collide with the curve, stack cleanly with the legend corner
    allBoxes = ["northeast","southeast","northwest","southwest","north","south"];
    nonLgd = allBoxes(allBoxes ~= lgdLoc);
    bestNonLgd = patworks.plotting.internal.chooseCorner(ax, Prefer=nonLgd, BoxSize=[0.46, 0.16]);
    bestAny = patworks.plotting.internal.chooseCorner(ax, Prefer=[lgdLoc, bestNonLgd], BoxSize=[0.46, 0.36]);
    if bestAny == lgdLoc && ismember(lgdLoc, ["northeast","northwest","southeast","southwest"])
        boxLoc = lgdLoc;
    end
    patworks.plotting.internal.metricsBox(ax,specText,Location=boxLoc);
    view = struct('Axes',ax,'Results',t,'OptimalIndex',optimal,'SelectedIndex',selected, ...
        'ToleranceBoundary',limit,'OptimalAtUpperComponentLimit',atLimit);
end
