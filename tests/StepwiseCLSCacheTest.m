classdef StepwiseCLSCacheTest < matlab.unittest.TestCase
    %StepwiseCLSCacheTest - Stepwise CLS with subset factors kept between samples
    %   The kernel keeps what depends on a subset of the library alone. The
    %   per-candidate solves of version 1.2.0, which kept nothing, are a
    %   local function of this file; the two must agree bit for bit.
    %
    %   See also NativeMixturesTest, testSupport.speedupCases,
    %   testSupport.speedupReference

    properties (Constant)
        Confidence = 0.95
        Tolerance = 1e-10
        MaxIterations = 500
    end

    methods (TestClassSetup)
        function source(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Unit', 'Native'})
        function cachedSolvesEqualPerCandidateSolves(t)
            [S, X] = bandMixtures(60, 120, 6);
            masks = {false(6, 1), true(6, 1), logical([1; 0; 1; 0; 1; 0])};
            names = ["stepwise", "stepwisennls", "mixed mask"];
            for i = 1:numel(masks)
                [C, selected] = t.kernel(S, X, masks{i}, 1);
                [expected, expectedSelected] = perCandidateStepwise(S, X, masks{i}, ...
                    t.Confidence, t.Tolerance, t.MaxIterations);
                t.verifyEqual(selected, expectedSelected, names(i));
                t.verifyEqual(C, expected, names(i));
                % The case is worth comparing: subsets of several sizes occur.
                t.verifyGreaterThanOrEqual(numel(unique(sum(selected, 2))), 4, names(i));
            end
        end

        function algorithmNamesReachTheSameKernel(t)
            [S, X] = bandMixtures(60, 120, 6);
            algorithms = ["stepwise", "stepwisennls"];
            for i = 1:2
                model = patworks.regression.CLS(PureSpectra=S, Algorithm=algorithms(i), NJobs=1).fit(X);
                detail = model.diagnostics(X);
                [C, selected] = t.kernel(S, X, repmat(algorithms(i) == "stepwisennls", 6, 1), 1);
                t.verifyEqual(detail.Concentrations, C, algorithms(i));
                t.verifyEqual(detail.SelectedComponents, selected, algorithms(i));
            end
        end

        function degenerateLibrariesEqualPerCandidateSolves(t)
            % A repeated spectrum gives a rank-deficient subset, a zero
            % spectrum one of rank zero. CLS refuses such libraries; the
            % kernel must still treat them as the per-candidate solves did.
            [S, X] = bandMixtures(12, 120, 3);
            S = [S; S(2, :); zeros(1, 120)];
            masks = {false(5, 1), true(5, 1), logical([0; 1; 0; 0; 1])};
            for i = 1:numel(masks)
                [C, selected] = t.kernel(S, X, masks{i}, 1);
                [expected, expectedSelected] = perCandidateStepwise(S, X, masks{i}, ...
                    t.Confidence, t.Tolerance, t.MaxIterations);
                t.verifyEqual(selected, expectedSelected);
                t.verifyEqual(C, expected);
                t.verifyFalse(any(selected(:, 5)), "a zero spectrum explains nothing");
            end
        end

        function selectionMatchesBruteForce(t)
            [S, X] = bandMixtures(12, 40, 4);
            algorithms = ["stepwise", "stepwisennls"];
            for i = 1:2
                model = patworks.regression.CLS(PureSpectra=S, Algorithm=algorithms(i), ...
                    StepwiseConfidence=t.Confidence, NJobs=1).fit(X);
                detail = model.diagnostics(X);
                [expected, expectedSelected] = bruteForceStepwise(S, X, ...
                    algorithms(i) == "stepwisennls", t.Confidence);
                t.verifyEqual(detail.SelectedComponents, expectedSelected, algorithms(i));
                t.verifyEqual(detail.Concentrations, expected, algorithms(i), RelTol=1e-9);
            end
        end

        function cacheLimitChangesNothing(t)
            [S, X] = bandMixtures(60, 120, 6);
            masks = {false(6, 1), true(6, 1), logical([1; 0; 1; 0; 1; 0])};
            for i = 1:numel(masks)
                [C, selected] = t.kernel(S, X, masks{i}, 1);
                % 0 keeps nothing; 40000 bytes hold a few of the 63 subsets.
                for bytes = [0, 40000]
                    [limited, limitedSelected] = t.kernel(S, X, masks{i}, 1, bytes);
                    t.verifyEqual(limited, C);
                    t.verifyEqual(limitedSelected, selected);
                end
            end
        end

        function largeLibrariesKeepTheirSubsetsApart(t)
            % 60 orthonormal spectra: more than the 53 a double can hold as a
            % sum of powers of two. Every coefficient is the matching channel.
            S = eye(60, 80);
            expected = zeros(3, 60);
            expected(1, [3, 58, 60]) = [2, 3, 1];
            expected(2, [1, 59]) = [4, -1];
            expected(3, [1, 60]) = [4, -1];
            [C, selected] = t.kernel(S, expected * S, false(60, 1), 1);
            t.verifyEqual(C, expected, AbsTol=1e-14);
            t.verifyEqual(selected, expected ~= 0);
        end

        function rangeOfABoundedSubsetIsStillChecked(t)
            % The second spectrum is 1e-300 of the first, so dividing the
            % sample by its unit overflows.
            S = [1, 1, 0; 0, 1e-300, 1e-300];
            X = 1e10 * ones(1, 3);
            t.verifyError(@() t.kernel(S, X, true(2, 1), 1), ...
                'patworks:regression:NumericalRange');
        end

        function solveAndFactorsAgreeWithThePseudoinverse(t)
            % Full rank, rank deficient and rank zero designs, tall and wide.
            A = [1, 2, 3; 2, 1, 3; 0, 1, 1; 1, 0, 1];   % column 3 = 1 + 2
            B = [1, 0; 2, -1; 0, 3; 1, 1];
            designs = {A(:, 1:2), A, zeros(4, 1), zeros(4, 3)};
            ranks = [2, 2, 0, 0];
            for i = 1:numel(designs)
                [Z, r] = patworks.regression.internal.linearSolve(designs{i}, B);
                factors = patworks.regression.internal.linearFactors(designs{i});
                t.verifyEqual(r, ranks(i));
                t.verifyEqual(Z, pinv(designs{i}) * B, AbsTol=1e-13);
                t.verifySize(factors.U, [4, ranks(i)]);
                t.verifySize(factors.Singular, [ranks(i), 1]);
                t.verifySize(factors.V, [size(designs{i}, 2), ranks(i)]);
            end
            [Z, r] = patworks.regression.internal.linearSolve(A(:, 1:2).', [1; 2]);
            t.verifyEqual(r, 2);
            t.verifyEqual(Z, pinv(A(:, 1:2).') * [1; 2], AbsTol=1e-13);
        end

        function matchesRelease120(t)
            % Values computed by the 1.2.0 code (see testSupport.speedupReference).
            cases = testSupport.speedupCases();
            reference = testSupport.speedupReference();
            S = cases.StepwiseCLS.PureSpectra;
            X = cases.StepwiseCLS.X;
            algorithms = ["stepwise", "stepwisennls"];
            for i = 1:2
                stored = reference.StepwiseCLS.(algorithms(i));
                model = patworks.regression.CLS(PureSpectra=S, Algorithm=algorithms(i), NJobs=1).fit(X);
                detail = model.diagnostics(X);
                t.verifyEqual(detail.SelectedComponents, ...
                    logical(stored.SelectedComponents), algorithms(i));
                t.verifyEqual(detail.Concentrations, stored.Concentrations, ...
                    algorithms(i), RelTol=1e-10);
            end
        end
    end

    methods (Test, TestTags = {'Parallel', 'PCT'})
        function parallelChunksMatchSerial(t)
            t.assumeTrue(exist('gcp', 'file') == 2 && license('test', 'Distrib_Computing_Toolbox'), ...
                'Parallel Computing Toolbox is needed for the chunked route.');
            pool = gcp('nocreate');
            if isempty(pool)
                pool = parpool('Threads', patworks.internal.parallelWorkerLimit());
                t.addTeardown(@() delete(pool));
            end
            t.assumeGreaterThanOrEqual(pool.NumWorkers, 2);
            [S, X] = bandMixtures(60, 120, 6);
            for bounded = [false, true]
                mask = repmat(bounded, 6, 1);
                [C, selected] = t.kernel(S, X, mask, 1);
                [parallelC, parallelSelected, execution] = t.kernel(S, X, mask, 4);
                t.verifyEqual(execution.Method, "parallel");
                t.verifyEqual(parallelC, C);
                t.verifyEqual(parallelSelected, selected);
            end
        end
    end

    methods (Access = private)
        function [C, selected, execution] = kernel(t, S, X, mask, nJobs, varargin)
            [C, selected, execution] = patworks.regression.internal.mixtureStepwise( ...
                S, X, mask, t.Confidence, nJobs, t.Tolerance, t.MaxIterations, varargin{:});
        end
    end
end

function [S, X] = bandMixtures(n, p, k)
    % Overlapping Gaussian bands on an offset; signed concentrations, so that
    % the nonnegative route needs its active set; an uneven ripple as noise.
    channel = linspace(0, 1, p);
    centers = linspace(0.1, 0.9, k).';
    S = exp(-((channel - centers) / 0.12).^2) + 0.02;
    i = (1:n).';
    j = 1:k;
    C = max(0, sin(1.3 * i + 2.1 * j.^2)) - 0.3 * max(0, sin(0.7 * i .* j) - 0.6);
    X = C * S + 0.02 * sin(2.3 * i.^2 + 36 * (1:p).^2);
end

function [C, selected] = perCandidateStepwise(S, X, mask, confidence, tolerance, maxIterations)
    % The serial route of mixtureStepwise in version 1.2.0: one mixtureBlock
    % call per sample, addition and candidate, nothing kept.
    unit = max(abs(S), [], 'all');
    if unit > 0
        S = S / unit;
        X = X / unit;
    end
    [k, p] = size(S);
    n = size(X, 1);
    C = zeros(n, k);
    selected = false(n, k);
    for row = 1:n
        chosen = false(1, k);
        old = sum(X(row, :).^2);
        energy = old;
        for addition = 1:min(k, p - 1)
            best = old;
            winner = 0;
            bestValue = [];
            for candidate = find(~chosen)
                trial = chosen;
                trial(candidate) = true;
                value = patworks.regression.internal.mixtureBlock( ...
                    S(trial, :).', X(row, :).', mask(trial), [], [], 1, tolerance, maxIterations);
                residual = sum((X(row, :).' - S(trial, :).' * value).^2);
                if residual < best
                    best = residual;
                    winner = candidate;
                    bestValue = value;
                end
            end
            if winner == 0 || old - best <= tolerance * old
                break
            end
            trial = chosen;
            trial(winner) = true;
            degrees = p - rank(S(trial, :));
            if degrees < 1
                break
            end
            u = betaincinv(confidence, 0.5, degrees / 2);
            critical = degrees * u / (1 - u);
            statistic = (old - best) / (max(best, realmin) / degrees);
            if statistic <= critical
                break
            end
            chosen = trial;
            old = best;
            C(row, :) = 0;
            C(row, chosen) = bestValue;
            if best <= tolerance^2 * energy
                break
            end
        end
        selected(row, :) = chosen;
    end
end

function [C, selected] = bruteForceStepwise(S, X, nonnegative, confidence)
    % Forward selection by QR least squares. The nonnegative fit is the best
    % feasible fit over every subset of the candidate set.
    [k, p] = size(S);
    n = size(X, 1);
    C = zeros(n, k);
    selected = false(n, k);
    for row = 1:n
        x = X(row, :).';
        members = zeros(1, 0);
        coefficients = zeros(k, 1);
        rss = x.' * x;
        while numel(members) < k
            candidates = find(~ismember(1:k, members));
            fits = zeros(k, 0);
            losses = zeros(1, 0);
            for candidate = candidates
                [fits(:, end + 1), losses(end + 1)] = ...
                    bestFit(S, x, [members, candidate], nonnegative); %#ok<AGROW>
            end
            [loss, at] = min(losses);
            if rss - loss <= 1e-10 * rss
                break
            end
            degrees = p - numel(members) - 1;
            u = betaincinv(confidence, 0.5, degrees / 2);
            if (rss - loss) / (loss / degrees) <= degrees * u / (1 - u)
                break
            end
            members = [members, candidates(at)]; %#ok<AGROW>
            coefficients = fits(:, at);
            rss = loss;
        end
        C(row, :) = coefficients.';
        selected(row, members) = true;
    end
end

function [coefficients, loss] = bestFit(S, x, members, nonnegative)
    k = size(S, 1);
    coefficients = zeros(k, 1);
    loss = x.' * x;
    count = numel(members);
    patterns = 2^count - 1;           % all members
    if nonnegative
        patterns = 1:2^count - 1;     % every subset of them
    end
    for pattern = patterns
        used = members(logical(bitget(pattern, 1:count)));
        value = S(used, :).' \ x;
        residual = x - S(used, :).' * value;
        if (~nonnegative || all(value >= 0)) && residual.' * residual < loss
            coefficients = zeros(k, 1);
            coefficients(used) = value;
            loss = residual.' * residual;
        end
    end
end
