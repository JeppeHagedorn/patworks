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
        error('patworks:selection:InvalidTopK', ...
            'TopK exceeds the number of eligible variables with defined scores.');
    end
    % Rank by descending score; scores within a few rounding units of each
    % other are ties and keep column order, so identical columns cannot be
    % reordered by last-bit arithmetic differences.
    values = scores(eligible);
    finite = abs(values(isfinite(values)));
    tolerance = 64 * eps(max([finite(:); 0]));
    if tolerance > 0
        keys = round(values / tolerance);
        keys(~isfinite(values)) = values(~isfinite(values));
    else
        keys = values;
    end
    [~, order] = sortrows([-keys(:), (1:numel(values)).']);
    mask = false(1, numel(scores));
    mask(eligible(order(1:topK))) = true;
end
