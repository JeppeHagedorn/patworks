classdef DOEMixtureRegionTest < matlab.unittest.TestCase
    %DOEMixtureRegionTest - Check the vertices and centroids of bounded mixtures
    %   Expected points come from doe_screening_reference.json (an independent
    %   Python enumeration of all sets of active bounds), from the published
    %   flare experiment of McLean and Anderson (1966), or from closed forms.
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        % --- Points of one region -------------------------------------------
        function pointsMatchBruteForce(testCase)
            regions = referenceRegions();
            regions = regions([regions.MaxDimension] <= 2);
            testCase.assertNumElements(regions, 27);
            for k = 1:numel(regions)
                expected = regions(k);
                [points, dimension, reached] = patworks.doe.internal.mixtureRegion( ...
                    expected.Bounds(:, 1), expected.Bounds(:, 2), expected.MaxDimension, 50000);
                label = expected.Name + ", faces to dimension " + expected.MaxDimension;
                testCase.verifyEqual(points, expected.Points, label, AbsTol=1e-9);
                testCase.verifyEqual(dimension, expected.Dimension, label);
                testCase.verifyEqual(reached, expected.MaxDimension, label);
            end
        end
        function flareDesignIsPublished(testCase)
            [points, dimension] = patworks.doe.internal.mixtureRegion( ...
                [0.40 0.10 0.10 0.03], [0.60 0.50 0.50 0.08], 2, 100);
            % Eight vertices, six face centroids and the overall centroid.
            published = [0.60 0.27 0.10 0.03; 0.60 0.22 0.10 0.08; ...
                0.60 0.10 0.27 0.03; 0.60 0.10 0.22 0.08; ...
                0.40 0.47 0.10 0.03; 0.40 0.42 0.10 0.08; ...
                0.40 0.10 0.47 0.03; 0.40 0.10 0.42 0.08; ...
                0.60 0.1725 0.1725 0.055; 0.50 0.345 0.10 0.055; ...
                0.50 0.235 0.235 0.03; 0.50 0.21 0.21 0.08; ...
                0.50 0.10 0.345 0.055; 0.40 0.2725 0.2725 0.055; ...
                0.50 0.2225 0.2225 0.055];
            testCase.verifyEqual(points(dimension ~= 1, :), published, AbsTol=1e-12);
            testCase.verifyEqual(sum(dimension == [0 1 2 3], 1), [8 12 6 1]);
        end
        function tenPartsCountedInClosedForm(testCase)
            % Shifted and scaled to [0,1] the parts sum to 10/3: a vertex has
            % one free part and three of the other nine at the upper bound.
            [points, dimension, reached] = tenParts(12181);
            testCase.verifySize(points, [12181 10]);
            testCase.verifyEqual(sum(dimension == [0 1 2 9], 1), ...
                [10*nchoosek(9, 3), 45*(nchoosek(8, 2) + nchoosek(8, 3)), ...
                120*(nchoosek(7, 1) + nchoosek(7, 2) + nchoosek(7, 3)), 1]);
            testCase.verifyEqual(reached, 2);
            testCase.verifyEqual(sum(points, 2), ones(12181, 1), AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(min(points, [], 'all'), 0.05 - 1e-12);
            testCase.verifyLessThanOrEqual(max(points, [], 'all'), 0.20 + 1e-12);
        end
        function limitKeepsCompleteLevels(testCase)
            for limit = [5000 12180]
                [points, dimension, reached] = tenParts(limit);
                testCase.verifySize(points, [4621 10]);
                testCase.verifyEqual(reached, 1);
                testCase.verifyEqual(sum(dimension == [0 1 2 9], 1), [840 3780 0 1]);
            end
            [points, ~, reached] = tenParts(841);
            testCase.verifySize(points, [841 10]);
            testCase.verifyEqual(reached, 0);
            [points, dimension, reached] = tenParts(100);
            testCase.verifySize(points, [0 10]);
            testCase.verifySize(dimension, [0 1]);
            testCase.verifyEqual(reached, -1);
            [points, ~, reached] = patworks.doe.internal.mixtureRegion( ...
                zeros(1, 15), repmat(0.5, 1, 15), 2, 50000);
            testCase.verifySize(points, [0 15]);
            testCase.verifyEqual(reached, -1);
        end
        function singlePartAndSinglePoint(testCase)
            [points, dimension, reached] = patworks.doe.internal.mixtureRegion(0.2, 1, 2, 10);
            testCase.verifyEqual({points, dimension, reached}, {1, 0, 2});
            % The lower bounds add up to one, then the upper bounds.
            [points, dimension, reached] = patworks.doe.internal.mixtureRegion( ...
                [0.2 0.3 0.5], [0.5 0.6 0.9], 2, 10);
            testCase.verifyEqual(points, [0.2 0.3 0.5], AbsTol=1e-12);
            testCase.verifyEqual([dimension reached], [0 2]);
            points = patworks.doe.internal.mixtureRegion([0 0.5], [0.4 0.6], 2, 10);
            testCase.verifyEqual(points, [0.4 0.6], AbsTol=1e-12);
            % Two parts: a line with its two ends and its middle.
            [points, dimension] = patworks.doe.internal.mixtureRegion( ...
                [0.2 0.3], [0.7 0.8], 2, 10);
            testCase.verifyEqual(points, [0.7 0.3; 0.2 0.8; 0.45 0.55], AbsTol=1e-12);
            testCase.verifyEqual(dimension, [0; 0; 1]);
        end
        function impossibleBoundsGiveNoPoints(testCase)
            [points, ~, reached] = patworks.doe.internal.mixtureRegion( ...
                [0.5 0.6], [0.7 0.7], 2, 10);
            testCase.verifySize(points, [0 2]);
            testCase.verifyEqual(reached, -1);
            [points, ~, reached] = patworks.doe.internal.mixtureRegion(0.1, 0.5, 2, 10);
            testCase.verifySize(points, [0 1]);
            testCase.verifyEqual(reached, -1);
        end

        % --- Candidate grid -------------------------------------------------
        function simplexCentroidHasAllSubsets(testCase)
            [runs, count, status, used] = patworks.doe.internal.candidateGrid( ...
                mixtureOf([0.2 1; 0.1 1; 0.05 1]), 3, true, 7, "simplex-centroid");
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 7);
            testCase.verifyEqual(used, "simplex-centroid");
            weights = [1 0 0; 0 1 0; 0 0 1; 1/2 1/2 0; 1/2 0 1/2; 0 1/2 1/2; 1/3 1/3 1/3];
            testCase.verifyEqual(runs{:, :}, [0.2 0.1 0.05] + 0.65*weights, AbsTol=1e-12);
            % An upper bound that only touches the simplex is inactive.
            [~, count, status] = patworks.doe.internal.candidateGrid( ...
                mixtureOf([0.2 0.85; 0.1 0.75; 0.05 0.7]), 3, true, 7, "simplex-centroid");
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 7);
            [runs, count, status] = patworks.doe.internal.candidateGrid( ...
                mixtureOf([0.2 1; 0.1 1; 0.05 1]), 3, true, 6, "simplex-centroid");
            testCase.verifyEqual(status, "too-large");
            testCase.verifyEqual(count, 7);
            testCase.verifyEqual(height(runs), 0);
        end
        function simplexCentroidMatchesBruteForce(testCase)
            regions = referenceRegions();
            names = string({regions.Name});
            for name = ["simplex4", "lowerBounds"]
                rows = find(names == name);
                [~, last] = max([regions(rows).MaxDimension]);
                expected = regions(rows(last));
                runs = patworks.doe.internal.candidateGrid( ...
                    mixtureOf(expected.Bounds), 3, true, 100, "simplex-centroid");
                testCase.verifyEqual(runs{:, :}, expected.Points, name, AbsTol=1e-9);
            end
        end
        function upperBoundRefusesSimplexCentroid(testCase)
            for upper = {[0.7 1 1], [0.5 0.5 0.5]}
                [runs, count, status] = patworks.doe.internal.candidateGrid( ...
                    mixtureOf([zeros(3, 1), upper{1}.']), 3, true, 100, "simplex-centroid");
                testCase.verifyEqual(status, "not-a-simplex");
                testCase.verifyEqual(count, 0);
                testCase.verifyEqual(height(runs), 0);
            end
        end
        function tabletHasNoLatticePoints(testCase)
            for degree = [3 5 10]
                [~, count, status] = patworks.doe.internal.candidateGrid( ...
                    tablet(), degree, true, 50000, "lattice");
                testCase.verifyEqual(status, "empty");
                testCase.verifyEqual(count, 0);
            end
            [runs, count, status, used] = patworks.doe.internal.candidateGrid( ...
                tablet(), 3, true, 107, "vertices");
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 107);
            testCase.verifyEqual(height(runs), 107);
            testCase.verifyEqual(used, "vertices+edges+faces");
        end
        function latticeIsTheDefault(testCase)
            schema = mixtureOf([0.2 0.8; 0 0.8; 0 0.8]);
            [runs, count, status, used] = patworks.doe.internal.candidateGrid( ...
                schema, 5, true, 100);
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 14);
            testCase.verifyEqual(used, "lattice");
            asked = patworks.doe.internal.candidateGrid(schema, 5, true, 100, "lattice");
            testCase.verifyEqual(asked, runs);
            % Four vertices, four edge centroids and the overall centroid.
            [~, count, ~, used] = patworks.doe.internal.candidateGrid( ...
                schema, 5, true, 100, "auto");
            testCase.verifyEqual(count, 9);
            testCase.verifyEqual(used, "vertices+edges+faces");
            % Without a mixture there is nothing to choose.
            factor = patworks.doe.FactorSchema("Temperature", Bounds=[20 80]);
            [~, count, ~, used] = patworks.doe.internal.candidateGrid( ...
                factor, 3, true, 100, "auto");
            testCase.verifyEqual(count, 3);
            testCase.verifySize(used, [1 0]);
        end
        function autoTreatsGroupsSeparately(testCase)
            % A free pair, a process factor and a bounded pair.
            schema = patworks.doe.FactorSchema(["A", "Temperature", "C", "B", "D"], ...
                Types=["mixture", "continuous", "mixture", "mixture", "mixture"], ...
                Bounds=[0 1; 20 80; 0.2 0.5; 0 1; 0.5 0.8], ...
                MixtureGroups=["first", "", "second", "first", "second"]);
            [runs, count, status, used] = patworks.doe.internal.candidateGrid( ...
                schema, 1, true, 100, "auto");
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 18);
            testCase.verifyEqual(used, ["lattice", "vertices+edges+faces"]);
            testCase.verifyEqual(runs.A, repmat([0; 1], 9, 1));
            testCase.verifyEqual(runs.B, repmat([1; 0], 9, 1));
            testCase.verifyEqual(runs.Temperature, ...
                repmat([20; 20; 50; 50; 80; 80], 3, 1), AbsTol=1e-12);
            testCase.verifyEqual(runs.C, repelem([0.5; 0.2; 0.35], 6, 1), AbsTol=1e-12);
            testCase.verifyEqual(runs.D, repelem([0.5; 0.8; 0.65], 6, 1), AbsTol=1e-12);
        end
        function autoDropsFacesFirst(testCase)
            % Five parts of at most 0.5: 10 vertices, 30 edges, 30 faces. With
            % six process factors at three levels the grid has 729 times as
            % many rows as there are mixtures.
            names = ["Part" + string(1:5), "Factor" + string(1:6)];
            schema = patworks.doe.FactorSchema(names, ...
                Types=[repmat("mixture", 1, 5), repmat("continuous", 1, 6)], ...
                Bounds=[repmat([0 0.5], 5, 1); repmat([-1 1], 6, 1)]);
            [runs, count, status, used] = patworks.doe.internal.candidateGrid( ...
                schema, 3, true, 50000, "auto");
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 41*729);
            testCase.verifyEqual(height(runs), 29889);
            testCase.verifyEqual(used, "vertices+edges");
            [runs, count, status] = patworks.doe.internal.candidateGrid( ...
                schema, 3, true, 50000, "vertices");
            testCase.verifyEqual(status, "too-large");
            testCase.verifyEqual(count, 71*729);
            testCase.verifyEqual(height(runs), 0);
        end
        function autoFallsBackLevelByLevel(testCase)
            limits = [107 106 72]; counts = [107 73 25];
            used = ["vertices+edges+faces", "vertices+edges", "vertices"];
            for k = 1:numel(limits)
                [~, count, status, level] = patworks.doe.internal.candidateGrid( ...
                    tablet(), 2, true, limits(k), "auto");
                testCase.verifyEqual(status, "ok");
                testCase.verifyEqual(count, counts(k));
                testCase.verifyEqual(level, used(k));
            end
            [~, count, status, level] = patworks.doe.internal.candidateGrid( ...
                tablet(), 2, true, 24, "auto");
            testCase.verifyEqual(status, "empty");
            testCase.verifyEqual(count, 0);
            testCase.verifyEqual(level, "lattice");
            % More than 14 parts are not enumerated: 105 pairs of 0.5.
            [~, count, status, level] = patworks.doe.internal.candidateGrid( ...
                fifteenParts(), 2, true, 20000, "auto");
            testCase.verifyEqual(status, "ok");
            testCase.verifyEqual(count, 105);
            testCase.verifyEqual(level, "lattice");
            [~, count, status] = patworks.doe.internal.candidateGrid( ...
                fifteenParts(), 2, true, 20000, "vertices");
            testCase.verifyEqual(status, "too-large");
            testCase.verifyEqual(count, NaN);
        end
        function crossedWithProcessFactor(testCase)
            parts = tablet();
            schema = patworks.doe.FactorSchema(["Temperature", parts.Names], ...
                Types=["continuous", parts.Types], Bounds=[20 80; parts.Bounds]);
            [runs, count] = patworks.doe.internal.candidateGrid( ...
                schema, 3, true, 1000, "auto");
            points = patworks.doe.internal.mixtureRegion( ...
                parts.Bounds(:, 1), parts.Bounds(:, 2), 2, 1000);
            testCase.verifyEqual(count, 321);
            testCase.verifyEqual(runs.Temperature, repmat([20; 50; 80], 107, 1), AbsTol=1e-12);
            testCase.verifyEqual(runs{:, 2:6}, repelem(points, 3, 1), AbsTol=1e-14);
        end
        function verticesGiveBetterPlansThanTheLattice(testCase)
            schema = blend();
            value = [0 0]; choices = ["auto", "lattice"];
            for k = 1:2
                runs = patworks.doe.internal.candidateGrid(schema, 10, true, 1000, choices(k));
                matrix = patworks.doe.modelMatrix(schema, runs, Model="quadratic");
                [~, info] = patworks.doe.internal.exchangeDesign(matrix, 10, ...
                    AvoidDuplicates=false);
                value(k) = info.LogDet;
            end
            % D-efficiencies of 10-run plans for six terms; about 2.6 times.
            testCase.verifyGreaterThan(exp((value(1) - value(2))/6), 2);
        end

        % --- Plans from patworks.doe.design ---------------------------------
        function mixtureFamilyUsesTheRequestedPoints(testCase)
            schema = tablet();
            call = @(varargin) patworks.doe.design(schema, Family="mixture", ...
                Randomize=false, varargin{:});
            testCase.verifyError(@() call(), 'patworks:doe:NoFeasibleRuns');
            testCase.verifyError(@() call('MixturePoints', "simplex-centroid"), ...
                'patworks:doe:MixtureBounds');
            plan = call('MixturePoints', "vertices");
            testCase.verifyEqual(plan.PhysicalRuns{:, :}, ...
                patworks.doe.internal.mixtureRegion(schema.Bounds(:, 1), ...
                schema.Bounds(:, 2), 2, 1000), AbsTol=1e-14);
            testCase.verifyEqual(plan.Provenance.MixturePoints, "vertices+edges+faces");
            testCase.verifyEqual(plan.Provenance.CandidateCount, 107);
            % The lattice stays the default of this family, also with bounds.
            schema = mixtureOf([0.2 0.8; 0 0.8; 0 0.8]);
            plan = patworks.doe.design(schema, Family="mixture", Randomize=false);
            asked = patworks.doe.design(schema, Family="mixture", Randomize=false, ...
                MixturePoints="lattice", MixtureDegree=3);
            testCase.verifyEqual(plan.PhysicalRuns, asked.PhysicalRuns);
            testCase.verifyEqual(height(asked.PhysicalRuns), 5);
            % Seven equal blends of three free parts.
            plan = patworks.doe.design(mixtureOf(repmat([0 1], 3, 1)), Family="mixture", ...
                MixturePoints="simplex-centroid");
            testCase.verifyEqual(height(plan.PhysicalRuns), 7);
            testCase.verifyEqual(plan.Provenance.MixturePoints, "simplex-centroid");
            testCase.verifyError(@() patworks.doe.design(fifteenParts(), Family="mixture", ...
                MixturePoints="vertices"), 'patworks:doe:CandidateBudget');
        end
        function explicitDegreeKeepsTheLattice(testCase)
            schema = patworks.doe.FactorSchema( ...
                ["Temperature", "pH", "Water", "Ethanol", "Acetone"], ...
                Types=["continuous", "continuous", "mixture", "mixture", "mixture"], ...
                Bounds=[20 80; 4 8; .2 .8; 0 .8; 0 .8]);
            call = @(varargin) patworks.doe.design(schema, Family="d-optimal", NumRuns=16, ...
                NumStarts=2, ConstraintFcn=@(r) ~(r.Temperature > 70 & r.Acetone > .5), ...
                varargin{:});
            plan = call('MixtureDegree', 5);
            testCase.verifyEqual(plan.Provenance.MixturePoints, "lattice");
            testCase.verifyEqual(plan.Provenance.CandidateCount, 117);
            testCase.verifyEqual(plan.Provenance.AlgorithmSettings.MixturePoints, "auto");
            % Asked for by name, the vertices win over the degree.
            for options = {{}, {'MixtureDegree', 5, 'MixturePoints', "vertices"}}
                plan = call(options{1}{:});
                testCase.verifyEqual(plan.Provenance.MixturePoints, "vertices+edges+faces");
                testCase.verifyLessThanOrEqual(plan.Provenance.CandidateCount, 81);
            end
            % Free parts keep the lattice.
            plan = patworks.doe.design(mixtureOf(repmat([0 1], 3, 1)), Family="d-optimal", ...
                NumRuns=6, Model="quadratic");
            testCase.verifyEqual(plan.Provenance.MixturePoints, "lattice");
            testCase.verifyEqual(plan.Provenance.CandidateCount, 10);
        end
        function optimalUsesVertices(testCase)
            call = @(varargin) patworks.doe.design(blend(), Family="d-optimal", NumRuns=10, ...
                Model="quadratic", AvoidDuplicates=false, varargin{:});
            vertices = call(); lattice = call('MixtureDegree', 10);
            testCase.verifyEqual(vertices.Provenance.CandidateCount, 13);
            testCase.verifyGreaterThan(vertices.Diagnostics.DEfficiency, ...
                2*lattice.Diagnostics.DEfficiency);
        end
        function verticesAreCrossedWithTheOtherFactors(testCase)
            parts = tablet();
            schema = patworks.doe.FactorSchema(["Temperature", parts.Names], ...
                Types=["continuous", parts.Types], Bounds=[20 80; parts.Bounds]);
            plan = patworks.doe.design(schema, Family="mixture", MixturePoints="vertices");
            testCase.verifyEqual(height(plan.PhysicalRuns), 2*107);
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=8, NumStarts=2);
            testCase.verifyEqual(plan.Provenance.CandidateCount, 3*107);
        end
        function plansDropFacesFirst(testCase)
            % The grid of autoDropsFacesFirst.
            names = ["Part" + string(1:5), "Factor" + string(1:6)];
            schema = patworks.doe.FactorSchema(names, ...
                Types=[repmat("mixture", 1, 5), repmat("continuous", 1, 6)], ...
                Bounds=[repmat([0 0.5], 5, 1); repmat([-1 1], 6, 1)]);
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=14, NumStarts=1);
            testCase.verifyEqual(plan.Provenance.CandidateCount, 29889);
            testCase.verifyEqual(plan.Provenance.MixturePoints, "vertices+edges");
            testCase.verifyError(@() patworks.doe.design(schema, Family="d-optimal", ...
                NumRuns=14, MixturePoints="vertices"), 'patworks:doe:CandidateBudget');
        end
        function autoFallsBackToTheLattice(testCase)
            % Only multiples of 1/3 are allowed: one of the 13 vertices and
            % centroids, but all seven lattice points inside the bounds.
            schema = mixtureOf(repmat([0 0.7], 3, 1));
            thirds = @(runs) all(abs(3*runs{:, :} - round(3*runs{:, :})) < 1e-9, 2);
            call = @(varargin) patworks.doe.design(schema, Family="d-optimal", NumRuns=4, ...
                ConstraintFcn=thirds, varargin{:});
            plan = call();
            testCase.verifyEqual(plan.Provenance.MixturePoints, "lattice");
            testCase.verifyEqual(plan.Provenance.CandidateCount, 7);
            testCase.verifyError(@() call('MixturePoints', "vertices"), ...
                'patworks:doe:RankDeficient');
            % When neither works, the error is that of the vertices: too few
            % for 200 different runs, while the lattice is empty.
            testCase.verifyError(@() patworks.doe.design(tablet(), Family="d-optimal", ...
                NumRuns=200), 'patworks:doe:RunBudget');
        end

        % --- Prediction region ----------------------------------------------
        function largestVarianceIsAtAVertex(testCase)
            % For a linear model the variance is convex, so its maximum over
            % the region is at one of these six vertices.
            schema = blend();
            vertices = [0.67 0.28 0.05; 0.67 0.13 0.20; 0.43 0.52 0.05; ...
                0.43 0.13 0.44; 0.21 0.52 0.27; 0.21 0.35 0.44];
            design = [0.5 0.3 0.2; 0.4 0.4 0.2; 0.4 0.3 0.3; 0.45 0.35 0.2];
            plan = planOf(schema, design);
            info = patworks.doe.diagnostics(plan);
            C = [ones(4, 1), design(:, 1:2)]; Z = [ones(6, 1), vertices(:, 1:2)];
            expected = max(sum((Z/(C.'*C)).*Z, 2));
            testCase.verifyEqual(info.MaxPredictionVariance, expected, RelTol=1e-8);
            testCase.verifyEqual(info.PredictionRegion.CheckSource, "grid+sample+plan-runs");
            testCase.verifyEqual(info.PredictionRegion.NumCheckPoints, 13 + 20000 + 4);
        end
        function diagnosticsNeverNeedVertices(testCase)
            % All 105 pairs of 15 parts. With M = (13*I + J)/4 the variance at
            % x is (x*x' - 1/28)*4/13; x*x' is at most 1/2 when no part
            % exceeds 0.5, so the maximum is 15/105, at the runs.
            plan = patworks.doe.design(fifteenParts(), Family="mixture", MixtureDegree=2);
            testCase.verifyEqual(height(plan.PhysicalRuns), 105);
            testCase.verifyEqual(plan.Diagnostics.MaxPredictionVariance, 1/7, RelTol=1e-9);
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion.CheckSource, ...
                "grid+sample+plan-runs");
            testCase.verifyTrue(isequaln(patworks.doe.diagnostics(plan), plan.Diagnostics));
            % A plan whose mixture lattice is empty.
            schema = tablet();
            points = patworks.doe.internal.mixtureRegion( ...
                schema.Bounds(:, 1), schema.Bounds(:, 2), 0, 100);
            info = patworks.doe.diagnostics(planOf(schema, points));
            testCase.verifyTrue(isfinite(info.MaxPredictionVariance));
            testCase.verifyTrue(startsWith(info.PredictionRegion.CheckSource, "grid+"));
        end
        function averageOverAGridUsesTheLattice(testCase)
            % A slice too thin to sample. The lattice of degree 3 has the four
            % points A = 0, B = 0, 1/3, 2/3, 1 there.
            schema = mixtureOf([0 0.0002; 0 1; 0 1]);
            region = regionOf(schema);
            testCase.verifyEqual(region.Source, "candidate-grid");
            testCase.verifyEqual(region.NumPoints, 4);
            testCase.verifyEqual(region.Moments, [1 0 1/2; 0 0 0; 1/2 0 7/18], AbsTol=1e-14);
            % Checked there and at 4 vertices, 4 edge centroids, the centroid.
            testCase.verifyEqual(region.CheckSource, "grid");
            testCase.verifyEqual(region.NumCheckPoints, 13);
            % Without a lattice point the listed runs take over.
            schema = mixtureOf([0.0001 0.0002; 0 1; 0 1]);
            points = [0.0001 0.9999 0; 0.0002 0 0.9998; 0.00015 0.5 0.49985];
            region = regionOf(schema, FallbackRuns=runsOf(schema, points));
            testCase.verifyEqual(region.Source, "candidates");
            testCase.verifyEqual(region.CheckSource, "grid+candidates");
            testCase.verifyEqual(region.NumCheckPoints, 12);
        end
    end
end

function regions = referenceRegions()
    % Struct array with Name, Bounds, MaxDimension, Points and Dimension.
    data = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), ...
        'fixtures', 'doe_screening_reference.json')));
    regions = data.Mixture;
