function result = robpca(X, k, alpha, cutoff, numTrials, useMCD, stream)
    %robpca - Robust principal components by projection pursuit and MCD
    %   R = robpca(X,K,ALPHA,CUTOFF,NUMTRIALS,USEMCD,STREAM) returns a robust
    %   center, K orthonormal loadings and robust eigenvalues of the
    %   N-by-P matrix X (samples in rows), following the ROBPCA stages of
    %   Hubert, Rousseeuw and Vanden Branden (2005):
    %
    %   1. Exact reduction to the affine span of the data (thin SVD of the
    %      mean-centred matrix, numerical rank R: singular values above
    %      max(N,P)*eps(s1)). With ALPHA < 1, USEMCD and K <= 20, K < N/5,
    %      R is lowered to K when the data are of rank K up to the rounding
    %      of their entries: s_K above and s_K+1 at most the rounding
    %      bound b = norm(l), l_j = 8*sqrt(N)*eps(max|X(:,j)|), and the
    %      discarded part of every centred column j at most
    %      max(l_j, max(N,P)*eps(s1)). A constant baseline then adds no
    %      dimensions (whose rounding scatter MCD would standardise), while
    %      a weak genuine direction in a column of small entries is kept.
    %   2. Subset size H = max(floor(ALPHA*N), floor((N+K+1)/2)).
    %   3. If USEMCD and R <= 20 and R < N/5, reweighted FAST-MCD on the
    %      R-dimensional data (subset size raised to floor((N+R+1)/2) if
    %      needed) gives the robust center and scatter directly.
    %   4. Otherwise: projection-pursuit outlyingness over directions
    %      through pairs of data points (all pairs when N(N-1)/2 <=
    %      NUMTRIALS, else NUMTRIALS random pairs) with univariate MCD
    %      location and scale; the H least outlying points span an initial
    %      K-dimensional subspace; points whose orthogonal distance to it
    %      passes the Wilson-Hilferty 97.5% cutoff refine it; reweighted
    %      FAST-MCD of the K-dimensional scores gives the final center and
    %      scatter.
    %   ALPHA = 1 returns classical PCA (column mean, thin-SVD loadings,
    %   eigenvalues normalized by N-1).
    %
    %   Diagnostics use CUTOFF: score distance cutoff
    %   sqrt(chi2Quantile(CUTOFF,K)) and orthogonal distance cutoff
    %   (m + s*normalQuantile(CUTOFF))^(3/2), with (m,s) the univariate MCD
    %   of the training orthogonal distances raised to the power 2/3. An
    %   orthogonal distance at most its row's rounding level
    %   (orthogonalDistance) counts as 0, for the cutoff and for
    %   R.InlierMask (OD so counted at most the cutoff), and in the
    %   projection-pursuit refinement. R.SubspaceRows are the rows that
    %   define the subspace and centre (all rows, the MCD reweighted rows,
    %   or the refined subset, with the MCD weighted rows if it has rank
    %   below K). When they have rank K (orthogonalSpan), R.OrthogonalSpan
    %   holds their span, the centre is put on it (a change at rounding
    %   level) and R.OrthogonalDistance is the distance to that affine
    %   span, the model's OD in exact arithmetic; R.OrthogonalRoundingLevel
    %   is the loadings' projection error on it. Then every row in the span
    %   is an orthogonal inlier, the cutoff is 0 for X of rank K, and rows
    %   off the span keep their distance.
    %
    %   Loadings are signed so that the entry of largest magnitude in each
    %   column is positive. STREAM is a RandStream and the only source of
    %   randomness; pair directions are drawn by row index, so the robust
    %   fit is equivariant under translation and orthogonal rotation of X.
    %   The rounding-level rank decision of stage 1 is not: it is made in
    %   the variables' own coordinates (rounding happens per stored
    %   column), so a rotated copy of data at the rounding bound can get a
    %   different rank, and with it a different route.
    %
    %   See also Hubert, M., Rousseeuw, P.J. & Vanden Branden, K. (2005),
    %   ROBPCA: a new approach to robust principal component analysis,
    %   Technometrics 47(1), 64-79; patworks.internal.robust.fastMCD,
    %   patworks.internal.robust.uniMCD,
    %   patworks.internal.robust.orthogonalDistance
    [n, p] = size(X);
    if n < 2
        error('patworks:robust:TooFewSamples', ...
            'Robust PCA requires at least two calibration samples.');
    end

    % 1. Affine span. Column signs follow the left singular vectors, which
    % do not change under rotation of X.
    center0 = mean(X, 1);
    centered = X - center0;
    [U, S, V] = svd(centered, 'econ');
    singularValues = diag(S);
    if isempty(singularValues) || singularValues(1) <= 0
        spanRank = 0;
    else
        spanRank = nnz(singularValues > max(n, p) * eps(singularValues(1)));
    end
    % For an exact rank-K signal on a nonzero baseline, the rounding of
    % the stored entries (of size eps(|x|), not eps of the centred spread)
    % alone can add dimensions; MCD then standardises their scatter and
    % the score distances change with the baseline. Reduce to K only when
    % the discarded variation is within the entries' rounding in EVERY
    % column (per column, so a large baseline on one channel cannot mask
    % a weak genuine band in another). Same rounding scale as
    % orthogonalSpan (8*sqrt(N)*eps per column; its rank test uses the
    % Frobenius bound 8*sqrt(N*P)*eps(max|x|)); reuses this SVD.
    if alpha < 1 && useMCD && k <= 20 && k < n/5 && spanRank > k
        levels = 8 * sqrt(n) * eps(max(abs(X),[],1));
        bound = norm(levels);
        if singularValues(k) > bound && singularValues(k+1) <= bound
            tail = V(:,k+1:end) .* singularValues(k+1:end).';
            if all(vecnorm(tail,2,2) <= max(levels.', max(n,p)*eps(singularValues(1))))
                spanRank = k;
            end
        end
    end
    if spanRank == 0
        error('patworks:robust:ZeroRank', ...
            'Calibration data have zero centered numerical rank.');
    end
    if k > spanRank
        error('patworks:robust:TooManyComponents', ...
            'NumComponents (%d) exceeds the centered numerical rank (%d).', k, spanRank);
    end
    if alpha < 1 && k > floor(n / 2)
        error('patworks:robust:TooManyComponents', ...
            'NumComponents (%d) exceeds floor(samples/2) = %d.', k, floor(n / 2));
    end
    U = U(:, 1:spanRank);
    V = V(:, 1:spanRank);
    singularValues = singularValues(1:spanRank);
    [~, positions] = max(abs(U), [], 1);
    signs = sign(U(sub2ind(size(U), positions, 1:spanRank)));
    signs(signs == 0) = 1;
    U = U .* signs;
    V = V .* signs;
    Z = U .* singularValues.';
    % Z carries the rounding of the original rows and their mean.
    magnitude = max(max(abs(X), [], 2), max(abs(center0)));

    route = "classical";
    h = n;
    subspaceRows = true(n, 1);
    initialSubset = (1:n)';
    refinedSubset = true(n, 1);
    mcdWeights = true(n, 1);
    numDirections = 0;
    if alpha >= 1
        loadings = V(:, 1:k);
        eigenvalues = singularValues(1:k) .^ 2 / (n - 1);
        center = center0;
    else
        h = min(n, max(floor(alpha * n), floor((n + k + 1) / 2)));
        if useMCD && spanRank <= 20 && spanRank < n / 5
            route = "mcd";
            h = min(n, max(h, floor((n + spanRank + 1) / 2)));
            mcd = patworks.internal.robust.fastMCD(Z, h, numTrials, stream);
            [W, values] = sortedEigen(mcd.Covariance);
            loadings = V * W(:, 1:k);
            eigenvalues = values(1:k);
            center = center0 + mcd.Center * V.';
            initialSubset = mcd.Subset;
            mcdWeights = mcd.Weights;
            % The rows the estimate was computed from: the reweighted rows,
            % or the raw H-subset when fastMCD kept the raw estimate (exact
            % fit, or a singular reweighted covariance). Those may differ:
            % the raw subset can hold rows off the plane that reweighting
            % drops.
            if isequal(mcd.Center, mcd.RawCenter)
                subspaceRows = false(n, 1);
                subspaceRows(mcd.Subset) = true;
            else
                subspaceRows = logical(mcdWeights);
            end
        else
            route = "projection-pursuit";
            [outlyingness, numDirections] = projectionOutlyingness(Z, h, numTrials, stream);
            [~, order] = sort(outlyingness);
            initialSubset = sort(order(1:h));

            % Initial subspace from the least outlying points, refined by
            % the orthogonal distances to it.
            if k < spanRank
                refinedSubset = patworks.internal.robust.orthogonalRefinement( ...
                    Z, initialSubset, k, h, magnitude);
            end
            refinedCenter = mean(Z(refinedSubset, :), 1);
            refinedVectors = sortedEigen(cov(Z(refinedSubset, :)));
            refinedVectors = refinedVectors(:, 1:k);

            % Robust scatter of the K-dimensional scores.
            scores = (Z - refinedCenter) * refinedVectors;
            mcd = patworks.internal.robust.fastMCD(scores, h, numTrials, stream);
            [W, eigenvalues] = sortedEigen(mcd.Covariance);
            loadings = V * (refinedVectors * W);
            center = center0 + (refinedCenter + mcd.Center * refinedVectors.') * V.';
            mcdWeights = mcd.Weights;
            % The loadings span the refined rows' subspace when those have
            % rank K or more; with fewer, the remaining directions carry
            % the scatter of the MCD weighted rows' scores too.
            % (Not reached in practice: with refined rows of rank below K
            % their scores have a zero-variance direction and the MCD
            % eigenvalue check raises DegenerateSubset. Kept so that the
            % span check below sees every row the scatter depends on.)
            subspaceRows = refinedSubset;
            [~, refinedRank] = patworks.internal.robust.orthogonalSpan( ...
                Z(refinedSubset, :), k, magnitude(refinedSubset));
            if refinedRank < k
                subspaceRows = refinedSubset | logical(mcdWeights);
            end
        end
    end

    eigenvalues = reshape(eigenvalues, [], 1);
    if any(~isfinite(eigenvalues)) || eigenvalues(end) <= k * eps(eigenvalues(1)) || eigenvalues(end) <= 0
        error('patworks:robust:DegenerateSubset', ...
            'The robust subset has (numerically) zero variance in a retained direction.');
    end

    [~, positions] = max(abs(loadings), [], 1);
    signs = sign(loadings(sub2ind(size(loadings), positions, 1:k)));
    signs(signs == 0) = 1;
    loadings = loadings .* signs;

    % When the rows that define the subspace and centre have rank K, the
    % model's span is theirs: its off-span rounding (the centre carries
    % that of the mean over every row, gross outliers included) is removed
    % by putting the centre on their affine span, a change at rounding
    % level, and orthogonal distances are distances to that span.
    % The span is used only when the model agrees with it (consistentSpan).
    [span, ~] = patworks.internal.robust.orthogonalSpan(X(subspaceRows, :), k);
    span = patworks.internal.robust.consistentSpan(span, loadings, center, ...
        max(max(abs(X), [], 'all'), max(abs(center))));
    roundingLevel = 0;
    if ~isempty(span)
        basis = span.Basis;
        center = span.Center + ((center - span.Center) * basis) * basis.';
        roundingLevel = norm(basis.' - (basis.' * loadings) * loadings.');
    end

    % Diagnostics and cutoffs. An OD at most its row's rounding level is 0,
    % for the cutoff and for InlierMask: with X of rank K every OD, so the
    % cutoff is 0; rows off the span keep their OD.
    deviations = X - center;
    scores = deviations * loadings;
    sd = sqrt(sum(scores .^ 2 ./ eigenvalues.', 2));
    [od, tolerance] = patworks.internal.robust.orthogonalDistance(X, center, loadings, loadings, span);
    odForCutoff = od;
    odForCutoff(od <= tolerance) = 0;
    scoreLimit = sqrt(patworks.internal.robust.chi2Quantile(cutoff, k));
    odLimit = orthogonalCutoff(odForCutoff, h, cutoff);
    inliers = sd <= scoreLimit & odForCutoff <= odLimit;

    result = struct('Mean', center, 'Loadings', loadings, 'Eigenvalues', eigenvalues, ...
        'Scores', scores, 'Rank', spanRank, 'SubsetSize', h, 'Route', route, ...
        'InitialSubset', initialSubset, 'RefinedSubset', refinedSubset, ...
        'MCDWeights', mcdWeights, 'NumDirections', numDirections, ...
        'ScoreDistance', sd, 'OrthogonalDistance', od, 'ScoreCutoff', scoreLimit, ...
        'OrthogonalCutoff', odLimit, 'OrthogonalRoundingLevel', roundingLevel, ...
        'OrthogonalSpan', span, 'SubspaceRows', subspaceRows, 'InlierMask', inliers);
end

function [outlyingness, used] = projectionOutlyingness(Z, h, numTrials, stream)
    n = size(Z, 1);
    if n * (n - 1) / 2 <= numTrials
        [second, first] = find(tril(true(n), -1));
    else
        first = zeros(numTrials, 1);
        second = zeros(numTrials, 1);
        for trial = 1:numTrials
            pair = randperm(stream, n, 2);
            first(trial) = pair(1);
            second(trial) = pair(2);
        end
    end
    directions = Z(first, :) - Z(second, :);
    lengths = sqrt(sum(directions .^ 2, 2));
    keep = lengths > 64 * eps(max(lengths));
    directions = directions(keep, :) ./ lengths(keep);
    projections = Z * directions.';
    outlyingness = zeros(n, 1);
    used = 0;
    for column = 1:size(projections, 2)
        values = projections(:, column);
        [location, scale] = patworks.internal.robust.uniMCD(values, h);
        if scale <= 64 * eps(max(abs(values)))
            continue
        end
        outlyingness = max(outlyingness, abs(values - location) / scale);
        used = used + 1;
    end
    if used == 0
        error('patworks:robust:DegenerateSubset', ...
            'Every projection direction has zero robust scale (more than h coincident projections).');
    end
end

function limit = orthogonalCutoff(od, h, probability)
    % Wilson-Hilferty: OD^(2/3) is approximately normal.
    transformed = od .^ (2 / 3);
    [location, scale] = patworks.internal.robust.uniMCD(transformed, h);
    limit = max(location + scale * patworks.internal.robust.normalQuantile(probability), 0) ^ (3 / 2);
end

function [vectors, values] = sortedEigen(covariance)
    [vectors, values] = eig((covariance + covariance.') / 2, 'vector');
    [values, order] = sort(values, 'descend');
    vectors = vectors(:, order);
    values = max(values, 0);
end
