function [counts, classes] = confusionMatrix(yTrue,yPred,options)
    %confusionMatrix - Count predicted classes against true classes
    %   COUNTS = patworks.metrics.confusionMatrix(TRUE, PREDICTED) returns a
    %   square matrix: COUNTS(i,j) is the number of samples of true class i
    %   predicted as class j, so correct assignments are on the diagonal.
    %   Labels are vectors of numbers, logicals, strings, cell strings or
    %   categoricals; text types are compared as exact strings, numeric labels
    %   must have the same numeric class. Use it to see which classes are
    %   confused; patworks.plot.confusion draws it for a fitted classifier.
    %
    %   [COUNTS, CLASSES] = confusionMatrix(...) also returns the class labels
    %   of the rows and columns (sorted union of all labels; text as string).
    %
    %   Options:
    %       SampleWeights - one nonnegative weight per sample; COUNTS then holds
    %                       summed weights (default: counts)
    %       ClassOrder    - class labels in the order wanted; must contain every
    %                       observed label, extra classes get zero rows and columns
    %                       (default: sorted union of labels)
    %
    %   Example:
    %       truth     = ["A" "A" "A" "A" "B" "B" "C" "C"];
    %       predicted = ["A" "A" "A" "B" "B" "B" "C" "A"];
    %       [counts, classes] = patworks.metrics.confusionMatrix(truth, predicted);
    %       names = cellstr(classes);
    %       disp(array2table(counts, RowNames=names, VariableNames=names))
    %
    %   See also accuracy, balancedAccuracy, evaluate, patworks.plot.confusion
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
