function [fig, ax, owns] = canvas(parent, shape, visible)
    %canvas - New styled figure, or the caller's axes when PARENT is given
    %   SHAPE is "spectral" (10.8 x 4.8 in), "square" (6.4 x 6.0 in) or
    %   "wide" (8.6 x 5.0 in).
    arguments
        parent
        shape (1,1) string {mustBeMember(shape, ["spectral","square","wide"])}
        visible (1,1) string {mustBeMember(visible, ["on","off"])} = "on"
    end
    modes = struct('spectral', "spectral", 'square', "scatter", 'wide', "default");
    if ~isempty(parent)
        if ~isscalar(parent) || ~isgraphics(parent, 'axes')
            error('patworks:plot:Parent', 'Parent must be one axes handle.');
        end
        ax = parent;
        fig = ancestor(ax, 'figure');
        owns = false;
        patworks.plotting.internal.styleAxes(ax, Mode=modes.(shape));
    else
        sizes = struct('spectral', [10.8 4.8], 'square', [6.4 6.0], 'wide', [8.6 5.0]);
        [fig, ax] = patworks.plotting.setupFigure(FigSize=sizes.(shape), ...
            Visible=visible, Mode=modes.(shape));
        owns = true;
    end
    hold(ax, 'on');
end
