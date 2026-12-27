function handles = outwardLabels(ax, x, y, labels, color)
    %outwardLabels - Text labels pushed away from the origin by a few points
    %   H = outwardLabels(AX,X,Y,LABELS,COLOR) writes LABELS(k) next to the
    %   point (X(k),Y(k)), offset by 4 points away from the origin (the tip
    %   of a loading arrow or correlation point), and aligned so the text
    %   never covers its point. Units are restored to "data" afterwards so
    %   the labels pan and zoom with the data. Non-finite points get no
    %   label. A label that would cross the frame of AX goes on the inner
    %   side of its point instead (above or below it, clear of an arrow from
    %   the origin): set the limits of AX first. The size of a label is its
    %   Extent or, when larger, an estimate from its characters: a display
    %   without text layout reports one Extent for every text.
    S = patworks.plotting.Style;
    x = double(x(:));
    y = double(y(:));
    labels = string(labels(:));
    handles = gobjects(0, 1);
    points = zeros(0, 2);
    directions = zeros(0, 2);
    for k = 1:numel(x)
        if ~isfinite(x(k)) || ~isfinite(y(k))
            continue
        end
        direction = [x(k) y(k)];
        if all(direction == 0)
            direction = [1 1];
        end
        direction = direction / norm(direction);
        horizontal = 'left';
        if direction(1) < -0.3
            horizontal = 'right';
        elseif abs(direction(1)) <= 0.3
            horizontal = 'center';
        end
        vertical = 'bottom';
        if direction(2) < -0.3
            vertical = 'top';
        elseif abs(direction(2)) <= 0.3
            vertical = 'middle';
        end
        t = text(ax, x(k), y(k), labels(k), 'FontName', S.FontName, ...
            'FontSize', S.AnnotationFontSize, 'Color', color, 'Interpreter', 'none', ...
            'HorizontalAlignment', horizontal, 'VerticalAlignment', vertical, ...
            'PickableParts', 'none', 'HitTest', 'off', 'Clipping', 'on');
        shift(t, 4 * direction);
        handles(end+1, 1) = t; %#ok<AGROW>
        points(end+1, :) = [x(k) y(k)]; %#ok<AGROW>
        directions(end+1, :) = direction; %#ok<AGROW>
    end
    keepInside(handles, points, directions, double([ax.XLim; ax.YLim]));
end

function shift(t, offset)
    % Move a text by OFFSET points.
    t.Units = 'points';
    t.Position(1:2) = t.Position(1:2) + offset;
    t.Units = 'data';
end

function keepInside(handles, points, directions, frame)
    % Turn every label that passes an edge of FRAME to the inner side of its
    % point. The 2 % margin is for the title, which is drawn later and makes
    % the axes a little smaller.
    if isempty(handles)
        return
    end
    unit = dataPerPoint(handles(1));
    boxes = zeros(numel(handles), 4);   % [left right bottom top] of each label
    for k = 1:numel(handles)
        boxes(k, :) = boxOf(handles(k), unit);
    end
    margin = 0.02 * diff(frame, 1, 2);
    low = frame(:, 1) + margin;
    high = frame(:, 2) - margin;
    for k = 1:numel(handles)
        point = points(k, :);
        if any(point.' < frame(:, 1) | point.' > frame(:, 2))
            continue   % the point itself is out of view, and so is its label
        end
        others = boxes([1:k-1, k+1:end], :);
        side = [1 1];
        side(directions(k, :) < 0) = -1;   % the label stands right or left, above or below
        turned = false;
        for attempt = 1:2   % turned at one edge, a label can pass the next one
            box = boxes(k, :);
            past = [box(2) > high(1), box(1) < low(1); box(4) > high(2), box(3) < low(2)];
            turn = xor(past(:, 1), past(:, 2));
            if ~any(turn)
                break
            end
            % Diagonally off the point, so never on the line to the origin.
            if turn(1)
                side(1) = 1 - 2 * past(1, 1);
            end
            if turn(2)
                side(2) = 1 - 2 * past(2, 1);
            end
            turned = turned || turn(1);
            boxes(k, :) = moveTo(handles(k), point, side, unit);
        end
        if turned && any(overlaps(boxes(k, :), others))
            % Two neighbours turned at the same edge: one above, one below.
            other = moveTo(handles(k), point, [side(1), -side(2)], unit);
            if other(3) >= frame(2, 1) && other(4) <= frame(2, 2) && ~any(overlaps(other, others))
                boxes(k, :) = other;
            else
                moveTo(handles(k), point, side, unit);
            end
        end
    end
end

function box = moveTo(t, point, side, unit)
    % The label diagonally off its point: SIDE is [+-1 +-1], right and up positive.
    horizontal = {'right', 'left'};
    vertical = {'top', 'bottom'};
    t.Position(1:2) = point;
    t.HorizontalAlignment = horizontal{(side(1) + 3) / 2};
    t.VerticalAlignment = vertical{(side(2) + 3) / 2};
    shift(t, 4 * side);
    box = boxOf(t, unit);
end

function unit = dataPerPoint(t)
    % Width and height of one point in data units; zero (no estimate) on a
    % logarithmic or reversed axis, where they are not one positive number.
    ax = ancestor(t, 'axes');
    unit = [0 0];
    if any(string({ax.XScale, ax.YScale}) ~= "linear") || any(string({ax.XDir, ax.YDir}) ~= "normal")
        return
    end
    start = t.Position;
    shift(t, [72 72]);
    moved = double(t.Position(1:2) - start(1:2)) / 72;
    t.Position = start;
    if all(isfinite(moved) & moved > 0)
        unit = moved;
    end
end

function box = boxOf(t, unit)
    % [left right bottom top] in data units, at least the estimated size:
    % half the font size per character and 1.25 of it per line.
    extent = double(t.Extent);
    lines = reshape(string(t.String), [], 1);
    estimate = t.FontSize * [0.5 * max([0; strlength(lines)]), 1.25 * numel(lines)] .* unit;
    at = double(t.Position(1:2));
    switch t.HorizontalAlignment
        case 'left'
            across = at(1) + [0, estimate(1)];
        case 'right'
            across = at(1) - [estimate(1), 0];
        otherwise
            across = at(1) + [-0.5, 0.5] * estimate(1);
    end
    switch t.VerticalAlignment
        case 'bottom'
            along = at(2) + [0, estimate(2)];
        case 'top'
            along = at(2) - [estimate(2), 0];
        otherwise
            along = at(2) + [-0.5, 0.5] * estimate(2);
    end
    box = [min(extent(1), across(1)), max(extent(1) + extent(3), across(2)), ...
        min(extent(2), along(1)), max(extent(2) + extent(4), along(2))];
end

function hit = overlaps(box, others)
    hit = others(:, 1) < box(2) & others(:, 2) > box(1) & others(:, 3) < box(4) & others(:, 4) > box(3);
end
