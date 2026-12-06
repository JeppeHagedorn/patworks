function [report, sweeps] = benchmarkFastPLS1(options)
    %benchmarkFastPLS1 - Time the batched PLS1 engines against the exact path per call site
    %   REPORT = benchmarkFastPLS1() runs every call site wired to the batched
    %   PLS1 resampling engines (docs/PERFORMANCE.md) on the bundled studies
    %   twice, with the engines on and with patworks.internal.fastPLS1 off,
    %   timing each with timeit, and prints a table of the times, the
    %   speed-up and the largest relative difference of the main result.
    %   It is a developer tool for the owner's MATLAB; CI does not run it.
    %
    %   Options:
    %       Cases   - case names to run ("all"): mcuve, mccv, bootstrap,
    %                 bootstrapLatent, pathLOO, pathRepeated, intervals,
    %                 intervalsGated, cars, carsGated, permutation,
    %                 stability
    %       Studies - studies to use (["tablets" "beer" "corn" "glucose"])
    %       Quick   - fewer resamples and components for a smoke run (false)
    %
    %   REPORT is a table with Case, Study, Fast, Exact (seconds), Speedup
    %   and MaxRelDiff; it is also written to
    %   artifacts/benchmarkFastPLS1.csv.
    %
    %   Example:
    %       patworks.setup; addpath("tools");
    %       report = benchmarkFastPLS1(Cases=["mcuve" "permutation"], Studies="beer", Quick=true);
    %
    %   [REPORT, SWEEPS] = benchmarkFastPLS1(Sweeps=true) also times the two
    %   provisional choices inside engine B on synthetic data and returns
    %   them as tables (artifacts/benchmarkFastPLS1-loop.csv and
    %   benchmarkFastPLS1-filter.csv):
    %       SWEEPS.Loop   - batched (pagemtimes) against per-fold loop solves
    %                       for 10, 40, 150 and 400 selected columns and 1,
    %                       20 and 200 responses (10 folds, 5 components):
    %                       sets fastPLS1Tuning("FoldLoopThreshold")
    %       SWEEPS.Filter - fold Gram matrices of Savitzky-Golay filtered
    %                       spectra (2,000 and 20,000 rows, 200 columns, six
    %                       settings): direct accumulation, the transform
    %                       D'*G*D and downdating the filtered rows' Gram
    %                       matrix, with the flop-rate penalty the times
    %                       imply: sets fastPLS1Tuning("FilterGramPenalty")
    %   The cases intervals and cars run with engine B forced
    %   (fastPLS1Tuning("FoldGramAdvantage") = 0), so that they keep
    %   measuring the fold Gram route; intervalsGated and carsGated run the
    %   same calls as shipped, where the cost model decides between the
    %   Gram route, batched folds without a Gram matrix and per-fold fits.
    %
    %   See also patworks.internal.fastPLS1, timeit

    arguments
        options.Cases (1,:) string = "all"
        options.Studies (1,:) string = ["tablets" "beer" "corn" "glucose"]
        options.Quick (1,1) logical = false
        options.Sweeps (1,1) logical = false
    end
    allCases = ["mcuve" "mccv" "bootstrap" "bootstrapLatent" "pathLOO" "pathRepeated" ...
        "intervals" "intervalsGated" "cars" "carsGated" "permutation" "stability"];
    cases = options.Cases;
    if any(cases == "all")
        cases = allCases;
    end
    before = patworks.internal.fastPLS1();
    restore = onCleanup(@() restoreSwitch(before));
    warningState = warning('off', 'patworks:regression:UnstableComponents');
    restoreWarnings = onCleanup(@() warning(warningState));

    rows = {};
    for study = options.Studies
        [X, y] = studyData(study);
        n = size(X, 1);
        scale = 1;
        if options.Quick
            scale = 0.2;
        end
        R = max(10, round(200 * scale));
        A = min(10, n - 2);
        folds = mod((0:n - 1).', 10) + 1;
        for name = cases
            switch name
                case "mcuve"
                    runCall = @() fit(patworks.featureSelection.MCUVESelector(TopK=20, ...
                        NumComponents=A, NumResamples=R), X, y);
                    extract = @(r) r.CoefficientMean;
                case "mccv"
                    runCall = @() patworks.outliers.mccvOutlierMap(A, X, y, NumResamples=R, NJobs=1);
                    extract = @(r) r.MeanAbsError;
                case "bootstrap"
                    runCall = @() patworks.modelSelection.bootstrapPLS(A, X, y, NumBootstraps=max(50, R), ...
                        Quantities="reg", Jackknife="off", Method="percentile", NJobs=1);
                    extract = @(r) r.RegressionCoefficients.Lower;
                case "bootstrapLatent"
                    runCall = @() patworks.modelSelection.bootstrapPLS(A, X, y, NumBootstraps=max(50, R), ...
                        Jackknife="off", Method="percentile", NJobs=1);
                    extract = @(r) r.VIP.Lower;
                case "pathLOO"
                    splits = patworks.modelSelection.makeSplits(n, Method="loo");
                    runCall = @() patworks.modelSelection.plsPathSearch(@(~) [], struct(), 1:2 * A, ...
                        X, y, Splits=splits, Refit=false, NJobs=1);
                    extract = @(r) r.Results.SelectionScore;
                case "pathRepeated"
                    splits = patworks.modelSelection.makeSplits(n, NumFolds=10, NumRepeats=10);
                    runCall = @() patworks.modelSelection.plsPathSearch(@(~) [], struct(), 1:2 * A, ...
                        X, y, Splits=splits, Refit=false, NJobs=1);
                    extract = @(r) r.Results.SelectionScore;
                case {"intervals", "intervalsGated"}
                    width = max(10, round(size(X, 2) / 40));
                    runCall = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=width, ...
                        Components=1:A, FoldIDs=folds, Refit=false, NJobs=1);
                    extract = @(r) r.Results.SelectionScore;
                case {"cars", "carsGated"}
                    runCall = @() fit(patworks.featureSelection.CARSSelector(NumIterations=50, ...
                        NumComponents=A), X, y);
                    extract = @(r) r.Path.RMSECV;
                case "permutation"
                    workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=A, FoldIDs=folds);
                    runCall = @() patworks.modelSelection.permutationTest(workflow, X, y, ...
                        NumPermutations=max(19, R), NJobs=1);
                    extract = @(r) r.NullStatistics;
                case "stability"
                    selector = patworks.modelSelection.plsSelectionWorkflow(NumComponents=A, TopK=20);
                    runCall = @() patworks.modelSelection.selectionStability(selector, X, y, ...
                        NumResamples=R, NJobs=1);
                    extract = @(r) r.SelectionFrequency;
                otherwise
                    error('patworks:benchmark:UnknownCase', 'Unknown case "%s".', name);
            end
            patworks.internal.fastPLS1("on");
            forceGram = [];
            if any(name == ["intervals" "cars"])
                forceGram = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0);
            end
            fastResult = runCall();
            fastSeconds = timeit(runCall);
            clear forceGram
            patworks.internal.fastPLS1("off");
            exactResult = runCall();
            exactSeconds = timeit(runCall);
            a = extract(fastResult);
            b = extract(exactResult);
            difference = max(abs(a(:) - b(:)), [], 'omitnan') / max(max(abs(b(:)), [], 'omitnan'), eps);
            rows(end + 1, :) = {name, study, fastSeconds, exactSeconds, ...
                exactSeconds / fastSeconds, difference}; %#ok<AGROW>
            fprintf('%-16s %-8s fast %8.3f s  exact %8.3f s  x%6.1f  maxrel %.1e\n', ...
                name, study, fastSeconds, exactSeconds, exactSeconds / fastSeconds, difference);
        end
    end
    report = cell2table(rows, 'VariableNames', ...
        {'Case', 'Study', 'Fast', 'Exact', 'Speedup', 'MaxRelDiff'});
    root = fileparts(fileparts(mfilename('fullpath')));
    folder = fullfile(root, 'artifacts');
    if ~isfolder(folder)
        mkdir(folder);
    end
    writetable(report, fullfile(folder, 'benchmarkFastPLS1.csv'));
    disp(report)
    sweeps = struct('Loop', table(), 'Filter', table());
    if options.Sweeps
        sweeps.Loop = loopSweep();
        sweeps.Filter = filterSweep();
        writetable(sweeps.Loop, fullfile(folder, 'benchmarkFastPLS1-loop.csv'));
        writetable(sweeps.Filter, fullfile(folder, 'benchmarkFastPLS1-filter.csv'));
        disp(sweeps.Loop)
        disp(sweeps.Filter)
    end
    clear restore restoreWarnings
