function placeLegend(lgd, ax, boxSize, exclude)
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
    %   A corner that holds a sample costs more than one with a sample name
    %   and both limit lines (PointCost of chooseCorner): a legend over a
    %   single outlier hides the sample the plot is there to show.
    %
    %   placeLegend(..., EXCLUDE) never uses the corners EXCLUDE: only the
    %   tops of bars are weighed, so a plot of falling bars leaves out
    %   "southwest", the body of its first bar.
    %
    %   See also patworks.app.internal.ScatterView, patworks.app.Explore,
    %       patworks.app.Diagnostics

    arguments
        lgd
        ax
        boxSize (1,2) double {mustBePositive}
        exclude (1,:) string = strings(1, 0)
    end
    if isempty(lgd) || ~isgraphics(lgd) || ~isgraphics(ax)
        return
    end
    % The texts in the plot have the same pixel size on every system: so has
    % the plot area they are compared with, and the corner is the same too.
    corner = patworks.plotting.internal.chooseCorner(ax, BoxSize=boxSize, Exclude=exclude, PointCost=0.25, ...
        PlotSize=patworks.app.internal.AppTheme.points([360 260]));
    if ~strcmp(lgd.Location, corner)
        lgd.Location = corner;
    end
end
