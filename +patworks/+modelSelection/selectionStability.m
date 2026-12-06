function result = selectionStability(selector, X, y, options)
    %selectionStability - Measure how stable a variable selection is across subsamples
    %   RESULT = patworks.modelSelection.selectionStability(SELECTOR, X, Y)
    %   runs your variable selection on NumResamples random subsets of the
    %   samples (75 % each, without replacement) and reports how often each
    %   variable is selected and how similar the selections are. Use it before
    %   trusting a selected wavelength set: a selection that changes with a
    %   few samples is fitting noise. It does not measure prediction error;
    %   use nestedValidate for that.
    %
    %   Inputs:
    %       SELECTOR - @(XSUB, YSUB, CONTEXT) returning the selection as a 1-by-p
    %                  logical mask, variable indices, or a struct with SupportMask
    %                  or SelectedIndices (e.g. an intervalPLSSearch result).
    %                  CONTEXT holds TrainIndices, Metadata, SampleMetadata,
    %                  SampleWeights, Groups, ResampleIndex and Seed
    %       X, Y     - spectra (rows = samples) and responses or labels; X may be
    %                  a SpectralData (Y optional; SampleIDs sliced per resample)
    %
    %   Options:
    %       NumResamples   - number of subsets (default 50)
    %       SampleFraction - share of samples (or groups) per subset (default 0.75)
    %       Resamples      - cell of row-index vectors to use instead of random
    %                        subsets
    %       Groups         - group per row; subsets keep whole groups
    %       Threshold      - selection frequency for StableIndices (default 0.8)
    %       BandGroups     - one label per variable (e.g. a band name); adds
    %                        stability per band in Bands (Band, NumVariables,
    %                        SelectionFrequency; ChannelCount = NumVariables)
    %       Seed           - subset k uses Seed+k-1 for SELECTOR's random state
    %                        (default 2300)
    %       ErrorAction    - "error" (default) or "record" (skip failed subsets)
    %       Metadata       - struct passed in CONTEXT; its XAxis is kept as
    %                        RESULT.XAxis for plotting
    %       SampleMetadata - per-row fields sliced to each subset
    %       SampleWeights  - one weight per row, sliced into CONTEXT
    %       NJobs          - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       SelectionFrequency       - 1-by-p share of subsets selecting each variable
    %       StableIndices            - variables with frequency >= Threshold
    %       ChanceAdjustedStability  - Nogueira, Sechidis & Brown (2018), JMLR: 1 =
    %                                  identical selections, about 0 = chance
    %       MeanPairwiseJaccard      - mean overlap of two selections (0 to 1)
    %       PairwiseJaccard          - subset-by-subset overlap matrix
    %       Supports                 - subsets-by-p selected masks
    %       Threshold                - the Threshold used for StableIndices
    %       PairwiseResampleIndices  - subset numbers of the rows and columns of
    %                                  PairwiseJaccard (the subsets that succeeded)
    %       Sampling                 - "subsampling-without-replacement"
    %       Interpretation           - one sentence on what the numbers mean
    %       SelectedCounts, ValidResamples, SuccessfulResamples,
    %       FailedResamples, Failures, Bands, BandChanceAdjustedStability,
    %       TrainIndices, XAxis, Seed, Execution
    %
    %   Notes:
    %       Subsampling is without replacement, so frequencies are not p-values.
    %       ErrorAction defaults to "error" here (the searches default to "record").
    %       A SELECTOR made by plsSelectionWorkflow (VIP, selectivity ratio or
    %       coefficient selection with a plain PLS, one numeric response) is
    %       faster: the PLS models of all subsamples are fitted in one
    %       computation instead of one fit per subsample. The subsamples and
    %       the selections are the same; it runs serially whatever NJobs
    %       says (RESULT.Execution.Reason is "batched-pls1"). How it works
    %       and how to switch it off: docs/PERFORMANCE.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       covariance = @(X, y) abs((X - mean(X)).' * (y - mean(y)));
    %       selector = @(X, y, ~) covariance(X, y) >= max(covariance(X, y)) / 2;
    %       result = patworks.modelSelection.selectionStability(selector, cal.X, cal.Y, ...
    %           NumResamples=30, Metadata=cal.metadata(), NJobs=1);
    %       patworks.plot.stability(result, cal);
    %
    %   See also plsSelectionWorkflow, intervalPLSSearch, nestedValidate,
    %       patworks.plot.stability, patworks.featureSelection.VIPSelector

    arguments
        selector (1,1) {mustBeA(selector, 'function_handle')}
        X {patworks.internal.mustBeDataInput}
        y = []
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
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata);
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
    xAxis = resolveStabilityAxis(options.Metadata, p);

    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    cleanup = onCleanup(@() restoreStream(originalStream, originalState));

    batched = batchedSelectionPlan(selector, X, y);
    if batched.Eligible
        % plsSelectionWorkflow: every subsample from one batched PLS1 solve
        % (engine A), on the client; the subsamples are the ones drawn above.
        execution = patworks.internal.parallelPlan(b, NJobs=1, ...
            WorkEstimate=double(b) * double(numel(X)), TaskName="selection-resamples");
        execution.NJobsRequested = options.NJobs;
        execution.Reason = "batched-pls1";
        records = batchedSelectionRecords(batched.Spec, selector, X, y, resamples, ...
            options, sampleNames, groups, weights, p);
    else
        execution = patworks.internal.parallelPlan(b, NJobs=options.NJobs, ...
            WorkEstimate=double(b) * double(numel(X)), TaskName="selection-resamples");
        shared = patworks.internal.poolConstant( ...
            struct('X', X, 'Y', {y}, 'Resamples', {resamples}, 'Options', options, ...
            'SampleNames', {sampleNames}, 'Groups', groups, 'Weights', weights), execution);
        records = patworks.internal.executeTasks(@(index) evaluateResample( ...
            index, selector, shared.Value.X, shared.Value.Y, shared.Value.Resamples, ...
            shared.Value.Options, shared.Value.SampleNames, shared.Value.Groups, ...
            shared.Value.Weights, p), execution);
    end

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
        'MeanPairwiseJaccard', average, 'Failures', failures, 'XAxis', xAxis, ...
        'Seed', double(options.Seed), 'Sampling', "subsampling-without-replacement", ...
        'Interpretation', "Empirical training-resample stability; not p-values or independent prediction accuracy.", ...
        'Execution', execution, 'ChanceAdjustedStability', chanceAdjusted(frequency, count), ...
        'Bands', table(), 'BandChanceAdjustedStability', NaN);

    if ~isempty(bandCodes)
        first = accumarray(bandCodes, (1:p).', [], @min);
        labels = reshape(options.BandGroups(first), [], 1);
        membership = sparse((1:p).', bandCodes, 1, p, numel(first));
        bandFrequency = mean((masks * membership) > 0, 1);
        counts = accumarray(bandCodes, 1);
        result.Bands = table( ...
            labels, counts, counts, bandFrequency(:), ...
            'VariableNames', {'Band', 'NumVariables', 'ChannelCount', 'SelectionFrequency'});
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

function xAxis = resolveStabilityAxis(metadata, p)
    xAxis = 1:p;
    if isfield(metadata, 'XAxis')
        xAxis = metadata.XAxis;
        if ~isnumeric(xAxis) || ~isreal(xAxis) || ~isvector(xAxis) || ...
                numel(xAxis) ~= p || any(~isfinite(xAxis))
            error('patworks:modelSelection:StabilityAxis', ...
                'XAxis must match original feature columns.');
        end
        xAxis = reshape(xAxis, 1, []);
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

function plan = batchedSelectionPlan(selector, X, y)
    % Recognise a plsSelectionWorkflow called directly and check the guards
    % of the batched PLS1 engine (docs/PERFORMANCE.md); anything else keeps
    % the selector calls.
    plan = struct('Eligible', false, 'Spec', []);
    info = functions(selector);
    if ~strcmp(info.type, 'anonymous') || ...
            ~contains(info.function, 'evaluatePLSSelectionWorkflow') || ...
            ~isfield(info, 'workspace') || isempty(info.workspace) || ...
            ~isfield(info.workspace{1}, 'spec')
        return
    end
    spec = info.workspace{1}.spec;
    if ~isstruct(spec) || ~isscalar(spec) || ~isfield(spec, 'Kind') || ...
            spec.Kind ~= "patworks.modelSelection.plsSelectionWorkflow"
        return
    end
    pls = patworks.regression.PLS(NumComponents=spec.NumComponents, Scale=spec.Scale);
    batchPlan = patworks.regression.internal.fastPLS1Template(pls, X, y);
    plan.Eligible = batchPlan.Eligible;
    plan.Spec = spec;
end

function records = batchedSelectionRecords(spec, selector, X, y, resamples, ...
        options, sampleNames, groups, weights, p)
    % Variable scores of every subsample from the batched engine, then the
    % selector's own cut-off (scoreSupportMask). A subsample the engine
    % cannot vouch for (rank, stability limit, a variable without variance)
    % is evaluated by calling the selector, exactly as without the engine,
    % so its errors and warnings are the usual ones, in subsample order.
    b = numel(resamples);
    [scores, usable] = patworks.modelSelection.internal.batchedPLSSelection( ...
        spec, X, y, resamples);
    records = cell(b, 1);
    for index = 1:b
        if ~usable(index)
            records{index} = evaluateResample(index, selector, X, y, resamples, ...
                options, sampleNames, groups, weights, p);
            continue
        end
        record = struct( ...
            'Support', false(1, p), ...
            'Valid', false, ...
            'Failure', struct('Identifier', "", 'Message', ""));
        try
            record.Support = patworks.featureSelection.internal.scoreSupportMask( ...
                scores(index, :), spec.Threshold, spec.TopK);
            record.Valid = true;
        catch problem
            if options.ErrorAction == "error"
                rethrow(problem);
            end
            record.Failure = struct( ...
                'Identifier', string(problem.identifier), ...
                'Message', string(problem.message));
        end
        records{index} = record;
    end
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
