classdef DOERoundsGuideTest < matlab.unittest.TestCase
    %DOERoundsGuideTest - The loop printed in docs/DOE.md leads to a confirmed setting
    %   GuideExamplesTest runs every block of the guide once. Here the blocks of
    %   the loop are taken from the guide and used as a reader uses them: begin,
    %   run the script after every round until it says stop, make the
    %   confirmation runs, run it again. One number is changed: the worthwhile
    %   gain, from 1 to 25, so that two rounds are enough. The invented yield
    %   follows the temperature evenly, so that a few runs predict it wherever
    %   they lie.

    methods (Test)
        function loopStopsAndConfirms(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            blocks = testSupport.markdownBlocks(fullfile(root, "docs", "DOE.md"));
            begin = blocks(startsWith(blocks, "% Once"));
            everyRound = blocks(startsWith(blocks, "% After every round"));
            atTheEnd = blocks(startsWith(blocks, "% After ""stop"""));
            testCase.assertEqual([numel(begin), numel(everyRound), numel(atTheEnd)], [1 1 1]);
            quick = replace(begin, """WorthwhileGain"", 1,", """WorthwhileGain"", 25,");
            testCase.assertNotEqual(quick, begin);
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);

            seen = playLoop(quick, everyRound, atTheEnd);

            testCase.verifyEqual(seen.Status, ["continue", "wait", "stop", "stop"]);
            testCase.verifyTrue(startsWith(seen.Advice(2), "Add the results of the last round first"));
            testCase.verifyTrue(startsWith(seen.Advice(3), "Stopping is reasonable. Make 3 new runs at Best"));
            testCase.verifyTrue(startsWith(seen.Advice(4), "You can use the confirmed setting"));
            % 8 first runs, a round of 3, and 3 runs that confirm; nothing was
            % added while results were missing or after the advice to stop.
            testCase.verifyEqual(seen.NumRuns, [11 11 11 14]);
            testCase.verifyEqual(seen.Plan.RoundNumber, repelem([1; 2; 3], [8; 3; 3]));
            testCase.verifyEqual(seen.Plan.RunTypes(12:14), repmat("confirmation", 3, 1));
            testCase.verifyEqual(seen.Next.Confirmation.NumRuns, [3; 3]);
            testCase.verifyTrue(all(seen.Next.Confirmation.Inside));
            testCase.verifyGreaterThanOrEqual(seen.Next.Best.LimitChance, 0.8);
        end
    end
end

function seen = playLoop(begin, everyRound, atTheEnd)
    % The variables below are made by the blocks of the guide.
    [plan, next, names] = deal([]);
    seen = struct('Status', strings(1, 0), 'Advice', strings(1, 0), 'NumRuns', zeros(1, 0));
    evalc(begin);
    fillNewestSheet(plan, names, [])
    for pass = 1:4
        evalc(everyRound);
        seen.Status(pass) = next.Status;
        seen.Advice(pass) = next.Advice;
        seen.NumRuns(pass) = height(plan.PhysicalRuns);
        if pass == 2                             % asked again without new results
            fillNewestSheet(plan, names, [])
        elseif pass == 3
            confirmed = next.Best.Predicted;
            evalc(atTheEnd);
            fillNewestSheet(plan, names, confirmed)
        end
    end
    seen.Plan = plan;
    seen.Next = next;
end

function fillNewestSheet(plan, names, expected)
    % Type the results into the file, as the laboratory does. EXPECTED: results
    % close to these values instead of those of the invented process.
    file = "round" + max(plan.RoundNumber) + ".csv";
    sheet = readtable(file, TextType="string");
    yield = 50 + 0.7*(sheet.Temperature - 40) - 2*(sheet.pH - 6.4).^2 - ...
        0.002*(sheet.Time - 40).^2 + 0.4*sin(13*sheet.Temperature + 7*sheet.pH);
    impurity = 0.4 + 0.02*(sheet.Temperature - 40) + 0.012*(sheet.Time - 20) + ...
        0.01*sin(5*sheet.Time);
    if ~isempty(expected)
        yield = expected(1) + [-0.1; 0.2; 0];
        impurity = expected(2) + [0; 0.005; -0.005];
    end
    sheet.(names(1)) = round(yield, 1);
    sheet.(names(2)) = round(impurity, 3);
    writetable(sheet, file);
end
