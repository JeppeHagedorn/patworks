function mask = scoreSupportMask(scores, threshold, topK, eligibleMask)
    %scoreSupportMask - Select features by strict threshold or descending TopK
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
    [~, order] = sort(scores(eligible), 'descend');
    mask = false(1, numel(scores));
    mask(eligible(order(1:topK))) = true;
end
