function labels = variableLabels(d, axis, p, supplied)
    %variableLabels - One text label per model variable
    %   LABELS = variableLabels(D,AXIS,P,SUPPLIED) returns a 1-by-P string:
    %     1. SUPPLIED (the VariableLabels option) when it is not empty; it
    %        must have P elements (patworks:plot:VariableLabels);
    %     2. D.Info.FeatureNames when D has P variables and P names (named
    %        features, e.g. the iris study);
    %     3. the axis values AXIS (formatValue), e.g. "1450" for spectra.
    if ~isempty(supplied)
        labels = reshape(string(supplied), 1, []);
        if numel(labels) ~= p
            error('patworks:plot:VariableLabels', ...
                'VariableLabels needs one label per model variable (%d).', p);
        end
        return
    end
    if ~isempty(d) && isfield(d.Info, 'FeatureNames') && d.NumVariables == p ...
            && numel(d.Info.FeatureNames) == p
        labels = reshape(string(d.Info.FeatureNames), 1, []);
        return
    end
    labels = strings(1, p);
    for k = 1:p
        labels(k) = patworks.plot.internal.formatValue(axis(k));
    end
end
