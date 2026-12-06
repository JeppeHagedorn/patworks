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

    for fold = 1:f
        if ~any(active)
            break
        end
        if seeded
            RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', ...
                mod(double(config.Seed) + foldOffset + fold - 1, 4294967296)));
        end
        training = splits(fold).TrainIndices;
        test = splits(fold).TestIndices;
        nTest = numel(test);
        try
            if sliceOnly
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
                prefix = factory(candidate);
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

            feasible = components <= min(size(trainX));
            for component = find(active & ~feasible(:)).'
                fail(component, MException('patworks:regression:TooManyComponents', ...
                    'NumComponents must not exceed min(samples,features) in every training split.'));
            end
            requested = find(active);
            if isempty(requested)
                break
            end

            maxComp = max(components(requested));
            canFastIKPLS = config.FastIKPLS && size(trainX, 1) >= 2 && ~isempty(testX) && ...
                isnumeric(trainX) && isreal(trainX) && ismatrix(trainX) && all(isfinite(trainX(:))) && ...
                isnumeric(testX) && isreal(testX) && ismatrix(testX) && all(isfinite(testX(:)));
            if canFastIKPLS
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

function restoreStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
