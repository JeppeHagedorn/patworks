classdef ColorScale < handle
    %ColorScale - One colour bar for a stack of spectra views
    %   S = patworks.app.internal.ColorScale(AXES, LIMITS, LABEL) adds a
    %   viridis colour bar with limits LIMITS ([low high]) and the label
    %   LABEL to the views whose axes are AXES (one or more axes of the
    %   same tiled chart layout). The bar belongs to the last axes and sits
    %   in the layout's east tile, so it spans the whole stack; every axes
    %   gets the same colormap and colour limits. Give the views
    %   ColorLimits=LIMITS so their lines map colours the same way.
    %
    %   Options:
    %       Tag  - tag of the colour bar
    %       Tile - "east" (default: a vertical bar beside the whole stack),
    %              "south" (a horizontal bar under the last axes, for a
    %              scale that only the bottom view uses; the axes keep
    %              their common width) or "north" (a horizontal bar above
    %              the layout, for a scale of the top views that must not
    %              take width from them, as Explore's two scatter views)
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       stack = tiledlayout(uipanel(fig, Position=[1 1 560 420]), 2, 1);
    %       axesPair = [nexttile(stack), nexttile(stack)];
    %       s = patworks.app.internal.ColorScale(axesPair, [0 1], "analyte");
    %       disp(s.Colorbar.Label.String)
    %       delete(s); delete(fig)
    %
    %   See also patworks.app.internal.SpectraView, patworks.app.Preprocessing

    properties (SetAccess = private)
        Axes       % Axes that share the colour limits
        Colorbar   % The colour bar (east tile of the layout)
    end

    methods
        function obj = ColorScale(axesList, limits, label, options)
            arguments
                axesList
                limits (1,2) double {mustBeFinite}
                label (1,1) string = ""
                options.Tag (1,1) string = ""
                options.Tile (1,1) string {mustBeMember(options.Tile, ["east" "south" "north"])} = "east"
            end
            S = patworks.plotting.Style;
            T = patworks.app.internal.AppTheme;
            if limits(2) <= limits(1)
                limits = limits(1) + [-0.5 0.5];
            end
            axesList = reshape(axesList, 1, []);
            obj.Axes = axesList;
            map = patworks.plotting.internal.colorMap('viridis');
            for ax = axesList
                colormap(ax, map);
                ax.CLim = limits;
            end
            owner = axesList(end);
            bar = colorbar(owner, 'FontName', S.FontName, 'FontSize', T.points(S.TiledAxesFontSize), ...
                'Tag', options.Tag);
            if isa(owner.Parent, 'matlab.graphics.layout.TiledChartLayout')
                bar.Layout.Tile = char(options.Tile);
            end
            bar.Label.String = label;
            obj.Colorbar = bar;
        end

        function delete(obj)
            %DELETE - Remove the colour bar
            if ~isempty(obj.Colorbar) && isvalid(obj.Colorbar)
                delete(obj.Colorbar);
            end
        end

        function setLimits(obj, limits)
            %setLimits - New colour limits for every axes of the stack
            arguments
                obj
                limits (1,2) double {mustBeFinite}
            end
            if limits(2) <= limits(1)
                limits = limits(1) + [-0.5 0.5];
            end
            for ax = obj.Axes
                if isvalid(ax)
                    ax.CLim = limits;
                end
            end
        end
    end
end
