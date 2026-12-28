classdef LearnExperimentSheetTest < matlab.unittest.TestCase
    %LearnExperimentSheetTest - Verify the lesson on experiments in rounds
    %   experimentalOptimization takes simulated coffee from the first brews to
    %   the brews that check the chosen setting, and compares with one plan. The lesson runs once.
    %   Which brews are proposed depends on random numbers that cannot be
    %   regenerated here, so the test checks what holds for every outcome: the
    %   true scores against demoSupport.tastingProcess, the second-order model
    %   against least squares, and the record of the rounds.

    properties
        W                                        % the variables of the lesson
        Coffee
    end

    methods (TestClassSetup)
        function runTheLesson(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'examples')));
            testCase.Coffee = demoSupport.tastingProcess();
            visible = get(groot, 'DefaultFigureVisible');
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() set(groot, 'DefaultFigureVisible', visible));
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
            set(groot, 'DefaultFigureVisible', 'off');
            stream = RandStream.getGlobalStream();
            state = stream.State;
            oldPath = path;

            testCase.W = lessonVariables(fullfile(root, 'examples', 'learn', 'experimentalOptimization.m'));

            testCase.verifyEqual(path, oldPath);
            testCase.verifySameHandle(RandStream.getGlobalStream(), stream);
            testCase.verifyEqual(stream.State, state);
            created = setdiff(findall(groot, 'Type', 'figure'), before);
            testCase.verifyNumElements(created, 3);
            testCase.verifyTrue(all(ismember(testCase.W.learnResult.Figures, created)));
        end
    end

    methods (Test, TestTags = {'Graphics', 'Learn'})
        function theCoffeeIsCalledSimulated(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            source = string(fileread(fullfile(root, 'examples', 'learn', 'experimentalOptimization.m')));
            intro = extractBefore(source, "%[text:tableOfContents]");
            testCase.verifySubstring(intro, "The coffee and the panel are simulated.");
            testCase.verifySubstring(testCase.W.learnResult.Metrics.DataKind, "simulated");
            testCase.verifySubstring(testCase.W.learnResult.Provenance, "simulated");
        end

        function trueScoresAreThoseOfTheTastingProcess(testCase)
            comparison = testCase.W.comparison;
            truth = testCase.Coffee.Truth(at92Degrees(comparison));
            testCase.verifyEqual([comparison.TrueTaste, comparison.TrueBitterness], truth, AbsTol=1e-12);
            % The best allowed taste on a grid of 121 x 121 settings is 4.5961 (NumPy).
            testCase.verifyEqual(comparison.TrueTaste(3), 4.5961, AbsTol=0.005);
            testCase.verifyLessThanOrEqual(comparison.TrueBitterness(3), 2);
            % The scores scatter around the truth: a mood of 0.15 per day, 0.2 per
            % brew and rounding. Six standard deviations are 1.5.
            made = testCase.W.plan.RunStates == "made";
            scores = [testCase.W.results.Taste, testCase.W.results.Bitterness];
            truth = testCase.Coffee.Truth(at92Degrees(testCase.W.plan.PhysicalRuns));
            testCase.verifyLessThan(max(abs(scores(made, :) - truth(made, :)), [], 'all'), 1.5);
        end

        function theRecordHoldsEveryRound(testCase)
            plan = testCase.W.plan;
            metrics = testCase.W.learnResult.Metrics;
            numRuns = height(plan.PhysicalRuns);
            testCase.verifyEqual(numel(unique(plan.RunIDs)), numRuns);
            testCase.verifyEqual(metrics.NumBrews, numRuns - 3);
            testCase.verifyLessThanOrEqual(metrics.NumBrews, 15);
            testCase.verifyTrue(ismember(metrics.FinalStatus, ["budget", "stop"]));
            testCase.verifyEqual(nnz(plan.RoundNumber == 1), 6);       % 2p + 2 for two factors
            testCase.verifyEqual(plan.RunTypes(end-2:end), repmat("confirmation", 3, 1));
            testCase.verifyEqual(table2array(plan.PhysicalRuns(end-2:end, :)), ...
                repmat(table2array(testCase.W.best.Setting), 3, 1), AbsTol=1e-9);
            % The finest grind of the first brews clogged the filter.
            failed = find(plan.RunStates == "failed");
            testCase.verifyNumElements(failed, 1);
            testCase.verifyEqual(plan.PhysicalRuns.Grind(failed), min(plan.PhysicalRuns.Grind(1:6)));
            testCase.verifyTrue(all(isnan(testCase.W.results{failed, ["Taste", "Bitterness"]})));
            % Nothing was proposed within 2 % of the range of it.
            coded = table2array(plan.Schema.encode(plan.PhysicalRuns))/2;
            later = coded(plan.RoundNumber > 1, :);
            testCase.verifyGreaterThan(min(max(abs(later - coded(failed, :)), [], 2)), 0.02);
            names = string(fieldnames(metrics)).';
            for name = names
                value = metrics.(name);
                testCase.verifyTrue(isscalar(value) && (isstring(value) || islogical(value) || ...
                    isfinite(value)), name);
            end
            testCase.verifyNotEmpty(jsonencode(metrics));
        end

        function bothPlansAreFittedByLeastSquares(testCase)
            % The predicted taste at the setting of the one plan, and the taste of
            % the tamer drink there, from the normal equations.
            runs = testCase.W.atOnce.PhysicalRuns;
            testCase.verifyEqual(height(runs), testCase.W.numBrews);
            setting = testCase.W.planBest.Setting;
            predicted = terms(setting)*(terms(runs)\testCase.W.atOnceScores(:, 1));
            testCase.verifyEqual(testCase.W.comparison.PredictedTaste(2), predicted, RelTol=1e-8);
            % A process of second order with little scatter: both models find a
            % setting close to the top, which is 4.4. Halfway to the edge the taste
            % is lower by 0.4.
            testCase.verifyGreaterThan(testCase.W.tamerComparison.TrueTaste, [4.3; 4.2]);
            testCase.verifyLessThan(testCase.W.judged.ModelCheck.QuadraticError, 0.3);
        end
    end
end

function variables = lessonVariables(lessonSource)
    % Run the lesson in this workspace and return the variables it leaves.
    evalc('run(lessonSource)');
    lessonNames = setdiff(who, {'lessonSource', 'variables'});
    variables = struct();
    for lessonIndex = 1:numel(lessonNames)
        variables.(lessonNames{lessonIndex}) = eval(lessonNames{lessonIndex});
    end
end

function runs = at92Degrees(brews)
    runs = table(repmat(92, height(brews), 1), brews.Time, brews.Grind, ...
        VariableNames=["Temperature", "Time", "Grind"]);
end

function X = terms(runs)
    t = (runs.Time - 5)/3;
    g = (runs.Grind - 700)/400;
    X = [ones(height(runs), 1), t, g, t.*g, t.^2, g.^2];
end
