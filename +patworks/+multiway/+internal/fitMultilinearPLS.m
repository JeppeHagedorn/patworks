function model = fitMultilinearPLS(Xc, Yc, featureShape, numComponents, maxIterations, tolerance, seed)
    %fitMultilinearPLS - Extract multilinear PLS components from centred data
    %   MODEL = fitMultilinearPLS(XC, YC, SHAPE, A, MAXITER, TOL, SEED)
    %   extracts up to A multilinear partial least squares components. XC is
    %   the centred N-by-P predictor matrix whose columns are the column-major
    %   vectorisation of a tensor with feature mode lengths SHAPE (two or more
    %   modes, prod(SHAPE) == P). YC is the centred N-by-Q response matrix.
    %
    %   For each component the covariance vector z = XC'*u between the
    %   predictors and a response score u is reshaped to SHAPE and given its
    %   best rank-one approximation, which yields one unit weight vector per
    %   feature mode (Bro, 1996). Two feature modes use the leading singular
    %   vector pair of the covariance matrix. More feature modes use
    %   alternating least squares started from the leading mode singular
    %   vectors and from one random start drawn from a private stream
    %   seeded with SEED; the start reaching the larger covariance is kept.
    %   With several responses, u starts as the residual response column with
    %   the largest sum of squares and is updated as u = Yres*q with
    %   q = Yres'*t/norm(Yres'*t) until the score t changes by at most TOL
    %   relative to its norm, or MAXITER updates have been made.
    %
    %   X is not deflated: every score is t = XC*w for the Kronecker weight w
    %   of the component, so a new centred sample is scored by one linear map
    %   (de Jong, 1998). Responses are deflated by projecting YC onto the
    %   orthogonal complement of all extracted scores, and the next component
    %   targets that joint residual. With one feature mode of length one this
    %   reproduces ordinary PLS regression.
    %
    %   Extraction stops early, with MODEL.TerminationReason set, when the
    %   response residual norm falls below sqrt(eps) times the centred
    %   response norm ("response-residual-tolerance"), when the covariance
    %   vanishes ("no-predictive-covariance"), or when a new score lies in the
    %   span of earlier scores ("dependent-scores"). Otherwise the reason is
    %   "component-limit". The kernel performs no option parsing.
    %
    %   MODEL fields: Weights (1-by-D cell of mode weights), FeatureWeights,
    %   XScores, YLoadings, ScoreCoefficients, ComponentIterations,
    %   ComponentConverged, RankOneConverged, YResidualSumSquares and
    %   TerminationReason.
    %
    %   References:
    %   Bro, R. (1996) Multiway calibration. Multilinear PLS.
    %       J. Chemometrics 10, 47-61.
    %   de Jong, S. (1998) Regression coefficients in multilinear PLS.
    %       J. Chemometrics 12, 77-81.
    %   Bro, R., Smilde, A.K. & de Jong, S. (2001) On the difference between
    %       low-rank and subspace approximation: improved model for
    %       multi-linear PLS regression. Chemometr. Intell. Lab. Syst. 58, 3-13.
    %
    %   See also patworks.multiway.internal.fitMultilinearCore,
    %   patworks.multiway.NPLS

    [n, p] = size(Xc);
    q = size(Yc, 2);
    featureShape = double(reshape(featureShape, 1, []));
    order = numel(featureShape);

    weights = cell(1, order);
    for mode = 1:order
        weights{mode} = zeros(featureShape(mode), 0);
    end
    featureWeights = zeros(p, 0);
    basis = zeros(n, 0);
    yLoadings = zeros(q, 0);
    iterations = zeros(1, 0);
    componentConverged = false(1, 0);
    rankOneConverged = false(1, 0);
    yResidualSS = zeros(1, 0);
    reason = "component-limit";

    residual = Yc;
    initialSS = sum(Yc.^2, 'all');
    covarianceFloor = max(n, p) * eps * norm(Xc, 'fro');
    responseTolerance = sqrt(eps);
    stream = [];
    if order > 2
        stream = RandStream('mt19937ar', 'Seed', seed);
    end

    for component = 1:numComponents
        u = startingScore(residual);
        previous = [];
        converged = false;
        oneConverged = true;
        stopReason = "";
        for iteration = 1:maxIterations
            z = Xc.' * u;
            if ~(norm(z) > covarianceFloor * norm(u))
                stopReason = "no-predictive-covariance";
                break
            end
            [modeWeights, w, oneConverged] = rankOneWeights( ...
                z, featureShape, maxIterations, tolerance, stream);
            t = Xc * w;
            if q == 1
                converged = true;
                break
            end
            if ~isempty(previous) && norm(t - previous) <= tolerance * norm(t)
                converged = true;
                break
            end
            previous = t;
            loading = residual.' * t;
            loadingNorm = norm(loading);
            if ~(loadingNorm > 0)
                stopReason = "no-predictive-covariance";
                break
            end
            u = residual * (loading / loadingNorm);
        end
        if stopReason ~= ""
            reason = stopReason;
            break
        end

        tNorm = norm(t);
        direction = t - basis * (basis.' * t);
        direction = direction - basis * (basis.' * direction);
        directionNorm = norm(direction);
        if ~(tNorm > 0) || directionNorm <= sqrt(eps) * tNorm
            reason = "dependent-scores";
            break
        end
        loading = residual.' * t;
        loadingNorm = norm(loading);
        if loadingNorm > 0
            loading = loading / loadingNorm;
        end

        for mode = 1:order
            weights{mode}(:, end + 1) = modeWeights{mode};
        end
        featureWeights(:, end + 1) = w; %#ok<AGROW>
        basis(:, end + 1) = direction / directionNorm; %#ok<AGROW>
        yLoadings(:, end + 1) = loading; %#ok<AGROW>
        iterations(end + 1) = iteration; %#ok<AGROW>
        componentConverged(end + 1) = converged; %#ok<AGROW>
        rankOneConverged(end + 1) = oneConverged; %#ok<AGROW>

        residual = Yc - basis * (basis.' * Yc);
        yResidualSS(end + 1) = sum(residual.^2, 'all'); %#ok<AGROW>
        if component < numComponents && ...
                yResidualSS(end) <= responseTolerance^2 * initialSS
            reason = "response-residual-tolerance";
            break
        end
    end

    scores = Xc * featureWeights;
    if isempty(scores)
        coefficients = zeros(0, q);
    else
        coefficients = scores \ Yc;
    end
    model = struct( ...
        'Weights', {weights}, ...
        'FeatureWeights', featureWeights, ...
        'XScores', scores, ...
        'YLoadings', yLoadings, ...
        'ScoreCoefficients', coefficients, ...
        'ComponentIterations', iterations, ...
        'ComponentConverged', componentConverged, ...
        'RankOneConverged', rankOneConverged, ...
        'YResidualSumSquares', yResidualSS, ...
        'TerminationReason', reason);
end

function u = startingScore(residual)
    % Bro (1996): start from the response column with the largest variation
    [~, column] = max(sum(residual.^2, 1));
    u = residual(:, column);
end

function [modeWeights, w, converged] = rankOneWeights(z, shape, maxIterations, tolerance, stream)
    % Best rank-one approximation of the reshaped covariance tensor
    order = numel(shape);
    if order == 2
        [left, ~, right] = svd(reshape(z, shape), 'econ');
        modeWeights = {left(:, 1), right(:, 1)};
        converged = true;
    else
        Z = reshape(z, shape);
        start = cell(1, order);
        for mode = 1:order
            [left, ~, ~] = svd(patworks.multiway.internal.TensorOps.unfold(Z, mode, order), 'econ');
            start{mode} = left(:, 1);
        end
        [modeWeights, value, converged] = rankOneALS(Z, start, shape, maxIterations, tolerance);
        random = cell(1, order);
        for mode = 1:order
            draw = randn(stream, shape(mode), 1);
            random{mode} = draw / norm(draw);
        end
        [candidate, candidateValue, candidateConverged] = rankOneALS( ...
            Z, random, shape, maxIterations, tolerance);
        if candidateValue > value * (1 + tolerance)
            modeWeights = candidate;
            converged = candidateConverged;
        end
    end
    % Fix the sign indeterminacy: largest-magnitude entry positive in all but
    % the last mode, which then makes the covariance w'*z positive
    for mode = 1:order - 1
        [~, index] = max(abs(modeWeights{mode}));
        if modeWeights{mode}(index) < 0
            modeWeights{mode} = -modeWeights{mode};
        end
    end
    w = patworks.multiway.internal.TensorOps.khatriRao(modeWeights, 1:order);
    if w.' * z < 0
        modeWeights{order} = -modeWeights{order};
        w = -w;
    end
end

function [w, value, converged] = rankOneALS(Z, w, shape, maxIterations, tolerance)
    % Alternating least squares for max <Z, w1 o w2 o ... o wD> with unit wd
    order = numel(shape);
    value = abs(w{1}.' * contractOthers(Z, w, 1, shape));
    converged = false;
    for iteration = 1:maxIterations
        previous = value;
        for mode = 1:order
            v = contractOthers(Z, w, mode, shape);
            value = norm(v);
            if value > 0
                w{mode} = v / value;
            end
        end
        if abs(value - previous) <= tolerance * value
            converged = value > 0;
            break
        end
    end
end

function v = contractOthers(Z, w, mode, shape)
    tensor = Z;
    sizes = shape;
    for other = numel(shape):-1:1
        if other ~= mode
            [tensor, sizes] = patworks.multiway.internal.TensorOps.modeProduct( ...
                tensor, w{other}.', other, sizes);
        end
    end
    v = reshape(tensor, [], 1);
end
