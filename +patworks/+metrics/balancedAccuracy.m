function [value,details] = balancedAccuracy(yTrue,yPred,options)
    %balancedAccuracy - Average recalls of represented true classes
    %   VALUE = balancedAccuracy(YTRUE,YPRED) uniformly averages per-class
    %   recall across classes present in true labels. Numeric/logical,
    %   string, cell-string and categorical label vectors are supported.
    %
    %   VALUE = balancedAccuracy(...,SampleWeights=W,ClassOrder=C) weights
    %   samples within each class and sets the confusion-matrix order.
    %   Classes without positive weighted true support are excluded from
    %   the mean, including extra supplied classes and predicted-only ones.
    %   Weights must be nonnegative with a finite positive sum. Every true
    %   and predicted label must belong to a supplied ClassOrder.
    %
    %   [VALUE,DETAILS] = balancedAccuracy(...) also returns class labels,
    %   recalls and weighted confusion counts. Unsupported recalls are NaN.
    %
    %   See also accuracy, confusionMatrix, evaluate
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
