function [result, norms] = rsimpls(X, Y, A, k0, alpha, cutoff, numTrials, stream)
    %rsimpls - Robust SIMPLS regression from ROBPCA joint scatter
    %   R = rsimpls(X,Y,A,K0,ALPHA,CUTOFF,NUMTRIALS,STREAM) fits A robust
    %   PLS components for N-by-P predictors X and N-by-Q responses Y,
    %   following Hubert and Vanden Branden (2003):
    %
    %   1. ROBPCA of the joint matrix [X Y] with K0 components gives a
    %      robust center [mx my] and the rank-K0 scatter P*L*P'. K0 = []
    %      uses min(rank, max(A+Q,10), floor(N/2)), but at least A.
    %   2. SIMPLS (de Jong 1993) on the robust blocks Sxx and Sxy: each
    %      weight vector r is the dominant left singular vector of the
    %      deflated cross-covariance, scaled so that r'*Sxx*r = 1; the
    %      deflation basis is Sxx*r orthonormalized against earlier ones.
    %      If the deflated cross-covariance vanishes (relative to its
    %      initial norm) before A components, the shorter fit is kept and
    %      TerminationReason is "predictive-covariance-exhausted".
    %   3. Robust regression of Y on the scores T = (X-mx)*R (Rousseeuw et
    %      al. 2004): reweighted FAST-MCD of [T Y] gives B = Stt\Sty and
    %      intercept; rows with squared residual distance at most
    %      chi2Quantile(0.975,Q) are kept and the regression is refitted
    %      by least squares on them. The residual covariance is that of
    %      the kept residuals, normalized by (kept rows - A - 1) for the
    %      A+1 fitted coefficients and, when ALPHA < 1, multiplied by the
    %      consistency factor of the 0.975 trimming, mcdConsistency(0.975,Q)
    %      (Rousseeuw et al. 2004; as fastMCD's reweighting). Up to 0.20
    %      it was normalized by (kept rows - 1) without the factor, so too
    %      many clean samples exceeded the response cutoff.
    %   ALPHA = 1 uses the classical mean and covariance of [X Y] and
    %   ordinary least squares of Y on all scores.
    %
    %   Diagnostics use CUTOFF: score distance (robust score center and
    %   covariance) cutoff sqrt(chi2Quantile(CUTOFF,A)); orthogonal
    %   distance Wilson-Hilferty cutoff; response residual distance cutoff
    %   sqrt(chi2Quantile(CUTOFF,Q)). Exactly fitted residual directions
    %   give distance 0 for roundoff-sized residuals and Inf otherwise.
    %   Orthogonal distances come from orthogonalDistance: when the X part
    %   of the rows that define the scatter (all rows, or the joint
    %   ROBPCA's SubspaceRows) has rank A, OrthogonalSpan holds their span
    %   (orthogonalSpan), XMean is put on it and OrthogonalDistance is the
    %   distance to it, the model's OD in exact arithmetic. An OD at most
    %   its row's rounding level is 0, both for the cutoff and for
    %   InlierMask: a row is an orthogonal inlier when that OD is at most
    %   the cutoff, so with X of rank A every row is.
    %
    %   [R,NORMS] = rsimpls(...) also returns the 2-norms of the scatter
    %   that the stopping thresholds and the span check use: NORMS.Sxx of
    %   its X block and NORMS.Scatter of the joint [X Y] scatter. For wide
    %   data they come from a factor of the scatter (factorNormSquared).
    %
    %   See also Hubert, M. & Vanden Branden, K. (2003), Robust methods for
    %   partial least squares regression, J. Chemometrics 17, 537-549;
    %   de Jong, S. (1993), SIMPLS, Chemometrics Intell. Lab. Syst. 18,
    %   251-263; Rousseeuw, P.J., Van Aelst, S., Van Driessen, K. & Agullo,
    %   J. (2004), Robust multivariate regression, Technometrics 46(3),
    %   293-305; patworks.internal.robust.robpca
    [n, p] = size(X);
    q = size(Y, 2);
    if n < 4
        error('patworks:robust:TooFewSamples', ...
            'Robust PLS requires at least four calibration rows.');
    end
    predictorRank = patworks.internal.robust.centeredRank(X);
    if predictorRank == 0
        error('patworks:robust:ZeroRank', 'Calibration predictors have zero centered rank.');
    end
    if A > predictorRank
        error('patworks:robust:TooManyComponents', ...
            'NumComponents (%d) exceeds the centered predictor rank (%d).', A, predictorRank);
    end

    % 1. Joint center and scatter.
    joint = [X, Y];
    jointRank = patworks.internal.robust.centeredRank(joint);
    jointSubsetSize = n;
    route = "classical";
    if alpha >= 1
        center = mean(joint, 1);
        scatter = cov(joint);
        factor = (joint - center).' / sqrt(n - 1);
        robustComponents = jointRank;
    else
        if isempty(k0)
            robustComponents = max(A, min([jointRank, max(A + q, 10), floor(n / 2)]));
        else
            robustComponents = k0;
            if robustComponents < A
                error('patworks:robust:TooManyComponents', ...
                    'NumComponents (%d) must not exceed RobustComponents (%d).', A, robustComponents);
            end
        end
        jointModel = patworks.internal.robust.robpca(joint, robustComponents, alpha, cutoff, ...
            numTrials, true, stream);
        center = jointModel.Mean;
        scatter = jointModel.Loadings * (jointModel.Eigenvalues .* jointModel.Loadings.');
        factor = jointModel.Loadings .* sqrt(max(jointModel.Eigenvalues, 0)).';
        jointSubsetSize = jointModel.SubsetSize;
        route = "robpca-" + jointModel.Route;
    end
    scatter = (scatter + scatter.') / 2;    % factor*factor.' up to rounding
    xCenter = center(1:p);
    Sxx = scatter(1:p, 1:p);
    Sxy = scatter(1:p, p + 1:end);
    Syy = scatter(p + 1:end, p + 1:end);
    sxxNorm = scatterNorm(Sxx, factor(1:p, :));

    % 2. SIMPLS on the (robust) covariances.
    tolerance = 10 * max([n, p, q]) * eps;
    initialNorm = norm(Sxy);
    if ~(initialNorm > tolerance * sqrt(sxxNorm * norm(Syy)))
        error('patworks:robust:NoPredictiveCovariance', ...
            'The calibration has no (robust) predictor-response covariance.');
    end
    deflated = Sxy;
    rotations = zeros(p, A);
    basis = zeros(p, A);
    fitted = 0;
    reason = "requested-components";
    for component = 1:A
        if component > 1 && norm(deflated) <= tolerance * initialNorm
            reason = "predictive-covariance-exhausted";
            break
        end
        [leftVectors, ~, ~] = svd(deflated, 'econ');
        weight = leftVectors(:, 1);
        variance = weight.' * Sxx * weight;
        if ~(variance > tolerance * sxxNorm)
            reason = "predictive-covariance-exhausted";
            break
        end
        weight = weight / sqrt(variance);
        [~, position] = max(abs(weight));
        if weight(position) < 0
            weight = -weight;
        end
        direction = Sxx * weight;
        previous = basis(:, 1:component - 1);
        direction = direction - previous * (previous.' * direction);
        direction = direction - previous * (previous.' * direction);
        direction = direction / norm(direction);
        deflated = deflated - direction * (direction.' * deflated);
        rotations(:, component) = weight;
        basis(:, component) = direction;
        fitted = component;
    end
    if fitted == 0
        error('patworks:robust:NoPredictiveCovariance', ...
            'The calibration has no (robust) predictor-response covariance.');
    end
    rotations = rotations(:, 1:fitted);

    % Rows that define the scatter and centre: all rows, or those of the
    % joint ROBPCA (its SubspaceRows). When their X part has rank A, SIMPLS
    % works inside their span (R and the loadings lie in it in exact
    % arithmetic), so the centre is put on it (a change at rounding level;
    % the robust centre carries the rounding of the mean over every row,
    % gross outliers included) and orthogonal distances are distances to
    % it (orthogonalDistance).
    if alpha >= 1
        spanRows = true(n, 1);
    else
        spanRows = jointModel.SubspaceRows;
    end
    % The span is used only when the X loadings S_xx*R and the centre agree
    % with it (consistentSpan). Without a span the norm of the joint
    % scatter is not needed.
    xLoadings = Sxx * rotations;
    span = patworks.internal.robust.orthogonalSpan(X(spanRows, :), fitted);
    jointNorm = [];
    if ~isempty(span) || nargout > 1
        jointNorm = scatterNorm(scatter, factor);
    end
    if ~isempty(span)
        span = patworks.internal.robust.consistentSpan(span, xLoadings, xCenter, ...
            max([max(abs(joint), [], 'all'), max(abs(center))]), jointNorm);
    end
    if ~isempty(span)
        xCenter = span.Center + ((xCenter - span.Center) * span.Basis) * span.Basis.';
    end

    % 3. Robust regression of Y on the scores.
    scores = (X - xCenter) * rotations;
    regressionSubset = patworks.internal.robust.subsetSize(n, fitted + q, alpha);
    if alpha >= 1
        keep = true(n, 1);
        scoreCenter = mean(scores, 1);
        scoreCovariance = cov(scores);
    else
        mcd = patworks.internal.robust.fastMCD([scores, Y], regressionSubset, numTrials, stream);
        C = (mcd.Covariance + mcd.Covariance.') / 2;
        Ctt = C(1:fitted, 1:fitted);
        Cty = C(1:fitted, fitted + 1:end);
        Cyy = C(fitted + 1:end, fitted + 1:end);
        [scoreFactor, flag] = chol(Ctt);
        if flag ~= 0 || rcond(scoreFactor) ^ 2 <= max(n, fitted) * eps
            error('patworks:robust:DegenerateSubset', ...
                'The robust score covariance is singular.');
        end
        slopes = scoreFactor \ (scoreFactor.' \ Cty);
        offset = mcd.Center(fitted + 1:end) - mcd.Center(1:fitted) * slopes;
        residualScatter = Cyy - Cty.' * slopes;
        prediction = offset + scores * slopes;
        referenceScale = max(abs([Y(:); prediction(:)]));
        distances = patworks.internal.robust.mahalanobis(Y - prediction, residualScatter, ...
            patworks.internal.robust.responseTolerance(Y, prediction, referenceScale));
        keep = distances .^ 2 <= patworks.internal.robust.chi2Quantile(0.975, q);
        scoreCenter = mcd.Center(1:fitted);
        scoreCovariance = Ctt;
    end
    kept = nnz(keep);
    if kept < fitted + 2
        error('patworks:robust:TooFewInliers', ...
            'Only %d rows passed the robust regression reweighting.', kept);
    end
    design = [ones(kept, 1), scores(keep, :)];
    [Qd, Rd] = qr(design, 0);
    if rcond(Rd) <= max(kept, fitted + 1) * eps
        error('patworks:robust:DegenerateSubset', ...
            'The reweighted score regression is rank deficient.');
    end
    coefficients = Rd \ (Qd.' * Y(keep, :));
    keptResiduals = Y(keep, :) - design * coefficients;
    residualCovariance = (keptResiduals.' * keptResiduals) / (kept - fitted - 1);
    if alpha < 1
        residualCovariance = residualCovariance * ...
            patworks.internal.robust.mcdConsistency(0.975, q);
    end
    residualCovariance = (residualCovariance + residualCovariance.') / 2;

    % 4. Final model in original units.
    offset = coefficients(1, :);
    slopes = coefficients(2:end, :);
    coef = (rotations * slopes).';
    prediction = offset + scores * slopes;

    % 5. Calibration diagnostics.
    % An OD at its row's rounding level is 0: with X of rank A every OD.
    [od, odTolerance] = patworks.internal.robust.orthogonalDistance(X, xCenter, ...
        rotations, xLoadings, span);
    roundingLevel = 0;
    if ~isempty(span)
        roundingLevel = norm(span.Basis.' - (span.Basis.' * rotations) * xLoadings.');
    end
    odForCutoff = od;
    odForCutoff(od <= odTolerance) = 0;
    transformed = odForCutoff .^ (2 / 3);
    [location, scale] = patworks.internal.robust.uniMCD(transformed, regressionSubset);
    odLimit = max(location + scale * patworks.internal.robust.normalQuantile(cutoff), 0) ^ (3 / 2);
    sd = patworks.internal.robust.mahalanobis(scores - scoreCenter, scoreCovariance);
    referenceScale = max(abs([Y(:); prediction(:)]));
    responseDistance = patworks.internal.robust.mahalanobis(Y - prediction, residualCovariance, ...
        patworks.internal.robust.responseTolerance(Y, prediction, referenceScale));
    responseLimit = sqrt(patworks.internal.robust.chi2Quantile(cutoff, q));

    result = struct('XMean', xCenter, 'YMean', offset, 'Coef', coef, ...
        'Intercept', offset - xCenter * coef.', 'XRotations', rotations, ...
        'XLoadings', xLoadings, 'XScores', scores, 'ScoreCenter', scoreCenter, ...
        'ScoreCovariance', scoreCovariance, 'ResidualCovariance', residualCovariance, ...
        'ResponseReferenceScale', referenceScale, 'TrainingWeights', double(keep), ...
        'NumComponentsFitted', fitted, 'TerminationReason', reason, ...
        'RobustComponents', robustComponents, 'Rank', predictorRank, ...
        'JointRank', jointRank, 'SubsetSize', regressionSubset, ...
        'JointSubsetSize', jointSubsetSize, 'Route', route, ...
        'ScoreDistance', sd, 'OrthogonalDistance', od, 'ResponseDistance', responseDistance, ...
        'ScoreCutoff', sqrt(patworks.internal.robust.chi2Quantile(cutoff, fitted)), ...
        'OrthogonalCutoff', odLimit, 'ResponseCutoff', responseLimit, ...
        'OrthogonalRoundingLevel', roundingLevel, 'OrthogonalSpan', span, ...
        'InlierMask', odForCutoff <= odLimit & responseDistance <= responseLimit);
    norms = struct('Sxx', sxxNorm, 'Scatter', jointNorm);
end

function value = scatterNorm(S, F)
    % 2-norm of S = F*F.' from the smaller of the two: the factor of wide
    % data (few columns), the matrix itself when the factor is no smaller
    % (Alpha = 1 with at least as many rows as variables).
    if size(F, 2) < size(F, 1)
        value = patworks.internal.robust.factorNormSquared(F);
    else
        value = norm(S);
    end
end
