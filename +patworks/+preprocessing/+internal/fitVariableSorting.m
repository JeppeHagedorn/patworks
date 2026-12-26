function model = fitVariableSorting(X, settings)
    %fitVariableSorting - Learn VSN variable weights from random spectrum couples
    %   MODEL = fitVariableSorting(X, S) learns Variable Sorting for
    %   Normalization weights from calibration spectra X (rows are spectra).
    %   S is a scalar struct with fields NumParameters, Tolerance,
    %   NumCouples, NumIterations ("auto" or positive numbers), Seed,
    %   NJobs, BatchSize and MaxMemoryMB, already validated by the caller.
    %
    %   Method (Rabatel et al., 2020): random ordered couples (i,j) of
    %   distinct spectra are drawn. For each couple, x_i is modelled as
    %   a*x_j plus a polynomial baseline in variable position, with K
    %   parameters in total (K = 1 is purely multiplicative). RANSAC-like
    %   minimal fits on K random variables are repeated and the largest
    %   set of variables with |residual| <= Tolerance is kept. A variable's
    %   inlier probability is its frequency in those sets over the couples
    %   that had at least one full-rank trial; weights are probabilities
    %   squared. With automatic settings every (K, Tolerance) candidate uses
    %   the same couples and per-couple random streams, and the candidate
    %   with the largest sample standard deviation of inlier probabilities
    %   is kept (first candidate on ties). The trials do not depend on the
    %   tolerance, so each K is one task that evaluates all tolerances
    %   together; Execution.Candidates.TaskCount is the number of K values.
    %
    %   Randomness: one mrg32k3a stream seeded with Seed; substream 1
    %   draws the couples and substream c+1 the variable subsets of couple c.
    %   The global stream is never used, so serial and parallel fits agree.
    %
    %   MODEL has fields Weights, InlierProbability, NumParameters,
    %   Tolerance, PairIndices, BaselineDesign, BaselineProjection, Result
    %   and Execution.
    %
    %   See also variableSortingConsensus, applyVariableSorting,
    %       variableSortingBasis, patworks.preprocessing.VSN
    %   Rabatel, G., Marini, F., Walczak, B. & Roger, J.-M. (2020). VSN:
    %   Variable sorting for normalization. J. Chemom. 34(2), e3164.
    [n, p] = size(X);
    if n < 2
        error('patworks:preprocessing:VSNTooFewSamples', ...
            'VSN needs at least two calibration spectra to form couples.');
    end
    if isAuto(settings.NumParameters)
        orders = 1:min(5, p);
    else
        orders = settings.NumParameters;
    end
    if p < max(2, max(orders))
        error('patworks:preprocessing:VSNTooFewVariables', ...
            'VSN needs at least max(2,NumParameters) variables; received %d.', p);
    end
    if isAuto(settings.Tolerance)
        tolerances = std(X(:)) * 10.^(-4:2);
    else
        tolerances = settings.Tolerance;
    end
    numCouples = resolveCount(settings.NumCouples, max(1, round(200 * log10(n))));
    numIterations = resolveCount(settings.NumIterations, max(1, round(100 * log10(p))));
    batchSize = double(settings.BatchSize);
    seed = double(settings.Seed);

    % Candidate order: NumParameters outer, Tolerance inner.
    numCandidates = numel(orders) * numel(tolerances);
    maxOrder = max(orders);

    jobs = settings.NJobs;
    automaticJobs = ischar(jobs) || isstring(jobs);
    checkWorkspace(settings, jobs, automaticJobs, numCouples, numIterations, ...
        numCandidates, p, maxOrder, batchSize);

    % Couple plan, shared by every candidate.
    pairStream = RandStream('mrg32k3a', 'Seed', seed);
    pairStream.Substream = 1;
    targets = randi(pairStream, n, numCouples, 1);
    references = randi(pairStream, n - 1, numCouples, 1);
    references = references + (references >= targets);
    pairs = [targets, references];

    [candidatePlan, pairPlan] = executionPlans(jobs, automaticJobs, ...
        numel(orders), numCouples, numCandidates * numCouples * numIterations * p * maxOrder);

    basis = patworks.preprocessing.internal.variableSortingBasis(p, maxOrder - 1);
    records = patworks.internal.executeTasks(@(index) evaluateOrder( ...
        X, pairs, basis, orders(index), tolerances, ...
        numIterations, batchSize, seed, pairPlan), candidatePlan);
    records = [records{:}];

    scores = [records.Score];
    [bestScore, selected] = max(scores);
    if ~(bestScore > -Inf)
        error('patworks:preprocessing:VSNNoConsensus', ...
            ['No spectrum couple produced a usable consensus. Check that the ' ...
             'spectra are not identical or rank deficient, or change Tolerance.']);
    end
    best = records(selected);
    weights = best.Probability .^ 2;
    [design, projection] = weightedBaseline(weights, best.NumParameters);

    grid = struct();
    grid.Candidates = rmfield(records, {'Probability', 'CoupleValid', 'InlierCounts'});
    grid.SelectedCandidate = selected;
    grid.SelectedScore = bestScore;

    result = struct();
    result.weights = weights;
    result.inlier_probability = best.Probability;
    result.nparameters = best.NumParameters;
    result.tolerance = best.Tolerance;
    result.ncouples = numCouples;
    result.niterations = numIterations;
    result.valid_couples = best.ValidCouples;
    result.valid_trials = best.ValidTrials;
    result.rejected_trials = best.RejectedTrials;
    result.couple_valid = best.CoupleValid;
    result.inlier_counts = best.InlierCounts;
    result.random_state = seed;
    result.couple_substreams = (2:numCouples + 1).';
    result.grid_search = grid;

    model = struct();
    model.Weights = weights;
    model.InlierProbability = best.Probability;
    model.NumParameters = best.NumParameters;
    model.Tolerance = best.Tolerance;
    model.PairIndices = pairs;
    model.BaselineDesign = design;
    model.BaselineProjection = projection;
    model.Result = result;
    model.Execution = struct('Candidates', candidatePlan, 'Pairs', pairPlan);
