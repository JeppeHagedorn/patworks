function report = benchmarkAuditSpeedups(options)
    %benchmarkAuditSpeedups - Time two PATworks checkouts on the speed-up workloads
    %   benchmarkAuditSpeedups(Root=R, Label=L, Round=K, Folder=F) times the
    %   workloads of the speed-ups made after version 1.2.0 with the
    %   checkout in folder R and saves times and numeric results to
    %   F/<L>-round<K>.mat. L is "baseline" or "head". Run the two checkouts
    %   alternately for a few rounds, each in a new MATLAB, on a machine that
    %   does nothing else; useCheckout stops when a second PATworks is on the
    %   path or in the current folder.
    %
    %   REPORT = benchmarkAuditSpeedups(Summarize=F) reads all rounds in F,
    %   prints the comparison and writes F/benchmarkAuditSpeedups.csv. REPORT
    %   is a table with one row per workload: Target, Workload, Baseline ms
    %   and Optimized ms (medians over the rounds), Speedup (median of the
    %   ratios of the rounds), Smallest ratio, Largest ratio, Max numerical
    %   diff (largest difference between the results of the two checkouts,
    %   relative to the largest baseline value, over the rounds that both
    %   completed; "different draws" marks workloads whose random numbers may
    %   change), Rounds, MATLAB release, Threads and Note. A ratio counts as a
    %   gain only when all rounds agree; two checkouts of the same code give
    %   the noise floor.
    %
    %   A workload that fails is reported in Note and does not stop the
    %   others; Summarize raises patworks:benchmark:CaseFailed after writing
    %   the table.
    %
    %   Options:
    %       Root   - repository root to time (default: the one with this file)
    %       Label  - "baseline" or "head" (default)
    %       Round  - number of the round (1)
    %       Folder - folder of the results (artifacts/speedup-benchmark)
    %       Cases  - workload names, "all" by default: robustPLS,
    %                robustPLSClassical, intervalPLS, intervalSetup, vsn,
    %                vsnAuto, bayesianUnconstrained, bayesianNonnegative,
    %                bayesianSimplex, stepwise6, stepwiseNonnegative6,
    %                stepwise30, screenBEADS, screenWhittaker,
    %                alignMeasurements, oplec, designSpaceOne,
    %                designSpaceTwo, multiInterval
    %       Quick  - tiny data and one timed call, to check that every
    %                workload runs (false); the times mean nothing
    %
    %   Times are those of timeit after a warm-up call. A call that takes
    %   1 to 10 s is timed three times with tic and toc (median), and one that
    %   takes longer once: the rounds are the repetitions. Data generation is
    %   not timed. Everything runs serially (NJobs=1). Peak memory is not
    %   measured. The "benchmark" job of
    %   .github/workflows/speedup-benchmark.yml runs the rounds.
    %
    %   Example:
    %       % in a new MATLAB for each line; baseline/ and head/ are checkouts
    %       addpath("head/tools"); benchmarkAuditSpeedups(Root="baseline", Label="baseline", Folder="times");
    %       addpath("head/tools"); benchmarkAuditSpeedups(Root="head", Label="head", Folder="times");
    %       addpath("head/tools"); benchmarkAuditSpeedups(Summarize="times");
    %
    %   See also useCheckout, makeSpeedupFixture, timeit
    arguments
        options.Root (1,1) string = ""
        options.Label (1,1) string {mustBeMember(options.Label, ["baseline" "head"])} = "head"
        options.Round (1,1) double {mustBeInteger, mustBePositive} = 1
        options.Folder (1,1) string = ""
        options.Cases (1,:) string = "all"
        options.Quick (1,1) logical = false
        options.Summarize (1,1) string = ""
    end
    if options.Summarize ~= ""
        report = summarize(options.Summarize);
        return
    end
    ownRoot = fileparts(fileparts(mfilename('fullpath')));
    if options.Root == ""
        options.Root = ownRoot;
    end
    if options.Folder == ""
        options.Folder = fullfile(ownRoot, 'artifacts', 'speedup-benchmark');
    end

    list = caseList();
    if ~any(options.Cases == "all")
        unknown = setdiff(options.Cases, [list.Name]);
        if ~isempty(unknown)
            error('patworks:benchmark:UnknownCase', 'Unknown workload: %s.', strjoin(unknown, ', '));
        end
        list = list(ismember([list.Name], options.Cases));
    end
    originalPath = path;
    restorePath = onCleanup(@() path(originalPath));
    warningState = warning('off', 'patworks:regression:UnstableComponents');
    restoreWarnings = onCleanup(@() warning(warningState));
    [root, commit] = useCheckout(options.Root);
    fprintf('%s, round %d: %s (commit %s), MATLAB %s, %d threads\n', options.Label, ...
        options.Round, root, commit, version('-release'), maxNumCompThreads);

    results = repmat(struct('Name', "", 'Target', "", 'Workload', "", 'NewDraws', false, ...
        'Seconds', NaN, 'Result', [], 'Error', ""), 1, numel(list));
    for k = 1:numel(list)
        results(k).Name = list(k).Name;
        results(k).Target = list(k).Target;
        results(k).NewDraws = list(k).NewDraws;
        try
            [run, extract, results(k).Workload] = prepareCase(list(k).Name, options.Quick);
            [seconds, output] = timeCase(run, options.Quick);
            results(k).Result = double(extract(output));
            results(k).Seconds = seconds;
            fprintf('  %-22s %12.3f ms\n', list(k).Name, 1000 * seconds);
        catch problem
            results(k).Error = string(problem.identifier) + ": " + string(problem.message);
            fprintf('  %-22s failed: %s\n', list(k).Name, results(k).Error);
        end
    end

    record = struct('Label', options.Label, 'Round', options.Round, 'Commit', commit, ...
        'Release', string(version('-release')), 'Threads', maxNumCompThreads, ...
        'Quick', options.Quick, 'Results', results);
    if ~isfolder(options.Folder)
        mkdir(options.Folder);
    end
    save(fullfile(options.Folder, options.Label + "-round" + options.Round + ".mat"), 'record');
    report = record;
    clear restoreWarnings restorePath
