function [result, model] = runLatentBootstrap(kind, template, X, Y, options)
    %runLatentBootstrap - Refit native bootstrap/jackknife draws and summarize latent estimates
    %   [R, M] = runLatentBootstrap(KIND, T, X, Y, O) executes deterministic
    %   case, group, moving-block, or wild bootstrap draws for native PCA
    %   and IKPLS/SIMPLS/DSPLS models, returning pointwise and simultaneous
    %   sup-t confidence intervals plus OOB / Jackknife+ prediction bounds.
    %
    %   Methods and where they are implemented (user guide and the same
    %   references: docs/UNCERTAINTY.md):
    %       Resampling (drawBootstrapIndices)
    %         - "samples": ordinary case resampling of rows.
    %         - "groups": whole groups (replicates of one specimen) drawn
    %           with replacement, the cluster bootstrap for hierarchical
    %           data (Davison & Hinkley 1997).
    %         - "moving-block": blocks of L consecutive rows with random
    %           starts (Künsch 1989), wrapped around the end of the series,
    %           i.e. the circular variant (Politis & Romano 1992), so every
    %           row is equally likely to be drawn. Default L is
    %           max(2, min(n-1, round(n^(1/3)))): the n^(1/3) rate Hall,
    %           Horowitz & Jing (1995) found optimal for variance and bias
    %           estimation, with constant 1 (the theory fixes only the
    %           rate; the optimal constant depends on the unknown
    %           autocorrelation, Politis & White 2004), rounded to the
    %           nearest integer and kept in 2..n-1 (a block of one row is
    %           the ordinary bootstrap; a block of n rows is the series).
    %         - "wild-rademacher" / "wild-mammen": X fixed, responses
    %           Yhat + v.*e with the full model's raw residuals e and
    %           independent multipliers v of mean 0 and variance 1: Rademacher
    %           +-1 (Davidson & Flachaire 2008) or Mammen's (1993) two-point
    %           law, which also has third moment 1. With Groups, one v per
    %           group (wild cluster bootstrap, Cameron, Gelbach & Miller 2008).
    %       Intervals (summarizeInterval), per element, from the B replicates
    %         - "percentile": the alpha/2 and 1-alpha/2 replicate quantiles.
    %         - "basic": 2*theta_hat minus the percentile limits, swapped
    %           (Davison & Hinkley 1997).
    %         - "bc" / "bca": bias-corrected (and accelerated) percentile
    %           limits (Efron 1987), z0 from the share of replicates below
    %           theta_hat and the acceleration a from a delete-one-unit
    %           jackknife (row, group or block).
    %         Quantiles are Hyndman & Fan (1996) type 7 (quantile7).
    %       Simultaneous bands (computeSimultaneousBands): sup-t bands over
    %         the variables of each component, the bootstrap critical value
    %         of max_j |theta*_j - theta_hat_j|/sd*_j (Montiel Olea &
    %         Plagborg-Møller 2019).
    %       Prediction intervals (summarizeOOBAndJackknifePlus): out-of-bag
    %         predictions and Jackknife+-after-bootstrap intervals for QueryX
    %         (Kim, Xu & Barber 2020).
    %       Alignment of the replicate latent vectors to the full model
    %         (sign, order, optional Procrustes rotation) is in
    %         alignLatentFactors, called by bootstrapReplicateTask.
    %
    %   References:
    %       Efron, B. (1987). Better bootstrap confidence intervals. Journal
    %       of the American Statistical Association 82, 171-185.
    %       Davison, A.C., Hinkley, D.V. (1997). Bootstrap Methods and their
    %       Application. Cambridge University Press.
    %       Künsch, H.R. (1989). The jackknife and the bootstrap for general
    %       stationary observations. Annals of Statistics 17, 1217-1241.
    %       Politis, D.N., Romano, J.P. (1992). A circular block-resampling
    %       procedure for stationary data. In LePage, R., Billard, L. (eds),
    %       Exploring the Limits of Bootstrap, Wiley, 263-270.
    %       Hall, P., Horowitz, J.L., Jing, B.-Y. (1995). On blocking rules
    %       for the bootstrap with dependent data. Biometrika 82, 561-574.
    %       Mammen, E. (1993). Bootstrap and wild bootstrap for high
    %       dimensional linear models. Annals of Statistics 21, 255-285.
    %       Davidson, R., Flachaire, E. (2008). The wild bootstrap, tamed at
    %       last. Journal of Econometrics 146, 162-169.
    %       Cameron, A.C., Gelbach, J.B., Miller, D.L. (2008). Bootstrap-based
    %       improvements for inference with clustered errors. Review of
    %       Economics and Statistics 90, 414-427.
    %       Hyndman, R.J., Fan, Y. (1996). Sample quantiles in statistical
    %       packages. The American Statistician 50, 361-365.
    %       Montiel Olea, J.L., Plagborg-Møller, M. (2019). Simultaneous
    %       confidence bands: theory, implementation, and an application to
    %       SVARs. Journal of Applied Econometrics 34, 1-17.
    %       Politis, D.N., White, H. (2004). Automatic block-length
    %       selection for the dependent bootstrap. Econometric Reviews 23,
    %       53-70.
    %       Kim, B., Xu, C., Barber, R.F. (2020). Predictive inference is
    %       free with the jackknife+-after-bootstrap. Advances in Neural
    %       Information Processing Systems 33.
    %
    %   See also patworks.modelSelection.bootstrapPCA, patworks.modelSelection.bootstrapPLS

    X = patworks.internal.matrix(X);
    n = size(X, 1);
    if kind == "pls"
        Y = patworks.regression.internal.responseMatrix(Y, n, []);
    end
    [template, k, options, sampleNames] = configureBootstrap(kind, template, X, Y, options);

    oldStream = RandStream.getGlobalStream();
    oldState = oldStream.State;
    restore = onCleanup(@() restoreRandom(oldStream, oldState));
    serialScope = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>

    B = double(options.NumBootstraps);
    started = tic;
    scope = randomScope(options.Seed, B + 1);
    fullMeta = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, (1:n).', sampleNames);
    [model, original, featureMetadata] = patworks.modelSelection.internal.fitBootstrapModel( ...
        kind, template, X, Y, fullMeta, k);
    delete(scope);

    nvars = size(original.Loadings, 1);
    plan = planBootstrapDraws(kind, n, nvars, k, B, original, options);

    [context, queryMeta] = buildWorkerContext( ...
        kind, template, X, Y, model, original, featureMetadata, fullMeta, options, k, nvars, plan);

    batched = batchedBootstrapPlan(kind, template, X, Y, options, plan, fullMeta, queryMeta);
    [outputs, bootExec, bootSec, jackOutputs, jackExec, jackSec] = executeReplicateFits( ...
        context, X, k, B, plan, options.NJobs, batched);

    nValid = nnz(cellfun(@(o) o.Success, outputs));
    result = initBootstrapResult( ...
        kind, k, B, nValid, nvars, options, plan, original, featureMetadata, ...
        outputs, jackOutputs, bootExec, jackExec, bootSec, jackSec, started);

    result = populateQuantityIntervals( ...
        result, original, outputs, jackOutputs, plan, n, k, options);

    if context.CollectOOB
        [oobSummary, querySummary] = summarizeOOBAndJackknifePlus( ...
            outputs, Y, model, options.QueryX, queryMeta, options.Confidence);
        result.OOBPrediction = oobSummary;
        result.OutOfBagPredictions = oobSummary;
        if ~isempty(options.QueryX)
            result.QueryPrediction = querySummary;
        end
    end
    result.Time.Total = toc(started);
    result.Seconds = result.Time.Total;
    result.Seed = options.Seed;
    clear restore
