function [Y, chosen, criteria] = searchSmoothingLambda(X, grid, criterion, pooled, smoothAt, weights)
    %searchSmoothingLambda - Choose a linear smoother's lambda by GCV or leave-one-out CV
    %   [Y, IDX, C] = searchSmoothingLambda(X, GRID, CRITERION, POOLED, SMOOTHAT, W)
    %   evaluates the smoother at every lambda in GRID. SMOOTHAT(LAMBDA, X)
    %   returns [Z, H]: the smoothed rows of X (n-by-p) and the diagonal of
    %   the hat matrix (1-by-p), which is the same for every row. W (1-by-p)
    %   weighs each variable in the criterion; variables with W = 0 do not
    %   count. CRITERION is
    %       "gcv" - generalized cross-validation, mean(W.*R.^2)/(1 - tr(H)/m)^2
    %       "cv"  - leave-one-out CV error, sqrt(mean(W.*(R./(1-H)).^2))
    %   with R = X - Z and m = nnz(W) (Craven and Wahba 1979; Eilers 2003).
    %   C(i,k) is the criterion of row i at GRID(k). With POOLED false every
    %   row gets its own minimum: IDX(i) is its grid index and Y the
    %   corresponding smoothed rows. With POOLED true the criteria are summed
    %   over rows, IDX is the single best index and Y is empty (the caller
    %   refits at GRID(IDX)). Ties go to the smaller lambda.
    %
    %   See also bandedSelectedInverse, patworks.preprocessing.WhittakerFilter
    arguments
        X double
        grid (1,:) double
        criterion (1,1) string
        pooled (1,1) logical
        smoothAt (1,1) function_handle
        weights (1,:) double
    end
    nRows = size(X, 1);
    nGrid = numel(grid);
    used = weights ~= 0;
    m = nnz(used);
    criteria = zeros(nRows, nGrid);
    best = inf(nRows, 1);
    chosen = ones(nRows, 1);
    Y = [];
    if ~pooled
        Y = X;
    end
    for k = 1:nGrid
        [Z, h] = smoothAt(grid(k), X);
        R = X - Z;
        if criterion == "gcv"
            denominator = (1 - sum(h(used)) / m)^2;
            value = ((R(:, used).^2) * weights(used).') / m;
            if denominator <= eps
                value(:) = Inf;
            else
                value = value / denominator;
            end
        else
            leverage = h(used);
            scaled = R(:, used) ./ (1 - leverage);
            value = sqrt(((scaled.^2) * weights(used).') / m);
            if any(leverage >= 1 - eps)
                value(:) = Inf;
            end
        end
        value(isnan(value)) = Inf;
        criteria(:, k) = value;
        if ~pooled
            better = value < best;
            if any(better)
                Y(better, :) = Z(better, :);
                best(better) = value(better);
                chosen(better) = k;
            end
        end
    end
    if pooled
        [~, chosen] = min(sum(criteria, 1));
    end
end
