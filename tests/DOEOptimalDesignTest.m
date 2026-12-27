classdef DOEOptimalDesignTest < matlab.unittest.TestCase
    %DOEOptimalDesignTest - Check the D- and I-optimal plans of doe.design
    %   Expected values are exhaustive optima from doe_optimal_reference.json,
    %   closed forms, or the plans that an independent Python implementation
    %   gives for a stated seed (DesignCases of doe_exchange_reference.json).
    %   Every call states Seed and NumStarts.
    properties (TestParameter)
        StoredPlan = {'d_quadratic_two_factors_6_runs', 'i_quadratic_two_factors_8_runs_repeats', ...
            'i_quadratic_three_factors_forced_and_centre', 'i_guide_mixture_process', ...
            'd_guide_mixture_process_quadratic'}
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
        % --- What a seed gives ----------------------------------------------
        function storedSeedGivesStoredPlan(testCase, StoredPlan)
            stored = storedCase(StoredPlan);
            for expected = reshape(stored.Plans, 1, [])
                plan = callOf(StoredPlan, expected.Seed);
                label = StoredPlan + ", seed " + expected.Seed;
                testCase.verifyEqual(plan.Provenance.SelectedCandidateIndices, ...
                    double(expected.SelectedCandidateIndices(:)), label);
                testCase.verifyEqual(plan.Provenance.CandidateCount, stored.CandidateCount, label);
                testCase.verifyEqual(plan.Provenance.Search.BestStart, expected.BestStart, label);
                testCase.verifyEqual(plan.Provenance.Search.RidgeStarts, expected.RidgeStarts, label);
                testCase.verifyEqual(plan.Provenance.Search.CriterionValue, ...
                    expected.SearchValue, label, RelTol=1e-9);
                testCase.verifyEqual(plan.Diagnostics.LogDetInformation, ...
                    expected.LogDetInformation, label, RelTol=1e-9);
                testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, ...
                    expected.AveragePredictionVariance, label, RelTol=1e-9);
            end
        end
        function everyStoredPlanIsTested(testCase)
            testCase.verifyEqual(sort(storedNames()), sort(string(testCase.StoredPlan)));
        end
        function sameSeedSamePlan(testCase, Family)
            stream = RandStream.getGlobalStream(); before = stream.State;
            call = @() patworks.doe.design(doetest.processSchema(), Family=Family, NumRuns=9, ...
                Model="quadratic", AvoidDuplicates=false, NumStarts=4, Seed=31);
            first = call(); second = call();
            testCase.verifyEqual(first.PhysicalRuns, second.PhysicalRuns);
            testCase.verifyEqual(first.RunOrder, second.RunOrder);
            testCase.verifyTrue(isequaln(first.Provenance, second.Provenance));
            testCase.verifyEqual(sort(first.RunOrder), (1:9).');
            testCase.verifySameHandle(RandStream.getGlobalStream(), stream);
            testCase.verifyEqual(stream.State, before);
        end

        % --- Known optima ---------------------------------------------------
        function forcedRunIsCompletedByTheFourCorners(testCase, Family)
            % det 88 and average variance 4/11 for the four corners, the best
            % four of the six candidates next to the run (35, 5).
            plan = patworks.doe.design(doetest.processSchema(), Family=Family, NumRuns=5, ...
                Candidates=sixCandidates(), ForcedRuns=processRuns([35 5]), Seed=9, NumStarts=10);
            testCase.verifyEqual(plan.PhysicalRuns{:, :}, ...
                [35 5; 20 4; 20 8; 80 4; 80 8], AbsTol=1e-12);
            testCase.verifyEqual(plan.RunTypes, ["forced"; repmat("design", 4, 1)]);
            testCase.verifyEqual(plan.Provenance.SelectedCandidateIndices, [1; 2; 5; 6]);
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, log(88), AbsTol=1e-12);
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, 4/11, AbsTol=1e-12);
            testCase.verifyEqual(plan.Provenance.Engine, "native:modified-fedorov");
            testCase.verifyFalse(plan.Provenance.GlobalOptimumCertified);
        end
        function iOptimalBeatsDOptimalOnAverageVariance(testCase)
            call = @(family) patworks.doe.design(doetest.processSchema(), Family=family, ...
                NumRuns=12, Model="quadratic", AvoidDuplicates=false, NumStarts=30, Seed=1);
            iPlan = call("i-optimal"); dPlan = call("d-optimal");
            testCase.verifyEqual(iPlan.Diagnostics.AveragePredictionVariance, ...
                0.30277777777777776, AbsTol=1e-10);
            testCase.verifyEqual(sum(all(abs(iPlan.CodedRuns{:, :}) < 1e-12, 2)), 4);
            testCase.verifyEqual(dPlan.Diagnostics.LogDetInformation, log(30320), AbsTol=1e-9);
            testCase.verifyEqual(dPlan.Diagnostics.AveragePredictionVariance, ...
                0.398768689533861, AbsTol=1e-10);
            testCase.verifyLessThan(iPlan.Diagnostics.LogDetInformation, ...
                dPlan.Diagnostics.LogDetInformation);
        end
        function replicatesAndCenterRuns(testCase, Family)
            plan = patworks.doe.design(doetest.processSchema(), Family=Family, NumRuns=13, ...
                Model="quadratic", Replicates=2, CenterPoints=1, NumStarts=10, Seed=1);
            testCase.verifyEqual(height(plan.PhysicalRuns), 13);
            testCase.verifyEqual(plan.RunTypes, [repmat("design", 12, 1); "center"]);
            testCase.verifyEqual(plan.CodedRuns{1:6, :}, plan.CodedRuns{7:12, :});
            info = plan.Diagnostics; value = plan.Provenance.Search.CriterionValue;
            % The search judges one replicate; the plan has two.
            if Family == "d-optimal"
                testCase.verifyEqual(info.LogDetInformation, log(38912), AbsTol=1e-9);
                testCase.verifyEqual(value + 6*log(2), log(38912), AbsTol=1e-9);
            else
                testCase.verifyEqual(info.AveragePredictionVariance, ...
                    0.43114035087719327, AbsTol=1e-10);
                testCase.verifyEqual(value/2, 0.43114035087719327, AbsTol=1e-10);
            end
            % The enumeration numbers the grid without its center, row 5.
            chosen = plan.Provenance.SelectedCandidateIndices;
            testCase.verifyFalse(any(chosen == 5));
            chosen = chosen - (chosen > 5);
            optimal = optima("replicates2_centre");
            testCase.verifyTrue(ismember(chosen.', optimal.OptimalD, 'rows'));
        end
        function mixtureGetsVerticesAndEdgeMidpoints(testCase, Family)
            plan = patworks.doe.design(doetest.mixtureSchema(), Family=Family, NumRuns=6, ...
                Model="quadratic", MixtureDegree=4, NumStarts=10, Seed=1);
            testCase.verifyEqual(sortrows(plan.PhysicalRuns{:, :}), ...
                [0 0 1; 0 .5 .5; 0 1 0; .5 0 .5; .5 .5 0; 1 0 0], AbsTol=1e-12);
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, -12*log(2), AbsTol=1e-9);
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, 19/30, AbsTol=1e-10);
        end
        function everyCategoryGetsBothEndsOfTheDose(testCase, Family)
            schema = patworks.doe.FactorSchema(["Dose", "Catalyst"], ...
                Types=["continuous", "categorical"], Bounds=[0 10; NaN NaN], ...
                Levels={[0 5 10], ["a", "b", "c"]});
            plan = patworks.doe.design(schema, Family=Family, NumRuns=6, ...
                Model="interactions", NumStarts=10, Seed=1);
            testCase.verifyEqual(plan.PhysicalRuns.Dose, [0; 10; 0; 10; 0; 10], AbsTol=1e-12);
            testCase.verifyEqual(plan.PhysicalRuns.Catalyst, ["a"; "a"; "b"; "b"; "c"; "c"]);
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, log(64), AbsTol=1e-10);
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, 2/3, AbsTol=1e-10);
        end
        function narrowMixtureCandidates(testCase)
            % The degree-3 lattice has no point inside these bounds; the 16
            % candidates lie on a lattice of 0.001.
            schema = patworks.doe.FactorSchema(["A", "B", "C"], ...
                Types=["mixture", "mixture", "mixture"], ...
                Bounds=[0.330 0.333; 0.330 0.333; 0.334 0.340]);
            [b, a] = ndgrid(330:333);
            candidates = table(a(:)/1000, b(:)/1000, (1000 - a(:) - b(:))/1000, ...
                VariableNames={'A', 'B', 'C'});
            call = @(family) patworks.doe.design(schema, Family=family, NumRuns=7, ...
                Model="quadratic", Candidates=candidates, NumStarts=10, Seed=1);
            plan = call("d-optimal");
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, ...
                -97.41162597817171, AbsTol=1e-6);
            testCase.verifyGreaterThan(plan.Provenance.Search.CandidateCondition, 1e6);
            plan = testCase.verifyWarningFree(@() call("i-optimal"));
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            region = plan.Diagnostics.PredictionRegion;
            testCase.verifyEqual(region.Source, "sampled");
            testCase.verifyEqual(region.MomentRank, 6);
            testCase.verifyEqual(region.NumCheckPoints, 9 + 20000 + 7);   % grid, sample, plan
            testCase.verifyEqual(height(plan.Region.FallbackRuns), 0);
        end

        % --- Prediction region ----------------------------------------------
        function predictionRunsSteerTheDesign(testCase)
            call = @(runs) patworks.doe.design(doetest.processSchema(), Family="i-optimal", ...
                NumRuns=7, Model="quadratic", PredictionRuns=runs, NumStarts=10, Seed=1);
            % Four runs span four of the six terms.
            quadrant = processRuns([50 6; 80 6; 50 8; 80 8]);
            plan = testCase.verifyWarning(@() call(quadrant), 'patworks:doe:PredictionRegion');
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, 0.7625, AbsTol=1e-10);
            testCase.verifyEqual(plan.Provenance.SelectedCandidateIndices, [1; 3; 5; 6; 7; 8; 9]);
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion, struct( ...
                'Source', "prediction-runs", 'NumPoints', 4, 'MomentRank', 4, ...
                'CheckSource', "prediction-runs", 'NumCheckPoints', 4));
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            testCase.verifyEqual(mean(plan.Diagnostics.PredictionVariance), 0.7625, AbsTol=1e-10);
            testCase.verifyEqual(plan.Region.PredictionRuns{:, :}, quadrant{:, :}, AbsTol=1e-12);
            % The nine grid runs span all of them.
            [t, h] = ndgrid([20 50 80], [4 6 8]);
            plan = testCase.verifyWarningFree(@() call(processRuns([t(:), h(:)])));
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, ...
                0.9777777777777777, AbsTol=1e-10);
            optimal = optima("prediction_runs_grid_n7");
            testCase.verifyTrue(ismember( ...
                plan.Provenance.SelectedCandidateIndices.', optimal.OptimalI, 'rows'));
        end
        function predictionRunsCountForEveryFamily(testCase)
            % The variance at the center of a 2-by-2 factorial is 1/4.
            plan = patworks.doe.design(doetest.processSchema(), PredictionRuns=processRuns([50 6]));
            testCase.verifyEqual(plan.Diagnostics.PredictionVariance, 1/4, AbsTol=1e-12);
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, 1/4, AbsTol=1e-12);
        end
        function predictionRunsAreValidated(testCase, Family)
            call = @(runs, varargin) patworks.doe.design(doetest.processSchema(), ...
                'Family', Family, 'NumRuns', 6, 'NumStarts', 1, 'Seed', 1, ...
                'PredictionRuns', runs, varargin{:});
            testCase.verifyError(@() call(processRuns([90 6])), 'patworks:doe:FactorBounds');
            testCase.verifyError(@() call(processRuns([50 6; 80 8]), ...
                'ConstraintFcn', @(runs) runs.Temperature < 70), 'patworks:doe:PredictionRuns');
            testCase.verifyError(@() call(processRuns(repmat([50 6], 10, 1)), ...
                'MaxCandidates', 9), 'patworks:doe:PredictionRuns');
            plan = call(processRuns(repmat([50 6; 80 8; 20 8], 3, 1)), 'MaxCandidates', 9);
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion.NumPoints, 9);
        end
        function unsampleableRegionFallsBackToTheCandidates(testCase)
            % A circle of radius sqrt(1/2): no grid point and no sampled
            % point lies on it.
            schema = patworks.doe.FactorSchema(["x", "y"]);
            r = sqrt(0.5); points = [.5 .5; .5 -.5; -.5 .5; -.5 -.5; r 0; -r 0; 0 r; 0 -r];
            candidates = array2table(points, VariableNames={'x', 'y'});
            call = @(family) patworks.doe.design(schema, Family=family, NumRuns=5, ...
                Candidates=candidates, NumStarts=5, Seed=1, ...
                ConstraintFcn=@(runs) abs(runs.x.^2 + runs.y.^2 - 0.5) < 1e-9);
            plan = testCase.verifyWarning(@() call("i-optimal"), 'patworks:doe:PredictionRegion');
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion.Source, "candidates");
            C = [ones(5, 1), plan.PhysicalRuns{:, :}]; Z = [ones(8, 1), points];
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, ...
                mean(sum((Z/(C.'*C)).*Z, 2)), RelTol=1e-10);
            testCase.verifyEqual(height(plan.Region.FallbackRuns), 8);
            testCase.verifyTrue(isequaln(patworks.doe.diagnostics(plan), plan.Diagnostics));
            % Only the I-criterion depends on the region.
            plan = testCase.verifyWarningFree(@() call("d-optimal"));
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion.Source, "candidates");
        end
        function regionIsBuiltOncePerCall(testCase)
            % Tables the constraint receives: the 4 base runs, then the
            % 9 grid points and two batches of the sample.
            seen = containers.Map('KeyType', 'double', 'ValueType', 'double');
            plan = patworks.doe.design(patworks.doe.FactorSchema(["x1", "x2"]), ...
                ConstraintFcn=@(runs) recordedTriangle(seen, runs));
            testCase.verifyEqual(cell2mat(values(seen)), [4 9 20000 20000]);
            patworks.doe.diagnostics(plan);
            testCase.verifyEqual(cell2mat(values(seen)), [4 9 20000 20000 9 20000 20000]);
        end
        function guideExampleRuns(testCase, Family)
            [schema, constraint] = guideProblem();
            plan = testCase.verifyWarningFree(@() patworks.doe.design(schema, Family=Family, ...
                NumRuns=16, MixtureDegree=5, Model="linear", NumStarts=20, Seed=744, ...
                ConstraintFcn=constraint));
            testCase.verifyEqual(height(plan.PhysicalRuns), 16);
            testCase.verifyTrue(all(constraint(plan.PhysicalRuns)));
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion.Source, "sampled");
            testCase.verifyEqual(plan.Diagnostics.PredictionRegion.MomentRank, 5);
        end

        % --- Contract -------------------------------------------------------
        function budgetAndRankErrors(testCase, Family)
            schema = doetest.processSchema();
            call = @(varargin) patworks.doe.design(schema, 'Family', Family, ...
                'NumStarts', 1, 'Seed', 1, varargin{:});
            testCase.verifyError(@() call(), 'patworks:doe:RunBudget');
            testCase.verifyError(@() call('NumRuns', 5, 'Model', "quadratic"), ...
                'patworks:doe:RunBudget');
            testCase.verifyError(@() call('NumRuns', 10), 'patworks:doe:RunBudget');
            testCase.verifyError(@() call('NumRuns', 7, 'Replicates', 2), 'patworks:doe:RunBudget');
            % Four different settings, each run twice, for six terms.
            testCase.verifyError(@() call('NumRuns', 8, 'Replicates', 2, 'Model', "quadratic"), ...
                'patworks:doe:RankDeficient');
            testCase.verifyError(@() call('NumRuns', 4, 'ConstraintFcn', ...
                @(runs) runs.Temperature < 0), 'patworks:doe:NoFeasibleRuns');
        end
        function candidatesNeedAnOptimalFamily(testCase)
            testCase.verifyError(@() patworks.doe.design(doetest.mixtureSchema(), ...
                Family="mixture", Candidates=table(1, 0, 0, ...
                VariableNames={'Water', 'Ethanol', 'Acetone'})), 'patworks:doe:Candidates');
        end
        function everyCandidateIsChosenWhenTheBudgetNeedsThemAll(testCase, Family)
            plan = patworks.doe.design(doetest.processSchema(), Family=Family, NumRuns=9, ...
                Model="quadratic", NumStarts=2, Seed=1);
            testCase.verifyEqual(plan.Provenance.SelectedCandidateIndices, (1:9).');
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, 0.45, AbsTol=1e-10);
            testCase.verifyEqual(plan.Provenance.Search.Exchanges, [0; 0]);
        end
        function forcedRunsThatFillTheBudgetNeedNoSearch(testCase, Family)
            plan = patworks.doe.design(doetest.processSchema(), Family=Family, NumRuns=4, ...
                ForcedRuns=processRuns([20 4; 20 8; 80 4; 80 8]), Seed=1);
            testCase.verifyEqual(plan.Provenance.Engine, "native:fixed-runs");
            testCase.verifyFalse(isfield(plan.Provenance, 'Search'));
            testCase.verifyEmpty(plan.Provenance.SelectedCandidateIndices);
            testCase.verifyEqual(plan.Diagnostics.AveragePredictionVariance, 5/12, AbsTol=1e-12);
        end
        function searchIsRecorded(testCase, Family)
            plan = patworks.doe.design(doetest.processSchema(), Family=Family, NumRuns=8, ...
                Model="quadratic", NumStarts=6, Seed=1);
            search = plan.Provenance.Search;
            testCase.verifyEqual(string(fieldnames(search)).', ["Algorithm", "Criterion", ...
                "NumStarts", "BestStart", "CriterionValue", "StartEfficiency", "Passes", ...
                "Exchanges", "Converged", "RidgeStarts", "FailedStarts", "CandidateCondition"]);
            testCase.verifyEqual(search.Criterion, string(Family(1)));
            testCase.verifySize(search.StartEfficiency, [6 1]);
            testCase.verifyEqual(max(search.StartEfficiency), 1, AbsTol=1e-12);
            testCase.verifyTrue(all(search.Converged));
            testCase.verifyEqual(search.FailedStarts, 0);
            testCase.verifyEqual(plan.Provenance.AlgorithmSettings.NumTries, 6);
        end
        function jsonExportHoldsTheNewFields(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            call = @(varargin) patworks.doe.design(doetest.processSchema(), ...
                'Family', "i-optimal", 'NumRuns', 7, 'NumStarts', 2, 'Seed', 1, varargin{:});
            listed = processRuns([50 6; 80 6; 50 8; 80 8]);
            saved = exported(call('PredictionRuns', listed), fullfile(folder, 'listed.json'));
            testCase.verifySize(saved.PredictionRuns, [4 1]);
            testCase.verifyEqual([[saved.PredictionRuns.Temperature].', ...
                [saved.PredictionRuns.pH].'], listed{:, :}, AbsTol=1e-12);
            testCase.verifyEqual(string(saved.Diagnostics.PredictionRegion.Source), "prediction-runs");
            testCase.verifyGreaterThan(saved.Diagnostics.DEfficiency, 0);
            testCase.verifyEqual(string(saved.Provenance.Search.Algorithm), "modified-fedorov");
            testCase.verifyNumElements(saved.Provenance.Search.StartEfficiency, 2);
            % Without a list, and for a plan of an earlier version.
            plan = call();
            saved = exported(plan, fullfile(folder, 'region.json'));
            testCase.verifyTrue(isfield(saved, 'PredictionRuns'));
            testCase.verifyEmpty(saved.PredictionRuns);
            saved = exported(rmfield(plan, 'Region'), fullfile(folder, 'earlier.json'));
            testCase.verifyFalse(isfield(saved, 'PredictionRuns'));
        end
    end
end

function data = fixture(name)
    data = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), 'fixtures', name)));
