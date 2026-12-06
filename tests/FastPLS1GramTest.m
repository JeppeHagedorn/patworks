classdef FastPLS1GramTest < matlab.unittest.TestCase
    %FastPLS1GramTest - Engine B extras: per-fold loop and the linear-filter Gram transform
    %   The per-fold loop of FoldGram must reproduce its batched (pagemtimes)
    %   solve to round-off. The matrix D of a stateless linear row-wise filter
    %   (linearFilterMatrix) must reproduce the filter, and the fold Gram
    %   matrices D'*Gt*D (FoldGram.applyLinearFilter) the Gram matrices of
    %   the filtered rows, for every padding mode and derivative order; the
    %   cancellation guard must reject the transform where it loses digits.
    %   intervalFoldGrams must take the transform only where its cost model
    %   and the guard allow. The Gram route's accuracy estimate (eps times
    %   the condition number of the Lanczos tridiagonal matrix) must flag
    %   collinear problems, and the cost model that gates engine B for the
    %   interval searches and CARS must follow its formula.
    %   Design: docs/design/FAST_PLS1_RESAMPLING.md, 10.

    properties (TestParameter)
        shape = struct('tall', [60 25], 'wide', [30 90])
        scale = struct('centred', false, 'autoscaled', true)
        padding = struct('nearest', "nearest", 'mirror', "mirror", 'constant', "constant", ...
            'wrap', "wrap", 'interp', "interp")
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            names = ["FoldLoopThreshold", "FilterGramPenalty", "FoldGramAdvantage", ...
                "FoldFitOverhead", "GramTolerance"];
            saved = arrayfun(@(name) patworks.regression.internal.fastPLS1Tuning(name), names);
            testCase.addTeardown(@() restoreTuning(names, saved));
        end
    end

    methods (Test)
        function foldLoopMatchesTheBatchedSolve(testCase, shape, scale)
            [X, ~] = syntheticData(shape(1), shape(2), 21);
            [n, p] = size(X);
            F = 4;
            [train, test] = foldRows(n, F);
            gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);
            stream = RandStream('mrg32k3a', 'Seed', 5);
            A = 4;
            for M = [1 3 7]
                % noisy responses: PRESS is a quadratic form that loses
                % digits when it is far below the response sum of squares
                Y = zeros(n, M);
                for m = 1:M
                    Y(:, m) = X(:, mod(m - 1, p) + 1) - 0.5 * X(:, mod(m + 2, p) + 1) + ...
                        0.8 * randn(stream, n, 1) + 7;
                end
                gram = gram.setResponse(Y);
                for J = {[], 3:2:min(21, p), 6:12}
                    [Bb, b0b, infoB] = gram.solve(J{1}, A, scale);
                    [pressB, pinfoB] = gram.press(J{1}, A, scale, [1 3 4]);
                    scope = patworks.regression.internal.fastPLS1Tuning("FoldLoopThreshold", 0);
                    [Bl, b0l, infoL] = gram.solve(J{1}, A, scale);
                    [pressL, pinfoL] = gram.press(J{1}, A, scale, [1 3 4]);
                    clear scope
                    testCase.verifyEqual(Bl, Bb, AbsTol=1e-10 * max(abs(Bb(:))));
                    testCase.verifyEqual(b0l, b0b, AbsTol=1e-10 * max(abs(b0b(:))));
                    testCase.verifyEqual(pressL, pressB, RelTol=1e-10);
                    testCase.verifyEqual(infoL, infoB);
                    testCase.verifyEqual(pinfoL, pinfoB);
                end
            end
        end

        function foldLoopThresholdSelectsThePath(testCase)
            % numel(J) * M above the threshold loops; both sides of the
            % threshold agree with a deflation NIPALS fit of the fold.
            [X, y] = syntheticData(40, 12, 22);
            [train, test] = foldRows(40, 4);
            gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
            gram = gram.setResponse(y);
            for threshold = [11 12]                 % 12 columns x 1 response
                scope = patworks.regression.internal.fastPLS1Tuning("FoldLoopThreshold", threshold);
                [B, b0] = gram.solve([], 3, false);
                clear scope
                for f = 1:4
                    [coef, intercept] = nipalsPLS1(X(train{f}, :), y(train{f}), 3);
                    testCase.verifyEqual(B(:, 1, f, 3), coef(:, 3), AbsTol=1e-9 * norm(coef(:, 3)));
                    testCase.verifyEqual(b0(1, f, 3), intercept(3), AbsTol=1e-8);
                end
            end
        end

        function tuningConstantsAreScopedAndValidated(testCase)
            tuning = @patworks.regression.internal.fastPLS1Tuning;
            testCase.verifyEqual(tuning("FoldLoopThreshold"), Inf);
            testCase.verifyEqual(tuning("FilterGramPenalty"), 32);
            testCase.verifyEqual(tuning("FoldGramAdvantage"), 2);
            testCase.verifyEqual(tuning("FoldFitOverhead"), 2e5);
            testCase.verifyEqual(tuning("GramTolerance"), 1e-12);
            scope = tuning("FilterGramPenalty", 0);
            testCase.verifyEqual(tuning("FilterGramPenalty"), 0);
            inner = tuning('FoldLoopThreshold', int8(40));
            testCase.verifyEqual(tuning("FoldLoopThreshold"), 40);
            clear inner
            testCase.verifyEqual(tuning("FoldLoopThreshold"), Inf);
            clear scope
            testCase.verifyEqual(tuning("FilterGramPenalty"), 32);
            tuning("FilterGramPenalty", 5);         % no output: stays set
            testCase.verifyEqual(tuning("FilterGramPenalty"), 5);
            tuning("FilterGramPenalty", 32);
            testCase.verifyError(@() tuning("Unknown"), 'patworks:regression:UnknownTuning');
            testCase.verifyError(@() tuning(["FoldLoopThreshold" "FilterGramPenalty"]), ...
                'patworks:regression:UnknownTuning');
            testCase.verifyError(@() tuning("FoldLoopThreshold", -1), 'patworks:regression:InvalidTuning');
            testCase.verifyError(@() tuning("FoldLoopThreshold", NaN), 'patworks:regression:InvalidTuning');
            testCase.verifyError(@() tuning("FoldLoopThreshold", [1 2]), 'patworks:regression:InvalidTuning');
            testCase.verifyError(@() tuning("FoldLoopThreshold", "all"), 'patworks:regression:InvalidTuning');
            testCase.verifyEqual(tuning("FoldLoopThreshold"), Inf);
        end

        function lossIsTheConditionNumberOfTheScoreNorms(testCase)
            % The Lanczos pivots are the score norms t'*t of PLS1 with unit
            % weights: Loss must equal their largest over smallest ratio
            % from a deflation NIPALS on the rows.
            [X, y] = syntheticData(60, 25, 23);
            Z = X - mean(X, 1);
            [~, info] = patworks.regression.internal.lanczosPLS1( ...
                @(V) Z.' * (Z * V), Z.' * (y - mean(y)), 5, 1, false);
            [~, ~, scoreNorms] = nipalsPLS1(X, y, 5);
            testCase.verifyEqual(info.Loss, max(scoreNorms) / min(scoreNorms), RelTol=1e-8);
            testCase.verifyFalse(info.Doubtful);
            % more components than the rank: no positive pivot left
            [~, info] = patworks.regression.internal.lanczosPLS1( ...
                @(V) [2 0; 0 0] * V, [1; 0], 2, 1, false);
            testCase.verifyEqual(info.Loss, Inf);
            testCase.verifyTrue(info.Doubtful);
        end

        function gramToleranceFlagsCollinearFolds(testCase)
            % Smooth bands with little noise: eight components on twelve
            % neighbouring variables are far beyond a condition number of
            % 1e4, two components on noisy data are not.
            stream = RandStream('mrg32k3a', 'Seed', 24);
            position = linspace(0, 1, 60);
            bands = exp(-0.5 * ((position - [0.2; 0.5; 0.8]) / 0.2).^2);
            concentrations = 1 + 0.2 * randn(stream, 50, 3);
            X = concentrations * bands + 1e-4 * randn(stream, 50, 60);
            y = concentrations(:, 1) + 0.01 * randn(stream, 50, 1);
            [train, test] = foldRows(50, 5);
            gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);
            gram = gram.setResponse(y);
            [~, ~, plain] = gram.solve(20:31, 8, false);
            [B, ~, guarded] = gram.solve(20:31, 8, false, 1e-12);
            [~, pressInfo] = gram.press(20:31, 8, false, 1:8, 1e-12);
            testCase.verifyTrue(all(guarded.Doubtful));
            testCase.verifyEqual(pressInfo.Doubtful, guarded.Doubtful);
            testCase.verifyEqual(guarded.Stable, plain.Stable);
            testCase.verifySize(B, [12 1 5 8]);
            looped = patworks.regression.internal.fastPLS1Tuning("FoldLoopThreshold", 0);
            [~, ~, loopInfo] = gram.solve(20:31, 8, false, 1e-12);
            clear looped
            testCase.verifyEqual(loopInfo.Doubtful, guarded.Doubtful);
            [Xn, yn] = filterStudy(50, 20, 25);
            noisy = patworks.regression.internal.FoldGram.fromSplits(Xn, train, test, false);
            noisy = noisy.setResponse(yn);
            [~, ~, info] = noisy.solve([], 2, false, 1e-12);
            testCase.verifyFalse(any(info.Doubtful));
        end

        function pressToleranceFlagsCancellationOfTheQuadraticForm(testCase)
            % One component on rank-one data: the Lanczos tridiagonal matrix
            % is 1-by-1 (condition number 1), so only the cancellation in
            % yy - 2 b'sh + b'Gh b can make the result doubtful. With an
            % almost exact fit PRESS / yy is about 1e-15 and no digit of the
            % quadratic form is left; with a residual of the size of y the
            % bound eps * 4 * yy / PRESS stays near 1e-14.
            score = linspace(-1, 1, 40).';
            X = score * (1:6) / 6 + 2;
            wiggle = sin(7 * (1:40).');
            [train, test] = foldRows(40, 5);
            gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);

            exactFit = gram.setResponse(3 * score + 1e-7 * wiggle);
            [~, unguarded] = exactFit.press([], 1, false, 1);
            [~, guarded] = exactFit.press([], 1, false, 1, 1e-12);
            [~, ~, coefficients] = exactFit.solve([], 1, false, 1e-12);
            testCase.verifyFalse(any(unguarded.Doubtful));
            testCase.verifyFalse(any(coefficients.Doubtful));    % b itself is accurate
            testCase.verifyTrue(all(guarded.Doubtful));

            ordinaryFit = gram.setResponse(3 * score + wiggle);
            [value, info] = ordinaryFit.press([], 1, false, 1, 1e-12);
            testCase.verifyFalse(any(info.Doubtful));
            for f = 1:5
                Xt = X(train{f}, :);
                yt = 3 * score(train{f}) + wiggle(train{f});
                model = fit(patworks.regression.PLS(NumComponents=1, Scale=false), Xt, yt);
                residual = predict(model, X(test{f}, :)) - (3 * score(test{f}) + wiggle(test{f}));
                testCase.verifyEqual(value(f), sum(residual.^2), RelTol=1e-10);
            end
            looped = patworks.regression.internal.fastPLS1Tuning("FoldLoopThreshold", 0);
            [~, loopInfo] = exactFit.press([], 1, false, 1, 1e-12);
            clear looped
            testCase.verifyTrue(all(loopInfo.Doubtful));
        end

        function costModelFollowsItsFormula(testCase)
            worthwhile = @patworks.regression.internal.foldGramWorthwhile;
            trainCounts = [72 72 72 72 72];
            widths = [20 20 10];
            % rows: 5 * sum(2e5 + 8 * A * 72 * k), Gram: (160 + 8 * 5) * 100^2 + 5 * sum(A * k^2)
            [tf, cost] = worthwhile(trainCounts, 100, widths, 4, 160, 5);
            testCase.verifyEqual(cost.Rows, 5 * (3 * 2e5 + 8 * 4 * 72 * 50));
            testCase.verifyEqual(cost.Gram, 200 * 1e4 + 5 * 4 * 900);
            testCase.verifyFalse(tf);                       % 3.58e6 against 2 * 2.02e6
            testCase.verifyFalse(cost.BatchRows);           % 2 * 4 * 72 * 16.7 < 2e5
            even = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 1);
            testCase.verifyTrue(worthwhile(trainCounts, 100, widths, 4, 160, 5));
            clear even
            never = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", Inf);
            testCase.verifyFalse(worthwhile(trainCounts, 10, widths, 4, 0, 0));
            clear never
            always = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0);
            testCase.verifyTrue(worthwhile(trainCounts, 5000, widths, 4, 1e6, 100));
            clear always
            % the components are capped by the width and by the training rows
            [~, cost] = worthwhile([3 3], 10, 8, 6, 0, 0);
            testCase.verifyEqual(cost.Gram, 2 * 2 * 64);
            cheap = patworks.regression.internal.fastPLS1Tuning("FoldFitOverhead", 100);
            [~, cost] = worthwhile(trainCounts, 100, widths, 4, 160, 5);
            clear cheap
            testCase.verifyTrue(cost.BatchRows);
        end

        function intervalGramsAreBuiltOnlyWhenWorthwhile(testCase)
            [X, y] = filterStudy(80, 40, 45);
            fetch = @patworks.modelSelection.internal.intervalFoldGrams;
            [cache, splits] = intervalCache(X, y, ["none", "smooth"], 4);
            narrow = struct('Widths', [10 10 10 10], 'MaxComponents', 3);
            % Flops only (no fixed cost per fold fit), so that the outcome
            % is the arithmetic of the model: four windows of ten variables
            % cost 16 * 14400 flops on the rows, the matrices 312000.
            flopsOnly = patworks.regression.internal.fastPLS1Tuning("FoldFitOverhead", 0); %#ok<NASGU>
            [grams, report] = fetch(X, y, splits, [], [], narrow);
            testCase.verifyEmpty(grams{1});
            testCase.verifyEqual(report.Method, "not-worthwhile");
            [grams, report] = fetch(X, y, splits, cache, [], narrow);
            testCase.verifyTrue(all(cellfun(@isempty, grams)));
            testCase.verifyEqual([report.Method], ["not-worthwhile", "not-worthwhile"]);
            % many overlapping candidates earn the matrices back
            many = struct('Widths', repmat(20, 1, 400), 'MaxComponents', 5);
            [grams, report] = fetch(X, y, splits, [], [], many);
            testCase.verifyNotEmpty(grams{1});
            testCase.verifyEqual(report.Method, "downdate");
            % forced, as before the gate
            forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0);
            [grams, report] = fetch(X, y, splits, cache, [], narrow);
            clear forced
            testCase.verifyFalse(any(cellfun(@isempty, grams)));
            testCase.verifyTrue(all([report.Method] ~= "not-worthwhile"));
        end

        function filterMatrixReproducesSavitzkyGolay(testCase, padding)
            X = noisySpectra(30, 40, 31);
            for setting = {[5 2 0], [7 2 1], [9 3 2], [6 2 1], [11 4 3]}
                step = patworks.preprocessing.SavGol(Window=setting{1}(1), ...
                    PolyOrder=setting{1}(2), Derivative=setting{1}(3), PaddingMode=padding);
                D = patworks.preprocessing.internal.linearFilterMatrix(step, 40);
                testCase.verifyTrue(issparse(D));
                testCase.verifySize(D, [40 40]);
                expected = fitTransform(step, X);
                testCase.verifyEqual(full(X * D), expected, AbsTol=1e-10 * max(abs(expected(:))));
                % banded in the interior: one window of nonzeros per column
                testCase.verifyLessThanOrEqual(nnz(D(:, 20)), setting{1}(1));
            end
        end

        function filterMatrixHasTheTextbookCoefficients(testCase)
            matrix = @patworks.preprocessing.internal.linearFilterMatrix;
            % Savitzky and Golay (1964), 5-point quadratic: smoothing
            % (-3 12 17 12 -3)/35 and first derivative (-2 -1 0 1 2)/10
            smooth = matrix(patworks.preprocessing.SavGol(Window=5, PolyOrder=2), 12);
            testCase.verifyEqual(full(smooth(4:8, 6)), [-3; 12; 17; 12; -3] / 35, AbsTol=1e-12);
            testCase.verifyEqual(nnz(smooth(:, 6)), 5);
            testCase.verifyEqual(full(smooth(1, 1)), 26 / 35, AbsTol=1e-12);      % ends repeated
            zeroPadded = matrix(patworks.preprocessing.SavGol(Window=5, PolyOrder=2, ...
                PaddingMode="constant"), 12);
            testCase.verifyEqual(full(zeroPadded(1:3, 1)), [17; 12; -3] / 35, AbsTol=1e-12);
            slope = matrix(patworks.preprocessing.SavGol(Window=5, PolyOrder=2, Derivative=1), 12);
            testCase.verifyEqual(full(slope(4:8, 6)), [-2; -1; 0; 1; 2] / 10, AbsTol=1e-12);
            ramp = 3 * (1:12) + 5;
            interior = full(ramp * slope);
            testCase.verifyEqual(interior(3:10), 3 * ones(1, 8), AbsTol=1e-10);
            testCase.verifyEqual(matrix([], 7), speye(7));
        end

        function filterMatrixOfTheOtherLinearFilters(testCase)
            matrix = @patworks.preprocessing.internal.linearFilterMatrix;
            X = noisySpectra(25, 40, 32);
            steps = {patworks.preprocessing.MeanFilter(Window=5), ...
                patworks.preprocessing.MeanFilter(Window=4, PaddingMode="reflect"), ...
                patworks.preprocessing.ModifiedSincFilter(), ...
                patworks.preprocessing.ModifiedSincFilter(Window=9, N=4, PaddingMode="wrap"), ...
                patworks.preprocessing.NorrisWilliamsDerivative(), ...
                patworks.preprocessing.NorrisWilliamsDerivative(Window=3, GapSize=5, Derivative=2, ...
                PaddingMode="mirror"), ...
                patworks.Pipeline({patworks.preprocessing.SavGol(Window=7, PolyOrder=2), ...
                patworks.preprocessing.NorrisWilliamsDerivative()})};
            for index = 1:numel(steps)
                D = matrix(steps{index}, 40);
                testCase.verifyTrue(issparse(D));
                expected = fitTransform(steps{index}, X);
                testCase.verifyEqual(full(X * D), expected, AbsTol=1e-10 * max(abs(expected(:))));
            end
            mean3 = matrix(patworks.preprocessing.MeanFilter(Window=3), 9);
            testCase.verifyEqual(full(mean3(4:6, 5)), [1; 1; 1] / 3, AbsTol=1e-14);
        end

        function filterMatrixIsEmptyForEverythingElse(testCase)
            matrix = @patworks.preprocessing.internal.linearFilterMatrix;
            testCase.verifyEmpty(matrix(patworks.preprocessing.SNV(), 20));
            testCase.verifyEmpty(matrix(patworks.preprocessing.MSC(), 20));
            testCase.verifyEmpty(matrix(patworks.preprocessing.SavGol(Window=5, PolyOrder=2, Dimension=1), 20));
            testCase.verifyEmpty(matrix(patworks.preprocessing.ModifiedSincFilter(Window=9, Dimension=1), 20));
            % derivative above the polynomial order: all zeros
            testCase.verifyEmpty(matrix(patworks.preprocessing.SavGol(Window=5, PolyOrder=1, Derivative=2), 20));
            % the step rejects a window longer than the spectrum
            testCase.verifyEmpty(matrix(patworks.preprocessing.SavGol(Window=15, PolyOrder=2, ...
                Derivative=1, PaddingMode="interp"), 10));
            testCase.verifyEmpty(matrix(patworks.Pipeline({patworks.preprocessing.SavGol(Window=5, PolyOrder=2), ...
                patworks.preprocessing.SNV()}), 20));
            testCase.verifyEmpty(matrix(struct('Window', 5), 20));
            testCase.verifyEmpty(matrix(5, 20));
        end

        function gramTransformMatchesTheFilteredRows(testCase, padding)
            [X, y] = filterStudy(80, 40, 33);
            [train, test] = foldRows(80, 4);
            base = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
            trainY = cellfun(@(rows) y(rows), train, UniformOutput=false);
            testY = cellfun(@(rows) y(rows), test, UniformOutput=false);
            for setting = {[5 2 0], [7 2 1], [9 3 2], [6 2 1]}
                step = patworks.preprocessing.SavGol(Window=setting{1}(1), ...
                    PolyOrder=setting{1}(2), Derivative=setting{1}(3), PaddingMode=padding);
                D = patworks.preprocessing.internal.linearFilterMatrix(step, 40);
                Xf = fitTransform(step, X);
                trainX = cellfun(@(rows) Xf(rows, :), train, UniformOutput=false);
                testX = cellfun(@(rows) Xf(rows, :), test, UniformOutput=false);
                reference = patworks.regression.internal.FoldGram.fromFolds( ...
                    trainX, testX, trainY, testY, false);
                % means, SDs and X'y from the rows; the transform measured
                [fromRows, check] = base.applyLinearFilter(D, trainX, trainY, Inf);
                testCase.verifyTrue(check.Accepted);
                testCase.verifyEqual(check.Fold, 0);
                % A mirrored odd derivative with an odd window is zero up to
                % round-off in the first and the last column; the measured
                % error there depends on whether that round-off is below eps.
                cancelsAtTheEnds = padding == "mirror" && mod(setting{1}(1), 2) == 1 && ...
                    mod(setting{1}(3), 2) == 1;
                if ~cancelsAtTheEnds
                    testCase.verifyLessThan(check.Error, 1e-10);
                end
                largest = max(abs(reference.Gt(:)));
                testCase.verifyEqual(fromRows.Gt, reference.Gt, AbsTol=1e-10 * largest);
                testCase.verifyEqual(fromRows.St, reference.St, AbsTol=1e-12 * max(abs(reference.St(:))));
                testCase.verifyEqual(fromRows.XMean, reference.XMean, AbsTol=1e-12);
                testCase.verifyEqual(fromRows.XStd, reference.XStd, RelTol=1e-12);
                testCase.verifyEqual(fromRows.YStd, reference.YStd, RelTol=1e-12);
                testCase.verifyEqual(fromRows.NumFeatures, 40);
                % everything from the algebra: D'*Gt*D, D'*St, mean*D
                algebraic = base.setResponse(y).applyLinearFilter(D);
                testCase.verifyEqual(algebraic.Gt, reference.Gt, AbsTol=1e-10 * largest);
                testCase.verifyEqual(algebraic.St, reference.St, AbsTol=1e-10 * max(abs(reference.St(:))));
                testCase.verifyEqual(algebraic.XMean, reference.XMean, ...
                    AbsTol=1e-10 * max(abs(reference.XMean(:))));
                informative = reference.XStd > 1e-8 & reference.XStd ~= 1;
                testCase.verifyGreaterThanOrEqual(nnz(informative), 38 * 4);
                testCase.verifyEqual(algebraic.XStd(informative), reference.XStd(informative), RelTol=1e-8);
                testCase.verifyEqual(algebraic.YMean, reference.YMean, AbsTol=1e-12);
                for autoscale = [false true]
                    [Br, b0r] = reference.solve(5:30, 3, autoscale);
                    [B1, b01] = fromRows.solve(5:30, 3, autoscale);
                    [B2, b02] = algebraic.solve(5:30, 3, autoscale);
                    testCase.verifyEqual(B1, Br, AbsTol=1e-8 * max(abs(Br(:))));
                    testCase.verifyEqual(B2, Br, AbsTol=1e-8 * max(abs(Br(:))));
                    testCase.verifyEqual(b01, b0r, AbsTol=1e-8 * max(abs(b0r(:))));
                    testCase.verifyEqual(b02, b0r, AbsTol=1e-8 * max(abs(b0r(:))));
                end
            end
        end

        function gramTransformOfTheHeldOutTerms(testCase)
            [X, y] = filterStudy(80, 40, 34);
            [train, test] = foldRows(80, 5);
            step = patworks.preprocessing.SavGol(Window=7, PolyOrder=2);
            D = patworks.preprocessing.internal.linearFilterMatrix(step, 40);
            Xf = fitTransform(step, X);
            trainX = cellfun(@(rows) Xf(rows, :), train, UniformOutput=false);
            testX = cellfun(@(rows) Xf(rows, :), test, UniformOutput=false);
            trainY = cellfun(@(rows) y(rows), train, UniformOutput=false);
            testY = cellfun(@(rows) y(rows), test, UniformOutput=false);
            reference = patworks.regression.internal.FoldGram.fromFolds(trainX, testX, trainY, testY, true);
            base = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);
            base = base.setResponse(y);
            algebraic = base.applyLinearFilter(D);
            [fromRows, check] = base.applyLinearFilter(D, trainX, trainY, 1e-13);
            testCase.verifyTrue(check.Accepted);
            expected = reference.press(1:2:39, 4, false);
            testCase.verifyEqual(algebraic.press(1:2:39, 4, false), expected, RelTol=1e-8);
            testCase.verifyEqual(fromRows.press(1:2:39, 4, false), expected, RelTol=1e-8);
            testCase.verifyEqual(algebraic.press([], 3, true, 3), reference.press([], 3, true, 3), RelTol=1e-8);
        end

        function identityFilterKeepsTheDowndatedMatrices(testCase)
            [X, y] = filterStudy(60, 20, 35);
            [train, test] = foldRows(60, 4);
            base = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
            trainX = cellfun(@(rows) X(rows, :), train, UniformOutput=false);
            trainY = cellfun(@(rows) y(rows), train, UniformOutput=false);
            [gram, check] = base.applyLinearFilter(speye(20), trainX, trainY, 1e-13);
            testCase.verifyTrue(check.Accepted);
            testCase.verifyLessThanOrEqual(check.Error, 1e-13);
            testCase.verifyEqual(gram.Gt, base.Gt);
            direct = patworks.regression.internal.FoldGram.fromFolds(trainX, ...
                cellfun(@(rows) X(rows, :), test, UniformOutput=false), trainY, ...
                cellfun(@(rows) y(rows), test, UniformOutput=false), false);
            testCase.verifyEqual(gram.St, direct.St);
            testCase.verifyEqual(gram.XStd, direct.XStd);
            % a constant response has X'y = 0: only the diagonal is compared
            flatY = cellfun(@(rows) ones(numel(rows), 1), train, UniformOutput=false);
            [~, check] = base.applyLinearFilter(speye(20), trainX, flatY, 1e-13);
            testCase.verifyTrue(check.Accepted);
        end

        function cancellationRejectsTheTransform(testCase)
            % A baseline 1e7 times larger than what the second derivative
            % keeps: D'*Gt*D is round-off of the unfiltered Gram matrix.
            [X, y] = filterStudy(80, 40, 36);
            stream = RandStream('mrg32k3a', 'Seed', 37);
            position = linspace(0, 1, 40);
            X = X - 2 + 1e4 * randn(stream, 80, 1) + 1e4 * randn(stream, 80, 1) .* position;
            [train, test] = foldRows(80, 4);
            base = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
            trainY = cellfun(@(rows) y(rows), train, UniformOutput=false);
            derivative = patworks.preprocessing.SavGol(Window=9, PolyOrder=2, Derivative=2);
            D = patworks.preprocessing.internal.linearFilterMatrix(derivative, 40);
            Xf = fitTransform(derivative, X);
            trainX = cellfun(@(rows) Xf(rows, :), train, UniformOutput=false);
            [gram, check] = base.applyLinearFilter(D, trainX, trainY, 1e-13);
            testCase.verifyEmpty(gram);
            testCase.verifyFalse(check.Accepted);
            testCase.verifyEqual(check.Fold, 1);
            testCase.verifyGreaterThan(check.Error, 1e-10);
            % smoothing the same data keeps the variance: accepted
            smoother = patworks.preprocessing.SavGol(Window=5, PolyOrder=2);
            Xs = fitTransform(smoother, X);
            [gram, check] = base.applyLinearFilter( ...
                patworks.preprocessing.internal.linearFilterMatrix(smoother, 40), ...
                cellfun(@(rows) Xs(rows, :), train, UniformOutput=false), trainY, 1e-13);
            testCase.verifyTrue(check.Accepted);
            testCase.verifyNotEmpty(gram);
        end

        function foldsWithoutVarianceRejectTheTransform(testCase)
            [X, y] = filterStudy(20, 8, 38);
            train = {1, (2:20).'};                      % one training row: no variance
            test = {(2:20).', 1};
            base = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
            trainX = cellfun(@(rows) X(rows, :), train, UniformOutput=false);
            trainY = cellfun(@(rows) y(rows), train, UniformOutput=false);
            [gram, check] = base.applyLinearFilter(speye(8), trainX, trainY, 1e-13);
            testCase.verifyEmpty(gram);
            testCase.verifyFalse(check.Accepted);
            testCase.verifyEqual(check.Error, Inf);
            algebraic = base.setResponse(y).applyLinearFilter(speye(8));
            testCase.verifyEqual(algebraic.XStd(:, 1), ones(8, 1));
            testCase.verifyEqual(algebraic.XStd(:, 2), std(X(2:20, :), 0, 1).', RelTol=1e-10);
        end

        function intervalGramsTakeTheTransformWhereItIsExact(testCase)
            [X, y] = filterStudy(80, 40, 39);
            kinds = ["none", "smooth", "mean", "snv", "pipeline"];
            [cache, splits] = intervalCache(X, y, kinds, 4);
            forced = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", 0);
            [grams, report] = patworks.modelSelection.internal.intervalFoldGrams(X, y, splits, cache);
            clear forced
            never = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", Inf);
            [direct, directReport] = patworks.modelSelection.internal.intervalFoldGrams(X, y, splits, cache);
            clear never
            testCase.verifyEqual([report.Method], ...
                ["filter-transform", "filter-transform", "filter-transform", "direct", "filter-transform"]);
            testCase.verifyEqual([directReport.Method], repmat("direct", 1, 5));
            testCase.verifyTrue(all(isnan([directReport.Error])));
            testCase.verifyTrue(isnan(report(4).Error));
            testCase.verifyLessThanOrEqual(max([report([1 2 3 5]).Error]), 1e-13);
            for s = 1:5
                largest = max(abs(direct{s}.Gt(:)));
                testCase.verifyEqual(grams{s}.Gt, direct{s}.Gt, AbsTol=1e-10 * largest);
                testCase.verifyEqual(grams{s}.St, direct{s}.St, AbsTol=1e-12 * max(abs(direct{s}.St(:))));
                for autoscale = [false true]
                    [expected, expected0] = direct{s}.solve(11:30, 4, autoscale);
                    [actual, actual0] = grams{s}.solve(11:30, 4, autoscale);
                    testCase.verifyEqual(actual, expected, AbsTol=1e-8 * max(abs(expected(:))));
                    testCase.verifyEqual(actual0, expected0, AbsTol=1e-8 * max(abs(expected0(:))));
                end
            end
        end

        function intervalGramsFollowTheCostModel(testCase)
            [X, y] = filterStudy(80, 40, 40);
            kinds = ["none", "smooth"];
            fetch = @patworks.modelSelection.internal.intervalFoldGrams;
            % default penalty, 4 folds: the identity is free and saves two of
            % three passes; a banded filter at p = 40 is costed as dense
            % (2*F*p^3 flops), more than accumulating 60 rows per fold
            [cache, splits] = intervalCache(X, y, kinds, 4);
            [~, report] = fetch(X, y, splits, cache);
            testCase.verifyEqual([report.Method], ["filter-transform", "direct"]);
            % three folds: the set-up (two passes) saves nothing
            [cache3, splits3] = intervalCache(X, y, kinds, 3);
            [~, report] = fetch(X, y, splits3, cache3);
            testCase.verifyEqual([report.Method], ["direct", "direct"]);
            % sparse products costed at par with BLAS: the banded filter pays
            par = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", 1);
            [~, report] = fetch(X, y, splits, cache);
            clear par
            testCase.verifyEqual([report.Method], ["filter-transform", "filter-transform"]);
            % many rows, few columns: two dense products beat the accumulation
            [Xt, yt] = filterStudy(200, 12, 41);
            [cacheT, splitsT] = intervalCache(Xt, yt, kinds, 4);
            [grams, report] = fetch(Xt, yt, splitsT, cacheT);
            testCase.verifyEqual([report.Method], ["filter-transform", "filter-transform"]);
            never = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", Inf);
            direct = fetch(Xt, yt, splitsT, cacheT);
            clear never
            testCase.verifyEqual(grams{2}.Gt, direct{2}.Gt, AbsTol=1e-10 * max(abs(direct{2}.Gt(:))));
        end

        function intervalGramsFallBackWhenTheTransformLosesDigits(testCase)
            [X, y] = filterStudy(80, 40, 42);
            stream = RandStream('mrg32k3a', 'Seed', 43);
            X = X - 2 + 1e4 * randn(stream, 80, 1) + 1e4 * randn(stream, 80, 1) .* linspace(0, 1, 40);
            [cache, splits] = intervalCache(X, y, ["smooth", "derivative"], 4);
            forced = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", 0);
            [grams, report] = patworks.modelSelection.internal.intervalFoldGrams(X, y, splits, cache);
            clear forced
            testCase.verifyEqual([report.Method], ["filter-transform", "direct"]);
            testCase.verifyGreaterThan(report(2).Error, 1e-13);
            never = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", Inf);
            direct = patworks.modelSelection.internal.intervalFoldGrams(X, y, splits, cache);
            clear never
            testCase.verifyEqual(grams{2}.Gt, direct{2}.Gt);      % the same accumulation
        end

        function intervalGramsBudgetFailuresAndOtherSplits(testCase)
            [X, y] = filterStudy(80, 40, 44);
            fetch = @patworks.modelSelection.internal.intervalFoldGrams;
            forced = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", 0);
            [cache, splits] = intervalCache(X, y, ["none", "smooth"], 4);
            need = patworks.regression.internal.FoldGram.bytes(40, 4, false);
            [grams, report] = fetch(X, y, splits, cache, 1);
            testCase.verifyTrue(all(cellfun(@isempty, grams)));
            testCase.verifyEqual([report.Method], ["", ""]);
            % room for the two settings but not for the shared unfiltered matrices
            [grams, report] = fetch(X, y, splits, cache, 2 * need);
            testCase.verifyFalse(any(cellfun(@isempty, grams)));
            testCase.verifyEqual([report.Method], ["direct", "direct"]);
            % a setting whose preprocessing failed has no matrices
            [failed, splits] = intervalCache(X, y, ["smooth", "broken"], 4);
            [grams, report] = fetch(X, y, splits, failed);
            testCase.verifyEqual([report.Method], ["filter-transform", ""]);
            testCase.verifyEmpty(grams{2});
            % folds that are not complements: the unfiltered matrices are
            % accumulated per fold, the transform still applies
            partial = struct('TrainIndices', {(1:40).', (21:70).'}, 'TestIndices', {(41:50).', (1:10).'});
            partialCache = intervalCache(X, y, ["none", "smooth"], partial);
            [grams, report] = fetch(X, y, partial, partialCache);
            testCase.verifyEqual([report.Method], ["filter-transform", "filter-transform"]);
            clear forced
            never = patworks.regression.internal.fastPLS1Tuning("FilterGramPenalty", Inf);
            direct = fetch(X, y, partial, partialCache);
            clear never
            for s = 1:2
                testCase.verifyEqual(grams{s}.Gt, direct{s}.Gt, AbsTol=1e-10 * max(abs(direct{s}.Gt(:))));
            end
            % without a cache: one set of downdated matrices, as before
            [grams, report] = fetch(X, y, splits, []);
            testCase.verifyEqual(report.Method, "downdate");
            testCase.verifyNumElements(grams, 1);
            [grams, report] = fetch(X, y, splits, [], 1);
            testCase.verifyEmpty(grams{1});
            testCase.verifyEqual(report.Method, "");
        end
    end
end

function [train, test] = foldRows(n, F)
    folds = mod((0:n - 1).', F) + 1;
    train = arrayfun(@(f) find(folds ~= f), 1:F, UniformOutput=false);
    test = arrayfun(@(f) find(folds == f), 1:F, UniformOutput=false);
end

function [X, y] = syntheticData(n, p, seed)
    stream = RandStream('mrg32k3a', 'Seed', seed);
    scores = randn(stream, n, 6);
    loadings = randn(stream, 6, p);
    X = scores * loadings + 0.05 * randn(stream, n, p) + 3;
    X(:, 2) = 10 * X(:, 2);                     % unequal variances for Scale=true
    y = scores * [1; -0.5; 0.25; 0.3; 0; 0.1] + 0.05 * randn(stream, n, 1) + 7;
end

function X = noisySpectra(n, p, seed)
    X = filterStudy(n, p, seed);
end

function [X, y] = filterStudy(n, p, seed)
    % Mostly noise with a small smooth part, so that no filter removes most
    % of the variance (a filter that does loses digits in D'*G*D).
    stream = RandStream('mrg32k3a', 'Seed', seed);
    position = linspace(0, 1, p);
    bands = [exp(-0.5 * ((position - 0.3) / 0.1).^2); exp(-0.5 * ((position - 0.7) / 0.1).^2)];
    concentrations = randn(stream, n, 2);
    X = 0.3 * concentrations * bands + randn(stream, n, p) + 2;
    y = concentrations(:, 1) + X(:, min(6, p)) + 0.5 * randn(stream, n, 1);
end

function [cache, splits] = intervalCache(X, y, kinds, folds)
    % The (setting, fold) cache of the interval searches for the recipes
    % KINDS; FOLDS is a fold count or a splits struct array.
    n = size(X, 1);
    if isstruct(folds)
        splits = folds;
    else
        splits = patworks.modelSelection.internal.resolveSplits([], mod((0:n - 1).', folds) + 1, n);
    end
    options = struct('Metadata', struct(), 'SampleMetadata', struct(), ...
        'ErrorAction', "record", 'Seed', 2300);
    candidates = struct('Kind', num2cell(kinds));
    cache = patworks.modelSelection.internal.precomputeIntervalFolds( ...
        X, y, splits, candidates, @filterRecipe, size(X, 2), [], options);
end

function step = filterRecipe(settings)
    switch settings.Kind
        case "smooth"
            step = patworks.preprocessing.SavGol(Window=5, PolyOrder=2);
        case "mean"
            step = patworks.preprocessing.MeanFilter(Window=3);
        case "pipeline"
            step = patworks.Pipeline({patworks.preprocessing.MeanFilter(Window=3), ...
                patworks.preprocessing.SavGol(Window=7, PolyOrder=3, PaddingMode="mirror")});
        case "derivative"
            step = patworks.preprocessing.SavGol(Window=9, PolyOrder=2, Derivative=2);
        case "snv"
            step = patworks.preprocessing.SNV();
        case "broken"
            error('FastPLS1GramTest:BrokenRecipe', 'This recipe cannot be built.');
        otherwise
            step = [];
    end
end

function [B, b0, scoreNorms] = nipalsPLS1(X, y, A)
    % Textbook deflation NIPALS PLS1 on centred data (independent reference).
    xm = mean(X, 1);
    ym = mean(y);
    E = X - xm;
    f = y - ym;
    p = size(X, 2);
    W = zeros(p, A);
    P = zeros(p, A);
    q = zeros(A, 1);
    B = zeros(p, A);
    b0 = zeros(1, A);
    scoreNorms = zeros(1, A);
    for a = 1:A
        w = E.' * f;
        w = w / norm(w);
        t = E * w;
        tt = t.' * t;
        scoreNorms(a) = tt;
        loading = E.' * t / tt;
        q(a) = f.' * t / tt;
        E = E - t * loading.';
        f = f - t * q(a);
        W(:, a) = w;
        P(:, a) = loading;
        rotations = W(:, 1:a) / (P(:, 1:a).' * W(:, 1:a));
        B(:, a) = rotations * q(1:a);
        b0(a) = ym - xm * B(:, a);
    end
end

function restoreTuning(names, saved)
    for index = 1:numel(names)
        patworks.regression.internal.fastPLS1Tuning(names(index), saved(index));
    end
end
