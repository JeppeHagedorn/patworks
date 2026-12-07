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

    started = tic;
    [toleranceRule, toleranceFraction] = resolveTolerance(options.RMSECVTolerance);
    callerStream = RandStream.getGlobalStream();
    callerState = callerStream.State;
    restoreCaller = onCleanup(@() restoreStream(callerStream, callerState));
    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>

    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata);
    X = patworks.internal.matrix(X);
    [nSamples, nFeatures] = size(X);
    yMat = patworks.regression.internal.responseMatrix(y, nSamples);

    components = reshape(double(components), 1, []);
    if numel(unique(components)) ~= numel(components)
        error('patworks:modelSelection:DuplicateComponents', ...
            'Component counts must be distinct.');
    end
    if any(strcmpi(fieldnames(options.ModelOptions), 'NumComponents'))
        error('patworks:modelSelection:PathModelOptions', ...
            'Specify latent-variable counts through COMPONENTS, not ModelOptions.');
    end

    % Default PLS Scale=false because scaling is explicitly controlled in stages
    modelOpts = options.ModelOptions;
    if ~isfield(modelOpts, 'Scale')
        modelOpts.Scale = false;
    end
    modelArgs = namedargs2cell(modelOpts);
    prototype = patworks.regression.PLS(modelArgs{:});
    newModel = @(count) patworks.regression.PLS(modelArgs{:}, NumComponents=count);

    % Resolve and validate CV splits (strictly checking Groups for zero leakage!)
    if isempty(options.Splits) && isempty(options.FoldIDs)
        if isempty(options.Groups)
            splits = patworks.modelSelection.makeSplits(nSamples, Method="venetian", NumFolds=5);
        else
            nG = numel(unique(options.Groups(:)));
            splits = patworks.modelSelection.makeSplits( ...
                nSamples, Method="venetian", NumFolds=min(5, nG), Groups=options.Groups);
        end
        [~, ~, ~, ~] = patworks.modelSelection.internal.resolveSplits(splits, [], nSamples);
    else
        [splits, ~, ~, ~] = patworks.modelSelection.internal.resolveSplits( ...
            options.Splits, options.FoldIDs, nSamples);
    end
    patworks.modelSelection.internal.checkSplitGroups(splits, options.Groups, nSamples);

    weights = [];
    if ~isempty(options.SampleWeights)
        weights = patworks.metrics.internal.weights(options.SampleWeights, nSamples);
    end

    % List the pipelines (a screeningPlan table), then compile them into a
    % shared prefix tree and work units
    [planTable, totalCombinations] = resolvePlan(stages, options);
    plan = patworks.modelSelection.internal.compileScreeningTree(planTable, options.Metadata);

    sampleNames = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, [], nSamples);
    fullMeta = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, (1:nSamples).', sampleNames);
    nFolds = numel(splits);
    trainMetaCell = cell(1, nFolds);
    testMetaCell = cell(1, nFolds);
    for f = 1:nFolds
        trainMetaCell{f} = patworks.modelSelection.internal.sliceMetadata( ...
            options.Metadata, options.SampleMetadata, splits(f).TrainIndices, sampleNames);
        testMetaCell{f} = patworks.modelSelection.internal.sliceMetadata( ...
            options.Metadata, options.SampleMetadata, splits(f).TestIndices, sampleNames);
    end

    pooledIndices = vertcat(splits.TestIndices);   % every repeat of a repeated design
    cfg = struct( ...
        'FastIKPLS', isnumeric(prototype.Algorithm), ...
        'Scale', prototype.Scale, ...
        'Algorithm', prototype.Algorithm, ...
        'DType', prototype.DType, ...
        'NewModel', newModel, ...
        'ErrorAction', options.ErrorAction, ...
        'Weights', weights, ...
        'FullMeta', fullMeta, ...
        'TrainMeta', {trainMetaCell}, ...
        'TestMeta', {testMetaCell}, ...
        'PooledIndices', pooledIndices);

    nUnits = numel(plan.WorkUnits);
    nPipes = plan.NumPipelines;
    nComp = numel(components);
    nModels = nPipes * nComp;

    workEst = double(nPipes) * double(nFolds + 1) * double(numel(X)) * min(max(components), min(nSamples, nFeatures));
    execution = patworks.internal.parallelPlan( ...
        nUnits, NJobs=options.NJobs, WorkEstimate=workEst, TaskName="screenPLS prefix subtrees");

    unitOrder = rankWorkUnitsByWeight(plan, execution);
    if execution.Method == "parallel"
        shared = patworks.internal.poolConstant( ...
            struct('Plan', plan, 'X', X, 'Y', yMat, 'Splits', splits, ...
            'Components', components, 'Cfg', cfg), execution);
        unitOutputs = patworks.internal.executeTasks( ...
            @(uIdx) patworks.modelSelection.internal.evaluateScreeningUnit( ...
                uIdx, shared.Value.Plan, shared.Value.X, shared.Value.Y, ...
                shared.Value.Splits, shared.Value.Components, shared.Value.Cfg), ...
            execution, unitOrder);
    else
        unitOutputs = cell(nUnits, 1);
        for uIdx = 1:nUnits
            unitOutputs{uIdx} = patworks.modelSelection.internal.evaluateScreeningUnit( ...
                uIdx, plan, X, yMat, splits, components, cfg);
        end
    end

    % Assemble compact `Models` table (nModels rows = nPipes x nComp)
    pipeResultsByPipe = cell(nPipes, 1);
    for uIdx = 1:nUnits
        uOut = unitOutputs{uIdx};
        for j = 1:numel(uOut.PipeIndices)
            pipeResultsByPipe{uOut.PipeIndices(j)} = uOut.PipeResults{j};
        end
    end

    modelID = (1:nModels).';
    pipelineID = repelem((1:nPipes).', nComp, 1);
    numComponentsCol = repmat(components(:), nPipes, 1);
    recipeCol = repelem(plan.PipeRecipe, nComp, 1);
    familyCol = repelem(plan.PipeFamily, nComp, 1);
    varSelCol = repelem(plan.PipeVarSel, nComp, 1);

    numVarsCol = nan(nModels, 1);
    rmsecCol = nan(nModels, 1);
    rmsecvCol = nan(nModels, 1);
    ratioCol = nan(nModels, 1);
    r2CalCol = nan(nModels, 1);
    r2CVCol = nan(nModels, 1);
    biasCVCol = nan(nModels, 1);
    sepCVCol = nan(nModels, 1);
    syxCVCol = nan(nModels, 1);
    slopeCVCol = nan(nModels, 1);
    statusCol = repmat("failed", nModels, 1);
    errIDCol = strings(nModels, 1);
    errMsgCol = strings(nModels, 1);

    for p = 1:nPipes
        rows = (p - 1) * nComp + (1:nComp);
        pr = pipeResultsByPipe{p};
        numVarsCol(rows) = pr.NumVariables;
        rmsecCol(rows) = pr.RMSEC;
        rmsecvCol(rows) = pr.RMSECV;
        ratioCol(rows) = pr.Ratio;
        r2CalCol(rows) = pr.R2Cal;
        r2CVCol(rows) = pr.R2CV;
        biasCVCol(rows) = pr.BiasCV;
        sepCVCol(rows) = pr.SEPCV;
        syxCVCol(rows) = pr.SyxCV;
        slopeCVCol(rows) = pr.SlopeCV;
        statusCol(rows) = pr.Status;
        errIDCol(rows) = pr.ErrorIdentifier;
        errMsgCol(rows) = pr.ErrorMessage;
    end

    passed = statusCol == "passed" & isfinite(rmsecvCol) & isfinite(ratioCol);
    if ~any(passed)
        error('patworks:modelSelection:NoSuccessfulCandidates', ...
            'All %d screened models failed. First failure [%s]: %s', ...
            nModels, errIDCol(1), errMsgCol(1));
    end

    % Pareto front on (RMSECV, max(1, Ratio)) and the sweet spot
    isPareto = computeParetoFrontier(rmsecvCol, max(1.0, ratioCol), numComponentsCol, passed);
    passedIdx = find(passed);
    [~, minIdxLocal] = min(rmsecvCol(passedIdx));
    minRMSECVModelID = passedIdx(minIdxLocal);
    minRMSECV = rmsecvCol(minRMSECVModelID);
    standardError = NaN;
    if toleranceRule == "1se"
        pr = pipeResultsByPipe{pipelineID(minRMSECVModelID)};
        cMin = mod(minRMSECVModelID - 1, nComp) + 1;
        standardError = foldStandardError(pr.OOFTensor, cMin, yMat, splits, weights);
        rmsecvCeiling = minRMSECV + standardError;
        if minRMSECV > 0
            toleranceFraction = standardError / minRMSECV;
        else
            toleranceFraction = 0;
        end
    else
        rmsecvCeiling = minRMSECV * (1 + toleranceFraction);
    end
    inSweetSpot = passed & rmsecvCol <= rmsecvCeiling & ratioCol <= options.MaxRatio;
    if ~any(inSweetSpot)
        % No model meets MaxRatio: the Pareto models within the RMSECV limit
        inSweetSpot = isPareto & rmsecvCol <= rmsecvCeiling;
    end

    % Rank passed models: the sweet spot first, then the Choose rule
    ranks = inf(nModels, 1);
    if options.Choose == "fewest-components"
        keys = [double(~inSweetSpot(passedIdx)), numComponentsCol(passedIdx), ...
            rmsecvCol(passedIdx), max(1.0, ratioCol(passedIdx)), passedIdx];
    else
        keys = [double(~inSweetSpot(passedIdx)), rmsecvCol(passedIdx), ...
            max(1.0, ratioCol(passedIdx)), numComponentsCol(passedIdx), passedIdx];
    end
    [~, sortOrd] = sortrows(keys);
    ranks(passedIdx(sortOrd)) = (1:numel(passedIdx)).';
    bestModelID = passedIdx(sortOrd(1));

    modelsTable = table( ...
        modelID, pipelineID, recipeCol, familyCol, varSelCol, ...
        numComponentsCol, numVarsCol, rmsecCol, rmsecvCol, ratioCol, ...
        r2CalCol, r2CVCol, biasCVCol, sepCVCol, syxCVCol, slopeCVCol, ...
        isPareto, inSweetSpot, ranks, statusCol, errIDCol, errMsgCol, ...
        'VariableNames', { ...
            'ModelID', 'PipelineID', 'Recipe', 'Family', 'VarSelection', ...
            'NumComponents', 'NumVariables', 'RMSEC', 'RMSECV', 'Ratio', ...
            'R2Cal', 'R2CV', 'BiasCV', 'SEPCV', 'SyxCV', 'SlopeCV', ...
            'IsPareto', 'InSweetSpot', 'Rank', 'Status', 'ErrorIdentifier', 'ErrorMessage'});
    modelsTable = addPlanColumns(modelsTable, plan, planTable, nComp);

    % Retain ElitePool (TopK ranked + Pareto frontier) with SupportMask & OOF predictions
    eliteCandidates = unique([passedIdx(sortOrd(1:min(options.TopK, numel(sortOrd)))); find(isPareto)], 'stable');
    nElite = numel(eliteCandidates);
    supportMasks = false(nElite, nFeatures);
    oofPredictions = cell(nElite, 1);
    qTargets = size(yMat, 2);
    for e = 1:nElite
        mID = eliteCandidates(e);
        pID = pipelineID(mID);
        cIdx = mod(mID - 1, nComp) + 1;
        pr = pipeResultsByPipe{pID};
        if ~isempty(pr.SupportIndices) && max(pr.SupportIndices) <= nFeatures
            supportMasks(e, double(pr.SupportIndices)) = true;
        elseif pr.NumVariables == nFeatures
            supportMasks(e, :) = true;
        end
        if ~isempty(pr.OOFTensor)
            % One row per sample; in a repeated design the last repeat, as
            % OutOfFoldPredictions of crossValidate.
            pooledPredictions = reshape(pr.OOFTensor(cIdx, :, :), numel(pooledIndices), qTargets);
            oofPredictions{e} = nan(nSamples, qTargets);
            oofPredictions{e}(pooledIndices, :) = pooledPredictions;
        end
    end

    % Compute variable-inclusion consensus across sweet-spot / elite pool
    consensusFrequency = mean(double(supportMasks), 1);
    xAxis = 1:nFeatures;
    if isfield(options.Metadata, 'XAxis') && isnumeric(options.Metadata.XAxis) && ...
            numel(options.Metadata.XAxis) == nFeatures
        xAxis = reshape(double(options.Metadata.XAxis), 1, []);
    end

    elitePool = struct( ...
        'ModelID', eliteCandidates(:), ...
        'SupportMasks', supportMasks, ...
        'OutOfFoldPredictions', {oofPredictions}, ...
        'ConsensusFrequency', consensusFrequency, ...
        'XAxis', xAxis);

    % Reconstruct and optionally fit the recommended `BestEstimator`
    bestEstimator = [];
    if options.Refit
        stub = struct( ...
            'Models', modelsTable, ...
            'StageCells', {plan.StageCells}, ...
            'ChoiceMatrix', plan.ChoiceMatrix, ...
            'StageOrder', plan.StageOrder, ...
            'ModelOptions', modelOpts);
        unfittedBest = patworks.modelSelection.reconstructScreenedPipeline(stub, bestModelID);
        bestEstimator = unfittedBest.fit(X, yMat, Metadata=fullMeta);
    end

    result = struct( ...
        'Models', modelsTable, ...
        'Results', modelsTable, ...
        'BestIndex', bestModelID, ...
        'BestScore', rmsecvCol(bestModelID), ...
        'BestNumComponents', numComponentsCol(bestModelID), ...
        'Scoring', "rmse", ...
        'Direction', "minimize", ...
        'Seed', options.Seed, ...
        'BestModelID', bestModelID, ...
        'MinRMSECVModelID', minRMSECVModelID, ...
        'BestEstimator', bestEstimator, ...
        'ElitePool', elitePool, ...
        'Thresholds', struct( ...
            'MaxRatio', options.MaxRatio, ...
            'RMSECVTolerance', toleranceFraction, ...
            'Rule', toleranceRule, ...
            'RMSECVStandardError', standardError, ...
            'MinRMSECV', minRMSECV, ...
            'RMSECVLimit', rmsecvCeiling), ...
        'Choose', options.Choose, ...
        'NumModels', nModels, ...
        'NumPipelines', nPipes, ...
        'TotalGridPipelines', totalCombinations, ...
        'Components', components, ...
        'Mode', options.Mode, ...
        'Splits', splits, ...
        'Groups', options.Groups(:), ...
        'Metadata', options.Metadata, ...
        'ModelOptions', modelOpts, ...
        'StageNames', plan.StageNames, ...
        'StageLabels', {plan.StageLabels}, ...
        'StageCells', {plan.StageCells}, ...
        'ChoiceMatrix', plan.ChoiceMatrix, ...
        'StageOrder', plan.StageOrder, ...
        'Plan', planTable, ...
        'Execution', execution, ...
        'ElapsedSeconds', toc(started));
    result.Summary = screenSummary(result);
end

function [rule, fraction] = resolveTolerance(value)
    % "1se" or a nonnegative fraction.
    if (isstring(value) || ischar(value)) && isscalar(string(value)) && ...
            strcmpi(string(value), "1se")
        rule = "1se";
        fraction = NaN;
    elseif isnumeric(value) && isscalar(value) && isreal(value) && isfinite(value) && value >= 0
        rule = "fraction";
        fraction = double(value);
    else
        error('patworks:modelSelection:InvalidRMSECVTolerance', ...
            'RMSECVTolerance must be a nonnegative fraction (e.g. 0.05) or "1se".');
    end
end

function [planTable, total] = resolvePlan(stages, options)
    % The pipelines to screen: a screeningPlan table given or built here.
    if istable(stages)
        if ~isempty(options.Exclude) || ~isequal(options.Labels, struct())
            error('patworks:modelSelection:PlanOptions', ...
                'Give Exclude and Labels to screeningPlan, or delete plan rows directly.');
        end
        planTable = stages;
        total = height(planTable);
        if options.Mode == "random"
            k = options.NumPipelines;
            if isempty(k)
                k = options.MaxPipelines;
            end
            if isempty(k)
                k = 500;
            end
            if k < total
                stream = RandStream('mrg32k3a', 'Seed', double(options.Seed));
                planTable = planTable(sort(randperm(stream, total, k)), :);
            end
        else
            maxPipes = options.MaxPipelines;
            if isempty(maxPipes)
                maxPipes = 250000;
            end
            if total > maxPipes
                error('patworks:modelSelection:MaxPipelinesExceeded', ...
                    'The plan has %d pipelines, more than MaxPipelines (%d).', total, maxPipes);
            end
        end
        return
    end
    planTable = patworks.modelSelection.screeningPlan(stages, Exclude=options.Exclude, ...
        Labels=options.Labels, Metadata=options.Metadata, Mode=options.Mode, ...
        MaxPipelines=options.MaxPipelines, NumPipelines=options.NumPipelines, Seed=options.Seed);
    total = planTable.Properties.UserData.TotalCombinations;
end

function models = addPlanColumns(models, plan, planTable, nComp)
    % One categorical column per stage after PipelineID, then the columns a
    % user added to the plan.
    stageColumns = table();
    for s = 1:numel(plan.StageNames)
        labels = plan.StageLabels{s};
        values = categorical(reshape(labels(plan.ChoiceMatrix(:, s)), [], 1), labels);
        stageColumns.(char(plan.StageNames(s))) = repelem(values, nComp, 1);
    end
    vars = string(planTable.Properties.VariableNames);
    extra = vars(~ismember(vars, [plan.StageNames, "Recipe", "Steps"]));
    for name = extra
        if ismember(name, string(models.Properties.VariableNames))
            error('patworks:modelSelection:ReservedStageName', ...
                'The plan column "%s" is also a column of the screening result; rename it.', name);
        end
        stageColumns.(char(name)) = repelem(planTable.(char(name)), nComp, 1);
    end
    models = [models(:, 1:2), stageColumns, models(:, 3:end)];
end

function se = foldStandardError(oofTensor, cIdx, yMat, splits, weights)
    % Standard error of the fold RMSEs of one model: std / sqrt(K).
    nFolds = numel(splits);
    if nFolds < 2 || isempty(oofTensor)
        error('patworks:modelSelection:TooFewFolds', ...
            'RMSECVTolerance="1se" needs at least two folds.');
    end
    q = size(yMat, 2);
    pooled = reshape(oofTensor(cIdx, :, :), [], q);
    counts = arrayfun(@(f) numel(f.TestIndices), splits(:));
    stops = cumsum(counts);
    starts = stops - counts + 1;
    foldRMSE = nan(nFolds, 1);
    for f = 1:nFolds
        rows = splits(f).TestIndices(:);
        err = pooled(starts(f):stops(f), :) - yMat(rows, :);
        if isempty(weights)
            foldRMSE(f) = mean(sqrt(mean(err.^2, 1)));
        else
            w = weights(rows);
            w = w(:);
            if sum(w) > 0
                foldRMSE(f) = mean(sqrt(sum(w .* err.^2, 1) / sum(w)));
            end
        end
    end
    se = std(foldRMSE, 'omitnan') / sqrt(nnz(isfinite(foldRMSE)));
end

function text = screenSummary(result)
    % What was screened, what was chosen, and why its score is optimistic.
    best = result.Models(result.BestModelID, :);
    rule = "fewest LVs";
    if result.Choose == "lowest-rmsecv"
        rule = "lowest RMSECV";
    end
    text = sprintf(['Screened %d pipelines x %d LV counts = %d models (%d passed). ' ...
        'Chosen: model %d (%s, %d LVs, RMSECV %.4g, ratio %.3g), the sweet-spot ' ...
        'model with the %s; %d models are in the sweet spot. The lowest RMSECV ' ...
        'of a screen is a selection score and optimistic: estimate the error ' ...
        'of the whole screen with nestedValidate or a test set.'], ...
        result.NumPipelines, numel(result.Components), result.NumModels, ...
        nnz(result.Models.Status == "passed"), result.BestModelID, best.Recipe, ...
        best.NumComponents, best.RMSECV, best.Ratio, rule, nnz(result.Models.InSweetSpot));
    text = string(text);
end

function isPareto = computeParetoFrontier(rmsecv, effRatio, lvs, passed)
    n = numel(rmsecv);
    isPareto = false(n, 1);
    idx = find(passed);
    if isempty(idx)
        return
    end
    [~, ord] = sortrows([rmsecv(idx), effRatio(idx), lvs(idx)]);
    sortedIdx = idx(ord);
    bestRatioSoFar = Inf;
    for k = 1:numel(sortedIdx)
        m = sortedIdx(k);
        if effRatio(m) < bestRatioSoFar - 1e-12
            isPareto(m) = true;
            bestRatioSoFar = effRatio(m);
        end
    end
end

function order = rankWorkUnitsByWeight(plan, execution)
    nUnits = numel(plan.WorkUnits);
    order = 1:nUnits;
    if execution.Method ~= "parallel" || nUnits <= 2
        return
    end
    weights = ones(nUnits, 1);
    for u = 1:nUnits
        unit = plan.WorkUnits{u};
        excluded = [];
        if isfield(unit, 'ExcludeNodes')
            excluded = unit.ExcludeNodes;
        end
        if unit.DirectRootOnly
            weights(u) = 1;
            continue
        end
        nodes = collectNodes(unit.AnchorNode, plan.Children, excluded);
        totalW = 0;
        for nd = nodes
            if nd > 1
                step = plan.StageCells{plan.NodeStage(nd)}{plan.NodeChoice(nd)};
                totalW = totalW + stepCost(step);
            end
        end
        weights(u) = max(1, totalW);
    end
    [~, order] = sort(weights, 'descend');
    order = reshape(order, 1, []);
end

function nodes = collectNodes(rootNode, childrenList, excluded)
    nodes = rootNode;
    queue = rootNode;
    while ~isempty(queue)
        curr = queue(1);
        queue(1) = [];
        ch = childrenList{curr};
        if ~isempty(excluded)
            ch = setdiff(ch, excluded, 'stable');
        end
        if ~isempty(ch)
            nodes = [nodes, ch]; %#ok<AGROW>
            queue = [queue, ch]; %#ok<AGROW>
        end
    end
end

function w = stepCost(step)
    cls = string(class(step));
    if endsWith(cls, [".VSN", ".CARSSelector", ".MCUVESelector", ".IntervalPLSSelector"])
        w = 50;
    elseif endsWith(cls, [".AsLS", ".AirPLS", ".ArPLS", ".SPASelector", ".CovSelSelector", ".RecursivePLSSelector"])
        w = 25;
    elseif endsWith(cls, [".FoldPLSSelector", ".WhittakerFilter", ".EMSC", ".OSC", ".OPLSFilter"])
        w = 8;
    else
        w = 1;
    end
end

function restoreStream(stream, state)
    stream.State = state;
    RandStream.setGlobalStream(stream);
end
