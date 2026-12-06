function requireFitted(model)
    %requireFitted - Raise patworks:plot:NotFitted for an unfitted model or pipeline
    %   requireFitted(MODEL) accepts a fitted estimator or a fitted
    %   Pipeline. Call it before describeModel, which needs fitted
    %   pipeline steps.
    fitted = isobject(model) && isprop(model, 'IsFitted') && isequal(model.IsFitted, true);
    if fitted && isa(model, 'patworks.Pipeline')
        last = model.Steps{end};
        fitted = isprop(last, 'IsFitted') && isequal(last.IsFitted, true);
    end
    if ~fitted
        error('patworks:plot:NotFitted', 'Fit the model first and keep the returned value.');
    end
end
