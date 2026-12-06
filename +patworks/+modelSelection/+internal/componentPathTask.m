function output = componentPathTask(factory, candidate, components, X, y, splits, config)
    %componentPathTask - Fit one independent settings group or fold path
    %   OUTPUT retains fold-local predictions, failures, and actual fit work.
    %   Each fold fits one prefix and one maximum feasible component path.

    started = tic;
    a = numel(components);
    f = numel(splits);
    qTargets = size(y, 2);
    active = true(a, 1);
    scores = NaN(a, f);
    predictions = cell(a, f);
    identifiers = strings(a, 1);
    messages = strings(a, 1);
    work = struct('PreprocessingFitCalls', 0, 'PLSFitCalls', 0);
    usePrecomputed = ~isempty(config.PrecomputedFolds);
    sliceOnly = config.FeatureSliceOnly;
    % Fold k (of the whole design) runs with the global stream seeded
    % Seed+k-1, as in crossValidate; the caller's stream is restored.
    seeded = isfield(config, 'Seed') && ~isempty(config.Seed);
    foldOffset = 0;
    if isfield(config, 'FoldOffset')
        foldOffset = config.FoldOffset;
    end
    if seeded
        callerStream = RandStream.getGlobalStream();
        callerState = callerStream.State;
        restoreCaller = onCleanup(@() restoreStream(callerStream, callerState)); %#ok<NASGU>
    end

    % Batched PLS1 (docs/PERFORMANCE.md): every fold's path from one solve;
    % a fold the engine flags (rank, stability limit) takes the code below.
    batched = isfield(config, 'Batched') && config.Batched;
    hasProbe = isfield(config, 'HasProbe') && config.HasProbe;
    fast = struct('Paths', {cell(1, f)}, 'Source', [], 'SourceKind', "", 'PrefixCalls', 0);
    if batched
        fast = batchedFoldPaths(candidate, components, X, y, splits, config, hasProbe);
        work.PreprocessingFitCalls = work.PreprocessingFitCalls + fast.PrefixCalls;
    end

    for fold = 1:f
        if ~any(active)
            break
        end
        if seeded
            stream = RandStream('mt19937ar', 'Seed', ...
                mod(double(config.Seed) + foldOffset + fold - 1, 4294967296));
            if hasProbe && fold == 1 && fast.SourceKind == ""
                stream.State = config.ProbedPrefix.State;   % after the probe's factory call
            end
            RandStream.setGlobalStream(stream);
        end
        training = splits(fold).TrainIndices;
        test = splits(fold).TestIndices;
        nTest = numel(test);
        fastPath = fast.Paths{fold};
        try
            if fast.SourceKind == "matrix"
                trainX = [];
                testX = fast.Source(test, :);
                trainSize = [numel(training), size(fast.Source, 2)];
                if sliceOnly
                    work.PreprocessingFitCalls = work.PreprocessingFitCalls + 1;
                end
            elseif fast.SourceKind == "cache"
                cached = config.PrecomputedFolds(candidate.PreprocessingIndex, fold);
                trainX = [];
                testX = cached.TestX(:, candidate.Features);
                trainSize = [size(cached.TrainX, 1), numel(candidate.Features)];
            elseif sliceOnly
                trainX = X(training, candidate.Features);
                testX = X(test, candidate.Features);
                work.PreprocessingFitCalls = work.PreprocessingFitCalls + 1;
            elseif usePrecomputed
                cached = config.PrecomputedFolds(candidate.PreprocessingIndex, fold);
                if ~isempty(cached.Error)
                    rethrow(cached.Error);
                end
                trainX = cached.TrainX(:, candidate.Features);
                testX = cached.TestX(:, candidate.Features);
            else
                if hasProbe && fold == 1
                    prefix = config.ProbedPrefix.Prefix;
                else
                    prefix = factory(candidate);
                end
                config.ValidatePrefix(prefix);
                trainX = X(training, :);
                testX = X(test, :);
                if ~isempty(prefix)
                    work.PreprocessingFitCalls = work.PreprocessingFitCalls + 1;
                    [trainX, fittedPrefix] = prefix.fitTransform( ...
                        trainX, y(training, :), Metadata=config.TrainMeta{fold});
                    testX = fittedPrefix.transform(testX, Metadata=config.TestMeta{fold});
                end
            end

            if fast.SourceKind == ""
                trainSize = size(trainX);
            end
            feasible = components <= min(trainSize);
            for component = find(active & ~feasible(:)).'
                fail(component, MException('patworks:regression:TooManyComponents', ...
                    'NumComponents must not exceed min(samples,features) in every training split.'));
            end
            requested = find(active);
            if isempty(requested)
                break
            end

            maxComp = max(components(requested));
            useBatched = ~isempty(fastPath) && ~fastPath.Doubtful && ...
                fastPath.Stable >= maxComp && size(fastPath.Path, 1) >= maxComp;
            if fast.SourceKind ~= "" && ~useBatched
                % exact fold fit on the same (already transformed) rows
                if fast.SourceKind == "matrix"
                    trainX = fast.Source(training, :);
                else
                    trainX = cached.TrainX(:, candidate.Features);
                end
            end
            canFastIKPLS = config.FastIKPLS && size(trainX, 1) >= 2 && ~isempty(testX) && ...
                isnumeric(trainX) && isreal(trainX) && ismatrix(trainX) && all(isfinite(trainX(:))) && ...
                isnumeric(testX) && isreal(testX) && ismatrix(testX) && all(isfinite(testX(:)));
            if useBatched
                work.PLSFitCalls = work.PLSFitCalls + 1;
                path = fastPath.Path(1:maxComp, :, :);
            elseif canFastIKPLS
                work.PLSFitCalls = work.PLSFitCalls + 1;
                state = patworks.regression.internal.fitIKPLS( ...
                    trainX, y(training, :), maxComp, config.PLSSpec.Scale, ...
                    config.PLSSpec.Algorithm, config.PLSSpec.DType, false);
                pIn = size(trainX, 2);
                if config.PLSSpec.Scale
                    scaledTest = (cast(testX, config.PLSSpec.DType) - state.XMean) ./ state.XStd;
                else
                    scaledTest = cast(testX, config.PLSSpec.DType) - state.XMean;
                end
                coefs = reshape(permute(state.ComponentCoefficients, [2, 3, 1]), pIn, qTargets * maxComp);
                rawPred = permute(reshape(scaledTest * coefs, nTest, qTargets, maxComp), [3, 1, 2]);
                if config.PLSSpec.Scale
                    path = rawPred .* reshape(state.YStd, 1, 1, []) + reshape(state.YMean, 1, 1, []);
                else
                    path = rawPred + reshape(state.YMean, 1, 1, []);
                end
            else
                model = config.NewModel(maxComp);
                work.PLSFitCalls = work.PLSFitCalls + 1;
                fitted = model.fit(trainX, y(training, :));
                path = config.PredictPath(fitted, testX);
            end

            weights = [];
            if ~isempty(config.Weights)
                weights = config.Weights(test);
            end
            zeroWeight = ~isempty(weights) && ~any(weights > 0);
            if zeroWeight && config.Aggregation ~= "pooled"
                error('patworks:modelSelection:InvalidWeights', ...
                    'Every test split needs positive total weight.');
            end
        catch problem
            for component = find(active).'
                fail(component, problem);
            end
            break
        end

        if ~config.Classification && config.FastMetricName ~= "" && all(isfinite(path(:)))
            allowUndef = config.Aggregation == "pooled";
            if ~zeroWeight
                batchScores = patworks.metrics.internal.scoreRegressionPath( ...
                    config.FastMetricName, y(test, :), path, components(requested), weights);
            end
            for idx = 1:numel(requested)
                component = requested(idx);
                compNum = components(component);
                if ~zeroWeight
                    val = batchScores(idx);
                    if ~isfinite(val) && ~(allowUndef && isnan(val))
                        fail(component, MException('patworks:modelSelection:InvalidScore', ...
                            'Scoring must return a finite real numeric scalar.'));
                        continue
                    end
                    scores(component, fold) = val;
                end
                if qTargets == 1
                    predictions{component, fold} = path(compNum, :, 1).';
                else
                    predictions{component, fold} = reshape(path(compNum, :, :), nTest, qTargets);
                end
            end
        else
            for component = requested(:).'
                if config.Classification
                    prediction = path(:, components(component));
                else
                    prediction = reshape(path(components(component), :, :), nTest, qTargets);
                end
                try
                    if ~zeroWeight
                        scores(component, fold) = config.ScorePrediction( ...
                            config.Scoring, y(test, :), prediction, weights, config.Aggregation == "pooled");
                    end
                    predictions{component, fold} = prediction;
                catch problem
                    fail(component, problem);
                end
            end
        end
    end

    output = struct( ...
        'Active', active, ...
        'FoldScores', scores, ...
        'Predictions', {predictions}, ...
        'Identifiers', identifiers, ...
        'Messages', messages, ...
        'Work', work, ...
        'Seconds', toc(started));

    function fail(component, problem)
        if strcmp(config.ErrorAction, 'error')
            if isempty(problem.stack)
                throw(problem);
            else
                rethrow(problem);
            end
        end
        active(component) = false;
        identifiers(component) = string(problem.identifier);
        messages(component) = string(problem.message);
    end
