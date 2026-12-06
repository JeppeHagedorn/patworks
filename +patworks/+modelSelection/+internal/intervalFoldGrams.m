function [grams, report] = intervalFoldGrams(X, y, splits, precomputedFolds, budgetBytes, workload)
    %intervalFoldGrams - Fold Gram matrices (engine B) for interval candidates
    %   GRAMS = intervalFoldGrams(X, Y, SPLITS, PRECOMPUTED) returns a cell
    %   with one patworks.regression.internal.FoldGram per preprocessing
    %   setting (one cell when PRECOMPUTED is empty: interval cutting only).
    %   Without per-fold preprocessing the Gram matrices are downdated from
    %   one global Gram matrix; with it (PRECOMPUTED, the S-by-F cache of
    %   precomputeIntervalFolds) each fold's Gram matrix comes from its
    %   cached, preprocessed training rows, because preprocessing fitted per
    %   fold breaks the downdating. Every interval then reuses its setting's
    %   matrices. A cell is empty where engine B does not apply: a cached
    %   fold failed, the data are not finite doubles, or the matrices would
    %   need more than BUDGETBYTES (default 512 MiB in total).
    %
    %   GRAMS = intervalFoldGrams(..., BUDGETBYTES, WORKLOAD) first asks the
    %   cost model whether the Gram route pays for the search at hand:
    %   WORKLOAD.Widths holds the number of variables of every candidate
    %   and WORKLOAD.MaxComponents the deepest model. Every cell is empty
    %   (REPORT.Method "not-worthwhile") unless the per-fold fits are
    %   modelled to cost fastPLS1Tuning("FoldGramAdvantage") times the
    %   Gram route or more (patworks.regression.internal.foldGramWorthwhile):
    %   the p-by-p matrices of every fold are a fixed cost that narrow
    %   windows of a wide spectrum do not earn back.
    %
    %   Linear-filter Gram transform. When a setting's prefix is a stateless
    %   linear row-wise filter (Savitzky-Golay and the other filters of
    %   patworks.preprocessing.internal.linearFilterMatrix, or no
    %   preprocessing at all), its filtered spectra are X*D with a fixed
    %   banded matrix D, so its training Gram matrices are D'*Gt*D of the
    %   unfiltered fold Gram matrices Gt: a grid of filter settings can
    %   reuse one set of downdated Gram matrices instead of accumulating
    %   one per (setting, fold). Means, SDs and X'y still come from the
    %   cached rows (O(n*p)), and the transform is kept only when it
    %   reproduces the cached rows' Gram matrix (FoldGram.applyLinearFilter)
    %   to 1e-13 on every diagonal entry and on the first two Krylov
    %   directions; otherwise the setting's Gram matrices are accumulated
    %   from its rows. Derivative filters remove most of the variance of the
    %   unfiltered Gram matrix, so D'*Gt*D loses digits by cancellation and
    %   they usually fail this test; smoothing filters pass it.
    %
    %   Cost model (leading flop counts, p columns, F folds; for the
    %   penalty see fastPLS1Tuning and docs/design/FAST_PLS1_RESAMPLING.md,
    %   "Linear-filter Gram transform"):
    %       direct, per setting    : sum over folds of n_train * p^2
    %       transform, per setting : penalty * 2 * F * p * nnz(D) with a
    %                                sparse (banded, bandwidth k: nnz = p*k)
    %                                D, or 2 * F * p^3 with a dense D
    %                                (BLAS-3: no penalty); 0 for the identity
    %       shared set-up, once    : (n + n_heldout) * p^2 for downdated
    %                                complement folds, sum(n_train) * p^2
    %                                otherwise
    %   penalty = fastPLS1Tuning("FilterGramPenalty") (default 32) is the
    %   estimated flop-rate handicap of sparse products against the threaded
    %   BLAS-3 accumulation. The transform is taken for the settings whose
    %   transform cost is below their direct cost, when their total saving
    %   exceeds the set-up; penalty 0 takes it whenever it applies, Inf
    %   never.
    %
    %   [GRAMS, REPORT] = ... also returns, per setting, how the matrices
    %   were made: REPORT(s).Method is "downdate", "direct",
    %   "filter-transform" or "" (no Gram matrices), and REPORT(s).Error
    %   the measured error of an attempted transform (NaN when none).

    if nargin < 5 || isempty(budgetBytes)
        budgetBytes = 512 * 2^20;
    end
    if nargin < 6
        workload = [];
    end
    F = numel(splits);
    train = {splits.TrainIndices};
    test = {splits.TestIndices};
    [n, p] = size(X);
    trainCounts = cellfun(@numel, train);
    testCounts = cellfun(@numel, test);
    if isempty(precomputedFolds)
        grams = {[]};
        report = struct('Method', "", 'Error', NaN);
        if patworks.regression.internal.FoldGram.bytes(p, F, false) > budgetBytes
            return
        end
        % one global Gram matrix and one downdate per fold (complement
        % folds), or one accumulation per fold
        gramRows = sum(trainCounts);
        if all(trainCounts + testCounts == n)
            gramRows = n + sum(testCounts);
        end
        if ~isempty(workload) && ~patworks.regression.internal.foldGramWorthwhile( ...
                trainCounts, p, workload.Widths, workload.MaxComponents, gramRows, F)
            report.Method = "not-worthwhile";
            return
        end
        gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
        grams = {gram.setResponse(y)};
        report.Method = "downdate";
        return
    end

    S = size(precomputedFolds, 1);
    grams = cell(S, 1);
    report = repmat(struct('Method', "", 'Error', NaN), S, 1);
    % one accumulation per (setting, fold); the linear-filter transform can
    % only lower this
    if ~isempty(workload) && ~patworks.regression.internal.foldGramWorthwhile( ...
            trainCounts, p, workload.Widths, workload.MaxComponents, S * sum(trainCounts), S * F)
        [report.Method] = deal("not-worthwhile");
        return
    end
    [maps, base] = filterTransformPlan(X, splits, precomputedFolds, budgetBytes);
    used = 0;
    if ~isempty(base)
        used = patworks.regression.internal.FoldGram.bytes(size(X, 2), F, false);
    end
    tolerance = 1e-13;
    for s = 1:S
        folds = precomputedFolds(s, :);
        if ~all(arrayfun(@(c) isempty(c.Error), folds))
            continue
        end
        trainX = {folds.TrainX};
        testX = {folds.TestX};
        widths = cellfun(@(M) size(M, 2), [trainX, testX]);
        valid = all(widths == widths(1)) && ...
            all(cellfun(@(M) isa(M, 'double') && isreal(M) && all(isfinite(M), 'all'), [trainX, testX]));
        if ~valid
            continue
        end
        need = patworks.regression.internal.FoldGram.bytes(widths(1), F, false);
        if used + need > budgetBytes
            continue
        end
        used = used + need;
        trainY = cellfun(@(rows) y(rows, :), train, UniformOutput=false);
        testY = cellfun(@(rows) y(rows, :), test, UniformOutput=false);
        if ~isempty(maps{s}) && size(maps{s}, 2) == widths(1)
            [gram, check] = base.applyLinearFilter(maps{s}, trainX, trainY, tolerance);
            report(s).Error = check.Error;
            if check.Accepted
                grams{s} = gram;
                report(s).Method = "filter-transform";
                continue
            end
        end
        grams{s} = patworks.regression.internal.FoldGram.fromFolds( ...
            trainX, testX, trainY, testY, false);
        report(s).Method = "direct";
    end
