function [estimator, Xp, modelText, truth] = cClassifierInput(model, d, truth)
    %cClassifierInput - Final classifier, the preprocessed matrix and true labels
    %   [EST,XP,TEXT] = cClassifierInput(MODEL,D) splits a fitted classifier
    %   or a pipeline ending in one into the final estimator EST and the
    %   numeric matrix XP obtained by passing the SpectralData D through the
    %   preceding pipeline steps. Classifiers take plain matrices, so XP is
    %   always numeric. TEXT is the subtitle text of the model.
    %
    %   [...,TRUTH] = cClassifierInput(MODEL,D,TRUTH) also returns the true
    %   labels as an n-by-1 string: TRUTH when given, else D.classLabels()
    %   when D has a class column, else strings(0,1).
    arguments
        model
        d (1,1) patworks.SpectralData
        truth = []
    end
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
    if isempty(truth) && d.hasClassLabels()
        truth = d.classLabels();
    end
    truth = reshape(string(truth), [], 1);
    if ~isempty(truth) && numel(truth) ~= d.NumSamples
        error('patworks:plot:NoClass', 'Truth needs one label per sample (%d).', d.NumSamples);
    end
end
