function [x, y] = linePoints(lines)
    %linePoints - Points along drawn lines, for finding what a legend or a name would hide
    %   [X, Y] = patworks.app.internal.linePoints(LINES) returns the data of
    %   the line objects LINES as two columns. A line of fewer than 40
    %   points, such as a limit between two ends, gets 40 points along each
    %   of its segments, so that a box between two of its points is seen to
    %   be crossed. A NaN between two pieces stays a gap.
    %
    %   Example:
    %       ax = axes(uifigure(Visible="off"));
    %       [x, y] = patworks.app.internal.linePoints(line(ax, [0 1], [2 2]));
    %       % 40 points from 0 to 1, all at the height 2
    %
    %   See also patworks.app.internal.legendRoom, patworks.app.internal.ScatterView

    x = zeros(0, 1);
    y = zeros(0, 1);
    steps = linspace(0, 1, 40).';
    for handle = reshape(lines, 1, [])
        xs = reshape(handle.XData, 1, []);
        ys = reshape(handle.YData, 1, []);
        if numel(xs) < 40
            xs = xs(1:end-1) + steps .* diff(xs, 1, 2);
            ys = ys(1:end-1) + steps .* diff(ys, 1, 2);
        end
        x = [x; xs(:)]; %#ok<AGROW> a few lines
        y = [y; ys(:)]; %#ok<AGROW>
    end
end
