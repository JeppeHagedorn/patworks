function lgd = enableInteractiveLegend(ax,varargin)
    %enableInteractiveLegend - Style legend and bind click-to-toggle visibility
    %   LGD = enableInteractiveLegend(AX,...) configures a PATworks legend
    %   with Interpreter='none', crisp framing, and an ItemHitFcn callback
    %   so clicking a legend entry interactively toggles its series on/off.
    %   AX may also be an existing legend, which is styled and bound as is.
    %
    %   See also patworks.plotting.internal.updateLegend
    if isscalar(ax) && isgraphics(ax,'legend')
        % The caller built the legend already: style and bind that one.
        lgd = ax;
    elseif ~isscalar(ax) || ~isgraphics(ax,'axes')
        lgd = gobjects(0);
        return
    elseif isempty(varargin)
        lgd = legend(ax,'show');
    else
        lgd = legend(ax,varargin{:});
    end
    if isempty(lgd) || ~isgraphics(lgd)
        return
    end
    S = patworks.plotting.Style;
    lgd.Interpreter = 'none';
    lgd.FontName = S.FontName;
    if prod(ancestorGridSize(ax)) >= 4
        lgd.FontSize = max(9,S.LegendFontSize-1);
    else
        lgd.FontSize = S.LegendFontSize;
    end
    if isprop(lgd,'Box') && string(lgd.Box)=="on"
        lgd.EdgeColor = [0.82 0.85 0.89];
        lgd.Color = [1 1 1];
    end
    if isprop(lgd,'ItemHitFcn')
        isDefaultHit = isempty(lgd.ItemHitFcn) || ...
            (isa(lgd.ItemHitFcn,'function_handle') && ...
             contains(func2str(lgd.ItemHitFcn),'defaultItemHitCallback'));
        if isDefaultHit
            lgd.ItemHitFcn = @toggleLegendPeer;
        end
    end
end

function sz = ancestorGridSize(ax)
    sz = [1 1];
    if isa(ax.Parent,'matlab.graphics.layout.TiledChartLayout')
        sz = double(ax.Parent.GridSize);
    end
end

function toggleLegendPeer(~,event)
    if ~isprop(event,'Peer') && ~isfield(event,'Peer')
        return
    end
    peer = event.Peer;
    if isempty(peer) || ~all(isgraphics(peer))
        return
    end
    if strcmp(string(peer(1).Visible),"on")
        set(peer,'Visible','off');
    else
        set(peer,'Visible','on');
    end
end
