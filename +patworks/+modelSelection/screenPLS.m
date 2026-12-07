function result = screenPLS(stages, components, X, y, options)
    %screenPLS - Screen many preprocessing combinations for PLS and rank them
    %   RESULT = patworks.modelSelection.screenPLS(STAGES, COMPONENTS, X, Y)
    %   builds every pipeline that takes one choice from each stage (for
    %   example smoothing, then scatter correction, then scaling, then
    %   variable selection), adds PLS with each LV count in COMPONENTS,
    %   cross-validates them all and ranks them by RMSECV and overfit ratio
    %   (RMSECV / RMSEC). Use it to explore hundreds to thousands of
    %   preprocessing combinations at once; use plsPathSearch to compare a few
    %   chosen recipes, and gridSearch for other models.
    %
    %   Inputs:
    %       STAGES     - the stages, in the order the steps are applied: a
    %                    struct with one field per stage (the field names
    %                    become columns of RESULT.Models), e.g.
    %                        stages.Smoothing = {[], stepGrid(@SavGol, ...)};
    %                        stages.Scatter   = {[], SNV(), MSC()};
    %                    or a cell row of stages (named Stage1, Stage2, ...).
    %                    Each stage lists unfitted steps; [] means "skip this
    %                    stage". STAGES may also be a table from screeningPlan,
    %                    to screen exactly the pipelines it lists
    %       COMPONENTS - LV counts to try, e.g. 1:10
    %       X, Y       - calibration spectra (rows = samples) and responses; X may
    %                    be a SpectralData (Y optional; axis to every fold,
    %                    SampleIDs sliced per fold)
    %
    %   Options:
    %       Splits / FoldIDs - the CV design (default: 5 venetian folds, on Groups
    %                        when given)
    %       Exclude, Labels  - combinations to leave out and names for the
    %                        options, as in screeningPlan, e.g.
    %                        Exclude=@(c) c.Scatter == "None" && c.Scaling == "AutoScale"
    %       Choose           - which sweet-spot model ranks first:
    %                        "fewest-components" (default: fewest LVs, then
    %                        lowest RMSECV) or "lowest-rmsecv" (lowest RMSECV,
    %                        then lowest ratio, then fewest LVs; the rule up to
    %                        0.20)
    %       RMSECVTolerance  - a model is in the sweet spot when its RMSECV is at
    %                        most (1 + T) times the lowest RMSECV: T is a
    %                        FRACTION (default 0.05 = within 5 %), not an
    %                        absolute value. "1se": within one standard error
    %                        (std / sqrt(K)) of the K fold RMSEs of the
    %                        lowest-RMSECV model
    %       MaxRatio         - sweet spot also needs RMSECV / RMSEC <= this
    %                        (default 1.25)
    %       TopK             - number of top-ranked models kept with out-of-fold
    %                        predictions in ElitePool, plus the Pareto models
    %                        (default 25)
    %       Mode             - "grid" (default: every combination) or "random"
    %                        (a seeded sample of NumPipelines combinations); with
    %                        a plan, "random" draws NumPipelines of its rows
    %       MaxPipelines     - "grid": error above this many pipelines (default
    %                        250000)
    %       NumPipelines     - "random": pipelines to draw (default 500; up to
    %                        0.20 MaxPipelines set it, which still works)
    %       Seed             - seed of the "random" draw (default 2300)
    %       ModelOptions     - struct of PLS options (default Scale=false; not
    %                        NumComponents)
    %       Refit            - fit the top-ranked pipeline on all rows (default true)
    %       ErrorAction      - "record" (default: failed pipelines are marked) or
    %                        "error"
    %       Groups           - group per row; kept together in the default folds,
    %                        error if given folds split a group
    %       SampleWeights    - one nonnegative weight per row, used in the errors
    %       Metadata         - struct passed to the steps (e.g. XAxis); its XAxis
    %                        also labels intervals and ElitePool.XAxis
    %       SampleMetadata   - per-row fields sliced to each fold
    %       NJobs            - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       Models           - one row per pipeline and LV count: ModelID,
    %                          PipelineID, one categorical column per stage (the
    %                          label of the option used, "None" when skipped),
    %                          any extra columns of a plan, Recipe, Family,
    %                          VarSelection, NumComponents, NumVariables, RMSEC,
    %                          RMSECV, Ratio, R2Cal, R2CV, BiasCV, SEPCV, SyxCV,
    %                          SlopeCV, IsPareto, InSweetSpot, Rank, Status,
    %                          ErrorIdentifier, ErrorMessage
    %       BestModelID      - rank 1: sweet spot first, then the Choose rule
    %       MinRMSECVModelID - the model with the lowest RMSECV
    %       BestEstimator    - fitted Pipeline of BestModelID ([] if Refit=false)
    %       ElitePool        - ModelID, SupportMasks, OutOfFoldPredictions and
    %                          ConsensusFrequency (how often each variable is kept)
    %       Thresholds       - MaxRatio, RMSECVTolerance (the fraction used),
    %                          Rule ("fraction" or "1se"), RMSECVStandardError,
    %                          MinRMSECV, RMSECVLimit
    %       Plan             - the screened pipelines, as screeningPlan returns
    %       StageNames, StageLabels - stage names and the labels of their options
    %       Summary          - one paragraph: what was screened and chosen
    %       Results, BestIndex - the Models table and BestModelID under the
    %                          names every other search uses
    %       BestScore, BestNumComponents - RMSECV and LV count of BestModelID
    %       Scoring, Direction - "rmse" and "minimize" (as in plsPathSearch)
    %       Seed, Choose     - the options used
    %       NumModels, NumPipelines, Splits, StageCells, ChoiceMatrix,
    %       StageOrder, Execution
    %
    %   Notes:
    %       The lowest RMSECV of a screen is a selection score: with many
    %       pipelines some of its advantage is luck in these folds. Estimate
    %       the error of the whole screen with nestedValidate or a test set.
    %       RMSECV here pools all held-out predictions (classical RMSECV), as
    %       plsPathSearch does by default; plsPathSearch's ScoreTolerance is
    %       absolute, RMSECVTolerance here is a fraction. PLS does not scale
    %       the variables by default here (Scale=false, as in the other
    %       searches), so put any scaling in a stage. Steps that learn from
    %       data are fitted inside each training fold; steps that work on each
    %       spectrum alone (SNV, SavGol, fixed selectors, steps whose isRowWise
    %       is true) are applied once. If no model meets MaxRatio, the Pareto
    %       models within the RMSECV limit form the sweet spot. Use
    %       reconstructScreenedPipeline to rebuild any other model.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       stages = struct();
    %       stages.Scatter = {[], patworks.preprocessing.SNV()};
    %       stages.Derivative = {[], patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
    %           Window=[7 11 15], PolyOrder=2, Derivative=[1 2])};
    %       result = patworks.modelSelection.screenPLS(stages, 1:6, cal, NJobs=1);
    %       groupsummary(result.Models, "Scatter", "min", "RMSECV")
    %       patworks.plot.screening(result, ColorBy="Scatter");
    %
    %   See also screeningPlan, stepGrid, intervalSteps,
    %       reconstructScreenedPipeline, plsPathSearch, nestedValidate,
    %       patworks.plot.screening, patworks.plot.searchPath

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
        options.Choose (1,1) string {mustBeMember(options.Choose, ["fewest-components", "lowest-rmsecv"])} = "fewest-components"
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeFinite} = 2300
        options.MaxRatio (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 1.25
        options.RMSECVTolerance = 0.05
        options.TopK (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 25
        options.ModelOptions (1,1) struct = struct()
        options.ErrorAction (1,1) string {mustBeMember(options.ErrorAction, ["record", "error"])} = "record"
        options.Metadata (1,1) struct = struct()
        options.SampleMetadata (1,1) struct = struct()
        options.SampleWeights = []
        options.Refit (1,1) logical = true
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    result = patworks.modelSelection.internal.runScreen("regression", stages, components, X, y, options);
end
