classdef DOEAddRunsTest < matlab.unittest.TestCase
    %DOEAddRunsTest - A plan that grows by rounds keeps what it has
    properties (TestParameter)
        % Number of factors (0: three mixture parts) and options of design.
        family = struct( ...
            'fullFactorial', {{2, {'Replicates', 2, 'CenterPoints', 1}}}, ...
            'fractionalFactorial', {{3, {'Family', "fractional-factorial", 'Generators', "a b ab"}}}, ...
            'plackettBurman', {{5, {'Family', "plackett-burman"}}}, ...
            'definitiveScreening', {{6, {'Family', "definitive-screening"}}}, ...
            'centralComposite', {{2, {'Family', "central-composite", 'Model', "quadratic"}}}, ...
            'boxBehnken', {{3, {'Family', "box-behnken", 'Model', "quadratic", 'CenterPoints', 2}}}, ...
            'latinHypercube', {{3, {'Family', "latin-hypercube", 'NumRuns', 7}}}, ...
            'dOptimal', {{2, {'Family', "d-optimal", 'NumRuns', 8, 'NumStarts', 2, ...
                'PotentialTerms', "quadratic"}}}, ...
            'iOptimal', {{2, {'Family', "i-optimal", 'NumRuns', 9, 'NumStarts', 2, ...
                'Model', "quadratic", 'Blocks', repelem([1; 2], [5; 4]), 'BlockEffects', "fixed"}}}, ...
            'mixture', {{0, {'Family', "mixture", 'Model', "quadratic"}}})
        count = struct('one', 1, 'three', 3)
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        % --- What stays and what is added ------------------------------------
        function oldRunsUnchanged(testCase, family, count)
            schema = schemaOf(family{1});
            before = patworks.doe.design(schema, family{2}{:}, 'Seed', 3);
            old = height(before.PhysicalRuns);
            % Half way between two runs lies inside every region used here.
            coded = before.CodedRuns{:, :};
            middle = (coded(1:count, :) + coded(2:count+1, :))/2;
            added = schema.decode(array2table(middle, VariableNames=schema.Names));
            [plan, sheet] = patworks.doe.addRuns(before, added, Seed=5);

            kept = (1:old).';
            for name = ["RunIDs", "RunOrder", "Blocks", "RunTypes", "ReplicateGroup", "ReplicateIndex"]
                testCase.verifyEqual(plan.(name)(kept), before.(name), name);
                testCase.verifySize(plan.(name), [old+count, 1], name);
            end
            testCase.verifyEqual(plan.PhysicalRuns(kept, :), before.PhysicalRuns);
            testCase.verifyEqual(plan.CodedRuns(kept, :), before.CodedRuns);
            for name = ["Schema", "Model", "Terms", "Provenance", "Region", "WholePlots", "ErrorStructure"]
                testCase.verifyTrue(isequaln(plan.(name), before.(name)), name);
            end

            new = old + (1:count).';
            testCase.verifyEqual(plan.PhysicalRuns(new, :), added);
            testCase.verifyEqual(plan.RunIDs(new), "RUN-" + pad(string(new), 6, 'left', '0'));
            testCase.verifyEqual(sort(plan.RunOrder(new)), new);
            testCase.verifyEqual(plan.RunTypes(new), repmat("added", count, 1));
            testCase.verifyEqual(plan.Blocks(new), repmat(max(before.Blocks) + 1, count, 1));
            testCase.verifyEqual(plan.RoundNumber, [ones(old, 1); repmat(2, count, 1)]);
            testCase.verifyEqual(plan.RunStates, strings(old+count, 1));
            testCase.verifyEqual(plan.MadeRuns, plan.PhysicalRuns);

            % Diagnostics and ModelInfo describe all runs.
            [matrix, info] = patworks.doe.modelMatrix(schema, plan.PhysicalRuns, Terms=plan.Terms, ...
                Model=plan.Model);
            testCase.verifyEqual(plan.ModelInfo, info);
            testCase.verifyEqual(plan.Diagnostics.NumRuns, old + count);
            testCase.verifyEqual(plan.Diagnostics.Rank, rank(matrix));
            testCase.verifyEqual(isfield(plan.Diagnostics, 'PotentialTerms'), isfield(plan, 'PotentialTerms'));

            % The functions that read a plan take it.
            testCase.verifyEqual(sheet, patworks.doe.planRunSheet(plan, Rounds="last"));
            testCase.verifyEqual(sheet.RunOrder, new);
            testCase.verifyEqual(sheet.RunID, plan.RunIDs(plan.RunOrder(new)));
            testCase.verifyTrue(isequaln(patworks.doe.diagnostics(plan), plan.Diagnostics));
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            patworks.doe.exportPlan(plan, fullfile(folder, 'plan.json'));
            filled = patworks.doe.planRunSheet(plan);
            filled.Yield = filled.StandardOrder;
            writetable(filled, fullfile(folder, 'plan.csv'));
            [results, info] = testCase.verifyWarningFree( ...
                @() patworks.doe.joinResults(plan, fullfile(folder, 'plan.csv')));
            testCase.verifyEqual(results.Yield, (1:old+count).');
            testCase.verifyEmpty(info.ChangedSettings);
        end
        function repeatsJoinTheGroupOfTheOldRun(testCase)
            before = processPlan();
            third = before.PhysicalRuns(3, :);
            new = settings([50; 50; third.Temperature + 1e-6; third.Temperature], [6; 6; third.pH; third.pH]);
            plan = patworks.doe.addRuns(before, new, Randomize=false);
            group = before.ReplicateGroup(3);
            testCase.verifyEqual(plan.ReplicateGroup(5:8), [5; 5; group; group]);
            testCase.verifyEqual(plan.ReplicateIndex(5:8), [1; 2; 2; 3]);
            plan = patworks.doe.addRuns(plan, settings([50; 50.01], [6; 6]), Randomize=false);
            testCase.verifyEqual(plan.ReplicateGroup(9:10), [5; 6]);
            testCase.verifyEqual(plan.ReplicateIndex(9:10), [3; 1]);
        end
        function repeatsOfLabelsAndParts(testCase)
            schema = patworks.doe.FactorSchema(["Catalyst", "A", "B"], ...
                Types=["categorical", "mixture", "mixture"], Bounds=[NaN NaN; 0 1; 0 1], ...
                Levels={["X", "Y"], [], []});
            runs = table(["X"; "Y"; "X"; "X"], [0.5; 0.5; 0.5; 0.4], [0.5; 0.5; 0.5; 0.6], ...
                VariableNames=schema.Names);
            plan = patworks.doe.addRuns(schema, runs, Randomize=false);
            testCase.verifyEqual(plan.ReplicateGroup, [1; 2; 1; 3]);
            testCase.verifyEqual(plan.ReplicateIndex, [1; 1; 2; 1]);
        end
        function everyRoundHasItsOwnRepeatableOrder(testCase)
            stream = RandStream.getGlobalStream;
            state = stream.State;
            runs = settings((21:40).', repmat(6, 20, 1));
            first = patworks.doe.addRuns(processPlan(), runs, Seed=4);
            second = patworks.doe.addRuns(first, settings((41:60).', repmat(5, 20, 1)), Seed=4);
            testCase.verifyEqual(stream.State, state);
            testCase.verifyTrue(isequaln(patworks.doe.addRuns(processPlan(), runs, Seed=4), first));
            orders = [first.RunOrder(5:24) - 4, second.RunOrder(25:44) - 24];
            testCase.verifyEqual(sort(orders), repmat((1:20).', 1, 2));
            testCase.verifyNotEqual(orders(:, 1), orders(:, 2));
            testCase.verifyNotEqual(orders(:, 1), (1:20).');
            % Runs of one block stay together.
            plan = patworks.doe.addRuns(processPlan(), runs, Block=repmat([7; 8], 10, 1));
            testCase.verifyEqual(plan.Blocks(plan.RunOrder(5:24)), repelem([7; 8], 10));
        end
        function numbersContinueAfterTheHighest(testCase)
            plan = processPlan();
            plan.RunIDs(2:3) = ["RUN-000040"; "pilot"];
            plan = patworks.doe.addRuns(plan, settings([50; 60], [6; 6]));
            testCase.verifyEqual(plan.RunIDs(5:6), ["RUN-000041"; "RUN-000042"]);
        end

        % --- A plan that begins here -------------------------------------------
        function fewerRunsThanTerms(testCase)
            names = "X" + (1:6);
            schema = patworks.doe.FactorSchema(names);
            runs = array2table([eye(5), zeros(5, 1)], VariableNames=names);
            [plan, sheet] = patworks.doe.addRuns(schema, runs(:, [6 1:5]), Randomize=false);
            testCase.verifyEqual(plan.PhysicalRuns, runs);
            testCase.verifyEqual(plan.Model, "linear");
            testCase.verifyEqual(plan.Provenance.Family, "given");
            testCase.verifyFalse(plan.Diagnostics.IsFullRank);
            testCase.verifyEqual([plan.Diagnostics.Rank, plan.Diagnostics.NumTerms], [5 7]);
            testCase.verifyEqual(plan.Blocks, ones(5, 1));
            testCase.verifyEqual(plan.RoundNumber, ones(5, 1));
            testCase.verifyEqual(plan.RunOrder, (1:5).');
            testCase.verifyEqual(height(sheet), 5);
            testCase.verifyEmpty(patworks.doe.internal.planConstraint(plan));
            % A plan of design has these fields, and in this order.
            reference = fieldnames(patworks.doe.design(schema, Family="plackett-burman"));
            names = fieldnames(plan);
            testCase.verifyEqual(names(1:numel(reference)), reference);
            plan = patworks.doe.addRuns(plan, array2table([zeros(3, 5), [1; -1; 0]], VariableNames=names6()));
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            testCase.verifyEqual(plan.RoundNumber(6:8), [2; 2; 2]);
            testCase.verifyEqual(plan.Blocks(6:8), [2; 2; 2]);
            testCase.verifyEqual(plan.ReplicateGroup, (1:8).');
        end
        function oneRunIsEnough(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            plan = patworks.doe.addRuns(doetest.processSchema(), settings(50, 6));
            patworks.doe.exportPlan(plan, fullfile(folder, 'plan.json'));
            saved = jsondecode(fileread(fullfile(folder, 'plan.json')));
            testCase.verifyEqual(saved.RoundNumber, 1);
            testCase.verifyEqual(string(saved.RunStates), "");
            testCase.verifyEqual(saved.MadeRuns.Temperature, 50);
            results = patworks.doe.joinResults(plan, table("RUN-000001", 5, VariableNames=["RunID", "Yield"]));
            testCase.verifyEqual(results.Yield, 5);
        end

        % --- Results of suggestRuns ----------------------------------------------
        function rangesBelongToTheSettingsAsTheyAreNow(testCase)
            next = suggested([57; 60; 70], [5; 6; 7]);
            next.Settings.pH(2) = 6.8;                       % edited after the suggestion
            plan = patworks.doe.addRuns(processPlan(), next, Note="second day", Randomize=false);
            testCase.verifyEqual(plan.PhysicalRuns.pH(5:7), [5; 6.8; 7]);
            testCase.verifyEqual(plan.RunTypes(5:7), repmat("suggested", 3, 1));
            entry = plan.History;
            testCase.verifySize(entry, [1 1]);
            testCase.verifyEqual(string(fieldnames(entry)), ["RoundNumber"; "Type"; "RunIDs"; "Note"; ...
                "Question"; "StopChance"; "GapRun"; "Predicted"; "Covariance"; "PlannedRuns"]);
            testCase.verifyEqual(entry.Predicted, [62 285; 66.8 408; 77 490], AbsTol=1e-12);
            shared = [1 .5 .5; .5 1 .5; .5 .5 1];
            testCase.verifyEqual(entry.Covariance, cat(3, shared, 2*shared));
            testCase.verifyEqual(entry.RoundNumber, 2);
            testCase.verifyEqual(entry.RunIDs, plan.RunIDs(5:7));
            testCase.verifyEqual(entry.Question, next.Question);
            testCase.verifyEqual(entry.StopChance, 0.41);
            testCase.verifyEqual(entry.Note, "second day");
            testCase.verifyEqual(entry.PlannedRuns, plan.PhysicalRuns(5:7, :));
            % A round on the day of the model's own runs, and one on two days.
            plan = patworks.doe.addRuns(plan, next, Block=1, Type="confirmation");
            testCase.verifyEqual(plan.History(2).Predicted, entry.Predicted + 10, AbsTol=1e-12);
            testCase.verifyEqual(plan.History(2).Type, "confirmation");
            plan = patworks.doe.addRuns(plan, next, Block=[4; 5; 5]);
            testCase.verifyEqual(plan.History(3).Covariance(:, :, 1), [1 0 0; 0 1 .5; 0 .5 1]);
            testCase.verifyEqual([plan.History.RoundNumber], [2 3 4]);
        end
        function tablesHaveNoQuestionAndNoRanges(testCase)
            plan = patworks.doe.addRuns(processPlan(), settings([50; 50; 50], [6; 6; 6]), Type="confirmation");
            testCase.verifyEqual(plan.RunTypes(5:7), repmat("confirmation", 3, 1));
            testCase.verifyEqual(plan.History.StopChance, NaN);
            testCase.verifyEmpty(plan.History.Question);
            testCase.verifyEmpty(plan.History.Predicted);
            testCase.verifyEmpty(plan.History.Covariance);
        end
        function gapRunIsRemembered(testCase)
            next = suggested([57; 60; 70], [5; 6; 7]);
            testCase.verifyEqual(patworks.doe.addRuns(processPlan(), next).History.GapRun, "");
            next.Details = table(["refine"; "explore"; "spread"], VariableNames="Kind");
            next.Settings.pH(3) = 7.1;                       % still the run in the gap
            plan = patworks.doe.addRuns(processPlan(), next);
            testCase.verifyEqual(plan.History.GapRun, plan.RunIDs(7));
            testCase.verifyEqual(plan.PhysicalRuns.pH(7), 7.1);
            % A run was taken out: it could be the one in the gap.
            next.Settings = next.Settings(2:3, :);
            testCase.verifyEqual(patworks.doe.addRuns(processPlan(), next).History.GapRun, "");
            next.Details = next.Details(2:3, :);
            plan = patworks.doe.addRuns(processPlan(), next);
            testCase.verifyEqual(plan.History.GapRun, plan.RunIDs(6));
            % Runs of one's own have none.
            plan = patworks.doe.addRuns(plan, settings([50; 50; 50], [6; 6; 6]));
            testCase.verifyEqual(string({plan.History.GapRun}), [plan.RunIDs(6), ""]);
        end
        function resultsWithoutRunsAreRefused(testCase)
            next = suggested(zeros(0, 1), zeros(0, 1));
            next.Status = "stop";
            message = messageOf(@() patworks.doe.addRuns(processPlan(), next));
            testCase.verifySubstring(message, 'its status is "stop"');
            testCase.verifyError(@() patworks.doe.addRuns(processPlan(), next), 'patworks:doe:AddedRuns');
        end
        function suggestionsNeedTheRunsTheyRestOn(testCase)
            schema = doetest.processSchema();
            next = suggested([57; 60], [5; 6]);
            testCase.verifyError(@() patworks.doe.addRuns(schema, next), 'patworks:doe:AddedRuns');
            next.Model = [];                                 % first runs
            plan = patworks.doe.addRuns(schema, next);
            testCase.verifyEqual(plan.History.Question, next.Question);
            testCase.verifyEmpty(plan.History.Predicted);
        end

        % --- Blocks -----------------------------------------------------------
        function newRoundsAreNewBlocks(testCase)
            runs = settings([50; 60], [6; 6]);
            labels = {[1; 1; 5; 5], 6, 5; ...
                ["Monday"; "Monday"; "Round 2"; "Round 2"], "Round 3", "Monday"; ...
                categorical(["b"; "b"; "a"; "a"]), categorical("Round 2"), categorical("a"); ...
                {'b'; 'b'; 'a'; 'a'}, {'Round 2'}, {'a'}; ...
                [true; true; false; false], 2, true; ...
                int8([1; 1; 2; 2]), int8(3), int8(2)};
            for k = 1:size(labels, 1)
                before = processPlan(labels{k, 1});
                plan = patworks.doe.addRuns(before, runs);
                testCase.verifyEqual(string(plan.Blocks), string([labelText(labels{k, 1}); ...
                    repmat(labelText(labels{k, 2}), 2, 1)]));
                if ~islogical(labels{k, 1})
                    testCase.verifyClass(plan.Blocks, class(labels{k, 1}));
                end
                again = patworks.doe.addRuns(before, runs, Block=labels{k, 3});
                testCase.verifyEqual(numel(unique(again.Blocks)), 2);
                testCase.verifyEqual(height(patworks.doe.planRunSheet(plan)), 6);
            end
            % Ordered categories stay ordered; a number becomes text among texts.
            days = categorical(["a"; "a"; "b"; "b"], ["a", "b"], Ordinal=true);
            plan = patworks.doe.addRuns(processPlan(days), runs);
            testCase.verifyEqual(string(categories(plan.Blocks)), ["a"; "b"; "Round 2"]);
            testCase.verifyTrue(isordinal(plan.Blocks));
            plan = patworks.doe.addRuns(processPlan(["a"; "a"; "b"; "b"]), runs, Block=[3 4]);
            testCase.verifyEqual(plan.Blocks(5:6), ["3"; "4"]);
        end
        function wrongBlocksAreRefused(testCase)
            runs = settings([50; 60], [6; 6]);
            for wrong = {[1 2 3], NaN, "Monday", string(missing), [1 2; 3 4], struct('Day', 1), {1}}
                testCase.verifyError(@() patworks.doe.addRuns(processPlan(), runs, Block=wrong{1}), ...
                    'patworks:doe:Blocks');
            end
            testCase.verifyError(@() patworks.doe.addRuns(processPlan(int8([1; 1; 2; 2])), runs, ...
                Block=1000), 'patworks:doe:Blocks');
        end

        % --- The condition of the plan --------------------------------------------
        function conditionIsKeptStoredAndReplaced(testCase)
            cold = @(runs) runs.Temperature <= 55;
            mild = @(runs) runs.pH <= 7;
            schema = doetest.processSchema();
            next = suggested([50; 40], [6; 5]);
            next.Model = [];
            next.ConstraintFcn = cold;
            plan = patworks.doe.addRuns(schema, next);
            testCase.verifyEqual(plan.Region.ConstraintFcn, cold);
            testCase.verifyTrue(plan.Provenance.ConstraintApplied);
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion.Source, "sampled");
            % A condition of one suggestion is not that of the plan.
            next.ConstraintFcn = mild;
            plan = patworks.doe.addRuns(plan, next);
            testCase.verifyEqual(plan.Region.ConstraintFcn, cold);
            hot = settings(70, 6);
            testCase.verifyError(@() patworks.doe.addRuns(plan, hot), 'patworks:doe:InfeasibleForcedRun');
            plan = patworks.doe.addRuns(plan, hot, ConstraintFcn=mild);
            testCase.verifyEqual(patworks.doe.internal.planConstraint(plan), mild);
            testCase.verifyError(@() patworks.doe.addRuns(plan, settings(50, 8)), ...
                'patworks:doe:InfeasibleForcedRun');
            testCase.verifyEqual(height(plan.PhysicalRuns), 5);
            plan = patworks.doe.addRuns(schema, hot, ConstraintFcn=mild);
            testCase.verifyEqual(plan.Provenance.ConstraintFunction, string(func2str(mild)));
            % A plan of design keeps the story of its first round; the record
            % names the condition that holds now.
            for first = {processPlan(), patworks.doe.design(schema, ...
                    ConstraintFcn=@(runs) runs.Temperature + 10*runs.pH <= 150)}
                plan = patworks.doe.addRuns(first{1}, hot, ConstraintFcn=mild);
                testCase.verifyEqual(plan.Provenance, first{1}.Provenance);
                testCase.verifyEqual(conditionInRecord(testCase, plan), string(func2str(mild)));
            end
            plan = patworks.doe.addRuns(processPlan(), hot);
            testCase.verifyEqual(conditionInRecord(testCase, plan), "");
        end
        function plansOfEarlierVersions(testCase)
            mild = @(runs) runs.pH <= 7;
            old = rmfield(processPlan(), {'Region', 'WholePlots', 'ErrorStructure'});
            plan = patworks.doe.addRuns(old, settings(50, 6));
            testCase.verifyFalse(isfield(plan, 'Region'));
            testCase.verifyEqual(height(plan.PhysicalRuns), 5);
            % Version 1.2.0 noted that there was a condition, without keeping it.
            old.Provenance.ConstraintApplied = true;
            testCase.verifyError(@() patworks.doe.addRuns(old, settings(50, 6)), 'patworks:doe:Constraint');
            plan = patworks.doe.addRuns(old, settings(50, 6), ConstraintFcn=mild);
            testCase.verifyEqual(patworks.doe.internal.planConstraint(plan), mild);
            testCase.verifyEqual(plan.Diagnostics.NumRuns, 5);
        end

        % --- What is refused ---------------------------------------------------
        function wrongInputsAreRefused(testCase)
            plan = processPlan();
            good = settings(50, 6);
            extra = good;
            extra.Yield = 80;
            cases = {5, good, 'patworks:doe:PlanInput'; ...
                struct('Schema', plan.Schema), good, 'patworks:doe:PlanInput'; ...
                plan, 5, 'patworks:doe:AddedRuns'; ...
                plan, struct('Setting', good), 'patworks:doe:AddedRuns'; ...
                plan, good([], :), 'patworks:doe:AddedRuns'; ...
                plan, good(:, 1), 'patworks:doe:AddedRuns'; ...
                plan, extra, 'patworks:doe:AddedRuns'; ...
                plan, settings(90, 6), 'patworks:doe:FactorBounds'; ...
                plan, settings(NaN, 6), 'patworks:doe:FactorBounds'};
            for k = 1:size(cases, 1)
                testCase.verifyError(@() patworks.doe.addRuns(cases{k, 1}, cases{k, 2}), cases{k, 3});
            end
            testCase.verifyError(@() patworks.doe.addRuns(plan, good, ConstraintFcn="pH < 7"), ...
                'patworks:doe:Constraint');
            for name = ["RoundNumber", "State", "Note"]
                schema = patworks.doe.FactorSchema([name, "pH"]);
                runs = array2table([0 0], VariableNames=schema.Names);
                testCase.verifyError(@() patworks.doe.addRuns(schema, runs), 'patworks:doe:AddedRuns');
            end
        end
        function wholePlotsAreRefused(testCase)
            schema = doetest.processSchema();
            numbered = patworks.doe.design(schema, HardToChange="Temperature");
            testCase.assertNotEmpty(numbered.WholePlots);
            ordered = patworks.doe.design(schema, HardToChange="Temperature", Randomize=false);
            testCase.assertEmpty(ordered.WholePlots);
            for plan = {numbered, ordered}
                testCase.verifyError(@() patworks.doe.addRuns(plan{1}, settings(50, 6)), ...
                    'patworks:doe:MixedModelNotSupported');
            end
        end

        % --- Run sheets and files of rounds ----------------------------------------
        function sheetsOfRounds(testCase)
            before = processPlan();
            plan = patworks.doe.addRuns(before, settings([50; 60], [6; 6]), Randomize=false);
            plan = patworks.doe.addRuns(plan, settings(70, 6));
            plan.RunStates(5) = "failed";
            plan.MadeRuns.Temperature(5) = 52;
            sheet = patworks.doe.planRunSheet(plan);
            testCase.verifyEqual(sheet.Temperature, [20; 80; 20; 80; 52; 60; 70]);
            testCase.verifyEqual(string(sheet.Properties.VariableNames), ["RunID", "RoundNumber", "Block", ...
                "StandardOrder", "RunOrder", "RunType", "ReplicateGroup", "ReplicateIndex", ...
                "Temperature", "pH", "State", "Note"]);
            testCase.verifyEqual(string(sheet.Properties.VariableUnits), [strings(1, 8), "degC", "", "", ""]);
            testCase.verifyEqual(sheet.RoundNumber, [1; 1; 1; 1; 2; 2; 3]);
            testCase.verifyEqual(sheet.State, [strings(4, 1); "failed"; ""; ""]);
            testCase.verifyEqual(sheet.Note, strings(7, 1));
            testCase.verifyEqual(patworks.doe.planRunSheet(plan, Rounds=[3 1]), sheet([1:4 7], :));
            testCase.verifyEqual(patworks.doe.planRunSheet(plan, Rounds=2), sheet(5:6, :));
            testCase.verifyEqual(patworks.doe.planRunSheet(plan, Rounds='last'), sheet(7, :));
            for rounds = {"all", "last", 1}
                testCase.verifyEqual(patworks.doe.planRunSheet(before, Rounds=rounds{1}), ...
                    patworks.doe.planRunSheet(before));
            end
            for wrong = {4, "first", [], struct('Bad', 1), [1 2; 3 1], 1.5, ["all" "last"]}
                testCase.verifyError(@() patworks.doe.planRunSheet(plan, Rounds=wrong{1}), ...
                    'patworks:doe:Rounds');
            end
        end
        function filesOfRounds(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            plan = patworks.doe.addRuns(processPlan(), suggested([57; 60], [5; 6]), Randomize=false, ...
                Note="second day");
            file = fullfile(folder, 'round2.csv');
            patworks.doe.exportPlan(plan, file, ResponseNames="Yield", Rounds="last");
            lines = readlines(file);
            testCase.verifyEqual(lines(lines ~= ""), [ ...
                "RunID,RoundNumber,Block,StandardOrder,RunOrder,RunType,ReplicateGroup,ReplicateIndex," + ...
                "Temperature,pH,State,Note,Yield"; ...
                "RUN-000005,2,2,5,5,suggested,5,1,57,5,,,"; ...
                "RUN-000006,2,2,6,6,suggested,6,1,60,6,,,"]);
            file = fullfile(folder, 'plan.json');
            testCase.verifyError(@() patworks.doe.exportPlan(plan, file, Rounds="last"), 'patworks:doe:Rounds');
            plan.MadeRuns.Temperature(5) = 58;
            patworks.doe.exportPlan(plan, file);
            saved = jsondecode(fileread(file));
            testCase.verifyEqual(string(saved.FormatVersion), "2.1");
            testCase.verifyEqual(saved.RoundNumber, plan.RoundNumber);
            testCase.verifyEqual(string(saved.RunStates), plan.RunStates);
            testCase.verifyEqual([saved.MadeRuns.Temperature].', plan.MadeRuns.Temperature);
            testCase.verifyEqual([saved.Runs.RoundNumber].', plan.RoundNumber(plan.RunOrder));
            testCase.verifyEqual([saved.Runs.Temperature].', plan.PhysicalRuns.Temperature(plan.RunOrder));
            entry = saved.History;
            testCase.verifyEqual(string(entry.RunIDs), plan.RunIDs(5:6));
            testCase.verifyEqual(entry.Predicted, [62 285; 66 360]);
            testCase.verifySize(entry.Covariance, [2 2 2]);
            testCase.verifyEqual(string(entry.Note), "second day");
            testCase.verifyEqual([entry.PlannedRuns.pH].', [5; 6]);
            testCase.verifyEqual(entry.Question.WorthwhileGain, 1);
        end
        function plansWithoutRoundsGiveTheSameFiles(testCase)
            % The text that version 1.3.0 writes for this plan.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            plan = processPlan();
            file = fullfile(folder, 'plan.csv');
            patworks.doe.exportPlan(plan, file, ResponseNames="Yield");
            lines = readlines(file);
            testCase.verifyEqual(lines(lines ~= ""), [ ...
                "RunID,Block,StandardOrder,RunOrder,RunType,ReplicateGroup,ReplicateIndex,Temperature,pH,Yield"; ...
                "RUN-000001,1,1,1,design,1,1,20,4,"; "RUN-000002,1,2,2,design,3,1,80,4,"; ...
                "RUN-000003,1,3,3,design,2,1,20,8,"; "RUN-000004,1,4,4,design,4,1,80,8,"]);
            file = fullfile(folder, 'plan.json');
            patworks.doe.exportPlan(plan, file);
            saved = jsondecode(fileread(file));
            testCase.verifyEqual(string(saved.FormatVersion), "2.0");
            testCase.verifyEqual(string(fieldnames(saved)), ["FormatVersion"; "Factors"; "Model"; "Terms"; ...
                "ModelInfo"; "Provenance"; "Diagnostics"; "Runs"; "CodedRuns"; "CodedRunOrder"; ...
                "PredictionRuns"; "ErrorStructure"]);
            for name = ["RoundNumber", "State", "Note", "WholePlot"]
                testCase.verifyError(@() patworks.doe.exportPlan(plan, fullfile(folder, 'new.csv'), ...
                    ResponseNames=name), 'patworks:doe:ResultColumns');
            end
        end
    end
end

function schema = schemaOf(numFactors)
    if numFactors == 0
        schema = doetest.mixtureSchema();
    else
        schema = patworks.doe.FactorSchema("X" + (1:numFactors), Bounds=repmat([10 30], numFactors, 1));
    end
end

function names = names6()
    names = "X" + (1:6);
end

function plan = processPlan(blocks)
    % 20, 80, 20, 80 degrees at pH 4, 4, 8, 8.
    if nargin < 1, blocks = []; end
    plan = patworks.doe.design(doetest.processSchema(), Randomize=false, Blocks=blocks);
end

function runs = settings(temperature, pH)
    runs = table(temperature, pH, VariableNames=["Temperature", "pH"]);
end

function next = suggested(temperature, pH)
    % The fields of a result of suggestRuns that addRuns reads.
    next = struct('Status', "continue", 'Settings', settings(temperature, pH), ...
        'Stop', struct('Chance', 0.41), 'Model', doetest.ProcessModelStandIn(), ...
        'Question', struct('Goals', ["maximize", "limit"], 'WorthwhileGain', 1), 'ConstraintFcn', []);
end

function text = conditionInRecord(testCase, plan)
    folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
    file = fullfile(folder, 'plan.json');
    patworks.doe.exportPlan(plan, file);
    saved = jsondecode(fileread(file));
    text = string(saved.ConstraintFunction);
end

function text = labelText(labels)
    if islogical(labels), labels = double(labels); end
    text = string(labels);
end

function message = messageOf(action)
    message = '';
    try
        action();
    catch problem
        message = problem.message;
    end
end