end

function [template, k, options, sampleNames] = configureBootstrap(kind, template, X, Y, options)
    if isnumeric(template)
        if ~isreal(template) || ~isscalar(template) || ~isfinite(template) || ...
                template < 1 || fix(template) ~= template
            error('patworks:modelSelection:Template', ...
                'A component-count template must be a positive integer.');
        end
        if kind == "pca"
            template = patworks.decomposition.PCA(NumComponents=template);
        else
            template = patworks.regression.PLS(NumComponents=template, Scale=false);
        end
    end
    validateUnfitted(template);

    latent = template;
    if isa(template, 'patworks.Pipeline')
        latent = template.Steps{end};
        for index = 1:numel(template.Steps) - 1
            step = template.Steps{index};
            name = string(class(step));
            isInvalidVendor = isa(step, 'patworks.compose.MatlabEstimator');
            isLatentProj = ismember(name, ...
                ["patworks.decomposition.PCA", "patworks.decomposition.UMAP", "patworks.decomposition.TSNE"]);
            if isa(step, 'patworks.Pipeline') || isInvalidVendor || isLatentProj
                error('patworks:modelSelection:Preprocessing', ...
                    'Bootstrap supports native feature-identity preprocessing, without nested, vendor or latent-coordinate pipelines.');
            end
        end
    end

    invalidPCA = kind == "pca" && ~isa(latent, 'patworks.decomposition.PCA');
    invalidPLS = kind == "pls" && (~isa(latent, 'patworks.regression.PLS') || ...
        isa(latent, 'patworks.classification.PLSDA'));
    if invalidPCA || invalidPLS
        error('patworks:modelSelection:Template', ...
            'The template must end in the corresponding native PCA or PLS class.');
    end

    k = latent.NumComponents;
    if isempty(k) || ~isscalar(k) || k < 1 || fix(k) ~= k
        error('patworks:modelSelection:Components', ...
            'Bootstrap requires a fixed positive integer component count.');
    end
    nSamples = size(X, 1);
    if nSamples < k + 3 || (kind == "pls" && nSamples < 2 * k + 2)
        error('patworks:modelSelection:TooFewSamples', ...
            'Too few rows support the requested bootstrap components and deletion fits.');
    end
    if kind == "pls" && (isempty(Y) || size(Y, 1) ~= nSamples)
        error('patworks:modelSelection:Responses', ...
            'PLS requires a numeric response row per sample.');
    end

    options.Method = string(options.Method);
    options.Resample = string(options.Resample);
    options.Alignment = string(options.Alignment);
    options.ProcrustesMode = string(options.ProcrustesMode);
    options.Jackknife = string(options.Jackknife);
    options.Quantities = normalizeQuantities(kind, options.Quantities);
    options = validateResampleOptions(kind, nSamples, size(X, 2), options);

    sampleNames = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, [], nSamples, ...
        'patworks:modelSelection:MetadataOverlap', 'patworks:modelSelection:SampleMetadata');
    if ~isfield(options.Metadata, 'FeatureNames')
        options.Metadata.FeatureNames = "variable" + string(1:size(X, 2));
    end
end

function quantities = normalizeQuantities(kind, rawQuantities)
    quantities = lower(string(rawQuantities));
    if isempty(quantities) || ~isvector(quantities) || any(ismissing(quantities))
        error('patworks:modelSelection:Quantities', 'Select at least one supported bootstrap quantity.');
    end
    quantities(quantities == "regressioncoefficients") = "reg";
    allowed = ["loadings", "scores"];
    if kind == "pls"
        allowed = [allowed, "weights", "reg", "vip"];
    end
    if any(~ismember(quantities, allowed))
        error('patworks:modelSelection:Quantities', ...
            'A requested quantity is unavailable for this model type.');
    end
    quantities = unique(reshape(quantities, 1, []), 'stable');
end

function options = validateResampleOptions(kind, nSamples, nFeatures, options)
    isWild = ismember(options.Resample, ["wild-rademacher", "wild-mammen"]);
    if isWild && kind ~= "pls"
        error('patworks:modelSelection:Resample', ...
            'Wild residual bootstrap applies to PLS regression models only.');
    end

    if options.Resample == "groups" || (isWild && ~isempty(options.Groups))
        G = options.Groups;
        validType = isnumeric(G) || islogical(G) || isstring(G) || iscategorical(G) || iscellstr(G);
        if isempty(G) || ~isvector(G) || numel(G) ~= nSamples || ~validType
            error('patworks:modelSelection:Groups', ...
                'Group resampling needs one explicit finite, nonmissing group label per row.');
        end
        badNumeric = isnumeric(G) && (~isreal(G) || any(~isfinite(G)));
        badString = isstring(G) && (any(ismissing(G)) || any(strlength(G) == 0));
        badCat = iscategorical(G) && any(isundefined(G));
        badCell = ~isstring(G) && iscellstr(G) && any(cellfun('isempty', G));
        if badNumeric || badString || badCat || badCell
            error('patworks:modelSelection:Groups', ...
                'Group labels must be finite, nonmissing and nonempty.');
        end
        options.Groups = G(:);
    elseif ~isempty(options.Groups)
        error('patworks:modelSelection:Groups', ...
            'Supply Groups only with Resample=groups or wild bootstrap.');
    end

    if ~isfield(options, 'BlockLength')
        options.BlockLength = [];
    end
    if options.Resample == "moving-block"
        if isempty(options.BlockLength)
            options.BlockLength = max(2, min(nSamples - 1, round(nSamples^(1/3))));
        else
            bl = options.BlockLength;
            if ~isnumeric(bl) || ~isreal(bl) || ~isscalar(bl) || ~isfinite(bl) || ...
                    bl < 2 || bl >= nSamples || fix(bl) ~= bl
                error('patworks:modelSelection:BlockLength', ...
                    'BlockLength must be an integer >= 2 and < size(X,1).');
            end
            options.BlockLength = double(bl);
        end
    elseif ~isempty(options.BlockLength)
        error('patworks:modelSelection:BlockLength', ...
            'Supply BlockLength only when Resample="moving-block".');
    end

    if ~isfield(options, 'QueryX')
        options.QueryX = [];
    end
    if ~isfield(options, 'QueryMetadata')
        options.QueryMetadata = struct();
    end
    if ~isempty(options.QueryX)
        if kind ~= "pls"
            error('patworks:modelSelection:QueryX', ...
                'QueryX prediction intervals are supported for bootstrapPLS only.');
        end
        qx = patworks.internal.matrix(options.QueryX);
        if size(qx, 2) ~= nFeatures
            error('patworks:modelSelection:QueryX', ...
                'QueryX width (%d) must match training X width (%d).', size(qx, 2), nFeatures);
        end
        options.QueryX = qx;
    end
