function steps = intervalSteps(numFeatures, options)
    %intervalSteps - Generate contiguous IndexSelector windows for screening
    %   STEPS = patworks.modelSelection.intervalSteps(P, Width=[25 50])
    %   generates a 1-by-M cell array of unfitted patworks.preprocessing.IndexSelector
    %   transformers spanning channel windows across P variables (or closed
    %   PhysicalIntervals=[low high; ...] using Metadata.XAxis). Include {[]}
    %   alongside STEPS in a stage to compare full-spectrum vs. iPLS windows.
    %
    %   See also stepGrid, screenPLS, intervalPLSSearch

    arguments
        numFeatures (1,1) double {mustBeInteger, mustBePositive, mustBeFinite}
        options.Width double {mustBeInteger, mustBePositive, mustBeFinite} = 50
        options.Step double {mustBeInteger, mustBePositive, mustBeFinite} = []
        options.PhysicalIntervals double {mustBeReal, mustBeFinite} = []
        options.MandatoryFeatures = []
        options.ExcludedFeatures = []
        options.Metadata (1,1) struct = struct()
    end

    p = double(numFeatures);
    if ~isempty(options.PhysicalIntervals)
        [windows, ~, ~, ~, ~, mandatory, excluded] = ...
            patworks.modelSelection.internal.intervalWindows( ...
                p, [], [], options.PhysicalIntervals, options.Metadata, ...
                options.MandatoryFeatures, options.ExcludedFeatures);
        steps = buildSelectorsFromWindows(windows, mandatory, excluded);
        return
    end

    widths = reshape(double(options.Width), 1, []);
    if isempty(options.Step)
        strides = widths;
    elseif isscalar(options.Step)
        strides = repmat(double(options.Step), size(widths));
    elseif numel(options.Step) == numel(widths)
        strides = reshape(double(options.Step), 1, []);
    else
        error('patworks:modelSelection:IntervalStepMismatch', ...
            'Step must be empty, scalar, or match the length of Width.');
    end

    batches = cell(1, numel(widths));
    for wIdx = 1:numel(widths)
        [windows, ~, ~, ~, ~, mandatory, excluded] = ...
            patworks.modelSelection.internal.intervalWindows( ...
                p, widths(wIdx), strides(wIdx), [], options.Metadata, ...
                options.MandatoryFeatures, options.ExcludedFeatures);
        batches{wIdx} = buildSelectorsFromWindows(windows, mandatory, excluded);
    end
    steps = [batches{:}];
end

function selectors = buildSelectorsFromWindows(windows, mandatory, excluded)
    collected = cell(1, numel(windows));
    keep = false(1, numel(windows));
    seenKeys = strings(0, 1);
    for k = 1:numel(windows)
        feats = reshape(setdiff(union(windows{k}, mandatory), excluded), 1, []);
        if isempty(feats)
            continue
        end
        key = sprintf('%d,', feats);
        if any(seenKeys == key)
            continue
        end
        seenKeys(end + 1, 1) = key; %#ok<AGROW>
        collected{k} = patworks.preprocessing.IndexSelector(Features=feats);
        keep(k) = true;
    end
    selectors = collected(keep);
end
