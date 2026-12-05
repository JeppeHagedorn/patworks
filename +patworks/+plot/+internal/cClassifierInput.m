function [estimator, Xp, modelText] = cClassifierInput(model, d)
    %cClassifierInput - Final classifier and the preprocessed matrix it sees
    %   [EST,XP,TEXT] = cClassifierInput(MODEL,D) splits a fitted classifier
    %   or a pipeline ending in one into the final estimator EST and the
    %   numeric matrix XP obtained by passing the SpectralData D through the
    %   preceding pipeline steps. Classifiers take plain matrices, so XP is
    %   always numeric. TEXT is the subtitle text of the model.
    [modelText, estimator, prep] = patworks.plot.internal.describeModel(model);
    if isempty(prep)
        Xp = d.X;
    else
        Xp = transform(prep, d);
        if isa(Xp, 'patworks.SpectralData')
            Xp = Xp.X;
        end
    end
    if ~isprop(estimator, 'Classes') || isempty(estimator.Classes)
        error('patworks:plot:Classifier', ...
            'The model (or the last pipeline step) must be a fitted PLSDA, SIMCA or SVMDA.');
    end
end
