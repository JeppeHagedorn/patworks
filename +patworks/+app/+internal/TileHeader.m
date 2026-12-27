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
    %   Layout=L, the tiled layout of AX when AX is its only tile, lets the
    %   title of L reserve the room; the axes then have no title of their
    %   own. For a plot with a colour bar in a tile beside it: MATLAB
    %   measures the title of an axes in the units of its data, and of 80
    %   openings of such a plot 21 kept the measure of a smaller one (60 px
    %   too much room until the next resize), with Layout=L none.
    %
    %   InfoLines=N (default 1) reserves N lines for the info line, set
    %   once; with InfoWidth=W (characters, default Inf) no line of it is
    %   longer than W: it is broken into the fewest lines (at most N) at
    %   its " · " separators, inside a part at " → " and then at spaces
    %   (breakInfo). Text that needs more than N lines ends in "…" on the
    %   last line (Shortened is true; Info keeps it whole). The break
    %   depends on the text alone, never on a measured width, so it is the
    %   same at every window size (two scatter views side by side in a
    %   1024 px window are about 250 px wide each: Explore). With N > 1
    %   the reserved lines and the title's padding use the title's font
    %   size, so the title stays inside the room the layout reserves.
    %
    %   HalfWidth and FullWidth (constant) are the InfoWidth of a plot that
    %   shares its row with another and of a plot as wide as the window:
    %   the longest line that ends before the axes toolbar (the "..."
    %   button above the top right corner) in a 1024 px window, whose plots
    %   are about 250 and 570 px wide. Both were measured on Windows when
    %   its plot text was a third larger than now (about 5.9 px a
    %   character); at the present size, the same number of pixels on every
    %   system (AppTheme.points), such a line leaves some room. A line that
    %   is too long runs under the button, into the next plot or out of the
    %   window; ScatterView takes HalfWidth unless told otherwise.
    %
    %   Methods:
    %       setTitle(H, TEXT), setInfo(H, TEXT) - change the text (only
    %                                             when it differs)
    %       setFrame(H, TF) - hide (false) or show the axis lines, labels
    %                         and grid of AX around a prompt. Not the
    %                         Visible of AX: the layout gives hidden axes
    %                         no room for a title, so the axes grew over it
    %                         and the title lay on the plot above
    %
    %   Properties (read-only): Title, Info (the text given, unbroken),
    %   Shortened (true when the lines shown end in "…"), InfoLines,
    %   InfoWidth, TitleText and InfoText (the text objects; tags G+"Title"
    %   and G+"Info").
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       ax = axes(fig);
    %       h = patworks.app.internal.TileHeader(ax, Title="Cross-validation", Tag="Curve");
    %       setInfo(h, "PLS · 5 splits");
    %       delete(fig)
    %
    %   See also patworks.app.internal.ScatterView, patworks.app.Model

    properties (Constant)
        HalfWidth = 36   % InfoWidth of one of two plots side by side
        FullWidth = 90   % InfoWidth of a plot as wide as the window
    end

    properties (SetAccess = private)
        Title (1,1) string = ""
        Info (1,1) string = ""
        InfoLines (1,1) double = 1
        InfoWidth (1,1) double = Inf
        Shortened (1,1) logical = false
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
                options.Layout = []
            end
            T = patworks.app.internal.AppTheme;
            obj.InfoLines = options.InfoLines;
            obj.InfoWidth = options.InfoWidth;
            % Blank lines (one for the title, InfoLines for the info): the
            % room the tiled layout reserves, set once and never changed.
            % The title text is padded with InfoLines blank lines at its
            % own size; more than one reserved line takes that size too,
            % so the padded title ends where the reserved room does (at
            % the info size, three lines left it about 7 px above).
            ax.TitleHorizontalAlignment = 'left';
            reserveSize = T.points(T.HeaderFontSize - 1);
            if obj.InfoLines > 1
                reserveSize = T.points(T.FontSize);
            end
            if isempty(options.Layout)
                set(ax.Title, 'String', ' ', 'FontSize', T.points(T.FontSize), 'FontWeight', 'bold');
                set(ax.Subtitle, 'String', blankLines(obj.InfoLines), 'FontSize', reserveSize, ...
                    'FontWeight', 'normal');
            else
                ax.Title.String = '';
                ax.Subtitle.String = '';
                % One line less: the layout adds a gap of about a line
                % around its title.
                title(options.Layout, blankLines(obj.InfoLines), 'FontSize', T.points(T.FontSize), ...
                    'FontWeight', 'bold');
            end
            common = {'Units', 'normalized', 'Position', [0 1 0], 'HorizontalAlignment', 'left', ...
                'VerticalAlignment', 'bottom', 'Interpreter', 'none', 'Clipping', 'off', ...
                'HitTest', 'off', 'PickableParts', 'none', 'HandleVisibility', 'off', ...
                'FontName', T.FontName, 'Margin', 1};
            % The info lines sit just above the top edge of the plot (2 px in
            % a plot 250 px high: on Windows a descender met the frame); the
            % title is above them (its other lines are blank). A short info
            % line takes the first of the InfoLines (the rest blank), under
            % the title.
            obj.InfoText = text(ax, 0, 1, '', common{:}, 'Position', [0 1.008 0], 'FontSize', T.points(T.HeaderFontSize - 1), ...
                'FontWeight', 'normal', 'Color', T.MutedText, 'Tag', options.Tag + "Info");
            obj.TitleText = text(ax, 0, 1, '', common{:}, 'FontSize', T.points(T.FontSize), ...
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
                if obj.InfoLines == 1 && isinf(obj.InfoWidth)
                    obj.InfoText.String = char(value);
                else
                    [lines, obj.Shortened] = patworks.app.internal.TileHeader.breakInfo( ...
                        value, obj.InfoLines, obj.InfoWidth);
                    lines(end + 1:obj.InfoLines) = string(char(160));
                    obj.InfoText.String = cellstr(lines);
                end
            end
        end

        function setFrame(obj, shown)
            %setFrame - The axis lines, labels and grid of the plot, or nothing around a prompt
            arguments
                obj
                shown (1,1) logical
            end
            ax = ancestor(obj.TitleText, 'axes');
            state = matlab.lang.OnOffSwitchState(shown);
            ax.XAxis.Visible = state;
            ax.YAxis.Visible = state;
            set(ax, 'Box', state, 'XGrid', state, 'YGrid', state);
        end

        function delete(obj)
            %DELETE - Remove the text objects (the axes stay)
            parts = [obj.TitleText, obj.InfoText];
            delete(parts(isgraphics(parts)));
        end
    end

    methods (Static)
        function [lines, shortened] = breakInfo(value, count, width)
            %breakInfo - Lines of at most W characters of an info line
            %   [LINES, SHORTENED] = TileHeader.breakInfo(TEXT, N, W): the
            %   fewest lines (at most N) of at most W characters that hold
            %   TEXT, the longest as short as it can be (of equal breaks the
            %   first). Lines break at the " · " separators; a part longer
            %   than W breaks at " → " (the arrow ends the line) and then
            %   at spaces; a word longer than W - 2 is cut. When N lines
            %   cannot keep the parts whole, every part breaks at " → " and
            %   at spaces. Text that still needs more than N lines fills N
            %   lines and the last ends in "…" (SHORTENED true). TEXT itself
            %   when it has at most W characters.
            arguments
                value (1,1) string
                count (1,1) double {mustBeInteger, mustBePositive}
                width (1,1) double {mustBePositive}
            end
            lines = value;
            shortened = false;
            if strlength(value) <= width
                return
            end
            width = max(width, 3);   % room for a word piece and " →"
            for fine = [false, true]
                [texts, joins] = infoAtoms(value, width, fine);
                if greedyLines(texts, joins, width, numel(texts)) <= count
                    lines = balancedLines(texts, joins, width, count);
                    return
                end
            end
            % Too long for COUNT lines: fill them; the last ends in "…"
            % after its last whole word (a word is cut only when it is the
            % only one), without a separator before the "…".
            [~, lines] = greedyLines(texts, joins, width, count);
            last = lines(end);
            cut = extractBefore(last, width);
            if extractBetween(last, width, width) ~= " "
                whole = regexprep(cut, '\s+\S*$', '');
                if strlength(whole) > 0
                    cut = whole;
                end
            end
            cut = regexprep(cut, '[\s·→]+$', '');
            lines(end) = cut + "…";
            shortened = true;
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

function [texts, joins] = infoAtoms(value, width, fine)
    % The pieces a line may break between, and the text that joins each
    % piece to the one before (" · ", " → ", " " or "", for a cut word).
    % Parts of at most WIDTH characters stay whole unless FINE.
    texts = strings(1, 0);
    joins = strings(1, 0);
    parts = split(value, " · ").';
    for p = 1:numel(parts)
        join = " · ";
        if p == 1
            join = "";
        end
        if ~fine && strlength(parts(p)) <= width
            texts(end + 1) = parts(p); %#ok<AGROW>
            joins(end + 1) = join; %#ok<AGROW>
            continue
        end
        steps = split(parts(p), " → ").';
        for s = 1:numel(steps)
            if s > 1
                join = " → ";
            end
            words = split(steps(s), " ").';
            for w = 1:numel(words)
                if w > 1
                    join = " ";
                end
                word = words(w);
                % Every piece leaves room for a " →" after it.
                while strlength(word) > width - 2
                    texts(end + 1) = extractBefore(word, width - 1); %#ok<AGROW>
                    joins(end + 1) = join; %#ok<AGROW>
                    word = extractAfter(word, width - 2);
                    join = "";
                end
                texts(end + 1) = word; %#ok<AGROW>
                joins(end + 1) = join; %#ok<AGROW>
            end
        end
    end
end

function text = joinAtoms(texts, joins, first, last)
    % Pieces FIRST..LAST on one line; a line before a " → " ends in " →".
    text = texts(first);
    for k = first + 1:last
        text = text + joins(k) + texts(k);
    end
    if last < numel(texts) && joins(last + 1) == " → "
        text = text + " →";
    end
end

function [count, lines] = greedyLines(texts, joins, width, limit)
    % Fill lines of at most WIDTH characters in order, at most LIMIT of
    % them (the last takes the rest); COUNT is the number of lines that
    % fill would need without the limit, when it fits, else LIMIT + 1.
    lines = strings(1, 0);
    first = 1;
    m = numel(texts);
    while first <= m
        last = first;
        while last < m && strlength(joinAtoms(texts, joins, first, last + 1)) <= width
            last = last + 1;
        end
        if numel(lines) + 1 == limit
            last = m;
        end
        lines(end + 1) = joinAtoms(texts, joins, first, last); %#ok<AGROW>
        first = last + 1;
    end
    count = numel(lines);
    if count == limit && strlength(lines(end)) > width
        count = limit + 1;
    end
end

function lines = balancedLines(texts, joins, width, count)
    % The fewest lines (at most COUNT) whose longest has at most WIDTH
    % characters, that longest as short as it can be (dynamic programme
    % over the breaks; the first of equal breaks).
    m = numel(texts);
    span = inf(m, m);
    for i = 1:m
        for j = i:m
            span(i, j) = strlength(joinAtoms(texts, joins, i, j));
        end
    end
    for n = 1:min(count, m)
        cost = inf(n, m);
        origin = zeros(n, m);
        cost(1, :) = span(1, :);
        for k = 2:n
            for j = k:m
                for i = k:j
                    value = max(cost(k - 1, i - 1), span(i, j));
                    if value < cost(k, j)
                        cost(k, j) = value;
                        origin(k, j) = i;
                    end
                end
            end
        end
        if cost(n, m) <= width
            lines = strings(1, n);
            last = m;
            for k = n:-1:1
                first = 1;
                if k > 1
                    first = origin(k, last);
                end
                lines(k) = joinAtoms(texts, joins, first, last);
                last = first - 1;
            end
            return
        end
    end
    lines = joinAtoms(texts, joins, 1, m);
end
