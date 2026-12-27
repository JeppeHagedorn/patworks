function [growth, covered] = legendRoom(u, v, box, most)
    %legendRoom - Which corners the points leave free for a legend, and the room that frees one
    %   [GROWTH, COVERED] = patworks.app.internal.legendRoom(U, V, BOX, MOST)
    %   looks at the points (U, V), in shares of the width and height of the
    %   axes. COVERED is true for each corner (northeast, northwest,
    %   southeast, southwest) whose BOX = [width height], 0.02 inside the
    %   frame, holds one of the points in view; a point counts up to 0.02
    %   outside the box, about its radius. GROWTH is the room above the axes
    %   that leaves an upper corner free, as a share of their height: 0 when
    %   a corner is free already, else the smallest step of 0.05 up to MOST
    %   (default 1), NaN when that is not enough.
    %
    %   Shares of the axes only, never a measured size: the same answer
    %   before and after the first frame, in every window size.
    %
    %   Example:
    %       [growth, covered] = patworks.app.internal.legendRoom([0.1; 0.9; 0.9], [0.9; 0.9; 0.1], [0.4 0.2])
    %       % growth = 0, covered = [true true true false]
    %
    %   See also patworks.app.internal.ScatterView, patworks.app.internal.placeLegend

    arguments
        u (:,1) double
        v (:,1) double
        box (1,2) double {mustBePositive}
        most (1,1) double {mustBeNonnegative} = 1
    end
    covered = coveredCorners(u, v, box);
    growth = 0;
    if ~all(covered)
        return
    end
    for growth = 0.05:0.05:most
        higher = coveredCorners(u, v / (1 + growth), box);
        if ~all(higher(1:2))
            return
        end
    end
    growth = NaN;
end

function covered = coveredCorners(u, v, box)
    inside = u >= 0 & u <= 1 & v >= 0 & v <= 1;
    u = u(inside);
    v = v(inside);
    right = u >= 0.96 - box(1);
    left = u <= 0.04 + box(1);
    top = v >= 0.96 - box(2);
    bottom = v <= 0.04 + box(2);
    covered = [any(right & top), any(left & top), any(right & bottom), any(left & bottom)];
end