end

function validateUnfitted(template, isFinal)
    if nargin < 2
        isFinal = true;
    end
    if ~isobject(template) || ~isscalar(template) || ~isprop(template, 'IsFitted') || ...
            ~ismethod(template, 'fit') || ~startsWith(string(class(template)), "patworks.")
        error('patworks:modelSelection:Template', ...
            'Supply an unfitted native model or native Pipeline template.');
    end
    if template.IsFitted
        error('patworks:modelSelection:FittedTemplate', ...
            'Supply an unfitted template so every bootstrap and reference fit recalibrates.');
    end
    name = string(class(template));
    isInvalidIntegration = isa(template, 'patworks.compose.MatlabEstimator');
    isInvalidIntermediate = ~isFinal && ( ...
        startsWith(name, "patworks.decomposition.") || ...
        startsWith(name, "patworks.multiway.") || ...
        isa(template, 'patworks.regression.PLS'));
    if isInvalidIntegration || isInvalidIntermediate
        error('patworks:modelSelection:Preprocessing', ...
            'Bootstrap feature preprocessing must be native and preserve a comparable feature coordinate system.');
    end
    if isa(template, 'patworks.Pipeline')
        for index = 1:numel(template.Steps)
            validateUnfitted(template.Steps{index}, isFinal && index == numel(template.Steps));
        end
    elseif isa(template, 'patworks.compose.ColumnTransformer')
        for index = 1:size(template.Branches, 1)
            branch = template.Branches{index, 2};
            if isa(branch, 'patworks.Transformer')
                validateUnfitted(branch, false);
            end
        end
    end
    if isa(template, 'patworks.augmentation.Augmenter')
        seed = template.Seed;
        if isempty(seed) || ~isnumeric(seed) || ~isscalar(seed)
            error('patworks:modelSelection:RandomPreprocessing', ...
                'Augmentation preprocessing needs an explicit independent numeric seed.');
        end
    end
end

function plan = planBootstrapDraws(kind, n, nvars, k, B, original, options)
    extra = 0;
    if kind == "pca"
        extra = min(options.ExtraComponents, max(0, min(n - 1, nvars) - k));
    end

    groups = options.Groups;
    isWild = ismember(options.Resample, ["wild-rademacher", "wild-mammen"]);
    if options.Resample == "moving-block"
        units = max(2, floor(n / options.BlockLength));
        maxRows = n;
    elseif isempty(groups)
        units = n;
        maxRows = n;
    else
        [~, ~, codes] = unique(groups);
        units = max(codes);
        counts = accumarray(codes, 1);
        maxRows = units * max(counts);
        if isWild
            maxRows = n;
        end
    end

    jackUsed = options.Method == "bca" && ...
        (options.Jackknife == "on" || (options.Jackknife == "auto" && units <= 2000));
    method = options.Method;
    fallback = "";
    if method == "bca" && ~jackUsed
        method = "bc";
        fallback = "jackknife disabled by explicit setting or automatic unit-count policy";
    end

    maxBytes = options.MaxMemoryMB * 2^20;
    J = units * double(jackUsed);
    drawBytes = 8 * (double(maxRows) * B + double(n) * J);
    if drawBytes > maxBytes
        error('patworks:modelSelection:MemoryLimit', ...
            'Bootstrap draw indices exceed MaxMemoryMB before replicate arrays.');
    end

    [draws, jackDraws, numGroups, wildMults] = drawBootstrapIndices( ...
        n, B, groups, options.Seed, jackUsed, options.Resample, options.BlockLength);
    J = numel(jackDraws);

    desired = quantityFieldNames(options.Quantities);
    arrayElements = 0;
    for field = desired
        if field ~= "Scores"
            arrayElements = arrayElements + numel(original.(field)) * (B + J);
        end
    end
    if any(desired == "Scores")
        allRows = vertcat(draws{:});
        maxCount = max(accumarray(allRows, 1, [n, 1]));
        arrayElements = arrayElements + n * k * (maxCount + J) + 2 * k * numel(allRows);
    end
    estimatedBytes = drawBytes + 16 * arrayElements;
    if estimatedBytes > maxBytes
        error('patworks:modelSelection:MemoryLimit', ...
            'Estimated bootstrap/jackknife arrays exceed MaxMemoryMB.');
    end

    plan = struct( ...
        'ExtraComponents', extra, 'IsWild', isWild, 'JackUsed', jackUsed, ...
        'NumJackknife', J, 'Method', method, 'MethodFallback', fallback, ...
        'NumGroups', numGroups, 'Desired', desired, 'Draws', {draws}, ...
        'JackDraws', {jackDraws}, 'WildMults', {wildMults}, 'EstimatedBytes', estimatedBytes);
end

function [context, queryMeta] = buildWorkerContext( ...
        kind, template, X, Y, model, original, featureMetadata, fullMeta, options, k, nvars, plan)
    yHatFull = [];
    yResFull = [];
    if kind == "pls" && plan.IsWild
        yHatFull = double(model.predict(X, Metadata=fullMeta));
        yResFull = Y - yHatFull;
    end

    queryMeta = options.Metadata;
    if isfield(options, 'QueryMetadata')
        qNames = fieldnames(options.QueryMetadata);
        for qf = 1:numel(qNames)
            queryMeta.(qNames{qf}) = options.QueryMetadata.(qNames{qf});
        end
    end

    context = struct( ...
        'Kind', kind, 'Template', template, 'X', X, 'Y', Y, ...
        'YHat', yHatFull, 'YResiduals', yResFull, ...
        'CollectOOB', kind == "pls" && ~plan.IsWild, ...
        'QueryX', options.QueryX, 'QueryMetadata', queryMeta, ...
        'NumComponents', k, 'ExtraComponents', plan.ExtraComponents, 'NumFeatures', nvars, ...
        'Seed', options.Seed, 'Metadata', options.Metadata, ...
        'SampleMetadata', options.SampleMetadata, 'Alignment', options.Alignment, ...
        'ProcrustesMode', options.ProcrustesMode, 'AllowReflection', options.AllowReflection, ...
        'ReferenceLoadings', original.Loadings, 'ReferenceScores', original.Scores, ...
        'ExpectedFeatures', featureMetadata.FeatureNames, 'Desired', plan.Desired);
