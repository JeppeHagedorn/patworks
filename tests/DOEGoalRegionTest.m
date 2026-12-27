classdef DOEGoalRegionTest < matlab.unittest.TestCase
    %DOEGoalRegionTest - Check where the fitted responses keep their limits
    %   Shares of a simulated process come from doe_windows_reference.json, an
    %   independent Python implementation. The other expected values are areas
    %   with a closed form, or are computed in the test from the settings.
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
        % --- Shares ---------------------------------------------------------
        function sharesMatchTheReference(testCase)
            model = exampleModel(testCase.Reference.Example);
            expected = testCase.Reference.Goals;
            limits = [85 Inf; -Inf 1.3];
            region = patworks.doe.goalRegion(model, Limits=limits, Factors=["Temperature", "pH"], ...
                Fixed=struct('Time', 35));
            testCase.verifyEqual(region.RegionShare, expected.RegionShare, AbsTol=1e-4);
            testCase.verifyEqual(region.NumRegionPoints, 20000);
            testCase.verifyEqual(region.SliceShare, expected.SliceShare, AbsTol=1e-12);
            testCase.verifyEqual(nnz(region.AllMet), expected.NumMetGridPoints);
            testCase.verifyTrue(all(region.Feasible, 'all'));
            % The whole range of a new run inside the limits.
            strict = patworks.doe.goalRegion(model, Limits=limits, Require="interval");
            testCase.verifyEqual(strict.RegionShare, ...
                testCase.Reference.Best.Cases{3}.RegionShare, AbsTol=1e-4);
            testCase.verifyEqual(strict.Factors, ["Temperature", "pH"]);
            testCase.verifyEqual(strict.Fixed, struct('Time', 35));
            testCase.verifyFalse(any(strict.AllMet & ~region.AllMet, 'all'));
            testCase.verifyLessThan(nnz(strict.AllMet), nnz(region.AllMet));
        end
        function sharesHaveTheExactArea(testCase)
            % x+y >= 0.31 cuts a triangle off the square; the disc has radius 0.7.
            model = exactModel(@(x, y) [x + y, x.^2 + y.^2]);
            region = patworks.doe.goalRegion(model, Limits=[0.31 Inf; -Inf Inf]);
            testCase.verifyEqual(region.SliceShare, 1.69^2/8, AbsTol=0.01);
            testCase.verifyEqual(region.RegionShare, 1.69^2/8, AbsTol=0.01);
            region = patworks.doe.goalRegion(model, Limits=[-Inf Inf; -Inf 0.49], GridSize=101);
            testCase.verifyEqual(region.SliceShare, pi*0.49/4, AbsTol=0.01);
            testCase.verifyEqual(region.RegionShare, pi*0.49/4, AbsTol=0.01);
            testCase.verifySize(region.Predicted, [101 101 2]);
        end
        function limitsLeaveNothingToMeetWithoutLimits(testCase)
            region = patworks.doe.goalRegion(exactModel(@(x, y) x + y));
            testCase.verifyTrue(all(region.AllMet, 'all'));
            testCase.verifyEqual(region.Limits, [-Inf Inf]);
            testCase.verifyEqual([region.SliceShare, region.RegionShare], [NaN NaN]);
            testCase.verifyEqual(region.NumRegionPoints, 0);
        end
        function regionShareCanBeLeftOut(testCase)
            model = exampleModel(testCase.Reference.Example);
            complete = patworks.doe.goalRegion(model, Limits=[85 Inf; -Inf 1.3], GridSize=11);
            quick = patworks.doe.goalRegion(model, Limits=[85 Inf; -Inf 1.3], GridSize=11, ...
                IncludeRegionShare=false);
            testCase.verifyTrue(isnan(quick.RegionShare));
            testCase.verifyEqual(quick.NumRegionPoints, 0);
            quick.RegionShare = complete.RegionShare;
            quick.NumRegionPoints = complete.NumRegionPoints;
            testCase.verifyTrue(isequaln(quick, complete));
        end

        % --- The slice ------------------------------------------------------
        function valuesBelongToTheSettings(testCase)
            model = exampleModel(testCase.Reference.Example);
            limits = [85 90; -Inf 1.3];
            region = patworks.doe.goalRegion(model, Limits=limits, Factors=["Time", "Temperature"], ...
                Fixed=struct('pH', 6), GridSize=7, Require="interval", Confidence=0.8, ...
                IncludeRegionShare=false);
            testCase.verifyEqual(region.X(1, :), linspace(10, 60, 7));      % along the columns
            testCase.verifyEqual(region.Y(:, 1), linspace(40, 80, 7).');
            testCase.verifyEqual(region.Settings.Time, region.X(:));
            testCase.verifyEqual(region.Settings.Temperature, region.Y(:));
            testCase.verifyEqual(region.Settings.pH, repmat(6, 49, 1));
            [predicted, lower, upper] = model.predict(region.Settings, Interval="prediction", ...
                Confidence=0.8);
            shape = [7 7 2];
            testCase.verifyEqual(region.Predicted, reshape(predicted, shape), RelTol=1e-10);
            testCase.verifyEqual(region.Lower, reshape(lower, shape), RelTol=1e-10);
            testCase.verifyEqual(region.Upper, reshape(upper, shape), RelTol=1e-10);
            met = lower >= limits(:, 1).' & upper <= limits(:, 2).';
            testCase.verifyEqual(region.Met, reshape(met, shape));
            testCase.verifyEqual(region.AllMet, reshape(all(met, 2), [7 7]));
            testCase.verifySubstring(char(region.Scope), 'not the probability');
        end
        function pointsOnALimitAreMet(testCase)
            % The limit runs through a row of the grid. Rounding does not decide.
            model = processModel(@(T, pH) 3*T + 0.7*pH, "linear");
            region = patworks.doe.goalRegion(model, Limits=[3*50 + 0.7*6, Inf], GridSize=5, ...
                IncludeRegionShare=false);
            testCase.verifyTrue(region.AllMet(3, 3));
            testCase.verifyEqual(region.AllMet, 3*region.X + 0.7*region.Y >= 154.2 - 1e-9);
        end
        function oneFactor(testCase)
            model = processModel(@(T, pH) T + 10*pH, "linear");
            region = patworks.doe.goalRegion(model, Limits=[-Inf 95], Factors='Temperature', ...
                Fixed=struct('pH', 5), GridSize=61);
            testCase.verifySize(region.X, [61 1]);
            testCase.verifyEmpty(region.Y);
            testCase.verifySize(region.AllMet, [61 1]);
            testCase.verifyEqual(region.Predicted, region.X + 50, RelTol=1e-10);
            testCase.verifyEqual(region.AllMet, region.X <= 45 + 1e-9);
            testCase.verifyEqual(region.SliceShare, 25/60, AbsTol=0.01);
            % T+10pH <= 95 cuts off a triangle: T up to 55 and pH up to 7.5.
            testCase.verifyEqual(region.RegionShare, (35*3.5/2)/240, AbsTol=0.01);
        end
        function constraintStaysWhite(testCase)
            model = processModel(@(T, pH) T + 0*pH, "linear");
            allowed = @(runs) runs.Temperature + 10*runs.pH <= 110.5;
            region = patworks.doe.goalRegion(model, Limits=[50 Inf], ConstraintFcn=allowed);
            testCase.verifyEqual(region.Feasible, region.X + 10*region.Y <= 110.5);
            testCase.verifyFalse(any(region.AllMet & ~region.Feasible, 'all'));
            testCase.verifyFalse(any(region.Met & ~region.Feasible, 'all'));
            testCase.verifyEqual(region.Predicted, region.X, AbsTol=1e-9);
            % Of the allowed area 122 the part above 50 degrees is 20.5^2/20.
            testCase.verifyEqual(region.SliceShare, 20.5^2/20/122, AbsTol=0.015);
            testCase.verifyEqual(region.RegionShare, 20.5^2/20/122, AbsTol=0.01);
        end
        function tightConstraintHasNoRegionShare(testCase)
            % One setting in about 6000 is allowed: too few for a sample.
            model = processModel(@(T, pH) T + pH, "linear");
            allowed = @(runs) abs(runs.Temperature - 50) < 0.005;
            region = patworks.doe.goalRegion(model, Limits=[0 Inf], ConstraintFcn=allowed);
            testCase.verifyEqual(region.RegionShare, NaN);
            testCase.verifyEqual(region.SliceShare, 1);
            testCase.verifyEqual(nnz(region.Feasible), 61);
            never = @(runs) false(height(runs), 1);
            region = patworks.doe.goalRegion(model, Limits=[0 Inf], ConstraintFcn=never);
            testCase.verifyEqual([region.SliceShare, region.RegionShare], [NaN NaN]);
            testCase.verifyFalse(any(region.AllMet, 'all'));
        end

        function narrowBlendHasNoRegionShare(testCase)
            % Five parts of at most 0.21: 6 of a million blends fit.
            [~, model] = blendModel(repmat([0 0.21], 5, 1));
            region = patworks.doe.goalRegion(model, Limits=[0 Inf; -Inf Inf], GridSize=11);
            testCase.verifyEqual(region.RegionShare, NaN);
            testCase.verifyEqual(region.NumRegionPoints, 0);
        end

        % --- Mixtures and categories ----------------------------------------
        function triangleOfThreeParts(testCase)
            [schema, model] = blendModel([0 1; 0 1; 0 1]);
            region = patworks.doe.goalRegion(model, Limits=[0.5 Inf; -Inf Inf], GridSize=61);
            testCase.verifyEqual(region.Factors, schema.Names);
            testCase.verifyEqual(sum(region.Settings{:, :}, 2), ones(61^2, 1), AbsTol=1e-14);
            testCase.verifyTrue(all(region.Feasible, 'all'));
            % Pure parts: first row first and last column, and all of the last row.
            corners = [1, 60*61 + 1, 61];
            testCase.verifyEqual(region.Settings{corners, :}, eye(3), AbsTol=1e-14);
            testCase.verifyEqual([region.X(corners).', region.Y(corners).'], ...
                [0 0; 1 0; 0.5 sqrt(3)/2], AbsTol=1e-14);
            testCase.verifyEqual(region.X(end, :), repmat(0.5, 1, 61), AbsTol=1e-14);
            % A straight mixture line is a straight line in the plot.
            parts = region.Settings{:, :};
            testCase.verifyEqual(region.X(:), parts(:, 2) + parts(:, 3)/2, AbsTol=1e-14);
            testCase.verifyEqual(region.Y(:), sqrt(3)/2*parts(:, 3), AbsTol=1e-14);
            % At least one half of the first part: a quarter of the triangle.
            testCase.verifyEqual(region.SliceShare, 0.25, AbsTol=0.01);
            testCase.verifyEqual(region.RegionShare, 0.25, AbsTol=0.01);
            region = patworks.doe.goalRegion(model, Limits=[-Inf Inf; 0.5 Inf], ...
                Factors=["Part2", "Part3", "Part1"]);
            testCase.verifyEqual(region.Settings{corners, :}, [0 1 0; 0 0 1; 1 0 0], AbsTol=1e-14);
            testCase.verifyEqual(region.SliceShare, 0.25, AbsTol=0.01);
        end
        function triangleKeepsRoomForOtherParts(testCase)
            [~, model] = blendModel([0 1; 0 1; 0 1; 0 0.4]);
            names = ["Part1", "Part2", "Part3"];
            region = patworks.doe.goalRegion(model, Factors=names, Fixed=struct('Part4', 0.2));
            testCase.verifyEqual(region.Settings.Part4, repmat(0.2, 61^2, 1));
            testCase.verifyEqual(sum(region.Settings{:, :}, 2), ones(61^2, 1), AbsTol=1e-14);
            testCase.verifyEqual(max(region.Settings.Part1), 0.8, AbsTol=1e-14);
            testCase.verifyEqual([min(region.X, [], 'all'), max(region.X, [], 'all')], [0 1]);
            % Without a value: the middle of the region, 1*(0.4/3.4).
            region = patworks.doe.goalRegion(model, Factors=names);
            testCase.verifyEqual(region.Fixed.Part4, 0.4/3.4, AbsTol=1e-14);
        end
        function boundedBlendIsPartlyWhite(testCase)
            [~, model] = blendModel([0.2 0.6; 0.1 0.5; 0.2 0.4]);
            region = patworks.doe.goalRegion(model, Limits=[0 Inf; -Inf Inf]);
            parts = region.Settings{:, :};
            inside = all(parts >= [0.2 0.1 0.2] - 1e-10 & parts <= [0.6 0.5 0.4] + 1e-10, 2);
            testCase.verifyEqual(region.Feasible(:), inside);
            testCase.verifyEqual(isnan(region.Predicted(:, :, 1)), ~region.Feasible);
            testCase.verifyEqual(region.SliceShare, 1);
            % Two parts on straight axes: the third takes the remainder.
            region = patworks.doe.goalRegion(model, Factors=["Part1", "Part2"], GridSize=5);
            testCase.verifyEqual(region.X(1, :), linspace(0.2, 0.6, 5), AbsTol=1e-14);
            testCase.verifyEqual(region.Settings.Part3, 1 - region.X(:) - region.Y(:), AbsTol=1e-14);
            testCase.verifyEqual(region.Feasible, ...
                region.X + region.Y >= 0.6 - 1e-9 & region.X + region.Y <= 0.8 + 1e-9);
            testCase.verifyEqual(region.Fixed, struct());
        end
        function sliceThroughABestSetting(testCase)
            % A blend and a temperature: the table names all four factors, and
            % the part outside the slice takes the remainder.
            schema = patworks.doe.FactorSchema(["A", "B", "C", "Temperature"], ...
                Types=["mixture", "mixture", "mixture", "continuous"], ...
                Bounds=[0 1; 0 1; 0 1; 20 80]);
            runs = patworks.doe.internal.candidateGrid(schema, 4, true, 20000, "auto");
            model = patworks.doe.fitResponseSurface(schema, runs, ...
                2*runs.A + runs.B + runs.Temperature/100);
            best = patworks.doe.findBestSetting(model, Goals="maximize");
            testCase.assertEqual(best.Setting{:, :}, [1 0 0 80], AbsTol=1e-12);
            region = patworks.doe.goalRegion(model, Fixed=best.Setting, GridSize=5);
            testCase.verifyEqual(region.Factors, ["A", "B"]);
            testCase.verifyEqual(region.Fixed, struct('Temperature', best.Setting.Temperature));
            testCase.verifyEqual(region.Settings.C, 1 - region.X(:) - region.Y(:), AbsTol=1e-14);
            testCase.verifyEqual(region.Feasible, region.X + region.Y <= 1 + 1e-9);
            testCase.verifyEqual(region.Predicted(1, end), best.Predicted, AbsTol=1e-9);
            % Two parts outside: say which one takes the remainder.
            testCase.verifyError(@() patworks.doe.goalRegion(model, Factors="A", ...
                Fixed=best.Setting), 'patworks:doe:GoalFactors');
            region = patworks.doe.goalRegion(model, Factors="A", GridSize=5, ...
                Fixed=removevars(best.Setting, "C"));
            testCase.verifyEqual(region.Settings.C, 1 - region.X, AbsTol=1e-14);
            testCase.verifyEqual(region.Fixed.B, 0, AbsTol=1e-14);
        end
        function otherFactorsHaveSensibleValues(testCase)
            schema = patworks.doe.FactorSchema(["Time", "Catalyst", "A", "B", "C"], ...
                Types=["continuous", "categorical", "mixture", "mixture", "mixture"], ...
                Bounds=[0 60; NaN NaN; 0.5 0.6; 0 0.5; 0 0.5], ...
                Levels={[], ["Pd", "Ni"], [], [], []});
            runs = patworks.doe.design(schema, Family="d-optimal", NumRuns=12, Seed=1).PhysicalRuns;
            y = runs.Time/60 + 2*(runs.Catalyst == "Ni") + runs.A;
            model = patworks.doe.fitResponseSurface(schema, runs, y);
            region = patworks.doe.goalRegion(model, Factors="Time", IncludeRegionShare=false);
            % The blend in the middle: 0.5 of A is given, 0.5 is shared as 1:5:5.
            testCase.verifyEqual(region.Fixed.Catalyst, "Pd");
            testCase.verifyEqual([region.Fixed.A, region.Fixed.B, region.Fixed.C], ...
                [0.5 0 0] + 0.5*[1 5 5]/11, AbsTol=1e-14);
            testCase.verifyTrue(all(region.Feasible));
            testCase.verifyEqual(region.Predicted, region.X/60 + region.Fixed.A, AbsTol=1e-9);
            region = patworks.doe.goalRegion(model, Factors="Time", IncludeRegionShare=false, ...
                Fixed=struct('Catalyst', "Ni", 'A', 0.6));
            testCase.verifyEqual([region.Fixed.B, region.Fixed.C], [0.2 0.2], AbsTol=1e-14);
            testCase.verifyEqual(region.Predicted, region.X/60 + 2.6, AbsTol=1e-9);
            % A slice through a setting: its own values, not used for Time.
            setting = table(30, "Ni", 0.55, 0.45, 0, VariableNames=cellstr(schema.Names));
            region = patworks.doe.goalRegion(model, Factors="Time", IncludeRegionShare=false, ...
                Fixed=setting);
            testCase.verifyEqual(region.Fixed, ...
                struct('Catalyst', "Ni", 'A', 0.55, 'B', 0.45, 'C', 0));
            % Labels count equally in the share of the region.
            region = patworks.doe.goalRegion(model, Limits=[1.8 Inf]);
            testCase.verifyEqual(region.Factors, ["Time", "A"]);
            testCase.verifyEqual(region.RegionShare, 0.5, AbsTol=0.015);
        end

        % --- Models ---------------------------------------------------------
        function severalModelsAreStacked(testCase)
            example = testCase.Reference.Example;
            [both, runs, schema] = exampleModel(example);
            one = patworks.doe.fitResponseSurface(schema, runs, example.Responses(:, 1), ...
                Model="quadratic");
            two = patworks.doe.fitResponseSurface(schema, runs, example.Responses(:, 2), ...
                Model="quadratic");
            expected = patworks.doe.goalRegion(both, Limits=[85 Inf; -Inf 1.3], GridSize=11);
            region = patworks.doe.goalRegion({one, two}, Limits=[85 Inf; -Inf 1.3], GridSize=11);
            testCase.verifyEqual(region.Upper, expected.Upper, RelTol=1e-10);
            testCase.verifyEqual(region.AllMet, expected.AllMet);
            testCase.verifyEqual(region.RegionShare, expected.RegionShare, AbsTol=1e-4);
        end
        function wholePlotsWidenTheRange(testCase)
            model = splitPlotModel();
            region = patworks.doe.goalRegion(model, Limits=[5 15], Require="interval", GridSize=9, ...
                IncludeRegionShare=false);
            [~, lower, upper] = model.predict(region.Settings, Interval="prediction");
            testCase.verifyEqual(region.Lower(:), lower, RelTol=1e-10);
            testCase.verifyEqual(region.AllMet(:), lower >= 5 & upper <= 15);
            % Every prediction is inside; the range of a new run is about 5.8 wide.
            testCase.verifyEqual(nnz(region.AllMet), 65);
            region = patworks.doe.goalRegion(model, Limits=[5 15], GridSize=9, IncludeRegionShare=false);
            testCase.verifyEqual(nnz(region.AllMet), 81);
        end
        function saturatedModelHasNoRange(testCase)
            schema = doetest.processSchema();
            runs = table([20; 80; 20], [4; 4; 8], VariableNames={'Temperature', 'pH'});
            model = patworks.doe.fitResponseSurface(schema, runs, [1; 2; 3]);
            region = patworks.doe.goalRegion(model, Limits=[2 Inf], IncludeRegionShare=false);
            testCase.verifyTrue(all(isnan(region.Lower) & isnan(region.Upper), 'all'));
            testCase.verifyGreaterThan(region.SliceShare, 0);
            testCase.verifyError(@() patworks.doe.goalRegion(model, Limits=[2 Inf], ...
                Require="interval"), 'patworks:doe:GoalSettings');
        end

        % --- Refusals -------------------------------------------------------
        function wrongSettingsAreRefused(testCase)
            model = processModel(@(T, pH) T + pH, "linear");
            call = @(varargin) patworks.doe.goalRegion(model, varargin{:});
            for limits = {[1 2; 3 4], [2 1], [1 1], [NaN 2], 5, "low"}
                testCase.verifyError(@() call('Limits', limits{1}), 'patworks:doe:GoalSettings');
            end
            for factors = {"Pressure", ["pH", "pH"], ["Temperature", "pH", "pH"], 1, ["a", "b"; "c", "d"]}
                testCase.verifyError(@() call('Factors', factors{1}), 'patworks:doe:GoalFactors');
            end
            for fixed = {struct('Pressure', 1), struct('pH', 9), struct('pH', "high"), ...
                    struct('pH', [5 6]), struct('pH', NaN), 5}
                testCase.verifyError(@() call('Factors', "Temperature", 'Fixed', fixed{1}), ...
                    'patworks:doe:GoalSettings');
            end
            testCase.verifyError(@() call('ConstraintFcn', "yes"), 'patworks:doe:Constraint');
            testCase.verifyError(@() call('ConstraintFcn', @(runs) runs.pH), 'patworks:doe:Constraint');
            testCase.verifyError(@() patworks.doe.goalRegion("model"), 'patworks:doe:InvalidModels');
            testCase.verifyError(@() patworks.doe.goalRegion({}), 'patworks:doe:InvalidModels');
            other = exactModel(@(x, y) x + y);
            testCase.verifyError(@() patworks.doe.goalRegion({model, other}), ...
                'patworks:doe:SchemaMismatch');
        end
        function impossibleMixtureSlicesAreRefused(testCase)
            [~, model] = blendModel([0 1; 0 1; 0 1; 0 0.4]);
            call = @(varargin) patworks.doe.goalRegion(model, varargin{:});
            testCase.verifyError(@() call('Factors', ["Part1", "Part2"], 'Fixed', ...
                struct('Part3', 0.1, 'Part4', 0.1)), 'patworks:doe:GoalFactors');
            testCase.verifyError(@() call('Factors', ["Part1", "Part2", "Part3", "Part4"]), ...
                'patworks:doe:GoalFactors');
            [~, model] = blendModel([0 0.3; 0 0.8; 0 0.8]);
            schema = model.Schema;
            mixed = patworks.doe.FactorSchema(["Time", schema.Names], ...
                Types=["continuous", schema.Types], Bounds=[0 1; schema.Bounds]);
            runs = patworks.doe.design(mixed, Family="d-optimal", NumRuns=8, Seed=1).PhysicalRuns;
            model = patworks.doe.fitResponseSurface(mixed, runs, runs.Time);
            testCase.verifyError(@() patworks.doe.goalRegion(model, Factors="Time", ...
                Fixed=struct('Part2', 0.1, 'Part3', 0.2)), 'patworks:doe:GoalSettings');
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

function model = processModel(response, kind)
    schema = doetest.processSchema();
    [T, pH] = meshgrid([20 50 80], [4 6 8]);
    runs = table(T(:), pH(:), VariableNames={'Temperature', 'pH'});
    model = patworks.doe.fitResponseSurface(schema, runs, response(T(:), pH(:)), Model=kind);
end

function [schema, model] = blendModel(bounds)
    % Two responses: the first and the second part of the blend.
    number = size(bounds, 1);
    schema = patworks.doe.FactorSchema("Part" + (1:number), Types=repmat("mixture", 1, number), ...
        Bounds=bounds);
    runs = patworks.doe.internal.candidateGrid(schema, 4, true, 20000, "auto");
    model = patworks.doe.fitResponseSurface(schema, runs, [runs.Part1, runs.Part2]);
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
