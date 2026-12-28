classdef AppExperimentTest < matlab.unittest.TestCase
    %AppExperimentTest - The Experiment window plans runs with the public DOE functions
    %   The window is driven through its methods, its controls' callbacks and
    %   its key handler with a hidden window. Its numbers are compared with
    %   suggestDesign, design, predictionError and designPower called
    %   directly, its opening plan with an independent reference
    %   (fixtures/doe_windows_reference.json), and result() with what
    %   generateCode() makes. Constraint functions are compared by their
    %   text: two anonymous functions are never equal.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensWithTheExampleFactors(testCase)
            app = testCase.launch();
            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Experiment");
            testCase.verifySubstring(string(control(app, 'Summary').Text), "Example: 3 factors");
            r = app.result();
            testCase.verifyEqual(r.Factors, exampleFactors());
            % The ticks of the run plot are the levels of the plan.
            for axis_ = ["X" "Y"; app.Shown]
                ticks = app.Axes.Runs.(axis_(1) + "Tick");
                testCase.verifyEqual(ticks(:), unique(r.Plan.PhysicalRuns.(axis_(2))), RelTol=1e-12);
            end
            testCase.verifyEqual(r.Plan.Provenance.Family, "i-optimal");
            testCase.verifyEqual(height(r.RunSheet), 17);
            testCase.verifyEqual(r.Assumed, struct('EffectSize', 2, 'EffectUnit', "scatter", ...
                'ResidualSD', 1, 'WholePlotVarianceRatio', 1, 'BlockVarianceRatio', 1));
            testCase.verifyEmpty(r.Held);
            testCase.verifyEmpty(r.Results);
            % Reference: which factor gets the least favorable place depends
            % on nothing but the numbering, so the powers are compared sorted.
            root = fileparts(mfilename('fullpath'));
            reference = jsondecode(fileread(fullfile(root, 'fixtures', 'doe_windows_reference.json'))).Opening;
            testCase.verifyEqual(r.Precision.AverageError, sqrt(reference.AveragePredictionVariance), RelTol=1e-9);
            expected = [reference.Terms(1:3).Power];
            testCase.verifyEqual(sort(r.Power.Power(1:3)).', sort(expected), AbsTol=1e-9);
            testCase.verifySubstring(app.Check, "All 10 model terms can be estimated.");
            testCase.verifySubstring(app.Check, "7 runs are left to judge scatter and fit.");
            % The sentences say what the bars show, for the products too, and
            % what to watch stands in amber above the rest.
            testCase.verifySubstring(app.Check, ...
                "A main effect of 2 × scatter would be missed in about 30 of 100 experiments.");
            % Two products share the lowest chance: the second one is counted.
            weakest = min(r.Power.Power(4:6));
            testCase.assertEqual(nnz(r.Power.Power < weakest + 0.005), 2);
            testCase.verifySubstring(app.Check, sprintf(" × %s and one other term would be missed in about %d of 100.", ...
                extractAfter(r.Power.Term(find(r.Power.Power < weakest + 0.005, 1)), ":"), ...
                round(100 * (1 - weakest))));
            warnings = control(app, 'Check');
            testCase.verifySubstring(string(warnings.Text), "would be missed");
            testCase.verifyEqual(warnings.FontColor, patworks.app.internal.AppTheme.Warning, AbsTol=1e-6);
            testCase.verifyEqual(string(control(app, 'CheckInfo').Text), ...
                "All 10 model terms can be estimated. 7 runs are left to judge scatter and fit.");
            testCase.verifyEqual(string(control(app, 'Primary').Enable), "on");
        end

        function layoutTitlesReserveTheRoomAbovePlots(testCase)
            % A title of the axes itself was sometimes measured before the
            % window had its size: 57 px of empty room above the plot.
            app = testCase.launch();
            for name = string(fieldnames(app.Axes)).'
                ax = app.Axes.(name);
                testCase.verifyEmpty(char(ax.Title.String), name);
                testCase.verifyEmpty(char(ax.Subtitle.String), name);
                testCase.verifyEqual(reshape(string(ax.Parent.Title.String), 1, []), [" " " "], name);
            end
        end

        function suggestionFollowsUntilYouChoose(testCase)
            app = testCase.launch(exampleFactors(), Goal="screen");
            testCase.verifyPlan(app, "full-factorial", "interactions", 11);
            app.setDesign(NumRuns=20);
            testCase.verifyPlan(app, "d-optimal", "interactions", 20);
            testCase.verifySubstring(app.Suggestion.Reason, "with the number of runs you chose");
            app.addFactor("Catalyst load", Bounds=[1 3], Unit="g");
            testCase.verifySubstring(app.Status, "CatalystLoad");
            testCase.verifyPlan(app, "d-optimal", "purequadratic", 20);
            app.useSuggestion();
            testCase.verifyPlan(app, "definitive-screening", "purequadratic", 13);

            % A chosen family of fixed size: the runs follow from the factors.
            app.setDesign(NumRuns=20);
            app.setDesign(Family="central-composite");
            testCase.verifyPlan(app, "central-composite", "quadratic", 27);
            app.showPage("plan");
            testCase.verifyEqual(string(control(app, 'NumRuns').Enable), "off");
            testCase.verifyEqual(control(app, 'NumRuns').Value, 27);
            before = stateOf(app);
            key(app, 'leftarrow');
            key(app, 'rightarrow');
            testCase.verifyTrue(isequaln(stateOf(app), before));
            menu = control(app, 'Family');
            labels = string(menu.Items);
            testCase.verifyTrue(any(labels == "Definitive screening (suggested)"));
            testCase.verifyTrue(any(labels == "Regular mixture (does not fit)"));

            % A choice goes with what it was about, in one undo step.
            app = testCase.launch(exampleFactors(), HardToChange="Temperature");
            app.setDesign(NumWholePlots=8);
            testCase.verifyEqual(numel(unique(app.Plan.WholePlots)), 8);
            app.setFactor("Temperature", HardToChange=false);
            testCase.verifyFalse(isfield(stateOf(app).Chosen, 'NumWholePlots'));
            testCase.verifyPlan(app, "i-optimal", "quadratic", 17);
            app.undo();
            testCase.verifyEqual(numel(unique(app.Plan.WholePlots)), 8);
        end

        function draftsAreKept(testCase)
            app = testCase.launch();
            start = stateOf(app);
            app.setFactor("Temperature", Type="mixture", Bounds=[0.1 0.4]);
            testCase.verifySubstring(app.Problem, "two or more parts");
            app.setFactor("pH", Type="mixture", Bounds=[0.2 0.5]);
            testCase.verifyEqual(app.Problem, "The upper limits of the parts add up to 0.9; they must reach 1.");
            testCase.verifyEqual(app.Check, app.Problem);
            testCase.verifyEqual(string(control(app, 'Check').Text), app.Problem);
            testCase.verifyEqual(control(app, 'Check').FontColor, ...
                patworks.app.internal.AppTheme.Error, AbsTol=1e-6);
            testCase.verifyEqual(string(control(app, 'RunsPrompt').String), "No plan yet");
            testCase.verifyEqual(string(control(app, 'Primary').Enable), "off");
            testCase.verifyError(@() app.commit(), 'patworks:app:NoPlan');
            r = app.result();
            testCase.verifyEmpty(r.Plan);
            testCase.verifyEmpty(r.Factors);
            testCase.verifySubstring(app.generateCode(), "% No plan yet: The upper limits of the parts");
            app.setFactor("Time", Type="mixture", Bounds=[0.2 0.6]);
            testCase.verifyEqual(app.Problem, "");
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 13);
            testCase.verifyEqual(numel(app.Shown), 3);
            for k = 1:3
                app.undo();
            end
            testCase.verifyTrue(isequaln(stateOf(app), start));

            % Too few runs for one factor more: the message has the number.
            app.setDesign(NumRuns=12);
            app.addFactor("Load", Bounds=[1 3]);
            testCase.verifySubstring(app.Problem, "at least 17 runs");
            testCase.verifyEqual(factorList(app), ["Temperature" "pH" "Time" "Load"]);
            app.setDesign(NumRuns=17);
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 17);

            % A limit that names a factor that is gone.
            app = testCase.launch(exampleFactors(), Constraint="Temperature + 10*pH <= 140");
            app.removeFactor("pH");
            testCase.verifySubstring(app.Problem, "pH");
            testCase.verifyEmpty(app.Plan);
            app.setConstraint("");
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), app.Suggestion.NumRuns);

            % A renamed factor keeps its limit.
            app = testCase.launch(exampleFactors(), Constraint="Temperature + 10*pH <= 140");
            app.setFactor("pH", Name="Acidity");
            testCase.verifyEqual(stateOf(app).Constraint, "Temperature + 10*Acidity <= 140");
            testCase.verifyNotEmpty(app.Plan);
        end

        function leastRunsShownWork(testCase)
            app = testCase.launch();
            message = messageOf(@() app.setDesign(NumRuns=9));
            testCase.verifyEqual(message, "A quadratic model in 3 factors has 10 terms; " + ...
                "with 3 center runs the plan needs at least 12 runs.");
            testCase.verifyEqual(app.Suggestion.LeastRuns, 12);
            app.setDesign(NumRuns=12);
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 12);
            testCase.verifySubstring(app.Check, "Only 2 runs left to judge the scatter.");
            testCase.verifyError(@() app.setDesign(NumRuns=11), 'patworks:doe:RunBudget');
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 12);
        end

        function ratiosReachThePlan(testCase)
            app = testCase.launch(exampleFactors(), HardToChange="Temperature");
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 21);
            app.setAssumed(WholePlotVarianceRatio=4);
            testCase.verifyEqual(app.Plan.ErrorStructure.WholePlotVarianceRatio, 4);
            testCase.verifyEqual(string(control(app, 'SheetNote').Text), ...
                "Set Temperature anew at the start of every group, even if it does not change.");
            testCase.verifyTrue(ismember('Group', control(app, 'RunSheet').ColumnName));

            app = testCase.launch();
            app.setDesign(NumBlocks=3, BlockEffects="random");
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 19);
            app.setAssumed(BlockVarianceRatio=2);
            testCase.verifyEqual(app.Plan.ErrorStructure.BlockVarianceRatio, 2);
            plan = app.Plan;
            app.setAssumed(EffectSize=1, ResidualSD=0.3);
            testCase.verifyEqual(app.Plan, plan);
        end

        function numbersEqualThePublicFunctions(testCase)
            app = testCase.launch(exampleFactors(), EffectSize=3, ResidualSD=0.4);
            r = app.result();
            testCase.verifyEqual(r.Suggestion, patworks.doe.suggestDesign(exampleFactors(), Goal="predict"));
            settings = namedargs2cell(r.Suggestion.Options);
            testCase.verifyEqual(r.Plan, patworks.doe.design(exampleFactors(), settings{:}, Seed=2300));
            testCase.verifyEqual(r.RunSheet, patworks.doe.planRunSheet(r.Plan));
            testCase.verifyEqual(r.Precision, patworks.doe.predictionError(r.Plan, ResidualSD=0.4));
            power = patworks.doe.designPower(r.Plan, EffectSize=3*0.4, ResidualSD=0.4);
            testCase.verifyEqual(r.Power, power);
            curve = control(app, 'ThisCurve');
            testCase.verifyEqual(curve.YData(:), r.Precision.StandardError);
            testCase.verifyEqual(control(app, 'PowerBars').YData(:), 100 * power.Power);
            app.setAssumed(Unit="response");
            testCase.verifyEqual(app.result().Power, ...
                patworks.doe.designPower(r.Plan, EffectSize=3, ResidualSD=0.4));

            % Every run stands in the plot, and once in the run sheet.
            counts = str2double(string(get(control(app, 'RunCount'), 'String')));
            testCase.verifyEqual(sum(counts), 17);
            sheet = control(app, 'RunSheet');
            testCase.verifyEqual(string(sheet.Data(:, 2)), r.RunSheet.RunID);
        end

        function resultIsIdenticalToTheGeneratedCode(testCase)
            factors = exampleFactors();
            app = testCase.launch();
            testCase.verifyCode(app);
            app.holdPlan();
            app.setDesign(NumRuns=20);
            app.setAssumed(EffectSize=1.5, ResidualSD=0.4);
            testCase.verifyCode(app);
            app.addFactor("Load", Bounds=[0.1 0.3]);          % the held plan has other factors
            testCase.verifyCode(app);

            testCase.verifyCode(testCase.launch(factors, Constraint=["Temperature + 10*pH <= 140" "Time >= 12"]));
            testCase.verifyCode(testCase.launch(categoryFactors()));
            testCase.verifyCode(testCase.launch(mixtureFactors()));
            app = testCase.launch();
            app.setDesign(NumBlocks=3);
            testCase.verifyCode(app);
            app = testCase.launch(factors, HardToChange="Temperature");
            app.setAssumed(WholePlotVarianceRatio=2);
            testCase.verifyCode(app);
            app.setDesign(NumBlocks=2, BlockEffects="random");
            testCase.verifyCode(app);
            app = testCase.launch();
            app.setFactor("pH", Levels=[5 8]);                % two settings: no curvature
            testCase.verifyTrue(isfield(app.Suggestion.Options, 'Terms'));
            testCase.verifyCode(app);

            % A plan that was made before, and a new one from it.
            earlier = patworks.doe.design(factors, Family="central-composite", Model="quadratic", ...
                CenterPoints=3, ConstraintFcn=@(t) t.Temperature + 10 * t.pH <= 150);
            app = testCase.launch(earlier, VariableName="earlier");
            testCase.verifyTrue(isequaln(asText(app.Plan), asText(earlier)));
            testCase.verifyCode(app, earlier);
            app.setDesign(Family="i-optimal", NumRuns=18);
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 18);
            testCase.verifyCode(app, earlier);
        end

        function resultsAreInTheCode(testCase)
            app = testCase.launch();
            app.setResponses(["Yield" "Total impurity"], ["%" "mg/L"]);
            app.setResult("RUN-000002", "Yield", 78.4);
            app.setResult("RUN-000017", "Total impurity", 0.1 + 0.2);
            testCase.verifyCode(app);

            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, 'results.csv'));
            sheet = patworks.doe.planRunSheet(app.Plan);
            sheet.Yield = 70 + (1:17).' / 7;
            writetable(sheet, file);
            app.clearResults();
            app.readResults(file);
            testCase.verifySubstring(app.generateCode(), "patworks.doe.joinResults(plan");
            testCase.verifyEqual(app.result().ResponseUnits, "%");       % the unit stays with its name
            testCase.verifyCode(app);
            app.setResult("RUN-000001", "Yield", NaN);
            testCase.verifyFalse(contains(app.generateCode(), "joinResults"));
            testCase.verifyCode(app);
        end

        function impossibleRequestsLeaveTheState(testCase)
            app = testCase.launch();
            before = stateOf(app);
            testCase.verifyError(@() app.setDesign(NumRuns=9), 'patworks:doe:RunBudget');
            testCase.verifyError(@() app.setDesign(NumRuns=17.5), 'patworks:app:Design');
            testCase.verifyError(@() app.setDesign(Family="best"), 'patworks:app:Design');
            testCase.verifyError(@() app.setFactor("pH", Bounds=[8 5]), 'patworks:app:Factor');
            testCase.verifyError(@() app.setFactor("pH", Name="Time"), 'patworks:app:Factor');
            testCase.verifyError(@() app.addFactor("Block"), 'patworks:app:Factor');
            testCase.verifyError(@() app.setConstraint("Temperature < 50"), 'patworks:doe:ConstraintText');
            testCase.verifyError(@() app.setFactor("Load", Unit="g"), 'patworks:app:Factor');
            testCase.verifyError(@() app.showFactors(["pH" "pH"]), 'patworks:app:Factor');
            testCase.verifyTrue(isequaln(stateOf(app), before));
            testCase.verifyFalse(app.CanUndo);

            % From a control: the reason in coral, the field as it was.
            app.showPage("plan");
            field = control(app, 'NumRuns');
            field.Value = 9;
            field.ValueChangedFcn(field, []);
            testCase.verifySubstring(app.Status, "Not applied: A quadratic model in 3 factors");
            testCase.verifyEqual(control(app, 'Status').FontColor, ...
                patworks.app.internal.AppTheme.Error, AbsTol=1e-6);
            testCase.verifyEqual(field.Value, 17);
            testCase.verifyTrue(isequaln(stateOf(app), before));

            app = testCase.launch(mixtureFactors());
            before = stateOf(app);
            testCase.verifyError(@() app.setDesign(Family="central-composite"), 'patworks:doe:NoSuggestion');
            testCase.verifyTrue(isequaln(stateOf(app), before));
            app.showPage("plan");
            testCase.verifyFalse(any(contains(string(control(app, 'Model').Items), "interactions")));

            testCase.verifyError(@() patworks.app.Experiment(1:3, Visible="off"), 'patworks:app:ExperimentInput');
        end

        function lowAndHighAreTypedOneAfterTheOther(testCase)
            app = testCase.launch();
            press(control(app, 'AddFactor'));
            testCase.verifyEqual(factorList(app), ["Temperature" "pH" "Time" "Factor4"]);
            low = control(app, 'FactorLow');
            high = control(app, 'FactorHigh');
            testCase.verifyEqual([low.Value high.Value], [0 1]);
            low.Value = 20;
            low.ValueChangedFcn(low, []);
            testCase.verifySubstring(app.Status, "Low must be below high");
            testCase.verifyEqual(low.Value, 20);
            high.Value = 30;
            high.ValueChangedFcn(high, []);
            testCase.verifyEqual(app.Schema.Bounds(4, :), [20 30]);
        end

        function oneFactor(testCase)
            app = testCase.launch(patworks.doe.FactorSchema("Time", Bounds=[10 60], Units="min"));
            testCase.verifyPlan(app, "i-optimal", "quadratic", 8);
            testCase.verifyEqual(string(control(app, 'ShownFactors').Enable), "off");
            points = control(app, 'Runs');
            testCase.verifyEqual(sort(points.XData(:)), sort(app.Plan.PhysicalRuns.Time), AbsTol=1e-9);
            testCase.verifyEqual(size(unique([points.XData(:) points.YData(:)], 'rows'), 1), 8);
            testCase.verifyEmpty(control(app, 'RunCount'));
            testCase.verifyCode(app);
        end

        function eightFactorsWaitForSearch(testCase)
            app = testCase.launch(patworks.doe.FactorSchema("X" + (1:8)));
            testCase.verifyEmpty(app.Plan);
            testCase.verifyEqual(app.Suggestion.NumRuns, 52);
            testCase.verifySubstring(app.Problem, "Press Search on the page Plan (R)");
            testCase.verifyEqual(string(control(app, 'PowerPrompt').String), ...
                "Press Search on the page Plan (R)");
            testCase.verifyError(@() app.commit(), 'patworks:app:NoPlan');
            list = control(app, 'FactorTable');               % eight rows without scrolling
            testCase.verifyEqual(list.Parent.RowHeight{list.Layout.Row}, 46 + 8 * 22);
            app.setGoal("optimize");
            testCase.verifyPlan(app, "definitive-screening", "purequadratic", 21);
            testCase.verifySubstring(app.Suggestion.Reason, "Screen first");
            testCase.verifyNotEmpty(control(app, 'PowerDots'));
            testCase.verifyEqual(string(app.Axes.Power.YTickLabel(:)), ["Main effects (8)"; "Squares (8)"]);
            chance = app.result().Power.Power;                % main effects, then squares
            testCase.verifyEqual(app.Headers.Power.Info, "Equal terms share a dot · lowest: all squares (" + ...
                round(100 * min(chance)) + " %)");
            testCase.verifySubstring(app.Check, sprintf( ...
                "A main effect of 2 × scatter is found in about %d of 100 experiments.", ...
                round(100 * min(chance(1:8)))));
            % The eight squares are equal: none of them is named as the weak one.
            testCase.verifySubstring(app.Check, sprintf("Each square would be missed in about %d of 100.", ...
                round(100 * (1 - min(chance)))));
            testCase.verifySubstring(app.Check, "4 runs are left to judge the scatter.");
            testCase.verifySubstring(app.Check, "and can pass for a square.");
            app.holdPlan();
            testCase.verifySubstring(app.Headers.Power.Info, "black: held plan");
            testCase.verifyFalse(app.Headers.Power.Shortened);
        end

        function openedPlanNamesWhatIsLost(testCase)
            % The window has no control for own terms or runs given in advance.
            factors = exampleFactors();
            terms = [zeros(1, 3); eye(3); 1 1 0];
            plan = patworks.doe.design(factors, Family="d-optimal", Terms=terms, NumRuns=12);
            app = testCase.launch(plan);
            testCase.verifyEqual(reasonOf(app), ...
                "This is the plan you opened. A new plan will not keep: its own model terms.");
            app.setDesign(NumRuns=13);
            testCase.verifySubstring(app.Status, "without its own model terms");
            testCase.verifyEqual(size(app.Plan.Terms, 1), 4);
            testCase.verifyFalse(contains(reasonOf(app), "you opened"));

            done = table([50; 60], [6; 7], [20; 40], VariableNames=["Temperature" "pH" "Time"]);
            plan = patworks.doe.design(factors, Family="d-optimal", Model="linear", NumRuns=10, ForcedRuns=done);
            app = testCase.launch(plan);
            testCase.verifySubstring(reasonOf(app), "2 runs given in advance");

            plan = patworks.doe.design(factors, Family="i-optimal", Model="quadratic", NumRuns=17);
            app = testCase.launch(plan);
            testCase.verifyFalse(contains(reasonOf(app), "will not keep"));
        end

        function openedPlanWithoutErrorStructure(testCase)
            % Groups that only order the runs state no ratio: the usual 1 holds.
            plan = patworks.doe.design(exampleFactors(), Family="i-optimal", Model="quadratic", ...
                NumRuns=21, HardToChange="Temperature");
            testCase.assertFalse(plan.ErrorStructure.Structured);
            app = testCase.launch(plan);
            testCase.verifyEqual(app.result().Assumed.WholePlotVarianceRatio, 1);
            groups = numel(unique(plan.WholePlots));
            testCase.verifySubstring(reasonOf(app), "its " + groups + " groups");
            app.setDesign(NumRuns=22);
            testCase.verifyTrue(app.Plan.ErrorStructure.Structured);
            testCase.verifyEqual(app.Plan.ErrorStructure.WholePlotVarianceRatio, 1);

            % Blocks that the model leaves out.
            words = "The blocks are not part of the assumed model";
            app = testCase.launch(patworks.doe.design(exampleFactors(), Blocks=repelem([1; 2], [4; 4])));
            testCase.verifySubstring(app.Check, words);
            testCase.verifySubstring(reasonOf(app), "its blocks");
            app = testCase.launch(patworks.doe.design(exampleFactors(), Family="i-optimal", ...
                Model="quadratic", NumRuns=18, Blocks=repelem([1; 2], [9; 9])));
            testCase.verifySubstring(app.Check, words);
            app.setDesign(NumRuns=20);
            testCase.verifyEqual(app.Plan.ErrorStructure.BlockEffects, "fixed");
            testCase.verifyEqual(numel(unique(app.Plan.Blocks)), 2);
            testCase.verifyFalse(contains(app.Check, words));
        end

        function opensRunsThatWereGiven(testCase)
            % A plan that began with runs of your own has no family.
            [factors, runs] = eightRuns();
            plan = patworks.doe.addRuns(factors, runs, Randomize=false);
            plan = patworks.doe.addRuns(plan, table([55; 60; 65], [6; 6.5; 7], [30; 35; 40], ...
                VariableNames=factors.Names));
            app = testCase.launch(plan, VariableName="earlier");
            testCase.verifyEqual(app.Plan, plan);
            testCase.verifyEqual(reasonOf(app), "This is the plan you opened. These runs were not planned by a " + ...
                "family. Start a new plan for that (Use suggestion).");
            menu = control(app, 'Family');
            testCase.verifyEqual(string(menu.Items), "Given runs");
            testCase.verifyEqual(string(menu.Value), "given");
            testCase.verifyEqual(control(app, 'NumRuns').Value, 11);
            for tag = ["Family" "Model" "NumRuns" "CenterPoints" "Replicates" "NumBlocks" "Seed" "NumStarts" "Search"]
                testCase.verifyEqual(string(control(app, tag).Enable), "off", tag);
            end
            before = stateOf(app);
            testCase.verifyError(@() app.setDesign(NumRuns=12), 'patworks:app:Design');
            testCase.verifyError(@() app.searchPlan(), 'patworks:app:Design');
            testCase.verifyError(@() app.setFactor("pH", Bounds=[5 9]), 'patworks:app:Design');
            key(app, 'rightarrow');
            testCase.verifyTrue(isequaln(stateOf(app), before));
            sheet = control(app, 'RunSheet');
            column = strcmp(sheet.ColumnName, 'Round');
            testCase.verifyEqual(string(sheet.Data(:, column)), [repmat("1", 8, 1); "2"; "2"; "2"]);
            testCase.verifyCode(app, plan);

            app.useSuggestion();
            testCase.verifySubstring(app.Status, "without its 11 runs");
            testCase.verifyPlan(app, "i-optimal", "quadratic", 17);
            testCase.verifyTrue(any(string(menu.Items) == "I-optimal (suggested)"));
            testCase.verifyEqual(string(menu.Value), "i-optimal");
            testCase.verifyEqual(string(menu.Enable), "on");
            testCase.verifyCode(app, plan);
            app.undo();
            testCase.verifyEqual(string(menu.Value), "given");
            testCase.verifyEqual(app.Plan, plan);

            % Fewer runs than the model has terms: the numbers say so.
            few = testCase.launch(patworks.doe.addRuns(factors, runs(1:2, :)));
            testCase.verifySubstring(few.Check, "The plan cannot tell apart some of the model terms.");
            testCase.verifyTrue(isnan(few.result().Precision.AverageError));
        end

        function readsTheSheetsOfRounds(testCase)
            [factors, ~] = eightRuns();
            plan = patworks.doe.design(factors, Family="full-factorial", CenterPoints=2, Model="linear", Seed=4);
            plan = patworks.doe.addRuns(plan, table([55; 60; 65], [6; 6.5; 7], [30; 35; 40], ...
                VariableNames=factors.Names));
            app = testCase.launch(plan, VariableName="earlier");
            testCase.verifyEqual(reasonOf(app), "This is the plan you opened. A new plan will not keep: its 3 added runs.");
            testCase.verifyEqual(control(app, 'NumBlocks').Value, 1, 'A round is no block of the family.');

            % The sheet of every round, one after the other.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = @(k) string(fullfile(folder, "round" + k + ".csv"));
            first = patworks.doe.planRunSheet(plan, Rounds=1);
            first.Yield = 70 + (1:10).';
            writetable(first, file(1));
            second = patworks.doe.planRunSheet(plan, Rounds=2);
            second.Yield = [81; 82; 83];
            failed = second.RunID(2);
            changed = second.RunID(1);
            second.State(2) = "failed";
            second.Temperature(1) = second.Temperature(1) + 1;
            writetable(second, file(2));
            app.readResults(file(1));
            testCase.verifyEqual(nnz(~isnan(app.Results.Yield)), 10);
            testCase.verifyCode(app, plan);
            app.readResults(file(2));
            [expected, ~, known] = patworks.doe.joinResults(plan, [file(1) file(2)]);
            testCase.verifyEqual(app.Results, expected);
            testCase.verifyEqual(app.Plan, known);
            row = plan.RunIDs == changed;
            testCase.verifyEqual(app.Plan.MadeRuns.Temperature(row), plan.PhysicalRuns.Temperature(row) + 1);
            testCase.verifySubstring(stateOf(app).Responses.Note, "the analysis takes those of the file");
            app.showPage("results");
            sheet = control(app, 'RunSheet');
            states = string(sheet.Data(:, strcmp(sheet.ColumnName, 'State')));
            testCase.verifyEqual(states(string(sheet.Data(:, 2)) == failed), "failed");
            testCase.verifyEqual(nnz(states ~= ""), 1);
            testCase.verifyCode(app, plan);

            % The other window fits the settings that were used.
            surface = app.analyse();
            testCase.addTeardown(@() closeApp(surface));
            use = known.RunStates == "made";
            direct = patworks.doe.fitResponseSurface(factors, known.MadeRuns(use, :), expected.Yield(use), ...
                Blocks=known.Blocks(use));
            testCase.verifyEqual(surface.result().Models{1}.Coefficients, direct.Coefficients, RelTol=1e-10);

            % A result that is typed brings the run back; without results the
            % runs wait for them again.
            app.setResult(failed, "Yield", 82.5);
            testCase.verifyEqual(app.Plan.RunStates, repmat("made", 13, 1));
            testCase.verifyCode(app, plan);
            app.clearResults();
            testCase.verifyEqual(app.Plan.RunStates, strings(13, 1));
            testCase.verifyCode(app, plan);
            app.undo();
            app.undo();
            testCase.verifyEqual(app.Plan, known);

            % A column State in the sheet of a plan without rounds.
            single = patworks.doe.design(factors, Family="full-factorial", Model="linear", Seed=4);
            sheet = patworks.doe.planRunSheet(single);
            sheet.State = ["" "withdrawn" "" "" "" "" "" ""].';
            sheet.Yield = (71:78).';
            app = testCase.launch(single, Results=sheet, VariableName="earlier");
            testCase.verifyEqual(app.result().Results.Properties.VariableNames, {'RunID', 'Yield'});
            testCase.verifyEqual(app.Plan.RunStates(single.RunIDs == sheet.RunID(2)), "withdrawn");
            testCase.verifyCode(app, single);
            testCase.verifyError(@() app.setResponses("State"), 'patworks:app:Response');
            sheet = removevars(sheet, "State");
            sheet.Temperature(1) = 55;
            app = testCase.launch(single, Results=sheet);
            testCase.verifyEqual(app.Plan, single, 'As before: only the planned settings are known.');
        end

        function searchThatDidNotSettle(testCase)
            % Search.Converged has one value per start; the one that gave the plan counts.
            plan = patworks.doe.design(exampleFactors(), Family="i-optimal", Model="quadratic", ...
                NumRuns=17, NumStarts=3);
            search = plan.Provenance.Search;
            testCase.assertNumElements(search.Converged, 3);
            best = search.BestStart;
            words = "The search ended before it settled";
            plan.Provenance.Search.Converged(:) = false;
            plan.Provenance.Search.Converged(best) = true;
            testCase.verifyFalse(contains(testCase.launch(plan).Check, words));
            plan.Provenance.Search.Converged(:) = true;
            plan.Provenance.Search.Converged(best) = false;
            testCase.verifySubstring(testCase.launch(plan).Check, words);
        end

        function tooFewGroups(testCase)
            % Three groups for the three terms of Temperature alone.
            app = testCase.launch(exampleFactors(), HardToChange="Temperature");
            app.setDesign(NumWholePlots=3);
            testCase.verifyEqual(app.Plan.Diagnostics.WholePlotDegreesOfFreedom, 0);
            testCase.verifyEqual(strjoin(string(control(app, 'PowerPrompt').String), " "), ...
                "Too few groups to judge the scatter between them: add groups");
            testCase.verifySubstring(app.Check, "Too few groups to judge the scatter between them.");
        end

        function limitTakesRunsOfAFraction(testCase)
            factors = patworks.doe.FactorSchema("X" + (1:5));
            fraction = {'Family', "fractional-factorial", 'Generators', "a b c d abcd"};
            app = testCase.launch(patworks.doe.design(factors, fraction{:}));
            testCase.verifySubstring(app.Check, "Resolution V or more");
            app = testCase.launch(patworks.doe.design(factors, fraction{:}, ...
                ConstraintFcn=@(t) t.X1 + t.X2 <= 1));
            testCase.verifySubstring(app.Check, "The limits removed 4 runs of this regular plan");
            testCase.verifySubstring(app.Check, "may now be mixed");
            testCase.verifyFalse(contains(app.Check, "Resolution"));
        end

        function runsChangeByWholeRepeats(testCase)
            app = testCase.launch();
            app.setDesign(Family="d-optimal", Replicates=2, CenterPoints=0, NumRuns=24);
            app.showPage("plan");
            testCase.verifyEqual(control(app, 'NumRuns').Step, 2);
            key(app, 'rightarrow');
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 26);
            key(app, 'leftarrow');
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 24);
        end

        function exampleCommentOnlyForTheExample(testCase)
            app = testCase.launch();
            testCase.verifySubstring(app.generateCode(), "example factors");
            app.setFactor("Time", Bounds=[5 90]);
            testCase.verifyFalse(contains(app.generateCode(), "example factors"));
        end

        function percentagesStayClear(testCase)
            % 23 % of the axis hold "84 %" also in a narrow window: no number
            % lies on the line at 80 %, over the edge or on a held tick.
            app = testCase.launch();
            app.holdPlan();
            app.setDesign(NumRuns=24);
            for effect = [0.6 1 1.4 2 3 5]
                app.setAssumed(EffectSize=effect);
                chance = 100 * app.result().Power.Power;
                held = 100 * app.result().Held.Power.Power;
                values = control(app, 'PowerValue');
                testCase.verifyNumElements(values, numel(chance));
                for k = 1:numel(values)
                    from = values(k).Position(1);
                    at = values(k).Position(2);
                    testCase.verifyTrue(from > 80 || from + 23 < 80, sprintf('Term %d at %g', at, effect));
                    testCase.verifyLessThanOrEqual(from + 23, 100);
                    testCase.verifyTrue(held(at) < from || held(at) > from + 23);
                    if from < chance(at)
                        testCase.verifyLessThanOrEqual(from + 23, chance(at));
                    end
                end
            end
            % No "100 of 100 or more" for an effect that is hardly ever missed.
            app.setAssumed(EffectSize=20);
            testCase.assertGreaterThanOrEqual(min(app.result().Power.Power), 0.995);
            testCase.verifySubstring(app.Check, "An effect of 20 × scatter is found in nearly every experiment.");
        end

        function noChanceWithoutRunsToSpare(testCase)
            % A plan with as many runs as terms: no sentence speaks of chances.
            factors = patworks.doe.FactorSchema(["Temperature" "pH"], Bounds=[40 80; 5 8]);
            plan = patworks.doe.design(factors, Family="d-optimal", Model="linear", NumRuns=3);
            app = testCase.launch(plan);
            testCase.assertTrue(all(isnan(app.result().Power.Power)));
            testCase.verifySubstring(app.Check, "No runs are left to judge the scatter.");
            testCase.verifyFalse(contains(app.Check, "chances"), app.Check);
        end

        function nearlyEqualSettingsShareACircle(testCase)
            % The data tip says "about" for the factor that differs only.
            done = table([50; 50.4], [35; 35], ["Pt"; "Pt"], VariableNames=["Temperature" "Time" "Catalyst"]);
            plan = patworks.doe.design(categoryFactors(), Family="d-optimal", Model="linear", NumRuns=12, ...
                ForcedRuns=done);
            app = testCase.launch(plan);
            app.showFactors(["Temperature" "Catalyst"]);
            tips = control(app, 'Runs').DataTipTemplate.DataTipRows;
            labels = string({tips.Label});
            shown = string(tips(labels == "Temperature").Value);
            testCase.verifyEqual(nnz(startsWith(shown, "about 50")), 1);
            testCase.verifyEqual(nnz(startsWith(shown, "about")), 1);
            testCase.verifyFalse(any(contains(string(tips(labels == "Catalyst").Value), "about")));
        end

        function ternaryView(testCase)
            app = testCase.launch(mixtureFactors());
            testCase.verifyEqual(numel(app.Shown), 3);
            testCase.verifyNotEmpty(control(app, 'Triangle'));
            testCase.verifyEqual(app.Axes.Runs.DataAspectRatio, [1 1 1], 'Equal sides.');
            runs = app.Plan.PhysicalRuns{:, :};
            points = control(app, 'Runs');
            % Every run lies on one circle: the part A at the lower left corner, C at the top.
            gap = hypot(runs(:, 2) + runs(:, 3) / 2 - points.XData(:).', ...
                sqrt(3) / 2 * runs(:, 3) - points.YData(:).');
            % Settings closer than 2 % of the range share a circle.
            testCase.verifyLessThan(max(min(gap, [], 2)), 0.02);
            counts = str2double(string(get(control(app, 'RunCount'), 'String')));
            testCase.verifyEqual(sum(counts), height(app.Plan.PhysicalRuns));
            apart = hypot(points.XData(:) - points.XData(:).', points.YData(:) - points.YData(:).');
            testCase.verifyGreaterThan(min(apart(~eye(size(apart, 1)))), 0.005);
            testCase.verifyColumnsFit(control(app, 'RunSheet'));

            % The model calls all parts "mixture"; nobody named one so.
            testCase.verifyEqual(string(app.Axes.Power.YTickLabel(:)), ["One part"; "Blending of two parts"]);
            testCase.verifySubstring(app.Check, "For one part, an effect of 2 × scatter");
            testCase.verifyFalse(contains(app.Check, "mixture"));
            app.showFactors(["C" "A"]);
            testCase.verifyEmpty(control(app, 'Triangle'));
            testCase.verifyEqual(string(app.Axes.Runs.DataAspectRatioMode), "auto");
            testCase.verifyEqual(string(app.Axes.Runs.XLabel.String), "C");
            testCase.verifyFalse(app.CanUndo);
            % x_A <= 0.3 from the corner of A: a line at the height of the limit.
            app.setConstraint("A <= 0.3");
            app.showFactors(["A" "B" "C"]);
            edge = control(app, 'LimitLine');
            a = 1 - edge.XData - edge.YData / sqrt(3);
            testCase.verifyEqual(a, [0.3 0.3], AbsTol=1e-12);
            testCase.verifyEqual(app.Headers.Runs.Info, ...
                "Number = runs at that point · dark: low and high · red: your limit");
            testCase.verifyFalse(app.Headers.Runs.Shortened);
        end

        function limitIsDrawn(testCase)
            app = testCase.launch(exampleFactors(), Constraint="Temperature + 10*pH <= 140");
            edge = control(app, 'LimitLine');
            testCase.verifyEqual(edge.XData + 10 * edge.YData, [140 140], AbsTol=1e-9);
            app.showFactors(["pH" "Time"]);
            testCase.verifyEmpty(control(app, 'LimitLine'));
            runs = app.Plan.PhysicalRuns;
            testCase.verifyTrue(all(runs.Temperature + 10 * runs.pH <= 140 + 1e-6));
        end

        function stopKeepsThePreviousPlan(testCase)
            app = testCase.launch();
            before = stateOf(app);
            plan = app.Plan;
            seen = containers.Map({'busy', 'text'}, {0, ""});
            app.ProgressFcn = @(window, info) stopAtSecondStart(window, info, seen);
            app.searchPlan();
            testCase.verifySubstring(app.Status, "Search stopped");
            testCase.verifyEqual(seen('busy'), 1);
            testCase.verifyEqual(seen('text'), "Stop");
            testCase.verifyFalse(app.IsRunning);
            testCase.verifyTrue(isequaln(stateOf(app), before));
            testCase.verifyFalse(app.CanUndo);
            app.ProgressFcn = [];
            key(app, 'r');
            testCase.verifySubstring(app.Status, "Search finished: 10 starts");
            testCase.verifyEqual(app.Plan, plan);
        end

        function holdAndCompare(testCase)
            app = testCase.launch();
            first = app.result();
            key(app, 'h');
            testCase.verifyEqual(app.Held.Plan, first.Plan);
            testCase.verifySubstring(app.Check, "the same as with the held plan");
            app.setDesign(NumRuns=24);
            r = app.result();
            testCase.verifyEqual(r.Held.Precision, first.Precision);
            testCase.verifyEqual(r.Held.Power, first.Power);
            percent = round(100 * (1 - r.Precision.AverageError / first.Precision.AverageError));
            testCase.verifyGreaterThan(percent, 0);
            testCase.verifySubstring(app.Check, sprintf("Expected prediction error %d %% lower", percent));
            held = control(app, 'HeldCurve');
            testCase.verifyEqual(held.YData(:), first.Precision.StandardError);
            testCase.verifyNotEmpty(control(app, 'HeldPower'));
            testCase.verifyGreaterThan(min(control(app, 'HeldRuns').SizeData), ...
                max(control(app, 'Runs').SizeData));          % no ring lies under a circle
            testCase.verifySubstring(app.Check, sprintf( ...
                "An effect of 2 × scatter is found in about %d of 100 experiments or more.", ...
                round(100 * min(r.Power.Power))));
            app.removeFactor("Time");
            testCase.verifySubstring(app.Check, "The held plan has other factors");
            app.releasePlan();
            testCase.verifyEmpty(app.Held);
            testCase.verifyEmpty(control(app, 'HeldRuns'));

            % Only what is judged over the same region is compared.
            app = testCase.launch();
            app.holdPlan();
            app.setFactor("Time", Unit="h");
            testCase.verifySubstring(app.Check, "the same as with the held plan.");
            app.setDesign(Model="interactions");
            testCase.verifySubstring(app.Check, "than with the held plan, each for its own model.");
            app.setDesign(Model="");
            app.setFactor("Time", Bounds=[10 90]);
            testCase.verifySubstring(app.Check, "The held plan has other ranges or settings");
            testCase.verifyFalse(contains(app.Check, "Expected prediction error"));
            app.setFactor("Time", Bounds=[10 60]);
            app.setConstraint("Temperature + 10*pH <= 140");
            testCase.verifySubstring(app.Check, "The held plan has other limits");
            testCase.verifyFalse(contains(app.Check, "Expected prediction error"));
            testCase.verifySubstring(app.Headers.Runs.Info, "rings: held plan · red: your limit");
            testCase.verifyFalse(app.Headers.Runs.Shortened);
        end

        function runSheetRoundTrip(testCase)
            app = testCase.launch();
            app.setResponses("Yield", "%");
            app.showPage("results");
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, 'sheet.csv'));
            app.saveRunSheet(file);
            testCase.verifyTrue(isfile(file));
            testCase.verifyError(@() app.saveRunSheet(file), 'patworks:doe:FileExists');
            testCase.verifyError(@() app.saveRunSheet("sheet.xlsx"), 'patworks:app:File');
            filled = readtable(file, TextType="string");
            testCase.verifyEqual(filled.RunID, app.result().RunSheet.RunID);
            filled.Yield = (1:17).' / 8;
            measured = string(fullfile(folder, 'measured.csv'));
            writetable(filled(17:-1:1, :), measured);          % the order of the rows does not matter
            app.readResults(measured);
            results = app.Results;
            [~, at] = ismember(filled.RunID, results.RunID);
            testCase.verifyEqual(results.Yield(at), filled.Yield);
            testCase.verifySubstring(app.Status, "Read the results of 17 of 17 runs");
            app.undo();
            testCase.verifyEmpty(app.Results);
        end

        function resultsAreTyped(testCase)
            app = testCase.launch();
            app.setResponses("Yield", "%");
            app.showPage("results");
            order = app.result().RunSheet.RunID;
            field = control(app, 'EntryValue');
            field.Value = '78,4';                              % a decimal comma
            field.ValueChangedFcn(field, []);
            testCase.verifyEqual(string(control(app, 'EntryRun').Value), order(2));
            sheet = control(app, 'RunSheet');
            last = numel(sheet.ColumnName);
            testCase.verifyEqual(string(sheet.ColumnName{last}), "Yield (%)");
            testCase.verifyEqual(find(sheet.ColumnEditable), last);
            sheet.CellEditCallback(sheet, struct('Indices', [3 last], 'NewData', '80'));

            % The field stands on a run without a result, so that a typed value
            % replaces none; a measured run can still be picked.
            menu = control(app, 'EntryRun');
            testCase.verifyEqual(string(menu.Value), order(2));
            menu.Value = char(order(1));
            menu.ValueChangedFcn(menu, []);
            testCase.verifyEqual(string(field.Value), "78.4");
            app.showPage("results");
            testCase.verifyEqual(string(menu.Value), order(2));
            testCase.verifyEqual(string(field.Value), "");
            results = app.Results;
            testCase.verifyEqual(results.RunID, app.Plan.RunIDs);
            testCase.verifyEqual(results.Yield(results.RunID == order(1)), 78.4);
            testCase.verifyEqual(results.Yield(results.RunID == order(3)), 80);
            testCase.verifyEqual(nnz(~isnan(results.Yield)), 2);
            testCase.verifyEqual(string(control(app, 'ResultCount').Text), "2 of 17 runs have results");
            sheet.CellEditCallback(sheet, struct('Indices', [4 last], 'NewData', 'high'));
            testCase.verifySubstring(app.Status, """high"" is not a number");

            % The plan is fixed now; without the results it can change.
            testCase.verifyError(@() app.setDesign(NumRuns=20), 'patworks:app:HasResults');
            testCase.verifyError(@() app.addFactor("Load"), 'patworks:app:HasResults');
            app.setAssumed(EffectSize=3);
            testCase.verifyEqual(messageOf(@() app.analyse()), ...
                "2 of 17 runs have results; the model needs at least 10.");
            app.clearResults();
            testCase.verifyEmpty(app.Results);
            app.setDesign(NumRuns=20);
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 20);
            testCase.verifyError(@() app.setResponses("pH"), 'patworks:app:Response');
            testCase.verifyError(@() app.setResult("RUN-000099", "Yield", 1), 'patworks:app:RunID');
        end

        function entryFollowsTheResults(testCase)
            % A value taken back is typed again for the same run.
            app = testCase.launch();
            app.setResponses("Yield", "%");
            app.showPage("results");
            order = app.result().RunSheet.RunID;
            field = control(app, 'EntryValue');
            menu = control(app, 'EntryRun');
            field.Value = '784';
            field.ValueChangedFcn(field, []);
            testCase.verifyEqual(string(menu.Value), order(2));
            app.undo();
            testCase.verifyEqual(string(menu.Value), order(1));
            app.redo();
            testCase.verifyEqual(string(menu.Value), order(2));
            menu.Value = char(order(4));                       % runs 2 and 3 are left out for now
            menu.ValueChangedFcn(menu, []);
            field.Value = '80';
            field.ValueChangedFcn(field, []);
            testCase.verifyEqual(string(menu.Value), order(5));
            app.undo();
            testCase.verifyEqual(string(menu.Value), order(4));
            app.clearResults();
            testCase.verifyEqual(string(menu.Value), order(1));
        end

        function narrowWindowHidesNothing(testCase)
            % Every column has a width in pixels, so that none can vanish, and
            % the warnings have the height that they need at 1024 pixels.
            wide = testCase.launch(HardToChange="Temperature", Position=[20 20 1280 800]);
            narrow = testCase.launch(HardToChange="Temperature", Position=[20 20 1024 768]);
            testCase.verifyEqual(control(wide, 'Check').Parent.RowHeight, control(narrow, 'Check').Parent.RowHeight);
            for page = ["plan" "results"]
                wide.showPage(page);
                sheet = control(wide, 'RunSheet');
                testCase.verifyTrue(all(cellfun(@isnumeric, sheet.ColumnWidth)));
                testCase.verifyColumnsFit(sheet);
            end
            testCase.verifyGreaterThan(sum([sheet.ColumnWidth{:}]), ...
                wide.Figure.Position(3) - 480, 'The columns use the full width.');
        end

        function sheetTakesTheRoomForResults(testCase)
            app = testCase.launch();
            sheet = control(app, 'RunSheet').Parent;
            power = app.Axes.Power.Parent.Parent;
            testCase.verifyEqual(sheet.Layout.Column, 2);
            testCase.verifyEqual(string(power.Visible), "on");
            app.showPage("results");
            testCase.verifyEqual(sheet.Layout.Column, [1 2]);
            testCase.verifyEqual(string(power.Visible), "off");
            app.showPage("plan");
            testCase.verifyEqual(sheet.Layout.Column, 2);
            testCase.verifyEqual(string(power.Visible), "on");
        end

        function plotsStayWhileTheyShowTheSame(testCase)
            % Another page or a typed result draws no plot again and keeps the zoom.
            app = testCase.launch();
            points = control(app, 'Runs');
            bars = control(app, 'PowerBars');
            app.Axes.Runs.XLim = [50 70];
            app.showPage("results");
            app.setResult(app.Plan.RunIDs(1), "Result", 5);
            app.clearResults();
            app.showPage("plan");
            testCase.verifyTrue(isvalid(points) && isvalid(bars));
            testCase.verifyEqual(app.Axes.Runs.XLim, [50 70]);
            app.setAssumed(EffectSize=3);
            testCase.verifyTrue(isvalid(points));
            testCase.verifyFalse(isvalid(bars));
            app.setDesign(NumRuns=18);
            testCase.verifyFalse(isvalid(points));
            testCase.verifyEqual(numel(control(app, 'Runs')), 1);
        end

        function hintsUseYourFactors(testCase)
            app = testCase.launch();
            testCase.verifyEqual(string(control(app, 'Constraint').Placeholder), "Temperature + 10*pH <= 140");
            testCase.verifyEqual(string(control(app, 'FactorSettings').Placeholder), "optional: 40, 60, 80");
            list = control(app, 'FactorTable');               % the row of the fields is marked
            testCase.verifyEqual(markedRow(list), 1);
            key(app, 'downarrow');
            key(app, 'downarrow');
            testCase.verifyEqual(string(control(app, 'FactorSettings').Placeholder), "optional: 10, 35, 60");
            testCase.verifyEqual(height(list.StyleConfigurations), 1);
            testCase.verifyEqual(markedRow(list), 3);

            app = testCase.launch(mixtureFactors());
            testCase.verifyEqual(string(control(app, 'Constraint').Placeholder), "A + B <= …");
            testCase.verifyEqual(string(control(app, 'FactorSettings').Enable), "off");
        end

        function undoRestoreKeysHelp(testCase)
            app = testCase.launch();
            key(app, '2');
            testCase.verifyEqual(app.Page, "plan");
            key(app, 'rightarrow');
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 18);
            key(app, 'z', {'control'});
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 17);
            key(app, 'z', {'control', 'shift'});
            testCase.verifyEqual(height(app.Plan.PhysicalRuns), 18);
            shown = app.Shown;
            key(app, 't');
            testCase.verifyNotEqual(app.Shown, shown);
            key(app, 'h');
            key(app, '1');
            key(app, 'downarrow');
            testCase.verifyEqual(string(control(app, 'FactorName').Value), "pH");
            key(app, 'delete');
            testCase.verifyEqual(factorList(app), ["Temperature" "Time"]);
            key(app, 'f1');
            testCase.verifyTrue(app.HelpShown);
            key(app, 'escape');
            testCase.verifyFalse(app.HelpShown);

            r = app.result();
            testCase.verifyFalse(holdsFunction(r.Restore));
            again = testCase.launch(Restore=r.Restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyTrue(isequaln(rmfield(again.result(), 'Restore'), rmfield(r, 'Restore')));
            testCase.verifyEqual(again.generateCode(), app.generateCode());
            again.setGoal("screen");
            testCase.verifyTrue(again.IsDirty);
        end

        function constraintAcrossRestore(testCase)
            % Typed: rebuilt from its text.
            text = "Temperature + 10*pH <= 140";
            app = testCase.launch(exampleFactors(), Constraint=text);
            r = app.result();
            testCase.verifyFalse(holdsFunction(r.Restore));
            again = testCase.launch(exampleFactors(), Restore=r.Restore);
            testCase.verifyClass(again.Plan.Region.ConstraintFcn, 'function_handle');
            again.setDesign(NumRuns=18);
            runs = again.Plan.PhysicalRuns;
            testCase.verifyTrue(all(runs.Temperature + 10 * runs.pH <= 140 + 1e-6));

            % From a script, with the same plan again: made by the same code,
            % so that its constraint is another function with the same text.
            remake = @() patworks.doe.design(exampleFactors(), Family="i-optimal", Model="quadratic", ...
                NumRuns=16, ConstraintFcn=@(t) t.Temperature + 10 * t.pH <= 135);
            app = testCase.launch(remake());
            app.setDesign(NumRuns=17);
            r = app.result();
            testCase.verifyFalse(holdsFunction(r.Restore));
            again = testCase.launch(remake(), Restore=r.Restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(height(again.Plan.PhysicalRuns), 17);
            again.setDesign(NumRuns=18);
            runs = again.Plan.PhysicalRuns;
            testCase.verifyTrue(all(runs.Temperature + 10 * runs.pH <= 135 + 1e-6));

            % From a script, without the plan: shown, but no new plan.
            lost = testCase.launch(Restore=r.Restore);
            testCase.verifyEqual(lost.result().Precision, r.Precision);
            testCase.verifySubstring(string(control(lost, 'ConstraintNote').Text), ...
                "The limit was set in your script and is not saved.");
            testCase.verifyError(@() lost.setDesign(NumRuns=18), 'patworks:app:NoConstraint');
            lost.setConstraint(text);
            testCase.verifyEqual(height(lost.Plan.PhysicalRuns), 17);
        end

        function scriptLimitForOtherFactors(testCase)
            % The function of a script reads the factors by name.
            plan = patworks.doe.design(exampleFactors(), Family="i-optimal", Model="quadratic", NumRuns=17, ...
                ConstraintFcn=@(t) t.Temperature + 10 * t.pH <= 140);
            app = testCase.launch(plan);
            app.setFactor("pH", Name="Acidity");
            testCase.verifySubstring(app.Problem, "The limit set in your script does not work with these factors");
            testCase.verifySubstring(app.Problem, "or remove it.");
            testCase.verifyEmpty(app.Plan);
            button = control(app, 'RemoveLimit');
            testCase.verifyEqual(string(button.Parent.Visible), "on");
            app.showPage("plan");                             % the menus still draw
            app.showPage("factors");
            press(button);
            testCase.verifyEqual(app.Problem, "");
            testCase.verifyNotEmpty(app.Plan);
            testCase.verifyEqual(string(button.Parent.Visible), "off");

            app = testCase.launch(plan);
            app.removeFactor("pH");
            testCase.verifySubstring(app.Problem, "does not work with these factors");
            % Two settings of Temperature are too few for its square: no plan,
            % and the line between the plots says what to do.
            app.setConstraint("Temperature <= 70");
            testCase.verifyEmpty(app.Plan);
            testCase.verifySubstring(app.Check, "The limits leave only 2 settings of Temperature");
            testCase.verifySubstring(app.Check, "Set the range of Temperature to the allowed part instead");
            app.setConstraint("Temperature + Time <= 120");
            testCase.assertNotEmpty(app.Plan, app.Problem);
            runs = app.Plan.PhysicalRuns;
            testCase.verifyLessThanOrEqual(runs.Temperature + runs.Time, 120 + 1e-6);
        end

        function handsOverToResponseSurface(testCase)
            plan = patworks.doe.design(exampleFactors(), Family="i-optimal", Model="quadratic", NumRuns=17, ...
                CenterPoints=3, AvoidDuplicates=false);
            t = plan.CodedRuns{:, :};
            yield = 80 + 3 * t(:, 1) - 2 * t(:, 2).^2 + 0.3 * sin(7 * (1:17).');
            app = testCase.launch(plan, Results=table(plan.RunIDs, yield, VariableNames=["RunID" "Yield"]), ...
                ResponseUnits="%");
            app.showPage("results");
            button = control(app, 'Analyse');
            if isempty(meta.class.fromName('patworks.app.ResponseSurface'))
                testCase.verifyEqual(string(button.Text), "Analyze: not in this version");
                testCase.verifyError(@() app.analyse(), 'patworks:app:NotAvailable');
                return
            end
            testCase.verifyEqual(string(button.Text), "Analyze results");
            surface = app.analyse();
            testCase.addTeardown(@() closeApp(surface));
            testCase.verifyClass(surface, 'patworks.app.ResponseSurface');
            testCase.verifyEqual(string(surface.Figure.Visible), "off");
            testCase.verifySubstring(app.Status, "Results sent at");
            testCase.verifyEqual(surface.ResponseNames, "Yield");
            surface.showPage("confirm");                      % a page is made when it is first shown
            names = string(control(surface, 'ConfirmTable').ColumnName);
            testCase.verifyTrue(any(names == "Yield (%)"), strjoin(names, ", "));

            surface.showPage("goals");

            % The two scripts, one after the other, make what both windows show.
            made = runBothScripts(app.generateCode() + newline + surface.generateCode(), plan);
            r = surface.result();
            testCase.verifyTrue(isequaln(made.Plan, app.Plan));
            testCase.verifyTrue(isequaln(made.Results, app.Results));
            for name = ["Models" "Analysis" "Best" "Setting"]
                testCase.verifyTrue(isequaln(made.(name), r.(name)), name + " differs.");
            end
        end

        function pickReturnsThePlan(testCase)
            previous = patworks.app.internal.AppWindow.pickHook(@(app) app.commit());
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            factors = exampleFactors();
            r = patworks.app.Experiment.pick(factors, Visible="off");
            testCase.verifyEqual(height(r.Plan.PhysicalRuns), 17);
        end

        function headersAndLabelsFit(testCase)
            app = testCase.launch(exampleFactors(), HardToChange="Temperature", Position=[20 20 1024 768]);
            app.setDesign(NumBlocks=2, BlockEffects="random");
            app.setResponses(["Yield" "Total impurity"], ["%" "mg/L"]);
            app.holdPlan();
            app.setDesign(NumRuns=26);
            for tag = ["FactorTable" "RunSheet"]
                testCase.verifyColumnsFit(control(app, tag));
            end
            for name = ["Runs" "Precision" "Power"]
                testCase.verifyFalse(app.Headers.(name).Shortened, app.Headers.(name).Info);
            end
            % The page with the most rows fits a 698 px high window: 566 px
            % are left between the title and the buttons.
            app.showPage("plan");
            grid = control(app, 'Reason').Parent;
            heights = grid.RowHeight;
            count = numel(heights);                           % a row of height 0 takes its spacing too
            heights = [heights{cellfun(@isnumeric, heights)}];
            testCase.verifyLessThanOrEqual(sum(heights) + grid.RowSpacing * (count - 1), 566);
            testCase.verifyEqual(string(control(app, 'RatioNote').Visible), "on");
            testCase.verifySubstring(string(control(app, 'RatioNote').Text), "groups or blocks");
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Experiment(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end

        function verifyColumnsFit(testCase, list)
            % No header is cut, and no value of the run sheet.
            for k = 1:numel(list.ColumnName)
                if ~isnumeric(list.ColumnWidth{k})
                    continue                                  % this column takes the room left
                end
                texts = string(list.ColumnName{k});
                if list.Tag == "RunSheet"
                    texts = [texts; string(list.Data(:, k))]; %#ok<AGROW>
                end
                needed = max(arrayfun(@boldWidth, texts)) + 14.9;
                testCase.verifyGreaterThanOrEqual(list.ColumnWidth{k}, needed, list.ColumnName{k});
            end
        end

        function verifyPlan(testCase, app, family, model, runs)
            plan = app.Plan;
            testCase.assertNotEmpty(plan, app.Problem);
            testCase.verifyEqual(plan.Provenance.Family, family);
            testCase.verifyEqual(plan.Model, model);
            testCase.verifyEqual(height(plan.PhysicalRuns), runs);
        end

        function verifyCode(testCase, app, earlier)
            % The script makes what result() has, constraint functions as text.
            if nargin < 3
                earlier = [];
            end
            code = app.generateCode();
            made = runScript(code, earlier);
            r = rmfield(app.result(), {'Restore', 'Assumed'});
            for name = reshape(string(fieldnames(r)), 1, [])
                testCase.verifyTrue(isequaln(asText(made.(name)), asText(r.(name))), ...
                    name + " differs from what this code makes:" + newline + code);
            end
        end
    end
end

function factors = exampleFactors()
    factors = patworks.doe.FactorSchema(["Temperature" "pH" "Time"], ...
        Bounds=[40 80; 5 8; 10 60], Units=["degC" "" "min"]);
end

function [factors, runs] = eightRuns()
    % Three factors, and runs that nobody planned.
    factors = exampleFactors();
    runs = table([42; 48; 55; 61; 66; 70; 75; 79], [5.2; 7.7; 6.1; 5.5; 7.2; 6.6; 7.9; 5.9], ...
        [12; 50; 33; 58; 20; 41; 28; 15], VariableNames=["Temperature" "pH" "Time"]);
end

function factors = mixtureFactors()
    factors = patworks.doe.FactorSchema(["A" "B" "C"], Types=["mixture" "mixture" "mixture"], ...
        Bounds=[0.1 0.4; 0.2 0.5; 0.2 0.6]);
end

function factors = categoryFactors()
    factors = patworks.doe.FactorSchema(["Temperature" "Time" "Catalyst"], ...
        Types=["continuous" "continuous" "categorical"], Bounds=[40 80; 10 60; NaN NaN], ...
        Levels={[], [], ["Pd ""black""" "Pt" "Ni"]});