end

function [outputs, bootExec, bootSec, jackOutputs, jackExec, jackSec] = ...
        executeReplicateFits(context, X, k, B, plan, nJobs, batched)
    bootWork = double(numel(X)) * k * B;
    if batched.Eligible
        bootExec = batchedPlan(B, nJobs, bootWork, "native bootstrap fits");
        tBoot = tic;
        outputs = batchedReplicateFits(context, batched, plan.Draws, plan.WildMults, B + 1);
    else
        bootExec = patworks.internal.parallelPlan( ...
            B, NJobs=nJobs, WorkEstimate=bootWork, TaskName="native bootstrap fits");
        bootShared = patworks.internal.poolConstant( ...
            struct('Context', context, 'Draws', {plan.Draws}, 'WildMults', {plan.WildMults}), bootExec);
        tBoot = tic;
        outputs = patworks.internal.executeTasks( ...
            @(idx) patworks.modelSelection.internal.bootstrapReplicateTask( ...
                bootShared.Value.Context, idx, bootShared.Value.Draws{idx}, ...
                B + 1, bootShared.Value.WildMults{idx}), ...
            bootExec);
    end
    bootSec = toc(tBoot);

    nFailed = nnz(~cellfun(@(o) o.Success, outputs));
    if nFailed == B && B > 0
        % Nothing to summarise: every band and the OOB error would be NaN.
        first = outputs{1};
        problem = MException('patworks:modelSelection:AllReplicatesFailed', ...
            'All %d bootstrap replicates failed. First failure [%s]: %s', ...
            B, first.ErrorIdentifier, first.Message);
        throw(problem);
    end
    if nFailed > 0.05 * B
        warning('patworks:modelSelection:FailedReplicates', ...
            '%d of %d bootstrap replicates failed; inspect Diagnostics and per-element ValidCounts.', ...
            nFailed, B);
    end

    jackOutputs = {};
    jackExec = struct('Method', "disabled", 'Backend', "none", 'Concurrency', 0, 'TaskCount', 0);
    jackSec = 0;
    if plan.JackUsed
        J = plan.NumJackknife;
        jackCtx = context;
        jackCtx.CollectOOB = false;
        jackCtx.YHat = [];
        jackCtx.YResiduals = [];
        if batched.Eligible
            jackExec = batchedPlan(J, nJobs, double(numel(X)) * k * J, ...
                "native bootstrap jackknife fits");
            tJack = tic;
            jackOutputs = batchedReplicateFits(jackCtx, batched, plan.JackDraws, ...
                cell(1, J), 2 * B + 1);
        else
            jackExec = patworks.internal.parallelPlan( ...
                J, NJobs=nJobs, WorkEstimate=double(numel(X)) * k * J, ...
                TaskName="native bootstrap jackknife fits");
            jackShared = patworks.internal.poolConstant( ...
                struct('Context', jackCtx, 'Draws', {plan.JackDraws}), jackExec);
            tJack = tic;
            jackOutputs = patworks.internal.executeTasks( ...
                @(idx) patworks.modelSelection.internal.bootstrapReplicateTask( ...
                    jackShared.Value.Context, idx, jackShared.Value.Draws{idx}, ...
                    2 * B + 1, []), ...
                jackExec);
        end
        jackSec = toc(tJack);
    end
end

function batched = batchedBootstrapPlan(kind, template, X, Y, options, plan, fullMeta, queryMeta)
    % Guards of the batched PLS1 bootstrap (docs/PERFORMANCE.md): a plain
    % PLS1 template (stateless row-wise steps allowed), quantities the
    % engine produces exactly (coefficients, VIP, X loadings and weights:
    % not scores), and an alignment that needs no replicate scores.
    batched = struct('Eligible', false, 'X', [], 'QueryX', [], 'NumComponents', 0, 'Scale', false);
    if kind ~= "pls"
        return
    end
    desired = plan.Desired;
    usesScores = any(desired == "Scores") || ...
        (options.Alignment == "procrustes" && options.ProcrustesMode ~= "loadings");
    if usesScores
        return
    end
    check = patworks.regression.internal.fastPLS1Template(template, X, Y);
    if ~check.Eligible
        return
    end
    [Xp, ~, fittedPrefix] = patworks.regression.internal.applyStatelessPrefix( ...
        check.Prefix, X, Y, fullMeta);
    queryX = [];
    if ~isempty(options.QueryX)
        queryX = options.QueryX;
        for index = 1:numel(fittedPrefix)
            queryX = fittedPrefix{index}.transform(queryX, Metadata=queryMeta);
            queryMeta = fittedPrefix{index}.transformMetadata(queryMeta);
        end
        queryX = double(queryX);
    end
    batched = struct('Eligible', true, 'X', Xp, 'QueryX', queryX, ...
        'NumComponents', check.NumComponents, 'Scale', check.Scale);
end

function execution = batchedPlan(count, nJobs, work, taskName)
    % The batched engine is BLAS-threaded on the client: never a parfor.
    execution = patworks.internal.parallelPlan(count, NJobs=1, WorkEstimate=work, ...
        TaskName=taskName);
    execution.NJobsRequested = nJobs;
    execution.Reason = "batched-pls1";
end

function outputs = batchedReplicateFits(context, batched, draws, wildMults, offset)
    % Every replicate's coefficients, VIP, weights, loadings and OOB/query
    % predictions from resamplePLS1 (chunks of replicates); replicates that
    % are rank-deficient or near a stability limit are refitted exactly by
    % bootstrapReplicateTask. Alignment and pruning are unchanged.
    X = batched.X;
    n = size(X, 1);
    R = numel(draws);
    k = context.NumComponents;
    outputs = cell(1, R);
    chunk = 64;
    for first = 1:chunk:R
        indices = first:min(first + chunk - 1, R);
        m = numel(indices);
        Wt = zeros(n, m);
        wild = ~isempty(wildMults{indices(1)});
        Y = context.Y;
        if wild
            Y = zeros(n, m);
        end
        for j = 1:m
            Wt(:, j) = accumarray(draws{indices(j)}(:), 1, [n, 1]);
            if wild
                Y(:, j) = context.YHat + wildMults{indices(j)} .* context.YResiduals;
            end
        end
        out = patworks.regression.internal.resamplePLS1(X, Y, k, Wt, struct( ...
            'Scale', batched.Scale, 'Components', k, 'PredictRows', context.CollectOOB, ...
            'QueryX', batched.QueryX, 'Latent', true, 'ChunkSize', chunk));
        for j = 1:m
            idx = indices(j);
            rows = draws{idx};
            if out.Doubtful(j) || out.Stable(j) < k
                outputs{idx} = patworks.modelSelection.internal.bootstrapReplicateTask( ...
                    context, idx, rows, offset, wildMults{idx});
                continue
            end
            values = struct('RegressionCoefficients', out.Coef(:, j, 1), ...
                'Loadings', out.Loadings(:, :, j), 'Weights', out.Weights(:, :, j), ...
                'VIP', out.VIP(:, j), 'Scores', []);
            precomputed = struct('Values', values, 'OOBRows', zeros(0, 1), ...
                'OOBPred', [], 'QueryPred', []);
            if context.CollectOOB
                oobRows = find(Wt(:, j) == 0);
                if ~isempty(oobRows)
                    precomputed.OOBRows = oobRows;
                    precomputed.OOBPred = out.Pred(oobRows, j, 1);
                end
                if ~isempty(batched.QueryX)
                    precomputed.QueryPred = out.QueryPred(:, j, 1);
                end
            end
            outputs{idx} = patworks.modelSelection.internal.bootstrapReplicateTask( ...
                context, idx, rows, offset, wildMults{idx}, precomputed);
        end
    end
