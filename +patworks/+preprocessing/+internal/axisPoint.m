function index = axisPoint(coordinates, value, label)
    %axisPoint - Nearest variable to an axis value, which must lie on the axis
    %   IDX = axisPoint(AXIS, VALUE, LABEL) returns the index of the variable
    %   whose axis value is nearest to VALUE (ascending or descending AXIS).
    %   VALUE may lie at most half an axis step outside [min(AXIS), max(AXIS)]
    %   (the step at that end of the axis); further out it raises
    %   patworks:preprocessing:OutsideAxis, naming LABEL (e.g. "Point"). This
    %   catches index-style positions (Point=300) read as axis values.
    %
    %   See also axisInterval, resolvePositionAxis
    arguments
        coordinates (1,:) double
        value (1,1) double
        label (1,1) string
    end
    sorted = sort(coordinates);
    if numel(sorted) > 1
        lowStep = sorted(2) - sorted(1);
        highStep = sorted(end) - sorted(end-1);
    else
        lowStep = 0;
        highStep = 0;
    end
    slack = 4*eps(max(abs([sorted(1) sorted(end) value])));
    if value < sorted(1) - lowStep/2 - slack || value > sorted(end) + highStep/2 + slack
        error('patworks:preprocessing:OutsideAxis', ...
            ['%s = %g lies outside the axis (%g to %g). Positions are axis values ' ...
            'here; pass PositionUnits="index" to give variable indices.'], ...
            label, value, sorted(1), sorted(end));
    end
    [~, index] = min(abs(coordinates - value));
end
