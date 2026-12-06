function mask = scoreSupportMask(scores, threshold, topK, eligibleMask)
    %scoreSupportMask - Select features by strict threshold or descending TopK (ties keep column order)
    if nargin < 4
        eligibleMask = ~isnan(scores);
    end
    if isempty(topK)
        mask = eligibleMask & (scores > threshold);
        return
    end
    eligible = find(eligibleMask);
    if numel(eligible) < topK
        error('patworks:featureSelection:InvalidTopK', ...
            'TopK exceeds the number of eligible variables with defined scores.');
    end
    % Rank by descending score; scores within a few rounding units of each
    % other are ties and keep column order, so identical columns cannot be
    % reordered by last-bit arithmetic differences.
    values = reshape(scores(eligible), [], 1);
    % Scores that differ only by rounding are ties, and ties keep column
    % order. Sort descending, start a new tie group wherever the gap to the
    % previous score exceeds the tolerance, then order by (group, column).
    % (Rounding to a grid instead can split two equal scores across a
    % grid edge.)
    finite = abs(values(isfinite(values)));
    tolerance = 1e-10 * max([finite; 0]);
    [sorted, byValue] = sort(values, 'descend');
    gap = -diff(sorted);
    gap(isnan(gap)) = 0;                         % Inf - Inf: equal infinities tie
    group = cumsum([1; gap > tolerance]);
    order = sortrows([group, byValue]);
    order = order(:, 2);
    mask = false(1, numel(scores));
    mask(eligible(order(1:topK))) = true;
end
