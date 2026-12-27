classdef DOEFindBestSettingTest < matlab.unittest.TestCase
    %DOEFindBestSettingTest - Check the search for the setting that meets the goals
    %   Best settings of a simulated process come from
    %   doe_windows_reference.json (sequential quadratic programming in Python
    %   from 40 starts); the other expected values are closed forms or dense
    %   grids that the test evaluates itself.
    properties (TestParameter)
        ReferenceCase = struct('prediction', 1, 'twoGoals', 2, 'interval', 3)
    end
    properties
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            folder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(folder)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
            testCase.Reference = jsondecode(fileread( ...
                fullfile(folder, 'fixtures', 'doe_windows_reference.json')));
        end
    end
    methods (Test)
        % --- Independent optima ---------------------------------------------
        function matchesTheReference(testCase, ReferenceCase)
            expected = testCase.Reference.Best.Cases{ReferenceCase};
            model = exampleModel(testCase.Reference.Example);
            require = "prediction";
            if ReferenceCase == 3, require = "interval"; end
            goals = reshape(string(expected.Goals), 1, []);
            best = patworks.doe.findBestSetting(model, Goals=goals, Limits=[85 Inf; -Inf 1.3], ...
                Require=require, Round=false);
            range = reshape(testCase.Reference.Impossible.ResponseRange, 1, []);
            testCase.verifyEqual(best.ResponseRange, range, RelTol=1e-9);
            testCase.verifyEqual(best.Predicted, expected.Predicted.', AbsTol=1e-3*range);
            testCase.verifyEqual((best.Upper - best.Lower)/2, expected.HalfWidthNewRun.', ...
                RelTol=1e-2);
            testCase.verifyEqual(best.Desirability, expected.Desirability, AbsTol=1e-5);
            testCase.verifyEqual(best.Score, best.Desirability);
            alone = testCase.Reference.Best.BestAlone.';
            alone(goals == "limit") = NaN;
            testCase.verifyEqual(best.BestAlone, alone, AbsTol=1e-5*range);
            testCase.verifyTrue(best.AllLimitsMet);
            testCase.verifyEqual(best.LimitsMet, [true true]);
            testCase.verifyFalse(best.Rounded);
            testCase.verifyEqual(best.Setting, best.ExactSetting);
            switch ReferenceCase
                case 1
                    % The setting may differ along the limit; a run there
                    % misses the limit every second time.
                    testCase.verifyEqual(best.Predicted(2), 1.3, AbsTol=1e-5);
                    testCase.verifyEqual(best.RangeInside, [true false]);
                    testCase.verifySubstring(char(best.Scope), 'can miss a limit');
                    testCase.verifyEqual(best.ScaleEnds, [85 alone(1); NaN NaN], AbsTol=1e-3);
                case 2
                    testCase.verifyEqual(best.Setting{:, :}, expected.Physical.', ...
                        AbsTol=5e-4*[40 3 50]);
                    testCase.verifyEqual(best.ScaleEnds, [85 alone(1); alone(2) 1.3], AbsTol=1e-3);
                otherwise
                    testCase.verifyEqual(best.RangeInside, [true true]);
                    testCase.verifyEqual(best.Upper(2), 1.3, AbsTol=1e-4);
                    testCase.verifyFalse(contains(best.Scope, "can miss"));
            end
        end
        function closedForms(testCase)
            % The largest value lies inside the square.
            model = exactModel(@(x, y) 10 - (x - 0.3).^2 - 2*(y + 0.4).^2);
            best = patworks.doe.findBestSetting(model, Goals="maximize");
            testCase.verifyEqual(best.ExactSetting{:, :}, [0.3 -0.4], AbsTol=1e-3);
            testCase.verifyEqual(best.Setting{:, :}, [0.3 -0.4]);        % as typed
            testCase.verifyEqual(best.Predicted, 10, AbsTol=1e-9);
            testCase.verifyEqual(best.Desirability, 1, AbsTol=1e-6);
            % x+y inside a circle of radius sqrt(1/2).
            model = exactModel(@(x, y) [x + y, x.^2 + y.^2]);
            best = patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; -Inf 0.5]);
            testCase.verifyEqual(best.ExactSetting{:, :}, [0.5 0.5], AbsTol=2e-3);
            testCase.verifyEqual(best.Setting{:, :}, [0.5 0.5]);
            testCase.verifyTrue(best.AllLimitsMet);                      % exactly on it
            % The scale of x+y runs from -2 to 2.
            testCase.verifyEqual(best.Desirability, 0.75, AbsTol=1e-6);
            % x+2y with x+y <= 1/2: the corner (-1/2, 1).
            model = exactModel(@(x, y) x + 2*y);
            allowed = @(runs) runs.x + runs.y <= 0.5 + 1e-12;
            best = patworks.doe.findBestSetting(model, Goals="maximize", ConstraintFcn=allowed);
            testCase.verifyEqual(best.Setting{:, :}, [-0.5 1]);
            testCase.verifyTrue(allowed(best.ExactSetting));
            testCase.verifyEqual(best.BestAlone, 1.5, AbsTol=1e-5);
        end
        function mixturesAddUpToOne(testCase)
            schema = doetest.mixtureSchema();
            runs = patworks.doe.internal.candidateGrid(schema, 4, true, 20000);
            a = runs.Water; b = runs.Ethanol; c = runs.Acetone;
            y = [4*a.*b + 1.2*b.*c, a.*b + b.*c + a.*c];
            model = patworks.doe.fitResponseSurface(schema, runs, y, Model="quadratic");
            best = patworks.doe.findBestSetting(model, Goals=["maximize", "none"]);
            testCase.verifyEqual(best.ExactSetting{:, :}, [0.5 0.5 0], AbsTol=1e-3);
            testCase.verifyEqual(best.Setting{:, :}, [0.5 0.5 0]);
            best = patworks.doe.findBestSetting(model, Goals=["none", "maximize"]);
            testCase.verifyEqual(best.ExactSetting{:, :}, [1 1 1]/3, AbsTol=1e-3);
            testCase.verifyEqual(best.Step, [0.01 0.01 0.01]);
            % Two parts of 0.33 and one of 0.34.
            testCase.verifyEqual(sort(best.Setting{:, :}), [0.33 0.33 0.34], AbsTol=1e-15);
        end
        function categoriesAreChosen(testCase)
            schema = patworks.doe.FactorSchema(["Time", "Catalyst"], ...
                Types=["continuous", "categorical"], Bounds=[0 60; NaN NaN], ...
                Levels={[], ["Pd", "Ni", "Cu"]});
            time = repmat([0; 30; 60], 3, 1);
            labels = repelem(["Pd"; "Ni"; "Cu"], 3);
            % Ni is best at the start, Cu at the end and overall.
            y = 5*(labels == "Ni") + (labels == "Cu").*time/6 - (labels == "Ni").*time/60;
            model = patworks.doe.fitResponseSurface(schema, ...
                table(time, labels, VariableNames={'Time', 'Catalyst'}), y, Model="interactions");
            best = patworks.doe.findBestSetting(model, Goals="maximize");
            testCase.verifyEqual(best.Setting, table(60, "Cu", VariableNames={'Time', 'Catalyst'}));
            testCase.verifyEqual(best.Step, [0.5 NaN]);
            best = patworks.doe.findBestSetting(model, Goals="maximize", ...
                ConstraintFcn=@(runs) runs.Catalyst ~= "Cu");
            testCase.verifyEqual(best.Setting, table(0, "Ni", VariableNames={'Time', 'Catalyst'}));
            testCase.verifyEqual(best.Predicted, 5, AbsTol=1e-9);
        end

        % --- Goals and limits -----------------------------------------------
        function limitsOnlyGivesTheDeepestSetting(testCase)
            % Without scatter the distance is a share of the range: halfway.
            model = exactModel(@(x, y) [x, x - y]);
            best = patworks.doe.findBestSetting(model, Goals=["limit", "none"], ...
                Limits=[-0.5 0.3; -Inf Inf]);
            testCase.verifyEqual(best.Predicted(1), -0.1, AbsTol=1e-9);
            testCase.verifyEqual(best.Score, 0.4/2, AbsTol=1e-9);
            testCase.verifySubstring(char(best.ScoreMeaning), 'share of the range');
            testCase.verifyEqual(best.Desirability, NaN);
            testCase.verifyEqual(best.ScaleEnds, NaN(2));
            % With scatter it counts in standard errors. A dense grid of the
            % region finds nothing deeper.
            model = exampleModel(testCase.Reference.Example);
            limits = [85 Inf; -Inf 1.3];
            best = patworks.doe.findBestSetting(model, Goals="limit", Limits=limits, Round=false);
            testCase.verifySubstring(char(best.ScoreMeaning), 'standard errors');
            [T, pH, time] = ndgrid(linspace(40, 80, 41), linspace(5, 8, 41), linspace(10, 60, 41));
            settings = table(T(:), pH(:), time(:), VariableNames={'Temperature', 'pH', 'Time'});
            depth = depthInside(model, settings, limits);
            testCase.verifyGreaterThan(best.Score, max(depth) - 1e-9);
            testCase.verifyLessThan(best.Score, max(depth) + 0.02);
            testCase.verifyEqual(depthInside(model, best.Setting, limits), best.Score, RelTol=1e-9);
            % The same optimum from sequential quadratic programming.
            testCase.verifyEqual(best.Score, 2.92738, AbsTol=5e-4);
        end
        function targetsAreReached(testCase)
            model = exactModel(@(x, y) [x, x - y]);
            best = patworks.doe.findBestSetting(model, Goals=["target", "none"], Targets=[0.4 NaN]);
            testCase.verifyEqual(best.Predicted(1), 0.4, AbsTol=1e-9);
            testCase.verifyEqual(best.Desirability, 1, AbsTol=1e-9);
            % The other response keeps x at -0.2; the scale is one range long.
            best = patworks.doe.findBestSetting(model, Goals=["target", "limit"], ...
                Targets=[0.4 NaN], Limits=[-Inf Inf; -Inf -1.2]);
            testCase.verifyEqual(best.Setting{:, :}, [-0.2 1], AbsTol=1e-12);
            testCase.verifyEqual(best.ScaleEnds(1, :), [-1.6 2.4], AbsTol=1e-9);
            testCase.verifyEqual(best.Desirability, 0.7, AbsTol=1e-6);
            % A target outside what the response reaches: as close as possible.
            best = patworks.doe.findBestSetting(model, Goals=["target", "none"], Targets=[30 NaN]);
            testCase.verifyEqual(best.Predicted(1), 1, AbsTol=1e-9);
            testCase.verifyEqual(best.ScaleEnds(1, :), [-1 32], AbsTol=1e-9);
        end
        function importanceWeighsTheGoals(testCase)
            % x up and x down: d = ((1+x)/2)^w * ((1-x)/2)^(1-w) at x = 2w-1.
            model = exactModel(@(x, y) [x, x + 0*y]);
            for importance = {[1 1], [3 1], [1 4]}
                weight = importance{1}(1)/sum(importance{1});
                best = patworks.doe.findBestSetting(model, Goals=["maximize", "minimize"], ...
                    Importance=importance{1}, Round=false);
                testCase.verifyEqual(best.Predicted(1), 2*weight - 1, AbsTol=2e-3);
                testCase.verifyEqual(best.Desirability, weight^weight*(1 - weight)^(1 - weight), ...
                    AbsTol=1e-6);
            end
            testCase.verifyEqual(best.BestAlone, [1 -1], AbsTol=1e-6);
        end
        function noneIsIgnored(testCase)
            example = testCase.Reference.Example;
            [both, runs, schema] = exampleModel(example);
            yield = patworks.doe.fitResponseSurface(schema, runs, example.Responses(:, 1), ...
                Model="quadratic");
            best = patworks.doe.findBestSetting(both, Goals=["maximize", "none"]);
            alone = patworks.doe.findBestSetting(yield, Goals="maximize");
            testCase.verifyEqual(best.Setting, alone.Setting);
            testCase.verifyEqual(best.Predicted(1), alone.Predicted, RelTol=1e-10);
            testCase.verifyEqual(best.BestAlone, [alone.BestAlone NaN], RelTol=1e-9);
            testCase.verifyEqual(alone.BestAlone, testCase.Reference.Best.BestAlone(1), RelTol=1e-7);
        end
        function impossibleLimitsAreAResult(testCase)
            expected = testCase.Reference.Impossible;
            model = exampleModel(testCase.Reference.Example);
            best = patworks.doe.findBestSetting(model, Goals=["none", "minimize"], ...
                Limits=[-Inf Inf; -Inf 0.5], Round=false);
            testCase.verifyEqual(best.Predicted(2), expected.ImpurityAlone.Predicted, AbsTol=1e-4);
            testCase.verifyEqual(best.Score, expected.ImpurityAlone.Score, AbsTol=1e-4);
            testCase.verifyEqual(best.LimitsMet, [true false]);
            testCase.verifyFalse(best.AllLimitsMet);
            testCase.verifyEqual(best.Desirability, 0);
            % Both limits are missed by the same share of their range.
            best = patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[85 Inf; -Inf 0.5], Round=false);
            range = best.ResponseRange;
            testCase.verifyEqual(best.Predicted, expected.Both.Predicted.', AbsTol=1e-3*range);
            testCase.verifyEqual(best.Score, expected.Both.Score, AbsTol=1e-4);
            testCase.verifyEqual([85 - best.Predicted(1), best.Predicted(2) - 0.5]./range, ...
                -best.Score*[1 1], AbsTol=1e-4);
            testCase.verifyEqual(best.LimitsMet, [false false]);
            testCase.verifySubstring(char(best.Scope), 'No setting was found');
            testCase.verifySubstring(char(best.ScoreMeaning), 'largest violation');
        end
        function constantResponsesDoNotDecide(testCase)
            model = exactModel(@(x, y) [x + y, 7 + 0*x]);
            best = patworks.doe.findBestSetting(model, Goals="maximize");
            testCase.verifyEqual(best.Setting{:, :}, [1 1]);
            testCase.verifyEqual(best.ResponseRange, [4 0], AbsTol=1e-9);
            testCase.verifyEqual(best.ScaleEnds(2, :), [NaN NaN]);
            testCase.verifyEqual(best.Desirability, 1, AbsTol=1e-9);
            testCase.verifySubstring(char(best.Scope), 'leaves out response 2');
            % Exactly on its limit: kept. Beyond it: nothing helps.
            best = patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; 7 Inf]);
            testCase.verifyTrue(best.AllLimitsMet);
            testCase.verifyEqual(best.Setting{:, :}, [1 1]);
            best = patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; 8 Inf]);
            testCase.verifyEqual(best.LimitsMet, [true false]);
            testCase.verifyEqual(best.Score, -1);
            testCase.verifyEqual(best.Desirability, 0);
            testCase.verifyFalse(best.AllLimitsMet);
            % The goal and the limits of the other response still count.
            testCase.verifyEqual(best.Setting{:, :}, [1 1]);
            testCase.verifySubstring(char(best.Scope), 'limits of response 2');
            best = patworks.doe.findBestSetting(model, Goals="limit", Limits=[1 Inf; 8 Inf]);
            testCase.verifyEqual(best.LimitsMet, [true false]);
            testCase.verifyEqual(best.Score, -1);
            testCase.verifyEqual(best.Setting{:, :}, [1 1]);             % the deepest
            % x+y reaches 2 of the 5 asked for.
            best = patworks.doe.findBestSetting(model, Goals="limit", Limits=[5 Inf; 8 Inf]);
            testCase.verifyEqual(best.LimitsMet, [false false]);
            testCase.verifyEqual(best.Setting{:, :}, [1 1]);
            testCase.verifySubstring(char(best.Scope), 'misses them least');
        end
        function constantResponsesWithScatterDoNotDecide(testCase)
            % A second model that is only an average has a range of a new run,
            % and the same everywhere. It must not move the setting.
            example = testCase.Reference.Example;
            [model, runs, schema] = exampleModel(example);
            average = patworks.doe.fitResponseSurface(schema, runs, example.Responses(:, 1), ...
                Terms=zeros(1, 3));
            limits = [85 Inf; -Inf 1.3];
            for goal = ["limit", "maximize"]
                for require = ["prediction", "interval"]
                    alone = patworks.doe.findBestSetting(model, Goals=[goal, "limit"], ...
                        Limits=limits, Require=require);
                    both = patworks.doe.findBestSetting({model, average}, ...
                        Goals=[goal, "limit", "limit"], Limits=[limits; 0 Inf], Require=require);
                    testCase.verifyEqual(both.Setting, alone.Setting);
                    testCase.verifyEqual(both.Score, alone.Score, RelTol=1e-12);
                    both = patworks.doe.findBestSetting({model, average}, ...
                        Goals=[goal, "limit", "limit"], Limits=[limits; 1000 Inf], Require=require);
                    testCase.verifyEqual(both.Setting, alone.Setting);
                    testCase.verifyEqual(both.LimitsMet, [true true false]);
                    testCase.verifyEqual(both.Score, -1);
                end
            end
        end
        function goalsThatNoSettingChangesAreNotRated(testCase)
            % The second response is 7 everywhere: no success, 93 off target.
            model = exactModel(@(x, y) [x + y, 7 + 0*x]);
            for limit = [-Inf 1]
                goals = ["none", "target"];
                if limit == 1, goals(1) = "limit"; end
                best = patworks.doe.findBestSetting(model, Goals=goals, Targets=[NaN 100], ...
                    Limits=[limit Inf; -Inf Inf]);
                testCase.verifyEqual(best.Predicted(2), 7, AbsTol=1e-9);
                testCase.verifyTrue(best.AllLimitsMet);
                testCase.verifyGreaterThanOrEqual(best.Predicted(1), limit - 1e-9);
                testCase.verifyEqual([best.Desirability, best.Score], [NaN NaN]);
                testCase.verifySubstring(char(best.Scope), 'does not matter for the goals');
                testCase.verifySubstring(char(best.ScoreMeaning), 'equally good');
            end
            % A broken limit is still a zero.
            best = patworks.doe.findBestSetting(model, Goals=["limit", "target"], ...
                Targets=[NaN 100], Limits=[5 Inf; -Inf Inf]);
            testCase.verifyEqual(best.Desirability, 0);
            testCase.verifyEqual(best.Score, -3/4, AbsTol=1e-9);
            testCase.verifyEqual(best.Setting{:, :}, [1 1]);
            % Only limits, and nothing that changes.
            best = patworks.doe.findBestSetting(model, Goals=["none", "limit"], ...
                Limits=[-Inf Inf; 5 Inf]);
            testCase.verifyEqual(best.Score, NaN);
            testCase.verifyTrue(best.AllLimitsMet);
            testCase.verifySubstring(char(best.Scope), 'No response with a limit changes');
        end
        function limitAtZeroIsKept(testCase)
            % The prediction there is a sum that cancels, so it is not exactly 0.
            model = processModel(@(T, pH) 3*(T - 50) + 100*(pH - 6));
            best = patworks.doe.findBestSetting(model, Goals="maximize", Limits=[-Inf 0]);
            testCase.verifyTrue(best.AllLimitsMet);
            testCase.verifyEqual(best.Predicted, 0, AbsTol=1e-3);
            best = patworks.doe.findBestSetting(model, Goals="maximize", Limits=[-Inf 0], Round=false);
            testCase.verifyTrue(best.AllLimitsMet);
            testCase.verifyEqual(best.Predicted, 0, AbsTol=1e-3);
        end

        % --- Rounding -------------------------------------------------------
        function roundedSettingKeepsTheLimits(testCase)
            model = exampleModel(testCase.Reference.Example);
            best = patworks.doe.findBestSetting(model, Goals=["maximize", "limit"], ...
                Limits=[85 Inf; -Inf 1.3]);
            testCase.verifyTrue(best.Rounded);
            testCase.verifyEqual(best.Step, [0.2 0.02 0.5]);
            values = best.Setting{:, :};
            testCase.verifyEqual(round(values./best.Step).*best.Step, values, AbsTol=1e-12);
            testCase.verifyLessThanOrEqual(abs(values - best.ExactSetting{:, :}), best.Step + 1e-9);
            % 56.6 degC, pH 6.68, 52.5 min gives 89.3276; no setting on the
            % rounded grid gives more than 89.3279.
            testCase.verifyGreaterThanOrEqual(best.Predicted(1), 89.327);
            testCase.verifyLessThan(best.Predicted(1), 89.32795);
            testCase.verifyLessThanOrEqual(best.Predicted(2), 1.3);
            testCase.verifyEqual(best.LimitsMet, [true true]);
            [predicted, lower, upper] = model.predict(best.Setting, Interval="prediction");
            testCase.verifyEqual({best.Predicted, best.Lower, best.Upper}, {predicted, lower, upper});
        end
        function stepCanBeChosen(testCase)
            model = exactModel(@(x, y) 10 - (x - 0.33).^2 - 2*(y + 0.41).^2);
            best = patworks.doe.findBestSetting(model, Goals="maximize", Step=[0.25 NaN]);
            testCase.verifyEqual(best.Step, [0.25 0.02]);
            testCase.verifyEqual(best.Setting.x, 0.25);
            testCase.verifyEqual(best.Setting.y, -0.41, AbsTol=0.0101);
            % Every multiple of 50 next to 80 degrees breaks the condition.
            model = processModel(@(T, pH) T + pH);
            best = patworks.doe.findBestSetting(model, Goals="maximize", Step=[50 NaN], ...
                ConstraintFcn=@(runs) runs.Temperature >= 55);
            testCase.verifyFalse(best.Rounded);
            testCase.verifyEqual(best.Setting, best.ExactSetting);
            testCase.verifyEqual(best.Setting{:, :}, [80 8], AbsTol=1e-6);
            for step = {1, [1 -1], [1 Inf], [100 NaN], "fine", [1 2; 3 4]}
                testCase.verifyError(@() patworks.doe.findBestSetting(model, Goals="maximize", ...
                    Step=step{1}), 'patworks:doe:GoalSettings');
            end
        end
        function roundingServesAnyScore(testCase)
            % The parts a later optimiser needs: a score of coded settings.
            round1 = @patworks.doe.internal.roundSetting;
            schema = patworks.doe.FactorSchema(["Time", "Label"], ...
                Types=["continuous", "categorical"], Bounds=[0 100; NaN NaN], ...
                Levels={[], ["a", "b"]});
            steps = patworks.doe.internal.roundingStep(schema, []);
            testCase.verifyEqual(steps, [1 NaN]);
            coded = [2*50.4/100 - 1, 2];
            near = @(x) -abs(x(:, 1) - coded(1));
            [setting, code, tried] = round1(schema, coded, steps, near, []);
            testCase.verifyEqual(setting, table(50, "b", VariableNames={'Time', 'Label'}));
            testCase.verifyEqual(code, [0 2], AbsTol=1e-14);
            testCase.verifyEqual(tried, 2);
            % Neither 50 nor 51 may be used: two steps away.
            [setting, ~, tried] = round1(schema, coded, steps, near, @(runs) runs.Time >= 52);
            testCase.verifyEqual(setting.Time, 52);
            testCase.verifyEqual(tried, 6);
            [setting, code] = round1(schema, coded, steps, @(x) NaN(size(x, 1), 1), []);
            testCase.verifyEmpty(setting);
            testCase.verifyEqual(code, coded);
            % Bounds that are no multiples of the step are not left.
            schema = patworks.doe.FactorSchema("Time", Bounds=[0.3 10.4]);
            setting = round1(schema, 1, 1, @(x) x, []);
            testCase.verifyEqual(setting.Time, 10);
            % Nor with more than ten factors: 4.57 is halfway between 4.56 and
            % 4.58, which is outside, and 1.21 between 1.20 and 1.22.
            schema = patworks.doe.FactorSchema("x" + (1:11), ...
                Bounds=[1.21 4.57; repmat([-1 1], 10, 1)]);
            steps = patworks.doe.internal.roundingStep(schema, []);
            testCase.verifyEqual(steps(1), 0.02);
            [setting, ~, tried] = round1(schema, ones(1, 11), steps, @(x) sum(x, 2), []);
            testCase.verifyEqual(setting{:, :}, [4.56, ones(1, 10)]);
            testCase.verifyEqual(tried, 1);
            setting = round1(schema, -ones(1, 11), steps, @(x) sum(x, 2), []);
            testCase.verifyEqual(setting{:, :}, [1.22, -ones(1, 10)]);
        end

        % --- Reproducible, several models, mixed models ---------------------
        function sameAnswerTwice(testCase)
            model = exampleModel(testCase.Reference.Example);
            state = rng;
            first = patworks.doe.findBestSetting(model, Goals=["maximize", "minimize"], ...
                Limits=[85 Inf; -Inf 1.3]);
            testCase.verifyEqual(rng, state);
            second = patworks.doe.findBestSetting(model, Goals=["maximize", "minimize"], ...
                Limits=[85 Inf; -Inf 1.3]);
            testCase.verifyTrue(isequaln(first, second));
        end
        function severalModelsEqualOneModel(testCase)
            example = testCase.Reference.Example;
            [both, runs, schema] = exampleModel(example);
            parts = cell(1, 2);
            for k = 1:2
                parts{k} = patworks.doe.fitResponseSurface(schema, runs, example.Responses(:, k), ...
                    Model="quadratic");
            end
            expected = patworks.doe.findBestSetting(both, Goals=["maximize", "minimize"], ...
                Limits=[85 Inf; -Inf 1.3], Require="interval");
            best = patworks.doe.findBestSetting(parts, Goals=["maximize", "minimize"], ...
                Limits=[85 Inf; -Inf 1.3], Require="interval");
            testCase.verifyEqual(best.Predicted, expected.Predicted, AbsTol=2e-3*expected.ResponseRange);
            testCase.verifyEqual(best.Desirability, expected.Desirability, AbsTol=1e-3);
            testCase.verifyEqual(best.RangeInside, [true true]);
        end
        function wholePlotsWidenTheRange(testCase)
            % A new run lies in a new whole plot. A dense grid of the region
            % finds no better setting whose range stays inside the limits.
            model = splitPlotModel();
            limits = [6 Inf];
            best = patworks.doe.findBestSetting(model, Goals="minimize", Limits=limits, ...
                Require="interval", Round=false);
            [~, lower, upper] = model.predict(best.Setting, Interval="prediction");
            testCase.verifyEqual([best.Lower, best.Upper], [lower, upper]);
            testCase.verifyTrue(best.AllLimitsMet);
            testCase.verifyEqual(best.Lower, 6, AbsTol=1e-3);
            [A, B] = meshgrid(linspace(-1, 1, 101));
            [predicted, lower] = model.predict(table(A(:), B(:), VariableNames={'A', 'B'}), ...
                Interval="prediction");
            inside = lower >= 6;
            testCase.assertTrue(any(inside) && ~all(inside));
            testCase.verifyLessThan(best.Predicted, min(predicted(inside)) + 1e-6);
            % From the two mean squares of the balanced plan (Satterthwaite).
            testCase.verifyEqual(best.Predicted, 8.9072, AbsTol=1e-3);
        end
        function saturatedModelHasNoRange(testCase)
            schema = doetest.processSchema();
            runs = table([20; 80; 20], [4; 4; 8], VariableNames={'Temperature', 'pH'});
            model = patworks.doe.fitResponseSurface(schema, runs, [1; 2; 3]);
            best = patworks.doe.findBestSetting(model, Goals="maximize", Limits=[-Inf 3.5]);
            testCase.verifyEqual(best.Predicted, 3.5, AbsTol=0.05);
            testCase.verifyEqual([best.Lower, best.Upper], [NaN NaN]);
            testCase.verifyTrue(best.LimitsMet);
            testCase.verifyFalse(best.RangeInside);
            testCase.verifySubstring(char(best.Scope), 'is not known');
            testCase.verifyError(@() patworks.doe.findBestSetting(model, Goals="maximize", ...
                Limits=[-Inf 3.5], Require="interval"), 'patworks:doe:GoalSettings');
        end

        % --- Refusals -------------------------------------------------------
        function wrongGoalsAreRefused(testCase)
            model = exactModel(@(x, y) [x, y]);
            wrong = { ...
                {}, ...
                {'Goals', "none"}, ...
                {'Goals', "largest"}, ...
                {'Goals', ["maximize", "minimize", "none"]}, ...
                {'Goals', 1}, ...
                {'Goals', "limit"}, ...
                {'Goals', ["limit", "maximize"], 'Limits', [-Inf Inf; 0 1]}, ...
                {'Goals', ["none", "maximize"], 'Limits', [0 1; -Inf Inf]}, ...
                {'Goals', "maximize", 'Limits', [0 1]}, ...
                {'Goals', "maximize", 'Limits', [1 0; 0 1]}, ...
                {'Goals', ["target", "maximize"]}, ...
                {'Goals', ["target", "maximize"], 'Targets', 0.5}, ...
                {'Goals', ["target", "maximize"], 'Targets', [Inf 0]}, ...
                {'Goals', ["target", "maximize"], 'Targets', [1 NaN], 'Limits', [0 1; -Inf Inf]}, ...
                {'Goals', "maximize", 'Importance', [1 0]}, ...
                {'Goals', "maximize", 'Importance', 2}, ...
                {'Goals', "maximize", 'Importance', [1 NaN]}};
            for k = 1:numel(wrong)
                testCase.verifyError(@() patworks.doe.findBestSetting(model, wrong{k}{:}), ...
                    'patworks:doe:GoalSettings');
            end
        end
        function wrongModelsAndConstraintsAreRefused(testCase)
            model = exactModel(@(x, y) x + y);
            testCase.verifyError(@() patworks.doe.findBestSetting(3, Goals="maximize"), ...
                'patworks:doe:InvalidModels');
            testCase.verifyError(@() patworks.doe.findBestSetting( ...
                {model, processModel(@(T, pH) T + pH)}, Goals="maximize"), 'patworks:doe:SchemaMismatch');
            % The same names with other bounds are other factors.
            schema = patworks.doe.FactorSchema(["x", "y"], Bounds=[-1 1; -2 2]);
            other = patworks.doe.fitResponseSurface(schema, model.Runs, model.FittedResponse);
            testCase.verifyError(@() patworks.doe.findBestSetting({model, other}, Goals="maximize"), ...
                'patworks:doe:SchemaMismatch');
            testCase.verifyError(@() patworks.doe.findBestSetting(model, Goals="maximize", ...
                ConstraintFcn="x"), 'patworks:doe:Constraint');
            testCase.verifyError(@() patworks.doe.findBestSetting(model, Goals="maximize", ...
                ConstraintFcn=@(runs) true), 'patworks:doe:Constraint');
            testCase.verifyError(@() patworks.doe.findBestSetting(model, Goals="maximize", ...
                ConstraintFcn=@(runs) false(height(runs), 1)), 'patworks:doe:NoFeasibleRuns');
        end
    end
