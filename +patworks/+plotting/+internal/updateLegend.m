function updateLegend(ax,varargin)
    %updateLegend - Display explicitly named graphics with interactive toggle
    objects = findobj(ax,'-property','DisplayName');
    if isempty(objects)
        return
    end
    keep = false(numel(objects),1);
    for k = 1:numel(objects)
        obj = objects(k);
        hasName = strlength(string(obj.DisplayName))>0;
        vis = string(obj.HandleVisibility)~="off";
        iconOn = true;
        try %#ok<TRYNC>
            iconOn = string(obj.Annotation.LegendInformation.IconDisplayStyle)~="off";
        end
        keep(k) = hasName && vis && iconOn;
    end
    if any(keep)
        patworks.plotting.internal.enableInteractiveLegend(ax,varargin{:});
    end
end
