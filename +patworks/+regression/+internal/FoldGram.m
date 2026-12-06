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
    %   SD (sample SD, SDs <= eps replaced by 1), as PLS(Scale=true): the
    %   scaled Gram is D^-1 Gt D^-1 (Engstrom and Jensen 2025). INFO.Stable
    %   and INFO.Doubtful (M-by-F) are lanczosPLS1's: refit doubtful
    %   problems exactly. Design: docs/design/FAST_PLS1_RESAMPLING.md, 3.
    %
    %   Memory is about (1 + HELDOUT) * F * p^2 doubles; check it first with
    %   FoldGram.bytes(p, F, HELDOUT).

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
        XStd = []        % p-by-F training sample SD of X (<= eps set to 1)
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

        function [B, b0, info] = solve(obj, J, A, scale)
            %solve - Coefficients and intercepts of every fold and response
            [B, b0, info] = obj.core(J, A, scale, [], false);
        end

        function [value, info] = press(obj, J, A, scale, comps)
            %press - Held-out sum of squared errors per fold, response and component
            if nargin < 5 || isempty(comps)
                comps = 1:A;
            end
            [~, ~, info, value] = obj.core(J, A, scale, comps, true);
        end
    end

    methods (Access = private)
        function [B, b0, info, pressOut] = core(obj, J, A, scale, comps, wantPress)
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
                B = [];
                b0 = [];
            else
                B = zeros(k, M, F, A);
                b0 = zeros(M, F, A);
                pressOut = [];
            end
            stable = zeros(M, F);
            doubtful = false(M, F);
            % bound the Lanczos basis (k-by-chunk*F-by-A+1 doubles) to about 64 MB
            chunk = max(1, floor(64e6 / (8 * max(k, 1) * F * (A + 1))));
            for first = 1:chunk:M
                ms = first:min(first + chunk - 1, M);
                mc = numel(ms);
                St3 = obj.St(J, ms, :) .* cs;              % k-by-mc-by-F
                S = reshape(St3, k, mc * F);
                sy = 1;
                if scale
                    sy = reshape(obj.YStd(ms, :), 1, mc * F);
                end
                matvec = @(V) reshape(pagemtimes(GtJ, reshape(V, k, mc, F)), k, mc * F);
                [Bs, lz] = patworks.regression.internal.lanczosPLS1(matvec, S, A, sy, false);
                stable(ms, :) = reshape(lz.Stable, mc, F);
                doubtful(ms, :) = reshape(lz.Doubtful, mc, F);
                Bs = reshape(Bs, k, mc, F, A) .* cs;       % coefficients in X units
                if wantPress
                    Sh3 = obj.Sh(J, ms, :);
                    yy = reshape(obj.YY(ms, :), mc, F);
                    for index = 1:nc
                        b = Bs(:, :, :, comps(index));
                        lin = reshape(sum(Sh3 .* b, 1), mc, F);
                        quadratic = reshape(sum(b .* pagemtimes(GhJ, b), 1), mc, F);
                        % The three terms cancel to +/- eps*yy on an exact
                        % fit: a sum of squares is never negative.
                        pressOut(:, ms, index) = max(yy - 2 * lin + quadratic, 0).';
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

function sd = trainingSD(X)
    % std(X, 0, 1) with SDs <= eps set to 1, as preparePLSBlocks
    if size(X, 1) < 2
        sd = ones(size(X, 2), 1);
        return
    end
    sd = std(X, 0, 1).';
    sd(sd <= eps) = 1;
end
