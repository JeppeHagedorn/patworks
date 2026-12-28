classdef DOEStopAdviceTest < matlab.unittest.TestCase
    %DOEStopAdviceTest - Check the recommended setting and what the advice rests on
    %   The chance of the limits, the recommended setting, the chance that no
    %   setting is better, and the checks of the model and of its predictions.
    %   Reference values: closed forms of normal variables, plain draws with
    %   direct formulas in this file, and doe_suggest_runs_reference.json from an
    %   independent Python implementation.
    properties (TestParameter)
        Case = struct('blocks', 1, 'category', 2)
    end
    properties
        Reference
        Windows
        Coffee                                   % a model of the simulated coffee
    end
    methods (TestClassSetup)
        function addProject(testCase)
            folder = fileparts(mfilename('fullpath'));
            root = fileparts(folder);
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'examples')));
            testCase.Reference = jsondecode(fileread( ...
                fullfile(folder, 'fixtures', 'doe_suggest_runs_reference.json')));
            testCase.Windows = jsondecode(fileread( ...
                fullfile(folder, 'fixtures', 'doe_windows_reference.json')));
            testCase.Coffee = coffeeExperiment();
        end
    end
    methods (Test)
        % --- Chance of the limits -------------------------------------------
        function chanceOfTheLimits(testCase, Case)
            item = testCase.Reference.Cases(Case);
            fits = [referenceFit(item, 1), referenceFit(item, 2)];
            goals = struct('Kind', ["limit", "limit"], 'Limited', [true true], ...
                'Limits', [item.ChanceLow, item.ChanceHigh]);
            goals.Limits(2, 1) = -Inf;
            labels = columnsOf(item.NewLabels, 5);
            for newRun = [false true]
                [chance, miss] = patworks.doe.internal.limitChance(fits, goals, item.New, labels, newRun);
                testCase.verifyEqual(chance, item.Chance(1 + newRun, :).', AbsTol=1e-9);
                testCase.verifyEqual(miss, 1 - chance, AbsTol=1e-14);
            end
            % Responses are independent: the product of the single chances.
            product = ones(5, 1);
            for r = 1:2
                alone = goals;
                alone.Limited = (1:2) == r;
                product = product.*patworks.doe.internal.limitChance(fits, alone, item.New, labels, false);
            end
            chance = patworks.doe.internal.limitChance(fits, goals, item.New, labels, false);
            testCase.verifyEqual(chance, product, AbsTol=1e-12);
        end

        % --- Recommended setting --------------------------------------------
        function orderOfTheRecommendation(testCase)
            coffee = testCase.Coffee;
            [unit, labels] = patworks.doe.internal.processCoordinates( ...
                coffee.Factors, coffee.Space.toCoded(coffee.Space.Sample(1:3000, :)));
            fits = coffee.Model.Processes;
            [score, chance] = patworks.doe.internal.expectedScore(fits, coffee.Goals, 0.8, unit, labels);
            testCase.verifyEqual(chance, ...
                patworks.doe.internal.limitChance(fits, coffee.Goals, unit, labels, false), AbsTol=1e-12);
            allowed = chance >= 0.8;
            rare = chance < 0.8 & chance >= 1e-4;
            hopeless = chance < 1e-4;
            testCase.assertGreaterThan([nnz(allowed), nnz(rare), nnz(hopeless)], 50);
            testCase.verifyGreaterThan(min(score(allowed)), max(score(~allowed)));
            testCase.verifyGreaterThan(min(score(rare)), max(score(hopeless)));
            average = patworks.doe.internal.processPrediction(fits, unit, labels, 0);
            testCase.verifyEqual(orderOf(score(allowed)), orderOf(average(allowed, 1)));
            testCase.verifyEqual(orderOf(score(rare)), orderOf(chance(rare)));
            testCase.verifyEqual(orderOf(score(hopeless)), orderOf(-average(hopeless, 2)));
            % Limits only: the chance decides.
            goals = coffee.Goals;
            goals.Kind = ["none", "limit"];
            goals.HasGoal = false;
            goals.Main = 0;
            score = patworks.doe.internal.expectedScore(fits, goals, 0.8, unit, labels);
            clear01 = chance >= 1e-4 & chance < 1 - 1e-6;
            testCase.verifyEqual(orderOf(score(clear01)), orderOf(chance(clear01)));
            testCase.verifyGreaterThan(min(score(clear01)), max(score(hopeless)));
        end
        function recommendedSetting(testCase)
            coffee = testCase.Coffee;
            fits = coffee.Model.Processes;
            runs = coffee.Model.CodedRuns;
            step = patworks.doe.internal.roundingStep(coffee.Factors, []);
            best = patworks.doe.internal.bestByChance(fits, coffee.Goals, coffee.Space, runs, Step=step);
            [unit, labels] = patworks.doe.internal.processCoordinates( ...
                coffee.Factors, coffee.Space.toCoded(coffee.Space.Sample));
            score = patworks.doe.internal.expectedScore(fits, coffee.Goals, 0.8, unit, labels);
            own = patworks.doe.internal.expectedScore(fits, coffee.Goals, 0.8, ...
                (best.Coded + 1)/2, zeros(1, 0));
            % Rounding to a hundredth of the range costs a little.
            testCase.verifyGreaterThan(own, max(score) - 0.02);
            testCase.verifyGreaterThanOrEqual(best.LimitChance, 0.8);
            testCase.verifyTrue(best.LimitsMet);
            testCase.verifyLessThan(best.NewRunLimitChance, best.LimitChance);
            testCase.verifyEqual(best.Setting{1, :}, round(best.Setting{1, :}./step).*step, AbsTol=1e-9);
            testCase.verifyEqual(table2array(coffee.Factors.encode(best.Setting)), best.Coded, AbsTol=1e-12);

            % Not next to a run that failed there.
            other = patworks.doe.internal.bestByChance(fits, coffee.Goals, coffee.Space, runs, Failed=best.Coded);
            testCase.verifyGreaterThan(max(abs(other.Coded - best.Coded))/2, 0.02);

            % A limit at the lowest bitterness that is expected anywhere: no setting
            % keeps it with a chance much above one half. The likeliest is taken.
            goals = coffee.Goals;
            average = patworks.doe.internal.processPrediction(fits(2), unit, labels, 0);
            goals.Limits(2, 2) = min(average);
            none = patworks.doe.internal.bestByChance(fits, goals, coffee.Space, runs);
            testCase.verifyFalse(none.LimitsMet);
            chance = patworks.doe.internal.limitChance(fits, goals, unit, labels, false);
            testCase.verifyGreaterThan(none.LimitChance, max(chance) - 1e-3);
        end
        function boundsOfTheRecommendation(testCase)
            % A plane: the best setting is a corner, and the text can say so.
            schema = patworks.doe.FactorSchema(["T", "Flow", "Resin"], ...
                Types=["continuous", "continuous", "categorical"], Bounds=[40 80; 1 5; NaN NaN], ...
                Levels={[], [], ["P", "Q"]});
            [t, flow] = ndgrid([40 60 80], [1 2.3 3.7 5]);
            runs = table(t(:), flow(:), repmat(["P"; "Q"], 6, 1), VariableNames=schema.Names);
            y = 10 + 0.2*runs.T - 2*runs.Flow + (runs.Resin == "Q") + 0.05*sin(11*(1:12).');
            model = patworks.doe.GaussianProcessModel(schema, runs, y);
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            goals = patworks.doe.internal.goalSettings(struct('Goals', "maximize", 'Limits', [], ...
                'Targets', [], 'Importance', []), 1);
            goals = patworks.doe.internal.processGoals(model.Processes, goals, space, model.CodedRuns);
            calls = 0;
            best = patworks.doe.internal.bestByChance(model.Processes, goals, space, model.CodedRuns, ...
                ProgressFcn=@report);
            testCase.verifyEqual(best.AtBound, ["T", "Flow"]);
            testCase.verifyEqual(best.AtUpperBound, [true false]);
            testCase.verifyEqual(best.Setting.Resin, "Q");
            testCase.verifyEqual([best.LimitChance, best.NewRunLimitChance], [1 1]);
            testCase.verifyGreaterThan(calls, 5);

            function stop = report(info)
                calls = calls + 1;
                testCase.assertEqual([info.Run, info.NumRuns], [0 0]);
                stop = false;
            end
        end
        function settingForATarget(testCase)
            % Where the mean is on target the best known setting is better.
            schema = patworks.doe.FactorSchema("T", Bounds=[0 1]);
            t = [0; 0.1; 0.2; 0.3; 0.42; 1];
            y = [1; 2.2; 3.1; 4.3; 5; 1.5];
            model = patworks.doe.GaussianProcessModel(schema, table(t, VariableNames="T"), y);
            fit = model.Processes;
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            goals = patworks.doe.internal.goalSettings(struct('Goals', "target", 'Limits', [], ...
                'Targets', 3, 'Importance', []), 1);
            goals = patworks.doe.internal.processGoals(fit, goals, space, model.CodedRuns);
            unit = linspace(0, 1, 401).';
            score = patworks.doe.internal.expectedScore(fit, goals, 0.8, unit, zeros(401, 0));
            % Expected distance from 4001 even quantiles of every normal.
            [average, variance] = patworks.doe.internal.processMoments(fit, unit, zeros(401, 0));
            quantile = -sqrt(2)*erfcinv(2*((1:4001) - 0.5)/4001);
            apart = zeros(401, 16);
            for s = 1:16
                apart(:, s) = mean(abs(average(:, s) + sqrt(variance(:, s)).*quantile - 3), 2);
            end
            apart = apart*fit.Weight;
            testCase.verifyEqual(goals.Range*(score - score(1)), apart(1) - apart, AbsTol=1e-3*fit.Scale);
            % The mean crosses the target twice, near 0.2 and far from the runs.
            middle = average*fit.Weight;
            crossings = unit(find(diff(sign(middle - 3)) ~= 0));
            testCase.assertNumElements(crossings, 2);
            best = patworks.doe.internal.bestByChance(fit, goals, space, model.CodedRuns);
            testCase.verifyEqual((best.Coded + 1)/2, 0.19, AbsTol=0.03);
        end

        % --- Chance that nothing is better ----------------------------------
        function chanceForTwoSettings(testCase)
            % Two labels are two settings, so the chance has a closed form.
            [model, space] = twoLabels();
            fit = model.Processes(1);
            goals = patworks.doe.internal.goalSettings(struct('Goals', ["maximize", "none"], ...
                'Limits', [], 'Targets', [], 'Importance', []), 2);
            goals = patworks.doe.internal.processGoals(model.Processes, goals, space, model.CodedRuns);
            for gain = [0 0.1]
                expected = 0;
                for s = 1:16
                    [average, covariance] = labelPosterior(fit, s);
                    spread = sqrt(covariance(1, 1) + covariance(2, 2) - 2*covariance(1, 2));
                    expected = expected + fit.Weight(s)* ...
                        erfc(-(gain - average(1) + average(2))/spread/sqrt(2))/2;
                end
                % Label 2 is the recommended one; is label 1 better?
                [chance, info] = patworks.doe.internal.stopChance(model.Processes, goals, space, ...
                    2, model.CodedRuns, [gain NaN], NumDraws=16000);
                testCase.verifyEqual(chance, expected, AbsTol=4*sqrt(expected*(1 - expected)/16000));
                testCase.verifyEqual([info.NumSettings, info.NumDraws, info.NumKept], [2 16000 16000]);
            end
            testCase.verifyTrue(expected > 0.02 && expected < 0.98);
        end
        function chanceWithALimit(testCase)
            % Only draws in which the recommended setting keeps the limit count.
            [model, space] = twoLabels();
            goals = patworks.doe.internal.goalSettings(struct('Goals', ["maximize", "limit"], ...
                'Limits', [-Inf Inf; -Inf 1], 'Targets', [], 'Importance', []), 2);
            goals = patworks.doe.internal.processGoals(model.Processes, goals, space, model.CodedRuns);
            stream = RandStream('mrg32k3a', 'Seed', 5);
            number = 400000;
            f = cell(1, 2);
            for k = 1:2
                fit = model.Processes(k);
                chosen = 1 + sum(rand(stream, number, 1) > cumsum(fit.Weight(1:end-1)).', 2);
                f{k} = zeros(number, 2);
                for s = 1:16
                    [average, covariance] = labelPosterior(fit, s);
                    rows = chosen == s;
                    f{k}(rows, :) = average.' + randn(stream, nnz(rows), 2)*chol(covariance);
                end
            end
            counts = f{2}(:, 2) <= 1;
            better = f{1}(:, 1) - f{1}(:, 2) > 0.1 & f{2}(:, 1) <= 1;
            expected = 1 - mean(better(counts));
            [chance, info] = patworks.doe.internal.stopChance(model.Processes, goals, space, ...
                2, model.CodedRuns, [0.1 NaN], NumDraws=16000);
            share = mean(counts);
            testCase.verifyTrue(share > 0.2 && share < 0.95 && expected < 0.98);
            testCase.verifyEqual(info.NumKept/16000, share, AbsTol=4*sqrt(share*(1 - share)/16000));
            testCase.verifyEqual(chance, expected, ...
                AbsTol=4*sqrt(expected*(1 - expected)/(16000*share)*1.05));
            % The recommended setting never keeps the limit: no statement.
            goals.Limits(2, 2) = -5;
            chance = patworks.doe.internal.stopChance(model.Processes, goals, space, ...
                2, model.CodedRuns, [0.1 NaN]);
            testCase.verifyEqual(chance, NaN);
            % Limits only: nothing is better or worse.
            goals.Kind = ["none", "limit"];
            goals.HasGoal = false;
            testCase.verifyEqual(patworks.doe.internal.stopChance(model.Processes, goals, space, ...
                2, model.CodedRuns, [NaN NaN]), NaN);
        end
        function chanceForSeveralGoals(testCase)
            % Better: the desirability is higher and one response gains enough.
            [model, space] = twoLabels();
            goals = patworks.doe.internal.goalSettings(struct('Goals', ["maximize", "minimize"], ...
                'Limits', [-Inf Inf; -Inf Inf], 'Targets', [], 'Importance', []), 2);
            goals = patworks.doe.internal.processGoals(model.Processes, goals, space, model.CodedRuns);
            goals.Ends = [-20 20; -20 20];       % no draw comes near an end
            goals.Rated = [true true];
            gain = [0.3 0.2];
            [unit, labels] = patworks.doe.internal.processCoordinates(space.Factors, [2; 1]);
            f = cell(1, 2);
            for k = 1:2                          % the draws of stopChance, scored by hand
                f{k} = patworks.doe.internal.processDraws(model.Processes(k), unit, labels, 256, 100 + k);
            end
            desirability = sqrt((f{1} + 20)/40.*(20 - f{2})/40);
            better = desirability(:, 2) > desirability(:, 1) & ...
                (f{1}(:, 2) - f{1}(:, 1) > gain(1) | f{2}(:, 1) - f{2}(:, 2) > gain(2));
            chance = patworks.doe.internal.stopChance(model.Processes, goals, space, 2, model.CodedRuns, gain);
            testCase.verifyEqual(chance, 1 - mean(better), AbsTol=1e-12);
            testCase.verifyTrue(chance > 0 && chance < 1);
        end
        function chanceAmongManySettings(testCase)
            % Up to 1100 settings with a limit. The peak is known well: a small gain
            % on it is possible, a larger one is not, and a corner is always beaten.
            schema = patworks.doe.FactorSchema(["T", "Time"], Bounds=[40 80; 10 60]);
            [first, second] = ndgrid([-0.9 0 0.9]);
            coded = [first(:), second(:); 0.12 0.04; -0.5 0.5; 0.5 -0.5; 0.2 0.2; 0 -0.1];
            runs = schema.decode(array2table(coded, VariableNames=schema.Names));
            y = [90 - 20*(coded(:, 1) - 0.1).^2 - 15*coded(:, 2).^2 + 0.05*sin(40*(1:14).'), ...
                1 + coded(:, 1) + 0.3*coded(:, 2) + 0.01*cos(31*(1:14).')];
            model = patworks.doe.GaussianProcessModel(schema, runs, y);
            space = patworks.doe.internal.searchFactors(schema, [], [], false);
            goals = patworks.doe.internal.processGoals(model.Processes, ...
                goalsFor(["maximize", "limit"], [-Inf Inf; -Inf 1.8]), space, model.CodedRuns);
            chanceAt = @(setting, gain) patworks.doe.internal.stopChance( ...
                model.Processes, goals, space, setting, model.CodedRuns, [gain NaN]);
            [chance, info] = chanceAt([0.1 0], 0.02);
            testCase.verifyTrue(info.NumSettings > 300 && info.NumSettings <= 1101 + 14);
            testCase.verifyLessThan(chance, 0.9);
            testCase.verifyGreaterThan(chanceAt([0.1 0], 5), 0.95);
            testCase.verifyLessThan(chanceAt([-0.9 0.9], 0.02), 0.05);
            testCase.verifyEqual(chanceAt([0.1 0], 0.02), chance);
        end

        % --- Checks of the model --------------------------------------------
        function exampleOfTheWindowFitsASecondOrderModel(testCase)
            example = testCase.Windows.Example;
            names = reshape(string(example.FactorNames), 1, []);
            schema = patworks.doe.FactorSchema(names, Bounds=example.Bounds);
            runs = array2table(example.PhysicalRuns, VariableNames=names);
            y = example.Responses;
            model = patworks.doe.GaussianProcessModel(schema, runs, y, ...
                ResponseNames=string(example.ResponseNames));
            ids = compose("RUN-%06d", (1:17).');
            [check, doubtful] = patworks.doe.internal.modelCheck(model, ids);
            testCase.verifyEqual(check.Response, reshape(string(example.ResponseNames), [], 1));
            testCase.verifyEqual(check.QuadraticR2, [0.971; 0.949], AbsTol=0.005);
            testCase.verifyEqual(check.QuadraticError, [1.095; 0.155], AbsTol=1e-3);
            testCase.verifyEqual(check.Error, [4.0; 0.245], RelTol=0.06);
            testCase.verifyEqual(check.QuadraticRunsNeeded, [15; 15]);
            testCase.verifyEqual(check.QuadraticServes, ["yes"; "yes"]);
            testCase.verifyEqual(check.NumRuns, [17; 17]);
            testCase.verifyEqual(check.BlockSD, [NaN; NaN]);
            testCase.verifyEqual(height(doubtful), 0);

            % One result wrong by the whole range: this run is named.
            y(6, 2) = y(6, 2) + (max(y(:, 2)) - min(y(:, 2)));
            model = patworks.doe.GaussianProcessModel(schema, runs, y);
            [check, doubtful] = patworks.doe.internal.modelCheck(model, ids);
            testCase.verifyEqual(check.LargestResidualRun(2), "RUN-000006");
            testCase.verifyGreaterThan(check.LargestResidual(2), 3);
            testCase.verifyEqual(doubtful.RunID, "RUN-000006");
            testCase.verifyEqual([doubtful.RunRow, doubtful.Value], [6, y(6, 2)]);
            testCase.verifyEqual(doubtful.Response, "Y2");
            testCase.verifyLessThan(doubtful.Upper, doubtful.Value);
            left = model.LeaveOneOut;
            testCase.verifyEqual((doubtful.Lower + doubtful.Upper)/2, ...
                y(6, 2) - left.Residuals(6, 2), RelTol=1e-9);
            testCase.verifyEqual((doubtful.Upper - doubtful.Lower)/2, ...
                1.96*left.Residuals(6, 2)/left.Standardized(6, 2), RelTol=1e-4);
        end
        function whenASecondOrderModelCanBeJudged(testCase)
            % Runs needed: terms + 5, for 2 to 6 continuous factors.
            for p = 2:6
                schema = patworks.doe.FactorSchema("X" + (1:p));
                space = patworks.doe.internal.searchFactors(schema, [], [], false);
                runs = patworks.doe.internal.startRuns(space, 2*p + 2, zeros(0, p));
                model = patworks.doe.GaussianProcessModel(schema, runs, runs.X1 + runs.X2.^2);
                check = patworks.doe.internal.modelCheck(model, string(1:2*p+2));
                needed = [11 15 20 26 33];
                testCase.verifyEqual(check.QuadraticRunsNeeded, needed(p - 1));
                testCase.verifyEqual(check.QuadraticServes, "cannot judge");
            end
            % Ten and eleven runs for the six terms of two factors; three days
            % with shifts of a fifth of the range do not hide the model.
            schema = patworks.doe.FactorSchema(["a", "b"]);
            [a, b] = ndgrid([-1 -0.4 0.2 1], [-1 -0.3 0.5 1]);
            runs = table(a(:), b(:), VariableNames=["a", "b"]);
            clean = 10 + 2*runs.a - runs.b - 3*runs.a.^2 - 2*runs.b.^2 + runs.a.*runs.b;
            day = [1;2;3;1; 2;3;1;2; 3;1;2;3; 1;2;3;3];
            shift = 0.2*(max(clean) - min(clean))*[1; -1; 0.3];
            y = [clean + shift(day) + 0.05*sin(5*(1:16).'), repmat(4, 16, 1), sin(29*(1:16).')];
            y([1 4 7 10 13 16], 1) = NaN;
            model = patworks.doe.GaussianProcessModel(schema, runs, y, Blocks=day);
            check = patworks.doe.internal.modelCheck(model, string(1:16));
            testCase.verifyEqual(check.NumRuns, [10; 16; 16]);
            testCase.verifyEqual(check.QuadraticServes, ["cannot judge"; "cannot judge"; "no"]);
            testCase.verifyEqual(check.LargestResidualRun(2), "");
            y(:, 1) = clean + shift(day) + 0.05*sin(5*(1:16).');
            model = patworks.doe.GaussianProcessModel(schema, runs, y, Blocks=day);
            check = patworks.doe.internal.modelCheck(model, string(1:16));
            testCase.verifyEqual(check.QuadraticServes(1), "yes");
        end
        function tasteOfCoffeeIsNoSecondOrderSurface(testCase)
            coffee = testCase.Coffee;
            check = patworks.doe.internal.modelCheck(coffee.Model, string(1:height(coffee.Model.Runs)));
            testCase.verifyEqual(check.QuadraticServes(1), "no");
            testCase.verifyLessThan(check.Error(1), check.QuadraticError(1));
        end

        % --- Were the results like the predictions? -------------------------
        function resultsAgainstPredictions(testCase)
            plan = historyOf(testCase.Reference.Range);
            y = [zeros(5, 2); plan.Results];
            y(6 + 5, 2) = NaN;                   % second run of the second round, response 2
            [check, summary] = patworks.doe.internal.rangeCheck(plan, y, ["Yield", "Impurity"], [true true]);
            expected = testCase.Reference.Range;
            testCase.verifyEqual(check.RoundNumber, [2; 2; 3; 3]);
            testCase.verifyEqual(check.Response, ["Yield"; "Impurity"; "Yield"; "Impurity"]);
            testCase.verifyEqual(check.NumRuns, [3; 3; 4; 3]);   % one run of round 2 was changed
            testCase.verifyEqual(check.Distance, [expected(1).Distance; expected(2).Distance], RelTol=1e-9);
            testCase.verifyEqual(check.PValue, [expected(1).PValue; expected(2).PValue], RelTol=1e-7);
            testCase.verifyEqual(check.IsUnlike, check.PValue < 0.025);
            % The first round with a model does not count.
            testCase.verifyEqual(check.Counts, [false; false; true; true]);
            testCase.verifyEqual(summary.NumRounds, [1; 1]);
            testCase.verifyEqual(summary.TooSure, [false; false]);
            % Another order of the responses: they are found by name.
            other = patworks.doe.internal.rangeCheck(plan, y(:, [2 1]), ["Impurity", "Yield"], [true false]);
            testCase.verifyEqual(other.PValue, check.PValue([2 1 4 3]));
            testCase.verifyEqual(other.Counts, [false; false; true; false]);
            testCase.verifyEqual(other.IsUnlike, other.PValue < 0.05);
            % A plan without rounds, and a response without a prediction.
            [none, summary] = patworks.doe.internal.rangeCheck(rmfield(plan, 'History'), y, ...
                ["Yield", "Impurity"], [true true]);
            testCase.verifyEqual(height(none), 0);
            testCase.verifyEqual(summary.NumRounds, [0; 0]);
        end
        function falseAlarmsAndRealOnes(testCase)
            % 1500 rounds of three runs with right predictions for two responses.
            number = 1500;
            stream = RandStream('mrg32k3a', 'Seed', 3);
            root = [2 0.5 0.4; 0 1.5 0.3; 0 0 1];
            covariance = cat(3, root.'*root, 0.1*eye(3) + 1);
            plan.Schema = patworks.doe.FactorSchema("T");
            plan.RunIDs = "R" + (1:3*number).';
            draws = cat(3, randn(stream, 3, number, 1), randn(stream, 3, number, 1));
            y = zeros(3*number, 2);
            entries = cell(number, 1);
            for h = 1:number
                rows = 3*h - 2:3*h;
                for k = 1:2, y(rows, k) = 7 + chol(covariance(:, :, k)).'*draws(:, h, k); end
                entries{h} = struct('RoundNumber', h, 'RunIDs', plan.RunIDs(rows), 'Question', [], ...
                    'Predicted', 7*ones(3, 2), 'Covariance', covariance, ...
                    'PlannedRuns', table(zeros(3, 1), VariableNames="T"));
            end
            plan.History = vertcat(entries{:});
            check = patworks.doe.internal.rangeCheck(plan, y, ["A", "B"], [true true]);
            testCase.verifyEqual(mean(check.IsUnlike), 0.025, AbsTol=0.012);
            testCase.verifyEqual(mean(check.PValue), 0.5, AbsTol=0.022);

            % Three of the last six rounds: from then on the model is too sure.
            plan.History = plan.History(1:9);
            y(:, :) = 7;
            for h = [1 2 4 7 8], y(3*h, 1) = 27; end
            [~, summary] = patworks.doe.internal.rangeCheck(plan, y, ["A", "B"], [true true]);
            testCase.verifyEqual(summary.NumRounds, [6; 6]);
            testCase.verifyEqual(summary.NumUnlike, [3; 0]);
            testCase.verifyEqual(summary.Rounds{1}, [4 7 8]);
            testCase.verifyEqual(summary.TooSure, [true; false]);
            y(12, 1) = 7;
            [~, summary] = patworks.doe.internal.rangeCheck(plan, y, ["A", "B"], [true true]);
            testCase.verifyEqual(summary.TooSure, [false; false]);
        end

        % --- Progress -------------------------------------------------------
        function progressOfTheResults(testCase)
            ids = ["R1"; "R2"; "R3"; "R4"; "R5"; "R6"];
            round = [1; 1; 1; 2; 2; 2];
            order = [2; 1; 3; 5; 4; 6];
            y = [50 1.0; 60 2.5; NaN 0.5; 70 1.1; 58 1.2; NaN NaN];
            options = struct('Goals', ["maximize", "limit"], 'Limits', [-Inf Inf; -Inf 2], ...
                'Targets', [], 'Importance', []);
            goals = patworks.doe.internal.goalSettings(options, 2);
            progress = patworks.doe.internal.runProgress(ids, round, order, y, goals);
            testCase.verifyEqual(progress.RunID, ["R2"; "R1"; "R3"; "R5"; "R4"]);
            testCase.verifyEqual(progress.RoundNumber, [1; 1; 1; 2; 2]);
            testCase.verifyEqual(progress.LimitsMet, [false; true; true; true; true]);
            testCase.verifyEqual(progress.BestSoFar, [NaN; 50; 50; 58; 70]);

            options.Goals(1) = "target";
            options.Targets = [59 NaN];
            goals = patworks.doe.internal.goalSettings(options, 2);
            progress = patworks.doe.internal.runProgress(ids, round, order, y, goals);
            testCase.verifyEqual(progress.BestSoFar, [NaN; 50; 50; 58; 58]);

            % Two goals: desirability between the worst and the best result.
            options = struct('Goals', ["maximize", "minimize"], 'Limits', [], 'Targets', [], 'Importance', []);
            goals = patworks.doe.internal.goalSettings(options, 2);
            progress = patworks.doe.internal.runProgress(ids, round, order, y, goals);
            score = @(a, b) sqrt((a - 50)/20*(2.5 - b)/2);
            testCase.verifyEqual(progress.BestSoFar, ...
                [0; 0; 0; score(58, 1.2); score(70, 1.1)], AbsTol=1e-12);
            % Limits only: distance to the nearest limit as a share of the range.
            options = struct('Goals', ["limit", "none"], 'Limits', [55 Inf; -Inf Inf], ...
                'Targets', [], 'Importance', []);
            goals = patworks.doe.internal.goalSettings(options, 2);
            progress = patworks.doe.internal.runProgress(ids, round, order, y, goals);
            testCase.verifyEqual(progress.RunID, ["R2"; "R1"; "R5"; "R4"]);
            testCase.verifyEqual(progress.BestSoFar, [5; 5; 5; 15]/20, AbsTol=1e-12);
            % Nothing measured yet.
            progress = patworks.doe.internal.runProgress(ids, round, order, NaN(6, 2), goals);
            testCase.verifyEqual(height(progress), 0);
        end

        % --- Advice to stop -------------------------------------------------
        function stopNeedsTwoRoundsWithResults(testCase)
            [question, goals, facts] = stopQuestion();
            [advised, previous, whyNot] = patworks.doe.internal.stopAdvice(0.97, question, goals, 3, facts);
            testCase.verifyEqual({advised, previous, whyNot}, {true, 0.96, ""});
            % Below 0.95 in one of the two rounds, or no chance at all.
            for chance = [0.9492 NaN]
                testCase.verifyFalse(patworks.doe.internal.stopAdvice(chance, question, goals, 3, facts));
                low = facts;
                low.History(2).StopChance = chance;
                testCase.verifyFalse(patworks.doe.internal.stopAdvice(0.97, question, goals, 3, low));
            end
            % Confirmation runs and runs of one's own do not reset the count.
            more = facts;
            for type = ["confirmation", "added"]
                more.History(end+1) = struct('Type', type, 'RoundNumber', numel(more.History) + 1, ...
                    'Question', [], 'StopChance', NaN);
            end
            more.ResultRounds = 1:4;
            [advised, previous] = patworks.doe.internal.stopAdvice(0.97, question, goals, 3, more);
            testCase.verifyEqual({advised, previous}, {true, 0.96});
            % No result since that chance was computed: it is the same round.
            [advised, previous] = patworks.doe.internal.stopAdvice(0.97, question, goals, 3, ...
                setfield(facts, 'ResultRounds', 1));
            testCase.verifyEqual({advised, previous}, {false, NaN});
            % A plan without a suggested round.
            [advised, previous] = patworks.doe.internal.stopAdvice(0.97, question, goals, 3, ...
                setfield(facts, 'History', []));
            testCase.verifyEqual({advised, previous}, {false, NaN});
        end
        function anotherQuestionStartsAnew(testCase)
            [question, goals, facts] = stopQuestion();
            changes = {'WorthwhileGain', [2 NaN]; 'Limits', [-Inf Inf; -Inf 1.4]; ...
                'Goals', ["minimize", "limit"]; 'LimitChance', 0.9; 'Condition', "@(t)t.pH>5"; ...
                'OnlyLevels', "pH"};
            for row = 1:height(changes)
                other = question;
                other.(changes{row, 1}) = changes{row, 2};
                [advised, previous] = patworks.doe.internal.stopAdvice(0.97, other, goals, 3, facts);
                testCase.verifyEqual({advised, previous}, {false, NaN}, changes{row, 1});
            end
        end
        function whatSpeaksAgainstStopping(testCase)
            [question, goals, facts] = stopQuestion();
            changes = {'IsWaiting', true; 'LimitsMet', false; 'IsTrusted', false; ...
                'Confirmed', "differs"; 'Confirmed', "limit"};
            for row = 1:height(changes)
                [advised, previous, whyNot] = patworks.doe.internal.stopAdvice(0.97, question, goals, 3, ...
                    setfield(facts, changes{row, :}));
                testCase.verifyEqual({advised, previous, whyNot}, {false, 0.96, ""}, changes{row, 1});
            end
            testCase.verifyTrue(patworks.doe.internal.stopAdvice(0.97, question, goals, 3, ...
                setfield(facts, 'Confirmed', "agrees")));
        end
        function questionsWithoutAdvice(testCase)
            [question, goals, facts] = stopQuestion();
            % Without a gain there is never a stop.
            [advised, ~, whyNot] = patworks.doe.internal.stopAdvice(1, question, goals, 3, ...
                setfield(facts, 'GainIsGiven', false));
            testCase.verifyFalse(advised);
            testCase.verifySubstring(whyNot, "set WorthwhileGain");
            [advised, ~, whyNot] = patworks.doe.internal.stopAdvice(1, question, goals, 3, ...
                setfield(facts, 'HasPlan', false));
            testCase.verifyFalse(advised);
            testCase.verifySubstring(whyNot, "addRuns");
            % Only what was tested.
            free = [-Inf Inf];
            cases = {["maximize", "limit"], [free; 0 1], 4, "more than 3 factors with limits"
                "maximize", [0 1], 4, "more than 3 factors with limits"
                "maximize", free, 7, "more than 6 factors"
                ["maximize", "limit", "limit"], [free; 0 1; 0 1], 2, "several other responses"
                ["maximize", "minimize"], [free; free], 2, "several goals"
                "target", free, 2, "a target"
                "limit", [0 1], 2, "limits only"};
            for row = 1:height(cases)
                kinds = cases{row, 1};
                goals = goalsFor(kinds, cases{row, 2});
                [advised, ~, whyNot] = patworks.doe.internal.stopAdvice( ...
                    1, question, goals, cases{row, 3}, facts);
                testCase.verifyFalse(advised, cases{row, 4});
                testCase.verifySubstring(whyNot, cases{row, 4});
            end
            [~, ~, whyNot] = patworks.doe.internal.stopAdvice(1, question, goalsFor("minimize", free), 6, facts);
            testCase.verifyEqual(whyNot, "");
        end

        function everyRoundNeedsAGapRun(testCase)
            % First runs, two rounds with a gap run, and confirmation runs.
            ids = "R" + (1:12);
            round = @(number, type, gapRun, predicted) struct('RoundNumber', number, 'Type', type, ...
                'GapRun', gapRun, 'Predicted', predicted);
            history = [round(1, "suggested", "", []); round(2, "suggested", "", []); ...
                round(3, "suggested", "R8", [1; 2; 3]); round(4, "confirmation", "", []); ...
                round(5, "suggested", "R11", [1; 2; 3])];
            every = @(history, measured) patworks.doe.internal.everyRoundHasGapRun(history, measured);
            testCase.verifyTrue(every(history, ids.'));
            % Round 2 completed the first runs. Without result a gap run does not count.
            testCase.verifyFalse(every(history, ids([1:7 9:12])));
            % A round of two, or one with GapRun=false; runs of one's own.
            testCase.verifyFalse(every([history; round(6, "suggested", "", [1; 2])], ids));
            testCase.verifyFalse(every([history; round(6, "added", "", [])], ids));
            % Old runs that began the plan are no added round.
            history(1).Type = "added";
            testCase.verifyTrue(every(history, ids));
            % No round yet.
            testCase.verifyFalse(every(history(1:2), ids));
            testCase.verifyFalse(every([], ids));
        end

        % --- Texts ----------------------------------------------------------
        function numbersInSentences(testCase)
            valueText = @patworks.doe.internal.valueText;
            testCase.verifyEqual(valueText(89.44, 2.9, "%"), "89.4 %");
            testCase.verifyEqual(valueText([88.06 91], 2.94, "%"), "88.1 to 91.0 %");
            testCase.verifyEqual(valueText([40.3 55.2], 14.9, ""), "40 to 55");
            testCase.verifyEqual(valueText([-0.004 0.26], 0.264, "mg/L"), "0.00 to 0.26 mg/L");
            testCase.verifyEqual(valueText(1.23456, NaN, "g"), "1.235 g");
            testCase.verifyEqual(valueText(12345, 0, ""), "1.234e+04");
            amountText = @patworks.doe.internal.amountText;
            testCase.verifyEqual(amountText(1, "%", "Yield"), "1 percentage point of Yield");
            testCase.verifyEqual(amountText(1.31, "%"), "1.31 percentage points");
            testCase.verifyEqual(amountText(0.1, "mg/L", "Impurity"), "0.1 mg/L of Impurity");
            testCase.verifyEqual(amountText(1, "", "Taste"), "1 in Taste");
            testCase.verifyEqual(amountText(2500, "g"), "2500 g");
            testCase.verifyEqual(amountText(1234.5, ""), "1234");
        end
        function adviceForTheFirstRuns(testCase)
            facts = textFacts("start", "first", 8);
            facts.NumOld = 0;
            facts.HasPlan = false;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make these 8 first runs. They are spread evenly and do not use results yet.");
            facts = textFacts("start", "first", 1);
            facts.NumOld = 5;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make this run as well as the 5 that are there. At least 5 results are needed " + ...
                "before results can guide the next runs. It lies far from the other runs and " + ...
                "does not use results yet.");
            facts = textFacts("start", "lost", 4);
            facts.NumFailed = 4;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make these 4 runs in place of the failed ones. 4 runs failed. At least 5 " + ...
                "results are needed before results can guide the next runs. If they failed for " + ...
                "the same reason, change the ranges or the procedure first.");
            facts.NumFailed = 1;
            facts.NumSkipped = 3;
            testCase.verifySubstring(patworks.doe.internal.suggestionText(facts), ...
                "Make these 4 runs in place of those without a usable result (1 failed, 3 skipped).");
            % More runs are missing than were lost.
            facts.NumOld = 3;
            facts.NumSkipped = 0;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make these 4 runs as well as the 3 that are there. 1 run failed. At least 5 " + ...
                "results are needed before results can guide the next runs. They are spread " + ...
                "evenly and do not use results yet.");
            facts.NumOld = 1;
            facts.NumSkipped = 2;
            testCase.verifySubstring(patworks.doe.internal.suggestionText(facts), ...
                "as well as the one that is there. 3 runs have no usable result (1 failed, 2 skipped). At");
            facts = textFacts("start", "equal", 3);
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Check the measurement of Yield first: all results are equal. If they are right, " + ...
                "make these 3 runs. They are spread evenly, because equal results give no direction.");
            facts.NumNew = 0;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Check the measurement of Yield first: all results are equal. Equal results give " + ...
                "no direction for the next runs.");
        end
        function adviceToWait(testCase)
            facts = textFacts("wait", "few", 0);
            facts.Counts = [4 3];
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Add the missing results first. 3 of 8 runs have a usable result for Impurity; at " + ...
                "least 5 are needed. If a run will not be made, write skipped in the column State " + ...
                "of the sheet. If it was made but gave no result, write failed.");
            facts = textFacts("wait", "round", 0);
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Add the results of the last round first. None of its 3 runs has a result yet. If " + ...
                "you want more runs before that, set IgnoreAdvice=true.");
            % IgnoreAdvice does not help when every allowed run is planned.
            facts.MaxRuns = 8;
            testCase.verifySubstring(patworks.doe.internal.suggestionText(facts), ...
                "has a result yet. All 8 runs are planned; for more, raise MaxRuns.");
            facts.MaxRuns = [];
            facts.IgnoresAdvice = true;
            testCase.verifyTrue(endsWith(patworks.doe.internal.suggestionText(facts), "has a result yet."));
            facts.LastRound = 1;
            facts.NumNew = 2;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Add the results of the last round first. Its run has no result yet. The 2 runs " + ...
                "are returned because IgnoreAdvice is true.");
        end
        function adviceToGoOn(testCase)
            facts = textFacts("continue", "", 3);
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make these 3 runs, then add their results. The model gives a 41 % chance that " + ...
                "Best, the setting recommended now, cannot be beaten by more than 1 percentage " + ...
                "point of Yield. Run 1 is expected to gain 1.3 percentage points on average, " + ...
                "counting a worse result as zero; a single run can also come out worse.");
            facts.Stop.GainIsGiven = false;
            facts.Stop.WorthwhileGain = [1.234 NaN];
            facts.Stop.WhyNot = "For advice on when to stop, set WorthwhileGain: the smallest " + ...
                "improvement that is worth more runs to you.";
            facts.NumNew = 1;
            facts.Gain = 0.001;
            facts.Units(1) = "";
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make this run, then add its result. The model gives a 41 % chance that Best, the " + ...
                "setting recommended now, cannot be beaten by more than 1.23 in Yield, the scatter " + ...
                "of one run. This run is expected to gain next to nothing. For advice on when to " + ...
                "stop, set WorthwhileGain: the smallest improvement that is worth more runs to you.");
            % High for the first time.
            facts = textFacts("continue", "", 3);
            facts.Stop.Chance = 0.96;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make one more round of 3 runs, then add the results. The model gives a 96 % " + ...
                "chance that Best, the setting recommended now, cannot be beaten by more than 1 " + ...
                "percentage point of Yield. If the next round gives at least 95 % again, stopping " + ...
                "is reasonable.");
            % Judged only; a chance just below the level is not rounded up to it.
            facts = textFacts("continue", "", 0);
            facts.Stop.Chance = 0.9492;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "The model gives a 94 % chance that Best, the setting recommended now, cannot be " + ...
                "beaten by more than 1 percentage point of Yield.");
            % A target.
            facts.Goals = goalsFor(["target", "limit"], [-Inf Inf; -Inf 1.2]);
            facts.Stop.Chance = 1;
            facts.Stop.WhyNot = "A stopping rule for a target has not been tested.";
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "The model gives a chance of more than 99 % that no setting is closer to the " + ...
                "target than Best, the setting recommended now, by more than 1 percentage point of " + ...
                "Yield. Decide yourself when to stop. A stopping rule for a target has not been tested.");
        end
        function adviceForRunsInNoPlan(testCase)
            % Whenever runs are returned, the runs that are there go into a plan first.
            facts = textFacts("continue", "", 2);
            facts.HasPlan = false;
            facts.Stop.WhyNot = "Advice to stop needs two rounds.";
            text = patworks.doe.internal.suggestionText(facts);
            first = "Put the runs you have into a plan first: plan = addRuns(factors, runs). Then " + ...
                "add these 2 runs to it: plan = addRuns(plan, next). Make";
            testCase.verifyTrue(startsWith(text, first));
            testCase.verifyFalse(contains(text, "Advice to stop"));
            for stage = ["first", "lost"]
                facts = textFacts("start", stage, 2);
                facts.HasPlan = false;
                facts.NumFailed = 2;
                testCase.verifyTrue(startsWith(patworks.doe.internal.suggestionText(facts), first), stage);
            end
            % Here something else has to be done before that.
            last = "Put the runs you have into a plan before you add this run: plan = " + ...
                "addRuns(factors, runs), then plan = addRuns(plan, next).";
            cases = ["start", "wait", "wait"; "equal", "round", "few"];
            for k = 1:3
                facts = textFacts(cases(1, k), cases(2, k), 1);
                facts.HasPlan = false;
                testCase.verifyTrue(endsWith(patworks.doe.internal.suggestionText(facts), last), cases(2, k));
                facts.NumNew = 0;
                testCase.verifyFalse(contains(patworks.doe.internal.suggestionText(facts), "addRuns"));
            end
        end
        function adviceForSeveralGoalsAndLimits(testCase)
            facts = textFacts("continue", "", 3);
            facts.Goals = goalsFor(["maximize", "minimize"], [-Inf Inf; -Inf Inf]);
            facts.Stop.WorthwhileGain = [1 0.1];
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make these 3 runs, then add their results. Expected at run 1: Yield 89.0 %, " + ...
                "Impurity 1.00 mg/L. Expected at Best, the setting recommended now: Yield 88.0 %, " + ...
                "Impurity 1.10 mg/L. The model gives a 41 % chance that no setting is better " + ...
                "overall and also better by more than 1 percentage point of Yield or 0.1 mg/L of " + ...
                "Impurity. Compare these gains with the cost of a run and decide yourself when to " + ...
                "stop; a stopping rule for several goals has not been tested.");
            facts.Goals = goalsFor(["limit", "limit"], [80 Inf; -Inf 1.2]);
            facts.Best.LimitChance = 0.93;
            facts.NumNew = 1;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Decide whether these chances are enough for you. Best, the setting recommended " + ...
                "now, keeps all limits with a chance of 93 % for the average of many runs and 62 " + ...
                "% for one new run. If that is enough, confirm Best with 3 new runs. If not, make " + ...
                "this run, expected to lie further inside the limits. For a product where every " + ...
                "batch must pass, look at the 62 %.");
            facts.Best.LimitsMet = false;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Make this run, then add its result.");
        end
        function adviceToStop(testCase)
            facts = textFacts("stop", "", 0);
            facts.Goals = goalsFor("minimize", [-Inf Inf]);
            facts.Names = "Impurity";
            facts.Units = "mg/L";
            facts.Stop.WorthwhileGain = 0.1;
            facts.Stop.Chance = 0.97;
            facts.Stop.Previous = 0.96;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Stopping is reasonable. Make 3 new runs at Best, the setting recommended now, and " + ...
                "compare them with confirmRuns. The model gives a 97 % chance that Best cannot be " + ...
                "beaten by more than 0.1 mg/L of Impurity; the round before it was 96 %. This is a " + ...
                "judgement of the model, not a proof. In simulations fewer than 5 of 100 such stops " + ...
                "were wrong, most of them because a second low point had been missed, and then often " + ...
                "by a lot. If a second low point is plausible, runs of your own in the largest gaps can " + ...
                "look for it, but they do not rule it out.");
            % A round without a gap run, and what would make false stops rarer.
            wrong = "In simulations 5 to 10 of 100 such stops were wrong, most of them because a " + ...
                "second low point had been missed, and then often by a lot. ";
            rarer = ["possible", "Rounds of 3 or more runs keep one run for the largest gap and make this rarer. "
                "off", "Rounds of 3 or more runs with GapRun=true keep one run for the largest gap and " + ...
                "make this rarer. "
                "no", ""];
            for row = 1:3
                facts.GapRuns = rarer(row, 1);
                testCase.verifySubstring(patworks.doe.internal.suggestionText(facts), ...
                    "not a proof. " + wrong + rarer(row, 2) + "If a second low point is plausible");
            end
            facts = textFacts("stop", "", 2);
            facts.Stop.Chance = 0.97;
            facts.Stop.Previous = 0.96;
            text = patworks.doe.internal.suggestionText(facts);
            testCase.verifySubstring(text, "a second peak had been missed");
            % The number was measured without limits.
            testCase.verifySubstring(text, "In simulations without limits ");
            testCase.verifySubstring(text, "with confirmRuns. Check Impurity in these runs too: the " + ...
                "chance that Best keeps its limit is 81 % for the average of many runs and 62 % for " + ...
                "one run. If they break the limit, do not use Best; add the results and ask for the " + ...
                "next runs. The model gives a 97 % chance");
            testCase.verifySubstring(text, "The 2 runs are returned because IgnoreAdvice is true.");
        end
        function adviceAtTheEndOfTheBudget(testCase)
            facts = textFacts("budget", "", 0);
            facts.MaxRuns = 20;
            facts.Stop.Chance = 0.71;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Confirm Best, the setting recommended now, with 3 new runs, beyond the 20 allowed. " + ...
                "All 20 runs are used. The model gives a 71 % chance that Best cannot be beaten by " + ...
                "more than 1 percentage point of Yield. To search further instead, raise MaxRuns.");
            facts.Best.LimitsMet = false;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "All 20 runs are used. To search further, raise MaxRuns.");
            facts.Stage = "waiting";
            facts.Waiting = ["RUN-000019"; "RUN-000020"];
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Add the missing results first. All 20 runs are planned, and 2 of them have no " + ...
                "result yet. Then ask again; Best, the setting recommended now, may change.");
            facts.Stage = "few";
            facts.MaxRuns = 10;
            facts.NumOld = 10;
            facts.Counts = [4 6];
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Raise MaxRuns to get more runs. All 10 runs are used, but only 4 have usable " + ...
                "results; at least 5 are needed. If results are only missing from the sheet, add " + ...
                "them first.");
            % Too few results even if every run that is left gives one.
            facts.NumOld = 8;
            facts.Reachable = 1;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Raise MaxRuns first. With MaxRuns=10 at most 3 results are possible; at least 5 " + ...
                "are needed before results can guide the next runs.");
        end
        function adviceAfterAConfirmation(testCase)
            facts = textFacts("stop", "", 0);
            facts.ConfirmedSetting = "Temperature = 61 degC, pH = 6.4";
            facts.Confirmation = table(["Yield"; "Impurity"], [3; 3], [89.4; 1.1], [89.5; 1.1], ...
                [88.1; 0.95], [91; 1.25], [true; true], VariableNames=["Response", "NumRuns", ...
                "Mean", "Predicted", "Lower", "Upper", "Inside"]);
            facts.Confirmed = "agrees";
            agree = "The 3 confirmation runs agree with the model: average Yield 89.4 %, expected " + ...
                "88.1 to 91.0 %; average Impurity 1.10 mg/L, expected 0.95 to 1.25 mg/L.";
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "You can use the confirmed setting, Temperature = 61 degC, pH = 6.4. " + agree + ...
                " This does not show that no better setting exists, or that this one will hold on " + ...
                "other days or with other raw material.");
            facts.Status = "continue";
            facts.NumNew = 1;
            testCase.verifySubstring(patworks.doe.internal.suggestionText(facts), ...
                agree + " Make this run, then add its result. The model gives");

            % Impurity is still being measured.
            facts.Status = "stop";
            facts.NumNew = 0;
            facts.Confirmed = "incomplete";
            partly = facts;
            partly.Confirmation.NumRuns(2) = 0;
            for name = ["Mean", "Lower", "Upper"], partly.Confirmation.(name)(2) = NaN; end
            partly.Confirmation.Inside(2) = false;
            text = "Add the missing results of Impurity for the 3 confirmation runs first. So far " + ...
                "they agree with the model: average Yield 89.4 %, expected 88.1 to 91.0 %.";
            testCase.verifyEqual(patworks.doe.internal.suggestionText(partly), text + " Then ask again.");
            partly.Status = "budget";
            partly.MaxRuns = 20;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(partly), ...
                text + " Then ask again. All 20 runs are used.");
            partly.Status = "continue";
            partly.NumNew = 1;
            testCase.verifyTrue(startsWith(patworks.doe.internal.suggestionText(partly), ...
                text + " Make this run, then add its result. The model gives"));
            facts.Status = "continue";
            facts.NumNew = 1;

            % They keep to the model, but not to the limit of 1.2 mg/L.
            facts.Confirmation.Mean(2) = 1.24;
            facts.Confirmed = "limit";
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                "Do not rely on the setting Temperature = 61 degC, pH = 6.4. The 3 confirmation " + ...
                "runs agree with the model, but average Impurity is 1.24 mg/L and the limit is 1.2 " + ...
                "mg/L. Then make this run, which already uses the new results.");

            facts.Confirmation.Mean(1) = 84;
            facts.Confirmation.Inside(1) = false;
            facts.Confirmed = "differs";
            text = "Do not rely on the setting Temperature = 61 degC, pH = 6.4. The 3 confirmation " + ...
                "runs do not agree with the model: average Yield 84.0 %, expected 88.1 to 91.0 %. " + ...
                "Check the entries, and whether raw material, instrument or procedure has changed. " + ...
                "If nothing has changed, the model was wrong there.";
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                text + " Then make this run, which already uses the new results.");
            facts.Status = "budget";
            facts.NumNew = 0;
            facts.MaxRuns = 20;
            testCase.verifyEqual(patworks.doe.internal.suggestionText(facts), ...
                text + " All 20 runs are used: raise MaxRuns to go on.");
        end
        function remarksOfTheChecks(testCase)
            facts = remarkFacts();
            testCase.verifyEqual(height(patworks.doe.internal.suggestionRemarks(facts)), 0);
            facts.Doubtful = table("Yield", "RUN-000003", 98, 40.2, 55.1, ...
                VariableNames=["Response", "RunID", "Value", "Lower", "Upper"]);
            facts.Ranges.TooSure(2) = true;
            facts.Ranges.NumUnlike(2) = 3;
            facts.Ranges.NumRounds(2) = 5;
            facts.Ranges.Rounds{2} = [3 4 6];
            facts.Best.LimitsMet = false;
            facts.Best.LimitChance = 0.349;
            facts.Check.R2(1) = -0.1;
            facts.Check.R2(2) = -0.1;            % a response with limits only does not count
            facts.Check.QuadraticServes(:) = "yes";
            facts.Results(:, 2) = [1; 45; 10];
            facts.Waiting = "RUN-000007";
            remarks = patworks.doe.internal.suggestionRemarks(facts);
            testCase.verifyEqual(remarks.IsBefore, [true; true; true; true; false; false; false]);
            testCase.verifyEqual(remarks.Text, [ ...
                "Check the entry of run RUN-000003 first: Yield 98 %, expected 40 to 55 % from the " + ...
                "other runs. If it is a typing error, correct it. If you know what went wrong in " + ...
                "the run, write withdrawn in State and the reason in Note. If you find no fault, " + ...
                "keep the result and repeat the run: it may be a real improvement."
                "Do not rely on the chances given here. In 3 of the last 5 rounds that can be " + ...
                "judged Impurity came out unlike the prediction. Repeat an earlier run to see " + ...
                "whether the process has shifted, and check the entries of rounds 3, 4 and 6."
                "Do not confirm Best yet. No setting reaches a chance of 80 % to keep all limits; " + ...
                "Best is the most likely one, with 34 %. If this stays low after more rounds, " + ...
                "check whether the limits can be met within these ranges."
                "Treat the predictions and chances as rough for now. The model predicts Yield of a " + ...
                "run from the other runs no better than the plain average does."
                "You can also work with a second-order model: fitResponseSurface, findBestSetting, " + ...
                "confirmRuns. It describes these runs well: predicting each run from the others, " + ...
                "its error is 1.1 percentage points of Yield, against 4 for the model used here. It " + ...
                "cannot show a second optimum."
                "Use log10 of Impurity instead of Impurity: its largest result is 45 times its " + ...
                "smallest. Convert the results, the limits and the worthwhile gain, all of them."
                "RUN-000007 has no result and counts as waiting. If it will not be made, write " + ...
                "skipped in the column State."]);

            facts = remarkFacts();
            facts.Best.AtBound = "Temperature";
            facts.Best.AtUpperBound = true;
            facts.Waiting = "RUN-" + (1:5).';
            remarks = patworks.doe.internal.suggestionRemarks(facts);
            testCase.verifyEqual(remarks.Text, ["Consider a wider range of Temperature, if it is " + ...
                "safe and the equipment allows it. Best lies at the upper end, so better settings " + ...
                "may lie beyond it."; "RUN-1, RUN-2 and 3 more runs have no result and count as " + ...
                "waiting. If they will not be made, write skipped in the column State."]);
            facts.Best.AtBound = ["Temperature", "pH"];
            facts.Best.AtUpperBound = [true false];
            facts.OutOfReach = [false true];
            remarks = patworks.doe.internal.suggestionRemarks(facts);
            testCase.verifySubstring(remarks.Text(1), "All results of Impurity are equal and outside");
            testCase.verifySubstring(remarks.Text(2), "Consider wider ranges of Temperature and pH");
            % Without a recommended setting only the results themselves are judged.
            facts.Best = [];
            testCase.verifyEqual(height(patworks.doe.internal.suggestionRemarks(facts)), 1);
        end
        function placeOfTheRemarks(testCase)
            facts = textFacts("continue", "", 3);
            facts.Remarks = table(["A1."; "A2."; "B1."; "B2."], [true; true; false; false], ...
                VariableNames=["Text", "IsBefore"]);
            [text, rest] = patworks.doe.internal.suggestionText(facts);
            testCase.verifyTrue(startsWith(text, "A1. A2. Make these 3 runs"));
            testCase.verifyTrue(endsWith(text, "worse. B1."));
            testCase.verifyEqual(rest, "B2.");
            % The second high chance in a row, but the numbers are not trusted.
            facts.IsTrusted = false;
            facts.Stop.Chance = 0.97;
            facts.Stop.Previous = 0.96;
            testCase.verifyTrue(startsWith(patworks.doe.internal.suggestionText(facts), ...
                "Do not stop yet, although the model gives a 97 % chance that nothing is better by " + ...
                "more than the worthwhile gain. A1. A2. Make these 3 runs"));
            facts = textFacts("wait", "round", 0);
            facts.Remarks = table("A1.", true, VariableNames=["Text", "IsBefore"]);
            [text, rest] = patworks.doe.internal.suggestionText(facts);
            testCase.verifyFalse(contains(text, "A1."));
            testCase.verifyEqual(rest, "A1.");
        end
    end
