function includeInLimits(ax, lines, options)
    %includeInLimits - Keep xline and yline limit lines off the axes frame
    %   includeInLimits(AX,LINES) widens the automatic limits of AX so that
    %   every constant line in LINES is easy to see. MATLAB's automatic
    %   limits reach the visible constant lines, but with the limit methods
    %   "tight" and often "tickaligned" the outermost line then lies on the
    %   frame, where it cannot be told from it.
    %
    %   An outermost line closer to the frame than half of MARGIN times the
    %   span of the limits gets the distance MARGIN times that span (default
    %   0.08; in decades on a log axis). An axis is never narrowed, and only
    %   a widened axis gets the limit mode "manual": "padded" limits already
    %   leave room and stay automatic. Limits set by the caller or by zooming
    %   are left alone, as are datetime, duration and categorical axes and a
    %   log axis whose automatic limits are not positive. Lines that are
    %   deleted, belong to other axes, or have no finite position (positive,
    %   on a log axis) do not count.
    %
    %   The lines passed and the limits set are remembered with AX, so that a
    %   later draw into the same axes starts from the automatic limits of
    %   everything drawn since. Both axes are released before either is read:
    %   MATLAB leaves data outside the fixed limits of one axis out of the
    %   automatic limits of the other. Call the function once per draw on
    %   every code path, with gobjects(0) when the draw has no limit line,
    %   after the last data object and after the last styleAxes (which sets
    %   the limit method).
    %
    %   See also patworks.plotting.internal.styleAxes, xline, yline
    arguments
        ax (1,1) {mustBeA(ax, ["matlab.graphics.axis.Axes", "matlab.ui.control.UIAxes"])}
        lines
        options.Margin (1,1) double {mustBeNonnegative, mustBeFinite} = 0.08
    end
    key = 'PATworksIncludedLimits';
    dimensions = 'XY';
    state = getappdata(ax, key);
    if isempty(state)
        state = struct('Lines', gobjects(0, 1), 'XLim', [], 'YLim', []);
    end
    state.Lines = linesOf(ax, {state.Lines, lines});

    isFree = true(1, 2);
    for k = 1:2
        limitName = [dimensions(k) 'Lim'];
        modeName = [dimensions(k) 'LimMode'];
        remembered = state.(limitName);
        state.(limitName) = [];
        if string(ax.(modeName)) == "manual"
            isFree(k) = ~isempty(remembered) && isequal(ax.(limitName), remembered);
            if isFree(k)
                ax.(modeName) = 'auto';
            end
        end
    end
    found = {ax.XLim, ax.YLim};
    for k = find(isFree)
        dimension = dimensions(k);
        limitName = [dimension 'Lim'];
        automatic = found{k};
        if ~isnumeric(automatic)
            continue
        end
        isLog = string(ax.([dimension 'Scale'])) == "log";
        widened = widen(double(automatic), positionsOn(state.Lines, dimension), ...
            isLog, options.Margin);
        if ~isequal(widened, double(automatic))
            ax.(limitName) = widened;
            state.(limitName) = ax.(limitName);
        end
    end
    setappdata(ax, key, state);
end

function kept = linesOf(ax, groups)
    % The valid constant lines of the axes, each once, as a column.
    kept = gobjects(0, 1);
    for g = 1:numel(groups)
        group = groups{g};
        group = group(isgraphics(group, 'constantline'));
        for k = 1:numel(group)
            line = group(k);
            if ~isempty(line.Parent) && line.Parent == ax && ~any(kept == line)
                kept(end+1, 1) = line; %#ok<AGROW>
            end
        end
    end
end

function values = positionsOn(lines, dimension)
    % Finite positions of the lines that cross this axis.
    values = zeros(0, 1);
    for k = 1:numel(lines)
        value = lines(k).Value;
        if strcmpi(string(lines(k).InterceptAxis), dimension) && ...
                isnumeric(value) && isscalar(value) && isfinite(value)
            values(end+1, 1) = double(value); %#ok<AGROW>
        end
    end
end

function limits = widen(limits, values, isLog, margin)
    % The limits, moved outwards where an outermost value is close to them.
    frame = limits;
    if isLog
        if limits(1) <= 0
            return
        end
        values = log10(values(values > 0));
        frame = log10(limits);
    end
    if isempty(values)
        return
    end
    lowest = min(values);
    highest = max(values);
    clearance = margin * (max(frame(2), highest) - min(frame(1), lowest));
    wanted = [lowest - clearance, highest + clearance];
    tooClose = [lowest - frame(1), frame(2) - highest] < clearance / 2;
    if isLog
        wanted = 10.^wanted;
    end
    tooClose = tooClose & isfinite(wanted);
    limits(tooClose) = wanted(tooClose);
end
