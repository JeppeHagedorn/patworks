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
    %   InfoLines=N (default 1) reserves N lines for the info line, set
    %   once: an info line longer than InfoWidth=W characters (default
    %   Inf) is broken at its " · " separators into the fewest lines (at
    %   most N) of at most W characters (breakInfo). The break depends on
    %   the text alone, never on a measured width, so it is the same at
    %   every window size (two scatter views side by side in a 1024 px
    %   window are about 250 px wide each: Explore). Text that needs more
    %   lines than N makes the longest of N lines as short as it can.
    %
    %   Methods:
    %       setTitle(H, TEXT), setInfo(H, TEXT) - change the text (only
    %                                             when it differs)
    %
    %   Properties (read-only): Title, Info (the text shown, unbroken),
    %   InfoLines, InfoWidth, TitleText and InfoText (the text objects; tags
    %   G+"Title" and G+"Info").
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
        InfoLines (1,1) double = 1
        InfoWidth (1,1) double = Inf
        TitleText
        InfoText
    end

    methods
        function obj = TileHeader(ax, options)
            arguments
                ax
                options.Title (1,1) string = ""
                options.Tag (1,1) string = ""
                options.InfoLines (1,1) double {mustBeInteger, mustBePositive} = 1
                options.InfoWidth (1,1) double {mustBePositive} = Inf
            end
            T = patworks.app.internal.AppTheme;
            obj.InfoLines = options.InfoLines;
            obj.InfoWidth = options.InfoWidth;
            % Blank lines (one for the title, InfoLines for the info): the
            % room the tiled layout reserves, set once and never changed.
            ax.TitleHorizontalAlignment = 'left';
            set(ax.Title, 'String', ' ', 'FontSize', T.FontSize, 'FontWeight', 'bold');
            set(ax.Subtitle, 'String', blankLines(obj.InfoLines), 'FontSize', T.HeaderFontSize - 1, ...
                'FontWeight', 'normal');
            common = {'Units', 'normalized', 'Position', [0 1 0], 'HorizontalAlignment', 'left', ...
                'VerticalAlignment', 'bottom', 'Interpreter', 'none', 'Clipping', 'off', ...
                'HitTest', 'off', 'PickableParts', 'none', 'HandleVisibility', 'off', ...
                'FontName', T.FontName, 'Margin', 1};
            % The info lines sit on the top edge of the plot; the title is
            % above them (its other lines are blank). A short info line
            % takes the first of the InfoLines (the rest blank), under the
            % title.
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
                obj.TitleText.String = [{char(value)}, repmat({char(160)}, 1, obj.InfoLines)];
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
                if obj.InfoLines == 1
                    obj.InfoText.String = char(value);
                else
                    lines = patworks.app.internal.TileHeader.breakInfo(value, obj.InfoLines, obj.InfoWidth);
                    lines(end + 1:obj.InfoLines) = string(char(160));
                    obj.InfoText.String = cellstr(lines);
                end
            end
        end

        function delete(obj)
            %DELETE - Remove the text objects (the axes stay)
            parts = [obj.TitleText, obj.InfoText];
            delete(parts(isgraphics(parts)));
        end
    end

    methods (Static)
        function lines = breakInfo(value, count, width)
            %breakInfo - Lines of an info line broken at its " · " separators
            %   LINES = TileHeader.breakInfo(TEXT, N, W): the fewest lines
            %   (at most N) that join the " · "-separated parts of TEXT in
            %   order with none longer than W characters (TEXT itself when
            %   it is that short); when N lines cannot, the N lines whose
            %   longest is as short as it can be. Of equal breaks the first
            %   is taken. A single part is never broken.
            arguments
                value (1,1) string
                count (1,1) double {mustBeInteger, mustBePositive}
                width (1,1) double {mustBePositive}
            end
            parts = split(value, " · ").';
            lines = value;
            if strlength(value) <= width || count == 1 || isscalar(parts)
                return
            end
            for n = 2:min(count, numel(parts))
                best = [];
                bestLongest = Inf;
                % Every way to cut the parts into N runs (few parts: a
                % handful of cuts).
                for cuts = reshape(nchoosek(1:numel(parts) - 1, n - 1).', n - 1, [])
                    edges = [0, cuts.', numel(parts)];
                    longest = 0;
                    for k = 1:n
                        longest = max(longest, strlength(strjoin(parts(edges(k) + 1:edges(k + 1)), " · ")));
                    end
                    if longest < bestLongest
                        bestLongest = longest;
                        best = edges;
                    end
                end
                lines = strings(1, n);
                for k = 1:n
                    lines(k) = strjoin(parts(best(k) + 1:best(k + 1)), " · ");
                end
                if bestLongest <= width
                    return
                end
            end
        end
    end
end

function value = blankLines(count)
    % COUNT lines of one space (a cell for more than one).
    if count == 1
        value = ' ';
    else
        value = repmat({' '}, 1, count);
    end
end
