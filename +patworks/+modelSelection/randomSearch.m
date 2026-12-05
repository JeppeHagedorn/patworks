function result = randomSearch(factory, candidates, X, y, options)
    %randomSearch - Search a seeded subset of explicit finite candidates
    %   RESULT = randomSearch(FACTORY, CANDIDATES, X, Y, NumCandidates=K, Seed=S)
    %   samples K candidates without replacement using a local seeded stream
    %   and delegates evaluation and optional refitting to gridSearch.
    %
    %   See also gridSearch, sampleParameters

    arguments
        factory (1,1) {mustBeA(factory, 'function_handle')}
        candidates {mustBeA(candidates, 'struct'), mustBeVector, mustBeNonempty}
        X
        y
        options.NumCandidates (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive, mustBeFinite} = min(10, numel(candidates))
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.Splits = []
        options.Groups = []
        options.FoldIDs = []
        options.Scoring = "rmse"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["mean-fold", "pooled"])} = "mean-fold"
        options.Direction = 'auto'
        options.ErrorAction = 'record'
        options.Refit = true
        options.Metadata = struct()
        options.SampleMetadata = struct()
        options.SampleWeights = []
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    callerStream = RandStream.getGlobalStream();
    callerState = callerStream.State;
    restoreCaller = onCleanup(@() restoreCallerStream(callerStream, callerState));

    if options.NumCandidates > numel(candidates)
        error('patworks:modelSelection:InvalidCandidateCount', ...
            'NumCandidates exceeds the finite candidate list.');
    end
    stream = RandStream('mt19937ar', 'Seed', double(options.Seed));
    selected = randperm(stream, numel(candidates), double(options.NumCandidates));
    searchOptions = rmfield(options, {'NumCandidates', 'Seed'});
    args = namedargs2cell(searchOptions);
    result = patworks.modelSelection.gridSearch(factory, candidates(selected), X, y, args{:});
    result.CandidateIndices = selected(:);
    result.BestOriginalIndex = selected(result.BestIndex);
    clear restoreCaller
end

function restoreCallerStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
