function [scores, usable] = batchedPLSSelection(spec, X, y, resamples)
    %batchedPLSSelection - Variable scores of a plsSelectionWorkflow for all subsamples at once
    %   [SCORES, USABLE] = batchedPLSSelection(SPEC, X, Y, RESAMPLES) returns
    %   the b-by-p variable scores that
    %   patworks.featureSelection.FoldPLSSelector(Method=SPEC.Method) with
    %   PLS(NumComponents=SPEC.NumComponents, Scale=SPEC.Scale) computes on
    %   the rows RESAMPLES{k} (unique row indices) of X (n-by-p, double) and
    %   Y (n-by-1), from one batched PLS1 solve per 64 subsamples
    %   (patworks.regression.internal.resamplePLS1, engine A) instead of one
    %   PLS fit per subsample:
    %       "vip"         - the engine's VIP (PLS weights and the explained
    %                       response sum of squares per component, as
    %                       VIPSelector)
    %       "sr"          - selectivity ratio of the subsample's centred
    %                       data, as SRSelector(Center=true). With the
    %                       regression vector b, scores t = Xc*b and the
    %                       centred Gram matrix G = Xc'*Xc of the subsample,
    %                       the explained sum of squares of variable j is
    %                       (Xc_j'*t)^2 / (t'*t) = (G*b)_j^2 / (b'*G*b) and
    %                       the total is G_jj, so the ratio needs only two
    %                       more products with X, not the scores of a refit
    %       "coefficient" - |b_j| * SD(x_j) / SD(y), as FoldPLSSelector
    %   USABLE(k) is false, and row k of SCORES is not to be used, when the
    %   engine flags the subsample (rank deficient or close to the PLS
    %   stability limit, see lanczosPLS1), when it has fewer than two rows,
    %   or, for "sr" and "coefficient", when a variable is (nearly) constant
    %   within the subsample, so that its centred sum of squares cannot be
    %   formed accurately in one pass: the caller then runs the exact
    %   selector on that subsample.

    [n, p] = size(X);
    b = numel(resamples);
    A = spec.NumComponents;
    scores = zeros(b, p);
    usable = false(b, 1);
    method = spec.Method;
    latent = method == "vip";
    if ~latent
        Z = X - mean(X, 1);                       % global centring: conditioning only
        Z2 = Z.^2;
    end
    engine = struct('Scale', spec.Scale, 'Components', A, ...
        'Coefficients', ~latent, 'Latent', latent);
    counts = cellfun(@numel, resamples);
    solvable = find(counts(:).' >= 2);
    chunk = 64;
    for first = 1:chunk:numel(solvable)
        members = solvable(first:min(first + chunk - 1, numel(solvable)));
        m = numel(members);
        W = zeros(n, m);
        for j = 1:m
            W(resamples{members(j)}, j) = 1;
        end
        out = patworks.regression.internal.resamplePLS1(X, y, A, W, engine);
        accepted = ~out.Doubtful & out.Stable >= A;      % 1-by-m
        if latent
            scores(members, :) = out.VIP.';
            usable(members) = accepted(:);
            continue
        end

        B = out.Coef(:, :, 1);                           % p-by-m, units of X
        nw = sum(W, 1);
        zb = (Z.' * W) ./ nw;                            % subsample means of Z
        sumSquares = Z2.' * W;
        total = sumSquares - nw .* zb.^2;                % centred sums of squares
        % One pass loses digits where a variable barely varies within the
        % subsample: leave those subsamples to the exact selector.
        accepted = accepted & ~any(total <= 1e-3 * sumSquares, 1);
        if method == "sr"
            T = Z * B;                                   % scores of all rows
            centred = W .* (T - sum(W .* T, 1) ./ nw);   % centred, 0 outside the subsample
            explained = (Z.' * centred).^2 ./ sum(centred.^2, 1);
            % as SRSelector: a relative floor on the residual sum of squares
            block = explained ./ max(total - explained, eps(total));
        else
            deviation = ones(1, m);
            for j = 1:m
                deviation(j) = std(y(resamples{members(j)}), 0, 1);
            end
            deviation(deviation == 0) = 1;
            block = abs(B) .* sqrt(max(total, 0) ./ (nw - 1)) ./ deviation;
        end
        scores(members, :) = block.';
        usable(members) = accepted(:);
    end
end
