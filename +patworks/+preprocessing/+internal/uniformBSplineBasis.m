function [values, first, basis] = uniformBSplineBasis(x, lowerEnd, upperEnd, nSegments, degree)
    %uniformBSplineBasis - B-spline basis on equally spaced knots, stored by band
    %   [N, FIRST, B] = uniformBSplineBasis(X, XL, XR, NSEG, DEG) evaluates the
    %   NSEG+DEG B-splines of degree DEG whose knots divide [XL, XR] into
    %   NSEG equal segments (Eilers and Marx 1996) at the points X. Only
    %   DEG+1 basis functions are nonzero at a point: N(i,:) holds their
    %   values and FIRST(i) the index of the first one, so B(i, FIRST(i)+r)
    %   = N(i, r+1). B is the sparse numel(X)-by-(NSEG+DEG) basis matrix.
    %   The values come from the Cox-de Boor recursion in the form of Piegl
    %   and Tiller (1997, Algorithm A2.2), written for uniform knots; every
    %   row sums to one.
    %
    %   See also patworks.preprocessing.PSplineSmoother
    arguments
        x double
        lowerEnd (1,1) double
        upperEnd (1,1) double
        nSegments (1,1) double {mustBeInteger, mustBePositive}
        degree (1,1) double {mustBeInteger, mustBeNonnegative}
    end
    x = x(:);
    nPoints = numel(x);
    step = (upperEnd - lowerEnd) / nSegments;
    if step <= 0
        step = 1;
    end
    position = (x - lowerEnd) / step;
    segment = min(max(floor(position), 0), nSegments - 1);
    u = position - segment;
    values = zeros(nPoints, degree + 1);
    values(:, 1) = 1;
    left = zeros(nPoints, degree + 1);
    right = zeros(nPoints, degree + 1);
    for d = 1:degree
        left(:, d + 1) = u + d - 1;
        right(:, d + 1) = d - u;
        saved = zeros(nPoints, 1);
        for r = 0:d-1
            temp = values(:, r + 1) ./ (right(:, r + 2) + left(:, d - r + 1));
            values(:, r + 1) = saved + right(:, r + 2) .* temp;
            saved = left(:, d - r + 1) .* temp;
        end
        values(:, d + 1) = saved;
    end
    first = segment + 1;
    if nargout > 2
        rows = repmat((1:nPoints).', 1, degree + 1);
        cols = first + (0:degree);
        basis = sparse(rows(:), cols(:), values(:), nPoints, nSegments + degree);
    end
end