end

function records = evaluateOrder(X, pairs, basis, order, tolerances, numIterations, batchSize, seed, pairPlan)
    % Candidate records of one NumParameters value, one per tolerance.
    p = size(X, 2);
    numCouples = size(pairs, 1);
    numTolerances = numel(tolerances);
    localBasis = basis(:, 1:order - 1);
    couples = patworks.internal.executeTasks(@(index) oneCouple( ...
        X, pairs(index, :), index, localBasis, tolerances, numIterations, ...
        batchSize, seed), pairPlan);
    counts = zeros(p, numTolerances);
    valid = false(numCouples, 1);
    inlierCounts = zeros(numCouples, numTolerances);
    validTrials = 0;
    rejectedTrials = 0;
    for index = 1:numCouples
        couple = couples{index};
        validTrials = validTrials + couple.ValidTrials;
        rejectedTrials = rejectedTrials + couple.RejectedTrials;
        if couple.ValidTrials > 0
            valid(index) = true;
            inlierCounts(index, :) = couple.Count;
            for t = 1:numTolerances
                counts(:, t) = counts(:, t) + double(bitget(couple.Mask, t));
            end
        end
    end
    % Whether a trial is valid does not depend on the tolerance.
    numValid = nnz(valid);
    template = struct('NumParameters', order, 'Tolerance', NaN, 'Score', -Inf, ...
        'ValidCouples', numValid, 'ValidTrials', validTrials, ...
        'RejectedTrials', rejectedTrials, 'Probability', zeros(1, p), ...
        'CoupleValid', valid, 'InlierCounts', zeros(numCouples, 1));
    records = repmat(template, 1, numTolerances);
    for t = 1:numTolerances
        records(t).Tolerance = tolerances(t);
        records(t).InlierCounts = inlierCounts(:, t);
        if numValid > 0
            records(t).Probability = counts(:, t).' / numValid;
        end
        % A usable candidate needs a valid couple and enough supported
        % variables for the weighted baseline of its order.
        if numValid > 0 && nnz(records(t).Probability) >= max(1, order - 1)
            records(t).Score = std(records(t).Probability);
        end
    end
end

