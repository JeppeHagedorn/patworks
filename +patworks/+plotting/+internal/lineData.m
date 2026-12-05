function handle = lineData(ax,x,y,options)
    %lineData - Draw a native MATLAB line with RGBA transparency and DataTips
    arguments
        ax
        x
        y
        options (1,1) struct = struct
    end
    S = patworks.plotting.Style;
    get = @(name,fallback) patworks.plotting.internal.option(options,name,fallback);
    color = patworks.plotting.internal.colorRgb(get('Color',[]));
    if isempty(color)
        index = mod(ax.ColorOrderIndex-1,size(ax.ColorOrder,1))+1;
        color = ax.ColorOrder(index,:);
        ax.ColorOrderIndex = mod(index,size(ax.ColorOrder,1))+1;
    end
    alpha = double(get('Alpha',1));
    label = string(get('Label',''));
    marker = get('Marker','none');
    handle = plot(ax,x,y,'Color',color,'LineWidth',get('LineWidth',S.LineWidth), ...
        'LineStyle',get('LineStyle','-'),'Marker',marker, ...
        'MarkerSize',get('MarkerSize',6),'DisplayName',label);
    if alpha<1 && numel(color)==3
        handle.Color = [reshape(double(color),1,3) alpha];
    end
    if get('Decorative',false)
        handle.HandleVisibility = 'off';
        handle.HitTest = 'off';
        handle.PickableParts = 'none';
    else
        if strlength(label)==0
            handle.Annotation.LegendInformation.IconDisplayStyle = 'off';
        end
        tipRows = get('DataTipRows',{});
        tipName = string(get('TipName',label));
        if strlength(tipName)>0 && isempty(tipRows)
            tipRows = {'Series',tipName};
        end
        patworks.plotting.internal.attachDataTips(handle,tipRows, ...
            XLabel=string(get('XTipLabel','')),YLabel=string(get('YTipLabel','')));
    end
end
