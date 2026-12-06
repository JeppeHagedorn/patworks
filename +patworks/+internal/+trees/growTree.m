function tree = growTree(codes, y, cuts, settings, stream)
    %growTree - Grow one CART tree on binned predictors (native core)
    %   TREE = growTree(CODES,Y,CUTS,SETTINGS,STREAM) grows a binary tree
    %   breadth-first (Breiman et al. 1984) on the n-by-p bin codes of
    %   binPredictors. Y is an n-by-1 response (regression) or class code
    %   1..K (classification). SETTINGS fields:
    %       Criterion             - "mse", "gini" or "entropy"
    %       NumClasses            - K (1 for regression)
    %       MinLeafSize           - fewest rows in a child
    %       MaxDepth              - deepest node (root depth 0)
    %       MaxNumSplits          - most splits in the tree
    %       NumPredictorsToSample - variables tried at each node (mtry);
    %                               drawn without replacement from STREAM
    %                               when below p
    %   Split search is vectorised over all tried variables at once: one
    %   accumarray builds the bins-by-variables histogram of counts and
    %   response sums (class counts), cumulative sums give every left child,
    %   and the best gain wins (first in variable then bin order on ties).
    %   Cost per node O(rows*mtry + bins*mtry). A split must decrease the
    %   impurity by more than 1e-12 of the node's (and 1e-10 of a count).
    %
    %   TREE has one row per node: Variable (0 for a leaf), Threshold (go
    %   left when x <= Threshold), Left, Right, Value (leaf mean, or K class
    %   proportions), NumSamples, Gain (impurity decrease of the split:
    %   squared-error reduction, or rows times Gini/entropy reduction) and
    %   Depth.
    %
    %   See also patworks.internal.trees.predictTree, binPredictors
    [n, p] = size(codes);
    numBins = size(cuts, 1) + 1;
    classes = settings.NumClasses;
    classification = settings.Criterion ~= "mse";
    mtry = min(p, settings.NumPredictorsToSample);
    capacity = max(1, 2 * n - 1);
    variable = zeros(capacity, 1);
    threshold = zeros(capacity, 1);
    left = zeros(capacity, 1);
    right = zeros(capacity, 1);
    value = zeros(capacity, classes);
    counts = zeros(capacity, 1);
    gains = zeros(capacity, 1);
    depth = zeros(capacity, 1);
    members = cell(capacity, 1);
    members{1} = (1:n).';
    next = 2;
    splits = 0;
    node = 0;
    while node < next - 1
        node = node + 1;
        rows = members{node};
        members{node} = [];
        target = y(rows);
        count = numel(rows);
        counts(node) = count;
        if classification
            tally = accumarray(target, 1, [classes, 1]).';
            value(node, :) = tally / count;
            pure = max(tally) == count;
        else
            value(node) = sum(target) / count;
            pure = all(target == target(1));
        end
        if pure || splits >= settings.MaxNumSplits || depth(node) >= settings.MaxDepth || ...
                count < 2 * settings.MinLeafSize
            continue
        end
        if mtry < p
            tried = randperm(stream, p, mtry);
        else
            tried = 1:p;
        end
        block = double(codes(rows, tried)) + (0:numel(tried) - 1) * numBins;
        if classification
            [gain, bin, column] = classSplit(block(:), target, count, numBins, numel(tried), ...
                classes, settings);
        else
            [gain, bin, column] = regressionSplit(block(:), target, count, numBins, ...
                numel(tried), settings.MinLeafSize);
        end
        if isempty(gain)
            continue
        end
        chosen = tried(column);
        goLeft = codes(rows, chosen) <= bin;
        splits = splits + 1;
        variable(node) = chosen;
        threshold(node) = cuts(bin, chosen);
        gains(node) = gain;
        left(node) = next;
        right(node) = next + 1;
        members{next} = rows(goLeft);
        members{next + 1} = rows(~goLeft);
        depth([next, next + 1]) = depth(node) + 1;
        next = next + 2;
    end
    used = 1:next - 1;
    tree = struct('Variable', variable(used), 'Threshold', threshold(used), ...
        'Left', left(used), 'Right', right(used), 'Value', value(used, :), ...
        'NumSamples', counts(used), 'Gain', gains(used), 'Depth', depth(used));
end

function [gain, bin, column] = regressionSplit(index, target, count, numBins, tried, minLeaf)
    % Squared-error reduction of the split "code <= b": with the node mean
    % removed, SSE decrease = SL^2 * n / (nL * nR) (no cancellation).
    centred = target - sum(target) / count;
    total = sum(centred.^2);
    cells = numBins * tried;
    occupancy = reshape(accumarray(index, 1, [cells, 1]), numBins, tried);
    sums = reshape(accumarray(index, repmat(centred, tried, 1), [cells, 1]), numBins, tried);
    nLeft = cumsum(occupancy(1:end-1, :), 1);
    sLeft = cumsum(sums(1:end-1, :), 1);
    nRight = count - nLeft;
    reduction = sLeft.^2 .* count ./ (nLeft .* nRight);
    valid = occupancy(1:end-1, :) > 0 & nLeft >= minLeaf & nRight >= minLeaf;
    reduction(~valid) = -Inf;
    [best, position] = max(reduction(:));
    if isempty(best) || ~(best > 1e-12 * total)
        gain = [];
        bin = [];
        column = [];
        return
    end
    gain = best;
    [bin, column] = ind2sub(size(reduction), position);
end

function [gain, bin, column] = classSplit(index, target, count, numBins, tried, classes, settings)
    % Count-weighted Gini or entropy decrease of the split "code <= b".
    cells = numBins * tried;
    classIndex = index + (repmat(target, tried, 1) - 1) * cells;
    classCounts = reshape(accumarray(classIndex, 1, [cells * classes, 1]), numBins, tried, classes);
    occupancy = sum(classCounts(1:end-1, :, :), 3);
    cLeft = cumsum(classCounts(1:end-1, :, :), 1);
    totals = sum(classCounts(:, 1, :), 1);
    cRight = totals - cLeft;
    nLeft = sum(cLeft, 3);
    nRight = count - nLeft;
    if settings.Criterion == "gini"
        % n*Gini = n - sum(c.^2)/n
        parent = sum(totals.^2) / count;
        reduction = sum(cLeft.^2, 3) ./ nLeft + sum(cRight.^2, 3) ./ nRight - parent;
    else
        % n*Entropy = n*log(n) - sum(c.*log(c))
        parent = xlogx(count) - sum(xlogx(totals));
        reduction = parent - (xlogx(nLeft) - sum(xlogx(cLeft), 3)) - ...
            (xlogx(nRight) - sum(xlogx(cRight), 3));
    end
    valid = occupancy > 0 & nLeft >= settings.MinLeafSize & nRight >= settings.MinLeafSize;
    reduction(~valid) = -Inf;
    [best, position] = max(reduction(:));
    if isempty(best) || ~(best > 1e-10 * count)
        gain = [];
        bin = [];
        column = [];
        return
    end
    gain = best;
    [bin, column] = ind2sub(size(reduction), position);
end

function value = xlogx(c)
    value = c .* log(max(c, 1));
end