end

% ---------------------------------------------------------------- timing

function [seconds, output] = timeCase(run, quick)
    run();                       % warm-up: loads and compiles the code
    started = tic;
    output = run();
    seconds = toc(started);
    if quick || seconds > 10
        return
    end
    if seconds < 1
        seconds = timeit(run, 1);
        return
    end
    repeats = [seconds, NaN, NaN];
    for k = 2:3
        started = tic;
        output = run();
        repeats(k) = toc(started);
    end
    seconds = median(repeats);
end

% ------------------------------------------------------------- workloads

function list = caseList()
    % Name, code that is measured, and whether its random draws may change.
    rows = { ...
        "robustPLS",             "RobustPLS (rsimpls)",                      false; ...
        "robustPLSClassical",    "RobustPLS, Alpha=1 (rsimpls)",             false; ...
        "intervalPLS",           "intervalPLSSearch",                        false; ...
        "intervalSetup",         "precomputeIntervalFolds",                  false; ...
        "vsn",                   "VSN, automatic tolerance",                 false; ...
        "vsnAuto",               "VSN, automatic tolerance and parameters",  false; ...
        "bayesianUnconstrained", "bayesianCLS, unconstrained",               true; ...
        "bayesianNonnegative",   "bayesianCLS, nonnegative",                 true; ...
        "bayesianSimplex",       "bayesianCLS, simplex",                     true; ...
        "stepwise6",             "CLS, stepwise",                            false; ...
        "stepwiseNonnegative6",  "CLS, stepwisennls",                        false; ...
        "stepwise30",            "CLS, stepwise, large library",             false; ...
        "screenBEADS",           "screenPLS with BEADS",                     false; ...
        "screenWhittaker",       "screenPLS with WhittakerFilter",           false; ...
        "alignMeasurements",     "alignMeasurements, causal",                false; ...
        "oplec",                 "OPLEC fit",                                false; ...
        "designSpaceOne",        "designSpaceMC, one response",              false; ...
        "designSpaceTwo",        "designSpaceMC, two responses",             false; ...
        "multiInterval",         "multiIntervalPLSSearch, fold Gram route",  false};
    list = struct('Name', rows(:, 1).', 'Target', rows(:, 2).', 'NewDraws', rows(:, 3).');
end

function [run, extract, workload] = prepareCase(name, quick)
    % A handle that does the timed work, a handle that reduces its output to
    % numbers, and a description of the data.
    switch name
        case {"robustPLS", "robustPLSClassical"}
            [X, y] = spectra(pick(quick, 30, 200), pick(quick, 40, 2000), 14, 101);
            components = pick(quick, 3, 10);
            alpha = 0.75;
            if name == "robustPLSClassical"
                alpha = 1;
            end
            template = patworks.regression.RobustPLS(NumComponents=components, Alpha=alpha);
            run = @() fit(template, X, y);
            extract = @(model) model.Coef;
            workload = sizeText(X) + ", " + components + " components";
        case {"intervalPLS", "intervalSetup"}
            [X, y] = spectra(pick(quick, 30, 655), pick(quick, 60, 650), 8, 102);
            splits = patworks.modelSelection.makeSplits(size(X, 1), Method="loo");
            workload = sizeText(X) + ", leave-one-out, no preprocessing";
            if name == "intervalPLS"
                width = pick(quick, 20, 50);
                run = @() patworks.modelSelection.intervalPLSSearch(X, y, Width=width, ...
                    Components=1:5, Splits=splits, Refit=false, ErrorAction="error", NJobs=1);
                extract = @(result) result.Results.SelectionScore;
            else
                run = @() intervalSetup(X, y, splits);
                extract = @(pathOptions) double(pathOptions.FeatureSliceOnly);
            end
        case {"vsn", "vsnAuto"}
            X = spectra(pick(quick, 12, 60), pick(quick, 50, 700), 6, 103);
            couples = pick(quick, 5, 100);
            iterations = pick(quick, 20, 285);
            parameters = 2;
            workload = sizeText(X) + ", " + couples + " couples, 7 candidates";
            if name == "vsnAuto"
                parameters = "auto";
                workload = sizeText(X) + ", " + couples + " couples, 35 candidates";
            end
            template = patworks.preprocessing.VSN(NumParameters=parameters, ...
                NumCouples=couples, NumIterations=iterations, NJobs=1);
            run = @() fit(template, X);
            extract = @(fitted) fitted.Weights;
        case {"bayesianUnconstrained", "bayesianNonnegative", "bayesianSimplex"}
            [X, library] = mixtures(pick(quick, 2, 20), pick(quick, 60, 2000), 4, 104);
            constraint = lower(extractAfter(name, "bayesian"));
            draws = pick(quick, 50, 1000);
            run = @() patworks.regression.bayesianCLS(X, library, Constraint=constraint, ...
                NumDraws=draws, NJobs=1);
            extract = @(result) result.PosteriorMean;
            workload = sizeText(X) + ", 4 pure spectra, 4 chains of " + draws + " draws";
        case {"stepwise6", "stepwiseNonnegative6"}
            [X, library] = mixtures(pick(quick, 5, 500), pick(quick, 80, 1500), 6, 105);
            algorithm = "stepwise";
            if name == "stepwiseNonnegative6"
                algorithm = "stepwisennls";
            end
            [run, extract, workload] = stepwiseCase(X, library, algorithm);
        case "stepwise30"
            [X, library] = mixtures(pick(quick, 2, 100), pick(quick, 150, 600), pick(quick, 10, 30), 106);
            [run, extract, workload] = stepwiseCase(X, library, "stepwise");
        case {"screenBEADS", "screenWhittaker"}
            [X, y] = spectra(pick(quick, 20, 60), pick(quick, 60, 400), 6, 107);
            splits = patworks.modelSelection.makeSplits(size(X, 1), Method="venetian", NumFolds=5);
            if name == "screenBEADS"
                step = patworks.preprocessing.BEADS();
            else
                step = patworks.preprocessing.WhittakerFilter(Lambda=100);
            end
            run = @() patworks.modelSelection.screenPLS({{step}}, 1:3, X, y, Splits=splits, ...
                Refit=false, ErrorAction="error", NJobs=1);
            extract = @(result) sort(result.Models.RMSECV);
            workload = sizeText(X) + ", 5 folds";
        case "alignMeasurements"
            [scans, samples] = processRun(pick(quick, 100, 5000), pick(quick, 5, 40));
            run = @() patworks.monitoring.alignMeasurements(scans, samples, 10, Causal=true);
            extract = @(result) [result.Availability.NumAvailable; result.Availability.NumPending; ...
                result.Availability.LatestValue(~isnan(result.Availability.LatestValue))];
            workload = height(scans) + " scans, " + height(samples) + " assays";
        case "oplec"
            [X, ~, amounts] = mixtures(pick(quick, 30, 5000), pick(quick, 40, 100), 3, 108);
            y = amounts(:, 1);
            stream = RandStream('mrg32k3a', 'Seed', 109);
            X = (0.6 + rand(stream, size(X, 1), 1)) .* X;
            run = @() fit(patworks.preprocessing.OPLEC(NumComponents=3), X, y);
            extract = @(fitted) fitted.PathLengths;
            workload = sizeText(X) + ", 3 components";
        case {"designSpaceOne", "designSpaceTwo"}
            gridSize = pick(quick, 11, 101);
            simulations = pick(quick, 200, 5000);
            responses = 1;
            if name == "designSpaceTwo"
                responses = 2;
            end
            [model, specs] = responseSurface(responses);
            run = @() patworks.doe.designSpaceMC(model, specs, GridSize=gridSize, ...
                NumSimulations=simulations);
            extract = @(space) space.JointProbability;
            workload = gridSize + " x " + gridSize + " grid, " + simulations + " simulations";
        case "multiInterval"
            [X, y] = spectra(pick(quick, 30, 300), pick(quick, 60, 400), 8, 110);
            width = pick(quick, 20, 50);
            splits = patworks.modelSelection.makeSplits(size(X, 1), Method="venetian", NumFolds=10);
            run = @() gramSearch(X, y, width, splits);
            extract = @(result) result.BestScore;
            workload = sizeText(X) + ", 10 folds, up to 2 windows";
        otherwise
            error('patworks:benchmark:UnknownCase', 'Unknown workload "%s".', name);
    end
end

function [run, extract, workload] = stepwiseCase(X, library, algorithm)
    model = fit(patworks.regression.CLS(Algorithm=algorithm, PureSpectra=library, NJobs=1), X(1, :));
    run = @() predict(model, X);
    extract = @(concentrations) concentrations;
    workload = sizeText(X) + ", " + size(library, 1) + " library spectra";
end

function pathOptions = intervalSetup(X, y, splits)
    % What intervalPLSSearch asks of precomputeIntervalFolds.
    options = struct('Metadata', struct(), 'SampleMetadata', struct(), 'ErrorAction', "error", ...
        'Seed', 2300, 'Direction', "auto", 'Refit', false, 'Splits', splits, 'FoldIDs', [], ...
        'Groups', [], 'ModelOptions', struct(), 'Scoring', "rmse", 'SampleWeights', [], ...
        'Aggregation', "pooled", 'NJobs', 1);
    [~, ~, pathOptions] = patworks.modelSelection.internal.precomputeIntervalFolds( ...
        X, y, splits, struct(), @(~) [], size(X, 2), [], options);
end

function result = gramSearch(X, y, width, splits)
    forced = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage", 0);
    result = patworks.modelSelection.multiIntervalPLSSearch(X, y, Width=width, MaxIntervals=2, ...
        Components=1:5, Splits=splits, Refit=false, ErrorAction="error", NJobs=1);
    clear forced
end

% ------------------------------------------------------------------ data

function value = pick(quick, small, full)
    if quick
        value = small;
    else
        value = full;
    end
end

function text = sizeText(X)
    text = size(X, 1) + " x " + size(X, 2);
end

function [X, y] = spectra(n, p, factors, seed)
    % Positive spectra of overlapping bands with noise, and one response.
    stream = RandStream('mrg32k3a', 'Seed', seed);
    centres = linspace(0.05, 0.95, factors).';
    pure = exp(-((linspace(0, 1, p) - centres) / 0.06).^2);
    amounts = rand(stream, n, factors);
    X = 0.5 + amounts * pure + 0.01 * randn(stream, n, p);
    y = amounts(:, 1) - 0.5 * amounts(:, 2) + 0.05 * randn(stream, n, 1);
end

function [X, library, amounts] = mixtures(n, p, k, seed)
    % Closed mixtures of K pure spectra; about a third of the amounts is 0.
    stream = RandStream('mrg32k3a', 'Seed', seed);
    centres = linspace(0.1, 0.9, k).';
    library = 0.05 + exp(-((linspace(0, 1, p) - centres) * k / 0.6).^2);
    amounts = rand(stream, n, k) .* (rand(stream, n, k) > 0.35);
    amounts(:, 1) = amounts(:, 1) + 0.05;
    amounts = amounts ./ sum(amounts, 2);
    X = amounts * library + 0.005 * randn(stream, n, p);
end

function [scans, samples] = processRun(numScans, numSamples)
    % One scan per second; every assay is known 5 % of the run later.
    scans = table(repmat("run1", numScans, 1), "s" + (1:numScans).', (1:numScans).', ...
        VariableNames=["RunID" "ScanID" "ScanTime"]);
    taken = linspace(0.1 * numScans, 0.9 * numScans, numSamples).';
    samples = table(repmat("run1", numSamples, 1), "a" + (1:numSamples).', taken, ...
        taken + 0.05 * numScans, (1:numSamples).', ...
        VariableNames=["RunID" "SampleID" "SampleTime" "AvailableTime" "Value"]);
end

function [model, specs] = responseSurface(responses)
    % Quadratic model of a 3-by-3 factorial with three more centre runs.
    [second, first] = ndgrid(-1:1, -1:1);
    a = [first(:); zeros(3, 1)];
    b = [second(:); zeros(3, 1)];
    run = (1:numel(a)).';
    Y = [80 + 4 * a + 3 * b - 5 * a.^2 - 2 * b.^2 + 1.2 * sin(2.3 * run), ...
        3 - 0.8 * a + 0.5 * b + 0.6 * b.^2 + 0.25 * sin(2.3 * run + 0.8)];
    specs = [78 Inf; -Inf 3.2];
    specs = specs(1:responses, :);
    schema = patworks.doe.FactorSchema(["Temperature" "pH"], Bounds=[20 80; 4 8]);
    runs = table(50 + 30 * a, 6 + 2 * b, VariableNames=["Temperature" "pH"]);
    model = patworks.doe.fitResponseSurface(schema, runs, Y(:, 1:responses), Model="quadratic");
end

% --------------------------------------------------------------- summary

function report = summarize(folder)
    baseline = loadRounds(folder, "baseline");
    head = loadRounds(folder, "head");
    rounds = intersect([baseline.Round], [head.Round]);
    if isempty(rounds)
        error('patworks:benchmark:NoRounds', ...
            'No round in %s was run with both the baseline and the head.', folder);
    end
    names = [head(1).Results.Name];
    rows = cell(numel(names), 12);
    for k = 1:numel(names)
        before = NaN(1, numel(rounds));
        after = NaN(1, numel(rounds));
        difference = NaN(1, numel(rounds));
        compared = false(1, numel(rounds));
        [sizesDiffer, newDraws] = deal(false);
        [target, workload, note] = deal("");
        for r = 1:numel(rounds)
            old = findCase(baseline, rounds(r), names(k));
            new = findCase(head, rounds(r), names(k));
            before(r) = 1000 * old.Seconds;
            after(r) = 1000 * new.Seconds;
            % A workload that failed in one round has no result there, and
            % none of its description when its data could not be made.
            if target == ""
                target = new.Target;
            end
            if workload == ""
                workload = new.Workload;
            end
            newDraws = newDraws || new.NewDraws;
            if ~isempty(old.Result) && ~isempty(new.Result)
                if isequal(size(old.Result), size(new.Result))
                    compared(r) = true;
                    difference(r) = relativeDifference(old.Result, new.Result);
                else
                    sizesDiffer = true;
                end
            end
            if note == "" && old.Error ~= ""
                note = "baseline failed: " + old.Error;
            elseif note == "" && new.Error ~= ""
                note = "head failed: " + new.Error;
            end
        end
        ratio = before ./ after;
        rows(k, :) = {target, workload, median(before), median(after), median(ratio), ...
            min(ratio), max(ratio), differenceText(difference(compared), sizesDiffer, newDraws), ...
            numel(rounds), head(1).Release, head(1).Threads, note};
    end
    report = cell2table(rows, 'VariableNames', {'Target', 'Workload', 'Baseline ms', ...
        'Optimized ms', 'Speedup', 'Smallest ratio', 'Largest ratio', 'Max numerical diff', ...
        'Rounds', 'MATLAB release', 'Threads', 'Note'});
    file = fullfile(folder, 'benchmarkAuditSpeedups.csv');
    writetable(report, file);
    fprintf('Baseline commit %s, head commit %s\n%s\n', baseline(1).Commit, head(1).Commit, fileread(file));
    if any(report.Note ~= "")
        error('patworks:benchmark:CaseFailed', '%d workloads failed; see the Note column of %s.', ...
            nnz(report.Note ~= ""), file);
    end
end

function records = loadRounds(folder, label)
    files = dir(fullfile(folder, label + "-round*.mat"));
    if isempty(files)
        error('patworks:benchmark:NoRounds', '%s has no results of the %s.', folder, label);
    end
    records = cell(1, numel(files));
    for k = 1:numel(files)
        content = load(fullfile(files(k).folder, files(k).name), 'record');
        records{k} = content.record;
    end
    records = [records{:}];
end

function result = findCase(records, number, name)
    results = records(find([records.Round] == number, 1)).Results;
    index = find([results.Name] == name, 1);
    if isempty(index)
        result = struct('Name', name, 'Target', "", 'Workload', "", 'NewDraws', false, ...
            'Seconds', NaN, 'Result', [], 'Error', "not run");
    else
        result = results(index);
    end
end

function difference = relativeDifference(old, new)
    % Largest absolute difference over the largest baseline value; NaN when a
    % result holds a NaN.
    difference = max(abs(new - old), [], 'all', 'includenan') / ...
        max(max(abs(old), [], 'all'), realmin);
end

function text = differenceText(differences, sizesDiffer, newDraws)
    % DIFFERENCES has one value per round that could be compared.
    if sizesDiffer
        text = "sizes differ";
        return
    end
    if isempty(differences)
        text = "";
        return
    end
    largest = max(differences, [], 'all', 'includenan');
    text = string(sprintf('%.1e', largest));
    if newDraws && largest > 0
        text = "different draws (" + text + ")";
    end
end
