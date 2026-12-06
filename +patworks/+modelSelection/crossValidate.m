function result = crossValidate(template, X, y, options)
    %crossValidate - Cross-validate one model or pipeline on given folds
    %   RESULT = patworks.modelSelection.crossValidate(TEMPLATE, X, Y, Splits=S)
    %   refits a fresh copy of the unfitted TEMPLATE on the training rows of
    %   every fold, predicts the held-out rows and scores them. Everything in
    %   TEMPLATE (a Pipeline's preprocessing included) is learned inside each
    %   training fold only, so the score is free of leakage. Use it to get the
    %   RMSECV and the out-of-fold predictions of one fixed model; use
    %   plsPathSearch to choose the number of LVs, gridSearch to tune other
    %   settings, and nestedValidate to validate a whole search.
    %
    %   Inputs:
    %       TEMPLATE - unfitted estimator or Pipeline, or a function @() that
    %                  returns a fresh one
    %       X, Y     - spectra (numeric, rows = samples) and responses or class
    %                  labels (one row per sample)
    %
    %   Options:
    %       Splits / FoldIDs - the CV design: makeSplits output, or one fold label
    %                        per row; give exactly one
    %       Scoring          - "model" (default: the estimator's own score method,
    %                        R² for PLS), a metric name ("rmse", "sep", "r2",
    %                        "accuracy", ...) or a function f(Y, YP) (f(Y, YP, W)
    %                        with SampleWeights)
    %       Aggregation      - "mean-fold" (default: mean of the fold scores) or
    %                        "pooled" (one score over all held-out predictions;
    %                        not with "model")
    %       Groups           - group label per row; an error is raised if a fold has
    %                        a group in both training and test (it does not build
    %                        folds: use makeSplits(Method="group"))
    %       SampleWeights    - one nonnegative weight per row, used in scoring
    %       Metadata         - struct passed unchanged to every fit and predict
    %       SampleMetadata   - struct of per-row fields (one row per sample), sliced
    %                        to each fold's rows and added to Metadata
    %       ReturnModels     - keep each fold's fitted model (default false)
    %       ReturnIndices    - keep TrainIndices and TestIndices (default false)
    %       Seed             - fold k runs with the global stream seeded Seed+k-1
    %                        (default 2300); the caller's stream is restored
    %       NJobs            - "auto" (default: parallel folds when Parallel
    %                        Computing Toolbox is available), 1 for serial, or a
    %                        worker count
    %
    %   Result:
    %       Score                - the selected score (MeanScore or PooledScore)
    %       MeanScore, FoldScores - mean of the fold scores, and one per fold
    %       PooledScore          - score of all held-out predictions together
    %                            (named metrics, or "pooled")
    %       OutOfFoldPredictions - one prediction per row (only when every row is
    %                            tested exactly once; [] otherwise)
    %       SplitPredictions     - predictions of each fold
    %       PooledTruth, PooledPredictions, PooledSampleIndices - all held-out
    %                            appearances in fold order
    %       Splits, TestCounts, IsPartition, FoldIDs, FittedModels, Execution
    %
    %   Notes:
    %       The default Scoring="model" gives R² for PLS (higher is better), not
    %       RMSE; ask for Scoring="rmse" for the RMSECV. With unequal folds the
    %       mean of fold RMSEs differs from the classical pooled RMSECV
    %       (Aggregation="pooled"). See docs/VALIDATION.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    %       pls = patworks.regression.PLS(NumComponents=4);
    %       cv = patworks.modelSelection.crossValidate(pls, cal.X, cal.Y, Splits=s, Scoring="rmse", NJobs=1);
    %       model = fit(pls, cal);
    %       oof = {[], cv.OutOfFoldPredictions};
    %       patworks.plot.predicted(model, cal, cal, Predictions=oof, Names=["calibration" "cross-validation"]);
    %
    %   See also makeSplits, plsPathSearch, gridSearch, nestedValidate,
    %       patworks.plot.predicted

    arguments
        template
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y
        options.FoldIDs = []
        options.Splits = []
        options.Groups = []
        options.Scoring = "model"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["mean-fold", "pooled"])} = "mean-fold"
        options.SampleWeights = []
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.ReturnModels (1,1) {mustBeA(options.ReturnModels, 'logical')} = false
        options.ReturnIndices (1,1) {mustBeA(options.ReturnIndices, 'logical')} = false
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
    end
    X = patworks.internal.matrix(X);
    result = patworks.modelSelection.internal.runCVFolds(template, X, y, options, []);
end
