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
    %       X, Y     - spectra (rows = samples) and responses or class labels
    %                  (one row per sample). X may be a SpectralData D: Y is
    %                  then optional (D.Y), its axis reaches every fold (so
    %                  axis-unit steps such as RangeSelector select the same
    %                  region as fit(TEMPLATE, D)) and its SampleIDs are sliced
    %                  to each fold's rows
    %
    %   Options:
    %       Splits / FoldIDs - the CV design: makeSplits output, or one fold label
    %                        per row; give exactly one
    %       Scoring          - "auto" (default: "rmse" for regressors, "accuracy"
    %                        for classifiers), a metric name ("rmse", "sep", "r2",
    %                        "balancedAccuracy", "mcc", ...), "model" (the estimator's
    %                        own score method, R² for PLS) or a function f(Y, YP)
    %                        (f(Y, YP, W) with SampleWeights)
    %       Aggregation      - "auto" (default: "pooled", or "mean-fold" for
    %                        Scoring="model"), "pooled" (one score over all
    %                        held-out predictions: the classical RMSECV) or
    %                        "mean-fold" (mean of the fold scores)
    %       Groups           - group label per row; an error is raised if a fold has
    %                        a group in both training and test (it does not build
    %                        folds: use makeSplits(n, Method="group", Groups=g))
    %       SampleWeights    - one nonnegative weight per row, used in scoring
    %       Metadata         - struct passed to every fit and predict; SampleIDs
    %                        and column vectors with one entry per row are
    %                        sliced to each fold's rows like SampleMetadata
    %       SampleMetadata   - struct of per-row fields (one row per sample), sliced
    %                        to each fold's rows and added to Metadata
    %       ReturnModels     - keep each fold's fitted model (default false)
    %       ReturnIndices    - keep TrainIndices and TestIndices (default true)
    %       Seed             - fold k runs with the global stream seeded Seed+k-1
    %                        (default 2300); the caller's stream is restored
    %       NJobs            - "auto" (default: parallel folds when Parallel
    %                        Computing Toolbox is available), 1 for serial, or a
    %                        worker count
    %
    %   Result:
    %       Score                - the selected score (PooledScore or MeanScore)
    %       MeanScore, FoldScores - mean of the fold scores, and one per fold
    %       PooledScore          - score of all held-out predictions together
    %                            (named metrics, or "pooled")
    %       Scoring, Aggregation - the metric and rule used ("auto" resolved)
    %       OutOfFoldPredictions - one prediction per row (only when every row is
    %                            tested exactly once; [] otherwise)
    %       SplitPredictions     - predictions of each fold
    %       PooledTruth, PooledPredictions, PooledSampleIndices - all held-out
    %                            appearances in fold order
    %       Splits, TestCounts, IsPartition, FoldIDs, FittedModels, Execution,
    %       TrainIndices, TestIndices (ReturnIndices=true), Seed
    %       EMConverged          - one logical per fold: false when a PCA, PLS or
    %                            PLSDA stage with MissingX="em" (the model,
    %                            or any Pipeline step) stopped its imputation
    %                            at MaxIterations; true otherwise
    %       EMConvergence        - one row per fold and MissingX="em" stage
    %                            (0-by-1 without such stages): Fold, Stage,
    %                            Location, Model, NumComponents, Converged,
    %                            TerminationReason, NumIterations,
    %                            MaxIterations, LastRelativeChange,
    %                            Tolerance, NumMissing, MaxAbsImputed,
    %                            MaxAbsObserved
    %
    %   Notes:
    %       By default Score is the pooled RMSECV for regressors (lower is
    %       better) and the pooled accuracy for classifiers. Earlier releases
    %       defaulted to Scoring="model" (R² for PLS), Aggregation="mean-fold";
    %       pass both to get those numbers. With unequal folds the mean of fold
    %       RMSEs differs from the pooled RMSECV. With several responses a
    %       named metric is the mean of the per-response values, which mixes
    %       units (corn: four constituents); validate one response at a time,
    %       or pass Scoring=f(Y, YP) to weight them. See docs/VALIDATION.md.
    %       Y may contain NaN only when the model drops such rows itself
    %       (PLS, or a Pipeline ending in one, with MissingY="omit"): those
    %       rows are left out of every training fit and every score, but
    %       still get an out-of-fold prediction from their spectra.
    %       X may contain NaN only when the model fits with missing
    %       predictors: PCA, PLS or PLSDA with MissingX="em", or a Pipeline
    %       whose first step is such a model or a FittedImputer. The
    %       imputation is then learned on each training fold only, and the
    %       held-out rows with gaps are predicted by trimmed score regression
    %       (MissingX="tsr") from the fold's model. A fold whose imputation
    %       does not converge warns patworks:missing:NotConverged naming the
    %       fold, and is recorded in EMConverged and EMConvergence; the CV
    %       still returns its score. The searches (gridSearch, randomSearch)
    %       instead count such a candidate as failed. See docs/VALIDATION.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    %       pls = patworks.regression.PLS(NumComponents=4);
    %       cv = patworks.modelSelection.crossValidate(pls, cal, Splits=s, NJobs=1);
    %       model = fit(pls, cal);
    %       oof = {[], cv.OutOfFoldPredictions};
    %       patworks.plot.predicted(model, cal, cal, Predictions=oof, Names=["calibration" "cross-validation"]);
    %
    %   See also makeSplits, plsPathSearch, gridSearch, nestedValidate,
    %       patworks.plot.predicted

    arguments
        template
        X {patworks.internal.mustBeDataInput}
        y = []
        options.FoldIDs = []
        options.Splits = []
        options.Groups = []
        options.Scoring = "auto"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.SampleWeights = []
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.ReturnModels (1,1) {mustBeA(options.ReturnModels, 'logical')} = false
        options.ReturnIndices (1,1) {mustBeA(options.ReturnIndices, 'logical')} = true
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        % Internal (gridSearch, randomSearch): false leaves a non-converged
        % EM fold to the caller's candidate error instead of warning, on
        % parallel workers too. Not part of the documented interface.
        options.ReissueEMWarnings (1,1) {mustBeA(options.ReissueEMWarnings, 'logical')} = true
    end
    probe = template;
    if isa(template, 'function_handle') && isempty(y) && isa(X, 'patworks.SpectralData')
        probe = template();   % only to tell a classifier (labels) from a regressor
    end
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata, probe);
    X = patworks.modelSelection.internal.predictorMatrix(template, X);
    result = patworks.modelSelection.internal.runCVFolds(template, X, y, options, []);
end
