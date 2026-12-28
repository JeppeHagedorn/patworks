function report = benchmarkSuggestRuns(options)
    %benchmarkSuggestRuns - Time suggestRuns and judge the settings that it finds
    %   REPORT = benchmarkSuggestRuns() makes simulated experiments on seven
    %   kinds of invented surface: the runs of suggestRuns, in rounds, with
    %   results that scatter, and at the end the setting it recommends. The true
    %   quality of that setting is compared with what the Python code of the
    %   simulation study reached on the same surfaces with the same scatter. It
    %   also times one call of common size. Not part of the test suite: 280
    %   experiments take some hours. Split them by Problems, Noise or Seeds.
    %
    %   Every line starts with SUGGESTRUNS, so that it can be found in the log of
    %   a CI job. The last lines give per surface and scatter the mean shortfall
    %   and, in brackets, standard errors, the reference, and whether the mean
    %   difference is within two standard errors.
    %
    %   Options:
    %       Part     - "all" (default), "speed" or "quality"
    %       Problems - surfaces, any of "quadratic", "skewed", "twoPeaks",
    %                  "category", "mixture", "limit" and "target" (default all)
    %       Noise    - standard deviation of one run as a share of the range of
    %                  the surface: 0.05, 0.15 or both (default both)
    %       Seeds    - whole numbers from 1 to 20, one experiment each (default
    %                  1:20)
    %       NumRuns  - runs per round after the first ones (default 1). The last
    %                  round has what is left of the runs. The reference values
    %                  were made with one run per round
    %       ExtraRuns - runs in all beyond the usual 14 to 18, 0 to 30 (default 0)
    %       GapRun   - option of suggestRuns (default true). It counts in rounds
    %                  of 3 or more on the surfaces to maximize without a
    %                  limit: "quadratic", "skewed", "twoPeaks", "category" and
    %                  "mixture"
    %
    %   To see what the gap run does, call this twice, with NumRuns=3 and GapRun
    %   true and false: surfaces, scatter and first runs are the same, so the
    %   rows of the two reports are pairs.
    %
    %   REPORT is a table with one row per experiment: Problem, Noise, Seed,
    %   Shortfall and Reference (% of the range of the surface between the true
    %   value at the recommended setting and the best one, or the target),
    %   OverLimit (% of the range by which the true value breaks the limit),
    %   StoppedAt (number of runs when suggestRuns first said that stopping is
    %   reasonable, with a worthwhile gain of 10 % of the range; NaN when it did
    %   not before the last round), StopShortfall (shortfall of the setting
    %   recommended then; the stop was false if it is above 10) and Seconds. The
    %   experiment goes on after such advice.
    %
    %   Surfaces: "quadratic", "limit" and "target" are second-order surfaces,
    %   the second with a limit on another response that 40 % of the region
    %   keeps, the third with a target at 0.7 of the range. "skewed" is the yield
    %   of the middle product in a chain of two reactions, "category" has three
    %   labels with a peak each, "mixture" three parts and one more factor. They
    %   and their scatter come from a simple generator of whole numbers that any
    %   language repeats exactly. Runs: 8 or 6 first ones, 14 to 18 in all.
    %
    %   Example:
    %       benchmarkSuggestRuns(Part="speed");
    %       benchmarkSuggestRuns(Part="quality", Problems="twoPeaks", Seeds=1:2);
    %       with = benchmarkSuggestRuns(Part="quality", Problems="twoPeaks", NumRuns=3);
    %       without = benchmarkSuggestRuns(Part="quality", Problems="twoPeaks", ...
    %           NumRuns=3, GapRun=false);
    %       mean(with.Shortfall - without.Shortfall)
    %
    %   See also patworks.doe.suggestRuns
    arguments
        options.Part {mustBeTextScalar, mustBeMember(options.Part, ["all", "speed", "quality"])} = "all"
        options.Problems (1,:) string {mustBeMember(options.Problems, ["quadratic", "skewed", ...
            "twoPeaks", "category", "mixture", "limit", "target"])} = ["quadratic", "skewed", ...
            "twoPeaks", "category", "mixture", "limit", "target"]
        options.Noise (1,:) double {mustBeMember(options.Noise, [0.05 0.15])} = [0.05 0.15]
        options.Seeds (1,:) double {mustBeInteger, mustBeInRange(options.Seeds, 1, 20)} = 1:20
        options.NumRuns (1,1) double {mustBeInteger, mustBeInRange(options.NumRuns, 1, 10)} = 1
        options.ExtraRuns (1,1) double {mustBeInteger, mustBeInRange(options.ExtraRuns, 0, 30)} = 0
        options.GapRun (1,1) logical = true
    end
    part = string(options.Part);
    if part ~= "quality", timeOneCall(); end
    report = table();
    if part == "speed", return; end

    names = ["quadratic", "skewed", "twoPeaks", "category", "mixture", "limit", "target"];
    reference = referenceShortfall();
    rows = cell(0, 1);
    fprintf('SUGGESTRUNS rounds of %d, GapRun %s, %d extra runs\n', options.NumRuns, ...
        string(options.GapRun), options.ExtraRuns);
    for name = options.Problems
        number = find(names == name);
        for noise = options.Noise
            for seed = options.Seeds
                started = tic;
                [shortfall, overLimit, stoppedAt, stopShortfall] = experiment( ...
                    problemOf(number, seed, options.ExtraRuns), noise, options.NumRuns, options.GapRun);
                expected = reference(seed, 2*number - (noise < 0.1));
                rows{end+1, 1} = table(name, noise, seed, shortfall, expected, overLimit, ...
                    stoppedAt, stopShortfall, toc(started), VariableNames=["Problem", "Noise", ...
                    "Seed", "Shortfall", "Reference", "OverLimit", "StoppedAt", "StopShortfall", ...
                    "Seconds"]); %#ok<AGROW> hours of work each time
                fprintf(['SUGGESTRUNS run %s noise %g seed %d: shortfall %.1f, reference %.1f, over ' ...
                    'limit %.1f, stopped at %g with shortfall %.1f, %.0f s\n'], name, noise, seed, ...
                    shortfall, expected, overLimit, stoppedAt, stopShortfall, rows{end}.Seconds);
            end
        end
    end
    report = vertcat(rows{:});
    for name = options.Problems
        for noise = options.Noise
            these = report(report.Problem == name & report.Noise == noise, :);
            number = height(these);
            apart = these.Shortfall - these.Reference;
            spread = std(apart)/sqrt(number);
            verdict = "within two standard errors";
            if abs(mean(apart)) > 2*spread, verdict = "NOT within two standard errors"; end
            if number < 3, verdict = "too few experiments"; end
            fprintf(['SUGGESTRUNS mean %s noise %g, %d experiments: %.2f (%.2f), reference %.2f, ' ...
                'difference %.2f (%.2f), %s; limit broken by more than 1 %%: %d\n'], name, noise, number, ...
                mean(these.Shortfall), std(these.Shortfall)/sqrt(number), mean(these.Reference), ...
                mean(apart), spread, verdict, nnz(these.OverLimit > 1));
            fprintf('SUGGESTRUNS stops %s noise %g: %d of %d experiments, %d of them false\n', ...
                name, noise, nnz(~isnan(these.StoppedAt)), number, nnz(these.StopShortfall > 10));
        end
    end
