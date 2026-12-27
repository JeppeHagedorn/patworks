function finish(ax, titleText, subtitleText, xText, yText)
    %finish - Title, subtitle and axis labels in the house style
    %   The title says what is shown; the subtitle says of what (model,
    %   preprocessing, data, n). Empty texts are skipped. A subtitle wider
    %   than the figure or the tile continues on a second line, broken at
    %   one of its "  ·  " separators; a y label longer than the height is
    %   broken at a space, outside its brackets when these fit on a line.
    %   Without that, the figure edge cuts the text.
    arguments
        ax
        titleText (1,1) string
        subtitleText (1,1) string = ""
        xText (1,1) string = ""
        yText (1,1) string = ""
    end
    S = patworks.plotting.Style;
    room = textRoom(ax);
    if strlength(xText) > 0
        xlabel(ax, xText, 'FontName', S.FontName, 'Interpreter', 'none');
    end
    if strlength(yText) > 0
        width = room(2) / (0.45 * 1.1 * ax.FontSize);
        hard = string(char(160));
        if all(strlength(regexp(yText, '\([^()]*\)', 'match')) <= width)
            yText = regexprep(yText, ' (?=[^()]*\))', hard);   % keep "(% Plato)" in one piece
        end
        yText = replace(twoLines(yText, " ", width), hard, " ");
        ylabel(ax, yText, 'FontName', S.FontName, 'Interpreter', 'none');
    end
    if strlength(subtitleText) > 0
        subtitleText = twoLines(subtitleText, "  ·  ", room(1) / (0.47 * (S.AnnotationFontSize + 1)));
        [t, s] = title(ax, titleText, subtitleText, 'Interpreter', 'none');
        s.FontWeight = 'normal';
        s.Color = [0.38 0.38 0.38];
        s.FontSize = S.AnnotationFontSize + 1;
        s.Interpreter = 'none';
    else
        t = title(ax, titleText, 'Interpreter', 'none');
    end
    t.FontWeight = 'bold';
    t.FontSize = S.TitleFontSize;
    t.FontName = S.FontName;
    ax.TitleHorizontalAlignment = 'left';
end

function text = twoLines(text, separator, width)
    % TEXT broken at the last SEPARATOR that keeps line 1 within WIDTH characters.
    if strlength(text) <= width || contains(text, newline)
        return
    end
    pieces = reshape(split(text, separator), 1, []);
    if isscalar(pieces)
        return
    end
    ends = cumsum(strlength(pieces) + strlength(separator)) - strlength(separator);
    first = min(max(1, nnz(ends <= width)), numel(pieces) - 1);
    text = strjoin(pieces(1:first), separator) + newline + strjoin(pieces(first+1:end), separator);
end

function room = textRoom(ax)
    % Width and height in points for the subtitle and the y label: from the
    % left edge of the axes to the edge of the figure (or panel), or the
    % share of its tile in a tiled layout.
    share = [1 1];
    node = ax;
    tiled = isa(ax.Parent, 'matlab.graphics.layout.TiledChartLayout');
    while isa(node.Parent, 'matlab.graphics.layout.TiledChartLayout')
        tiles = max(1, double(node.Parent.GridSize));
        share = share .* min(1, fliplr(double(node.Layout.TileSpan) ./ tiles));
        node = node.Parent;
    end
    container = node.Parent;
    if isempty(container) || ~isprop(container, 'Position')
        container = ancestor(ax, 'figure');
    end
    points = 72 / get(groot, 'ScreenPixelsPerInch');
    box = points * getpixelposition(container);
    if tiled
        room = box(3:4) .* share - [60 0];   % 60: the ticks and the y label
    else
        own = points * getpixelposition(ax);
        height = own(4) / 0.8;
        if string(ax.Units) == "normalized" && string(ax.PositionConstraint) == "outerposition"
            % The axes shrink for long labels; their outer frame does not.
            height = ax.OuterPosition(4) * box(4);
        end
        % Long row labels move the drawn axes to the right, which the
        % position shows only after the layout: about half the font size
        % per character, and at most 60 % of the figure.
        labels = strlength(reshape(string(ax.YTickLabel), [], 1));
        left = max(own(1), min(0.6 * box(3), 0.5 * ax.FontSize * max([0; labels]) + 10));
        room = [box(3) - left, min(box(4), height)];
    end
end
