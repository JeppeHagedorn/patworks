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
            % With enough runs it is a good setting of the true process.
            truth = coffee.Truth(best.Setting);
            testCase.verifyGreaterThan(truth(1), 3.2);

            % Not next to a run that failed there.
            other = patworks.doe.internal.bestByChance(fits, coffee.Goals, coffee.Space, runs, Failed=best.Coded);
            testCase.verifyGreaterThan(max(abs(other.Coded - best.Coded))/2, 0.02);

            % A limit that no setting keeps often enough: the likeliest setting.
            goals = coffee.Goals;
            goals.Limits(2, 2) = 0.2;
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
        function chanceForACoffee(testCase)
            % Up to 1100 settings with a limit. A larger gain is less likely, and
            % a poor setting is likely to be beaten.
            coffee = testCase.Coffee;
            fits = coffee.Model.Processes;
            runs = coffee.Model.CodedRuns;
            best = [0.25 -0.35 0.5];
            [chance, info] = patworks.doe.internal.stopChance( ...
                fits, coffee.Goals, coffee.Space, best, runs, [0.2 NaN]);
            testCase.verifyTrue(info.NumSettings > 300 && info.NumSettings <= 1101 + size(runs, 1));
            larger = patworks.doe.internal.stopChance(fits, coffee.Goals, coffee.Space, best, runs, [1 NaN]);
            testCase.verifyGreaterThan(larger, chance);
            poor = patworks.doe.internal.stopChance(fits, coffee.Goals, coffee.Space, ...
                [-0.9 -0.9 0.9], runs, [0.2 NaN]);
            testCase.verifyLessThan(poor, 0.05);
            testCase.verifyEqual(patworks.doe.internal.stopChance( ...
                fits, coffee.Goals, coffee.Space, best, runs, [0.2 NaN]), chance);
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
            testCase.verifyEqual([doubtful.Row, doubtful.Value], [6, y(6, 2)]);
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
    end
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
