function [value,details] = syx(yTrue,yPred,options)
    %syx - Residual standard deviation about the predicted-vs-reference line
    %   VALUE = patworks.metrics.syx(Y, YP) fits the straight line
    %   YP = a + b*Y by least squares and returns the standard deviation of the
    %   points about that line (Syx, ASTM E1655), in response units (rows =
    %   samples, columns = responses; a vector is one response). Use it to
    %   separate random error from a slope or offset error; use sep for the
    %   error about a slope of 1.
    %
    %   [VALUE, DETAILS] = syx(...) also returns DETAILS.PerOutput (Syx of each
    %   response), SampleCount, PositiveWeightCount and TotalWeight.
    %
    %   Options:
    %       SampleWeights   - one nonnegative weight per sample; the n - 2
    %                         correction then uses the effective sample size
    %                         (default: equal weights)
    %       VectorAsSamples - true (default): a vector is one response; false keeps
    %                         its shape, so a 1-by-q row is one sample of q responses
    %
    %   Notes:
    %       Divides by n - 2 (two fitted line parameters). Lower is better.
    %       Fewer than three samples or a constant Y give NaN. With several
    %       responses VALUE is the mean of the per-response values.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test = d.role("test");
    %       fprintf("Syx = %.3f\n", patworks.metrics.syx(test.Y, predict(model, test)));
    %
    %   See also sep, slope, rmse, regressionStatistics
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="syx",SampleWeights=options.SampleWeights, ...
        VectorAsSamples=options.VectorAsSamples);
end
