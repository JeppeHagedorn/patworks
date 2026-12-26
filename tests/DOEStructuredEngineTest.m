classdef DOEStructuredEngineTest < matlab.unittest.TestCase
    %DOEStructuredEngineTest - Check the search behind split-plot and blocked designs
    %   The expected values come from exhaustive enumeration, from closed forms,
    %   from published designs and from a Python search that evaluates every
    %   candidate move from scratch (see doetest.structuredReference). The tests
    %   build the precision matrix themselves, from the definition.
    properties (TestParameter)
        optimum = struct( ...
            'fixedBlocks33', 'one factor, blocks 3+3, fixed', ...
            'fixedBlocks222', 'one factor, blocks 2+2+2, fixed', ...
            'fixedBlocks43', 'one factor, blocks 4+3, fixed', ...
            'fixedBlocksOfTwo', 'two factors linear, blocks of 2, fixed', ...
            'fixedBlocks44', 'three factors linear, blocks 4+4, fixed', ...
            'randomBlocks33', 'one factor, blocks 3+3, random', ...
            'randomBlocks222', 'one factor, blocks 2+2+2, random', ...
            'randomBlocks43', 'one factor, blocks 4+3, random', ...
            'randomBlocksOfTwo', 'two factors linear, blocks of 2, random', ...
            'randomBlocks44', 'three factors linear, blocks 4+4, random', ...
            'linearPlots', 'split plot linear, 4 plots of 2', ...
            'linearPlotsTwoSoft', 'split plot linear, 2 subplot factors', ...
            'quadraticPlots33', 'split plot quadratic, 3 plots of 3', ...
            'quadraticPlots52', 'split plot quadratic, 5 plots of 2', ...
            'quadraticPlots42Low', 'split plot quadratic, 4 of 2, eta 0.1', ...
            'quadraticPlots42', 'split plot quadratic, 4 of 2, eta 1', ...
            'quadraticPlots42High', 'split plot quadratic, 4 of 2, eta 10')
        sequence = struct( ...
            'plots45D', 'split plot 4 of 5, D', ...
            'plots45I', 'split plot 4 of 5, I', ...
            'plots74I', 'split plot 7 of 4, I', ...
            'twoHardD', 'two hard factors, 10 of 3, D', ...
            'fixedBlocksD', 'fixed blocks 4 of 4, D', ...
            'randomBlocksI', 'random blocks 4 of 4, I', ...
            'plotsInBlocksI', 'plots of 3 in 2 fixed blocks, I')
        criterion = {'d', 'i'}
        plain = struct( ...
            'twoFactors9', [2 9], 'threeFactors14', [3 14], 'threeFactors20', [3 20])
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
            testCase.Reference = doetest.structuredReference();
        end
    end
    methods (Test)
        function everyReferenceCaseIsTested(testCase)
            testCase.verifyEqual(sort([testCase.Reference.Enumerated.Name]), ...
                sort(string(struct2cell(testCase.optimum))'));
            testCase.verifyEqual(sort([testCase.Reference.Sequences.Name]), ...
                sort(string(struct2cell(testCase.sequence))'));
        end
        function reachesExhaustiveOptimum(testCase, optimum, criterion)
            item = named(testCase.Reference.Enumerated, optimum);
            problem = enumeratedProblem(item);
            [selected, info] = searchIn(problem, criterion, NumStarts=20, Stream=seeded(1));
            [logDet, average] = direct(problem, selected);
            if criterion == "d"
                testCase.verifyEqual(info.LogDet, item.BestLogDet, 'AbsTol', 1e-8);
            else
                testCase.verifyEqual(info.ICriterion, item.BestI, 'RelTol', 1e-9);
            end
            testCase.verifyEqual(logDet, info.LogDet, 'AbsTol', 1e-9);
            testCase.verifyEqual(average, info.ICriterion, 'RelTol', 1e-9);
            testCase.verifyOneSettingPerPlot(problem, selected);
        end
        function orthogonalSplitPlotClosedForm(testCase)
            % Whole plots at each setting twice, easy factors balanced in each.
            % With V = I + ones(2) in a plot, a column constant in the plots has
            % information 8/3 and a column balanced in them 8.
            wholePlot = repelem((1:4)', 2);
            problem = gridProblem(2, 2, 1, "linear", wholePlot, [], "none", 1);
            [~, info] = searchIn(problem, "d");
            testCase.verifyEqual(exp(info.LogDet), 512/9, 'RelTol', 1e-10);
            [~, info] = searchIn(problem, "i");
            testCase.verifyEqual(info.ICriterion, 13/24, 'RelTol', 1e-10);
            problem = gridProblem(3, 2, 1, "linear", wholePlot, [], "none", 1);
            [~, info] = searchIn(problem, "d");
            testCase.verifyEqual(exp(info.LogDet), 4096/9, 'RelTol', 1e-10);
            [~, info] = searchIn(problem, "i");
            testCase.verifyEqual(info.ICriterion, 7/12, 'RelTol', 1e-10);
            % Fixed blocks of two: both factors balanced within every block.
            problem = gridProblem(2, 2, 0, "linear", [], wholePlot, "fixed", 1);
            [~, info] = searchIn(problem, "d");
            testCase.verifyEqual(exp(info.LogDet), 512, 'RelTol', 1e-10);
            [~, info] = searchIn(problem, "i");
            testCase.verifyEqual(info.ICriterion, 5/24, 'RelTol', 1e-10);
        end
        function reachesPublishedDesigns(testCase)
            % Jones and Goos (2012), Table 2: 20 runs in 4 whole plots.
            problem = gridProblem(2, 3, 1, "quadratic", repelem((1:4)', 5), [], "none", 1);
            published = named(testCase.Reference.Published, "T2:D");
            [~, info] = searchIn(problem, "d", Stream=seeded(1));
            testCase.verifyEqual(info.LogDet, ratioOne(published, 2), 'AbsTol', 1e-8);
            published = named(testCase.Reference.Published, "T2:I");
            [selected, info] = searchIn(problem, "i", Stream=seeded(1));
            testCase.verifyEqual(info.ICriterion, ratioOne(published, 3), 'RelTol', 1e-9);
            testCase.verifyEqual(sum(selected == 5), 6);      % candidate 5 is the centre
        end
        function followsReferenceSequence(testCase, sequence)
            item = named(testCase.Reference.Sequences, sequence);
            problem = sequenceProblem(item);
            [selected, info] = searchIn(problem, item.Criterion, Starts=item.Starts, Trace=true);
            traced = zeros(0, 8);
            for k = 1:info.NumStarts
                steps = info.Trace{k};
                traced = [traced; repmat(k, size(steps, 1), 1), steps]; %#ok<AGROW> few starts
            end
            testCase.assertEqual(traced(:, 1:6), item.Trace(:, 1:6));
            testCase.verifyEqual(traced(:, 7), item.Trace(:, 7), 'RelTol', 1e-8);
            testCase.verifyEqual(traced(:, 8), item.Trace(:, 8));
            testCase.verifyEqual(info.StartCriterion, item.Values, 'RelTol', 1e-8);
            testCase.verifyEqual(selected, item.Selected(info.BestStart, :)');
            testCase.verifyEqual(info.Status, repmat("converged", info.NumStarts, 1));
            for k = 1:info.NumStarts
                [selected, one] = searchIn(problem, item.Criterion, Starts=item.Starts(k));
                testCase.verifyEqual(selected, item.Selected(k, :)');
                testCase.verifyEqual(one.Exchanges, sum(item.Trace(:, 1) == k));
                testCase.verifyEqual(one.UsedRidge, ...
                    any(item.Trace(item.Trace(:, 1) == k, 8) == 1));
            end
        end
        function startsFollowTheStream(testCase, sequence)
            item = named(testCase.Reference.Sequences, sequence);
            [~, info] = searchIn(sequenceProblem(item), item.Criterion, ...
                NumStarts=numel(item.Starts), Stream=seeded(item.Seed));
            if item.NumHard > 0
                testCase.verifyEqual(info.Starts, item.Starts);
            else
                % The reference draws one number per block of runs before the
                % candidates. The engine sees one whole plot and draws one.
                stream = seeded(item.Seed);
                numCandidates = 3^item.NumFactors;
                for k = 1:numel(info.Starts)
                    rand(stream);
                    draws = rand(stream, numel(item.Block), 1);
                    testCase.verifyEqual(info.Starts(k).Selected, 1 + floor(numCandidates*draws));
                    testCase.verifyEqual(info.Starts(k).HardGroup, 1);
                end
            end
        end
        function plainEngineIsTheSpecialCase(testCase, plain, criterion)
            numRuns = plain(2);
            problem = gridProblem(plain(1), 3, 0, "quadratic", [], ones(numRuns, 1), "none", 1);
            testCase.assertEqual(problem.Precision, eye(numRuns));
            for seed = 1:3
                [expected, reference] = patworks.doe.internal.exchangeDesign(problem.C, numRuns, ...
                    AvoidDuplicates=false, Criterion=criterion, Moments=problem.B, ...
                    NumStarts=3, Stream=seeded(seed), Trace=true);
                starts = struct('HardGroup', 1, 'Selected', num2cell(reference.Starts, 2));
                [selected, info] = searchIn(problem, criterion, Starts=starts, Trace=true);
                testCase.verifyEqual(selected, expected);
                testCase.verifyEqual(info.StartCriterion, reference.StartCriterion, 'RelTol', 1e-9);
                testCase.verifyEqual(info.Passes, reference.Passes);
                testCase.verifyEqual(info.UsedRidge, reference.UsedRidge);
                for k = 1:3
                    testCase.verifyEqual(info.Trace{k}(:, [1 3 4 5]), reference.Trace{k}(:, 1:4));
                    testCase.verifyEqual(info.Trace{k}(:, 2), 2*ones(reference.Exchanges(k), 1));
                end
            end
        end
        function tracedMovesMatchDirectRecomputation(testCase, sequence)
            item = named(testCase.Reference.Sequences, sequence);
            problem = sequenceProblem(item);
            [~, info] = searchIn(problem, item.Criterion, Starts=item.Starts, Trace=true);
            testCase.verifyTrace(problem, info);
        end
        function incompleteGridMovesToTheClosestSettings(testCase, criterion)
            % Some hard-to-change settings lack easy-to-change ones, so that a
            % whole-plot move has no exact match for every run and meets ties.
            full = gridProblem(2, 3, 1, "quadratic", repelem((1:5)', 3), [], "none", 1);
            keep = [1 2 3 4 6 8 9]';                          % no (0,0) and (-1,1)
            problem = full;
            problem.C = full.C(keep, :);
            problem.HardGroup = full.HardGroup(keep);
            problem.Soft = full.Soft(keep, :);
            [selected, info] = searchIn(problem, criterion, NumStarts=6, Stream=seeded(4), Trace=true);
            testCase.verifyTrace(problem, info);
            testCase.verifyOneSettingPerPlot(problem, selected);
            steps = vertcat(info.Trace{:});
            testCase.verifyTrue(any(steps(:, 2) == 1));
        end
        function selectionSurvivesLastBitNoise(testCase, sequence)
            item = named(testCase.Reference.Sequences, sequence);
            problem = sequenceProblem(item);
            stream = seeded(77);
            for k = 1:4
                disturbed = problem;
                disturbed.C = problem.C.*(1 + 4*eps*(2*rand(stream, size(problem.C)) - 1));
                disturbed.Precision = problem.Precision.* ...
                    (1 + 4*eps*(2*rand(stream, size(problem.Precision)) - 1));
                [selected, info] = searchIn(disturbed, item.Criterion, Starts=item.Starts, Trace=true);
                testCase.verifyEqual(selected, item.Selected(info.BestStart, :)');
                steps = vertcat(info.Trace{:});
                testCase.verifyEqual(steps(:, 1:5), item.Trace(:, 2:6));
            end
        end
        function pinnedAndFixedPositions(testCase, criterion)
            % Four whole plots of two. The first holds a decided run at a
            % setting that only its own candidates 5 and 6 have; the third
            % holds one at setting 2 with an easy setting of its own.
            problem = gridProblem(2, 2, 1, "linear", repelem((1:4)', 2), [], "none", 1);
            problem.C = [problem.C; 1 0 -1; 1 0 1];
            problem.Soft = [problem.Soft; -1; 1];
            problem.HardGroup = [problem.HardGroup; 3; 3];
            problem.FixedRows = NaN(8, 3);
            problem.FixedRows(1, :) = [1 0 -1];
            problem.FixedRows(5, :) = [1 1 .5];
            [selected, info] = searchIn(problem, criterion, PinnedGroup=[3; 0; 2; 0], ...
                EligibleGroups=[1 2], NumStarts=20, Stream=seeded(1), Trace=true);
            testCase.verifyEqual(selected([1 5]), [0; 0]);
            groups = problem.HardGroup(selected([2 3 4 6 7 8]));
            testCase.verifyEqual(groups([1 4]), [3; 2]);
            testCase.verifyTrue(all(ismember(groups([2 3 5 6]), [1 2])));
            testCase.verifyEqual(groups([2 5]), groups([3 6]));
            for k = 1:20
                testCase.verifyEqual(info.Starts(k).HardGroup([1 3]), [3; 2]);
                testCase.verifyEqual(info.Starts(k).Selected([1 5]), [0; 0]);
                steps = info.Trace{k};
                moved = steps(steps(:, 2) == 1, 3);
                testCase.verifyTrue(all(ismember(moved, [2 4])));
                testCase.verifyFalse(any(ismember(steps(steps(:, 2) == 2, 3), [1 5])));
            end
            testCase.verifyTrace(problem, info);
            % Every design: 2 and 2 choices beside the decided runs, 6 pairs in
            % each free whole plot (candidates 1 and 3, or 2 and 4).
            pairs = [1 1; 1 3; 3 3; 2 2; 2 4; 4 4];
            bestLogDet = -Inf;
            bestAverage = Inf;
            for first = [5 6]
                for third = [2 4]
                    for p = 1:6
                        for q = 1:6
                            design = [0; first; pairs(p, :)'; 0; third; pairs(q, :)'];
                            [logDet, average] = direct(problem, design);
                            bestLogDet = max(bestLogDet, logDet);
                            bestAverage = min(bestAverage, average);
                        end
                    end
                end
            end
            if criterion == "d"
                testCase.verifyEqual(info.LogDet, bestLogDet, 'AbsTol', 1e-9);
            else
                testCase.verifyEqual(info.ICriterion, bestAverage, 'RelTol', 1e-9);
            end
        end
        function fixedBlockOfOneRun(testCase, criterion)
            % The single run says something about the average block only: the
            % determinant is the same wherever it is, the I-criterion is not.
            problem = gridProblem(1, 3, 0, "quadratic", [], [1 1 1 2 2 2 3]', "fixed", 1);
            [~, info] = searchIn(problem, criterion, NumStarts=20, Stream=seeded(1));
            triples = [1 1 1; 1 1 2; 1 1 3; 1 2 2; 1 2 3; 1 3 3; 2 2 2; 2 2 3; 2 3 3; 3 3 3];
            logDets = zeros(10, 10, 3);
            averages = zeros(10, 10, 3);
            for p = 1:10
                for q = 1:10
                    for lone = 1:3
                        [logDets(p, q, lone), averages(p, q, lone)] = ...
                            direct(problem, [triples(p, :)'; triples(q, :)'; lone]);
                    end
                end
            end
            if criterion == "d"
                testCase.verifyEqual(info.LogDet, max(logDets, [], 'all'), 'AbsTol', 1e-9);
                testCase.verifyEqual(squeeze(max(logDets, [], [1 2])), ...
                    repmat(info.LogDet, 3, 1), 'AbsTol', 1e-9);
            else
                testCase.verifyEqual(info.ICriterion, min(averages, [], 'all'), 'RelTol', 1e-9);
            end
        end
        function runWithoutInformationIsLeftAlone(testCase, criterion)
            % A fourth run of weight zero: three runs and three terms, one run
            % at each level, det 4 and average variance 4/5.
            problem = gridProblem(1, 3, 0, "quadratic", [], [1 1 1 2]', "none", 1);
            problem.Precision(4, 4) = 0;
            [selected, info] = searchIn(problem, criterion, Stream=seeded(1), Trace=true);
            testCase.verifyEqual(selected(1:3), [1; 2; 3]);
            testCase.verifyEqual(selected(4), info.Starts(info.BestStart).Selected(4));
            testCase.verifyEqual(exp(info.LogDet), 4, 'RelTol', 1e-10);
            testCase.verifyEqual(info.ICriterion, 4/5, 'RelTol', 1e-10);
            steps = vertcat(info.Trace{:});
            testCase.verifyFalse(any(steps(:, 3) == 4));
        end
        function resultIsOrderedWithinPlotsAndBlocks(testCase)
            item = named(testCase.Reference.Sequences, "plots of 3 in 2 fixed blocks, I");
            problem = sequenceProblem(item);
            selected = searchIn(problem, "i", Stream=seeded(5));
            for w = 1:6
                testCase.verifyTrue(issorted(selected(problem.WholePlot == w)));
            end
            % Runs of a whole plot need not be neighbours.
            order = [1 10 4 13 7 16 2 11 5 14 8 17 3 12 6 15 9 18]';
            mixed = problem;
            mixed.WholePlot = problem.WholePlot(order);
            mixed.Block = problem.Block(order);
            mixed.Precision = problem.Precision(order, order);
            [selected, info] = searchIn(mixed, "i", Stream=seeded(5));
            for w = 1:6
                testCase.verifyTrue(issorted(selected(mixed.WholePlot == w)));
            end
            [~, average] = direct(mixed, selected);
            testCase.verifyEqual(average, info.ICriterion, 'RelTol', 1e-9);
            testCase.verifyOneSettingPerPlot(mixed, selected);
        end
        function regionRowsEqualTheirMoments(testCase)
            problem = gridProblem(2, 3, 1, "quadratic", repelem((1:4)', 3), [], "none", 2);
            problem.B = problem.C'*problem.C/9;
            [expected, reference] = searchIn(problem, "i", Stream=seeded(3));
            [selected, info] = patworks.doe.internal.exchangeStructured(problem.C, ...
                problem.Precision, WholePlot=problem.WholePlot, HardGroup=problem.HardGroup, ...
                SoftSettings=problem.Soft, Criterion="i", RegionRows=problem.C, Stream=seeded(3));
            testCase.verifyEqual(selected, expected);
            testCase.verifyEqual(info.ICriterion, reference.ICriterion, 'RelTol', 1e-10);
            testCase.verifyEqual(info.MomentRank, 6);
            testCase.verifyEqual(info.TrackedCriterion, info.StartCriterion, 'RelTol', 1e-9);
            testCase.verifyEmpty(info.Trace);
        end
        function stoppedSearchWarns(testCase)
            item = named(testCase.Reference.Sequences, "two hard factors, 10 of 3, D");
            problem = sequenceProblem(item);
            [selected, info] = testCase.verifyWarning(@() searchIn(problem, "d", ...
                Starts=item.Starts, MaxPasses=1), 'patworks:doe:SearchNotConverged');
            testCase.verifyEqual(info.Status, "max-passes");
            testCase.verifyFalse(info.Converged);
            testCase.verifyEqual(direct(problem, selected), info.LogDet, 'AbsTol', 1e-9);
        end
        function everyStartFailedErrors(testCase)
            % Two whole plots cannot estimate a quadratic hard factor.
            problem = gridProblem(2, 3, 1, "quadratic", repelem([1; 2], 4), [], "none", 1);
            testCase.verifyError(@() searchIn(problem, "d"), 'patworks:doe:RankDeficient');
            testCase.verifyError(@() searchIn(problem, "i"), 'patworks:doe:RankDeficient');
            problem.C = [problem.C, problem.C(:, 2)];
            problem.B = eye(7);
            testCase.verifyError(@() searchIn(problem, "d"), 'patworks:doe:RankDeficient');
        end
        function rankToleranceDecidesTheRank(testCase)
            % One factor, quadratic: the smallest singular value of the three
            % candidate rows is sqrt((5-sqrt(17))/2) = 0.6622.
            problem = gridProblem(1, 3, 0, "quadratic", [], [1 1 1 2 2 2]', "random", 1);
            smallest = sqrt((5 - sqrt(17))/2);
            [~, info] = searchIn(problem, "d", RankTolerance=.99*smallest);
            testCase.verifyEqual(info.CandidateCondition, ...
                sqrt((5 + sqrt(17))/2)/smallest, 'RelTol', 1e-12);
            testCase.verifyError(@() searchIn(problem, "d", RankTolerance=1.01*smallest), ...
                'patworks:doe:RankDeficient');
        end
        function streamIsTheOnlyRandomSource(testCase)
            problem = gridProblem(2, 3, 1, "quadratic", repelem((1:4)', 3), [], "none", 1);
            before = rng;
            [first, firstInfo] = searchIn(problem, "i", Stream=seeded(11));
            [second, secondInfo] = searchIn(problem, "i", Stream=seeded(11));
            testCase.verifyEqual(second, first);
            testCase.verifyTrue(isequaln(secondInfo, firstInfo));
            testCase.verifyEqual(rng, before);
        end
        function smallestProblem(testCase)
            [selected, info] = patworks.doe.internal.exchangeStructured(2, 3);
            testCase.verifyEqual(selected, 1);
            testCase.verifyEqual(info.LogDet, log(12), 'AbsTol', 1e-14);
            testCase.verifyEqual(info.ICriterion, NaN);
        end
        function mistakesOfTheCallerError(testCase)
            problem = gridProblem(2, 3, 1, "quadratic", repelem((1:4)', 3), [], "none", 1);
            P = problem.Precision;
            identifier = 'patworks:doe:ExchangeInput';
            bad = problem;
            bad.Precision = P(:, 1:11);
            testCase.verifyError(@() searchIn(bad, "d"), identifier);
            bad.Precision = triu(P);
            testCase.verifyError(@() searchIn(bad, "d"), identifier);
            bad.Precision = -P;
            testCase.verifyError(@() searchIn(bad, "d"), identifier);
            bad = problem;
            bad.WholePlot = 2*problem.WholePlot;
            testCase.verifyError(@() searchIn(bad, "d"), identifier);
            bad.WholePlot = problem.WholePlot(1:11);
            testCase.verifyError(@() searchIn(bad, "d"), identifier);
            bad = problem;
            bad.Soft = problem.Soft(1:8);
            testCase.verifyError(@() searchIn(bad, "d"), identifier);
            bad = problem;
            bad.B = [];
            testCase.verifyError(@() searchIn(bad, "i"), identifier);
            bad.B = eye(5);
            testCase.verifyError(@() searchIn(bad, "i"), identifier);
            testCase.verifyError(@() searchIn(problem, "d", PinnedGroup=[4; 0; 0; 0]), identifier);
            testCase.verifyError(@() searchIn(problem, "d", PinnedGroup=[1; 0]), identifier);
            testCase.verifyError(@() searchIn(problem, "d", EligibleGroups=4), identifier);
            bad = problem;
            bad.FixedRows = NaN(12, 6);
            bad.FixedRows(1, :) = problem.C(1, :);
            testCase.verifyError(@() searchIn(bad, "d"), identifier);          % not pinned
            bad.FixedRows(1, 2) = NaN;
            testCase.verifyError(@() searchIn(bad, "d", PinnedGroup=[1; 0; 0; 0]), identifier);
            % Candidates 1, 4 and 7 have setting 1, candidate 2 has setting 2.
            start = struct('HardGroup', [1; 1; 1; 1], 'Selected', repmat([1; 4; 7], 4, 1));
            testCase.verifyError(@() searchIn(problem, "d", Starts=start, ...
                PinnedGroup=[2; 0; 0; 0]), identifier);
            testCase.verifyError(@() searchIn(problem, "d", Starts=start, ...
                EligibleGroups=[2 3]), identifier);
            start.Selected(5) = 2;
            testCase.verifyError(@() searchIn(problem, "d", Starts=start), identifier);
            start.Selected(5) = 10;
            testCase.verifyError(@() searchIn(problem, "d", Starts=start), identifier);
            testCase.verifyError(@() searchIn(problem, "d", ...
                Starts=rmfield(start, 'HardGroup')), identifier);
        end
    end
    methods (Access = private)
        function verifyOneSettingPerPlot(testCase, problem, selected)
            if isempty(problem.WholePlot), return, end
            groups = problem.HardGroup(selected);
            for w = 1:max(problem.WholePlot)
                testCase.verifyNumElements(unique(groups(problem.WholePlot == w)), 1);
            end
        end
        function verifyTrace(testCase, problem, info)
            % Replay the moves of every start. Each recorded improvement is
            % that of the two complete designs, both evaluated from scratch.
            wholePlot = problem.WholePlot;
            for k = 1:info.NumStarts
                design = info.Starts(k).Selected;
                setting = info.Starts(k).HardGroup;
                steps = info.Trace{k};
                for s = 1:size(steps, 1)
                    changed = design;
                    if steps(s, 2) == 1
                        testCase.verifyEqual(setting(steps(s, 3)), steps(s, 4));
                        setting(steps(s, 3)) = steps(s, 5);
                        for i = find(wholePlot == steps(s, 3) & design > 0)'
                            changed(i) = closest(problem, steps(s, 5), design(i));
                        end
                    else
                        testCase.verifyEqual(design(steps(s, 3)), steps(s, 4));
                        changed(steps(s, 3)) = steps(s, 5);
                    end
                    if steps(s, 7) == 0
                        [before, averageBefore] = direct(problem, design);
                        [after, averageAfter] = direct(problem, changed);
                        if steps(s, 1) == 1 && steps(s, 2) == 1
                            expected = after - before;
                        elseif steps(s, 1) == 1
                            expected = exp(after - before);
                        elseif steps(s, 2) == 1
                            expected = log(averageBefore/averageAfter);
                        else
                            expected = (averageBefore - averageAfter)/averageBefore;
                        end
                        testCase.verifyEqual(steps(s, 6), expected, 'RelTol', 1e-8, 'AbsTol', 1e-12);
                    end
                    design = changed;
                end
                [logDet, average] = direct(problem, design);
                expected = logDet;
                if info.Criterion == "i", expected = average; end
                testCase.verifyEqual(info.StartCriterion(k), expected, 'RelTol', 1e-8, 'AbsTol', 1e-12);
            end
            if info.Criterion == "i"
                testCase.verifyEqual(info.TrackedCriterion, info.StartCriterion, 'RelTol', 1e-9);
            else
                testCase.verifyEqual(info.TrackedCriterion, NaN(info.NumStarts, 1));
            end
        end
    end
end
function [selected, info] = searchIn(problem, criterion, varargin)
    [selected, info] = patworks.doe.internal.exchangeStructured(problem.C, problem.Precision, ...
        'WholePlot', problem.WholePlot, 'Block', problem.Block, ...
        'HardGroup', problem.HardGroup, 'SoftSettings', problem.Soft, ...
        'FixedRows', problem.FixedRows, 'Moments', problem.B, 'Criterion', criterion, varargin{:});
end
function item = named(list, name)
    item = list([list.Name] == name);
    assert(isscalar(item), 'patworks:test:ReferenceCase', 'No reference case %s.', name);
end
function value = ratioOne(item, column)
    value = item.Values(item.Values(:, 1) == 1, column);
end
function stream = seeded(seed)
    stream = RandStream('mt19937ar', 'Seed', seed);
end
function problem = enumeratedProblem(item)
    problem = problemOn(item.Candidates, double(~isempty(item.WholePlot)), item.Model, ...
        item.WholePlot, item.Block, item.BlockEffects, item.VarianceRatio);
end
function problem = sequenceProblem(item)
    problem = gridProblem(item.NumFactors, 3, item.NumHard, "quadratic", item.WholePlot, ...
        item.Block, item.BlockEffects, item.VarianceRatio);
end
function problem = gridProblem(numFactors, numLevels, numHard, model, wholePlot, block, effects, ratio)
    % Full grid on [-1,1], first factor fastest.
    levels = linspace(-1, 1, numLevels)';
    index = (0:numLevels^numFactors-1)';
    points = zeros(numel(index), numFactors);
    for k = 1:numFactors
        points(:, k) = levels(mod(floor(index/numLevels^(k-1)), numLevels) + 1);
    end
    problem = problemOn(points, numHard, model, wholePlot, block, effects, ratio);
end
function problem = problemOn(points, numHard, model, wholePlot, block, effects, ratio)
    % The first NUMHARD factors are hard to change.
    numRuns = max(numel(wholePlot), numel(block));
    [~, ~, hard] = unique([ones(size(points, 1), 1), points(:, 1:numHard)], 'rows', 'stable');
    exponents = termExponents(size(points, 2), model);
    problem = struct('C', modelRows(points, exponents), 'B', boxMoments(exponents), ...
        'WholePlot', wholePlot, 'Block', block, 'HardGroup', hard, ...
        'Soft', points(:, numHard+1:end), 'FixedRows', [], ...
        'Precision', precisionOf(numRuns, wholePlot, block, effects, ratio));
end
function P = precisionOf(numRuns, wholePlot, block, effects, ratio)
    % inv(V), with the sum-to-zero contrasts of fixed blocks projected out.
    V = eye(numRuns);
    if ~isempty(wholePlot), V = V + ratio*(wholePlot == wholePlot'); end
    if effects == "random", V = V + ratio*(block == block'); end
    P = V\eye(numRuns);
    if effects == "fixed"
        labels = unique(block);
        W = double(block == labels(1:end-1)') - double(block == labels(end));
        P = P - P*W*((W'*P*W)\(W'*P));
    end
    P = (P + P')/2;
end
function exponents = termExponents(numFactors, model)
    % Terms 1, x1, x2, ..., then x1*x2, x1*x3, ..., then x1^2, x2^2, ...
    unit = eye(numFactors);
    exponents = [zeros(1, numFactors); unit];
    if model == "linear", return, end
    for i = 1:numFactors-1
        for j = i+1:numFactors
            exponents(end+1, :) = unit(i, :) + unit(j, :); %#ok<AGROW> a few terms
        end
    end
    exponents = [exponents; 2*unit];
end
function rows = modelRows(points, exponents)
    rows = ones(size(points, 1), size(exponents, 1));
    for t = 1:size(exponents, 1)
        rows(:, t) = prod(points.^exponents(t, :), 2);
    end
end
function moments = boxMoments(exponents)
    % Averages over factors uniform on [-1,1]: 1/(e+1) for even powers e.
    numTerms = size(exponents, 1);
    moments = zeros(numTerms);
    for i = 1:numTerms
        powers = exponents + exponents(i, :);
        moments(:, i) = prod((mod(powers, 2) == 0)./(powers + 1), 2);
    end
end
function candidate = closest(problem, setting, current)
    % Smallest distance in the easy-to-change settings, then lowest index.
    members = find(problem.HardGroup == setting);
    distance = sum((problem.Soft(members, :) - problem.Soft(current, :)).^2, 2);
    [~, order] = sortrows([round(distance, 6), members]);
    candidate = members(order(1));
end
function [logDet, average] = direct(problem, design)
    % Criteria of a design from the definition; 0 marks a decided run.
    X = zeros(numel(design), size(problem.C, 2));
    X(design > 0, :) = problem.C(design(design > 0), :);
    if any(design == 0), X(design == 0, :) = problem.FixedRows(design == 0, :); end
    M = X'*problem.Precision*X;
    logDet = -Inf;
    average = Inf;
    if rcond(M) < 1e-13, return, end
    logDet = log(det(M));
    average = trace(M\problem.B);
end
