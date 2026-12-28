classdef DOESuggestRunsTest < matlab.unittest.TestCase
    %DOESuggestRunsTest - Check suggestRuns over the life of an experiment
    %   Status, runs and result for plans and schemas, the states of a run, and
    %   several rounds with addRuns and joinResults. The process is a known
    %   formula, so that a good setting can be recognised. The search, the chances
    %   and the texts have their own tests: DOENoisyImprovementTest and
    %   DOEStopAdviceTest.
    properties
        Factors                                  % Temperature, pH, Time
        Plan                                     % 8 first runs
        First                                    % the result that proposed them
    end
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.Factors = patworks.doe.FactorSchema(["Temperature", "pH", "Time"], ...
                Bounds=[40 80; 5 8; 20 60], Units=["degC", "", "min"]);
            testCase.First = patworks.doe.suggestRuns(testCase.Factors, [], Goals="maximize");
            testCase.Plan = patworks.doe.addRuns(testCase.Factors, testCase.First);
        end
    end
    methods (Test)
        function fourRounds(testCase)
            % A failed run, a changed suggestion, a run made at another setting, a
            % stop, and confirmation runs that agree or do not. The yield follows
            % the temperature evenly, so that seven runs already predict it; the
            % gain is most of its range. So the statuses do not depend on where the
            % suggested runs lie.
            ask = {'Goals', "maximize", 'WorthwhileGain', 25, 'ResponseUnits', "%"};
            plan = testCase.Plan;
            sheet = filledSheet(plan, 0);
            sheet.State(sheet.RunID == "RUN-000005") = "failed";
            [results, ~, plan] = patworks.doe.joinResults(plan, sheet);
            next = patworks.doe.suggestRuns(plan, results, ask{:}, NumRuns=3);
            testCase.verifyEqual(next.Status, "continue");
            testCase.verifyEqual(height(next.Settings), 3);
            testCase.verifyEqual(next.Question.ResponseNames, "Yield");
            testCase.verifyEqual(next.Stop.Previous, NaN);
            testCase.verifyFalse(next.Stop.Advised);
            testCase.verifyEqual(next.ModelCheck.NumRuns, 7);
            made = sheet.RunID(sheet.State ~= "failed");               % in the order made
            testCase.assertNotEqual(sheet.RunID, sort(sheet.RunID));
            testCase.verifyEqual(next.Progress.RunID, made);
            testCase.verifyEqual(next.Progress.BestSoFar, cummax(sheet.Yield(sheet.State ~= "failed")));
            testCase.verifyEqual(next.Details.Kind == "spread", [false; false; true]);

            next.Settings.pH(2) = 6.8;
            plan = patworks.doe.addRuns(plan, next);
            testCase.verifyEqual(plan.History(2).StopChance, next.Stop.Chance);
            testCase.verifyEqual(plan.History(2).GapRun, "RUN-000011");
            [expected, ~, upper] = next.Model.predict(next.Settings(2, :), Interval="prediction");
            testCase.verifyEqual(plan.History(2).Predicted(2), expected, RelTol=1e-10);
            testCase.verifyEqual(sqrt(plan.History(2).Covariance(2, 2))*1.959963984540054, ...
                upper - expected, RelTol=1e-10);

            % Run twice without results: nothing happens.
            again = patworks.doe.suggestRuns(plan, results, ask{:}, NumRuns=3);
            testCase.verifyEqual(again.Status, "wait");
            testCase.verifyEqual(height(again.Settings), 0);
            testCase.verifyEqual(string(again.Settings.Properties.VariableNames), testCase.Factors.Names);
            testCase.verifySubstring(again.Advice, "None of its 3 runs has a result yet");

            sheets = {sheet, filledSheet(plan, 0.4)};
            planned = plan.PhysicalRuns.Temperature(11);
            made = planned + 3 - 6*(planned > 60);
            sheets{2}.Temperature(sheets{2}.RunID == "RUN-000011") = made;
            [results, ~, plan] = testCase.verifyWarning(@() ...
                patworks.doe.joinResults(plan, sheets), 'patworks:doe:SettingsDiffer');
            plan.History(2).StopChance = 0.41;           % as if it had been low before
            next = patworks.doe.suggestRuns(plan, results, ask{:}, NumRuns=1, GapRun=false);
            testCase.verifyEqual(next.Status, "continue");
            testCase.verifyEqual(next.Stop.Previous, 0.41);
            testCase.verifyGreaterThanOrEqual(next.Stop.Chance, 0.95);
            testCase.verifySubstring(next.Advice, "Make one more round of 1 run, then add its result");
            testCase.verifyEqual(next.Model.Runs.Temperature(11), made);
            testCase.verifyEqual(next.RangeCheck.NumRuns, 2);    % not the run made elsewhere
            plan = patworks.doe.addRuns(plan, next);

            sheets{3} = filledSheet(plan, -0.3);
            [results, ~, plan] = joined(plan, sheets);
            next = patworks.doe.suggestRuns(plan, results, ask{:}, NumRuns=2);
            testCase.verifyEqual(next.Status, "stop");
            testCase.verifyTrue(next.Stop.Advised);
            % Another GapRun than in the round before is no new question.
            testCase.verifyEqual(next.Stop.Previous, plan.History(3).StopChance);
            testCase.verifySubstring(next.Advice, "In simulations 5 to 10 of 100 such stops were wrong");
            testCase.verifySubstring(next.Advice, "Rounds of 3 or more runs keep one run for the largest gap");
            filled = plan;                               % as if round 3 had had a gap run
            filled.History(3).GapRun = "RUN-000012";
            testCase.verifySubstring(patworks.doe.suggestRuns(filled, results, ask{:}).Advice, ...
                "In simulations fewer than 5 of 100 such stops were wrong");
            testCase.verifyEqual(height(next.Settings), 0);
            testCase.verifyEqual(next.RangeCheck.Counts, [false; true]);

            % Three new runs at the recommended setting.
            plan = patworks.doe.addRuns(plan, repmat(next.Best.Setting, 3, 1), Type="confirmation");
            sheets{4} = filledSheet(plan, 0);
            sheets{4}.Yield = round(next.Best.Predicted + [-0.1; 0.2; 0], 1);
            [results, ~, confirmed] = joined(plan, sheets);
            last = patworks.doe.suggestRuns(confirmed, results, ask{:});
            testCase.verifyEqual(last.Status, "stop");
            testCase.verifyEqual(last.Confirmation.NumRuns, 3);
            testCase.verifyTrue(last.Confirmation.Inside);
            testCase.verifyEqual(last.Confirmation.Predicted, next.Best.Predicted, RelTol=1e-6);
            testCase.verifySubstring(last.Advice, "You can use the confirmed setting, Temperature = ");

            sheets{4}.Yield = sheets{4}.Yield - 40;
            [results, ~, plan] = joined(plan, sheets);
            last = patworks.doe.suggestRuns(plan, results, ask{:}, NumRuns=1);
            testCase.verifyEqual(last.Status, "continue");
            testCase.verifyEqual(height(last.Settings), 1);
            testCase.verifySubstring(last.Advice, "do not agree with the model: average Yield");
        end
        function confirmationRunsThatAreStillMeasured(testCase)
            % The yield is there, the impurity takes longer.
            [plan, yield, impurity] = smallExperiment();
            suggest = @(plan, y) patworks.doe.suggestRuns(plan, y, Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; -Inf 2], ResponseNames=["Yield", "Impurity"], NumRuns=0);
            next = suggest(plan, [yield, impurity]);
            best = next.Best;
            plan = patworks.doe.addRuns(plan, repmat(best.Setting, 3, 1), Type="confirmation");
            y = [yield, impurity; best.Predicted(1) + [-0.1; 0.1; 0], NaN(3, 1)];
            next = suggest(plan, y);
            testCase.verifySubstring(next.Advice, "Add the missing results of Impurity for the 3 " + ...
                "confirmation runs first. So far they agree with the model: average Yield");
            testCase.verifyFalse(contains(next.Advice, "new runs"));
            testCase.verifyEqual(next.Confirmation.NumRuns, [3; 0]);
            % A yield that is far off is said at once.
            next = suggest(plan, y - [zeros(9, 2); repmat([40 0], 3, 1)]);
            testCase.verifySubstring(next.Advice, "do not agree with the model: average Yield");
        end
        function noStopWithAModelThatPredictsNothing(testCase)
            % High and low in turn: from the other runs nothing can be said, so two
            % high chances in a row are no reason to stop.
            [plan, yield] = smallExperiment();
            yield(:) = 50 + 5*(-1).^(1:9);
            ask = {'Goals', "maximize", 'WorthwhileGain', 40, 'NumRuns', 0};
            question = patworks.doe.suggestRuns(plan, yield(:), ask{:}).Question;
            plan.History(1).Type = "suggested";
            plan.History(1).Question = question;
            plan.History(1).StopChance = 0.99;
            next = patworks.doe.suggestRuns(plan, yield(:), ask{:});
            testCase.verifyLessThan(next.ModelCheck.R2, 0);
            testCase.verifyGreaterThanOrEqual(next.Stop.Chance, 0.95);
            testCase.verifyEqual(next.Stop.Previous, 0.99);
            testCase.verifyFalse(next.Stop.Advised);
            testCase.verifyEqual(next.Status, "continue");
            testCase.verifyTrue(startsWith(next.Advice, "Do not stop yet, although the model gives"));
            testCase.verifySubstring(next.Advice, "Treat the predictions and chances as rough for now");
        end

        % --- First runs -----------------------------------------------------
        function firstRuns(testCase)
            first = testCase.First;
            testCase.verifyEqual(first.Status, "start");
            testCase.verifyEqual(height(first.Settings), 8);
            testCase.verifyEqual(first.Details.Kind, repmat("start", 8, 1));
            testCase.verifyEqual(size(first.Predicted), [8 1]);
            testCase.verifyTrue(all(isnan(first.Predicted)));
            testCase.verifyEmpty(first.Model);
            testCase.verifyEqual([height(first.Progress), height(first.ModelCheck), ...
                height(first.RangeCheck), height(first.Best.Setting)], [0 0 0 0]);
            % Spread over the range of every factor.
            coded = table2array(testCase.Factors.encode(first.Settings));
            testCase.verifyLessThan(min(coded), -0.8);
            testCase.verifyGreaterThan(max(coded), 0.8);

            % About half of a small budget, but enough for a model.
            for budget = [5 9 12 13 14 15 16 40; 5 5 6 6 7 7 8 8]
                next = patworks.doe.suggestRuns(testCase.Factors, [], Goals="maximize", ...
                    MaxRuns=budget(1), Round=false);
                testCase.verifyEqual(height(next.Settings), budget(2));
            end
            testCase.verifyError(@() patworks.doe.suggestRuns(testCase.Factors, [], ...
                Goals="maximize", MaxRuns=4), 'patworks:doe:RunBudget');
            % A large budget changes nothing, for one factor neither.
            one = patworks.doe.FactorSchema("T", Bounds=[40 80]);
            for budget = {[], 100, 12, 11; 6, 6, 6, 5}
                next = patworks.doe.suggestRuns(one, [], Goals="maximize", MaxRuns=budget{1});
                testCase.verifyEqual(height(next.Settings), budget{2});
            end
        end
        function statesOfTheFirstRuns(testCase)
            plan = testCase.Plan;
            y = yieldOf(plan.PhysicalRuns);
            % Four of eight failed: four new ones, and not "wait".
            y(5:8) = NaN;
            plan.RunStates(5:8) = "failed";
            next = patworks.doe.suggestRuns(plan, y, Goals="maximize");
            testCase.verifyEqual([next.Status, height(next.Settings)], ["start", "4"]);
            testCase.verifySubstring(next.Advice, "4 runs failed");
            % None of them near a failed run, and none where a run is.
            coded = table2array(testCase.Factors.encode([plan.PhysicalRuns; next.Settings]));
            for row = 9:12
                testCase.verifyGreaterThan(min(max(abs(coded(row, :) - coded(1:8, :)), [], 2)), 0.04);
            end
            % With ten runs in all, five first runs are enough; with eight none is left.
            next = patworks.doe.suggestRuns(plan, y, Goals="maximize", MaxRuns=10);
            testCase.verifyEqual([next.Status, height(next.Settings)], ["start", "1"]);
            next = patworks.doe.suggestRuns(plan, y, Goals="maximize", MaxRuns=8);
            testCase.verifyEqual(next.Status, "budget");
            testCase.verifySubstring(next.Advice, "only 4 have usable results");
            % Two of eight results, and two more runs: a model is out of reach.
            plan.RunStates(3:8) = "failed";
            next = patworks.doe.suggestRuns(plan, [y(1:2); NaN(6, 1)], Goals="maximize", MaxRuns=10);
            testCase.verifyEqual([next.Status, height(next.Settings)], ["budget", "0"]);
            testCase.verifySubstring(next.Advice, "With MaxRuns=10 at most 4 results are possible");
            plan.RunStates(3:4) = "";
            % Skipped runs free their place in the budget.
            plan.RunStates(5:8) = "skipped";
            next = patworks.doe.suggestRuns(plan, y, Goals="maximize", MaxRuns=8);
            testCase.verifyEqual([next.Status, height(next.Settings)], ["start", "1"]);

            % Results that are still to come.
            plan.RunStates(5:8) = "";
            next = patworks.doe.suggestRuns(plan, y, Goals="maximize");
            testCase.verifyEqual([next.Status, height(next.Settings)], ["wait", "0"]);
            testCase.verifySubstring(next.Advice, "4 of 8 runs have a usable result for Y1");
            next = patworks.doe.suggestRuns(plan, y, Goals="maximize", IgnoreAdvice=true, NumRuns=2);
            testCase.verifyEqual([next.Status, height(next.Settings)], ["wait", "2"]);
        end
        function allResultsEqual(testCase)
            plan = testCase.Plan;
            next = patworks.doe.suggestRuns(plan, repmat(3, 8, 1), Goals="maximize", NumRuns=2);
            testCase.verifyEqual([next.Status, height(next.Settings)], ["start", "2"]);
            testCase.verifySubstring(next.Advice, "Check the measurement of Y1 first");
            testCase.verifyEmpty(next.Model);
            testCase.verifyEqual(next.ModelCheck.QuadraticServes, "cannot judge");
        end

        % --- What is asked and what comes back ------------------------------
        function sameAnswerForTableAndMatrix(testCase)
            [plan, yield, impurity] = smallExperiment();
            matrix = [yield, impurity, (1:9).'];
            stream = RandStream.getGlobalStream();
            before = stream.State;
            next = patworks.doe.suggestRuns(plan, matrix, Goals=["maximize", "limit", "none"], ...
                Limits=[-Inf Inf; -Inf 2; -Inf Inf], ResponseNames=["Yield", "Impurity", "Order"], ...
                ResponseUnits=["%", "mg/L", ""], NumRuns=1);
            testCase.verifyEqual(stream.State, before);
            % A table in another order, with the units in it.
            order = [4 2 9 1 3 5 6 8 7];
            results = table(plan.RunIDs(order), yield(order), impurity(order), order.', ...
                VariableNames=["RunID", "Yield", "Impurity", "Order"]);
            results.Properties.VariableUnits = ["", "%", "mg/L", ""];
            other = patworks.doe.suggestRuns(plan, results, Goals=["maximize", "limit", "none"], ...
                Limits=[-Inf Inf; -Inf 2; -Inf Inf], NumRuns=1);
            for name = ["Settings", "Details", "Predicted", "Best", "Stop", "Question", "Advice"]
                testCase.verifyEqual(other.(name), next.(name), name);
            end
            % The response without a goal plays no part.
            testCase.verifyEqual(next.Question.ResponseNames, ["Yield", "Impurity"]);
            testCase.verifyEqual(size(next.Upper), [1 2]);
            testCase.verifyEqual(next.ModelCheck.Response, ["Yield"; "Impurity"]);
            % Ranges and chances belong to the model that is returned.
            [predicted, lower, upper] = next.Model.predict(next.Settings, Interval="prediction");
            testCase.verifyEqual({next.Predicted, next.Lower, next.Upper}, {predicted, lower, upper});
            testCase.verifyEqual(next.Stop.WorthwhileGain, [next.Model.RunSD(1), NaN]);
            testCase.verifyFalse(next.Stop.GainIsGiven);
            testCase.verifySubstring(next.Stop.WhyNot, "set WorthwhileGain");
            testCase.verifyGreaterThanOrEqual(next.Best.LimitChance, 0.8);
            testCase.verifyLessThan(next.Best.Predicted(2), 2);
            testCase.verifyTrue(next.Details.LimitChance > 0 && next.Details.LimitChance <= 1);
            testCase.verifyTrue(ismember(next.Details.Kind, ["refine", "explore"]));
        end
        function runsOfASchema(testCase)
            % Runs that are in no plan: the same model, no advice to stop.
            [plan, yield] = smallExperiment();
            free = patworks.doe.suggestRuns(plan.Schema, yield, Runs=plan.PhysicalRuns, ...
                Goals="maximize", WorthwhileGain=30, NumRuns=1);
            testCase.verifyEqual(free.Status, "continue");
            testCase.verifyTrue(startsWith(free.Advice, "Put the runs you have into a plan first"));
            testCase.verifyFalse(free.Stop.Advised);
            testCase.verifySubstring(free.Stop.WhyNot, "addRuns");
            testCase.verifyError(@() patworks.doe.addRuns(plan.Schema, free), 'patworks:doe:AddedRuns');
            extended = patworks.doe.addRuns(plan, free);
            testCase.verifyEqual(height(extended.PhysicalRuns), 10);
            % The same before there are results, or the old runs would be lost.
            runs = plan.PhysicalRuns(1:3, :);
            next = patworks.doe.suggestRuns(plan.Schema, [], Runs=runs, Goals="maximize");
            testCase.verifyEqual([next.Status, height(next.Settings)], ["start", "3"]);
            testCase.verifyEqual(next.NumOldRuns, 3);
            testCase.verifyTrue(startsWith(next.Advice, "Put the runs you have into a plan first"));
            testCase.verifyError(@() patworks.doe.addRuns(plan.Schema, next), 'patworks:doe:AddedRuns');
            begun = patworks.doe.addRuns(patworks.doe.addRuns(plan.Schema, runs), next);
            testCase.verifyEqual(begun.PhysicalRuns, [runs; next.Settings]);
            % One block and no block are the same.
            judged = patworks.doe.suggestRuns(plan, yield, Goals="maximize", WorthwhileGain=30, NumRuns=0);
            testCase.verifyEqual(judged.Best, free.Best);
            testCase.verifyEqual(judged.Stop.Chance, free.Stop.Chance);
            testCase.verifyEqual(height(judged.Settings), 0);
        end
        function blocksAreShifts(testCase)
            [plan, yield] = smallExperiment();
            day = [1; 2; 1; 2; 1; 2; 1; 2; 1];
            shifted = yield + 12*(day == 2);
            next = patworks.doe.suggestRuns(plan, shifted, Goals="maximize", Blocks=day, NumRuns=0);
            testCase.verifyGreaterThan(next.ModelCheck.BlockSD, 3);
            none = patworks.doe.suggestRuns(plan, shifted, Goals="maximize", Blocks="none", NumRuns=0);
            testCase.verifyEqual(none.ModelCheck.BlockSD, NaN);
            testCase.verifyGreaterThan(none.ModelCheck.RunSD, next.ModelCheck.RunSD);
        end
        function missingAndEqualResults(testCase)
            % Impurity was measured six times and never changed.
            [plan, yield] = smallExperiment();
            yield(4) = NaN;
            impurity = [2; 2; 2; NaN; 2; NaN; 2; NaN; 2];
            next = patworks.doe.suggestRuns(plan, [yield, impurity], Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; -Inf 1], NumRuns=1);
            testCase.verifyEqual(next.Status, "continue");
            testCase.verifyEqual(next.ModelCheck.NumRuns, [8; 6]);
            testCase.verifyFalse(next.Best.LimitsMet);
            testCase.verifySubstring(next.Advice, "All results of Y2 are equal and outside the limits");
            testCase.verifySubstring(next.Scope, "All results of Y2 are the same");
            % Run 4 has no result at all; it is waiting.
            testCase.verifySubstring(strjoin([next.Advice; next.Remarks]), "RUN-000004 has no result");
            % With too few values of one response there is no model.
            impurity(1:3) = NaN;
            next = patworks.doe.suggestRuns(plan, [yield, impurity], Goals=["maximize", "limit"], ...
                Limits=[-Inf Inf; -Inf 1]);
            testCase.verifyEqual(next.Status, "wait");
            testCase.verifySubstring(next.Advice, "3 of 9 runs have a usable result for Y2");
        end
        function failedSettingIsNotRecommended(testCase)
            [plan, yield] = smallExperiment();
            free = patworks.doe.suggestRuns(plan, yield, Goals="maximize", NumRuns=0);
            plan = patworks.doe.addRuns(plan, free.Best.Setting);
            plan.RunStates(10) = "failed";
            % Nothing of the last round is to come, so there is no "wait". Of the three
            % runs that are asked for, MaxRuns leaves one.
            next = patworks.doe.suggestRuns(plan, [yield; NaN], Goals="maximize", NumRuns=3, MaxRuns=11);
            testCase.verifyEqual([next.Status, height(next.Settings)], ["continue", "1"]);
            failed = table2array(plan.Schema.encode(free.Best.Setting));
            for setting = {next.Best.Setting, next.Settings}
                coded = table2array(plan.Schema.encode(setting{1}));
                testCase.verifyGreaterThan(max(abs(coded - failed))/2, 0.02);
            end
            % A withdrawn number is not used.
            plan.RunStates(10) = "withdrawn";
            next = patworks.doe.suggestRuns(plan, [yield; -500], Goals="maximize", NumRuns=0);
            testCase.verifyEqual(next.Best.Predicted, free.Best.Predicted, RelTol=1e-6);
        end
        function budgetEndsTheWorkAndProgressIsReported(testCase)
            [plan, yield] = smallExperiment();
            phases = strings(1, 0);
            next = patworks.doe.suggestRuns(plan, yield, Goals="maximize", MaxRuns=9, NumRuns=3, ...
                IgnoreAdvice=true, ProgressFcn=@report);
            testCase.verifyEqual([next.Status, height(next.Settings)], ["budget", "0"]);
            testCase.verifySubstring(next.Advice, "All 9 runs are used");
            testCase.verifyEqual(unique(phases, 'stable'), ["fit", "search"]);

            function stop = report(info)
                testCase.assertEqual(string(fieldnames(info)), ["Phase"; "Run"; "NumRuns"; "Step"]);
                phases(end+1) = info.Phase;
                stop = false;
            end
        end

        % --- The run in the largest gap -------------------------------------
        function lastRunOfARoundFillsTheGap(testCase)
            [plan, yield] = smallExperiment();
            suggest = @(varargin) patworks.doe.suggestRuns(plan, yield, varargin{:});
            with = suggest(Goals="minimize", NumRuns=3);
            without = suggest(Goals="minimize", NumRuns=3, GapRun=false);
            testCase.verifyEqual(with.Details.Kind == "spread", [false; false; true]);
            testCase.verifyFalse(any(without.Details.Kind == "spread"));
            testCase.verifyTrue(startsWith(with.Details.Reason(3), "Fills the largest gap between the " + ...
                "runs so far, in case there is a second low point. Expected: Y1 "));
            testCase.verifyTrue(with.Details.Gain(3) >= 0 && with.Details.LimitChance(3) == 1);
            % Nothing else is different, and it is not part of the question.
            testCase.verifyEqual(with.Settings(1:2, :), without.Settings(1:2, :));
            testCase.verifyEqual(with.Details(1:2, :), without.Details(1:2, :));
            for name = ["Best", "Stop", "Question", "Advice"]
                testCase.verifyEqual(with.(name), without.(name), name);
            end
            % The mean distance from a grid to the nearest run becomes smaller than
            % with any other setting of a coarser grid, but for the rounding.
            coded = @(runs) table2array(plan.Schema.encode(runs));
            there = coded([plan.PhysicalRuns; with.Settings(1:2, :)]);
            [first, second] = ndgrid(linspace(-1, 1, 41));
            grid = [first(:), second(:)];
            nearest = min(sqrt((grid(:, 1) - there(:, 1).').^2 + (grid(:, 2) - there(:, 2).').^2), [], 2);
            left = @(new) mean(min(nearest, sqrt(sum((grid - new).^2, 2))));
            others = arrayfun(@(row) left(grid(row, :)), (1:5:size(grid, 1)).');
            chosen = left(coded(with.Settings(3, :)));
            testCase.verifyLessThan(chosen - min(others), 0.1*(mean(nearest) - min(others)));
        end
        function noGapRunWhereItWasNotTested(testCase)
            % Rounds of two, here because MaxRuns leaves no more; limits; a target;
            % several goals. The factors stay on their levels: a quick search.
            [plan, yield, impurity] = smallExperiment();
            plan.Schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[40 80; 5 8], ...
                Levels={[40 50 60 70 80], [5 6 7 8]});
            y = [yield, impurity];
            cases = {1:2, {'Goals', ["maximize", "none"]}, 3, true
                1, {'Goals', "maximize", 'MaxRuns', 11}, 2, false
                1, {'Goals', "maximize", 'Limits', [-Inf 200]}, 3, false
                1, {'Goals', "target", 'Targets', 80}, 3, false
                1:2, {'Goals', ["maximize", "minimize"]}, 3, false};
            for row = 1:size(cases, 1)
                next = patworks.doe.suggestRuns(plan, y(:, cases{row, 1}), cases{row, 2}{:}, ...
                    NumRuns=3, OnlyLevels=true);
                testCase.verifyEqual(height(next.Settings), cases{row, 3});
                testCase.verifyEqual(any(next.Details.Kind == "spread"), cases{row, 4}, "case " + row);
                testCase.verifyTrue(all(ismember(next.Settings.pH, 5:8)));
            end
        end

        function noGapRunBesideAFailedRunOnALine(testCase)
            % The condition leaves a line; the only setting of the grid on it has
            % failed. The last run is then searched like the others.
            condition = @(t) abs(t.y - 0.2 - 0.6*t.x) < 1e-4;
            x = [0.5; 0.1; 0.2; 0.3; 0.7; 0.8; 0.9];
            suggest = @(gapRun) patworks.doe.suggestRuns( ...
                patworks.doe.FactorSchema(["x", "y"], Bounds=[0 1; 0 1]), [NaN; 1; 2; 3; 3.5; 2; 1], ...
                Runs=table(x, 0.2 + 0.6*x, VariableNames=["x", "y"]), ...
                RunStates=["failed"; strings(6, 1)], ConstraintFcn=condition, ...
                Goals="maximize", NumRuns=3, GapRun=gapRun);
            next = suggest(true);
            testCase.verifyEqual(height(next.Settings), 3);
            testCase.verifyTrue(all(condition(next.Settings)));
            testCase.verifyFalse(any(next.Details.Kind == "spread"));
            testCase.verifyEqual(next.Settings, suggest(false).Settings);
        end

        % --- Where runs may lie ---------------------------------------------
        function holdAndOnlyLevels(testCase)
            [plan, yield] = smallExperiment();
            schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[40 80; 5 8], ...
                Levels={[], [5 6 7 8]});
            plan.Schema = schema;
            next = patworks.doe.suggestRuns(plan, yield, Goals="maximize", NumRuns=1, ...
                Hold=struct('Temperature', 47), OnlyLevels="pH");
            testCase.verifyEqual(next.Settings.Temperature, 47);
            testCase.verifyEqual(next.Question.OnlyLevels, "pH");
            testCase.verifyTrue(all(ismember([next.Settings.pH; next.Best.Setting.pH], [5 6 7 8])));
            testCase.verifyGreaterThan(next.Best.Setting.Temperature, 52);  % the whole region
            testCase.verifyEqual(next.Hold, struct('Temperature', 47));
            testCase.verifyError(@() patworks.doe.suggestRuns(plan, yield, Goals="maximize", ...
                Hold=struct('Flow', 1)), 'patworks:doe:SearchFactors');
        end
        function conditionSurvivesTheRounds(testCase)
            % Given once with the first runs, the condition counts from then on.
            schema = smallSchema();
            condition = @(t) t.Temperature + 10*t.pH <= 122;
            first = patworks.doe.suggestRuns(schema, [], Goals="maximize", ConstraintFcn=condition);
            testCase.verifyTrue(all(condition(first.Settings)));
            plan = patworks.doe.addRuns(schema, first);
            y = smallYield(plan.PhysicalRuns);
            next = patworks.doe.suggestRuns(plan, y, Goals="maximize");
            testCase.verifyTrue(condition(next.Settings) && condition(next.Best.Setting));
            testCase.verifyEqual(next.Question.Condition, string(func2str(condition)));
            plan = patworks.doe.addRuns(plan, next);
            best = patworks.doe.findBestSetting(next.Model, Goals="maximize", Plan=plan);
            testCase.verifyTrue(condition(best.Setting));
            % One more condition for this call only; both must hold.
            more = patworks.doe.suggestRuns(plan, [y; smallYield(next.Settings)], Goals="maximize", ...
                NumRuns=0, ConstraintFcn=@(t) t.pH >= 6.5);
            testCase.verifyTrue(condition(more.Best.Setting) && more.Best.Setting.pH >= 6.5);
        end

        % --- The classical route --------------------------------------------
        function secondOrderExampleIsReferredToTheClassicalRoute(testCase)
            folder = fileparts(mfilename('fullpath'));
            example = jsondecode(fileread(fullfile(folder, 'fixtures', 'doe_windows_reference.json'))).Example;
            names = reshape(string(example.FactorNames), 1, []);
            schema = patworks.doe.FactorSchema(names, Bounds=example.Bounds);
            next = patworks.doe.suggestRuns(schema, example.Responses, ...
                Runs=array2table(example.PhysicalRuns, VariableNames=names), ...
                Goals=["maximize", "limit"], Limits=[-Inf Inf; -Inf 1.2], NumRuns=0, ...
                ResponseNames=string(example.ResponseNames), ResponseUnits=["%", "%"]);
            testCase.verifyEqual(next.ModelCheck.QuadraticServes, ["yes"; "yes"]);
            testCase.verifySubstring(next.Advice, "You can also work with a second-order model");
            testCase.verifySubstring(next.Advice, "its error is 1.1 percentage points");
        end

        % --- Progress and wrong input ---------------------------------------
        function progressCanStopTheCalculation(testCase)
            [plan, yield] = smallExperiment();
            testCase.verifyError(@() patworks.doe.suggestRuns(plan, yield, Goals="maximize", ...
                ProgressFcn=@(info) true), 'patworks:doe:SearchStopped');
        end
        function wrongInputs(testCase)
            [plan, yield] = smallExperiment();
            results = table(plan.RunIDs, yield, VariableNames=["RunID", "Yield"]);
            suggest = @(varargin) patworks.doe.suggestRuns(varargin{:}, Goals="maximize");
            input = 'patworks:doe:SuggestInput';
            testCase.verifyError(@() suggest(3, yield), input);
            testCase.verifyError(@() suggest(plan.Schema, yield), input);
            testCase.verifyError(@() suggest(plan.Schema, results), input);
            testCase.verifyError(@() suggest(plan, yield, Runs=plan.PhysicalRuns(1:3, :)), input);
            testCase.verifyError(@() suggest(plan, yield, Runs=plan.PhysicalRuns(:, 1)), input);
            testCase.verifyError(@() suggest(plan, yield, RunStates=repmat("lost", 9, 1)), input);
            testCase.verifyError(@() suggest(plan, yield, RunStates="made"), input);
            testCase.verifyError(@() suggest(plan, yield(1:4)), 'patworks:doe:ResponseSize');
            testCase.verifyError(@() suggest(plan, yield, ResponseNames=["A", "B"]), ...
                'patworks:doe:ResponseSize');
            testCase.verifyError(@() suggest(plan, results, ResponseNames="Purity"), ...
                'patworks:doe:ResponseSize');
            results.RunID(2) = "RUN-000099";
            testCase.verifyError(@() suggest(plan, results), 'patworks:doe:RunIdentity');
            testCase.verifyError(@() suggest(plan, yield, WorthwhileGain=-1), 'patworks:doe:GoalSettings');
            testCase.verifyError(@() suggest(plan, yield, WorthwhileGain=[1 2]), 'patworks:doe:GoalSettings');
            testCase.verifyError(@() suggest(plan, yield, MaxRuns=7.5), 'patworks:doe:RunBudget');
            testCase.verifyError(@() suggest(plan, yield, Blocks=1:3), 'patworks:doe:Blocks');
            testCase.verifyError(@() suggest(plan, yield, ConstraintFcn="pH > 6"), 'patworks:doe:Constraint');
            testCase.verifyError(@() patworks.doe.suggestRuns(plan, yield), 'patworks:doe:GoalSettings');
            testCase.verifyError(@() suggest(plan.Schema, [], ProgressFcn=42), 'patworks:doe:ProgressFcn');
            testCase.verifyError(@() suggest(plan.Schema, [], ResponseNames=["A" "B"; "C" "D"]), ...
                'patworks:doe:ResponseSize');

            % A result that was there before is missing: a sheet was left out.
            plan.RunStates = repmat("made", 9, 1);
            yield(3) = NaN;
            testCase.verifyError(@() suggest(plan, yield), 'patworks:doe:ResultsMissing');
            % Not so if the run has another result that is not asked for.
            results = table(plan.RunIDs, yield, (1:9).', VariableNames=["RunID", "Yield", "Order"]);
            next = suggest(plan, results, ResponseNames="Yield", NumRuns=0);
            testCase.verifyEqual(next.ModelCheck.NumRuns, 8);
        end
        function wholePlotsAreRefused(testCase)
            schema = smallSchema();
            plan = patworks.doe.design(schema, HardToChange="Temperature");
            testCase.verifyError(@() patworks.doe.suggestRuns(plan, [], Goals="maximize"), ...
                'patworks:doe:MixedModelNotSupported');
        end
    end
end

function schema = smallSchema()
    schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[40 80; 5 8]);
