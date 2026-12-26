function estimator = finalEstimator(model)
    %finalEstimator - The last step of a (nested) Pipeline, or the model itself
    [~,estimator] = patworks.internal.unnestModel(model);
end