end

function timeOneCall()
    % 3 factors, 20 runs, a goal and a limit, 3 suggested runs: the target of
    % the plan for 1.4.0 is 20 s. The first call includes loading the code.
    problem = problemOf(1, 1, 0);
    runs = reshape(uniforms(99, 1, 1, 60), 20, 3);
    noise = reshape(problem.Noise(1:20), [], 1);
    y = [problem.Goal(runs) + 0.05*noise, 0.3 + 0.8*runs(:, 1) + 0.3*runs(:, 2) + 0.02*flipud(noise)];
    settings = array2table(runs, VariableNames=problem.Schema.Names);
    for attempt = 1:3
        steps = strings(1, 0);
        times = zeros(1, 0);
        started = tic;
        next = patworks.doe.suggestRuns(problem.Schema, y, Runs=settings, NumRuns=3, ...
            Goals=["maximize", "limit"], Limits=[-Inf Inf; -Inf 1], ProgressFcn=@note);
        total = toc(started);
        fprintf('SUGGESTRUNS speed call %d: %.1f s for 3 runs, %d settings scored\n', ...
            attempt, total, next.NumEvaluated);
        ends = [times(2:end), total];
        for k = 1:numel(steps)
            fprintf('SUGGESTRUNS speed call %d, %s: %.1f s\n', attempt, steps(k), ends(k) - times(k));
        end
        started = tic;
        patworks.doe.suggestRuns(problem.Schema, y, Runs=settings, NumRuns=0, ...
            Goals=["maximize", "limit"], Limits=[-Inf Inf; -Inf 1]);
        fprintf('SUGGESTRUNS speed call %d, judged only: %.1f s\n', attempt, toc(started));
        started = tic;
        patworks.doe.suggestRuns(problem.Schema, y(:, 1), Runs=settings, NumRuns=1, Goals="maximize");
        fprintf('SUGGESTRUNS speed call %d, one response and one run: %.1f s\n', attempt, toc(started));
    end

    function stop = note(info)
        step = "fit";
        if info.Phase == "search" && info.Run == 0
            step = "recommended setting and chance";
        elseif info.Phase == "search"
            step = "run " + info.Run;
        end
        if ~any(steps == step)
            steps(end+1) = step;
            times(end+1) = toc(started);
        end
        stop = false;
    end
