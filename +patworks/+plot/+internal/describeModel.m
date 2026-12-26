function [text, estimator, prep] = describeModel(model)
    %describeModel - Subtitle text such as "PLS · 5 LV · SG15 d1 + SNV + MC"
    %   Also returns the final estimator and a Pipeline of the preceding
    %   steps (empty when MODEL is not a pipeline). A last step that is
    %   itself a Pipeline counts by its own steps.
    prep = [];
    estimator = model;
    if isnumeric(model) || istable(model)   % precomputed predictions: no model to describe
        text = "";
        return
    end
    steps = {};
    if isa(model, 'patworks.Pipeline')
        [~, estimator, steps] = patworks.internal.unnestModel(model);
        if ~isempty(steps)
            prep = patworks.Pipeline.fromFittedSteps(steps);
        end
    end
    parts = patworks.plot.internal.stepName(estimator);
    k = [];
    if isprop(estimator, 'NumComponentsFitted') && ~isempty(estimator.NumComponentsFitted) ...
            && all(estimator.NumComponentsFitted(:) > 0)
        k = estimator.NumComponentsFitted;
    elseif isprop(estimator, 'NumComponents') && ~isempty(estimator.NumComponents)
        k = estimator.NumComponents;
    end
    if isnumeric(k) && ~isempty(k)
        k = unique(double(k(:))).';     % SIMCA can hold one count per class
        count = string(k(1));
        if numel(k) > 1
            count = string(min(k)) + "–" + string(max(k));
        end
        unit = " LV";
        if contains(class(estimator), ["PCA", "SIMCA", "PCR"])
            unit = " PC";   % principal components, as in stepName and stepInfo
        end
        parts(end+1) = count + unit;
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
