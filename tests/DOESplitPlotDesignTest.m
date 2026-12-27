classdef DOESplitPlotDesignTest < matlab.unittest.TestCase
    %DOESplitPlotDesignTest - Check plans with whole plots and block effects
    %   Expected values are those printed by Jones and Goos (2012), closed
    %   forms, an independent Python search, or the information matrix computed
    %   in the test from the definition of the error structure.
    properties (TestParameter)
        Published = {'T2:D', 'T2:I', 'T4:I', 'T4:II', 'T4:III', 'T4:IV', 'T8:D', 'T8:I', ...
            'T10:D', 'T10:I'}
        Family = {'d-optimal', 'i-optimal'}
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
        % --- Published and known optima ------------------------------------
        function reproducesPublishedSplitPlotDesigns(testCase)
            % Jones and Goos (2012), Table 2. The coded plan does not depend on
            % the bounds, also when they are narrow and far from zero.
            for low = [20 3000]
                schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[low low+10; 4 8]);
                call = @(family) patworks.doe.design(schema, Family=family, Model="quadratic", ...
                    NumRuns=20, HardToChange="Temperature", NumWholePlots=4, Seed=1);
                plan = testCase.verifyWarningFree(@() call("d-optimal"));
                testCase.verifyEqual(plan.Diagnostics.LogDetInformation, 7.895229074712532, AbsTol=1e-8);
                testCase.verifyEqual(plan.Provenance.Search.CriterionValue, 7.895229074712532, AbsTol=1e-8);
                testCase.verifyEqual(plan.Provenance.Engine, "native:structured-exchange");
                testCase.verifyEqual(plan.WholePlots, repelem((1:4).', 5));
                plan = call("i-optimal");
                testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, ...
                    0.7174444444444444, AbsTol=1e-8);
                testCase.verifyEqual(sum(all(abs(plan.CodedRuns{:, :}) < 1e-9, 2)), 6);
                testCase.verifyEqual([plan.Diagnostics.WholePlotDegreesOfFreedom, ...
                    plan.Diagnostics.RunDegreesOfFreedom], [1 13]);
                testCase.verifyFalse(plan.Provenance.AlgorithmSettings.AvoidDuplicates);
            end
        end
        function atLeastAsGoodAsPublished(testCase)
            schema = patworks.doe.FactorSchema("X" + (1:3));
            call = @(family) patworks.doe.design(schema, Family=family, Model="quadratic", ...
                NumRuns=28, HardToChange="X1", NumWholePlots=7, NumStarts=30, Seed=1);
            plan = call("d-optimal");
            testCase.verifyGreaterThanOrEqual(plan.Diagnostics.LogDetInformation, ...
                20.59362 + 10*log(0.995));
            plan = call("i-optimal");
            testCase.verifyLessThanOrEqual(plan.Diagnostics.AveragePredictionVariance, 0.50770/0.99);
        end
        function diagnosticsOfPublishedDesigns(testCase, Published)
            % Every run is given, so that nothing is searched.
            reference = doetest.structuredReference();
            item = reference.Published([reference.Published.Name] == Published);
            names = "X" + (1:size(item.Runs, 2));
            spread = splitapply(@(rows) max(rows, [], 1) - min(rows, [], 1), item.Runs, item.WholePlot);
            hard = names(all(spread == 0, 1));
            for row = 1:3
                plan = patworks.doe.design(patworks.doe.FactorSchema(names), Family="i-optimal", ...
                    Model="quadratic", NumRuns=size(item.Runs, 1), ...
                    ForcedRuns=array2table(item.Runs, VariableNames=cellstr(names)), ...
                    HardToChange=hard, WholePlots=item.WholePlot, ...
                    WholePlotVarianceRatio=item.Values(row, 1));
                testCase.verifyEqual(plan.Provenance.Engine, "native:fixed-runs");
                testCase.verifyEqual(plan.Diagnostics.LogDetInformation, item.Values(row, 2), RelTol=1e-9);
                testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, ...
                    item.Values(row, 3), RelTol=1e-9);
                testCase.verifyEqual(plan.ErrorStructure.WholePlotVarianceRatio, item.Values(row, 1));
                if Published == "T2:D" && row == 2       % printed in Table 3
                    testCase.verifyEqual(plan.Diagnostics.RelativeStandardError(2:6).^2, ...
                        [.45 .075 .092 1.665 .279], AbsTol=6e-4);
                end
            end
        end
        function diagnosticsClosedForm(testCase)
            % A 2-by-2 factorial run twice; every whole plot holds one
            % temperature and both pH values. With V = I + ones(2) in a plot the
            % information is 8/3 for the constant and Temperature and 8 for pH.
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2, ...
                HardToChange="Temperature", WholePlots=[1 2 1 2 3 4 3 4]);
            info = plan.Diagnostics;
            testCase.verifyEqual(info.LogDetInformation, log(512/9), AbsTol=1e-12);
            testCase.verifyEqual(info.DEfficiency, (512/9)^(1/3)/8, AbsTol=1e-12);
            testCase.verifyEqual(info.DEfficiency, 0.4807498568, AbsTol=1e-9);
            testCase.verifyEqual(info.AveragePredictionVariance, 13/24, AbsTol=1e-12);
            testCase.verifyEqual(info.MaxPredictionVariance, 7/8, AbsTol=1e-12);
            testCase.verifyEqual(info.GEfficiency, 3/7, AbsTol=1e-12);
            testCase.verifyEqual(info.RelativeStandardError, sqrt([3/8 3/8 1/8]), AbsTol=1e-12);
            testCase.verifyEqual(info.Leverage, repmat(7/8, 8, 1), AbsTol=1e-12);
            testCase.verifyEqual(info.WholePlotDegreesOfFreedom, 2);
            testCase.verifyEqual(info.RunDegreesOfFreedom, 3);
            testCase.verifyEqual(info.BlockDegreesOfFreedom, NaN);
            testCase.verifyEqual(info.ResidualDegreesOfFreedom, 5);
            testCase.verifyEqual(info.ErrorStructure, struct('Structured', true, ...
                'WholePlotVarianceRatio', 1, 'BlockEffects', "none", 'BlockVarianceRatio', 0));
            testCase.verifyTrue(contains(info.Scope, "whole plots"));
            testCase.verifyTrue(isequaln(patworks.doe.diagnostics(plan), info));
        end
        function blocksInTheCriterion(testCase)
            % Four blocks of two runs, both factors balanced in every block.
            schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[20 80; 4 8], ...
                Levels={[20 80], [4 8]});
            call = @(family, effects) patworks.doe.design(schema, Family=family, NumRuns=8, ...
                Blocks=repelem((1:4).', 2), BlockEffects=effects, Seed=1);
            plan = call("d-optimal", "fixed");
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, log(512), AbsTol=1e-9);
            testCase.verifyEqual(plan.Diagnostics.ResidualDegreesOfFreedom, 2);
            testCase.verifyEqual(plan.Diagnostics.RunDegreesOfFreedom, 2);
            testCase.verifyEqual(plan.Diagnostics.BlockDegreesOfFreedom, NaN);
            testCase.verifyEmpty(plan.WholePlots);
            testCase.verifyEqual(plan.ErrorStructure.WholePlotVarianceRatio, 0);
            plan = call("i-optimal", "fixed");
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, 5/24, AbsTol=1e-10);
            plan = call("d-optimal", "random");
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, log(512/3), AbsTol=1e-9);
            testCase.verifyEqual([plan.Diagnostics.BlockDegreesOfFreedom, ...
                plan.Diagnostics.RunDegreesOfFreedom], [3 2]);
        end
        function diagnosticsFollowTheDefinition(testCase, Family)
            % Whole plots nested in blocks, uneven sizes and other ratios.
            schema = patworks.doe.FactorSchema("X" + (1:3));
            for effects = ["fixed", "random"]
                plan = patworks.doe.design(schema, Family=Family, Model="quadratic", NumRuns=25, ...
                    HardToChange="X1", NumWholePlots=9, WholePlotVarianceRatio=2.5, ...
                    Blocks=repelem(["a"; "b"; "c"], [9; 9; 7]), BlockEffects=effects, ...
                    BlockVarianceRatio=1 + 2*double(effects == "random"), NumStarts=3, Seed=5);
                M = informationOf(plan);
                testCase.verifyEqual(plan.Diagnostics.LogDetInformation, log(det(M)), AbsTol=1e-8);
                testCase.verifyEqual(plan.Diagnostics.RelativeStandardError, ...
                    sqrt(diag(inv(M))).', RelTol=1e-8);
                testCase.verifyEqual(plan.ErrorStructure.BlockVarianceRatio, ...
                    3*double(effects == "random"));
                verifyWholePlots(testCase, plan, "X1");
            end
        end

        % --- Whole plots and execution order -------------------------------
        function wholePlotsStayTogether(testCase, Family)
            blocks = repelem(["day 1"; "day 2"], 12);
            plan = patworks.doe.design(patworks.doe.FactorSchema("X" + (1:3)), Family=Family, ...
                Model="quadratic", NumRuns=24, HardToChange="X1", NumWholePlots=8, ...
                Blocks=blocks, BlockEffects="fixed", NumStarts=3, Seed=3);
            verifyWholePlots(testCase, plan, "X1");
            testCase.verifyEqual(plan.WholePlots, repelem((1:8).', 3));
            testCase.verifyEqual(plan.Blocks, blocks);
            testCase.verifyEqual(plan.Diagnostics.WholePlotDegreesOfFreedom, 4);
            sheet = patworks.doe.planRunSheet(plan);
            testCase.verifyEqual(string(sheet.Properties.VariableNames(1:3)), ...
                ["RunID", "Block", "WholePlot"]);
            testCase.verifyEqual(sheet.WholePlot, plan.WholePlots(plan.RunOrder));
            testCase.verifyNumElements(sheet.Properties.VariableUnits, 11);
            testCase.verifyTrue(contains(plan.Provenance.RandomizationScope, "Whole plots randomized"));
        end
        function orderWithoutRandomization(testCase)
            % Runs of one whole plot lie apart in standard order: the forced run
            % is first and the center runs are last.
            schema = doetest.processSchema(); blocks = repelem([2; 1], 10);
            forced = processRuns([20 8]);
            call = @(varargin) patworks.doe.design(schema, 'Family', "d-optimal", 'Model', "quadratic", ...
                'NumRuns', 20, 'CenterPoints', 2, 'ForcedRuns', forced, 'Blocks', blocks, ...
                'HardToChange', "Temperature", 'Seed', 1, 'Randomize', false, varargin{:});
            plan = call('NumWholePlots', 6);
            labelled = call('WholePlots', plan.WholePlots);
            testCase.verifyEqual(labelled.PhysicalRuns, plan.PhysicalRuns);
            testCase.verifyEqual(labelled.RunOrder, plan.RunOrder);
            testCase.verifyEqual(plan.RunOrder, [(1:10).'; 11; 12; 19; 20; (13:18).']);
            verifyWholePlots(testCase, plan, "Temperature");
            for w = 1:6
                testCase.verifyTrue(issorted(plan.RunOrder(plan.WholePlots(plan.RunOrder) == w)));
            end
            testCase.verifyTrue(startsWith(plan.Provenance.RandomizationScope, "Not randomized"));
            % Without a structure the standard order stays, and the labels of
            % the settings would be false.
            plan = call('AvoidDuplicates', false);
            testCase.verifyEqual(plan.RunOrder, (1:20).');
            testCase.verifyEmpty(plan.WholePlots);
        end
        function unevenPlots(testCase)
            assign = @(count, blocks) patworks.doe.internal.assignWholePlots( ...
                count, blocks, zeros(0, 1), zeros(0, 1));
            sizes = @(plots) accumarray(plots, 1).';
            testCase.verifyEqual(sizes(assign(8, ones(22, 1))), [3 3 3 3 3 3 2 2]);
            testCase.verifyEqual(sizes(assign(8, repelem([1; 2], [10; 2]))), [2 2 2 2 1 1 1 1]);
            testCase.verifyEqual(sizes(assign(8, repelem([1; 2], [20; 12]))), repmat(4, 1, 8));
            testCase.verifyEqual(sizes(assign(5, repelem([1; 2], [10; 6]))), [4 3 3 3 3]);
            % Blocks whose runs alternate.
            plots = assign(4, repmat([1; 2], 4, 1));
            testCase.verifyEqual(plots, [1; 3; 1; 3; 2; 4; 2; 4]);
            testCase.verifyEqual(assign(6, ones(6, 1)), (1:6).');
        end
        function fixedRunsShareWholePlots(testCase)
            assign = @(count, rows, codes) patworks.doe.internal.assignWholePlots( ...
                count, ones(9, 1), rows, codes);
            % Settings 0, 1, 0, 0, 0 in whole plots of three.
            testCase.verifyEqual(assign(3, [1; 2; 3; 8; 9], [0; 1; 0; 0; 0]), ...
                [1; 2; 1; 2; 2; 3; 3; 1; 3]);
            testCase.verifyEqual(assign(3, [1; 2], [0 1; 0 1 + 1e-12]), [1; 1; 1; 2; 2; 2; 3; 3; 3]);
            testCase.verifyError(@() assign(3, (1:4).', (1:4).'), 'patworks:doe:WholePlots');
        end
        function forcedAndCenterRunsFillPlots(testCase, Family)
            % No candidate has 35 degC; the whole plot of the forced run does.
            plan = patworks.doe.design(doetest.processSchema(), Family=Family, Model="quadratic", ...
                NumRuns=16, HardToChange="Temperature", NumWholePlots=5, CenterPoints=2, ...
                ForcedRuns=processRuns([35 7]), Seed=1);
            verifyWholePlots(testCase, plan, "Temperature");
            testCase.verifyEqual(plan.PhysicalRuns{1, :}, [35 7], AbsTol=1e-12);
            first = plan.WholePlots == 1;
            testCase.verifyEqual(sum(first), 4);
            testCase.verifyEqual(plan.PhysicalRuns.Temperature(first), repmat(35, 4, 1), AbsTol=1e-12);
            testCase.verifyTrue(all(abs(plan.PhysicalRuns.Temperature(~first) - 35) > 1));
            testCase.verifyEqual(plan.WholePlots(15:16), [2; 2]);
            testCase.verifyEqual(plan.RunTypes, ["forced"; repmat("design", 13, 1); "center"; "center"]);
            testCase.verifyEqual(plan.Provenance.AssumedForcedWholePlots, 1);
            % The added candidates have no number.
            chosen = plan.Provenance.SelectedCandidateIndices;
            testCase.verifyEqual(find(chosen == 0), (1:3).');
            testCase.verifyEqual(plan.Provenance.CandidateCount, 9);
            expected = [7.136801997270544, 0.7090671319820036];     % independent Python search
            actual = [plan.Diagnostics.LogDetInformation, plan.Diagnostics.AveragePredictionVariance];
            k = 1 + double(string(Family) == "i-optimal");
            testCase.verifyEqual(actual(k), expected(k), RelTol=1e-8);
        end
        function augmentationKeepsTheTruePlots(testCase, Family)
            % Twenty old runs in five whole plots, two of them at each end of
            % the range, and twelve new runs in three whole plots.
            sizes = [4; 4; 4; 3; 5];
            old = processRuns([repelem([20; 80; 20; 80; 50], sizes), ...
                6 + 2*[repmat([-1; -.3; .3; 1], 3, 1); -1; 0; 1; -1; -.5; 0; .5; 1]]);
            labels = [repelem((1:5).', sizes); repelem((6:8).', 4)];
            plan = patworks.doe.design(doetest.processSchema(), Family=Family, Model="quadratic", ...
                NumRuns=32, ForcedRuns=old, HardToChange="Temperature", WholePlots=labels, ...
                Blocks=repelem([1; 2], [20; 12]), BlockEffects="fixed", Seed=1);
            testCase.verifyEqual(plan.WholePlots, labels);
            testCase.verifyEqual(plan.PhysicalRuns{1:20, :}, old{:, :}, AbsTol=1e-12);
            verifyWholePlots(testCase, plan, "Temperature");
            testCase.verifyEqual(plan.Diagnostics.WholePlotDegreesOfFreedom, 4);
            testCase.verifyEmpty(plan.Provenance.AssumedForcedWholePlots);
            if string(Family) == "d-optimal"
                testCase.verifyEqual(plan.Diagnostics.LogDetInformation, 11.0027068480, AbsTol=1e-8);
            else
                testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, ...
                    0.4360965455, AbsTol=1e-8);
            end
        end
        function forcedRunsMayFillTheBudget(testCase)
            % Nothing is left to search; the runs only get their whole plots.
            runs = processRuns(repmat([20 4; 20 8; 80 4; 80 8], 2, 1));
            plan = patworks.doe.design(doetest.processSchema(), Family="d-optimal", NumRuns=8, ...
                ForcedRuns=runs, HardToChange="Temperature", NumWholePlots=4);
            testCase.verifyEqual(plan.Provenance.Engine, "native:fixed-runs");
            testCase.verifyEqual(plan.WholePlots, repelem((1:4).', 2));
            testCase.verifyEqual(plan.Provenance.AssumedForcedWholePlots, plan.WholePlots);
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, log(512/9), AbsTol=1e-12);
        end
        function labelsOfAnyKindAreNumbered(testCase)
            plain = patworks.doe.design(doetest.processSchema(), Replicates=2);
            for kind = 1:3
                labels = ["w9"; "w2"; "w9"; "w2"; "w5"; "w1"; "w5"; "w1"];
                if kind == 2, labels = cellstr(labels); elseif kind == 3, labels = categorical(labels); end
                plan = patworks.doe.design(doetest.processSchema(), Replicates=2, ...
                    HardToChange="Temperature", WholePlots=labels);
                testCase.verifyEqual(plan.WholePlots, [1; 2; 1; 2; 3; 4; 3; 4]);
                testCase.verifyEqual(plan.PhysicalRuns, plain.PhysicalRuns);
            end
        end

        % --- Other factors and families ------------------------------------
        function categoricalHardFactor(testCase, Family)
            schema = patworks.doe.FactorSchema(["Dose", "Column"], ...
                Types=["continuous", "categorical"], Bounds=[0 10; NaN NaN], ...
                Levels={[0 5 10], ["a", "b", "c"]});
            plan = patworks.doe.design(schema, Family=Family, NumRuns=12, ...
                HardToChange="Column", NumWholePlots=6, Seed=1);
            verifyWholePlots(testCase, plan, "Column");
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            testCase.verifyEqual(numel(unique(plan.PhysicalRuns.Column)), 3);
            testCase.verifyEqual(plan.Diagnostics.WholePlotDegreesOfFreedom, 3);
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, log(det(informationOf(plan))), ...
                AbsTol=1e-9);
        end
        function boundedMixturePartIsHardToChange(testCase, Family)
            % Vertices and centroids carry rounding errors, and the center of
            % the region is no candidate.
            schema = patworks.doe.FactorSchema(["A", "B", "C"], Types=repmat("mixture", 1, 3), ...
                Bounds=[.2 .8; 0 .8; 0 .8]);
            plan = patworks.doe.design(schema, Family=Family, Model="quadratic", NumRuns=20, ...
                HardToChange="A", NumWholePlots=6, CenterPoints=2, NumStarts=5, Seed=1);
            verifyWholePlots(testCase, plan, "A");
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            testCase.verifyEqual(plan.Provenance.MixturePoints, "vertices+edges+faces");
            runs = plan.PhysicalRuns{:, :};
            testCase.verifyEqual(sum(runs, 2), ones(20, 1), AbsTol=1e-10);
            testCase.verifyEqual(runs(plan.WholePlots == 1, 1), ...
                repmat(.2 + .8*.6/2.2, 4, 1), AbsTol=1e-12);
            testCase.verifyEqual(plan.WholePlots(19:20), [1; 1]);
            testCase.verifyEqual(plan.Diagnostics.WholePlotDegreesOfFreedom, 3);
        end
        function hardMixturePartScalesTheOthers(testCase)
            % Candidates for a decided run with A = 0.35: the ratio B to C of
            % every lattice point is kept.
            schema = patworks.doe.FactorSchema(["A", "B", "C"], Types=repmat("mixture", 1, 3), ...
                Bounds=[.2 .8; 0 .6; 0 .8]);
            [groups, candidates] = groupsOf(schema, "A", [.35 .3 .35], @(runs) true(height(runs), 1));
            added = groups.Runs{groups.Index == 0, :};
            ratio = candidates.Runs.B./(candidates.Runs.B + candidates.Runs.C);
            expected = unique(round(.65*ratio, 9));
            expected = expected(expected <= .6 & .65 - expected <= .8);
            testCase.verifyEqual(sort(added(:, 2)), expected, AbsTol=1e-8);
            testCase.verifyEqual(sum(added, 2), ones(size(added, 1), 1), AbsTol=1e-12);
            testCase.verifyEqual(added(:, 1), repmat(.35, size(added, 1), 1));
            number = max(groups.HardGroup);
            testCase.verifyEqual(find(groups.HardGroup == number), find(groups.Index == 0));
            testCase.verifyEqual(groups.PinnedGroup, [number; 0]);
            testCase.verifyEqual(groups.EligibleGroups, (1:number - 1).');
            testCase.verifyEqual(size(groups.Matrix, 1), height(groups.Runs));
            testCase.verifyEqual(groups.Matrix(end, :), ...
                patworks.doe.modelMatrix(schema, groups.Runs(end, :)));
            % A decided run with a candidate's setting needs no more of them.
            groups = groupsOf(schema, "A", [.4 .25 .35], @(runs) true(height(runs), 1));
            testCase.verifyTrue(all(groups.Index > 0));
            testCase.verifyEqual(groups.Runs.A(groups.HardGroup == groups.PinnedGroup(1)), ...
                repmat(.4, nnz(groups.HardGroup == groups.PinnedGroup(1)), 1), AbsTol=1e-12);
        end
        function easySettingsAreComparable(testCase)
            % Two labels are one unit apart, as far as -1 and 0 of a dose.
            schema = patworks.doe.FactorSchema(["Oven", "Dose", "Column"], ...
                Types=["continuous", "continuous", "categorical"], Bounds=[-1 1; -1 1; NaN NaN], ...
                Levels={[], [], ["a", "b", "c"]});
            groups = groupsOf(schema, "Oven", {0, 0, "b"}, @(runs) true(height(runs), 1));
            testCase.verifySize(groups.SoftSettings, [27 4]);
            distance = @(i, j) norm(groups.SoftSettings(i, :) - groups.SoftSettings(j, :));
            testCase.verifyEqual([distance(1, 4), distance(1, 10), distance(1, 19)], [1 1 1], AbsTol=1e-12);
            testCase.verifyEqual(distance(1, 2), 0);
            testCase.verifyEqual(groups.HardGroup, repmat((1:3).', 9, 1));
            testCase.verifyEqual(groups.NumHardTerms, 2);
        end
        function constraintHoldsForAddedCandidates(testCase)
            keep = @(runs) ~(runs.Temperature > 70 & runs.pH > 7) & ...
                ~(runs.Temperature > 30 & runs.Temperature < 40 & runs.pH > 7.5);
            call = @(constraint) patworks.doe.design(doetest.processSchema(), Family="d-optimal", ...
                Model="quadratic", NumRuns=18, HardToChange="Temperature", NumWholePlots=6, ...
                ForcedRuns=processRuns([35 7]), ConstraintFcn=constraint, Seed=2);
            plan = call(keep);
            testCase.verifyTrue(all(keep(plan.PhysicalRuns)));
            verifyWholePlots(testCase, plan, "Temperature");
            testCase.verifyEqual(plan.PhysicalRuns.Temperature(1:3), [35; 35; 35], AbsTol=1e-12);
            % Only the forced run itself is feasible at its temperature.
            message = messageOf(testCase, @() call(@(runs) abs(runs.Temperature - 35) > 1 | ...
                abs(runs.pH - 7) < 1e-6), "patworks:doe:WholePlots");
            testCase.verifyTrue(contains(message, "a forced run"));
        end
        function screeningFamiliesTakeLabels(testCase)
            % The labels do not change the runs, only their order and Diagnostics.
            schema = patworks.doe.FactorSchema("X" + (1:5));
            for family = ["plackett-burman", "definitive-screening", "full-factorial"]
                plain = patworks.doe.design(schema, Family=family);
                labels = twoPlotsPerSetting(plain.CodedRuns.X2);
                plan = testCase.verifyWarningFree(@() patworks.doe.design(schema, Family=family, ...
                    HardToChange="X2", WholePlots=labels, WholePlotVarianceRatio=2));
                testCase.verifyEqual(plan.PhysicalRuns, plain.PhysicalRuns, family);
                verifyWholePlots(testCase, plan, "X2");
                testCase.verifyEqual(plan.Diagnostics.LogDetInformation, ...
                    log(det(informationOf(plan))), family, AbsTol=1e-9);
                X = patworks.doe.modelMatrix(schema, plan.PhysicalRuns);
                Z = double(plan.WholePlots == 1:max(plan.WholePlots));
                testCase.verifyEqual([plan.Diagnostics.WholePlotDegreesOfFreedom, ...
                    plan.Diagnostics.RunDegreesOfFreedom], ...
                    [rank([X Z]) - rank(X), size(X, 1) - rank([X Z])], family);
                testCase.verifyFalse(startsWith(plan.Provenance.Engine, "native:structured"));
                testCase.verifyError(@() patworks.doe.design(schema, Family=family, ...
                    HardToChange="X2", NumWholePlots=4), 'patworks:doe:WholePlots', family);
                testCase.verifyError(@() patworks.doe.design(schema, Family=family, ...
                    HardToChange="X3", WholePlots=labels), 'patworks:doe:WholePlots', family);
            end
        end
        function hypercubeHasNoWholePlots(testCase)
            schema = patworks.doe.FactorSchema("X" + (1:3)); blocks = repelem((1:3).', 4);
            for criterion = ["random", "maximin"]
                call = @(varargin) patworks.doe.design(schema, 'Family', "latin-hypercube", ...
                    'HypercubeCriterion', criterion, 'NumRuns', 12, 'NumStarts', 2, varargin{:});
                message = messageOf(testCase, @() call('HardToChange', "X1", ...
                    'WholePlots', repelem((1:6).', 2)), "patworks:doe:WholePlots");
                testCase.verifyTrue(contains(message, "Latin hypercube"));
                testCase.verifyError(@() call('HardToChange', "X1", 'NumWholePlots', 6), ...
                    'patworks:doe:WholePlots');
                % Block effects leave the runs as they are.
                plain = call(); plan = call('Blocks', blocks, 'BlockEffects', "fixed");
                testCase.verifyEqual(plan.PhysicalRuns, plain.PhysicalRuns);
                testCase.verifyEqual(plan.Diagnostics.ResidualDegreesOfFreedom, 12 - 4 - 2);
                testCase.verifyEqual(plan.Diagnostics.LogDetInformation, ...
                    log(det(informationOf(plan))), AbsTol=1e-9);
                testCase.verifyEqual(patworks.doe.planRunSheet(plan).Block, blocks);
            end
        end

        % --- Calls without a structure -------------------------------------
        function existingCallsAreUnchanged(testCase)
            schema = doetest.processSchema(); blocks = [1; 1; 1; 1; 2; 2; 2; 2];
            plan = patworks.doe.design(schema, Family="full-factorial", Replicates=2, ...
                Blocks=blocks, HardToChange="Temperature", Seed=8);
            stream = RandStream('mt19937ar', 'Seed', 8);
            testCase.verifyEqual(plan.RunOrder, orderOf120(plan.CodedRuns.Temperature, blocks, stream));
            testCase.verifyEqual(plan.WholePlots, [1; 2; 1; 2; 3; 4; 3; 4]);
            % Ten starts of a D-optimal search over nine candidates come first.
            call = @(varargin) patworks.doe.design(schema, 'Family', "d-optimal", 'NumRuns', 7, ...
                'Model', "quadratic", 'NumStarts', 10, 'Seed', 8, varargin{:});
            plan = call('HardToChange', "Temperature"); plain = call();
            stream = RandStream('mt19937ar', 'Seed', 8);
            for k = 1:10, rand(stream, 9, 1); end
            testCase.verifyEqual(plan.RunOrder, orderOf120(plan.CodedRuns.Temperature, ones(7, 1), stream));
            testCase.verifyEqual(plan.PhysicalRuns, plain.PhysicalRuns);
            testCase.verifyFalse(plan.ErrorStructure.Structured);
            testCase.verifyTrue(plan.Provenance.AlgorithmSettings.AvoidDuplicates);
            testCase.verifyEqual(plan.Provenance.Engine, "native:modified-fedorov");
            testCase.verifyEmpty(plain.WholePlots);
            testCase.verifyEqual([plain.Diagnostics.WholePlotDegreesOfFreedom, ...
                plain.Diagnostics.RunDegreesOfFreedom], [NaN 1]);
            for name = reshape(string(fieldnames(plain.Diagnostics)), 1, [])
                if any(name == ["WholePlotDegreesOfFreedom", "RunDegreesOfFreedom"]), continue; end
                testCase.verifyTrue(isequaln(plan.Diagnostics.(name), plain.Diagnostics.(name)), name);
            end
        end
        function hardToChangeAloneReportsItsPlots(testCase)
            % One whole plot per temperature: nothing tells its error.
            schema = doetest.processSchema();
            call = @(varargin) patworks.doe.design(schema, 'Replicates', 2, ...
                'HardToChange', "Temperature", varargin{:});
            plan = testCase.verifyWarningFree(@() call());
            testCase.verifyEqual(max(plan.WholePlots), 2);
            testCase.verifyEqual([plan.Diagnostics.WholePlotDegreesOfFreedom, ...
                plan.Diagnostics.RunDegreesOfFreedom], [0 5]);
            z = plan.CodedRuns; noise = .1*sin(2.3*(1:8).');
            message = messageOf(testCase, @() patworks.doe.fitResponseSurface(schema, ...
                plan.PhysicalRuns, 50 + 4*z.Temperature - 2*z.pH + noise, ...
                WholePlots=plan.WholePlots), "patworks:doe:VarianceComponents");
            testCase.verifyTrue(contains(message, "NumWholePlots"));
            % Two blocks that both repeat the settings: four whole plots.
            plan = call('Blocks', repelem([1; 2], 4));
            testCase.verifyEqual(plan.Diagnostics.WholePlotDegreesOfFreedom, 2);
            shift = [.6; -.4; -.7; .5]; z = plan.CodedRuns;
            model = patworks.doe.fitResponseSurface(schema, plan.PhysicalRuns, ...
                50 + 4*z.Temperature - 2*z.pH + shift(plan.WholePlots) + noise, ...
                WholePlots=plan.WholePlots);
            testCase.verifyEqual(model.VarianceComponents.DegreesOfFreedom, [2; 3]);
        end
        function plansOfEarlierVersionsStillWork(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2, HardToChange="pH");
            old = rmfield(plan, {'WholePlots', 'ErrorStructure'});
            testCase.verifyFalse(ismember('WholePlot', ...
                patworks.doe.planRunSheet(old).Properties.VariableNames));
            info = patworks.doe.diagnostics(old);
            testCase.verifyEqual(info.LogDetInformation, plan.Diagnostics.LogDetInformation);
            testCase.verifyEqual(info.WholePlotDegreesOfFreedom, NaN);
            testCase.verifyFalse(info.ErrorStructure.Structured);
            % A factor may have the name of the new column.
            schema = patworks.doe.FactorSchema(["WholePlot", "pH"]);
            plan = patworks.doe.design(schema, HardToChange="WholePlot");
            testCase.verifyEqual(width(patworks.doe.planRunSheet(plan)), 9);
            testCase.verifyError(@() patworks.doe.design(schema, HardToChange="WholePlot", ...
                WholePlots=[1 2 3 4]), 'patworks:doe:FactorNames');
        end

        % --- Rules of the options ------------------------------------------
        function optionRules(testCase)
            schema = doetest.processSchema(); T = {'HardToChange', "Temperature"};
            factorial = @(varargin) patworks.doe.design(schema, varargin{:});
            optimal = @(varargin) patworks.doe.design(schema, 'Family', "d-optimal", ...
                'NumStarts', 1, 'NumRuns', 12, varargin{:});
            days = {'Blocks', repelem([1; 2], 6)};
            rules = { ...
                "WholePlots", @() optimal(T{:}, 'NumWholePlots', 4, 'WholePlots', repelem(1:4, 3)); ...
                "WholePlots", @() optimal('NumWholePlots', 4); ...
                "WholePlots", @() factorial('WholePlots', [1 2 3 4]); ...
                "WholePlots", @() factorial(T{:}, 'NumWholePlots', 4); ...
                "WholePlots", @() optimal(T{:}, days{:}, 'BlockEffects', "fixed"); ...
                "WholePlots", @() optimal(T{:}, 'WholePlotVarianceRatio', 2); ...
                "Blocks", @() optimal('BlockEffects', "fixed"); ...
                "Blocks", @() optimal('Blocks', ones(12, 1), 'BlockEffects', "random"); ...
                "Blocks", @() factorial('Blocks', ones(4, 1), 'BlockEffects', "fixed"); ...
                "Blocks", @() optimal('Blocks', [1 2 3], 'BlockEffects', "fixed"); ...
                "Blocks", @() optimal(days{:}, 'BlockEffects', "fixed", 'BlockVarianceRatio', 2); ...
                "WholePlots", @() factorial(T{:}, 'WholePlots', [1 2 1]); ...
                "WholePlots", @() factorial(T{:}, 'WholePlots', [1 2 1 NaN]); ...
                "WholePlots", @() factorial(T{:}, 'WholePlots', [1 1 1 1]); ...
                "WholePlots", @() factorial(T{:}, 'WholePlots', [1 1 2 2]); ...
                "WholePlots", @() factorial(T{:}, 'WholePlots', [1 2 1 2], 'Blocks', [1 1 2 2]); ...
                "WholePlots", @() optimal(T{:}, days{:}, 'BlockEffects', "fixed", ...
                    'WholePlots', repelem([1 2 1], 4)); ...
                "WholePlots", @() optimal(T{:}, 'NumWholePlots', 13); ...
                "WholePlots", @() optimal(T{:}, 'NumWholePlots', 2, 'Blocks', repelem(1:3, 4)); ...
                "WholePlots", @() optimal(T{:}, 'NumWholePlots', 4, 'Replicates', 2); ...
                "WholePlots", @() optimal(days{:}, 'BlockEffects', "fixed", 'Replicates', 2); ...
                "AvoidDuplicates", @() optimal(T{:}, 'NumWholePlots', 4, 'AvoidDuplicates', true); ...
                "WholePlots", @() optimal(T{:}, 'NumWholePlots', 2, 'Model', "quadratic"); ...
                "WholePlots", @() optimal(T{:}, 'NumWholePlots', 3, 'Model', "quadratic", ...
                    days{:}, 'BlockEffects', "fixed"); ...
                "WholePlots", @() optimal(T{:}, 'WholePlots', repelem([1 2 3], 4), ...
                    'ForcedRuns', processRuns([20 4; 80 4])); ...
                "RunBudget", @() patworks.doe.design(schema, 'Family', "d-optimal", 'NumRuns', 5, ...
                    'Model', "quadratic", 'Blocks', [1 1 2 2 2], 'BlockEffects', "random")};
            for k = 1:size(rules, 1)
                testCase.verifyError(rules{k, 2}, char("patworks:doe:" + rules{k, 1}), "Rule " + k);
            end
            testCase.verifyError(@() optimal(T{:}, 'NumWholePlots', 1), ...
                'MATLAB:validators:mustBeGreaterThanOrEqual');
            testCase.verifyError(@() optimal(T{:}, 'NumWholePlots', 2.5), ...
                'MATLAB:validators:mustBeInteger');
            % The defaults may be stated, and false repeats what is the default.
            plan = optimal(T{:}, 'NumWholePlots', 4, 'WholePlots', [], 'AvoidDuplicates', false, ...
                'BlockEffects', 'none', 'BlockVarianceRatio', 1);
            testCase.verifyEqual(plan.WholePlots, repelem((1:4).', 3));
            plan = factorial('NumWholePlots', [], 'AvoidDuplicates', []);
            testCase.verifyFalse(plan.ErrorStructure.Structured);
        end
        function messagesNameTheNumbers(testCase)
            schema = doetest.processSchema();
            message = messageOf(testCase, @() patworks.doe.design(schema, Family="d-optimal", ...
                NumRuns=7, Model="quadratic", Blocks=[1 1 1 2 2 3 3], BlockEffects="fixed"), ...
                "patworks:doe:RunBudget");
            testCase.verifyTrue(contains(message, "7 runs") && contains(message, "6 model terms") && ...
                contains(message, "2 block effects"));
            message = messageOf(testCase, @() patworks.doe.design(schema, Family="d-optimal", ...
                NumRuns=8, HardToChange="pH", NumWholePlots=9), "patworks:doe:WholePlots");
            testCase.verifyTrue(contains(message, "9") && contains(message, "8 runs"));
            message = messageOf(testCase, @() patworks.doe.design(schema, HardToChange="Temperature", ...
                WholePlots=["a" "b" "b" "a"]), "patworks:doe:WholePlots");
            testCase.verifyTrue(contains(message, "whole plot a") && contains(message, "Temperature"));
            % Block effects with a hard factor: the advice is one the family can follow.
            advice = { ...
                "d-optimal", {'NumRuns', 8}, "Give NumWholePlots, or WholePlots"; ...
                "full-factorial", {'Replicates', 2}, "Give WholePlots labels"; ...
                "latin-hypercube", {'NumRuns', 8}, "Leave HardToChange out"};
            for k = 1:size(advice, 1)
                message = messageOf(testCase, @() patworks.doe.design(schema, ...
                    'Family', advice{k, 1}, advice{k, 2}{:}, 'HardToChange', "pH", ...
                    'Blocks', repelem([1; 2], 4), 'BlockEffects', "fixed"), "patworks:doe:WholePlots");
                testCase.verifyTrue(contains(message, advice{k, 3}), advice{k, 1});
            end
            % A hypercube is refused before HardToChange is asked for.
            message = messageOf(testCase, @() patworks.doe.design(schema, ...
                Family="latin-hypercube", NumRuns=8, NumWholePlots=4), "patworks:doe:WholePlots");
            testCase.verifyTrue(contains(message, "Latin hypercube"));
            % The part that modelMatrix leaves out still has its own terms.
            for part = ["Water", "Ethanol", "Acetone"]
                message = messageOf(testCase, @() patworks.doe.design(doetest.mixtureSchema(), ...
                    Family="d-optimal", NumRuns=12, Model="quadratic", HardToChange=part, ...
                    NumWholePlots=2), "patworks:doe:WholePlots");
                testCase.verifyTrue(contains(message, "3 terms") && contains(message, "2 whole plots"), part);
            end
        end
        function warnsWithoutDegreesOfFreedom(testCase)
            schema = doetest.processSchema();
            optimal = @(varargin) patworks.doe.design(schema, 'Family', "d-optimal", ...
                'HardToChange', "Temperature", 'Seed', 1, varargin{:});
            calls = { ...
                @() optimal('NumRuns', 15, 'NumWholePlots', 3, 'Model', "quadratic"), ...
                    "between whole plots"; ...
                @() optimal('NumRuns', 8, 'WholePlots', (1:8).'), "between runs"; ...
                @() patworks.doe.design(schema, Blocks=[1; 2; 1; 2], BlockEffects="random"), ...
                    "between blocks"};
            for k = 1:3
                lastwarn('', '');
                plan = calls{k, 1}();
                [message, identifier] = lastwarn;
                testCase.verifyEqual(string(identifier), "patworks:doe:ErrorDegreesOfFreedom");
                testCase.verifyTrue(contains(message, calls{k, 2}), calls{k, 2});
                testCase.verifyEqual(count(message, "between"), 1, calls{k, 2});
                testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            end
            testCase.verifyWarningFree(@() optimal('NumRuns', 16, 'NumWholePlots', 4, ...
                'Model', "quadratic"));
            % Fixed blocks alone may use up all runs: the fit has no intervals.
            plan = testCase.verifyWarningFree(@() patworks.doe.design(schema, ...
                Blocks=[1; 2; 2; 1], BlockEffects="fixed"));
            testCase.verifyEqual(plan.Diagnostics.ResidualDegreesOfFreedom, 0);
        end
        function termsConfoundedWithBlocksAreNotFullRank(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Blocks=[1; 2; 1; 2], BlockEffects="fixed");
            testCase.verifyEqual(plan.Diagnostics.Rank, 3);
            testCase.verifyFalse(plan.Diagnostics.IsFullRank);
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, -Inf);
            testCase.verifyEqual(plan.Diagnostics.RelativeStandardError, NaN(1, 3));
            testCase.verifyEqual(plan.Diagnostics.ResidualDegreesOfFreedom, 1);
            testCase.verifyError(@() patworks.doe.aliasMatrix(plan), 'patworks:doe:RankDeficient');
        end

        % --- After the plan ------------------------------------------------
        function planToAnalysis(testCase)
            schema = patworks.doe.FactorSchema(["Temperature", "pH", "Flow"], Bounds=[20 80; 4 8; 1 5]);
            plan = testCase.verifyWarningFree(@() patworks.doe.design(schema, Family="i-optimal", ...
                Model="quadratic", NumRuns=28, HardToChange="Temperature", NumWholePlots=7, Seed=1));
            testCase.verifyEqual(plan.Diagnostics.WholePlotDegreesOfFreedom, 4);
            z = plan.CodedRuns; exact = 50 + 4*z.Temperature - 2*z.pH - 3*z.Flow.^2;
            fitted = @(y) patworks.doe.fitResponseSurface(schema, plan.PhysicalRuns, y, ...
                Model="quadratic", WholePlots=plan.WholePlots);
            model = fitted(exact);
            testCase.verifyEqual(model.Coefficients, [50; 4; -2; 0; 0; 0; 0; 0; 0; -3], AbsTol=1e-9);
            shift = [.6; -.4; -.7; .5; .1; -.3; .2];
            model = fitted(exact + shift(plan.WholePlots) + .1*sin(2.3*(1:28).'));
            testCase.verifyEqual(model.VarianceComponents.DegreesOfFreedom, ...
                [plan.Diagnostics.WholePlotDegreesOfFreedom; plan.Diagnostics.RunDegreesOfFreedom]);
            testCase.verifyLessThan(model.CoefficientDFE(2), 5);
            testCase.verifyGreaterThan(model.CoefficientDFE(3), 5);
            % The power sees the same two strata: Temperature between whole plots.
            power = testCase.verifyWarningFree(@() patworks.doe.designPower(plan));
            testCase.verifyLessThan(power.DFE(1), 5);
            testCase.verifyGreaterThan(power.DFE(2:3), 5);
            testCase.verifyLessThan(power.Power(1), power.Power(2));
        end
        function aliasesFollowTheErrorStructure(testCase)
            % Bias of the generalised least-squares estimate, from inv(V).
            schema = patworks.doe.FactorSchema(["Temperature", "pH"]);
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=9, ...
                HardToChange="Temperature", NumWholePlots=4, WholePlotVarianceRatio=5, Seed=1, ...
                ForcedRuns=table(.5, -.5, VariableNames={'Temperature', 'pH'}));
            [~, X, V] = informationOf(plan);
            product = X(:, 2).*X(:, 3);
            expected = (X.'*(V\X))\(X.'*(V\product));
            A = patworks.doe.aliasMatrix(plan);
            testCase.verifyEqual(A{:, :}, expected, AbsTol=1e-10);
            testCase.verifyGreaterThan(max(abs(expected - X\product)), 1e-3);
        end
        function sameSeedSamePlan(testCase, Family)
            stream = RandStream.getGlobalStream(); before = stream.State;
            call = @() patworks.doe.design(doetest.processSchema(), Family=Family, NumRuns=12, ...
                Model="quadratic", HardToChange="pH", NumWholePlots=4, NumStarts=3, Seed=31);
            first = call(); second = call();
            testCase.verifyEqual(first.PhysicalRuns, second.PhysicalRuns);
            testCase.verifyEqual(first.RunOrder, second.RunOrder);
            testCase.verifyTrue(isequaln(first.Provenance, second.Provenance));
            testCase.verifyEqual(stream.State, before);
        end
        function exportHoldsTheStructure(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2, ...
                HardToChange="Temperature", WholePlots=[1 2 1 2 3 4 3 4]);
            file = fullfile(folder, 'plan.json');
            patworks.doe.exportPlan(plan, file);
            saved = jsondecode(fileread(file));
            testCase.verifyTrue(saved.ErrorStructure.Structured);
            testCase.verifyEqual(saved.ErrorStructure.WholePlotVarianceRatio, 1);
            testCase.verifyEqual(string(saved.ErrorStructure.BlockEffects), "none");
            testCase.verifyEqual([saved.Runs.WholePlot].', plan.WholePlots(plan.RunOrder));
            file = fullfile(folder, 'plan.csv');
            patworks.doe.exportPlan(plan, file);
            testCase.verifyEqual(readtable(file).WholePlot, plan.WholePlots(plan.RunOrder));
        end
    end
end

function runs = processRuns(settings)
    runs = array2table(settings, VariableNames={'Temperature', 'pH'});
end

function verifyWholePlots(testCase, plan, hard)
    % One setting of HARD per whole plot; whole plots and blocks each in one piece.
    plots = plan.WholePlots; order = plan.RunOrder;
    testCase.verifyEqual(sort(order), (1:numel(plots)).');
    for w = 1:max(plots)
        settings = plan.CodedRuns.(hard)(plots == w);
        testCase.verifyLessThan(max(settings) - min(settings), 1e-9);
    end
    testCase.verifyEqual(nnz(diff(plots(order))), max(plots) - 1);
    [~, ~, blocks] = unique(plan.Blocks, 'stable');
    testCase.verifyEqual(nnz(diff(blocks(order))), max(blocks) - 1);
end

function [M, X, V] = informationOf(plan)
    % Information matrix of the model terms from the covariance matrix V; the
    % fixed block effects are eliminated from the larger matrix.
    X = patworks.doe.modelMatrix(plan.Schema, plan.PhysicalRuns, Terms=plan.Terms);
    n = size(X, 1); V = eye(n); W = zeros(n, 0); errors = plan.ErrorStructure;
    if ~isempty(plan.WholePlots)
        V = V + errors.WholePlotVarianceRatio*double(plan.WholePlots == plan.WholePlots.');
    end
    if errors.BlockEffects ~= "none"
        [~, ~, blocks] = unique(plan.Blocks, 'stable');
        if errors.BlockEffects == "random"
            V = V + errors.BlockVarianceRatio*double(blocks == blocks.');
        else
            W = double(blocks == 1:max(blocks) - 1) - double(blocks == max(blocks));
        end
    end
    M = X.'*(V\X);
    if ~isempty(W)
        cross = X.'*(V\W);
        M = M - cross*((W.'*(V\W))\cross.');
    end
end

function labels = twoPlotsPerSetting(settings)
    % Runs of one setting alternate between two whole plots; a setting with
    % fewer than four runs gets one.
    [~, ~, number] = unique(settings);
    labels = zeros(numel(number), 1);
    for k = 1:max(number)
        rows = find(number == k);
        labels(rows) = 2*k;
        if numel(rows) >= 4, labels(rows(1:2:end)) = 2*k - 1; end
    end
end

function order = orderOf120(settings, blocks, stream)
    % Execution order of version 1.2.0 for one hard-to-change factor.
    order = zeros(0, 1);
    for block = reshape(unique(blocks, 'stable'), 1, [])
        rows = find(blocks == block);
        [~, ~, group] = unique(settings(rows));
        for unit = randperm(stream, max(group))
            members = rows(group == unit);
            order = [order; members(randperm(stream, numel(members)))]; %#ok<AGROW>
        end
    end
end

function [groups, candidates] = groupsOf(schema, hard, decided, isFeasible)
    % Candidates of a linear model for two whole plots; the first holds the
    % run DECIDED and both have runs to choose.
    runs = patworks.doe.internal.candidateGrid(schema, 5, true, 1000);
    if ~iscell(decided), decided = num2cell(decided); end
    fixedRun = cell2table(decided, VariableNames=cellstr(schema.Names));
    [matrix, info] = patworks.doe.modelMatrix(schema, runs);
    candidates = struct('Runs', {runs}, 'Index', (1:height(runs)).', 'Matrix', matrix, ...
        'FixedMatrix', patworks.doe.modelMatrix(schema, fixedRun), 'ModelInfo', info);
    fixed = struct('Runs', {fixedRun}, 'WholePlot', 1, 'NumPlots', 2, 'Open', [true; true], ...
        'Names', "a forced run");
    groups = patworks.doe.internal.structuredCandidates(schema, candidates, fixed, hard, isFeasible);
end

function message = messageOf(testCase, call, identifier)
    % The text of the error that CALL has to raise.
    message = "";
    try
        call();
        testCase.verifyFail("No error where " + identifier + " was expected.");
    catch problem
        testCase.verifyEqual(string(problem.identifier), identifier);
        message = string(problem.message);
    end
end
