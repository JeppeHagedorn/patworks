function report = benchmarkGapRun(options)
    %benchmarkGapRun - Does the gap run of suggestRuns make false stops rarer?
    %   REPORT = benchmarkGapRun() makes simulated experiments with the run that
    %   fills the largest gap (option GapRun of patworks.doe.suggestRuns) and
    %   without it, on surfaces of the kinds used in the simulation study in which
    %   this run was chosen. None of these 96 surfaces was used for that choice.
    %   Surfaces, scatter, shifts between days and first runs are the same
    %   with and without it, so the two experiments of a problem are a pair. Not
    %   part of the test suite: all 576 experiments take some hours.
    %
    %   benchmarkGapRunData.json holds the 96 surfaces, their scatter and the
    %   shifts as numbers. Before the first experiment every surface is compared
    %   with values that the code of the study gave at a few settings; a
    %   difference of more than 1e-9 of a value is an error.
    %
    %   Options (default: everything):
    %       Kinds  - kinds of surface, each named with its number of factors:
    %                "quad2", "quad3", "quad4" (second order), "skew3", "skew4",
    %                "skew6" (yield of a middle product), "two2", "two3", "two5"
    %                (two peaks), "plateau3", "ridge3", "cat3" (two numbers and
    %                one category)
    %       Seeds  - whole numbers from 0 to 7, one surface each. Odd ones have a
    %                shift between days, standard deviation 10 % of the range
    %       Noise  - standard deviation of one run as a share of the range of the
    %                surface: 0.03, 0.05 and 0.1
    %       GapRun - true, false or both
    %
    %   One experiment: the first runs that suggestRuns proposes (6 to 14), then 6
    %   or 7 rounds of 3, every round a block of its own. The worthwhile gain is
    %   10 % of the range. The experiment goes on after advice to stop.
    %
    %   REPORT is a table with one row per experiment: Kind, NumPeaks, NumFactors,
    %   Noise, Seed, Shift, GapRun, NumRuns, Shortfall (% of the range between the
    %   true value of the setting recommended after all runs and the best one),
    %   StoppedAt (number of runs when stopping was first advised; NaN if it was
    %   not before the last round), StopShortfall (shortfall of the setting
    %   recommended then; the stop was false if it is above 10) and Seconds. Each
    %   row is printed as soon as it is there, in a line that begins with
    %   "SUGGESTRUNS gapstudy".
    %
    %   Example:
    %       addpath('tools')
    %       report = benchmarkGapRun(Kinds="two3", Seeds=0:1, Noise=0.05);
    %
    %   See also patworks.doe.suggestRuns, benchmarkSuggestRuns
    arguments
        options.Kinds (1,:) string {mustBeMember(options.Kinds, ["quad2", "quad3", "quad4", ...
            "skew3", "skew4", "skew6", "two2", "two3", "two5", "plateau3", "ridge3", "cat3"])} = ...
            ["quad2", "quad3", "quad4", "skew3", "skew4", "skew6", "two2", "two3", "two5", ...
            "plateau3", "ridge3", "cat3"]
        options.Seeds (1,:) double {mustBeInteger, mustBeInRange(options.Seeds, 0, 7)} = 0:7
        options.Noise (1,:) double {mustBeMember(options.Noise, [0.03 0.05 0.1])} = [0.03 0.05 0.1]
        options.GapRun (1,:) logical = [true false]
    end
    data = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), 'benchmarkGapRunData.json')));
    surfaces = data.Surfaces;
    for k = 1:numel(surfaces), checkSurface(surfaces(k)); end
    fprintf('SUGGESTRUNS all %d surfaces have the values of the study\n', numel(surfaces));

    rows = cell(0, 1);
    kinds = string({surfaces.Kind});
    for kind = options.Kinds
        for seed = options.Seeds
            surface = surfaces(kinds == kind & [surfaces.Seed] == seed);
            draws = data.Seeds([data.Seeds.Seed] == seed);
            for noise = options.Noise
                level = find(abs(data.Noise - noise) < 1e-9);
                scatter = noise*reshape(draws.Scatter(level, :), [], 1);
                shifts = draws.ShiftSD*reshape(draws.Shifts(level, :), [], 1);
                for gapRun = options.GapRun
                    started = tic;
                    [shortfall, stoppedAt, stopShortfall] = experiment(surface, scatter, shifts, gapRun);
                    row = table(kind, surface.NumPeaks, surface.NumFactors, noise, seed, ...
                        draws.ShiftSD, gapRun, surface.NumRuns, shortfall, stoppedAt, stopShortfall, ...
                        toc(started), VariableNames=["Kind", "NumPeaks", "NumFactors", "Noise", ...
                        "Seed", "Shift", "GapRun", "NumRuns", "Shortfall", "StoppedAt", ...
                        "StopShortfall", "Seconds"]);
                    fprintf(['SUGGESTRUNS gapstudy kind=%s peaks=%d factors=%d noise=%g seed=%d ' ...
                        'shift=%g gaprun=%d runs=%d shortfall=%.4f stopped=%g stopshortfall=%.4f ' ...
                        'seconds=%.1f\n'], kind, row.NumPeaks, row.NumFactors, noise, seed, ...
                        row.Shift, gapRun, row.NumRuns, shortfall, stoppedAt, stopShortfall, row.Seconds);
                    rows{end+1, 1} = row; %#ok<AGROW> half a minute of work each time
                end
            end
        end
    end
    report = vertcat(rows{:});
end

