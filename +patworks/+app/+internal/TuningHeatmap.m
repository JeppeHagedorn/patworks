classdef TuningHeatmap < handle
    %TuningHeatmap - Cross-validated scores of a two-parameter grid as clickable cells
    %   H = patworks.app.internal.TuningHeatmap(AX) draws, on request, the
    %   CV score of every pair of a two-parameter tuning grid in the axes AX
    %   as one cell per pair (viridis, a colour bar naming the score), the
    %   chosen pair framed and the best pair marked. The cells sit at the
    %   grid positions 1..N1 (first parameter, x) and 1..N2 (second
    %   parameter, y); the tick labels give the values, so log-spaced grids
    %   get cells of equal size. The patworks.app.Model and
    %   patworks.app.Classification windows draw it in the tile of their CV
    %   curve when two parameters are tuned; the axes keep MATLAB's own
    %   zoom and pan.
    %
    %   A click on a cell (press and release within 3 px, so a drag that
    %   pans never picks) calls CellClickedFcn(I, J) with the grid positions
    %   of the first and second value; a double-click calls
    %   ResetFcn(PICKED). The first click of a double-click arrives as a
    %   click: PICKED says whether it called CellClickedFcn, so the window
    %   can withdraw that pick (a double-click only resets the view).
    %
    %   Methods:
    %       show(H, VALUES1, VALUES2, SCORES, LABELS) - draw SCORES (N2-by-N1,
    %                    NaN for a pair not run); LABELS is a struct with
    %                    X, Y (axis labels) and Score (colour bar label)
    %       hide(H)    - remove the cells, the marks and the colour bar
    %       mark(H, CHOSEN, BEST) - frame the cell CHOSEN = [I J] and mark
    %                    BEST = [I J] ([] for none; at the top of the cell
    %                    when the cells show their values)
    %       resetView(H) - every cell visible again
    %
    %   Properties (read-only): Axes, Cells (the image while shown, else
    %   []), Labels (cell
    %   texts, up to 49 cells), Chosen (the frame), ChosenHalo, ChosenKey (a
    %   square like the frame, for a legend), Best (the marker, also for a
    %   legend), Colorbar, Shown, GridSize ([N1 N2]).
    %
    %   Example:
    %       fig = uifigure(Visible="off");
    %       h = patworks.app.internal.TuningHeatmap(axes(fig));
    %       show(h, logspace(-2, 2, 5), logspace(0, 2, 3), rand(3, 5), ...
    %           struct('X', "Gamma", 'Y', "Kernel scale", 'Score', "RMSECV"));
    %       mark(h, [2 3], [4 1]);
    %       delete(fig)
    %
    %   See also patworks.app.Model, patworks.app.Classification,
    %   patworks.plot.tuning

    properties (SetAccess = private)
        Axes
        Cells = []
        Labels = gobjects(0, 1)
        Chosen
        ChosenHalo
        ChosenKey
        Best
        Colorbar = []
        Shown (1,1) logical = false
        GridSize (1,2) double = [0 0]
    end

    properties
        CellClickedFcn = []   % FCN(I, J) after a click on cell I (first value), J (second value)
        ResetFcn = []         % FCN(PICKED) after a double-click; PICKED: its first click picked a cell
    end

    properties (Access = private)
        Press = struct('Point', [], 'Pixel', [], 'UpFcn', [])
        LastClickPicked (1,1) logical = false   % The last click called CellClickedFcn
        FrameLink = []   % Keeps the frame as visible as its legend entry (a click there hides it)
    end

    methods
        function obj = TuningHeatmap(ax)
            T = patworks.app.internal.AppTheme;
            obj.Axes = ax;
            common = {'HitTest', 'off', 'PickableParts', 'none'};
            % The cells (an image) exist only while shown: hidden, nothing
            % of them is in the axes of the CV curve drawn there instead.
            obj.ChosenHalo = line(ax, NaN, NaN, 'Color', [1 1 1], 'LineWidth', 3.5, ...
                'Tag', 'ChosenCellHalo', common{:});
            obj.Chosen = line(ax, NaN, NaN, 'Color', T.Selection, 'LineWidth', 1.5, ...
                'Tag', 'ChosenCell', common{:});
            % A legend shows a frame drawn as a line as a dash.
            obj.ChosenKey = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 's', 'MarkerSize', 10, ...
                'LineWidth', 1.5, 'Color', T.Selection, 'Tag', 'ChosenKey', common{:});
            obj.FrameLink = linkprop([obj.ChosenKey, obj.Chosen, obj.ChosenHalo], 'Visible');
            obj.Best = line(ax, NaN, NaN, 'LineStyle', 'none', 'Marker', 'v', 'MarkerSize', 8, ...
                'Color', T.Selection, 'MarkerFaceColor', T.Selection, 'MarkerEdgeColor', [1 1 1], ...
                'Tag', 'LowestCell', common{:});
        end

        function delete(obj)
            obj.endPress();
        end

        function show(obj, values1, values2, scores, labels)
            %show - Draw the scores of every pair; NaN cells stay empty
            arguments
                obj
                values1 (1,:) double
                values2 (1,:) double
                scores double
                labels (1,1) struct
            end
            T = patworks.app.internal.AppTheme;
            S = patworks.plotting.Style;
            ax = obj.Axes;
            n1 = numel(values1);
            n2 = numel(values2);
            if ~isequal(size(scores), [n2 n1])
                error('patworks:app:HeatmapSize', 'SCORES must be %d-by-%d.', n2, n1);
            end
            obj.GridSize = [n1 n2];
            known = isfinite(scores);
            cells = {'CData', scores, 'XData', [1 n1], 'YData', [1 n2], 'AlphaData', double(known)};
            if isempty(obj.Cells) || ~isvalid(obj.Cells)
                obj.Cells = image(ax, cells{:}, 'CDataMapping', 'scaled', 'Tag', 'TuningCells', ...
                    'ButtonDownFcn', @(~, ~) obj.onPress());
                uistack(obj.Cells, 'bottom');
            else
                set(obj.Cells, cells{:});
            end
            colormap(ax, patworks.plotting.internal.colorMap('viridis'));
            finite = scores(known);
            limits = [0 1];
            if ~isempty(finite)
                limits = [min(finite), max(finite)];
                if limits(2) <= limits(1)
                    limits = limits(1) + [-0.5 0.5] * max(abs(limits(1)), 1) * 1e-3;
                end
            end
            clim(ax, limits);
            set(ax, 'XScale', 'linear', 'YScale', 'linear', 'XMinorTick', 'off', 'YMinorTick', 'off', ...
                'XMinorGrid', 'off', 'XGrid', 'off', 'YGrid', 'off', 'Layer', 'top', 'YDir', 'normal', ...
                'XLimMode', 'manual', 'YLimMode', 'manual', ...
                'XLim', [0.5, n1 + 0.5], 'YLim', [0.5, n2 + 0.5]);
            [ticks, text1] = tickSet(values1);
            set(ax, 'XTick', ticks, 'XTickLabel', text1);
            [ticks, text2] = tickSet(values2);
            set(ax, 'YTick', ticks, 'YTickLabel', text2);
            ax.XLabel.String = labels.X;
            ax.YLabel.String = labels.Y;

            delete(obj.Labels(isgraphics(obj.Labels)));
            obj.Labels = gobjects(0, 1);
            if n1 * n2 <= 49 && ~isempty(finite)
                share = (scores - limits(1)) / diff(limits);
                [jj, ii] = ndgrid(1:n2, 1:n1);
                for k = reshape(find(known), 1, [])
                    color = [1 1 1];
                    if share(k) > 0.6
                        color = T.Text;   % bright (yellow) cells: dark text
                    end
                    obj.Labels(end+1, 1) = text(ax, ii(k), jj(k), sprintf('%.3g', scores(k)), ...
                        'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                        'FontName', T.FontName, 'FontSize', T.points(T.HeaderFontSize - 1), 'Color', color, ...
                        'HitTest', 'off', 'PickableParts', 'none', 'Tag', 'TuningCellText');
                end
            end
            if isempty(obj.Colorbar) || ~isvalid(obj.Colorbar)
                obj.Colorbar = colorbar(ax, 'eastoutside', 'Tag', 'TuningColorbar', ...
                    'FontSize', T.points(S.ColorbarFontSize - 2));
            end
            obj.Colorbar.Label.String = labels.Score;
            obj.Colorbar.Label.Interpreter = 'none';
            obj.Shown = true;
        end

        function hide(obj)
            %hide - Remove the cells, marks and colour bar; the axes go back to automatic ticks
            if ~obj.Shown
                return
            end
            ax = obj.Axes;
            if ~isempty(obj.Cells) && isvalid(obj.Cells)
                delete(obj.Cells);
            end
            obj.Cells = [];
            obj.LastClickPicked = false;
            set([obj.Chosen, obj.ChosenHalo, obj.Best], 'XData', NaN, 'YData', NaN);
            delete(obj.Labels(isgraphics(obj.Labels)));
            obj.Labels = gobjects(0, 1);
            if ~isempty(obj.Colorbar) && isvalid(obj.Colorbar)
                delete(obj.Colorbar);
            end
            obj.Colorbar = [];
            set(ax, 'XTickMode', 'auto', 'XTickLabelMode', 'auto', 'YTickMode', 'auto', ...
                'YTickLabelMode', 'auto', 'XGrid', 'on', 'YGrid', 'on');
            obj.GridSize = [0 0];
            obj.Shown = false;
        end

        function mark(obj, chosen, best)
            %mark - Frame the chosen cell [I J]; mark the best cell [I J] ([] for none)
            if isempty(chosen)
                set([obj.Chosen, obj.ChosenHalo], 'XData', NaN, 'YData', NaN);
            else
                x = chosen(1) + 0.5 * [-1 1 1 -1 -1];
                y = chosen(2) + 0.5 * [-1 -1 1 1 -1];
                set([obj.Chosen, obj.ChosenHalo], 'XData', x, 'YData', y);
            end
            if isempty(best)
                set(obj.Best, 'XData', NaN, 'YData', NaN);
            else
                % In the upper left corner of its cell when the cells show
                % their values: above the value alone, it covered a digit
                % in a grid of many rows.
                aside = [-0.35 0.3] * ~isempty(obj.Labels);
                set(obj.Best, 'XData', best(1) + aside(1), 'YData', best(2) + aside(2));
            end
        end

        function resetView(obj)
            %resetView - Every cell visible again
            if obj.Shown
                set(obj.Axes, 'XLim', [0.5, obj.GridSize(1) + 0.5], 'YLim', [0.5, obj.GridSize(2) + 0.5]);
            end
        end
    end

    methods (Hidden)
        function simulateClick(obj, point, options)
            %simulateClick - A press at axes POINT and its release (for tests)
            %   simulateClick(H, [X Y]) clicks there; Moved=true releases
            %   10 px away (a pan, which picks nothing); Kind="open" is the
            %   second press of a double-click (a double-click is a click
            %   and then Kind="open", as the figure reports it).
            arguments
                obj
                point (1,2) double
                options.Moved (1,1) logical = false
                options.Kind (1,1) string = "normal"
            end
            fig = ancestor(obj.Axes, 'figure');
            obj.press(fig, options.Kind, point, [100 100]);
            obj.release(fig, [100 100] + 10 * options.Moved);
        end
    end

    methods (Access = private)
        function onPress(obj)
            fig = ancestor(obj.Axes, 'figure');
            obj.press(fig, string(fig.SelectionType), obj.Axes.CurrentPoint(1, 1:2), double(fig.CurrentPoint));
        end

        function press(obj, fig, kind, point, pixel)
            % A double-click resets at once; a click acts on release, so a
            % drag that pans never picks a cell.
            if kind == "open"
                obj.endPress();
                picked = obj.LastClickPicked;
                obj.LastClickPicked = false;
                if ~isempty(obj.ResetFcn)
                    feval(obj.ResetFcn, picked);
                end
                return
            end
            if kind ~= "normal"
                return
            end
            obj.LastClickPicked = false;
            upFcn = fig.WindowButtonUpFcn;
            if ~isempty(obj.Press.Point)
                upFcn = obj.Press.UpFcn;   % a press whose release never came
            end
            obj.Press = struct('Point', point, 'Pixel', pixel, 'UpFcn', {upFcn});
            fig.WindowButtonUpFcn = @(~, ~) obj.onRelease(fig);
        end

        function onRelease(obj, fig)
            if isvalid(obj) && isvalid(fig)
                obj.release(fig, double(fig.CurrentPoint));
            end
        end

        function release(obj, fig, pixel)
            pressed = obj.Press;
            obj.endPress(fig);
            if isempty(pressed.Point) || norm(pixel(1:2) - pressed.Pixel(1:2)) > 3
                return
            end
            i = round(pressed.Point(1));
            j = round(pressed.Point(2));
            if i >= 1 && i <= obj.GridSize(1) && j >= 1 && j <= obj.GridSize(2) && ...
                    ~isempty(obj.CellClickedFcn)
                obj.LastClickPicked = true;
                feval(obj.CellClickedFcn, i, j);
            end
        end

        function endPress(obj, fig)
            % Give the figure its own button-up callback back.
            if isempty(obj.Press.Point)
                return
            end
            if nargin < 2
                fig = [];
                if ~isempty(obj.Axes) && isvalid(obj.Axes)
                    fig = ancestor(obj.Axes, 'figure');
                end
            end
            if ~isempty(fig) && isvalid(fig)
                fig.WindowButtonUpFcn = obj.Press.UpFcn;
            end
            obj.Press = struct('Point', [], 'Pixel', [], 'UpFcn', []);
        end
    end
end

function [ticks, labels] = tickSet(values)
    % Every value up to 9, else every second (third, ...) from the first:
    % evenly spaced labels (on a log grid of half decades, the decades).
    count = numel(values);
    ticks = 1:ceil(count / 9):count;
    labels = cellstr(compose("%.4g", values(ticks)));
end