end

function goals = goalsFor(kinds, limits)
    targets = NaN(1, numel(kinds));
    targets(kinds == "target") = 85;
    goals = patworks.doe.internal.goalSettings(struct('Goals', kinds, 'Limits', limits, ...
        'Targets', targets, 'Importance', []), numel(kinds));
end

function [question, goals, facts] = stopQuestion()
    % Two suggested rounds with results; the chance before the second was 0.96.
    goals = goalsFor(["maximize", "limit"], [-Inf Inf; -Inf 1.2]);
    question = struct('Goals', goals.Kind, 'Limits', goals.Limits, 'LimitChance', 0.8, ...
        'WorthwhileGain', [1 NaN], 'Condition', "", 'OnlyLevels', strings(1, 0));
    history = [struct('Type', "suggested", 'RoundNumber', 1, 'Question', question, 'StopChance', NaN)
        struct('Type', "suggested", 'RoundNumber', 2, 'Question', question, 'StopChance', 0.96)];
    facts = struct('GainIsGiven', true, 'HasPlan', true, 'History', history, 'ResultRounds', [1 2], ...
        'IsWaiting', false, 'LimitsMet', true, 'Confirmed', "", 'IsTrusted', true);
end

function facts = textFacts(status, stage, numNew)
    % Yield in percent to maximize and Impurity with a limit, 8 runs so far.
    facts = struct('Status', status, 'Stage', stage, 'NumNew', numNew, 'MaxRuns', [], ...
        'NumOld', 8, 'NumFailed', 0, 'NumWithdrawn', 0, 'NumSkipped', 0, ...
        'Waiting', strings(0, 1), 'LastRound', 3, 'Needed', 5, 'Counts', [8 8], ...
        'Reachable', 8, 'IgnoresAdvice', false, ...
        'HasPlan', true, 'Goals', goalsFor(["maximize", "limit"], [-Inf Inf; -Inf 1.2]), ...
        'Names', ["Yield", "Impurity"], 'Units', ["%", "mg/L"], ...
        'Remarks', table(strings(0, 1), false(0, 1), VariableNames=["Text", "IsBefore"]), ...
        'IsTrusted', true, 'Predicted', [89 1], 'Gain', 1.31, 'RunSD', [1.2 0.1], ...
        'Confirmed', "", 'Confirmation', table(), 'ConfirmedSetting', "", 'GapRuns', "every");
    facts.Stop = struct('Chance', 0.41, 'WorthwhileGain', [1 NaN], 'GainIsGiven', true, ...
        'Previous', NaN, 'Advised', false, 'WhyNot', "");
    facts.Best = struct('Predicted', [88 1.1], 'LimitChance', 0.81, 'NewRunLimitChance', 0.62, ...
        'LimitsMet', true);
