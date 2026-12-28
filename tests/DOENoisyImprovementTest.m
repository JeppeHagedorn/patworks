classdef DOENoisyImprovementTest < matlab.unittest.TestCase
    %DOENoisyImprovementTest - Check the search for the next runs
    %   Reference values come from doe_suggest_runs_reference.json, written by an
    %   independent Python implementation with full matrices, from plain draws
    %   with direct formulas in this file, or from dense grids.
    properties (TestParameter)
        Case = struct('blocks', 1, 'category', 2)
        Goal = {'target', 'maximizeWithLimit', 'targetWithLimit', 'onlyLimits', 'twoGoals'}
        Drawn = {'maximize', 'minimize', 'target', 'limit', 'twoGoals'}
    end
    properties
        Reference
        Data                                     % a small experiment, see smallExperiment
    end
    methods (TestClassSetup)
        function addProject(testCase)
            folder = fileparts(mfilename('fullpath'));
            root = fileparts(folder);
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'examples')));
            testCase.Reference = jsondecode(fileread( ...
                fullfile(folder, 'fixtures', 'doe_suggest_runs_reference.json')));
            testCase.Data = smallExperiment();
        end
    end
    methods (Test)
        % --- Improvement ----------------------------------------------------
        function logImprovement(testCase)
            values = testCase.Reference.LogImprovement;      % 2-by-n: z and 60-digit values
            found = patworks.doe.internal.logImprovement(values(1, :));
            testCase.verifyEqual(found, values(2, :), RelTol=1e-14);
            % Rounding must not give a complex number near the change of formula.
            z = -logspace(log10(5e6), log10(6e7), 200000).';
            found = patworks.doe.internal.logImprovement(z);
            testCase.verifyTrue(isreal(found) && all(isfinite(found)));
            testCase.verifyLessThan(diff(found), 0);
            testCase.verifyEqual(patworks.doe.internal.logImprovement(50), log(50), RelTol=1e-14);
            testCase.verifySize(patworks.doe.internal.logImprovement(zeros(0, 3)), [0 3]);
        end
        function responseGivenTheRuns(testCase, Case)
            % The reference also uses the results; they say nothing more.
            item = testCase.Reference.Cases(Case);
            for r = 1:2
                [drawn, expected, scale] = referenceDraws(item, r);
                [average, deviation] = patworks.doe.internal.givenDraws( ...
                    drawn, item.New, columnsOf(item.NewLabels, 5));
                testCase.verifySize(deviation, [5 3]);
                testCase.verifyEqual(average, expected.Average, AbsTol=1e-8*scale);
                testCase.verifyEqual(deviation(:, drawn.Column), expected.Deviation, AbsTol=1e-10*scale);
                % At the runs: the values themselves.
                [average, deviation] = patworks.doe.internal.givenDraws(drawn, drawn.Unit, drawn.Labels);
                testCase.verifyEqual(average, drawn.Values.', AbsTol=1e-7*scale);
                testCase.verifyLessThan(deviation, 1e-5*scale);
            end
        end
        function improvementOfOneResponse(testCase, Case)
            item = testCase.Reference.Cases(Case);
            for r = 1:2
                [drawn, expected] = referenceDraws(item, r);
                labels = columnsOf(item.NewLabels, 5);
                testCase.verifyEqual(patworks.doe.internal.noisyImprovement(drawn, 1, item.New, labels), ...
                    expected.LogGainMaximize, RelTol=1e-8);
                testCase.verifyEqual(patworks.doe.internal.noisyImprovement(drawn, -1, item.New, labels), ...
                    expected.LogGainMinimize, RelTol=1e-8);
            end
        end
        function improvementOfGoals(testCase, Case, Goal)
            item = testCase.Reference.Cases(Case);
            expected = item.Goals.(Goal);
            goals = referenceGoals(item, Goal);
            drawn = {referenceDraws(item, 1), referenceDraws(item, 2)};
            values = {drawn{1}.Values, drawn{2}.Values};
            if goals.Main > 0 && any(goals.Limited)
                best = patworks.doe.internal.goalValue(goals, 1, values{1});
                goals.Floor = min(best, [], 'all') - 0.2*goals.Scale;
            end
            reference = max(patworks.doe.internal.scoreOfDraws(goals, values), [], 2);
            testCase.verifyEqual(reference, expected.Best, AbsTol=1e-12);
            task = struct('IsClosed', false, 'Drawn', {drawn}, 'Normals', item.Goals.Normals, ...
                'Goals', goals, 'Reference', reference.', ...
                'CutsAtZero', ~ismember(string(Goal), ["target", "onlyLimits"]));
            [score, gain] = patworks.doe.internal.scoreImprovement( ...
                task, item.New, columnsOf(item.NewLabels, 5));
            testCase.verifyEqual(score, expected.Score, AbsTol=1e-6);
            testCase.verifyEqual(gain, expected.Gain, AbsTol=1e-7*goals.Scale);
        end
        function improvementAgainstPlainDraws(testCase, Drawn)
            % The gain by definition: 100,000 draws of the true responses at the
            % runs and at one new setting, from explicit inverses.
            data = testCase.Data;
            fits = data.Model.Processes;
            new = [0.45 0.55; 0.6 0.35; 0.95 0.9];
            average = patworks.doe.internal.processPrediction(fits, new, zeros(3, 0), 0);
            options = struct('Goals', ["maximize", "none"], 'Limits', [], 'Targets', [], 'Importance', []);
            switch Drawn
                case 'minimize'
                    options.Goals(1) = "minimize";
                case 'target'
                    options.Goals(1) = "target";     % the mean is on target at the first setting
                    options.Targets = [average(1, 1), NaN];
                case 'limit'
                    options.Goals(2) = "limit";
                    options.Limits = [-Inf Inf; -Inf average(1, 2)];
                case 'twoGoals'
                    options.Goals = ["maximize", "minimize"];
                    options.Importance = [2 1];
            end
            goals = goalsFor(data, options);
            % Eleven runs and one more without a result.
            unit = [(data.Model.CodedRuns + 1)/2; 0.5 0.5];
            labels = zeros(size(unit, 1), 0);
            task = patworks.doe.internal.prepareImprovement(fits, goals, unit, labels, 16000);
            testCase.verifyEqual(task.IsClosed, ismember(string(Drawn), ["maximize", "minimize"]));
            [score, gain] = patworks.doe.internal.scoreImprovement(task, new, zeros(3, 0));
            if task.IsClosed, testCase.verifyEqual(gain, exp(score)); end
            stream = RandStream('mrg32k3a', 'Seed', 11);
            for row = 1:3
                [expected, spread] = plainGain(fits, task.Goals, unit, new(row, :), stream, 100000);
                testCase.verifyEqual(gain(row), expected, ...
                    AbsTol=4*spread*sqrt(1/100000 + 1/16000) + 1e-3*goals.Scale);
            end
        end
        function hugeImprovementIsFinite(testCase)
            % A step of 1e4 and more, and a setting without any uncertainty.
            data = testCase.Data;
            goals = goalsFor(data, struct('Goals', ["maximize", "limit"], ...
                'Limits', [-Inf Inf; -Inf 100], 'Targets', [], 'Importance', []));
            unit = (data.Model.CodedRuns + 1)/2;
            task = patworks.doe.internal.prepareImprovement(data.Model.Processes, goals, ...
                unit, zeros(11, 0), 256);
            task.Reference(:) = -200;
            [score, gain] = patworks.doe.internal.scoreImprovement(task, [unit(3, :); 0.1 0.9], zeros(2, 0));
            testCase.verifyTrue(all(isfinite([score; gain])));
            testCase.verifyGreaterThan(score, log(1.9e4));
            task.Reference(:) = 1e4;
            score = patworks.doe.internal.scoreImprovement(task, unit, zeros(11, 0));
            testCase.verifyTrue(all(isfinite(score)));
        end
        function oneMoreRunLeavesTheDraws(testCase)
            data = testCase.Data;
            fit = data.Model.Processes(1);
            unit = [(data.Model.CodedRuns + 1)/2; 0.5 0.5];
            for equalSets = [true false]
                more = patworks.doe.internal.conditionOnDraws(fit, unit, zeros(12, 0), 256, 3, equalSets);
                fewer = patworks.doe.internal.conditionOnDraws(fit, unit(1:11, :), zeros(11, 0), ...
                    256, 3, equalSets);
                testCase.verifyEqual(more.Values(:, 1:11), fewer.Values, AbsTol=1e-3*fit.Scale);
                testCase.verifyEqual(sum(more.Weight), 1, AbsTol=1e-12);
                testCase.verifyEqual(more.Column, fewer.Column);
            end
            % Equal numbers of draws per set carry the weights of the sets.
            equal = patworks.doe.internal.conditionOnDraws(fit, unit, zeros(12, 0), 256, 3, true);
            testCase.verifyEqual(accumarray(equal.Column, equal.Weight), fit.Weight, AbsTol=1e-12);
            % Next to a run under way there is little left to gain.
            goals = goalsFor(data, struct('Goals', ["maximize", "none"], ...
                'Limits', [], 'Targets', [], 'Importance', []));
            before = patworks.doe.internal.prepareImprovement(data.Model.Processes, goals, ...
                unit(1:11, :), zeros(11, 0), 256);
            after = patworks.doe.internal.prepareImprovement(data.Model.Processes, goals, ...
                unit, zeros(12, 0), 256);
            [~, gain] = patworks.doe.internal.scoreImprovement(before, [0.51 0.5], zeros(1, 0));
            [~, left] = patworks.doe.internal.scoreImprovement(after, [0.51 0.5], zeros(1, 0));
            testCase.verifyLessThan(left, 0.5*gain);
        end

        % --- Goals ----------------------------------------------------------
        function scoreEqualsFindBestSetting(testCase)
            % A draw that equals the prediction has the score of findBestSetting,
            % and the scales of several goals are the same.
            data = testCase.Data;
            limits = [-Inf Inf; -Inf 2.2];
            options = struct('Goals', ["maximize", "minimize"], 'Limits', limits, ...
                'Targets', [], 'Importance', [1 3]);
            goals = goalsFor(data, options);
            best = patworks.doe.findBestSetting(data.Model, Goals=options.Goals, Limits=limits, ...
                Importance=options.Importance);
            testCase.verifyEqual(goals.Ends, best.ScaleEnds, RelTol=1e-3);
            testCase.verifyEqual(goals.Range, best.ResponseRange, RelTol=1e-9);
            coded = [-0.9 0.2; 0.1 0.3; 0.4 -0.1; 0.8 0.9; -0.2 -0.7];
            fitted = patworks.doe.internal.responseModels(data.Model, 0.95);
            predicted = patworks.doe.internal.predictResponses(fitted, coded);
            expected = patworks.doe.internal.goalScore(fitted, goals, coded, 0);
            found = patworks.doe.internal.scoreOfDraws(goals, {predicted(:, 1), predicted(:, 2)});
            testCase.verifyEqual(found, expected, AbsTol=1e-12);
            testCase.verifyLessThan(min(found), 0);  % one of them breaks the limit
        end
        function goalsOfAConstantResponse(testCase)
            data = testCase.Data;
            y = [data.Model.Y(:, 1), repmat(5, 11, 1)];
            model = patworks.doe.GaussianProcessModel(data.Factors, data.Model.Runs, y);
            for limit = [6 4]
                goals = patworks.doe.internal.goalSettings(struct('Goals', ["maximize", "limit"], ...
                    'Limits', [-Inf Inf; -Inf limit], 'Targets', [], 'Importance', []), 2);
                goals = patworks.doe.internal.processGoals(model.Processes, goals, data.Space, model.CodedRuns);
                testCase.verifyEqual(goals.OutOfReach, [false, limit == 4]);
                testCase.verifyEqual(goals.Range(2), 0);
                testCase.verifyEqual([goals.Main, goals.Scale], [1, std(y(:, 1))], RelTol=1e-12);
                % The limit then plays no part in the search.
                unit = (model.CodedRuns + 1)/2;
                task = patworks.doe.internal.prepareImprovement(model.Processes, goals, unit, zeros(11, 0), 256);
                testCase.verifyTrue(task.IsClosed);
                testCase.verifyEqual(patworks.doe.internal.limitChance( ...
                    model.Processes, goals, unit, zeros(11, 0), false), ones(11, 1));
            end
        end

        % --- The factors of a search ----------------------------------------
        function heldFactorsAndLevels(testCase)
            schema = patworks.doe.FactorSchema(["T", "Flow", "Resin"], ...
                Types=["continuous", "continuous", "categorical"], Bounds=[40 80; 1 5; NaN NaN], ...
                Levels={[40 50 65 80], [], ["P", "Q", "R"]});
            condition = @(runs) runs.T + 10*runs.Flow <= 100 & ismember(runs.Resin, ["P", "Q"]);
            space = patworks.doe.internal.searchFactors(schema, condition, struct('Resin', 'Q'), true);
            testCase.verifyEqual(space.IsFree, [false true false]);
            testCase.verifyEqual(space.Schema.Types, ["categorical", "continuous", "categorical"]);
            runs = space.toRuns(space.Schema.decode(array2table(space.Sample, ...
                VariableNames=cellstr(schema.Names))));
            testCase.verifyEqual(unique(runs.T), [40; 50; 65; 80]);
            testCase.verifyEqual(unique(runs.Resin), "Q");
            testCase.verifyTrue(all(runs.T + 10*runs.Flow <= 100));
            testCase.verifyEqual(space.toCoded(space.Sample), table2array(schema.encode(runs)), AbsTol=1e-12);
            [codes, inside] = space.toCodes([0.25 0 2; 0.25 0 1; 0.3 0 2; 0.25 1.02 2]);
            testCase.verifyEqual(inside, [true; false; false; false]);
            testCase.verifyEqual(codes(1, :), [3 0 1], AbsTol=1e-12);
            % A numeric factor at a value between its levels, from a table.
            space = patworks.doe.internal.searchFactors(schema, [], table(47.5, VariableNames="T"), false);
            testCase.verifyEqual(space.toCoded([1 0.5 3]), [-0.625 0.5 3], AbsTol=1e-12);
            % Every factor held: one setting is left.
            space = patworks.doe.internal.searchFactors(schema, [], ...
                struct('T', 60, 'Flow', 3, 'Resin', "R"), false);
            testCase.verifyEqual(space.toCoded(space.Sample), [0 0 3], AbsTol=1e-12);
            testCase.verifyEqual(space.toRuns(space.Schema.decode(array2table(space.Grid, ...
                VariableNames=cellstr(schema.Names)))), table(60, 3, "R", VariableNames=schema.Names));
            % Nothing restricted: the schema itself.
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            testCase.verifyEqual(space.Schema, schema);
            testCase.verifyEqual(space.toCoded([0.1 0.2 3]), [0.1 0.2 3]);
        end
        function wrongSearchFactors(testCase)
            schema = patworks.doe.FactorSchema(["T", "A", "B", "Resin"], ...
                Types=["continuous", "mixture", "mixture", "categorical"], ...
                Bounds=[40 80; 0 1; 0 1; NaN NaN], Levels={[], [], [], ["P", "Q"]});
            wrong = {struct('Speed', 3), struct('A', 0.2), struct('T', 90), struct('T', [50 60]), ...
                struct('T', "50"), struct('Resin', "Z"), struct('Resin', 1), "T", ...
                table([50; 60], VariableNames="T")};
            for k = 1:numel(wrong)
                testCase.verifyError(@() patworks.doe.internal.searchFactors(schema, [], wrong{k}, false), ...
                    'patworks:doe:SearchFactors');
            end
            wrong = {true, "T", "A", "Speed", 3};    % T has no levels
            for k = 1:numel(wrong)
                testCase.verifyError(@() patworks.doe.internal.searchFactors(schema, [], [], wrong{k}), ...
                    'patworks:doe:SearchFactors');
            end
            testCase.verifyError(@() patworks.doe.internal.searchFactors(schema, @(runs) runs.T > 90, [], false), ...
                'patworks:doe:NoFeasibleRuns');
        end

        % --- The search -----------------------------------------------------
        function nextRunAgainstADenseGrid(testCase)
            data = testCase.Data;
            fits = data.Model.Processes;
            runs = data.Model.CodedRuns;
            [first, second] = ndgrid(linspace(-1, 1, 101));
            grid = [first(:), second(:)];
            none = zeros(size(grid, 1), 0);
            options = struct('Goals', ["minimize", "none"], 'Limits', [], 'Targets', [], 'Importance', []);
            for withLimit = [false true]
                if withLimit
                    options.Goals = ["maximize", "limit"];
                    options.Limits = [-Inf Inf; -Inf 2];
                end
                goals = goalsFor(data, options);
                found = patworks.doe.internal.searchRuns(fits, goals, data.Space, runs, 1, Best=[0 0]);
                task = patworks.doe.internal.prepareImprovement(fits, goals, (runs + 1)/2, zeros(11, 0), 256);
                score = patworks.doe.internal.scoreImprovement(task, (grid + 1)/2, none);
                testCase.verifyGreaterThanOrEqual(found.Score, max(score) - 1e-3);
                testCase.verifyEqual(found.Score, patworks.doe.internal.scoreImprovement( ...
                    task, (found.Coded + 1)/2, zeros(1, 0)), AbsTol=1e-9);
                testCase.verifyEqual(found.Settings, data.Factors.decode( ...
                    array2table(found.Coded, VariableNames=["T", "Time"])));
                testCase.verifyEqual(found.NumEvaluated > 1000, true);
            end
        end
        function noRepeatWhileSomethingElsePromisesMore(testCase)
            % Late in an experiment: 19 runs that scatter little, the best one made
            % six times. A repeat gains nothing, other settings still gain a little.
            schema = testCase.Data.Factors;
            space = testCase.Data.Space;
            [first, second] = ndgrid([-0.9 0 0.9]);
            coded = [first(:), second(:); repmat([0.12 0.04], 6, 1); -0.5 0.5; 0.5 -0.5; 0.2 0.2; 0 -0.1];
            runs = schema.decode(array2table(coded, VariableNames=schema.Names));
            y = [90 - 20*(coded(:, 1) - 0.1).^2 - 15*(coded(:, 2) - 0.02).^2 + ...
                6*coded(:, 1).*coded(:, 2) + 0.03*sin(40*(1:19).'), ...
                1 + coded(:, 1) + 0.3*coded(:, 2) + 0.004*cos(31*(1:19).')];
            model = patworks.doe.GaussianProcessModel(schema, runs, y);
            fits = model.Processes;
            [first, second] = ndgrid(linspace(0, 1, 101));
            grid = [first(:), second(:)];
            step = patworks.doe.internal.roundingStep(schema, []);
            options = struct('Goals', ["maximize", "limit"], 'Limits', [-Inf Inf; -Inf 2], ...
                'Targets', [], 'Importance', []);
            for goal = ["maximize", "target"]
                if goal == "target"
                    options.Goals = ["target", "none"];
                    options.Limits = [];
                    options.Targets = [90 NaN];
                end
                goals = patworks.doe.internal.goalSettings(options, 2);
                goals = patworks.doe.internal.processGoals(fits, goals, space, model.CodedRuns);
                found = patworks.doe.internal.searchRuns(fits, goals, space, model.CodedRuns, 1, ...
                    Best=[0.12 0.04], Step=step);
                task = patworks.doe.internal.prepareImprovement(fits, goals, ...
                    (unique(coded, 'rows', 'stable') + 1)/2, zeros(14, 0), 256);
                [~, gain] = patworks.doe.internal.scoreImprovement(task, grid, zeros(101^2, 0));
                testCase.verifyNotEqual(found.Kind, "repeat", goal);
                % Rounding to a hundredth of the range costs a part of the gain.
                testCase.verifyGreaterThan(found.Gain, 0.5*max(gain), goal);
            end
        end
        function severalRunsWithEveryRestriction(testCase)
            % A category held, a factor on its levels, a condition, a failed run
            % where the best next run would be, and rounding.
            schema = patworks.doe.FactorSchema(["T", "Time", "Resin"], ...
                Types=["continuous", "continuous", "categorical"], Bounds=[40 80; 10 60; NaN NaN], ...
                Levels={[40 50 60 70 80], [], ["P", "Q"]});
            [t, time] = ndgrid([40 60 80], [10 25 45 60]);
            runs = table(t(:), time(:), repmat(["P"; "Q"], 6, 1), VariableNames=schema.Names);
            y = 50 + 20*sin(runs.T/18) - 0.01*(runs.Time - 42).^2 + 3*(runs.Resin == "Q");
            model = patworks.doe.GaussianProcessModel(schema, runs, y);
            condition = @(runs) runs.T + runs.Time <= 125;
            space = patworks.doe.internal.searchFactors(schema, condition, struct('Resin', "Q"), "T");
            whole = patworks.doe.internal.searchFactors(schema, condition, [], "T");
            goals = patworks.doe.internal.goalSettings(struct('Goals', "minimize", 'Limits', [], ...
                'Targets', [], 'Importance', []), 1);
            goals = patworks.doe.internal.processGoals(model.Processes, goals, whole, model.CodedRuns);
            step = patworks.doe.internal.roundingStep(space.Schema, [NaN 0.5 NaN]);
            free = patworks.doe.internal.searchRuns(model.Processes, goals, space, model.CodedRuns, 1, ...
                Best=[0 0 1], Step=step);
            calls = 0;
            found = patworks.doe.internal.searchRuns(model.Processes, goals, space, model.CodedRuns, 3, ...
                Best=[0 0 1], Step=step, Failed=free.Coded, ProgressFcn=@report);
            testCase.verifySize(found.Settings, [3 3]);
            testCase.verifyTrue(all(ismember(found.Settings.T, [40 50 60 70 80])));
            testCase.verifyEqual(found.Settings.Time, round(2*found.Settings.Time)/2);
            testCase.verifyEqual(found.Settings.Resin, repmat("Q", 3, 1));
            testCase.verifyTrue(all(condition(found.Settings)));
            apart = abs(found.Coded(:, 1:2) - free.Coded(1:2))/2;
            testCase.verifyGreaterThan(max(apart, [], 2), 0.02);
            testCase.verifyEqual(size(unique(found.Coded, 'rows'), 1), 3);
            testCase.verifyEqual(table2array(schema.encode(found.Settings)), found.Coded, AbsTol=1e-12);
            testCase.verifyGreaterThan(found.Gain, 0);
            testCase.verifyEqual(found.LimitChance, ones(3, 1));
            testCase.verifyEqual(found.Kind, repmat("explore", 3, 1));   % another label than Best
            testCase.verifyEqual(found.Farthest, repmat("Resin", 3, 1));
            testCase.verifyGreaterThan(calls, 10);
            testCase.verifyEqual(free.Kind, "explore");

            function stop = report(info)
                calls = calls + 1;
                testCase.assertEqual(string(fieldnames(info)), ["Phase"; "Run"; "NumRuns"; "Step"]);
                testCase.assertTrue(info.Phase == "search" && info.Run <= 3 && info.NumRuns == 3);
                stop = false;
            end
        end
        function repeatsAndNeighbors(testCase)
            % With two labels only, every run is a repeat.
            schema = patworks.doe.FactorSchema("Resin", Types="categorical", Levels={["P", "Q"]});
            runs = table(["P"; "Q"; "P"; "Q"; "P"; "Q"], VariableNames="Resin");
            model = patworks.doe.GaussianProcessModel(schema, runs, [1; 2; 1.4; 1.9; 0.8; 2.3]);
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            goals = patworks.doe.internal.goalSettings(struct('Goals', "maximize", 'Limits', [], ...
                'Targets', [], 'Importance', []), 1);
            goals = patworks.doe.internal.processGoals(model.Processes, goals, space, model.CodedRuns);
            found = patworks.doe.internal.searchRuns(model.Processes, goals, space, model.CodedRuns, 2, Best=2);
            testCase.verifyEqual(found.Kind, ["repeat"; "repeat"]);
            % Nor is there a gap to fill; the last run is searched like the others.
            other = patworks.doe.internal.searchRuns(model.Processes, goals, space, model.CodedRuns, 2, ...
                Best=2, GapRun=true);
            testCase.verifyEqual(other, found);
            % 15 % of the range in every factor, and the same labels.
            near = patworks.doe.internal.nearRuns([0.5 0.5; 0.65 0.35; 0.66 0.5; 0.5 0.5], [1; 1; 1; 2], ...
                [0.5 0.5], 1, 0.15);
            testCase.verifyEqual(near, [true; true; false; false]);
            testCase.verifyEqual(patworks.doe.internal.nearRuns([0.5; 0.6], zeros(2, 0), ...
                zeros(0, 1), zeros(0, 0), 0.1), [false; false]);
        end
        function sameAnswerAndNoGlobalNumbers(testCase)
            data = testCase.Data;
            goals = goalsFor(data, struct('Goals', ["maximize", "limit"], ...
                'Limits', [-Inf Inf; -Inf 2], 'Targets', [], 'Importance', []));
            before = RandStream.getGlobalStream().State;
            search = @() patworks.doe.internal.searchRuns(data.Model.Processes, goals, data.Space, ...
                data.Model.CodedRuns, 2, Best=[0 0], MaxRounds=12);
            first = search();
            testCase.verifyEqual(search(), first);
            testCase.verifyEqual(RandStream.getGlobalStream().State, before);
        end
        function stoppingTheSearch(testCase)
            data = testCase.Data;
            goals = goalsFor(data, struct('Goals', ["maximize", "none"], ...
                'Limits', [], 'Targets', [], 'Importance', []));
            search = @(f) patworks.doe.internal.searchRuns(data.Model.Processes, goals, data.Space, ...
                data.Model.CodedRuns, 1, Best=[0 0], ProgressFcn=f);
            testCase.verifyError(@() search(@(info) info.Step == 2), 'patworks:doe:SearchStopped');
            testCase.verifyError(@() search(@(info) 1), 'patworks:doe:ProgressFcn');
            testCase.verifyError(@() search("none"), 'patworks:doe:ProgressFcn');
            % directSearch itself: one call per round, and the same result.
            schema = patworks.doe.FactorSchema(["x", "y"]);
            objective = @(p) -(p(:, 1) - 0.3).^2 - p(:, 2).^2;
            points = [0 0; 0.5 0.5; -0.5 0.2];
            rounds = zeros(1, 0);
            plain = patworks.doe.internal.directSearch(schema, objective, points);
            result = patworks.doe.internal.directSearch(schema, objective, points, ProgressFcn=@count);
            testCase.verifyEqual(result, plain);
            testCase.verifyEqual(rounds, 1:plain.NumRounds);

            function stop = count(info)
                rounds(end+1) = info.Round;
                stop = false;
            end
        end

        % --- The run in the largest gap -------------------------------------
        function largestGapByTryingEverySetting(testCase)
            % Forty settings of three factors; each of them is tried in a loop.
            schema = patworks.doe.FactorSchema(["T", "Time", "Resin"], ...
                Types=["continuous", "continuous", "categorical"], Bounds=[40 80; 10 60; NaN NaN], ...
                Levels={[], [], ["P", "Q"]});
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            space.Sample = space.Sample(1:40, :);
            runs = [-0.9 -0.8 1; 0.9 0.7 1; 0.1 0 2; -0.7 0.9 2; 0.8 -0.9 1; 0.1 0 2];
            left = distanceLeft(space.Sample, runs);
            [~, best] = min(left);
            [setting, coded] = patworks.doe.internal.gapRun(space, runs);
            testCase.verifyEqual(coded, space.Sample(best, :), AbsTol=1e-12);
            testCase.verifyEqual(table2array(schema.encode(setting)), coded, AbsTol=1e-12);
            % A run failed there: 2 % of the range around it are left out.
            failed = space.Sample(best, :) + [0.03 0 0];
            left = distanceLeft(space.Sample, [runs; failed]);
            isNear = all(abs(space.Sample - failed) <= [0.04 0.04 0] + 1e-9, 2);
            testCase.assertTrue(isNear(best));
            left(isNear) = Inf;
            [~, best] = min(left);
            [~, coded] = patworks.doe.internal.gapRun(space, [runs; failed], Failed=failed);
            testCase.verifyEqual(coded, space.Sample(best, :), AbsTol=1e-12);
        end
        function gapRunKeepsEveryRestriction(testCase)
            % A label held, a factor on its levels, a condition, and rounding.
            schema = patworks.doe.FactorSchema(["T", "Time", "Resin"], ...
                Types=["continuous", "continuous", "categorical"], Bounds=[40 80; 10 60; NaN NaN], ...
                Levels={[40 50 60 70 80], [], ["P", "Q"]});
            condition = @(runs) runs.T + runs.Time <= 125;
            space = patworks.doe.internal.searchFactors(schema, condition, struct('Resin', "Q"), "T");
            step = patworks.doe.internal.roundingStep(space.Schema, [NaN 0.5 NaN]);
            runs = [-1 -1 2; 0 -0.4 2; 1 0.5 1; -0.5 0.9 2; 1 -0.8 2];
            sample = space.toCoded(space.Sample(1:2000, :));
            [~, best] = min(distanceLeft(sample, runs));
            [setting, coded] = patworks.doe.internal.gapRun(space, runs, Step=step);
            testCase.verifyEqual(coded([1 3]), sample(best, [1 3]), AbsTol=1e-12);
            testCase.verifyEqual(coded(2), sample(best, 2), AbsTol=0.02 + 1e-9);   % one step
            testCase.verifyEqual(setting.Time, round(2*setting.Time)/2);
            testCase.verifyTrue(ismember(setting.T, 40:10:80) && setting.Resin == "Q" && condition(setting));
            testCase.verifyEqual(table2array(schema.encode(setting)), coded, AbsTol=1e-12);
        end
        function gapRunIsNoRepeat(testCase)
            % The settings that can be set are 0, 0.5 and 1. The largest gap lies
            % between two of the runs, but every setting in it is rounded to a run.
            schema = patworks.doe.FactorSchema("x", Bounds=[0 1]);
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            step = patworks.doe.internal.roundingStep(space.Schema, 0.5);
            gap = @(x, failed) patworks.doe.internal.gapRun(space, 2*x - 1, Failed=2*failed - 1, Step=step);
            none = zeros(0, 1);
            testCase.verifyEqual(gap([0; 0.5; 0.95], none), table(1, VariableNames="x"));
            testCase.verifyEmpty(gap([0; 0.5; 1], none));
            testCase.verifyEmpty(gap([0; 0.5; 0.99], 0.99));       % next to a failed run
            % Without rounding it is the middle of the gap, about.
            [~, coded] = patworks.doe.internal.gapRun(space, [-1; -0.2; 1]);
            testCase.verifyEqual(coded, 0.4, AbsTol=0.1);
            % Too narrow a region for a sample: far from the runs.
            schema = patworks.doe.FactorSchema(["x", "y"], Bounds=[0 1; 0 1]);
            space = patworks.doe.internal.searchFactors(schema, @(t) abs(t.x - t.y) < 1e-6, [], false);
            testCase.verifyFalse(space.IsUniform);
            [~, coded] = patworks.doe.internal.gapRun(space, [-1 -1; 1 1]);
            testCase.verifyEqual(coded, [0 0], AbsTol=1e-12);
            testCase.verifyEmpty(patworks.doe.internal.gapRun(space, [-1 -1; 1 1; 0 0]));
            % Failed runs at all three settings of its grid: no error, no setting.
            failed = [-1 -1; 0 0; 1 1];
            [setting, coded] = patworks.doe.internal.gapRun(space, [failed; 0.4 0.4], Failed=failed);
            testCase.verifyEmpty(setting);
            testCase.verifySize(coded, [0 2]);
        end
        function gapAtTheLastLevelOfTheLastFactor(testCase)
            % 3125 combinations of levels. The runs leave out the highest level of
            % the last factor, which stands at the end of the grid.
            schema = patworks.doe.FactorSchema(["A", "B", "C", "D", "E"], ...
                Bounds=repmat([0 4], 5, 1), Levels=repmat({0:4}, 1, 5));
            space = patworks.doe.internal.searchFactors(schema, [], [], true);
            testCase.verifySize(space.Sample, [3125 5]);
            testCase.verifyEqual(sortrows(space.Sample), sortrows(space.Grid));
            again = patworks.doe.internal.searchFactors(schema, [], [], true);
            testCase.verifyEqual(again.Sample, space.Sample);
            [a, b, c, d, e] = ndgrid([0 2 4], [0 2 4], [0 2 4], [0 2 4], [0 2]);
            runs = [a(:), b(:), c(:), d(:), e(:)]/2 - 1;
            setting = patworks.doe.internal.gapRun(space, runs);
            testCase.verifyEqual(setting.E, 4);
            % The first runs reach it too.
            first = patworks.doe.internal.startRuns(space, 20, zeros(0, 5));
            testCase.verifyEqual(max(first.E), 4);
            % The same for a grid that stands in for a region too thin to sample.
            schema = patworks.doe.FactorSchema(["A", "B", "C", "D", "E", "x", "y"], ...
                Bounds=[repmat([0 4], 5, 1); 0 1; 0 1], Levels=[repmat({0:4}, 1, 5), {[0 1], [0 1]}]);
            space = patworks.doe.internal.searchFactors(schema, ...
                @(t) t.x == 0 & t.y == 0, [], false);
            testCase.verifyFalse(space.IsUniform);
            testCase.verifySize(space.Sample, [3125 7]);
            testCase.verifyEqual(max(space.Sample(1:2000, 5)), 1);
        end
        function lastRunOfARoundFillsTheGap(testCase)
            data = testCase.Data;
            fits = data.Model.Processes;
            runs = data.Model.CodedRuns;
            goals = goalsFor(data, struct('Goals', ["maximize", "none"], ...
                'Limits', [], 'Targets', [], 'Importance', []));
            step = patworks.doe.internal.roundingStep(data.Space.Schema, []);
            reported = zeros(1, 0);
            search = @(gapRun, report) patworks.doe.internal.searchRuns(fits, goals, data.Space, runs, 3, ...
                Best=[0 0], Step=step, MaxRounds=12, GapRun=gapRun, ProgressFcn=report);
            plain = search(false, []);
            found = search(true, @note);
            testCase.verifyEqual(found.Coded(1:2, :), plain.Coded(1:2, :));
            testCase.verifyEqual(found.Kind(1:2), plain.Kind(1:2));
            testCase.verifyEqual(found.Gain(1:2), plain.Gain(1:2));
            testCase.verifyFalse(any(plain.Kind == "spread"));
            testCase.verifyEqual(found.Kind(3), "spread");
            there = [runs; found.Coded(1:2, :)];
            [setting, coded] = patworks.doe.internal.gapRun(data.Space, there, Step=step);
            testCase.verifyEqual(found.Coded(3, :), coded);
            testCase.verifyEqual(found.Settings(3, :), setting);
            % Its gain is the expected improvement, as for the others.
            task = patworks.doe.internal.prepareImprovement(fits, goals, (there + 1)/2, zeros(13, 0), 256);
            [~, gain] = patworks.doe.internal.scoreImprovement(task, (coded + 1)/2, zeros(1, 0));
            testCase.verifyEqual(found.Gain(3), gain, RelTol=1e-9);
            testCase.verifyEqual(unique(reported), 1:3);

            function stop = note(info)
                reported(end+1) = info.Run;
                stop = false;
            end
        end

        % --- First runs -----------------------------------------------------
        function firstRunsOfABox(testCase)
            schema = patworks.doe.FactorSchema(["T", "Time", "Resin"], ...
                Types=["continuous", "continuous", "categorical"], Bounds=[40 80; 10 60; NaN NaN], ...
                Levels={[], [], ["P", "Q", "R"]});
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            [settings, coded] = patworks.doe.internal.startRuns(space, 8, zeros(0, 3));
            % Every numeric factor takes 8 even values, the labels are in balance.
            testCase.verifyEqual(sort(coded(:, 1:2)), repmat((-7:2:7).'/8, 1, 2), AbsTol=1e-12);
            testCase.verifyEqual(sort(histcounts(coded(:, 3), 0.5:3.5)), [2 3 3]);
            testCase.verifyEqual(table2array(schema.encode(settings)), coded, AbsTol=1e-12);
            testCase.verifyGreaterThan(smallestDistance(coded(:, 1:2)/2), 0.2);
            testCase.verifyEqual(patworks.doe.internal.startRuns(space, 8, zeros(0, 3)), settings);
            step = patworks.doe.internal.roundingStep(space.Schema, []);
            rounded = patworks.doe.internal.startRuns(space, 8, zeros(0, 3), Step=step);
            testCase.verifyEqual(rounded.T, round(rounded.T/step(1))*step(1), AbsTol=1e-9);
            testCase.verifyLessThanOrEqual(abs(rounded.T - settings.T), step(1)/2 + 1e-9);
        end
        function firstRunsBesideOthers(testCase)
            % A mixture with a condition, two runs that are there, one failed.
            schema = patworks.doe.FactorSchema(["A", "B", "C", "T"], ...
                Types=["mixture", "mixture", "mixture", "continuous"], Bounds=[0 1; 0 1; 0 1; 20 40]);
            condition = @(runs) runs.A + runs.B <= 0.8;
            space = patworks.doe.internal.searchFactors(schema, condition, [], false);
            there = [0.4 0.4 0.2 1; 0 0 1 -1];
            failed = [0 0.8 0.2 1];
            step = patworks.doe.internal.roundingStep(space.Schema, []);
            [settings, coded] = patworks.doe.internal.startRuns(space, 5, there, Failed=failed, Step=step);
            testCase.verifyTrue(all(condition(settings)));
            testCase.verifyEqual(sum(coded(:, 1:3), 2), ones(5, 1), AbsTol=1e-10);
            all7 = [there; coded];
            testCase.verifyGreaterThan(smallestDistance([all7(:, 1:3), (all7(:, 4) + 1)/2]), 0.4);
            % No more settings than labels: the rarest one is repeated.
            schema = patworks.doe.FactorSchema(["Resin", "Acid"], Types=["categorical", "categorical"], ...
                Levels={["P", "Q"], ["H", "T"]});
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            [~, coded] = patworks.doe.internal.startRuns(space, 7, [1 1]);
            [~, ~, group] = unique([1 1; coded], 'rows');
            testCase.verifyEqual(accumarray(group, 1), [2; 2; 2; 2]);
        end

        % --- The example of the documents -----------------------------------
        function simulatedCoffee(testCase)
            coffee = demoSupport.tastingProcess();
            runs = table([92.2; 82; 98], [4; 2; 8], [914; 1100; 300], VariableNames=coffee.Factors.Names);
            truth = coffee.Truth(runs);
            testCase.verifyEqual(truth(1, :), [4.6 2], AbsTol=0.02);
            testCase.verifyLessThan(truth(2:3, 1), 3);
            scores = coffee.Taste(runs, 2);
            testCase.verifySize(scores, [3 2]);
            testCase.verifyEqual(coffee.Taste(runs, 2), scores);
            testCase.verifyNotEqual(coffee.Taste(runs, 3), scores);
            testCase.verifyEqual(scores, round(10*scores)/10, AbsTol=1e-12);
            testCase.verifyTrue(all(scores >= 0 & scores <= 5, 'all'));
            % A second-order model does not describe the taste, however many runs.
            space = patworks.doe.internal.searchFactors(coffee.Factors, [], [], false);
            many = space.toRuns(coffee.Factors.decode(array2table(space.Sample(1:2000, :), ...
                VariableNames=cellstr(coffee.Factors.Names))));
            truth = coffee.Truth(many);
            matrix = patworks.doe.modelMatrix(coffee.Factors, many, Model="quadratic");
            left = truth(:, 1) - matrix*(matrix\truth(:, 1));
            testCase.verifyLessThan(1 - var(left)/var(truth(:, 1)), 0.65);
        end
    end
end

function data = smallExperiment()
    % Two factors, 11 runs in two blocks, two responses, no random numbers.
    data.Factors = patworks.doe.FactorSchema(["T", "Time"], Bounds=[40 80; 10 60]);
    coded = [-1 -0.4; -0.8 0.8; -0.5 -1; -0.3 0.1; 0 0.6; 0.1 -0.6; 0.4 1; 0.5 0; 0.8 -0.9; 0.9 0.5; 0.4 -0.1];
    runs = data.Factors.decode(array2table(coded, VariableNames=["T", "Time"]));
    y = [60 + 25*exp(-4*(coded(:, 1) - 0.4 + 0.5*coded(:, 2).^2).^2) + 1.5*sin(40*(1:11).'), ...
        2 + coded(:, 1) + 0.6*coded(:, 2) + 0.1*cos(31*(1:11).')];
    data.Model = patworks.doe.GaussianProcessModel(data.Factors, runs, y, ...
        Blocks=[ones(7, 1); 2*ones(4, 1)]);
    data.Space = patworks.doe.internal.searchFactors(data.Factors, [], [], false);
end

function goals = goalsFor(data, options)
    goals = patworks.doe.internal.goalSettings(options, 2);
    goals = patworks.doe.internal.processGoals( ...
        data.Model.Processes, goals, data.Space, data.Model.CodedRuns);
end

function left = distanceLeft(sample, runs)
    % For every setting of SAMPLE the mean distance of all of them to the nearest
    % run when a run is added there. Two numeric factors, then a label.
    apart = @(a, b) sqrt(sum(((a(:, 1:2) - b(1:2))/2).^2, 2)) + 0.5*(a(:, 3) ~= b(3));
    nearest = Inf(size(sample, 1), 1);
    for k = 1:size(runs, 1), nearest = min(nearest, apart(sample, runs(k, :))); end
    left = zeros(size(sample, 1), 1);
    for k = 1:size(sample, 1), left(k) = mean(min(nearest, apart(sample, sample(k, :)))); end
end

function values = columnsOf(values, number)
    % jsondecode makes a cell of rows without columns.
    if iscell(values), values = zeros(number, 0); end
end

function [drawn, response, scale] = referenceDraws(item, r)
    % The drawn values of the reference at all runs, ready for givenDraws.
    response = item.Responses(r);
    labels = columnsOf(item.Labels, 8);
    hasBlocks = any(item.Block ~= 1);
    scale = std(response.Y);
    fit = struct('IsConstant', false, 'Center', mean(response.Y), 'Scale', scale, ...
        'Layout', patworks.doe.internal.processPrior(2, size(labels, 2), hasBlocks, 2), ...
        'HasBlocks', hasBlocks, 'Unit', item.Unit, 'Labels', labels, 'Block', item.Block, ...
        'Y', response.Y);
    fit = patworks.doe.internal.processFactors(fit, response.Theta, item.Weight);
    drawn = patworks.doe.internal.conditionOnValues(fit, item.At, columnsOf(item.AtLabels, 9), ...
        response.Values, item.Sets, repmat(item.Extra*scale^2, 3, 1));
    drawn.Weight = item.Weight(item.Sets)/2;
end

function goals = referenceGoals(item, name)
    numbers = item.Goals;
    options = struct('Goals', ["target", "none"], 'Limits', [-Inf Inf; -Inf Inf], ...
        'Targets', [numbers.Target, NaN], 'Importance', []);
    switch name
        case 'maximizeWithLimit'
            options.Goals = ["maximize", "limit"];
            options.Limits(2, 2) = numbers.Top;
        case 'targetWithLimit'
            options.Goals(2) = "limit";
            options.Limits(2, 2) = numbers.Top;
        case 'onlyLimits'
            options.Goals = ["limit", "limit"];
            options.Limits = [numbers.Low Inf; -Inf numbers.Top];
        case 'twoGoals'
            options.Goals = ["maximize", "minimize"];
            options.Importance = [2 1];
    end
    goals = patworks.doe.internal.goalSettings(options, 2);
    goals.Range = numbers.Range.';
    goals.Main = 0;
    goals.Scale = 1;
    goals.Floor = 0;
    if ismember(name, {'target', 'maximizeWithLimit', 'targetWithLimit'})
        goals.Main = 1;
        goals.Scale = numbers.Scale;
    elseif strcmp(name, 'twoGoals')
        goals.Ends = numbers.Ends;
        goals.Rated = [true true];
    end
end

function [gain, spread] = plainGain(fits, goals, unit, new, stream, number)
    % Mean and standard deviation of the improvement, from draws at the runs and
    % at NEW together. The definitions are written out here once more.
    numRuns = size(unit, 1);
    values = cell(1, 2);
    for k = 1:2
        fit = fits(k);
        chosen = 1 + sum(rand(stream, number, 1) > cumsum(fit.Weight(1:end-1)).', 2);
        values{k} = zeros(number, numRuns + 1);
        for s = 1:numel(fit.Weight)
            [average, covariance] = directPosterior(fit, s, [unit; new]);
            root = chol(covariance + 1e-9*fit.Scale^2*eye(numRuns + 1));
            rows = chosen == s;
            values{k}(rows, :) = average.' + randn(stream, nnz(rows), numRuns + 1)*root;
        end
    end
    f = values{1};
    second = values{2};
    if goals.Main == 0                           % desirability of two goals
        ends = goals.Ends;
        one = min(max((f - ends(1, 1))/diff(ends(1, :)), 0), 1);
        two = min(max((ends(2, 2) - second)/diff(ends(2, :)), 0), 1);
        value = (one.^2.*two).^(1/3);
    elseif goals.Kind(1) == "minimize"
        value = -f;
    elseif goals.Kind(1) == "target"
        value = -abs(f - goals.Targets(1));
    elseif goals.Limited(2)
        value = max(f - goals.Floor, 0);
        value(second > goals.Limits(2, 2)) = 0;
    else
        value = f;
    end
    improvement = max(value(:, end) - max(value(:, 1:end-1), [], 2), 0);
    gain = mean(improvement);
    spread = std(improvement);
end

function [average, covariance] = directPosterior(fit, s, unit)
    % Mean and covariance of the true response for one parameter set, numeric
    % factors only, by explicit inverses.
    layout = fit.Layout;
    length = exp(fit.Theta(s, layout.Length));
    kernel = @(a, b) maternOf(a./length, b./length)*exp(fit.Theta(s, layout.Output));
    number = numel(fit.Y);
    total = kernel(fit.Unit, fit.Unit) + (exp(fit.Theta(s, layout.Noise)) + 1e-9)*eye(number);
    if fit.HasBlocks
        total = total + exp(fit.Theta(s, layout.Block))*double(fit.Block == fit.Block.');
    end
    inverse = inv(total);
    y = (fit.Y - fit.Center)/fit.Scale;
    precision = sum(inverse, 'all');
    middle = sum(inverse*y)/precision;
    cross = kernel(unit, fit.Unit);
    rest = 1 - sum(cross*inverse, 2);
    average = fit.Center + fit.Scale*(middle + cross*(inverse*(y - middle)));
    covariance = kernel(unit, unit) - cross*inverse*cross.' + rest*rest.'/precision;
    covariance = fit.Scale^2*(covariance + covariance.')/2;
end

function values = maternOf(a, b)
    squared = zeros(size(a, 1), size(b, 1));
    for k = 1:size(a, 2), squared = squared + (a(:, k) - b(:, k).').^2; end
    r = sqrt(5*squared);
    values = (1 + r + r.^2/3).*exp(-r);
end

function smallest = smallestDistance(x)
    squared = zeros(size(x, 1));
    for k = 1:size(x, 2), squared = squared + (x(:, k) - x(:, k).').^2; end
    squared(1:size(x, 1)+1:end) = Inf;
    smallest = sqrt(min(squared, [], 'all'));
end
