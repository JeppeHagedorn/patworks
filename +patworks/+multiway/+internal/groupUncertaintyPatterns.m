function patterns = groupUncertaintyPatterns(S)
    %groupUncertaintyPatterns - Group rows that share a relative uncertainty pattern
    %   P = groupUncertaintyPatterns(S) groups the rows of the positive
    %   standard-deviation matrix S by their scale-free pattern
    %   S(i,:)/(sqrt(max(S(i,:)))*sqrt(min(S(i,:)))). Rows with identical
    %   normalized patterns (e.g. repeated or proportional uncertainties)
    %   share one weighted least-squares factorization. P has fields
    %     Weights - G-by-p inverse normalized standard deviations
    %     Members - G-by-1 cell of ascending row indices
    %     Count   - number of distinct patterns G
    %   The normalization keeps each weight within [1/sqrt(r), sqrt(r)] for
    %   the row ratio r = max/min, so weights stay representable where the
    %   squared inverse variances would overflow or underflow.
    %
    %   See also solveWeightedRows, fitWeightedPCA
    %   (Wentzell et al. 1997, J. Chemometrics 11, 339-366)
    reference = sqrt(max(S, [], 2)) .* sqrt(min(S, [], 2));
    normalized = S ./ reference;
    [keys, ~, index] = unique(normalized, 'rows', 'stable');
    weights = 1 ./ keys;
    if any(~isfinite(weights), 'all') || any(weights == 0, 'all')
        error('patworks:multiway:MLPCARange', ...
            'The uncertainty ratios are not representable in double precision.');
    end
    count = size(keys, 1);
    [~, order] = sort(index(:));
    sizes = accumarray(index(:), 1, [count, 1]);
    members = mat2cell(order, sizes, 1);
    patterns = struct('Weights', weights, 'Members', {members}, 'Count', count);
end
