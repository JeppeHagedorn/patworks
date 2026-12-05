function [value,details] = r2(yTrue,yPred,options)
    %r2 - Calculate uniformly averaged coefficients of determination
    %   VALUE = r2(YTRUE,YPRED) averages response-specific R-squared values.
    %   A constant target returns 1 for perfect predictions and 0 otherwise.
    %   Fewer than two positive-weight samples returns NaN. Vector inputs
    %   represent a single response, regardless of orientation.
    %
    %   VALUE = r2(...,SampleWeights=W) weights sample rows and each target
    %   mean. Weights must be finite and nonnegative with a finite positive
    %   sum. Zero-weight rows do not contribute to the metric.
    %
    %   VALUE = r2(...,VectorAsSamples=false) retains matrix orientation,
    %   including a one-row batch with several responses. Such a batch
    %   returns NaN because each response has only one observation.
    %
    %   [VALUE,DETAILS] = r2(...) also returns per-response R-squared values.
    %
    %   See also mse, rmse, evaluate
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="r2",SampleWeights=options.SampleWeights, ...
        VectorAsSamples=options.VectorAsSamples);
end
