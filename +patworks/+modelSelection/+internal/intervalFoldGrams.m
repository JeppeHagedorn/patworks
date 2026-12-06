function grams = intervalFoldGrams(X, y, splits, precomputedFolds, budgetBytes)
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

    if nargin < 5
        budgetBytes = 512 * 2^20;
    end
    F = numel(splits);
    train = {splits.TrainIndices};
    test = {splits.TestIndices};
    if isempty(precomputedFolds)
        grams = {[]};
        p = size(X, 2);
        if patworks.regression.internal.FoldGram.bytes(p, F, false) > budgetBytes
            return
        end
        gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
        grams = {gram.setResponse(y)};
        return
    end

    S = size(precomputedFolds, 1);
    grams = cell(S, 1);
    used = 0;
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
        grams{s} = patworks.regression.internal.FoldGram.fromFolds( ...
            trainX, testX, trainY, testY, false);
    end
end
