function handles = annotatePoints(ax,x,y,labels,options)
    %annotatePoints - Write labels next to points on an axes
    %   H = patworks.plotting.annotatePoints(AX, X, Y, LABELS) writes each
    %   label at its (X, Y) point and returns the text handles; labelling
    %   stops at the shortest input. Lower-level helper used by the plotting
    %   classes and the inspectors.
    %
    %   Options:
    %       FontSize   - points (default 10)
    %       Offset     - [dx dy] offset in points (default [0 0])
    %       Color      - text color (default 'black')
    %       FontWeight - 'normal' (default) or 'bold'
    %
    %   Example:
    %       [fig, ax] = patworks.plotting.setupFigure(Visible="off");
    %       scatter(ax, 1:3, [2 1 3]);
    %       h = patworks.plotting.annotatePoints(ax, 1:3, [2 1 3], ["A" "B" "C"], Offset=[4 4]);
    %       close(fig);
    %
    %   See also ScoresPlot, DistancesPlot
    arguments
        ax
        x {mustBeNumeric,mustBeReal,mustBeFinite}
        y {mustBeNumeric,mustBeReal,mustBeFinite}
        labels
        options.FontSize (1,1) {mustBeNumeric,mustBePositive} = 10
        options.Offset (1,2) {mustBeNumeric,mustBeReal,mustBeFinite} = [0 0]
        options.Color = 'black'
        options.FontWeight {mustBeTextScalar} = 'normal'
    end
    S = patworks.plotting.Style;
    labels = string(labels);
    count = min([numel(x) numel(y) numel(labels)]);
    handles = gobjects(count,1);
    for index = 1:count
        handles(index) = text(ax,x(index),y(index),labels(index), ...
            'FontName',S.FontName,'FontSize',options.FontSize, ...
            'Color',options.Color,'FontWeight',options.FontWeight, ...
            'Interpreter','none','PickableParts','none','HitTest','off');
        if any(options.Offset~=0)
            handles(index).Units = 'points';
            handles(index).Position(1:2) = handles(index).Position(1:2)+options.Offset;
            handles(index).Units = 'data';
        end
    end
end
