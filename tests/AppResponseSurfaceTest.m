classdef AppResponseSurfaceTest < matlab.unittest.TestCase
    %AppResponseSurfaceTest - The response surface window fits, maps, optimises and confirms
    %   The window is driven through its methods, its controls' callbacks
    %   and its key handler with a hidden window. Its numbers are compared
    %   with an independent reference (fixtures/doe_windows_reference.json)
    %   and with the public functions of patworks.doe, and result() with what
    %   generateCode() makes in an empty workspace.

    properties
        Reference
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.Reference = jsondecode(fileread(fullfile(root, 'tests', 'fixtures', ...
                'doe_windows_reference.json')));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function exampleMatchesIndependentReference(testCase)
            app = testCase.launch();
            expected = testCase.Reference.Example;
            r = app.result();
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Response surface");
            testCase.verifyEqual(r.ResponseNames, ["Yield" "Impurity"]);
            for k = 1:2
                terms = r.Analysis{k}.Coefficients;
                [~, order] = ismember(string(expected.TermNames), terms.Term);
                testCase.verifyEqual(terms.Estimate(order), expected.Coefficients(:, k), RelTol=1e-8, AbsTol=1e-10);
                testCase.verifyEqual(terms.StandardError(order), expected.StandardError(:, k), RelTol=1e-8);
                statistics = r.Analysis{k}.Statistics;
                testCase.verifyEqual(statistics.R2, expected.R2(k), RelTol=1e-8);
                testCase.verifyEqual(statistics.PredictedR2, expected.PredictedR2(k), RelTol=1e-8);
                testCase.verifyEqual(statistics.LackOfFitP, expected.LackOfFitP(k), RelTol=1e-8);
            end
            % Yield as high as possible with both limits: 1e-3 of its range.
            testCase.verifyEqual(r.Best.Predicted, [89.3299 1.3], AbsTol=0.025);
            testCase.verifyTrue(r.Best.AllLimitsMet);
            testCase.verifyEqual(r.Setting, r.Best.Setting);
            testCase.verifyEqual(r.Region.RegionShare, testCase.Reference.Goals.RegionShare, AbsTol=0.01);
            testCase.verifyEqual(r.Region.SliceShare, testCase.Reference.Goals.SliceShare, AbsTol=1e-8);
            testCase.verifySubstring(app.Headers.Map.Info, "At Time 35 min");
            testCase.verifySubstring(app.Headers.Map.Info, "Met in 22 % of this map");
            testCase.verifySubstring(app.Headers.Map.Info, ...
                sprintf('%.0f %% of all allowed settings', 100*r.Region.RegionShare));
        end

        function opensWithoutGoals(testCase)
            example = patworks.app.internal.exampleExperiment();
            app = testCase.launch(example.Plan, example.Results);
            r = app.result();
            testCase.verifyEqual(r.Goals.Goal, ["none"; "none"]);
            testCase.verifyEmpty(r.Best);
            testCase.verifyEmpty(shown(app, 'LimitContour'), 'No coral line without a limit.');
            testCase.verifySubstring(app.Headers.Map.Info, "Give a goal or a limit to see where it is met.");
            testCase.verifySubstring(string(control(app, 'BestNote').Text), "Set a goal for at least one response");
            testCase.verifyEqual(string(control(app, 'ShowBest').Enable), "off");
            testCase.verifyEqual(string(control(app, 'KeepInside').Enable), "off");
            testCase.verifyEqual(r.Setting.Temperature, 60);
            testCase.verifyError(@() app.showBest(), 'patworks:app:NotAvailable');
            code = app.generateCode();
            testCase.verifyFalse(contains(code, "findBestSetting"));
            testCase.verifyEqual(runScript(code, plan=example.Plan, results=example.Results), decisions(r));

            % A typed limit makes the goal "limit"; a decimal comma is a point.
            testCase.change(app, 'LimitLow', '85,5');
            testCase.verifyEqual(app.Goals.Goal, ["limit"; "none"]);
            testCase.verifyEqual(app.Goals.Low(1), 85.5);
            testCase.verifyNotEmpty(app.result().Best);
            testCase.verifyNumElements(shown(app, 'LimitContour'), 1);
            testCase.change(app, 'LimitLow', 'high');
            testCase.verifyTrue(startsWith(app.Status, "Not applied"), app.Status);
            testCase.verifyEqual(string(control(app, 'LimitLow').Value), "85.5");
            testCase.change(app, 'LimitLow', '');
            testCase.verifyEqual(app.Goals.Goal, ["none"; "none"]);
            testCase.change(app, 'Goal', 'maximize');
            testCase.verifyEqual(app.Goals.Goal, ["maximize"; "none"]);
            testCase.verifyEqual(app.result().Best.Predicted(1), ...
                testCase.Reference.Best.BestAlone(1), AbsTol=0.025);
        end

        function exampleCodeRunsAlone(testCase)
            app = testCase.launch();
            code = app.generateCode();
            testCase.verifyFalse(contains(code, "internal"));
            first = strfind(code, "results");
            testCase.verifyEqual(first(1), strfind(code, "results = table("), 'Made before it is used.');
            testCase.verifyEqual(runScript(code), decisions(app.result()));
        end

        function chanceIsMaskedAndJoint(testCase)
            example = patworks.app.internal.exampleExperiment();
            app = testCase.launch(example.Plan, example.Results, Limits=example.Limits, ...
                ConstraintFcn=@(runs) runs.Temperature + 5*runs.pH <= 104.9);
            app.colorBy("chance");
            r = app.result();
            testCase.verifyTrue(r.Chance.Joint);
            runs = example.Plan.PhysicalRuns;
            joint = patworks.doe.fitResponseSurface(example.Plan.Schema, runs, ...
                example.Results{:, ["Yield" "Impurity"]}, Model="quadratic");
            direct = patworks.doe.designSpaceMC(joint, example.Limits, PlotFactors=["Temperature" "pH"], ...
                FixedValues=struct('Time', 35), NumSimulations=2000, ResponseNames=["Yield" "Impurity"], Seed=2300);
            testCase.verifyEqual(r.Chance.JointProbability, direct.JointProbability);
            surface = control(app, 'MapSurface');
            allowed = surface.XData + 5*surface.YData <= 104.9;
            testCase.verifyEqual(isnan(surface.ZData), ~allowed, 'Settings that cannot be run have no colour.');
            testCase.verifySubstring(app.Headers.Map.Info, "Scatter of the responses taken together");
            testCase.verifyEqual(runScript(app.generateCode(), plan=example.Plan, results=example.Results), ...
                decisions(r));

            app.setTerm("Yield", "Temperature:pH", false);
            testCase.verifyFalse(app.result().Chance.Joint);
            testCase.verifySubstring(app.Headers.Map.Info, "independent of the others");
            testCase.verifyEqual(runScript(app.generateCode(), plan=example.Plan, results=example.Results), ...
                decisions(app.result()));
            % Without a limit there is no chance: the map shows a response again.
            app.setGoal("Yield", Goal="none");
            app.setGoal("Impurity", Goal="none");
            testCase.verifyEqual(app.ColorBy, "Yield");
            testCase.verifyEmpty(app.result().Chance);
            testCase.verifyError(@() app.colorBy("chance"), 'patworks:app:NotAvailable');
        end

        function goalsAndMap(testCase)
            app = testCase.launch();
            r = app.result();
            lines = shown(app, 'LimitContour');
            testCase.assertNumElements(lines, 2);
            testCase.verifyEqual(sort([lines.UserData]), [1.3 85]);
            for k = 1:2
                % The model at the drawn points gives the limit.
                response = 1 + (lines(k).UserData == 1.3);
                known = ~isnan(lines(k).XData);
                testCase.assertTrue(any(known));
                settings = table(lines(k).XData(known).', lines(k).YData(known).', ...
                    repmat(35, nnz(known), 1), VariableNames=["Temperature" "pH" "Time"]);
                testCase.verifyEqual(r.Models{response}.predict(settings), ...
                    repmat(lines(k).UserData, nnz(known), 1), AbsTol=0.01);
            end
            names = string(lines(1).Parent.Legend.String);
            testCase.verifyTrue(all(ismember(["Yield at least 85 %" "Impurity at most 1.3 %"], names)));

            app.clickMap(60.4, 6.52);
            testCase.verifyEqual(app.Proposal.Time, 35);
            testCase.verifyEqual(app.Proposal.Temperature, 60.4, AbsTol=0.51);
            testCase.verifyNumElements(shown(app, 'MapProposal'), 1);
            proposal = app.Proposal;
            press(control(app, 'UseSetting'));
            testCase.verifyEqual(app.Setting, proposal);
            testCase.verifyEmpty(app.Proposal);
            testCase.verifyEmpty(shown(app, 'MapProposal'));
            testCase.verifyEqual(string(control(app, 'BestTitle').Text), "Your setting");
            press(control(app, 'ShowBest'));
            testCase.verifyEqual(app.Setting, r.Best.Setting);
            testCase.verifyEqual(app.Slice.Time, r.Best.Setting.Time);
            app.clickMap(200, 6);
            testCase.verifySubstring(app.Status, "outside the region");

            % Another factor on the map, and one factor only.
            app.setMap(["Time" "pH"]);
            testCase.verifyEqual(string(fieldnames(app.Slice)), "Temperature");
            testCase.change(app, 'MapAcross', 'pH');   % the two change places
            testCase.verifyEqual(app.MapFactors, ["pH" "Time"]);
            testCase.verifyError(@() app.setMap(["pH" "pH"]), 'patworks:doe:GoalFactors');
        end

        function keepTheRangeInside(testCase)
            app = testCase.launch();
            note = control(app, 'BestNote');
            button = control(app, 'KeepInside');
            testCase.verifySubstring(string(note.Text), "The range of Impurity crosses its limit");
            testCase.verifyEqual(string(button.Text), "Keep the range inside");
            press(button);
            r = app.result();
            testCase.verifyEqual(app.Require, "interval");
            testCase.verifyEqual(r.Best.Predicted(1), 87.767, AbsTol=0.05);
            testCase.verifyLessThanOrEqual(r.SettingPrediction.Upper(2), 1.3 + 1e-9);
            testCase.verifyFalse(contains(string(note.Text), "crosses"), string(note.Text));
            testCase.verifyEqual(string(button.Text), "Keep only the prediction inside");
            press(button);
            testCase.verifyEqual(app.Require, "prediction");
        end

        function resultIsIdenticalToTheGeneratedCode(testCase)
            example = patworks.app.internal.exampleExperiment();
            results = example.Results;
            results.Impurity(4) = NaN;
            app = testCase.launch(example.Plan, results, Goals=["maximize" "limit"], Limits=example.Limits, ...
                Importance=[2 1]);
            check = @(message) testCase.verifyEqual( ...
                runScript(app.generateCode(), plan=example.Plan, results=results), decisions(app.result()), message);
            check('A missing value.');
            testCase.verifyEqual(size(app.result().Models{2}.Residuals, 1), 16);
            app.setTerm("Impurity", "pH^2", false);
            check('A term left out.');
            app.setRequire("interval");
            check('The range inside.');
            app.setSlice("Time", 47.3);
            app.useSetting(struct('Temperature', 61.5, 'pH', 6.4, 'Time', 41));
            check('An own setting.');
            app.startConfirmation(2);
            app.setConfirmation([88.2 1.21; 88.9 NaN]);
            app.showBest();
            check('A confirmation at a setting that is not in force any more.');
            app.setGoal("Yield", Target=87.5);
            check('A target.');

            % A schema, the runs and a matrix; the rows of the sheet unsorted.
            plan = example.Plan;
            schema = plan.Schema;
            runs = plan.PhysicalRuns(:, ["Time" "Temperature" "pH"]);
            y = results{:, 2:3};
            other = testCase.launch(schema, runs, y, ResponseNames=["Yield" "Dry matter"], Goals="maximize");
            testCase.verifyEqual(runScript(other.generateCode(), factors=schema, runs=runs, y=y), ...
                decisions(other.result()));
            shuffled = testCase.launch(plan, flipud(results));
            testCase.verifyEqual(shuffled.result().Models, testCase.launch(plan, results).result().Models);
            testCase.verifySubstring(shuffled.generateCode(), "patworks.doe.joinResults(plan, results");
            testCase.verifyEqual(runScript(shuffled.generateCode(), plan=plan, results=flipud(results)), ...
                decisions(shuffled.result()));
        end

        function termHierarchy(testCase)
            example = patworks.app.internal.exampleExperiment();
            app = testCase.launch(example.Plan, example.Results);
            problem = [];
            try
                app.setTerm("Yield", "Temperature", false);
            catch problem
            end
            testCase.assertNotEmpty(problem);
            testCase.verifyEqual(string(problem.identifier), "patworks:app:TermHierarchy");
            testCase.verifyEqual(string(problem.message), "Leave out Temperature:pH first.");
            testCase.verifyError(@() app.setTerm("Yield", "Intercept", false), 'patworks:app:NotAvailable');
            testCase.verifyError(@() app.setTerm("Yield", "Pressure", false), 'patworks:app:OptionValue');

            app.setTerm("Yield", "Temperature:pH", false);
            schema = example.Plan.Schema;
            runs = example.Plan.PhysicalRuns;
            [~, info] = patworks.doe.modelMatrix(schema, runs, Model="quadratic");
            terms = info.Terms(info.TermNames ~= "Temperature:pH", :);
            testCase.assertSize(terms, [9 3]);
            direct = patworks.doe.fitResponseSurface(schema, runs, example.Results.Yield, Terms=terms);
            testCase.verifyEqual(app.result().Models{1}, direct);

            % The boxes of the table do the same; a refused one is drawn back.
            app.showPage("model");
            boxes = control(app, 'Coefficients');
            row = find(strcmp(boxes.Data(:, 1), 'Temperature:pH'));
            testCase.verifyFalse(boxes.Data{row, 2});
            testCase.verifySubstring(notes(app), ...
                "Terms were chosen after seeing the data");
            boxes.CellEditCallback(boxes, struct('Indices', [row 2], 'NewData', true));
            testCase.verifyTrue(boxes.Data{row, 2});
            testCase.verifyEqual(string(control(app, 'Model').Value), "quadratic");
            pH = find(strcmp(boxes.Data(:, 1), 'pH'));
            boxes.CellEditCallback(boxes, struct('Indices', [pH 2], 'NewData', false));
            testCase.verifySubstring(app.Status, "Leave out Temperature:pH first.");
            testCase.verifyTrue(boxes.Data{pH, 2});
            testCase.change(app, 'Model', 'linear');
            testCase.verifyEqual(nnz([boxes.Data{:, 2}]), 4);
        end

        function saturated(testCase)
            coded = [-1 -1; 1 -1; -1 1; 1 1; 0 0; 1 0];
            [schema, runs] = twoFactors(coded);
            y = [52.1; 61.4; 57.9; 60.2; 66.3; 67.0];
            app = testCase.launch(schema, runs, y, Model="quadratic", ResponseNames="Yield", ...
                Goals="maximize", Limits=[60 Inf]);
            testCase.verifySubstring(app.Headers.Effects.Info, "No runs are left to judge the scatter");
            testCase.verifyEqual(string(control(app, 'KeepInside').Enable), "off");
            testCase.verifyError(@() app.setRequire("interval"), 'patworks:app:NotAvailable');
            testCase.verifyError(@() app.colorBy("chance"), 'patworks:app:NotAvailable');
            testCase.verifyTrue(any(strcmp(control(app, 'BestTable').Data(:, 3), 'no range')));
            app.showPage("model");
            testCase.verifyEqual(string(control(app, 'ResidualPlotPrompt').String), ...
                "The model passes through every run");
            testCase.verifySubstring(notes(app), "no ranges, no p-values");
            app.setConfirmation([61; 62]);
            app.showPage("confirm");
            testCase.verifySubstring(string(control(app, 'Verdict').Text), "no range to compare with");
            % Without the option a model with a run to spare is taken.
            smaller = testCase.launch(schema, runs, y);
            testCase.verifyEqual(smaller.result().Models{1}.DFE, 2);
        end

        function noRepeatsAndEqualValues(testCase)
            [a, b] = ndgrid(-1:1);
            [schema, runs] = twoFactors([a(:) b(:)]);
            y = [60 + 3*a(:) - 2*b(:) - 4*a(:).^2 + 0.2*sin(3*(1:9).'), repmat(7, 9, 1)];
            app = testCase.launch(schema, runs, y, ResponseNames=["Yield" "Colour"], Goals=["maximize" "none"]);
            app.showPage("model");
            anova = control(app, 'Anova');
            row = strcmp(anova.Data(:, 1), 'Lack of fit');
            testCase.verifyEqual(anova.Data{row, 5}, 'no check');
            app.selectResponse("Colour");
            testCase.verifyEqual(string(control(app, 'ResidualPlotPrompt').String), "All values are equal");
            app.showPage("goals");
            testCase.verifyEqual(string(control(app, 'EffectsPrompt').Visible), "on");
            testCase.verifyEqual(string(control(app, 'FitPlotPrompt').Visible), "on");
            app.selectResponse(1);
            testCase.verifyEqual(string(control(app, 'EffectsPrompt').Visible), "off");
            testCase.verifyEqual(string(control(app, 'FitPlotPrompt').Visible), "off");
        end

        function splitPlot(testCase)
            [schema, runs, y, plots] = groupedRuns();
            app = testCase.launch(schema, runs, y, WholePlots=plots, Model="interactions", ...
                ResponseNames="Strength", Goals="maximize", Limits=[9 Inf]);
            direct = patworks.doe.fitResponseSurface(schema, runs, y, Model="interactions", WholePlots=plots);
            r = app.result();
            testCase.verifyEqual(r.Models{1}, direct);
            testCase.verifyTrue(app.Grouped);
            testCase.verifySubstring(app.Views.Fit.InfoString, "Scatter between groups");
            testCase.verifySubstring(string(control(app, 'BestTitle').Text), "for a run in a new group");
            testCase.verifyError(@() app.colorBy("chance"), 'patworks:app:NotAvailable');
            testCase.verifyEqual(runScript(app.generateCode(), factors=schema, runs=runs, y=y), decisions(r));
            app.showPage("model");
            testCase.verifyEqual(string(control(app, 'Grouped').Visible), "on");
            testCase.verifySubstring(string(control(app, 'Anova').Data{1, 2}), ", ");
            testCase.change(app, 'Grouped', false);
            testCase.verifyFalse(app.Grouped);
            testCase.verifySubstring(notes(app), "Ranges assume independent runs");
            testCase.verifyEqual(runScript(app.generateCode(), factors=schema, runs=runs, y=y), ...
                decisions(app.result()));
        end

        function category(testCase)
            schema = patworks.doe.FactorSchema(["Temperature" "Catalyst"], Types=["continuous" "categorical"], ...
                Bounds=[20 80; NaN NaN], Levels={[], ["A" "B" "C"]});
            temperature = repmat([20; 50; 80], 3, 1);
            catalyst = repelem(["A"; "B"; "C"], 3, 1);
            runs = table(temperature, catalyst, VariableNames=["Temperature" "Catalyst"]);
            y = 50 + 0.2*temperature + 4*(catalyst == "B") - 3*(catalyst == "C") + 0.3*sin(2*(1:9).');
            app = testCase.launch(schema, runs, y, Model="linear", Goals="maximize");
            testCase.verifyEqual(app.MapFactors, "Temperature");
            testCase.verifyEqual(app.Setting.Catalyst, "B");
            testCase.change(app, 'Slice:Catalyst', 'C');
            testCase.verifyEqual(app.Slice.Catalyst, "C");
            testCase.verifyError(@() app.setSlice("Catalyst", "D"), 'patworks:app:OptionValue');
            testCase.verifySubstring(app.Headers.Effects.Info, "Catalyst compared with A");
            testCase.verifyEqual(runScript(app.generateCode(), factors=schema, runs=runs, y=y), ...
                decisions(app.result()));

            % Only categories: a dot for each label, no map to compute.
            schema = patworks.doe.FactorSchema(["Catalyst" "Solvent"], Types=["categorical" "categorical"], ...
                Levels={["A" "B" "C"], ["W" "E"]});
            runs = table(repmat(["A"; "B"; "C"], 4, 1), repelem(["W"; "E"; "W"; "E"], 3, 1), ...
                VariableNames=["Catalyst" "Solvent"]);
            y = [5; 7; 6; 6.2; 8.1; 7.3; 5.2; 7.1; 5.8; 6.1; 8.3; 7.1];
            dots = testCase.launch(schema, runs, y, Model="linear", Goals="maximize");
            testCase.verifyEmpty(dots.result().Region);
            testCase.verifyEqual(control(dots, 'MapMean').XData, 1:3);
            testCase.verifyEqual(dots.Setting.Catalyst, "B");
            testCase.verifyEqual(runScript(dots.generateCode(), factors=schema, runs=runs, y=y), ...
                decisions(dots.result()));
            dots.setMap("Solvent");
            testCase.verifyEqual(control(dots, 'MapMean').XData, 1:2);
        end

        function mixtureTriangle(testCase)
            [schema, runs, y] = threeSolvents();
            app = testCase.launch(schema, runs, y, ResponseNames="Solubility", Goals="maximize");
            testCase.verifyEqual(app.MapFactors, schema.Names);
            testCase.verifyEmpty(fieldnames(app.Slice));
            corners = shown(app, 'TriangleCorner');
            testCase.verifyEqual(sort(string({corners.String})), sort(schema.Names));
            app.clickMap(0.5, sqrt(3)/6);
            testCase.assertNotEmpty(app.Proposal);
            parts = app.Proposal{1, :};
            testCase.verifyEqual(sum(parts), 1, AbsTol=1e-12);
            testCase.verifyEqual(parts, [1 1 1]/3, AbsTol=0.011);
            app.useSetting();
            testCase.verifyEqual(app.Setting{1, :}, parts);
            app.clickMap(0.05, 0.8);
            testCase.verifySubstring(app.Status, "outside the region");
            testCase.verifyEqual(runScript(app.generateCode(), factors=schema, runs=runs, y=y), ...
                decisions(app.result()));
            testCase.verifyError(@() app.setTerm(1, "Water:Ethanol", false), 'patworks:app:NotAvailable');
            testCase.verifyError(@() app.setModel(1, "interactions"), 'patworks:app:NotAvailable');
            app.showPage("model");
            terms = string(control(app, 'Coefficients').Data(:, 1));
            testCase.verifyTrue(all(ismember(schema.Names, terms)));

            % Two parts across and up: the third takes the remainder.
            app.showPage("goals");
            app.setMap(["Water" "Ethanol"]);
            testCase.verifyEmpty(fieldnames(app.Slice));
            app.clickMap(0.25, 0.35);
            testCase.verifyEqual(app.Proposal.Acetone, 0.4, AbsTol=1e-12);
            app.clickMap(0.8, 0.8);
            testCase.verifySubstring(app.Status, "cannot add up to 1");
        end

        function oneFactorLine(testCase)
            schema = patworks.doe.FactorSchema("Time", Bounds=[10 60], Units="min");
            runs = table([10; 22.5; 35; 47.5; 60; 35; 35], VariableNames="Time");
            y = [61.2; 72.9; 78.8; 80.1; 75.7; 79.3; 78.5];
            app = testCase.launch(schema, runs, y, ResponseNames="Yield", ResponseUnits="%", ...
                Goals="maximize", Limits=[70 Inf]);
            curve = control(app, 'MapMean');
            region = app.result().Region;
            testCase.verifyEqual(curve.XData, region.X.');
            testCase.verifyEqual(curve.YData, region.Predicted.');
            testCase.verifyNumElements(control(app, 'MapRuns').XData, 7);
            limit = shown(app, 'LimitContour');
            testCase.assertNumElements(limit, 1);
            testCase.verifyEqual(limit.YData, [70 70]);
            limits = app.Axes.Map.YLim;
            testCase.verifyLessThan(limits(1), min(region.Lower));
            testCase.verifyGreaterThan(limits(2), max(region.Upper));
            app.clickMap(40.2, 0);
            testCase.verifyEqual(app.Proposal.Time, 40.2, AbsTol=0.51);
            testCase.verifyEqual(runScript(app.generateCode(), factors=schema, runs=runs, y=y), ...
                decisions(app.result()));
        end

        function noSettingMeetsTheLimits(testCase)
            app = testCase.launch();
            app.setGoal("Impurity", Limits=[-Inf 0.5]);
            r = app.result();
            testCase.verifyFalse(r.Best.AllLimitsMet);
            testCase.verifyEqual(r.Best.Predicted, testCase.Reference.Impossible.Both.Predicted.', AbsTol=0.05);
            note = control(app, 'BestNote');
            testCase.verifyTrue(startsWith(string(note.Text), "No setting meets every limit. Closest: "), ...
                string(note.Text));
            testCase.verifyEqual(note.FontColor, patworks.app.internal.AppTheme.Error);
            testCase.verifySubstring(app.Headers.Map.Info, "0 % of all allowed settings");
            testCase.verifyError(@() app.setGoal("Impurity", Limits=[2 1]), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setGoal("Colour", Goal="maximize"), 'patworks:app:Response');
        end

        function confirmation(testCase)
            app = testCase.launch();
            app.useSetting(struct('Temperature', 60, 'pH', 6.5, 'Time', 40));
            app.startConfirmation();
            testCase.verifyEqual(app.Page, "confirm");
            testCase.verifyEmpty(app.result().Confirmation);
            testCase.verifyEqual(string(control(app, 'ConfirmPrompt').Visible), "on");
            sheet = control(app, 'ConfirmTable');
            testCase.verifySize(sheet.Data, [3 3]);
            sheet.CellEditCallback(sheet, struct('Indices', [1 2], 'NewData', '88,1'));
            testCase.verifyEqual(app.result().Confirmation.NumRuns, [1; 0]);
            app.setConfirmation([88.1 1.25; 89.2 1.18; 88.7 1.22]);
            found = app.result().Confirmation;
            expected = testCase.Reference.Confirm;
            testCase.verifyEqual(found.Predicted, expected.Predicted, RelTol=1e-8);
            testCase.verifyEqual((found.Upper - found.Lower)/2, expected.HalfWidth(2, :).', RelTol=1e-6);
            verdict = control(app, 'Verdict');
            testCase.verifyEqual(string(verdict.Text), "Confirmed: every mean lies inside its range.");
            testCase.verifyNumElements(shown(app, 'ConfirmEnd'), 4);
            dots = control(app, 'ConfirmRuns');
            testCase.verifyEqual(dots.XData(1), (88.1 - found.Predicted(1))/expected.HalfWidth(2, 1), AbsTol=1e-6);

            % A file with the results, a decimal comma and the other order.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, 'confirmation.csv'));
            app.saveConfirmationSheet(file);
            testCase.verifyError(@() app.saveConfirmationSheet(file), 'patworks:app:FileExists');
            app.setConfirmation(NaN(3, 2));
            testCase.verifyEmpty(app.result().Confirmation);
            app.readConfirmation(file);
            testCase.verifyEqual(app.result().Confirmation, found);

            app.setConfirmation([88.1 1.45; 89.2 1.38; 88.7 1.49]);
            testCase.verifyTrue(startsWith(string(verdict.Text), "Impurity lies outside its range"), ...
                string(verdict.Text));
            testCase.verifyEqual(verdict.FontColor, patworks.app.internal.AppTheme.Error);
            testCase.verifyEqual(control(app, 'ConfirmOutside').YData, 2);
            testCase.verifyError(@() app.setConfirmation([1 2 3]), 'patworks:app:ResponseValues');
            press(control(app, 'SaveSheet'));
            testCase.verifySubstring(app.Status, "saveConfirmationSheet(app, file)");
        end

        function sliceIsFast(testCase)
            app = testCase.launch();
            before = app.Counters;
            colors = control(app, 'MapSurface').CData;
            slider = control(app, 'Slider:Time');
            slider.ValueChangingFcn(slider, struct('Value', 50));
            during = app.Counters;
            testCase.verifyEqual(during.Regions, before.Regions + 1);
            for name = ["Fits" "Shares" "Searches" "Chances"]
                testCase.verifyEqual(during.(name), before.(name), name);
            end
            testCase.verifyNotEqual(control(app, 'MapSurface').CData, colors);
            testCase.verifyEqual(control(app, 'Slice:Time').Value, 50);
            testCase.verifyEqual(app.Slice.Time, 35, 'Nothing is decided before the slider is let go.');
            testCase.verifySubstring(app.Headers.Map.Info, "At Time 50 min");
            testCase.verifySubstring(app.Headers.Map.Info, ...
                sprintf('%.0f %% of all allowed settings', 100*app.result().Region.RegionShare));
            testCase.change(app, 'Slider:Time', 50);
            testCase.verifyEqual(app.Slice.Time, 50);
            testCase.verifyEqual(app.Counters.Shares, before.Shares);
            app.undo();
            testCase.verifyEqual(app.Slice.Time, 35);
        end

        function undoRestoreKeysHelp(testCase)
            example = patworks.app.internal.exampleExperiment();
            app = testCase.launch(example.Plan, example.Results, Goals=example.Goals, Limits=example.Limits, ...
                ConstraintFcn=@(runs) runs.Temperature <= 78);
            start = decisions(app.result());
            app.setGoal("Yield", Limits=[80 Inf], Importance=3);
            app.setTerm("Impurity", "pH:Time", false);
            app.undo();
            key(app, 'z', {'control'});
            testCase.verifyEqual(decisions(app.result()), start);
            app.redo();
            testCase.verifyEqual(app.Goals.Low(1), 80);
            testCase.verifyEqual(app.Goals.Importance(1), 3);

            key(app, 'downarrow');
            testCase.verifyEqual(app.Response, 2);
            testCase.verifyEqual(app.ColorBy, "Impurity");
            key(app, '2');
            testCase.verifyEqual(app.Page, "model");
            app.setResidualView("normal");
            testCase.verifyEqual(string(shown(app, 'NormalLine').Visible), "on");
            app.highlightRun(4);
            testCase.verifyEqual(app.Views.Order.Highlighted, 4);
            key(app, '1');
            app.setSlice("Time", 42);
            key(app, 'b');
            testCase.verifyEqual(app.Slice.Time, app.Setting.Time);
            app.clickMap(60, 6);
            key(app, 'escape');
            testCase.verifyEmpty(app.Proposal);
            testCase.verifyEmpty(app.Views.Fit.Highlighted);
            app.showPage("confirm");
            app.showHelp(true);
            testCase.verifyNotEmpty(findall(app.Figure, 'Tag', 'HelpPanel'));
            app.showHelp(false);

            r = app.result();
            testCase.verifyFalse(holdsFunction(r.Restore), 'A saved window must open in another session.');
            again = testCase.launch(example.Plan, example.Results, Restore=r.Restore, ...
                ConstraintFcn=@(runs) runs.Temperature <= 78);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(decisions(again.result()), decisions(r));
            testCase.verifyEqual(again.Page, "confirm");
            testCase.verifyEqual(again.Response, 2);
            testCase.verifyEqual(again.ResidualView, "normal");
            testCase.verifyEqual(again.Counters.Searches, 0, 'The search is not repeated.');
            testCase.verifyEqual(again.Counters.Shares, 0);
        end

        function headersFit(testCase)
            % Every fixed column holds its bold header (12 px or less), and no
            % line above a plot is cut on any page.
            app = testCase.launch();
            for tag = ["BestTable" "Coefficients" "Anova"]
                shownTable = control(app, tag);
                for k = find(cellfun(@isnumeric, shownTable.ColumnWidth))
                    header = string(shownTable.ColumnName{k});
                    testCase.verifyGreaterThanOrEqual(shownTable.ColumnWidth{k}, boldWidth(header) + 14, ...
                        tag + ": " + header);
                end
            end
            headers = {app.Headers.Map, app.Headers.Effects, app.Headers.Confirm, app.Views.Fit.Header, ...
                app.Views.Residuals.Header, app.Views.Order.Header};
            app.setConfirmation([88.1 1.25; 89.2 1.18]);
            for page = ["goals" "model" "confirm"]
                app.showPage(page);
                for k = 1:numel(headers)
                    testCase.verifyFalse(headers{k}.Shortened, headers{k}.Info);
                end
            end
            app.showPage("goals");
            app.colorBy("chance");
            testCase.verifyFalse(app.Headers.Map.Shortened, app.Headers.Map.Info);
            app.setTerm("Yield", "pH^2", false);
            testCase.verifyFalse(app.Headers.Map.Shortened, app.Headers.Map.Info);
        end

        function invalidInputsHaveIdentifiers(testCase)
            example = patworks.app.internal.exampleExperiment();
            plan = example.Plan;
            results = example.Results;
            opened = @(varargin) patworks.app.ResponseSurface(varargin{:}, Visible="off");
            testCase.verifyError(@() opened([], results), 'patworks:app:DataType');
            testCase.verifyError(@() opened(plan), 'patworks:app:NoResults');
            testCase.verifyError(@() opened(plan, results{1:5, 2:3}), 'patworks:app:Rows');
            testCase.verifyError(@() opened(struct('A', 1), results), 'patworks:app:DataType');
            testCase.verifyError(@() opened(plan, NaN(17, 1)), 'patworks:app:NoResults');
            testCase.verifyError(@() opened(plan, results, Goals=["maximize" "limit" "none"]), ...
                'patworks:app:OptionValue');
            testCase.verifyError(@() opened(plan, results, Goals="higher"), 'patworks:app:OptionValue');
            testCase.verifyError(@() opened(plan, results, Limits=[90 80; 1 2]), 'patworks:app:OptionValue');
            testCase.verifyError(@() opened(plan, results, WholePlots=1:3), 'patworks:app:OptionValue');
            testCase.verifyError(@() opened(plan, results, ResponseUnits="%"), 'patworks:app:OptionValue');

            % A response with too few results is left out and named.
            results.Impurity(3:17) = NaN;
            app = testCase.launch(plan, results);
            testCase.verifyEqual(app.ResponseNames, "Yield");
            testCase.verifySubstring(string(control(app, 'Summary').Text), "Impurity is left out: 2 of 17 runs");
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.ResponseSurface(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end

        function change(testCase, app, tag, value)
            target = control(app, tag);
            testCase.assertNumElements(target, 1, "No control tagged " + tag);
            target.Value = value;
            target.ValueChangedFcn(target, []);
        end
    end
end

function [schema, runs] = twoFactors(coded)
    schema = patworks.doe.FactorSchema(["Temperature" "pH"], Bounds=[20 80; 4 8], Units=["degC" ""]);
    runs = table(50 + 30*coded(:, 1), 6 + 2*coded(:, 2), VariableNames=["Temperature" "pH"]);
end

function [schema, runs, y, plots] = groupedRuns()
    % Eight whole plots of four runs, A between plots and B within them.
    plots = repelem((1:8).', 4, 1);
    a = repmat([1; -1], 4, 1);
    a = a(plots);
    b = repmat([-1; 1; -1; 1], 8, 1);
    shift = [0.9; -0.8; -1.1; 0.7; 0.4; 0.3; -0.6; 0.2];
    schema = patworks.doe.FactorSchema(["A" "B"], Bounds=[-1 1; -1 1]);
    runs = table(a, b, VariableNames=["A" "B"]);
    y = 10 + a + 2*b + 0.5*a.*b + shift(plots) + 0.8*sin(2.7*(1:32).');
end

function [schema, runs, y] = threeSolvents()
    schema = patworks.doe.FactorSchema(["Water" "Ethanol" "Acetone"], ...
        Types=["mixture" "mixture" "mixture"], Bounds=[0 1; 0 1; 0 1]);
    parts = [eye(3); 0.5 0.5 0; 0.5 0 0.5; 0 0.5 0.5; ones(2, 3)/3; 0.5 0.25 0.25; 0.25 0.5 0.25; 0.25 0.25 0.5];
    runs = array2table(parts, VariableNames=["Water" "Ethanol" "Acetone"]);
    y = parts*[2; 12; 9] + 14*parts(:, 1).*parts(:, 2) + 6*parts(:, 2).*parts(:, 3) + 0.3*sin(2.3*(1:11).');
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end

function target = control(app, tag)
    target = findall(app.Figure, 'Tag', tag);
end

function target = shown(app, tag)
    target = findall(app.Figure, 'Tag', tag, 'Visible', 'on');
end

function text = notes(app)
    text = strjoin(reshape(string(control(app, 'Notes').Value), 1, []), " ");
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

function tf = holdsFunction(value)
    % Is there a function handle anywhere in the structs and cells of VALUE?
    tf = isa(value, 'function_handle');
    if iscell(value)
        for k = 1:numel(value)
            tf = tf || holdsFunction(value{k});
        end
    elseif isstruct(value)
        for k = 1:numel(value)
            tf = tf || holdsFunction(struct2cell(value(k)));
        end
    end
end

function out = runScript(code, inputs)
    % Run generated code on the named inputs; return what it makes in the shape of result().
    arguments
        code
        inputs.plan = []
        inputs.results = []
        inputs.factors = []
        inputs.runs = []
        inputs.y = []
    end
    plan = inputs.plan; %#ok<NASGU>
    results = inputs.results; %#ok<NASGU>
    factors = inputs.factors; %#ok<NASGU>
    runs = inputs.runs; %#ok<NASGU>
    y = inputs.y; %#ok<NASGU>
    [models, analysis, best, region, chance, setting, predicted, lower, upper, confirmation] = deal([]);
    state = warning('off', 'patworks:doe:ZeroVarianceComponent');
    restore = onCleanup(@() warning(state)); %#ok<NASGU>
    eval(code);
    out = struct('Models', {models}, 'Analysis', {analysis}, 'Best', best, 'Region', region, ...
        'Chance', chance, 'Setting', setting, 'SettingPrediction', ...
        struct('Predicted', predicted, 'Lower', lower, 'Upper', upper), 'Confirmation', confirmation);
end

function value = decisions(r)
    % The fields of result() that the script makes.
    value = rmfield(r, {'Restore', 'Goals', 'ResponseNames'});
end

function width = boldWidth(text)
    % Width in pixels of TEXT in 12 px Helvetica Bold, from its published
    % character widths.
    letters = 'DEFIKLMNRSVaegilmnpqrstuw ';
    units = [722 667 611 278 722 611 833 722 722 667 667 556 556 611 278 278 889 611 611 611 389 556 333 611 778 278];
    [known, at] = ismember(char(text), letters);
    assert(all(known), "Add the character widths of " + text);
    width = 12*sum(units(at))/1000;
end
