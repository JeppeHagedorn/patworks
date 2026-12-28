classdef ScatterView < handle
    %ScatterView - Sample scatter of a PATworks app: cohorts, colours, selection, limits
    %   V = patworks.app.internal.ScatterView(AX, Name=Value) draws a sample
    %   map in the axes AX (for example a tile of the window's tiledlayout):
    %   scores, an embedding, or two diagnostics against each other.
    %   setPoints(V, X, Y, COHORT, NAMES) shows one point per sample, one
    %   scatter object per cohort, so the marker tells the cohort apart
    %   (calibration circles, test squares, validation triangles, as
    %   patworks.plot.internal.roleStyle gives them). setColors(V, RGB)
    %   colours each point (n-by-3; [] = the cohort colours); the window
    %   maps classes or values to colours and names them with setKeys.
    %   Every point stays drawn; nothing is subsampled.
    %
    %   The selection (highlight) is a dark ring around each selected point
    %   with its name on its clearest side (at most MaxLabels names; left
    %   of a point near the right edge). Limits are coral
    %   and dashed: setLimitCurve draws a curve (a confidence ellipse),
    %   setLimitLines a vertical and a horizontal limit; setSecondCurve a
    %   second limit curve, coral and dotted, with its own legend entry
    %   (the prediction ellipse beside the calibration one). setZeroLines draws
    %   dotted lines through the origin (or one of them). setDiagonal draws
    %   the grey 1:1 line and gives both axes one range (predicted against
    %   reference). setAxisScale and setAxisLimits fix log axes and limits
    %   that resetView returns to (a Coomans plot). The legend sits in one
    %   row above the plot: one entry per cohort ("Calibration · 40", or
    %   the label of setCohortLabel) or per key, then the 1:1 line, the
    %   limit and the selection.
    %
    %   Navigation is MATLAB's own (nativeNavigation): the axes toolbar
    %   (zoom in and out, pan, restore view, data tips) floats over the top
    %   right of the plot, and the default interactions zoom and pan.
    %
    %   Mouse (a click is a press and release without moving):
    %       drag          - pan (MATLAB's default interaction)
    %       scroll, pinch - zoom (MATLAB's default interaction)
    %       double-click  - reset the view (ResetFcn, else resetView)
    %       click         - PointsClicked: the nearest point, if it lies
    %                       within 4 % of the axes (measured in log10 on
    %                       a log axis); Indices empty otherwise (a click
    %                       on empty space). A press acts on release, and
    %                       only when the pointer moved at most 3 pixels,
    %                       so a drag that pans never selects (as
    %                       SpectraView).
    %       Shift+click   - PointsClicked with Additive true
    %       Shift+drag    - PointsBrushed: the points inside the box
    %                       (Additive true)
    %
    %   Options:
    %       Title, XLabel, YLabel - text of the title and the axis labels
    %       Tag       - tag of the axes; the title, subtitle and prompt get
    %                   Tag+"Title", Tag+"Info" and Tag+"Prompt"
    %       MaxLabels - most selected points named on the plot (10)
    %       FixedHeader - draw the title and info line with a TileHeader:
    %                   text the tiled layout does not measure, so changing
    %                   it never changes the layout (default false)
    %       InfoLines, InfoWidth - with FixedHeader: lines reserved for the
    %                   info line and the length (characters) above which
    %                   it is broken over them (TileHeader). By default 2
    %                   lines of TileHeader.HalfWidth characters, for one of
    %                   two plots side by side: the text ends before the
    %                   axes toolbar and never reaches the next plot. A plot
    %                   as wide as the window takes InfoLines=1 and
    %                   InfoWidth=TileHeader.FullWidth
    %       Layout    - with FixedHeader: the tiled layout of AX when AX is
    %                   its only tile; its title then reserves the room
    %                   above the plot (TileHeader)
    %       LegendLocation - "northoutside" (default: one row above the
    %                   plot), "layout" (one row under all the tiles of the
    %                   tiled layout, as wide as they are together: for more
    %                   entries than fit over one tile; two rows when they
    %                   do not fit in one), a corner inside the plot
    %                   ("northwest", ...) or
    %                   "corner": inside, in the corner the drawn points
    %                   and curves leave clearest in the current view
    %                   (chooseCorner, worked out in MATLAB when the data
    %                   change and when the limits do, a zoom or pan
    %                   included). No sample lies under the legend, and no
    %                   part of a limit where room can help: when all four
    %                   corners hold one, a linear y axis with
    %                   automatic limits gets room above the data (never one
    %                   with limits of setAxisLimits, a 1:1 line or a zoom
    %                   of the user). The names of selected points keep off
    %                   the legend. Never MATLAB's "best": the browser places
    %                   that legend while a window gets its size, and a
    %                   window opened at a size could show it in another
    %                   corner than one resized to it.
    %       LegendRow - with LegendLocation "corner": the share of the
    %                   height of the plot one row of the legend takes in a
    %                   1024 px window. The room looked for is then as high
    %                   as the entries need. 0 (default): about a third of
    %                   the height, whatever the entries
    %
    %   Methods:
    %       setPoints(V, X, Y, COHORT, NAMES) - new points (COHORT, NAMES:
    %                                one string per point)
    %       setColors(V, RGB)      - n-by-3 colours, or [] (cohort colours)
    %       setKeys(V, NAMES, COLORS) - legend entries for the colours (a
    %                                filled circle each); [] = the cohorts
    %       highlight(V, ROWS)     - ring and name the points ROWS (each
    %                                name on the clearest side of its ring)
    %       setLimitCurve(V, X, Y, NAME) - a coral dashed curve ([] removes)
    %       setSecondCurve(V, X, Y, NAME) - a coral dotted curve with its
    %                                own legend entry ([] removes); a
    %                                vertical line of two points runs over
    %                                the whole height
    %       setLimitLines(V, XLIMIT, YLIMIT, NAME) - coral dashed lines (NaN:
    %                                none); automatic limits include them
    %       setZeroLines(V, TF, WHICH) - dotted lines through zero; WHICH
    %                                "both" (default), "x" (the vertical
    %                                line x = 0) or "y" (y = 0)
    %       setDiagonal(V, TF, NAME) - the 1:1 line (legend NAME, "1:1"),
    %                                both axes over one range
    %       setAxisScale(V, XSCALE, YSCALE) - "linear" or "log" (a log
    %                                axis gets the ticks of logTicks for its
    %                                current limits, also after a zoom)
    %       setAxisLimits(V, XLIM, YLIM) - fixed limits ([] = automatic)
    %       setCohortLabel(V, COHORT, LABEL) - legend text of a cohort
    %                                ("Calibration (CV)"); the count is
    %                                appended
    %       setTitle(V, TEXT), setInfo(V, TEXT), setPrompt(V, TEXT)
    %       holdLegend(V, TF)      - hold the legend while several changes
    %                                are made; false updates it once
    %       resetView(V)           - automatic limits again
    %       clickAt(V, X, Y, ADD), brush(V, XRANGE, YRANGE, ADD) - what the
    %                                mouse gestures do
    %
    %   Events (data: patworks.app.internal.SpectraEventData with Indices
    %   and Additive):
    %       PointsClicked, PointsBrushed
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       ax = axes(fig);
    %       v = patworks.app.internal.ScatterView(ax, Title="Scores");
    %       setPoints(v, randn(20, 1), randn(20, 1), repmat("Calibration", 20, 1), "S" + (1:20).');
    %       highlight(v, [3 7]);
    %       delete(v); delete(fig)
    %
    %   See also patworks.app.Explore, patworks.app.internal.SpectraView

    events
        PointsClicked   % A click picked the nearest point (Indices may be empty)
        PointsBrushed   % A Shift+drag box picked the points inside it
    end

    properties (SetAccess = private)
        Axes                               % The axes
        X = zeros(0, 1)                    % Point coordinates
        Y = zeros(0, 1)
        Cohort = strings(0, 1)             % Cohort of each point
        Names = strings(0, 1)              % Name of each point (labels, status)
        Colors = []                        % n-by-3 colours, [] = by cohort
        Highlighted = zeros(1, 0)          % Selected points
        Prompt (1,1) string = ""           % Message shown instead of the points
        MaxLabels (1,1) double = 10        % Most selected points named on the plot
        LegendLocation (1,1) string = "northoutside"   % Where the legend sits
        LegendRow (1,1) double = 0         % Share of the plot height of one legend row (0: fixed box)
        Header = []                        % TileHeader with FixedHeader=true, else []
        MutedCohorts (1,1) logical = false % Cohort keys grey: the colours mean something else
        Diagonal (1,1) logical = false     % The 1:1 line, one range for both axes
        FixedXLim = []                     % Limits resetView returns to ([] = automatic)
        FixedYLim = []
        Interactive (1,1) logical = true   % MATLAB's default interactions are on (off while a box is dragged)
    end

    properties
        ResetFcn = []                      % Called on double-click (default resetView)
    end

    properties (Dependent, SetAccess = private)
        NumPoints
        TitleString                        % Text of the title
        InfoString                         % Text of the info line
        LegendBox                          % [width height] kept free for a "corner" legend (shares of the axes)
    end

    properties (Access = private)
        Groups = struct('Name', {}, 'Rows', {}, 'Handle', {}, 'Key', {})
        ColorKeys = gobjects(1, 0)
        SelectionMarks
        Labels = gobjects(1, 0)
        LimitCurve
        SecondCurve
        LimitX
        LimitY
        SecondX                            % A second curve that is a vertical limit
        LimitKey
        SelectedKey
        ZeroX
        ZeroY
        ZeroWhich (1,1) string = "both"
        DiagonalLine
        CohortLabels = strings(0, 2)       % [cohort, legend label] pairs
        TitleLabel
        InfoLabel
        PromptLabel
        Legend = []
        LegendNames = strings(1, 0)        % What a legend below the plot was measured with
        LegendHeld (1,1) logical = false   % holdLegend: entries wait for the release
        LegendStale (1,1) logical = false  % A change waits for the release
        Headroom = zeros(1, 0)             % Y limits set to make room for the legend (empty: none)
        HeadroomStale (1,1) logical = false   % Points redrawn during a zoom: Headroom is older
        LogTicks (1,2) logical = false     % The ticks of X and Y are those of logTicks
        BrushBox = []
        Brush = struct('Start', [], 'Pixel', [], 'Kind', "", 'UpFcn', [], 'MotionFcn', [])
    end

    methods
        function obj = ScatterView(ax, options)
            arguments
                ax
                options.Title (1,1) string = ""
                options.XLabel (1,1) string = ""
                options.YLabel (1,1) string = ""
                options.Tag (1,1) string = ""
                options.MaxLabels (1,1) double {mustBeNonnegative} = 10
                options.FixedHeader (1,1) logical = false
                options.InfoLines (1,1) double {mustBeInteger, mustBePositive} = 2
                options.InfoWidth (1,1) double {mustBePositive} = patworks.app.internal.TileHeader.HalfWidth
                options.Layout = []
                options.LegendLocation (1,1) string {mustBeMember(options.LegendLocation, ...
                    ["northoutside", "layout", "northwest", "northeast", "southwest", "southeast", ...
                    "corner"])} = "northoutside"
                options.LegendRow (1,1) double {mustBeNonnegative, mustBeFinite} = 0
            end
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            obj.Axes = ax;
            obj.MaxLabels = options.MaxLabels;
            obj.LegendLocation = options.LegendLocation;
            obj.LegendRow = options.LegendRow;
            ax.Tag = options.Tag;
            hold(ax, 'on');
            T.styleAxes(ax, "scatter");
            % MATLAB's own toolbar and default interactions (zoom, pan);
            % the toolbar floats, so it takes no room from the tile.
            patworks.app.internal.nativeNavigation(ax);
            ax.TitleHorizontalAlignment = 'left';
            if options.FixedHeader
                % Title and info as text the tiled layout does not measure
                % (TileHeader): changing them never changes the layout.
                obj.Header = patworks.app.internal.TileHeader(ax, Title=options.Title, Tag=options.Tag, ...
                    InfoLines=options.InfoLines, InfoWidth=options.InfoWidth, ...
                    Layout=options.Layout);
            else
                obj.TitleLabel = ax.Title;
                obj.InfoLabel = ax.Subtitle;
                set(obj.TitleLabel, 'String', options.Title, 'FontSize', T.points(T.FontSize), 'FontWeight', 'bold', ...
                    'Color', T.Text, 'Tag', options.Tag + "Title");
                % A blank info line, not '': the title area keeps its height
                % from the first layout.
                set(obj.InfoLabel, 'String', ' ', 'FontSize', T.points(T.HeaderFontSize - 1), 'FontWeight', 'normal', ...
                    'Color', T.MutedText, 'Tag', options.Tag + "Info", 'Interpreter', 'none');
            end
            obj.PromptLabel = text(ax, 0.5, 0.5, '', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                'FontName', T.FontName, 'FontSize', T.points(T.FontSize), 'Color', T.MutedText, ...
                'Visible', 'off', 'HitTest', 'off', 'PickableParts', 'none', ...
                'HandleVisibility', 'off', 'Tag', options.Tag + "Prompt");
            if strlength(options.XLabel) > 0
                xlabel(ax, options.XLabel);
            end
            if strlength(options.YLabel) > 0
                ylabel(ax, options.YLabel);
            end
            ax.ButtonDownFcn = @(~, ~) obj.onPress();
            % A zoom or pan gives a log axis the ticks of the view, a label
            % its side of the point and a "corner" legend its corner (no
            % data are redrawn).
            ax.XAxis.LimitsChangedFcn = @(~, ~) obj.onLimitsChanged();
            ax.YAxis.LimitsChangedFcn = @(~, ~) obj.onLimitsChanged();

            quiet = {'HitTest', 'off', 'PickableParts', 'none'};
            zeroColor = patworks.plotting.internal.colorRgb(S.ZeroLineColor);
            obj.ZeroX = xline(ax, 0, ':', 'Color', zeroColor, 'HandleVisibility', 'off', ...
                'Visible', 'off', 'Tag', 'PATworksZeroLine', quiet{:});
            obj.ZeroY = yline(ax, 0, ':', 'Color', zeroColor, 'HandleVisibility', 'off', ...
                'Visible', 'off', 'Tag', 'PATworksZeroLine', quiet{:});
            obj.DiagonalLine = line(ax, NaN, NaN, 'Color', patworks.plotting.internal.colorRgb(S.ReferenceColor), ...
                'LineWidth', 1, 'DisplayName', '1:1', 'Tag', 'PATworksDiagonal', quiet{:});
            coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            obj.LimitCurve = line(ax, NaN, NaN, 'LineStyle', '--', 'Color', coral, 'LineWidth', 1.2, ...
                'Tag', 'PATworksLimitCurve', quiet{:});
            obj.SecondCurve = line(ax, NaN, NaN, 'LineStyle', ':', 'Color', coral, 'LineWidth', 1.4, ...
                'Tag', 'PATworksSecondCurve', quiet{:});
            obj.LimitX = xline(ax, 0, '--', 'Color', coral, 'LineWidth', 1.2, 'Alpha', 1, 'Visible', 'off', ...
                'HandleVisibility', 'off', 'Tag', 'PATworksLimitX', quiet{:});
            obj.LimitY = yline(ax, 0, '--', 'Color', coral, 'LineWidth', 1.2, 'Alpha', 1, 'Visible', 'off', ...
                'HandleVisibility', 'off', 'Tag', 'PATworksLimitY', quiet{:});
            obj.SecondX = xline(ax, 0, ':', 'Color', coral, 'LineWidth', 1.4, 'Alpha', 1, 'Visible', 'off', ...
                'HandleVisibility', 'off', 'Tag', 'PATworksSecondX', quiet{:});
            obj.LimitKey = line(ax, NaN, NaN, 'LineStyle', '--', 'Color', coral, 'LineWidth', 1.2, ...
                'Tag', 'PATworksLimitKey', quiet{:});
            obj.SelectionMarks = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', ...
                'MarkerSize', 11, 'LineWidth', 1.6, 'Color', T.Selection, ...
                'Tag', 'PATworksSelection', quiet{:});
            obj.SelectedKey = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', ...
                'MarkerSize', 9, 'LineWidth', 1.6, 'Color', T.Selection, ...
                'Tag', 'PATworksSelectedKey', quiet{:});
        end

        function delete(obj)
            %DELETE - Remove the drawn objects (the axes stay)
            if isgraphics(obj.Axes)
                set([obj.Axes.XAxis, obj.Axes.YAxis], 'LimitsChangedFcn', '');
            end
            if ~isempty(obj.Header) && isvalid(obj.Header)
                delete(obj.Header);
            end
            parts = [obj.Labels(:); obj.ColorKeys(:)];
            for k = 1:numel(obj.Groups)
                parts = [parts; obj.Groups(k).Handle; obj.Groups(k).Key]; %#ok<AGROW>
            end
            parts = parts(isgraphics(parts));
            delete(parts);
        end

        function count = get.NumPoints(obj)
            count = numel(obj.X);
        end

        function setPoints(obj, x, y, cohort, names)
            %setPoints - Show one point per sample, a scatter object per cohort
            %   setPoints(V, X, Y, COHORT, NAMES). The objects of a cohort
            %   are reused and only moved when the cohorts stay the same.
            arguments
                obj
                x (:,1) double
                y (:,1) double
                cohort (:,1) string
                names (:,1) string = "Point " + string((1:numel(x)).')
            end
            if numel(y) ~= numel(x) || numel(cohort) ~= numel(x) || numel(names) ~= numel(x)
                error('patworks:app:PointsSize', 'X, Y, COHORT and NAMES need one value per point.');
            end
            obj.X = x;
            obj.Y = y;
            obj.Names = names;
            if ~isequal(cohort, obj.Cohort) || isempty(obj.Groups)
                obj.Cohort = cohort;
                obj.buildGroups();
            end
            if size(obj.Colors, 1) ~= numel(x)
                obj.Colors = [];
            end
            obj.drawPoints();
            obj.applyLimits();
            obj.Highlighted = obj.Highlighted(obj.Highlighted <= numel(x));
            obj.drawSelection();
            obj.drawLegend();
        end

        function setColors(obj, rgb)
            %setColors - Colour each point (n-by-3), or by cohort ([])
            arguments
                obj
                rgb double = []
            end
            if ~isempty(rgb) && ~isequal(size(rgb), [numel(obj.X) 3])
                error('patworks:app:ColorSize', 'Give one RGB colour per point (%d-by-3).', numel(obj.X));
            end
            obj.Colors = rgb;
            obj.drawPoints();
            obj.drawLegend();
        end

        function setKeys(obj, names, colors, options)
            %setKeys - Legend entries for the point colours ([] = the cohorts)
            %   setKeys(V, NAMES, COLORS) names each colour (one row of
            %   COLORS per name) with a filled circle in the legend; the
            %   cohorts are then named by their marker in grey when there
            %   are several. setKeys(V, [], []) names the cohorts again.
            %   setKeys(V, [], [], MutedCohorts=true) names the cohorts by
            %   their marker in grey: the points are coloured by a
            %   continuous scale (a colour bar), not by cohort.
            arguments
                obj
                names (:,1) string = strings(0, 1)
                colors double = zeros(0, 3)
                options.MutedCohorts (1,1) logical = false
            end
            obj.MutedCohorts = options.MutedCohorts;
            delete(obj.ColorKeys(isgraphics(obj.ColorKeys)));
            obj.ColorKeys = gobjects(1, 0);
            for k = 1:numel(names)
                obj.ColorKeys(k) = line(obj.Axes, NaN, NaN, 'LineStyle', 'none', 'Marker', 'o', ...
                    'MarkerSize', 8, 'MarkerFaceColor', colors(k, :), 'MarkerEdgeColor', [1 1 1], ...
                    'DisplayName', names(k), 'HitTest', 'off', 'PickableParts', 'none', ...
                    'Tag', 'PATworksColorKey');
            end
            obj.drawLegend();
        end

        function highlight(obj, rows)
            %highlight - Ring and name the points ROWS (empty = none)
            rows = reshape(double(rows), 1, []);
            if any(rows < 1 | rows > numel(obj.X) | rows ~= fix(rows))
                error('patworks:app:PointIndex', 'Points are 1 to %d.', numel(obj.X));
            end
            obj.Highlighted = rows;
            obj.drawSelection();
            obj.drawLegend();
        end

        function setLimitCurve(obj, x, y, name)
            %setLimitCurve - A coral dashed curve (a confidence ellipse); [] removes it
            arguments
                obj
                x double = []
                y double = []
                name (1,1) string = ""
            end
            if isempty(x)
                set(obj.LimitCurve, 'XData', NaN, 'YData', NaN);
            else
                set(obj.LimitCurve, 'XData', x(:).', 'YData', y(:).');
            end
            obj.LimitKey.DisplayName = name;
            obj.drawLegend();
        end

        function setSecondCurve(obj, x, y, name)
            %setSecondCurve - A second limit curve, coral and dotted, named NAME in the legend; [] removes it
            %   A vertical line (two points at one X) is drawn as a limit of
            %   setLimitLines is: over the whole height of the axes, however
            %   high they become; Y does not count. The curve itself then
            %   draws nothing and is the legend entry.
            arguments
                obj
                x double = []
                y double = []
                name (1,1) string = ""
            end
            isUpright = numel(x) == 2 && x(1) == x(end);
            level = NaN;
            if isUpright
                level = x(1);
                y = [NaN NaN];
            end
            placeLine(obj.SecondX, level);
            obj.showLimitLines();
            if isempty(x)
                set(obj.SecondCurve, 'XData', NaN, 'YData', NaN, 'DisplayName', '');
            else
                set(obj.SecondCurve, 'XData', x(:).', 'YData', y(:).', 'DisplayName', name);
            end
            obj.drawLegend();
        end

        function setLimitLines(obj, xLimit, yLimit, name)
            %setLimitLines - Coral dashed limits: vertical at XLIMIT, horizontal at YLIMIT (NaN: none)
            %   Automatic axis limits include them, also when every point
            %   lies on one side of a limit; fixed limits (setAxisLimits)
            %   and the common range of the 1:1 line (setDiagonal) do not.
            arguments
                obj
                xLimit (1,1) double = NaN
                yLimit (1,1) double = NaN
                name (1,1) string = ""
            end
            placeLine(obj.LimitX, xLimit);
            placeLine(obj.LimitY, yLimit);
            obj.showLimitLines();
            obj.placeTicks();
            obj.LimitKey.DisplayName = name;
            obj.drawLegend();
        end

        function setZeroLines(obj, shown, which)
            %setZeroLines - Dotted lines through the origin ("both"), or only x = 0 ("x") or y = 0 ("y")
            arguments
                obj
                shown (1,1) logical
                which (1,1) string {mustBeMember(which, ["both", "x", "y"])} = obj.ZeroWhich
            end
            obj.ZeroWhich = which;
            state = shown && obj.Prompt == "";
            obj.ZeroX.Visible = matlab.lang.OnOffSwitchState(state && which ~= "y");
            obj.ZeroY.Visible = matlab.lang.OnOffSwitchState(state && which ~= "x");
            obj.ZeroX.UserData = shown;
        end

        function setDiagonal(obj, shown, name)
            %setDiagonal - The 1:1 line; both axes then cover one range, so it is the diagonal
            %   setDiagonal(V, true) draws a grey line y = x and gives both
            %   axes the range of every finite X and Y (5 % margin), again
            %   after every setPoints and resetView. NAME is its legend text
            %   ("1:1"). setDiagonal(V, false) removes it.
            arguments
                obj
                shown (1,1) logical
                name (1,1) string = "1:1"
            end
            obj.Diagonal = shown;
            obj.DiagonalLine.DisplayName = name;
            if ~shown
                set(obj.DiagonalLine, 'XData', NaN, 'YData', NaN);
                if isempty(obj.FixedXLim) && isempty(obj.FixedYLim)
                    set(obj.Axes, 'XLimMode', 'auto', 'YLimMode', 'auto');
                end
            end
            obj.applyLimits();
            obj.drawLegend();
        end

        function setAxisScale(obj, xScale, yScale)
            %setAxisScale - "linear" or "log" axes; clicks measure distance on that scale
            %   A log axis gets ticks with a readable label each for its
            %   current limits (patworks.app.internal.logTicks), again
            %   after every change of the limits; a linear one MATLAB's.
            arguments
                obj
                xScale (1,1) string {mustBeMember(xScale, ["linear", "log"])}
                yScale (1,1) string {mustBeMember(yScale, ["linear", "log"])} = xScale
            end
            if ~strcmp(obj.Axes.XScale, xScale)
                obj.Axes.XScale = xScale;
            end
            if ~strcmp(obj.Axes.YScale, yScale)
                obj.Axes.YScale = yScale;
            end
            obj.showLimitLines();
            obj.placeTicks();
            obj.drawLegend();
        end

        function setAxisLimits(obj, xLimits, yLimits)
            %setAxisLimits - Fixed limits that resetView returns to ([] = automatic)
            arguments
                obj
                xLimits double = []
                yLimits double = []
            end
            obj.FixedXLim = xLimits;
            obj.FixedYLim = yLimits;
            set(obj.Axes, 'XLimMode', 'auto', 'YLimMode', 'auto');
            obj.applyLimits();
            obj.drawLegend();
        end

        function setCohortLabel(obj, cohort, label)
            %setCohortLabel - Legend text of COHORT ("Calibration (CV)"); "" = its name
            arguments
                obj
                cohort (1,1) string
                label (1,1) string
            end
            pairs = obj.CohortLabels;
            pairs(pairs(:, 1) == cohort, :) = [];
            if label ~= ""
                pairs(end+1, :) = [cohort, label];
            end
            if ~isequal(pairs, obj.CohortLabels)
                obj.CohortLabels = pairs;
                obj.drawLegend();
            end
        end

        function setTitle(obj, text)
            %setTitle - Text of the title (only set when it changes)
            if ~isempty(obj.Header)
                obj.Header.setTitle(text);
            elseif ~strcmp(string(obj.TitleLabel.String), text)
                obj.TitleLabel.String = text;
            end
        end

        function setInfo(obj, text)
            %setInfo - Text of the info line (the subtitle)
            if ~isempty(obj.Header)
                obj.Header.setInfo(text);
            elseif ~strcmp(string(obj.InfoLabel.String), text)
                obj.InfoLabel.String = text;
            end
        end

        function text = get.TitleString(obj)
            if ~isempty(obj.Header)
                text = obj.Header.Title;
            else
                text = string(obj.TitleLabel.String);
            end
        end

        function text = get.InfoString(obj)
            if ~isempty(obj.Header)
                text = obj.Header.Info;
            else
                text = string(obj.InfoLabel.String);
            end
        end

        function box = get.LegendBox(obj)
            % From the number of entries and the longest text, never from a
            % measured size: the same before and after the first frame. The
            % width is that in a plot of about 240 px: 28 px for the marker
            % and the margins, 4.7 px a character.
            box = [0.48 0.34];
            if obj.LegendRow > 0 && ~isempty(obj.Legend) && isvalid(obj.Legend)
                entries = obj.Legend.PlotChildren;
                longest = 0;
                for k = 1:numel(entries)
                    longest = max(longest, strlength(string(entries(k).DisplayName)));
                end
                box = [min(0.60, max(0.40, (28 + 4.7 * longest) / 240)), ...
                    min(0.45, 0.02 + obj.LegendRow * numel(entries))];
            end
        end

        function setPrompt(obj, text)
            %setPrompt - A centred message instead of the points ("" = the points)
            arguments
                obj
                text (1,1) string
            end
            if text == obj.Prompt
                return
            end
            obj.Prompt = text;
            shown = matlab.lang.OnOffSwitchState(text == "");
            obj.PromptLabel.String = text;
            obj.PromptLabel.Visible = matlab.lang.OnOffSwitchState(text ~= "");
            obj.Axes.Visible = shown;
            if text ~= ""
                setappdata(obj.Axes, 'PATworksPromptShown', true);
            elseif isappdata(obj.Axes, 'PATworksPromptShown')
                rmappdata(obj.Axes, 'PATworksPromptShown');
            end
            patworks.app.internal.nativeNavigation(obj.Axes);   % no toolbar over a prompt
            handles = [obj.SelectionMarks, obj.LimitCurve, obj.SecondCurve, obj.DiagonalLine];
            for k = 1:numel(obj.Groups)
                handles = [handles, obj.Groups(k).Handle]; %#ok<AGROW>
            end
            set(handles, 'Visible', shown);
            set(obj.Labels(isgraphics(obj.Labels)), 'Visible', shown);
            if text ~= ""
                set([obj.ZeroX, obj.ZeroY], 'Visible', 'off');
            else
                obj.setZeroLines(isequal(obj.ZeroX.UserData, true), obj.ZeroWhich);
            end
            obj.showLimitLines();
            if ~isempty(obj.Legend) && isvalid(obj.Legend)
                obj.Legend.Visible = shown;
                if text == ""
                    obj.placeLegend(true);   % no room was made under the prompt
                end
            end
        end

        function holdLegend(obj, held)
            %holdLegend - Update the legend once after several changes
            %   holdLegend(V, true) makes the changes that follow leave the
            %   legend alone; holdLegend(V, false) brings it up to date
            %   once (a window's draw changes points, colours, limits and
            %   selection in one go).
            arguments
                obj
                held (1,1) logical
            end
            obj.LegendHeld = held;
            if ~held && obj.LegendStale
                obj.drawLegend();
            end
        end

        function resetView(obj)
            %resetView - Automatic limits again (or the fixed or 1:1 limits)
            set(obj.Axes, 'XLimMode', 'auto', 'YLimMode', 'auto');
            obj.applyLimits();
            obj.drawLegend();
        end

        function index = clickAt(obj, x, y, additive)
            %clickAt - The point nearest to (X, Y); fires PointsClicked
            %   INDEX = clickAt(V, X, Y) is the nearest point when it lies
            %   within 4 % of the axes range (in both directions together;
            %   in log10 units on a log axis), else empty (a click on empty
            %   space). clickAt(..., true) is a Shift+click: the event's
            %   Additive is true.
            if nargin < 4
                additive = false;
            end
            index = zeros(1, 0);
            if ~isempty(obj.X) && obj.Prompt == ""
                [px, x, xSpan] = onScale(obj.X, x, obj.Axes.XLim, obj.Axes.XScale);
                [py, y, ySpan] = onScale(obj.Y, y, obj.Axes.YLim, obj.Axes.YScale);
                distance = hypot((px - x) / xSpan, (py - y) / ySpan);
                [gap, nearest] = min(distance);
                if gap <= 0.04
                    index = nearest;
                end
            end
            notify(obj, 'PointsClicked', patworks.app.internal.SpectraEventData(index, [], ...
                logical(additive)));
        end

        function indices = brush(obj, xRange, yRange, additive)
            %brush - The points inside a box; fires PointsBrushed
            arguments
                obj
                xRange (1,2) double
                yRange (1,2) double
                additive (1,1) logical = true
            end
            xRange = sort(xRange);
            yRange = sort(yRange);
            indices = reshape(find(obj.X >= xRange(1) & obj.X <= xRange(2) & ...
                obj.Y >= yRange(1) & obj.Y <= yRange(2)), 1, []);
            notify(obj, 'PointsBrushed', patworks.app.internal.SpectraEventData(indices, [], additive));
        end
    end

    methods (Hidden)
        function simulateGesture(obj, kind, from, to, options)
            %simulateGesture - A mouse gesture without a mouse (for tests)
            %   simulateGesture(V, KIND, FROM, TO) runs what the figure
            %   callbacks run for a press of KIND ("normal", "extend",
            %   "alt" or "open") at axes point FROM, a drag to TO and the
            %   release there. Moved=false releases where the button went
            %   down; Release=false stops before the release.
            arguments
                obj
                kind (1,1) string
                from (1,2) double
                to (1,2) double = from
                options.Moved (1,1) logical = ~isequal(from, to)
                options.Release (1,1) logical = true
            end
            fig = ancestor(obj.Axes, 'figure');
            pressed = [100 100];
            obj.press(fig, kind, from, pressed);
            if obj.Brush.Kind == ""
                return
            end
            if obj.Brush.Kind == "brush"
                obj.dragTo(to);
            end
            if options.Release
                obj.release(fig, to, pressed + 10 * options.Moved);
            end
        end
    end

    methods (Access = private)
        function buildGroups(obj)
            % One scatter object per cohort (marker and colour of its
            % role) and its legend key; old ones are removed.
            for k = 1:numel(obj.Groups)
                delete(obj.Groups(k).Handle(isgraphics(obj.Groups(k).Handle)));
                delete(obj.Groups(k).Key(isgraphics(obj.Groups(k).Key)));
            end
            S = patworks.plotting.Style;
            names = unique(obj.Cohort, 'stable');
            groups = struct('Name', {}, 'Rows', {}, 'Handle', {}, 'Key', {});
            other = 0;
            for k = 1:numel(names)
                if ~patworks.plot.internal.isStandardRole(names(k))
                    other = other + 1;
                end
                [color, marker] = patworks.plot.internal.roleStyle(names(k), max(other, 1), names);
                rows = find(obj.Cohort == names(k));
                handle = scatter(obj.Axes, NaN, NaN, S.MarkerSize, color, marker, 'filled', ...
                    'MarkerFaceAlpha', S.MarkerAlpha, 'MarkerEdgeColor', [1 1 1], 'LineWidth', 0.4, ...
                    'HitTest', 'off', 'PickableParts', 'none', 'Tag', 'PATworksPoints', ...
                    'UserData', names(k));
                key = line(obj.Axes, NaN, NaN, 'LineStyle', 'none', 'Marker', marker, ...
                    'MarkerSize', 8, 'MarkerFaceColor', color, 'MarkerEdgeColor', [1 1 1], ...
                    'HitTest', 'off', 'PickableParts', 'none', 'Tag', 'PATworksCohortKey', ...
                    'UserData', color);
                groups(k) = struct('Name', names(k), 'Rows', rows, 'Handle', handle, 'Key', key); %#ok<AGROW>
            end
            obj.Groups = groups;
            % The selection rings stay on top of every point: a new line
            % object is drawn last (cheaper than uistack, which reorders
            % every child of the axes).
            marks = obj.SelectionMarks;
            obj.SelectionMarks = line(obj.Axes, marks.XData, marks.YData, 'LineStyle', 'none', ...
                'Marker', 'o', 'MarkerSize', 11, 'LineWidth', 1.6, 'Color', marks.Color, ...
                'Visible', marks.Visible, 'Tag', 'PATworksSelection', 'HitTest', 'off', ...
                'PickableParts', 'none');
            delete(marks);
        end

        function applyLimits(obj)
            % Fixed limits, else one range for both axes under the 1:1
            % line, else automatic (with the limit lines inside); then the
            % ticks of a log axis.
            obj.setLimits();
            obj.placeTicks();
        end

        function setLimits(obj)
            ax = obj.Axes;
            if ~isempty(obj.FixedXLim)
                ax.XLim = obj.FixedXLim;
            end
            if ~isempty(obj.FixedYLim)
                ax.YLim = obj.FixedYLim;
            end
            if ~obj.Diagonal
                return
            end
            values = [obj.X; obj.Y];
            values = values(isfinite(values));
            if isempty(values)
                set(obj.DiagonalLine, 'XData', NaN, 'YData', NaN);
                return
            end
            low = min(values);
            high = max(values);
            pad = 0.05 * max(high - low, eps(max(abs([low high]))) + 1e-12);
            limits = [low - pad, high + pad];
            if isempty(obj.FixedXLim) && isempty(obj.FixedYLim)
                set(ax, 'XLim', limits, 'YLim', limits);
            end
            set(obj.DiagonalLine, 'XData', limits, 'YData', limits);
        end

        function showLimitLines(obj)
            % The limit lines that are wanted, except under a prompt and at
            % a value that a log axis does not hold. MATLAB's automatic
            % limits reach the visible lines, and their padding keeps these
            % off the frame.
            lines = [obj.LimitX, obj.LimitY, obj.SecondX];
            scales = {obj.Axes.XScale, obj.Axes.YScale, obj.Axes.XScale};
            for k = 1:3
                wanted = obj.Prompt == "" && isequal(lines(k).UserData, true) && ...
                    (lines(k).Value > 0 || ~strcmp(scales{k}, 'log'));
                lines(k).Visible = matlab.lang.OnOffSwitchState(wanted);
            end
        end

        function drawPoints(obj)
            for k = 1:numel(obj.Groups)
                group = obj.Groups(k);
                rows = group.Rows;
                handle = group.Handle;
                if isempty(obj.Colors)
                    color = group.Key.UserData;
                else
                    color = obj.Colors(rows, :);
                end
                set(handle, 'XData', obj.X(rows), 'YData', obj.Y(rows), 'CData', color);
                if obj.Prompt ~= ""
                    handle.Visible = 'off';
                end
            end
        end

        function drawSelection(obj)
            rows = obj.Highlighted;
            set(obj.SelectionMarks, 'XData', [obj.X(rows); NaN].', 'YData', [obj.Y(rows); NaN].');
            % Names beside the first MaxLabels selected points.
            named = rows(1:min(numel(rows), obj.MaxLabels));
            T = patworks.app.internal.AppTheme;
            for k = numel(obj.Labels) + 1:numel(named)
                obj.Labels(k) = text(obj.Axes, NaN, NaN, '', 'FontName', T.FontName, ...
                    'FontSize', T.points(T.StatusFontSize), 'Color', T.Text, 'Interpreter', 'none', ...
                    'VerticalAlignment', 'bottom', 'HitTest', 'off', 'PickableParts', 'none', ...
                    'Clipping', 'on', 'Tag', 'PATworksPointLabel');
            end
            for k = 1:numel(named)
                set(obj.Labels(k), 'Position', [obj.X(named(k)), obj.Y(named(k)), 0], ...
                    'Visible', matlab.lang.OnOffSwitchState(obj.Prompt == ""));
            end
            set(obj.Labels(numel(named) + 1:end), 'Visible', 'off');
            obj.sideLabels();
        end

        function sideLabels(obj, besideLegend)
            % The name of a selected point on the side of its ring that is
            % clearest: right or left, above or below, or centred over or
            % under it; away from samples, the rings of the other selected
            % points, limit lines, the zero lines, the 1:1 line, other names
            % and the frame, and with BESIDELEGEND (once the legend has its
            % place) from a legend inside the plot. Nothing in the way: right
            % and above, in the right third of the view left. The size of a
            % name is that of its characters in a plot of 250 by 200 px, never
            % a measured one. The spaces (or the empty line) keep it off the
            % ring, which is in points and so larger on Windows.
            if nargin < 2
                besideLegend = false;
            end
            named = obj.Highlighted(1:min(numel(obj.Highlighted), numel(obj.Labels)));
            named = named(1:min(numel(named), obj.MaxLabels));
            if isempty(named) || max(obj.Highlighted) > numel(obj.X)
                return
            end
            yLimits = obj.Axes.YLim;
            [u, v] = obj.axesShares(obj.X, obj.Y, yLimits);
            [lineU, lineV] = obj.limitShares(yLimits, true);
            zero = [NaN NaN];   % where the zero lines cross the axes (NaN: not drawn)
            if strcmp(obj.ZeroX.Visible, 'on')
                zero(1) = obj.axesShares(0, 1, yLimits);
            end
            if strcmp(obj.ZeroY.Visible, 'on')
                [~, zero(2)] = obj.axesShares(1, 0, yLimits);
            end
            boxOfLegend = zeros(0, 4);
            if besideLegend
                boxOfLegend = obj.legendArea();
            end
            aligned = {'left', 'right', 'left', 'right', 'center', 'center'};
            placed = {'bottom', 'bottom', 'top', 'top', 'bottom', 'top'};
            gap = "    ";
            taken = zeros(0, 4);
            for k = 1:numel(named)
                name = obj.Names(named(k));
                at = [u(named(k)), v(named(k))];
                if ~all(isfinite(at))
                    continue   % a point that the axes do not show
                end
                others = reshape(obj.Highlighted(obj.Highlighted ~= named(k)), [], 1);
                rings = [u(others) - 0.025, u(others) + 0.025, v(others) - 0.035, v(others) + 0.035];
                width = (2 + 5.3 * strlength(name)) / 250;
                lowest = Inf;
                for side = 1:6   % right above, left above, right below, left below, over, under
                    isRight = side == 1 || side == 3;
                    if isRight
                        across = at(1) + 0.04 + [0, width];
                    elseif side <= 4
                        across = at(1) - 0.04 - [width, 0];
                    else
                        across = at(1) + [-0.5, 0.5] * width;
                    end
                    offsets = [0 0 -0.07 -0.07 0.07 -0.14];
                    up = at(2) + offsets(side) + [0, 0.07];
                    hides = @(p, q) p > across(1) - 0.01 & p < across(2) + 0.01 & q > up(1) - 0.02 & q < up(2) + 0.02;
                    meets = @(boxes) nnz(boxes(:, 1) < across(2) & boxes(:, 2) > across(1) & ...
                        boxes(:, 3) < up(2) & boxes(:, 4) > up(1));
                    cost = 0.1 * (side - 1) + 0.5 * (isRight && at(1) > 2 / 3) + ...
                        10 * (across(1) < 0 || across(2) > 1) + 5 * (up(1) < 0 || up(2) > 1) + ...
                        nnz(hides(u, v)) + any(hides(lineU, lineV)) + ...
                        (zero(1) > across(1) - 0.01 && zero(1) < across(2) + 0.01) + ...
                        (zero(2) > up(1) - 0.01 && zero(2) < up(2) + 0.01) + ...
                        2 * meets(taken) + 2 * meets(rings) + 8 * meets(boxOfLegend);
                    if cost < lowest
                        lowest = cost;
                        box = [across, up];
                        best = side;
                    end
                end
                taken(end+1, :) = box; %#ok<AGROW> at most MaxLabels
                switch best
                    case {1, 3}
                        words = gap + name;
                    case {2, 4}
                        words = name + gap;
                    case 5
                        words = name + newline + " ";
                    otherwise
                        words = " " + newline + name;
                end
                % Set only when it changes. UserData holds the text that was
                % set: String comes back in rows when it has two lines.
                handle = obj.Labels(k);
                if ~strcmp(handle.HorizontalAlignment, aligned{best}) || ...
                        ~strcmp(handle.VerticalAlignment, placed{best}) || ~isequal(handle.UserData, words)
                    set(handle, 'HorizontalAlignment', aligned{best}, 'VerticalAlignment', placed{best}, ...
                        'String', words, 'UserData', words);
                end
            end
        end

        function area = legendArea(obj)
            % [left right bottom top] of a legend inside the plot, in shares
            % of the axes and from LegendBox; 0-by-4 without one.
            area = zeros(0, 4);
            if isempty(obj.Legend) || ~isvalid(obj.Legend)
                return
            end
            where = string(obj.Legend.Location);
            if ~ismember(where, ["northeast", "northwest", "southeast", "southwest"])
                return
            end
            box = obj.LegendBox;
            area = [0, 0.04 + box(1), 0, 0.04 + box(2)];
            if endsWith(where, "east")
                area(1:2) = [0.96 - box(1), 1];
            end
            if startsWith(where, "north")
                area(3:4) = [0.96 - box(2), 1];
            end
        end

        function onLimitsChanged(obj)
            % A zoom, a pan or new automatic limits.
            if isvalid(obj) && isgraphics(obj.Axes)
                obj.placeTicks();
                obj.placeLegend(false);
            end
        end

        function placeTicks(obj)
            % A log axis: the ticks of its limits (placeLogTicks); an axis
            % that has turned linear: automatic again.
            ax = obj.Axes;
            isLog = [strcmp(ax.XScale, 'log'), strcmp(ax.YScale, 'log')];
            names = {'X', 'Y'};
            for k = find(obj.LogTicks & ~isLog)
                set(ax, [names{k} 'TickMode'], 'auto', [names{k} 'TickLabelMode'], 'auto');
            end
            obj.LogTicks = isLog;
            patworks.app.internal.placeLogTicks(ax);
        end

        function drawLegend(obj)
            % Cohorts (or colour keys, then the cohorts' markers when there
            % are several), the limit, the selection. While held, only
            % marked stale (holdLegend).
            if isempty(obj.Groups)
                return
            end
            if obj.LegendHeld
                obj.LegendStale = true;
                return
            end
            obj.LegendStale = false;
            keys = gobjects(1, 0);
            several = numel(obj.Groups) > 1;
            T = patworks.app.internal.AppTheme;
            for k = 1:numel(obj.Groups)
                group = obj.Groups(k);
                label = group.Name;
                named = obj.CohortLabels(:, 1) == group.Name;
                if any(named)
                    label = obj.CohortLabels(find(named, 1), 2);
                end
                label = label + " · " + numel(group.Rows);
                if isempty(obj.ColorKeys) && ~obj.MutedCohorts
                    set(group.Key, 'MarkerFaceColor', group.Key.UserData, 'DisplayName', label);
                else
                    set(group.Key, 'MarkerFaceColor', T.MutedText, 'DisplayName', label);
                end
            end
            if isempty(obj.ColorKeys) || several
                keys = [obj.Groups.Key];
            end
            keys = [obj.ColorKeys, keys];
            if obj.Diagonal
                keys(end+1) = obj.DiagonalLine;
            end
            if strlength(obj.LimitKey.DisplayName) > 0
                keys(end+1) = obj.LimitKey;
            end
            if strlength(string(obj.SecondCurve.DisplayName)) > 0 && ~all(isnan(obj.SecondCurve.XData))
                keys(end+1) = obj.SecondCurve;
            end
            rows = obj.Highlighted;
            if ~isempty(rows)
                if isscalar(rows)
                    obj.SelectedKey.DisplayName = "Selected · " + obj.Names(rows);
                else
                    obj.SelectedKey.DisplayName = "Selected · " + numel(rows);
                end
                keys(end+1) = obj.SelectedKey;
            end
            if isempty(obj.Legend) || ~isvalid(obj.Legend)
                S = patworks.plotting.Style;
                outside = ismember(obj.LegendLocation, ["northoutside", "layout"]);
                orientation = "vertical";
                if outside
                    orientation = "horizontal";
                end
                location = obj.LegendLocation;
                if location == "corner"
                    location = "northeast";   % placeLegend picks the corner
                elseif location == "layout"
                    location = "southoutside";   % then the south tile, below
                end
                obj.Legend = legend(obj.Axes, keys, 'Location', location, ...
                    'Orientation', orientation, 'AutoUpdate', 'off', 'Interpreter', 'none', ...
                    'FontName', S.FontName, ...
                    'Box', matlab.lang.OnOffSwitchState(~outside));
                T.styleLegend(obj.Legend, S.LegendFontSize - 1, [14 10]);
                obj.Legend.Visible = matlab.lang.OnOffSwitchState(obj.Prompt == "");
                if obj.LegendLocation == "layout" && ...
                        isa(obj.Axes.Parent, 'matlab.graphics.layout.TiledChartLayout')
                    obj.Legend.Layout.Tile = 'south';
                end
            elseif ~isequal(keys(:), obj.Legend.PlotChildren(:))
                obj.Legend.PlotChildren = keys;
            end
            if obj.LegendLocation == "layout"
                obj.wrapLegend(keys(keys ~= obj.SelectedKey));
                names = strings(1, numel(keys));
                for k = 1:numel(keys)
                    names(k) = keys(k).DisplayName;
                end
                if ~isempty(obj.LegendNames) && ~isequal(names, obj.LegendNames)
                    T.measureLegend(obj.Legend);
                end
                obj.LegendNames = names;
            end
            obj.placeLegend(true);
        end

        function wrapLegend(obj, keys)
            % LegendLocation "layout": two rows when the entries KEYS and
            % the name of a selected sample do not fit in one row of a
            % 1024 px window (about 650 px). From the text alone, with room
            % for the selection whether there is one or not, so a click
            % never changes the height of the legend.
            count = numel(keys) + 1;
            characters = 16;
            for k = 1:numel(keys)
                characters = characters + strlength(string(keys(k).DisplayName));
            end
            if 5.8 * characters + 22 * count > 650
                columns = ceil(count / 2);
                if obj.Legend.NumColumns ~= columns
                    obj.Legend.NumColumns = columns;
                end
            elseif strcmp(obj.Legend.NumColumnsMode, 'manual')
                obj.Legend.NumColumnsMode = 'auto';
            end
        end

        function placeLegend(obj, redraw)
            % LegendLocation "corner": of the corners without a sample the
            % one the curves, lines and names leave clearest, and one
            % without a limit when there is one: the legend covered a part
            % of the ellipse it names. From the data and the limits (after
            % every data change, REDRAW true, and every change of the
            % limits, REDRAW false). The names of the selected points are
            % placed here for every LegendLocation: whatever is in their way
            % (points, limits, curves, the view) has changed by then. They are
            % placed once more beside the legend: it covers a name under it.
            if obj.LegendLocation ~= "corner" || isempty(obj.Legend) || ~isvalid(obj.Legend)
                obj.sideLabels(true);
                return
            end
            box = obj.LegendBox;
            stale = obj.HeadroomStale;
            obj.makeHeadroom(box, redraw);
            if stale && ~obj.HeadroomStale
                % The view MATLAB stored at the zoom is that of older points.
                patworks.app.internal.rememberView(obj.Axes);
            end
            obj.sideLabels();   % the names are counted where they are in these limits
            names = ["northeast", "northwest", "southeast", "southwest"];
            [u, v] = obj.axesShares(obj.X, obj.Y, obj.Axes.YLim);
            [~, covered] = patworks.app.internal.legendRoom(u, v, box);   % all four: the one with the fewest samples
            [u, v] = obj.limitShares(obj.Axes.YLim, true);
            [~, crossed] = patworks.app.internal.legendRoom(u, v, box);
            crossed = crossed | covered;
            if ~all(crossed)
                covered = crossed;
            end
            patworks.app.internal.placeLegend(obj.Legend, obj.Axes, box, names(covered));
            obj.sideLabels(true);
        end

        function makeHeadroom(obj, box, redraw)
            % Room above the data when each corner holds a sample or a part
            % of a limit (for a limit at most 45 % more). A vertical limit
            % reaches the frame, whatever the room: the upper corner beside
            % it is freed, and only when there is none it does not count.
            % The y limits are then fixed (Headroom), and automatic before
            % the next choice after a redraw. Limits that differ from them
            % are the user's zoom and stay; Headroom is kept meanwhile,
            % because Restore View brings its limits back as fixed limits.
            ax = obj.Axes;
            if ~isempty(obj.Headroom)
                if ~strcmp(ax.YLimMode, 'auto')
                    if ~isequal(ax.YLim, obj.Headroom)
                        obj.HeadroomStale = obj.HeadroomStale || redraw;
                        return
                    elseif ~redraw && ~obj.HeadroomStale
                        return
                    end
                    ax.YLimMode = 'auto';
                end
                obj.Headroom = zeros(1, 0);
                obj.HeadroomStale = false;
            end
            if ~strcmp(ax.YLimMode, 'auto') || ~strcmp(ax.YScale, 'linear') || obj.Diagonal || ...
                    ~isempty(obj.FixedYLim) || obj.Prompt ~= ""
                return
            end
            limits = ax.YLim;
            if isequal(limits, [-1 1])
                % What axes report until the window is laid out. The limits
                % of points are padded and never exactly these; they call
                % again when they come.
                return
            end
            drawn = [obj.Y; obj.LimitCurve.YData(:); obj.SecondCurve.YData(:)];
            for level = [obj.LimitY, obj.ZeroY]
                if strcmp(level.Visible, 'on')
                    drawn(end+1, 1) = level.Value; %#ok<AGROW>
                end
            end
            drawn = drawn(isfinite(drawn));
            low = min(drawn);
            high = max(drawn);
            if isempty(drawn) || high <= low || limits(1) > low || limits(2) < high || ...
                    diff(limits) > 1.6 * (high - low)
                return   % not yet the limits of these data: they call again when they change
            end
            [u, v] = obj.axesShares(obj.X, obj.Y, limits);
            for vertical = [true, false]
                [lineU, lineV] = obj.limitShares(limits, vertical);
                growth = patworks.app.internal.legendRoom([u; lineU], [v; lineV], box, 0.45);
                if ~isnan(growth)
                    break
                end
            end
            if isnan(growth)
                growth = patworks.app.internal.legendRoom(u, v, box);
            end
            if isnan(growth) || growth == 0
                return
            end
            obj.Headroom = [limits(1), limits(1) + (1 + growth) * diff(limits)];
            ax.YLim = obj.Headroom;
            obj.Headroom = ax.YLim;
        end

        function [u, v] = axesShares(obj, x, y, yLimits)
            % The points (X, Y) in shares of the width and height of the axes.
            xLimits = obj.Axes.XLim;
            [x, low, span] = onScale(x, xLimits(1), xLimits, obj.Axes.XScale);
            u = (x - low) / span;
            [y, low, span] = onScale(y, yLimits(1), yLimits, obj.Axes.YScale);
            v = (y - low) / span;
        end

        function [u, v] = limitShares(obj, yLimits, vertical)
            % Points along the limit curves and the horizontal limit, with
            % VERTICAL also along the vertical limits and the 1:1 line, in shares
            % of the axes.
            curves = [obj.LimitCurve, obj.SecondCurve];
            if vertical
                curves(end+1) = obj.DiagonalLine;
            end
            [x, y] = patworks.app.internal.linePoints(curves);
            [u, v] = obj.axesShares(x, y, yLimits);
            steps = linspace(0, 1, 40).';
            if strcmp(obj.LimitY.Visible, 'on')
                [~, level] = obj.axesShares(1, obj.LimitY.Value, yLimits);
                u = [u; steps];
                v = [v; repmat(level, 40, 1)];
            end
            for upright = [obj.LimitX, obj.SecondX]
                if vertical && strcmp(upright.Visible, 'on')
                    u = [u; repmat(obj.axesShares(upright.Value, 1, yLimits), 40, 1)]; %#ok<AGROW> two at most
                    v = [v; steps]; %#ok<AGROW>
                end
            end
        end

        function setInteractive(obj, enabled)
            % MATLAB's default interactions on or off (only on a change).
            if obj.Interactive ~= enabled && isvalid(obj.Axes)
                patworks.app.internal.nativeNavigation(obj.Axes, enabled);
                obj.Interactive = enabled;
            end
        end

        function onPress(obj)
            fig = ancestor(obj.Axes, 'figure');
            if isempty(fig)
                return
            end
            obj.press(fig, string(fig.SelectionType), obj.Axes.CurrentPoint(1, 1:2), ...
                double(fig.CurrentPoint));
        end

        function press(obj, fig, kind, point, pixel)
            % Double-click resets at once; a click or a Shift+drag acts on
            % release, so a drag that pans never selects.
            if kind == "open"
                if isempty(obj.ResetFcn)
                    obj.resetView();
                else
                    feval(obj.ResetFcn);
                end
                return
            end
            if kind == "normal"
                gesture = "click";
            elseif kind == "extend"
                gesture = "brush";
            else
                return
            end
            saved = {fig.WindowButtonUpFcn, fig.WindowButtonMotionFcn};
            if obj.Brush.Kind ~= ""
                saved = {obj.Brush.UpFcn, obj.Brush.MotionFcn};
            end
            obj.Brush = struct('Start', point, 'Pixel', pixel, 'Kind', gesture, ...
                'UpFcn', saved(1), 'MotionFcn', saved(2));
            if gesture == "brush"
                obj.setInteractive(false);   % no panning while brushing
                fig.WindowButtonMotionFcn = @(~, ~) obj.onDrag();
            end
            fig.WindowButtonUpFcn = @(~, ~) obj.onRelease(fig);
        end

        function onDrag(obj)
            if isvalid(obj)
                obj.dragTo(obj.Axes.CurrentPoint(1, 1:2));
            end
        end

        function dragTo(obj, point)
            % The box being dragged (accent).
            start = obj.Brush.Start;
            if isempty(start)
                return
            end
            T = patworks.app.internal.AppTheme;
            if isempty(obj.BrushBox) || ~isvalid(obj.BrushBox)
                obj.BrushBox = patch(obj.Axes, NaN, NaN, T.Accent, 'FaceAlpha', 0.12, ...
                    'EdgeColor', T.Accent, 'HitTest', 'off', 'PickableParts', 'none', ...
                    'HandleVisibility', 'off', 'Tag', 'PATworksBrushBox');
            end
            xRange = sort([start(1), point(1)]);
            yRange = sort([start(2), point(2)]);
            set(obj.BrushBox, 'XData', xRange([1 2 2 1]), 'YData', yRange([1 1 2 2]), 'Visible', 'on');
        end

        function onRelease(obj, fig)
            if ~isvalid(obj)
                return
            end
            pixel = [];
            if isvalid(fig)
                pixel = double(fig.CurrentPoint);
            end
            obj.release(fig, obj.Axes.CurrentPoint(1, 1:2), pixel);
        end

        function release(obj, fig, point, pixel)
            % End of a gesture: restore the figure's callbacks, then act.
            gesture = obj.Brush;
            obj.Brush = struct('Start', [], 'Pixel', [], 'Kind', "", 'UpFcn', [], 'MotionFcn', []);
            if isvalid(fig)
                fig.WindowButtonUpFcn = gesture.UpFcn;
                fig.WindowButtonMotionFcn = gesture.MotionFcn;
            end
            if ~isempty(obj.BrushBox) && isvalid(obj.BrushBox)
                set(obj.BrushBox, 'XData', NaN, 'YData', NaN, 'Visible', 'off');
            end
            obj.setInteractive(true);
            start = gesture.Start;
            if isempty(start)
                return
            end
            moved = true;
            if numel(pixel) >= 2 && numel(gesture.Pixel) >= 2
                moved = norm(pixel(1:2) - gesture.Pixel(1:2)) > 3;
            end
            if gesture.Kind == "click"
                if ~moved
                    obj.clickAt(start(1), start(2), false);
                end
            elseif moved
                obj.brush([start(1) point(1)], [start(2) point(2)], true);
            else
                obj.clickAt(start(1), start(2), true);
            end
        end
    end
end

function [points, at, span] = onScale(points, at, limits, scale)
    % Coordinates on the axis scale: log10 on a log axis (non-positive
    % values are not on it).
    if scale == "log"
        points(points <= 0) = NaN;
        points = log10(points);
        at = log10(max(at, realmin));
        limits = log10(max(limits, realmin));
    end
    span = max(diff(limits), eps);
end

function placeLine(handle, value)
    % A constant line at VALUE; UserData says whether it is wanted (not
    % for NaN). showLimitLines shows or hides it.
    handle.UserData = isfinite(value);
    if isfinite(value)
        handle.Value = value;
    end
end
