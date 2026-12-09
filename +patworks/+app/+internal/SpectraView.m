classdef SpectraView < handle
    %SpectraView - Spectra panel of a PATworks app: every spectrum shown, fast
    %   V = patworks.app.internal.SpectraView(PARENT, Name=Value) puts a
    %   spectra plot into the container PARENT: a header with a title and an
    %   info label (uilabels, so changing them does not redraw the plot) and
    %   an axes below. setData(V, X, AXIS) shows the spectra in the rows of X.
    %
    %   Speed never hides a spectrum (docs/design/GUI_SPEC.md, section 5):
    %   - when X has at most LineBudget values (spectra x points, default
    %     2e5) every spectrum is drawn as a line;
    %   - above the budget, after setData or markEditing, the plot shows a
    %     density image of ALL spectra (log count per pixel; one spectrum on
    %     its own stays visible as a faint track) with full lines for the
    %     NumAtypical spectra farthest from the median spectrum and for the
    %     selected and excluded spectra. After IdleDelay seconds without a
    %     change (a single-shot timer) the full line stack replaces it.
    %     showAllLines(V, true) keeps lines on at all times.
    %   Lines are updated in place: one line object per colour level (at
    %   most 64), the spectra of one level joined by NaN.
    %
    %   Options:
    %       Title, XLabel, YLabel - text of the header and the axis labels
    %       ColorValues - one value per spectrum (viridis, with a colorbar
    %                     labelled ColorLabel), or [] for the cohort colour
    %       ColorLabel  - colorbar label
    %       Cohort      - legend name of the spectra (default "Train": the
    %                     calibration colour); "Test" and "Validation" use
    %                     their cohort colours
    %       LineBudget  - most values drawn as lines while editing (2e5)
    %       IdleDelay   - seconds without a change before the full lines
    %                     replace the density image (0.3; Inf = never)
    %       NumAtypical - spectra drawn as lines over the density image (20)
    %       Tag         - tag of the panel; the labels get Tag+"Title" and
    %                     Tag+"Info"
    %
    %   Methods:
    %       setData(V, X, AXIS)    - show new spectra (same number of rows)
    %       markEditing(V)         - show the density view until idle again
    %       settle(V)              - show every line now (what the timer does)
    %       showAllLines(V, TF)    - always draw every line
    %       setSelected(V, ROWS), setExcluded(V, ROWS) - highlight spectra
    %       setTitle(V, TEXT), setInfo(V, TEXT)
    %       fitY(V)                - fit the vertical range to the visible spectra
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       grid = uigridlayout(fig, [1 1]);
    %       v = patworks.app.internal.SpectraView(grid, Title="Raw", LineBudget=100);
    %       setData(v, rand(20, 50), 1:50);
    %       disp(v.Mode)          % "density": 1000 values > 100
    %       settle(v); disp(v.Mode)
    %       delete(v); delete(fig)
    %
    %   See also patworks.app.internal.AppWindow, patworks.app.Preprocessing

    properties (SetAccess = private)
        Panel                               % uigridlayout with the header and the plot
        Axes                                % The axes
        TitleLabel                          % Header title (uilabel)
        InfoLabel                           % Header info, right (uilabel)
        Mode (1,1) string = "lines"         % "lines" or "density"
        AllLines (1,1) logical = false      % Lines at all times
        Atypical = zeros(1, 0)              % Rows drawn as lines over the density image
        Selected = zeros(1, 0)              % Highlighted rows
        Excluded = zeros(1, 0)              % Rows marked as excluded
        Density = struct('Counts', zeros(0, 0), 'XLimits', [NaN NaN], 'YLimits', [NaN NaN])
        NumSpectra (1,1) double = 0
    end

    properties
        LineBudget (1,1) double {mustBePositive} = 2e5   % Values drawn as lines while editing
    end

    properties (SetAccess = immutable)
        IdleDelay (1,1) double = 0.3        % Seconds before lines replace the density image
        NumAtypical (1,1) double = 20       % Spectra drawn as lines over the density image
    end

    properties (Dependent, SetAccess = private)
        NumVertices   % Points of the spectra drawn as lines now
    end

    properties (Constant, Access = private)
        DensityRows = 200       % Intensity bins of the density image
        DensityColumns = 2000   % Most axis bins of the density image
    end

    properties (Access = private)
        X = zeros(0, 0)
        AxisValues = zeros(1, 0)
        ColorValues = []
        ColorLimits = []
        CohortColor = [78 121 167] / 255
        Groups = {}
        GroupColors = zeros(0, 3)
        RowColors = zeros(0, 3)
        GroupLines = gobjects(0)
        Overlay = gobjects(0)
        SelectedLine = gobjects(0)
        ExcludedLine = gobjects(0)
        Image = gobjects(0)
        Keys = struct()
        Legend = gobjects(0)
        LinesCurrent (1,1) logical = false
        ImageCurrent (1,1) logical = false
        IdleTimer = []
        PanelListener = []
    end

    methods
        function obj = SpectraView(parent, options)
            arguments
                parent
                options.Title (1,1) string = ""
                options.XLabel (1,1) string = ""
                options.YLabel (1,1) string = ""
                options.ColorValues {mustBeNumeric, mustBeReal} = []
                options.ColorLabel (1,1) string = ""
                options.Cohort (1,1) string = "Train"
                options.LineBudget (1,1) double {mustBePositive} = 2e5
                options.IdleDelay (1,1) double {mustBePositive} = 0.3
                options.NumAtypical (1,1) double {mustBeInteger, mustBeNonnegative} = 20
                options.Tag (1,1) string = ""
            end
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            obj.LineBudget = options.LineBudget;
            obj.IdleDelay = options.IdleDelay;
            obj.NumAtypical = options.NumAtypical;
            obj.CohortColor = cohortColor(options.Cohort);

            grid = uigridlayout(parent, [2 2], 'RowHeight', {T.RowHeight, '1x'}, ...
                'ColumnWidth', {'1x', 'fit'}, 'Padding', [0 0 0 0], 'RowSpacing', 0, ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Background, 'Tag', options.Tag);
            obj.Panel = grid;
            obj.TitleLabel = uilabel(grid, 'Text', options.Title, 'FontName', T.FontName, ...
                'FontSize', T.FontSize, 'FontWeight', 'bold', 'FontColor', T.Text, ...
                'Tag', options.Tag + "Title");
            obj.InfoLabel = uilabel(grid, 'Text', '', 'FontName', T.FontName, ...
                'FontSize', T.StatusFontSize, 'FontColor', T.MutedText, ...
                'HorizontalAlignment', 'right', 'Tag', options.Tag + "Info");
            holder = uipanel(grid, 'BorderType', 'none', 'BackgroundColor', T.Background);
            holder.Layout.Row = 2;
            holder.Layout.Column = [1 2];
            % Fixed relative insets keep the plot areas of stacked views aligned.
            ax = axes(holder, 'Units', 'normalized', 'PositionConstraint', 'innerposition', ...
                'InnerPosition', [0.075 0.17 0.9 0.78]);
            obj.Axes = ax;
            hold(ax, 'on');
            patworks.plotting.internal.styleAxes(ax, Mode="spectral", Compact=true);
            ax.Interactions = [panInteraction('Dimensions', 'x'), zoomInteraction('Dimensions', 'x')];
            ax.XAxis.LimitsChangedFcn = @(~, ~) obj.fitY();
            if strlength(options.XLabel) > 0
                xlabel(ax, options.XLabel);
            end
            if strlength(options.YLabel) > 0
                ylabel(ax, options.YLabel);
            end
            % Drawn first, so every line lies on top of it.
            obj.Image = image('Parent', ax, 'CData', ones(1, 1, 3), 'XData', [0 1], 'YData', [0 1], ...
                'AlphaData', 0, 'Visible', 'off', 'HitTest', 'off', 'PickableParts', 'none', ...
                'HandleVisibility', 'off', 'Tag', 'PATworksDensity');

            % One legend entry per cohort, not one per spectrum.
            common = {'HitTest', 'off', 'PickableParts', 'none'};
            obj.Keys.Cohort = line(ax, NaN, NaN, 'LineWidth', S.LineWidth, 'Color', obj.CohortColor, ...
                'DisplayName', char(options.Cohort), 'Tag', 'PATworksCohortKey', common{:});
            obj.Keys.Selected = line(ax, NaN, NaN, 'LineWidth', 1.8, 'Color', T.Selection, ...
                'DisplayName', 'Selected', 'Tag', 'PATworksSelectedKey', common{:});
            obj.Keys.Excluded = line(ax, NaN, NaN, 'LineWidth', 1.5, 'LineStyle', '--', ...
                'Color', T.Error, 'DisplayName', 'Excluded', 'Tag', 'PATworksExcludedKey', common{:});
            obj.Legend = legend(ax, obj.Keys.Cohort, 'Location', 'northeast', 'AutoUpdate', 'off');
            patworks.plotting.internal.enableInteractiveLegend(obj.Legend);

            values = double(options.ColorValues(:));
            if any(isfinite(values))
                obj.ColorValues = values;
                low = min(values(isfinite(values)));
                high = max(values(isfinite(values)));
                obj.ColorLimits = [low, high];
                if high == low
                    obj.ColorLimits = [low - 0.5, high + 0.5];
                end
                colormap(ax, patworks.plotting.internal.colorMap('viridis'));
                ax.CLim = obj.ColorLimits;
                scale = colorbar(ax, 'Location', 'eastoutside');
                scale.Label.String = options.ColorLabel;
                % Room on the right for the colorbar and its label.
                ax.InnerPosition = [0.075 0.17 0.83 0.78];
            elseif ~isempty(values)
                obj.ColorValues = values;   % every value missing: grey lines
            end
            obj.PanelListener = listener(grid, 'ObjectBeingDestroyed', @(~, ~) obj.stopTimer(true));
        end

        function delete(obj)
            %DELETE - Remove the panel and its idle timer
            obj.stopTimer(true);
            if ~isempty(obj.PanelListener) && isvalid(obj.PanelListener)
                delete(obj.PanelListener);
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
            count = count + (numel(obj.Selected) + numel(obj.Excluded)) * width;
        end

        function setData(obj, X, axisValues)
            %setData - Show new spectra: lines within the budget, else density first
            %   setData(V, X, AXIS) shows the rows of X against AXIS (one
            %   value per column).
            arguments
                obj
                X {mustBeNumeric, mustBeReal}
                axisValues {mustBeNumeric, mustBeReal, mustBeVector}
            end
            if ~ismatrix(X) || numel(axisValues) ~= size(X, 2)
                error('patworks:app:AxisSize', 'The axis must hold one value per column of X.');
            end
            if ~obj.isDrawable()
                return
            end
            X = double(X);
            if size(X, 1) ~= obj.NumSpectra
                obj.createLines(size(X, 1));
            end
            obj.X = X;
            obj.AxisValues = reshape(double(axisValues), 1, []);
            obj.LinesCurrent = false;
            obj.ImageCurrent = false;
            if obj.fitsBudget()
                obj.drawLines();
            else
                obj.drawDensity();
                obj.armTimer();
            end
            obj.drawMarks();
            obj.fitY();
        end

        function markEditing(obj)
            %markEditing - Show the density view until the next idle moment
            %   markEditing(V) is for a view whose spectra did not change
            %   while another one did: both then show the fast view and
            %   switch to lines together. Within the budget it does nothing.
            if ~obj.isDrawable() || isempty(obj.X) || obj.fitsBudget()
                return
            end
            if obj.Mode == "lines"
                obj.drawDensity();
            end
            obj.armTimer();
        end

        function settle(obj)
            %settle - Replace the density image by every spectrum as a line
            obj.stopTimer(false);
            if obj.isDrawable() && obj.Mode == "density"
                obj.drawLines();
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

        function setSelected(obj, rows)
            %setSelected - Highlight spectra (dark lines on top)
            obj.Selected = obj.checkRows(rows);
            obj.drawMarks();
        end

        function setExcluded(obj, rows)
            %setExcluded - Mark spectra as excluded (coral dashed lines)
            obj.Excluded = obj.checkRows(rows);
            obj.drawMarks();
        end

        function setTitle(obj, text)
            %setTitle - Text of the header title (the plot is not redrawn)
            if isvalid(obj.TitleLabel) && ~strcmp(obj.TitleLabel.Text, text)
                obj.TitleLabel.Text = text;
            end
        end

        function setInfo(obj, text)
            %setInfo - Text of the header info label
            if isvalid(obj.InfoLabel) && ~strcmp(obj.InfoLabel.Text, text)
                obj.InfoLabel.Text = text;
            end
        end

        function fitY(obj)
            %fitY - Fit the vertical range to the spectra inside the visible axis range
            if ~isvalid(obj) || ~obj.isDrawable() || isempty(obj.X)
                return
            end
            limits = obj.Axes.XLim;
            inside = obj.AxisValues >= limits(1) & obj.AxisValues <= limits(2);
            if ~any(inside)
                inside(:) = true;
            end
            values = obj.X(:, inside);
            low = min(values, [], 'all');
            high = max(values, [], 'all');
            if ~(isfinite(low) && isfinite(high))
                return
            end
            margin = 0.04 * (high - low);
            if margin == 0
                margin = 0.05 * max(abs(high), 1);
            end
            obj.Axes.YLim = [low - margin, high + margin];
        end
    end

    methods (Access = private)
        function tf = isDrawable(obj)
            tf = ~isempty(obj.Axes) && isvalid(obj.Axes);
        end

        function tf = fitsBudget(obj)
            tf = obj.AllLines || numel(obj.X) <= obj.LineBudget;
        end

        function createLines(obj, count)
            % Line objects for COUNT spectra: colour levels, overlays, marks.
            delete([obj.GroupLines(:); obj.Overlay(:); obj.SelectedLine(:); obj.ExcludedLine(:)]);
            obj.NumSpectra = count;
            obj.buildGroups(count);
            ax = obj.Axes;
            width = 1.5;
            alpha = 0.75;
            if count > 100
                width = 1;
                alpha = 0.6;
            end
            groups = numel(obj.Groups);
            hidden = {'HandleVisibility', 'off'};
            obj.GroupLines = reshape(plot(ax, nan(2, groups), nan(2, groups), 'LineWidth', width, ...
                'Tag', 'PATworksSpectra', hidden{:}), 1, []);
            set(obj.GroupLines, {'Color'}, num2cell([obj.GroupColors, repmat(alpha, groups, 1)], 2));
            overlays = min(obj.NumAtypical, count);
            obj.Overlay = gobjects(1, 0);
            if overlays > 0
                obj.Overlay = reshape(plot(ax, nan(2, overlays), nan(2, overlays), 'LineWidth', 1.2, ...
                    'Visible', 'off', 'Tag', 'PATworksAtypical', hidden{:}), 1, []);
            end
            T = patworks.app.internal.AppTheme;
            marks = {'HitTest', 'off', 'PickableParts', 'none', hidden{:}};
            obj.ExcludedLine = line(ax, NaN, NaN, 'LineWidth', 1.5, 'LineStyle', '--', ...
                'Color', T.Error, 'Tag', 'PATworksExcludedMark', marks{:});
            obj.SelectedLine = line(ax, NaN, NaN, 'LineWidth', 1.8, 'Color', T.Selection, ...
                'Tag', 'PATworksSelectionMark', marks{:});
            obj.Selected = obj.Selected(obj.Selected <= count);
            obj.Excluded = obj.Excluded(obj.Excluded <= count);
        end

        function buildGroups(obj, count)
            % Spectra of one colour level share a line object.
            values = [];
            if numel(obj.ColorValues) == count
                values = obj.ColorValues;
            end
            finite = isfinite(values);
            if ~any(finite)
                colors = repmat(obj.CohortColor, count, 1);
                if ~isempty(values)
                    colors(:) = 0.6;
                end
                obj.Groups = {1:count};
                obj.GroupColors = colors(1, :);
                obj.RowColors = colors;
                return
            end
            map = patworks.plotting.internal.colorMap('viridis');
            levels = min(64, count);
            relative = (values - obj.ColorLimits(1)) / diff(obj.ColorLimits);
            level = min(levels, 1 + floor(relative * levels));
            centre = (level - 0.5) / levels;
            colors = repmat([0.6 0.6 0.6], count, 1);
            colors(finite, :) = map(1 + round(centre(finite) * (size(map, 1) - 1)), :);
            level(~finite) = levels + 1;
            used = unique(level).';
            obj.Groups = cell(1, numel(used));
            obj.GroupColors = zeros(numel(used), 3);
            for g = 1:numel(used)
                members = find(level == used(g)).';
                obj.Groups{g} = members;
                obj.GroupColors(g, :) = colors(members(1), :);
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
                for g = 1:count
                    members = obj.Groups{g};
                    block = [obj.X(members, :), nan(numel(members), 1)].';
                    yData{g} = block(:).';
                    xData{g} = repmat(xRow, 1, numel(members));
                end
                set(obj.GroupLines, {'XData', 'YData'}, [xData, yData]);
                obj.LinesCurrent = true;
            end
            set(obj.GroupLines, 'Visible', 'on');
            set(obj.Overlay, 'Visible', 'off');
            % The hidden image keeps the extent of the data, so the tight
            % axis limits never reach beyond it.
            set(obj.Image, 'Visible', 'off');
            extent = [min(obj.X, [], 'all'), max(obj.X, [], 'all')];
            if all(isfinite(extent))
                set(obj.Image, 'XData', [min(obj.AxisValues), max(obj.AxisValues)], 'YData', extent);
            end
            obj.Mode = "lines";
            obj.Atypical = zeros(1, 0);
            obj.stopTimer(false);
            obj.setInfo(sprintf('%d spectra', size(obj.X, 1)));
        end

        function drawDensity(obj)
            % Density image of every spectrum, lines for the atypical ones.
            if ~obj.ImageCurrent
                obj.computeDensity();
                obj.ImageCurrent = true;
            end
            set(obj.GroupLines, 'Visible', 'off');
            set(obj.Image, 'Visible', 'on');
            set(obj.Overlay(1:numel(obj.Atypical)), 'Visible', 'on');
            obj.Mode = "density";
            text = sprintf('Density of all %d spectra · lines: %d most atypical', ...
                size(obj.X, 1), numel(obj.Atypical));
            if ~isinf(obj.IdleDelay)
                text = text + " · every line when idle";
            end
            obj.setInfo(text);
        end

        function computeDensity(obj)
            % Log-count image (intensity bins x axis bins) and the atypical rows.
            X = obj.X;
            [count, width] = size(X);
            finite = isfinite(X);
            low = min(X(finite));
            high = max(X(finite));
            if isempty(low)
                low = 0;
                high = 1;
            elseif high <= low
                low = low - 0.5;
                high = high + 0.5;
            end
            position = obj.AxisValues;
            first = min(position);
            last = max(position);
            if ~(last > first)
                position = 1:width;
                first = 1;
                last = width;
            end
            rows = obj.DensityRows;
            columns = min(width, obj.DensityColumns);
            column = min(columns, 1 + floor((position - first) / (last - first) * columns));
            row = min(rows, 1 + floor((X - low) / (high - low) * rows));
            index = row + (column - 1) * rows;
            counts = reshape(accumarray(index(finite), 1, [rows * columns, 1]), rows, columns);
            obj.Density = struct('Counts', counts, 'XLimits', [first last], 'YLimits', [low high]);

            filled = counts > 0;
            strength = zeros(rows, columns);
            if any(filled, 'all')
                % One spectrum alone still gets 30 % of the colour.
                strength(filled) = 0.3 + 0.7 * log1p(counts(filled)) / log1p(max(counts, [], 'all'));
            end
            rgb = 1 - strength .* reshape(1 - obj.CohortColor, 1, 1, 3);
            step = [(last - first) / columns, (high - low) / rows];
            set(obj.Image, 'CData', rgb, 'AlphaData', double(filled), ...
                'XData', first + [0.5, columns - 0.5] * step(1), ...
                'YData', low + [0.5, rows - 0.5] * step(2));

            % The spectra farthest from the median spectrum, as lines.
            shown = min(numel(obj.Overlay), count);
            centre = median(X, 1, 'omitnan');
            distance = sum((X - centre) .^ 2, 2, 'omitnan');
            [~, order] = sort(distance, 'descend');
            obj.Atypical = reshape(order(1:shown), 1, []);
            if shown > 0
                lines = obj.Overlay(1:shown);
                set(lines, {'XData', 'YData', 'Color'}, [repmat({obj.AxisValues}, shown, 1), ...
                    num2cell(X(obj.Atypical, :), 2), num2cell(obj.RowColors(obj.Atypical, :), 2)]);
            end
        end

        function drawMarks(obj)
            % Selected and excluded spectra on top, with their legend entries.
            if ~obj.isDrawable() || isempty(obj.SelectedLine)
                return
            end
            setTraces(obj.SelectedLine, obj.AxisValues, obj.X, obj.Selected);
            setTraces(obj.ExcludedLine, obj.AxisValues, obj.X, obj.Excluded);
            keys = obj.Keys.Cohort;
            if ~isempty(obj.Selected)
                keys(end+1) = obj.Keys.Selected;
            end
            if ~isempty(obj.Excluded)
                keys(end+1) = obj.Keys.Excluded;
            end
            if ~isequal(keys(:), obj.Legend.PlotChildren(:))
                obj.Legend = legend(obj.Axes, keys, 'Location', 'northeast', 'AutoUpdate', 'off');
                patworks.plotting.internal.enableInteractiveLegend(obj.Legend);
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

        function armTimer(obj)
            % Single-shot timer: every call starts the idle wait again.
            if isinf(obj.IdleDelay)
                return
            end
            if isempty(obj.IdleTimer) || ~isvalid(obj.IdleTimer)
                obj.IdleTimer = timer('ExecutionMode', 'singleShot', 'StartDelay', obj.IdleDelay, ...
                    'TimerFcn', @(~, ~) obj.onIdle(), 'Tag', 'PATworksSpectraViewIdle', ...
                    'Name', 'PATworksSpectraViewIdle');
            end
            stop(obj.IdleTimer);
            start(obj.IdleTimer);
        end

        function stopTimer(obj, remove)
            if isempty(obj.IdleTimer) || ~isvalid(obj.IdleTimer)
                return
            end
            stop(obj.IdleTimer);
            if remove
                delete(obj.IdleTimer);
                obj.IdleTimer = [];
            end
        end

        function onIdle(obj)
            try
                if isvalid(obj) && obj.isDrawable()
                    obj.settle();
                    drawnow limitrate;
                end
            catch
                % A view closed while the timer was due: nothing to draw.
            end
        end
    end
end

function color = cohortColor(name)
    colors = patworks.plotting.Style.DatasetColors;
    switch lower(name)
        case "test"
            hex = colors.test;
        case {"val", "validation"}
            hex = colors.val;
        otherwise
            hex = colors.train;
    end
    color = validatecolor(hex);
end

function setTraces(target, axisValues, X, rows)
    % One line object holds the spectra ROWS, joined by NaN.
    if isempty(rows) || isempty(X)
        set(target, 'XData', NaN, 'YData', NaN);
        return
    end
    count = numel(rows);
    block = [X(rows, :), nan(count, 1)].';
    set(target, 'XData', repmat([axisValues, NaN], 1, count), 'YData', block(:).');
end
