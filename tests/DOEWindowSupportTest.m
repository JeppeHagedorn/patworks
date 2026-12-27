classdef DOEWindowSupportTest < matlab.unittest.TestCase
    %DOEWindowSupportTest - Check what the DOE windows need from the functions
    %   Progress of a search, points of the prediction region, intervals for
    %   the average of several runs, result columns in the run sheet, power with
    %   whole plots and blocks, and the helpers that several functions share.
    %   doe_windows_reference.json comes from an independent Python
    %   implementation; the other expected values are closed forms.
    properties (TestParameter)
        Search = struct('dOptimal', {{'Family', "d-optimal"}}, ...
            'iOptimal', {{'Family', "i-optimal"}}, ...
            'wholePlots', {{'Family', "i-optimal", 'HardToChange', "pH", 'NumWholePlots', 4}}, ...
            'blocks', {{'Family', "d-optimal", 'Blocks', repelem([1; 2], 4), 'BlockEffects', "fixed"}})
        ProcessFamily = {"full-factorial", "plackett-burman", "definitive-screening", ...
            "fractional-factorial", "central-composite", "box-behnken"}
        PowerCase = struct('fixedBlocks', 1, 'wholePlotsInFixedBlocks', 2, 'wholePlots', 3)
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
        % --- Progress of a search -------------------------------------------
        function progressIsReportedAndChangesNothing(testCase, Search)
            log = containers.Map('KeyType', 'double', 'ValueType', 'any');
            plan = searchedPlan(Search, @(info) record(log, info));
            testCase.verifyTrue(isequaln(plan, searchedPlan(Search, [])));
            infos = values(log);
            infos = [infos{:}];
            testCase.verifyEqual(string(fieldnames(infos)).', ["Start", "NumStarts", "Pass", "Phase"]);
            starts = [infos.Start]; phases = [infos.Phase]; passes = [infos.Pass];
            testCase.verifyEqual(starts(1), 1);
            testCase.verifyTrue(issorted(starts));
            testCase.verifyEqual(unique([infos.NumStarts]), 4);
            family = plan.Provenance.Family;
            expected = "d";
            if family == "i-optimal", expected = ["d", "i"]; end
            testCase.verifyEqual(unique(phases), expected);
            testCase.verifyEqual(passes(1), 1);
            for k = 2:numel(infos)
                goesOn = starts(k) == starts(k-1) && phases(k) == phases(k-1);
                testCase.verifyEqual(passes(k), 1 + goesOn*passes(k-1));
            end
        end
        function stopEndsTheSearch(testCase, Search)
            testCase.verifyError(@() searchedPlan(Search, @(info) info.Start >= 2), ...
                'patworks:doe:SearchStopped');
        end
        function wrongProgressFcnIsRefused(testCase)
            schema = doetest.processSchema();
            search = @(f) patworks.doe.design(schema, Family="d-optimal", NumRuns=4, ProgressFcn=f);
            testCase.verifyError(@() search("yes"), 'patworks:doe:ProgressFcn');
            testCase.verifyError(@() search(@(info) 1), 'patworks:doe:ProgressFcn');
            testCase.verifyError(@() search(@(info) [false false]), 'patworks:doe:ProgressFcn');
            testCase.verifyError(@() patworks.doe.design(schema, ProgressFcn=3), ...
                'patworks:doe:ProgressFcn');
            % A family without a search has nothing to stop.
            plan = patworks.doe.design(schema, ProgressFcn=@(info) true);
            testCase.verifyTrue(isequaln(plan, patworks.doe.design(schema)));
        end

        % --- Points of the prediction region --------------------------------
        function sampleOptionGivesSettings(testCase)
            schema = doetest.processSchema();
            info = modelOf(schema, "quadratic");
            exact = patworks.doe.internal.predictionRegion(schema, info);
            testCase.verifyEqual(exact.Source, "analytic");
            testCase.verifyEqual(height(exact.Settings), 0);
            region = patworks.doe.internal.predictionRegion(schema, info, Sample=true);
            testCase.verifyEqual(region.Source, "sampled");
            testCase.verifySize(region.Settings, [20000 2]);
            testCase.verifyEqual(region.Rows, ...
                patworks.doe.modelMatrix(schema, region.Settings, Terms=info.Terms));
            testCase.verifyEqual(region.Moments, exact.Moments, AbsTol=0.02);
            % The same doubles as in every other sample of the region.
            stream = RandStream('mt19937ar', 'Seed', 5489);
            draws = rand(stream, 20000, 2);
            testCase.verifyEqual(region.Settings.Temperature, 20 + 60*draws(:, 1), AbsTol=1e-11);
            testCase.verifyEqual(region.Settings.pH, 4 + 4*draws(:, 2), AbsTol=1e-12);
        end
        function settingsBelongToTheRows(testCase)
            schema = doetest.processSchema();
            info = modelOf(schema, "linear");
            listed = table([20; 80; 80], [4; 5; 5], VariableNames={'Temperature', 'pH'});
            region = patworks.doe.internal.predictionRegion(schema, info, PredictionRuns=listed);
            testCase.verifyEqual(region.Settings, listed);
            middle = @(runs) abs(runs.Temperature - 50) < 1e-9 & abs(runs.pH - 6) < 1e-9;
            region = patworks.doe.internal.predictionRegion(schema, info, ConstraintFcn=middle);
            testCase.verifyEqual(region.Source, "candidate-grid");
            testCase.verifyEqual(region.Settings{:, :}, [50 6], AbsTol=1e-9);
            testCase.verifyEqual(region.Rows, [1 0 0], AbsTol=1e-9);
            never = @(runs) false(height(runs), 1);
            region = patworks.doe.internal.predictionRegion(schema, info, ConstraintFcn=never, ...
                FallbackRuns=listed);
            testCase.verifyEqual(region.Source, "candidates");
            testCase.verifyEqual(region.Settings, listed);
            region = patworks.doe.internal.predictionRegion(schema, info, ConstraintFcn=never);
            testCase.verifyEqual(region.Source, "plan-runs");     % nothing found
            testCase.verifyEqual(height(region.Settings), 0);
        end

        % --- Intervals for the average of new runs --------------------------
        function averageOfNewRunsMatchesReference(testCase)
            [model, names] = exampleModel(testCase.Reference.Example);
            expected = testCase.Reference.Confirm;
            point = array2table(reshape(expected.Physical, 1, []), VariableNames=names);
            for k = 1:2
                [prediction, lower, upper, details] = model.predict(point, ...
                    Interval="prediction", NumNewRuns=expected.NumRuns(k));
                testCase.verifyEqual(prediction, reshape(expected.Predicted, 1, []), RelTol=1e-10);
                testCase.verifyEqual((upper - lower)/2, expected.HalfWidth(k, :), RelTol=1e-10);
            end
            testCase.verifySubstring(char(details.Assumptions), 'average of 3 runs');
            % One new run is what the call without the option returns.
            verifySameOutputs(testCase, ...
                @() model.predict(point, Interval="prediction", NumNewRuns=1), ...
                @() model.predict(point, Interval="prediction"));
            verifySameOutputs(testCase, @() model.predict(point, NumNewRuns=1), ...
                @() model.predict(point));
            testCase.verifyError(@() model.predict(point, NumNewRuns=2), 'patworks:doe:NewRuns');
            testCase.verifyError(@() model.predict(point, Interval="prediction", NumNewRuns=0), ...
                'MATLAB:validators:mustBePositive');
            testCase.verifyError(@() model.predict(point, Interval="prediction", NumNewRuns=1.5), ...
                'MATLAB:validators:mustBeInteger');
        end
        function newRunsShareTheirWholePlot(testCase)
            % Balanced split plot, A in 6 whole plots of 4 runs. At A = 1, B = 0
            % the variance of the average of M new runs is a combination of the
            % two mean squares, and Satterthwaite's formula gives its degrees of
            % freedom.
            plots = repelem((1:6).', 4);
            a = repelem([-1; 1; 1; -1; 1; -1], 4); b = repmat([-1; 1; 1; -1], 6, 1);
            shift = [.9; -.8; .5; -1.1; .7; .4];
            y = 10 + a + 2*b + shift(plots) + .2*sin(2.3*(1:24).');
            runs = table(a, b, VariableNames={'A', 'B'});
            model = patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["A", "B"]), runs, y, ...
                Model="interactions", WholePlots=plots);
            parts = model.VarianceComponents.Variance;
            testCase.assertGreaterThan(parts(1), 0);
            plotSquare = parts(2) + 4*parts(1); runSquare = parts(2);
            point = table(1, 0, VariableNames={'A', 'B'});
            [~, ~, ~, details] = model.predict(point, Interval="prediction", NumNewRuns=3);
            forPlots = 1/12 + 1/4; forRuns = 1/3 - 1/4;
            variance = forPlots*plotSquare + forRuns*runSquare;
            testCase.verifyEqual(details.StandardError, sqrt(variance), RelTol=1e-7);
            testCase.verifyEqual(details.DFE, variance^2/ ...
                ((forPlots*plotSquare)^2/4 + (forRuns*runSquare)^2/16), RelTol=1e-6);
            testCase.verifySubstring(char(details.Assumptions), ...
                'the average of 3 runs in a new whole plot');
            verifySameOutputs(testCase, ...
                @() model.predict(point, Interval="prediction", NumNewRuns=1), ...
                @() model.predict(point, Interval="prediction"));
        end

        % --- Result columns of the run sheet --------------------------------
        function runSheetGetsEmptyResultColumns(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2);
            sheet = patworks.doe.planRunSheet(plan);
            file = fullfile(folder, 'plan.csv');
            patworks.doe.exportPlan(plan, file, ResponseNames=["Yield", "Impurity 210 nm"]);
            back = readtable(file, TextType="string", VariableNamingRule="preserve");
            testCase.verifyEqual(string(back.Properties.VariableNames), ...
                [string(sheet.Properties.VariableNames), "Yield", "Impurity 210 nm"]);
            testCase.verifyEqual(back.RunID, sheet.RunID);
            testCase.verifyEqual(back.pH, sheet.pH, AbsTol=1e-12);
            testCase.verifyTrue(all(ismissing(back.Yield)));
            testCase.verifyTrue(all(ismissing(back.("Impurity 210 nm"))));
        end
        function wrongResultNamesAreRefused(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            plan = patworks.doe.design(doetest.processSchema());
            file = fullfile(folder, 'plan.csv');
            wrong = {"pH", "RunID", ["Yield", "Yield"], "", string(missing), "Row", "Properties", ...
                string(repmat('y', 1, namelengthmax + 1)), ["a", "b"; "c", "d"]};
            for k = 1:numel(wrong)
                testCase.verifyError(@() patworks.doe.exportPlan(plan, file, ResponseNames=wrong{k}), ...
                    'patworks:doe:ResultColumns');
            end
            testCase.verifyError(@() patworks.doe.exportPlan(plan, fullfile(folder, 'plan.json'), ...
                ResponseNames="Yield"), 'patworks:doe:ResultColumns');
            testCase.verifyFalse(isfile(file) || isfile(fullfile(folder, 'plan.json')));
        end

        % --- Power with whole plots and blocks ------------------------------
        function structuredPowerMatchesReference(testCase, PowerCase)
            item = testCase.Reference.Power(PowerCase);
            names = ["A", "B", "C"];
            settings = {};
            if ~isempty(item.WholePlots)
                settings = {'HardToChange', "A", 'WholePlots', item.WholePlots, ...
                    'WholePlotVarianceRatio', item.Ratio};
            end
            if ~isempty(item.Blocks)
                settings = [settings, {'Blocks', item.Blocks, 'BlockEffects', "fixed"}];
            end
            plan = patworks.doe.design(patworks.doe.FactorSchema(names), 'Family', "i-optimal", ...
                'Model', "quadratic", 'NumRuns', size(item.CodedRuns, 1), 'ForcedRuns', ...
                array2table(item.CodedRuns, VariableNames=cellstr(names)), settings{:});
            testCase.assertEqual(plan.CodedRuns{:, :}, item.CodedRuns, AbsTol=1e-14);
            result = testCase.verifyWarningFree(@() patworks.doe.designPower(plan, ...
                EffectSize=item.Terms(1).EffectSize));
            result = result([item.Terms.Column], :);     % the intercept is column 0
            testCase.verifyEqual(result.DFE, [item.Terms.DFE].', RelTol=1e-8);
            testCase.verifyEqual(result.Noncentrality, [item.Terms.Noncentrality].', RelTol=1e-8);
            testCase.verifyEqual(result.Power, [item.Terms.Power].', RelTol=1e-8);
        end
        function hardCategoryIsTestedBetweenWholePlots(testCase)
            % Three labels in 7 whole plots of 3 runs: 7-3 degrees of freedom
            % for the labels. The least favorable pair has 2 plots each, so the
            % difference has the variance (1+1/3)*(1/2+1/2).
            labels = ["a"; "b"; "c"; "a"; "b"; "c"; "a"];
            plots = repelem((1:7).', 3);
            schema = patworks.doe.FactorSchema(["Label", "x"], Types=["categorical", "continuous"], ...
                Bounds=[NaN NaN; -1 1], Levels={["a", "b", "c"], []});
            plan = struct('Schema', schema, 'PhysicalRuns', table(labels(plots), ...
                repmat([-1; 0; 1], 7, 1), VariableNames={'Label', 'x'}), ...
                'Model', "interactions", 'Terms', [], 'Blocks', ones(21, 1), 'WholePlots', plots);
            plan.ErrorStructure = struct('Structured', true, 'WholePlotVarianceRatio', 1, ...
                'BlockEffects', "none", 'BlockVarianceRatio', 0);
            result = patworks.doe.designPower(plan, EffectSize=4);
            testCase.verifyEqual(result.Term, ["Label"; "x"; "Label:x"]);
            testCase.verifyEqual(result.DF, [2; 1; 2]);
            testCase.verifyEqual(result.DFE, [4; 11; 11], RelTol=1e-8);
            testCase.verifyEqual(result.Noncentrality, [12; 54; 32], RelTol=1e-8);
            testCase.verifyEqual(result.Power, ...
                [0.5402410313490149; 0.9999984083211338; 0.9947571749339927], RelTol=1e-8);
        end
        function detectableEffectHasTheTargetPower(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2, ...
                HardToChange="Temperature", WholePlots=[1; 2; 1; 2; 3; 4; 3; 4], ...
                WholePlotVarianceRatio=2);
            result = patworks.doe.designPower(plan, ResidualSD=0.5, EffectSize=1);
            again = patworks.doe.designPower(plan, ResidualSD=0.5, ...
                EffectSize=result.DetectableEffect);
            testCase.verifyEqual(again.Power, [0.8; 0.8], AbsTol=1e-8);
            testCase.verifyGreaterThan(result.DetectableEffect(1), 2*result.DetectableEffect(2));
            % The same effects as coefficients: half a change over the bounds.
            planned = patworks.doe.designPower(plan, ResidualSD=0.5, Coefficients=[3 .5 .5]);
            testCase.verifyEqual(planned.Noncentrality, result.Noncentrality, RelTol=1e-10);
            testCase.verifyEqual(planned.Power, result.Power, RelTol=1e-10);
        end
        function varianceWithoutDegreesOfFreedomHasNoPower(testCase)
            % One whole plot per setting: nothing estimates their variance.
            plan = testCase.verifyWarning(@() patworks.doe.design(doetest.processSchema(), ...
                Replicates=2, HardToChange="Temperature", WholePlots=repmat([1; 2], 4, 1)), ...
                'patworks:doe:ErrorDegreesOfFreedom');
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Noncentrality, [1.6; 8], RelTol=1e-10);
            testCase.verifyEqual(result{:, ["DFE", "Power", "DetectableEffect"]}, NaN(2, 3));
        end

        % --- Shared helpers -------------------------------------------------
        function mixturesAreClosed(testCase)
            schema = doetest.mixtureSchema();
            closed = @(fixed) patworks.doe.internal.closeMixtures(schema, ...
                {[.2; .6; .9], fixed*ones(3, 1), []}, 1, struct('Ethanol', fixed), 3);
            [columns, feasible] = closed(.3);
            testCase.verifyEqual(columns{2}, [.3; .3; .3]);
            testCase.verifyEqual(columns{3}, [.5; .1; -.2], AbsTol=1e-14);
            testCase.verifyEqual(feasible, [true; true; false]);
            [columns, feasible] = patworks.doe.internal.closeMixtures(schema, ...
                {[.2; .6; .9], [], []}, 1, [], 3);
            testCase.verifyEqual([columns{:}], [.2 .4 .4; .6 .2 .2; .9 .05 .05], AbsTol=1e-14);
            testCase.verifyEqual(feasible, true(3, 1));
            % Factors that are no parts of a mixture stay as they are.
            [columns, feasible] = patworks.doe.internal.closeMixtures( ...
                doetest.processSchema(), {[1; 2], []}, 1, [], 2);
            testCase.verifyEqual(columns, {[1; 2], []});
            testCase.verifyEqual(feasible, [true; true]);
        end
        function termsAreExpandedWithoutTables(testCase)
            schema = patworks.doe.FactorSchema(["x", "Label"], Types=["continuous", "categorical"], ...
                Bounds=[0 4; NaN NaN], Levels={[], ["a", "b", "c"]});
            runs = table([0; 3], ["a"; "c"], VariableNames={'x', 'Label'});
            info = modelOf(schema, "interactions");
            testCase.verifyEqual(info.TermNames, ["Intercept", "x", "Label=b", "Label=c", ...
                "x:Label=b", "x:Label=c"]);
            codes = [-1 1; .5 3];
            coded = schema.encode(runs);
            testCase.verifyEqual(coded{:, :}, codes);
            matrix = patworks.doe.internal.expandTerms(schema, codes, info.Terms);
            testCase.verifyEqual(matrix, [1 -1 0 0 0 0; 1 .5 0 1 0 .5]);
            testCase.verifyEqual(patworks.doe.modelMatrix(schema, runs, Model="interactions"), matrix);
            matrix = patworks.doe.internal.expandTerms(schema, codes, info.Terms, "effect");
            testCase.verifyEqual(matrix, [1 -1 -1 -1 1 1; 1 .5 0 1 0 .5]);
            testCase.verifyEqual(patworks.doe.modelMatrix(schema, runs, Model="interactions", ...
                CategoryCoding="effect"), matrix);
            schema = doetest.mixtureSchema();
            info = modelOf(schema, "quadratic");
            testCase.verifyEqual(info.DroppedMixtureFactors, "Acetone");
            testCase.verifyEqual(patworks.doe.internal.expandTerms(schema, [.5 .25 .25], info.Terms), ...
                [1 .5 .25 .125 .25 .0625]);
            testCase.verifySize(patworks.doe.internal.expandTerms(schema, zeros(0, 3), info.Terms), [0 6]);
        end
        function tableRunsAreTheRunsOfThePlan(testCase, ProcessFamily)
            schema = patworks.doe.FactorSchema(["A", "B", "C"], Bounds=[0 10; -1 1; 20 80]);
            generators = "";
            if ProcessFamily == "fractional-factorial", generators = "a b ab"; end
            [settings, reason, ~, problem] = patworks.doe.internal.tableRuns(schema, ...
                ProcessFamily, generators);
            testCase.verifyEqual(reason, "");
            testCase.verifyEmpty(problem);
            plan = patworks.doe.design(schema, Family=ProcessFamily, Generators=generators);
            testCase.verifyEqual(settings{:, :}, plan.PhysicalRuns{:, :});
            testCase.verifyEqual(settings.Properties.VariableNames, {'A', 'B', 'C'});
        end
        function tableRunsSayWhyTheyCannot(testCase)
            mixture = doetest.mixtureSchema();
            settings = patworks.doe.internal.tableRuns(mixture, "mixture", "");
            plan = patworks.doe.design(mixture, Family="mixture");
            testCase.verifyEqual(settings{:, :}, plan.PhysicalRuns{:, :});
            for family = ["full-factorial", "plackett-burman", "definitive-screening", ...
                    "central-composite", "box-behnken", "latin-hypercube"]
                [settings, reason, ~, problem] = ...
                    patworks.doe.internal.tableRuns(mixture, family, "");
                testCase.verifySize(settings, [0 3]);
                testCase.verifyGreaterThan(strlength(reason), 0);
                testCase.verifyEqual(string(problem.message), reason);
                testCase.verifyEqual(problem.identifier, 'patworks:doe:UnsupportedFamily');
            end
            % With one output, and in design, the reason is an error.
            testCase.verifyError(@() patworks.doe.internal.tableRuns(mixture, "box-behnken", ""), ...
                'patworks:doe:UnsupportedFamily');
            testCase.verifyError(@() patworks.doe.design(mixture, Family="box-behnken"), ...
                'patworks:doe:UnsupportedFamily');
            [~, reason] = patworks.doe.internal.tableRuns(doetest.processSchema(), ...
                "full-factorial", "", MaxCandidates=3);
            testCase.verifySubstring(char(reason), 'MaxCandidates');
        end
    end
end

function plan = searchedPlan(settings, progressFcn)
    % 8 runs for the 6 terms of a quadratic model in two factors.
    plan = patworks.doe.design(doetest.processSchema(), 'Model', "quadratic", 'NumRuns', 8, ...
        'NumStarts', 4, 'Seed', 7, 'ProgressFcn', progressFcn, settings{:});
end

function stop = record(log, info)
    log(double(log.Count) + 1) = info;       % a handle: the caller reads it
    stop = false;
end

function info = modelOf(schema, model)
    runs = schema.decode(array2table(zeros(0, numel(schema.Names)), ...
        VariableNames=cellstr(schema.Names)));
    [~, info] = patworks.doe.modelMatrix(schema, runs, Model=model);
end

function [model, names] = exampleModel(example)
    names = reshape(cellstr(example.FactorNames), 1, []);
    schema = patworks.doe.FactorSchema(string(names), Bounds=example.Bounds);
    model = patworks.doe.fitResponseSurface(schema, ...
        array2table(example.PhysicalRuns, VariableNames=names), example.Responses, Model="quadratic");
end

function verifySameOutputs(testCase, first, second)
    a = cell(1, 4); b = cell(1, 4);
    [a{:}] = first(); [b{:}] = second();
    testCase.verifyEqual(a, b);
end
