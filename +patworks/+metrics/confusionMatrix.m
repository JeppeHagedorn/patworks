function [counts, classes] = confusionMatrix(yTrue,yPred,options)
    %confusionMatrix - Count predicted classes against true classes
    %   COUNTS = confusionMatrix(YTRUE,YPRED) counts samples with true
    %   classes in rows and predicted classes in columns. Inputs are label
    %   vectors: numeric/logical, strings, cell strings or categorical.
    %   Numeric truth and predictions must have the same numeric class.
    %   Text families can be mixed and are compared as exact strings.
    %
    %   [COUNTS,CLASSES] = confusionMatrix(...) also returns sorted labels
    %   from the union of true/predicted labels. Text labels return strings.
    %
    %   [...] = confusionMatrix(...,SampleWeights=W,ClassOrder=C) sums
    %   nonnegative row weights in the supplied unique class order. Weights
    %   must have a finite positive sum. Every observed label must occur
    %   in C; extra classes are allowed and receive zero counts as needed.
    %
    %   See also accuracy, balancedAccuracy, evaluate
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.ClassOrder = []
    end
    [truth,prediction,classes] = patworks.metrics.internal.labelInputs( ...
        yTrue,yPred,options.ClassOrder);
    weights = patworks.metrics.internal.weights(options.SampleWeights,numel(truth));
    [~,truthIndex] = ismember(truth,classes);
    [~,predictionIndex] = ismember(prediction,classes);
    counts = accumarray([truthIndex predictionIndex],weights, ...
        [numel(classes) numel(classes)],@sum,0);
end
