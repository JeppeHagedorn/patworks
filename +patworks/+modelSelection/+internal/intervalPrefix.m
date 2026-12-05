function [result, stages] = intervalPrefix(settings, factory, p, axis, metadata)
    %intervalPrefix - Build fold-local preprocessing and original-band selection
    %   [PIPE, STAGES] = intervalPrefix(SETTINGS, FACTORY, P, AXIS, META)
    %   constructs full-spectrum preprocessing stages STAGES (prior to channel
    %   cutting) and appends IndexSelector(Features=SETTINGS.Features).

    preprocessing = factory(settings.Settings);
    if ~isempty(preprocessing) && (~isa(preprocessing, 'patworks.Transformer') || ~isscalar(preprocessing))
        error('patworks:modelSelection:InvalidPreprocessor', ...
            'Factory must return one fresh transformer or [].');
    end
    if isempty(preprocessing) && isempty(axis)
        stages = {};
        if isfield(settings, 'Features')
            result = patworks.preprocessing.IndexSelector(Features=settings.Features);
        else
            result = [];
        end
        return
    end

    stages = {};
    if ~isempty(axis)
        stages = {patworks.io.FeatureSchema()};
    end
    if ~isempty(preprocessing)
        stages{end + 1} = preprocessing;
    end
    if isempty(axis)
        guard = patworks.modelSelection.internal.IntervalWidthGuard(p);
    else
        guard = patworks.modelSelection.internal.IntervalWidthGuard( ...
            p, axis, string(metadata.XAxisUnits));
    end
    stages{end + 1} = guard;

    if isfield(settings, 'Features')
        selector = patworks.preprocessing.IndexSelector(Features=settings.Features);
        result = patworks.Pipeline([stages, {selector}]);
    else
        result = patworks.Pipeline(stages);
    end
end
