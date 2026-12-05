function [value,details] = rmse(yTrue,yPred,options)
    %RMSE - Average response-specific root mean squared prediction errors
    %   VALUE = RMSE(YTRUE,YPRED) calculates each response's RMSE, then
    %   uniformly averages those values. It does not take the square root
    %   of a pooled multiple-response MSE. Vectors represent one response.
    %
    %   VALUE = RMSE(...,SampleWeights=W) weights sample rows. Weights must
    %   be finite and nonnegative with a finite positive sum.
    %
    %   VALUE = RMSE(...,VectorAsSamples=false) retains matrix orientation,
    %   including a one-row batch with several responses.
    %
    %   [VALUE,DETAILS] = RMSE(...) also returns per-response errors.
    %
    %   See also mse, mae, evaluate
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
