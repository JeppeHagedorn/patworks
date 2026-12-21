function scores = missingScores(centered, method, loadings, rotations, factor)
    %missingScores - Latent scores of rows with missing variables (TSR or PMP)
    %   T = missingScores(XC, METHOD, P, R, F) returns the m-by-A scores of
    %   the rows of XC (centred, and scaled when the model scales; NaN marks a
    %   missing variable). Rows are grouped by their missing pattern, so each
    %   distinct pattern costs one small factorisation.
    %
    %   P (p-by-A) holds the X loadings and R (p-by-A) the map from a complete
    %   row to its scores (t = x*R; R = P for PCA, XRotations for PLS).
    %
    %   METHOD "pmp" (projection to the model plane; Nelson, Taylor and
    %   MacGregor 1996): the scores are the least-squares fit of the observed
    %   variables to the model plane, t = x*·P*·(P*'P*)^-1, with P* the rows
    %   of P of the observed variables.
    %
    %   METHOD "tsr" (trimmed score regression; Arteaga and Ferrer 2002): the
    %   calibration scores T = Xc*R are regressed on the trimmed calibration
    %   scores T* = Xc*·R*, and the regression is applied to the trimmed score
    %   of the new row, t* = x*·R*:
    %       t' = T'T* (T*'T*)^-1 t*' = R'S(:,O)R* (R*'S(O,O)R*)^-1 R*'x*'
    %   with S the covariance of the centred calibration X and O the observed
    %   variables. S enters only through F (p-by-r, S = F*F'), the factor the
    %   model stores at fit time with StoreCovariance=true. For PCA this is
    %   the published formula t' = Θ P*'P* (P*'S**P*)^-1 P*'x*'. With every
    %   variable observed it returns x*R exactly, for PCA and PLS.
    %
    %   Both solves use a thin QR factorisation (no normal equations). When
    %   the observed variables cannot determine the A scores (fewer observed
    %   variables than components, or a rank-deficient factor) the
    %   minimum-norm solution is used and patworks:missing:IllConditioned is
    %   warned once per call. For TSR that solution is pinv(Z')*R*'x*' with
    %   Z = F(O,:)'R* (never a pseudoinverse of the Gram matrix Z'Z, which
    %   would square the condition number); with fewer observed variables
    %   than components and R*, F(O,:) of full rank |O| it is the
    %   equivalent F(O,:)'(F(O,:)F(O,:)')^-1 x*' by thin QR of F(O,:)'.
    %
    %   See also patworks.decomposition.PCA, patworks.regression.PLS
    arguments
        centered double
        method (1,1) string
        loadings double
        rotations double
        factor double
    end
    [m, ~] = size(centered);
    count = size(loadings, 2);
    scores = zeros(m, count);
    if m == 0 || count == 0
        return
    end
    missing = isnan(centered);
    if any(all(missing, 2))
        error('patworks:missing:AllVariablesMissing', ...
            ['Row %d has every variable missing; its scores cannot be ' ...
             'estimated.'], find(all(missing, 2), 1));
    end
    if method == "tsr"
        if isempty(factor)
            error('patworks:missing:CovarianceNotStored', ...
                ['MissingX="tsr" needs the calibration covariance: refit the ' ...
                 'model with StoreCovariance=true, or use MissingX="pmp".']);
        end
        scoreMap = factor.' * rotations;   % r-by-A: T'Xc(:,O)/(n-1) = scoreMap'*F(O,:)'
    end
    [patterns, ~, group] = unique(missing, 'rows');
    warned = false;
    for g = 1:size(patterns, 1)
        observed = ~patterns(g, :);
        rows = (group == g);
        values = centered(rows, observed).';        % |O|-by-k
        if method == "pmp"
            [estimate, ok] = leastSquares(loadings(observed, :), values);
        else
            key = rotations(observed, :);            % R*
            [estimate, ok] = tsrSolve(factor(observed, :), key, scoreMap, values);
        end
        scores(rows, :) = estimate.';
        if ~ok && ~warned
            warned = true;
            warning('patworks:missing:IllConditioned', ...
                ['The observed variables of some rows cannot determine all %d ' ...
                 'scores; the minimum-norm estimate is used. Fewer components or ' ...
                 'fewer missing variables give unique scores.'], count);
        end
    end
end

function [coefficients, ok] = leastSquares(A, B)
    % Least-squares solution of A*C = B by thin QR, minimum norm when
    % A is rank deficient or has fewer rows than columns.
    ok = size(A, 1) >= size(A, 2);
    if ok
        [Q, R] = qr(A, "econ");
        ok = rcond(R) > 1e-12;
        if ok
            coefficients = R \ (Q.' * B);
            return
        end
    end
    coefficients = pinv(A) * B;
end

function [estimate, ok] = tsrSolve(observedFactor, key, scoreMap, values)
    % estimate = scoreMap' * Z * (Z'Z)^-1 * trimmedScores with Z = F_O'*R*
    % (r-by-A, T*'T*/(n-1) = Z'Z) and trimmedScores = R*'*x*.
    % With Z = Q*R (thin QR), Z*(Z'Z)^-1 = Q*R'^-1.
    trimmed = observedFactor.' * key;
    trimmedScores = key.' * values;
    ok = size(trimmed, 1) >= size(trimmed, 2);
    if ok
        [Q, R] = qr(trimmed, "econ");
        ok = rcond(R) > 1e-12;
        if ok
            estimate = scoreMap.' * (Q * (R.' \ trimmedScores));
            return
        end
    end
    % Deficient: the minimum-norm solution a of Z'*a = trimmedScores,
    % estimate = scoreMap'*a. Z*pinv(Z'Z) = pinv(Z') in exact arithmetic,
    % but pinv of the Gram matrix squares Z's condition number and drops
    % directions with singular-value ratios below about sqrt(eps).
    % With fewer observed variables than components, when R*' (A-by-|O|)
    % has full column rank and F_O (|O|-by-r) full row rank, Z'*a = R*'*x*
    % reads R*'*(F_O*a - x*) = 0, so it is F_O*a = x* (consistent, same
    % solution set) and a = F_O' * (F_O*F_O')^-1 * x*, by thin QR of F_O'
    % without multiplying the two maps.
    observedCount = size(key, 1);
    if observedCount < size(key, 2) && observedCount <= size(observedFactor, 2)
        [~, keyFactor] = qr(key.', "econ");
        [Q, R] = qr(observedFactor.', "econ");
        if rcond(keyFactor) > 1e-12 && rcond(R) > 1e-12
            estimate = scoreMap.' * (Q * (R.' \ values));
            return
        end
    end
    estimate = scoreMap.' * (pinv(trimmed.') * trimmedScores);
end
