function result = plsPathSearch(prefixFactory, candidates, components, X, y, options)
    %plsPathSearch - Choose preprocessing and the number of PLS components by cross-validation
    %   RESULT = patworks.modelSelection.plsPathSearch(FACTORY, CANDIDATES, COMPONENTS, X, Y, Splits=S)
    %   cross-validates every preprocessing candidate with each number of
    %   latent variables in COMPONENTS and returns the best combination,
    %   refitted on all rows. In each fold the preprocessing is fitted once on
    %   the training rows and one PLS model with max(COMPONENTS) LVs gives the
    %   predictions of all smaller counts, so this is far faster than
    %   gridSearch. Use it when you have fixed a few preprocessing recipes and
    %   want the number of LVs; use screenPLS for many preprocessing
    %   combinations, gridSearch for other settings, intervalPLSSearch for
    %   spectral windows and plsdaPathSearch for classification.
    %
    %   Inputs:
    %       FACTORY    - @(c) returning an unfitted preprocessing step or Pipeline
    %                    for candidate c, or [] for no preprocessing
    %       CANDIDATES - struct array, one element per recipe (passed to FACTORY);
    %                    struct() for a single recipe
    %       COMPONENTS - LV counts to try, e.g. 1:10
    %       X, Y       - calibration spectra (rows = samples) and responses; X
    %                    may be a SpectralData (Y optional): its axis reaches
    %                    every fold and its SampleIDs are sliced, as in
    %                    crossValidate
    %
    %   Options:
    %       Splits / FoldIDs - the CV design (makeSplits output or a fold per row);
    %                        exactly one is required
    %       Scoring          - regression metric name (default "auto" = "rmse") or f(Y, YP);
    %                        see patworks.metrics.evaluate
    %       ScoreTolerance   - choose the fewest LVs whose score is within T of the
    %                        best, as an ABSOLUTE difference in score units (e.g.
    %                        0.1 for 0.1 mg of RMSECV; not a fraction). Default
    %                        none: the best score wins
    %       Direction        - "auto" (default: from the metric), "minimize" or
    %                        "maximize"; required for a scoring function
    %       Aggregation      - "auto" (default, = "pooled": one score over all held-out
    %                        predictions, the classical RMSECV) or "mean-fold"
    %                        (mean of the fold scores)
    %       ModelOptions     - struct of PLS options (not NumComponents), e.g.
    %                        struct('Scale', true) to autoscale (default: the
    %                        PLS defaults, Scale=false)
    %       Refit            - refit the chosen model on all rows (default true)
    %       ErrorAction      - "record" (default: failed rows are marked and
    %                        skipped) or "error"
    %       Groups           - group per row; error if a fold splits a group
    %                        (build group folds with makeSplits(Method="group"))
    %       SampleWeights    - one nonnegative weight per row, used in scoring
    %       Metadata, SampleMetadata - passed to fit and predict as in crossValidate
    %       Seed             - fold k runs with the global stream seeded Seed+k-1,
    %                        as in crossValidate (default 2300)
    %       NJobs            - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       BestEstimator      - Pipeline({prefix, PLS}) (or PLS alone) fitted on all
    %                            rows, ready for predict ([] if Refit=false)
    %       BestNumComponents  - chosen LV count; BestPreprocessingIndex its recipe
    %       BestScore, BestCV  - its score and crossValidate-style result (with
    %                            OutOfFoldPredictions)
    %       Results            - one row per recipe and LV count: PreprocessingCandidate,
    %                            NumComponents, Parameters, MeanScore, PooledScore,
    %                            SelectionScore, Rank, Status, ErrorIdentifier, ...
    %       OptimalIndex, OptimalNumComponents, OptimalScore - the numerically
    %                            best row (differs from Best* with ScoreTolerance)
    %       AtUpperComponentLimit - true if the choice is max(COMPONENTS): extend it
    %       BestIndex, BestParameters, Direction, Work, Execution
    %
    %   Notes:
    %       The search PLS centres but does not scale the variables (Scale=false,
    %       as PLS(), screenPLS and bootstrapPLS); put scaling in FACTORY or
    %       pass ModelOptions=struct('Scale', true). screenPLS's RMSECVTolerance
    %       is a fraction of the best RMSECV, while ScoreTolerance here is an
    %       absolute difference. LV counts larger than a training fold allows
    %       are recorded as failed. BestScore is optimistic; use nestedValidate
    %       for an honest error of the whole selection. With one response, a
    %       plain PLS and no or row-wise stateless preprocessing, all folds of
    %       a recipe are solved in one batched run (serial; equal to per-fold
    %       fits to round-off; docs/PERFORMANCE.md). See
    %       docs/MODEL_SELECTION.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       windows = struct('Window', {7, 11, 15});
    %       factory = @(c) patworks.preprocessing.SavGol(Window=c.Window, PolyOrder=2, Derivative=1);
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       result = patworks.modelSelection.plsPathSearch(factory, windows, 1:8, cal, Splits=s, ScoreTolerance=0.05, NJobs=1);
    %       patworks.plot.cvCurve(result, cal);
    %
    %   See also screenPLS, gridSearch, plsdaPathSearch, nestedValidate,
    %       patworks.plot.cvCurve

    arguments
        prefixFactory (1,1) {mustBeA(prefixFactory, 'function_handle')}
        candidates {mustBeA(candidates, 'struct'), mustBeVector, mustBeNonempty}
        components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeNonempty, mustBeInteger, mustBePositive}
        X {patworks.internal.mustBeDataInput}
        y = []
        options.Splits = []
        options.Groups = []
        options.FoldIDs = []
        options.ModelOptions (1,1) {mustBeA(options.ModelOptions, 'struct')} = struct()
        options.Scoring = "auto"
        options.ScoreTolerance double {mustBeReal, mustBeFinite, mustBeNonnegative} = []
        options.Direction {mustBeTextScalar, mustBeMember(options.Direction, {'auto', 'minimize', 'maximize'})} = 'auto'
        options.ErrorAction {mustBeTextScalar, mustBeMember(options.ErrorAction, {'record', 'error'})} = 'record'
        options.Refit (1,1) {mustBeA(options.Refit, 'logical')} = true
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end
    if options.Aggregation == "auto"
        options.Aggregation = "pooled";
    end
    if (ischar(options.Scoring) || isstring(options.Scoring)) && strcmpi(options.Scoring, "auto")
        options.Scoring = "rmse";
    end
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata);
    X = patworks.internal.matrix(X);
    y = patworks.regression.internal.responseMatrix(y, size(X, 1));
    result = patworks.modelSelection.internal.componentPathSearch( ...
        prefixFactory, candidates, components, X, y, options, ...
        @patworks.regression.PLS, "plsPathSearch");
end