end

function facts = remarkFacts()
    % Nothing to remark.
    names = ["Yield"; "Impurity"];
    facts = struct('Names', names.', 'Units', ["%", "mg/L"], ...
        'Goals', goalsFor(["maximize", "limit"], [-Inf Inf; -Inf 1.2]), ...
        'Results', [80 1; 85 2; NaN NaN], 'Waiting', strings(0, 1), 'LimitChance', 0.8, ...
        'OutOfReach', [false false]);
    facts.Best = struct('LimitsMet', true, 'LimitChance', 0.9, 'AtBound', strings(1, 0), ...
        'AtUpperBound', false(1, 0));
    facts.Doubtful = table(strings(0, 1), strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), ...
        VariableNames=["Response", "RunID", "Value", "Lower", "Upper"]);
    facts.Ranges = table(names, [5; 5], [0; 1], {zeros(1, 0); 4}, [false; false], ...
        VariableNames=["Response", "NumRounds", "NumUnlike", "Rounds", "TooSure"]);
    facts.Check = table(names, [0.7; 0.8], [4; 0.24], [1.1; 0.16], ["yes"; "cannot judge"], ...
        VariableNames=["Response", "R2", "Error", "QuadraticError", "QuadraticServes"]);
end

function coffee = coffeeExperiment()
    % 24 evenly spread brews in three rounds.
    coffee = demoSupport.tastingProcess();
    coffee.Space = patworks.doe.internal.searchFactors(coffee.Factors, [], [], false);
    runs = patworks.doe.internal.startRuns(coffee.Space, 24, zeros(0, 3));
    round = repelem((1:3).', 8);
    y = zeros(24, 2);
    for k = 1:3, y(round == k, :) = coffee.Taste(runs(round == k, :), k); end
    coffee.Model = patworks.doe.GaussianProcessModel(coffee.Factors, runs, y, Blocks=round, ...
        ResponseNames=coffee.ResponseNames);
    goals = patworks.doe.internal.goalSettings(struct('Goals', coffee.Goals, 'Limits', coffee.Limits, ...
        'Targets', [], 'Importance', []), 2);
    coffee.Goals = patworks.doe.internal.processGoals( ...
        coffee.Model.Processes, goals, coffee.Space, coffee.Model.CodedRuns);
end

function [model, space] = twoLabels()
    % One category with two labels and two responses.
    schema = patworks.doe.FactorSchema("Resin", Types="categorical", Levels={["P", "Q"]});
    runs = table(["P"; "Q"; "P"; "Q"; "P"; "Q"], VariableNames="Resin");
    y = [1 0.6; 2 0.9; 1.9 1.3; 1.2 0.4; 0.8 0.7; 2.3 1.2];
    model = patworks.doe.GaussianProcessModel(schema, runs, y);
    space = patworks.doe.internal.searchFactors(schema, [], [], false);
end

function [average, covariance] = labelPosterior(fit, s)
    % Mean and covariance of the true response at the labels 1 and 2 for one
    % parameter set, by explicit inverses.
    layout = fit.Layout;
    output = exp(fit.Theta(s, layout.Output));
    alike = 1/(1 + exp(-fit.Theta(s, layout.Correlation)));
    kernel = @(a, b) output*(1 - (1 - alike)*(a ~= b.'));
    number = numel(fit.Y);
    inverse = inv(kernel(fit.Labels, fit.Labels) + ...
        (exp(fit.Theta(s, layout.Noise)) + 1e-9)*eye(number));
    y = (fit.Y - fit.Center)/fit.Scale;
    precision = sum(inverse, 'all');
    middle = sum(inverse*y)/precision;
    cross = kernel([1; 2], fit.Labels);
    rest = 1 - sum(cross*inverse, 2);
    average = fit.Center + fit.Scale*(middle + cross*(inverse*(y - middle)));
    covariance = kernel([1; 2], [1; 2]) - cross*inverse*cross.' + rest*rest.'/precision;
    covariance = fit.Scale^2*(covariance + covariance.')/2;
end

function plan = historyOf(rounds)
    % A plan with five old runs and two rounds of four, the model responses in
    % the order Impurity, Yield in the second round.
    plan.Schema = patworks.doe.FactorSchema(["T", "Resin"], Types=["continuous", "categorical"], ...
        Bounds=[40 80; NaN NaN], Levels={[], ["P", "Q"]});
    plan.RunIDs = compose("RUN-%06d", (1:13).');
    planned = table(linspace(40, 80, 13).', repmat("P", 13, 1), VariableNames=["T", "Resin"]);
    plan.PhysicalRuns = planned;
    plan.MadeRuns = planned;
    plan.MadeRuns.T(9) = plan.MadeRuns.T(9) - 1;     % fourth run of the first round
    plan.MadeRuns.T(7) = plan.MadeRuns.T(7) + 1e-7;  % rounding only
    first = struct('RoundNumber', 2, 'RunIDs', plan.RunIDs(6:9), ...
        'Question', struct('ResponseNames', ["Yield", "Impurity"]), 'Predicted', rounds(1).Predicted, ...
        'Covariance', rounds(1).Covariance, 'PlannedRuns', planned(6:9, :));
    second = struct('RoundNumber', 3, 'RunIDs', plan.RunIDs(10:13), ...
        'Question', struct('ResponseNames', ["Impurity", "Yield"]), ...
        'Predicted', rounds(2).Predicted(:, [2 1]), 'Covariance', rounds(2).Covariance(:, :, [2 1]), ...
        'PlannedRuns', planned(10:13, :));
    added = struct('RoundNumber', 4, 'RunIDs', strings(0, 1), 'Question', [], 'Predicted', [], ...
        'Covariance', [], 'PlannedRuns', planned([], :));   % a table: no prediction
    plan.History = [first; second; added];
    plan.Results = [rounds(1).Y; rounds(2).Y];
end

function values = columnsOf(values, number)
    if iscell(values), values = zeros(number, 0); end
end

function fit = referenceFit(item, r)
    response = item.Responses(r);
    labels = columnsOf(item.Labels, 8);
    hasBlocks = any(item.Block ~= 1);
    fit = struct('IsConstant', false, 'Center', mean(response.Y), 'Scale', std(response.Y), ...
        'Layout', patworks.doe.internal.processPrior(2, size(labels, 2), hasBlocks, 2), ...
        'HasBlocks', hasBlocks, 'Unit', item.Unit, 'Labels', labels, 'Block', item.Block, ...
        'Y', response.Y);
    fit = patworks.doe.internal.processFactors(fit, response.Theta, item.Weight);
end

function order = orderOf(values)
    [~, order] = sort(values);
end
