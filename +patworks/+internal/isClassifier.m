function tf = isClassifier(model)
    %isClassifier - True for a classifier, or a pipeline or wrapper ending in one
    %   TF = isClassifier(MODEL) follows the last step of a Pipeline and the
    %   BaseModel of a wrapper, then is true for a MatlabEstimator with
    %   Task="classification" and for models with a Classes property
    %   (PLSDA, SIMCA, SVMDA). Fitted or not.
    %
    %   See also patworks.internal.dataResponses
    tf = false;
    for depth = 1:16
        if isa(model, 'patworks.Pipeline') && ~isempty(model.Steps)
            model = model.Steps{end};
        elseif isa(model, 'patworks.compose.MatlabEstimator')
            tf = string(model.Task) == "classification";
            return
        elseif isobject(model) && isscalar(model) && isprop(model, 'BaseModel') && ...
                isobject(model.BaseModel)
            model = model.BaseModel;
        else
            tf = isobject(model) && isprop(model, 'Classes');
            return
        end
    end
end
