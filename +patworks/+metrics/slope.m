function [value,details] = slope(yTrue,yPred,options)
    %SLOPE - Average response-specific OLS slopes of predicted versus observed
    %   VALUE = SLOPE(YTRUE,YPRED) calculates the ordinary least-squares
    %   slope of YPRED regressed on YTRUE for each response column and
    %   uniformly averages those values. Fewer than two positive-weight
    %   samples or a constant reference returns NaN. Vectors represent one
    %   response.
    %
    %   VALUE = SLOPE(...,SampleWeights=W) weights sample rows and means.
    %   Weights must be finite and nonnegative with a finite positive sum.
    %
    %   VALUE = SLOPE(...,VectorAsSamples=false) retains matrix orientation,
    %   including a one-row batch with several responses.
    %
    %   [VALUE,DETAILS] = SLOPE(...) also returns per-response slopes.
    %
    %   See also sep, syx, rmse, evaluate, regressionStatistics
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="slope",SampleWeights=options.SampleWeights, ...
        VectorAsSamples=options.VectorAsSamples);
end
