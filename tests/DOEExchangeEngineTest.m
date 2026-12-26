classdef DOEExchangeEngineTest < matlab.unittest.TestCase
    %DOEExchangeEngineTest - Check the search behind the optimal designs
    %   The expected values come from exhaustive enumeration, from closed
    %   forms and from an independent Python implementation of the same
    %   search. See the two generators named in doetest.exchangeReference.
    properties (TestParameter)
        optimumD = {'quadratic1_n3', 'quadratic1_n4', 'quadratic1_n6', 'quadratic1_n8', ...
            'quadratic2_n6_subset', 'quadratic2_n9_subset', 'quadratic2_n8_repeats', ...
            'quadratic2_n12_repeats', 'linear3_n4', 'linear3_n8', ...
            'prediction_runs_quadrant_n7', 'prediction_runs_grid_n7', 'forced_run', ...
            'replicates2_centre', 'rank_from_forced_run', 'mixture3_quadratic_n6', ...
            'category_interaction_n6', 'narrow_mixture_n7'}
        optimumI = {'quadratic1_n3', 'quadratic1_n4', 'quadratic1_n6', 'quadratic1_n8', ...
            'quadratic2_n6_subset', 'quadratic2_n9_subset', 'quadratic2_n8_repeats', ...
            'quadratic2_n12_repeats', 'linear3_n4', 'linear3_n8', ...
            'prediction_runs_quadrant_n7', 'prediction_runs_grid_n7', 'forced_run', ...
            'replicates2_centre', 'rank_from_forced_run', 'mixture3_quadratic_n6', ...
            'category_interaction_n6'}
        sequence = {'quadratic2_3x3_n8', 'quadratic2_3x3_n8_repeats', ...
            'quadratic2_3x3_n6_repeats', 'quadratic3_n14', ...
            'quadratic3_n10_saturated_repeats', 'quadratic4_n20', ...
            'interactions5_n16_saturated', 'mixture_process_quadratic_n20', ...
            'mixture_process_quadratic_n15_saturated', 'quadratic2_fixed_rows_n6', ...
            'quadratic3_fixed_row_n9_saturated'}
        % Two of the four have starts that need the ridge.
        disturbed = {'quadratic2_3x3_n8_repeats', 'quadratic3_n14', ...
            'quadratic3_fixed_row_n9_saturated', 'mixture_process_quadratic_n20'}
        seedCase = struct('distinct', 1, 'repeats', 2, 'manyCandidates', 3, ...
            'candidateLimit', 4, 'largestSeed', 5)
    end
    properties
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
            testCase.Reference = doetest.exchangeReference();
        end
    end
    methods (Test)
        function everyReferenceCaseIsTested(testCase)
            testCase.verifyEqual(sort([testCase.Reference.Optima.Name]), ...
                sort(string(testCase.optimumD)));
            names = [testCase.Reference.Optima.Name];
            testCase.verifyEqual(sort(names(~isnan([testCase.Reference.Optima.BestI]))), ...
                sort(string(testCase.optimumI)));
            testCase.verifyEqual(sort([testCase.Reference.Sequences.Name]), ...
                sort([string(testCase.sequence), "quadratic4_n20_one_pass"]));
            testCase.verifyNumElements(testCase.Reference.SeedStarts, ...
                numel(fieldnames(testCase.seedCase)));
        end
        function uniformDoublesMatchTheReference(testCase)
            check = testCase.Reference.UniformCheck;
            stream = RandStream('mt19937ar', 'Seed', check.Seed);
            testCase.verifyEqual(rand(stream, 1, 5), check.First, 'AbsTol', 1e-15, ...
                ['MATLAB''s mt19937ar doubles differ from the Mersenne Twister reference code. ' ...
                'Then the stored starts have no independent source; the engine is not at fault.']);
        end
        function startsFollowTheStream(testCase, seedCase)
            expected = testCase.Reference.SeedStarts(seedCase);
            candidates = [ones(expected.NumCandidates, 1), ...
                linspace(-1, 1, expected.NumCandidates)'];
            [~, info] = search(candidates, expected.NumRuns, ...
                Stream=RandStream('mt19937ar', 'Seed', expected.Seed), ...
                NumStarts=size(expected.Starts, 1), AvoidDuplicates=expected.AvoidDuplicates);
            testCase.verifyEqual(info.Starts, expected.Starts);
            testCase.verifyEqual(info.NumStarts, size(expected.Starts, 1));
        end
        function reachesExhaustiveOptimumD(testCase, optimumD)
            item = named(testCase.Reference.Optima, optimumD);
            tolerance = 1e-8;
            if optimumD == "narrow_mixture_n7", tolerance = 1e-6; end   % cond(C) = 1.4e6
            [selected, info] = search(item.C, item.NumRuns, FixedRows=item.F, ...
                AvoidDuplicates=item.AvoidDuplicates, NumStarts=30, Stream=seedOne());
            testCase.verifyEqual(info.LogDet, item.BestLogDet, 'AbsTol', tolerance);
            testCase.verifyListed(selected, item.OptimalD);
            testCase.verifyEqual(info.FailedStarts, 0);
        end
        function reachesExhaustiveOptimumI(testCase, optimumI)
            item = named(testCase.Reference.Optima, optimumI);
            [selected, info] = search(item.C, item.NumRuns, FixedRows=item.F, Criterion="i", ...
                Moments=item.B, AvoidDuplicates=item.AvoidDuplicates, NumStarts=30, ...
                Stream=seedOne());
            testCase.verifyEqual(info.ICriterion, item.BestI, 'RelTol', 1e-9);
            testCase.verifyListed(selected, item.OptimalI);
            testCase.verifyEqual(info.MomentRank, item.MomentRank);
            testCase.verifyEqual(info.FailedStarts, 0);
        end
        function closedFormOptima(testCase)
            % One factor, quadratic: the runs split over -1, 0 and 1.
            x = [-1; 0; 1];
            candidates = [ones(3, 1), x, x.^2];
            moments = [1 0 1/3; 0 1/3 0; 1/3 0 1/5];
            runs = [3 4 6 8];
            determinants = [4 8 32 72];
            averages = [4/5 8/15 17/45 4/15];
            for k = 1:numel(runs)
                [~, info] = search(candidates, runs(k), AvoidDuplicates=false);
                testCase.verifyEqual(exp(info.LogDet), determinants(k), 'RelTol', 1e-10);
                [~, info] = search(candidates, runs(k), AvoidDuplicates=false, ...
                    Criterion="i", Moments=moments);
                testCase.verifyEqual(info.ICriterion, averages(k), 'RelTol', 1e-10);
            end
            % Three factors, first order: M = n*I for a two-level half fraction
            % and for the full factorial.
            candidates = [ones(27, 1), grid3(3)];
            moments = diag([1 1/3 1/3 1/3]);
            for numRuns = [4 8]
                [~, info] = search(candidates, numRuns, NumStarts=30, Stream=seedOne());
                testCase.verifyEqual(exp(info.LogDet), numRuns^4, 'RelTol', 1e-10);
                [~, info] = search(candidates, numRuns, NumStarts=30, Stream=seedOne(), ...
                    Criterion="i", Moments=moments);
                testCase.verifyEqual(info.ICriterion, 2/numRuns, 'RelTol', 1e-10);
            end
        end
        function exactDesignsAgainstContinuousOptimum(testCase)
            candidates = quadratic2(grid3(2));
            % The weights are optimal: the largest variance equals the number
            % of terms (equivalence theorem, Kiefer and Wolfowitz 1960).
            weights = testCase.Reference.ClosedForms.continuous_D_optimum_quadratic2_weights;
            M = candidates'*(weights.*candidates);
            testCase.verifyEqual(sum(weights), 1, 'AbsTol', 1e-12);
            testCase.verifyLessThan(max(sum((candidates/M).*candidates, 2)), 6 + 1e-6);
            runs = [6 8 9 12];
            distinct = [true false true false];
            expected = [0.8849 0.9572 0.9740 0.9805];
            for k = 1:numel(runs)
                [~, info] = search(candidates, runs(k), AvoidDuplicates=distinct(k), ...
                    NumStarts=30, Stream=seedOne());
                efficiency = exp((info.LogDet - 6*log(runs(k)) - log(det(M)))/6);
                testCase.verifyEqual(efficiency, expected(k), 'AbsTol', 5e-5);
                testCase.verifyLessThan(efficiency, 1);
            end
        end
        function followsReferenceExchangeSequence(testCase, sequence)
            item = named(testCase.Reference.Sequences, sequence);
            [selected, info] = searchFrom(item, item.C, item.F, item.B);
            testCase.verifyReference(item, selected, info);
        end
        function stoppedSearchWarns(testCase)
            item = named(testCase.Reference.Sequences, "quadratic4_n20_one_pass");
            [selected, info] = testCase.verifyWarning( ...
                @() searchFrom(item, item.C, item.F, item.B), ...
                'patworks:doe:SearchNotConverged');
            testCase.verifyReference(item, selected, info);
            testCase.verifyEqual(info.Status, ["max-passes"; "max-passes"]);
            testCase.verifyEqual(info.Converged, [false; false]);
        end
        function tracedGainsMatchDirectRecomputation(testCase, sequence)
            item = named(testCase.Reference.Sequences, sequence);
            [~, info] = searchFrom(item, item.C, item.F, item.B);
            for k = 1:info.NumStarts
                design = info.Starts(k, :)';
                steps = info.Trace{k};
                for s = 1:size(steps, 1)
                    changed = design;
                    changed(steps(s, 2)) = steps(s, 4);
                    if steps(s, 6) == 0
                        [before, averageBefore] = direct([item.C(design, :); item.F], item.B);
                        [after, averageAfter] = direct([item.C(changed, :); item.F], item.B);
                        expected = exp(after - before);
                        if steps(s, 1) == 2, expected = averageBefore - averageAfter; end
                        testCase.verifyEqual(steps(s, 5), expected, 'RelTol', 1e-8);
                    end
                    design = changed;
                end
            end
            if item.Criterion == "i"
                testCase.verifyEqual(info.TrackedCriterion, info.StartCriterion, 'RelTol', 1e-10);
            else
                testCase.verifyEqual(info.TrackedCriterion, NaN(info.NumStarts, 1));
            end
        end
        function selectionSurvivesLastBitNoise(testCase, disturbed)
            item = named(testCase.Reference.Sequences, disturbed);
            stream = RandStream('mt19937ar', 'Seed', 77);
            for k = 1:8
                noise = 1 + 4*eps*(2*rand(stream, size(item.C)) - 1);
                selected = searchFrom(item, item.C.*noise, item.F, item.B);
                testCase.verifyEqual(selected, item.Selected);
            end
        end
        function selectionSurvivesChangeOfBasis(testCase, disturbed)
            item = named(testCase.Reference.Sequences, disturbed);
            numTerms = size(item.C, 2);
            stream = RandStream('mt19937ar', 'Seed', 78);
            [rotation, ~] = qr(2*rand(stream, numTerms) - 1);
            bases = {rotation, fliplr(eye(numTerms))};
            for k = 1:numel(bases)
                T = bases{k};
                selected = searchFrom(item, item.C*T, item.F*T, T'*item.B*T);
                testCase.verifyEqual(selected, item.Selected);
            end
        end
        function ridgeStartsRecover(testCase, sequence)
            item = named(testCase.Reference.Sequences, sequence);
            [~, info] = searchFrom(item, item.C, item.F, item.B);
            % Orthonormal columns are another whitening of the same rows.
            stacked = [item.C; item.F];
            [Q, ~] = qr(stacked, "econ");
            Q = Q*sqrt(size(stacked, 1));
            fixed = Q(size(item.C, 1)+1:end, :);
            for k = 1:info.NumStarts
                rows = [Q(info.Starts(k, :), :); fixed];
                spectrum = eig(rows'*rows);
                needsRidge = min(spectrum) <= 1e-4*max(spectrum);
                testCase.verifyEqual(info.UsedRidge(k), needsRidge);
                % The design the search itself reached, from its own trace.
                design = info.Starts(k, :)';
                steps = info.Trace{k};
                for s = 1:size(steps, 1)
                    design(steps(s, 2)) = steps(s, 4);
                end
                testCase.verifyEqual(rank([item.C(design, :); item.F]), size(item.C, 2));
            end
            testCase.verifyEqual(info.RidgeStarts, item.RidgeStarts);
            testCase.verifyEqual(info.FailedStarts, 0);
        end
        function fixedRowsSupplyRank(testCase)
            item = named(testCase.Reference.Optima, "rank_from_forced_run");
            [selected, info] = search(item.C, 2, FixedRows=item.F);
            testCase.verifyEqual(selected, [1; 3]);
            testCase.verifyEqual(info.LogDet, log(16), 'AbsTol', 1e-12);
            testCase.verifyError(@() search(item.C, 3), 'patworks:doe:RankDeficient');
        end
        function repeatsOnlyWhenAllowed(testCase)
            item = named(testCase.Reference.Optima, "quadratic2_n12_repeats");
            selected = search(item.C, 12, Criterion="i", Moments=item.B, ...
                AvoidDuplicates=false, NumStarts=30, Stream=seedOne());
            testCase.verifyEqual(sum(selected == 5), 4);      % candidate 5 is the centre
            testCase.verifyTrue(issorted(selected));
            selected = search(item.C, 8, Criterion="i", Moments=item.B);
            testCase.verifyEqual(numel(unique(selected)), 8);
            % Every candidate is needed: there is nothing to exchange.
            [selected, info] = search(item.C, 9);
            testCase.verifyEqual(selected, (1:9)');
            testCase.verifyEqual(info.LogDet, log(5184), 'AbsTol', 1e-10);
            testCase.verifyEqual(info.Exchanges, zeros(10, 1));
        end
        function bothCriteriaAreReported(testCase)
            item = named(testCase.Reference.Optima, "quadratic2_n12_repeats");
            [~, info] = search(item.C, 12, Moments=item.B, AvoidDuplicates=false, ...
                NumStarts=30, Stream=seedOne());
            testCase.verifyEqual(info.LogDet, item.BestLogDet, 'AbsTol', 1e-8);
            testCase.verifyEqual(info.ICriterion, ...
                testCase.Reference.ClosedForms.quadratic2_n12_average_variance_of_D_optimal, ...
                'RelTol', 1e-9);
            [~, info] = search(item.C, 12, AvoidDuplicates=false);
            testCase.verifyEqual(info.ICriterion, NaN);
            testCase.verifyEqual(info.MomentRank, NaN);
            testCase.verifyEmpty(info.Trace);
        end
        function smallestProblem(testCase)
            [selected, info] = search(1, 1);
            testCase.verifyEqual(selected, 1);
            testCase.verifyEqual(info.LogDet, 0, 'AbsTol', 1e-15);
            [selected, info] = search(2, 3, AvoidDuplicates=false, Criterion="i", Moments=1);
            testCase.verifyEqual(selected, [1; 1; 1]);
            testCase.verifyEqual(info.LogDet, log(12), 'AbsTol', 1e-14);
            testCase.verifyEqual(info.ICriterion, 1/12, 'AbsTol', 1e-15);
        end
        function rankDeficientInputErrors(testCase)
            candidates = quadratic2(grid3(2));
            testCase.verifyError(@() search([candidates, candidates(:, 2)], 8), ...
                'patworks:doe:RankDeficient');
            testCase.verifyError(@() search(candidates(1:4, :), 4), ...
                'patworks:doe:RankDeficient');            % fewer rows than terms
        end
        function everyStartFailedErrors(testCase)
            % Four runs cannot estimate six terms, whatever is exchanged.
            candidates = quadratic2(grid3(2));
            testCase.verifyError(@() search(candidates, 4), 'patworks:doe:RankDeficient');
            testCase.verifyError(@() search(candidates, 4, MaxPasses=1), ...
                'patworks:doe:RankDeficient');
        end
        function momentRankIsReported(testCase)
            item = named(testCase.Reference.Optima, "prediction_runs_quadrant_n7");
            [~, info] = testCase.verifyWarningFree(@() search(item.C, 7, ...
                Criterion="i", Moments=item.B));
            testCase.verifyEqual(info.MomentRank, 4);
            % The same region as listed rows, the way the public functions pass it.
            region = quadratic2([0 0; 1 0; 0 1; 1 1]);
            [selected, info] = testCase.verifyWarningFree(@() search(item.C, 7, ...
                Criterion="i", RegionRows=region));
            testCase.verifyEqual(info.MomentRank, 4);
            testCase.verifyEqual(info.ICriterion, item.BestI, 'RelTol', 1e-9);
            testCase.verifyListed(selected, item.OptimalI);
            % Many repeats of few rows: rounding must not raise the rank.
            [~, info] = search(item.C, 7, Criterion="i", RegionRows=repmat(region, 5000, 1));
            testCase.verifyEqual(info.MomentRank, 4);
            item = named(testCase.Reference.Optima, "prediction_runs_grid_n7");
            [~, info] = testCase.verifyWarningFree(@() search(item.C, 7, ...
                Criterion="i", Moments=item.B));
            testCase.verifyEqual(info.MomentRank, 6);
        end
        function streamIsTheOnlyRandomSource(testCase)
            candidates = quadratic2(grid3(2));
            before = rng;
            [first, firstInfo] = search(candidates, 7, Stream=RandStream('mt19937ar', 'Seed', 11));
            [second, secondInfo] = search(candidates, 7, Stream=RandStream('mt19937ar', 'Seed', 11));
            testCase.verifyEqual(second, first);
            testCase.verifyTrue(isequaln(secondInfo, firstInfo));
            testCase.verifyEqual(rng, before);
        end
        function mistakesOfTheCallerError(testCase)
            candidates = quadratic2(grid3(2));
            testCase.verifyError(@() search(candidates, 10), 'patworks:doe:RunBudget');
            testCase.verifyError(@() search(candidates, 7, Criterion="i"), ...
                'patworks:doe:ExchangeInput');
            testCase.verifyError(@() search(candidates, 7, FixedRows=ones(1, 5)), ...
                'patworks:doe:ExchangeInput');
            testCase.verifyError(@() search(candidates, 7, Moments=eye(5)), ...
                'patworks:doe:ExchangeInput');
            testCase.verifyError(@() search(candidates, 7, Starts=1:6), ...
                'patworks:doe:ExchangeInput');
            testCase.verifyError(@() search(candidates, 7, Starts=4:10), ...
                'patworks:doe:ExchangeInput');
            testCase.verifyError(@() search(candidates, 7, Starts=[1 1 2 3 4 5 6]), ...
                'patworks:doe:ExchangeInput');
        end
    end
    methods (Access = private)
        function verifyListed(testCase, selected, optimal)
            testCase.verifyTrue(iscolumn(selected));
            if isempty(optimal), return, end                  % too many to list
            testCase.verifyTrue(ismember(selected', optimal, 'rows'), ...
                "Not an optimal selection: " + join(string(selected'), " "));
        end
        function verifyReference(testCase, item, selected, info)
            testCase.verifyEqual(selected, item.Selected);
            testCase.verifyEqual(info.BestStart, item.BestStart);
            testCase.verifyEqual(info.RidgeStarts, item.RidgeStarts);
            testCase.verifyEqual(info.FailedStarts, item.FailedStarts);
            testCase.verifyEqual(info.CandidateCondition, item.CandidateCondition, 'RelTol', 1e-6);
            testCase.verifyEqual(info.Starts, item.StartIndices);
            criteria = [item.Starts.Criterion]';
            testCase.verifyEqual(info.StartCriterion, criteria, 'RelTol', 1e-8);
            best = criteria(item.BestStart);
            if item.Criterion == "i"
                efficiency = best./criteria;
                testCase.verifyEqual(info.ICriterion, best, 'RelTol', 1e-8);
            else
                efficiency = exp((criteria - best)/size(item.C, 2));
                testCase.verifyEqual(info.LogDet, best, 'RelTol', 1e-8);
            end
            testCase.verifyEqual(info.StartEfficiency, efficiency, 'RelTol', 1e-7);
            testCase.verifyEqual(max(info.StartEfficiency), 1);
            for k = 1:numel(item.Starts)
                expected = item.Starts(k);
                steps = info.Trace{k};
                label = sprintf('Start %d', k);
                testCase.verifyEqual(steps(:, 1:4), expected.Exchanges, label);
                testCase.verifyEqual(steps(:, 5), expected.Values, 'RelTol', 1e-8, label);
                testCase.verifyEqual(steps(:, 6), expected.RidgePhase, label);
                testCase.verifyEqual(info.Status(k), expected.Status, label);
                testCase.verifyEqual(info.UsedRidge(k), expected.UsedRidge, label);
                testCase.verifyEqual(info.Passes(k), expected.Passes, label);
                testCase.verifyEqual(info.Exchanges(k), size(expected.Exchanges, 1), label);
                % Replay the trace: every removed candidate was in the design.
                design = info.Starts(k, :)';
                for s = 1:size(steps, 1)
                    testCase.verifyEqual(design(steps(s, 2)), steps(s, 3), label);
                    design(steps(s, 2)) = steps(s, 4);
                end
                testCase.verifyEqual(sort(design), expected.Final, label);
            end
        end
    end
end
function varargout = search(varargin)
    [varargout{1:max(nargout, 1)}] = patworks.doe.internal.exchangeDesign(varargin{:});
end
function [selected, info] = searchFrom(item, candidates, fixed, moments)
    % The stored starts of a reference case.
    [selected, info] = search(candidates, item.NumRuns, FixedRows=fixed, ...
        Criterion=item.Criterion, Moments=moments, AvoidDuplicates=item.AvoidDuplicates, ...
        Starts=item.StartIndices, MaxPasses=item.MaxPasses, Trace=true);
end
function item = named(list, name)
    item = list([list.Name] == name);
    assert(isscalar(item), 'patworks:test:ReferenceCase', 'No reference case %s.', name);
end
function stream = seedOne()
    stream = RandStream('mt19937ar', 'Seed', 1);
end
function points = grid3(numFactors)
    % Three-level grid, first factor fastest.
    points = zeros(3^numFactors, numFactors);
    for k = 1:numFactors
        level = mod(floor((0:3^numFactors-1)'/3^(k-1)), 3);
        points(:, k) = level - 1;
    end
end
function rows = quadratic2(points)
    % Terms 1, x1, x2, x1*x2, x1^2, x2^2.
    rows = [ones(size(points, 1), 1), points, prod(points, 2), points.^2];
end
function [logDet, average] = direct(rows, moments)
    [~, R] = qr(rows, "econ");
    logDet = 2*sum(log(abs(diag(R))));
    average = trace((R'\moments)/R);
end
