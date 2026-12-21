function [value, details] = evaluate(yTrue,yPred,options)
    %evaluate - Compute any built-in metric by name
    %   VALUE = patworks.metrics.evaluate(Y, YP, Metric=NAME) computes the named
    %   metric of predictions YP against the reference Y; without Metric it
    %   returns the RMSE. Names (any case): "rmse", "mse", "mae", "r2", "sep",
    %   "syx", "slope" for numeric responses (rows = samples, columns =
    %   responses) and "accuracy", "balancedAccuracy", "mcc" (Matthews
    %   correlation) for class labels. Use it
    %   when the metric is chosen at run time (it is what the Scoring option of
    %   crossValidate and the searches calls); otherwise call rmse, sep, ...
    %   directly.
    %
    %   [VALUE, DETAILS] = evaluate(...) also returns DETAILS with Metric,
    %   Direction ("minimize", "maximize" or "none"), PerOutput (one value per
    %   response), SampleCount, PositiveWeightCount and TotalWeight; for
    %   classification also ConfusionMatrix (true classes in rows),
    %   ClassOrder and ClassRecall.
    %
    %   MCC is NaN when it is undefined (all predictions, or all true labels,
    %   in one class): see matthewsCorrelation.
    %
    %   Options:
    %       Metric          - metric name (default "rmse")
    %       SampleWeights   - one nonnegative weight per sample (default: equal weights)
    %       ClassOrder      - class labels in the order of the confusion matrix;
    %                         classification only, must contain every label
    %                         (default: sorted union of the labels)
    %       VectorAsSamples - true (default): a numeric vector is one response; false
    %                         keeps its shape, so a 1-by-q row is one sample of q
    %                         responses (class labels are always one per sample)
    %
    %   Notes:
    %       Regression metrics are computed per response and then averaged with
    %       equal weight (RMSE is not the square root of a pooled MSE). Numeric
    %       inputs must be finite and of equal size. Sums of squares are formed
    %       after an exact power-of-two rescale and about a local origin, so
    %       results do not depend on the units (no overflow or underflow of
    %       the squares) or on a large common offset. definition(NAME) gives the
    %       direction without computing anything.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test = d.role("test");
    %       [value, details] = patworks.metrics.evaluate(test.Y, predict(model, test), Metric="sep");
    %       fprintf("%s = %.3f (%s)\n", details.Metric, value, details.Direction);
    %
    %   See also definition, rmse, accuracy, matthewsCorrelation, confusionMatrix
    arguments
        yTrue
        yPred
        options.Metric {mustBeTextScalar} = "rmse"
        options.SampleWeights = []
        options.ClassOrder = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    info = patworks.metrics.definition(options.Metric);
    if info.Task=="regression"
        if ~isempty(options.ClassOrder)
            error('patworks:metrics:ClassOrder', ...
                'ClassOrder is available only for classification metrics.');
        end
        [truth,prediction] = patworks.metrics.internal.regressionInputs( ...
            yTrue,yPred,options.VectorAsSamples);
        sampleCount = size(truth,1);
        if isempty(options.SampleWeights)
            posCount = sampleCount;
            totalWeight = sampleCount;
            weights = [];
        else
            [weights,totalWeight] = patworks.metrics.internal.weights( ...
                options.SampleWeights,sampleCount);
            active = weights>0;
            posCount = nnz(weights);
            truth = truth(active,:);
            prediction = prediction(active,:);
            weights = weights(active);
        end
        perOutput = patworks.metrics.internal.regressionMetric( ...
            info.Name,truth,prediction,weights);
        value = mean(perOutput);
        if nargout > 1
            details = struct('Metric',info.Name,'Direction',info.Direction, ...
                'PerOutput',perOutput,'SampleCount',sampleCount, ...
                'PositiveWeightCount',posCount,'TotalWeight',totalWeight);
        end
    else
        [counts,classes] = patworks.metrics.confusionMatrix( ...
            yTrue,yPred,SampleWeights=options.SampleWeights, ...
            ClassOrder=options.ClassOrder);
        sampleCount = numel(yTrue);
        [weights,totalWeight] = patworks.metrics.internal.weights( ...
            options.SampleWeights,sampleCount);
        support = sum(counts,2);
        recalls = diag(counts)./support;
        if info.Name=="accuracy"
            value = sum(diag(counts))/totalWeight;
        elseif info.Name=="mcc"
            value = patworks.metrics.internal.matthewsFromCounts(counts);
        else
            value = mean(recalls(support>0));
        end
        details = struct('Metric',info.Name,'Direction',info.Direction, ...
            'PerOutput',value,'SampleCount',sampleCount, ...
            'PositiveWeightCount',nnz(weights),'TotalWeight',totalWeight, ...
            'ConfusionMatrix',counts,'ClassOrder',classes, ...
            'ClassRecall',recalls);
    end
end
