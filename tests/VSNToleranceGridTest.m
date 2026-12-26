classdef VSNToleranceGridTest < matlab.unittest.TestCase
    %VSNToleranceGridTest - One VSN consensus pass serves the whole tolerance grid
    %   The references are the single-tolerance consensus of release 1.2.0,
    %   kept below as a local function, fits with fixed settings (one
    %   tolerance at a time) and results stored by the 1.2.0 code.
    %
    %   See also NativeVSNTest, testSupport.verifySpeedupReference
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function toleranceVectorMatchesOneToleranceAtATime(testCase)
            % 40 trials in blocks of 16; three references: a regular one,
            % one that is constant over 30 of 40 variables (some trials are
            % rank deficient) and a constant one (every trial is, for K > 1).
            [target, references] = coupleData();
            tolerances = 10 .^ (-5:1);
            for order = 1:3
                for column = 1:size(references, 2)
                    reference = references(:, column);
                    label = sprintf('NumParameters %d, reference %d', order, column);
                    basis = patworks.preprocessing.internal.variableSortingBasis(40, order - 1);
                    couple = patworks.preprocessing.internal.variableSortingConsensus( ...
                        target, reference, basis, tolerances, 40, 16, coupleStream(11, 3));
                    testCase.verifyClass(couple.Mask, 'uint8', label);
                    testCase.verifySize(couple.Mask, [40 1], label);
                    testCase.verifySize(couple.Count, [1 7], label);
                    for t = 1:7
                        expected = release120Consensus(target, reference, basis, ...
                            tolerances(t), 40, 16, coupleStream(11, 3));
                        testCase.verifyEqual(logical(bitget(couple.Mask, t)), expected.Mask, label);
                        testCase.verifyEqual(couple.Count(t), expected.Count, label);
                        testCase.verifyEqual(couple.ValidTrials, expected.ValidTrials, label);
                        testCase.verifyEqual(couple.RejectedTrials, expected.RejectedTrials, label);
                    end
                    % The cases do what they were built for.
                    if column == 1
                        testCase.verifyGreaterThan(numel(unique(couple.Count)), 2, label);
                    elseif order > 1 && column == 2
                        testCase.verifyGreaterThan(couple.ValidTrials, 0, label);
                        testCase.verifyGreaterThan(couple.RejectedTrials, 0, label);
                    elseif order > 1
                        testCase.verifyEqual(couple.ValidTrials, 0, label);
                        testCase.verifyEqual(couple.Mask, zeros(40, 1, 'uint8'), label);
                        testCase.verifyEqual(couple.Count, zeros(1, 7), label);
                    end
                end
            end
        end
        function eightTolerancesFitIntoOneByteAndNineAreRejected(testCase)
            [target, references] = coupleData();
            basis = patworks.preprocessing.internal.variableSortingBasis(40, 1);
            consensus = @(tolerances) ...
                patworks.preprocessing.internal.variableSortingConsensus( ...
                target, references(:, 1), basis, tolerances, 20, 64, coupleStream(5, 2));
            eight = consensus(10 .^ (-6:1));
            last = consensus(10);
            testCase.verifyEqual(bitget(eight.Mask, 8), bitget(last.Mask, 1));
            testCase.verifyEqual(eight.Count(8), last.Count);
            testCase.verifyError(@() consensus(10 .^ (-7:1)), ?MException);
        end
        function automaticGridEqualsFixedSettingFits(testCase)
            X = calibrationSpectra();
            tolerances = std(X(:)) * 10 .^ (-4:2);
            settings = {2, "auto"};
            orders = {2, 1:5};
            for k = 1:2
                fitted = smallVSN(NumParameters=settings{k}).fit(X);
                grid = fitted.Result.grid_search;
                numCandidates = 7 * numel(orders{k});
                testCase.assertSize(grid.Candidates, [1 numCandidates]);
                % NumParameters outer, tolerance inner.
                testCase.verifyEqual([grid.Candidates.NumParameters], repelem(orders{k}, 7));
                testCase.verifyEqual([grid.Candidates.Tolerance], ...
                    repmat(tolerances, 1, numel(orders{k})));
                scores = [grid.Candidates.Score];
                testCase.assertTrue(all(isfinite(scores)));
                testCase.verifyEqual(grid.SelectedCandidate, find(scores == max(scores), 1));
                for index = 1:numCandidates
                    candidate = grid.Candidates(index);
                    fixed = smallVSN(NumParameters=candidate.NumParameters, ...
                        ResidualTolerance=candidate.Tolerance).fit(X);
                    testCase.assertSize(fixed.Result.grid_search.Candidates, [1 1]);
                    testCase.verifyEqual(candidate, fixed.Result.grid_search.Candidates, ...
                        sprintf('candidate %d', index));
                    if index == grid.SelectedCandidate
                        testCase.verifyEqual(fitted.Weights, fixed.Weights);
                        testCase.verifyEqual(fitted.InlierProbability, fixed.InlierProbability);
                        testCase.verifyEqual(fitted.Result.couple_valid, fixed.Result.couple_valid);
                        testCase.verifyEqual(fitted.Result.inlier_counts, fixed.Result.inlier_counts);
                    end
                end
                % One task per NumParameters value, not per candidate.
                testCase.verifyEqual(fitted.Execution.Candidates.TaskCount, numel(orders{k}));
                testCase.verifyEqual(fitted.Execution.Pairs.TaskCount, 5);
            end
        end
        function automaticGridEqualsTheRelease120Loop(testCase)
            % The candidate scores rebuilt from the documented couple plan
            % (substream c+1 for couple c) and one consensus per tolerance.
            X = calibrationSpectra();
            fitted = smallVSN(NumParameters="auto").fit(X);
            candidates = fitted.Result.grid_search.Candidates;
            pairs = fitted.PairIndices;
            for index = 1:numel(candidates)
                candidate = candidates(index);
                basis = patworks.preprocessing.internal.variableSortingBasis( ...
                    size(X, 2), candidate.NumParameters - 1);
                counts = zeros(1, size(X, 2));
                inlierCounts = zeros(5, 1);
                validTrials = 0;
                for c = 1:5
                    couple = release120Consensus(X(pairs(c, 1), :).', X(pairs(c, 2), :).', ...
                        basis, candidate.Tolerance, 24, 16, coupleStream(7, c + 1));
                    counts = counts + double(couple.Mask.');
                    inlierCounts(c) = couple.Count;
                    validTrials = validTrials + couple.ValidTrials;
                end
                label = sprintf('candidate %d', index);
                testCase.verifyEqual(candidate.ValidCouples, 5, label);
                testCase.verifyEqual(candidate.ValidTrials, validTrials, label);
                testCase.verifyEqual(candidate.RejectedTrials, 5 * 24 - validTrials, label);
                testCase.verifyEqual(candidate.Score, std(counts / 5), label);
                if index == fitted.Result.grid_search.SelectedCandidate
                    testCase.verifyEqual(fitted.InlierProbability, counts / 5);
                    testCase.verifyEqual(fitted.Weights, (counts / 5) .^ 2);
                    testCase.verifyEqual(fitted.Result.inlier_counts, inlierCounts);
                end
            end
        end
        function gridMatchesRelease120(testCase)
            % Default (7 candidates) and NumParameters="auto" (35).
            testSupport.verifySpeedupReference(testCase, "VSN");
        end
        function plannedWorkspaceIsTheRelease120Formula(testCase)
            X = calibrationSpectra();
            settings = {2, "auto"};
            planned = [plannedBytes(50, 5, 20, 7, 2), plannedBytes(50, 5, 20, 35, 5)];
            testCase.verifyEqual(planned(1), 29357);
            for k = 1:2
                enough = patworks.preprocessing.VSN(NumParameters=settings{k}, NumCouples=5, ...
                    NumIterations=20, NJobs=1, MaxMemoryMB=planned(k) / 2^20);
                testCase.verifyTrue(enough.fit(X).IsFitted);
                short = patworks.preprocessing.VSN(NumParameters=settings{k}, NumCouples=5, ...
                    NumIterations=20, NJobs=1, MaxMemoryMB=(planned(k) - 1) / 2^20);
                testCase.verifyError(@() short.fit(X), 'patworks:preprocessing:VSNMemoryLimit');
            end
        end
    end
    methods (Test, TestTags = {'Parallel'})
        function parallelGridMatchesSerial(testCase)
            testCase.assumeTrue(exist('gcp', 'file') == 2 && ...
                license('test', 'Distrib_Computing_Toolbox'));
            X = calibrationSpectra();
            settings = {2, "auto"};
            for k = 1:2
                serial = smallVSN(NumParameters=settings{k}).fit(X);
                parallel = smallVSN(NumParameters=settings{k}, NJobs=6).fit(X);
                testCase.verifyEqual(parallel.PairIndices, serial.PairIndices);
                testCase.verifyEqual(parallel.Weights, serial.Weights);
                testCase.verifyEqual(parallel.Result, serial.Result);
                if k == 1
                    % One NumParameters value: the couples run in parallel.
                    testCase.verifyEqual(parallel.Execution.Candidates.Backend, "for");
                    testCase.verifyEqual(parallel.Execution.Pairs.Backend, "parfor");
                else
                    testCase.verifyEqual(parallel.Execution.Candidates.Backend, "parfor");
                    testCase.verifyEqual(parallel.Execution.Pairs.Backend, "for");
                end
            end
        end
    end
end

function model = smallVSN(options)
    % VSN with explicit counts, two trial blocks and serial execution.
    arguments
        options.NumParameters = 2
        options.ResidualTolerance = "auto"
        options.NJobs = 1
    end
    model = patworks.preprocessing.VSN(NumParameters=options.NumParameters, ...
        ResidualTolerance=options.ResidualTolerance, NumCouples=5, NumIterations=24, ...
        BatchSize=16, Seed=7, NJobs=options.NJobs);
end

function X = calibrationSpectra()
    % 12 spectra, 50 variables: scale, offset, slope, a band that grows
    % with the sample number and a small irregular term.
    samples = (1:12).';
    v = 1:50;
    shape = 1 + .5 * cos(v / 6) + .02 * v;
    band = exp(-((v - 36) / 4) .^ 2);
    X = (.8 + .05 * samples) .* (shape + .05 * samples .* band) ...
        + .03 * sin(2 * samples) + .02 * cos(samples) .* linspace(-1, 1, 50) ...
        + .004 * sin(1.7 * samples .* v);
end

function [target, references] = coupleData()
    % Residuals of the true model grow from 1e-6 to 1 over the variables,
    % so that every tolerance of the test accepts a different set.
    v = (1:40).';
    regular = 1.5 + cos(v / 4) + .02 * v;
    partlyFlat = regular;
    partlyFlat(1:30) = 2;
    references = [regular, partlyFlat, 2 * ones(40, 1)];
    target = 1.3 * regular + .2 - .05 * linspace(-1, 1, 40).' ...
        + (-1) .^ v .* 10 .^ linspace(-6, 0, 40).';
end

function stream = coupleStream(seed, substream)
    stream = RandStream('mrg32k3a', 'Seed', seed);
    stream.Substream = substream;
end

function bytes = plannedBytes(p, couples, iterations, numCandidates, maxOrder)
    % Workspace plan of release 1.2.0 for one worker and at most 64 trials.
    bytes = 16 * couples + couples * (p + 160) ...
        + numCandidates * (16 * p + 9 * couples + 256) ...
        + (iterations * p * 17 + 8 * maxOrder * (p + iterations) + 16 * p) ...
        + 16 * p * maxOrder;
end

function couple = release120Consensus(target, reference, basis, tolerance, numIterations, batchSize, stream)
    % The consensus of release 1.2.0: one pass over the trials per tolerance.
    p = numel(target);
    order = size(basis, 2) + 1;
    scale = max(abs(reference));
    if ~(scale > 0)
        scale = 1;
    end
    design = [reference ./ scale, basis];
    subsets = zeros(numIterations, order);
    for trial = 1:numIterations
        subsets(trial, :) = randperm(stream, p, order);
    end
    best = 0;
    mask = false(p, 1);
    validTrials = 0;
    for first = 1:batchSize:numIterations
        last = min(first + batchSize - 1, numIterations);
        count = last - first + 1;
        coefficients = zeros(order, count);
        usable = false(1, count);
        for slot = 1:count
            rows = subsets(first + slot - 1, :);
            system = design(rows, :);
            if rcond(system) > 1e-12
                usable(slot) = true;
                coefficients(:, slot) = system \ target(rows);
            end
        end
        validTrials = validTrials + nnz(usable);
        if ~any(usable)
            continue
        end
        coefficients = coefficients(:, usable);
        fitted = design(:, 1) .* coefficients(1, :);
        for term = 2:order
            fitted = fitted + design(:, term) .* coefficients(term, :);
        end
        inliers = abs(fitted - target) <= tolerance;
        [blockBest, at] = max(sum(inliers, 1));
        if blockBest > best
            best = blockBest;
            mask = inliers(:, at);
        end
    end
    couple = struct('Mask', mask, 'Count', best, ...
        'ValidTrials', validTrials, 'RejectedTrials', numIterations - validTrials);
end
