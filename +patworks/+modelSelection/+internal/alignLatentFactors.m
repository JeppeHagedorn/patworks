function [Q, info] = alignLatentFactors( ...
        reference, replicate, method, Treference, Treplicate, mode, allowReflection)
    %alignLatentFactors - Align a bootstrap replicate's latent vectors to the full model's
    %   [Q, INFO] = alignLatentFactors(REF, REP, METHOD, TREF, TREP, MODE,
    %   ALLOWREFLECTION) returns the k-by-k (or m-by-k) matrix Q applied as
    %   Loadings*Q, Weights*Q and Scores*Q, and the alignment diagnostics.
    %   The order and sign of PCA and PLS components are arbitrary (a
    %   component and its negative fit equally well, and near-equal
    %   components can swap), so without alignment the replicate spread of
    %   a loading would mix those arbitrary choices into every interval.
    %   METHOD = "correlation": greedy signed matching. For reference
    %     component 1, 2, ..., k in turn, take the unused replicate
    %     component with the largest |Pearson correlation| of the loading
    %     vectors (over variables) and give it the sign of that
    %     correlation. Greedy rather than an optimal (Hungarian)
    %     assignment: the components are ordered by importance, so the
    %     leading, best-determined ones choose first, and k is small. Q is a
    %     signed permutation, so each aligned loading is still one of the
    %     replicate's own loadings.
    %   METHOD = "procrustes": orthogonal Procrustes rotation (Schönemann
    %     1966), Q = argmin ||B*Q - A||_F over orthogonal Q, with A the
    %     reference and B the replicate block (scores, loadings, or both
    %     stacked: MODE). Solution: B'*A = U*S*V', Q = U*V'. This is the
    %     bootstrap PCA alignment discussed by Babamoradi, van den Berg &
    %     Rinnan (2013). The rotation mixes components, so an aligned
    %     loading is a combination of the replicate's loadings; the
    %     intervals then describe the subspace more than single components.
    %     With ALLOWREFLECTION false, the rotation is restricted to det = +1
    %     by flipping the last singular direction, U*diag(1,..,1,-1)*V'.
    %     The signed matching above is applied first whenever the replicate
    %     has extra components (m > k, PCA ExtraComponents) or
    %     ALLOWREFLECTION is false: it picks k of the m components and
    %     resolves their order and signs, so a component whose sign merely
    %     flipped is turned back before the rotation (an odd number of
    %     flips would otherwise be a reflection, which a proper rotation
    %     cannot undo; it would flip the weakest common direction instead).
    %     The proper rotation then only takes up the remaining mixing.
    %     With ALLOWREFLECTION true and m = k, Q alone absorbs order and
    %     sign (matching first would give the same Q).
    %     There is no translation term: replicate and reference scores are
    %     each centred on their own calibration means.
    %   METHOD = "none": Q = I.
    %   Regression coefficients and VIP do not depend on the sign or
    %   rotation of the components and are never aligned.
    %
    %   INFO fields: CorrelationsBefore/After (loading correlations of
    %   matched columns), ComponentsAvailable (m), RotationMagnitude
    %   (||rotation - I||_F), RotationDeterminant (of the Procrustes
    %   rotation after the matching), Reflection (Q reverses the
    %   orientation: det(Q) < 0 for m = k, any sign flip for m > k),
    %   AlignmentObjectiveBefore/After (Procrustes objective of the matched
    %   blocks before and after the rotation).
    %
    %   References:
    %       Schönemann, P.H. (1966). A generalized solution of the
    %       orthogonal Procrustes problem. Psychometrika 31, 1-10.
    %       Babamoradi, H., van den Berg, F., Rinnan, Å. (2013). Bootstrap
    %       based confidence limits in principal component analysis - a
    %       case study. Chemometrics and Intelligent Laboratory Systems
    %       120, 97-105.
    %
    %   See also patworks.modelSelection.bootstrapPCA,
    %   patworks.modelSelection.bootstrapPLS
    k = size(reference, 2);
    m = size(replicate, 2);
    C = columnCorrelations(reference, replicate);
    selection = zeros(m, k);
    info = struct( ...
        'CorrelationsBefore', diag(C(:, 1:k)).', 'CorrelationsAfter', nan(1, k), ...
        'ComponentsAvailable', m, 'RotationMagnitude', 0, 'Reflection', false, ...
        'RotationDeterminant', 1, 'AlignmentObjectiveBefore', NaN, ...
        'AlignmentObjectiveAfter', NaN);

    matchFirst = method == "correlation" || ...
        (method == "procrustes" && (m > k || ~allowReflection));
    if matchFirst
        available = true(1, m);
        for component = 1:k
            values = abs(C(component, :));
            values(~available) = -Inf;
            [~, chosen] = max(values);
            available(chosen) = false;
            orientation = sign(C(component, chosen));
            if orientation == 0
                orientation = 1;
            end
            selection(chosen, component) = orientation;
        end
    else
        selection(1:k, :) = eye(k);
    end

    matched = replicate * selection;
    matchedScores = [];
    if ~isempty(Treplicate)
        matchedScores = Treplicate * selection;
    end
    rotation = eye(k);
    if method == "procrustes"
        % Each block is scaled to unit Frobenius norm. For one block this
        % does not change Q (only the reported objective); for "both" it
        % weighs scores (n-by-k, units of the scores) and loadings (p-by-k)
        % equally whatever their sizes and units.
        switch mode
            case "scores"
                A = normalizeBlock(Treference);
                B = normalizeBlock(matchedScores);
            case "loadings"
                A = normalizeBlock(reference);
                B = normalizeBlock(matched);
            otherwise
                A = [normalizeBlock(Treference); normalizeBlock(reference)];
                B = [normalizeBlock(matchedScores); normalizeBlock(matched)];
        end
        [U, ~, V] = svd(B.' * A, 'econ');
        rotation = U * V.';
        if ~allowReflection && det(rotation) < 0
            D = eye(k);
            D(end, end) = -1;
            rotation = U * D * V.';
        end
        info.AlignmentObjectiveBefore = norm(B - A, 'fro')^2;
        info.AlignmentObjectiveAfter = norm(B * rotation - A, 'fro')^2;
        info.RotationMagnitude = norm(rotation - eye(k), 'fro');
        info.RotationDeterminant = det(rotation);
    end

    Q = selection * rotation;
    if m == k
        info.Reflection = det(Q) < 0;
    else
        info.Reflection = any(selection(selection ~= 0) < 0);
    end
    info.CorrelationsAfter = diag(columnCorrelations(reference, replicate * Q)).';
end

function C = columnCorrelations(A, B)
    % Pearson correlations between the columns of A and B (centred over
    % rows); a zero column gets correlation 0 instead of NaN.
    A = A - mean(A, 1);
    B = B - mean(B, 1);
    na = sqrt(sum(A.^2, 1));
    nb = sqrt(sum(B.^2, 1));
    na(na == 0) = 1;
    nb(nb == 0) = 1;
    C = (A ./ na).' * (B ./ nb);
end

function X = normalizeBlock(X)
    scale = norm(X, 'fro');
    if ~(isfinite(scale) && scale > 0)
        error('patworks:modelSelection:DegenerateAlignment', ...
            'A requested Procrustes block has zero or nonfinite norm.');
    end
    X = X / scale;
end