end

function text = reasonOf(app)
    % The sentence under the goals; only the page in front is drawn.
    app.showPage("plan");
    text = string(control(app, 'Reason').Text);
end

function state = stateOf(app)
    state = app.restorePoint().State;
end

function names = factorList(app)
    names = [stateOf(app).Factors.Name];
end

function message = messageOf(action)
    message = "";
    try
        action();
    catch problem
        message = string(problem.message);
    end
end

function tf = holdsFunction(value)
    % Any function handle inside a struct, cell or table.
    tf = isa(value, 'function_handle');
    if isstruct(value)
        for k = 1:numel(value)
            tf = tf || any(cellfun(@holdsFunction, struct2cell(value(k))));
        end
    elseif iscell(value)
        tf = any(cellfun(@holdsFunction, value(:)));
    elseif istable(value)
        tf = any(varfun(@holdsFunction, value, OutputFormat="uniform"));
    end
end

function value = asText(value)
    % Function handles inside structs as their text.
    if isa(value, 'function_handle')
        value = string(func2str(value));
    elseif isstruct(value) && isscalar(value)
        for name = reshape(string(fieldnames(value)), 1, [])
            value.(name) = asText(value.(name));
        end
    end
end

function stopAtSecondStart(app, info, seen)
    if info.Start == 2 && seen('busy') == 0
        try
            app.setDesign(NumRuns=20);
        catch problem
            if problem.identifier == "patworks:app:Busy"
                seen('busy') = 1;
            end
        end
        seen('text') = string(control(app, 'Search').Text);
        key(app, 'escape');
    end
