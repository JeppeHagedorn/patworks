function includeInLimits(ax, lines, options)
    %includeInLimits - Keep xline and yline limit lines inside the axes
    %   includeInLimits(AX,LINES) widens the automatic limits of AX so that
    %   every constant line in LINES is visible. MATLAB computes automatic
    %   limits from the data only: a limit beyond the plotted samples is not
    %   drawn, although the legend or the card still names it.
    %
    %   An axis is widened to MARGIN times the span of its automatic limits
    %   and the lines together beyond the outermost line (default 0.08; in
    %   decades on a log axis) and never narrowed. Only a widened axis gets
    %   the limit mode "manual". Limits set by the caller or by zooming are
    %   left alone, as are datetime, duration and categorical axes and a log
    %   axis whose automatic limits are not positive. Lines that are deleted,
    %   belong to other axes, or have no finite position (positive, on a log
    %   axis) do not count.
    %
    %   The lines passed and the limits set are remembered with AX, so that a
    %   later draw into the same axes starts from the automatic limits of
    %   everything drawn since. Call the function once per draw on every code
    %   path, with gobjects(0) when the draw has no limit line, after the last
    %   data object and after the last styleAxes (which sets the limit method).
    %
    %   See also patworks.plotting.internal.styleAxes, xline, yline
    arguments
        ax (1,1) {mustBeA(ax, ["matlab.graphics.axis.Axes", "matlab.ui.control.UIAxes"])}
        lines
        options.Margin (1,1) double {mustBeNonnegative, mustBeFinite} = 0.08
    end
    key = 'PATworksIncludedLimits';
    state = getappdata(ax, key);
    if isempty(state)
        state = struct('Lines', gobjects(0, 1), 'XLim', [], 'YLim', []);
    end
    state.Lines = linesOf(ax, {state.Lines, lines});

    for dimension = 'XY'
        limitName = [dimension 'Lim'];
        modeName = [dimension 'LimMode'];
        remembered = state.(limitName);
        state.(limitName) = [];
        if string(ax.(modeName)) == "manual"
            if isempty(remembered) || ~isequal(ax.(limitName), remembered)
                continue
            end
            ax.(modeName) = 'auto';
        end
        automatic = ax.(limitName);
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
    % The limits, moved outwards where a value plus its margin lies beyond.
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
    beyond = [wanted(1) < frame(1), wanted(2) > frame(2)];
    if isLog
        wanted = 10.^wanted;
    end
    beyond = beyond & isfinite(wanted);
    limits(beyond) = wanted(beyond);
end
