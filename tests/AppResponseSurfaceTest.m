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
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Response surface");
            testCase.verifyEqual(app.Slice.Time, app.Setting.Time, 'The map opens through the best setting.');
            testCase.verifyEqual(string(control(app, 'ShowBest').Enable), "off", 'It is shown already.');
            app.setSlice("Time", 35);
            testCase.verifyEqual(string(control(app, 'ShowBest').Enable), "on");
            expected = testCase.Reference.Example;
            r = app.result();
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
            testCase.verifySubstring(app.Headers.Map.Info, " · at Time 35 min");
            testCase.verifySubstring(app.Headers.Map.Info, "In full colour: 22 % of this map");
            testCase.verifySubstring(app.Headers.Map.Info, ...
                sprintf('%.0f %% of all allowed settings', 100*r.Region.RegionShare));
        end

        function layoutTitlesReserveTheRoomAbovePlots(testCase)
            % A title of the axes itself was sometimes measured before the
            % window had its size: empty room above the plot.
            app = testCase.launch();
            for name = string(fieldnames(app.Axes)).'
                ax = app.Axes.(name);
                testCase.verifyEmpty(char(ax.Title.String), name);
                testCase.verifyEmpty(char(ax.Subtitle.String), name);
                testCase.verifyNotEmpty(char(ax.Parent.Title.String), name);
            end
        end

        function opensWithoutGoals(testCase)
            example = patworks.app.internal.exampleExperiment();
            app = testCase.launch(example.Plan, example.Results);
            r = app.result();
            testCase.verifyEqual(r.Goals.Goal, ["none"; "none"]);
            testCase.verifyEmpty(r.Best);
            testCase.verifyEmpty(shown(app, 'LimitContour'), 'No coral line without a limit.');
            testCase.verifySubstring(app.Headers.Map.Info, "Set a goal or limit to see its area");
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
            testCase.verifyEqual(app.Slice.Time, app.Setting.Time, 'The map follows to the best setting.');
            testCase.change(app, 'LimitLow', 'high');
            testCase.verifyTrue(startsWith(app.Status, "Not applied"), app.Status);
            testCase.verifyEqual(string(control(app, 'LimitLow').Value), "85.5");
            testCase.change(app, 'LimitLow', '');
            testCase.verifyEqual(app.Goals.Goal, ["none"; "none"]);
            testCase.verifyEqual(app.Slice.Time, app.Setting.Time, 'And back to the middle.');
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
            app.setSlice("Time", 35);
            app.colorBy("chance");
            r = app.result();
            testCase.verifyTrue(r.Chance.Joint);
            runs = example.Plan.PhysicalRuns;
            joint = patworks.doe.fitResponseSurface(example.Plan.Schema, runs, ...
                example.Results{:, ["Yield" "Impurity"]}, Model="quadratic");
            direct = patworks.doe.designSpaceMC(joint, example.Limits, PlotFactors=["Temperature" "pH"], ...
                FixedValues=struct('Time', 35), NumSimulations=2000, ResponseNames=["Yield" "Impurity"], Seed=2300);
            testCase.verifyEqual(r.Chance.JointProbability, direct.JointProbability);
            testCase.verifyEqual(control(app, 'MapColorbar').Ticks, 0:10:100);
            surface = control(app, 'MapSurface');
            allowed = surface.XData + 5*surface.YData <= 104.9;
            testCase.verifyEqual(isnan(surface.ZData), ~allowed, 'Settings that cannot be run have no colour.');
            testCase.verifySubstring(app.Headers.Map.Info, "Responses vary together as in runs");
            testCase.verifyEqual(runScript(app.generateCode(), plan=example.Plan, results=example.Results), ...
                decisions(r));

            app.setTerm("Yield", "Temperature:pH", false);
            testCase.verifyFalse(app.result().Chance.Joint);
            testCase.verifySubstring(app.Headers.Map.Info, "Assumes independent scatter");
            testCase.verifyEqual(runScript(app.generateCode(), plan=example.Plan, results=example.Results), ...
                decisions(app.result()));
            % Without a limit there is no chance: the map shows a response again.
            app.setGoal("Yield", Goal="none");
            app.setGoal("Impurity", Goal="none");
            testCase.verifyEqual(app.ColorBy, "Yield");
            testCase.verifyEmpty(app.result().Chance);
            % Round ticks set by the window: automatic ones came after the
            % layout had made room for shorter numbers, which cut the label.
            testCase.verifyEqual(control(app, 'MapColorbar').Ticks, ...
                patworks.app.internal.niceTicks(app.Axes.Map.CLim), AbsTol=1e-12);
            testCase.verifyError(@() app.colorBy("chance"), 'patworks:app:NotAvailable');
        end

        function goalsAndMap(testCase)
            app = testCase.launch();
            app.setSlice("Time", 35);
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
            testCase.verifyTrue(any(startsWith(names, "Best: at Time ")), 'The ring says where its setting lies.');
            ring = control(app, 'MapSetting');
            testCase.verifyEqual(ring.LineWidth, 1);
            testCase.verifyEqual(control(app, 'MapSettingRim').XData, ring.XData);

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
            testCase.verifyEqual(ring.LineWidth, 2.2);
            app.clickMap(200, 6);
            testCase.verifySubstring(app.Status, "outside the region");

            % A drag pans and proposes nothing; a double-click resets, and
            % drops what its first click proposed.
            before = app.Figure.WindowButtonUpFcn;
            app.simulateMapGesture("normal", [60.4 6.52], [64 6.9]);
            testCase.verifyEmpty(app.Proposal);
            app.simulateMapGesture("normal", [60.4 6.52]);
            testCase.verifyEqual(app.Proposal.Temperature, 60.4, AbsTol=0.51);
            testCase.verifyEqual(app.Figure.WindowButtonUpFcn, before);
            app.simulateMapGesture("open", [60.4 6.52]);
            testCase.verifyEmpty(app.Proposal);
            testCase.verifyEmpty(shown(app, 'MapProposal'));

            % The clicked point belongs to its slice, also after undo.
            app.setSlice("Time", 50);
            app.clickMap(60, 6.5);
            testCase.verifyNotEmpty(app.Proposal);
            app.undo();
            testCase.verifyEmpty(app.Proposal);
            testCase.verifyEmpty(shown(app, 'MapProposal'));
            app.clickMap(60, 6.5);
            app.setSlice("Time", app.Slice.Time);
            testCase.verifyEmpty(app.Proposal, 'Also by an edit that changes nothing.');

            % Another factor on the map, and one factor only.
            testCase.verifyEqual(app.Axes.Map.Legend.NumColumns, 2);
            app.setMap(["Time" "pH"]);
            testCase.verifyEqual(app.Axes.Map.Legend.NumColumns, 1, 'Best: at Temperature 56.6 degC is long.');
            verifyMeasured(testCase, app.Axes.Map.Legend, "Best: at Temperature");
            testCase.verifyEqual(string(fieldnames(app.Slice)), "Temperature");
            testCase.change(app, 'MapAcross', 'pH');   % the two change places
            testCase.verifyEqual(app.MapFactors, ["pH" "Time"]);
            testCase.change(app, 'MapUp', '(none)');
            testCase.verifyEqual(app.MapFactors, "pH");
            testCase.verifyEqual(string(control(app, 'MapUp').Value), "(none)");
            testCase.change(app, 'MapUp', 'Temperature');
            testCase.verifyEqual(app.MapFactors, ["pH" "Temperature"]);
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
            testCase.verifySubstring(string(note.Text), "of the way from 85 to " + ...
                sprintf('%.4g', r.Best.BestAlone(1)) + ", the highest value the model predicts anywhere.");
            testCase.verifyEqual(string(button.Text), "Keep only the prediction inside");
            testCase.verifyEqual(app.Headers.Map.Title, "Where the range of a new run stays inside");
            testCase.verifySubstring(app.Headers.Map.Info, "In full colour: ");
            testCase.verifyEqual(app.Slice.Time, app.Setting.Time, 'The map follows to the new best setting.');
            entries = string(app.Axes.Map.Legend.String);
            testCase.verifyTrue(any(startsWith(entries, "Impurity range ≤ 1.3")), strjoin(entries, " | "));
            % The lines bound the full colour: there the range ends at the limit.
            lines = shown(app, 'LimitContour');
            edge = lines([lines.UserData] == 1.3);
            testCase.assertNumElements(edge, 1);
            known = ~isnan(edge.XData);
            testCase.assertTrue(any(known));
            settings = table(edge.XData(known).', edge.YData(known).', ...
                repmat(app.Slice.Time, nnz(known), 1), VariableNames=["Temperature" "pH" "Time"]);
            [~, ~, upper] = r.Models{2}.predict(settings, Interval="prediction");
            testCase.verifyEqual(upper, repmat(1.3, nnz(known), 1), AbsTol=0.01);
            % An own setting inside the limits whose range is not.
            app.useSetting(struct('Temperature', 60, 'pH', 6.5, 'Time', 40));
            testCase.verifyTrue(startsWith(string(note.Text), ...
                "At your setting the range of a new run crosses a limit: Impurity by up to "), string(note.Text));
            testCase.verifyEqual(note.FontColor, patworks.app.internal.AppTheme.Warning);
            app.showBest();
            press(button);
            testCase.verifyEqual(app.Require, "prediction");
            app.setGoal("Yield", Limits=[89 Inf]);
            testCase.verifySubstring(string(note.Text), "The ranges of Yield and Impurity cross their limits: ");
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

            % A constraint that holds values: the script writes them out.
            allowed = patworks.doe.linearConstraint(example.Plan.Schema, "Temperature + 10*pH <= 120");
            limited = testCase.launch(example.Plan, results, Goals=["maximize" "limit"], Limits=example.Limits, ...
                ConstraintFcn=allowed);
            code = limited.generateCode();
            testCase.verifySubstring(code, "allowed = allowedWith({'Temperature' 'pH'}, ");
            testCase.verifyEqual(runScript(code, plan=example.Plan, results=results), decisions(limited.result()));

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
            row = find(strcmp(boxes.Data(:, 1), 'Temperature×pH'));
            testCase.assertNumElements(row, 1);
            testCase.verifyFalse(boxes.Data{row, 2});
            testCase.verifySubstring(notes(app), ...
                "Terms were chosen after seeing the data");
            testCase.verifySubstring(notes(app), "open this window with WholePlots or Blocks.");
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
            testCase.verifySubstring(app.Headers.Effects.Info, "No runs left to judge the scatter");
            testCase.verifySubstring(app.Views.Fit.InfoString, "says nothing");
            note = control(app, 'BestNote');
            testCase.verifyTrue(startsWith(string(note.Text), "No runs are left to judge the scatter"), ...
                string(note.Text));
            testCase.verifyEqual(note.FontColor, patworks.app.internal.AppTheme.Warning);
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
            app.setGoal("Colour", Goal="minimize");
            testCase.verifySubstring(string(control(app, 'BestNote').Text), ...
                "Colour does not change inside its limits and is left out.");
            app.selectResponse(1);
            testCase.verifyEqual(string(control(app, 'EffectsPrompt').Visible), "off");
            testCase.verifyEqual(string(control(app, 'FitPlotPrompt').Visible), "off");
        end

        function exactFit(testCase)
            % Runs to spare and still no scatter: no ranges are claimed.
            [a, b] = ndgrid(-1:1);
            [schema, runs] = twoFactors([a(:) b(:)]);
            y = 60 + 3*a(:) - 2*b(:);
            app = testCase.launch(schema, runs, y, Model="quadratic", ResponseNames="Yield", ...
                Goals="maximize", Limits=[58 Inf]);
            testCase.verifySubstring(app.Headers.Effects.Info, "The model fits these runs exactly");
            testCase.verifyTrue(any(string(app.Axes.Effects.Legend.String) == "Estimate, no range"));
            app.showPage("model");
            testCase.verifySubstring(notes(app), "exactly: no scatter to judge, no ranges, no p-values");
            app.setConfirmation([61; 62]);
            app.showPage("confirm");
            testCase.verifySubstring(string(control(app, 'Verdict').Text), "there is no scatter to compare with");
            testCase.verifyEqual(string(control(app, 'ConfirmPrompt').Visible), "on");
        end

        function chanceNeedsRunsToSpare(testCase)
            % One run to spare cannot show how two responses vary together.
            [schema, runs] = twoFactors([-1 -1; 1 -1; -1 1; 1 1; 0 0; 1 0; 0 1]);
            y = [52.1 1.1; 61.4 1.5; 57.9 0.9; 60.2 1.3; 66.3 1.0; 67.0 1.2; 64.0 0.95];
            app = testCase.launch(schema, runs, y, Model="quadratic", ResponseNames=["Yield" "Impurity"], ...
                Goals=["maximize" "limit"], Limits=[60 Inf; -Inf 1.2]);
            testCase.verifyWarningFree(@() app.colorBy("chance"));
            r = app.result();
            testCase.verifyFalse(r.Chance.Joint);
            testCase.verifySubstring(app.Headers.Map.Info, "Assumes independent scatter");
            testCase.verifyEqual(runScript(app.generateCode(), factors=schema, runs=runs, y=y), decisions(r));
        end

        function plannedBlocks(testCase)
            factors = twoFactors([0 0]);
            day = [1 1 1 1 2 2 2 2 1 1 2 2 1 2].';
            blocks = "day " + day;
            plan = patworks.doe.design(factors, Replicates=3, CenterPoints=2, Model="interactions", ...
                Blocks=blocks, BlockEffects="fixed");
            a = plan.CodedRuns.Temperature;
            b = plan.CodedRuns.pH;
            strength = 60 + 3*a - 2*b + a.*b + 4*(day == 2) + 0.6*sin(2.3*(1:14).');
            impurity = 1.2 + 0.2*a + 0.05*cos(3*(1:14).');
            impurity(5) = NaN;
            results = table(plan.RunIDs, strength, impurity, VariableNames=["RunID" "Strength" "Impurity"]);
            app = testCase.launch(plan, results, Goals=["maximize" "limit"], Limits=[58 Inf; -Inf 1.3]);
            testCase.verifyTrue(app.Grouped);
            testCase.verifySubstring(string(control(app, 'BestTitle').Text), "for an average block");
            % The colours go from the lowest to the highest value of the map,
            % without the difference between the blocks.
            predicted = app.result().Region.Predicted(:, :, 1);
            testCase.verifyEqual(app.Axes.Map.CLim, [min(predicted, [], 'all'), max(predicted, [], 'all')], ...
                AbsTol=1e-9);
            app.colorBy("chance");
            r = app.result();
            testCase.verifyFalse(r.Chance.Joint, 'One response misses a run.');
            direct = patworks.doe.fitResponseSurface(factors, plan.PhysicalRuns, strength, ...
                Model="interactions", Blocks=blocks, BlockEffects="fixed");
            testCase.verifyEqual(r.Models{1}.Coefficients, direct.Coefficients, RelTol=1e-10);
            testCase.verifyEqual(runScript(app.generateCode(), plan=plan, results=results), decisions(r));
            app.showPage("model");
            testCase.verifySubstring(notes(app), ", counted across the blocks");
            app.setGrouped(false);
            testCase.verifyGreaterThan(app.result().Models{1}.ResidualVariance, r.Models{1}.ResidualVariance);
            testCase.verifyEqual(runScript(app.generateCode(), plan=plan, results=results), ...
                decisions(app.result()));
        end

        function plannedWholePlots(testCase)
            factors = twoFactors([0 0]);
            % Standard order changes Temperature with every run, so a whole plot
            % holds two runs that are two rows apart: 1 2 1 2 3 4 3 4 ...
            plots = reshape(1:8, 2, 4);
            plots = reshape(plots([1 2 1 2], :), [], 1);
            plan = patworks.doe.design(factors, Replicates=4, Model="interactions", ...
                HardToChange="Temperature", WholePlots=plots);
            shift = [0.9; -0.8; -1.1; 0.7; 0.4; 0.3; -0.6; 0.2];
            strength = 50 + 4*plan.CodedRuns.Temperature - 2*plan.CodedRuns.pH + shift(plots) + ...
                0.3*sin(2.7*(1:16).');
            strength(3) = NaN;
            results = table(plan.RunIDs, strength, VariableNames=["RunID" "Strength"]);
            app = testCase.launch(plan, results, Goals="maximize", Limits=[45 Inf]);
            testCase.verifyTrue(app.Grouped);
            r = app.result();
            testCase.verifyEqual(r.Models{1}.ErrorStructure.Type, "mixed");
            testCase.verifySubstring(string(control(app, 'BestTitle').Text), "for a run in a new group");
            testCase.verifyEqual(runScript(app.generateCode(), plan=plan, results=results), decisions(r));
            app.setGrouped(false);
            testCase.verifyEqual(app.result().Models{1}.ErrorStructure.Type, "independent");
            testCase.verifyEqual(runScript(app.generateCode(), plan=plan, results=results), ...
                decisions(app.result()));
        end

        function manyFactors(testCase)
            % From five factors the plots are drawn before the search.
            [a, b, c, d] = ndgrid([-1 1]);
            coded = [a(:) b(:) c(:) d(:)];
            coded = [coded, prod(coded(:, 1:3), 2), prod(coded(:, 2:4), 2)];
            labels = ["Old" "New"];
            schema = patworks.doe.FactorSchema(["Temperature" "pH" "Time" "Speed" "Dose" "Lot"], ...
                Types=[repmat("continuous", 1, 5), "categorical"], ...
                Bounds=[repmat([-1 1], 5, 1); NaN NaN], Levels={[], [], [], [], [], labels});
            runs = array2table(coded(:, 1:5), VariableNames=schema.Names(1:5));
            runs.Lot = labels(1 + (coded(:, 6) > 0)).';
            y = [60 + coded*[3; -2; 1.5; 1; -1; 2] + 0.5*sin(2.3*(1:16).'), ...
                1.2 + coded*[0.2; 0.1; 0; -0.1; 0; 0.05] + 0.03*cos(1.7*(1:16).')];
            app = testCase.launch(schema, runs, y, Model="linear", ResponseNames=["Yield" "Impurity"], ...
                Goals=["maximize" "limit"], Limits=[60 Inf; -Inf 1.3]);
            testCase.verifyEqual(app.Counters.Searches, 1);
            r = app.result();
            testCase.verifyEqual(app.Setting, r.Best.Setting);
            testCase.verifyTrue(startsWith(string(control(app, 'BestTitle').Text), "Best setting found"));
            testCase.verifyFalse(contains(string(control(app, 'BestNote').Text), "Searching"));
            testCase.verifyEqual(runScript(app.generateCode(), factors=schema, runs=runs, y=y), decisions(r));
            lines = strjoin(string(app.Headers.Map.InfoText.String), " ");
            testCase.verifySubstring(lines, "of this map");
            testCase.verifySubstring(lines, "of all allowed settings");
            app.setGoal("Impurity", Limits=[-Inf 1.2]);
            testCase.verifyEqual(app.Counters.Searches, 2);
            testCase.verifyLessThanOrEqual(app.result().Best.Predicted(2), 1.2 + 1e-3);
            testCase.verifyTrue(startsWith(string(control(app, 'BestTitle').Text), "Best setting found"));
            app.undo();
            testCase.verifyEqual(app.Counters.Searches, 2, 'A search that was made is kept.');
            testCase.verifyEqual(decisions(app.result()), decisions(r));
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
            testCase.verifySubstring(app.Headers.Effects.Info, "Low to high: double, not for squares");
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
            testCase.verifyEqual(string(dots.Axes.Effects.XLabel.String), "Difference");
            testCase.verifyEqual(dots.Setting.Catalyst, "B");
            testCase.verifyEqual(runScript(dots.generateCode(), factors=schema, runs=runs, y=y), ...
                decisions(dots.result()));
            dots.clickMap(3.2, 0);
            testCase.verifyEqual(dots.Proposal.Catalyst, "C");
            testCase.verifyEqual(shown(dots, 'MapProposal').XData, 3);
            dots.useSetting();
            testCase.verifyEqual(dots.Setting.Catalyst, "C");
            dots.clickMap(4, 0);
            testCase.verifySubstring(dots.Status, "Click near one of the labels");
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
            % The menus are named by the corners they set.
            words = @(tag) sort(string({findall(control(app, tag).Parent, 'Type', 'uilabel').Text}));
            testCase.verifyEqual(words('MapAcross'), ["Left" "Right"]);
            testCase.verifyEqual(words('MapThird'), "Top");
            % Lines of equal share; every end lies on a side of the triangle.
            lines = shown(app, 'MapShares');
            testCase.assertNumElements(lines, 1);
            third = lines.YData/(sqrt(3)/2);
            second = lines.XData - third/2;
            shares = [1 - second - third; second; third];
            shares = shares(:, ~isnan(lines.XData));
            testCase.assertSize(shares, [3 24]);
            testCase.verifyEqual(min(shares), zeros(1, 24), AbsTol=1e-12);
            testCase.verifyEqual(5*shares, round(5*shares), AbsTol=1e-12);
            testCase.verifyEqual(string(app.Axes.Map.XGrid), "off");
            testCase.verifyEqual(string(app.Axes.Effects.XLabel.String), "Prediction or bend");
            % A pair is drawn as its bend at half and half.
            blending = app.result().Analysis{1}.Blending;
            pair = blending.Estimate(blending.Term == "Water:Ethanol");
            dots = [control(app, 'EffectClear').XData, control(app, 'EffectUnclear').XData];
            testCase.verifyLessThan(min(abs(dots - pair/4)), 1e-12);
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
            testCase.verifyTrue(ismember("Water×Ethanol", terms));
            testCase.verifyTrue(all(ismember(schema.Names, terms)));

            % Two parts across and up: the third takes the remainder.
            app.showPage("goals");
            testCase.change(app, 'MapThird', '(none)');
            testCase.verifyEqual(app.MapFactors, ["Water" "Ethanol"]);
            testCase.change(app, 'MapThird', 'Water');
            testCase.verifySubstring(app.Status, "Water is on the map already");
            testCase.change(app, 'MapThird', 'Acetone');
            testCase.verifyEqual(app.MapFactors, schema.Names);
            app.setMap(["Water" "Ethanol"]);
            testCase.verifyEqual(words('MapAcross'), ["Across" "Up"]);
            testCase.verifyEmpty(fieldnames(app.Slice));
            app.clickMap(0.25, 0.35);
            testCase.verifyEqual(app.Proposal.Acetone, 0.4, AbsTol=1e-12);
            app.clickMap(0.8, 0.8);
            testCase.verifySubstring(app.Status, "cannot add up to 1");
        end

        function mixtureWithProcessFactor(testCase)
            % Next to the parts there are terms that are a change, not a bend.
            schema = patworks.doe.FactorSchema(["Water" "Ethanol" "Temperature"], ...
                Types=["mixture" "mixture" "continuous"], Bounds=[0 1; 0 1; 20 60], Units=["" "" "degC"]);
            water = repmat([1; 0.5; 0], 3, 1);
            temperature = repelem([20; 40; 60], 3, 1);
            runs = table(water, 1 - water, temperature, VariableNames=["Water" "Ethanol" "Temperature"]);
            y = 5*water + 9*(1 - water) + 0.04*(temperature - 40) + 0.1*sin(2.3*(1:9).');
            app = testCase.launch(schema, runs, y, Model="linear", ResponseNames="Solubility", Goals="maximize");
            testCase.verifyEqual(string(app.Axes.Effects.XLabel.String), "Prediction, bend or change");
            testCase.verifySubstring(app.Headers.Effects.Info, "Others: from centre to high");
            testCase.verifyFalse(app.Headers.Effects.Shortened, app.Headers.Effects.Info);
            testCase.verifyTrue(ismember("Temperature", string(app.Axes.Effects.YTickLabel)));
        end

        function oneFactorLine(testCase)
            schema = patworks.doe.FactorSchema("Time", Bounds=[10 60], Units="min");
            runs = table([10; 22.5; 35; 47.5; 60; 35; 35], VariableNames="Time");
            y = [61.2; 72.9; 78.8; 80.1; 75.7; 79.3; 78.5];
            app = testCase.launch(schema, runs, y, ResponseNames="Yield", ResponseUnits="%", ...
                Goals="maximize", Limits=[70 Inf]);
            testCase.verifySubstring(app.Headers.Map.Info, "Prediction inside: ", 'A curve has no colours.');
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
            testCase.verifyTrue(startsWith(string(note.Text), "No setting was found that meets every limit. Closest: "), ...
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
            testCase.verifyEqual(string(verdict.Text), "Confirmed: every mean lies inside its range. " + ...
                "This holds for this setting only.");
            testCase.verifySubstring(app.Headers.Confirm.Info, "Mean of 3 runs · each response");
            testCase.verifyNumElements(shown(app, 'ConfirmEnd'), 4);
            dots = control(app, 'ConfirmRuns');
            testCase.verifyEqual(dots.XData(1), (88.1 - found.Predicted(1))/expected.HalfWidth(2, 1), AbsTol=1e-6);
            % Above the bar and the mean, which hid a run on the same value.
            mean = control(app, 'ConfirmMean');
            testCase.verifyEqual(unique(dots.YData(~isnan(dots.YData))), ...
                unique(mean.YData(~isnan(mean.YData))) - 0.18, AbsTol=1e-12);

            % A file with the results, a decimal comma and the other order.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, 'confirmation.csv'));
            app.saveConfirmationSheet(file);
            testCase.verifyError(@() app.saveConfirmationSheet(file), 'patworks:app:FileExists');
            app.setConfirmation(NaN(3, 2));
            testCase.verifyEmpty(app.result().Confirmation);
            app.readConfirmation(file);
            testCase.verifyEqual(app.result().Confirmation, found);

            % As a spreadsheet can give it back: rows moved, semicolons and
            % decimal commas.
            lines = readlines(file);
            lines = replace(replace(lines(lines ~= ""), ",", ";"), ".", ",");
            lines = lines([1 4 2 3]);
            writelines(lines, file);
            app.setConfirmation(NaN(3, 2));
            app.readConfirmation(file);
            testCase.verifyEqual(app.result().Confirmation, found);
            testCase.verifyTrue(startsWith(string(verdict.Text), "Confirmed: "), string(verdict.Text));
            % Another setting in the sheet is said, and stays said.
            writelines(replace(lines, ";60;", ";62;"), file);
            app.readConfirmation(file);
            testCase.verifyTrue(startsWith(string(verdict.Text), "The sheet names another setting"), ...
                string(verdict.Text));
            sheet.CellEditCallback(sheet, struct('Indices', [1 2], 'NewData', '88.2'));
            testCase.verifyTrue(startsWith(string(verdict.Text), "The sheet names another setting"), ...
                string(verdict.Text));

            app.setConfirmation([88.1 1.45; 89.2 1.38; 88.7 1.49]);
            testCase.verifyTrue(startsWith(string(verdict.Text), "Impurity lies outside its range"), ...
                string(verdict.Text));
            testCase.verifyEqual(verdict.FontColor, patworks.app.internal.AppTheme.Error);
            testCase.verifySubstring(string(verdict.Text), "in about 10 of 100 confirmations");
            testCase.verifyEqual(control(app, 'ConfirmOutside').YData, 2);

            % Inside its range and still not good enough.
            app.setConfirmation([88.1 1.36; 89.2 1.34; 88.7 1.35]);
            testCase.verifyTrue(all(app.result().Confirmation.Inside));
            testCase.verifyTrue(startsWith(string(verdict.Text), "The new runs agree with the model: "), ...
                string(verdict.Text));
            testCase.verifySubstring(string(verdict.Text), "misses its limit (at most 1.3 %)");
            testCase.verifyFalse(contains(string(verdict.Text), "Confirmed"), string(verdict.Text));
            testCase.verifyEqual(verdict.FontColor, patworks.app.internal.AppTheme.Error);
            testCase.verifyError(@() app.setConfirmation([1 2 3]), 'patworks:app:ResponseValues');
            press(control(app, 'SaveSheet'));
            testCase.verifySubstring(app.Status, "saveConfirmationSheet(app, file)");
        end

        function confirmationRunsBecomeData(testCase)
            example = patworks.app.internal.exampleExperiment();
            plan = example.Plan;
            results = example.Results;
            app = testCase.launch(plan, results, ResponseUnits=["%" "%"], Limits=example.Limits);
            testCase.verifyEmpty(app.result().Plan, 'Nothing was added yet.');
            setting = struct('Temperature', 60, 'pH', 6.5, 'Time', 40);
            app.useSetting(setting);
            app.startConfirmation(4);
            button = control(app, 'AddConfirmation');
            testCase.verifyEqual(string(button.Enable), "off");
            testCase.verifySubstring(string(button.Tooltip), "Fill in the results");
            testCase.verifyError(@() app.addConfirmation(), 'patworks:app:NotAvailable');
            values = [88.1 1.25; 89.2 1.18; 88.7 1.22];
            app.setConfirmation([values(1:2, :); NaN NaN; values(3, :)]);
            testCase.verifyEqual(string(button.Enable), "on");
            before = decisions(app.result());
            verdict = string(control(app, 'Verdict').Text);
            press(button);

            r = app.result();
            testCase.verifySubstring(app.Status, "Added 3 confirmation runs: 20 runs");
            testCase.verifyTrue(startsWith(string(control(app, 'Summary').Text), "3 factors · 17 + 3 runs"));
            testCase.verifyEmpty(r.Confirmation, 'They cannot confirm a model made with them.');
            testCase.verifySubstring(string(control(app, 'Verdict').Text), "New runs are needed");
            testCase.verifyEqual(r.Plan.PhysicalRuns(1:17, :), plan.PhysicalRuns);
            testCase.verifyEqual(r.Plan.RunIDs(18:20), "RUN-0000" + (18:20).', 'The run without a result is left out.');
            testCase.verifyEqual(r.Plan.RunTypes(18:20), repmat("confirmation", 3, 1));
            testCase.verifyEqual(r.Plan.Blocks, [ones(17, 1); 2; 2; 2], 'Made on another day.');
            testCase.verifyEqual(r.Plan.History.Note, verdict);
            testCase.verifyEqual(r.Results{18:20, ["Yield" "Impurity"]}, values);
            runs = [plan.PhysicalRuns; struct2table(repmat(setting, 3, 1))];
            fit = @(varargin) patworks.doe.fitResponseSurface(plan.Schema, runs, ...
                [results.Yield; values(:, 1)], varargin{:}, Model="quadratic");
            testCase.verifyEqual(r.Models{1}, fit());

            % Every page shows the 20 runs, and the model says what it ignores.
            app.showPage("goals");
            testCase.verifyEqual(app.Views.Fit.NumPoints, 20);
            near = control(app, 'MapRuns');
            testCase.verifyEqual(nnz(near.XData == 60 & near.YData == 6.5), 3);
            app.showPage("model");
            testCase.verifyEqual(app.Views.Order.NumPoints, 20);
            testCase.verifySubstring(string(control(app, 'Statistics').Text), "20 of 20");
            testCase.verifyFalse(app.Grouped, 'Adding runs does not change how the models treat days.');
            testCase.verifySubstring(notes(app), "Added runs were made on another day");
            testCase.verifySubstring(notes(app), "Account for groups of runs");
            testCase.verifyFalse(contains(notes(app), "WholePlots or Blocks"), ...
                'The days are known: nothing to open the window with.');
            testCase.verifyEqual(string(control(app, 'Grouped').Visible), "on");
            [out, allPlan, allResults] = runScript(app.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(out, decisions(r));
            testCase.verifyEqual(allPlan, r.Plan);
            testCase.verifyEqual(allResults, r.Results);

            testCase.change(app, 'Grouped', true);
            grouped = app.result();
            direct = fit(Blocks=[ones(17, 1); 2; 2; 2]);
            testCase.verifyEqual(grouped.Models{1}.Coefficients, direct.Coefficients, RelTol=1e-12);
            testCase.verifyFalse(contains(notes(app), "another day"));
            testCase.verifyEqual(runScript(app.generateCode(), plan=plan, results=results), decisions(grouped));

            % Undo takes the runs back, and a mark on one of them with it.
            app.highlightRun(19);
            app.undo();
            app.undo();
            testCase.verifyEqual(decisions(app.result()), before);
            testCase.verifyEmpty(app.Views.Order.Highlighted);
            testCase.verifyTrue(startsWith(string(control(app, 'Summary').Text), "3 factors · 17 runs"));
            testCase.verifyError(@() app.highlightRun(18), 'patworks:app:PointIndex');
            fits = app.Counters.Fits;
            app.redo();
            testCase.verifyEqual(decisions(app.result()), decisions(r));
            testCase.verifyEqual(app.Counters.Fits, fits, 'What was fitted is kept.');

            % Saved and opened again; not with other data.
            saved = app.result().Restore;
            testCase.verifyFalse(holdsFunction(saved));
            open = @(y, varargin) testCase.launch(plan, y, varargin{:}, ResponseUnits=["%" "%"], ...
                Limits=example.Limits, Restore=saved);
            again = open(results);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(decisions(again.result()), decisions(r));
            testCase.verifyEqual(again.result().Plan, r.Plan);
            testCase.verifyEqual(again.Counters.Searches, 0);
            other = results;
            other.Yield(1) = 66;
            again = open(other);
            testCase.verifyEqual(again.Restored, "no");
            limited = open(results, ConstraintFcn=@(runs) runs.Temperature <= 78);
            testCase.verifyEqual(limited.Restored, "state", 'Another condition keeps the added runs.');
            testCase.verifyEqual(limited.result().Results, r.Results);
            % Nor does one that the added runs and the setting in force do not keep.
            limited = open(results, ConstraintFcn=@(runs) runs.Temperature <= 55);
            testCase.verifyEqual(limited.Restored, "state");
            testCase.verifyEqual(limited.result().Results, r.Results);
            testCase.verifyLessThanOrEqual(limited.Setting.Temperature, 55);
        end

        function addedRunsCountAtTheSettingUsed(testCase)
            % Days as text, the results in another order, and a filled sheet
            % that names another setting and a failed run.
            [factors, plan, results] = threeDays();
            app = testCase.launch(plan, flipud(results));
            testCase.assertTrue(app.Grouped);
            app.useSetting(struct('Temperature', 50, 'pH', 6));
            app.startConfirmation(3);
            app.setConfirmation([60.1 1.21; 60.4 1.18; 59.9 1.2]);
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, 'confirmation.csv'));
            app.saveConfirmationSheet(file);
            sheet = readtable(file, TextType="string");
            sheet.Temperature(2) = 54;
            sheet.State = ["" "" "failed"].';
            writetable(sheet, file);
            app.readConfirmation(file);
            testCase.verifySubstring(string(control(app, 'Verdict').Text), "compared at the planned one");
            app.addConfirmation();
            r = app.result();
            testCase.verifyEqual(r.Plan.PhysicalRuns.Temperature(15:17), [50; 50; 50]);
            testCase.verifyEqual(r.Plan.MadeRuns.Temperature(15:17), [50; 54; 50]);
            testCase.verifyEqual(r.Plan.RunStates(15:17), ["made"; "made"; "failed"]);
            testCase.verifyEqual(r.Results.Strength(15:17), [60.1; 60.4; NaN]);
            testCase.verifyEqual(r.Plan.Blocks(14:17), ["day 2"; "Round 2"; "Round 2"; "Round 2"]);
            use = [true(16, 1); false];
            direct = patworks.doe.fitResponseSurface(factors, r.Plan.MadeRuns(use, :), r.Results.Strength(use), ...
                Model="interactions", Blocks=r.Plan.Blocks(use), BlockEffects="fixed");
            testCase.verifyEqual(r.Models{1}.Coefficients, direct.Coefficients, RelTol=1e-10);
            [out, allPlan, allResults] = runScript(app.generateCode(), plan=plan, results=flipud(results));
            testCase.verifyEqual(out, decisions(r));
            testCase.verifyEqual(allPlan, r.Plan);
            testCase.verifyEqual(allResults, r.Results);

            % The same sheet again does not confirm the model made with it.
            app.readConfirmation(file);
            verdict = control(app, 'Verdict');
            testCase.verifySubstring(string(verdict.Text), "in the data already (RUN-000015 to RUN-000017)");
            testCase.verifyEqual(verdict.FontColor, patworks.app.internal.AppTheme.Error);

            % The extended plan and its results give the same models.
            again = testCase.launch(r.Plan, r.Results);
            testCase.verifyEqual(again.result().Models, r.Models);
            testCase.verifyEqual(runScript(again.generateCode(), plan=r.Plan, results=r.Results), ...
                decisions(again.result()));
            again.readConfirmation(file);
            testCase.verifySubstring(string(control(again, 'Verdict').Text), ...
                "in the data already (RUN-000015 to RUN-000017)", 'Also when the runs came with the plan.');

            % Just outside a bound: in the plan, not in these models. Far
            % outside it is refused, and nothing changes.
            app.undo();
            app.undo();
            sheet.Temperature(2) = 82;
            writetable(sheet, file);
            app.readConfirmation(file);
            app.addConfirmation(AnotherDay=false);
            r = app.result();
            testCase.verifyEqual(r.Plan.Blocks(15), string(plan.Blocks(plan.RunOrder(end))));
            testCase.verifyEqual(r.Results.Strength(16), 60.4);
            testCase.verifyEqual(size(r.Models{1}.Residuals, 1), 15);
            testCase.verifySubstring(string(control(app, 'Summary').Text), "RUN-000016 was made outside the range");
            testCase.verifyEqual(runScript(app.generateCode(), plan=plan, results=flipud(results)), decisions(r));
            app.undo();
            sheet.Temperature(2) = 100;
            writetable(sheet, file);
            app.readConfirmation(file);
            testCase.verifyError(@() app.addConfirmation(), 'patworks:doe:FactorBounds');
            testCase.verifyEmpty(app.result().Plan);
        end

        function runsAreAddedWithoutAPlan(testCase)
            % Two tables, blocks given to the window, and a condition.
            [a, b] = ndgrid(-1:1);
            [schema, runs] = twoFactors([a(:) b(:)]);
            runs = runs(:, ["pH" "Temperature"]);
            y = [60 + 3*a(:) - 2*b(:) - 4*a(:).^2 + 0.5*sin(3*(1:9).'), 1 + 0.2*a(:) + 0.05*cos(1:9).'];
            y(4, 2) = NaN;
            app = testCase.launch(schema, runs, y, ResponseNames=["Yield" "Dry matter"], Model="linear", ...
                Blocks=[5 7 9 7 9 5 9 5 7], ConstraintFcn=@(t) t.Temperature + 5*t.pH <= 112);
            app.useSetting(struct('Temperature', 50, 'pH', 6));
            app.setConfirmation([61 1.1; 62 NaN]);
            app.addConfirmation(AnotherDay=false);
            app.setConfirmation([60.5 1.05]);
            app.addConfirmation();
            r = app.result();
            testCase.verifyEqual(r.Plan.Blocks, [1 2 3 2 3 1 3 1 2 2 2 4].');
            testCase.verifyEqual(r.Plan.RoundNumber(10:12), [2; 2; 3]);
            testCase.verifyEqual(func2str(r.Plan.Region.ConstraintFcn), '@(t)t.Temperature+5*t.pH<=112');
            app.highlightRun(12);
            testCase.verifyTrue(startsWith(app.Status, "Run 12: "), app.Status);
            [out, ~, allResults] = runScript(app.generateCode(), factors=schema, runs=runs, y=y);
            testCase.verifyEqual(out, decisions(r));
            testCase.verifyEqual(allResults, r.Results);
        end

        function sessionsOfVersion130Open(testCase)
            % Its state has none of the fields of added and suggested runs.
            example = patworks.app.internal.exampleExperiment();
            app = testCase.launch(example.Plan, example.Results, Goals=example.Goals, Limits=example.Limits);
            r = app.result();
            old = r.Restore;
            old.State = rmfield(old.State, {'Rounds', 'Next', 'Worth'});
            old.Fields = rmfield(old.Fields, {'DataStamp', 'Answer'});
            testCase.assertEqual(string(fieldnames(old.State)), ["Models" "Grouped" "Goals" "Limits" "Targets" ...
                "Importance" "Require" "Axes" "Slice" "Setting" "Confirm"].', 'As in 1.3.0.');
            % Its keys of a search and of a region share, written out.
            testCase.verifyEqual(string(old.Fields.BestKeys), "quadratic|quadratic|false|maximize,limit|" + ...
                sprintf('%.17g,', [85 -Inf Inf 1.3]) + "2|" + sprintf('%.17g,', [NaN NaN]) + "1|1,1,1|prediction");
            again = testCase.launch(example.Plan, example.Results, Restore=old);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Counters.Searches, 0, 'The search of then is found.');
            testCase.verifyEqual(decisions(again.result()), decisions(r));
            again.setConfirmation([88 1.2; 89 1.1]);
            again.addConfirmation();
            testCase.verifyEqual(height(again.result().Results), 19);
            again.undo();
            again.undo();
            testCase.verifyEqual(decisions(again.result()), decisions(r));
        end

        function opensPlansWithRounds(testCase)
            % A record of rounds and its filled sheet: states, settings used,
            % and the columns of the sheet that are no responses.
            [schema, plan, sheet] = twoRounds();
            app = testCase.launch(plan, sheet, Goals="maximize", Model="linear");
            testCase.verifyEqual(app.ResponseNames, "Yield");
            r = app.result();
            use = true(11, 1);
            use([3 11]) = false;                       % failed and withdrawn
            made = plan.PhysicalRuns;
            made.Temperature(10) = 62;
            [~, at] = sort(sheet.RunID);
            yield = sheet.Yield(at);
            direct = patworks.doe.fitResponseSurface(schema, made(use, :), yield(use), Model="linear", ...
                Blocks=plan.Blocks(use));
            testCase.verifyEqual(r.Models{1}.Coefficients, direct.Coefficients, RelTol=1e-12);
            testCase.verifyTrue(app.Grouped, 'Two rounds are two blocks of the plan.');
            testCase.verifyEqual(runScript(app.generateCode(), plan=plan, results=sheet), decisions(r));

            % A result that the plan says not to use is not used silently.
            [results, ~, known] = patworks.doe.joinResults(plan, sheet);
            values = results.Yield;
            values(11) = 50;
            testCase.verifyError(@() testCase.launch(known, values), 'patworks:app:Rows');
            results.Yield(11) = 50;
            same = testCase.launch(known, results, Goals="maximize", Model="linear");
            testCase.verifyEqual(same.result().Models, r.Models);

            % A round of suggested runs keeps the question and the chance.
            app.setConfirmation([66.5; 67.2]);
            app.addConfirmation();
            entry = app.result().Restore.State.Rounds;
            app.undo();
            app.undo();
            entry.Type = "suggested";
            entry.Randomize = true;
            entry.Question = struct('Goals', "maximize", 'Limits', [-Inf Inf], 'OnlyLevels', strings(1, 0), ...
                'WorthwhileGain', 1, 'Constraint', "", 'GainIsGiven', true);
            entry.StopChance = 0.41;
            entry.Predicted = [66.1; 0.1 + 0.2];
            entry.Covariance = [1 0.5; 0.5 1];
            app.addRound(entry, app.result().Restore.State, "Added 2 suggested runs");
            r = app.result();
            last = r.Plan.History(end);
            testCase.verifyEqual(last.Type, "suggested");
            testCase.verifyEqual(last.Question, entry.Question);
            testCase.verifyEqual(last.StopChance, 0.41);
            testCase.verifyEqual(last.Predicted, entry.Predicted);
            [out, allPlan] = runScript(app.generateCode(), plan=plan, results=sheet);
            testCase.verifyEqual(out, decisions(r));
            testCase.verifyEqual(allPlan, r.Plan);
        end

        function runsThatCannotBeAdded(testCase)
            [schema, runs, y, plots] = groupedRuns();
            app = testCase.launch(schema, runs, y, WholePlots=plots, Model="interactions");
            app.setConfirmation([11; 12]);
            app.showPage("confirm");
            button = control(app, 'AddConfirmation');
            testCase.verifyEqual(string(button.Enable), "off");
            testCase.verifySubstring(string(button.Tooltip), "whole plots");
            testCase.verifyError(@() app.addConfirmation(), 'patworks:app:NotAvailable');

            schema = patworks.doe.FactorSchema(["State" "pH"], Bounds=[20 80; 4 8]);
            [~, runs] = twoFactors([-1 -1; 1 -1; -1 1; 1 1; 0 0]);
            runs.Properties.VariableNames = ["State" "pH"];
            app = testCase.launch(schema, runs, [1; 2; 3; 4.5; 2.4], Model="linear");
            app.setConfirmation([2.5; 2.6]);
            app.showPage("confirm");
            testCase.verifySubstring(string(control(app, 'AddConfirmation').Tooltip), "a factor is called State");
            app.showPage("next");
            testCase.verifySubstring(string(control(app, 'NextHeadline').Text), "a factor is called State");
            testCase.verifyEqual(control(app, 'ProgressMet').YData, [1 2 3 4.5 2.4], 'The progress needs no plan.');

            % A sheet of runs without a plan cannot say which runs to use.
            [schema, runs] = twoFactors([-1 -1; 1 -1; -1 1; 1 1; 0 0]);
            y = table([1; 2; 3; 4.5; 2.4], ["" "" "failed" "" ""].', VariableNames=["Yield" "State"]);
            testCase.verifyError(@() testCase.launch(schema, runs, y), 'patworks:app:DataType');
        end

        function nextRunsAreAskedFor(testCase)
            % The page computes nothing before it is asked, gives the answer of
            % the public function, and its script makes the same.
            [plan, results] = evenYield();
            app = testCase.launch(plan, results, Goals="maximize", Model="linear");
            key(app, '4');
            testCase.verifyEqual(app.Page, "next");
            headline = control(app, 'NextHeadline');
            testCase.verifySubstring(string(headline.Text), "Press Suggest runs (R)");
            testCase.verifyEqual([app.Counters.Suggestions, app.Counters.SmoothFits], [0 0]);
            testCase.verifyEmpty(app.result().Next);
            testCase.verifyEqual(string(shown(app, 'CurvePrompt').String), "The curves come with the suggestion");
            testCase.verifyNumElements(control(app, 'ProgressMet').XData, 9, 'The progress needs no model.');
            best = control(app, 'ProgressBest').YData;
            testCase.verifyEqual(best(end), max(results.Yield));
            testCase.verifySubstring(app.Headers.Progress.Info, "A single good result can be luck");
            testCase.verifyEmpty(control(app, 'NextTable').Data);

            % Stop leaves everything as it was, and no other change is possible.
            before = app.result().Restore.State;
            app.ProgressFcn = @(window, ~) stopAndTry(testCase, window);
            key(app, 'r');
            app.ProgressFcn = [];
            testCase.verifyFalse(app.IsRunning);
            testCase.verifyEqual(app.Status, "Stopped. Nothing was changed.");
            testCase.verifyEqual(app.result().Restore.State, before);
            testCase.verifyEqual(string(control(app, 'SuggestRuns').Text), "Suggest runs");

            key(app, 'r');
            r = app.result();
            direct = patworks.doe.suggestRuns(plan, results, Goals="maximize", NumRuns=3);
            testCase.verifyEqual(r.Next.Settings, direct.Settings);
            testCase.verifyEqual(r.Next.Advice, direct.Advice);
            testCase.verifyEqual(r.Next.Details, direct.Details);
            testCase.verifyEqual(r.Next.Details.Kind(3), "spread", 'The last of three runs fills the largest gap.');
            cells = control(app, 'NextTable').Data;
            testCase.verifyEqual(string(cells(:, 1)), "RUN-0000" + (10:12).');
            testCase.verifyEqual(string(cells(3, end-1:end)), ["waiting" "fill gap"]);
            testCase.verifySubstring(string(headline.Text), "Make these 3 runs, then add their results.");
            advice = strjoin(string(control(app, 'Advice').Value), " ");
            testCase.verifySubstring(advice, "Best setting now: Temperature ");
            testCase.verifySubstring(advice, "fill in ""A gain worth a run""");
            testCase.verifyFalse(contains(advice, "WorthwhileGain"), 'No option of a function in the window.');
            testCase.verifySubstring(string(control(app, 'NextNote').Text), direct.Details.Reason(1));
            key(app, 'rightarrow');
            key(app, 'rightarrow');
            testCase.verifyEqual(app.SelectedRun, 3);
            testCase.verifyEqual(string(control(app, 'NextNote').Text), "RUN-000012: " + direct.Details.Reason(3));

            % The curves: the model through its best setting, one scale up.
            curves = app.Axes.Curves;
            testCase.verifyEqual(curves(1).YLim, curves(2).YLim);
            for f = 1:2
                name = plan.Schema.Names(f);
                own = findall(curves(f), 'Tag', 'CurveMean');
                settings = direct.Best.Setting(ones(numel(own.XData), 1), :);
                settings.(name) = own.XData(:);
                testCase.verifyEqual(own.YData(:), direct.Model.predict(settings), RelTol=1e-12);
                own = findall(curves(f), 'Tag', 'CurveSelected');
                testCase.verifyEqual(own.XData, direct.Settings.(name)(3), AbsTol=1e-12);
            end
            testCase.verifySubstring(app.Headers.Curves.Info, "Error of left-out runs " + ...
                sprintf('%.2g', direct.ModelCheck.Error));

            [~, ~, ~, next] = runScript(app.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(rmfield(next, 'ConstraintFcn'), rmfield(r.Next, 'ConstraintFcn'));

            % Other goals: the runs stay, and the page says so.
            app.setGoal("Yield", Goal="minimize");
            testCase.verifySubstring(string(headline.Text), "changed since these runs were suggested");
            testCase.verifyEqual(headline.FontColor, patworks.app.internal.AppTheme.Warning);
            testCase.verifyEqual(app.result().Next.Settings, direct.Settings);
            testCase.verifyEqual(string(control(app, 'ConfirmBest').Enable), "off");
            [~, ~, ~, next] = runScript(app.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(next.Question.Goals, "maximize", 'The goals it was asked with.');
            app.undo();
            testCase.verifyEqual(string(control(app, 'ConfirmBest').Enable), "on");
            testCase.verifyEqual(app.Counters.Suggestions, 1);
        end

        function suggestedRunsBecomeData(testCase)
            [plan, results] = evenYield();
            app = testCase.launch(plan, results, Goals="maximize", Model="linear", ResponseUnits="%");
            app.suggestRuns(3);
            asked = app.result().Next;
            sheet = control(app, 'NextTable');
            type = @(row, column, value) sheet.CellEditCallback(sheet, struct('Indices', [row column], 'NewData', value));
            add = control(app, 'AddNextRuns');
            testCase.verifyEqual(string(add.Enable), "off");
            testCase.verifyError(@() app.addRuns(), 'patworks:app:NotAvailable');
            type(2, 2, '51,5');                                 % Temperature
            testCase.verifyEqual(app.result().Next.Settings.Temperature(2), 51.5);
            testCase.verifyEqual(string(sheet.Data(2, end)), "changed");
            type(2, 2, '500');
            testCase.verifyTrue(startsWith(app.Status, "Not applied"), app.Status);
            testCase.verifyEqual(string(sheet.Data(2, 2)), "51.5");
            type(1, 5, '66,4');                                 % Yield
            headline = control(app, 'NextHeadline');
            testCase.verifySubstring(string(headline.Text), "RUN-000011, RUN-000012 then count as waiting");
            testCase.verifyEqual(string(control(app, 'SuggestRuns').Enable), "off");
            testCase.verifySubstring(string(control(app, 'SuggestRuns').Tooltip), "Add the results to the data first");
            type(3, 6, 'failed');                               % State
            testCase.verifyEqual(string(sheet.Data([1 3], 6)), ["made"; "failed"]);

            % The sheet: a changed setting in it counts, not the planned one.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, 'round2.csv'));
            app.saveNextSheet(file);
            testCase.verifyError(@() app.saveNextSheet(file), 'patworks:app:FileExists');
            filled = readtable(file, TextType="string");
            testCase.verifyEqual(sort(filled.RunID), "RUN-0000" + (10:12).');
            testCase.verifyEqual(filled.Yield(filled.RunID == "RUN-000010"), 66.4);
            filled.Temperature(filled.RunID == "RUN-000010") = 78;
            writetable(filled, file);
            app.readNextResults(file);
            testCase.verifySubstring(string(control(app, 'NextNote').Text), "Made at Temperature 78 degC");

            before = app.result();
            press(add);
            r = app.result();
            testCase.verifySubstring(app.Status, "Added 3 suggested runs: 12 runs");
            testCase.verifyEmpty(r.Next);
            verifyMeasured(testCase, app.Axes.Progress.Legend, "Range expected before");
            testCase.verifyEqual(r.Plan.RunIDs(10:12), "RUN-0000" + (10:12).');
            testCase.verifyEqual(r.Plan.RunStates(10:12), ["made"; ""; "failed"]);
            testCase.verifyEqual(r.Plan.MadeRuns.Temperature(10:11), [78; 51.5]);
            testCase.verifyEqual(r.Plan.PhysicalRuns.Temperature(10), asked.Settings.Temperature(1));
            testCase.verifyEqual(r.Results.Yield(10:12), [66.4; NaN; NaN]);
            last = r.Plan.History(end);
            testCase.verifyEqual(last.GapRun, "RUN-000012");
            testCase.verifyEqual(last.StopChance, asked.Stop.Chance);
            asked.Settings.Temperature(2) = 51.5;
            direct = patworks.doe.addRuns(plan, asked);
            testCase.verifyEqual(last.Predicted, direct.History(end).Predicted, RelTol=1e-12);
            testCase.verifyEqual(last.Covariance, direct.History(end).Covariance, RelTol=1e-12);
            bar = control(app, 'ProgressExpected').YData;
            testCase.verifyEqual(mean(bar(1:2)), last.Predicted(1), RelTol=1e-12);
            testCase.verifyNumElements(control(app, 'ProgressMet').XData, 10);
            testCase.verifySubstring(string(headline.Text), "The runs are in the data");
            testCase.verifyEqual(app.Counters.Suggestions, 1, 'Nothing is asked by itself.');

            % A result that comes later: the sheet of the waiting run can be
            % written again. The runs suggested before it came are not those
            % that the function suggests with it, and the script says so.
            testCase.verifyEqual(string(control(app, 'SaveNextSheet').Enable), "on");
            testCase.verifySubstring(strjoin(string(control(app, 'Advice').Value), " "), ...
                "a sheet of the waiting runs (RUN-000011)");
            late = string(fullfile(folder, 'waiting.csv'));
            app.saveNextSheet(late);
            waiting = readtable(late, TextType="string");
            testCase.verifyEqual(waiting.RunID, "RUN-000011");
            testCase.verifyEqual(waiting.Temperature, 51.5);
            [waiting.State, waiting.Note] = deal("");
            waiting.Yield = 62.5;
            writetable(waiting, late);
            app.suggestRuns(1);
            open = app.result().Next;
            app.readNextResults(late);
            testCase.verifySubstring(string(headline.Text), "data have changed since these runs were suggested");
            [~, allPlan, ~, next] = runScript(app.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(next.Settings, open.Settings);
            grown = patworks.doe.addRuns(allPlan, next);
            testCase.verifyEqual(grown.History(end).Question, open.Question);
            testCase.verifyEqual(grown.History(end).StopChance, open.Stop.Chance);
            app.dropRuns();
            r = app.result();
            testCase.verifyEqual(r.Results.Yield(10:12), [66.4; 62.5; NaN]);
            testCase.verifyEqual(string(control(app, 'SaveNextSheet').Enable), "off");
            testCase.verifyError(@() app.saveNextSheet(late, Overwrite=true), 'patworks:app:NotAvailable');
            [out, allPlan, allResults] = runScript(app.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(out, decisions(r));
            testCase.verifyEqual(allPlan, r.Plan);
            testCase.verifyEqual(allResults, r.Results);
            filled.Yield(filled.RunID == "RUN-000010") = 70;
            writetable(filled, file);
            testCase.verifyError(@() app.readNextResults(file), 'patworks:app:ResponseValues');

            % Back to the typed results, saved, and opened again.
            for k = 1:4
                app.undo();
            end
            again = app.result();
            testCase.verifyEqual(again.Next, before.Next);
            testCase.verifyFalse(holdsFunction(again.Restore));
            other = testCase.launch(plan, results, ResponseUnits="%", Restore=again.Restore);
            testCase.verifyEqual(other.Restored, "state+cache");
            testCase.verifyEqual(other.Page, "next");
            testCase.verifyEqual(other.result().Next, before.Next);
            testCase.verifyEqual(other.Counters.Suggestions, 0);
            other.addRuns(AnotherDay=false);
            testCase.verifyEqual(other.result().Plan.Blocks, ones(12, 1));
            other.undo();
            other.dropRuns();
            testCase.verifyEmpty(other.result().Next);
        end

        function adviceToStopAndConfirm(testCase)
            % Two rounds in a row with a gain that nothing can reach. The
            % condition of the window stands in place of that of the plan in
            % both, or they would not be the same question.
            [plan, results] = evenYield();
            plan.Region.ConstraintFcn = @(t) t.pH <= 9;
            app = testCase.launch(plan, results, Goals="maximize", Model="linear", ResponseUnits="%", ...
                ConstraintFcn=@(t) t.Temperature <= 90);
            app.showPage("next");
            testCase.verifyNotEmpty(char(control(app, 'WorthRun').Placeholder), 'The scatter of one run.');
            testCase.change(app, 'WorthRun', '40');
            testCase.verifyError(@() app.setWorthRun(-1), 'patworks:app:OptionValue');
            app.suggestRuns(1);
            next = app.result().Next;
            testCase.verifyTrue(next.Stop.GainIsGiven);
            testCase.verifyEqual(next.Question.Condition, "@(t)t.Temperature<=90");
            [~, ~, ~, again] = runScript(app.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(again.Question, next.Question);
            app.setNextResults(round(next.Predicted, 1));
            app.addRuns();
            app.suggestRuns(1);
            next = app.result().Next;
            testCase.assertEqual(next.Status, "stop", next.Advice);
            testCase.verifyEqual(next.Question.Condition, "@(t)t.Temperature<=90");
            testCase.verifyTrue(startsWith(string(control(app, 'NextHeadline').Text), ...
                "Stopping is reasonable. Make 3 new runs at Best"), string(control(app, 'NextHeadline').Text));
            testCase.verifyEqual(string(control(app, 'AddNextRuns').Enable), "off");

            % Confirm compares with the model that recommended the setting.
            press(control(app, 'ConfirmBest'));
            testCase.verifyEqual(app.Page, "confirm");
            testCase.verifyEqual(app.Setting{1, :}, next.Best.Setting{1, :});
            values = next.Best.Predicted + [0.1; -0.1; 0];
            app.setConfirmation(values);
            r = app.result();
            direct = patworks.doe.confirmRuns(next.Model, next.Best.Setting, values, ResponseNames="Yield");
            testCase.verifyEqual(r.Confirmation, direct);
            testCase.verifySubstring(string(control(app, 'Verdict').Text), "smooth model of the page Next runs");
            testCase.verifySubstring(app.Headers.Confirm.Info, "by the smooth model");
            testCase.verifyFalse(app.Headers.Confirm.Shortened, app.Headers.Confirm.Info);
            [out, ~, ~, again] = runScript(app.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(out, decisions(r));
            testCase.verifyEqual(again.Status, "stop", 'The rounds in the script are those of the window.');

            app.addConfirmation();
            testCase.verifyEmpty(app.result().Next, 'Its answer was for the runs of before.');
            testCase.verifyEmpty(app.result().Confirmation);
            app.useSetting(struct('Temperature', 50, 'pH', 6));
            app.setConfirmation(values);
            testCase.verifyEqual(app.result().Confirmation, patworks.doe.confirmRuns(app.result().Models, ...
                struct2table(struct('Temperature', 50, 'pH', 6)), values, ResponseNames="Yield"));
        end

        function suggestedRunsUnderAnotherCondition(testCase)
            % A plan that lost its condition (1.2.0), whose suggested runs are
            % opened again with a narrower one: they are not taken as the
            % answer to it, and can still be added when they were made.
            [plan, results] = evenYield();
            plan.Provenance.ConstraintApplied = true;
            open = @(most, varargin) testCase.launch(plan, results, varargin{:}, Goals="maximize", ...
                Model="linear", ConstraintFcn=coolerThan(most));
            app = open(75);
            app.suggestRuns(1);
            r = app.result();
            testCase.assertGreaterThan(r.Next.Settings.Temperature, 40);
            testCase.verifyClass(r.Next.ConstraintFcn, 'function_handle');
            same = open(75, 'Restore', r.Restore);
            testCase.verifyFalse(contains(string(control(same, 'NextHeadline').Text), "may have changed"));

            other = open(40, 'Restore', r.Restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifySubstring(string(control(other, 'NextHeadline').Text), ...
                "The condition on the settings may have changed");
            testCase.verifyEqual(string(control(other, 'ConfirmBest').Enable), "off");
            testCase.verifyEmpty(other.result().Next.ConstraintFcn);
            other.suggestRuns(1);
            testCase.verifyEqual(other.Counters.Suggestions, 1, 'Asked again, not taken from the session.');
            testCase.verifyLessThanOrEqual(other.result().Next.Settings.Temperature, 40);
            other.undo();
            [~, ~, ~, next] = runScript(other.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(next.Settings, r.Next.Settings);

            other.setNextResults(66.1);
            other.addRuns();
            added = other.result();
            testCase.verifyEqual(added.Results.Yield(10), 66.1);
            testCase.verifyEqual(added.Plan.PhysicalRuns(10, :), r.Next.Settings);
            condition = added.Plan.Region.ConstraintFcn;
            testCase.verifyEqual(condition(table([39; 41], VariableNames="Temperature")), [true; false]);
            [out, allPlan, allResults] = runScript(other.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(out, decisions(added));
            testCase.verifyEqual(allResults, added.Results);
            allPlan.Region.ConstraintFcn = condition;              % the same text, another function handle
            testCase.verifyEqual(allPlan, added.Plan);
            again = open(75, 'Restore', added.Restore);
            testCase.verifyEqual(again.Restored, "state");
            testCase.verifyEqual(again.result().Results, added.Results);
        end

        function nextRunsOfTwoResponsesAndLabels(testCase)
            % A category, a condition, a response without a goal, and a round
            % with a limit, which has no gap run.
            [schema, plan, sheet] = twoRounds();
            results = patworks.doe.joinResults(plan, sheet);
            results.Cost = 5 + 0.02*plan.PhysicalRuns.Temperature;
            app = testCase.launch(plan, results, Model="linear", ConstraintFcn=@(runs) runs.Temperature <= 70);
            app.showPage("next");
            button = control(app, 'SuggestRuns');
            testCase.verifyEqual(string(button.Enable), "off");
            testCase.verifySubstring(string(control(app, 'NextHeadline').Text), "Set a goal or a limit on page Goals");
            testCase.verifyError(@() app.suggestRuns(), 'patworks:app:NotAvailable');
            testCase.verifyError(@() app.setWorthRun(1), 'patworks:app:NotAvailable');
            app.setGoal("Yield", Goal="maximize", Limits=[50 Inf]);
            app.suggestRuns(1);
            r = app.result();
            testCase.verifyEqual(r.Next.Question.ResponseNames, "Yield");
            testCase.verifyLessThanOrEqual(r.Next.Settings.Temperature, 70);
            curves = app.Axes.Curves;
            testCase.verifyEqual(string(curves(2).XTickLabel(:)).', schema.Levels{2});
            band = findall(curves(1), 'Tag', 'CurveBand');
            testCase.verifyLessThanOrEqual(max(band.Vertices(unique(band.Faces), 1)), 70, 'Only what can be run.');
            app.selectResponse("Cost");
            testCase.verifySubstring(string(shown(app, 'CurvePrompt').String), "Cost has no goal and no limit");
            app.setGoal("Cost", Goal="minimize", Limits=[-Inf 7]);
            testCase.verifySubstring(string(shown(app, 'CurvePrompt').String), "Cost had no goal when");
            testCase.verifyTrue(any(string(app.Graphics.Progress.Legend.String) == ...
                "Run, a limit missed or not measured"), 'Runs 3 and 11 have a cost and no yield.');
            app.undo();
            app.selectResponse("Yield");
            app.setNextResults([64.1 6.3]);
            app.addRuns();
            r = app.result();
            testCase.verifyEqual(r.Results.Cost(12), 6.3);
            testCase.verifyEqual(r.Plan.History(end).GapRun, "");
            [out, allPlan] = runScript(app.generateCode(), plan=plan, results=results);
            testCase.verifyEqual(out, decisions(r));
            testCase.verifyEqual(string(func2str(allPlan.Region.ConstraintFcn)), "@(runs)runs.Temperature<=70");
        end

        function nextRunsOfAMixture(testCase)
            % A curve keeps the proportions of the other parts, and so does a
            % part that is typed. Runs from a table become a plan.
            [schema, runs, y] = threeSolvents();
            app = testCase.launch(schema, runs, y, ResponseNames="Solubility", Goals="maximize");
            app.suggestRuns(1);
            r = app.result();
            curve = findall(app.Axes.Curves(1), 'Tag', 'CurveMean');
            best = r.Next.Best.Setting;
            settings = table(curve.XData(:), VariableNames="Water");
            settings.Ethanol = (1 - settings.Water)*best.Ethanol/(best.Ethanol + best.Acetone);
            settings.Acetone = 1 - settings.Water - settings.Ethanol;
            testCase.verifyEqual(curve.YData(:), r.Next.Model.predict(settings), RelTol=1e-9);
            sheet = control(app, 'NextTable');
            sheet.CellEditCallback(sheet, struct('Indices', [1 3], 'NewData', '0.5'));
            changed = app.result().Next.Settings;
            testCase.verifyEqual(changed.Ethanol, 0.5);
            testCase.verifyEqual(changed.Water + changed.Acetone, 0.5, AbsTol=1e-12);
            [~, ~, ~, next] = runScript(app.generateCode(), factors=schema, runs=runs, y=y);
            testCase.verifyEqual(next.Settings, changed);
            app.setNextResults(12.4);
            app.addRuns();
            [out, allPlan] = runScript(app.generateCode(), factors=schema, runs=runs, y=y);
            testCase.verifyEqual(out, decisions(app.result()));
            testCase.verifyEqual(allPlan, app.result().Plan);
        end

        function manyCurvesHaveFewNumbers(testCase)
            % Seven factors: four rows of curves, each too low for more than
            % three numbers beside the axis.
            names = ["A" "B" "C" "D" "E" "F" "G"];
            schema = patworks.doe.FactorSchema(names, Bounds=repmat([0 1], 7, 1));
            share = round(mod((1:10).'*sqrt([2 3 5 7 11 13 17]), 1), 2);
            y = round(60 + share*[9; 6; 4; 3; 2; 1; 0] + 0.4*sin(5*(1:10).'), 1);
            app = testCase.launch(schema, array2table(share, VariableNames=names), y, ...
                Model="linear", ResponseNames="Yield", Goals="maximize");
            app.suggestRuns(1);
            curves = app.Axes.Curves;
            testCase.assertNumElements(curves, 7);
            ticks = curves(1).YTick;
            testCase.verifyTrue(ismember(numel(ticks), [2 3]), string(numel(ticks)));
            testCase.verifyTrue(all(ticks > curves(1).YLim(1) & ticks < curves(1).YLim(2)));
            testCase.verifyEqual(ticks, round(ticks), AbsTol=1e-9);
            for f = 2:7
                testCase.verifyEqual(curves(f).YTick, ticks);
                testCase.verifyEqual(curves(f).YLim, curves(1).YLim);
            end
            testCase.verifyEmpty(curves(2).YTickLabel, 'The same scale as its neighbour.');
        end

        function noNextRunsWithWholePlots(testCase)
            [schema, runs, y, plots] = groupedRuns();
            app = testCase.launch(schema, runs, y, WholePlots=plots, Model="interactions", Goals="maximize");
            app.showPage("next");
            testCase.verifySubstring(string(control(app, 'NextHeadline').Text), "whole plots");
            testCase.verifyEqual(string(control(app, 'SuggestRuns').Enable), "off");
            testCase.verifyError(@() app.suggestRuns(), 'patworks:app:NotAvailable');
            testCase.verifyNumElements(control(app, 'ProgressMet').XData, 32);

            % What is hidden takes one row of the side bar, not one row (and
            % its spacing) each: the pages would scroll in a small window.
            for page = ["goals" "model" "confirm" "next"]
                app.showPage(page);
                side = control(app, 'Summary').Parent;
                isShown = arrayfun(@(k) string(side.Children(k).Visible) == "on", 1:numel(side.Children));
                testCase.verifyNumElements(side.RowHeight, nnz(isShown) + 2, page);
                testCase.verifyEqual(side.RowHeight{end}, 0);
                % Two rows that share the rest of the height can add up to too
                % much, and the side bar then keeps room for a scroll bar.
                testCase.verifyEqual(nnz(cellfun(@ischar, side.RowHeight)), 1, page);
            end
        end

        function sliceIsFast(testCase)
            app = testCase.launch();
            app.setSlice("Time", 35);
            scale = app.Axes.Map.CLim;
            before = app.Counters;
            colors = control(app, 'MapSurface').CData;
            entries = numel(app.Axes.Map.Legend.String);
            slider = control(app, 'Slider:Time');
            slider.ValueChangingFcn(slider, struct('Value', 50));
            during = app.Counters;
            testCase.verifyEqual(during.Regions, before.Regions + 1);
            for name = ["Fits" "Shares" "Searches" "Chances"]
                testCase.verifyEqual(during.(name), before.(name), name);
            end
            testCase.verifyNotEqual(control(app, 'MapSurface').CData, colors);
            % The scale holds the predictions at all runs, so it hardly moves.
            fitted = app.result().Models{1}.FittedResponse;
            for limits = {scale, app.Axes.Map.CLim}
                testCase.verifyLessThanOrEqual(limits{1}(1), min(fitted) + 1e-9);
                testCase.verifyGreaterThanOrEqual(limits{1}(2), max(fitted) - 1e-9);
            end
            testCase.verifyNumElements(app.Axes.Map.Legend.String, entries, 'The map keeps its size.');
            testCase.verifyEqual(control(app, 'Slice:Time').Value, 50);
            testCase.verifyEqual(app.Slice.Time, 35, 'Nothing is decided before the slider is let go.');
            testCase.verifySubstring(app.Headers.Map.Info, "at Time 50 min");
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
            styles = control(app, 'GoalTable').StyleConfigurations;
            testCase.assertEqual(height(styles), 1, 'One row of the goals is marked.');
            testCase.verifyEqual(styles.TargetIndex{1}, 2);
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

        function reopensWithItsConstraint(testCase)
            % linearConstraint always has the same text: its values count too.
            example = patworks.app.internal.exampleExperiment();
            below = @(most, varargin) testCase.launch(example.Plan, example.Results, varargin{:}, ...
                Goals=example.Goals, Limits=example.Limits, ConstraintFcn=patworks.doe.linearConstraint( ...
                example.Plan.Schema, "Temperature + 10*pH <= " + most));
            app = below(140);
            r = app.result();
            same = below(140, 'Restore', r.Restore);
            testCase.verifyEqual(same.Restored, "state+cache");
            other = below(120, 'Restore', r.Restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyLessThanOrEqual(other.Setting.Temperature + 10*other.Setting.pH, 120 + 1e-6);
            % An own setting that is not allowed any more is not taken back.
            app.useSetting(struct('Temperature', 70, 'pH', 6.5, 'Time', 40));
            other = below(120, 'Restore', app.result().Restore);
            testCase.verifyEqual(other.Restored, "no");
            testCase.verifyLessThanOrEqual(other.Setting.Temperature + 10*other.Setting.pH, 120 + 1e-6);
        end

        function pickNamesTheResults(testCase)
            coded = [-1 -1; 1 -1; -1 1; 1 1; 0 0; 1 0; 0 1; 0 0];
            [schema, runs] = twoFactors(coded);
            y = [52.1; 61.4; 57.9; 60.2; 66.3; 67.0; 64.0; 66.8];
            named = @(w, name) testCase.verifySubstring(w.generateCode(), "    " + name);
            previous = patworks.app.internal.AppWindow.pickHook(@(w) checkAndCommit(w, @() named(w, "y")));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.ResponseSurface.pick(schema, runs, y, Visible="off");
            testCase.verifyNotEmpty(r);
            patworks.app.internal.AppWindow.pickHook(@(w) checkAndCommit(w, @() named(w, "measured")));
            r = patworks.app.ResponseSurface.pick(schema, runs, y, ResultsName="measured", Visible="off");
            testCase.verifyNotEmpty(r);
        end

        function headersFit(testCase)
            % Every fixed column holds its bold header (12 px or less), and no
            % line above a plot is cut on any page.
            app = testCase.launch();
            for page = ["model" "confirm" "next" "goals"]      % filled when first shown
                app.showPage(page);
            end
            for tag = ["BestTable" "Coefficients" "Anova"]
                shownTable = control(app, tag);
                for k = find(cellfun(@isnumeric, shownTable.ColumnWidth))
                    header = string(shownTable.ColumnName{k});
                    testCase.verifyGreaterThanOrEqual(shownTable.ColumnWidth{k}, boldWidth(header) + 14, ...
                        tag + ": " + header);
                end
            end
            % The table of suggested runs fits beside the side bar at 1024 px, and
            % so do the four page buttons (71 px each).
            sheet = control(app, 'NextTable');
            for k = 1:numel(sheet.ColumnName) - 1
                header = string(sheet.ColumnName{k});
                testCase.verifyGreaterThanOrEqual(sheet.ColumnWidth{k}, boldWidth(header) + 14, header);
            end
            testCase.verifyEqual(string(sheet.ColumnWidth{end}), "1x");
            testCase.verifyLessThanOrEqual(sum([sheet.ColumnWidth{1:end-1}]), 634 - boldWidth("Why") - 14);
            testCase.verifyLessThanOrEqual(boldWidth("Next runs"), 71 - 10);
            % The rest of a table 322 px wide (a window of 1024 px) holds
            % "Temperature:Time", 91 px and the edges of a cell.
            for tag = ["BestTable" "Anova"]
                widths = control(app, tag).ColumnWidth;
                testCase.verifyLessThanOrEqual(sum([widths{cellfun(@isnumeric, widths)}]), 322 - 105, tag);
            end
            headers = {app.Headers.Map, app.Headers.Effects, app.Headers.Confirm, app.Views.Fit.Header, ...
                app.Views.Residuals.Header, app.Views.Order.Header, app.Headers.Curves, app.Headers.Progress};
            app.setConfirmation([88.1 1.25; 89.2 1.18]);
            for page = ["goals" "model" "confirm" "next"]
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

        function laterPagesGetMatlabsNavigation(testCase)
            % Model and Confirm are built when first shown: their plots get
            % MATLAB's toolbar and interactions as those of the first frame.
            app = testCase.launch();
            phases = app.Phases;
            testCase.verifyTrue(all(ismember(["read input" "first state" "compute" "window" "plots"], ...
                phases.Phase(phases.Action == "opened"))));
            idle(app);
            testCase.verifyFalse(isfield(app.Axes, 'Residuals'), 'Not built before it is shown.');
            app.showPage("model");
            idle(app);
            testCase.verifyFalse(isappdata(app.Figure, 'PATworksNavigationDeferred'));
            app.setConfirmation([88.1 1.25; 89.2 1.18]);
            app.showPage("confirm");
            idle(app);
            testCase.verifyFalse(app.NavigationPending);
            testCase.verifyFalse(isappdata(app.Figure, 'PATworksNavigationDeferred'));
            for ax = [app.Axes.Residuals, app.Axes.Order, app.Axes.Confirm, app.Axes.Map]
                testCase.verifyEqual(string(ax.Toolbar.Visible), "on", string(ax.Tag));
            end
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

function [plan, results] = evenYield()
    % Nine runs of a yield that follows the settings evenly, as a plan.
    [a, b] = ndgrid(-1:1);
    [schema, runs] = twoFactors([a(:) b(:)]);
    plan = patworks.doe.addRuns(schema, runs, Randomize=false);
    y = 60 + 8*a(:) - 3*b(:) - 3*a(:).^2 + 0.3*sin(3*(1:9).');
    results = table(plan.RunIDs, round(y, 2), VariableNames=["RunID" "Yield"]);
end

function allowed = coolerThan(most)
    allowed = @(t) t.Temperature <= most;
end

function stopAndTry(testCase, app)
    % While the next runs are computed: a change is refused, then Esc.
    testCase.verifyTrue(app.IsRunning);
    testCase.verifyEqual(string(findall(app.Figure, 'Tag', 'SuggestRuns').Text), "Stop");
    testCase.verifyError(@() app.setGoal("Yield", Goal="minimize"), 'patworks:app:Busy');
    testCase.verifyError(@() app.suggestRuns(), 'patworks:app:Busy');
    app.escapeKey();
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

function [factors, plan, results] = threeDays()
    % A plan with blocks as text, and results of two responses.
    factors = twoFactors([0 0]);
    blocks = "day " + [1 1 1 1 2 2 2 2 1 1 2 2 1 2].';
    plan = patworks.doe.design(factors, Replicates=3, CenterPoints=2, Model="interactions", Blocks=blocks, ...
        BlockEffects="fixed");
    a = plan.CodedRuns.Temperature;
    b = plan.CodedRuns.pH;
    results = table(plan.RunIDs, 60 + 3*a - 2*b + a.*b + 0.6*sin(2.3*(1:14).'), 1.2 + 0.2*a + 0.05*cos(3*(1:14).'), ...
        VariableNames=["RunID" "Strength" "Impurity"]);
end

function [schema, plan, sheet] = twoRounds()
    % Nine runs made without a plan and a round of two, with a filled sheet.
    schema = patworks.doe.FactorSchema(["Temperature" "Catalyst"], Types=["continuous" "categorical"], ...
        Bounds=[20 80; NaN NaN], Levels={[], ["A" "B" "C"]});
    runs = table(repmat([20; 50; 80], 3, 1), repelem(["A"; "B"; "C"], 3, 1), ...
        VariableNames=["Temperature" "Catalyst"]);
    plan = patworks.doe.addRuns(schema, runs, Randomize=false);
    plan = patworks.doe.addRuns(plan, table([60; 70], ["B"; "B"], VariableNames=["Temperature" "Catalyst"]));
    sheet = patworks.doe.planRunSheet(plan);
    [~, at] = ismember(sheet.RunID, plan.RunIDs);
    runs = plan.PhysicalRuns(at, :);
    sheet.Yield = 50 + 0.2*runs.Temperature + 4*(runs.Catalyst == "B") - 3*(runs.Catalyst == "C") + 0.3*sin(2*at);
    sheet.State(at == 3) = "failed";
    sheet.State(at == 11) = "withdrawn";
    sheet.Temperature(at == 10) = 62;
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end

function checkAndCommit(app, check)
    check();
    app.commit();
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

function idle(app)
    % Wait until MATLAB's own navigation is on the plots.
    waited = tic;
    while app.NavigationPending && toc(waited) < 20
        drawnow;
        pause(0.02);
    end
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

function [out, allPlan, allResults, next] = runScript(code, inputs)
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
    [allPlan, allResults, next] = deal([]);
    state = warning('off', 'patworks:doe:ZeroVarianceComponent');
    restore = onCleanup(@() warning(state)); %#ok<NASGU>
    eval(code);
    out = struct('Models', {models}, 'Analysis', {analysis}, 'Best', best, 'Region', region, ...
        'Chance', chance, 'Setting', setting, 'SettingPrediction', ...
        struct('Predicted', predicted, 'Lower', lower, 'Upper', upper), 'Confirmation', confirmation);
end

function value = decisions(r)
    % The fields of result() that the script makes. Plan, Results and Next are
    % compared with allPlan, allResults and next where there are some.
    value = rmfield(r, {'Restore', 'Goals', 'ResponseNames', 'Plan', 'Results', 'Next'});
end

function verifyMeasured(testCase, lgd, entry)
    % The legend has the size of its present entries. On Linux MATLAB keeps
    % the first one it measured, and added or longer entries overlap.
    testCase.verifyTrue(any(startsWith(string(lgd.String), entry)), strjoin(string(lgd.String), " | "));
    box = getpixelposition(lgd);
    patworks.app.internal.AppTheme.measureLegend(lgd);
    again = getpixelposition(lgd);
    testCase.verifyEqual(box(3:4), again(3:4), AbsTol=1.5);
end

function width = boldWidth(text)
    % Width in pixels of TEXT in 12 px Helvetica Bold, from its published
    % character widths.
    letters = 'DEFIKLMNRSTVWYHaceghilmnpqrstuxdy .95%()';
    units = [722 667 611 278 722 611 833 722 722 667 611 667 944 667 722 556 556 556 611 611 278 ...
        278 889 611 611 611 389 556 333 611 556 611 556 278 278 556 556 889 333 333];
    [known, at] = ismember(char(text), letters);
    assert(all(known), "Add the character widths of " + text);
    width = 12*sum(units(at))/1000;
end
