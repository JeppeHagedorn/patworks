function [value,details] = slope(yTrue,yPred,options)
    %slope - Slope of predicted against reference values
    %   VALUE = patworks.metrics.slope(Y, YP) fits YP = a + b*Y by ordinary
    %   least squares and returns b (rows = samples, columns = responses; a
    %   vector is one response). Use it to check that predictions follow the
    %   reference across the range: 1 is ideal, below 1 means the model
    %   compresses the range (typical of too few latent variables).
    %
    %   [VALUE, DETAILS] = slope(...) also returns DETAILS.PerOutput (slope of
    %   each response), SampleCount, PositiveWeightCount and TotalWeight.
    %
    %   Options:
    %       SampleWeights   - one nonnegative weight per sample, also used for the
    %                         means (default: equal weights)
    %       VectorAsSamples - true (default): a vector is one response; false keeps
    %                         its shape, so a 1-by-q row is one sample of q responses
    %
    %   Notes:
    %       Predictions are regressed on the reference (not the reverse). There
    %       is no "better" direction: the target is 1, so definition("slope")
    %       reports Direction "none" and searches cannot rank by it. Fewer than
    %       two samples or a constant Y give NaN.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test = d.role("test");
    %       fprintf("Slope = %.3f\n", patworks.metrics.slope(test.Y, predict(model, test)));
    %
    %   See also syx, sep, r2, regressionStatistics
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
