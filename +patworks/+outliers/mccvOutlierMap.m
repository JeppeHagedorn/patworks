function result = mccvOutlierMap(template, X, y, options)
    %mccvOutlierMap - Find samples that predict badly whichever samples train the model
    %   R = patworks.outliers.mccvOutlierMap(TEMPLATE, X, Y) repeatedly splits
    %   the calibration samples (or whole Groups) at random into training and
    %   validation subsets (Monte Carlo CV), refits TEMPLATE on each training
    %   subset and records every sample's prediction errors when it is left
    %   out. Samples with a large mean absolute error, or with errors that vary
    %   a lot between splits, are flagged. Use it to find suspect reference
    %   values and samples whose prediction depends on the training set; use
    %   CooksDistance for the influence of a sample on one fitted model.
    %
    %   Inputs:
    %       TEMPLATE - a number of LVs (PLS with Scale=false), an unfitted PLS,
    %                  or an unfitted Pipeline ending in a regressor
    %       X, Y     - numeric calibration spectra and a single response column
    %
    %   Options:
    %       NumResamples  - number of random splits, at least 20 (250)
    %       SampleFraction - share of samples (or groups) used for training,
    %                       0.5 to 0.95 (0.80)
    %       Groups        - one label per sample; samples of a group stay
    %                       together (at least 4 groups) ([] = single samples)
    %       ThresholdZ    - cut-off in robust SDs above the median, for both the
    %                       mean error and the error SD (3)
    %       SampleIDs     - names for the result table ([] = "Sample 1", ...)
    %       Seed          - random seed; results do not depend on NJobs (2300)
    %       NJobs         - parallel workers ("auto"; 1 = serial)
    %       Metadata      - pipeline metadata passed to fit and predict (struct())
    %
    %   Result (struct):
    %       SampleTable    - one row per sample: SampleIndex, SampleID,
    %                        TestCount, MeanAbsError, MeanSignedError, ErrorSD,
    %                        SampleRMSE, Category
    %       Category       - "inlier", "y-error-suspect" (high mean error),
    %                        "leverage-sensitive" (high error SD) or
    %                        "joint-outlier" (both)
    %       FlaggedIndices - rows that are not "inlier"
    %       MeanCutoff, SDCutoff - the two cut-offs (median + ThresholdZ*MAD)
    %       PooledRMSE     - RMSE over all out-of-sample predictions
    %       MeanAbsError, MeanSignedError, ErrorSD, TestCount, NumResamples,
    %       SampleFraction (also as NumIterations, TrainFraction), ThresholdZ,
    %       Seed, Execution
    %
    %   Notes:
    %       A split whose fit fails is skipped without a warning; samples left
    %       out fewer than twice are never flagged (check TestCount). A plain
    %       PLS (with row-wise stateless steps) solves all splits in one
    %       batched run (serial; docs/PERFORMANCE.md).
    %       Guide: docs/DIAGNOSTICS.md.
    %       NumIterations= is a deprecated alias of NumResamples= (warns once per session).
    %       TrainFraction= is a deprecated alias of SampleFraction= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       R = patworks.outliers.mccvOutlierMap(4, cal.X, cal.Y, NumResamples=50, SampleIDs=cal.Samples.SampleID, NJobs=1);
    %       disp(R.SampleTable(R.FlaggedIndices, ["SampleID" "MeanAbsError" "ErrorSD" "Category"]))
    %       fig = patworks.plotting.plotMCCVOutliers(R, Visible="off");
    %       close(fig);
    %
    %   See also patworks.plotting.plotMCCVOutliers, patworks.outliers.CooksDistance,
    %   patworks.outliers.StudentizedResiduals, patworks.modelSelection.makeSplits

    arguments
        template
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        options.NumResamples (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.NumResamples, 20)} = 250
        options.NumIterations (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.NumIterations, 20)}   % deprecated alias of NumResamples
        options.SampleFraction (1,1) double {mustBeGreaterThanOrEqual(options.SampleFraction, 0.5), mustBeLessThanOrEqual(options.SampleFraction, 0.95)} = 0.80
        options.TrainFraction (1,1) double {mustBeGreaterThanOrEqual(options.TrainFraction, 0.5), mustBeLessThanOrEqual(options.TrainFraction, 0.95)}   % deprecated alias of SampleFraction
        options.Groups = []
        options.SampleIDs = []
        options.ThresholdZ (1,1) double {mustBePositive, mustBeFinite} = 3.0
        options.Metadata (1,1) struct = struct()
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end
    options = patworks.internal.deprecatedOption(options, "TrainFraction", "SampleFraction", "patworks.outliers.mccvOutlierMap", 0.80);
    options = patworks.internal.deprecatedOption(options, "NumIterations", "NumResamples", "patworks.outliers.mccvOutlierMap", 250);

    X = patworks.internal.matrix(X);
    [N, P] = size(X);
    yMat = patworks.regression.internal.responseMatrix(y, N);
    if size(yMat, 2) ~= 1
        error('patworks:outliers:SingleTargetRequired', ...
            'mccvOutlierMap requires a single-column response vector Y.');
    end

    isIntegerRank = isnumeric(template) && isscalar(template) && ...
        isfinite(template) && template >= 1 && fix(template) == template;
    if isIntegerRank
        estimator = patworks.regression.PLS( ...
            NumComponents=double(template), Scale=false);
    else
        patworks.modelSelection.internal.validateEstimator(template, true);
        estimator = template;
    end

    fastPLS = isa(estimator, 'patworks.regression.PLS') && ...
        ~isa(estimator, 'patworks.classification.PLSDA') && isnumeric(estimator.Algorithm);
    plsSpec = struct();
    minTrain = 4;
    if fastPLS
        plsSpec = struct( ...
            'NumComponents', estimator.NumComponents, ...
            'Scale', estimator.Scale, ...
            'Algorithm', estimator.Algorithm, ...
            'DType', estimator.DType);
        minTrain = plsSpec.NumComponents + 2;
    end

    if isempty(options.SampleIDs)
        sampleIDs = "Sample " + string(1:N).';
    else
        sampleIDs = reshape(string(options.SampleIDs), N, 1);
    end

    hasGroups = ~isempty(options.Groups);
    if hasGroups
        if numel(options.Groups) ~= N
            error('patworks:outliers:GroupMismatch', ...
                'Groups must have one entry per sample (%d).', N);
        end
        [~, ~, groupCodes] = unique(options.Groups(:), 'stable');
        nUnits = max(groupCodes);
        if nUnits < 4
            error('patworks:outliers:TooFewGroups', ...
                'At least 4 distinct groups are required for grouped MCCV.');
        end
        unitMembers = accumarray(groupCodes, (1:N).', [nUnits, 1], @(v) {v});
        nTrainUnits = max(2, min(nUnits - 1, round(options.SampleFraction * nUnits)));
    else
        nUnits = N;
        unitMembers = {};
        if N - 1 < minTrain
            error('patworks:outliers:TooFewSamples', ...
                ['%d samples leave no test sample after the %d training ', ...
                'samples the model needs.'], N, minTrain);
        end
        nTrainUnits = max(minTrain, min(N - 1, round(options.SampleFraction * N)));
    end

    [~, callerCleanup] = patworks.internal.mcStreams(options.Seed, 1, true); %#ok<ASGLU>
    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>

    B = options.NumResamples;
    % Plain PLS1 (or stateless row-wise steps before it): one batched,
    % BLAS-threaded solve on the client instead of parallel per-split fits.
    batched = patworks.regression.internal.fastPLS1Template(estimator, X, yMat);
    if batched.Eligible
        execPlan = patworks.internal.parallelPlan(B, NJobs=1, ...
            WorkEstimate=double(N * P) * B * 4, TaskName="mccvOutlierMap");
        execPlan.NJobsRequested = options.NJobs;
        execPlan.Reason = "batched-pls1";
    else
        execPlan = patworks.internal.parallelPlan(B, NJobs=options.NJobs, ...
            WorkEstimate=double(N * P) * B * 4, TaskName="mccvOutlierMap");
    end

    cfg = struct( ...
        'HasGroups', hasGroups, ...
        'NumUnits', nUnits, ...
        'NumTrainUnits', nTrainUnits, ...
        'UnitMembers', {unitMembers}, ...
        'FastPLS', fastPLS, ...
        'PLSSpec', plsSpec, ...
        'Estimator', estimator, ...
        'Metadata', options.Metadata, ...
        'Seed', options.Seed);

    if batched.Eligible
        outputs = batchedSplitTasks(B, X, yMat, cfg, batched, options.Metadata);
    else
        shared = patworks.internal.poolConstant( ...
            struct('X', X, 'YMat', yMat, 'Cfg', cfg), execPlan);
        outputs = patworks.internal.executeTasks( ...
            @(b) runSplitTask(b, shared.Value.X, shared.Value.YMat, shared.Value.Cfg), execPlan);
    end

    errMatrix = NaN(N, B);
    for b = 1:B
        out = outputs{b};
        if out.Success
            errMatrix(out.TestIdx, b) = out.Errors;
        end
    end

    counts = sum(isfinite(errMatrix), 2);
    meanAbsErr = mean(abs(errMatrix), 2, 'omitnan');
    meanSignedErr = mean(errMatrix, 2, 'omitnan');
    errSD = std(errMatrix, 0, 2, 'omitnan');
    rmsePerSample = sqrt(mean(errMatrix.^2, 2, 'omitnan'));

    validMask = counts >= 2 & isfinite(meanAbsErr) & isfinite(errSD);
    meanCutoff = madCutoff(meanAbsErr(validMask), options.ThresholdZ);
    sdCutoff = madCutoff(errSD(validMask), options.ThresholdZ);

    highMean = validMask & (meanAbsErr > meanCutoff);
    highSD = validMask & (errSD > sdCutoff);
    category = repmat("inlier", N, 1);
    category(highMean & ~highSD) = "y-error-suspect";
    category(~highMean & highSD) = "leverage-sensitive";
    category(highMean & highSD) = "joint-outlier";

    sampleTbl = table( ...
        (1:N).', sampleIDs, counts, meanAbsErr, meanSignedErr, errSD, rmsePerSample, category, ...
        'VariableNames', {'SampleIndex', 'SampleID', 'TestCount', 'MeanAbsError', ...
        'MeanSignedError', 'ErrorSD', 'SampleRMSE', 'Category'});

    pooledSq = errMatrix(isfinite(errMatrix)).^2;
    overallMCCVRMSE = sqrt(mean(pooledSq));

    result = struct( ...
        'SampleTable', sampleTbl, ...
        'MeanAbsError', meanAbsErr, ...
        'MeanSignedError', meanSignedErr, ...
        'ErrorSD', errSD, ...
        'TestCount', counts, ...
        'Category', category, ...
        'FlaggedIndices', find(category ~= "inlier"), ...
        'MeanCutoff', meanCutoff, ...
        'SDCutoff', sdCutoff, ...
        'ThresholdZ', options.ThresholdZ, ...
        'PooledRMSE', overallMCCVRMSE, ...
        'NumIterations', B, 'NumResamples', B, ...
        'TrainFraction', options.SampleFraction, 'SampleFraction', options.SampleFraction, ...
        'Seed', options.Seed, ...
        'Execution', execPlan);
end

function cutoff = madCutoff(values, z)
    scaleFactor = 1.482602218505602;
    center = median(values);
    spread = scaleFactor * median(abs(values - center));
    cutoff = center + z * max(spread, eps(max(center, 1)));
end

function [trIdx, teIdx] = drawSplit(b, N, cfg)
    st = patworks.internal.mcStreams(cfg.Seed, b);
    perm = randperm(st, cfg.NumUnits);
    trUnits = perm(1:cfg.NumTrainUnits);
    if cfg.HasGroups
        trIdx = sort(vertcat(cfg.UnitMembers{trUnits}));
        inTr = false(N, 1);
        inTr(trIdx) = true;
        teIdx = find(~inTr);
    else
        trIdx = sort(trUnits(:));
        teIdx = sort(perm(cfg.NumTrainUnits + 1:end).');
    end
end

function outputs = batchedSplitTasks(B, X, y, cfg, batched, metadata)
    % The same splits as runSplitTask (substream b of the same seed), solved
    % in one batched PLS1 run (resamplePLS1); splits that are rank-deficient
    % or near a stability limit, or that the template cannot fit, run
    % runSplitTask exactly as before.
    N = size(X, 1);
    Xp = X;
    if ~isempty(batched.Prefix)
        Xp = patworks.regression.internal.applyStatelessPrefix( ...
            batched.Prefix, X, y, metadata);
    end
    width = size(Xp, 2);
    A = batched.NumComponents;
    Wt = zeros(N, B);
    tests = cell(B, 1);
    counts = zeros(1, B);
    for b = 1:B
        [trIdx, teIdx] = drawSplit(b, N, cfg);
        Wt(trIdx, b) = 1;
        tests{b} = teIdx;
        if cfg.FastPLS
            % plain PLS: fitIKPLS with the count the training rows allow
            counts(b) = min([A, numel(trIdx) - 1, width]);
        elseif A <= min(numel(trIdx), width)
            counts(b) = A;   % a Pipeline fits PLS(NumComponents=A) as given
        end
    end
    feasible = counts >= 1;
    Amax = max([counts, 1]);
    out = patworks.regression.internal.resamplePLS1(Xp, y, Amax, Wt(:, feasible), ...
        struct('Scale', batched.Scale, 'Components', 1:Amax, ...
        'Coefficients', false, 'PredictRows', true));
    position = zeros(1, B);
    position(feasible) = 1:nnz(feasible);
    outputs = cell(B, 1);
    for b = 1:B
        r = position(b);
        usable = r > 0 && ~out.Doubtful(r) && out.Stable(r) >= counts(b);
        if ~usable
            outputs{b} = runSplitTask(b, X, y, cfg);
            continue
        end
        teIdx = tests{b};
        errors = out.Pred(teIdx, r, counts(b)) - y(teIdx, :);
        outputs{b} = struct('Success', all(isfinite(errors)), 'TestIdx', teIdx, 'Errors', errors);
    end
end

function out = runSplitTask(b, X, y, cfg)
    N = size(X, 1);
    [trIdx, teIdx] = drawSplit(b, N, cfg);
    out = struct('Success', false, 'TestIdx', teIdx, 'Errors', []);
    try
        if cfg.FastPLS
            k = min([cfg.PLSSpec.NumComponents, numel(trIdx) - 1, size(X, 2)]);
            if k < 1
                return
            end
            state = patworks.regression.internal.fitIKPLS( ...
                X(trIdx, :), y(trIdx, :), k, cfg.PLSSpec.Scale, ...
                cfg.PLSSpec.Algorithm, cfg.PLSSpec.DType, false);
            centeredTest = X(teIdx, :) - double(state.XMean);
            yhat = centeredTest * double(state.Coef.') + double(state.YMean);
        else
            innerScope = patworks.internal.serialExecutionScope(1); %#ok<NASGU>
            fitted = cfg.Estimator.fit(X(trIdx, :), y(trIdx, :), Metadata=cfg.Metadata);
            yhat = double(fitted.predict(X(teIdx, :), Metadata=cfg.Metadata));
        end
        out.Errors = yhat - y(teIdx, :);
        out.Success = all(isfinite(out.Errors));
    catch
        out.Success = false;
    end
end
