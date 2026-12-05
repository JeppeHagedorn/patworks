function handles = scatterData(ax,x,y,options)
    %scatterData - Draw grouped or continuous scatter data with rich DataTips
    arguments
        ax
        x
        y
        options (1,1) struct = struct
    end
    S = patworks.plotting.Style;
    get = @(name,fallback) patworks.plotting.internal.option(options,name,fallback);
    values = get('ColorBy',[]);
    info = patworks.plotting.internal.coloring(values,numel(x), ...
        get('ColorMode',[]),get('Colormap',[]));
    marker = get('Marker','o');
    sizeData = get('SizeData',S.MarkerSize);
    alpha = get('Alpha',S.MarkerAlpha);
    edgeColor = patworks.plotting.internal.colorRgb(get('EdgeColor','none'));
    lineWidth = get('LineWidth',0.6);
    label = string(get('Label',''));
    color = patworks.plotting.internal.colorRgb(get('Color',[]));
    sampleIDs = get('SampleIDs',[]);
    if isempty(sampleIDs)
        sampleIDs = compose("Sample %d",(1:numel(x)).');
    else
        sampleIDs = reshape(string(sampleIDs),[],1);
    end
    extraTips = get('DataTipRows',{});
    xTipLabel = string(get('XTipLabel',''));
    yTipLabel = string(get('YTipLabel',''));
    colorbarLabel = string(get('ColorbarLabel','Value'));

    hold(ax,'on');
    if isempty(values)
        if isempty(color)
            idx = mod(ax.ColorOrderIndex-1,size(ax.ColorOrder,1))+1;
            color = ax.ColorOrder(idx,:);
            ax.ColorOrderIndex = mod(idx,size(ax.ColorOrder,1))+1;
        end
        handles = scatter(ax,x,y,sizeData,color,marker,'filled', ...
            'MarkerFaceAlpha',alpha,'MarkerEdgeAlpha',alpha, ...
            'MarkerEdgeColor',edgeColor,'LineWidth',lineWidth,'DisplayName',label);
        hideUnlabeled(handles,label);
        tips = [{'Sample',sampleIDs}; extraTips];
        patworks.plotting.internal.attachDataTips(handles,tips, ...
            XLabel=xTipLabel,YLabel=yTipLabel);
    elseif info.IsCategorical
        handles = gobjects(numel(info.Categories),1);
        cycleMarkers = S.CycleMarkers;
        hasExplicitMarker = isfield(options,'Marker') && ~isempty(options.Marker);
        for group = 1:numel(info.Categories)
            mask = info.Groups==group;
            groupLabel = info.Categories(group);
            if strlength(label)>0
                groupLabel = label+" - "+groupLabel;
            end
            groupMarker = marker;
            if ~hasExplicitMarker && numel(info.Categories)>10
                groupMarker = cycleMarkers{mod(group-1,numel(cycleMarkers))+1};
            end
            first = find(mask,1);
            handles(group) = scatter(ax,x(mask),y(mask),sizeData,info.Colors(first,:), ...
                groupMarker,'filled','MarkerFaceAlpha',alpha,'MarkerEdgeAlpha',alpha, ...
                'MarkerEdgeColor',edgeColor,'LineWidth',lineWidth, ...
                'DisplayName',groupLabel);
            groupTips = {'Sample',sampleIDs(mask); 'Group',repmat(info.Categories(group),nnz(mask),1)};
            for r = 1:size(extraTips,1)
                val = extraTips{r,2};
                if numel(val)==numel(x), val = val(mask); end
                groupTips(end+1,:) = {extraTips{r,1},val}; %#ok<AGROW>
            end
            patworks.plotting.internal.attachDataTips(handles(group),groupTips, ...
                XLabel=xTipLabel,YLabel=yTipLabel);
        end
    else
        handles = scatter(ax,x,y,sizeData,info.Colors,marker,'filled', ...
            'MarkerFaceAlpha',alpha,'MarkerEdgeAlpha',alpha, ...
            'MarkerEdgeColor',edgeColor,'LineWidth',lineWidth,'DisplayName',label);
        hideUnlabeled(handles,label);
        tips = [{'Sample',sampleIDs; char(colorbarLabel),reshape(values,[],1)}; extraTips];
        patworks.plotting.internal.attachDataTips(handles,tips, ...
            XLabel=xTipLabel,YLabel=yTipLabel);
        patworks.plotting.internal.addColorbar(ax,info,colorbarLabel);
    end
    annotations = get('Annotations',[]);
    if ~isempty(annotations)
        patworks.plotting.annotatePoints(ax,x,y,annotations);
    end
    patworks.plotting.internal.updateLegend(ax);
end

function hideUnlabeled(handle,label)
    if strlength(label)==0
        handle.Annotation.LegendInformation.IconDisplayStyle = 'off';
    end
end
