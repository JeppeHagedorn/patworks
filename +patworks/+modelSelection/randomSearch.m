function result = randomSearch(factory, candidates, X, y, options)
    %randomSearch - Tune model settings on a random subset of the candidates
    %   RESULT = patworks.modelSelection.randomSearch(FACTORY, CANDIDATES, X, Y, Splits=S)
    %   draws NumCandidates settings at random (without replacement, seeded)
    %   from the struct array CANDIDATES and evaluates them exactly as
    %   gridSearch does. Use it when the full grid is too large to
    %   cross-validate; use gridSearch for small grids, and sampleParameters to
    %   draw candidates from continuous ranges instead of a fixed list.
    %
    %   Inputs:
    %       FACTORY    - @(p) returning an unfitted estimator or Pipeline
    %       CANDIDATES - struct array of settings to draw from (e.g. parameterGrid)
    %       X, Y       - spectra (rows = samples) and responses or labels; X may
    %                    be a SpectralData (Y optional), as in gridSearch
    %
    %   Options:
    %       NumCandidates    - number of candidates to evaluate (default
    %                        min(10, numel(CANDIDATES)))
    %       Seed             - seed of the draw (default 2300); the folds of each
    %                        candidate use gridSearch's default Seed (2300)
    %       Splits / FoldIDs - the CV design; exactly one is required
    %       Scoring          - "auto" (default: "rmse" for regressors, "accuracy"
    %                        for classifiers), a metric name, "model" or f(Y, YP)
    %       Direction        - "auto" (default), "minimize" or "maximize"; must
    %                        agree with the metric Scoring="auto" chooses
    %       Aggregation      - "auto" (default: "pooled"; "mean-fold" for
    %                        "model"), "pooled" or "mean-fold"
    %       Refit            - refit the best candidate on all rows (default true)
    %       ErrorAction      - "record" (default) or "error"
    %       AllowNonconvergedEM - false (default: a candidate with a fold whose
    %                        MissingX="em" imputation did not converge fails
    %                        with patworks:modelSelection:EMNotConverged) or
    %                        true (rank it anyway), as in gridSearch
    %       Groups           - group per row; error if a fold splits a group
    %       SampleWeights    - one nonnegative weight per row, used in scoring
    %       Metadata, SampleMetadata - passed to fit and predict
    %       NJobs            - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       The gridSearch fields (BestEstimator, BestParameters, BestScore,
    %       BestCV, Results, ...) for the drawn candidates, plus
    %       CandidateIndices  - which elements of CANDIDATES were drawn
    %       BestOriginalIndex - index of the winner in CANDIDATES (BestIndex
    %                           counts within the drawn subset)
    %       Seed              - the Seed of the draw (the folds used 2300)
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       grid = patworks.modelSelection.parameterGrid(struct('Window', 5:4:25, 'NumComponents', 1:8));
    %       sg = @(w) patworks.preprocessing.SavGol(Window=w, PolyOrder=2, Derivative=1);
    %       factory = @(p) patworks.Pipeline({sg(p.Window), patworks.regression.PLS(NumComponents=p.NumComponents)});
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       result = patworks.modelSelection.randomSearch(factory, grid, cal, Splits=s, NumCandidates=12, NJobs=1);
    %       patworks.plot.tuning(result, cal);
    %
    %   See also gridSearch, sampleParameters, parameterGrid, patworks.plot.tuning

    arguments
        factory (1,1) {mustBeA(factory, 'function_handle')}
        candidates {mustBeA(candidates, 'struct'), mustBeVector, mustBeNonempty}
        X
        y = []
        options.NumCandidates (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive, mustBeFinite} = min(10, numel(candidates))
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.Splits = []
        options.Groups = []
        options.FoldIDs = []
        options.Scoring = "auto"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.Direction = 'auto'
        options.ErrorAction = 'record'
        options.Refit = true
        options.AllowNonconvergedEM (1,1) {mustBeA(options.AllowNonconvergedEM, 'logical')} = false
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
    result.Seed = double(options.Seed);
    clear restoreCaller
end

function restoreCallerStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
