function out = resamplePLS1(X, Y, A, Wt, spec)
    %resamplePLS1 - Mean-centred PLS1 for many row resamples at once (engine A)
    %   OUT = resamplePLS1(X, Y, A, WT, SPEC) fits one PLS1 model with 1..A
    %   components per column of the n-by-R weight matrix WT: column r holds
    %   the number of times each row of X (n-by-p, double) enters resample r
    %   (bootstrap counts, or 1/0 for in/out of a training set). The result
    %   equals fitting fitIKPLS on the replicated rows X(repelem(1:n, WT(:,r)),:)
    %   with the resample's own centring (and scaling), to round-off. No
    %   Gram matrix is formed and no rows are copied: every resample shares
    %   the products Z*V and Z'*(WT.*(Z*V)) of a batched Lanczos run
    %   (lanczosPLS1). When p > n and no per-resample column factor is
    %   needed, X is first compressed losslessly by an orthonormal QR basis.
    %   Y is n-by-1, or n-by-R for one response per resample (wild bootstrap).
    %   Design: docs/design/FAST_PLS1_RESAMPLING.md, section 2.
    %
    %   SPEC fields (all optional):
    %       Scale        - autoscale like PLS(Scale=true) (false): sample SD
    %                      over the replicated rows (denominator sum(w)-1),
    %                      1 for constant columns and SDs <= eps, as
    %                      preparePLSBlocks does
    %       Mask         - p-by-R logical: column j left out of resample r
    %                      when false (its coefficient is exactly 0)
    %       Components   - component counts to return (default 1:A)
    %       Coefficients - return Coef (true)
    %       PredictRows  - return predictions of every row of X (false)
    %       QueryX       - m-by-p rows to predict with every resample ([])
    %       Latent       - return Weights, Loadings and VIP (false; needs an
    %                      empty Mask)
    %       ChunkSize    - resamples per Lanczos run (128)
    %
    %   OUT fields (c = numel(Components)):
    %       Coef        - p-by-R-by-c coefficients in the units of X
    %       Intercept   - R-by-c, y = X*Coef(:,r,j) + Intercept(r,j)
    %       Pred        - n-by-R-by-c predictions of all rows (PredictRows)
    %       QueryPred   - m-by-R-by-c predictions of QueryX
    %       Stable      - 1-by-R components fitIKPLS would accept (<= A)
    %       Doubtful    - 1-by-R: refit these exactly (see lanczosPLS1)
    %       Weights, Loadings - p-by-A-by-R PLS weights and X loadings (in
    %                     the centred, scaled space, signs as fitIKPLS)
    %       VIP         - p-by-R variable importance of the A-component model
    %   Callers use a resample only when ~Doubtful(r) and Stable(r) covers
    %   the components they need; others take the existing exact path.

    if nargin < 5
        spec = struct();
    end
    spec = withDefaults(spec, A);
    [n, p] = size(X);
    R = size(Wt, 2);
    comps = spec.Components;
    nc = numel(comps);
    multiY = size(Y, 2) > 1;

    xm = mean(X, 1);
    Z = X - xm;
    perColumn = spec.Scale || ~isempty(spec.Mask);
    basis = [];
    if ~perColumn && p > n
        % Lossless compression: Z = Rf' * basis', so Z*b = Rf'*(basis'*b).
        [basis, Rf] = qr(Z.', 0);
        Z = Rf.';
    end
    k = size(Z, 2);
    Z2 = [];
    rowSquares = [];
    if perColumn
        Z2 = Z.^2;
    else
        rowSquares = sum(Z.^2, 2);
    end
    Zq = [];
    if ~isempty(spec.QueryX)
        Zq = spec.QueryX - xm;
        if ~isempty(basis)
            Zq = Zq * basis;
        end
    end

    out = struct('Coef', [], 'Intercept', zeros(R, nc), 'Pred', [], 'QueryPred', [], ...
        'Stable', zeros(1, R), 'Doubtful', false(1, R), ...
        'Weights', [], 'Loadings', [], 'VIP', []);
    if spec.Coefficients
        out.Coef = zeros(p, R, nc);
    end
    if spec.PredictRows
        out.Pred = zeros(n, R, nc);
    end
    if ~isempty(Zq)
        out.QueryPred = zeros(size(Zq, 1), R, nc);
    end
    if spec.Latent
        out.Weights = zeros(p, A, R);
        out.Loadings = zeros(p, A, R);
        out.VIP = zeros(p, R);
    end

    chunk = max(1, spec.ChunkSize);
    for first = 1:chunk:R
        cols = first:min(first + chunk - 1, R);
        m = numel(cols);
        w = Wt(:, cols);
        if multiY
            yc = Y(:, cols);
        else
            yc = Y;
        end
        nw = sum(w, 1);
        zb = (Z.' * w) ./ nw;                      % k-by-m resample means
        yb = sum(w .* yc, 1) ./ nw;                % 1-by-m
        S = Z.' * (w .* yc) - zb .* (nw .* yb);    % centred X'y
        cs = [];
        if perColumn
            cs = ones(k, m);
            if spec.Scale
                sd = weightedSD(X, Z2, w, zb, nw);
                cs = 1 ./ sd;
            end
            if ~isempty(spec.Mask)
                cs = cs .* spec.Mask(:, cols);
            end
            S = cs .* S;
            matvec = @(V) cs .* (Z.' * (w .* (Z * (cs .* V))) - ...
                zb .* (nw .* sum(zb .* (cs .* V), 1)));
        else
            matvec = @(V) Z.' * (w .* (Z * V)) - zb .* (nw .* sum(zb .* V, 1));
        end

        % fitIKPLS's constant-response floor 4*sqrt(n)*||Xs||_F*|mean(y)|
        % for the replicated rows (the response SD cancels).
        if perColumn
            frob2 = sum(cs.^2 .* (Z2.' * w - nw .* zb.^2), 1);
        else
            frob2 = rowSquares.' * w - nw .* sum(zb.^2, 1);
        end
        responseFloor = 4 * sqrt(nw) .* sqrt(max(frob2, 0)) .* abs(yb);
        [Bs, info] = patworks.regression.internal.lanczosPLS1(matvec, S, A, ...
            responseFloor, spec.Latent);
        out.Stable(cols) = info.Stable;
        out.Doubtful(cols) = info.Doubtful;

        for index = 1:nc
            Bz = Bs(:, :, comps(index));
            if perColumn
                Bz = Bz .* cs;
            end
            offset = yb - sum(zb .* Bz, 1);       % prediction = z*Bz + offset
            if isempty(basis)
                Bp = Bz;
            else
                Bp = basis * Bz;
            end
            out.Intercept(cols, index) = (offset - xm * Bp).';
            if spec.Coefficients
                out.Coef(:, cols, index) = Bp;
            end
            if spec.PredictRows
                out.Pred(:, cols, index) = Z * Bz + offset;
            end
            if ~isempty(Zq)
                out.QueryPred(:, cols, index) = Zq * Bz + offset;
            end
        end

        if spec.Latent
            [weights, loadings, vip] = latentQuantities(info, A, p, basis);
            out.Weights(:, :, cols) = weights;
            out.Loadings(:, :, cols) = loadings;
            out.VIP(:, cols) = vip;
        end
    end
end

function spec = withDefaults(spec, A)
    defaults = struct('Scale', false, 'Mask', [], 'Components', 1:A, ...
        'Coefficients', true, 'PredictRows', false, 'QueryX', [], ...
        'Latent', false, 'ChunkSize', 128);
    names = fieldnames(defaults);
    for index = 1:numel(names)
        if ~isfield(spec, names{index}) || (strcmp(names{index}, 'Components') && ...
                isempty(spec.Components))
            spec.(names{index}) = defaults.(names{index});
        end
    end
    spec.Components = reshape(double(spec.Components), 1, []);
end

function sd = weightedSD(X, Z2, w, zb, nw)
    % Sample SD over the replicated rows (denominator sum(w) - 1), as
    % columnSD(X(rows,:)) in preparePLSBlocks; constant columns and SDs
    % <= eps become 1. The one-pass formula loses digits when a column
    % barely varies within a resample, so those entries are recomputed with
    % two passes on X.
    raw = (Z2.' * w - nw .* zb.^2);
    meanSquare = (Z2.' * w) ./ nw;
    v = raw ./ (nw - 1);
    suspect = v <= 1e-6 * meanSquare;
    for r = find(any(suspect, 1))
        suspectColumns = suspect(:, r);
        counts = w(:, r);
        drawnRows = counts > 0;
        block = X(drawnRows, suspectColumns);
        weightsR = counts(drawnRows);
        mu = sum(weightsR .* block, 1) / nw(r);
        constant = all(block == block(1, :), 1);
        mu(constant) = block(1, constant);         % exact: SD 0, not rounding
        v(suspectColumns, r) = (sum(weightsR .* (block - mu).^2, 1) / (nw(r) - 1)).';
    end
    sd = sqrt(max(v, 0));
    sd(sd <= eps) = 1;
end

function [weights, loadings, vip] = latentQuantities(info, A, p, basis)
    % fitIKPLS's weights are the Lanczos vectors with alternating signs,
    % w_a = (-1)^(a-1) v_a; its loadings X't_a/(t_a't_a) reduce to
    % (-1)^(a-1) (v_a + (e_a/d_a) v_(a+1)) by the three-term recurrence
    % X'X V = V T + beta_A v_(A+1) e_A' and T = L L' (pivots d, subdiagonal e).
    % VIP uses t_a't_a = d_a^2 and q_a = ||X'y_(a-1)|| / d_a^2.
    V = info.V;
    [k, m, depth] = size(V);
    if depth < A + 1
        % fewer columns than components: such resamples are flagged
        % Doubtful and refitted; pad so the chunk's arithmetic still runs
        V(:, :, A + 1) = 0;
        info.D(A, m) = 0;
        info.E(A, m) = 0;
        info.ResidualNorm(A, m) = 0;
    end
    signs = reshape((-1).^(0:A - 1), 1, 1, A);
    Wk = V(:, :, 1:A) .* signs;
    ratio = reshape((info.E(1:A, :) ./ info.D(1:A, :)).', 1, m, A);
    Pk = (V(:, :, 1:A) + ratio .* V(:, :, 2:A + 1)) .* signs;
    if isempty(basis)
        Wp = Wk;
        Pp = Pk;
    else
        Wp = reshape(basis * reshape(Wk, k, m * A), p, m, A);
        Pp = reshape(basis * reshape(Pk, k, m * A), p, m, A);
    end
    weights = permute(Wp, [1, 3, 2]);
    loadings = permute(Pp, [1, 3, 2]);
    explained = (info.ResidualNorm(1:A, :) ./ info.D(1:A, :)).^2;   % A-by-m
    total = sum(explained, 1);
    vip = sqrt(p * sum(Wp.^2 .* reshape(explained.', 1, m, A), 3) ./ total);
end