function couple = oneCouple(X, pair, index, basis, tolerances, numIterations, batchSize, seed)
    stream = RandStream('mrg32k3a', 'Seed', seed);
    stream.Substream = index + 1;
    couple = patworks.preprocessing.internal.variableSortingConsensus( ...
        X(pair(1), :).', X(pair(2), :).', basis, tolerances, numIterations, ...
        batchSize, stream);
end

function [design, projection] = weightedBaseline(weights, order)
    % Weighted least-squares projection onto the baseline basis, cached as
    % P-by-M factors: coefficients = X*projection, baseline = coefficients*design.'.
    p = numel(weights);
    terms = order - 1;
    design = patworks.preprocessing.internal.variableSortingBasis(p, terms);
    projection = zeros(p, terms);
    if terms == 0
        return
    end
    root = sqrt(weights(:));
    if nnz(root) < terms
        baselineSupportError(terms);
    end
    [Q, R] = qr(root .* design, 0);
    if ~(rcond(R) > 1e-12)
        baselineSupportError(terms);
    end
    projection = (root .* Q) / R.';
end

function baselineSupportError(terms)
    error('patworks:preprocessing:VSNBaselineSupport', ...
        'The learned weights do not support a %d-term polynomial baseline.', terms);
end

function [candidatePlan, pairPlan] = executionPlans(jobs, automaticJobs, numOrders, numCouples, work)
    % Automatic requests stay serial for small workloads so that cheap fits
    % never open a pool; explicit requests are honoured by parallelPlan.
    smallAutomatic = automaticJobs && work < 5e7;
    if smallAutomatic
        planJobs = 1;
    else
        planJobs = jobs;
    end
    candidatePlan = patworks.internal.parallelPlan(numOrders, NJobs=planJobs, ...
        WorkEstimate=work, TaskName="VSN setting candidates");
    if candidatePlan.Method == "parallel"
        pairPlan = patworks.internal.parallelPlan(numCouples, NJobs=1, ...
            TaskName="VSN spectrum couples");
        pairPlan.Reason = "nested-in-candidates";
    else
        pairPlan = patworks.internal.parallelPlan(numCouples, NJobs=planJobs, ...
            WorkEstimate=work, TaskName="VSN spectrum couples");
    end
    if smallAutomatic
        candidatePlan = markSmall(candidatePlan, jobs);
        pairPlan = markSmall(pairPlan, jobs);
    end
end

function plan = markSmall(plan, jobs)
    plan.NJobsRequested = jobs;
    if plan.Reason == "explicit-serial"
        plan.Reason = "small-workload";
    end
end

function checkWorkspace(settings, jobs, automaticJobs, numCouples, numIterations, numCandidates, p, maxOrder, batchSize)
    % Planned training workspace in bytes, checked before any allocation.
    if ~automaticJobs && (isempty(jobs) || jobs == 1)
        workers = 1;
    elseif ~automaticJobs && jobs > 1
        workers = max(double(jobs), patworks.internal.parallelWorkerLimit("threads"));
    else
        workers = patworks.internal.parallelWorkerLimit("threads");
    end
    couples = double(numCouples);
    pairBytes = 16 * couples;
    coupleBytes = couples * (p + 160);
    candidateBytes = numCandidates * (16 * p + 9 * couples + 256);
    blockBytes = workers * (min(batchSize, numIterations) * p * 17 + ...
        8 * maxOrder * (p + numIterations) + 16 * p);
    baselineBytes = 16 * p * maxOrder;
    planned = pairBytes + coupleBytes + candidateBytes + blockBytes + baselineBytes;
    limit = double(settings.MaxMemoryMB) * 2^20;
    if planned > limit
        error('patworks:preprocessing:VSNMemoryLimit', ...
            ['The planned VSN workspace (%.3g MB) exceeds MaxMemoryMB (%.3g MB). ' ...
             'Reduce NumCouples, NumIterations or BatchSize, or raise MaxMemoryMB.'], ...
            planned / 2^20, double(settings.MaxMemoryMB));
    end
end

function value = resolveCount(value, automatic)
    if isAuto(value)
        value = automatic;
    else
        value = double(value);
    end
end

function tf = isAuto(value)
    tf = ischar(value) || isstring(value);
end
