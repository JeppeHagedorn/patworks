function [value,details] = rmse(yTrue,yPred,options)
    %rmse - Root mean squared error of predictions
    %   VALUE = patworks.metrics.rmse(Y, YP) returns the root mean squared
    %   difference between the predictions YP and the reference values Y, in
    %   response units (rows = samples, columns = responses; a vector is one
    %   response). Use it for RMSEC, RMSECV and RMSEP; use sep when the bias
    %   should be taken out first, and regressionStatistics for every
    %   statistic at once.
    %
    %   [VALUE, DETAILS] = rmse(...) also returns DETAILS.PerOutput (the RMSE
    %   of each response), SampleCount, PositiveWeightCount and TotalWeight.
    %
    %   Options:
    %       SampleWeights   - one nonnegative weight per sample (default: equal weights)
    %       VectorAsSamples - true (default): a vector is one response; false keeps
    %                         its shape, so a 1-by-q row is one sample of q responses
    %
    %   Notes:
    %       Divides by n, not n - 1. Lower is better. NaN or Inf is an error.
    %       With several responses VALUE is the mean of the per-response RMSEs,
    %       not the square root of the pooled MSE.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test = d.role("test");
    %       fprintf("RMSEP = %.3f\n", patworks.metrics.rmse(test.Y, predict(model, test)));
    %
    %   See also sep, mae, r2, regressionStatistics, evaluate
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="rmse",SampleWeights=options.SampleWeights, ...
        VectorAsSamples=options.VectorAsSamples);
end
