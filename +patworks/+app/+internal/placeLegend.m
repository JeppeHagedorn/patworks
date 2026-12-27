function placeLegend(lgd, ax, boxSize)
    %placeLegend - Move an inside legend to the corner its plot leaves clearest
    %   patworks.app.internal.placeLegend(LGD, AX, [WIDTH HEIGHT]) puts the
    %   legend LGD in the corner of the axes AX that the drawn points and
    %   lines leave clearest in the current view
    %   (patworks.plotting.internal.chooseCorner; WIDTH and HEIGHT are about
    %   the share of the axes the legend takes). The rule of every app plot
    %   with a legend inside: called after each draw and, from the axes'
    %   LimitsChangedFcn, after each zoom or pan; the location is set only
    %   when it changes. Never MATLAB's "best": the browser places that
    %   legend while a window gets its size, so a window opened at a size
    %   could show it in another corner than one resized to it.
    %
    %   See also patworks.app.internal.ScatterView, patworks.app.Explore,
    %       patworks.app.Diagnostics

    arguments
        lgd
        ax
        boxSize (1,2) double {mustBePositive}
    end
    if isempty(lgd) || ~isgraphics(lgd) || ~isgraphics(ax)
        return
    end
    corner = patworks.plotting.internal.chooseCorner(ax, BoxSize=boxSize);
    if ~strcmp(lgd.Location, corner)
        lgd.Location = corner;
    end
end
