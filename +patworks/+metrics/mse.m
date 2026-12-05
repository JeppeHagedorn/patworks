function [value,details] = mse(yTrue,yPred,options)
    %MSE - Calculate uniformly averaged mean squared prediction error
    %   VALUE = MSE(YTRUE,YPRED) averages squared errors over samples and
    %   then responses. Vector inputs represent one response.
    %
    %   VALUE = MSE(...,SampleWeights=W) weights sample rows. Weights must
    %   be finite and nonnegative with a finite positive sum.
    %
    %   VALUE = MSE(...,VectorAsSamples=false) retains matrix orientation,
    %   including a one-row batch with several responses.
    %
    %   [VALUE,DETAILS] = MSE(...) also returns per-response errors.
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
