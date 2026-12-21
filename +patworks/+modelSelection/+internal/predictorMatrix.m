function X = predictorMatrix(template, X)
    %predictorMatrix - Validate predictors, keeping NaN for models that fit with gaps
    %   X = predictorMatrix(TEMPLATE, X) returns X as a double matrix. NaN
    %   entries pass only when TEMPLATE (an estimator or Pipeline, or a
    %   function @() returning one) fits with missing predictors itself
    %   (MissingX="em", or a Pipeline starting with an imputer); otherwise
    %   the usual finite-matrix check reports them
    %   (MATLAB:validators:mustBeFinite).
    %
    %   See also patworks.modelSelection.crossValidate,
    %   patworks.modelSelection.gridSearch
    if isnumeric(X) && any(isnan(X), 'all') && acceptsMissingPredictors(template)
        X = patworks.preprocessing.internal.missingMatrix(X);
    else
        X = patworks.internal.matrix(X);
    end
end

function tf = acceptsMissingPredictors(template)
    model = template;
    if isa(template, 'function_handle')
        model = template();
    end
    tf = isa(model, 'patworks.Transformer') && isscalar(model) && model.acceptsMissingX();
end
