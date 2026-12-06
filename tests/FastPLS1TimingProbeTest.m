classdef FastPLS1TimingProbeTest < matlab.unittest.TestCase
    %FastPLS1TimingProbeTest - Print the timings the provisional engine B thresholds wait for
    %   Each test runs a reduced sweep, prints one line per configuration
    %   that starts with FASTPLS1-PROBE (grep the CI log for it) and
    %   asserts only that the compared routes agree numerically: a timing
    %   never fails a test. The lines are the evidence for the tuning
    %   constants of patworks.regression.internal.fastPLS1Tuning:
    %       engineB    - batched (pagemtimes) against per-fold loop solves
    %                    (FoldLoopThreshold)
    %       dgd        - fold Gram matrices of a filtered spectrum: direct
    %                    accumulation, the transform D'*G*D, and downdating
    %                    the Gram matrix of the filtered rows
    %                    (FilterGramPenalty)
    %       intervals, - exact per-fold fits, fold Gram matrices (engine B)
    %       cars         and, for intervals, batched folds without a Gram
    %                    matrix (engine A), with the modelled cost ratio
    %                    (FoldGramAdvantage, FoldFitOverhead)
    %   tools/benchmarkFastPLS1.m runs the full sweeps. Design note:
    %   docs/design/FAST_PLS1_RESAMPLING.md, section 10.

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            before = patworks.internal.fastPLS1();
            testCase.addTeardown(@() restoreSwitch(before));
            patworks.internal.fastPLS1("on");
            names = ["FoldLoopThreshold", "FilterGramPenalty", "FoldGramAdvantage", ...
                "FoldFitOverhead", "GramTolerance"];
            saved = arrayfun(@(name) patworks.regression.internal.fastPLS1Tuning(name), names);
            testCase.addTeardown(@() restoreTuning(names, saved));
        end
    end

    methods (Test)
        function batchedAgainstLoopedFoldSolves(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 51);
            n = 300;
            p = 160;
            F = 10;
            A = 5;
            X = randn(stream, n, 8) * randn(stream, 8, p) + 0.2 * randn(stream, n, p);
            folds = mod((0:n - 1).', F) + 1;
            train = arrayfun(@(f) find(folds ~= f), 1:F, UniformOutput=false);
            test = arrayfun(@(f) find(folds == f), 1:F, UniformOutput=false);
            gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
            for M = [1 20]
                gram = gram.setResponse(X(:, 1:M) + randn(stream, n, M));
                for width = [10 40 150]
                    J = 1:width;
                    batched = gram.solve(J, A, false);
                    batchedSeconds = medianSeconds(@() gram.solve(J, A, false), 5);
                    scope = patworks.regression.internal.fastPLS1Tuning("FoldLoopThreshold", 0);
                    looped = gram.solve(J, A, false);
                    loopSeconds = medianSeconds(@() gram.solve(J, A, false), 5);
                    clear scope
                    fprintf('FASTPLS1-PROBE engineB J=%d M=%d folds=%d A=%d batched=%.5fs loop=%.5fs ratio=%.2f\n', ...
                        width, M, F, A, batchedSeconds, loopSeconds, batchedSeconds / loopSeconds);
                    testCase.verifyEqual(looped, batched, AbsTol=1e-10 * max(abs(batched(:))));
                end
            end
        end

        function gramOfFilteredSpectra(testCase)
            p = 200;
            F = 5;
            settings = {[5 2 0], [11 2 0], [21 3 0], [7 2 1], [15 2 1], [15 3 2]};
            for n = [2000 20000]
                stream = RandStream('mrg32k3a', 'Seed', 52);
                X = randn(stream, n, p) + 2;             % noise: no filter removes the variance
                y = X(:, 3) + randn(stream, n, 1);
                folds = mod((0:n - 1).', F) + 1;
                train = arrayfun(@(f) find(folds ~= f), 1:F, UniformOutput=false);
                test = arrayfun(@(f) find(folds == f), 1:F, UniformOutput=false);
                trainY = cellfun(@(rows) y(rows), train, UniformOutput=false);
                testY = cellfun(@(rows) y(rows), test, UniformOutput=false);
                started = tic;
                base = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
                setupSeconds = toc(started);
                for index = 1:numel(settings)
                    setting = settings{index};
                    step = patworks.preprocessing.SavGol(Window=setting(1), PolyOrder=setting(2), ...
                        Derivative=setting(3));
                    D = patworks.preprocessing.internal.linearFilterMatrix(step, p);
                    Xf = fitTransform(step, X);
                    trainX = cellfun(@(rows) Xf(rows, :), train, UniformOutput=false);
                    testX = cellfun(@(rows) Xf(rows, :), test, UniformOutput=false);
                    started = tic;
                    direct = patworks.regression.internal.FoldGram.fromFolds( ...
                        trainX, testX, trainY, testY, false);
                    directSeconds = toc(started);
                    started = tic;
                    [transformed, check] = base.applyLinearFilter(D, trainX, trainY, Inf);
                    transformSeconds = toc(started);
                    started = tic;
                    downdated = patworks.regression.internal.FoldGram.fromSplits(Xf, train, test, false);
                    downdateSeconds = toc(started);
                    % flop-rate handicap of the sparse products that the
                    % measured times imply (the cost model assumes 32)
                    directFlops = sum(cellfun(@numel, train)) * p^2;
                    transformFlops = 2 * F * p * nnz(D);
                    implied = (transformSeconds / transformFlops) / (directSeconds / directFlops);
                    fprintf(['FASTPLS1-PROBE dgd n=%d p=%d folds=%d window=%d derivative=%d nnz=%d ' ...
                        'setup=%.4fs direct=%.4fs transform=%.4fs downdate=%.4fs error=%.1e ' ...
                        'impliedPenalty=%.1f\n'], n, p, F, setting(1), setting(3), nnz(D), ...
                        setupSeconds, directSeconds, transformSeconds, downdateSeconds, ...
                        check.Error, implied);
                    largest = max(abs(direct.Gt(:)));
                    testCase.verifyEqual(transformed.Gt, direct.Gt, AbsTol=1e-10 * largest);
                    testCase.verifyEqual(downdated.Gt, direct.Gt, AbsTol=1e-10 * largest);
                end
            end
        end

        function intervalSearchRoutes(testCase)
            tuning = @patworks.regression.internal.fastPLS1Tuning;
            for name = ["beer", "corn", "tablets"]
                [X, y] = study(name);
                [n, p] = size(X);
                F = 10;
                A = 8;
                folds = mod((0:n - 1).', F) + 1;
                width = max(10, round(p / 40));
                runCall = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=width, ...
                    Components=1:A, FoldIDs=folds, Refit=false, NJobs=1);
                scope = patworks.internal.fastPLS1("off");
                [exact, exactSeconds] = timed(runCall);
                clear scope
                forced = tuning("FoldGramAdvantage", 0);
                [viaGram, gramSeconds] = timed(runCall);
                clear forced
                never = tuning("FoldGramAdvantage", Inf);
                always = tuning("FoldFitOverhead", 0);
                [viaRows, rowSeconds] = timed(runCall);
                clear never always
                widths = min(width, p - (0:width:p - 1));
                trainCounts = arrayfun(@(f) nnz(folds ~= f), 1:F);
                [~, cost] = patworks.regression.internal.foldGramWorthwhile( ...
                    trainCounts, p, widths, A, 2 * n, F);
                fprintf(['FASTPLS1-PROBE intervals study=%s n=%d p=%d width=%d A=%d folds=%d ' ...
                    'exact=%.4fs gram=%.4fs rows=%.4fs exactOverGram=%.2f exactOverRows=%.2f ' ...
                    'modelRatio=%.2f\n'], name, n, p, width, A, F, exactSeconds, gramSeconds, ...
                    rowSeconds, exactSeconds / gramSeconds, exactSeconds / rowSeconds, ...
                    cost.Rows / cost.Gram);
                reference = exact.Results.SelectionScore;
                tolerance = 1e-8 * max(abs(reference), [], 'omitnan');
                testCase.verifyEqual(viaGram.Results.SelectionScore, reference, AbsTol=tolerance);
                testCase.verifyEqual(viaRows.Results.SelectionScore, reference, AbsTol=tolerance);
            end
        end

        function carsRoutes(testCase)
            tuning = @patworks.regression.internal.fastPLS1Tuning;
            previous = warning('off', 'patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(previous));
            for name = ["beer", "corn", "tablets"]
                [X, y] = study(name);
                [n, p] = size(X);
                A = 8;
                selector = patworks.featureSelection.CARSSelector(NumIterations=30, NumComponents=A);
                runCall = @() fit(selector, X, y);
                scope = patworks.internal.fastPLS1("off");
                [exact, exactSeconds] = timed(runCall);
                clear scope
                forced = tuning("FoldGramAdvantage", 0);
                [viaGram, gramSeconds] = timed(runCall);
                clear forced
                widths = exact.Path.NumSelected;
                trainCounts = arrayfun(@(f) nnz(mod((0:n - 1), 5) + 1 ~= f), 1:5);
                [~, cost] = patworks.regression.internal.foldGramWorthwhile( ...
                    trainCounts, p, widths, A, 3 * n, 10);
                fprintf(['FASTPLS1-PROBE cars study=%s n=%d p=%d A=%d folds=5 rounds=%d ' ...
                    'exact=%.4fs gram=%.4fs exactOverGram=%.2f modelRatio=%.2f\n'], ...
                    name, n, p, A, height(exact.Path), exactSeconds, gramSeconds, ...
                    exactSeconds / gramSeconds, cost.Rows / cost.Gram);
                reference = exact.Path.RMSECV;
                testCase.verifyEqual(viaGram.Path.RMSECV, reference, ...
                    AbsTol=1e-8 * max(abs(reference), [], 'omitnan'));
                testCase.verifyEqual(viaGram.SupportMask, exact.SupportMask);
            end
        end
    end
end

function [result, seconds] = timed(runCall)
    % Second of two runs (the first one warms the code up).
    runCall();
    started = tic;
    result = runCall();
    seconds = toc(started);
end

function seconds = medianSeconds(runCall, repeats)
    samples = zeros(1, repeats);
    for index = 1:repeats
        started = tic;
        runCall();
        samples(index) = toc(started);
    end
    seconds = median(samples);
end

function [X, y] = study(name)
    d = patworks.datasets.load(name);
    switch name
        case "corn"
            part = d.where("Instrument", "m5");
            X = part.X;
            y = part.Y(:, 1);
        otherwise
            cal = d.role("calibration");
            X = cal.X;
            y = cal.Y(:, 1);
    end
end

function restoreSwitch(state)
    patworks.internal.fastPLS1(state);
end

function restoreTuning(names, saved)
    for index = 1:numel(names)
        patworks.regression.internal.fastPLS1Tuning(names(index), saved(index));
    end
end
