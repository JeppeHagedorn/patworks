function handle = metricsBox(ax,lines,options)
    %metricsBox - Place or append a clean chemometric model-summary callout
    %   H = metricsBox(AX,LINES,Location="southeast") creates or updates a
    %   crisp metrics card on AX. Repeated calls with Append=true accumulate
    %   multi-cohort summaries (e.g., Calibration + Test RMSEC/RMSEP/R2/Bias)
    %   into one unified card without overlapping data along the 1:1 line.
    %
    %   H = metricsBox(...,Transparent=true) draws the text without a box,
    %   slightly smaller and in dark grey, so it never hides data drawn
    %   underneath (combine with Location="auto" to use the emptiest corner).
    %   With a box, Location="auto" keeps off every single sample where it
    %   can (PointCost of chooseCorner).
    arguments
        ax (1,1) {mustBeNonempty}
        lines string
        options.Location (1,1) string {mustBeMember(options.Location, ...
            ["auto","southeast","northwest","northeast","southwest","north","south"])} = "southeast"
        options.Append (1,1) logical = false
        options.Tag (1,1) string = "PATworksMetricsBox"
        options.Transparent (1,1) logical = false
    end
    lines = lines(strlength(strtrim(lines))>0);
    if isempty(lines) || ~isgraphics(ax,'axes')
        handle = gobjects(0);
        return
    end
    existing = findall(ax,'Type','text','Tag',options.Tag);
    if ~isempty(existing)
        existing = existing(1);
        if options.Append
            prior = splitlines(string(existing.String));
            prior = prior(strlength(strtrim(prior))>0);
            for k = 1:numel(lines)
                if ~any(prior == lines(k))
                    prior(end+1,1) = lines(k); %#ok<AGROW>
                end
            end
            lines = prior;
        end
        delete(existing(isgraphics(existing)));
    end
    loc = options.Location;
    lgdLoc = activeLegendCorner(ax);
    if loc == "auto"
        % Room for the lines of the card: about 0.07 of the axes height each.
        exclude = strings(1, 0);
        if strlength(lgdLoc) > 0
            exclude = lgdLoc;
        end
        pointCost = 0.25;
        if options.Transparent
            pointCost = 0;   % a sample behind the text is still seen
        end
        loc = patworks.plotting.internal.chooseCorner(ax, PointCost=pointCost, ...
            Prefer=["southeast","northeast","northwest","southwest","north","south"], ...
            Exclude=exclude, BoxSize=[0.44, max(0.16, 0.02 + 0.07 * numel(lines))]);
    end
    switch loc
        case "southeast"
            pos = [0.97 0.04]; hAlign = 'right'; vAlign = 'bottom';
        case "southwest"
            pos = [0.03 0.04]; hAlign = 'left'; vAlign = 'bottom';
        case "northeast"
            pos = [0.97 0.96]; hAlign = 'right'; vAlign = 'top';
        case "north"
            pos = [0.50 0.96]; hAlign = 'center'; vAlign = 'top';
        case "south"
            pos = [0.50 0.04]; hAlign = 'center'; vAlign = 'bottom';
        otherwise
            pos = [0.03 0.96]; hAlign = 'left'; vAlign = 'top';
    end
    % Shift cleanly below/above an active legend if both target the same corner
    if loc == lgdLoc && isgraphics(ax.Legend)
        pos = avoidLegendOverlap(ax, ax.Legend, loc, pos);
    end
    S = patworks.plotting.Style;
    fontSz = S.AnnotationFontSize;
    if isa(ax.Parent,'matlab.graphics.layout.TiledChartLayout') && prod(double(ax.Parent.GridSize)) >= 4
        fontSz = max(8.5,fontSz - 1);
    end
    handle = text(ax,pos(1),pos(2),strjoin(lines(:),newline), ...
        'Units','normalized', ...
        'HorizontalAlignment',hAlign, ...
        'VerticalAlignment',vAlign, ...
        'FontName',S.FontName, ...
        'FontSize',fontSz, ...
        'Color',[0.12 0.16 0.21], ...
        'BackgroundColor',[0.99 0.995 1.0], ...
        'EdgeColor',[0.80 0.84 0.88], ...
        'LineWidth',0.75, ...
        'Margin',5, ...
        'Interpreter','none', ...
        'PickableParts','none', ...
        'HitTest','off', ...
        'Tag',options.Tag);
    if options.Transparent
        handle.BackgroundColor = 'none';
        handle.EdgeColor = 'none';
        handle.Margin = 2;
        handle.FontSize = max(8.5, fontSz - 1);
        handle.Color = [0.24 0.27 0.31];
    end
end

function corner = activeLegendCorner(ax)
    corner = "";
    if ~isprop(ax,'Legend') || isempty(ax.Legend) || ~isgraphics(ax.Legend) || strcmpi(string(ax.Legend.Visible),"off")
        return
    end
    loc = lower(string(ax.Legend.Location));
    if ismember(loc, ["northeast","northwest","southeast","southwest","north","south"])
        corner = loc;
    end
end

function pos = avoidLegendOverlap(ax, lgd, loc, pos)
    try
        axPos = getpixelposition(ax, true);
        lgdPos = getpixelposition(lgd, true);
        if axPos(4) > 20
            relBottom = (lgdPos(2) - axPos(2)) / axPos(4);
            relTop    = (lgdPos(2) + lgdPos(4) - axPos(2)) / axPos(4);
            if startsWith(loc, "north") && relBottom > 0.18 && relBottom < 0.96
                pos(2) = max(0.12, relBottom - 0.03);
            elseif startsWith(loc, "south") && relTop > 0.04 && relTop < 0.82
                pos(2) = min(0.88, relTop + 0.03);
            end
        end
    catch
    end
end
