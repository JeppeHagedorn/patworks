classdef DOEMaximinHypercubeTest < matlab.unittest.TestCase
    %DOEMaximinHypercubeTest - Check the search for maximin Latin hypercubes
    %   The expected values come from the enumeration of all hypercubes, from
    %   closed forms and from an independent Python implementation of the same
    %   search (tests/fixtures/make_doe_screening_fixture.py).
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        function referenceSearch(testCase)
            folder = fullfile(fileparts(mfilename('fullpath')), 'fixtures');
            reference = jsondecode(fileread(fullfile(folder, 'doe_screening_reference.json')));
            cases = reference.Hypercube;
            testCase.verifyEqual([cases.NumRuns], [6 10 20 30]);
            for k = 1:numel(cases)
                item = cases(k);
                testCase.verifyEqual(min(pairDistances(item.Start)), item.StartMinDistance2);
                [values, info] = search(item.NumRuns, item.NumFactors, seeded(1), 1, {item.Start});
                testCase.verifyEqual(info.Ranks, item.Result);
                testCase.verifyEqual(values, (2*item.Result - 1)/item.NumRuns - 1);
                testCase.verifyEqual(info.MinDistance2, item.MinDistance2);
                testCase.verifyEqual(info.Swaps, item.Swaps);
                testCase.verifyEqual(info.BestStart, 1);
            end
        end
        function reachesExhaustiveOptimum(testCase)
            % Two factors: the first may be 1:n, the second any permutation.
            runs = 4:8;
            optimum = zeros(1, numel(runs));
            found = zeros(1, numel(runs));
            for k = 1:numel(runs)
                order = perms(1:runs(k));
                smallest = Inf(size(order, 1), 1);
                for i = 1:runs(k)-1
                    for j = i+1:runs(k)
                        smallest = min(smallest, (i - j)^2 + (order(:, i) - order(:, j)).^2);
                    end
                end
                optimum(k) = max(smallest);
                [~, info] = search(runs(k), 2, seeded(1), 10);
                found(k) = info.MinDistance2;
            end
            testCase.verifyEqual(optimum, [5 5 5 8 8]);
            testCase.verifyEqual(found, optimum);
        end
        function oneValuePerStratum(testCase)
            sizes = [2 5; 3 2; 9 2; 12 4; 15 3];
            for k = 1:size(sizes, 1)
                numRuns = sizes(k, 1);
                numFactors = sizes(k, 2);
                [values, info] = search(numRuns, numFactors, seeded(4), 3);
                testCase.verifyEqual(sort(info.Ranks, 1), repmat((1:numRuns)', 1, numFactors));
                midpoints = -1 + 1/numRuns + (0:numRuns-1)'*2/numRuns;
                testCase.verifyEqual(sort(values, 1), repmat(midpoints, 1, numFactors), ...
                    'AbsTol', 1e-14);
                testCase.verifyEqual(floor((values + 1)/2*numRuns) + 1, info.Ranks);
            end
        end
        function minDistanceIsReported(testCase)
            [values, info] = search(11, 3, seeded(2), 5);
            testCase.verifyEqual(info.MinDistance, sqrt(min(pairDistances(values))), ...
                'RelTol', 1e-12);
            testCase.verifyEqual(info.MinDistance2, min(pairDistances(info.Ranks)));
            % Two runs differ by one rank in every factor.
            [~, info] = search(2, 3, seeded(2), 5);
            testCase.verifyEqual(info.MinDistance, sqrt(3), 'RelTol', 1e-15);
            testCase.verifyEqual(info.Swaps, zeros(1, 5));
        end
        function noSwapImprovesTheResult(testCase)
            [~, info] = search(12, 3, seeded(3), 1);
            testCase.assertGreaterThan(info.Swaps, 0);
            testCase.assertLessThan(info.Swaps, 120);        % not stopped by the limit
            final = crowding(info.Ranks);
            smallest = Inf;
            for c = 1:3
                for i = 1:11
                    for j = i+1:12
                        ranks = info.Ranks;
                        ranks([i j], c) = ranks([j i], c);
                        smallest = min(smallest, crowding(ranks));
                    end
                end
            end
            testCase.verifyGreaterThanOrEqual(smallest, final*(1 - 1e-8));
        end
        function beatsTheBestOfManyRandomHypercubes(testCase)
            stream = seeded(7);
            best = 0;
            for k = 1:1000
                [~, ranks] = sort(rand(stream, 20, 5), 1);
                best = max(best, min(pairDistances(ranks)));
            end
            [~, info] = search(20, 5, seeded(1), 10);
            % Squared distances 187 against 88.
            testCase.verifyGreaterThan(info.MinDistance2, 1.5*best);
        end
        function bestStartIsKept(testCase)
            % No exchange improves these: smallest squared distance 5 between
            % three pairs, 5 between two pairs and 8 between four pairs.
            crowded = [1:7; 2 4 7 1 5 3 6]';
            spread = [1:7; 2 6 4 1 7 3 5]';
            wide = [1:7; 3 6 1 4 7 2 5]';
            testCase.verifyEqual([min(pairDistances(crowded)), sum(pairDistances(crowded) == 5)], [5 3]);
            testCase.verifyEqual([min(pairDistances(spread)), sum(pairDistances(spread) == 5)], [5 2]);
            testCase.verifyEqual([min(pairDistances(wide)), sum(pairDistances(wide) == 8)], [8 4]);
            [values, info] = search(7, 2, seeded(1), 1, {crowded, spread, crowded});
            testCase.verifyEqual(info.BestStart, 2);
            testCase.verifyEqual(info.Swaps, [0 0 0]);
            testCase.verifyEqual(info.Ranks, spread);
            testCase.verifyEqual(values, (2*spread - 1)/7 - 1);
            [~, info] = search(7, 2, seeded(1), 1, {spread, wide, flip(wide, 1)});
            testCase.verifyEqual(info.BestStart, 2);
            testCase.verifyEqual(info.Ranks, wide);
            testCase.verifyEqual(info.MinDistance2, 8);
        end
        function searchStopsAtTheSwapLimit(testCase)
            [~, info] = search(30, 10, seeded(1), 1);
            testCase.verifyEqual(info.Swaps, 300);
            testCase.verifyEqual(sort(info.Ranks, 1), repmat((1:30)', 1, 10));
        end
        function oneRunIsTheCentre(testCase)
            [values, info] = search(1, 3, seeded(1), 10);
            testCase.verifyEqual(values, [0 0 0]);
            testCase.verifyEqual(info.Ranks, [1 1 1]);
            testCase.verifyEqual(info.MinDistance, NaN);
            testCase.verifyEqual(info.MinDistance2, NaN);
        end
        function oneFactorKeepsTheStart(testCase)
            [values, info] = search(9, 1, seeded(6), 4);
            [~, expected] = sort(rand(seeded(6), 9, 1), 1);
            testCase.verifyEqual(info.Ranks, expected);
            testCase.verifySize(values, [9 1]);
            testCase.verifyEqual(info.MinDistance, 2/9, 'RelTol', 1e-15);
            testCase.verifyEqual(info.BestStart, 1);
        end
        function sameSeedSameHypercube(testCase)
            callerStream = RandStream.getGlobalStream();
            before = callerStream.State;
            [first, infoFirst] = search(10, 3, seeded(99), 4);
            [second, infoSecond] = search(10, 3, seeded(99), 4);
            testCase.verifyEqual(first, second);
            testCase.verifyEqual(infoFirst, infoSecond);
            testCase.verifyNotEqual(search(10, 3, seeded(98), 4), first);
            testCase.verifySameHandle(RandStream.getGlobalStream(), callerStream);
            testCase.verifyEqual(callerStream.State, before);
        end
        function startsFollowTheStream(testCase)
            % At most floor(400/n) starts, one block of n-by-p uniforms each.
            runs = [10 150 300];
            numStarts = [4 2 1];
            for k = 1:3
                stream = seeded(12);
                [~, info] = search(runs(k), 1, stream, 4);
                testCase.verifyNumElements(info.Swaps, numStarts(k));
                fresh = seeded(12);
                rand(fresh, runs(k)*numStarts(k), 1);
                testCase.verifyEqual(rand(stream), rand(fresh));
            end
            stream = seeded(12);
            search(3, 2, stream, 4, {[1 2; 2 1; 3 3]});
            testCase.verifyEqual(rand(stream), rand(seeded(12)));
        end
        function tooManyRunsErrors(testCase)
            testCase.verifyError(@() search(301, 2, seeded(1), 1), ...
                'patworks:doe:CandidateBudget');
        end
        function planHoldsTheHypercube(testCase)
            % 22 runs: one center run, one forced run and ten runs twice.
            forced = table(35, 5, VariableNames={'Temperature', 'pH'});
            plan = patworks.doe.design(doetest.processSchema(), Family="latin-hypercube", ...
                HypercubeCriterion="maximin", NumRuns=22, Replicates=2, CenterPoints=1, ...
                ForcedRuns=forced, NumStarts=4, Seed=9, Randomize=false);
            [values, info] = search(10, 2, seeded(9), 4);
            testCase.verifyEqual(plan.CodedRuns{2:11, :}, values, 'AbsTol', 1e-12);
            testCase.verifyEqual(plan.Provenance.MinDistance, info.MinDistance);
            testCase.verifyEqual(plan.Provenance.Engine, "native:maximin-latin-hypercube");
            again = patworks.doe.design(doetest.processSchema(), Family="latin-hypercube", ...
                HypercubeCriterion="maximin", NumRuns=22, Replicates=2, CenterPoints=1, ...
                ForcedRuns=forced, NumStarts=4, Seed=9, Randomize=false);
            testCase.verifyEqual(again.PhysicalRuns, plan.PhysicalRuns);
        end
        function maximinPlansHaveAtMost300Runs(testCase)
            call = @(count, criterion) patworks.doe.design(doetest.processSchema(), ...
                Family="latin-hypercube", NumRuns=count, HypercubeCriterion=criterion);
            testCase.verifyError(@() call(301, "maximin"), 'patworks:doe:CandidateBudget');
            testCase.verifyEqual(height(call(301, "random").PhysicalRuns), 301);
            % One run: the center when spread, anywhere when random.
            plan = call(1, "maximin");
            testCase.verifyEqual(plan.CodedRuns{:, :}, [0 0], 'AbsTol', 1e-15);
            testCase.verifyEqual(plan.Provenance.MinDistance, NaN);
        end
        function defaultIsUnchanged(testCase)
            % The random hypercube of patworks.doe.design keeps its numbers.
            schema = doetest.processSchema();
            plan = patworks.doe.design(schema, Family="latin-hypercube", NumRuns=9, Seed=15);
            stream = seeded(15);
            values = zeros(9, 2);
            for k = 1:2
                values(:, k) = 2*((randperm(stream, 9)' - 1 + rand(stream, 9, 1))/9) - 1;
            end
            expected = schema.decode(array2table(values, VariableNames=cellstr(schema.Names)));
            testCase.verifyEqual(plan.PhysicalRuns{:, :}, expected{:, :});
            testCase.verifyFalse(isfield(plan.Provenance, 'MinDistance'));
        end
    end
end

function varargout = search(varargin)
    [varargout{1:max(nargout, 1)}] = patworks.doe.internal.maximinLatinHypercube(varargin{:});
end

function stream = seeded(seed)
    stream = RandStream('mt19937ar', 'Seed', seed);
end

function distances = pairDistances(points)
    % Squared distances between all pairs of rows.
    pairs = nchoosek(1:size(points, 1), 2);
    distances = sum((points(pairs(:, 1), :) - points(pairs(:, 2), :)).^2, 2);
end

function value = crowding(ranks)
    % Criterion of Morris and Mitchell with p = 16, without their root.
    value = sum(pairDistances(ranks).^-8);
end
