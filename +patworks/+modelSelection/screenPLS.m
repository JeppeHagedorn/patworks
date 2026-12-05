function result = screenPLS(stages, components, X, y, options)
    %screenPLS - High-throughput combinatorial preprocessing & variable-selection PLS screening
    %   RESULT = patworks.modelSelection.screenPLS(STAGES, COMPONENTS, X, Y, Splits=S)
    %   evaluates arbitrary combinations of PATworks preprocessors, selectors,
    %   interval windows, and +/- bypasses ([]) across requested PLS latent-variable
    %   counts COMPONENTS, reporting calibration RMSEC, cross-validated RMSECV,
    %   the Barry Wise / Diviner overfit ratio (RMSECV / RMSEC), Pareto frontier
    %   membership, and elite sweet-spot consensus models.
    %
    %   Row-stateless prefixes (SavGol, SNV, AsLS, WhittakerFilter, RangeSelector,
    %   IndexSelector, etc.) are hoisted once across CV splits with zero data
    %   leakage, shared downstream fold subtrees are fitted once per fold, and
    %   all COMPONENTS are scored simultaneously via vectorized PLS paths across
    %   all available parallel workers.
    %
    %   See also stepGrid, intervalSteps, reconstructScreenedPipeline,
    %       patworks.plotting.ScreeningRatioPlot, patworks.inspector.ScreeningInspector

    arguments
        stages (1,:) cell {mustBeNonempty}
        components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeNonempty, mustBeInteger, mustBePositive}
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        options.Splits = []
        options.FoldIDs = []
        options.Groups = []
        options.Mode (1,1) string {mustBeMember(options.Mode, ["grid", "random"])} = "grid"
        options.MaxPipelines double {mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeFinite} = 2300
        options.MaxRatio (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 1.25
        options.RMSECVTolerance (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative} = 0.05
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
    callerStream = RandStream.getGlobalStream();
    callerState = callerStream.State;
    restoreCaller = onCleanup(@() restoreStream(callerStream, callerState));
    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>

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

    maxPipes = options.MaxPipelines;
    if isempty(maxPipes)
        if options.Mode == "random"
            maxPipes = 500;
        else
            maxPipes = 250000;
        end
    end

    % Compile stage options into shared prefix tree & work units
    plan = patworks.modelSelection.internal.compileScreeningTree( ...
        stages, options.Mode, maxPipes, options.Seed, options.Metadata);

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

    pooledIndices = unique(vertcat(splits.TestIndices), 'stable');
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

    % Compute Pareto frontier on (RMSECV, max(1, Ratio)) & Barry Wise sweet spot
    isPareto = computeParetoFrontier(rmsecvCol, max(1.0, ratioCol), numComponentsCol, passed);
    minRMSECV = min(rmsecvCol(passed));
    rmsecvCeiling = minRMSECV * (1 + options.RMSECVTolerance);
    inSweetSpot = passed & rmsecvCol <= rmsecvCeiling & ratioCol <= options.MaxRatio;
    if ~any(inSweetSpot)
        % Fallback if every model exceeds MaxRatio: pick lowest RMSECV among passed
        inSweetSpot = isPareto & rmsecvCol <= rmsecvCeiling;
    end

    % Rank passed models: sweet-spot models first by composite closeness, then by RMSECV
    ranks = inf(nModels, 1);
    passedIdx = find(passed);
    [~, sortOrd] = sortrows([ ...
        double(~inSweetSpot(passedIdx)), ...
        rmsecvCol(passedIdx), ...
        max(1.0, ratioCol(passedIdx)), ...
        numComponentsCol(passedIdx), ...
        passedIdx]);
    ranks(passedIdx(sortOrd)) = (1:numel(passedIdx)).';

    [~, minIdxLocal] = min(rmsecvCol(passedIdx));
    minRMSECVModelID = passedIdx(minIdxLocal);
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

    % Retain ElitePool (TopK ranked + Pareto frontier) with SupportMask & OOF predictions
    eliteCandidates = unique([passedIdx(sortOrd(1:min(options.TopK, numel(sortOrd)))); find(isPareto)], 'stable');
    eliteCandidates = eliteCandidates(1:min(max(options.TopK, nnz(isPareto)), numel(eliteCandidates)));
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
            oofPredictions{e} = reshape(pr.OOFTensor(cIdx, :, :), nSamples, qTargets);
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
            'ModelOptions', modelOpts);
        unfittedBest = patworks.modelSelection.reconstructScreenedPipeline(stub, bestModelID);
        bestEstimator = unfittedBest.fit(X, yMat, Metadata=fullMeta);
    end

    result = struct( ...
        'Models', modelsTable, ...
        'BestModelID', bestModelID, ...
        'MinRMSECVModelID', minRMSECVModelID, ...
        'BestEstimator', bestEstimator, ...
        'ElitePool', elitePool, ...
        'Thresholds', struct( ...
            'MaxRatio', options.MaxRatio, ...
            'RMSECVTolerance', options.RMSECVTolerance, ...
            'MinRMSECV', minRMSECV, ...
            'RMSECVLimit', rmsecvCeiling), ...
        'NumModels', nModels, ...
        'NumPipelines', nPipes, ...
        'TotalGridPipelines', plan.TotalCombinations, ...
        'Components', components, ...
        'Mode', options.Mode, ...
        'Splits', splits, ...
        'Groups', options.Groups(:), ...
        'Metadata', options.Metadata, ...
        'ModelOptions', modelOpts, ...
        'StageCells', {plan.StageCells}, ...
        'ChoiceMatrix', plan.ChoiceMatrix, ...
        'Execution', execution, ...
        'ElapsedSeconds', toc(started));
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
    if endsWith(cls, [".VSN", ".CARSSelector", ".MCUVESelector"])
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
