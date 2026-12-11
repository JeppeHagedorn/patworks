function [B, info] = lanczosPLS1(matvec, S, A, responseFloor, keepBasis)
    %lanczosPLS1 - Many PLS1 problems at once by batched Lanczos (Krylov) iteration
    %   [B, INFO] = lanczosPLS1(MATVEC, S, A, FLOOR, KEEPBASIS) solves M
    %   independent mean-centred PLS1 problems. Column m of the k-by-M matrix
    %   S is X_m'y_m of problem m (centred, and scaled when Scale=true), and
    %   MATVEC(V) applies every problem's X_m'X_m to its own column of the
    %   k-by-M block V. PLS1 with a components is the a-th Lanczos (Krylov)
    %   solution of X'X b = X'y started at X'y, so B(:, m, a) is the
    %   a-component PLS1 regression vector of problem m (k-by-M-by-A).
    %   Twice-repeated full reorthogonalisation keeps deep components exact;
    %   all 1..A solutions come from the Cholesky recurrence of the Lanczos
    %   tridiagonal matrix. Design: docs/design/FAST_PLS1_RESAMPLING.md, 2.2.
    %
    %   FLOOR (scalar or 1-by-M, [] = 0) is the constant-response floor of
    %   fitIKPLS in the units of S: 4*sqrt(n)*||X_m||_F*|mean(y_m)|, with
    %   X_m centred (and scaled) as in S and y_m unscaled. fitIKPLS's
    %   stopping reference is max(||X'y||, FLOOR); the response SD cancels.
    %   INFO reproduces those rules:
    %       INFO.Stable   - 1-by-M count of components fitIKPLS would accept
    %                       (its MaxStableComponents, capped at A): it stops
    %                       when ||X'y_deflated|| <= eps*max(||X'y||, FLOOR)
    %                       or when a score norm
    %                       t'*t <= eps * (largest score norm so far)
    %       INFO.Doubtful - 1-by-M true when any of those quantities is within
    %                       a factor 1e4 of its limit, or the Lanczos
    %                       recurrence broke down, for components 1..A:
    %                       round-off could then make the two algorithms
    %                       disagree, so callers refit such problems exactly
    %       INFO.Loss     - 1-by-M condition number of the Lanczos tridiagonal
    %                       matrix: the largest over the smallest score norm
    %                       t'*t of components 1..A (Inf when one is not
    %                       positive). A caller whose MATVEC applies a Gram
    %                       matrix that was formed explicitly loses about
    %                       eps * Loss in relative accuracy (FoldGram).
    %   With KEEPBASIS true INFO also holds the Lanczos vectors V
    %   (k-by-M-by-A+1), the Cholesky pivots D (A-by-M, t'*t = D.^2), the
    %   off-diagonals E (A-by-M) and ResidualNorm (A-by-M, ||X'y_deflated||
    %   before each component, unscaled y), from which the PLS weights,
    %   loadings and VIP of every problem follow without refitting.

    if nargin < 4 || isempty(responseFloor)
        responseFloor = 0;
    end
    if nargin < 5
        keepBasis = false;
    end
    [k, M] = size(S);
    A0 = min(A, k);
    tiny = eps;   % double precision only: callers guard the data type
    nearFactor = 1e4;

    ns = sqrt(sum(S.^2, 1));
    V = zeros(k, M, A0 + 1);
    al = zeros(A0, M);
    be = zeros(A0, M);
    safe = ns;
    safe(safe == 0) = 1;
    V(:, :, 1) = S ./ safe;
    gs = zeros(1, M);
    for j = 1:A0
        W = matvec(V(:, :, j));
        al(j, :) = sum(V(:, :, j) .* W, 1);
        gs = max(gs, abs(al(j, :)));
        Vj = V(:, :, 1:j);
        for sweep = 1:2
            c = sum(Vj .* W, 1);              % 1-by-M-by-j
            W = W - sum(Vj .* c, 3);
        end
        be(j, :) = sqrt(sum(W.^2, 1));
        ok = be(j, :) > 1e-13 * gs;
        d = be(j, :);
        d(~ok) = 1;
        V(:, :, j + 1) = (W ./ d) .* ok;
    end

    % All 1..A solutions from the Cholesky factor L of the tridiagonal T
    % (diagonal D, subdiagonal E): b_j = b_{j-1} + g_j * (column j of V*L^-T).
    B = zeros(k, M, A);
    alive = ns > 0;
    ePrev = zeros(1, M);
    gPrev = zeros(1, M);
    WdPrev = zeros(k, M);
    cur = zeros(k, M);
    dAll = zeros(A0, M);
    eAll = zeros(A0, M);
    tAll = zeros(A0, M);
    aliveAll = false(A0, M);
    residual = zeros(A0, M);
    residual(1, :) = ns;
    for j = 1:A0
        t = al(j, :) - ePrev.^2;
        tAll(j, :) = t;
        alive = alive & (t > 1e-14 * gs);
        aliveAll(j, :) = alive;
        d = ones(1, M);
        d(alive) = sqrt(t(alive));
        if j == 1
            g = ns ./ d;
        else
            g = -ePrev .* gPrev ./ d;
        end
        g(~alive) = 0;
        Wd = (V(:, :, j) - ePrev .* WdPrev) ./ d;
        cur = cur + Wd .* g;
        B(:, :, j) = cur;
        ePrev = be(j, :) ./ d;
        ePrev(~alive) = 0;
        dAll(j, :) = d .* alive;
        eAll(j, :) = ePrev;
        if j < A0
            % ||X'(y - X b_j)|| = beta_j * |last entry of T_j \ (||s|| e_1)|
            residual(j + 1, :) = be(j, :) .* abs(g) ./ d;
        end
        gPrev = g;
        WdPrev = Wd;
    end
    for j = A0 + 1:A
        B(:, :, j) = cur;
    end

    % fitIKPLS's stopping rules, evaluated on the same quantities.
    % fitIKPLS stops at ||X'y_a|| <= eps*max(||X'y||, FLOOR); the response
    % SD cancels. The same reference sets the Doubtful margin below.
    initial = max(ns, reshape(responseFloor, 1, []));
    initial(initial == 0) = Inf;                 % zero X'y: stop at once
    largest = cummax(max(tAll, 0), 1);
    weightRatio = residual ./ (tiny * initial);
    scoreRatio = tAll ./ (tiny * largest);
    scoreRatio(largest == 0) = 0;
    stops = weightRatio <= 1 | scoreRatio <= 1 | ~aliveAll;
    stable = zeros(1, M);
    for m = 1:M
        first = find(stops(:, m), 1);
        if isempty(first)
            stable(m) = A0;
        else
            stable(m) = first - 1;
        end
    end
    near = weightRatio <= nearFactor | scoreRatio <= nearFactor | ~aliveAll;
    doubtful = any(near, 1) | A0 < A;

    pivots = max(tAll, 0);
    loss = max(pivots, [], 1) ./ min(pivots, [], 1);
    loss(isnan(loss)) = Inf;
    info = struct('Stable', stable, 'Doubtful', doubtful, 'Loss', loss);
    if keepBasis
        info.V = V;
        info.D = dAll;
        info.E = eAll;
        info.ResidualNorm = residual;
    end
end
