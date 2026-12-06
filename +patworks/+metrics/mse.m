function [value,details] = mse(yTrue,yPred,options)
    %mse - Mean squared error of predictions
    %   VALUE = patworks.metrics.mse(Y, YP) returns the mean of the squared
    %   differences between the predictions YP and the reference values Y, in
    %   squared response units (rows = samples, columns = responses; a vector
    %   is one response). Use it when you need squared errors, for example to
    %   add variances; report rmse otherwise, which is in response units.
    %
    %   [VALUE, DETAILS] = mse(...) also returns DETAILS.PerOutput (the MSE of
    %   each response), SampleCount, PositiveWeightCount and TotalWeight.
    %
    %   Options:
    %       SampleWeights   - one nonnegative weight per sample (default: equal weights)
    %       VectorAsSamples - true (default): a vector is one response; false keeps
    %                         its shape, so a 1-by-q row is one sample of q responses
    %
    %   Notes:
    %       Divides by n. Lower is better. NaN or Inf is an error. With several
    %       responses VALUE is the mean of the per-response values.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test = d.role("test");
    %       fprintf("MSEP = %.4f\n", patworks.metrics.mse(test.Y, predict(model, test)));
    %
    %   See also rmse, mae, evaluate
    arguments
        yTrue
        yPred
        options.SampleWeights = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred, ...
        Metric="mse",SampleWeights=options.SampleWeights, ...
        VectorAsSamples=options.VectorAsSamples);
end
