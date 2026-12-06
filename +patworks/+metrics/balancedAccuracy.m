function [value,details] = balancedAccuracy(yTrue,yPred,options)
    %balancedAccuracy - Mean of the per-class recall (fair to rare classes)
    %   VALUE = patworks.metrics.balancedAccuracy(TRUE, PREDICTED) computes, for
    %   every class present in TRUE, the fraction of its samples that were
    %   predicted correctly (recall), and returns the plain mean over classes
    %   (0 to 1). Labels are vectors of numbers, logicals, strings, cell
    %   strings or categoricals. Use it when class sizes differ; accuracy
    %   rewards always predicting the largest class.
    %
    %   [VALUE, DETAILS] = balancedAccuracy(...) also returns
    %   DETAILS.ClassRecall (NaN for classes with no true samples),
    %   ConfusionMatrix (true classes in rows) and ClassOrder.
    %
    %   Options:
    %       SampleWeights - one nonnegative weight per sample; weights count within
    %                       each class (default: equal weights)
    %       ClassOrder    - class labels in confusion-matrix order; must contain
    %                       every observed label (default: sorted union of labels)
    %
    %   Notes:
    %       Higher is better; chance level is 1 / number of classes. Classes
    %       that never occur in TRUE (only predicted, or extra in ClassOrder) are
    %       left out of the mean.
    %
    %   Example:
    %       truth     = ["A" "A" "A" "A" "A" "A" "B" "B"];
    %       predicted = ["A" "A" "A" "A" "A" "A" "A" "B"];
    %       plain = patworks.metrics.accuracy(truth, predicted);
    %       balanced = patworks.metrics.balancedAccuracy(truth, predicted);
    %       fprintf("Accuracy %.2f, balanced accuracy %.2f\n", plain, balanced);
    %
    %   See also accuracy, confusionMatrix, evaluate,
    %       patworks.modelSelection.plsdaPathSearch
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.ClassOrder = []
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="balancedAccuracy",SampleWeights=options.SampleWeights, ...
        ClassOrder=options.ClassOrder);
end
