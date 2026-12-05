function handles = annotatePoints(ax,x,y,labels,options)
    %annotatePoints - Add sample labels at supplied plot coordinates
    %   H = annotatePoints(AX,X,Y,LABELS) labels corresponding points.
    %   Like Python zip, labeling stops at the shortest input.
    %
    %   H = annotatePoints(...,FontSize=8,Offset=[5 5]) adds a display offset
    %   in points. Color and FontWeight set native text appearance.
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
