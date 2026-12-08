function estimator = finalEstimator(model)
    %finalEstimator - The last step of a Pipeline, or the model itself
    estimator = model;
    if isa(model,'patworks.Pipeline') && ~isempty(model.Steps)
        estimator = model.Steps{end};
    end
end
