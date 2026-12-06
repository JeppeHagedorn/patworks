function report = benchmarkFastPLS1(options)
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
    %                 cars, permutation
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
    %   See also patworks.internal.fastPLS1, timeit

    arguments
        options.Cases (1,:) string = "all"
        options.Studies (1,:) string = ["tablets" "beer" "corn" "glucose"]
        options.Quick (1,1) logical = false
    end
    allCases = ["mcuve" "mccv" "bootstrap" "bootstrapLatent" "pathLOO" "pathRepeated" ...
        "intervals" "cars" "permutation"];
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
                case "intervals"
                    width = max(10, round(size(X, 2) / 40));
                    runCall = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=width, ...
                        Components=1:A, FoldIDs=folds, Refit=false, NJobs=1);
                    extract = @(r) r.Results.SelectionScore;
                case "cars"
                    runCall = @() fit(patworks.featureSelection.CARSSelector(NumIterations=50, ...
                        NumComponents=A), X, y);
                    extract = @(r) r.Path.RMSECV;
                case "permutation"
                    workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=A, FoldIDs=folds);
                    runCall = @() patworks.modelSelection.permutationTest(workflow, X, y, ...
                        NumPermutations=max(19, R), NJobs=1);
                    extract = @(r) r.NullStatistics;
                otherwise
                    error('patworks:benchmark:UnknownCase', 'Unknown case "%s".', name);
            end
            patworks.internal.fastPLS1("on");
            fastResult = runCall();
            fastSeconds = timeit(runCall);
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
    clear restore restoreWarnings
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
