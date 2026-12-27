classdef DOEPredictionRegionTest < matlab.unittest.TestCase
    %DOEPredictionRegionTest - Check the prediction region and the plan diagnostics
    %   Expected values are closed forms, exhaustive optima from
    %   doe_optimal_reference.json, or region samples from
    %   doe_exchange_reference.json. The latter come from an independent
    %   Python implementation that draws the same Mersenne Twister doubles.
    properties (TestParameter)
        SampledCase = {'guide_mixture_process', 'bounded_mixture', ...
            'one_part_at_most_0p02', 'one_part_at_most_0p001', ...
            'narrow_mixture', 'triangle', 'constraint_3_percent'}
        StoppedCase = {'constraint_half_percent', 'constraint_never', ...
            'one_part_at_most_0p0002'}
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
        % --- Candidate grid -------------------------------------------------
        function gridCrossesTheFactorsFirstFactorFastest(testCase)
            schema = patworks.doe.FactorSchema(["Dose", "Catalyst"], ...
                Types=["continuous", "categorical"], Bounds=[0 10; NaN NaN], ...
                Levels={[], ["a", "b"]});
            [runs, count, status] = patworks.doe.internal.candidateGrid(schema, 3, true, 6);
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 6);
            testCase.verifyEqual(runs.Dose, [0; 5; 10; 0; 5; 10], AbsTol=1e-12);
            testCase.verifyEqual(runs.Catalyst, ["a"; "a"; "a"; "b"; "b"; "b"]);
            [runs, count] = patworks.doe.internal.candidateGrid(schema, 3, false, 6);
            testCase.verifyEqual(count, 4);
            testCase.verifyEqual(runs.Dose, [0; 10; 0; 10], AbsTol=1e-12);
        end
        function latticeRowsKeepTheirOrderAndBounds(testCase)
            [runs, count, status] = patworks.doe.internal.candidateGrid( ...
                doetest.mixtureSchema(), 2, true, 6);
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 6);
            testCase.verifyEqual(runs{:, :}, ...
                [0 0 2; 0 1 1; 0 2 0; 1 0 1; 1 1 0; 2 0 0]/2, AbsTol=1e-14);
            % At most half of A leaves out the last vertex.
            runs = patworks.doe.internal.candidateGrid( ...
                mixtureOf([0 0.5; 0 1; 0 1]), 2, true, 6);
            testCase.verifyEqual(runs{:, :}, ...
                [0 0 2; 0 1 1; 0 2 0; 1 0 1; 1 1 0]/2, AbsTol=1e-14);
        end
        function emptyLatticeDoesNotRaise(testCase)
            schema = mixtureOf([0.330 0.333; 0.330 0.333; 0.334 0.340]);
            [runs, count, status] = patworks.doe.internal.candidateGrid(schema, 3, true, 20000);
            testCase.verifyEqual(status, "empty");
            testCase.verifyEqual(count, 0);
            testCase.verifyEqual(height(runs), 0);
            region = patworks.doe.internal.predictionRegion(schema, ...
                modelTerms(schema, "linear"), MixtureDegree=3);
            testCase.verifyEqual(region.Source, "sampled");
            % The check points are its 4 vertices, 4 edge centroids and centroid.
            testCase.verifyEqual(region.CheckSource, "grid+sample");
            testCase.verifyEqual(region.NumCheckPoints, 20009);
        end
        function gridCountBeforeBuilding(testCase)
            names = "Factor" + string(1:10);
            schema = patworks.doe.FactorSchema(names, Bounds=repmat([-1 1], 10, 1));
            [runs, count, status] = patworks.doe.internal.candidateGrid(schema, 3, true, 50000);
            testCase.verifyEqual(status, "too-large");
            testCase.verifyEqual(count, 59049);
            testCase.verifyEqual(height(runs), 0);
            [runs, count, status] = patworks.doe.internal.candidateGrid( ...
                doetest.mixtureSchema(), 3, true, 5);
            testCase.verifyEqual(status, "lattice-too-large");
            testCase.verifyEqual(count, 10);
            testCase.verifyEqual(height(runs), 0);
            levels = patworks.doe.FactorSchema(names, ...
                Bounds=repmat([-1 1], 10, 1), Levels=repmat({[-1 0 1]}, 1, 10));
            testCase.verifyError(@() patworks.doe.design(levels, Family="full-factorial"), ...
                'patworks:doe:CandidateBudget');
        end

        % --- Exact moments --------------------------------------------------
        function boxMoments(testCase)
            region = regionOf(boxOf(["x", "y"]), "quadratic");
            % Terms 1, x, y, x*y, x^2, y^2 on the square [-1, 1]^2.
            expected = [1 0 0 0 1/3 1/3; 0 1/3 0 0 0 0; 0 0 1/3 0 0 0; ...
                0 0 0 1/9 0 0; 1/3 0 0 0 1/5 1/9; 1/3 0 0 0 1/9 1/5];
            testCase.verifyEqual(region.Source, "analytic");
            testCase.verifyEqual(region.Moments, expected, AbsTol=1e-14);
            testCase.verifyEqual(region.MomentRank, 6);
            testCase.verifyEmpty(region.Rows);
            testCase.verifyEqual(region.CheckSource, "grid");
            testCase.verifyEqual(region.NumCheckPoints, 9);
            testCase.verifyEqual(region.NumDraws, 0);
        end
        function categoryMoments(testCase)
            schema = patworks.doe.FactorSchema(["x", "Label"], ...
                Types=["continuous", "categorical"], Bounds=[-1 1; NaN NaN], ...
                Levels={[], ["a", "b", "c"]});
            region = regionOf(schema, "interactions");
            % Terms 1, x, b, c, x*b, x*c with indicators b and c.
            expected = [1 0 1/3 1/3 0 0; 0 1/3 0 0 1/9 1/9; 1/3 0 1/3 0 0 0; ...
                1/3 0 0 1/3 0 0; 0 1/9 0 0 1/9 0; 0 1/9 0 0 0 1/9];
            testCase.verifyEqual(region.Source, "analytic");
            testCase.verifyEqual(region.Moments, expected, AbsTol=1e-14);
            testCase.verifyEqual(region.MomentRank, 6);
        end
        function simplexMoments(testCase)
            region = regionOf(doetest.mixtureSchema(), "quadratic");
            % Terms 1, A, B, A*B, A^2, B^2: 2*a!*b!/(2+a+b)! for A^a*B^b.
            expected = [1 1/3 1/3 1/12 1/6 1/6; 1/3 1/6 1/12 1/30 1/10 1/30; ...
                1/3 1/12 1/6 1/30 1/30 1/10; 1/12 1/30 1/30 1/90 1/60 1/60; ...
                1/6 1/10 1/30 1/60 1/15 1/90; 1/6 1/30 1/10 1/60 1/90 1/15];
            testCase.verifyEqual(region.Source, "analytic");
            testCase.verifyEqual(region.Moments, expected, AbsTol=1e-14);
        end
        function boxTooLargeForAGridIsCheckedOnASample(testCase)
            region = regionOf(boxOf("Factor" + string(1:10)), "linear");
            testCase.verifyEqual(region.Source, "analytic");
            testCase.verifyEqual(region.Moments, diag([1, repmat(1/3, 1, 10)]), AbsTol=1e-14);
            testCase.verifyEqual(region.CheckSource, "sample");
            testCase.verifySize(region.CheckRows, [20000 11]);
            testCase.verifyEqual([region.NumDraws, region.NumConstraintRows], [20000 0]);
        end

        % --- Sampled region -------------------------------------------------
        function sampleMatchesReference(testCase, SampledCase)
            expected = named(reference('doe_exchange_reference.json').RegionCases, SampledCase);
            testCase.assertTrue(expected.Enough);
            [schema, model, constraint] = regionProblem(SampledCase);
            info = modelTerms(schema, model);
            region = patworks.doe.internal.predictionRegion(schema, info, ...
                ConstraintFcn=constraint);
            testCase.verifyEqual(region.Source, "sampled");
            testCase.verifyEqual(region.NumPoints, expected.NumPoints);
            testCase.verifyEqual(region.NumDraws, expected.NumDraws);
            testCase.verifyEqual(region.NumConstraintRows, expected.NumConstraintRows);
            testCase.verifyEqual(region.Moments, expected.Moments, AbsTol=1e-9);
            testCase.verifySize(region.Rows, [expected.NumPoints, size(info.Terms, 1)]);
            verifyInsideBounds(testCase, schema, info, region.Rows);
        end
        function sampledTriangle(testCase)
            [schema, model, constraint] = regionProblem('triangle');
            region = patworks.doe.internal.predictionRegion(schema, ...
                modelTerms(schema, model), ConstraintFcn=constraint);
            testCase.verifyEqual(region.Moments, ...
                [1 -1/3 -1/3; -1/3 1/3 0; -1/3 0 1/3], AbsTol=0.01);
            % Six of the nine grid points satisfy x1 + x2 <= 0.
            testCase.verifyEqual(region.CheckSource, "grid+sample");
            testCase.verifyEqual(region.NumCheckPoints, 20006);
        end
        function samplingStopsEarly(testCase, StoppedCase)
            expected = named(reference('doe_exchange_reference.json').RegionCases, StoppedCase);
            testCase.assertFalse(expected.Enough);
            [schema, model, constraint] = regionProblem(StoppedCase);
            region = patworks.doe.internal.predictionRegion(schema, ...
                modelTerms(schema, model), ConstraintFcn=constraint);
            testCase.verifyNotEqual(region.Source, "sampled");
            testCase.verifyEqual(region.NumDraws, expected.NumDraws);
            testCase.verifyEqual(region.NumConstraintRows, expected.NumConstraintRows);
        end
        function sampleIsDeterministic(testCase)
            before = rng;
            restore = onCleanup(@() rng(before));
            [schema, model, constraint] = regionProblem('triangle');
            info = modelTerms(schema, model);
            rng(1);
            state = rng;
            first = patworks.doe.internal.predictionRegion(schema, info, ConstraintFcn=constraint);
            testCase.verifyEqual(rng, state);
            rng(2);
            second = patworks.doe.internal.predictionRegion(schema, info, ConstraintFcn=constraint);
            testCase.verifyEqual(second, first);
            clear restore
        end

        % --- Listed settings and fallbacks ----------------------------------
        function predictionRunsDefineTheRegion(testCase)
            schema = boxOf(["x", "y"]);
            info = modelTerms(schema, "quadratic");
            points = [0 0; 1 0; 0 1; 1 1];
            Z = quadraticRows(points);
            region = patworks.doe.internal.predictionRegion(schema, info, ...
                PredictionRuns=runsOf(schema, points));
            testCase.verifyEqual(region.Source, "prediction-runs");
            testCase.verifyEqual(region.Rows, Z, AbsTol=1e-14);
            testCase.verifyEqual(region.Moments, Z.'*Z/4, AbsTol=1e-14);
            testCase.verifyEqual(region.MomentRank, 4);
            testCase.verifyEqual(region.CheckRows, region.Rows);
            testCase.verifyEqual(region.CheckSource, "prediction-runs");
            stored = named(reference('doe_optimal_reference.json').cases, ...
                'prediction_runs_quadrant_n7');
            testCase.verifyEqual(region.Moments, stored.B, AbsTol=1e-14);
            % A setting listed twice weighs twice.
            region = patworks.doe.internal.predictionRegion(schema, info, ...
                PredictionRuns=runsOf(schema, points([1 2 3 4 4], :)));
            Z = Z([1 2 3 4 4], :);
            testCase.verifyEqual(region.NumPoints, 5);
            testCase.verifyEqual(region.Moments, Z.'*Z/5, AbsTol=1e-14);
        end
        function fallbackOrder(testCase)
            schema = boxOf(["x1", "x2"]);
            info = modelTerms(schema, "linear");
            describe = @(varargin) patworks.doe.internal.predictionRegion(schema, info, varargin{:});
            % Three grid points have x1 = 0, no sampled point does.
            region = describe(ConstraintFcn=@(runs) runs.x1 == 0);
            testCase.verifyEqual(region.Source, "candidate-grid");
            testCase.verifyEqual(region.CheckSource, "grid");
            testCase.verifyEqual(region.Moments, [1 0 0; 0 0 0; 0 0 2/3], AbsTol=1e-14);
            testCase.verifyEqual(region.MomentRank, 2);
            % A callback written for small tables fails on the sample only.
            region = describe(ConstraintFcn=@failsOnLargeTables);
            testCase.verifyEqual(region.Source, "candidate-grid");
            testCase.verifyEqual(region.NumPoints, 9);
            testCase.verifyEqual([region.NumDraws, region.NumConstraintRows], [20000 20000]);
            % Nothing to sample and nothing on the grid.
            points = [0.123 -1; 0.123 0.5; 0.123 1];
            never = @(runs) runs.x1 == 0.123;
            region = describe(ConstraintFcn=never, FallbackRuns=runsOf(schema, points));
            Z = [ones(3, 1), points];
            testCase.verifyEqual(region.Source, "candidates");
            testCase.verifyEqual(region.CheckSource, "candidates");
            testCase.verifyEqual(region.NumCheckPoints, 3);
            testCase.verifyEqual(region.Moments, Z.'*Z/3, AbsTol=1e-14);
            % A callback of the wrong shape fails everywhere.
            region = describe(ConstraintFcn=@(runs) true, FallbackRuns=runsOf(schema, points));
            testCase.verifyEqual(region.Source, "candidates");
            region = describe(ConstraintFcn=never);
            testCase.verifyEqual(region.Source, "plan-runs");
            testCase.verifyEmpty(region.Moments);
            testCase.verifySize(region.CheckRows, [0 3]);
            % The plan's own runs: the mean leverage is q/n.
            plan = planOf(schema, [-1 -1; 1 -1; -1 1; 1 1], "linear");
            plan.Region = struct('ConstraintFcn', never);
            result = patworks.doe.diagnostics(plan);
            testCase.verifyEqual(result.PredictionRegion, struct('Source', "plan-runs", ...
                'NumPoints', 4, 'MomentRank', 3, 'CheckSource', "plan-runs", 'NumCheckPoints', 4));
            testCase.verifyEqual(result.AveragePredictionVariance, 3/4, AbsTol=1e-12);
        end

        % --- Diagnostics ----------------------------------------------------
        function factorialClosedForms(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Randomize=false);
            verifySummary(testCase, plan.Diagnostics, [1, 5/12, 3/4, 1]);
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion, struct('Source', "analytic", ...
                'NumPoints', 0, 'MomentRank', 3, 'CheckSource', "grid+plan-runs", ...
                'NumCheckPoints', 13));
            schema = patworks.doe.FactorSchema(["Temperature", "pH"], ...
                Bounds=[20 80; 4 8], Levels={[20 50 80], [4 6 8]});
            plan = patworks.doe.design(schema, Model="quadratic", Randomize=false);
            verifySummary(testCase, plan.Diagnostics, [5184^(1/6)/9, 0.45, 29/36, 24/29]);
        end
        function existingFieldsKeepTheirValues(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Randomize=false);
            info = patworks.doe.diagnostics(plan);
            testCase.verifyEqual(string(fieldnames(info)).', ["Rank", "NumTerms", "NumRuns", ...
                "ResidualDegreesOfFreedom", "IsFullRank", "ConditionNumber", ...
                "SingularValues", "AliasDirections", "NormalizedTermGram", ...
                "PredictionVariance", "Leverage", "LogDetInformation", "TermNames", ...
                "DroppedMixtureFactors", "Scope", "DEfficiency", "AveragePredictionVariance", ...
                "MaxPredictionVariance", "GEfficiency", "PredictionRegion", ...
                "RelativeStandardError", "WholePlotDegreesOfFreedom", "BlockDegreesOfFreedom", ...
                "RunDegreesOfFreedom", "ErrorStructure"]);
            testCase.verifyEqual([info.Rank, info.NumTerms, info.NumRuns, ...
                info.ResidualDegreesOfFreedom], [3 3 4 1]);
            testCase.verifyTrue(info.IsFullRank);
            testCase.verifyEqual(info.ConditionNumber, 1, AbsTol=1e-12);
            testCase.verifyEqual(info.SingularValues, [2; 2; 2], AbsTol=1e-12);
            testCase.verifyEmpty(info.AliasDirections);
            testCase.verifyEqual(info.NormalizedTermGram, eye(3), AbsTol=1e-12);
            testCase.verifyEmpty(info.PredictionVariance);
            testCase.verifyEqual(info.Leverage, repmat(3/4, 4, 1), AbsTol=1e-12);
            testCase.verifyEqual(info.LogDetInformation, log(64), AbsTol=1e-12);
            testCase.verifyEqual(info.TermNames, ["Intercept", "Temperature", "pH"]);
            testCase.verifyEmpty(info.DroppedMixtureFactors);
        end
        function maximumIsALowerBound(testCase)
            stored = named(reference('doe_optimal_reference.json').cases, 'quadratic2_n8_repeats');
            optimal = reshape(stored.OptimalI, [], 8);
            schema = boxOf(["x", "y"]);
            plan = planOf(schema, stored.C(optimal(1, :), 2:3), "quadratic");
            info = patworks.doe.diagnostics(plan);
            testCase.verifyEqual(info.AveragePredictionVariance, stored.BestI, RelTol=1e-9);
            testCase.verifyEqual(info.MaxPredictionVariance, 1.3076923, AbsTol=1e-7);
            % The variance is larger between the grid points.
            between = patworks.doe.diagnostics(plan, PredictionRuns=runsOf(schema, [-0.1 1]));
            testCase.verifyEqual(between.PredictionVariance, 1.3192731, AbsTol=1e-7);
            testCase.verifyLessThan(info.MaxPredictionVariance, between.PredictionVariance);
        end
        function rankDeficientPlan(testCase)
            plan = planOf(boxOf(["x", "y"]), [-1 -1; 0 0; 1 1], "linear");
            info = patworks.doe.diagnostics(plan);
            testCase.verifyFalse(info.IsFullRank);
            testCase.verifyEqual(info.DEfficiency, 0);
            testCase.verifyEqual([info.AveragePredictionVariance, ...
                info.MaxPredictionVariance, info.GEfficiency], NaN(1, 3));
            testCase.verifyEmpty(info.PredictionVariance);
            testCase.verifyEqual(info.PredictionRegion.Source, "analytic");
            testCase.verifyEqual(info.PredictionRegion.NumCheckPoints, 12);
            info = patworks.doe.diagnostics(plan, PredictionRuns=plan.PhysicalRuns(1:2, :));
            testCase.verifyEqual(info.PredictionVariance, NaN(2, 1));
            testCase.verifyEqual(info.PredictionRegion.NumPoints, 2);
        end
        function constrainedPlanUsesItsRegion(testCase)
            % Three runs at the corners of the triangle x1 + x2 <= 0: the
            % variance is the sum of the squared barycentric coordinates,
            % 1 at a corner and 3*(1/6) on average.
            plan = planOf(boxOf(["x1", "x2"]), [-1 -1; 1 -1; -1 1], "linear");
            plan.Region = struct('ConstraintFcn', @(runs) runs.x1 + runs.x2 <= 0);
            info = patworks.doe.diagnostics(plan);
            testCase.verifyEqual(info.PredictionRegion, struct('Source', "sampled", ...
                'NumPoints', 20000, 'MomentRank', 3, ...
                'CheckSource', "grid+sample+plan-runs", 'NumCheckPoints', 20009));
            testCase.verifyEqual(info.AveragePredictionVariance, 1/2, AbsTol=0.01);
            testCase.verifyEqual(info.MaxPredictionVariance, 1, AbsTol=1e-12);
            testCase.verifyEqual(info.GEfficiency, 1, AbsTol=1e-12);
        end
        function standaloneCallReproducesPlanDiagnostics(testCase)
            plan = patworks.doe.design(boxOf(["x1", "x2"]), Randomize=false, ...
                ConstraintFcn=@(runs) runs.x1 + runs.x2 <= 0);
            testCase.verifyTrue(isequaln(patworks.doe.diagnostics(plan), plan.Diagnostics));
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion.Source, "sampled");
            % A plan without a stored region is treated as unconstrained.
            plan = rmfield(plan, 'Region');
            info = patworks.doe.diagnostics(plan);
            testCase.verifyEqual(info.PredictionRegion.Source, "analytic");
            testCase.verifyEqual(info.LogDetInformation, plan.Diagnostics.LogDetInformation);
        end
        function predictionRunsOption(testCase)
            schema = boxOf(["x", "y"]);
            design = [-1 -1; 1 -1; -1 1; 1 1; 0 0; 1 0; 0 1];
            points = [0 0; 0.5 -0.5; 1 1; -1 0.25];
            plan = planOf(schema, design, "quadratic");
            info = patworks.doe.diagnostics(plan, PredictionRuns=runsOf(schema, points));
            C = quadraticRows(design); Z = quadraticRows(points);
            expected = sum((Z/(C.'*C)).*Z, 2);
            testCase.verifyEqual(info.PredictionVariance, expected, RelTol=1e-10);
            testCase.verifyEqual(info.AveragePredictionVariance, mean(expected), RelTol=1e-10);
            testCase.verifyEqual(info.MaxPredictionVariance, max(expected), RelTol=1e-10);
            testCase.verifyEqual(info.GEfficiency, 6/(7*max(expected)), RelTol=1e-10);
            testCase.verifyEqual(info.PredictionRegion, struct('Source', "prediction-runs", ...
                'NumPoints', 4, 'MomentRank', 4, 'CheckSource', "prediction-runs", ...
                'NumCheckPoints', 4));
            % Runs stored in the plan count as well; the option replaces them.
            plan.Region = struct('PredictionRuns', runsOf(schema, points));
            testCase.verifyTrue(isequaln(patworks.doe.diagnostics(plan), info));
            single = patworks.doe.diagnostics(plan, PredictionRuns=runsOf(schema, points(2, :)));
            testCase.verifyEqual(single.PredictionVariance, expected(2), RelTol=1e-10);
            testCase.verifyEqual(single.AveragePredictionVariance, expected(2), RelTol=1e-10);
        end
        function illConditionedPlanUsesQR(testCase)
            stored = named(reference('doe_optimal_reference.json').cases, 'narrow_mixture_n7');
            optimal = reshape(stored.OptimalD, [], 7);
            parts = stored.C(optimal(1, :), 2:3);
            schema = mixtureOf([0.330 0.333; 0.330 0.333; 0.334 0.340]);
            plan = planOf(schema, [parts, 1 - sum(parts, 2)], "quadratic");
            info = patworks.doe.diagnostics(plan);
            testCase.verifyGreaterThan(info.ConditionNumber, 1e6);
            testCase.verifyEqual(info.LogDetInformation, stored.BestLogDet, AbsTol=1e-6);
            region = regionOf(schema, "quadratic");
            testCase.verifyEqual(region.Source, "sampled");
            testCase.verifyEqual(region.MomentRank, 6);
            % Independent route through the singular vectors. With C'*C
            % instead of the QR factor the average is wrong by about 1e-5.
            [~, S, V] = svd(quadraticRows(parts), "econ");
            expected = mean(sum((region.Rows*V./diag(S).').^2, 2));
            testCase.verifyEqual(info.AveragePredictionVariance, expected, RelTol=1e-8);
        end
    end
end

function data = reference(file)
    data = jsondecode(fileread(fullfile( ...
        fileparts(mfilename('fullpath')), 'fixtures', file)));
end

function entry = named(list, name)
    % Objects with equal keys decode to a struct array, others to a cell.
    if isstruct(list), list = num2cell(list); end
    entry = list{cellfun(@(item) strcmp(item.Name, name), list)};
end

function schema = boxOf(names)
    schema = patworks.doe.FactorSchema(names, Bounds=repmat([-1 1], numel(names), 1));
end

function schema = mixtureOf(bounds)
    schema = patworks.doe.FactorSchema(["A", "B", "C"], ...
        Types=["mixture", "mixture", "mixture"], Bounds=bounds);
end

function [schema, model, constraint] = regionProblem(name)
    % The problems of RegionCases in make_doe_exchange_fixture.py.
    model = "linear"; constraint = [];
    switch name
        case 'guide_mixture_process'
            schema = patworks.doe.FactorSchema( ...
                ["Temperature", "pH", "Water", "Ethanol", "Acetone"], ...
                Types=["continuous", "continuous", "mixture", "mixture", "mixture"], ...
                Bounds=[20 80; 4 8; 0.2 0.8; 0 0.8; 0 0.8]);
            constraint = @(runs) ~(runs.Temperature > 70 & runs.Acetone > 0.5);
        case 'bounded_mixture'
            schema = mixtureOf([0.1 0.7; 0.1 0.7; 0 0.6]); model = "quadratic";
        case 'one_part_at_most_0p02'
            schema = mixtureOf([0 0.02; 0 1; 0 1]);
        case 'one_part_at_most_0p001'
            schema = mixtureOf([0 0.001; 0 1; 0 1]);
        case 'one_part_at_most_0p0002'
            schema = mixtureOf([0 0.0002; 0 1; 0 1]);
        case 'narrow_mixture'
            schema = mixtureOf([0.330 0.333; 0.330 0.333; 0.334 0.340]);
        case 'triangle'
            schema = boxOf(["x1", "x2"]); constraint = @(runs) runs.x1 + runs.x2 <= 0;
        case 'constraint_3_percent'
            schema = boxOf(["x1", "x2"]); constraint = @(runs) runs.x1 > 0.94;
        case 'constraint_half_percent'
            schema = boxOf(["x1", "x2"]); constraint = @(runs) runs.x1 > 0.99;
        case 'constraint_never'
            schema = boxOf(["x1", "x2"]); constraint = @(runs) runs.x1 == 0.123;
    end
end

function runs = runsOf(schema, coded)
    runs = schema.decode(array2table(coded, VariableNames=cellstr(schema.Names)));
end

function info = modelTerms(schema, model)
    [~, info] = patworks.doe.modelMatrix(schema, ...
        runsOf(schema, zeros(0, numel(schema.Names))), Model=model);
end

function region = regionOf(schema, model)
    region = patworks.doe.internal.predictionRegion(schema, modelTerms(schema, model));
end

function plan = planOf(schema, coded, model)
    % The fields diagnostics needs, as in a plan made by hand.
    plan = struct('Schema', schema, 'PhysicalRuns', runsOf(schema, coded), ...
        'Model', model, 'Terms', []);
end

function rows = quadraticRows(points)
    % Columns 1, x, y, x*y, x^2, y^2, the order of modelMatrix.
    x = points(:, 1); y = points(:, 2);
    rows = [ones(size(x)), x, y, x.*y, x.^2, y.^2];
end

function mask = failsOnLargeTables(runs)
    if height(runs) > 100
        error('patworksTest:TableTooLarge', 'This callback handles 100 rows.');
    end
    mask = true(height(runs), 1);
end

function verifySummary(testCase, info, expected)
    testCase.verifyEqual([info.DEfficiency, info.AveragePredictionVariance, ...
        info.MaxPredictionVariance, info.GEfficiency], expected, AbsTol=1e-12);
end

function verifyInsideBounds(testCase, schema, info, rows)
    % The columns after the intercept are the factors that are kept in the
    % model; the part left out of the mixture is 1 minus the others.
    values = rows(:, 1 + (1:numel(info.BasisFactorIndices)));
    bounds = schema.Bounds(info.BasisFactorIndices, :);
    isPart = schema.Types(info.BasisFactorIndices) == "mixture";
    bounds(~isPart, :) = repmat([-1 1], sum(~isPart), 1);
    if any(isPart)
        values(:, end+1) = 1 - sum(values(:, isPart), 2);
        bounds(end+1, :) = schema.Bounds(schema.Names == info.DroppedMixtureFactors, :);
    end
    testCase.verifyGreaterThanOrEqual(min(values, [], 1), bounds(:, 1).' - 2e-12);
    testCase.verifyLessThanOrEqual(max(values, [], 1), bounds(:, 2).' + 2e-12);
end
