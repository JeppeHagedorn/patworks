classdef FoldGram
    %FoldGram - Per-fold Gram matrices for PLS1 cross-validation on fixed folds (engine B)
    %   G = FoldGram.fromSplits(X, TRAIN, TEST, HELDOUT) makes one pass over
    %   X (n-by-p, double) and keeps, for every fold f, the training Gram
    %   matrix Gt_f = Xt'Xt and (HELDOUT true) the held-out Gram matrix
    %   Gh_f, both centred with the fold's training mean (no leakage).
    %   TRAIN and TEST are cell arrays of row indices, one per fold.
    %   G = setResponse(G, Y) adds the matching X'y terms for the columns of
    %   Y (n-by-M, e.g. permuted responses); only those change with Y.
    %   G = FoldGram.fromFolds(TRAINX, TESTX, TRAINY, TESTY, HELDOUT) builds
    %   the same from per-fold data that was already preprocessed per fold
    %   (cells of matrices), for fitted preprocessing that breaks the
    %   downdating formulas.
    %
    %   After setup, any variable subset J and any number of components A
    %   cost nothing that depends on n:
    %       [B, B0, INFO] = solve(G, J, A, SCALE)   % k-by-M-by-F-by-A, M-by-F-by-A
    %       [PRESS, INFO] = press(G, J, A, SCALE, COMPS)   % F-by-M-by-numel(COMPS)
    %   B(:, m, f, a) and B0(m, f, a) predict y = x(J)*b + b0 in the units of
    %   X; PRESS(f, m, j) = sum over fold f's held-out rows of the squared
    %   error with COMPS(j) components, evaluated as the quadratic form
    %   yy - 2 b'sh + b'Gh b. SCALE=true autoscales with the fold's training
    %   SD (sample SD; 1 for constant columns and SDs <= eps), as
    %   PLS(Scale=true): the scaled Gram is D^-1 Gt D^-1 (Engstrom and
    %   Jensen 2025). INFO.Stable
    %   and INFO.Doubtful (M-by-F) are lanczosPLS1's: refit doubtful
    %   problems exactly. Design: docs/design/FAST_PLS1_RESAMPLING.md, 3.
    %
    %   Accuracy. The Gram matrices are formed explicitly, so a fold's
    %   solution carries a relative error of about eps * cond(T), T being
    %   the Lanczos tridiagonal matrix (cond(T) = largest over smallest
    %   score norm, lanczosPLS1's INFO.Loss): 1e-9 is typical for ten
    %   components on a narrow window of collinear spectral variables.
    %   solve(G, J, A, SCALE, TOLERANCE) and press(G, J, A, SCALE, COMPS,
    %   TOLERANCE) also set INFO.Doubtful where eps * cond(T) exceeds
    %   TOLERANCE (default Inf: only the rank and stability guards).
    %   press has a second source of error: yy - 2 b'sh + b'Gh b is a small
    %   difference of large terms when the fit is good or b has large
    %   coefficients of alternating sign (collinear variables). Its
    %   relative error is at most about
    %       eps * (sum_j |b_j| * sqrt(Gh_jj) + sqrt(yy))^2 / PRESS
    %   (Cauchy-Schwarz on |b|'|Gh||b|), and press with a finite TOLERANCE
    %   sets INFO.Doubtful where that exceeds TOLERANCE for any of COMPS.
    %
    %   Memory is about (1 + HELDOUT) * F * p^2 doubles; check it first with
    %   FoldGram.bytes(p, F, HELDOUT).
    %
    %   The folds are solved in one batched Lanczos run (pagemtimes over the
    %   folds), or one fold after another with plain matrix products when
    %   numel(J) * M exceeds fastPLS1Tuning("FoldLoopThreshold") (default
    %   Inf: always batched; the two paths agree to round-off).
    %
    %   [GF, CHECK] = applyLinearFilter(G, D) returns the fold Gram matrices
    %   of the linearly filtered data X*D (D p-by-q, e.g. a Savitzky-Golay
    %   filter as a banded sparse matrix, linearFilterMatrix) without
    %   touching the rows again: D'*Gt*D, D'*St and mean*D per fold.
    %   [GF, CHECK] = applyLinearFilter(G, D, TRAINX, TRAINY, TOLERANCE)
    %   takes the cheap O(n*q) terms (means, SDs, X'y) from the filtered
    %   training rows of every fold and measures how well D'*Gt*D reproduces
    %   their Gram matrix (CHECK.Error; CHECK.Accepted is false, and GF
    %   empty, above TOLERANCE): a derivative filter removes most of the
    %   variance in Gt, so the transform can lose digits by cancellation.

    properties (SetAccess = private)
        NumFolds = 0
        NumFeatures = 0
        Gt = []          % p-by-p-by-F training Gram, training-centred
        Gh = []          % p-by-p-by-F held-out Gram, training-centred
        St = []          % p-by-M-by-F training X'y
        Sh = []          % p-by-M-by-F held-out X'y, training-centred
        YY = []          % M-by-F held-out sum of squares about the training mean
        XMean = []       % p-by-F training means of X
        YMean = []       % M-by-F training means of the responses
        XStd = []        % p-by-F training sample SD of X (1 if constant or <= eps)
        YStd = []        % M-by-F training sample SD of the responses
        TrainCount = []  % 1-by-F
        TestCount = []   % 1-by-F
        HeldOut = false
    end

    properties (Access = private)
        Z = []           % globally centred X (fromSplits)
        GlobalMean = []
        TrainRows = {}
        TestRows = {}
        TrainMeanZ = []  % p-by-F training means of the globally centred X
    end

    methods (Static)
        function value = bytes(p, folds, heldOut)
            %bytes - Memory the Gram matrices need
            value = 8 * double(p)^2 * double(folds) * (1 + double(heldOut));
        end

        function obj = fromSplits(X, trainRows, testRows, heldOut)
            %fromSplits - Fold Gram matrices from one matrix and row indices
            obj = patworks.regression.internal.FoldGram();
            [n, p] = size(X);
            F = numel(trainRows);
            obj.NumFolds = F;
            obj.NumFeatures = p;
            obj.HeldOut = heldOut;
            obj.GlobalMean = mean(X, 1);
            Z = X - obj.GlobalMean;               % global centring: conditioning only
            obj.Z = Z;
            obj.TrainRows = trainRows;
            obj.TestRows = testRows;
            G = [];
            obj.Gt = zeros(p, p, F);
            if heldOut
                obj.Gh = zeros(p, p, F);
            end
            obj.XMean = zeros(p, F);
            obj.XStd = zeros(p, F);
            obj.TrainMeanZ = zeros(p, F);
            obj.TrainCount = zeros(1, F);
            obj.TestCount = zeros(1, F);
            for f = 1:F
                tr = trainRows{f}(:);
                te = testRows{f}(:);
                nt = numel(tr);
                obj.TrainCount(f) = nt;
                obj.TestCount(f) = numel(te);
                complement = numel(tr) + numel(te) == n && ...
                    numel(unique([tr; te])) == n;
                Zf = Z(te, :);
                if complement
                    % Downdate the global Gram: training sums are minus the
                    % held-out sums because Z has zero column sums.
                    if isempty(G)
                        G = Z.' * Z;
                    end
                    mf = sum(Zf, 1).';
                    zbar = -mf / nt;
                    Gt = G - Zf.' * Zf - nt * (zbar * zbar.');
                else
                    Zt = Z(tr, :);
                    zbar = mean(Zt, 1).';
                    Zt = Zt - zbar.';
                    Gt = Zt.' * Zt;
                end
                obj.Gt(:, :, f) = (Gt + Gt.') / 2;
                if heldOut
                    Zh = Zf - zbar.';
                    obj.Gh(:, :, f) = Zh.' * Zh;
                end
                obj.XMean(:, f) = obj.GlobalMean.' + zbar;
                obj.TrainMeanZ(:, f) = zbar;
                obj.XStd(:, f) = trainingSD(X(tr, :));
            end
        end

        function obj = fromFolds(trainX, testX, trainY, testY, heldOut)
            %fromFolds - Fold Gram matrices from per-fold (preprocessed) data
            obj = patworks.regression.internal.FoldGram();
            F = numel(trainX);
            p = size(trainX{1}, 2);
            M = size(trainY{1}, 2);
            obj.NumFolds = F;
            obj.NumFeatures = p;
            obj.HeldOut = heldOut;
            obj.Gt = zeros(p, p, F);
            obj.St = zeros(p, M, F);
            obj.XMean = zeros(p, F);
            obj.XStd = zeros(p, F);
            obj.YMean = zeros(M, F);
            obj.YStd = zeros(M, F);
            obj.TrainCount = zeros(1, F);
            obj.TestCount = zeros(1, F);
            if heldOut
                obj.Gh = zeros(p, p, F);
                obj.Sh = zeros(p, M, F);
                obj.YY = zeros(M, F);
            end
            for f = 1:F
                Xt = double(trainX{f});
                yt = double(trainY{f});
                xm = mean(Xt, 1);
                ym = mean(yt, 1);
                Zt = Xt - xm;
                yc = yt - ym;
                obj.Gt(:, :, f) = Zt.' * Zt;
                obj.St(:, :, f) = Zt.' * yc;
                obj.XMean(:, f) = xm.';
                obj.YMean(:, f) = ym.';
                obj.XStd(:, f) = trainingSD(Xt);
                obj.YStd(:, f) = trainingSD(yt);
                obj.TrainCount(f) = size(Xt, 1);
                obj.TestCount(f) = size(testX{f}, 1);
                if heldOut
                    Zh = double(testX{f}) - xm;
                    yh = double(testY{f}) - ym;
                    obj.Gh(:, :, f) = Zh.' * Zh;
                    obj.Sh(:, :, f) = Zh.' * yh;
                    obj.YY(:, f) = sum(yh.^2, 1).';
                end
            end
        end
    end

    methods
        function obj = setResponse(obj, Y)
            %setResponse - Add the X'y terms of the columns of Y (n-by-M)
            F = obj.NumFolds;
            M = size(Y, 2);
            p = obj.NumFeatures;
            offset = mean(Y, 1);
            yc = Y - offset;                      % conditioning only
            obj.St = zeros(p, M, F);
            obj.YMean = zeros(M, F);
            obj.YStd = zeros(M, F);
            if obj.HeldOut
                obj.Sh = zeros(p, M, F);
                obj.YY = zeros(M, F);
            end
            for f = 1:F
                tr = obj.TrainRows{f}(:);
                te = obj.TestRows{f}(:);
                yt = yc(tr, :);
                ybar = mean(yt, 1);
                zbar = obj.TrainMeanZ(:, f);
                % training X'y about the training means (sum(yt - ybar) = 0)
                obj.St(:, :, f) = obj.Z(tr, :).' * (yt - ybar);
                obj.YMean(:, f) = (ybar + offset).';
                obj.YStd(:, f) = trainingSD(Y(tr, :));
                if obj.HeldOut
                    yh = yc(te, :) - ybar;
                    Zh = obj.Z(te, :) - zbar.';
                    obj.Sh(:, :, f) = Zh.' * yh;
                    obj.YY(:, f) = sum(yh.^2, 1).';
                end
            end
        end

        function [obj, check] = applyLinearFilter(obj, D, trainX, trainY, tolerance)
            %applyLinearFilter - Fold Gram matrices of the linearly filtered data X*D
            %   A linear row-wise filter maps the spectra to X*D with a fixed
            %   p-by-q matrix D, so the training Gram matrix of the filtered
            %   fold is D'*Gt*D, its X'y is D'*St and its mean is mean*D. D
            %   is used as given: sparse (banded filters, O(p*nnz(D)) per
            %   fold) or full (two BLAS-3 products, O(p^3)).
            %
            %   With the filtered training rows TRAINX (cell, one matrix per
            %   fold) and responses TRAINY, the means, SDs and X'y come from
            %   those rows exactly as in fromFolds (they cost O(n*q)), and
            %   CHECK.Error is the largest of
            %       - the relative difference between each diagonal entry of
            %         D'*Gt*D and that column's sum of squares in TRAINX, and
            %       - the relative difference of (D'*Gt*D)*v from Zt'*(Zt*v)
            %         for v = X'y and v = Zt'*Zt*X'y (the first Krylov steps).
            %   The first fold whose error exceeds TOLERANCE stops the
            %   transform: CHECK.Accepted is false and OBJ is returned empty,
            %   so the caller accumulates the Gram matrices directly.
            F = obj.NumFolds;
            q = size(D, 2);
            fromRows = nargin >= 4;
            if nargin < 5
                tolerance = Inf;
            end
            check = struct('Accepted', true, 'Error', 0, 'Fold', 0);
            identity = size(D, 1) == q && isequal(D, speye(q));
            Dt = D.';
            M = size(obj.St, 2);
            if fromRows
                M = size(trainY{1}, 2);
            end
            Gt = zeros(q, q, F);
            St = zeros(q, M, F);
            XMean = zeros(q, F);
            XStd = ones(q, F);
            YMean = obj.YMean;
            YStd = obj.YStd;
            if fromRows
                YMean = zeros(M, F);
                YStd = zeros(M, F);
            end
            for f = 1:F
                G = obj.Gt(:, :, f);
                if ~identity
                    % D'*G*D as Dt*(Dt*G).' (G is symmetric), symmetrised
                    product = Dt * G;
                    G = full(Dt * product.');
                    G = (G + G.') / 2;
                end
                Gt(:, :, f) = G;
                if fromRows
                    Xt = double(trainX{f});
                    yt = double(trainY{f});
                    xm = mean(Xt, 1);
                    ym = mean(yt, 1);
                    Zt = Xt - xm;
                    S = Zt.' * (yt - ym);
                    XMean(:, f) = xm.';
                    [XStd(:, f), flat] = trainingSD(Xt);
                    YMean(:, f) = ym.';
                    YStd(:, f) = trainingSD(yt);
                    St(:, :, f) = S;
                    check.Error = max(check.Error, transformError(G, Zt, S, flat));
                    if ~(check.Error <= tolerance)
                        check.Accepted = false;
                        check.Fold = f;
                        obj = [];
                        return
                    end
                else
                    if ~isempty(obj.St)
                        St(:, :, f) = Dt * obj.St(:, :, f);
                    end
                    XMean(:, f) = Dt * obj.XMean(:, f);
                    if obj.TrainCount(f) >= 2
                        sd = sqrt(max(diag(G), 0) / (obj.TrainCount(f) - 1));
                        sd(sd <= eps) = 1;
                        XStd(:, f) = sd;
                    end
                end
            end
            if obj.HeldOut
                Gh = zeros(q, q, F);
                Sh = zeros(q, size(obj.Sh, 2), F);
                for f = 1:F
                    product = Dt * obj.Gh(:, :, f);
                    G = full(Dt * product.');
                    Gh(:, :, f) = (G + G.') / 2;
                    if ~isempty(obj.Sh)
                        Sh(:, :, f) = Dt * obj.Sh(:, :, f);
                    end
                end
                obj.Gh = Gh;
                obj.Sh = Sh;
            end
            obj.Gt = Gt;
            obj.St = St;
            obj.XMean = XMean;
            obj.XStd = XStd;
            obj.YMean = YMean;
            obj.YStd = YStd;
            obj.NumFeatures = q;
            % the row data belong to the unfiltered matrix: setResponse no
            % longer applies to the result
            obj.Z = [];
            obj.GlobalMean = [];
            obj.TrainRows = {};
            obj.TestRows = {};
            obj.TrainMeanZ = [];
        end

        function [B, b0, info] = solve(obj, J, A, scale, tolerance)
            %solve - Coefficients and intercepts of every fold and response
            if nargin < 5
                tolerance = Inf;
            end
            [B, b0, info] = obj.core(J, A, scale, [], false, tolerance);
        end

        function [value, info] = press(obj, J, A, scale, comps, tolerance)
            %press - Held-out sum of squared errors per fold, response and component
            if nargin < 5 || isempty(comps)
                comps = 1:A;
            end
            if nargin < 6
                tolerance = Inf;
            end
            [~, ~, info, value] = obj.core(J, A, scale, comps, true, tolerance);
        end
    end

    methods (Access = private)
        function [B, b0, info, pressOut] = core(obj, J, A, scale, comps, wantPress, tolerance)
            F = obj.NumFolds;
            M = size(obj.St, 2);
            if isempty(J)
                J = 1:obj.NumFeatures;
            end
            J = reshape(J, 1, []);
            k = numel(J);
            GtJ = obj.Gt(J, J, :);
            cs = ones(k, 1, F);
            if scale
                cs = reshape(1 ./ obj.XStd(J, :), k, 1, F);
                GtJ = GtJ .* cs .* permute(cs, [2, 1, 3]);
            end
            if wantPress
                GhJ = obj.Gh(J, J, :);
                nc = numel(comps);
                pressOut = zeros(F, M, nc);
                checkCancellation = isfinite(tolerance);
                if checkCancellation
                    % sqrt of the held-out sums of squares, k-by-1-by-F
                    diagonal = (1:k + 1:k * k).' + (0:F - 1) * (k * k);
                    heldOutNorm = reshape(sqrt(max(GhJ(diagonal), 0)), k, 1, F);
                end
                B = [];
                b0 = [];
            else
                B = zeros(k, M, F, A);
                b0 = zeros(M, F, A);
                pressOut = [];
            end
            stable = zeros(M, F);
            doubtful = false(M, F);
            % fitIKPLS's constant-response floor 4*sqrt(n)*||Xs||_F*|mean(y)|
            % per fold (||Xs||_F^2 = trace of the scaled training Gram).
            gramDiagonal = (1:k + 1:k * k).' + (0:F - 1) * (k * k);
            traceGt = reshape(sum(GtJ(gramDiagonal), 1), 1, F);
            floorScale = 4 * sqrt(obj.TrainCount) .* sqrt(max(traceGt, 0));   % 1-by-F
            % One batched Lanczos run over all folds (pagemtimes), or one
            % fold after another with plain (threaded BLAS) products when
            % numel(J) * M exceeds fastPLS1Tuning("FoldLoopThreshold")
            % (default Inf: always batch; see fastPLS1Tuning). The two paths
            % differ only in how the same products are evaluated.
            looped = k * M > patworks.regression.internal.fastPLS1Tuning("FoldLoopThreshold");
            % bound the Lanczos basis (k-by-chunk*F-by-A+1 doubles) to about 64 MB
            chunk = max(1, floor(64e6 / (8 * max(k, 1) * F * (A + 1))));
            for first = 1:chunk:M
                ms = first:min(first + chunk - 1, M);
                mc = numel(ms);
                St3 = obj.St(J, ms, :) .* cs;              % k-by-mc-by-F
                if looped
                    Bs = zeros(k, mc, F, A);
                    for f = 1:F
                        Gf = GtJ(:, :, f);
                        responseFloor = floorScale(f) * abs(reshape(obj.YMean(ms, f), 1, mc));
                        [Bf, lz] = patworks.regression.internal.lanczosPLS1( ...
                            @(V) Gf * V, St3(:, :, f), A, responseFloor, false);
                        stable(ms, f) = lz.Stable(:);
                        doubtful(ms, f) = lz.Doubtful(:) | eps * lz.Loss(:) > tolerance;
                        Bs(:, :, f, :) = reshape(Bf, k, mc, 1, A);
                    end
                    Bs = Bs .* cs;                         % coefficients in X units
                else
                    S = reshape(St3, k, mc * F);
                    responseFloor = reshape(abs(obj.YMean(ms, :)) .* floorScale, 1, mc * F);
                    matvec = @(V) reshape(pagemtimes(GtJ, reshape(V, k, mc, F)), k, mc * F);
                    [Bs, lz] = patworks.regression.internal.lanczosPLS1(matvec, S, A, ...
                        responseFloor, false);
                    stable(ms, :) = reshape(lz.Stable, mc, F);
                    doubtful(ms, :) = reshape(lz.Doubtful | eps * lz.Loss > tolerance, mc, F);
                    Bs = reshape(Bs, k, mc, F, A) .* cs;   % coefficients in X units
                end
                if wantPress
                    Sh3 = obj.Sh(J, ms, :);
                    yy = reshape(obj.YY(ms, :), mc, F);
                    for index = 1:nc
                        b = Bs(:, :, :, comps(index));
                        lin = reshape(sum(Sh3 .* b, 1), mc, F);
                        if looped
                            quadratic = zeros(mc, F);
                            for f = 1:F
                                bf = b(:, :, f);
                                quadratic(:, f) = sum(bf .* (GhJ(:, :, f) * bf), 1).';
                            end
                        else
                            quadratic = reshape(sum(b .* pagemtimes(GhJ, b), 1), mc, F);
                        end
                        % The three terms cancel to +/- eps*yy on an exact
                        % fit: a sum of squares is never negative.
                        value = max(yy - 2 * lin + quadratic, 0);
                        pressOut(:, ms, index) = value.';
                        if checkCancellation
                            % Bound on the terms that cancel: |b|'|Gh||b|
                            % <= (sum |b_j| sqrt(Gh_jj))^2 by Cauchy-Schwarz.
                            magnitude = reshape(sum(abs(b) .* heldOutNorm, 1), mc, F) + sqrt(yy);
                            doubtful(ms, :) = doubtful(ms, :) | ...
                                ~(eps * magnitude.^2 <= tolerance * value);
                        end
                    end
                else
                    B(:, ms, :, :) = Bs;
                    xm = reshape(obj.XMean(J, :), k, 1, F);
                    ym = reshape(obj.YMean(ms, :), mc, F);
                    b0(ms, :, :) = ym - reshape(sum(xm .* Bs, 1), mc, F, A);
                end
            end
            info = struct('Stable', stable, 'Doubtful', doubtful);
        end
    end
end

function value = transformError(G, Zt, S, flat)
    % How well the transformed Gram matrix G reproduces Zt'*Zt of the
    % filtered, centred training rows Zt: the per-column relative error of
    % the diagonal and the relative error of the products with S = Zt'*y
    % and with Zt'*(Zt*S), the directions PLS1 starts from. A column
    % without variance (FLAT: see trainingSD; autoscaling leaves it alone,
    % e.g. the end columns of a mirrored first derivative) holds round-off
    % only and is compared with the largest sum of squares instead of its
    % own. No variance at all gives Inf, so the caller rejects the
    % transform.
    ss = sum(Zt.^2, 1).';
    largest = max(ss);
    if ~(largest > 0)
        value = Inf;
        return
    end
    reference = ss;
    reference(flat | ss == 0) = largest;
    value = max(abs(diag(G) - ss) ./ reference);
    direction = S;
    for sweep = 1:2
        expected = Zt.' * (Zt * direction);
        magnitude = norm(expected, 'fro');
        if ~(magnitude > 0)
            return   % X'y = 0: nothing for PLS1 to start from
        end
        value = max(value, norm(G * direction - expected, 'fro') / magnitude);
        direction = expected / magnitude;
    end
end

function [sd, flat] = trainingSD(X)
    % Column SDs with constant columns and SDs <= eps set to 1, as
    % preparePLSBlocks; FLAT marks those columns
    if size(X, 1) < 2
        sd = ones(size(X, 2), 1);
        flat = true(size(X, 2), 1);
        return
    end
    [sd, constant] = patworks.internal.columnSD(X);
    sd = sd.';
    flat = constant.' | sd <= eps;
    sd(flat) = 1;
end
