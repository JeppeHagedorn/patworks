function [estimator, preprocessing] = extractModel(model)
    %extractModel - Extract a fitted native PCA or PLS model and its prefix
    if ~model.IsFitted
        error('patworks:estimator:NotFitted','Supply a fitted model or pipeline.');
    end
    preprocessing = {};
    if isa(model,'patworks.Pipeline')
        estimator = model.Steps{end};
        preprocessing = model.Steps(1:end-1);
    else
        estimator = model;
    end
    if patworks.outliers.internal.modelKind(estimator)==""
        error('patworks:outliers:InvalidModel', ...
            'The final model must be a fitted native PCA/PLS estimator.');
    end
    if ~estimator.IsFitted
        error('patworks:estimator:NotFitted','The extracted estimator must be fitted.');
    end
end
