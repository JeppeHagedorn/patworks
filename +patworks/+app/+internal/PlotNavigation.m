classdef PlotNavigation
    %PlotNavigation - Zoom and pan of an app plot without scroll or drag
    %   A trackpad in MATLAB Online on an iPad may deliver neither a
    %   scroll nor a drag to a plot (pinch is the browser's page zoom), so
    %   every data axes of an app window also zooms and pans from buttons
    %   in its axes toolbar and from keys (AppWindow: + - 0 and
    %   Shift+arrows). The toolbar floats over the top right of the axes:
    %   it takes no room from the tiles. Click and drag selection keep
    %   working, because the buttons are push buttons, not modes.
    %
    %   PlotNavigation.configure(AX, DIMENSIONS, RESETFCN) says how AX
    %   moves: DIMENSIONS "x" (spectra: along the axis only, y follows) or
    %   "xy"; RESETFCN is what resets its view (a view's double-click),
    %   [] to go back to the limits AX had before the first zoom or pan.
    %   An axes that was not configured is "xy" with that reset.
    %
    %   PlotNavigation.install(AX, CALLBACK) gives AX the toolbar: zoom
    %   in, zoom out, pan left and right (up and down for "xy") and reset;
    %   a button calls CALLBACK(ACTION).
    %
    %   PlotNavigation.act(AX, ACTION) does ACTION: "in" and "out" halve
    %   and double the span about the centre of the view, "left",
    %   "right", "up" and "down" move it by a quarter of the span, and
    %   "reset" resets the view.
    %
    %   K = PlotNavigation.under(POINT, BOXES) is the first row of BOXES
    %   (one [left bottom width height] per plot, in pixels) whose area
    %   holds POINT, 0 if none: the plot the keys act on. A box without
    %   area (a plot squeezed to nothing, or a window not laid out) is
    %   under no pointer.
    %
    %   See also patworks.app.internal.AppWindow

    properties (Constant)
        ZoomFactor = 2       % "in" divides the span by this, "out" multiplies it
        PanFraction = 0.25   % "left", "right", "up", "down" move by this part of the span
    end

    methods (Static)
        function configure(ax, dimensions, resetFcn)
            %configure - How AX zooms and pans, and what resets it
            arguments
                ax
                dimensions (1,1) string {mustBeMember(dimensions, ["x", "xy"])} = "xy"
                resetFcn = []
            end
            setappdata(ax, 'PATworksNavigation', struct('Dimensions', dimensions, 'Reset', {resetFcn}));
        end

        function spec = spec(ax)
            %spec - The configuration of AX (Dimensions, Reset)
            spec = struct('Dimensions', "xy", 'Reset', {[]});
            if isappdata(ax, 'PATworksNavigation')
                spec = getappdata(ax, 'PATworksNavigation');
            end
        end

        function install(ax, callback)
            %install - Give AX the toolbar buttons: zoom in and out, pan, reset
            P = patworks.app.internal.PlotNavigation;
            spec = P.spec(ax);
            actions = ["in", "out", "left", "right"];
            tips = ["Zoom in (+)", "Zoom out (-)", "Pan left (Shift+←)", "Pan right (Shift+→)"];
            if spec.Dimensions == "xy"
                actions = [actions, "up", "down"];
                tips = [tips, "Pan up (Shift+↑)", "Pan down (Shift+↓)"];
            end
            actions(end+1) = "reset";
            tips(end+1) = "Reset the view (0, or double-click)";
            try
                toolbar = axtoolbar(ax, {});
            catch
                % A release that wants a button to start with: drop it again.
                toolbar = axtoolbar(ax, {'restoreview'});
                delete(toolbar.Children);
            end
            for k = 1:numel(actions)
                action = actions(k);
                button = axtoolbarbtn(toolbar, 'push', 'Tooltip', char(tips(k)), ...
                    'Tag', char("PATworksNav" + action), ...
                    'ButtonPushedFcn', @(~, ~) feval(callback, action));
                P.setIcon(button, action);
            end
            toolbar.Visible = 'on';
        end

        function act(ax, action)
            %act - Zoom, pan or reset AX
            P = patworks.app.internal.PlotNavigation;
            spec = P.spec(ax);
            if action == "reset"
                if ~isempty(spec.Reset)
                    feval(spec.Reset);
                elseif isappdata(ax, 'PATworksHome')
                    % Back to the limits before the first zoom or pan
                    % (automatic limits again if they were).
                    home = getappdata(ax, 'PATworksHome');
                    rmappdata(ax, 'PATworksHome');
                    restoreLimits(ax, 'X', home{1}, home{3});
                    if spec.Dimensions == "xy"
                        restoreLimits(ax, 'Y', home{2}, home{4});
                    end
                end
                return
            end
            if isempty(spec.Reset) && ~isappdata(ax, 'PATworksHome')
                setappdata(ax, 'PATworksHome', {ax.XLim, ax.YLim, string(ax.XLimMode), string(ax.YLimMode)});
            end
            switch action
                case "in"
                    scale = 1 / P.ZoomFactor;
                    ax.XLim = P.moved(ax.XLim, ax.XScale, scale, 0);
                    if spec.Dimensions == "xy"
                        ax.YLim = P.moved(ax.YLim, ax.YScale, scale, 0);
                    end
                case "out"
                    ax.XLim = P.moved(ax.XLim, ax.XScale, P.ZoomFactor, 0);
                    if spec.Dimensions == "xy"
                        ax.YLim = P.moved(ax.YLim, ax.YScale, P.ZoomFactor, 0);
                    end
                case {"left", "right"}
                    shift = P.PanFraction * (1 - 2 * (action == "left"));
                    if ax.XDir == "reverse"
                        shift = -shift;
                    end
                    ax.XLim = P.moved(ax.XLim, ax.XScale, 1, shift);
                case {"up", "down"}
                    if spec.Dimensions == "xy"
                        shift = P.PanFraction * (1 - 2 * (action == "down"));
                        if ax.YDir == "reverse"
                            shift = -shift;
                        end
                        ax.YLim = P.moved(ax.YLim, ax.YScale, 1, shift);
                    end
            end
            if isappdata(ax, 'PATworksHome')
                % The view this left, to tell a later redraw by the window.
                home = getappdata(ax, 'PATworksHome');
                home(5:6) = {ax.XLim, ax.YLim};
                setappdata(ax, 'PATworksHome', home);
            end
        end

        function forgetHome(ax)
            %forgetHome - Drop the saved view when the window changed the limits since
            %   A window that redraws AX with new data sets new limits; the
            %   view saved before the first zoom would then hide data, so
            %   it is dropped and reset leaves the window's limits as they
            %   are. The window calls this after every redraw.
            if ~isappdata(ax, 'PATworksHome')
                return
            end
            home = getappdata(ax, 'PATworksHome');
            if numel(home) < 6 || ~isequal(ax.XLim, home{5}) || ~isequal(ax.YLim, home{6})
                rmappdata(ax, 'PATworksHome');
            end
        end

        function k = under(point, boxes)
            %under - The first box (row of BOXES) whose area holds POINT, 0 if none
            arguments
                point double
                boxes (:,4) double
            end
            k = 0;
            if numel(point) ~= 2 || any(~isfinite(point))
                return
            end
            inside = boxes(:, 3) > 0 & boxes(:, 4) > 0 & ...
                point(1) >= boxes(:, 1) & point(1) <= boxes(:, 1) + boxes(:, 3) & ...
                point(2) >= boxes(:, 2) & point(2) <= boxes(:, 2) + boxes(:, 4);
            found = find(inside, 1);
            if ~isempty(found)
                k = found;
            end
        end

        function tf = hasToolbar(ax)
            %hasToolbar - AX shows the navigation buttons (cla reset takes them away)
            tf = false;
            toolbar = ax.Toolbar;
            if isempty(toolbar) || ~isvalid(toolbar) || ~strcmp(toolbar.Visible, 'on')
                return
            end
            tf = ~isempty(findobj(toolbar.Children, 'flat', 'Tag', 'PATworksNavreset'));
        end

        function limits = moved(limits, scale, factor, shift)
            %moved - LIMITS scaled by FACTOR about their centre and moved by SHIFT spans
            if isnumeric(limits)
                values = double(limits);
                logarithmic = scale == "log" && all(values > 0);
                if logarithmic
                    values = log10(values);
                end
                centre = mean(values) + shift * diff(values);
                half = diff(values) / 2 * factor;
                values = centre + [-half, half];
                if logarithmic
                    values = 10 .^ values;
                end
                limits = values;
            elseif isdatetime(limits) || isduration(limits)
                % datetime or duration rulers
                span = limits(2) - limits(1);
                centre = limits(1) + span / 2 + shift * span;
                limits = [centre - span * factor / 2, centre + span * factor / 2];
            end
            % Any other ruler (categorical) keeps its limits.
        end
    end

    methods (Static, Access = private)
        function setIcon(button, action)
            % MATLAB's own icons for zoom and reset; drawn arrows for the rest.
            names = struct('in', 'zoomin', 'out', 'zoomout', 'reset', 'restoreview');
            if isfield(names, action)
                try
                    button.Icon = names.(action);
                    return
                catch
                    % No such built-in icon here: draw one.
                end
            end
            button.Icon = patworks.app.internal.PlotNavigation.glyph(action);
        end

        function icon = glyph(action)
            % A 16 x 16 truecolor icon: a dark mark on white.
            n = 16;
            [col, row] = meshgrid(1:n, 1:n);
            mark = false(n);
            switch action
                case "in"
                    mark = (abs(row - 8.5) < 1.2 & abs(col - 8.5) < 6) | (abs(col - 8.5) < 1.2 & abs(row - 8.5) < 6);
                case "out"
                    mark = abs(row - 8.5) < 1.2 & abs(col - 8.5) < 6;
                case "left"
                    mark = col >= 3 & col <= 13 & abs(row - 8.5) <= (col - 3) / 1.6;
                case "right"
                    mark = col >= 3 & col <= 13 & abs(row - 8.5) <= (13 - col) / 1.6;
                case "up"
                    mark = row >= 3 & row <= 13 & abs(col - 8.5) <= (row - 3) / 1.6;
                case "down"
                    mark = row >= 3 & row <= 13 & abs(col - 8.5) <= (13 - row) / 1.6;
                otherwise   % reset: a frame
                    mark = (row >= 3 & row <= 14 & col >= 3 & col <= 14) & ...
                        ~(row >= 5 & row <= 12 & col >= 5 & col <= 12);
            end
            color = [0.25 0.27 0.30];
            icon = ones(n, n, 3);
            for c = 1:3
                plane = icon(:, :, c);
                plane(mark) = color(c);
                icon(:, :, c) = plane;
            end
        end
    end
end

function restoreLimits(ax, name, limits, mode)
    if mode == "auto"
        ax.([name 'LimMode']) = 'auto';
    else
        ax.([name 'Lim']) = limits;
    end
end
