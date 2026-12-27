function limits = openLimits(low, high, margin)
    %openLimits - Limits of a y axis whose ends stay free of tick labels
    %   LIMITS = patworks.app.internal.openLimits(LOW, HIGH, MARGIN) gives
    %   the data from LOW to HIGH the room MARGIN (share of their range,
    %   default 0.04) below and above, and up to 0.06 more at an end where
    %   a tick would lie within 0.03 of it.
    %
    %   Why: the label of a tick at the lower end of the axis runs into the
    %   first label of an x axis with tight limits ("-1.5" and "400"), and
    %   one at the upper end into the info line above the plot. Which ticks
    %   MATLAB takes depends on the system (more on Windows, whose text is
    %   smaller in points), so every step that gives about 2 to 12 ticks is
    %   kept away from the ends. The limits depend on the data alone.
    %
    %   LOW and HIGH must be finite with LOW < HIGH.
    %
    %   Example:
    %       limits = patworks.app.internal.openLimits(-1.39, 1.31);
    %
    %   See also patworks.app.internal.niceTicks, patworks.app.internal.SpectraView

    arguments
        low (1,1) double {mustBeFinite}
        high (1,1) double {mustBeFinite}
        margin (1,1) double {mustBeNonnegative, mustBeFinite} = 0.04
    end
    span = high - low;
    power = floor(log10(span / 12));
    steps = [1 2 5 10 20 50 100] * 10 ^ power;
    steps = steps(steps >= span / 12 & steps <= span / 2);
    limits = [low - freeRoom(-low, span, steps, margin), high + freeRoom(high, span, steps, margin)];
end

function room = freeRoom(value, span, steps, margin)
    % The room above VALUE (the lower end is mirrored: multiples stay
    % multiples) that keeps the last tick at least 0.03 SPAN off the limit.
    for share = margin + (0:0.005:0.06)
        room = share * span;
        limit = value + room;
        gap = limit - floor(limit ./ steps + 1e-9) .* steps;
        if all(gap >= 0.03 * span)
            return
        end
    end
    room = margin * span;
end
