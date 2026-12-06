function [value,details] = sep(yTrue,yPred,options)
    %sep - Standard error of prediction (SEP), the bias-corrected error SD
    %   VALUE = patworks.metrics.sep(Y, YP) returns the standard deviation of
    %   the prediction errors YP - Y, that is the error that remains after the
    %   mean error (bias) is removed, in response units (rows = samples,
    %   columns = responses; a vector is one response). Use it with the bias
    %   to tell a constant offset from random error; RMSE² ≈ bias² + SEP².
    %
    %   [VALUE, DETAILS] = sep(...) also returns DETAILS.PerOutput (SEP of each
    %   response), SampleCount, PositiveWeightCount and TotalWeight.
    %
    %   Options:
    %       SampleWeights   - one nonnegative weight per sample; the n - 1
    %                         correction then uses the effective sample size
    %                         (default: equal weights)
    %       VectorAsSamples - true (default): a vector is one response; false keeps
    %                         its shape, so a 1-by-q row is one sample of q responses
    %
    %   Notes:
    %       Sample standard deviation (divides by n - 1), so RMSE² equals
    %       bias² + SEP² only approximately. Lower is better. Fewer than two
    %       samples give NaN. With several responses VALUE is the mean of the
    %       per-response values.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test = d.role("test");
    %       fprintf("SEP = %.3f\n", patworks.metrics.sep(test.Y, predict(model, test)));
    %
    %   See also rmse, syx, slope, regressionStatistics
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
