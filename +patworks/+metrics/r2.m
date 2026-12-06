function [value,details] = r2(yTrue,yPred,options)
    %r2 - Coefficient of determination (R²) of predictions
    %   VALUE = patworks.metrics.r2(Y, YP) returns 1 - SSE/SST, where SSE is
    %   the sum of squared prediction errors and SST the sum of squares of Y
    %   about its mean (rows = samples, columns = responses; a vector is one
    %   response). Use it to report the share of response variation explained;
    %   use rmse for the error in response units.
    %
    %   [VALUE, DETAILS] = r2(...) also returns DETAILS.PerOutput (R² of each
    %   response), SampleCount, PositiveWeightCount and TotalWeight.
    %
    %   Options:
    %       SampleWeights   - one nonnegative weight per sample, also used for the
    %                         mean of Y (default: equal weights)
    %       VectorAsSamples - true (default): a vector is one response; false keeps
    %                         its shape (a 1-by-q batch then gives NaN)
    %
    %   Notes:
    %       Higher is better; it is negative when predictions are worse than the
    %       mean of Y. This is not the squared correlation: a biased prediction
    %       lowers R². A constant Y gives 1 for perfect predictions and 0
    %       otherwise; fewer than two samples give NaN. With several responses
    %       VALUE is the mean of the per-response values.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test = d.role("test");
    %       fprintf("R2 (test) = %.3f\n", patworks.metrics.r2(test.Y, predict(model, test)));
    %
    %   See also rmse, slope, regressionStatistics, evaluate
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
