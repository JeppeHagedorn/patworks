function [estimator, preprocessing] = extractModel(model)
    %extractModel - Extract a fitted native PCA or PLS model and its prefix
    %   A last step that is itself a Pipeline counts by its own steps.
    if ~model.IsFitted
        error('patworks:estimator:NotFitted','Supply a fitted model or pipeline.');
    end
    [~,estimator,preprocessing] = patworks.internal.unnestModel(model);
    if patworks.outliers.internal.modelKind(estimator)==""
        error('patworks:outliers:InvalidModel', ...
            'The final model must be a fitted native PCA/PLS estimator.');
    end
    if ~estimator.IsFitted
        error('patworks:estimator:NotFitted','The extracted estimator must be fitted.');
    end
end
