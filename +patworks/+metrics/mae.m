function [value,details] = mae(yTrue,yPred,options)
    %mae - Mean absolute error of predictions
    %   VALUE = patworks.metrics.mae(Y, YP) returns the mean absolute
    %   difference between the predictions YP and the reference values Y, in
    %   response units (rows = samples, columns = responses; a vector is one
    %   response). Use it when a few large errors should not dominate; use
    %   rmse for the usual chemometric error.
    %
    %   [VALUE, DETAILS] = mae(...) also returns DETAILS.PerOutput (the MAE of
    %   each response), SampleCount, PositiveWeightCount and TotalWeight.
    %
    %   Options:
    %       SampleWeights   - one nonnegative weight per sample (default: equal weights)
    %       VectorAsSamples - true (default): a vector is one response; false keeps
    %                         its shape, so a 1-by-q row is one sample of q responses
    %
    %   Notes:
    %       Lower is better. NaN or Inf is an error. With several responses
    %       VALUE is the mean of the per-response values.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test = d.role("test");
    %       fprintf("MAE = %.3f\n", patworks.metrics.mae(test.Y, predict(model, test)));
    %
    %   See also rmse, mse, evaluate
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="mae",SampleWeights=options.SampleWeights, ...
        VectorAsSamples=options.VectorAsSamples);
end