end

function result = initBootstrapResult( ...
        kind, k, B, nValid, nvars, options, plan, original, featureMetadata, ...
        outputs, jackOutputs, bootExec, jackExec, bootSec, jackSec, started)
    jackFailed = 0;
    if plan.JackUsed
        jackFailed = nnz(~cellfun(@(o) o.Success, jackOutputs));
    end
    xAxis = [];
    xAxisLabel = "Variable";
    if isfield(featureMetadata, 'XAxis') && numel(featureMetadata.XAxis) == nvars
        xAxis = reshape(double(featureMetadata.XAxis), 1, []);
        if isfield(featureMetadata, 'XAxisUnits')
            xAxisLabel = string(featureMetadata.XAxisUnits);
        end
    end

    result = struct( ...
        'Type', upper(kind), 'NumComponents', k, 'NumBootstraps', B, ...
        'NumValid', nValid, 'NumFailed', B - nValid, 'Confidence', options.Confidence, ...
        'RequestedMethod', options.Method, 'Method', plan.Method, ...
        'MethodFallback', plan.MethodFallback, 'Resample', options.Resample, ...
        'Groups', {options.Groups}, 'NumGroups', plan.NumGroups, ...
        'RandomState', options.Seed, 'RandomGenerator', "mrg32k3a", ...
        'ResampleIndices', {plan.Draws}, 'Alignment', options.Alignment, ...
        'ProcrustesMode', options.ProcrustesMode, 'AllowReflection', options.AllowReflection, ...
        'ExtraComponents', plan.ExtraComponents, 'Quantities', options.Quantities, ...
        'FeatureNames', featureMetadata.FeatureNames, 'XAxis', xAxis, 'XAxisLabel', xAxisLabel, ...
        'Jackknife', struct('Used', plan.JackUsed, 'NumFits', plan.NumJackknife, ...
            'NumFailed', jackFailed, 'Indices', {plan.JackDraws}), ...
        'Execution', struct('Method', bootExec.Method, 'Backend', bootExec.Backend, ...
            'Concurrency', bootExec.Concurrency, 'NJobsRequested', bootExec.NJobsRequested, ...
            'Bootstrap', bootExec, 'Jackknife', jackExec), ...
        'Diagnostics', collectDiagnostics(outputs, k), ...
        'VarianceExplained', original.VarianceExplained, ...
        'Scope', "Native PATworks bootstrap workflow; KU/Bro-group BCa alignment credits retained", ...
        'Engine', "native PCA economy SVD / native IKPLS", ...
        'Time', struct('Bootstrap', bootSec, 'Jackknife', jackSec, 'Total', toc(started)), ...
        'EstimatedArrayMiB', plan.EstimatedBytes / 2^20);
end

function result = populateQuantityIntervals( ...
        result, original, outputs, jackOutputs, plan, n, k, options)
    J = plan.NumJackknife;
    for field = plan.Desired
        if field == "Scores"
            [boot, pooled, inclusions] = collectScores(outputs, plan.Draws, n, k);
            jack = nan(n, k, J);
            for j = 1:J
                if jackOutputs{j}.Success
                    jack(plan.JackDraws{j}, :, j) = jackOutputs{j}.Values.Scores;
                end
            end
            block = summarizeInterval( ...
                original.Scores, boot, jack, options.Confidence, plan.Method, options.KeepBootstraps);
            block.SampleIndices = (1:n).';
            block.InclusionReplicateCounts = inclusions;
            block.BootstrapDimension = "individual in-bag appearances, including duplicate draws";
            result.Scores = block;

            globalBlock = summarizeInterval( ...
                zeros(1, k), pooled, [], options.Confidence, "percentile", false);
            result.ScoreGlobalLimits = struct( ...
                'Lower', globalBlock.Lower, ...
                'Upper', globalBlock.Upper, ...
                'Counts', globalBlock.ValidCounts, ...
                'Method', "pooled-percentile", ...
                'Interpretation', "descriptive pooled in-bag score distribution limits; not a mean or simultaneous confidence interval");

            % Student t quantile without the Statistics Toolbox: with
            % nu = n-1, I_x(nu/2, 1/2) = 2q at x = nu/(nu + t^2), so
            % t_{1-q,nu} = sqrt(nu*(1-x)/x).
            q = min((1 - options.Confidence) / 2, (1 + options.Confidence) / 2);
            betaVal = betaincinv(2 * q, (n - 1) / 2, 0.5);
            critical = sqrt((n - 1) * (1 - betaVal) / betaVal);
            scoreSpread = std(original.Scores, 0, 1);
            result.ScoreAsymptoticLimits = struct( ...
                'Lower', -scoreSpread * critical, ...
                'Upper', scoreSpread * critical, ...
                'Method', "t-scaled score reference limits");
        else
            targetSize = size(original.(field));
            boot = collectField(outputs, field, targetSize);
            jack = collectField(jackOutputs, field, targetSize);
            result.(field) = summarizeInterval( ...
                original.(field), boot, jack, options.Confidence, plan.Method, options.KeepBootstraps);
        end
    end
end