end

function saved = exported(plan, file)
    patworks.doe.exportPlan(plan, file);
    saved = jsondecode(fileread(file));
end

function names = storedNames()
    data = fixture('doe_exchange_reference.json');
    names = reshape(string({data.DesignCases.Name}), 1, []);
end

function stored = storedCase(name)
    data = fixture('doe_exchange_reference.json');
    stored = data.DesignCases(strcmp({data.DesignCases.Name}, name));
end

function item = optima(name)
    reference = doetest.exchangeReference();
    item = reference.Optima([reference.Optima.Name] == name);
end

function plan = callOf(name, seed)
    % The calls that make_doe_exchange_fixture.py describes.
    two = doetest.processSchema();
    switch name
        case 'd_quadratic_two_factors_6_runs'
            plan = patworks.doe.design(two, Family="d-optimal", NumRuns=6, ...
                Model="quadratic", NumStarts=3, Seed=seed);
        case 'i_quadratic_two_factors_8_runs_repeats'
            plan = patworks.doe.design(two, Family="i-optimal", NumRuns=8, ...
                Model="quadratic", NumStarts=3, AvoidDuplicates=false, Seed=seed);
        case 'i_quadratic_three_factors_forced_and_centre'
            plan = patworks.doe.design(patworks.doe.FactorSchema(["A", "B", "C"]), ...
                Family="i-optimal", NumRuns=14, Model="quadratic", NumStarts=3, ...
                ForcedRuns=table(1, 1, 1, VariableNames={'A', 'B', 'C'}), ...
                CenterPoints=1, Seed=seed);
        case 'i_guide_mixture_process'
            [schema, constraint] = guideProblem();
            plan = patworks.doe.design(schema, Family="i-optimal", NumRuns=16, ...
                MixtureDegree=5, Model="linear", NumStarts=3, Seed=seed, ConstraintFcn=constraint);
        case 'd_guide_mixture_process_quadratic'
            [schema, constraint] = guideProblem();
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=15, ...
                MixtureDegree=5, Model="quadratic", NumStarts=3, Seed=seed, ConstraintFcn=constraint);
    end
end

function [schema, constraint] = guideProblem()
    % The mixture-process example of docs/DOE.md.
    schema = patworks.doe.FactorSchema( ...
        ["Temperature", "pH", "Water", "Ethanol", "Acetone"], ...
        Types=["continuous", "continuous", "mixture", "mixture", "mixture"], ...
        Bounds=[20 80; 4 8; 0.2 0.8; 0 0.8; 0 0.8]);
    constraint = @(runs) ~(runs.Temperature > 70 & runs.Acetone > 0.5);
end

function runs = processRuns(settings)
    runs = array2table(settings, VariableNames={'Temperature', 'pH'});
end

function runs = sixCandidates()
    runs = processRuns([20 4; 20 8; 50 4; 50 8; 80 4; 80 8]);
end

function mask = recordedTriangle(seen, runs)
    % SEEN is a handle: the caller reads the table heights from it.
    seen(double(seen.Count) + 1) = height(runs);
    mask = runs.x1 + runs.x2 <= 0;
end