end

function [shortfall, overLimit, stoppedAt, stopShortfall] = experiment(problem, noise, perRound, gapRun)
    % First runs, then rounds, all without shifts between days. A plan remembers
    % the round before, which the advice to stop needs.
    schema = problem.Schema;
    ask = {'Goals', problem.Goals, 'Limits', problem.Limits, 'Targets', problem.Targets, ...
        'Round', false, 'WorthwhileGain', 0.1, 'Blocks', "none", 'GapRun', gapRun, 'IgnoreAdvice', true};
    plan = patworks.doe.addRuns(schema, patworks.doe.suggestRuns(schema, [], ask{:}));
    stoppedAt = NaN;
    stopShortfall = NaN;
    while height(plan.PhysicalRuns) < problem.NumRuns
        number = height(plan.PhysicalRuns);
        next = patworks.doe.suggestRuns(plan, resultsOf(problem, plan.PhysicalRuns, noise), ask{:}, ...
            NumRuns=min(perRound, problem.NumRuns - number));
        if next.Stop.Advised && isnan(stoppedAt)
            stoppedAt = number;
            stopShortfall = shortfallAt(problem, next.Best.Setting);
        end
        plan = patworks.doe.addRuns(plan, next);
    end
    last = patworks.doe.suggestRuns(plan, resultsOf(problem, plan.PhysicalRuns, noise), ask{:}, NumRuns=0);
    [shortfall, overLimit] = shortfallAt(problem, last.Best.Setting);
end

function [shortfall, overLimit] = shortfallAt(problem, setting)
    u = numbersOf(problem.Schema, setting);
    overLimit = 0;
    if problem.Goals(1) == "target"
        shortfall = 100*abs(problem.Goal(u) - problem.Targets);
    else
        shortfall = 100*(problem.Best - problem.Goal(u));
    end
    if ~isempty(problem.Limited)
        overLimit = 100*max(problem.Limited(u) - problem.Limits(2, 2), 0);
    end
end

function y = resultsOf(problem, runs, noise)
    u = numbersOf(problem.Schema, runs);
    number = height(runs);
    y = problem.Goal(u) + noise*problem.Noise(1:number, 1);
    if ~isempty(problem.Limited)
        y(:, 2) = problem.Limited(u) + noise*problem.Noise(1:number, 2);
    end
end

function u = numbersOf(schema, runs)
    % One column per factor, the number of the label for a category.
    u = table2array(schema.encode(runs));
    isNumber = schema.Types == "continuous";
    u(:, isNumber) = (u(:, isNumber) + 1)/2;
end

