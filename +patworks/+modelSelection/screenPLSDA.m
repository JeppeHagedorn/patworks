function result = screenPLSDA(stages, components, X, y, options)
    %screenPLSDA - Screen many preprocessing combinations for PLS-DA and rank them
    %   RESULT = patworks.modelSelection.screenPLSDA(STAGES, COMPONENTS, X, LABELS)
    %   is screenPLS for classification: it builds every pipeline that takes
    %   one choice from each stage, adds PLS-DA with each LV count in
    %   COMPONENTS, cross-validates them all and ranks them by the
    %   cross-validated balanced error rate and the overfit ratio. Use it to
    %   explore many preprocessing combinations for a PLS-DA classifier; use
    %   plsdaPathSearch to compare a few chosen recipes, and gridSearch for
    %   SIMCA or SVM-DA settings.
    %
    %   Inputs:
    %       STAGES     - the stages, as in screenPLS: a struct with one field
    %                    per stage in the order the steps are applied
    %                    (stages.Scatter = {[], SNV(), MSC()}; [] = skip), a
    %                    cell row of stages, or a screeningPlan table
    %       COMPONENTS - LV counts to try, e.g. 1:8
    %       X          - spectra (rows = samples), or a SpectralData (axis to
    %                    every fold; LABELS default to its class column)
    %       LABELS     - one class label per sample (numbers, strings or
    %                    categorical); at least two classes
    %
    %   Options:
    %       Splits / FoldIDs - the CV design (default: stratified folds, at
    %                        most 5 and at most the size of the smallest
    %                        class; venetian folds on Groups when given). Every
    %                        class must be in every training set
    %       Exclude, Labels  - combinations to leave out and names for the
    %                        options, as in screeningPlan
    %       Choose           - which sweet-spot model ranks first:
    %                        "fewest-components" (default: fewest LVs, then
    %                        lowest balanced error) or "lowest-error"
    %       ErrorTolerance   - a model is in the sweet spot when its balanced
    %                        error is at most the lowest plus T, an ABSOLUTE
    %                        error rate (default 0.02 = two percentage points),
    %                        or "1se": one standard error of the fold balanced
    %                        errors of the lowest-error model
    %       MaxRatio         - sweet spot also needs RMSECV / RMSEC of the class
    %                        indicators <= this (default 1.25)
    %       TopK             - top-ranked models kept in ElitePool, plus the
    %                        Pareto models (default 25)
    %       Mode             - "grid" (default) or "random" (a seeded sample of
    %                        NumPipelines combinations)
    %       MaxPipelines     - "grid": error above this many pipelines (default
    %                        250000)
    %       NumPipelines     - "random": pipelines to draw (default 500)
    %       Seed             - seed of the "random" draw (default 2300)
    %       ModelOptions     - struct of PLSDA options (default Scale=false; not
    %                        NumComponents)
    %       Refit            - fit the top-ranked pipeline on all rows (default true)
    %       ErrorAction      - "record" (default: failed pipelines are marked) or
    %                        "error"
    %       Groups           - group per row; kept together in the default folds,
    %                        error if given folds split a group
    %       SampleWeights    - one nonnegative weight per row, used in the error
    %                        rates (weights count within each class)
    %       Metadata         - struct passed to the steps (e.g. XAxis)
    %       SampleMetadata   - per-row fields sliced to each fold
    %       NJobs            - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       Models           - one row per pipeline and LV count: ModelID,
    %                          PipelineID, one categorical column per stage, any
    %                          extra plan columns, Recipe, NumComponents,
    %                          NumVariables, ErrorRateCal, ErrorRateCV,
    %                          BalancedErrorCV, AccuracyCV, BalancedAccuracyCV,
    %                          RMSEC, RMSECV (of the class indicators), Ratio,
    %                          IsPareto, InSweetSpot, Rank, Status, ...
    %       BestModelID      - rank 1: sweet spot first, then the Choose rule
    %       MinErrorModelID  - the model with the lowest balanced error
    %       BestEstimator    - fitted Pipeline ending in PLSDA ([] if Refit=false)
    %       ElitePool        - ModelID, SupportMasks, OutOfFoldPredictions (class
    %                          labels) and ConsensusFrequency
    %       Thresholds       - MaxRatio, ErrorTolerance (the value used), Rule,
    %                          ErrorStandardError, MinError, ErrorLimit
    %       Classes          - the classes, sorted as PLSDA sorts them
    %       Task, ScoreColumn - "classification" and "BalancedErrorCV"
    %       Summary, Plan, StageNames, StageLabels, Splits, Execution and the
    %       other fields of screenPLS
    %
    %   Notes:
    %       Each model is the pipeline reconstructScreenedPipeline returns:
    %       its steps and PLSDA, which fits PLS to 0/1 class indicators and
    %       assigns the nearest class centroid in score space. The steps
    %       receive the class labels, as in a Pipeline. The overfit ratio uses
    %       the indicator predictions, because a calibration error rate is
    %       often zero. The lowest error of a screen is a selection score:
    %       estimate the error of the whole screen with nestedValidate or a
    %       test set. Guide: docs/MODEL_SELECTION.md.
    %
    %   Example:
    %       [X, origin] = patworks.datasets.loadCoffee(Output="matrix");
    %       stages = struct();
    %       stages.Derivative = {[], patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)};
    %       stages.Scatter = {[], patworks.preprocessing.SNV()};
    %       result = patworks.modelSelection.screenPLSDA(stages, 1:5, X, origin, NJobs=1);
    %       disp(result.Summary)
    %       groupsummary(result.Models, "Scatter", "min", "BalancedErrorCV")
    %       patworks.plot.screening(result, ColorBy="Scatter");
    %
    %   See also screenPLS, screeningPlan, plsdaPathSearch,
    %       reconstructScreenedPipeline, nestedValidate,
    %       patworks.classification.PLSDA, patworks.plot.screening

    arguments
        stages {mustBeNonempty}
        components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeNonempty, mustBeInteger, mustBePositive}
        X {patworks.internal.mustBeDataInput}
        y = []
        options.Splits = []
        options.FoldIDs = []
        options.Groups = []
        options.Mode (1,1) string {mustBeMember(options.Mode, ["grid", "random"])} = "grid"
        options.MaxPipelines double {mustBeScalarOrEmpty, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
        options.NumPipelines double {mustBeScalarOrEmpty, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
        options.Exclude = []
        options.Labels = struct()
        options.Choose (1,1) string {mustBeMember(options.Choose, ["fewest-components", "lowest-error"])} = "fewest-components"
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeFinite} = 2300
        options.MaxRatio (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 1.25
        options.ErrorTolerance = 0.02
        options.TopK (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 25
        options.ModelOptions (1,1) struct = struct()
        options.ErrorAction (1,1) string {mustBeMember(options.ErrorAction, ["record", "error"])} = "record"
        options.Metadata (1,1) struct = struct()
        options.SampleMetadata (1,1) struct = struct()
        options.SampleWeights = []
        options.Refit (1,1) logical = true
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    result = patworks.modelSelection.internal.runScreen("classification", stages, components, X, y, options);
end