end

function [plan, yield, impurity] = smallExperiment()
    % Nine runs of two factors in one block.
    [temperature, pH] = ndgrid([42 58 77], [5.2 6.7 7.9]);
    runs = table(temperature(:) + [0;1;-2;2;0;1;-1;2;0], pH(:), VariableNames=["Temperature", "pH"]);
    plan = patworks.doe.addRuns(smallSchema(), runs, Randomize=false);
    yield = smallYield(runs);
    impurity = 0.05*(runs.Temperature - 40) + 0.3*(runs.pH - 5) + 0.02*cos(17*(1:9).');
end

function y = smallYield(runs)
    % A single peak at 63 degrees and pH 6.4, and a scatter of about 0.3.
    y = 50 + 40*exp(-((runs.Temperature - 63)/16).^2 - ((runs.pH - 6.4)/1.2).^2) + ...
        0.4*sin(13*runs.Temperature + 7*runs.pH);
end

function y = yieldOf(runs)
    % Three factors: more with the temperature, a flat top in pH, and a scatter of
    % about 0.3. Time matters little.
    y = 50 + 0.7*(runs.Temperature - 40) - 2*(runs.pH - 6.4).^2 - 0.002*(runs.Time - 40).^2 + ...
        0.4*sin(13*runs.Temperature + 7*runs.pH);
end

function sheet = filledSheet(plan, shift)
    % The sheet of the last round with the results of its day.
    sheet = patworks.doe.planRunSheet(plan, Rounds="last");
    sheet.Yield = round(yieldOf(sheet) + shift, 1);
end

function [results, info, plan] = joined(plan, sheets)
    % joinResults without its warning about the run made at another setting.
    state = warning('off', 'patworks:doe:SettingsDiffer');
    restore = onCleanup(@() warning(state));
    [results, info, plan] = patworks.doe.joinResults(plan, sheets);
end
