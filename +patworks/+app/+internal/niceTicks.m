function ticks = niceTicks(limits, most)
    %niceTicks - Round ticks for an axis or a colour bar, from its limits alone
    %   TICKS = patworks.app.internal.niceTicks([LOW HIGH], MOST) returns the
    %   multiples of the smallest step 1, 2 or 5 times a power of ten that
    %   gives at most MOST ticks (default 6) from LOW to HIGH.
    %
    %   For a colour bar in a tile beside its plot: the layout measures the
    %   labels of the bar and keeps that room. With automatic ticks MATLAB
    %   chose more ticks after the measure where text is small in points
    %   (Windows), and their longer labels (12.5 instead of 12) pushed the
    %   name of the bar over the edge of the layout. Ticks that are set are
    %   the ones that are measured.
    %
    %   TICKS is empty when the limits are not two increasing finite numbers.
    %
    %   Example:
    %       ticks = patworks.app.internal.niceTicks([7.6 13.4]);   % 8 9 10 11 12 13
    %
    %   See also patworks.app.internal.openLimits, patworks.app.internal.logTicks

    arguments
        limits (1,2) double
        most (1,1) double {mustBeInteger, mustBeGreaterThan(most, 2)} = 6
    end
    ticks = zeros(1, 0);
    span = diff(limits);
    if ~all(isfinite(limits)) || ~(span > 0)
        return
    end
    power = floor(log10(span / most));
    for step = [1 2 5 10 20 50] * 10 ^ power
        first = ceil(limits(1) / step - 1e-9);
        last = floor(limits(2) / step + 1e-9);
        if last - first + 1 <= most
            ticks = (first:last) * step;
            return
        end
    end
end
