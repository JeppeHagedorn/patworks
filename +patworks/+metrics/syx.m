function [value,details] = syx(yTrue,yPred,options)
    %SYX - Average response-specific standard errors of estimate about the linear fit
    %   VALUE = SYX(YTRUE,YPRED) calculates each response's residual standard
    %   deviation about the OLS line YPRED = Intercept + Slope * YTRUE with
    %   n - 2 degrees of freedom (ASTM E1655 Syx), then uniformly averages
    %   those values. Fewer than three positive-weight samples or a constant
    %   reference returns NaN. Vectors represent one response.
    %
    %   VALUE = SYX(...,SampleWeights=W) weights sample rows using
    %   scale-invariant effective-sample degrees of freedom. Weights must be
    %   finite and nonnegative with a finite positive sum.
    %
    %   VALUE = SYX(...,VectorAsSamples=false) retains matrix orientation,
    %   including a one-row batch with several responses.
    %
    %   [VALUE,DETAILS] = SYX(...) also returns per-response Syx values.
    %
    %   See also sep, slope, rmse, evaluate, regressionStatistics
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
