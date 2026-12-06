function [points, coordinates, useAxis] = resolveWidth(value, units, userAxis, metadata, nFeatures)
    %resolveWidth - Convert a window width given in axis units or points to points
    %   [W, COORDS, USEAXIS] = resolveWidth(VALUE, UNITS, AXIS, M, P) reads
    %   the width VALUE of a step fitted on P variables with metadata M.
    %   UNITS ("auto", "index" or "axis") and AXIS follow resolvePositionAxis:
    %   when USEAXIS is true VALUE is in axis units and W = VALUE divided by
    %   the median axis step (not rounded); otherwise W = VALUE points. COORDS
    %   is the axis (1:P when the width is in points).
    %
    %   See also resolvePositionAxis, patworks.preprocessing.SNIPBaseline
    arguments
        value (1,1) double
        units (1,1) string
        userAxis double
        metadata (1,1) struct
        nFeatures (1,1) double
    end
    [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
        units, userAxis, metadata, nFeatures, "patworks:preprocessing:InvalidAxis");
    if ~useAxis
        coordinates = 1:nFeatures;
        points = value;
        return
    end
    step = median(abs(diff(coordinates)));
    if ~(step > 0)
        error('patworks:preprocessing:InvalidAxis', ...
            'The axis must change from variable to variable to convert a width in axis units.');
    end
    points = value / step;
end
