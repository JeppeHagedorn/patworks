function [xPercent, yPercent, prefix, labels] = aExplained(estimator, components)
    %aExplained - Explained variance (in %) and component labels of a model
    %   [XP,YP,PREFIX,LABELS] = aExplained(ESTIMATOR,C) returns the X and Y
    %   explained variance per component in percent (empty when the model
    %   does not report it), "PC" or "LV", and labels such as
    %   "LV1 (31.2 % X, 58.4 % Y)" or "PC2 (12.0 %)" for components C.
    arguments
        estimator
        components double = []
    end
    xPercent = percent(estimator, ["ExplainedXVarianceRatio", "ExplainedVarianceRatio"]);
    yPercent = percent(estimator, "ExplainedYVarianceRatio");
    prefix = "LV";
    if contains(class(estimator), ["PCA", "PCR"])
        prefix = "PC";
    end
    labels = strings(1, numel(components));
    for k = 1:numel(components)
        c = components(k);
        text = prefix + string(c);
        if numel(xPercent) >= c
            if numel(yPercent) >= c
                text = text + sprintf(' (%.1f %% X, %.1f %% Y)', xPercent(c), yPercent(c));
            else
                text = text + sprintf(' (%.1f %%)', xPercent(c));
            end
        end
        labels(k) = text;
    end
end

function value = percent(estimator, names)
    value = [];
    for name = names
        if isprop(estimator, name) && ~isempty(estimator.(name))
            value = 100 * double(reshape(estimator.(name), 1, []));
            if any(value > 100.5)
                value = value / 100;   % already in percent
            end
            return
        end
    end
end