end

function out = runScript(code, earlier)
    % Run generated code in its own workspace; what it makes in the shape of result().
    [factors, suggestion, plan, runSheet, precision, power] = deal([]);
    [heldPlan, heldPrecision, heldPower] = deal([]);
    results = table();
    responseUnits = "";
    eval(code);
    held = [];
    if ~isempty(heldPlan)
        held = struct('Plan', heldPlan, 'Precision', heldPrecision, 'Power', {heldPower});
    end
    out = struct('Factors', factors, 'Plan', plan, 'RunSheet', runSheet, 'Suggestion', suggestion, ...
        'Precision', precision, 'Power', power, 'Held', held, 'Results', results, ...
        'ResponseUnits', responseUnits);
end

function out = runBothScripts(code, plan)
    % Run the code of both windows on the plan that was given.
    [models, analysis, best, setting] = deal([]);
    results = table();
    state = warning('off', 'patworks:doe:ZeroVarianceComponent');
    restore = onCleanup(@() warning(state)); %#ok<NASGU>
    eval(code);
    out = struct('Plan', plan, 'Results', results, 'Models', {models}, 'Analysis', {analysis}, ...
        'Best', best, 'Setting', setting);
end

function row = markedRow(list)
    % The row with a style of its own.
    row = list.StyleConfigurations.TargetIndex;
    if iscell(row)
        row = [row{:}];
    end
end

function width = boldWidth(text)
    % Width in pixels of TEXT in 12 px Helvetica Bold (Arial and Liberation
    % Sans have the same metrics), from its published character widths.
    letters = '#BCDFGHLRTUYabcdeghiklmnoprstuy ()%/AEN-.0123456789';
    units = [556 722 722 722 611 778 722 611 722 611 722 667 556 611 556 611 556 611 611 278 556 278 889 611 611 611 ...
        389 556 333 611 556 278 333 333 889 278 722 667 722 333 278 repmat(556, 1, 10)];
    [known, at] = ismember(char(text), letters);
    assert(all(known), "Add the character widths of " + text);
    width = 12 * sum(units(at)) / 1000;
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end

function target = control(app, tag)
    target = findall(app.Figure, 'Tag', char(tag));
end

function press(button)
    button.ButtonPushedFcn(button, []);
end

function key(app, name, modifiers)
    if nargin < 3
        modifiers = {};
    end
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end
