function value = matthewsFromCounts(counts)
    %matthewsFromCounts - Gorodkin's R_K from a square confusion matrix
    %   VALUE = matthewsFromCounts(C) returns the Matthews correlation
    %   coefficient of the K-by-K confusion matrix C (true classes in rows,
    %   predicted in columns; counts or summed weights), generalised to K
    %   classes by Gorodkin (2004, Comput. Biol. Chem. 28, 367-374):
    %
    %       R_K = (c*s - sum_k p_k*t_k) / sqrt((s^2 - sum_k p_k^2)*(s^2 - sum_k t_k^2))
    %
    %   with c = trace(C), s = sum(C(:)), p_k the predicted (column) totals
    %   and t_k the true (row) totals. For K = 2 it equals the binary
    %   (TP*TN - FP*FN)/sqrt((TP+FP)(TP+FN)(TN+FP)(TN+FN)). VALUE is NaN when
    %   the denominator is zero (all predictions, or all true labels, in one
    %   class).
    predicted = sum(counts, 1);
    truth = sum(counts, 2).';
    total = sum(truth);
    % s^2 - sum p_k^2 = sum_k p_k (s_p - p_k), with s_p summed from the same
    % totals, is exactly 0 when only one class is predicted.
    spreadPredicted = sum(predicted .* (sum(predicted) - predicted));
    spreadTruth = sum(truth .* (sum(truth) - truth));
    numerator = trace(counts) * total - sum(predicted .* truth);
    if ~(spreadPredicted > 0 && spreadTruth > 0)
        value = NaN;
        return
    end
    value = numerator / (sqrt(spreadPredicted) * sqrt(spreadTruth));
    value = min(1, max(-1, value));
end