function [indices, jackknifeIndices, numGroups, wildMultipliers] = drawBootstrapIndices( ...
        n, B, groups, seed, makeJackknife, resampleMode, blockLength)
    stream = RandStream('mrg32k3a', 'Seed', double(seed));
    indices = cell(1, B);
    jackknifeIndices = {};
    wildMultipliers = cell(1, B);

    % Every draw b uses substream b of one mrg32k3a stream, so the draws do
    % not depend on NJobs or on the order the replicates run in.
    if resampleMode == "moving-block"
        % Circular block bootstrap: ceil(n/L) blocks of L rows with uniform
        % starts in 1..n, wrapping past row n (mod), cut to n rows. Without
        % the wrap, rows near the ends would be under-sampled.
        numGroups = 0;
        L = double(blockLength);
        nBlocks = ceil(n / L);
        offsets = 0:L - 1;
        for draw = 1:B
            stream.Substream = draw;
            starts = randi(stream, n, nBlocks, 1);
            blockMat = mod((starts - 1) + offsets, n) + 1;
            seq = reshape(blockMat.', [], 1);
            indices{draw} = seq(1:n);
        end
        if makeJackknife
            % Delete-a-block jackknife on non-overlapping blocks (Künsch
            % 1989) for the BCa acceleration; the last n - L*floor(n/L)
            % rows are never deleted.
            nJackBlocks = floor(n / L);
            if nJackBlocks >= 2
                jackknifeIndices = cell(1, nJackBlocks);
                for bIdx = 1:nJackBlocks
                    drop = (bIdx - 1) * L + (1:L);
                    jackknifeIndices{bIdx} = setdiff((1:n).', drop(:), 'stable');
                end
            else
                jackknifeIndices = leaveOneOutIndices(n);
            end
        end
    elseif ismember(resampleMode, ["wild-rademacher", "wild-mammen"])
        if isempty(groups)
            numGroups = 0;
            codes = (1:n).';
            nUnits = n;
        else
            [~, ~, codes] = unique(groups(:));
            numGroups = max(codes);
            nUnits = numGroups;
        end
        fullRows = (1:n).';
        % Mammen (1993) two-point law: v = -(sqrt5-1)/2 with probability
        % (sqrt5+1)/(2*sqrt5), else (sqrt5+1)/2; E v = 0, E v^2 = E v^3 = 1,
        % so the third moment of skewed errors is kept. Rademacher (+-1 with
        % probability 1/2) has E v^3 = 0 and suits symmetric errors. Every
        % row is in the bag, so wild draws give no out-of-bag predictions.
        s5 = sqrt(5);
        pMammen = (s5 + 1) / (2 * s5);
        vLo = -(s5 - 1) / 2;
        vHi = (s5 + 1) / 2;
        for draw = 1:B
            stream.Substream = draw;
            indices{draw} = fullRows;
            u = rand(stream, nUnits, 1);
            if resampleMode == "wild-rademacher"
                unitMult = ones(nUnits, 1);
                unitMult(u < 0.5) = -1;
            else
                unitMult = repmat(vHi, nUnits, 1);
                unitMult(u < pMammen) = vLo;
            end
            wildMultipliers{draw} = unitMult(codes);
        end
        if makeJackknife
            if isempty(groups)
                jackknifeIndices = leaveOneOutIndices(n);
            else
                jackknifeIndices = arrayfun(@(i) find(codes ~= i), 1:numGroups, UniformOutput=false);
            end
        end
    elseif isempty(groups)
        numGroups = 0;
        for draw = 1:B
            stream.Substream = draw;
            indices{draw} = randi(stream, n, n, 1);
        end
        if makeJackknife
            jackknifeIndices = leaveOneOutIndices(n);
        end
    else
        [~, ~, codes] = unique(groups(:));
        numGroups = max(codes);
        members = accumarray(codes, (1:n).', [numGroups, 1], @(v) {v});
        for draw = 1:B
            stream.Substream = draw;
            selected = randi(stream, numGroups, numGroups, 1);
            indices{draw} = vertcat(members{selected});
        end
        if makeJackknife
            jackknifeIndices = arrayfun(@(i) find(codes ~= i), 1:numGroups, UniformOutput=false);
        end
    end
end

function jackknifeIndices = leaveOneOutIndices(n)
    jackknifeIndices = arrayfun(@(i) [1:i - 1, i + 1:n].', 1:n, UniformOutput=false);
end

function result = summarizeInterval(original, boot, jack, confidence, method, keep)
    % Pointwise interval per element: T = theta_hat (ORIGINAL), B the
    % replicates (elements by draws), J the jackknife estimates. Non-finite
    % replicates (failed draws) are left out element by element.
    shape = size(original);
    d = numel(original);
    count = size(boot, 3);
    B = reshape(boot, d, count);
    J = reshape(jack, d, []);
    T = original(:);
    B(~isfinite(B)) = NaN;
    J(~isfinite(J)) = NaN;

    lower = nan(d, 1);
    upper = nan(d, 1);
    z0 = zeros(d, 1);
    a = zeros(d, 1);
    loProb = repmat((1 - confidence) / 2, d, 1);
    hiProb = 1 - loProb;
    valid = sum(isfinite(B), 2);
    jvalid = sum(isfinite(J), 2);
    degenerate = false(d, 1);
    insufficient = false(d, 1);
    clipped = false(d, 1);
    singularCorrection = false(d, 1);
    avg = mean(B, 2, 'omitnan');
    spread = std(B, 0, 2, 'omitnan');

    useBC = ismember(method, ["bc", "bca"]);
    normalQuantiles = [-sqrt(2) * erfcinv(1 - confidence), -sqrt(2) * erfcinv(1 + confidence)];

    for element = 1:d
        values = B(element, isfinite(B(element, :)));
        n = numel(values);
        if n < 2 || ~isfinite(T(element))
            continue
        end
        if useBC
            % Bias correction z0 = Phi^-1(#{theta* < theta_hat}/B) (Efron
            % 1987). Ties count one half (mid-rank), so a discrete
            % statistic with many replicates equal to theta_hat gets z0 = 0
            % rather than a one-sided bias. The share is clipped to
            % [0.5/B, 1-0.5/B] so z0 stays finite when theta_hat lies
            % outside the replicates (BiasCorrectionClipped flags it).
            probability = (nnz(values < T(element)) + 0.5 * nnz(values == T(element))) / n;
            bounded = max(0.5 / n, min(1 - 0.5 / n, probability));
            clipped(element) = bounded ~= probability;
            z0(element) = -sqrt(2) * erfcinv(2 * bounded);
        end
        if method == "bca"
            jackValues = J(element, isfinite(J(element, :)));
            if numel(jackValues) < 2
                insufficient(element) = true;
                continue
            end
            % Acceleration from the jackknife (Efron 1987):
            % a = sum(d.^3)/(6*(sum(d.^2))^1.5), d = mean(theta_(i)) -
            % theta_(i). The ratio is scale-free, so d is first divided by
            % max|d| to avoid overflow or underflow of the powers.
            delta = mean(jackValues) - jackValues;
            scale = max(abs(delta));
            if scale == 0
                a(element) = 0;
                degenerate(element) = true;
            else
                delta = delta / scale;
                a(element) = sum(delta.^3) / (6 * sum(delta.^2)^1.5);
            end
        end
        if useBC
            % Adjusted levels Phi(z0 + (z0+z_alpha)/(1 - a*(z0+z_alpha))).
            % A non-positive denominator means the BCa transform is not
            % monotone for these z0 and a: the element gets no interval
            % (NaN) and SingularBcaCorrection is set, never a silent
            % fallback to another method.
            denominator = 1 - a(element) * (z0(element) + normalQuantiles);
            if any(denominator <= 0)
                singularCorrection(element) = true;
                continue
            end
            adjusted = z0(element) + (z0(element) + normalQuantiles) ./ denominator;
            probability = 0.5 * erfc(-adjusted / sqrt(2));
            loProb(element) = probability(1);
            hiProb(element) = probability(2);
        end
        q = [quantile7(values, loProb(element)), quantile7(values, hiProb(element))];
        if method == "basic"
            % Basic (reverse percentile) interval [2T - q_hi, 2T - q_lo].
            q = 2 * T(element) - fliplr(q);
        end
        lower(element) = q(1);
        upper(element) = q(2);
    end

    [simLo, simHi, simCrit] = computeSimultaneousBands(original, B, spread, count, confidence);

    result = struct( ...
        'Original', original, 'Mean', reshape(avg, shape), ...
        'StandardDeviation', reshape(spread, shape), 'Bias', reshape(avg - T, shape), ...
        'Lower', reshape(lower, shape), 'Upper', reshape(upper, shape), ...
        'SimultaneousLower', simLo, 'SimultaneousUpper', simHi, ...
        'SimultaneousCriticalValue', simCrit, 'BiasCorrection', reshape(z0, shape), ...
        'Acceleration', reshape(a, shape), 'ValidCounts', reshape(valid, shape), ...
        'JackknifeCounts', reshape(jvalid, shape), ...
        'LowerProbability', reshape(loProb, shape), 'UpperProbability', reshape(hiProb, shape), ...
        'BiasCorrectionClipped', reshape(clipped, shape), ...
        'DegenerateJackknife', reshape(degenerate, shape), ...
        'InsufficientJackknife', reshape(insufficient, shape), ...
        'SingularBcaCorrection', reshape(singularCorrection, shape));
    if keep
        result.Bootstraps = boot;
        result.JackknifeEstimates = jack;
    end
end

function [simLo, simHi, simCrit] = computeSimultaneousBands(original, B, spread, count, confidence)
    % Sup-t band per column (component) of ORIGINAL, simultaneous over its
    % rows (variables): the bootstrap sup-t band of Montiel Olea
    % & Plagborg-Møller (2019): with sd*_j the bootstrap standard
    % deviation, t_max(b) = max_j |theta*_j(b) - theta_hat_j|/sd*_j, c the
    % CONFIDENCE quantile of t_max over the draws, band theta_hat_j +- c*sd*_j.
    % Bands are centred on theta_hat, not the bootstrap mean. Columns are
    % treated separately: the coverage is joint over variables within one
    % component, not across components.
    shape = size(original);
    simLo = nan(shape);
    simHi = nan(shape);
    simCrit = nan(1, size(original, 2));
    if ~ismatrix(original) || count < 2
        return
    end
    [nRows, nCols] = size(original);
    boot3 = reshape(B, nRows, nCols, count);
    spreadMat = reshape(spread, nRows, nCols);
    for col = 1:nCols
        origCol = original(:, col);
        sdCol = spreadMat(:, col);
        % Elements whose bootstrap SD is round-off relative to the
        % estimates (e.g. a loading fixed to zero) would give huge t
        % ratios and dominate t_max: they are left out of the maximum.
        % They still get a band, of width 2*c*sd (practically zero).
        scaleFloor = max(eps(max(abs(origCol))), realmin);
        activeRows = isfinite(origCol) & isfinite(sdCol) & sdCol > scaleFloor;
        if ~any(activeRows)
            continue
        end
        zAbs = abs(boot3(activeRows, col, :) - origCol(activeRows)) ./ sdCol(activeRows);
        supVals = reshape(max(zAbs, [], 1), [], 1);
        supVals = supVals(isfinite(supVals));
        if numel(supVals) >= 2
            crit = quantile7(supVals, confidence);
            simCrit(col) = crit;
            finRows = isfinite(origCol) & isfinite(sdCol);
            simLo(finRows, col) = origCol(finRows) - crit * sdCol(finRows);
            simHi(finRows, col) = origCol(finRows) + crit * sdCol(finRows);
        end
    end
end

function value = quantile7(values, probability)
    % Hyndman & Fan (1996) type 7 sample quantile (linear interpolation
    % between order statistics at h = 1 + (n-1)*p, the R default),
    % written out so no Statistics Toolbox is needed.
    values = sort(values);
    n = numel(values);
    h = 1 + (n - 1) * max(0, min(1, probability));
    lo = floor(h);
    hi = ceil(h);
    fraction = h - lo;
    value = values(lo) + fraction * (values(hi) - values(lo));
end

function [oobSummary, querySummary] = summarizeOOBAndJackknifePlus( ...
        outputs, Y, fullModel, queryX, queryMeta, confidence)
    [n, q] = size(Y);
    B = numel(outputs);
    oobTensor = nan(n, q, B);
    hasQuery = ~isempty(queryX);
    if hasQuery
        nQ = size(queryX, 1);
        queryTensor = nan(nQ, q, B);
    end
    for b = 1:B
        out = outputs{b};
        if out.Success && ~isempty(out.OOBRows)
            oobTensor(out.OOBRows, :, b) = out.OOBPred;
            if hasQuery && ~isempty(out.QueryPred)
                queryTensor(:, :, b) = out.QueryPred;
            end
        end
    end

    % OOB summary: for sample i only the draws that left i out. The OOB
    % Lower/Upper are quantiles of those predictions (spread of the
    % model), not prediction intervals for y_i.
    oobCounts = reshape(sum(isfinite(oobTensor(:, 1, :)), 3), n, 1);
    oobMedian = median(oobTensor, 3, 'omitnan');
    oobMean = mean(oobTensor, 3, 'omitnan');
    oobRes = abs(Y - oobMedian);
    loProb = (1 - confidence) / 2;
    hiProb = 1 - loProb;
    [oobLo, oobHi] = nanQuantiles3D(oobTensor, loProb, hiProb);
    validRows = oobCounts >= 1 & all(isfinite(oobMean), 2);
    oobRMSE = NaN;
    if any(validRows)
        oobRMSE = patworks.metrics.rmse( ...
            Y(validRows, :), oobMean(validRows, :), VectorAsSamples=false);
    end
    oobSummary = struct( ...
        'Mean', oobMean, 'Median', oobMedian, 'Lower', oobLo, 'Upper', oobHi, ...
        'OOBResiduals', Y - oobMedian, 'OOBCounts', oobCounts, 'RMSE', oobRMSE, ...
        'Interpretation', "out-of-bag replicate predictions across draws excluding sample i");

    querySummary = struct();
    if hasQuery
        nominal = double(fullModel.predict(queryX, Metadata=queryMeta));
        qMean = mean(queryTensor, 3, 'omitnan');
        jabLo = nan(nQ, q);
        jabHi = nan(nQ, q);
        % Jackknife+-after-bootstrap (Kim, Xu & Barber 2020), per response:
        %   mu_{-i}(x) = aggregate of the predictions at x of the draws
        %                that left sample i out (here the median, one of
        %                the aggregations the paper allows; robust to a few
        %                odd replicates),
        %   R_i        = |y_i - mu_{-i}(x_i)|, the OOB residual,
        %   interval   = [floor(alpha*(n+1))-th smallest of mu_{-i}(x) - R_i,
        %                 ceil((1-alpha)*(n+1))-th smallest of mu_{-i}(x) + R_i]
        % over the samples i with an OOB prediction. The paper guarantees
        % coverage of at least 1-2*alpha when the number of draws is
        % random (Binomial, so that the leave-one-out sets are
        % exchangeable); here the number of draws is fixed (NumBootstraps),
        % the usual practice, for which the guarantee is not proved but the
        % coverage is near 1-alpha in the paper's experiments. When
        % alpha*(n+1) < 1 there is no such order statistic: the limits are
        % -Inf and +Inf, as in the paper (a finite interval would carry no
        % coverage guarantee). The ceil((1-alpha)*(n+1))-th smallest is
        % the (n+1-floor(alpha*(n+1)))-th; computing both ranks from one
        % floor keeps them consistent when alpha*(n+1) is an integer up to
        % round-off.
        alpha = 1 - confidence;
        for col = 1:q
            muMinusI = nan(nQ, n);
            for i = 1:n
                oobMaskB = reshape(isfinite(oobTensor(i, col, :)), 1, B);
                if any(oobMaskB)
                    muMinusI(:, i) = median(queryTensor(:, col, oobMaskB), 3, 'omitnan');
                end
            end
            activeI = find(all(isfinite(muMinusI), 1).' & isfinite(oobRes(:, col)));
            nAct = numel(activeI);
            if nAct >= 2
                resAct = oobRes(activeI, col).';
                lowerCand = sort(muMinusI(:, activeI) - resAct, 2);
                upperCand = sort(muMinusI(:, activeI) + resAct, 2);
                kLo = floor(alpha * (nAct + 1) * (1 + 4 * eps));
                if kLo < 1
                    jabLo(:, col) = -Inf;
                    jabHi(:, col) = Inf;
                else
                    jabLo(:, col) = lowerCand(:, kLo);
                    jabHi(:, col) = upperCand(:, nAct + 1 - kLo);
                end
            end
        end
        querySummary = struct( ...
            'Nominal', nominal, 'BootstrapMean', qMean, ...
            'Lower', jabLo, 'Upper', jabHi, 'Confidence', confidence, ...
            'Method', "jackknife-plus-after-bootstrap");
    end
end

function [qLo, qHi] = nanQuantiles3D(tensor, pLo, pHi)
    [n, q, ~] = size(tensor);
    qLo = nan(n, q);
    qHi = nan(n, q);
    for r = 1:n
        for c = 1:q
            vals = reshape(tensor(r, c, isfinite(tensor(r, c, :))), [], 1);
            if ~isempty(vals)
                qLo(r, c) = quantile7(vals, pLo);
                qHi(r, c) = quantile7(vals, pHi);
            end
        end
    end
end

function fields = quantityFieldNames(quantities)
    fields = quantities;
    for index = 1:numel(fields)
        switch fields(index)
            case "loadings"
                fields(index) = "Loadings";
            case "weights"
                fields(index) = "Weights";
            case "scores"
                fields(index) = "Scores";
            case "reg"
                fields(index) = "RegressionCoefficients";
            case "vip"
                fields(index) = "VIP";
        end
    end
end

function values = collectField(outputs, field, shape)
    values = nan([shape, numel(outputs)]);
    for index = 1:numel(outputs)
        if outputs{index}.Success
            values(:, :, index) = outputs{index}.Values.(field);
        end
    end
end

function [array, pooled, inclusions] = collectScores(outputs, indices, n, k)
    success = cellfun(@(o) o.Success, outputs);
    inclusions = zeros(n, 1);
    if ~any(success)
        array = nan(n, k, 1);
        pooled = nan(1, k, 1);
        return
    end
    selected = indices(success);
    values = cellfun(@(o) o.Values.Scores, outputs(success), UniformOutput=false);
    allRows = vertcat(selected{:});
    allValues = vertcat(values{:});
    [ordered, permutation] = sort(allRows);
    allValues = allValues(permutation, :);
    first = [true; diff(ordered) ~= 0];
    groups = cumsum(first);
    starts = find(first);
    positions = (1:numel(ordered)).' - starts(groups) + 1;
    counts = accumarray(ordered, 1, [n, 1]);
    width = max(counts);
    array = nan(n, k, width);
    for component = 1:k
        address = sub2ind([n, k, width], ordered, repmat(component, numel(ordered), 1), positions);
        array(address) = allValues(:, component);
    end
    pooled = permute(allValues, [3, 2, 1]);
    for index = find(success).'
        uniqueRows = unique(indices{index});
        inclusions(uniqueRows) = inclusions(uniqueRows) + 1;
    end
end

function report = collectDiagnostics(outputs, k)
    B = numel(outputs);
    report = struct( ...
        'Success', false(B, 1), 'ErrorIdentifiers', strings(B, 1), 'Messages', strings(B, 1), ...
        'RotationMagnitude', nan(B, 1), 'ComponentsAvailable', nan(B, 1), ...
        'Reflection', false(B, 1), 'RotationDeterminant', nan(B, 1), ...
        'AlignmentObjectiveBefore', nan(B, 1), 'AlignmentObjectiveAfter', nan(B, 1), ...
        'CorrelationsBefore', nan(B, k), 'CorrelationsAfter', nan(B, k));
    alignFields = { ...
        'CorrelationsBefore', 'CorrelationsAfter', 'RotationMagnitude', ...
        'ComponentsAvailable', 'Reflection', 'RotationDeterminant', ...
        'AlignmentObjectiveBefore', 'AlignmentObjectiveAfter'};
    for b = 1:B
        out = outputs{b};
        report.Success(b) = out.Success;
        report.ErrorIdentifiers(b) = out.ErrorIdentifier;
        report.Messages(b) = out.Message;
        for fIdx = 1:numel(alignFields)
            name = alignFields{fIdx};
            report.(name)(b, :) = out.Alignment.(name);
        end
    end
end

function cleanup = randomScope(seed, substream)
    original = RandStream.getGlobalStream();
    state = original.State;
    cleanup = onCleanup(@() restoreRandom(original, state));
    stream = RandStream('mrg32k3a', 'Seed', double(seed));
    stream.Substream = substream;
    RandStream.setGlobalStream(stream);
end

function restoreRandom(stream, state)
    stream.State = state;
    RandStream.setGlobalStream(stream);
end
