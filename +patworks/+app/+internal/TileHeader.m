classdef TileHeader < handle
    %TileHeader - Title and info line of an app plot whose text never changes the layout
    %   H = patworks.app.internal.TileHeader(AX, Title=T, Tag=G) gives the
    %   axes AX (a tile of a tiled layout) a bold title and a muted info
    %   line under it, left-aligned above the plot, like a title and a
    %   subtitle. The text is drawn by two text objects anchored at the top
    %   left corner of the axes; the axes' own Title and Subtitle hold one
    %   blank line each, set once, so they reserve the same room.
    %
    %   Why: a tiled layout measures the titles and subtitles of its tiles.
    %   When one of them changed while a hidden app window was still
    %   receiving its first size (its plot panel starts at a placeholder
    %   size), the layout sometimes kept a stale measurement: a band of
    %   about 30 px under the title that only a resize removed (the
    %   intermittent app gallery resize failure of Model and
    %   Classification; tools/probeAppLayout shows it). Text that the layout
    %   does not measure can change at any time.
    %
    %   Methods:
    %       setTitle(H, TEXT), setInfo(H, TEXT) - change the text (only
    %                                             when it differs)
    %
    %   Properties (read-only): Title, Info (the text shown), TitleText and
    %   InfoText (the text objects; tags G+"Title" and G+"Info").
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       ax = axes(fig);
    %       h = patworks.app.internal.TileHeader(ax, Title="Cross-validation", Tag="Curve");
    %       setInfo(h, "PLS · 5 splits");
    %       delete(fig)
    %
    %   See also patworks.app.internal.ScatterView, patworks.app.Model

    properties (SetAccess = private)
        Title (1,1) string = ""
        Info (1,1) string = ""
        TitleText
        InfoText
    end

    methods
        function obj = TileHeader(ax, options)
            arguments
                ax
                options.Title (1,1) string = ""
                options.Tag (1,1) string = ""
            end
            T = patworks.app.internal.AppTheme;
            % One blank line each: the room the tiled layout reserves, set
            % once and never changed.
            ax.TitleHorizontalAlignment = 'left';
            set(ax.Title, 'String', ' ', 'FontSize', T.FontSize, 'FontWeight', 'bold');
            set(ax.Subtitle, 'String', ' ', 'FontSize', T.HeaderFontSize - 1, 'FontWeight', 'normal');
            common = {'Units', 'normalized', 'Position', [0 1 0], 'HorizontalAlignment', 'left', ...
                'VerticalAlignment', 'bottom', 'Interpreter', 'none', 'Clipping', 'off', ...
                'HitTest', 'off', 'PickableParts', 'none', 'HandleVisibility', 'off', ...
                'FontName', T.FontName, 'Margin', 1};
            % The info line sits on the top edge of the plot; the title is
            % a line above it (its second line is blank).
            obj.InfoText = text(ax, 0, 1, '', common{:}, 'FontSize', T.HeaderFontSize - 1, ...
                'FontWeight', 'normal', 'Color', T.MutedText, 'Tag', options.Tag + "Info");
            obj.TitleText = text(ax, 0, 1, '', common{:}, 'FontSize', T.FontSize, ...
                'FontWeight', 'bold', 'Color', T.Text, 'Tag', options.Tag + "Title");
            obj.setTitle(options.Title);
        end

        function setTitle(obj, value)
            %setTitle - The bold title (drawn only when it changes)
            arguments
                obj
                value (1,1) string
            end
            if value ~= obj.Title || isempty(obj.TitleText.String)
                obj.Title = value;
                obj.TitleText.String = {char(value), char(160)};
            end
        end

        function setInfo(obj, value)
            %setInfo - The muted info line under the title (drawn only when it changes)
            arguments
                obj
                value (1,1) string
            end
            if value ~= obj.Info
                obj.Info = value;
                obj.InfoText.String = char(value);
            end
        end

        function delete(obj)
            %DELETE - Remove the text objects (the axes stay)
            parts = [obj.TitleText, obj.InfoText];
            delete(parts(isgraphics(parts)));
        end
    end
end
