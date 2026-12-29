classdef SpectraView < handle
    %SpectraView - Spectra panel of a PATworks app: every spectrum shown, fast
    %   V = patworks.app.internal.SpectraView(LAYOUT, Name=Value) puts a
    %   spectra plot into the next tile of the tiled chart layout LAYOUT
    %   (tiledlayout): stack the views of a window in one tiledlayout(N, 1)
    %   and MATLAB lines up their x axes at any window size. With a
    %   container (uigridlayout cell, panel) as PARENT the view makes its own
    %   one-tile layout. The title (bold, left) and the info line under it
    %   ("40 spectra") are drawn by a TileHeader: text the tiled layout does
    %   not measure, so new text never changes the layout.
    %   setData(V, X, AXIS) shows the spectra in the rows of X.
    %
    %   Speed never hides a spectrum (docs/design/GUI_SPEC.md, section 5):
    %   - when X has at most LineBudget values (spectra x points, default
    %     2e5) every spectrum is drawn as a line;
    %   - above the budget, setData (new spectra) and markEditing show a
    %     density image of ALL spectra (log count per pixel, the vertical
    %     run between neighbouring points filled, so one steep spectrum on
    %     its own is a continuous faint track; on an evenly spaced axis of
    %     more than DensityColumns points, groups of neighbouring points
    %     share an image column and each spectrum fills its envelope, lowest
    %     to highest value, there) with full lines for the
    %     NumAtypical spectra farthest from the median spectrum and for the
    %     highlighted and excluded spectra. settle(V) draws every line
    %     again; the window calls it for all its views once the user stops
    %     editing (patworks.app.internal.AppWindow, IdleDelay). The view has
    %     no timer of its own. showAllLines(V, true) keeps lines on.
    %   No spectrum is hidden by NaN or Inf: the density image counts +Inf
    %   in its top bin and -Inf in its bottom bin, spectra with any
    %   non-finite value rank first among the atypical (so they are drawn
    %   as lines), and the info line says how many there are ("3 spectra
    %   have NaN/Inf values"), in both modes, even for a spectrum with no
    %   finite value to draw.
    %   Lines are updated in place: one line object per cohort and colour
    %   level (at most 64 levels), the spectra of one level joined by NaN.
    %
    %   Colour: lines coloured by ColorValues (viridis; the window adds
    %   one colour bar for the stack, see ColorScale) or by cohort
    %   (calibration blue, test orange, validation green); setColorValues
    %   switches between the two. Coloured by a value, several cohorts are
    %   told apart by line style: calibration solid, test dashed,
    %   validation dash-dot, others dotted. The density image is grey
    %   (#E3E6EA to #6B7280) unless the lines are coloured by a single
    %   cohort.
    %   The legend has one entry per cohort ("Calibration · 40"); in the
    %   density view "All N spectra (density)" and "K most atypical
    %   (lines)". An axis labelled in cm⁻¹ (wavenumbers) runs from high to
    %   low. Excluded spectra (markExcluded) are grey dashed lines on top
    %   of the others ("Excluded · N"; the cohort entries count the
    %   included spectra and the info line says "N included · K excluded
    %   (dashed)"); shaded ranges (shadeRanges) are coral bands behind
    %   every line ("Cut · LOW–HIGH UNIT", "Cuts · N ranges" beyond two);
    %   a guide line (setGuide) is "Guide · LEVEL". The legend sits in one
    %   row above the plot, never over the spectra.
    %
    %   Navigation is MATLAB's own (nativeNavigation): the axes toolbar
    %   (zoom in and out, pan, restore view, data tips) floats over the top
    %   right of the plot, and the default interactions zoom (scroll,
    %   pinch) and pan (drag). The vertical range follows the axis range
    %   (fitY). In range mode the default interactions are off, so a drag
    %   brushes; the toolbar still zooms.
    %
    %   Mouse (a click is a press and release without moving):
    %       drag            - pan (MATLAB's default interaction)
    %       scroll, pinch   - zoom (MATLAB's default interaction)
    %       double-click    - reset the view (ResetFcn, else resetView)
    %       click           - SpectrumClicked, the nearest spectrum
    %       Shift+click     - SpectrumClicked with Additive true
    %       Shift+drag      - SpectraBrushed: the spectra crossing the box
    %                         (Additive true)
    %       drag in range mode (setRangeMode), or right-drag
    %                       - RangeBrushed: the axis range dragged over
    %   While a box or range is dragged it is drawn (tag PATworksBrushBox).
    %   In the line view a data tip names the sample. After a pan or zoom
    %   the view calls XLimitsChangedFcn with the new [low high] (a window
    %   keeps stacked plots on the same range with it, without linkaxes,
    %   which makes MATLAB lay the figure out to read limits).
    %
    %   Options:
    %       Title, XLabel, YLabel - text of the title and the axis labels
    %       AxisLabel   - the axis label of a view without XLabel (the axis
    %                     named under the plot below it): the legend takes
    %                     the unit of the cuts from it
    %       ColorValues - one value per spectrum (viridis), or [] to colour
    %                     by cohort
    %       ColorLimits - [low high] of the colour scale (default: the
    %                     range of ColorValues); give the same limits to
    %                     views that share one scale
    %       ReverseX    - draw the axis from high to low (default: when
    %                     XLabel names cm⁻¹, a wavenumber axis)
    %       Cohort      - cohort of the spectra when setData names none
    %                     (default "Calibration")
    %       LineBudget  - most values drawn as lines while editing (2e5)
    %       NumAtypical - spectra drawn as lines over the density image (20)
    %       Tag         - tag of the axes; the title, info line and prompt
    %                     text get Tag+"Title", Tag+"Info" and Tag+"Prompt"
    %
    %   Methods:
    %       setData(V, X, AXIS, Cohort=C, SampleIDs=IDS) - show new spectra;
    %                                C names the cohort of each row
    %       markEditing(V)         - show the density view (above the budget)
    %       settle(V)              - show every spectrum as a line
    %       showAllLines(V, TF)    - always draw every line
    %       checkLegend(V), needsLegendFit(V), fitLegend(V) - for the
    %                                window: a new legend may have been
    %                                measured before its text had a size;
    %                                checkLegend measures it again in
    %                                code, fitLegend from a timer
    %       setColorValues(V, VALUES) - colour by VALUES, or by cohort ([])
    %       highlight(V, ROWS)     - draw spectra dark on top ("Selected")
    %       markExcluded(V, ROWS)  - draw spectra grey dashed, on top of
    %                                the others ("Excluded · N")
    %       markAtypical(V, ROWS)  - draw spectra dark ("N most atypical")
    %       setGuide(V, LEVEL)     - a dotted horizontal guide line (tag
    %                                PATworksGuide; NaN removes it)
    %       shadeRanges(V, RANGES) - coral bands over the n-by-2 axis ranges
    %                                (clipped to the axis; [] removes them)
    %       setRangeMode(V, TF)    - a left-drag brushes an axis range
    %                                (RangeBrushed) instead of panning
    %       setTitle(V, TEXT), setInfo(V, TEXT) - title and info line
    %       setPrompt(V, TEXT)     - a centred message instead of the
    %                                spectra ("" shows them again)
    %       fitY(V)                - fit the vertical range to the visible spectra
    %       resetView(V)           - show the full axis
    %       clickAt(V, X, Y, ADD), brush(V, XRANGE, YRANGE, ADD),
    %       brushRange(V, RANGE)   - what the mouse gestures do; they fire
    %                                the events below (ADD: Additive,
    %                                default false)
    %       SpectraView.isWavenumber(LABEL) - true for an axis label in cm⁻¹
    %       SpectraView.rankAtypical(X) - rows of X, most atypical first
    %                                (NaN/Inf first, then the squared
    %                                distance from the median spectrum)
    %
    %   Events (data: patworks.app.internal.SpectraEventData, with
    %   Indices, Range and Additive):
    %       SpectrumClicked - Indices: the spectrum nearest to the click;
    %                         Additive: Shift was held (add to the selection)
    %       SpectraBrushed  - Indices: the spectra crossing the brushed box
    %                         (every spectrum counts, also in the density
    %                         view); Additive: true for Shift+drag
    %       RangeBrushed    - Range: [low high] in axis units
    %   A window listens with addlistener(V, 'SpectrumClicked', FCN); FCN
    %   gets (V, DATA).
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       stack = tiledlayout(uipanel(fig, Position=[1 1 560 420]), 2, 1);
    %       v = patworks.app.internal.SpectraView(stack, Title="Raw", LineBudget=100);
    %       setData(v, rand(20, 50), 1:50);
    %       disp(v.Mode)          % "density": 1000 values > 100
    %       settle(v); disp(v.Mode)
    %       delete(v); delete(fig)
    %
    %   See also patworks.app.internal.AppWindow,
    %       patworks.app.internal.ColorScale, patworks.app.Preprocessing

    events
        SpectrumClicked   % A spectrum was clicked; Indices names it
        SpectraBrushed    % Spectra were brushed; Indices names them
        RangeBrushed      % An axis range was brushed; Range is [low high]
    end

    properties (SetAccess = private)
        Panel = []                          % uipanel the view made for its own layout ([] in a shared one)
        Layout                              % The tiled chart layout holding the axes
        Axes                                % The axes
        Header                              % TileHeader that draws the title and the info line
        TitleLabel                          % Text object of the title (its text: TitleString)
        InfoLabel                           % Text object of the info line (its text: InfoString)
        PromptLabel                         % Message shown instead of the spectra (text)
        Mode (1,1) string = "lines"         % "lines" or "density"
        AllLines (1,1) logical = false      % Lines at all times
        Atypical = zeros(1, 0)              % Rows drawn as lines over the density image
        NonFinite (:,1) logical = false(0, 1)  % Rows holding NaN or Inf
        Highlighted = zeros(1, 0)           % Highlighted rows
        Excluded = zeros(1, 0)              % Rows marked as excluded
        TopAtypical = zeros(1, 0)           % Rows drawn dark as the most atypical (markAtypical)
        Guide (1,1) double = NaN            % Level of the guide line (NaN: none)
        ShadedRanges = zeros(0, 2)          % Axis ranges shaded (shadeRanges)
        RangeMode (1,1) logical = false     % A left-drag brushes an axis range
        Interactive (1,1) logical = true    % MATLAB's default interactions are on (off in range mode and while a box or range is dragged)
        Density = struct('Counts', zeros(0, 0), 'XLimits', [NaN NaN], 'YLimits', [NaN NaN])
        NumSpectra (1,1) double = 0
        Cohorts (1,:) string = strings(1, 0)   % Cohort names, in legend order
        CohortOf (:,1) double = zeros(0, 1)    % Cohort (index into Cohorts) of each row
        SampleIDs (:,1) string = strings(0, 1) % Names in the data tips
        Prompt (1,1) string = ""            % Message shown instead of the plot
        LastUpdateMs = struct('Spectra', 0, 'Marks', 0, 'Limits', 0)   % Phases of the last setData (ms)
    end

    properties
        LineBudget (1,1) double {mustBePositive} = 2e5   % Values drawn as lines while editing
        ResetFcn = []        % Function run on double-click ([] = resetView)
        XLimitsChangedFcn = []   % Function of the new [low high] after the user pans or zooms
    end

    properties (SetAccess = immutable)
        NumAtypical (1,1) double = 20       % Spectra drawn as lines over the density image
    end

    properties (Dependent, SetAccess = private)
        NumVertices      % Points of the spectra drawn as lines now
        ColoredByValue   % Lines are coloured by ColorValues
        TitleString      % Text of the title
        InfoString       % Text of the info line
    end

    properties (Constant, Access = private)
        DensityRows = 200       % Intensity bins of the density image
        DensityColumns = 600    % About the plot's width in pixels: most axis bins of the density image
        MarkersPerSpectrum = 8  % Cohort markers on a value-coloured line
    end

    properties (Access = private)
        X = zeros(0, 0)
        Extent = [NaN NaN]          % [lowest highest] finite value of X
        ColumnLow = zeros(1, 0)     % Lowest and highest finite value of each column of X
        ColumnHigh = zeros(1, 0)    % (NaN: none), so fitY scans no spectra
        AxisValues = zeros(1, 0)
        ColorValues = []
        ColorLimits = []
        DefaultCohort (1,1) string = "Calibration"
        AxisLabel (1,1) string = ""   % Names the axis of a view without x label
        Groups = {}
        GroupColors = zeros(0, 3)
        GroupMarkers = strings(0, 1)
        GroupStyles = strings(0, 1)   % Line style of each group (the cohort, when coloured by a value)
        RowColors = zeros(0, 3)
        GroupLines = gobjects(0)
        Overlay = gobjects(0)
        SelectedLine = gobjects(0)
        ExcludedLine = gobjects(0)
        TopLine = gobjects(0)
        GuideLine = gobjects(0)
        Image = gobjects(0)
        OverlayAxis = []            % Axis values the overlay lines hold as XData
        Keys = struct()
        Legend = gobjects(0)
        LegendKeys = gobjects(1, 0)   % Entries the legend was made with, and their text
        LegendNames = strings(0, 1)
        Pairs = 0
        LegendIsNew (1,1) logical = false    % Not checked yet (checkLegend, fitLegend)
        LegendLarger (1,1) logical = false   % Its text is one point larger until the next fitLegend
        LinesCurrent (1,1) logical = false
        ImageCurrent (1,1) logical = false
        DensityAtypical = zeros(1, 0)   % Atypical rows of the current density image
        ShapeCurrent (1,1) logical = false
        Brush = struct('Start', [], 'Pixel', [], 'Kind', "", 'UpFcn', [], 'MotionFcn', [])
        Regions = gobjects(1, 0)    % xregion pool of shadeRanges
        BrushBox = gobjects(0)      % Patch drawn while a box or range is dragged
    end

    methods
        function obj = SpectraView(parent, options)
            arguments
                parent
                options.Title (1,1) string = ""
                options.XLabel (1,1) string = ""
                options.YLabel (1,1) string = ""
                options.AxisLabel (1,1) string = ""
                options.ColorValues {mustBeNumeric, mustBeReal} = []
                options.ColorLimits {mustBeNumeric, mustBeReal} = []
                options.ReverseX {mustBeScalarOrEmpty} = []
                options.Cohort (1,1) string = "Calibration"
                options.LineBudget (1,1) double {mustBePositive} = 2e5
                options.NumAtypical (1,1) double {mustBeInteger, mustBeNonnegative} = 20
                options.Tag (1,1) string = ""
            end
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            obj.LineBudget = options.LineBudget;
            obj.NumAtypical = options.NumAtypical;
            obj.DefaultCohort = options.Cohort;
            obj.AxisLabel = options.AxisLabel;

            if isa(parent, 'matlab.graphics.layout.TiledChartLayout')
                layout = parent;
            else
                obj.Panel = uipanel(parent, 'BorderType', 'none', 'BackgroundColor', T.Background);
                layout = tiledlayout(obj.Panel, 1, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
            end
            obj.Layout = layout;
            ax = nexttile(layout);
            ax.Tag = options.Tag;
            obj.Axes = ax;
            hold(ax, 'on');
            T.styleAxes(ax, "spectral");
            % MATLAB's own toolbar and default interactions (zoom, pan);
            % the toolbar floats, so it takes no room from the tile.
            patworks.app.internal.nativeNavigation(ax);
            % Title and info line as text the tiled layout does not measure
            % (TileHeader): the info line changes with every switch between
            % density and lines, and a title and subtitle that changed left
            % an empty band between them.
            obj.Header = patworks.app.internal.TileHeader(ax, Title=options.Title, Tag=options.Tag);
            obj.TitleLabel = obj.Header.TitleText;
            obj.InfoLabel = obj.Header.InfoText;
            obj.PromptLabel = text(ax, 0.5, 0.5, '', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                'FontName', T.FontName, 'FontSize', T.points(T.FontSize), 'Color', T.MutedText, ...
                'Visible', 'off', 'HitTest', 'off', 'PickableParts', 'none', ...
                'HandleVisibility', 'off', 'Tag', options.Tag + "Prompt");
            ax.XAxis.LimitsChangedFcn = @(~, event) obj.onXLimits(event);
            ax.ButtonDownFcn = @(~, ~) obj.onPress();
            if strlength(options.XLabel) > 0
                xlabel(ax, options.XLabel);
            end
            reverse = options.ReverseX;
            if isempty(reverse)
                reverse = patworks.app.internal.SpectraView.isWavenumber(options.XLabel);
            end
            if logical(reverse)
                ax.XDir = 'reverse';
            end
            if strlength(options.YLabel) > 0
                ylabel(ax, options.YLabel);
            end
            % Drawn first, so every line lies on top of it.
            obj.Image = image('Parent', ax, 'CData', ones(1, 1, 3), 'XData', [0 1], 'YData', [0 1], ...
                'AlphaData', 0, 'Visible', 'off', 'HitTest', 'off', 'PickableParts', 'none', ...
                'HandleVisibility', 'off', 'Tag', 'PATworksDensity');

            % Legend entries: one per cohort, not one per spectrum.
            common = {'HitTest', 'off', 'PickableParts', 'none'};
            obj.Keys.Cohorts = gobjects(1, 0);
            obj.Keys.Density = line(ax, NaN, NaN, 'LineWidth', 8, 'Tag', 'PATworksDensityKey', common{:});
            obj.Keys.Atypical = line(ax, NaN, NaN, 'LineWidth', S.LineWidth, ...
                'Tag', 'PATworksAtypicalKey', common{:});
            obj.Keys.Selected = line(ax, NaN, NaN, 'LineWidth', 1.8, 'Color', T.Selection, ...
                'DisplayName', 'Selected', 'Tag', 'PATworksSelectedKey', common{:});
            obj.Keys.Excluded = line(ax, NaN, NaN, 'LineWidth', 1.2, 'LineStyle', '--', ...
                'Color', T.Excluded, 'DisplayName', 'Excluded', 'Tag', 'PATworksExcludedKey', common{:});
            obj.Keys.Top = line(ax, NaN, NaN, 'LineWidth', 1.5, 'Color', T.Text, ...
                'Tag', 'PATworksTopKey', common{:});
            coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            obj.Keys.Cuts = [patch(ax, NaN, NaN, coral, 'FaceAlpha', 0.12, 'EdgeColor', coral, ...
                'Tag', 'PATworksCutKey', common{:}), patch(ax, NaN, NaN, coral, 'FaceAlpha', 0.12, ...
                'EdgeColor', coral, 'Tag', 'PATworksCutKey', common{:})];
            obj.Keys.Guide = line(ax, NaN, NaN, 'LineWidth', 1.4, 'LineStyle', ':', ...
                'Color', T.Heading, 'Tag', 'PATworksGuideKey', common{:});

            obj.storeColors(options.ColorValues, options.ColorLimits);
        end

        function setColorValues(obj, values, limits)
            %setColorValues - Colour the lines by VALUES, or by cohort ([])
            %   setColorValues(V, VALUES) colours the spectra by VALUES (one
            %   per spectrum, viridis) as the ColorValues option does;
            %   setColorValues(V, VALUES, LIMITS) fixes the colour range;
            %   setColorValues(V, []) colours them by cohort again. The
            %   lines are made again and drawn.
            arguments
                obj
                values {mustBeNumeric, mustBeReal} = []
                limits {mustBeNumeric, mustBeReal} = []
            end
            obj.storeColors(values, limits);
            if ~obj.isDrawable() || isempty(obj.X)
                return
            end
            obj.createLines(obj.NumSpectra);
            obj.LinesCurrent = false;
            obj.ImageCurrent = false;
            if obj.Prompt ~= ""
                return
            end
            if obj.Mode == "lines" && obj.fitsBudget()
                obj.drawLines();
            else
                obj.drawDensity();
            end
            obj.drawMarks();
        end

        function delete(obj)
            %DELETE - Remove the axes (and the panel the view made)
            if ~isempty(obj.Axes) && isvalid(obj.Axes)
                delete(obj.Axes);
            end
            if ~isempty(obj.Panel) && isvalid(obj.Panel)
                delete(obj.Panel);
            end
        end

        function count = get.NumVertices(obj)
            width = size(obj.X, 2);
            if obj.Mode == "lines"
                count = numel(obj.X);
            else
                count = numel(obj.Atypical) * width;
            end
            count = count + (numel(obj.Highlighted) + numel(obj.Excluded)) * width;
        end

        function tf = get.ColoredByValue(obj)
            tf = obj.NumSpectra > 0 && numel(obj.ColorValues) == obj.NumSpectra && ...
                any(isfinite(obj.ColorValues));
        end

        function text = get.TitleString(obj)
            text = obj.Header.Title;
        end

        function text = get.InfoString(obj)
            text = obj.Header.Info;
        end

        function setData(obj, X, axisValues, options)
            %setData - Show new spectra: lines within the budget, else density first
            %   setData(V, X, AXIS) shows the rows of X against AXIS (one
            %   value per column).
            %   setData(..., Cohort=C) names the cohort of each row (a
            %   string per row, or one for all); without it the rows keep
            %   their cohorts (the view's Cohort when the number of rows
            %   changes). SampleIDs=IDS names the rows in the data tips.
            arguments
                obj
                X {mustBeNumeric, mustBeReal}
                axisValues {mustBeNumeric, mustBeReal, mustBeVector}
                options.Cohort {mustBeText} = strings(0, 1)
                options.SampleIDs = []
            end
            if ~ismatrix(X) || numel(axisValues) ~= size(X, 2)
                error('patworks:app:AxisSize', 'The axis must hold one value per column of X.');
            end
            if ~obj.isDrawable()
                return
            end
            count = size(X, 1);
            [names, members] = obj.cohortsOf(string(options.Cohort), count);
            ids = obj.SampleIDs;
            if ~isempty(options.SampleIDs)
                ids = reshape(string(options.SampleIDs), [], 1);
                if numel(ids) ~= count
                    error('patworks:app:SampleIDs', 'Give one sample ID per spectrum.');
                end
            elseif numel(ids) ~= count
                ids = "Spectrum " + string((1:count).');
            end
            if count ~= obj.NumSpectra || ~isequal(names, obj.Cohorts) || ~isequal(members, obj.CohortOf)
                obj.Cohorts = names;
                obj.CohortOf = members;
                obj.createLines(count);
            end
            if ~isequal(ids, obj.SampleIDs) || size(X, 2) ~= size(obj.X, 2)
                obj.ShapeCurrent = false;
            end
            obj.SampleIDs = ids;
            obj.X = double(X);
            [obj.ColumnLow, obj.ColumnHigh] = columnExtent(obj.X);
            obj.Extent = [NaN NaN];
            if ~isempty(obj.X)
                obj.Extent = [min(obj.ColumnLow), max(obj.ColumnHigh)];
            end
            obj.NonFinite = nonFiniteRows(obj.X);
            obj.AxisValues = reshape(double(axisValues), 1, []);
            obj.LinesCurrent = false;
            obj.ImageCurrent = false;
            obj.hidePrompt();
            phase = tic;
            if obj.fitsBudget()
                obj.drawLines();
            else
                obj.drawDensity();
            end
            spectraMs = 1000 * toc(phase);
            phase = tic;
            obj.drawMarks();
            if ~isempty(obj.ShadedRanges) || ~isempty(obj.Regions)
                obj.drawRegions();   % clipped to the new axis
            end
            marksMs = 1000 * toc(phase);
            phase = tic;
            obj.fitY();
            obj.LastUpdateMs = struct('Spectra', spectraMs, 'Marks', marksMs, ...
                'Limits', 1000 * toc(phase));
        end

        function markEditing(obj)
            %markEditing - Show the density view until settle
            %   markEditing(V) is for a window that wants this view in its
            %   fast view without new spectra. Within the budget it does
            %   nothing.
            if ~obj.isDrawable() || isempty(obj.X) || obj.fitsBudget() || obj.Prompt ~= ""
                return
            end
            if obj.Mode == "lines"
                obj.drawDensity();
                obj.drawMarks();
            end
        end

        function settle(obj)
            %settle - Replace the density image by every spectrum as a line
            if obj.needsSettle()
                obj.drawLines();
                obj.drawMarks();
            end
        end

        function tf = needsSettle(obj)
            %needsSettle - Whether settle has lines to draw
            %   Not while a prompt hides the spectra: the view keeps its
            %   mode for when they come back.
            tf = obj.isDrawable() && obj.Mode == "density" && obj.Prompt == "";
        end

        function tf = needsLegendFit(obj)
            %needsLegendFit - Whether MATLAB has yet to measure the legend again
            %   MATLAB sometimes lays a new legend out with a stand-in for
            %   its text (44 px high instead of 16) and keeps that: 28 px
            %   of empty room above the plot until the next resize. TF is
            %   true for a new legend until checkLegend or fitLegend has
            %   dealt with it. Reads nothing that lays the plot out.
            tf = ~isempty(obj.Legend) && isvalid(obj.Legend) && ...
                (obj.LegendIsNew || obj.LegendLarger) && obj.Prompt == "";
        end

        function fitLegend(obj)
            %fitLegend - One of two steps that make MATLAB measure a new legend again
            %   The first call makes its text one point larger, the next
            %   one gives it its size back; MATLAB draws in between. For
            %   the window's idle timer: it only sets, so it cannot stop
            %   MATLAB (see AppWindow). A new legend in its place does not
            %   do: made too early, it is measured with the same stand-in.
            if ~obj.needsLegendFit()
                return
            end
            [~, kind] = strtok(getenv('V'), '_'); kind = extractBefore(string(kind(2:end)) + "-", "-");
            n = numel(obj.LegendKeys);
            if obj.LegendLarger
                switch kind
                    case {"cols1", "cols3"}, obj.Legend.NumColumns = n;
                    case "none"
                    otherwise, obj.Legend.FontSize = legendSize();
                end
                obj.Pairs = obj.Pairs + 1;
            else
                switch kind
                    case {"cols1", "cols3"}, obj.Legend.NumColumns = n + 1;
                    case "none"
                    otherwise, obj.Legend.FontSize = legendSize() + 1;
                end
            end
            obj.LegendLarger = ~obj.LegendLarger;
            if ~obj.LegendLarger && endsWith(kind, "3") && obj.Pairs < 3
                obj.LegendIsNew = true;
                return
            end
            obj.LegendIsNew = false;
        end

        function checkLegend(obj, maxHeight)
            %checkLegend - Measure a new legend again if it is too high
            %   checkLegend(V), called after a drawnow by code (not by a
            %   timer: it reads a position), gives the text of a new legend
            %   higher than 30 pixels another size and back, with a drawnow
            %   after each, once: a legend that needs more rows keeps them.
            %   checkLegend(V, MAXHEIGHT) sets the height.
            arguments
                obj
                maxHeight (1,1) double = 30
            end
            if ~obj.needsLegendFit()
                return
            end
            obj.LegendLarger = false; obj.LegendIsNew = false;
            for attempt = 1:3
                box = getpixelposition(obj.Legend);
                if box(4) <= maxHeight, return, end
                obj.Legend.FontSize = legendSize() + 1; drawnow;
                if ~isvalid(obj) || ~isvalid(obj.Legend), return, end
                obj.Legend.FontSize = legendSize(); drawnow;
                if ~isvalid(obj) || ~isvalid(obj.Legend), return, end
            end
        end

        function showAllLines(obj, enabled)
            %showAllLines - Draw every spectrum as a line at all times
            arguments
                obj
                enabled (1,1) logical = true
            end
            obj.AllLines = enabled;
            if enabled
                obj.settle();
            end
        end

        function highlight(obj, rows)
            %highlight - Highlight spectra (dark lines on top, "Selected" in the legend)
            obj.Highlighted = obj.checkRows(rows);
            obj.drawMarks();
        end

        function markAtypical(obj, rows)
            %markAtypical - Draw spectra dark as the most atypical ("N most atypical")
            %   markAtypical(V, ROWS) draws the spectra ROWS as dark lines
            %   over the others, for example the first of a list sorted most
            %   atypical first; markAtypical(V, []) removes them. An aid:
            %   it selects nothing.
            obj.TopAtypical = obj.checkRows(rows);
            obj.drawMarks();
        end

        function setGuide(obj, level)
            %setGuide - A dotted horizontal guide line at LEVEL ("Guide · LEVEL")
            %   setGuide(V, LEVEL) draws the line (tag PATworksGuide);
            %   setGuide(V, NaN) or setGuide(V, []) removes it. It selects
            %   nothing.
            arguments
                obj
                level {mustBeNumeric, mustBeReal, mustBeScalarOrEmpty} = NaN
            end
            if isempty(level)
                level = NaN;
            end
            obj.Guide = double(level);
            if ~obj.isDrawable()
                return
            end
            if isnan(obj.Guide)
                if ~isempty(obj.GuideLine) && isvalid(obj.GuideLine)
                    obj.GuideLine.Visible = 'off';
                end
            elseif isempty(obj.GuideLine) || ~isvalid(obj.GuideLine)
                T = patworks.app.internal.AppTheme;
                % Dotted: excluded spectra are grey and dashed.
                obj.GuideLine = yline(obj.Axes, obj.Guide, ':', 'Color', T.Heading, 'LineWidth', 1.4, ...
                    'HandleVisibility', 'off', 'Tag', 'PATworksGuide');
                try
                    set(obj.GuideLine, 'HitTest', 'off', 'PickableParts', 'none');
                catch
                    % The line still shows the level.
                end
            else
                set(obj.GuideLine, 'Value', obj.Guide, 'Visible', 'on');
            end
            obj.drawMarks();
        end

        function markExcluded(obj, rows)
            %markExcluded - Draw spectra grey dashed, on top of the others
            %   markExcluded(V, ROWS) takes ROWS out of their cohort's lines
            %   and draws them as one grey dashed line over the other
            %   spectra ("Excluded · N" in the legend; the cohort entries
            %   count the included spectra): an excluded spectrum is never
            %   hidden. Above the line budget the view shows its density
            %   view until the window settles it.
            rows = obj.checkRows(rows);
            changed = ~isequal(rows, obj.Excluded);
            obj.Excluded = rows;
            if changed
                obj.LinesCurrent = false;
                obj.ShapeCurrent = false;
                if obj.isDrawable() && ~isempty(obj.X) && obj.Prompt == ""
                    if obj.Mode == "lines" && obj.fitsBudget()
                        obj.drawLines();
                    else
                        obj.drawDensity();
                    end
                end
            end
            obj.drawMarks();
        end

        function shadeRanges(obj, ranges)
            %shadeRanges - Coral bands behind the spectra over axis ranges
            %   shadeRanges(V, RANGES) shades each row [low high] of the
            %   n-by-2 RANGES (axis units), clipped to the axis of the
            %   data; shadeRanges(V, []) removes them. The bands are
            %   xregion objects (tag PATworksCutRange) reused from one call
            %   to the next, so an update only moves them.
            arguments
                obj
                ranges {mustBeNumeric, mustBeReal} = zeros(0, 2)
            end
            if isempty(ranges)
                ranges = zeros(0, 2);
            elseif ~ismatrix(ranges) || size(ranges, 2) ~= 2
                error('patworks:app:RangeSize', 'Give the ranges as an n-by-2 matrix [low high].');
            end
            obj.ShadedRanges = sort(double(ranges), 2);
            obj.drawRegions();
            obj.drawMarks();
        end

        function setRangeMode(obj, enabled)
            %setRangeMode - A left-drag brushes an axis range instead of panning
            %   setRangeMode(V, true): dragging with the left button draws
            %   a coral band and fires RangeBrushed on release (MATLAB's
            %   default interactions are off, so the drag does not pan;
            %   the axes toolbar still zooms; a click selects nothing).
            %   setRangeMode(V, false) turns the default interactions
            %   (pan, zoom) on again.
            arguments
                obj
                enabled (1,1) logical = true
            end
            obj.RangeMode = enabled;
            if obj.isDrawable() && obj.Brush.Kind == ""
                obj.setInteractive(~enabled);
            end
        end

        function setTitle(obj, text)
            %setTitle - Text of the title (only set when it changes)
            if isvalid(obj.TitleLabel)
                obj.Header.setTitle(text);
            end
        end

        function setInfo(obj, text)
            %setInfo - Text of the info line (only set when it changes)
            if isvalid(obj.InfoLabel)
                obj.Header.setInfo(text);
            end
        end

        function setPrompt(obj, text)
            %setPrompt - Show a centred message instead of the spectra ("" = the spectra)
            %   The title stays; the axis, the spectra and the legend hide.
            arguments
                obj
                text (1,1) string
            end
            if text == obj.Prompt || ~obj.isDrawable()
                return
            end
            if strlength(text) == 0
                obj.hidePrompt();
                if ~isempty(obj.X)
                    if obj.Mode == "density"
                        obj.drawDensity();
                    else
                        obj.drawLines();
                    end
                end
                return
            end
            obj.Prompt = text;
            obj.PromptLabel.String = text;
            obj.PromptLabel.Visible = 'on';
            obj.Axes.Visible = 'off';
            set([obj.GroupLines(:); obj.Overlay(:); obj.Image(:); obj.SelectedLine(:); ...
                obj.ExcludedLine(:); obj.Regions(:)], 'Visible', 'off');
            if ~isempty(obj.Legend) && isvalid(obj.Legend)
                obj.Legend.Visible = 'off';
            end
            obj.setInfo("");
            setappdata(obj.Axes, 'PATworksPromptShown', true);
            patworks.app.internal.nativeNavigation(obj.Axes);   % no toolbar over a prompt
        end

        function fitY(obj)
            %fitY - Fit the vertical range to the spectra inside the visible axis range
            if ~isvalid(obj) || ~obj.isDrawable() || isempty(obj.X)
                return
            end
            ax = obj.Axes;
            % With automatic x limits the whole axis shows: the stored
            % extent, without reading XLim (which would make MATLAB lay out
            % the figure in the middle of an update).
            yRange = obj.Extent;
            if ax.XLimMode == "manual"
                limits = ax.XLim;
                inside = obj.AxisValues >= limits(1) & obj.AxisValues <= limits(2);
                if any(inside) && ~all(inside)
                    yRange = [min(obj.ColumnLow(inside)), max(obj.ColumnHigh(inside))];
                end
            end
            low = yRange(1);
            high = yRange(2);
            if ~(isfinite(low) && isfinite(high))
                return
            end
            if high > low
                target = patworks.app.internal.openLimits(low, high);
            else
                target = high + 0.05 * max(abs(high), 1) * [-1 1];
            end
            % Set only a change: new limits make the tiled layout measure
            % the tick labels again.
            if ax.YLimMode ~= "manual" || ~isequal(ax.YLim, target)
                ax.YLim = target;
            end
        end

        function resetView(obj)
            %resetView - Show the full axis and fit the vertical range
            if obj.isDrawable()
                obj.Axes.XLimMode = 'auto';
                obj.fitY();
            end
        end

        function index = clickAt(obj, x, y, additive)
            %clickAt - The spectrum drawn nearest to (X, Y); fires SpectrumClicked
            %   INDEX = clickAt(V, X, Y) returns the row of the spectrum
            %   that passes closest to the point at the axis value nearest
            %   X ([] without data). In the density view only the spectra
            %   drawn as lines count. clickAt(V, X, Y, true) is a
            %   Shift+click: the event's Additive is true.
            if nargin < 4
                additive = false;
            end
            index = zeros(1, 0);
            if isempty(obj.X)
                return
            end
            [~, column] = min(abs(obj.AxisValues - x));
            candidates = 1:obj.NumSpectra;
            if obj.Mode == "density"
                candidates = unique([obj.Atypical, obj.Highlighted, obj.Excluded]);
            end
            if isempty(candidates)
                return
            end
            [gap, nearest] = min(abs(obj.X(candidates, column) - y));
            if isnan(gap)
                return
            end
            index = candidates(nearest);
            notify(obj, 'SpectrumClicked', patworks.app.internal.SpectraEventData(index, [], ...
                logical(additive)));
        end

        function indices = brush(obj, xRange, yRange, additive)
            %brush - Spectra that cross a box; fires SpectraBrushed
            %   INDICES = brush(V, [X1 X2], [Y1 Y2]) returns the rows of the
            %   spectra with a point inside the box (every spectrum counts,
            %   also in the density view). brush(..., true) is a Shift+drag:
            %   the event's Additive is true.
            arguments
                obj
                xRange (1,2) double
                yRange (1,2) double
                additive (1,1) logical = false
            end
            indices = zeros(1, 0);
            if isempty(obj.X)
                return
            end
            xRange = sort(xRange);
            yRange = sort(yRange);
            inside = obj.AxisValues >= xRange(1) & obj.AxisValues <= xRange(2);
            values = obj.X(:, inside);
            indices = reshape(find(any(values >= yRange(1) & values <= yRange(2), 2)), 1, []);
            notify(obj, 'SpectraBrushed', patworks.app.internal.SpectraEventData(indices, [], additive));
        end

        function range = brushRange(obj, range)
            %brushRange - An axis range [low high]; fires RangeBrushed
            arguments
                obj
                range (1,2) double
            end
            range = sort(range);
            notify(obj, 'RangeBrushed', patworks.app.internal.SpectraEventData(zeros(1, 0), range));
        end
    end

    methods (Static)
        function tf = isWavenumber(label)
            %isWavenumber - True for an axis label in reciprocal centimetres
            %   Such an axis (Raman, mid-IR) is drawn from high to low.
            arguments
                label (1,1) string
            end
            tf = contains(lower(label), ["cm⁻¹", "cm-1", "cm^-1", "cm^{-1}", "1/cm"]);
        end

        function order = rankAtypical(X, reference)
            %rankAtypical - Rows of X from the most to the least atypical
            %   ORDER = SpectraView.rankAtypical(X) returns every row index
            %   of X: rows holding NaN or Inf first, then by decreasing
            %   squared distance from the median spectrum (the ranking of
            %   the density view on an axis it does not bin); ties keep
            %   the row order. A column that is NaN in every row is a gap
            %   (a cut range drawn as a break in the lines) and does not
            %   count. An aid for sorting: it selects nothing.
            %   ORDER = SpectraView.rankAtypical(X, REFERENCE) takes the
            %   median over the rows REFERENCE (logical, one per row; for
            %   example the calibration rows only) and still ranks every
            %   row.
            arguments
                X {mustBeNumeric, mustBeReal}
                reference (:,1) logical = true(size(X, 1), 1)
            end
            if numel(reference) ~= size(X, 1)
                error('patworks:app:ReferenceSize', 'Give one reference flag per row of X.');
            end
            X = double(X);
            nonFinite = nonFiniteRows(X);
            X(~isfinite(X)) = NaN;
            if ~any(reference)
                reference(:) = true;
            end
            centre = median(X(reference, :), 1, 'omitnan');
            distance = sum((X - centre) .^ 2, 2, 'omitnan');
            [~, order] = sortrows([double(nonFinite), distance], [-1 -2]);
            order = reshape(order, 1, []);
        end
    end

    methods (Access = private)
        function storeColors(obj, values, limits)
            % ColorValues and the colour range they map onto.
            values = double(values(:));
            obj.ColorValues = values;
            obj.ColorLimits = [];
            if any(isfinite(values))
                limits = double(limits(:).');
                if numel(limits) ~= 2 || ~all(isfinite(limits))
                    limits = [min(values(isfinite(values))), max(values(isfinite(values)))];
                end
                if limits(2) <= limits(1)
                    limits = limits(1) + [-0.5 0.5];
                end
                obj.ColorLimits = limits;
            end
        end

        function tf = isDrawable(obj)
            tf = ~isempty(obj.Axes) && isvalid(obj.Axes);
        end

        function tf = fitsBudget(obj)
            tf = obj.AllLines || numel(obj.X) <= obj.LineBudget;
        end

        function onXLimits(obj, event)
            % New x limits: fit y; after a pan or zoom (manual limits) tell
            % XLimitsChangedFcn, which a window uses to move another plot.
            obj.fitY();
            if isempty(obj.XLimitsChangedFcn) || ~obj.isDrawable() || obj.Axes.XLimMode ~= "manual"
                return
            end
            limits = [];
            try
                limits = event.NewLimits;
            catch
                % Called without event data (tests): nothing to pass on.
            end
            if numel(limits) == 2
                feval(obj.XLimitsChangedFcn, limits);
            end
        end

        function hidePrompt(obj)
            % Show the axis again; the caller draws the spectra.
            if obj.Prompt == ""
                return
            end
            obj.Prompt = "";
            obj.PromptLabel.Visible = 'off';
            obj.Axes.Visible = 'on';
            if isappdata(obj.Axes, 'PATworksPromptShown')
                rmappdata(obj.Axes, 'PATworksPromptShown');
            end
            patworks.app.internal.nativeNavigation(obj.Axes);   % the toolbar is back
            set([obj.SelectedLine(:); obj.ExcludedLine(:)], 'Visible', 'on');
            obj.drawRegions();
            if ~isempty(obj.Legend) && isvalid(obj.Legend)
                obj.Legend.Visible = 'on';
            end
        end

        function [names, members] = cohortsOf(obj, given, count)
            % Cohort names (first-appearance order) and the cohort of each row.
            if isempty(given)
                if count == obj.NumSpectra && ~isempty(obj.Cohorts)
                    names = obj.Cohorts;
                    members = obj.CohortOf;
                    return
                end
                given = obj.DefaultCohort;
            end
            given = reshape(given, [], 1);
            if isscalar(given)
                given = repmat(given, count, 1);
            elseif numel(given) ~= count
                error('patworks:app:CohortSize', 'Give one cohort per spectrum, or one for all.');
            end
            [names, ~, members] = unique(given, 'stable');
            names = reshape(names, 1, []);
            members = reshape(double(members), [], 1);
        end

        function createLines(obj, count)
            % Line objects for COUNT spectra: groups, overlays, marks, keys.
            delete([obj.GroupLines(:); obj.Overlay(:); obj.SelectedLine(:); ...
                obj.ExcludedLine(:); obj.TopLine(:); obj.Keys.Cohorts(:)]);
            obj.NumSpectra = count;
            obj.buildGroups(count);
            ax = obj.Axes;
            S = patworks.plotting.Style;
            width = 1.5;
            alpha = 0.75;
            if count > 100
                width = 1;
                alpha = 0.6;
            end
            if ~isempty(obj.CohortOf) && max(accumarray(obj.CohortOf(:), 1)) > 100
                alpha = 0.25;   % a cohort of more than 100 spectra: light, to see through
            end
            groups = numel(obj.Groups);
            hidden = {'HandleVisibility', 'off'};
            press = {'ButtonDownFcn', @(~, ~) obj.onPress()};
            T = patworks.app.internal.AppTheme;
            marks = {'HitTest', 'off', 'PickableParts', 'none', hidden{:}};
            obj.GroupLines = reshape(plot(ax, nan(2, groups), nan(2, groups), 'LineWidth', width, ...
                'Tag', 'PATworksSpectra', 'MarkerSize', 4, hidden{:}, press{:}), 1, []);
            set(obj.GroupLines, {'Color'}, num2cell([obj.GroupColors, repmat(alpha, groups, 1)], 2), ...
                {'Marker'}, cellstr(obj.GroupMarkers), {'LineStyle'}, cellstr(obj.GroupStyles));
            overlays = min(obj.NumAtypical, count);
            obj.Overlay = gobjects(1, 0);
            obj.OverlayAxis = [];
            if overlays > 0
                obj.Overlay = reshape(plot(ax, nan(2, overlays), nan(2, overlays), 'LineWidth', 1.2, ...
                    'Visible', 'off', 'Tag', 'PATworksAtypical', hidden{:}, press{:}), 1, []);
            end
            % Made after the spectra: excluded spectra (grey dashed) and the
            % most atypical (dark) on top of them, the selection on top of all.
            obj.ExcludedLine = line(ax, NaN, NaN, 'LineWidth', 1.2, 'LineStyle', '--', ...
                'Color', [T.Excluded 0.9], 'Tag', 'PATworksExcludedMark', marks{:});
            obj.TopLine = line(ax, NaN, NaN, 'LineWidth', 1.5, 'Color', T.Text, ...
                'Tag', 'PATworksTopAtypical', marks{:});
            obj.SelectedLine = line(ax, NaN, NaN, 'LineWidth', 1.8, 'Color', T.Selection, ...
                'Tag', 'PATworksSelectionMark', marks{:});

            % One legend key per cohort; grey while the lines show the values.
            byValue = obj.ColoredByValue;
            several = numel(obj.Cohorts) > 1;
            obj.Keys.Cohorts = gobjects(1, numel(obj.Cohorts));
            for c = 1:numel(obj.Cohorts)
                color = cohortStyle(obj.Cohorts(c), c);
                style = "-";
                if byValue
                    color = T.Heading;
                end
                if byValue && several
                    style = cohortLineStyle(obj.Cohorts(c));
                end
                obj.Keys.Cohorts(c) = line(ax, NaN, NaN, 'LineWidth', S.LineWidth, 'Color', color, ...
                    'LineStyle', style, 'HitTest', 'off', ...
                    'PickableParts', 'none', 'Tag', 'PATworksCohortKey');
            end
            neutral = obj.neutralDensity();
            [color, ~] = cohortStyle(obj.firstCohort(), 1);
            if neutral
                set(obj.Keys.Density, 'Color', (T.DensityLight + T.DensityDark) / 2);
                set(obj.Keys.Atypical, 'Color', T.Heading);
            else
                set(obj.Keys.Density, 'Color', 1 - 0.55 * (1 - color));
                set(obj.Keys.Atypical, 'Color', color);
            end
            obj.Highlighted = obj.Highlighted(obj.Highlighted <= count);
            obj.Excluded = obj.Excluded(obj.Excluded <= count);
            obj.TopAtypical = obj.TopAtypical(obj.TopAtypical <= count);
            obj.ShapeCurrent = false;
        end

        function name = firstCohort(obj)
            name = obj.DefaultCohort;
            if ~isempty(obj.Cohorts)
                name = obj.Cohorts(1);
            end
        end

        function tf = neutralDensity(obj)
            % A grey density image unless the lines show one cohort's colour.
            tf = obj.ColoredByValue || numel(obj.Cohorts) > 1;
        end

        function buildGroups(obj, count)
            % Spectra of one cohort and colour level share a line object.
            cohortColors = zeros(numel(obj.Cohorts), 3);
            for c = 1:numel(obj.Cohorts)
                cohortColors(c, :) = cohortStyle(obj.Cohorts(c), c);
            end
            styles = repmat("-", numel(obj.Cohorts), 1);
            if obj.ColoredByValue
                values = obj.ColorValues;
                finite = isfinite(values);
                map = patworks.plotting.internal.colorMap('viridis');
                levels = min(64, count);
                relative = (values - obj.ColorLimits(1)) / diff(obj.ColorLimits);
                level = min(levels, max(1, 1 + floor(relative * levels)));
                centre = (level - 0.5) / levels;
                colors = repmat([0.6 0.6 0.6], count, 1);
                colors(finite, :) = map(1 + round(centre(finite) * (size(map, 1) - 1)), :);
                level(~finite) = levels + 1;
                markers = repmat("none", numel(obj.Cohorts), 1);
                if numel(obj.Cohorts) > 1
                    % The line style still shows the cohort (markers at
                    % fixed positions would read as spikes).
                    for c = 1:numel(obj.Cohorts)
                        styles(c) = cohortLineStyle(obj.Cohorts(c));
                    end
                end
            else
                colors = cohortColors(obj.CohortOf, :);
                if ~isempty(obj.ColorValues)
                    colors(:) = 0.6;   % every colour value missing: grey
                end
                level = ones(count, 1);
                levels = 1;
                markers = repmat("none", numel(obj.Cohorts), 1);
            end
            key = (obj.CohortOf - 1) * (levels + 1) + level;
            used = unique(key).';
            obj.Groups = cell(1, numel(used));
            obj.GroupColors = zeros(numel(used), 3);
            obj.GroupMarkers = strings(numel(used), 1);
            obj.GroupStyles = strings(numel(used), 1);
            for g = 1:numel(used)
                members = find(key == used(g)).';
                obj.Groups{g} = members;
                obj.GroupColors(g, :) = colors(members(1), :);
                obj.GroupMarkers(g) = markers(obj.CohortOf(members(1)));
                obj.GroupStyles(g) = styles(obj.CohortOf(members(1)));
            end
            obj.RowColors = colors;
        end

        function drawLines(obj)
            % Every spectrum as a line; the density image is hidden.
            if ~obj.LinesCurrent
                count = numel(obj.Groups);
                xData = cell(count, 1);
                yData = cell(count, 1);
                xRow = [obj.AxisValues, NaN];
                if ~obj.ShapeCurrent
                    % Marker positions of the old shape may lie beyond the new data.
                    set(obj.GroupLines(obj.GroupMarkers ~= "none"), 'MarkerIndices', 1);
                end
                for g = 1:count
                    members = obj.drawnMembers(g);
                    block = [obj.X(members, :), nan(numel(members), 1)].';
                    yData{g} = block(:).';
                    xData{g} = repmat(xRow, 1, numel(members));
                end
                set(obj.GroupLines, {'XData', 'YData'}, [xData, yData]);
                obj.LinesCurrent = true;
                if ~obj.ShapeCurrent
                    obj.updateShape();
                end
            end
            setVisible(obj.GroupLines, true);
            setVisible(obj.Overlay, false);
            % The hidden image keeps the extent of the data, so the tight
            % axis limits never reach beyond it.
            setVisible(obj.Image, false);
            extent = obj.Extent;
            if all(isfinite(extent))
                setChanged(obj.Image, 'XData', [min(obj.AxisValues), max(obj.AxisValues)]);
                setChanged(obj.Image, 'YData', extent);
            end
            obj.Mode = "lines";
            obj.Atypical = zeros(1, 0);
            obj.setInfo(obj.countText() + obj.nonFiniteNote());
        end

        function updateShape(obj)
            % Cohort markers and data tips: they depend on the rows of each
            % line and the number of points, not on the values.
            width = numel(obj.AxisValues);
            picks = unique(round(linspace(1, width, obj.MarkersPerSpectrum)));
            tips = categorical(obj.SampleIDs);
            xName = string(obj.Axes.XLabel.String);
            yName = string(obj.Axes.YLabel.String);
            if strlength(xName) == 0
                xName = "x";
            end
            if strlength(yName) == 0
                yName = "y";
            end
            for g = 1:numel(obj.Groups)
                members = obj.drawnMembers(g);
                target = obj.GroupLines(g);
                if isempty(members)
                    continue   % every spectrum of the group is excluded: no data
                end
                if obj.GroupMarkers(g) ~= "none"
                    starts = (0:numel(members) - 1).' * (width + 1);
                    target.MarkerIndices = reshape((starts + picks).', 1, []);
                end
                rows = {'Sample', tips(repelem(members, width + 1)); ...
                    xName, 'XData'; yName, 'YData'};
                patworks.plotting.internal.attachDataTips(target, rows, ReplaceXY=true);
            end
            obj.ShapeCurrent = true;
        end

        function drawDensity(obj)
            % Density image of every spectrum, lines for the atypical ones.
            if ~obj.ImageCurrent
                obj.computeDensity();
                obj.ImageCurrent = true;
            end
            % Lines mode clears Atypical; a cached image brings its rows back.
            obj.Atypical = obj.DensityAtypical;
            % Only what changes is set: an edit in the density view sends
            % the image and the atypical lines, nothing else.
            setVisible(obj.GroupLines, false);
            setVisible(obj.Image, true);
            % Excluded spectra keep their muted line, not a cohort colour.
            shown = ~ismember(obj.Atypical, obj.Excluded);
            setVisible(obj.Overlay(shown), true);
            setVisible(obj.Overlay([~shown, false(1, numel(obj.Overlay) - numel(shown))]), false);
            obj.Mode = "density";
            excludedNote = "";
            if ~isempty(obj.Excluded)
                excludedNote = sprintf(" · %d excluded (dashed)", numel(obj.Excluded));
            end
            obj.setInfo(sprintf("Density of all %d spectra · lines: %d most atypical", ...
                size(obj.X, 1), numel(obj.Atypical)) + excludedNote + obj.nonFiniteNote());
        end

        function text = countText(obj)
            % "12 spectra", or "58 included · 2 excluded (dashed)".
            count = size(obj.X, 1);
            excluded = numel(obj.Excluded);
            if excluded == 0
                text = string(sprintf('%d spectra', count));
            else
                text = string(sprintf('%d included · %d excluded (dashed)', count - excluded, excluded));
            end
        end

        function note = nonFiniteNote(obj)
            % " · N spectra have NaN/Inf values", or "" when there are none.
            count = nnz(obj.NonFinite);
            note = "";
            if count == 1
                note = " · 1 spectrum has NaN/Inf values";
            elseif count > 1
                note = sprintf(" · %d spectra have NaN/Inf values", count);
            end
        end

        function computeDensity(obj)
            % Log-count image (intensity bins x axis bins) and the atypical rows.
            X = obj.X;
            [count, width] = size(X);
            low = obj.Extent(1);
            high = obj.Extent(2);
            if ~(isfinite(low) && isfinite(high))
                low = 0;
                high = 1;
            elseif high <= low
                low = low - 0.5;
                high = high + 0.5;
            end
            if any(isinf(X), 'all')
                % Counted at the edge of the image: +Inf in the top bin,
                % -Inf in the bottom one.
                X(X == Inf) = high;
                X(X == -Inf) = low;
            end
            position = obj.AxisValues;
            axisFirst = min(position);
            axisLast = max(position);
            if ~(axisLast > axisFirst)
                position = 1:width;
                axisFirst = 1;
                axisLast = width;
            end
            rows = obj.DensityRows;
            % An evenly spaced axis with more variables than the plot has
            % pixels is binned in groups of GROUP neighbouring variables:
            % each spectrum contributes the run from its lowest to its
            % highest value in the group (its envelope), so no point of any
            % spectrum is left out and the work after this scales with the
            % image, not the data. Other axes: one variable at a time.
            steps = diff(position);
            even = width > 1 && all(abs(steps - steps(1)) <= 1e-6 * abs(steps(1)));
            group = 1;
            if even
                group = max(1, floor(width / obj.DensityColumns));
            end
            if group > 1
                if steps(1) < 0
                    X = X(:, end:-1:1);   % the image runs from low to high axis values
                end
                columns = ceil(width / group);
                padded = [X, nan(count, columns * group - width)];
                stacked = reshape(padded, count, group, columns);
                lowest = reshape(min(stacked, [], 2), count, columns);    % min and max skip NaN
                highest = reshape(max(stacked, [], 2), count, columns);
                column = 1:columns;
            else
                columns = min(width, obj.DensityColumns);
                column = min(columns, 1 + floor((position - axisFirst) / (axisLast - axisFirst) * columns));
                lowest = X;
                highest = X;
            end
            bottomBin = intensityBins(lowest, low, high, rows);   % NaN for a gap
            topBin = intensityBins(highest, low, high, rows);
            % Each group fills its axis column from its lowest to its
            % highest bin and on towards (not into) the range of the next
            % group, so a steep spectrum is a continuous track; the last
            % group fills its own range.
            nextLow = [bottomBin(:, 2:end), nan(count, 1)];
            nextHigh = [topBin(:, 2:end), nan(count, 1)];
            first = min(bottomBin, nextHigh + 1);   % min and max skip NaN
            final = max(topBin, nextLow - 1);
            valid = ~isnan(bottomBin);
            % Linear indices into a (rows + 1) x columns grid: +1 where a run
            % opens, -1 just after it closes; a cumulative sum down each
            % column gives the counts.
            offset = (column - 1) * (rows + 1);
            opens = first + offset;
            closes = final + 1 + offset;
            opens = reshape(opens(valid), [], 1);     % a column, also for one spectrum
            closes = reshape(closes(valid), [], 1);
            cells = (rows + 1) * columns;
            runs = numel(opens);
            change = zeros(cells, 1);
            if runs > 0   % none when every value is NaN
                change = accumarray([opens; closes], [ones(runs, 1); -ones(runs, 1)], [cells, 1]);
            end
            counts = cumsum(reshape(change, rows + 1, columns), 1);
            counts = counts(1:rows, :);
            obj.Density = struct('Counts', counts, 'XLimits', [axisFirst axisLast], ...
                'YLimits', [low high]);

            filled = counts > 0;
            level = zeros(rows, columns);
            if any(filled, 'all')
                level(filled) = log1p(counts(filled)) / log1p(max(counts, [], 'all'));
            end
            T = patworks.app.internal.AppTheme;
            if obj.neutralDensity()
                % Grey ramp: the line colours stay the only colours.
                rgb = reshape(T.DensityLight, 1, 1, 3) + level .* reshape(T.DensityDark - T.DensityLight, 1, 1, 3);
                alpha = filled .* (0.3 + 0.7 * level);
            else
                % One spectrum alone still gets 30 % of the cohort colour.
                [color, ~] = cohortStyle(obj.firstCohort(), 1);
                strength = filled .* (0.3 + 0.7 * level);
                rgb = 1 - strength .* reshape(1 - color, 1, 1, 3);
                alpha = double(filled);
            end
            step = [(axisLast - axisFirst) / columns, (high - low) / rows];
            set(obj.Image, 'CData', rgb, 'AlphaData', alpha);
            setChanged(obj.Image, 'XData', axisFirst + [0.5, columns - 0.5] * step(1));
            setChanged(obj.Image, 'YData', low + [0.5, rows - 0.5] * step(2));

            % The spectra farthest from the median spectrum, as lines. The
            % ranking uses the group envelopes, so a spike at any single
            % variable counts, not only at the variables a decimation keeps:
            % per column the larger squared distance of the group's highest
            % value from the median highest and of its lowest from the
            % median lowest (max and sum skip NaN). Spectra with NaN or
            % Inf come first, so they are drawn and can be found.
            shown = min(numel(obj.Overlay), count);
            centreHigh = median(highest, 1, 'omitnan');
            centreLow = median(lowest, 1, 'omitnan');
            distance = sum(max((highest - centreHigh) .^ 2, (lowest - centreLow) .^ 2), 2, 'omitnan');
            [~, order] = sortrows([double(obj.NonFinite), distance], [-1 -2]);
            obj.DensityAtypical = reshape(order(1:shown), 1, []);
            obj.Atypical = obj.DensityAtypical;
            if shown > 0
                % In the original variable order (X may be reversed above).
                drawn = obj.X(obj.Atypical, :);
                drawn(isinf(drawn)) = NaN;
                lines = obj.Overlay(1:shown);
                % The axis and the colours are sent only when they change
                % (an edit of a setting keeps both; new values are YData).
                if isequal(obj.OverlayAxis, obj.AxisValues)
                    set(lines, {'YData'}, num2cell(drawn, 2));
                else
                    set(lines, {'XData', 'YData'}, [repmat({obj.AxisValues}, shown, 1), ...
                        num2cell(drawn, 2)]);
                    obj.OverlayAxis = obj.AxisValues;
                end
                colors = obj.RowColors(obj.Atypical, :);
                for k = 1:shown
                    setChanged(lines(k), 'Color', colors(k, :));
                end
            end
        end

        function drawMarks(obj)
            % Highlighted and excluded spectra on top; the legend entries.
            if ~obj.isDrawable() || isempty(obj.SelectedLine)
                return
            end
            setTraces(obj.SelectedLine, obj.AxisValues, obj.X, obj.Highlighted);
            setTraces(obj.ExcludedLine, obj.AxisValues, obj.X, obj.Excluded);
            setTraces(obj.TopLine, obj.AxisValues, obj.X, obj.TopAtypical);
            if obj.Mode == "density"
                keys = [obj.Keys.Density, obj.Keys.Atypical];
                setName(obj.Keys.Density, sprintf('All %d spectra (density)', obj.NumSpectra));
                setName(obj.Keys.Atypical, sprintf('%d most atypical (lines)', numel(obj.Atypical)));
            else
                % Each cohort counts its included spectra.
                keys = obj.Keys.Cohorts;
                included = true(numel(obj.CohortOf), 1);
                included(obj.Excluded) = false;
                for c = 1:numel(keys)
                    setName(keys(c), sprintf('%s · %d', obj.Cohorts(c), nnz(obj.CohortOf == c & included)));
                end
            end
            keys = reshape(keys, 1, []);
            if ~isempty(obj.TopAtypical)
                setName(obj.Keys.Top, sprintf('%d most atypical', numel(obj.TopAtypical)));
                keys = [keys, obj.Keys.Top];
            end
            if ~isempty(obj.Highlighted)
                if isscalar(obj.Highlighted) && numel(obj.SampleIDs) >= obj.Highlighted
                    setName(obj.Keys.Selected, "Selected · " + obj.SampleIDs(obj.Highlighted));
                else
                    setName(obj.Keys.Selected, sprintf('Selected · %d', numel(obj.Highlighted)));
                end
                keys = [keys, obj.Keys.Selected];
            end
            if ~isempty(obj.Excluded)
                setName(obj.Keys.Excluded, sprintf('Excluded · %d', numel(obj.Excluded)));
                keys = [keys, obj.Keys.Excluded];
            end
            ranges = obj.ShadedRanges;
            if ~isempty(obj.AxisValues) && ~isempty(ranges)
                % Only the bands drawn: ranges that reach the axis.
                inside = ranges(:, 1) <= max(obj.AxisValues) & ranges(:, 2) >= min(obj.AxisValues);
                ranges = ranges(inside, :);
            end
            if size(ranges, 1) > 2
                setName(obj.Keys.Cuts(1), sprintf('Cuts · %d ranges', size(ranges, 1)));
                keys = [keys, obj.Keys.Cuts(1)];
            else
                label = strjoin(string(obj.Axes.XLabel.String), " ");
                if strlength(label) == 0
                    label = obj.AxisLabel;
                end
                unit = axisUnit(label);
                for k = 1:size(ranges, 1)
                    setName(obj.Keys.Cuts(k), "Cut · " + numberText(ranges(k, 1)) + "–" + ...
                        numberText(ranges(k, 2)) + unit);
                    keys = [keys, obj.Keys.Cuts(k)]; %#ok<AGROW>
                end
            end
            if ~isnan(obj.Guide)
                setName(obj.Keys.Guide, "Guide · " + numberText(obj.Guide));
                keys = [keys, obj.Keys.Guide];
            end
            % A new legend when its entries or their text differ, else the
            % one that is there: with other entries, or other text, in a
            % legend already drawn, its box kept the size of the old ones
            % (too narrow for the text). It sits in one row above the
            % plot, never over the spectra; the row has the same height
            % whatever the entries, so the plot stays where it is.
            names = strings(numel(keys), 1);
            for k = 1:numel(keys)
                names(k) = nameOf(keys(k));
            end
            same = isequal(names, obj.LegendNames) && numel(keys) == numel(obj.LegendKeys) && ...
                all(keys == obj.LegendKeys);
            if ~same && ~isempty(obj.Legend) && isvalid(obj.Legend)
                delete(obj.Legend);
            end
            if isempty(keys)
                return   % no spectra: nothing to name
            end
            if isempty(obj.Legend) || ~isvalid(obj.Legend)
                obj.Legend = legend(obj.Axes, keys, 'Location', 'northoutside', 'Box', 'off', ...
                    'Orientation', 'horizontal', 'AutoUpdate', 'off');
                patworks.plotting.internal.enableInteractiveLegend(obj.Legend);
                % Not obj.Legend.FontSize: reading it lays the plot out.
                patworks.app.internal.AppTheme.styleLegend(obj.Legend, patworks.plotting.Style.LegendFontSize);
                obj.LegendKeys = keys;
                obj.LegendNames = names;
                obj.LegendIsNew = true; obj.Pairs = 0;
                obj.LegendLarger = false;
                if obj.Prompt ~= ""
                    obj.Legend.Visible = 'off';
                end
            end
        end

        function rows = checkRows(obj, rows)
            rows = reshape(double(rows), 1, []);
            if any(~isfinite(rows) | rows ~= round(rows) | rows < 1 | rows > obj.NumSpectra)
                error('patworks:app:SpectrumIndex', ...
                    'Spectra are rows 1 to %d.', obj.NumSpectra);
            end
            rows = unique(rows);
        end

        function members = drawnMembers(obj, group)
            % Rows of a group drawn in the cohort's line: not the excluded.
            members = obj.Groups{group};
            if ~isempty(obj.Excluded)
                members = members(~ismember(members, obj.Excluded));
            end
        end

        function setInteractive(obj, enabled)
            % MATLAB's default interactions on or off (only on a change).
            if obj.Interactive ~= enabled
                patworks.app.internal.nativeNavigation(obj.Axes, enabled);
                obj.Interactive = enabled;
            end
        end

        function drawRegions(obj)
            % Coral bands over ShadedRanges, clipped to the axis; the
            % xregion objects are reused and only moved.
            if ~obj.isDrawable()
                return
            end
            ranges = obj.ShadedRanges;
            if ~isempty(obj.AxisValues) && ~isempty(ranges)
                first = min(obj.AxisValues);
                last = max(obj.AxisValues);
                ranges = [max(ranges(:, 1), first), min(ranges(:, 2), last)];
                ranges = ranges(ranges(:, 1) <= ranges(:, 2), :);
                % A single axis value cut: a band one hairline wide.
                flat = ranges(:, 1) == ranges(:, 2);
                hairline = 0.002 * max(last - first, eps);
                ranges(flat, :) = ranges(flat, :) + [-hairline hairline];
            end
            if obj.Prompt ~= ""
                ranges = zeros(0, 2);
            end
            count = size(ranges, 1);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            for k = numel(obj.Regions) + 1:count
                region = xregion(obj.Axes, ranges(k, 1), ranges(k, 2), 'FaceColor', coral, ...
                    'FaceAlpha', 0.12, 'EdgeColor', 'none', 'HandleVisibility', 'off', ...
                    'Tag', 'PATworksCutRange');
                try
                    set(region, 'HitTest', 'off', 'PickableParts', 'none');   % clicks reach the axes
                catch
                    % A region that cannot be made click-through still shows the range.
                end
                obj.Regions(k) = region;
            end
            for k = 1:count
                region = obj.Regions(k);
                if ~isequal(region.Value, ranges(k, :))
                    region.Value = ranges(k, :);
                end
                if ~logical(region.Visible)
                    region.Visible = 'on';
                end
            end
            unused = obj.Regions(count + 1:end);
            if ~isempty(unused)
                set(unused, 'Visible', 'off');
            end
        end

        function onPress(obj)
            % Mouse button on the plot: the figure says which button and
            % where; press does the rest.
            fig = ancestor(obj.Axes, 'figure');
            if isempty(fig)
                return
            end
            obj.press(fig, string(fig.SelectionType), obj.Axes.CurrentPoint(1, 1:2), ...
                double(fig.CurrentPoint));
        end

        function press(obj, fig, kind, point, pixel)
            % Double-click resets the view at once; the other gestures act
            % on release: a click (no move) picks a spectrum, so a drag
            % that pans never selects.
            if kind == "open"
                if isempty(obj.ResetFcn)
                    obj.resetView();
                else
                    feval(obj.ResetFcn);
                end
                return
            end
            if kind == "normal" && ~obj.RangeMode
                gesture = "click";
            elseif kind == "normal" || kind == "alt"
                gesture = "range";
            elseif kind == "extend"
                gesture = "brush";
            else
                return
            end
            % A gesture whose release never arrived keeps the callbacks it saved.
            saved = {fig.WindowButtonUpFcn, fig.WindowButtonMotionFcn};
            if obj.Brush.Kind ~= ""
                saved = {obj.Brush.UpFcn, obj.Brush.MotionFcn};
            end
            obj.Brush = struct('Start', point, 'Pixel', pixel, 'Kind', gesture, ...
                'UpFcn', saved(1), 'MotionFcn', saved(2));
            if gesture ~= "click"
                obj.setInteractive(false);   % no panning while brushing
                fig.WindowButtonMotionFcn = @(~, ~) obj.onDrag();
            end
            fig.WindowButtonUpFcn = @(~, ~) obj.onRelease(fig);
        end

        function onDrag(obj)
            if ~isvalid(obj)
                return
            end
            obj.dragTo(obj.Axes.CurrentPoint(1, 1:2));
        end

        function dragTo(obj, point)
            % Draw the box (Shift+drag) or the band (range) being dragged.
            if ~obj.isDrawable() || isempty(obj.Brush.Start)
                return
            end
            start = obj.Brush.Start;
            if ~isempty(obj.AxisValues)
                limits = [min(obj.AxisValues), max(obj.AxisValues)];
                start(1) = min(max(start(1), limits(1)), limits(2));
                point(1) = min(max(point(1), limits(1)), limits(2));
            end
            T = patworks.app.internal.AppTheme;
            if isempty(obj.BrushBox) || ~isvalid(obj.BrushBox)
                obj.BrushBox = patch(obj.Axes, NaN, NaN, T.Accent, 'FaceAlpha', 0.12, ...
                    'EdgeColor', T.Accent, 'HitTest', 'off', 'PickableParts', 'none', ...
                    'HandleVisibility', 'off', 'Tag', 'PATworksBrushBox');
            end
            if obj.Brush.Kind == "range"
                yRange = obj.Axes.YLim;
                color = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            else
                yRange = sort([start(2), point(2)]);
                color = T.Accent;
            end
            xRange = sort([start(1), point(1)]);
            set(obj.BrushBox, 'XData', xRange([1 2 2 1]), 'YData', yRange([1 1 2 2]), ...
                'FaceColor', color, 'EdgeColor', color, 'Visible', 'on');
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
            if ~obj.isDrawable() || isempty(gesture.Start)
                return
            end
            if ~isempty(obj.BrushBox) && isvalid(obj.BrushBox)
                set(obj.BrushBox, 'XData', NaN, 'YData', NaN, 'Visible', 'off');
            end
            obj.setInteractive(~obj.RangeMode);
            start = gesture.Start;
            moved = true;
            if numel(pixel) >= 2 && numel(gesture.Pixel) >= 2
                moved = norm(pixel(1:2) - gesture.Pixel(1:2)) > 3;
            end
            switch gesture.Kind
                case "click"
                    if ~moved
                        obj.clickAt(start(1), start(2), false);
                    end
                case "brush"
                    if moved
                        obj.brush([start(1) point(1)], [start(2) point(2)], true);
                    else
                        obj.clickAt(start(1), start(2), true);
                    end
                case "range"
                    if moved
                        obj.brushRange([start(1) point(1)]);
                    end
            end
        end
    end

    methods (Hidden)
        function simulateGesture(obj, kind, from, to, options)
            %simulateGesture - A mouse gesture without a mouse (for tests)
            %   simulateGesture(V, KIND, FROM, TO) runs what the figure
            %   callbacks run for a press of KIND ("normal", "extend",
            %   "alt" or "open", as fig.SelectionType) at axes point FROM,
            %   a drag to TO and the release there. Moved=false releases
            %   where the button went down (a click); by default the
            %   gesture moved when FROM and TO differ. Release=false stops
            %   before the release (a release that never arrived).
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
            if obj.Brush.Kind ~= "click"
                obj.dragTo(to);
            end
            if options.Release
                obj.release(fig, to, pressed + 10 * options.Moved);
            end
        end
    end
end

function style = cohortLineStyle(name)
    % Line style of a cohort while the lines are coloured by a value:
    % calibration solid, test dashed, validation dash-dot, others dotted.
    key = lower(name);
    if contains(key, ["cal", "train"])
        style = "-";
    elseif contains(key, "test")
        style = "--";
    elseif contains(key, "val")
        style = "-.";
    else
        style = ":";
    end
end

function [color, marker] = cohortStyle(name, position)
    % Calibration, test and validation in their colours and markers;
    % other cohorts take the next tab10 colours.
    S = patworks.plotting.Style;
    key = lower(name);
    if contains(key, ["cal", "train"])
        color = validatecolor(S.DatasetColors.train);
        marker = string(S.DatasetMarkers.train);
    elseif contains(key, "test")
        color = validatecolor(S.DatasetColors.test);
        marker = string(S.DatasetMarkers.test);
    elseif contains(key, "val")
        color = validatecolor(S.DatasetColors.val);
        marker = string(S.DatasetMarkers.val);
    else
        map = patworks.plotting.internal.colorMap('tab10');
        color = map(1 + mod(position + 2, size(map, 1)), :);
        marker = string(S.CycleMarkers{1 + mod(position + 2, numel(S.CycleMarkers))});
    end
end

function rows = nonFiniteRows(X)
    % Rows with NaN or Inf, not counting gap columns (NaN in every row):
    % those break the lines on purpose, for example at a cut range.
    gap = all(isnan(X), 1);
    if size(X, 1) > 1 && any(gap)   % one spectrum: its NaN are its own
        X = X(:, ~gap);
    end
    rows = ~all(isfinite(X), 2);
end

function unit = axisUnit(label)
    % " nm" from "Wavelength (nm)"; "" when the label names no unit.
    unit = "";
    token = regexp(label, '\(([^()]+)\)\s*$', 'tokens', 'once');
    if ~isempty(token)
        unit = " " + string(token{1});
    end
end

function text = numberText(value)
    text = string(sprintf('%.4g', value));
end

function [low, high] = columnExtent(X)
    % Lowest and highest finite value of each column, NaN for a column
    % without one; min and max skip NaN, so the slower masked pass is only
    % needed for the columns that hold Inf.
    if isempty(X)
        low = nan(1, size(X, 2));
        high = low;
        return
    end
    low = min(X, [], 1);
    high = max(X, [], 1);
    infinite = isinf(low) | isinf(high);
    if any(infinite)
        block = X(:, infinite);
        block(isinf(block)) = NaN;
        low(infinite) = min(block, [], 1);
        high(infinite) = max(block, [], 1);
    end
end

function index = intensityBins(values, low, high, rows)
    % Intensity bin (1 to ROWS) of every value; NaN stays NaN (a gap).
    index = 1 + floor((values - low) / (high - low) * rows);
    index(index > rows) = rows;   % the highest value belongs to the top bin
end

function setTraces(target, axisValues, X, rows)
    % One line object holds the spectra ROWS, joined by NaN. An empty
    % mark that is already empty is left alone.
    if isempty(rows) || isempty(X)
        if ~(isscalar(target.XData) && isnan(target.XData) && isscalar(target.YData))
            set(target, 'XData', NaN, 'YData', NaN);
        end
        return
    end
    count = numel(rows);
    block = [X(rows, :), nan(count, 1)].';
    set(target, 'XData', repmat([axisValues, NaN], 1, count), 'YData', block(:).');
end

function setVisible(targets, shown)
    % Visible on or off, set only on the objects that differ: setting a
    % property marks the object for the next drawnow even to its value.
    state = matlab.lang.OnOffSwitchState(shown);
    for k = 1:numel(targets)
        if targets(k).Visible ~= state
            targets(k).Visible = state;
        end
    end
end

function setChanged(target, name, value)
    % Set a property only when its value changes.
    if ~isequal(target.(name), value)
        target.(name) = value;
    end
end

function setName(target, name)
    % A legend key's DisplayName, set only when it changes (a change makes
    % the legend measure itself again). The name is kept beside it: reading
    % a DisplayName lays the plot out, which can stop MATLAB for good in
    % the idle timer (AppWindow).
    if nameOf(target) ~= name
        target.DisplayName = name;
        setappdata(target, 'PATworksName', string(name));
    end
end

function name = nameOf(target)
    % The name setName gave a legend key last ("" before the first).
    name = "";
    if isappdata(target, 'PATworksName')
        name = getappdata(target, 'PATworksName');
    end
end

function value = legendSize()
    % Text size of the legend in points (as AppTheme.styleLegend sets it).
    value = patworks.app.internal.AppTheme.points(patworks.plotting.Style.LegendFontSize);
end
