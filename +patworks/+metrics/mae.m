function [value,details] = mae(yTrue,yPred,options)
    %MAE - Calculate uniformly averaged mean absolute prediction error
    %   VALUE = MAE(YTRUE,YPRED) averages absolute errors over samples and
    %   then responses. Vector inputs represent one response.
    %
    %   VALUE = MAE(...,SampleWeights=W) weights sample rows. Weights must
    %   be finite and nonnegative with a finite positive sum.
    %
    %   VALUE = MAE(...,VectorAsSamples=false) retains matrix orientation,
    %   including a one-row batch with several responses.
    %
    %   [VALUE,DETAILS] = MAE(...) also returns per-response errors.
    %
    %   See also mse, rmse, evaluate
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
