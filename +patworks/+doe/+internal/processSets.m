function [theta, weight] = processSets(best, data, normals)
    %processSets - Parameter sets around the best one, with weights
    %   [THETA, WEIGHT] = processSets(BEST, DATA, NORMALS) spreads parameter
    %   sets around BEST (column), the minimum of processObjective for DATA, to
    %   describe how uncertain the parameters are. NORMALS holds fixed standard
    %   normal numbers, one row per set and one column per parameter. THETA has
    %   one row per set; WEIGHT is a column that adds up to one.
    %
    %   The curvature H of the objective at BEST comes from central differences
    %   of its gradient. A set is BEST plus the symmetric root of inv(H) times
    %   its row of NORMALS, cut off at the bounds; no direction gets a standard
    %   deviation above 2. The weight corrects for the difference between this
    %   normal spread and the true density (importance sampling). A weight is
    %   cut at 0.25 before the last scaling, so that no set decides alone.
    %
    %   The symmetric root is used, and not the eigenvectors times the scaled
    %   numbers, because it does not depend on the signs of the eigenvectors,
    %   nor on their choice when two eigenvalues are equal.
    %
    %   Reference:
    %       Rasmussen, C.E. and Williams, C.K.I. (2006). Gaussian Processes for
    %         Machine Learning. MIT Press, section 5.2 (averaging over the
    %         parameters).
    %
    %   See also processObjective, fitProcess, fixedNormals
    step = 1e-3;
    numParameters = numel(best);
    curvature = zeros(numParameters);
    for k = 1:numParameters
        shift = zeros(numParameters, 1);
        shift(k) = step;
        [~, above] = patworks.doe.internal.processObjective(best + shift, data);
        [~, below] = patworks.doe.internal.processObjective(best - shift, data);
        curvature(:, k) = (above - below)/(2*step);
    end
    [directions, values] = eig((curvature + curvature.')/2, 'vector');
    spread = 1./sqrt(max(values, 0.25));
    root = (directions.*spread.')*directions.';
    theta = best.' + normals*root;
    theta = min(max(theta, data.Layout.Low.'), data.Layout.High.');

    numSets = size(theta, 1);
    logWeight = sum(normals.^2, 2)/2;
    for k = 1:numSets
        logWeight(k) = logWeight(k) - ...
            patworks.doe.internal.processObjective(theta(k, :).', data);
    end
    weight = exp(logWeight - max(logWeight));
    weight = min(weight/sum(weight), 0.25);
    weight = weight/sum(weight);
end
