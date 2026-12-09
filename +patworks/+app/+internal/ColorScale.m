classdef ColorScale < handle
    %ColorScale - One colour bar for a stack of spectra views
    %   S = patworks.app.internal.ColorScale(PARENT, LIMITS, LABEL) puts a
    %   viridis colour bar with limits LIMITS ([low high]) and the label
    %   LABEL into the container PARENT. Place it beside a column of
    %   SpectraView panels (spanning their rows): it keeps the same header
    %   row and pixel gutters as the views, so the bar runs from the top of
    %   the first plot box to the bottom of the last one at any window
    %   size. Give the views ColorLimits=LIMITS so they map colours the
    %   same way.
    %
    %   Options:
    %       Tag - tag of the panel (the colorbar gets Tag+"Bar")
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       grid = uigridlayout(fig, [1 1]);
    %       s = patworks.app.internal.ColorScale(grid, [0 1], "analyte");
    %       disp(s.Colorbar.Label.String)
    %       delete(s); delete(fig)
    %
    %   See also patworks.app.internal.SpectraView, patworks.app.Preprocessing

    properties (SetAccess = private)
        Panel      % uigridlayout: an empty header row and the canvas
        Canvas     % uipanel holding the colour bar
        Axes       % Hidden axes that owns the colour bar
        Colorbar   % The colour bar
    end

    methods
        function obj = ColorScale(parent, limits, label, options)
            arguments
                parent
                limits (1,2) double {mustBeFinite}
                label (1,1) string = ""
                options.Tag (1,1) string = ""
            end
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            if limits(2) <= limits(1)
                limits = limits(1) + [-0.5 0.5];
            end
            grid = uigridlayout(parent, [2 1], 'RowHeight', {T.RowHeight, '1x'}, ...
                'Padding', [0 0 0 0], 'RowSpacing', 0, 'BackgroundColor', T.Background, ...
                'Tag', options.Tag);
            obj.Panel = grid;
            uilabel(grid, 'Text', '');
            obj.Canvas = uipanel(grid, 'BorderType', 'none', 'BackgroundColor', T.Background, ...
                'AutoResizeChildren', 'off');
            ax = axes(obj.Canvas, 'Visible', 'off', 'HitTest', 'off', 'PickableParts', 'none', ...
                'Units', 'normalized', 'Position', [0 0 1 1]);
            obj.Axes = ax;
            colormap(ax, patworks.plotting.internal.colorMap('viridis'));
            ax.CLim = limits;
            bar = colorbar(ax, 'FontName', S.FontName, 'FontSize', S.TiledAxesFontSize, ...
                'Tag', options.Tag + "Bar");
            bar.Label.String = label;
            obj.Colorbar = bar;
            obj.Canvas.SizeChangedFcn = @(~, ~) obj.layout();
            obj.layout();
        end

        function delete(obj)
            %DELETE - Remove the panel
            if ~isempty(obj.Panel) && isvalid(obj.Panel)
                delete(obj.Panel);
            end
        end
    end

    methods (Access = private)
        function layout(obj)
            % The bar spans the plot boxes: the same top and bottom gutters.
            if ~isvalid(obj) || isempty(obj.Colorbar) || ~isvalid(obj.Colorbar)
                return
            end
            T = patworks.app.internal.AppTheme;
            extent = obj.Canvas.InnerPosition(3:4);
            if any(extent < 20)
                extent = [T.ScaleWidth 640];   % not laid out yet
            end
            gutters = T.PlotGutters;
            height = max(extent(2) - gutters(2) - gutters(4), 20);
            obj.Colorbar.Position = [6 / extent(1), gutters(2) / extent(2), ...
                12 / extent(1), height / extent(2)];
        end
    end
end
