function indices = axisInterval(coordinates, startValue, endValue, emptyID)
    %axisInterval - Variables whose axis value lies in [min(Start,End), max(Start,End)]
    %   IDX = axisInterval(AXIS, START, END, ID) returns the ascending indices
    %   of the variables whose axis value lies in the closed interval between
    %   START and END, in either order and on an ascending or descending
    %   axis. An empty START means the first variable's axis value and an
    %   empty END the last variable's, so an omitted limit always means "from
    %   the start" or "to the end" of the spectrum as stored.
    %
    %   A limit more than half an axis step outside [min(AXIS), max(AXIS)]
    %   raises patworks:preprocessing:OutsideAxis (see axisPoint). An interval
    %   that holds no variable raises the error ID given in ID.
    %
    %   See also axisPoint, resolvePositionAxis
    arguments
        coordinates (1,:) double
        startValue double
        endValue double
        emptyID (1,1) string
    end
    if isempty(startValue)
        low = coordinates(1);
    else
        patworks.preprocessing.internal.axisPoint(coordinates, startValue, "Start");
        low = startValue;
    end
    if isempty(endValue)
        high = coordinates(end);
    else
        patworks.preprocessing.internal.axisPoint(coordinates, endValue, "End");
        high = endValue;
    end
    bottom = min(low, high);
    top = max(low, high);
    % Allow the round-off of a limit typed from a printed axis value.
    slack = 4*eps(max(abs([bottom top])));
    indices = find(coordinates >= bottom - slack & coordinates <= top + slack);
    if isempty(indices)
        error(emptyID, ...
            'No axis value lies between %g and %g; widen Start and End.', bottom, top);
    end
end