end

function fast = batchedFoldPaths(candidate, components, X, y, splits, config, hasProbe)
    % Out-of-fold prediction paths (A-by-nTest) of every fold from one
    % batched PLS1 solve: engine B (fold Gram matrices) for interval
    % candidates, engine A (weight matrix over the folds) for the
    % full-spectrum or row-wise stateless prefix. Returns no paths (and the
    % task runs as before) when the prefix is not stateless or fails.
    f = numel(splits);
    fast = struct('Paths', {cell(1, f)}, 'Source', [], 'SourceKind', "", 'PrefixCalls', 0);
    scale = config.PLSSpec.Scale;
    trainCounts = arrayfun(@(s) numel(s.TrainIndices), splits);
    gram = [];
    if ~isempty(config.FoldGrams)
        if config.FeatureSliceOnly
            gram = config.FoldGrams{1};
        else
            gram = config.FoldGrams{candidate.PreprocessingIndex};
        end
    end

    if ~isempty(gram)
        J = candidate.Features;
        A = deepestFeasible(components, numel(J), trainCounts);
        if A < 1
            return
        end
        % a fold whose Gram route is estimated to lose more than the
        % tolerance (eps * cond of the Lanczos tridiagonal) is refitted
        [B, b0, info] = gram.solve(J, A, scale, ...
            patworks.regression.internal.fastPLS1Tuning("GramTolerance"));
        if config.FeatureSliceOnly
            fast.SourceKind = "matrix";
            fast.Source = X(:, J);
        else
            fast.SourceKind = "cache";
        end
        for fold = 1:f
            if fast.SourceKind == "matrix"
                testX = fast.Source(splits(fold).TestIndices, :);
            else
                cached = config.PrecomputedFolds(candidate.PreprocessingIndex, fold);
                testX = cached.TestX(:, J);
            end
            coefficients = reshape(B(:, 1, fold, :), numel(J), A);
            predictions = testX * coefficients + reshape(b0(1, fold, :), 1, A);
            fast.Paths{fold} = struct('Path', predictions.', ...
                'Stable', info.Stable(1, fold), 'Doubtful', info.Doubtful(1, fold));
        end
        return
    end
    if ~isempty(config.PrecomputedFolds)
        return   % per-fold preprocessing without Gram matrices: exact path
    end

    if config.FeatureSliceOnly
        Xp = X(:, candidate.Features);
    else
        % Only a probed prefix (built once by componentPathSearch) is used,
        % so the factory is not called more often than before.
        if ~hasProbe || ~patworks.modelSelection.internal.isStatelessPrefix(config.ProbedPrefix.Prefix)
            return
        end
        prefix = config.ProbedPrefix.Prefix;
        Xp = X;
        if ~isempty(prefix)
            try
                config.ValidatePrefix(prefix);
                [Xp, ~] = prefix.fitTransform(X, y, Metadata=config.FullMeta);
                Xp = double(Xp);
            catch
                return   % the fold loop raises (or records) it as before
            end
            if ~all(isfinite(Xp), 'all')
                return
            end
            fast.PrefixCalls = 1;
        end
    end
    A = deepestFeasible(components, size(Xp, 2), trainCounts);
    if A < 1
        return
    end
    fast.SourceKind = "matrix";
    fast.Source = Xp;
    n = size(Xp, 1);
    chunk = 128;
    for first = 1:chunk:f
        folds = first:min(first + chunk - 1, f);
        Wt = zeros(n, numel(folds));
        for j = 1:numel(folds)
            Wt(:, j) = accumarray(splits(folds(j)).TrainIndices(:), 1, [n, 1]);
        end
        out = patworks.regression.internal.resamplePLS1(Xp, y, A, Wt, struct( ...
            'Scale', scale, 'Coefficients', false, 'PredictRows', true, 'ChunkSize', chunk));
        for j = 1:numel(folds)
            test = splits(folds(j)).TestIndices;
            fast.Paths{folds(j)} = struct('Path', reshape(out.Pred(test, j, :), numel(test), A).', ...
                'Stable', out.Stable(j), 'Doubtful', out.Doubtful(j));
        end
    end
end

function A = deepestFeasible(components, width, trainCounts)
    % Largest requested count that every fold can fit (others fail in the
    % fold loop as before); 0 when there is none.
    feasible = components(components <= min(width, min(trainCounts)));
    A = max([feasible(:); 0]);
end

function restoreStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
