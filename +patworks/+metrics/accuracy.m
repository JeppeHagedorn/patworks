function [value,details] = accuracy(yTrue,yPred,options)
    %accuracy - Fraction of samples assigned to the correct class
    %   VALUE = patworks.metrics.accuracy(TRUE, PREDICTED) returns the share of
    %   samples whose predicted class equals the true class (0 to 1). Labels
    %   are vectors of numbers, logicals, strings, cell strings or categoricals;
    %   text types may be mixed, numeric labels must have the same numeric
    %   class. Use it when classes are about equally frequent; use
    %   balancedAccuracy when they are not.
    %
    %   [VALUE, DETAILS] = accuracy(...) also returns DETAILS.ConfusionMatrix
    %   (true classes in rows, predicted in columns), ClassOrder and
    %   ClassRecall.
    %
    %   Options:
    %       SampleWeights - one nonnegative weight per sample (default: equal weights)
    %       ClassOrder    - class labels in confusion-matrix order; must contain
    %                       every observed label (default: sorted union of labels)
    %
    %   Notes:
    %       Higher is better. With a rare class, predicting the common class
    %       everywhere still scores high; balancedAccuracy does not.
    %
    %   Example:
    %       truth     = ["A" "A" "A" "A" "B" "B" "C" "C"];
    %       predicted = ["A" "A" "A" "B" "B" "B" "C" "A"];
    %       fprintf("Accuracy = %.2f\n", patworks.metrics.accuracy(truth, predicted));
    %
    %   See also balancedAccuracy, confusionMatrix, evaluate, patworks.plot.confusion
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.ClassOrder = []
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="accuracy",SampleWeights=options.SampleWeights, ...
        ClassOrder=options.ClassOrder);
end
