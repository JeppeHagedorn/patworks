function [text, estimator, prep] = describeModel(model)
    %describeModel - Subtitle text such as "PLS · 5 LV · SG15 d1 + SNV + MC"
    %   Also returns the final estimator and a Pipeline of the preceding
    %   steps (empty when MODEL is not a pipeline).
    prep = [];
    estimator = model;
    steps = {};
    if isa(model, 'patworks.Pipeline')
        steps = model.Steps;
        estimator = steps{end};
        if numel(steps) > 1
            prep = patworks.Pipeline.fromFittedSteps(steps(1:end-1));
        end
        steps = steps(1:end-1);
    end
    parts = patworks.plot.internal.stepName(estimator);
    k = [];
    if isprop(estimator, 'NumComponentsFitted') && ~isempty(estimator.NumComponentsFitted) ...
            && estimator.NumComponentsFitted > 0
        k = estimator.NumComponentsFitted;
    elseif isprop(estimator, 'NumComponents') && ~isempty(estimator.NumComponents)
        k = estimator.NumComponents;
    end
    if ~isempty(k)
        if isa(estimator, 'patworks.decomposition.PCA') || contains(class(estimator), "PCA")
            parts(end+1) = sprintf('%d PC', k);
        else
            parts(end+1) = sprintf('%d LV', k);
        end
    end
    if ~isempty(steps)
        names = strings(1, numel(steps));
        for k = 1:numel(steps)
            names(k) = patworks.plot.internal.stepName(steps{k});
        end
        parts(end+1) = strjoin(names, " + ");
    end
    text = strjoin(parts, "  ·  ");
end
