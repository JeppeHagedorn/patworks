function result = selectionStability(selector, X, y, options)
    %selectionStability - Summarize selection across training subsamples
    %   RESULT = selectionStability(F, X, Y) calls F(XSUB, YSUB, CONTEXT) on
    %   seeded subsamples without replacement (default 50 draws at 75%),
    %   reporting SelectionFrequency, PairwiseJaccard, and Nogueira
    %   ChanceAdjustedStability (plus optional BandGroups region stability).
    %
    %   See also nestedValidate, intervalPLSSearch

    arguments
        selector (1,1) {mustBeA(selector, 'function_handle')}
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y
        options.NumResamples (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 50
        options.SampleFraction (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThan(options.SampleFraction, 0), mustBeLessThanOrEqual(options.SampleFraction, 1)} = 0.75
        options.Resamples = {}
        options.Groups = []
        options.BandGroups = []
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.Threshold (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThanOrEqual(options.Threshold, 0), mustBeLessThanOrEqual(options.Threshold, 1)} = 0.8
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.ErrorAction {mustBeTextScalar, mustBeMember(options.ErrorAction, ["error", "record"])} = "error"
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    X = patworks.internal.matrix(X);
    [n, p] = size(X);
    if isvector(y) && numel(y) == n
        y = y(:);
    end
    if isempty(y) || ~ismatrix(y) || size(y, 1) ~= n || ...
            (isnumeric(y) && (~isreal(y) || any(~isfinite(y), 'all')))
        error('patworks:modelSelection:ResponseSize', ...
            'Y must have one valid response row per sample.');
    end

    sampleNames = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, [], n);
    weights = options.SampleWeights;
    if ~isempty(weights)
        weights = patworks.metrics.internal.weights(weights, n);
    end
    groups = resolveGroupCodes(options.Groups, n);
    bandCodes = patworks.modelSelection.internal.splitLabelCodes( ...
        options.BandGroups, p, 'BandGroups', 'patworks:modelSelection:StabilityBandGroups');

    resamples = resolveResamples(options, groups, n);
    b = numel(resamples);
    axis = resolveStabilityAxis(options.Metadata, p);

    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    cleanup = onCleanup(@() restoreStream(originalStream, originalState));

    execution = patworks.internal.parallelPlan(b, NJobs=options.NJobs, ...
        WorkEstimate=double(b) * double(numel(X)), TaskName="selection-resamples");
    shared = patworks.internal.poolConstant( ...
        struct('X', X, 'Y', {y}, 'Resamples', {resamples}, 'Options', options, ...
        'SampleNames', {sampleNames}, 'Groups', groups, 'Weights', weights), execution);
    records = patworks.internal.executeTasks(@(index) evaluateResample( ...
        index, selector, shared.Value.X, shared.Value.Y, shared.Value.Resamples, ...
        shared.Value.Options, shared.Value.SampleNames, shared.Value.Groups, ...
        shared.Value.Weights, p), execution);

    supports = false(b, p);
    valid = false(b, 1);
    failures = repmat(struct('Identifier', "", 'Message', ""), b, 1);
    for index = 1:b
        supports(index, :) = records{index}.Support;
        valid(index) = records{index}.Valid;
        failures(index) = records{index}.Failure;
    end
    count = nnz(valid);
    if count == 0
        error('patworks:modelSelection:StabilityNoSuccess', 'Every selection subsample failed.');
    end

    masks = double(supports(valid, :));
    frequency = mean(masks, 1);
    intersections = masks * masks.';
    sizes = sum(masks, 2);
    unions = sizes + sizes.' - intersections;
    jaccard = ones(count);
    positive = unions > 0;
    jaccard(positive) = intersections(positive) ./ unions(positive);
    pairs = jaccard(triu(true(count), 1));
    average = NaN;
    if ~isempty(pairs)
        average = mean(pairs);
    end

    result = struct( ...
        'Supports', supports, 'ValidResamples', valid, 'SelectionFrequency', frequency, ...
        'SelectedCounts', sum(supports, 2), 'StableIndices', find(frequency >= options.Threshold), ...
        'Threshold', double(options.Threshold), 'TrainIndices', {resamples}, ...
        'SuccessfulResamples', count, 'FailedResamples', b - count, ...
        'PairwiseJaccard', jaccard, 'PairwiseResampleIndices', find(valid), ...
        'MeanPairwiseJaccard', average, 'Failures', failures, 'XAxis', axis, ...
        'Seed', double(options.Seed), 'Sampling', "subsampling-without-replacement", ...
        'Interpretation', "Empirical training-resample stability; not p-values or independent prediction accuracy.", ...
        'Execution', execution, 'ChanceAdjustedStability', chanceAdjusted(frequency, count), ...
        'Bands', table(), 'BandChanceAdjustedStability', NaN);

    if ~isempty(bandCodes)
        first = accumarray(bandCodes, (1:p).', [], @min);
        labels = reshape(options.BandGroups(first), [], 1);
        membership = sparse((1:p).', bandCodes, 1, p, numel(first));
        bandFrequency = mean((masks * membership) > 0, 1);
        result.Bands = table( ...
            labels, accumarray(bandCodes, 1), bandFrequency(:), ...
            'VariableNames', {'Band', 'ChannelCount', 'SelectionFrequency'});
        result.BandChanceAdjustedStability = chanceAdjusted(bandFrequency, count);
    end
    clear cleanup
end

function resamples = resolveResamples(options, groups, n)
    stream = RandStream('mt19937ar', 'Seed', double(options.Seed));
    resamples = options.Resamples;
    if isempty(resamples)
        if isempty(groups)
            units = (1:n).';
        else
            units = groups;
        end
        count = max(units);
        take = max(1, floor(double(options.SampleFraction) * count));
        resamples = cell(double(options.NumResamples), 1);
        for index = 1:numel(resamples)
            chosen = randperm(stream, count, take);
            resamples{index} = find(ismember(units, chosen));
        end
    elseif ~iscell(resamples) || ~isvector(resamples)
        error('patworks:modelSelection:StabilityRows', ...
            'Resamples must be a cell vector of row indices.');
    end

    resamples = resamples(:);
    for index = 1:numel(resamples)
        rows = resamples{index};
        if ~isnumeric(rows) || ~isreal(rows) || ~isvector(rows) || isempty(rows) || ...
                any(~isfinite(rows(:)) | rows(:) < 1 | rows(:) > n | fix(rows(:)) ~= rows(:)) || ...
                numel(unique(rows)) ~= numel(rows)
            error('patworks:modelSelection:StabilityRows', ...
                'Each subsample needs unique original row indices.');
        end
        rows = double(rows(:));
        if ~isempty(groups) && ~isequal(sort(rows), find(ismember(groups, unique(groups(rows)))))
            error('patworks:modelSelection:StabilityGroups', ...
                'Subsamples must retain complete groups.');
        end
        resamples{index} = rows;
    end
end

function axis = resolveStabilityAxis(metadata, p)
    axis = 1:p;
    if isfield(metadata, 'XAxis')
        axis = metadata.XAxis;
        if ~isnumeric(axis) || ~isreal(axis) || ~isvector(axis) || ...
                numel(axis) ~= p || any(~isfinite(axis))
            error('patworks:modelSelection:StabilityAxis', ...
                'XAxis must match original feature columns.');
        end
        axis = reshape(axis, 1, []);
    end
end

function value = chanceAdjusted(frequency, count)
    % Nogueira, Sechidis & Brown (2018), eq. 2
    rate = mean(frequency);
    value = NaN;
    if count >= 2 && rate > 0 && rate < 1
        observedVariance = (count / (count - 1)) * mean(frequency .* (1 - frequency));
        value = 1 - observedVariance / (rate * (1 - rate));
    end
end

function record = evaluateResample( ...
        index, selector, X, y, resamples, options, sampleNames, groups, weights, p)
    original = RandStream.getGlobalStream();
    state = original.State;
    cleanup = onCleanup(@() restoreStream(original, state));
    seed = mod(double(options.Seed) + index - 1, 4294967296);
    RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', seed));

    rows = resamples{index};
    sampleMeta = patworks.modelSelection.internal.sliceMetadata( ...
        struct(), options.SampleMetadata, rows, sampleNames);
    context = struct( ...
        'TrainIndices', rows, ...
        'Metadata', options.Metadata, ...
        'SampleMetadata', sampleMeta, ...
        'SampleWeights', [], ...
        'Groups', [], ...
        'ResampleIndex', index, ...
        'Seed', seed);
    if ~isempty(weights)
        context.SampleWeights = weights(rows);
    end
    if ~isempty(groups)
        context.Groups = groups(rows);
    end
    record = struct( ...
        'Support', false(1, p), ...
        'Valid', false, ...
        'Failure', struct('Identifier', "", 'Message', ""));
    try
        selected = selector(X(rows, :), y(rows, :), context);
        record.Support = supportMask(selected, p);
        record.Valid = true;
    catch problem
        if options.ErrorAction == "error"
            rethrow(problem);
        end
        record.Failure = struct( ...
            'Identifier', string(problem.identifier), ...
            'Message', string(problem.message));
    end
    clear cleanup
end

function mask = supportMask(value, p)
    if isstruct(value) && isscalar(value)
        if isfield(value, 'SupportMask')
            value = value.SupportMask;
        elseif isfield(value, 'SelectedIndices')
            value = value.SelectedIndices;
        else
            value = NaN;
        end
    end
    if islogical(value) && isvector(value) && numel(value) == p
        mask = reshape(value, 1, []);
    elseif isnumeric(value) && isreal(value) && (isempty(value) || isvector(value)) && ...
            all(isfinite(value(:)) & value(:) >= 1 & value(:) <= p & fix(value(:)) == value(:))
        mask = false(1, p);
        mask(unique(value)) = true;
    else
        error('patworks:modelSelection:StabilitySupport', ...
            'Selection must reference original feature columns or a matching logical mask.');
    end
end

function codes = resolveGroupCodes(value, n)
    if isempty(value)
        codes = [];
        return
    end
    okay = isnumeric(value) || islogical(value) || isstring(value) || ...
        iscategorical(value) || iscellstr(value);
    if ~okay || ~isvector(value) || numel(value) ~= n || any(ismissing(value(:))) || ...
            (isnumeric(value) && (~isreal(value) || any(~isfinite(value(:)))))
        error('patworks:modelSelection:StabilityGroups', ...
            'Groups need one finite nonmissing label per row.');
    end
    [~, ~, codes] = unique(value(:), 'stable');
end

function restoreStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
