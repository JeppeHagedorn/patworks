function steps = intervalSteps(numFeatures, options)
    %intervalSteps - Create variable-window selector steps for screenPLS
    %   STEPS = patworks.modelSelection.intervalSteps(P, Width=W) cuts the P
    %   variables into consecutive windows of W variables and returns one
    %   unfitted patworks.preprocessing.IndexSelector per window in a 1-by-M
    %   cell. Put them (with [] for the full spectrum) in a screenPLS stage to
    %   compare interval PLS models with full-spectrum models alongside other
    %   preprocessing. Use intervalPLSSearch to search windows on their own.
    %
    %   Inputs:
    %       P - number of variables
    %
    %   Options:
    %       Width             - window width(s) in variables; a vector gives
    %                           windows of each width (default 50)
    %       Step              - start-to-start distance; scalar or one per Width
    %                           (default: Width, i.e. non-overlapping windows)
    %       PhysicalIntervals - [low high; ...] axis ranges (inclusive) instead of
    %                           Width; needs Metadata with XAxis and XAxisUnits
    %       Metadata          - struct with XAxis and XAxisUnits, e.g. D.metadata()
    %       MandatoryFeatures - variables added to every window (indices or mask)
    %       ExcludedFeatures  - variables removed from every window
    %
    %   Notes:
    %       The last window of each width can be shorter. Windows that end up
    %       empty or duplicate another window are dropped.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       windows = patworks.modelSelection.intervalSteps(cal.NumVariables, Width=100);
    %       result = patworks.modelSelection.screenPLS({[{[]}, windows]}, 1:5, cal.X, cal.Y, NJobs=1);
    %       patworks.plot.screening(result);
    %
    %   See also screenPLS, intervalPLSSearch, stepGrid,
    %       patworks.preprocessing.IndexSelector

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
