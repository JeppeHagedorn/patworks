function [ticks, labels] = logTicks(limits)
    %logTicks - Ticks that make a log axis readable, from its limits
    %   [TICKS, LABELS] = patworks.app.internal.logTicks([LOW HIGH]) returns
    %   the tick values for a log axis from LOW to HIGH, by one rule for
    %   every app plot (MATLAB's automatic ticks named one value only on a
    %   log axis of a small tile, so no value could be read):
    %
    %     - at least two powers of ten inside: those powers (every second,
    %       third, ... beyond seven); LABELS is empty: MATLAB writes them
    %       as 10^k;
    %     - else 1, 2 and 5 times the powers of ten, with plain numbers as
    %       LABELS ("0.05", "0.1", "0.2");
    %     - fewer than two of those either (less than about half a decade,
    %       after a zoom): round steps as on a linear axis, plain numbers.
    %
    %   TICKS is empty (automatic ticks) when the limits are not two
    %   increasing positive numbers.
    %
    %   Example:
    %       ticks = patworks.app.internal.logTicks([0.03 0.6]);   % 0.05 0.1 0.2 0.5
    %
    %   See also patworks.app.internal.placeLogTicks, patworks.app.internal.ScatterView

    arguments
        limits (1,2) double
    end
    ticks = zeros(1, 0);
    labels = strings(1, 0);
    low = limits(1);
    high = limits(2);
    if ~all(isfinite(limits)) || low <= 0 || high <= low
        return
    end
    powers = ceil(log10(low) - 1e-9):floor(log10(high) + 1e-9);
    if numel(powers) >= 2
        ticks = 10 .^ powers(1:ceil(numel(powers) / 7):end);
        return
    end
    ticks = reshape([1; 2; 5] .* 10 .^ (floor(log10(low)):ceil(log10(high))), 1, []);
    ticks = ticks(ticks >= low & ticks <= high);
    if numel(ticks) < 2
        step = 10 ^ floor(log10(high - low));
        if (high - low) / step < 2
            step = step / 2;
        elseif (high - low) / step >= 5
            step = 2 * step;
        end
        ticks = (ceil(low / step - 1e-9):floor(high / step + 1e-9)) * step;
    end
    labels = compose("%.10g", ticks);
end