end

function result = loopSweep()
    % Engine B: one batched Lanczos run over the folds against one run per fold.
    stream = RandStream('mrg32k3a', 'Seed', 61);
    n = 600;
    p = 400;
    F = 10;
    A = 5;
    X = randn(stream, n, 10) * randn(stream, 10, p) + 0.2 * randn(stream, n, p);
    folds = mod((0:n - 1).', F) + 1;
    train = arrayfun(@(f) find(folds ~= f), 1:F, UniformOutput=false);
    test = arrayfun(@(f) find(folds == f), 1:F, UniformOutput=false);
    gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
    rows = {};
    for M = [1 20 200]
        gram = gram.setResponse(X(:, 1:M) + randn(stream, n, M));
        for width = [10 40 150 400]
            J = 1:width;
            batched = gram.solve(J, A, false);
            batchedSeconds = timeit(@() gram.solve(J, A, false));
            scope = patworks.regression.internal.fastPLS1Tuning("FoldLoopThreshold", 0);
            looped = gram.solve(J, A, false);
            loopSeconds = timeit(@() gram.solve(J, A, false));
            clear scope
            difference = max(abs(looped(:) - batched(:))) / max(abs(batched(:)));
            rows(end + 1, :) = {width, M, batchedSeconds, loopSeconds, ...
                batchedSeconds / loopSeconds, difference}; %#ok<AGROW>
            fprintf('engineB J=%4d M=%4d batched %9.5f s  loop %9.5f s  ratio %6.2f  maxrel %.1e\n', ...
                width, M, batchedSeconds, loopSeconds, batchedSeconds / loopSeconds, difference);
        end
    end
    result = cell2table(rows, 'VariableNames', ...
        {'Columns', 'Responses', 'Batched', 'Loop', 'BatchedOverLoop', 'MaxRelDiff'});
end

function result = filterSweep()
    % Fold Gram matrices of filtered spectra: three routes per setting.
    p = 200;
    F = 5;
    settings = {[5 2 0], [11 2 0], [21 3 0], [7 2 1], [15 2 1], [15 3 2]};
    rows = {};
    for n = [2000 20000]
        stream = RandStream('mrg32k3a', 'Seed', 62);
        X = randn(stream, n, p) + 2;
        y = X(:, 3) + randn(stream, n, 1);
        folds = mod((0:n - 1).', F) + 1;
        train = arrayfun(@(f) find(folds ~= f), 1:F, UniformOutput=false);
        test = arrayfun(@(f) find(folds == f), 1:F, UniformOutput=false);
        trainY = cellfun(@(r) y(r), train, UniformOutput=false);
        testY = cellfun(@(r) y(r), test, UniformOutput=false);
        base = patworks.regression.internal.FoldGram.fromSplits(X, train, test, false);
        for index = 1:numel(settings)
            setting = settings{index};
            step = patworks.preprocessing.SavGol(Window=setting(1), PolyOrder=setting(2), ...
                Derivative=setting(3));
            D = patworks.preprocessing.internal.linearFilterMatrix(step, p);
            Xf = fitTransform(step, X);
            trainX = cellfun(@(r) Xf(r, :), train, UniformOutput=false);
            testX = cellfun(@(r) Xf(r, :), test, UniformOutput=false);
            direct = patworks.regression.internal.FoldGram.fromFolds(trainX, testX, trainY, testY, false);
            directSeconds = timeit(@() patworks.regression.internal.FoldGram.fromFolds( ...
                trainX, testX, trainY, testY, false));
            [transformed, check] = base.applyLinearFilter(D, trainX, trainY, Inf);
            transformSeconds = timeit(@() base.applyLinearFilter(D, trainX, trainY, Inf));
            downdateSeconds = timeit(@() patworks.regression.internal.FoldGram.fromSplits( ...
                Xf, train, test, false));
            implied = (transformSeconds / (2 * F * p * nnz(D))) / ...
                (directSeconds / (sum(cellfun(@numel, train)) * p^2));
            difference = max(abs(transformed.Gt(:) - direct.Gt(:))) / max(abs(direct.Gt(:)));
            rows(end + 1, :) = {n, setting(1), setting(3), nnz(D), directSeconds, ...
                transformSeconds, downdateSeconds, implied, check.Error, difference}; %#ok<AGROW>
            fprintf(['filter n=%5d window=%2d derivative=%d direct %8.4f s  transform %8.4f s  ' ...
                'downdate %8.4f s  implied penalty %6.1f  guard error %.1e\n'], n, setting(1), ...
                setting(3), directSeconds, transformSeconds, downdateSeconds, implied, check.Error);
        end
    end
    result = cell2table(rows, 'VariableNames', {'Rows', 'Window', 'Derivative', 'Nonzeros', ...
        'Direct', 'Transform', 'Downdate', 'ImpliedPenalty', 'GuardError', 'MaxRelDiff'});
end

function [X, y] = studyData(name)
    d = patworks.datasets.load(name);
    switch name
        case "tablets"
            X = [d.role("calibration").X; d.role("test").where("Instrument", 1).X];
            y = [d.role("calibration").Y(:, 1); d.role("test").where("Instrument", 1).Y(:, 1)];
        case "corn"
            part = d.where("Instrument", "m5");
            X = part.X;
            y = part.Y(:, 1);
        case "beer"
            cal = d.role("calibration");
            X = cal.X;
            y = cal.Y(:, 1);
        otherwise
            X = d.X;
            y = d.Y(:, 1);
    end
end

function restoreSwitch(state)
    % Restore the batched-engine switch (called as a statement: no scope).
    patworks.internal.fastPLS1(state);
end
