function handles = outwardLabels(ax, x, y, labels, color)
    %outwardLabels - Text labels pushed away from the origin by a few points
    %   H = outwardLabels(AX,X,Y,LABELS,COLOR) writes LABELS(k) next to the
    %   point (X(k),Y(k)), offset by 4 points away from the origin (the tip
    %   of a loading arrow or correlation point), and aligned so the text
    %   never covers its point. Units are restored to "data" afterwards so
    %   the labels pan and zoom with the data. Non-finite points get no
    %   label.
    S = patworks.plotting.Style;
    x = double(x(:));
    y = double(y(:));
    labels = string(labels(:));
    handles = gobjects(0, 1);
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
        t.Units = 'points';
        t.Position(1:2) = t.Position(1:2) + 4 * direction;
        t.Units = 'data';
        handles(end+1, 1) = t; %#ok<AGROW>
    end
end
