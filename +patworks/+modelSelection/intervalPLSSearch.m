function result = intervalPLSSearch(X, y, options)
    %intervalPLSSearch - Select a spectral interval with fold-local PLS paths
    %   RESULT = intervalPLSSearch(X, Y, Width=W, FoldIDs=F) compares channel
    %   windows (default W=50, Step=W) or closed PhysicalIntervals=[low high; ...]
    %   across PLS component paths (default 1:5). MandatoryFeatures are always
    %   included and ExcludedFeatures are removed.
    %
    %   PreprocessingFactory(C(k)) fits full-spectrum preprocessing inside
    %   each fold prior to cutting each interval. All fitting remains
    %   strictly local to each candidate/fold.
    %
    %   See also multiIntervalPLSSearch, plsPathSearch, nestedValidate

    arguments
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        options.Width {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
        options.Step = []
        options.PhysicalIntervals double {mustBeReal, mustBeFinite} = []
        options.Components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeNonempty, mustBeInteger, mustBePositive} = 1:5
        options.MandatoryFeatures = []
        options.ExcludedFeatures = []
        options.PreprocessingFactory (1,1) {mustBeA(options.PreprocessingFactory, 'function_handle')} = @(~) []
        options.PreprocessingCandidates {mustBeA(options.PreprocessingCandidates, 'struct'), mustBeVector, mustBeNonempty} = struct()
        options.Splits = []
        options.FoldIDs = []
        options.Groups = []
        options.ModelOptions (1,1) {mustBeA(options.ModelOptions, 'struct')} = struct()
        options.Scoring = "rmse"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["mean-fold", "pooled"])} = "mean-fold"
        options.Direction {mustBeTextScalar, mustBeMember(options.Direction, ["auto", "minimize", "maximize"])} = "auto"
        options.ErrorAction {mustBeTextScalar, mustBeMember(options.ErrorAction, ["record", "error"])} = "record"
        options.Refit (1,1) {mustBeA(options.Refit, 'logical')} = true
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    X = patworks.internal.matrix(X);
    [n, p] = size(X);
    [windows, starts, width, step, axis, mandatory, excluded] = ...
        patworks.modelSelection.internal.intervalWindows( ...
            p, options.Width, options.Step, options.PhysicalIntervals, ...
            options.Metadata, options.MandatoryFeatures, options.ExcludedFeatures);

    nWindows = numel(starts);
    nPrep = numel(options.PreprocessingCandidates);
    intervals = cell(nWindows, 1);
    for interval = 1:nWindows
        features = setdiff(union(windows{interval}, mandatory), excluded);
        intervals{interval} = reshape(features, 1, []);
    end

    activeWindows = find(~cellfun(@isempty, intervals)).';
    if isempty(activeWindows)
        error('patworks:modelSelection:IntervalFeatures', ...
            'At least one interval must retain a variable.');
    end

    nCand = numel(activeWindows) * nPrep;
    candidates = repmat(struct( ...
        'IntervalIndex', 0, 'Features', [], ...
        'PreprocessingIndex', 0, 'Settings', struct()), nCand, 1);
    pos = 0;
    for interval = activeWindows
        for setting = 1:nPrep
            pos = pos + 1;
            candidates(pos) = struct( ...
                'IntervalIndex', interval, ...
                'Features', intervals{interval}, ...
                'PreprocessingIndex', setting, ...
                'Settings', options.PreprocessingCandidates(setting));
        end
    end

    factory = @(settings) patworks.modelSelection.internal.intervalPrefix( ...
        settings, options.PreprocessingFactory, p, axis, options.Metadata);
    yMat = patworks.regression.internal.responseMatrix(y, n);
    [splits, ~, ~, ~] = patworks.modelSelection.internal.resolveSplits( ...
        options.Splits, options.FoldIDs, n);
    [~, ~, pathOpts] = patworks.modelSelection.internal.precomputeIntervalFolds( ...
        X, yMat, splits, options.PreprocessingCandidates, ...
        options.PreprocessingFactory, p, axis, options);

    result = patworks.modelSelection.internal.componentPathSearch( ...
        factory, candidates, options.Components, X, yMat, pathOpts, ...
        @patworks.regression.PLS, "plsPathSearch");

    chosen = candidates(result.BestPreprocessingIndex);
    result.BestPathCandidateIndex = result.BestPreprocessingIndex;
    result.BestPreprocessingIndex = chosen.PreprocessingIndex;
    result.BestIntervalIndex = chosen.IntervalIndex;
    result.SelectedIndices = chosen.Features(:);
    result.SupportMask = false(1, p);
    result.SupportMask(chosen.Features) = true;
    result.Intervals = intervals;
    result.WindowStarts = starts(:);
    result.PhysicalIntervals = options.PhysicalIntervals;
    result.Width = double(width);
    result.Step = double(step);
end
