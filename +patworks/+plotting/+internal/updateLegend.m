function updateLegend(ax,varargin)
    %updateLegend - Display explicitly named graphics with interactive toggle
    %   updateLegend(AX,NAME,VALUE,...) passes the options to legend.
    %   Location "clearest" stands for the corner of AX that its samples and
    %   limit lines leave clearest (chooseCorner). Call it once everything is
    %   drawn. MATLAB's own "best" is placed by the display and can cover the
    %   one extreme sample that the plot is there to show.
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
        for k = 2:numel(varargin)
            if strcmpi(string(varargin{k-1}),"Location") && strcmpi(string(varargin{k}),"clearest")
                corner = patworks.plotting.internal.chooseCorner(ax,PointCost=0.25, ...
                    BoxSize=[0.30 min(0.45,0.05+0.045*nnz(keep))], ...
                    Prefer=["northwest" "northeast" "southeast" "southwest"]);
                varargin{k} = char(corner);
            end
        end
        patworks.plotting.internal.enableInteractiveLegend(ax,varargin{:});
    end
end
