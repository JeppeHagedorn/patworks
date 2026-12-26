classdef DOEModelRankTest < matlab.unittest.TestCase
    %DOEModelRankTest - One rule decides whether runs can estimate a model
    %   An inscribed composite without a center run lies on one circle (2
    %   factors) or sphere (4 factors), so its squares are collinear with the
    %   constant: a quadratic model has rank q-1 whatever the bounds are. With
    %   one center run it has rank q. The coded settings are rounded when the
    %   bounds are narrow against their distance from zero, and that rounding
    %   must not hide the first fact or spoil the second.
    properties (TestParameter)
        Bounds = struct('unit', [-1 1], 'kelvin', [300 310], 'pascal', [1e5 1.01e5], ...
            'negative', [-273.15 -270], 'dayNumber', [739100 739200], ...
            'activity', [0.9999 1], 'trace', [0 1e-15], 'farAway', [1e6 1000000.5])
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function centerRunDecidesWhateverTheBounds(testCase, Bounds)
            for p = [2 4]
                schema = factors(p, Bounds);
                q = (p + 1)*(p + 2)/2;
                without = inscribed(schema, 0);
                testCase.verifyFalse(without.Diagnostics.IsFullRank, p + " factors");
                testCase.verifyEqual(without.Diagnostics.Rank, q - 1, p + " factors");
                testCase.verifySize(without.Diagnostics.AliasDirections, [q 1]);
                testCase.verifyEqual(without.Diagnostics.DEfficiency, 0);
                with = inscribed(schema, 1);
                testCase.verifyTrue(with.Diagnostics.IsFullRank, p + " factors");
                testCase.verifyEmpty(with.Diagnostics.AliasDirections);
            end
        end
        function fitAndDiagnosticsAgree(testCase, Bounds)
            schema = factors(2, Bounds);
            without = inscribed(schema, 0);
            testCase.verifyError(@() patworks.doe.fitResponseSurface(schema, ...
                without.PhysicalRuns, (1:8).', Model="quadratic"), 'patworks:doe:RankDeficient');
            with = inscribed(schema, 1);
            z = with.CodedRuns{:, :};
            model = patworks.doe.fitResponseSurface(schema, with.PhysicalRuns, ...
                2 + 3*z(:, 1) - z(:, 2).^2, Model="quadratic");
            testCase.verifyEqual(model.Rank, 6);
            testCase.verifyEqual(model.Coefficients, [2; 3; 0; 0; 0; -1], AbsTol=1e-6);
        end
        function candidatesAreJudgedByTheSameRule(testCase, Bounds)
            schema = factors(2, Bounds);
            without = inscribed(schema, 0);
            testCase.verifyError(@() patworks.doe.design(schema, Family="d-optimal", ...
                Candidates=without.PhysicalRuns, NumRuns=7, Model="quadratic"), ...
                'patworks:doe:RankDeficient');
            [matrix, tolerance] = rankOf(schema, without.PhysicalRuns);
            testCase.verifyError(@() patworks.doe.internal.exchangeDesign(matrix, 7, ...
                RankTolerance=tolerance), 'patworks:doe:RankDeficient');
            with = inscribed(schema, 1);
            [matrix, tolerance] = rankOf(schema, with.PhysicalRuns);
            selected = patworks.doe.internal.exchangeDesign(matrix, 7, RankTolerance=tolerance);
            testCase.verifyTrue(ismember(9, selected), "The center run is the only one off the circle.");
        end
        function predictionRunsOnACircleSpanOneTermLess(testCase, Bounds)
            schema = factors(2, Bounds);
            circle = inscribed(schema, 0);
            plan = inscribed(schema, 1);
            info = patworks.doe.diagnostics(plan, PredictionRuns=circle.PhysicalRuns);
            testCase.verifyEqual(info.PredictionRegion.MomentRank, 5);
            % The I-search weighs the same number of terms.
            candidates = rankOf(schema, plan.PhysicalRuns);
            [~, search] = patworks.doe.internal.exchangeDesign(candidates, 7, ...
                Criterion="i", RegionRows=rankOf(schema, circle.PhysicalRuns));
            testCase.verifyEqual(search.MomentRank, 5);
        end
        function aliasesAndPowerUseTheSameRule(testCase, Bounds)
            schema = factors(2, Bounds);
            without = inscribed(schema, 0);
            testCase.verifyError(@() patworks.doe.aliasMatrix(without), 'patworks:doe:RankDeficient');
            testCase.verifyError(@() patworks.doe.designPower(without), 'patworks:doe:RankDeficient');
            with = inscribed(schema, 1);
            testCase.verifyEqual(width(patworks.doe.aliasMatrix(with)), 0);
            testCase.verifyEqual(height(patworks.doe.designPower(with)), 5);
        end
        function largeQuadraticModelsKeepFullRank(testCase)
            % A range of 1 at a distance of 1e6: the coded settings hold 9 digits.
            for p = 2:8
                plan = patworks.doe.design(factors(p, [1e6 1000001]), ...
                    Family="central-composite", Model="quadratic", Randomize=false);
                testCase.verifyTrue(plan.Diagnostics.IsFullRank, p + " factors");
            end
        end
        function narrowMixturesKeepFullRank(testCase)
            % Smallest singular values near 6e-7 and 6e-9, all of them real.
            for width = [1e-3 1e-4]
                schema = patworks.doe.FactorSchema(["Temperature", "A", "B", "C"], ...
                    Types=["continuous", "mixture", "mixture", "mixture"], ...
                    Bounds=[300 310; 0.3 0.4; 0.3 0.4; 0.3 0.4]);
                [t, a, b] = ndgrid([300 305 310], 1/3 + width*(0:3)/3, 1/3 + width*(0:3)/3);
                runs = table(t(:), a(:), b(:), 1 - a(:) - b(:), ...
                    VariableNames=cellstr(schema.Names));
                matrix = patworks.doe.modelMatrix(schema, runs, Model="quadratic");
                [count, tolerance, values] = patworks.doe.internal.modelRank(matrix, schema);
                testCase.verifyEqual(count, 10);
                testCase.verifyLessThan(values(end), 1e-6);
                testCase.verifyLessThan(tolerance, 1e-12);
            end
        end
        function mixturesAndCategoriesKeepTheUsualLimit(testCase)
            schema = patworks.doe.FactorSchema(["A", "B", "Catalyst"], ...
                Types=["mixture", "mixture", "categorical"], Bounds=[0 1; 0 1; NaN NaN], ...
                Levels={[], [], ["x", "y"]});
            matrix = [1 0 0; 1 1 0; 1 0 1; 1 1 1];
            [count, tolerance, values] = patworks.doe.internal.modelRank(matrix, schema);
            testCase.verifyEqual(count, 3);
            testCase.verifyEqual(values, svd(matrix));
            testCase.verifyEqual(tolerance, 4*eps(values(1)));
            [count, tolerance, values] = patworks.doe.internal.modelRank(zeros(0, 3), schema);
            testCase.verifyEqual(count, 0);
            testCase.verifyEqual(tolerance, 3*eps);
            testCase.verifyEmpty(values);
        end
    end
end

function schema = factors(p, bounds)
    schema = patworks.doe.FactorSchema("X" + (1:p), Bounds=repmat(bounds, p, 1));
end

function plan = inscribed(schema, numCenter)
    plan = patworks.doe.design(schema, Family="central-composite", CompositeType="inscribed", ...
        CenterPoints=numCenter, Model="quadratic", Randomize=false);
end

function [matrix, tolerance] = rankOf(schema, runs)
    matrix = patworks.doe.modelMatrix(schema, runs, Model="quadratic");
    [~, tolerance] = patworks.doe.internal.modelRank(matrix, schema);
end