end

function [maps, base] = filterTransformPlan(X, splits, precomputedFolds, budgetBytes)
    % Filter matrices D of the settings that take the Gram transform
    % (empty cells otherwise) and the unfiltered fold Gram matrices they
    % share; see the cost model in the main help.
    S = size(precomputedFolds, 1);
    F = numel(splits);
    maps = cell(S, 1);
    base = [];
    penalty = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty");
    [n, p] = size(X);
    trainCounts = arrayfun(@(s) numel(s.TrainIndices), splits);
    testCounts = arrayfun(@(s) numel(s.TestIndices), splits);
    direct = sum(trainCounts) * p^2;                  % per setting
    need = patworks.regression.internal.FoldGram.bytes(p, F, false);
    if ~isfield(precomputedFolds, 'Stages') || isinf(penalty) || ...
            (S + 1) * need > budgetBytes || ...
            ~isa(X, 'double') || ~isreal(X) || ~all(isfinite(X), 'all')
        return
    end
    cost = Inf(S, 1);
    for s = 1:S
        stages = precomputedFolds(s, 1).Stages;
        if ~iscell(stages) || ~isempty(precomputedFolds(s, 1).Error)
            continue
        end
        D = stageFilterMatrix(stages, p);
        if isempty(D)
            continue
        end
        if isequal(D, speye(p))
            cost(s) = 0;
        elseif penalty * nnz(D) > p^2
            D = full(D);                              % dense: two BLAS-3 products
            cost(s) = 2 * F * p^3;
        else
            cost(s) = penalty * 2 * F * p * nnz(D);
        end
        maps{s} = D;
    end
    complement = all(trainCounts + testCounts == n);
    if complement
        setup = (n + sum(testCounts)) * p^2;
    else
        setup = sum(trainCounts) * p^2;
    end
    chosen = cost < direct;
    if penalty == 0
        chosen = isfinite(cost);                      % forced: wherever it applies
    elseif sum(direct - cost(chosen)) <= setup
        chosen(:) = false;
    end
    maps(~chosen) = {[]};
    if any(chosen)
        base = patworks.regression.internal.FoldGram.fromSplits( ...
            X, {splits.TrainIndices}, {splits.TestIndices}, false);
    end
end

function D = stageFilterMatrix(stages, p)
    % Matrix of the full-spectrum stages intervalPrefix builds: the schema
    % and width guards pass the columns through unchanged (the fold's
    % training rows are checked against the transform afterwards), every
    % other stage must be a recognised linear filter.
    D = speye(p);
    for index = 1:numel(stages)
        stage = stages{index};
        if isa(stage, 'patworks.io.FeatureSchema') || ...
                isa(stage, 'patworks.modelSelection.internal.IntervalWidthGuard')
            continue
        end
        next = patworks.preprocessing.internal.linearFilterMatrix(stage, size(D, 2));
        if isempty(next) || size(next, 2) ~= p
            D = [];
            return
        end
        D = D * next;
    end
end
