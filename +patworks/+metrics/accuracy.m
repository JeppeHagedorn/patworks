function [value,details] = accuracy(yTrue,yPred,options)
    %ACCURACY - Calculate the fraction of correctly predicted class labels
    %   VALUE = ACCURACY(YTRUE,YPRED) compares numeric/logical, string,
    %   cell-string or categorical label vectors. Text families can be
    %   mixed; numeric truth/predictions must share the same numeric class.
    %
    %   VALUE = ACCURACY(...,SampleWeights=W,ClassOrder=C) weights samples
    %   and validates an explicit unique class order containing all labels.
    %   Weights must be nonnegative with a finite positive sum.
    %
    %   [VALUE,DETAILS] = ACCURACY(...) also returns confusion counts and
    %   class labels, with true classes in rows and predictions in columns.
    %
    %   See also balancedAccuracy, confusionMatrix, evaluate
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
