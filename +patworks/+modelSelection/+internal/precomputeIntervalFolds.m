function [foldCache, prepWork, pathOpts] = precomputeIntervalFolds( ...
        X, y, splits, prepCandidates, prepFactory, p, axis, options, direction, refit)
    %precomputeIntervalFolds - Fit full-spectrum preprocessing once per (setting, fold)
    %   Returns S-by-F FOLDCACHE, PREPWORK, and optional PATHOPTS struct.
    %   FOLDCACHE(s, f) holds the fold's transformed TrainX and TestX, the
    %   Error that replaced them, Seconds, HasStages and Stages (the
    %   unfitted full-spectrum stages the factory returned for that fold).
    %   TrainX and TestX of a fold without stages are filled only when the
    %   cache is read: with fewer than three outputs, or when it travels in
    %   PATHOPTS because another fold has stages or an error. Otherwise the
    %   path search cuts its columns from X (PATHOPTS.FeatureSliceOnly).

    callerStream = RandStream.getGlobalStream();
    callerState = callerStream.State;
    restoreCaller = onCleanup(@() restoreStream(callerStream, callerState));

    S = numel(prepCandidates);
    F = numel(splits);
    sampleNames = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, [], size(X, 1));

    trainMeta = cell(1, F);
    testMeta = cell(1, F);
    for f = 1:F
        trainMeta{f} = patworks.modelSelection.internal.sliceMetadata( ...
            options.Metadata, options.SampleMetadata, splits(f).TrainIndices, sampleNames);
        testMeta{f} = patworks.modelSelection.internal.sliceMetadata( ...
            options.Metadata, options.SampleMetadata, splits(f).TestIndices, sampleNames);
    end

    % Stages: the unfitted full-spectrum stages of the fold's prefix (a cell,
    % {} without preprocessing; [] when the prefix could not be built), from
    % which intervalFoldGrams recognises stateless linear filters.
    template = struct('TrainX', [], 'TestX', [], 'Error', [], 'Seconds', 0, 'HasStages', false, ...
        'Stages', []);
    foldCache = repmat(template, S, F);
    prepWork = struct('PreprocessingFitCalls', 0);
    withoutRows = false(S, F);   % stage-free folds whose rows are not copied yet

    for s = 1:S
        stageSetting = struct('Settings', prepCandidates(s));
        for f = 1:F
            tStart = tic;
            if isfield(options, 'Seed') && ~isempty(options.Seed)
                % fold f runs with the global stream seeded Seed+f-1
                RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', ...
                    mod(double(options.Seed) + f - 1, 4294967296)));
            end
            trIdx = splits(f).TrainIndices;
            teIdx = splits(f).TestIndices;
            try
                [stagePipe, stages] = patworks.modelSelection.internal.intervalPrefix( ...
                    stageSetting, prepFactory, p, axis, options.Metadata);
                foldCache(s, f).Stages = stages;
                if isempty(stagePipe)
                    withoutRows(s, f) = true;
                else
                    patworks.modelSelection.internal.validatePrefix(stagePipe);
                    prepWork.PreprocessingFitCalls = prepWork.PreprocessingFitCalls + 1;
                    [trX, fittedStage] = stagePipe.fitTransform( ...
                        X(trIdx, :), y(trIdx, :), Metadata=trainMeta{f});
                    foldCache(s, f).TrainX = trX;
                    foldCache(s, f).TestX = fittedStage.transform(X(teIdx, :), Metadata=testMeta{f});
                    foldCache(s, f).HasStages = true;
                end
            catch problem
                if strcmp(options.ErrorAction, 'error')
                    rethrow(problem);
                end
                foldCache(s, f).Error = problem;
            end
            foldCache(s, f).Seconds = toc(tStart);
        end
    end

    % Copying the rows of every fold costs F times the memory of X, so it is
    % done only for a cache that somebody reads.
    featureSliceOnly = nargout >= 3 && ~any([foldCache.HasStages]) && ...
        all(arrayfun(@(fold) isempty(fold.Error), foldCache), 'all');
    if ~featureSliceOnly
        for f = find(any(withoutRows, 1))
            settings = withoutRows(:, f);
            [foldCache(settings, f).TrainX] = deal(X(splits(f).TrainIndices, :));
            [foldCache(settings, f).TestX] = deal(X(splits(f).TestIndices, :));
        end
    end

    if nargout >= 3
        if nargin < 9 || isempty(direction)
            direction = options.Direction;
        end
        if nargin < 10
            refit = options.Refit;
        end
        pathOpts = buildIntervalPathOpts(options, foldCache, featureSliceOnly, ...
            prepWork.PreprocessingFitCalls, direction, refit);
    end
    clear restoreCaller
end

function pathOpts = buildIntervalPathOpts(options, foldCache, featureSliceOnly, prepFits, direction, refit)
    % Groups and FoldIDs can be cell arrays of labels: struct() would expand
    % them to one element per row unless they are wrapped.
    pathOpts = struct( ...
        'Splits', options.Splits, 'Groups', {options.Groups}, 'FoldIDs', {options.FoldIDs}, ...
        'ModelOptions', options.ModelOptions, 'Scoring', options.Scoring, 'ScoreTolerance', [], ...
        'Direction', direction, 'ErrorAction', options.ErrorAction, 'Refit', refit, ...
        'Metadata', options.Metadata, 'SampleMetadata', options.SampleMetadata, ...
        'SampleWeights', options.SampleWeights, 'Aggregation', options.Aggregation, ...
        'NJobs', options.NJobs);
    if isfield(options, 'Seed')
        pathOpts.Seed = options.Seed;
    end
    if featureSliceOnly
        pathOpts.FeatureSliceOnly = true;
    else
        pathOpts.PrecomputedFolds = foldCache;
        pathOpts.PrecomputedPrepFits = prepFits;
    end
end

function restoreStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
