function result = runScreen(task, stages, components, X, y, options)
    %runScreen - Shared core of screenPLS (task "regression") and screenPLSDA ("classification")
    %   RESULT = runScreen(TASK, STAGES, COMPONENTS, X, Y, OPTIONS) takes the
    %   validated arguments of the public function. Not part of the public API.
    started = tic;
    isClassifier = task == "classification";
    if isClassifier
        [toleranceRule, toleranceFraction] = resolveTolerance(options.ErrorTolerance, "ErrorTolerance");
    else
        [toleranceRule, toleranceFraction] = resolveTolerance(options.RMSECVTolerance, "RMSECVTolerance");
    end
    callerStream = RandStream.getGlobalStream();
    callerState = callerStream.State;
    restoreCaller = onCleanup(@() restoreStream(callerStream, callerState));
    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>

    if isClassifier && isempty(y) && isa(X, 'patworks.SpectralData')
        y = X.classLabels();   % the class column, never the numeric responses
    end
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata);
    X = patworks.internal.matrix(X);
    [nSamples, nFeatures] = size(X);
    if isClassifier
        [yMat, classes, classGroup] = classLabelsOf(y, nSamples);
        nClasses = numel(classes);
        classIndicator = zeros(nSamples, nClasses);
        classIndicator(sub2ind([nSamples, nClasses], (1:nSamples).', classGroup)) = 1;
    else
        yMat = patworks.regression.internal.responseMatrix(y, nSamples);
    end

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
    if isClassifier
        prototype = patworks.classification.PLSDA(modelArgs{:});
        newModel = @(count) patworks.classification.PLSDA(modelArgs{:}, NumComponents=count);
    else
        prototype = patworks.regression.PLS(modelArgs{:});
        newModel = @(count) patworks.regression.PLS(modelArgs{:}, NumComponents=count);
    end

    % Resolve and validate CV splits (strictly checking Groups for zero leakage!)
    if isempty(options.Splits) && isempty(options.FoldIDs)
        if isempty(options.Groups) && isClassifier
            smallest = min(accumarray(classGroup, 1));
            splits = patworks.modelSelection.makeSplits(nSamples, Method="stratified", ...
                Labels=yMat, NumFolds=max(2, min(5, smallest)));
        elseif isempty(options.Groups)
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
        'PooledIndices', pooledIndices, ...
        'Task', task);
    if isClassifier
        cfg.ClassGroup = classGroup;
        cfg.ClassIndicator = classIndicator;
        cfg.ClassLabels = yMat;
        cfg.NumClasses = nClasses;
    end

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

    if isClassifier
        result = finishClassification();
        return
    end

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
            'ModelOptions', modelOpts, ...
            'Task', "regression");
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
            'RMSECVLimit', rmsecvCeiling, ...
            'MinScore', minRMSECV, ...
            'ScoreLimit', rmsecvCeiling), ...
        'Choose', options.Choose, ...
        'Task', "regression", ...
        'ScoreColumn', "RMSECV", ...
        'NumModels', nModels, ...
        'NumPipelines', nPipes, ...
        'TotalGridPipelines', totalCombinations, ...
        'Components', components, ...
        'Mode', options.Mode, ...
        'Splits', splits, ...
        'Groups', {options.Groups(:)}, ...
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

    function out = finishClassification()
        % Models, sweet spot, ranking and result of a PLS-DA screen. The
        % score is the cross-validated balanced error rate (1 - balanced
        % accuracy); the overfit ratio is RMSECV / RMSEC of the class
        % indicator predictions.
        % A nested function shares the workspace of runScreen. It runs only
        % for classification, and runScreen returns as soon as it has run,
        % so the regression code never reads what it sets; every shared
        % column is initialised here before it is read. Its loop indices
        % have their own names, so none is shared with a runScreen loop.
        numVarsCol = nan(nModels, 1);
        errCalCol = nan(nModels, 1);
        errCVCol = nan(nModels, 1);
        berCol = nan(nModels, 1);
        accCol = nan(nModels, 1);
        baccCol = nan(nModels, 1);
        rmsecCol = nan(nModels, 1);
        rmsecvCol = nan(nModels, 1);
        ratioCol = nan(nModels, 1);
        statusCol = repmat("failed", nModels, 1);
        errIDCol = strings(nModels, 1);
        errMsgCol = strings(nModels, 1);
        for pipeIndex = 1:nPipes
            rows = (pipeIndex - 1) * nComp + (1:nComp);
            pr = pipeResultsByPipe{pipeIndex};
            numVarsCol(rows) = pr.NumVariables;
            errCalCol(rows) = pr.ErrorRateCal;
            errCVCol(rows) = pr.ErrorRateCV;
            berCol(rows) = pr.BalancedErrorCV;
            accCol(rows) = pr.AccuracyCV;
            baccCol(rows) = pr.BalancedAccuracyCV;
            rmsecCol(rows) = pr.RMSEC;
            rmsecvCol(rows) = pr.RMSECV;
            ratioCol(rows) = pr.Ratio;
            statusCol(rows) = pr.Status;
            errIDCol(rows) = pr.ErrorIdentifier;
            errMsgCol(rows) = pr.ErrorMessage;
        end
        passed = statusCol == "passed" & isfinite(berCol) & isfinite(ratioCol);
        if ~any(passed)
            error('patworks:modelSelection:NoSuccessfulCandidates', ...
                'All %d screened models failed. First failure [%s]: %s', ...
                nModels, errIDCol(1), errMsgCol(1));
        end

        isPareto = computeParetoFrontier(berCol, max(1.0, ratioCol), numComponentsCol, passed);
        passedIdx = find(passed);
        [~, minLocal] = min(berCol(passedIdx));
        minErrorModelID = passedIdx(minLocal);
        minError = berCol(minErrorModelID);
        errorSE = NaN;
        tolerance = toleranceFraction;
        if toleranceRule == "1se"
            prMin = pipeResultsByPipe{pipelineID(minErrorModelID)};
            errorSE = foldBalancedErrorSE(prMin.OOFClass, mod(minErrorModelID - 1, nComp) + 1, ...
                classGroup, splits, weights);
            tolerance = errorSE;
        end
        errorLimit = minError + tolerance;
        within = berCol <= errorLimit + 1e-12;
        inSweetSpot = passed & within & ratioCol <= options.MaxRatio;
        if ~any(inSweetSpot)
            inSweetSpot = isPareto & within;
        end

        ranks = inf(nModels, 1);
        if options.Choose == "fewest-components"
            keys = [double(~inSweetSpot(passedIdx)), numComponentsCol(passedIdx), ...
                berCol(passedIdx), max(1.0, ratioCol(passedIdx)), passedIdx];
        else
            keys = [double(~inSweetSpot(passedIdx)), berCol(passedIdx), ...
                max(1.0, ratioCol(passedIdx)), numComponentsCol(passedIdx), passedIdx];
        end
        [~, sortOrd] = sortrows(keys);
        ranks(passedIdx(sortOrd)) = (1:numel(passedIdx)).';
        bestID = passedIdx(sortOrd(1));

        models = table( ...
            modelID, pipelineID, recipeCol, familyCol, varSelCol, ...
            numComponentsCol, numVarsCol, errCalCol, errCVCol, berCol, accCol, baccCol, ...
            rmsecCol, rmsecvCol, ratioCol, ...
            isPareto, inSweetSpot, ranks, statusCol, errIDCol, errMsgCol, ...
            'VariableNames', { ...
                'ModelID', 'PipelineID', 'Recipe', 'Family', 'VarSelection', ...
                'NumComponents', 'NumVariables', 'ErrorRateCal', 'ErrorRateCV', ...
                'BalancedErrorCV', 'AccuracyCV', 'BalancedAccuracyCV', ...
                'RMSEC', 'RMSECV', 'Ratio', ...
                'IsPareto', 'InSweetSpot', 'Rank', 'Status', 'ErrorIdentifier', 'ErrorMessage'});
        models = addPlanColumns(models, plan, planTable, nComp);

        elite = unique([passedIdx(sortOrd(1:min(options.TopK, numel(sortOrd)))); find(isPareto)], 'stable');
        nElite = numel(elite);
        masks = false(nElite, nFeatures);
        oofLabels = cell(nElite, 1);
        for eliteIndex = 1:nElite
            mID = elite(eliteIndex);
            cIdx = mod(mID - 1, nComp) + 1;
            pr = pipeResultsByPipe{pipelineID(mID)};
            if ~isempty(pr.SupportIndices) && max(pr.SupportIndices) <= nFeatures
                masks(eliteIndex, double(pr.SupportIndices)) = true;
            elseif pr.NumVariables == nFeatures
                masks(eliteIndex, :) = true;
            end
            if ~isempty(pr.OOFClass)
                index = nan(nSamples, 1);
                index(pooledIndices) = pr.OOFClass(cIdx, :).';
                oofLabels{eliteIndex} = classesAt(classes, index);
            end
        end
        axisValues = 1:nFeatures;
        if isfield(options.Metadata, 'XAxis') && isnumeric(options.Metadata.XAxis) && ...
                numel(options.Metadata.XAxis) == nFeatures
            axisValues = reshape(double(options.Metadata.XAxis), 1, []);
        end
        pool = struct('ModelID', elite(:), 'SupportMasks', masks, ...
            'OutOfFoldPredictions', {oofLabels}, ...
            'ConsensusFrequency', mean(double(masks), 1), 'XAxis', axisValues);

        estimator = [];
        if options.Refit
            stubResult = struct('Models', models, 'StageCells', {plan.StageCells}, ...
                'ChoiceMatrix', plan.ChoiceMatrix, 'StageOrder', plan.StageOrder, ...
                'ModelOptions', modelOpts, 'Task', "classification");
            template = patworks.modelSelection.reconstructScreenedPipeline(stubResult, bestID);
            estimator = template.fit(X, yMat, Metadata=fullMeta);
        end

        out = struct( ...
            'Models', models, ...
            'Results', models, ...
            'BestIndex', bestID, ...
            'BestScore', berCol(bestID), ...
            'BestNumComponents', numComponentsCol(bestID), ...
            'Scoring', "balancedError", ...
            'Direction', "minimize", ...
            'Seed', options.Seed, ...
            'BestModelID', bestID, ...
            'MinErrorModelID', minErrorModelID, ...
            'BestEstimator', estimator, ...
            'ElitePool', pool, ...
            'Thresholds', struct( ...
                'MaxRatio', options.MaxRatio, ...
                'ErrorTolerance', tolerance, ...
                'Rule', toleranceRule, ...
                'ErrorStandardError', errorSE, ...
                'MinError', minError, ...
                'ErrorLimit', errorLimit, ...
                'MinScore', minError, ...
                'ScoreLimit', errorLimit), ...
            'Choose', options.Choose, ...
            'Task', "classification", ...
            'ScoreColumn', "BalancedErrorCV", ...
            'Classes', classes, ...
            'NumModels', nModels, ...
            'NumPipelines', nPipes, ...
            'TotalGridPipelines', totalCombinations, ...
            'Components', components, ...
            'Mode', options.Mode, ...
            'Splits', splits, ...
            'Groups', {options.Groups(:)}, ...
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
        out.Summary = classificationSummary(out);
    end
end

function [rule, fraction] = resolveTolerance(value, name)
    % "1se" or a nonnegative number.
    if (isstring(value) || ischar(value)) && isscalar(string(value)) && ...
            strcmpi(string(value), "1se")
        rule = "1se";
        fraction = NaN;
    elseif isnumeric(value) && isscalar(value) && isreal(value) && isfinite(value) && value >= 0
        rule = "fraction";
        fraction = double(value);
    else
        if name == "ErrorTolerance"
            error('patworks:modelSelection:InvalidErrorTolerance', ...
                'ErrorTolerance must be a nonnegative error rate (e.g. 0.02) or "1se".');
        end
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
        predicted = pooled(starts(f):stops(f), :);
        observed = yMat(rows, :);
        % Scale-stable RMSE per response (agreementMoments), then averaged.
        if isempty(weights)
            foldRMSE(f) = mean(patworks.metrics.internal.agreementMoments(observed, predicted, []).RMS);
        else
            w = weights(rows);
            w = w(:);
            if sum(w) > 0
                kept = w > 0;
                foldRMSE(f) = mean(patworks.metrics.internal.agreementMoments( ...
                    observed(kept, :), predicted(kept, :), w(kept)).RMS);
            end
        end
    end
    % SD of the fold RMSEs without squaring them raw (finite at extreme
    % units); one fold gives 0 and none NaN, as std(..., 'omitnan').
    kept = ~isnan(foldRMSE);
    switch nnz(kept)
        case 0
            spread = NaN;
        case 1
            spread = 0;
        otherwise
            spread = patworks.metrics.internal.agreementMoments( ...
                zeros(nnz(kept), 1), foldRMSE(kept), [], "spread").ErrorSD;
    end
    se = spread / sqrt(nnz(isfinite(foldRMSE)));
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

function [labels, classes, group] = classLabelsOf(y, n)
    % Class labels as PLSDA reads them: sorted classes and each row's index.
    accepted = isnumeric(y) || islogical(y) || isstring(y) || iscellstr(y) || iscategorical(y);
    if ~accepted || ~isvector(y) || numel(y) ~= n || isempty(y)
        error('patworks:modelSelection:InvalidClassLabels', ...
            'Supply one discrete class label per sample (numbers, strings or categorical).');
    end
    labels = y(:);
    if iscellstr(labels)
        labels = string(labels);
    end
    if isnumeric(labels) && (~isreal(labels) || any(~isfinite(labels)) || any(fix(labels) ~= labels))
        error('patworks:modelSelection:InvalidClassLabels', 'Numeric class labels must be finite integers.');
    end
    if (isstring(labels) && any(ismissing(labels))) || (iscategorical(labels) && any(isundefined(labels)))
        error('patworks:modelSelection:InvalidClassLabels', 'Class labels cannot be missing.');
    end
    if iscategorical(labels)
        [names, ~, group] = unique(string(labels));
        classes = categorical(names, categories(labels), 'Ordinal', isordinal(labels));
    else
        [classes, ~, group] = unique(labels);
    end
    if numel(classes) < 2
        error('patworks:modelSelection:TooFewClasses', 'PLS-DA needs at least two classes.');
    end
    group = double(group(:));
end

function values = classesAt(classes, index)
    % Class labels of the class indices; missing where a row was never held out.
    filled = isfinite(index);
    if all(filled)
        values = classes(index);
        values = values(:);
    elseif isnumeric(classes) || islogical(classes)
        values = nan(numel(index), 1);
        values(filled) = double(classes(index(filled)));
    else
        values = strings(numel(index), 1);
        values(:) = missing;
        values(filled) = string(classes(index(filled)));
    end
end

function se = foldBalancedErrorSE(oofClass, cIdx, group, splits, weights)
    % Standard error of the fold balanced error rates of one model.
    nFolds = numel(splits);
    if nFolds < 2 || isempty(oofClass)
        error('patworks:modelSelection:TooFewFolds', ...
            'ErrorTolerance="1se" needs at least two folds.');
    end
    counts = arrayfun(@(f) numel(f.TestIndices), splits(:));
    stops = cumsum(counts);
    starts = stops - counts + 1;
    foldError = nan(nFolds, 1);
    for f = 1:nFolds
        rows = splits(f).TestIndices(:);
        predicted = oofClass(cIdx, starts(f):stops(f)).';
        truth = group(rows);
        if isempty(weights)
            w = ones(numel(rows), 1);
        else
            w = weights(rows);
            w = w(:);
        end
        present = unique(truth).';
        recall = nan(1, numel(present));
        for k = 1:numel(present)
            inClass = truth == present(k);
            if sum(w(inClass)) > 0
                recall(k) = sum(w(inClass) .* (predicted(inClass) == present(k))) / sum(w(inClass));
            end
        end
        foldError(f) = 1 - mean(recall, 'omitnan');
    end
    se = std(foldError, 'omitnan') / sqrt(nnz(isfinite(foldError)));
end

function text = classificationSummary(result)
    % What was screened, what was chosen, and why its score is optimistic.
    best = result.Models(result.BestModelID, :);
    rule = "fewest LVs";
    if result.Choose == "lowest-error"
        rule = "lowest balanced error";
    end
    text = string(sprintf(['Screened %d pipelines x %d LV counts = %d PLS-DA models (%d passed), ' ...
        '%d classes. Chosen: model %d (%s, %d LVs, CV balanced error %.3g, accuracy %.3g, ' ...
        'ratio %.3g), the sweet-spot model with the %s; %d models are in the sweet spot. ' ...
        'The lowest error of a screen is a selection score and optimistic: estimate the ' ...
        'error of the whole screen with nestedValidate or a test set.'], ...
        result.NumPipelines, numel(result.Components), result.NumModels, ...
        nnz(result.Models.Status == "passed"), numel(result.Classes), result.BestModelID, ...
        best.Recipe, best.NumComponents, best.BalancedErrorCV, best.AccuracyCV, best.Ratio, ...
        rule, nnz(result.Models.InSweetSpot)));
end
