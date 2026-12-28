classdef AppTheme
    %AppTheme - Chrome tokens shared by every PATworks app window
    %   T = patworks.app.internal.AppTheme holds the spacing, sizes, fonts
    %   and colours of app chrome (sidebar, buttons, labels, status bar), so
    %   that every window looks the same and a change is made once. Plots
    %   follow docs/VISUAL_STYLE.md and patworks.plotting.Style; this class
    %   covers what is around them (docs/design/GUI_SPEC.md, section 5) and
    %   the size of the text in them.
    %
    %   Text sizes: a control takes its FontSize in pixels, but axes, texts,
    %   legends, colour bars and the labels of constant lines take it in
    %   points, and a point is 1 pixel on Linux and 1.33 pixels on Windows.
    %   In an app window every size is meant in pixels, for a plot as for a
    %   control: give each text of a plot T.points(PIXELS), its axes
    %   T.styleAxes and its legend T.styleLegend. The exception is an axes
    %   made with uiaxes: its own FontUnits is 'pixels' (that of axes and
    %   nexttile is 'points'), so its tick labels, names and title are right
    %   as they are; its texts and its legend take points like all others.
    %   T.styleAxes and T.plotInPixels look at the unit of the axes.
    %
    %   Properties (constant):
    %       Spacing       - the 8 px grid unit
    %       RowHeight     - height of one control row (24 px)
    %       SidebarWidth  - width of the sidebar (340 px)
    %       StatusHeight  - height of the status bar
    %       WindowSize    - default window size [width height] (1280 x 800)
    %       OnlineMargin  - room left right of a window in MATLAB Online (170 px)
    %       MinPlotSize   - smallest plot area [width height] (480 x 300)
    %       HeadingHeight - height of a section heading row: 16 px above
    %                       the text, 4 px below with RowSpacing 4
    %       HelpWidth     - width of the help overlay (300 px)
    %       FontName, FontSize, HeaderFontSize, StatusFontSize, TitleFontSize
    %       CodeFontSize  - size of code text (11)
    %       Accent        - primary buttons and selection (#4E79A7)
    %       Error         - errors (coral #E15759)
    %       Warning       - dark amber text (#B26B00): an update past its
    %                       budget but within the worst case
    %       Heading       - section headings (#6B7280)
    %       ListSelection - tint of the selected list item (#DCE6F0)
    %       DensityLight, DensityDark - neutral ramp of a density image
    %                       (#E3E6EA to #6B7280)
    %       Excluded      - grey of the dashed excluded spectra (#6B7280)
    %       Border        - 1 px frame of overlays (#D0D5DB)
    %       Text, MutedText, Sidebar, StatusBackground, Background, Selection
    %
    %   Methods (static):
    %       windowPosition(SIZE) - [left bottom width height] of a window of
    %                              SIZE, centred and clamped to the screen
    %       heading(PARENT, TEXT) - a section header label
    %       codeFont()            - monospace font of this platform
    %       primary(BUTTON)       - style a button as the primary action
    %       wrappedHeight(TEXT, WIDTH) - pixel height of a row for TEXT
    %                              wrapped at WIDTH px (default: the
    %                              sidebar's inner width)
    %       points(PIXELS)        - the points a text of a plot needs to be
    %                              PIXELS high on this system
    %       styleAxes(AX, MODE)   - the PATworks style of an app plot
    %       styleLegend(LGD, SIZE, SAMPLE) - text size and size of the
    %                              line samples of a legend, in pixels
    %       plotInPixels(AX)      - point sizes that shared drawing code
    %                              gave the text in AX, as pixels
    %
    %   Example:
    %       T = patworks.app.internal.AppTheme;
    %       position = T.windowPosition(T.WindowSize);
    %
    %   See also patworks.app.internal.AppWindow, patworks.plotting.Style

    properties (Constant)
        Spacing = 8
        RowHeight = 24
        SidebarWidth = 340
        StatusHeight = 28
        HeadingHeight = 26
        HelpWidth = 300
        WindowSize = [1280 800]
        OnlineMargin = 170   % MATLAB Online's figure list right of a window (about 150 px on an iPad)
        MinPlotSize = [480 300]
        FontName = 'Helvetica'
        FontSize = 12
        HeaderFontSize = 11
        CodeFontSize = 11
        StatusFontSize = 11
        TitleFontSize = 16
        Accent = [78 121 167] / 255
        Error = [225 87 89] / 255
        Warning = [178 107 0] / 255
        Heading = [107 114 128] / 255
        ListSelection = [220 230 240] / 255
        DensityLight = [227 230 234] / 255
        DensityDark = [107 114 128] / 255
        Excluded = [107 114 128] / 255
        Border = [208 213 219] / 255
        Text = [0.13 0.15 0.18]
        MutedText = [0.42 0.45 0.50]
        Sidebar = [0.957 0.963 0.972]
        StatusBackground = [0.925 0.933 0.945]
        Background = [1 1 1]
        Selection = [0.13 0.13 0.13]
    end

    methods (Static)
        function [position, note] = windowPosition(windowSize, options)
            %windowPosition - Position of a window of the given size, centred on the screen
            %   POSITION = windowPosition([W H]) returns [left bottom W H] in
            %   pixels. A window larger than the screen is shrunk to fit it;
            %   without a usable screen size (a session without a display)
            %   the requested size is kept.
            %
            %   In MATLAB Online (Online=true; by default as MATLAB reports
            %   it) the column of figures on the right of the browser takes
            %   OnlineMargin px: the window is centred in the room left of
            %   it, so its right edge is never under that column. When that
            %   room is narrower than the 1024 px the layouts are made for,
            %   the window takes what fits and NOTE says so ("" otherwise).
            arguments
                windowSize (1,2) double {mustBePositive} = patworks.app.internal.AppTheme.WindowSize
                options.Online (1,1) logical = isOnline()
                options.Screen = get(groot, 'ScreenSize')
            end
            note = "";
            screen = double(options.Screen);
            usable = numel(screen) == 4 && screen(3) >= 640 && screen(4) >= 480;
            if ~usable
                position = [80 60 windowSize];
                return
            end
            margin = [40 70];   % room for a menu bar, dock or task bar
            if options.Online
                margin(1) = patworks.app.internal.AppTheme.OnlineMargin;
            end
            room = screen(3:4) - margin;
            windowSize = min(windowSize, room);
            % Centred in the room: in MATLAB Online the margin is all on the right.
            corner = screen(1:2) + max(0, floor((room - windowSize) / 2));
            if ~options.Online
                corner(1) = screen(1) + max(0, floor((screen(3) - windowSize(1)) / 2));
            end
            corner(2) = screen(2) + max(0, floor((screen(4) - windowSize(2)) / 2));
            position = [corner windowSize];
            if options.Online && windowSize(1) < 1024
                note = sprintf(['The window is %d px wide to stay clear of MATLAB Online''s figure ' ...
                    'list (the layouts are made for 1024 px or more): hide the list or widen the browser.'], ...
                    windowSize(1));
            end
        end

        function label = heading(parent, text)
            %heading - A section header: 11 px bold, #6B7280, at the bottom of its row
            %   Give its row HeadingHeight: with RowSpacing 4 that leaves
            %   16 px above the text and 4 px below it.
            T = patworks.app.internal.AppTheme;
            label = uilabel(parent, 'Text', text, 'FontName', T.FontName, ...
                'FontSize', T.HeaderFontSize, 'FontWeight', 'bold', 'FontColor', T.Heading, ...
                'VerticalAlignment', 'bottom');
        end

        function name = codeFont()
            %codeFont - Monospace font name for code text on this platform
            name = 'monospace';
            if ispc
                name = 'Consolas';
            elseif ismac
                name = 'Menlo';
            end
        end

        function primary(button)
            %primary - Style a button as the window's primary action (accent fill)
            T = patworks.app.internal.AppTheme;
            set(button, 'BackgroundColor', T.Accent, 'FontColor', [1 1 1], 'FontWeight', 'bold');
        end

        function height = wrappedHeight(text, width)
            %wrappedHeight - Pixel height of a row that holds TEXT wrapped at WIDTH px
            %   H = wrappedHeight(TEXT, WIDTH) counts the lines of TEXT (its
            %   own line breaks, and wrapping at WIDTH pixels at a generous
            %   average character width, so a line is never cut) and gives
            %   the height of a label row that shows them all (at least
            %   RowHeight). WIDTH defaults to the sidebar's inner width
            %   (SidebarWidth less its 2 x 2 x Spacing padding).
            %
            %   Give a wrapping label this fixed height rather than a 'fit'
            %   row: a 'fit' row is sized by the browser's measurement of
            %   the wrapped text, which a hidden window can take before it
            %   has its real size and keep until the next resize (the rows
            %   under it then sit lower than in a window resized to the
            %   same size; AppLayoutStabilityTest).
            arguments
                text
                width (1,1) double {mustBePositive} = ...
                    patworks.app.internal.AppTheme.SidebarWidth - 4 * patworks.app.internal.AppTheme.Spacing
            end
            T = patworks.app.internal.AppTheme;
            charWidth = 0.62 * T.FontSize;        % Helvetica averages about 0.5 em
            lineHeight = ceil(1.4 * T.FontSize);
            parts = splitlines(join(string(text), newline));
            perLine = max(1, floor(width / charWidth));
            count = sum(max(1, ceil(strlength(parts) / perLine)));
            height = max(T.RowHeight, count * lineHeight + 4);
        end

        function value = points(pixels, perInch)
            %points - The points a text of a plot needs to be PIXELS high
            %   P = points(PIXELS) converts text sizes from pixels, the unit
            %   of the controls, to points, the unit of axes, texts, legends
            %   and colour bars: the same number at 72 pixels per inch
            %   (Linux), three quarters of it at 96 (Windows). PERINCH is
            %   the ScreenPixelsPerInch of this system by default.
            arguments
                pixels double {mustBePositive}
                perInch (1,1) double {mustBePositive} = get(groot, 'ScreenPixelsPerInch')
            end
            value = pixels * 72 / perInch;
        end

        function styleAxes(ax, mode)
            %styleAxes - The PATworks style of a plot in an app window
            %   patworks.plotting.internal.styleAxes(AX, Mode=MODE,
            %   Compact=true) with the tick labels (12) in pixels, for
            %   axes in points as for uiaxes, which are in pixels; labels
            %   and titles without a size of their own follow them.
            arguments
                ax
                mode (1,1) string
            end
            patworks.plotting.internal.styleAxes(ax, Mode=mode, Compact=true);
            for a = reshape(ax, 1, [])
                a.FontSize = inOwnUnit(a, patworks.plotting.Style.TiledAxesFontSize);
            end
        end

        function styleLegend(lgd, fontSize, lineSample)
            %styleLegend - Text size and line samples of a legend, in pixels
            %   styleLegend(LGD, FONTSIZE, [WIDTH HEIGHT]): the sample of a
            %   line or marker has MATLAB's size (30 x 18) by default. Call
            %   it after enableInteractiveLegend, which sets a size in
            %   points: styleLegend(LGD, LGD.FontSize) makes that pixels.
            arguments
                lgd (1,1)
                fontSize (1,1) double {mustBePositive}
                lineSample (1,2) double {mustBePositive} = [30 18]
            end
            lgd.FontSize = patworks.app.internal.AppTheme.points(fontSize);
            lgd.ItemTokenSize = patworks.app.internal.AppTheme.points(lineSample);
        end

        function measureLegend(lgd)
            %measureLegend - Lay a legend out for the entries it has now
            %   measureLegend(LGD): call it after entries of a legend were
            %   added or renamed. On Linux, so in MATLAB Online too, MATLAB
            %   R2026b keeps the column widths and row heights it measured
            %   first, even for a new legend on the same axes, and longer or
            %   added entries overlap. Reading the position lays the legend
            %   out with the sizes it kept; another number of columns and
            %   back then measures the entries. Neither step does it alone.
            arguments
                lgd (1,1)
            end
            lgd.Position;
            mode = lgd.NumColumnsMode;
            columns = lgd.NumColumns;
            lgd.NumColumns = columns + 1;
            lgd.NumColumns = columns;
            lgd.NumColumnsMode = mode;
        end

        function plotInPixels(ax)
            %plotInPixels - Take the point sizes of the text in AX as pixels
            %   plotInPixels(AX) is for axes that drawing code shared with
            %   the figures has filled (patworks.validation.internal), and
            %   for new or reset axes: the tick labels, texts, labels of
            %   constant lines and the legend keep the number of their size,
            %   in pixels instead of points. Titles and axis labels follow
            %   the axes; what is in pixels already (the tick labels of
            %   uiaxes) keeps its size. Call it once after each draw or
            %   reset; a second call would make the text smaller again.
            arguments
                ax
            end
            T = patworks.app.internal.AppTheme;
            if T.points(1) == 1
                return
            end
            for a = reshape(ax, 1, [])
                followers = [a.Title; a.Subtitle; a.XLabel; a.YLabel; a.ZLabel];
                parts = [findall(a, 'Type', 'text'); findall(a, 'Type', 'constantline')];
                keep = true(size(parts));
                sizes = zeros(size(parts));
                for k = 1:numel(parts)
                    keep(k) = ~any(parts(k) == followers);
                    sizes(k) = parts(k).FontSize;
                end
                lgd = a.Legend;
                if ~isempty(lgd)
                    legendSize = lgd.FontSize;
                end
                % Read first: a size may follow that of the axes.
                a.FontSize = inOwnUnit(a, a.FontSize);
                for k = reshape(find(keep), 1, [])
                    parts(k).FontSize = inOwnUnit(parts(k), sizes(k));
                end
                if ~isempty(lgd)
                    T.styleLegend(lgd, legendSize);
                end
            end
        end
    end
end

function value = inOwnUnit(handle, pixels)
    % The FontSize that makes the text of HANDLE PIXELS high: points, unless
    % its unit is pixels (uiaxes). Rulers and constant lines have no
    % FontUnits; theirs is the point.
    value = pixels;
    if ~isprop(handle, 'FontUnits') || ~strcmp(handle.FontUnits, 'pixels')
        value = patworks.app.internal.AppTheme.points(pixels);
    end
end

function tf = isOnline()
    % True in MATLAB Online (false where that cannot be told).
    tf = false;
    try
        tf = logical(matlab.internal.environment.context.isMATLABOnline);
    catch
        % An internal function that moved or is missing: a desktop session.
    end
end
