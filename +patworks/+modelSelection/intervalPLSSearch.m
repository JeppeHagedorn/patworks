function result = intervalPLSSearch(X, y, options)
    %intervalPLSSearch - Find the best single spectral window for PLS (interval PLS)
    %   RESULT = patworks.modelSelection.intervalPLSSearch(X, Y, Width=W, FoldIDs=F)
    %   cuts the spectrum into windows of W variables (or the axis ranges in
    %   PhysicalIntervals), cross-validates a PLS model on each window with
    %   every LV count in Components, and returns the best window and LV
    %   count, refitted on all rows (iPLS, Norgaard et al. 2000, Appl.
    %   Spectrosc.). Use it to find the most informative region; use
    %   multiIntervalPLSSearch to combine several windows, and
    %   patworks.featureSelection selectors for scattered variables.
    %
    %   Inputs:
    %       X, Y - calibration spectra (rows = samples) and responses; X may be a
    %              SpectralData (Y optional; its axis is Metadata.XAxis)
    %
    %   Options:
    %       Width             - window width in variables (default 50)
    %       Step              - start-to-start distance (default Width: windows do
    %                           not overlap); the last window can be shorter
    %       PhysicalIntervals - [low high; ...] axis ranges (inclusive) instead of
    %                           Width/Step; needs Metadata with XAxis and
    %                           XAxisUnits (Metadata=D.metadata())
    %       Components        - LV counts to try (default 1:5)
    %       Splits / FoldIDs  - the CV design; exactly one is required
    %       MandatoryFeatures - variables added to every window (indices or mask)
    %       ExcludedFeatures  - variables removed from every window
    %       PreprocessingFactory - @(c) returning a step fitted on the FULL
    %                           spectrum inside each fold before the window is cut
    %                           (default @(~) []: none)
    %       PreprocessingCandidates - struct array passed to the factory, one
    %                           element per recipe (default struct(): one)
    %       Scoring           - regression metric name (default "auto" = "rmse") or f(Y, YP)
    %       Direction         - "auto" (default), "minimize" or "maximize"
    %       Aggregation       - "auto" (default, = "pooled": one score over all held-out
    %                           predictions) or "mean-fold" (mean of fold scores)
    %       ModelOptions      - struct of PLS options (not NumComponents), e.g.
    %                           struct('Scale', true) to autoscale (default:
    %                           the PLS defaults, Scale=false)
    %       Refit             - refit the chosen model on all rows (default true)
    %       ErrorAction       - "record" (default) or "error"
    %       Groups            - group per row; error if a fold splits a group
    %       SampleWeights     - one nonnegative weight per row, used in scoring
    %       Metadata          - struct passed to the steps; XAxis and XAxisUnits
    %                           for PhysicalIntervals
    %       SampleMetadata    - per-row fields sliced to each fold
    %       Seed             - fold k runs with the global stream seeded Seed+k-1,
    %                        as in crossValidate (default 2300)
    %       NJobs             - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       BestEstimator     - Pipeline (preprocessing, window selection, PLS)
    %                           fitted on all rows
    %       BestIntervalIndex - chosen window; SelectedIndices its variables and
    %                           SupportMask the same as a 1-by-p mask
    %       BestNumComponents, BestScore, BestCV - as in plsPathSearch
    %       BestPreprocessingIndex - chosen element of PreprocessingCandidates
    %       Intervals         - the variables of every window; WindowStarts
    %       Results           - one row per window, recipe and LV count;
    %                           Results.PreprocessingCandidate numbers the
    %                           window-recipe pairs (Parameters.Preprocessing
    %                           holds IntervalIndex and PreprocessingIndex)
    %       Width, Step, PhysicalIntervals, Direction, Execution, ...
    %
    %   Notes:
    %       Preprocessing is fitted on the full spectrum, then the window is
    %       cut, so derivatives see the neighbouring variables. BestScore is
    %       optimistic after choosing among many windows; use nestedValidate for
    %       an honest error. With one response and a plain PLS the windows
    %       are cross-validated by the batched PLS1 engine (serial) where
    %       its cost model predicts a clear win over per-fold fits; fold
    %       Gram matrices then agree with the fits to about 1e-12 relative
    %       and deeper, collinear components are refitted exactly
    %       (docs/PERFORMANCE.md).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       result = patworks.modelSelection.intervalPLSSearch(cal.X, cal.Y, Width=50, ...
    %           Components=1:5, FoldIDs=folds, Metadata=cal.metadata(), NJobs=1);
    %       patworks.plot.regions(result, cal);
    %
    %   See also multiIntervalPLSSearch, intervalSteps, plsPathSearch,
    %       patworks.plot.regions

    arguments
        X {patworks.internal.mustBeDataInput}
        y = []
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
        options.Scoring = "auto"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.Direction {mustBeTextScalar, mustBeMember(options.Direction, ["auto", "minimize", "maximize"])} = "auto"
        options.ErrorAction {mustBeTextScalar, mustBeMember(options.ErrorAction, ["record", "error"])} = "record"
        options.Refit (1,1) {mustBeA(options.Refit, 'logical')} = true
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end
    if options.Aggregation == "auto"
        options.Aggregation = "pooled";
    end
    if (ischar(options.Scoring) || isstring(options.Scoring)) && strcmpi(options.Scoring, "auto")
        options.Scoring = "rmse";
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata);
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