end

function [model, runs, schema] = exampleModel(example)
    names = reshape(string(example.FactorNames), 1, []);
    schema = patworks.doe.FactorSchema(names, Bounds=example.Bounds);
    runs = array2table(example.PhysicalRuns, VariableNames=cellstr(names));
    model = patworks.doe.fitResponseSurface(schema, runs, example.Responses, Model="quadratic");
end

function model = exactModel(response)
    % A quadratic model without error of functions of x and y from -1 to 1.
    schema = patworks.doe.FactorSchema(["x", "y"]);
    [x, y] = meshgrid(-1:1, -1:1);
    runs = table(x(:), y(:), VariableNames={'x', 'y'});
    model = patworks.doe.fitResponseSurface(schema, runs, response(x(:), y(:)), Model="quadratic");
end

function model = processModel(response)
    schema = doetest.processSchema();
    [T, pH] = meshgrid([20 50 80], [4 6 8]);
    runs = table(T(:), pH(:), VariableNames={'Temperature', 'pH'});
    model = patworks.doe.fitResponseSurface(schema, runs, response(T(:), pH(:)), Model="linear");
end

function model = splitPlotModel()
    % A in 6 whole plots of 4 runs, B inside them.
    plots = repelem((1:6).', 4);
    a = repelem([-1; 1; 1; -1; 1; -1], 4);
    b = repmat([-1; 1; 1; -1], 6, 1);
    shift = [.9; -.8; .5; -1.1; .7; .4];
    y = 10 + a + 2*b + shift(plots) + .2*sin(2.3*(1:24).');
    model = patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["A", "B"]), ...
        table(a, b, VariableNames={'A', 'B'}), y, WholePlots=plots);
end

function depth = depthInside(model, settings, limits)
    % Distance of the prediction to the nearest limit in standard errors.
    [predicted, ~, ~, details] = model.predict(settings, Interval="prediction");
    distance = min(predicted - limits(:, 1).', limits(:, 2).' - predicted);
    depth = min(distance./details.StandardError, [], 2);
end
