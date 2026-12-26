function [X, T] = latentInput(model, estimator, d)
    %latentInput - The X a latent model sees, and its scores
    %   [X,T] = latentInput(MODEL,ESTIMATOR,D) routes the SpectralData D
    %   through the fitted preprocessing of the pipeline MODEL (every step
    %   but the last; D.X itself for a bare model) and returns that n-by-p
    %   matrix X with the raw n-by-A scores T of ESTIMATOR (the final
    %   step) for it: transformLatent when the model has it (PCA: never
    %   whitened), else transform.
    X = d.X;
    model = patworks.internal.unnestModel(model);
    if isa(model, 'patworks.Pipeline') && numel(model.Steps) > 1
        X = model.transformThrough(d, numel(model.Steps) - 1);
    end
    if isa(X, 'patworks.SpectralData')
        X = X.X;
    end
    X = double(X);
    if ismethod(estimator, 'transformLatent')
        T = estimator.transformLatent(X);
    else
        T = estimator.transform(X);
    end
    if isa(T, 'patworks.SpectralData')
        T = T.X;
    end
    T = double(T);
end
