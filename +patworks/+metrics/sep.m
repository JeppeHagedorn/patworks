function [value,details] = sep(yTrue,yPred,options)
    %SEP - Average response-specific bias-corrected standard errors of prediction
    %   VALUE = SEP(YTRUE,YPRED) calculates each response's bias-corrected
    %   standard error of prediction (ddof = 1) and uniformly averages those
    %   values. Fewer than two positive-weight samples returns NaN. Vectors
    %   represent one response.
    %
    %   VALUE = SEP(...,SampleWeights=W) weights sample rows using
    %   scale-invariant effective-sample Bessel correction. Weights must be
    %   finite and nonnegative with a finite positive sum.
    %
    %   VALUE = SEP(...,VectorAsSamples=false) retains matrix orientation,
    %   including a one-row batch with several responses.
    %
    %   [VALUE,DETAILS] = SEP(...) also returns per-response SEP values.
    %
    %   See also rmse, syx, slope, evaluate, regressionStatistics
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="sep",SampleWeights=options.SampleWeights, ...
        VectorAsSamples=options.VectorAsSamples);
end