function [shortfall, stoppedAt, stopShortfall] = experiment(surface, scatter, shifts, gapRun)
    % First runs, then rounds of 3, each made on a day of its own. SCATTER has
    % one number per run in the order made, SHIFTS one per round.
    names = "X" + (1:surface.NumNumeric);
    types = repmat("continuous", 1, surface.NumNumeric);
    bounds = repmat([0 1], surface.NumNumeric, 1);
    levels = cell(1, surface.NumNumeric);
    if surface.NumLabels > 0
        names(end+1) = "Label";
        types(end+1) = "categorical";
        bounds(end+1, :) = NaN;
        levels{end+1} = "L" + (1:surface.NumLabels);
    end
    schema = patworks.doe.FactorSchema(names, Types=types, Bounds=bounds, Levels=levels);
    ask = {'Goals', "maximize", 'WorthwhileGain', 0.1, 'Round', false, 'IgnoreAdvice', true, ...
        'GapRun', gapRun};

    plan = patworks.doe.addRuns(schema, patworks.doe.suggestRuns(schema, [], ask{:}));
    if height(plan.PhysicalRuns) ~= surface.NumFirst
        error('benchmarkGapRun:FirstRuns', 'suggestRuns begins with %d runs here, the study with %d.', ...
            height(plan.PhysicalRuns), surface.NumFirst);
    end
    [stoppedAt, stopShortfall] = deal(NaN);
    while true
        number = height(plan.PhysicalRuns);
        y = trueValues(surface, schema, plan.PhysicalRuns) + scatter(1:number) + ...
            reshape(shifts(plan.RoundNumber), [], 1);
        isLast = number >= surface.NumRuns;
        next = patworks.doe.suggestRuns(plan, y, ask{:}, NumRuns=3*~isLast);
        shortfall = 100*(1 - trueValues(surface, schema, next.Best.Setting));
        if isLast, return; end
        if next.Stop.Advised && isnan(stoppedAt)
            stoppedAt = number;
            stopShortfall = shortfall;
        end
        plan = patworks.doe.addRuns(plan, next);
    end
end

function value = trueValues(surface, schema, runs)
    % From 0 to 1 over the region.
    u = table2array(schema.encode(runs));
    isNumber = schema.Types == "continuous";
    u(:, isNumber) = (u(:, isNumber) + 1)/2;
    value = (valuesOf(surface.Shape, u) - surface.Low)/(surface.High - surface.Low);
end

function checkSurface(surface)
    % The first two settings are where the study found the highest and the lowest value.
    known = surface.Check;
    values = valuesOf(surface.Shape, known.Settings);
    scaled = (values - surface.Low)/(surface.High - surface.Low);
    if any(abs(values - known.Values) > 1e-9*abs(known.Values)) || ...
            abs(values(1) - surface.High) > 1e-9*abs(surface.High) || ...
            abs(values(2) - surface.Low) > 1e-9*abs(surface.Low) || ...
            any(abs(scaled - known.Scaled) > 1e-9)
        error('benchmarkGapRun:Surface', ...
            'Surface %s, seed %d, does not have the values of the study.', surface.Kind, surface.Seed);
    end
end

function value = valuesOf(shape, u)
    % U has one row per setting: numbers from 0 to 1, then the number of the label.
    row = @(values) reshape(values, 1, []);
    switch shape.Type
        case 'quad'                              % second-order surface
            apart = 2*u - 1 - row(shape.Top);
            value = -sum((apart*shape.Curvature).*apart, 2);
        case 'ridge'                             % curved ridge
            x = 2*u - 1;
            along = x(:, shape.Along);
            off = x(:, shape.Across) - (shape.At + shape.Slope*along + shape.Bend*(along.^2 - 0.3));
            rest = x(:, shape.Rest).^2*reshape(shape.Weights(shape.Rest), [], 1);
            value = exp(-5*off.^2 - 0.4*(along - shape.Best).^2 - rest);
        case 'skew'                              % A gives B gives C: yield of B
            x = 2*u(:, shape.Order) - 1;
            heat = x(:, 1);
            first = shape.FirstRate + shape.FirstHeat*heat;
            second = shape.SecondRate + shape.SecondHeat*heat;
            if size(x, 2) > 2, first = first + shape.Catalyst*x(:, 3); end
            if size(x, 2) > 3, second = second + shape.Solvent*(x(:, 4) - shape.SolventAt).^2; end
            for k = 5:size(x, 2), first = first - shape.Weak(k)*x(:, k); end
            first = exp(first)./(1 + exp(6*(heat - shape.Dies)));
            second = exp(second)*1.0001;
            time = 0.15 + 2.85*u(:, shape.Order(2));
            value = first./(first - second).*(exp(-second.*time) - exp(-first.*time));
        case 'plateau'                           % flat top with S-shaped edges
            value = 1 + u*shape.Lean;
            for k = row(shape.Active)
                value = value./(1 + exp(-shape.Side(k)*shape.Steep(k)*(u(:, k) - shape.At(k))));
            end
        case 'two'                               % two peaks
            x = u(:, shape.Active);
            value = exp(-sum(((x - row(shape.First))./row(shape.FirstWidth)).^2, 2)) + ...
                shape.Height*exp(-sum(((x - row(shape.Second))./row(shape.SecondWidth)).^2, 2)) + ...
                u*shape.Lean;
        case 'cat'                               % a level and a moved optimum per label
            label = u(:, end);
            moved = u(:, 1:end-1) + shape.Move(label, :);
            value = valuesOf(shape.Base, min(max(moved, 0), 1)) + reshape(shape.Level(label), [], 1);
        otherwise
            error('benchmarkGapRun:Surface', 'Unknown surface %s.', shape.Type);
    end
end