function problem = problemOf(number, seed, extraRuns)
    % One surface with a range from 0 to 1 over a grid of the region.
    p = uniforms(number, 1, seed, 12);
    names = ["A", "B", "C"];
    problem = struct('Schema', [], 'Goals', "maximize", 'Limits', [], 'Targets', [], ...
        'NumRuns', 18, 'Limited', [], 'Goal', [], 'Best', 1, 'Noise', []);
    grid = gridOf([41 41 41]);
    switch number
        case {1, 7}
            surface = @(u) secondOrder(u, p, 3);
        case 2
            surface = @(u) middleProduct(u, p);
        case 3
            names = names(1:2);
            problem.NumRuns = 16;
            grid = gridOf([201 201]);
            surface = @(u) twoPeaks(u, p);
        case 4
            flat = gridOf([101 101]);
            count = size(flat, 1);
            grid = [repmat(flat, 3, 1), repelem((1:3).', count, 1)];
            surface = @(u) threeLabels(u, p);
        case 5
            names = ["A", "P", "Q", "R"];
            parts = gridOf([51 51]);
            parts = parts(sum(parts, 2) <= 1 + 1e-9, :);
            parts(:, 3) = max(1 - sum(parts, 2), 0);
            count = size(parts, 1);
            grid = [repelem(linspace(0, 1, 51).', count, 1), repmat(parts, 51, 1)];
            surface = @(u) blend(u, p);
        otherwise
            names = names(1:2);
            problem.NumRuns = 14;
            grid = gridOf([201 201]);
            surface = @(u) secondOrder(u, p, 2);
    end
    values = surface(grid);
    low = min(values);
    width = max(values) - low;
    problem.Goal = @(u) (surface(u) - low)/width;
    types = repmat("continuous", 1, numel(names));
    bounds = repmat([0 1], numel(names), 1);
    levels = cell(1, numel(names));
    if number == 4
        types(3) = "categorical";
        bounds(3, :) = NaN;
        levels{3} = ["a", "b", "c"];
    elseif number == 5
        types(2:4) = "mixture";
    elseif number == 6
        slope = @(u) (0.2 + p(6))*u(:, 1) + (0.2 + p(7))*u(:, 2) + 0.5*u(:, 1).*u(:, 2);
        other = slope(grid);
        problem.Limited = @(u) (slope(u) - min(other))/(max(other) - min(other));
        other = problem.Limited(grid);
        sorted = sort(other);
        limit = sorted(round(0.4*numel(sorted)));
        problem.Goals = ["maximize", "limit"];
        problem.Limits = [-Inf Inf; -Inf limit];
        scaled = problem.Goal(grid);
        problem.Best = max(scaled(other <= limit));
    elseif number == 7
        problem.Goals = "target";
        problem.Targets = 0.7;
    end
    problem.Schema = patworks.doe.FactorSchema(names, Types=types, Bounds=bounds, Levels=levels);
    problem.NumRuns = problem.NumRuns + extraRuns;
    problem.Noise = -sqrt(2)*erfcinv(2*reshape(uniforms(number, 2, seed, 2*problem.NumRuns), [], 2));
end

function grid = gridOf(sizes)
    % Every combination of evenly spaced values from 0 to 1.
    steps = arrayfun(@(count) linspace(0, 1, count), sizes, UniformOutput=false);
    columns = cell(1, numel(sizes));
    [columns{:}] = ndgrid(steps{:});
    grid = cell2mat(cellfun(@(values) values(:), columns, UniformOutput=false));
end

function values = uniforms(problem, stream, seed, count)
    % Park and Miller's generator: whole numbers below 2^53, the same everywhere.
    state = 100000*problem + 1000*stream + seed;
    values = zeros(1, count);
    for k = -9:count
        state = mod(16807*state, 2147483647);
        if k > 0, values(k) = state/2147483647; end
    end
end

function value = secondOrder(u, p, numFactors)
    apart = u(:, 1:numFactors) - (0.2 + 0.6*p(1:numFactors));
    value = -(apart.^2)*(1.2 + 3.6*p(numFactors + (1:numFactors))).';
    next = 2*numFactors;
    for i = 1:numFactors
        for j = i+1:numFactors
            next = next + 1;
            value = value - 2*(2*p(next) - 1)*apart(:, i).*apart(:, j);
        end
    end
end

function value = middleProduct(u, p)
    % A gives B gives C; hot runs damage the catalyst.
    heat = 2*u(:, 1) - 1;
    time = 0.15 + 2.85*u(:, 2);
    first = exp(-0.3 + 1.1*p(1) + (0.8 + 0.6*p(2))*heat + (0.3 + 0.6*p(3))*(2*u(:, 3) - 1))./ ...
        (1 + exp(6*(heat - (-0.2 + 1.2*p(4)))));
    second = exp(-1.8 + 1.2*p(5) + (1.6 + p(6))*heat)*1.0001;
    value = first./(first - second).*(exp(-second.*time) - exp(-first.*time));
end

function value = twoPeaks(u, p)
    sharp = 0.15 + 0.7*p(1:2);
    broad = 0.15 + 0.7*mod(p(1:2) + 0.5, 1);
    value = exp(-sum((u - sharp).^2, 2)/(0.2 + 0.1*p(3))^2) + ...
        (0.6 + 0.3*p(5))*exp(-sum((u - broad).^2, 2)/(0.38 + 0.15*p(4))^2);
end

function value = threeLabels(u, p)
    centers = 0.2 + 0.6*reshape(p(1:6), 2, 3).';
    levels = [0; 0.3*(2*p(7) - 1); 0.3*(2*p(8) - 1)];
    label = u(:, 3);
    value = levels(label) - ((u(:, 1:2) - centers(label, :)).^2)*(1.2 + 3.6*p(9:10)).';
end

function value = blend(u, p)
    parts = u(:, 2:4);
    value = parts*p(1:3).' + 3*p(4)*parts(:, 1).*parts(:, 2) + 3*p(5)*parts(:, 1).*parts(:, 3) - ...
        2*p(6)*parts(:, 2).*parts(:, 3) + 1.2*parts(:, 1)./(parts(:, 1) + 0.1) - ...
        1.2*(u(:, 1) - 0.2 - 0.6*p(7)).^2 + ...
        0.4*(2*p(8) - 1)*(2*u(:, 1) - 1).*(parts(:, 2) - parts(:, 3));
end

function values = referenceShortfall()
    % Shortfall of the Python code of the simulation study: one row per seed,
    % for every surface the noise 0.05 and 0.15.
    values = [
        1.1 6.3 0.0 7.3 1.1 46.9 13.0 15.3 1.3 9.0 0.5 9.7 4.5 14.4
        0.4 3.9 1.9 3.8 1.2 1.3 2.4 6.8 3.3 8.6 1.6 3.9 0.5 2.6
        2.0 3.3 1.9 2.4 1.6 10.0 0.4 2.2 0.1 11.1 3.3 14.4 1.0 6.4
        0.6 1.6 0.6 4.0 0.9 5.4 3.7 1.1 4.1 2.3 0.8 3.5 1.7 0.3
        4.3 1.8 0.8 0.0 0.9 1.4 5.7 2.2 7.0 6.4 2.9 12.5 0.5 2.7
        2.3 6.7 1.1 0.1 0.2 0.2 1.2 22.0 1.8 1.2 0.7 0.8 4.2 7.7
        1.2 6.0 1.8 13.2 0.2 4.4 3.4 20.0 0.1 4.5 1.9 4.6 0.8 1.4
        1.4 9.3 0.5 0.9 1.1 0.7 0.0 4.6 1.4 1.3 -0.4 2.6 0.5 6.2
        2.0 16.6 0.0 0.5 43.9 34.8 0.9 7.6 0.1 14.9 -0.3 1.7 3.4 8.4
        0.9 2.7 0.5 2.5 7.8 2.4 0.9 7.7 3.0 13.1 1.9 5.6 0.2 11.5
        3.4 2.4 0.6 4.2 1.3 4.7 5.7 10.6 4.6 10.8 -0.2 1.1 5.5 4.8
        1.9 2.3 0.6 18.7 1.0 72.3 4.3 5.9 0.7 10.6 0.1 7.0 0.8 11.8
        2.6 14.2 2.9 3.7 0.3 41.9 0.2 1.1 0.2 1.3 5.7 43.5 0.3 4.6
        1.4 2.3 0.2 2.4 20.9 2.3 0.7 0.0 0.4 4.1 0.2 0.2 2.3 7.8
        1.0 1.0 0.0 0.2 39.8 0.7 0.5 2.2 1.0 14.2 4.4 5.0 1.2 2.4
        0.5 4.0 1.6 2.7 0.6 6.6 2.2 5.9 0.6 14.5 1.2 5.0 1.6 0.8
        1.2 3.4 1.0 0.0 1.3 15.8 0.8 3.9 0.2 3.2 0.9 0.4 0.2 2.0
        4.6 0.6 2.3 2.9 0.4 34.9 2.0 5.9 6.6 20.5 4.9 33.7 1.5 0.4
        1.0 10.6 2.2 1.7 34.3 13.7 4.6 7.5 1.8 7.9 0.0 1.2 4.3 14.4
        1.6 12.3 0.7 0.1 2.3 10.2 1.3 2.6 4.1 4.5 0.0 4.8 3.4 10.9
        ];
end
