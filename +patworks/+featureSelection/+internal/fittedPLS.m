function estimator = fittedPLS(model)
    %fittedPLS - Extract a fitted native PLS model from a model or pipeline
    %   The last step of the pipeline may itself be a pipeline.
    if ~isscalar(model) || ~(isa(model,'patworks.regression.PLS') || ...
            isa(model,'patworks.Pipeline'))
        error('patworks:featureSelection:InvalidModel', ...
            'Supply a native PLS, PLSDA, or a Pipeline ending with one.');
    end
    if ~model.IsFitted
        error('patworks:estimator:NotFitted','Fit the supplied model before constructing the selector.');
    end
    [~,estimator] = patworks.internal.unnestModel(model);
    if patworks.outliers.internal.modelKind(estimator)~="pls"
        error('patworks:featureSelection:InvalidModel', ...
            'The final pipeline step must be native PLS or PLSDA.');
    end
    if ~estimator.IsFitted
        error('patworks:estimator:NotFitted','Fit the supplied PLS estimator first.');
    end
end
