function result = termSumsOfSquares(matrix, groups, y, type, always)
    %termSumsOfSquares - Partial or sequential sum of squares of every term
    %   RESULT = termSumsOfSquares(X, GROUPS, Y, TYPE) returns how much each
    %   group of model terms explains of the responses Y (runs by responses)
    %   beyond the other groups in its comparison model. X is the model
    %   matrix, in effect coding (CategoryCoding="effect") so that the result
    %   does not depend on the first label of a category; GROUPS comes from
    %   termGroups. X must have full column rank. Pass Y as observed, not
    %   centered; pass zeros(N,0) when only the bases are needed.
    %
    %   TYPE is
    %     "sequential" - the comparison model holds the intercept and the
    %                    groups before this one (type I)
    %     "partial"    - it holds every other group (type III with sum-to-zero
    %                    coding), except groups that contain this one together
    %                    with a higher degree of a mixture group. Blending
    %                    terms of the second degree would otherwise change what
    %                    the linear blending row tests with the part that
    %                    modelMatrix leaves out.
    %
    %   RESULT = termSumsOfSquares(X, GROUPS, Y, TYPE, W) keeps the columns W,
    %   for example block contrasts, in every comparison model. [X W] must have
    %   full column rank.
    %
    %   RESULT is a scalar struct with one row per group, the intercept
    %   included, so that its rows match GROUPS.Label:
    %       SumSq - groups by responses; NaN for the intercept
    %       DF    - number of columns of the group; 0 for the intercept
    %       U     - cell column of orthonormal bases (runs by DF) of what the
    %               group adds to its comparison model; SumSq is
    %               sum((U.'*Y).^2,1)
    %   With an intercept Y is centered first. A sum of squares at or below
    %   1e-24*sum(Y.^2) is rounding (about 1e-31 in practice) and set to zero.
    %
    %   The bases come from QR projections, applied twice against loss of
    %   orthogonality, and not from differences of residual sums of squares,
    %   which cancel when a term explains little.
    %
    %   References:
    %       Searle, S.R. (1971). Linear Models. Wiley.
    %
    %   See also termGroups, fUpperTail, patworks.doe.modelMatrix
    numRuns = size(matrix, 1);
    if nargin < 5 || isempty(always)
        always = zeros(numRuns, 0);
    end
    y = double(y);
    rounding = 1e-24*sum(y.^2, 1);
    signature = groups.Signature;
    mixture = groups.IsMixtureUnit;
    numGroups = size(signature, 1);
    isIntercept = all(signature == 0, 2);
    if any(isIntercept)
        y = y - mean(y, 1);
    end

    sumSq = NaN(numGroups, size(y, 2));
    df = zeros(numGroups, 1);
    bases = repmat({zeros(numRuns, 0)}, numGroups, 1);
    for g = reshape(find(~isIntercept), 1, [])
        if string(type) == "sequential"
            compared = isIntercept | (1:numGroups).' < g;
        else
            higher = all(signature >= signature(g, :), 2) & ...
                any(signature(:, mixture) > signature(g, mixture), 2);
            compared = ~higher;
            compared(g) = false;
        end
        own = matrix(:, groups.Index == g);
        df(g) = size(own, 2);
        space = [always, matrix(:, compared(groups.Index))];
        if ~isempty(space)
            [q, ~] = qr(space, "econ");
            own = own - q*(q.'*own);
            own = own - q*(q.'*own);
        end
        [basis, ~] = qr(own, "econ");
        bases{g} = basis;
        sumSq(g, :) = sum((basis.'*y).^2, 1);
    end
    sumSq(sumSq <= rounding) = 0;
    result = struct('SumSq', sumSq, 'DF', df, 'U', {bases});
end
