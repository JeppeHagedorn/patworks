function result = fastMCD(X, h, numTrials, stream)
    %fastMCD - Reweighted minimum covariance determinant by concentration steps
    %   R = fastMCD(X,H,NUMTRIALS,STREAM) estimates robust location and
    %   scatter of the N-by-P matrix X (samples in rows) from the H-subset
    %   whose covariance has the smallest determinant, found with the
    %   FAST-MCD concentration-step (C-step) search of Rousseeuw and Van
    %   Driessen (1999), followed by one hard-rejection reweighting step.
    %   STREAM is a RandStream; it is the only source of randomness.
    %
    %   Search: NUMTRIALS random (P+1)-subsets (enlarged with random points
    %   while their covariance is singular) each receive two C-steps; the
    %   ten best by determinant are iterated until the determinant stops
    %   decreasing or the subset repeats. For N > 1500 the first stage runs
    %   on a random subsample of 1500 rows with a proportional subset size,
    %   and only the second stage uses all rows (a simplified form of the
    %   paper's nested scheme). P = 1 uses the exact univariate MCD.
    %   H >= N returns the classical mean and covariance.
    %
    %   The raw covariance (normalized by H) is multiplied by
    %   (H/N)/chi2Cdf(chi2Quantile(H/N,P),P+2). Points with squared raw
    %   distance <= chi2Quantile(0.975,P) are then averaged; their covariance
    %   (normalized by M-1, M the number of such points) is multiplied by the
    %   same factor at 0.975, the fraction of an uncontaminated normal sample
    %   that the cutoff keeps (so the estimate stays consistent when
    %   outliers are rejected).
    %
    %   If an H-subset with singular covariance is found (at least H points
    %   on a hyperplane) the result has ExactFit=true, the subset mean and
    %   covariance, and the hyperplane normal in Hyperplane. No reweighting
    %   is done; callers decide how to proceed.
    %
    %   R has fields Center, Covariance, RawCenter, RawCovariance, Subset,
    %   SubsetSize, Weights (logical reweighting flags), Distances (robust
    %   distances under the final estimate), LogDeterminant (of the raw
    %   subset covariance), ExactFit and Hyperplane.
    %
    %   See also Rousseeuw, P.J. & Van Driessen, K. (1999), A fast algorithm
    %   for the minimum covariance determinant estimator, Technometrics
    %   41(3), 212-223; Croux, C. & Haesbroeck, G. (1999), J. Multivariate
    %   Analysis 71, 161-190; patworks.internal.robust.uniMCD
    [n, p] = size(X);
    if n <= p
        error('patworks:robust:TooFewSamples', ...
            'FAST-MCD needs more samples (%d) than variables (%d).', n, p);
    end
    h = min(max(round(h), p + 1), n);

    if h >= n
        result = classicalEstimate(X);
        return
    end
    if p == 1
        result = univariateEstimate(X, h);
        return
    end

    [subset, exactFit] = concentrate(X, h, numTrials, stream);
    rawCenter = mean(X(subset, :), 1);
    subsetCovariance = symmetric(cov(X(subset, :), 1));
    if exactFit
        result = exactFitEstimate(X, subset, rawCenter, subsetCovariance);
        return
    end
    rawCovariance = subsetCovariance * patworks.internal.robust.mcdConsistency(h / n, p);
    [~, ~, logDeterminant] = factorize(subsetCovariance);
    result = reweight(X, rawCenter, rawCovariance, subset, logDeterminant);
end

function result = classicalEstimate(X)
    [n, p] = size(X);
    center = mean(X, 1);
    covariance = symmetric(cov(X));
    [cholFactor, singular, logDeterminant] = factorize(covariance);
    plane = zeros(p, 0);
    if singular
        distances = patworks.internal.robust.mahalanobis(X - center, covariance);
        plane = nullDirection(covariance);
    else
        distances = sqrt(sum(((X - center) / cholFactor) .^ 2, 2));
    end
    result = pack(center, covariance, center, covariance, (1:n)', true(n, 1), ...
        distances, logDeterminant, singular, plane);
end

function result = univariateEstimate(x, h)
    [location, scale, subset] = patworks.internal.robust.uniMCD(x, h);
    subset = sort(subset);
    if scale <= 0
        values = x(subset);
        result = exactFitEstimate(x, subset, location, var(values, 1));
        return
    end
    rawVariance = scale ^ 2;
    subsetVariance = var(x(subset), 1);
    result = reweight(x, location, rawVariance, subset, log(subsetVariance));
end

function result = exactFitEstimate(X, subset, center, covariance)
    n = size(X, 1);
    distances = patworks.internal.robust.mahalanobis(X - center, covariance);
    plane = nullDirection(covariance);
    result = pack(center, covariance, center, covariance, subset, ...
        isfinite(distances), distances, -Inf, true, plane);
    result.Weights = reshape(result.Weights, n, 1);
end

function result = reweight(X, rawCenter, rawCovariance, subset, logDeterminant)
    [n, p] = size(X);
    [rawFactor, singular] = factorize(rawCovariance);
    if singular
        result = exactFitEstimate(X, subset, rawCenter, rawCovariance);
        return
    end
    rawSquared = sum(((X - rawCenter) / rawFactor) .^ 2, 2);
    weights = rawSquared <= patworks.internal.robust.chi2Quantile(0.975, p);
    count = nnz(weights);
    center = rawCenter;
    covariance = rawCovariance;
    finalFactor = rawFactor;
    if count > p + 1
        candidateCenter = mean(X(weights, :), 1);
        candidate = symmetric(cov(X(weights, :))) * ...
            patworks.internal.robust.mcdConsistency(0.975, p);
        [candidateFactor, candidateSingular] = factorize(candidate);
        if ~candidateSingular
            center = candidateCenter;
            covariance = candidate;
            finalFactor = candidateFactor;
        end
    end
    distances = sqrt(sum(((X - center) / finalFactor) .^ 2, 2));
    result = pack(center, covariance, rawCenter, rawCovariance, subset, weights, ...
        distances, logDeterminant, false, zeros(p, 0));
end

function [subset, exactFit] = concentrate(X, h, numTrials, stream)
    % Two-stage concentration search. Stage one: random starts with two
    % C-steps on (a subsample of) the data. Stage two: the best starts are
    % iterated to convergence on all rows.
    [n, p] = size(X);
    sampleLimit = 1500;
    if n > sampleLimit
        rows = sort(randperm(stream, n, sampleLimit));
        hStage = min(max(ceil(h * sampleLimit / n), p + 1), sampleLimit);
    else
        rows = 1:n;
        hStage = h;
    end
    Xs = X(rows, :);
    ns = numel(rows);

    centers = zeros(numTrials, p);
    covariances = zeros(p, p, numTrials);
    objectives = Inf(numTrials, 1);
    for trial = 1:numTrials
        start = randperm(stream, ns, min(p + 1, ns));
        [center, covariance] = moments(Xs, start);
        [~, singular] = factorize(covariance);
        while singular && numel(start) < hStage
            remaining = setdiff(1:ns, start);
            start(end + 1) = remaining(randi(stream, numel(remaining))); %#ok<AGROW>
            [center, covariance] = moments(Xs, start);
            [~, singular] = factorize(covariance);
        end
        if singular
            % hStage points share a hyperplane.
            if ns == n
                subset = sort(start(:));
                exactFit = true;
                return
            end
            centers(trial, :) = center;
            covariances(:, :, trial) = covariance;
            objectives(trial) = -Inf;
            continue
        end
        objective = Inf;
        for step = 1:2
            current = nextSubset(Xs, center, covariance, hStage);
            [center, covariance] = moments(Xs, current);
            [~, singular, objective] = factorize(covariance);
            if singular
                if ns == n
                    subset = current;
                    exactFit = true;
                    return
                end
                objective = -Inf;
                break
            end
        end
        centers(trial, :) = center;
        covariances(:, :, trial) = covariance;
        objectives(trial) = objective;
    end

    [~, ranking] = sort(objectives);
    ranking = ranking(1:min(10, numTrials));
    bestObjective = Inf;
    subset = [];
    exactFit = false;
    for candidate = reshape(ranking, 1, [])
        center = centers(candidate, :);
        covariance = covariances(:, :, candidate);
        previous = [];
        previousObjective = Inf;
        current = [];
        for iteration = 1:100
            proposal = nextSubset(X, center, covariance, h);
            if isequal(proposal, previous)
                break
            end
            [proposalCenter, proposalCovariance] = moments(X, proposal);
            [~, singular, objective] = factorize(proposalCovariance);
            if singular
                subset = proposal;
                exactFit = true;
                return
            end
            if objective >= previousObjective
                break
            end
            current = proposal;
            previous = proposal;
            previousObjective = objective;
            center = proposalCenter;
            covariance = proposalCovariance;
        end
        if ~isempty(current) && previousObjective < bestObjective
            bestObjective = previousObjective;
            subset = current;
        end
    end
    if isempty(subset)
        % Every start failed to improve (cannot happen for finite data, but
        % keep a valid subset): use the h points nearest the best start.
        subset = nextSubset(X, centers(ranking(1), :), covariances(:, :, ranking(1)), h);
    end
end

function subset = nextSubset(X, center, covariance, h)
    % One concentration step: the h rows closest to (center, covariance).
    % A singular covariance ranks rows by distance to its hyperplane.
    [cholFactor, singular] = factorize(covariance);
    deviations = X - center;
    if singular
        plane = nullDirection(covariance);
        score = abs(deviations * plane(:, 1));
    else
        score = sum((deviations / cholFactor) .^ 2, 2);
    end
    [~, order] = sort(score);
    subset = sort(order(1:h));
end

function [center, covariance] = moments(X, rows)
    center = mean(X(rows, :), 1);
    covariance = symmetric(cov(X(rows, :), 1));
end

function [cholFactor, singular, logDeterminant] = factorize(covariance)
    % Cholesky factor with a scale-invariant singularity test: the
    % correlation matrix must be numerically positive definite.
    p = size(covariance, 1);
    cholFactor = [];
    singular = true;
    logDeterminant = -Inf;
    deviations = sqrt(diag(covariance));
    if any(~isfinite(deviations)) || any(deviations <= 0)
        return
    end
    correlation = symmetric(covariance ./ (deviations * deviations.'));
    [correlationFactor, flag] = chol(correlation);
    if flag ~= 0 || min(eig(correlation)) <= 1e3 * p * eps
        return
    end
    cholFactor = correlationFactor .* deviations.';
    singular = false;
    logDeterminant = 2 * sum(log(diag(cholFactor)));
end

function plane = nullDirection(covariance)
    [vectors, values] = eig(symmetric(covariance), 'vector');
    [~, position] = min(values);
    plane = vectors(:, position);
end

function S = symmetric(S)
    S = (S + S.') / 2;
end

function result = pack(center, covariance, rawCenter, rawCovariance, subset, weights, ...
        distances, logDeterminant, exactFit, plane)
    result = struct('Center', center, 'Covariance', covariance, ...
        'RawCenter', rawCenter, 'RawCovariance', rawCovariance, ...
        'Subset', reshape(subset, [], 1), 'SubsetSize', numel(subset), ...
        'Weights', reshape(logical(weights), [], 1), ...
        'Distances', reshape(distances, [], 1), 'LogDeterminant', logDeterminant, ...
        'ExactFit', logical(exactFit), 'Hyperplane', plane);
end
