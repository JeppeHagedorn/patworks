classdef FastPLS1EngineTest < matlab.unittest.TestCase
    %FastPLS1EngineTest - Batched PLS1 engines against fitIKPLS and a deflation NIPALS
    %   Engine A (resamplePLS1), engine B (FoldGram) and their shared batched
    %   Lanczos solver (lanczosPLS1) must reproduce the regression vectors,
    %   intercepts, predictions, PRESS, weights, loadings, VIP and the
    %   MaxStableComponents of independent fits on the resampled rows, for
    %   n > p and p > n, Scale=false and true, bootstrap counts, 0/1 folds and
    %   leave-one-out. Design: docs/design/FAST_PLS1_RESAMPLING.md.

    properties (TestParameter)
        shape = struct('tall', [60 25], 'wide', [30 90])
        scale = struct('centred', false, 'autoscaled', true)
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function bootstrapCountsMatchIKPLSOnReplicatedRows(testCase, shape, scale)
            [X, y] = syntheticData(shape(1), shape(2), 11);
            n = size(X, 1);
            stream = RandStream('mrg32k3a', 'Seed', 3);
            R = 12;
            Wt = zeros(n, R);
            for r = 1:R
                Wt(:, r) = accumarray(randi(stream, n, n, 1), 1, [n, 1]);
            end
            A = 6;
            out = patworks.regression.internal.resamplePLS1(X, y, A, Wt, ...
                struct('Scale', scale, 'PredictRows', true, 'QueryX', X(1:5, :) + 0.1, ...
                'ChunkSize', 5));
            for r = 1:R
                rows = repelem((1:n).', Wt(:, r));
                state = patworks.regression.internal.fitIKPLS(X(rows, :), y(rows), A, scale, 1, "double", false);
                testCase.verifyFalse(out.Doubtful(r));
                testCase.verifyEqual(out.Stable(r), state.MaxStableComponents);
                for a = 1:A
                    [coef, b0] = ikplsCoefficients(state, a, scale);
                    testCase.verifyEqual(out.Coef(:, r, a), coef, AbsTol=1e-9 * norm(coef));
                    testCase.verifyEqual(out.Intercept(r, a), b0, AbsTol=1e-8 * (1 + abs(b0)));
                    testCase.verifyEqual(out.Pred(:, r, a), X * coef + b0, ...
                        AbsTol=1e-9 * max(abs(y)));
                    testCase.verifyEqual(out.QueryPred(:, r, a), (X(1:5, :) + 0.1) * coef + b0, ...
                        AbsTol=1e-9 * max(abs(y)));
                end
            end
        end

        function foldsAndLeaveOneOutMatchDeflationNIPALS(testCase, shape, scale)
            [X, y] = syntheticData(shape(1), shape(2), 12);
            n = size(X, 1);
            folds = mod((0:n - 1).', 5) + 1;
            Wt = [double(folds ~= 1:5), ones(n) - eye(n)];   % 5 folds, then LOO
            A = 5;
            out = patworks.regression.internal.resamplePLS1(X, y, A, Wt, ...
                struct('Scale', scale, 'Components', [2 5], 'ChunkSize', 17));
            for r = [1:5, 5 + (1:7:n)]
                rows = Wt(:, r) > 0;
                [B, b0] = nipalsPLS1(X(rows, :), y(rows), A, scale);
                testCase.verifyEqual(out.Coef(:, r, 1), B(:, 2), AbsTol=1e-9 * norm(B(:, 2)));
                testCase.verifyEqual(out.Coef(:, r, 2), B(:, 5), AbsTol=1e-9 * norm(B(:, 5)));
                testCase.verifyEqual(out.Intercept(r, :), b0([2 5]), AbsTol=1e-8 * (1 + max(abs(b0))));
            end
        end

        function weightsLoadingsAndVIPMatchIKPLS(testCase, shape, scale)
            [X, y] = syntheticData(shape(1), shape(2), 13);
            n = size(X, 1);
            stream = RandStream('mrg32k3a', 'Seed', 5);
            Wt = zeros(n, 4);
            for r = 1:4
                Wt(:, r) = accumarray(randi(stream, n, n, 1), 1, [n, 1]);
            end
            A = 4;
            out = patworks.regression.internal.resamplePLS1(X, y, A, Wt, ...
                struct('Scale', scale, 'Latent', true, 'Components', A));
            for r = 1:4
                rows = repelem((1:n).', Wt(:, r));
                model = fit(patworks.regression.PLS(NumComponents=A, Scale=scale), X(rows, :), y(rows));
                testCase.verifyEqual(out.Weights(:, :, r), model.XWeights, AbsTol=1e-9);
                testCase.verifyEqual(out.Loadings(:, :, r), model.XLoadings, ...
                    AbsTol=1e-9 * max(abs(model.XLoadings), [], 'all'));
                weights = model.XWeights ./ sqrt(sum(model.XWeights.^2, 1));
                explained = sum(model.XScores.^2, 1).' .* (model.YLoadings.^2).';
                vip = sqrt(model.NumFeaturesIn * (weights.^2 * explained) ./ sum(explained, 1));
                testCase.verifyEqual(out.VIP(:, r), vip, AbsTol=1e-9 * max(vip));
            end
        end

        function columnMaskGivesExactZerosAndTheSubsetFit(testCase)
            [X, y] = syntheticData(40, 30, 14);
            n = size(X, 1);
            Wt = double((1:n).' <= 30);
            mask = true(30, 1);
            mask([3 17]) = false;
            out = patworks.regression.internal.resamplePLS1(X, y, 3, Wt, ...
                struct('Mask', mask, 'Components', 3));
            state = patworks.regression.internal.fitIKPLS(X(1:30, mask), y(1:30), 3, false, 1, "double", false);
            testCase.verifyEqual(out.Coef([3 17], 1, 1), [0; 0], AbsTol=0);
            testCase.verifyEqual(out.Coef(mask, 1, 1), state.Coef.', AbsTol=1e-10 * norm(state.Coef));
        end

        function rankDeficientDrawsAreFlaggedForTheExactPath(testCase)
            [X, y] = syntheticData(40, 60, 15);
            n = size(X, 1);
            Wt = zeros(n, 3);
            Wt(1:3, 1) = [10; 15; 15];        % three distinct rows: rank 2
            Wt(1:30, 2) = 1;                  % healthy
            Wt([4 5 6 7], 3) = [2 1 1 1];     % four distinct rows: rank 3
            A = 6;
            out = patworks.regression.internal.resamplePLS1(X, y, A, Wt, struct());
            testCase.verifyTrue(out.Doubtful(1) || out.Stable(1) < A);
            testCase.verifyTrue(out.Doubtful(3) || out.Stable(3) < A);
            testCase.verifyFalse(out.Doubtful(2));
            testCase.verifyEqual(out.Stable(2), A);
            for r = [1 3]
                rows = repelem((1:n).', Wt(:, r));
                state = patworks.regression.internal.fitIKPLS(X(rows, :), y(rows), ...
                    min(A, numel(rows)), false, 1, "double", false);
                testCase.verifyLessThan(state.MaxStableComponents, A);
                % a usable (not doubtful) resample must agree on the count
                if ~out.Doubtful(r)
                    testCase.verifyEqual(out.Stable(r), state.MaxStableComponents);
                end
            end
        end

        function foldGramSolveAndPressMatchFoldFits(testCase, shape, scale)
            [X, y] = syntheticData(shape(1), shape(2), 16);
            n = size(X, 1);
            F = 4;
            folds = mod((0:n - 1).', F) + 1;
            train = arrayfun(@(f) find(folds ~= f), 1:F, UniformOutput=false);
            test = arrayfun(@(f) find(folds == f), 1:F, UniformOutput=false);
            gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);
            gram = gram.setResponse([y, y(end:-1:1)]);
            J = 3:2:min(21, size(X, 2));
            A = 5;
            [B, b0, info] = gram.solve(J, A, scale);
            [press, pinfo] = gram.press(J, A, scale, [1 3 5]);
            testCase.verifyFalse(any(info.Doubtful, 'all'));
            testCase.verifyEqual(info.Stable, pinfo.Stable);
            responses = [y, y(end:-1:1)];
            for f = 1:F
                for m = 1:2
                    state = patworks.regression.internal.fitIKPLS( ...
                        X(train{f}, J), responses(train{f}, m), A, scale, 1, "double", false);
                    for a = 1:A
                        [coef, intercept] = ikplsCoefficients(state, a, scale);
                        testCase.verifyEqual(B(:, m, f, a), coef, AbsTol=1e-8 * norm(coef));
                        testCase.verifyEqual(b0(m, f, a), intercept, AbsTol=1e-8 * (1 + abs(intercept)));
                    end
                    for index = 1:3
                        [coef, intercept] = ikplsCoefficients(state, 2 * index - 1, scale);
                        residual = X(test{f}, J) * coef + intercept - responses(test{f}, m);
                        testCase.verifyEqual(press(f, m, index), sum(residual.^2), ...
                            RelTol=1e-8);
                    end
                end
            end
        end

        function constantAndOffsetResponsesAgreeOnStable(testCase, scale)
            % fitIKPLS stops at eps*max(||X'y||, 4*sqrt(n)*||X||_F*|mean/std|):
            % a response constant up to rounding gets 0 components. Up to
            % the first 0.21 draft the batched engines ignored that floor
            % and reported Stable = A with Doubtful = false.
            [X, base] = syntheticData(40, 15, 21);
            n = size(X, 1);
            responses = {0.1*ones(n, 1), 1e4 + 0.01*base};
            folds = mod((0:n - 1).', 4) + 1;
            train = arrayfun(@(f) find(folds ~= f), 1:4, UniformOutput=false);
            test = arrayfun(@(f) find(folds == f), 1:4, UniformOutput=false);
            Wt = double(folds ~= 1:4);
            A = 5;
            warningState = warning('off', 'patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(warningState));
            for index = 1:2
                y = responses{index};
                out = patworks.regression.internal.resamplePLS1(X, y, A, Wt, ...
                    struct('Scale', scale));
                gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
                gram = gram.setResponse(y);
                [~, ~, info] = gram.solve([], A, scale);
                for f = 1:4
                    state = patworks.regression.internal.fitIKPLS(X(train{f}, :), ...
                        y(train{f}), A, scale, 1, "double", false);
                    if index == 1
                        testCase.verifyEqual(state.MaxStableComponents, 0);
                    end
                    testCase.verifyTrue(out.Doubtful(f) || ...
                        out.Stable(f) == state.MaxStableComponents, ...
                        sprintf('resamplePLS1, response %d, fold %d', index, f));
                    testCase.verifyTrue(info.Doubtful(1, f) || ...
                        info.Stable(1, f) == state.MaxStableComponents, ...
                        sprintf('FoldGram, response %d, fold %d', index, f));
                end
            end
        end

        function foldGramFromFoldDataMatchesFromSplits(testCase)
            [X, y] = syntheticData(50, 20, 17);
            n = size(X, 1);
            folds = mod((0:n - 1).', 5) + 1;
            train = arrayfun(@(f) find(folds ~= f), 1:5, UniformOutput=false);
            test = arrayfun(@(f) find(folds == f), 1:5, UniformOutput=false);
            fromSplits = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);
            fromSplits = fromSplits.setResponse(y);
            fromFolds = patworks.regression.internal.FoldGram.fromFolds( ...
                cellfun(@(r) X(r, :), train, UniformOutput=false), ...
                cellfun(@(r) X(r, :), test, UniformOutput=false), ...
                cellfun(@(r) y(r), train, UniformOutput=false), ...
                cellfun(@(r) y(r), test, UniformOutput=false), true);
            [p1, ~] = fromSplits.press([], 6, true);
            [p2, ~] = fromFolds.press([], 6, true);
            testCase.verifyEqual(p1, p2, RelTol=1e-9);
            testCase.verifyEqual(patworks.regression.internal.FoldGram.bytes(20, 5, true), 8 * 400 * 10);
        end

        function nonComplementSplitsUseDirectGrams(testCase)
            [X, y] = syntheticData(40, 15, 18);
            train = {1:20, 11:35};
            test = {[21:25, 36:40], 1:5};
            gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);
            gram = gram.setResponse(y);
            [B, b0] = gram.solve([], 3, false);
            for f = 1:2
                [coef, intercept] = nipalsPLS1(X(train{f}, :), y(train{f}), 3, false);
                testCase.verifyEqual(B(:, 1, f, 3), coef(:, 3), AbsTol=1e-9 * norm(coef(:, 3)));
                testCase.verifyEqual(b0(1, f, 3), intercept(3), AbsTol=1e-8);
            end
        end

        function deepComponentsStayAccurateOnSpectra(testCase)
            d = patworks.datasets.load("tablets");
            cal = d.role("calibration");
            X = cal.X;
            y = cal.Y(:, 1);
            n = size(X, 1);
            A = 20;
            folds = mod((0:n - 1).', 10) + 1;
            Wt = double(folds ~= 1:10);
            out = patworks.regression.internal.resamplePLS1(X, y, A, Wt, ...
                struct('PredictRows', true, 'Components', 1:A));
            for f = [1 6]
                state = patworks.regression.internal.fitIKPLS(X(folds ~= f, :), y(folds ~= f), A, false, 1, "double", false);
                usable = ~out.Doubtful(f) && out.Stable(f) >= A;
                if ~usable
                    testCase.verifyLessThan(state.MaxStableComponents, A + 1);
                    continue
                end
                test = folds == f;
                for a = [1 10 20]
                    [coef, b0] = ikplsCoefficients(state, a, false);
                    expected = X(test, :) * coef + b0;
                    testCase.verifyEqual(out.Pred(test, f, a), expected, ...
                        AbsTol=1e-8 * max(abs(expected)));
                end
            end
        end

        function switchIsScopedAndRestored(testCase)
            before = patworks.internal.fastPLS1();
            testCase.addTeardown(@() restoreSwitch(before));
            scope = patworks.internal.fastPLS1("off");
            testCase.verifyFalse(patworks.internal.fastPLS1());
            testCase.verifyFalse(eligible(patworks.regression.PLS(NumComponents=2), ...
                randn(10, 4), randn(10, 1)));
            clear scope
            testCase.verifyEqual(patworks.internal.fastPLS1(), before);
            testCase.verifyError(@() patworks.internal.fastPLS1("maybe"), 'patworks:arguments:OnOff');
        end

        function templateGuardsAcceptOnlyPlainPLS1(testCase)
            before = patworks.internal.fastPLS1();
            testCase.addTeardown(@() restoreSwitch(before));
            patworks.internal.fastPLS1("on");
            X = randn(12, 6);
            y = randn(12, 1);
            check = @(template, response) eligible(template, X, response);
            pls = patworks.regression.PLS(NumComponents=2);
            testCase.verifyTrue(check(pls, y));
            testCase.verifyTrue(check(patworks.regression.PLS(NumComponents=2, Scale=true), y));
            snv = patworks.Pipeline({patworks.preprocessing.SNV(), pls});
            plan = patworks.regression.internal.fastPLS1Template(snv, X, y);
            testCase.verifyTrue(plan.Eligible);
            testCase.verifyNumElements(plan.Prefix, 1);
            testCase.verifyFalse(check(patworks.Pipeline({patworks.preprocessing.MSC(), pls}), y));
            testCase.verifyFalse(check(patworks.Pipeline({patworks.preprocessing.StandardScaler(), pls}), y));
            testCase.verifyFalse(check(pls, [y, y]));
            testCase.verifyFalse(check(patworks.regression.PLS(NumComponents=2, DType="single"), y));
            testCase.verifyFalse(check(patworks.regression.PLS(NumComponents=2, Algorithm=2), y));
            testCase.verifyFalse(check(patworks.regression.PLS(NumComponents=2, Algorithm="simpls"), y));
            testCase.verifyFalse(check(patworks.classification.PLSDA(NumComponents=2), y));
            testCase.verifyFalse(eligible(pls, single(X), y));
        end
    end
end

function tf = eligible(template, X, y)
    plan = patworks.regression.internal.fastPLS1Template(template, X, y);
    tf = plan.Eligible;
end

function [X, y] = syntheticData(n, p, seed)
    stream = RandStream('mrg32k3a', 'Seed', seed);
    scores = randn(stream, n, 6);
    loadings = randn(stream, 6, p);
    X = scores * loadings + 0.05 * randn(stream, n, p) + 3;
    X(:, 2) = 10 * X(:, 2);                     % unequal variances for Scale=true
    y = scores * [1; -0.5; 0.25; 0.3; 0; 0.1] + 0.05 * randn(stream, n, 1) + 7;
end

function [coef, b0] = ikplsCoefficients(state, a, scale)
    % a-component coefficients of a fitIKPLS state in original units
    scaled = reshape(state.ComponentCoefficients(a, :, 1), [], 1);
    if scale
        coef = scaled ./ state.XStd.' * state.YStd;
    else
        coef = scaled;
    end
    b0 = state.YMean - state.XMean * coef;
end

function [B, b0] = nipalsPLS1(X, y, A, scale)
    % Textbook deflation NIPALS PLS1 (independent reference).
    xm = mean(X, 1);
    ym = mean(y);
    sx = ones(1, size(X, 2));
    sy = 1;
    if scale
        sx = std(X, 0, 1);
        sx(sx <= eps) = 1;
        sy = std(y);
        if sy <= eps
            sy = 1;
        end
    end
    E = (X - xm) ./ sx;
    f = (y - ym) / sy;
    p = size(X, 2);
    W = zeros(p, A);
    P = zeros(p, A);
    q = zeros(A, 1);
    B = zeros(p, A);
    b0 = zeros(1, A);
    for a = 1:A
        w = E.' * f;
        w = w / norm(w);
        t = E * w;
        tt = t.' * t;
        loading = E.' * t / tt;
        q(a) = f.' * t / tt;
        E = E - t * loading.';
        f = f - t * q(a);
        W(:, a) = w;
        P(:, a) = loading;
        rotations = W(:, 1:a) / (P(:, 1:a).' * W(:, 1:a));
        B(:, a) = (rotations * q(1:a)) ./ sx.' * sy;
        b0(a) = ym - xm * B(:, a);
    end
end

function restoreSwitch(state)
    % Restore the batched-engine switch (called as a statement: no scope).
    patworks.internal.fastPLS1(state);
end
