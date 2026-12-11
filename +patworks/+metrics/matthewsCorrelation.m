function [value,details] = matthewsCorrelation(yTrue,yPred,options)
    %matthewsCorrelation - Matthews correlation coefficient (MCC) of class predictions
    %   VALUE = patworks.metrics.matthewsCorrelation(TRUE, PREDICTED) returns
    %   the Matthews correlation coefficient between true and predicted
    %   classes: 1 for perfect predictions, 0 for predictions no better than
    %   chance, -1 for the inverse of the truth in the two-class case. Labels
    %   are vectors of numbers, logicals, strings, cell strings or
    %   categoricals, as in accuracy. Use it as one number that stays honest
    %   when classes are unequal in size and that uses all four cells of the
    %   confusion table (accuracy ignores the class sizes, balanced accuracy
    %   ignores precision).
    %
    %   [VALUE, DETAILS] = matthewsCorrelation(...) also returns
    %   DETAILS.ConfusionMatrix (true classes in rows, predicted in columns),
    %   ClassOrder, ClassRecall and ClassMCC (one per class: that class
    %   against all others, the binary MCC of its own 2-by-2 table).
    %
    %   Options:
    %       SampleWeights - one nonnegative weight per sample; the confusion
    %                       matrix then holds summed weights (default: equal weights)
    %       ClassOrder    - class labels in confusion-matrix order; must contain
    %                       every observed label (default: sorted union of labels)
    %
    %   Formula:
    %       Two classes (Matthews 1975, Biochim. Biophys. Acta 405, 442-451):
    %           MCC = (TP*TN - FP*FN) / sqrt((TP+FP)(TP+FN)(TN+FP)(TN+FN))
    %       K classes, Gorodkin's R_K (Gorodkin 2004, Comput. Biol. Chem. 28,
    %       367-374), from the confusion matrix C with c = trace(C), s the
    %       total, p_k the predicted and t_k the true count of class k:
    %           MCC = (c*s - sum p_k*t_k) / sqrt((s^2 - sum p_k^2)(s^2 - sum t_k^2))
    %       With two classes both formulas give the same number.
    %
    %   Notes:
    %       Higher is better. With more than two classes the lowest value is
    %       above -1. VALUE is NaN when the denominator is zero: all
    %       predictions fall in one class, or all true labels do. MCC is then
    %       0/0, a correlation with a constant, and is undefined; PATworks
    %       reports NaN rather than a number that looks like a result.
    %       scikit-learn's matthews_corrcoef returns 0 in that case; use
    %       accuracy or balancedAccuracy to describe such predictions. The
    %       same holds for a ClassMCC entry whose class is never predicted,
    %       always predicted, absent or the only class. As a Scoring metric
    %       ("mcc") a NaN score cannot be ranked: prefer the default pooled
    %       aggregation, since a small fold that predicts one class only has
    %       no MCC of its own.
    %
    %   Example:
    %       truth     = ["A" "A" "A" "A" "A" "A" "B" "B"];
    %       predicted = ["A" "A" "A" "A" "A" "A" "A" "B"];
    %       [mcc, d] = patworks.metrics.matthewsCorrelation(truth, predicted);
    %       fprintf("MCC %.3f (class A %.3f, class B %.3f)\n", mcc, d.ClassMCC);
    %
    %   See also accuracy, balancedAccuracy, classificationReport, evaluate,
    %       pairedClassifierComparison
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.ClassOrder = []
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="mcc",SampleWeights=options.SampleWeights, ...
        ClassOrder=options.ClassOrder);
    if nargout > 1
        counts = details.ConfusionMatrix;
        total = sum(counts(:));
        tp = diag(counts);
        fn = sum(counts,2) - tp;
        fp = sum(counts,1).' - tp;
        tn = total - tp - fn - fp;
        details.ClassMCC = patworks.metrics.internal.oneVsRestMatthews(tp,fn,fp,tn);
    end
end
