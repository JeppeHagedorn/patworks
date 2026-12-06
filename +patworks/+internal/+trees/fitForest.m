function [forest, execution] = fitForest(X, codes, y, cuts, settings, options)
    %fitForest - Grow a seeded random forest, tree by tree (Breiman 2001)
    %   [FOREST,PLAN] = fitForest(X,CODES,Y,CUTS,SETTINGS,OPTIONS) grows
    %   OPTIONS.NumTrees trees with growTree. Tree t draws everything it
    %   needs (bootstrap rows, the variables tried at each node, the
    %   permutations for importance) from its own mrg32k3a substream t of
    %   OPTIONS.Seed, so the forest does not depend on OPTIONS.NJobs or on
    %   the global random stream. OPTIONS fields: NumTrees, Seed, NJobs,
    %   Bootstrap (true: n rows drawn with replacement; false: all rows),
    %   PermutationImportance (true: for every variable the tree splits
    %   on, the increase of the tree's out-of-bag loss when that variable
    %   is permuted among the out-of-bag rows; variables it does not use
    %   cannot change its predictions and score 0).
    %
    %   FOREST is a NumTrees-by-1 struct array with fields Tree, InBag
    %   (n-by-1 uint16 bootstrap counts), OOBValues (n-by-K tree values on
    %   every row, NaN in bag), Permutation (1-by-p loss increases) and
    %   HasOOB (true when the tree has out-of-bag rows).
    %
    %   See also patworks.internal.trees.growTree, patworks.internal.mcStreams
    n = size(codes, 1);
    count = options.NumTrees;
    execution = patworks.internal.parallelPlan(count, NJobs=options.NJobs, ...
        WorkEstimate=count * numel(codes) * max(1, log2(n)), TaskName="random forest trees");
    results = patworks.internal.executeTasks( ...
        @(t) oneTree(t, X, codes, y, cuts, settings, options), execution);
    forest = vertcat(results{:});
end

function result = oneTree(t, X, codes, y, cuts, settings, options)
    n = size(codes, 1);
    p = size(codes, 2);
    stream = patworks.internal.mcStreams(options.Seed, t);
    if options.Bootstrap
        rows = randi(stream, n, n, 1);
    else
        rows = (1:n).';
    end
    tree = patworks.internal.trees.growTree(codes(rows, :), y(rows), cuts, settings, stream);
    inBag = accumarray(rows, 1, [n, 1]);
    outOfBag = find(inBag == 0);
    values = NaN(n, settings.NumClasses);
    if ~isempty(outOfBag)
        values(outOfBag, :) = patworks.internal.trees.predictTree(tree, X(outOfBag, :));
    end
    permutation = zeros(1, p);
    if options.PermutationImportance && numel(outOfBag) > 1
        Xoob = X(outOfBag, :);
        target = y(outOfBag);
        baseline = treeLoss(values(outOfBag, :), target, settings);
        for j = unique(tree.Variable(tree.Variable > 0)).'
            shuffled = Xoob;
            shuffled(:, j) = Xoob(randperm(stream, numel(outOfBag)), j);
            permuted = patworks.internal.trees.predictTree(tree, shuffled);
            permutation(j) = treeLoss(permuted, target, settings) - baseline;
        end
    end
    result = struct('Tree', tree, 'InBag', uint16(min(inBag, double(intmax('uint16')))), ...
        'OOBValues', values, 'Permutation', permutation, 'HasOOB', ~isempty(outOfBag));
end

function loss = treeLoss(values, target, settings)
    % Mean squared error, or misclassification rate of the leaf majority.
    if settings.Criterion == "mse"
        loss = mean((values - target).^2);
    else
        [~, predicted] = max(values, [], 2);
        loss = mean(predicted ~= target);
    end
end
