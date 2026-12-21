function result = evaluateCandidate(factory, settings, X, y, options, parallel)
    %evaluateCandidate - Evaluate one independent candidate without ranking
    %   RESULT = evaluateCandidate(...) retains a candidate error for
    %   deterministic client-side error handling and ranking.
    %
    %   See also patworks.modelSelection.gridSearch

    started = tic;
    result = struct('Score', NaN, 'CV', [], 'Problem', [], 'Seconds', 0);
    try
        innerJobs = 1;
        if ~parallel && isfield(options, 'NJobs') && ...
                (ischar(options.NJobs) || isstring(options.NJobs)) && ...
                strcmp(options.NJobs, "auto")
            innerJobs = "auto";
        end
        seed = 2300;   % crossValidate's default
        if isfield(options, 'Seed')
            seed = options.Seed;
        end
        % A non-converged MissingX="em" fold fails the candidate (below), so
        % its per-fold warning (also on parallel workers) would only repeat
        % the recorded error.
        allowNonconverged = isfield(options, 'AllowNonconvergedEM') && ...
            options.AllowNonconvergedEM;
        % crossValidate's options (validated by the search) plus the
        % internal ReissueEMWarnings, which crossValidate does not offer.
        cvOptions = struct('FoldIDs', {options.FoldIDs}, 'Splits', {options.Splits}, ...
            'Groups', {options.Groups}, 'Scoring', {options.Scoring}, ...
            'Aggregation', string(options.Aggregation), ...
            'SampleWeights', {options.SampleWeights}, 'Metadata', options.Metadata, ...
            'SampleMetadata', options.SampleMetadata, 'ReturnModels', false, ...
            'ReturnIndices', true, 'NJobs', {innerJobs}, 'Seed', seed, ...
            'ReissueEMWarnings', allowNonconverged);
        cv = patworks.modelSelection.internal.crossValidateCore(@construct, X, y, cvOptions);
        if ~allowNonconverged
            patworks.modelSelection.internal.requireEMConvergence(cv);
        end
        if ~isfinite(cv.Score)
            error('patworks:modelSelection:InvalidScore', ...
                'Candidate selection score is undefined or nonfinite and cannot be ranked.');
        end
        result.Score = cv.Score;
        result.CV = cv;
    catch problem
        if strcmp(options.ErrorAction, 'error')
            rethrow(problem);
        end
        result.Problem = problem;
    end
    result.Seconds = toc(started);

    function estimator = construct()
        estimator = factory(settings);
        if parallel || patworks.internal.isParallelWorker()
            requireSeeded(estimator);
        end
    end
end

function requireSeeded(estimator)
    if isprop(estimator, 'NJobs')
        jobs = estimator.NJobs;
        serial = isempty(jobs) || (isnumeric(jobs) && isreal(jobs) && ...
            isscalar(jobs) && isfinite(jobs) && jobs == 1);
        nativeAuto = startsWith(class(estimator), 'patworks.') && ...
            (ischar(jobs) || isstring(jobs)) && strcmp(jobs, "auto");
        if ~serial && ~nativeAuto
            error('patworks:modelSelection:NestedParallelSearch', ...
                'Parallel search requires serial inner estimators (NJobs=1).');
        end
    end
    if isa(estimator, 'patworks.augmentation.Augmenter') && ...
            ~(isnumeric(estimator.Seed) && isscalar(estimator.Seed))
        error('patworks:modelSelection:UnseededParallelEstimator', ...
            'Parallel search augmenters require explicit integer seeds.');
    end
    if isa(estimator, 'patworks.Pipeline')
        for index = 1:numel(estimator.Steps)
            requireSeeded(estimator.Steps{index});
        end
    elseif isa(estimator, 'patworks.compose.ColumnTransformer')
        for index = 1:size(estimator.Branches, 1)
            branch = estimator.Branches{index, 2};
            if isa(branch, 'patworks.Transformer')
                requireSeeded(branch);
            end
        end
    end
end
