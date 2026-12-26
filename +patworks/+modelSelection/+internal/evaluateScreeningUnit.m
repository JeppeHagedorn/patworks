function unitOut = evaluateScreeningUnit(unitIdx, plan, X, y, splits, components, cfg)
    %evaluateScreeningUnit - Evaluate one prefix-tree unit across calibration & CV folds
    %   Computes hoisted row-stateless prefixes ONCE on full X, traverses
    %   downstream sample-dependent branches depth-first per training fold
    %   so shared prefixes (e.g. MSC -> {MeanCenter, AutoScale} -> {Full, VIP, SR})
    %   are fitted once per fold, and evaluates all requested PLS components
    %   simultaneously via vectorized IKPLS/SIMPLS/DSPLS paths.

    tStart = tic;
    % A selector that keeps no variables fails its pipeline with
    % NoVariablesSelected below; its per-fold warning would only repeat that.
    quietState = warning('off', 'patworks:featureSelection:NoFeaturesSelected');
    restoreWarning = onCleanup(@() warning(quietState)); %#ok<NASGU>
    unit = plan.WorkUnits{unitIdx};
    anchor = unit.AnchorNode;
    excluded = [];
    if isfield(unit, 'ExcludeNodes')
        excluded = unit.ExcludeNodes;
    end

    % Collect all target leaf nodes inside this unit's subtree
    if unit.DirectRootOnly
        subtreeNodes = 1;
    else
        subtreeNodes = collectSubtreeNodes(anchor, plan.Children, excluded);
    end
    leafMask = ismember(plan.PipeLeafNode, subtreeNodes);
    if unit.DirectRootOnly
        leafMask = plan.PipeLeafNode == 1;
    end
    pipeIndices = find(leafMask);
    if isempty(pipeIndices)
        unitOut = struct('PipeIndices', zeros(0, 1), 'PipeResults', {{}}, 'Seconds', toc(tStart));
        return
    end
    uniqueLeafNodes = unique(plan.PipeLeafNode(pipeIndices));

    nSamples = size(X, 1);
    nFolds = numel(splits);
    nComp = numel(components);
    qTargets = size(y, 2);
    if isfield(cfg, 'Task') && cfg.Task == "classification"
        qTargets = cfg.NumClasses;   % the PLS responses are the class indicators
    end
    % Held-out predictions are stored in pooled order (fold after fold), so
    % repeated and Monte Carlo designs keep every repeat of a sample.
    foldCounts = arrayfun(@(s) numel(s.TestIndices), splits(:));
    foldStops = cumsum(foldCounts);
    foldStarts = foldStops - foldCounts + 1;
    nPooled = sum(foldCounts);

    % Build map from leafNode -> local index 1..nLeaves
    nLeaves = numel(uniqueLeafNodes);
    classification = isfield(cfg, 'Task') && cfg.Task == "classification";
    leafCalPred = cell(nLeaves, 1);
    leafOOF = cell(nLeaves, 1);
    leafCalClass = cell(nLeaves, 1);
    leafOOFClass = cell(nLeaves, 1);
    leafNumVars = nan(nLeaves, 1);
    leafSupport = cell(nLeaves, 1);
    leafActive = false(nLeaves, nComp);
    leafErrID = strings(nLeaves, nComp);
    leafErrMsg = strings(nLeaves, nComp);
    for leafInitIdx = 1:nLeaves
        leafOOF{leafInitIdx} = nan(nComp, nPooled, qTargets);
        if classification
            leafOOFClass{leafInitIdx} = nan(nComp, nPooled);
        end
    end

    % Step 1: Advance from root (1) to `anchor`!
    % If `anchor` is row-stateless (`NodePrefixStateless(anchor) == true`),
    % transform full `X` along the chain `1 -> ... -> anchor` ONCE!
    if anchor == 1
        calX = X;
        calMeta = cfg.FullMeta;
        calSupport = 1:size(X, 2);
    elseif plan.NodePrefixStateless(anchor)
        try
            [calX, calMeta, calSupport] = transformStatelessChain( ...
                anchor, plan, X, y, cfg.FullMeta);
        catch problem
            unitOut = failEntireUnit(pipeIndices, uniqueLeafNodes, plan, nComp, problem, cfg, tStart);
            return
        end
    else
        % `anchor` is a direct sample-dependent child of root (parent == 1)
        calX = [];
        calMeta = struct();
        calSupport = [];
    end

    % Step 2: Traverse subtree from `anchor`!
    if anchor == 1 && unit.DirectRootOnly
        evalLeafNode(1, X, 1, cfg.FullMeta, 1:size(X, 2), initRawFolds(X, splits, cfg));
    elseif plan.NodePrefixStateless(anchor)
        % Traverse maximal stateless nodes inside this unit first on `calX`!
        traverseStatelessSubtree(anchor, calX, calMeta, calSupport);
    else
        % `anchor` is sample-dependent child of root: fit on full cal + all folds
        rawFolds = initRawFolds(X, splits, cfg);
        traverseDependentSubtree(anchor, X, cfg.FullMeta, 1:size(X, 2), rawFolds);
    end

    % Step 3: Package metrics for each pipeline mapped to `uniqueLeafNodes`
    pipeResults = cell(numel(pipeIndices), 1);
    for k = 1:numel(pipeIndices)
        pIdx = pipeIndices(k);
        lNode = plan.PipeLeafNode(pIdx);
        leafIdx = find(uniqueLeafNodes == lNode, 1);
        if classification
            pipeResults{k} = scoreLeafClassifiers(components, cfg, leafCalPred{leafIdx}, ...
                leafOOF{leafIdx}, leafCalClass{leafIdx}, leafOOFClass{leafIdx}, ...
                leafNumVars(leafIdx), leafSupport{leafIdx}, leafActive(leafIdx, :), ...
                leafErrID(leafIdx, :), leafErrMsg(leafIdx, :));
        else
            pipeResults{k} = scoreLeafModels( ...
                leafIdx, y, splits, components, cfg, leafCalPred{leafIdx}, leafOOF{leafIdx}, ...
                leafNumVars(leafIdx), leafSupport{leafIdx}, leafActive(leafIdx, :), ...
                leafErrID(leafIdx, :), leafErrMsg(leafIdx, :));
        end
    end

    unitOut = struct( ...
        'PipeIndices', pipeIndices(:), ...
        'PipeResults', {pipeResults}, ...
        'Seconds', toc(tStart));

    % ---- Nested traversal helpers (clean lexical access to leaf accumulators) ----
    function traverseStatelessSubtree(u, uX, uMeta, uSupport)
        ch = setdiff(plan.Children{u}, excluded, 'stable');
        statelessCh = zeros(1, 0);
        depCh = zeros(1, 0);
        if ~isempty(ch)
            hoisted = plan.NodePrefixStateless(ch);
            statelessCh = ch(hoisted);
            depCh = ch(~hoisted);
        end

        % The leaf and the sample-dependent children read the same fold
        % rows: they are cut once, and released before the row-wise
        % children (which cut their own) are visited.
        isLeaf = ismember(u, uniqueLeafNodes);
        if isLeaf || ~isempty(depCh)
            evaluateOnFolds(u, uX, uMeta, uSupport, isLeaf, depCh);
        end

        for c = statelessCh
            step = getStepPrototype(c, plan);
            try
                [cX, cMeta, cSupport] = applySingleStepCal(step, uX, y, uMeta, uSupport);
                traverseStatelessSubtree(c, cX, cMeta, cSupport);
            catch problem
                recordSubtreeFailure(c, problem);
            end
        end
    end

    function evaluateOnFolds(u, uX, uMeta, uSupport, isLeaf, depCh)
        uFolds = sliceStatelessFolds(uX, uMeta, splits, cfg);
        if isLeaf
            evalLeafNode(u, uX, u, uMeta, uSupport, uFolds);
        end
        for c = depCh
            traverseDependentSubtree(c, uX, uMeta, uSupport, uFolds);
        end
    end

    function traverseDependentSubtree(u, parentCalX, parentCalMeta, parentSupport, parentFolds)
        step = getStepPrototype(u, plan);
        try
            [uCalX, uCalMeta, uSupport] = applySingleStepCal( ...
                step, parentCalX, y, parentCalMeta, parentSupport);
            uFolds = applySingleStepFolds(step, parentFolds, y, splits);
        catch problem
            recordSubtreeFailure(u, problem);
            return
        end

        if ismember(u, uniqueLeafNodes)
            evalLeafNode(u, uCalX, u, uCalMeta, uSupport, uFolds);
        end

        ch = setdiff(plan.Children{u}, excluded, 'stable');
        for c = ch
            traverseDependentSubtree(c, uCalX, uCalMeta, uSupport, uFolds);
        end
    end

    function evalLeafNode(u, uCalX, ~, ~, uSupport, uFolds)
        li = find(uniqueLeafNodes == u, 1);
        leafNumVars(li) = size(uCalX, 2);
        leafSupport{li} = uSupport;

        % Determine feasible components across calibration AND every training fold
        minDim = min(size(uCalX));
        for f = 1:nFolds
            minDim = min(minDim, min(size(uFolds(f).TrainX)));
        end
        feasible = components <= minDim & size(uCalX, 2) >= 1;
        for cIdx = find(~feasible)
            failComp(li, cIdx, MException('patworks:regression:TooManyComponents', ...
                'NumComponents exceeds min(samples, features) on calibration or training split.'));
        end
        reqIdx = find(feasible);
        if isempty(reqIdx)
            return
        end
        maxReq = max(components(reqIdx));

        try
            % 1. Full calibration fit -> RMSEC path for `components(reqIdx)`
            [calPath, calClass] = fitPredictPath(uCalX, (1:nSamples).', uCalX, maxReq, y, cfg);
            leafCalPred{li} = calPath;
            leafCalClass{li} = calClass;

            % 2. Fold CV fits -> Out-of-fold predictions for `components(reqIdx)`
            oof = leafOOF{li};
            oofClass = leafOOFClass{li};
            for f = 1:nFolds
                trIdx = splits(f).TrainIndices;
                [foldPath, foldClass] = fitPredictPath( ...
                    uFolds(f).TrainX, trIdx, uFolds(f).TestX, maxReq, y, cfg);
                for cIdx = reqIdx
                    lv = components(cIdx);
                    oof(cIdx, foldStarts(f):foldStops(f), :) = foldPath(lv, :, :);
                    if classification
                        oofClass(cIdx, foldStarts(f):foldStops(f)) = foldClass(lv, :);
                    end
                end
            end
            leafOOF{li} = oof;
            leafOOFClass{li} = oofClass;
            leafActive(li, reqIdx) = true;
        catch problem
            for cIdx = reqIdx
                failComp(li, cIdx, problem);
            end
        end
    end

    function recordSubtreeFailure(subRoot, problem)
        subNodes = collectSubtreeNodes(subRoot, plan.Children, excluded);
        affected = find(ismember(uniqueLeafNodes, subNodes));
        for aIdx = affected(:).'
            for cIdx = 1:nComp
                failComp(aIdx, cIdx, problem);
            end
        end
    end

    function failComp(li, cIdx, problem)
        if cfg.ErrorAction == "error"
            rethrow(problem);
        end
        leafActive(li, cIdx) = false;
        leafErrID(li, cIdx) = string(problem.identifier);
        leafErrMsg(li, cIdx) = string(problem.message);
    end
end

function nodes = collectSubtreeNodes(rootNode, childrenList, excluded)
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

function step = getStepPrototype(nodeID, plan)
    s = plan.NodeStage(nodeID);
    c = plan.NodeChoice(nodeID);
    step = plan.StageCells{s}{c};
end

function [curX, curMeta, support] = transformStatelessChain(targetNode, plan, X, y, fullMeta)
    chain = zeros(1, 0);
    curr = targetNode;
    while curr > 1
        chain(end + 1) = curr; %#ok<AGROW>
        curr = plan.ParentNode(curr);
    end
    chain = fliplr(chain);
    curX = X;
    curMeta = fullMeta;
    support = 1:size(X, 2);
    for nodeID = chain
        step = getStepPrototype(nodeID, plan);
        [curX, curMeta, support] = applySingleStepCal(step, curX, y, curMeta, support);
    end
end

function [nextX, nextMeta, nextSupport] = applySingleStepCal(step, curX, y, curMeta, curSupport)
    [nextX, fitted] = step.fitTransform(curX, y, Metadata=curMeta);
    requireVariables(nextX, step);
    if ismethod(fitted, 'transformMetadata')
        nextMeta = fitted.transformMetadata(curMeta);
    else
        nextMeta = curMeta;
    end
    nextSupport = updateSupportIndices(fitted, curSupport, size(curX, 2), size(nextX, 2));
end

function nextFolds = applySingleStepFolds(step, parentFolds, y, splits)
    nFolds = numel(splits);
    nextFolds = parentFolds;
    for f = 1:nFolds
        trIdx = splits(f).TrainIndices;
        [trX, fitted] = step.fitTransform( ...
            parentFolds(f).TrainX, y(trIdx, :), Metadata=parentFolds(f).TrainMeta);
        requireVariables(trX, step);
        teX = fitted.transform(parentFolds(f).TestX, Metadata=parentFolds(f).TestMeta);
        nextFolds(f).TrainX = trX;
        nextFolds(f).TestX = teX;
        if ismethod(fitted, 'transformMetadata')
            nextFolds(f).TrainMeta = fitted.transformMetadata(parentFolds(f).TrainMeta);
            nextFolds(f).TestMeta = fitted.transformMetadata(parentFolds(f).TestMeta);
        end
    end
end

function requireVariables(Xt, step)
    if size(Xt, 2) == 0
        error('patworks:modelSelection:NoVariablesSelected', ...
            ['%s kept no variables in a training set, so the pipeline cannot be fitted. ' ...
            'Give the selector TopK, or a Threshold that suits the preprocessing before it.'], ...
            class(step));
    end
end

function folds = initRawFolds(X, splits, cfg)
    nFolds = numel(splits);
    folds = repmat(struct('TrainX', [], 'TestX', [], 'TrainMeta', struct(), 'TestMeta', struct()), 1, nFolds);
    for f = 1:nFolds
        folds(f).TrainX = X(splits(f).TrainIndices, :);
        folds(f).TestX = X(splits(f).TestIndices, :);
        folds(f).TrainMeta = cfg.TrainMeta{f};
        folds(f).TestMeta = cfg.TestMeta{f};
    end
end

function folds = sliceStatelessFolds(statelessX, statelessMeta, splits, cfg)
    nFolds = numel(splits);
    folds = repmat(struct('TrainX', [], 'TestX', [], 'TrainMeta', struct(), 'TestMeta', struct()), 1, nFolds);
    for f = 1:nFolds
        folds(f).TrainX = statelessX(splits(f).TrainIndices, :);
        folds(f).TestX = statelessX(splits(f).TestIndices, :);
        trM = cfg.TrainMeta{f};
        teM = cfg.TestMeta{f};
        if isfield(statelessMeta, 'XAxis')
            trM.XAxis = statelessMeta.XAxis;
            teM.XAxis = statelessMeta.XAxis;
        end
        if isfield(statelessMeta, 'FeatureNames')
            trM.FeatureNames = statelessMeta.FeatureNames;
            teM.FeatureNames = statelessMeta.FeatureNames;
        end
        if isfield(statelessMeta, 'XExternal')
            trM.XExternal = statelessMeta.XExternal;
            teM.XExternal = statelessMeta.XExternal;
        end
        if isfield(statelessMeta, 'XSource')
            trM.XSource = statelessMeta.XSource;
            teM.XSource = statelessMeta.XSource;
        end
        folds(f).TrainMeta = trM;
        folds(f).TestMeta = teM;
    end
end

function nextSupport = updateSupportIndices(fitted, curSupport, pIn, pOut)
    if ismethod(fitted, 'getSupport')
        mask = logical(fitted.getSupport());
        if numel(mask) == numel(curSupport)
            nextSupport = curSupport(mask);
            return
        end
    end
    if isprop(fitted, 'OutputIndices') && numel(fitted.OutputIndices) == pOut && ...
            all(fitted.OutputIndices >= 1 & fitted.OutputIndices <= numel(curSupport))
        nextSupport = curSupport(fitted.OutputIndices);
    elseif pOut == pIn
        nextSupport = curSupport;
    else
        nextSupport = [];
    end
end

function [path, classPath] = fitPredictPath(trainX, trainRows, evalX, maxComp, y, cfg)
    % Regression: the PLS prediction path. Classification (PLS-DA): PLS on
    % the 0/1 class indicators, then the nearest class centroid in score
    % space for 1..maxComp LVs, exactly as patworks.classification.PLSDA.
    classPath = [];
    if ~isfield(cfg, 'Task') || cfg.Task ~= "classification"
        path = fitPredictPLSPath(trainX, y(trainRows, :), evalX, maxComp, cfg);
        return
    end
    group = cfg.ClassGroup(trainRows);
    if numel(unique(group)) < cfg.NumClasses
        error('patworks:modelSelection:MissingTrainingClass', ...
            ['A training set lacks %d of the %d classes. Use stratified splits ' ...
             '(makeSplits(Method="stratified", Labels=Y)) so every class is in every training set.'], ...
            cfg.NumClasses - numel(unique(group)), cfg.NumClasses);
    end
    indicator = cfg.ClassIndicator(trainRows, :);
    nEval = size(evalX, 1);
    if cfg.FastIKPLS && size(trainX, 1) >= 2 && isnumeric(trainX) && isreal(trainX) && ...
            all(isfinite(trainX(:))) && all(isfinite(evalX(:)))
        state = patworks.regression.internal.fitIKPLS( ...
            trainX, indicator, maxComp, cfg.Scale, cfg.Algorithm, cfg.DType, false);
        scaledEval = (cast(evalX, cfg.DType) - state.XMean) ./ state.XStd;
        path = predictFromState(state, scaledEval, maxComp, cfg);
        trainScores = state.XScores;
        evalScores = scaledEval * state.XRotations;
    else
        model = cfg.NewModel(maxComp).fit(trainX, cfg.ClassLabels(trainRows));
        path = double(model.predictAllComponents(evalX));
        trainScores = model.XScores;
        evalScores = model.transform(evalX);
    end
    nClasses = cfg.NumClasses;
    available = min(maxComp, size(trainScores, 2));
    centroids = zeros(nClasses, size(trainScores, 2), 'like', trainScores);
    for k = 1:nClasses
        centroids(k, :) = mean(trainScores(group == k, :), 1);
    end
    classPath = nan(maxComp, nEval);
    for a = 1:available
        [~, nearest] = min(patworks.classification.internal.centroidDistances( ...
            evalScores(:, 1:a), centroids(:, 1:a)), [], 2);
        classPath(a, :) = nearest.';
    end
end

function path = predictFromState(state, scaledEval, maxComp, cfg)
    % Prediction path of all LV counts from a fitted IKPLS state.
    nEval = size(scaledEval, 1);
    pIn = size(scaledEval, 2);
    qTargets = size(state.YMean, 2);
    coefs = reshape(permute(state.ComponentCoefficients, [2, 3, 1]), pIn, qTargets * maxComp);
    rawPred = permute(reshape(scaledEval * coefs, nEval, qTargets, maxComp), [3, 1, 2]);
    if cfg.Scale
        path = double(rawPred .* reshape(state.YStd, 1, 1, []) + reshape(state.YMean, 1, 1, []));
    else
        path = double(rawPred + reshape(state.YMean, 1, 1, []));
    end
end

function path = fitPredictPLSPath(trainX, trainY, evalX, maxComp, cfg)
    nEval = size(evalX, 1);
    qTargets = size(trainY, 2);
    if cfg.FastIKPLS && size(trainX, 1) >= 2 && isnumeric(trainX) && isreal(trainX) && ...
            all(isfinite(trainX(:))) && all(isfinite(evalX(:)))
        state = patworks.regression.internal.fitIKPLS( ...
            trainX, trainY, maxComp, cfg.Scale, cfg.Algorithm, cfg.DType, false);
        pIn = size(trainX, 2);
        if cfg.Scale
            scaledEval = (cast(evalX, cfg.DType) - state.XMean) ./ state.XStd;
        else
            scaledEval = cast(evalX, cfg.DType) - state.XMean;
        end
        coefs = reshape(permute(state.ComponentCoefficients, [2, 3, 1]), pIn, qTargets * maxComp);
        rawPred = permute(reshape(scaledEval * coefs, nEval, qTargets, maxComp), [3, 1, 2]);
        if cfg.Scale
            path = double(rawPred .* reshape(state.YStd, 1, 1, []) + reshape(state.YMean, 1, 1, []));
        else
            path = double(rawPred + reshape(state.YMean, 1, 1, []));
        end
    else
        model = cfg.NewModel(maxComp).fit(trainX, trainY);
        path = double(model.predictAllComponents(evalX));
    end
end

function res = scoreLeafModels( ...
        ~, y, ~, components, cfg, calPath, oofTensor, ...
        numVars, supportIdx, activeMask, errID, errMsg)
    nComp = numel(components);
    nSamples = size(y, 1);
    qTargets = size(y, 2);
    rmsec = nan(nComp, 1);
    rmsecv = nan(nComp, 1);
    ratio = nan(nComp, 1);
    r2Cal = nan(nComp, 1);
    r2CV = nan(nComp, 1);
    biasCV = nan(nComp, 1);
    sepCV = nan(nComp, 1);
    syxCV = nan(nComp, 1);
    slopeCV = nan(nComp, 1);
    status = repmat("failed", nComp, 1);

    evalIdx = cfg.PooledIndices;
    yEval = y(evalIdx, :);
    wAll = cfg.Weights;
    wEval = [];
    if ~isempty(wAll)
        wEval = wAll(evalIdx);
    end

    for cIdx = 1:nComp
        if ~activeMask(cIdx)
            continue
        end
        lv = components(cIdx);
        predCal = reshape(calPath(lv, :, :), nSamples, qTargets);
        predCV = reshape(oofTensor(cIdx, :, :), numel(evalIdx), qTargets);
        if ~all(isfinite(predCal(:))) || ~all(isfinite(predCV(:)))
            errID(cIdx) = "patworks:modelSelection:InvalidScore";
            errMsg(cIdx) = "Nonfinite calibration or cross-validation predictions.";
            continue
        end

        errCV = predCV - yEval;
        if isempty(wAll)
            % Mean of the per-response RMSE, as patworks.metrics.rmse; the
            % moments are scale- and offset-stable (agreementMoments).
            momentsCal = patworks.metrics.internal.agreementMoments(y, predCal, [], "reference");
            momentsCV = patworks.metrics.internal.agreementMoments(yEval, predCV, [], ["spread", "line"]);
            rmsec(cIdx) = mean(momentsCal.RMS);
            rmsecv(cIdx) = mean(momentsCV.RMS);
            biasCV(cIdx) = mean(momentsCV.Bias);
            if size(errCV, 1) >= 2
                sepCV(cIdx) = mean(momentsCV.ErrorSD);
            end
            r2Cal(cIdx) = quickR2(momentsCal);
            r2CV(cIdx) = quickR2(momentsCV);
            [slopeCV(cIdx), syxCV(cIdx)] = quickSlopeSyx(momentsCV, size(errCV, 1));
        else
            rmsec(cIdx) = patworks.metrics.rmse(y, predCal, SampleWeights=wAll);
            rmsecv(cIdx) = patworks.metrics.rmse(yEval, predCV, SampleWeights=wEval);
            r2Cal(cIdx) = patworks.metrics.r2(y, predCal, SampleWeights=wAll);
            r2CV(cIdx) = patworks.metrics.r2(yEval, predCV, SampleWeights=wEval);
            sepCV(cIdx) = patworks.metrics.sep(yEval, predCV, SampleWeights=wEval);
            syxCV(cIdx) = patworks.metrics.syx(yEval, predCV, SampleWeights=wEval);
            slopeCV(cIdx) = patworks.metrics.slope(yEval, predCV, SampleWeights=wEval);
            wNorm = wEval(:) / sum(wEval);
            biasCV(cIdx) = mean(sum(wNorm .* errCV, 1));
        end

        if rmsec(cIdx) > 0
            ratio(cIdx) = rmsecv(cIdx) / rmsec(cIdx);
        elseif rmsecv(cIdx) == 0
            ratio(cIdx) = 1;
        else
            ratio(cIdx) = Inf;
        end
        status(cIdx) = "passed";
    end

    res = struct( ...
        'NumVariables', numVars, ...
        'SupportIndices', uint32(supportIdx(:).'), ...
        'RMSEC', rmsec, ...
        'RMSECV', rmsecv, ...
        'Ratio', ratio, ...
        'R2Cal', r2Cal, ...
        'R2CV', r2CV, ...
        'BiasCV', biasCV, ...
        'SEPCV', sepCV, ...
        'SyxCV', syxCV, ...
        'SlopeCV', slopeCV, ...
        'Status', status, ...
        'ErrorIdentifier', errID(:), ...
        'ErrorMessage', errMsg(:), ...
        'OOFTensor', oofTensor);
end

function res = scoreLeafClassifiers(components, cfg, calPath, oofTensor, calClass, oofClass, ...
        numVars, supportIdx, activeMask, errID, errMsg)
    % Classification metrics of one leaf: error rates and balanced accuracy
    % of the nearest-centroid classes, and RMSEC/RMSECV of the class
    % indicator predictions (their ratio is the overfit ratio).
    nComp = numel(components);
    truth = cfg.ClassGroup;
    nSamples = numel(truth);
    evalIdx = cfg.PooledIndices;
    truthEval = truth(evalIdx);
    indicator = cfg.ClassIndicator;
    indicatorEval = indicator(evalIdx, :);
    q = size(indicator, 2);
    w = cfg.Weights;
    if isempty(w)
        w = ones(nSamples, 1);
    end
    w = w(:);
    wEval = w(evalIdx);
    errorCal = nan(nComp, 1);
    errorCV = nan(nComp, 1);
    balancedCV = nan(nComp, 1);
    rmsec = nan(nComp, 1);
    rmsecv = nan(nComp, 1);
    ratio = nan(nComp, 1);
    status = repmat("failed", nComp, 1);
    present = unique(truthEval).';
    for cIdx = 1:nComp
        if ~activeMask(cIdx)
            continue
        end
        lv = components(cIdx);
        predCal = calClass(lv, :).';
        predCV = oofClass(cIdx, :).';
        yCal = reshape(calPath(lv, :, :), nSamples, q);
        yCV = reshape(oofTensor(cIdx, :, :), numel(evalIdx), q);
        if any(isnan(predCal)) || any(isnan(predCV)) || ~all(isfinite(yCal(:))) || ~all(isfinite(yCV(:)))
            errID(cIdx) = "patworks:modelSelection:InvalidScore";
            errMsg(cIdx) = "Nonfinite calibration or cross-validation predictions.";
            continue
        end
        errorCal(cIdx) = sum(w .* (predCal ~= truth)) / sum(w);
        errorCV(cIdx) = sum(wEval .* (predCV ~= truthEval)) / sum(wEval);
        recall = zeros(1, numel(present));
        for k = 1:numel(present)
            inClass = truthEval == present(k);
            recall(k) = sum(wEval(inClass) .* (predCV(inClass) == present(k))) / sum(wEval(inClass));
        end
        balancedCV(cIdx) = mean(recall);
        rmsec(cIdx) = mean(sqrt(sum(w .* (yCal - indicator).^2, 1) / sum(w)));
        rmsecv(cIdx) = mean(sqrt(sum(wEval .* (yCV - indicatorEval).^2, 1) / sum(wEval)));
        if rmsec(cIdx) > 0
            ratio(cIdx) = rmsecv(cIdx) / rmsec(cIdx);
        elseif rmsecv(cIdx) == 0
            ratio(cIdx) = 1;
        else
            ratio(cIdx) = Inf;
        end
        status(cIdx) = "passed";
    end
    res = struct( ...
        'NumVariables', numVars, ...
        'SupportIndices', uint32(supportIdx(:).'), ...
        'ErrorRateCal', errorCal, ...
        'ErrorRateCV', errorCV, ...
        'BalancedErrorCV', 1 - balancedCV, ...
        'AccuracyCV', 1 - errorCV, ...
        'BalancedAccuracyCV', balancedCV, ...
        'RMSEC', rmsec, ...
        'RMSECV', rmsecv, ...
        'Ratio', ratio, ...
        'Status', status, ...
        'ErrorIdentifier', errID(:), ...
        'ErrorMessage', errMsg(:), ...
        'OOFTensor', oofTensor, ...
        'OOFClass', oofClass);
end

function val = quickR2(moments)
    % Mean R2 over the responses whose reference is not constant.
    valid = ~moments.Constant;
    if ~any(valid)
        val = NaN;
    else
        val = mean(moments.R2(valid));
    end
end

function [slopeVal, syxVal] = quickSlopeSyx(moments, n)
    valid = ~moments.Constant;
    if n < 2 || ~any(valid)
        slopeVal = NaN;
        syxVal = NaN;
        return
    end
    slopeVal = mean(moments.Slope(valid));
    if n >= 3
        syxVal = mean(moments.LineSD(valid));
    else
        syxVal = NaN;
    end
end

function unitOut = failEntireUnit(pipeIndices, ~, ~, nComp, problem, cfg, tStart)
    if cfg.ErrorAction == "error"
        rethrow(problem);
    end
    if isfield(cfg, 'Task') && cfg.Task == "classification"
        emptyRes = struct( ...
            'NumVariables', NaN, ...
            'SupportIndices', uint32([]), ...
            'ErrorRateCal', nan(nComp, 1), ...
            'ErrorRateCV', nan(nComp, 1), ...
            'BalancedErrorCV', nan(nComp, 1), ...
            'AccuracyCV', nan(nComp, 1), ...
            'BalancedAccuracyCV', nan(nComp, 1), ...
            'RMSEC', nan(nComp, 1), ...
            'RMSECV', nan(nComp, 1), ...
            'Ratio', nan(nComp, 1), ...
            'Status', repmat("failed", nComp, 1), ...
            'ErrorIdentifier', repmat(string(problem.identifier), nComp, 1), ...
            'ErrorMessage', repmat(string(problem.message), nComp, 1), ...
            'OOFTensor', [], ...
            'OOFClass', []);
        pipeResults = repmat({emptyRes}, numel(pipeIndices), 1);
        unitOut = struct('PipeIndices', pipeIndices(:), 'PipeResults', {pipeResults}, 'Seconds', toc(tStart));
        return
    end
    emptyRes = struct( ...
        'NumVariables', NaN, ...
        'SupportIndices', uint32([]), ...
        'RMSEC', nan(nComp, 1), ...
        'RMSECV', nan(nComp, 1), ...
        'Ratio', nan(nComp, 1), ...
        'R2Cal', nan(nComp, 1), ...
        'R2CV', nan(nComp, 1), ...
        'BiasCV', nan(nComp, 1), ...
        'SEPCV', nan(nComp, 1), ...
        'SyxCV', nan(nComp, 1), ...
        'SlopeCV', nan(nComp, 1), ...
        'Status', repmat("failed", nComp, 1), ...
        'ErrorIdentifier', repmat(string(problem.identifier), nComp, 1), ...
        'ErrorMessage', repmat(string(problem.message), nComp, 1), ...
        'OOFTensor', []);
    pipeResults = repmat({emptyRes}, numel(pipeIndices), 1);
    unitOut = struct('PipeIndices', pipeIndices(:), 'PipeResults', {pipeResults}, 'Seconds', toc(tStart));
end