end

function [points, dimension, reached] = tenParts(limit)
    [points, dimension, reached] = patworks.doe.internal.mixtureRegion( ...
        repmat(0.05, 1, 10), repmat(0.20, 1, 10), 2, limit);
end

function schema = mixtureOf(bounds)
    count = size(bounds, 1);
    schema = patworks.doe.FactorSchema("Part" + string(1:count), ...
        Types=repmat("mixture", 1, count), Bounds=bounds);
end

function schema = tablet()
    schema = mixtureOf([0.05 0.15; 0.55 0.80; 0.10 0.30; 0.02 0.08; 0.005 0.015]);
end

function schema = blend()
    schema = mixtureOf([0.21 0.67; 0.13 0.52; 0.05 0.44]);
end

function schema = fifteenParts()
    schema = mixtureOf(repmat([0 0.5], 15, 1));
end

function runs = runsOf(schema, coded)
    runs = schema.decode(array2table(coded, VariableNames=cellstr(schema.Names)));
end

function region = regionOf(schema, varargin)
    [~, info] = patworks.doe.modelMatrix(schema, ...
        runsOf(schema, zeros(0, numel(schema.Names))), Model="linear");
    region = patworks.doe.internal.predictionRegion(schema, info, varargin{:});
end

function plan = planOf(schema, coded)
    % The fields diagnostics needs, as in a plan made by hand.
    plan = struct('Schema', schema, 'PhysicalRuns', runsOf(schema, coded), ...
        'Model', "linear", 'Terms', []);
end
