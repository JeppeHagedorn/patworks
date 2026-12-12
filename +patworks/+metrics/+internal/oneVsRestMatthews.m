function value = oneVsRestMatthews(tp, fn, fp, tn)
    %oneVsRestMatthews - Binary Matthews correlation of each class against the rest
    %   VALUE = oneVsRestMatthews(TP, FN, FP, TN) returns, element by element,
    %   (TP*TN - FP*FN) / sqrt((TP+FP)(TP+FN)(TN+FP)(TN+FN)) (Matthews 1975,
    %   Biochim. Biophys. Acta 405, 442-451), NaN where a factor of the
    %   denominator is zero (the class is never predicted, never assigned
    %   elsewhere, has no members or no non-members).
    tp = double(tp); fn = double(fn); fp = double(fp); tn = double(tn);
    numerator = tp .* tn - fp .* fn;
    denominator = sqrt(tp + fp) .* sqrt(tp + fn) .* sqrt(tn + fp) .* sqrt(tn + fn);
    % Clamp rounding beyond +-1 first: max and min would replace NaN.
    value = min(1, max(-1, numerator ./ denominator));
    value(~(denominator > 0)) = NaN;
end
